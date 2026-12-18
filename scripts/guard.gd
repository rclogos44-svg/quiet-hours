class_name Guard
extends Actor
## An enemy on the test baseplate: swordsman, spearman, armoured samurai or archer. Always after
## the player. They take turns to attack (at most max_attackers at once, a short gap between
## starts); the rest circle with footwork. They block, parry and dodge the player's cuts by the
## odds of their kind, set in time for the blow. A blocked heavy cut can, rarely, become a blade
## lock (the player runs it). A broken enemy can be finished.
## The stealth perception of the old game is kept in the git tag modern-final, for phase 2.

## How far each kind likes to stand while it waits its turn.
const RING := {"swordsman": Vector2(2.7, 3.6), "samurai": Vector2(2.7, 3.6), "spearman": Vector2(3.2, 4.0),
	"archer": Vector2(9.0, 14.0)}
## Defence against the player's cuts, decided as each cut starts.
const BLOCK_CHANCE := {"swordsman": 0.6, "samurai": 0.7, "spearman": 0.45}
const PARRY_CHANCE := 0.15
const PARRY_CHANCE_MASHED := 0.45
const DODGE_HEAVY := 0.3
## Seconds before the blow lands that each defence is set.
const BLOCK_LEAD := 0.3
const PARRY_LEAD := 0.1
const DODGE_LEAD := 0.18
const ATTACK_GAP := 0.25
## Seconds between one enemy's attacks, by kind.
const ATTACK_EVERY := {"swordsman": Vector2(1.6, 3.0), "samurai": Vector2(2.2, 3.6), "spearman": Vector2(2.0, 3.4),
	"archer": Vector2(2.4, 3.8)}
const CHAIN_CHANCE := 0.35       # a swordsman's cut is followed by a second
const CRUSH_CHANCE := 0.3        # a samurai's attack is the unblockable crush
const BOW_DRAW_SECS := 0.8
const BOW_MIN := 5.0             # an archer shoots from this far or more
const STRING_CATCH := 0.1         # the drawing hand takes the string this close to it
const LIGHT := ["C_Kesa", "C_Kiriage", "C_Shomen", "C_Tsuki"]

static var max_attackers := 2
static var last_attack := -9.0
static var last_lock := -99.0

var player: Player
var ring := 3.0
var circle_sign := 1.0
var atk_cd := 1.0
var arrows_shot := 0
var in_lock := false
var finishing := false
var _hand_r := -1
var _on_string := false
var _fin_left := 0.0
var _fin_name := ""
var _circle_t := 0.0
var _spd := 0.0
var _chain_left := 0
var _def := ""                   # the defence planned against the player's cut under way
var _def_for: Dictionary = {}    # that cut (the player's act)
var _def_done := false
var _block_hold := 0.0


func setup_enemy(lvl: Level, p: Player, k: String) -> void:
	level = lvl
	player = p
	collision_layer = 4
	collision_mask = 1 | 2
	add_to_group("guards")
	setup_fighter(k)
	var r: Vector2 = RING.get(k, RING["swordsman"])
	ring = randf_range(r.x, r.y)
	circle_sign = 1.0 if randf() < 0.5 else -1.0
	atk_cd = randf_range(0.8, 2.0)


func _physics_process(delta: float) -> void:
	if dead or player == null or not is_instance_valid(player):
		return
	if finishing:
		_fin_left -= delta
		if _fin_left <= 0.0:
			finishing = false
			die(player, _fin_name)
		return
	act_step(delta)
	if dead:
		return
	atk_cd -= delta
	_block_hold -= delta
	if in_lock:
		if player.dead or player.lock.is_empty():
			end_lock(false)
		return
	var threatened := _watch_player_cut()
	if not act.is_empty():
		_chain_step()
		_animate()
		return
	if broken_t > 0.3:
		# staggered and open: the stagger plays out over what is left of it
		var n := ("Sp" if style == "Sp" else "") + "Broken"
		play_act(n, "broken", null, {"speed": float(Moves.all()[n]["len"]) / broken_t})
		return
	if threatened:
		# a cut is coming: stand and face it (to block, parry or dodge it), don't drift away
		_halt(delta)
		face_dir(flat_to(player), delta, 12.0)
	else:
		_think(delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	_animate()


# ---------------------------------------------------------------- moving and attacking

func _think(delta: float) -> void:
	var to := flat_to(player)
	var d := maxf(to.length(), 0.01)
	if player.dead:
		_halt(delta)
		return
	var reach: float = Moves.CONTACT["spear" if style == "Sp" else "sword"]
	var strike_at := reach + 0.9
	var turn := false
	if kind == "archer":
		turn = atk_cd <= 0.0 and d >= BOW_MIN and _player_free()
		if turn and _clear_line():
			attack()
			return
	else:
		turn = atk_cd <= 0.0 and _my_turn()
		if turn and d < strike_at + 0.2:
			attack()
			return
	_circle_t -= delta
	if _circle_t <= 0.0:
		_circle_t = randf_range(1.2, 3.0)
		if randf() < 0.4:
			circle_sign = -circle_sign
	var want := strike_at - 0.2 if turn and kind != "archer" else ring
	var dir := Vector3.ZERO
	var speed := 0.0
	if d > want + 0.35:
		dir = to / d
		speed = 3.8 if d > 5.0 else 2.2
	elif d < want - 0.35:
		dir = -to / d
		speed = 2.4 if kind == "archer" else 1.6
	else:
		dir = to.cross(Vector3.UP).normalized() * circle_sign
		speed = 1.1
	# keep out of each other's way
	for g in get_tree().get_nodes_in_group("guards"):
		if g == self or not (g is Actor) or g.dead:
			continue
		var away: Vector3 = global_position - g.global_position
		away.y = 0
		var dd := away.length()
		if dd < 1.4 and dd > 0.01:
			dir += away / dd * (1.4 - dd) * 1.5
	# and out of the camera's spot behind the player, so nobody fills the screen
	if player.cam:
		var off: Vector3 = global_position - player.cam.global_position
		off.y = 0
		var dc := off.length()
		if dc < 1.6 and dc > 0.01:
			dir += off / dc * (1.6 - dc) * 2.5
	if dir.length() > 0.01:
		dir = dir.normalized()
	_spd = move_toward(_spd, speed, 10.0 * delta)
	velocity.x = dir.x * _spd
	velocity.z = dir.z * _spd
	face_dir(to, delta, 9.0)


func _halt(delta: float) -> void:
	_spd = move_toward(_spd, 0.0, 10.0 * delta)
	velocity.x = 0.0
	velocity.z = 0.0


## Is the player open to an attack: not finishing someone, not in a lock.
func _player_free() -> bool:
	return player.lock.is_empty() and player.act.get("kind", "") != "finish"


## At most max_attackers cut at once, and attacks start a short gap apart.
func _my_turn() -> bool:
	if not _player_free() or Game.clock - last_attack < ATTACK_GAP:
		return false
	var busy := 0
	for g in get_tree().get_nodes_in_group("guards"):
		if g != self and g is Guard and not g.dead and g.kind != "archer" and g.act.get("kind", "") == "cut":
			busy += 1
	return busy < max_attackers


func _clear_line() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.45, 0), player.global_position + Vector3(0, 1.3, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Start an attack: the named one, or one picked for the kind.
func attack(name := "") -> void:
	if name == "":
		match kind:
			"spearman":
				name = "Sp_Thrust" if randf() < 0.6 else "Sp_Sweep"
			"samurai":
				name = "H_Crush" if randf() < CRUSH_CHANCE else ["C_Kesa", "C_Kiriage", "C_Shomen"][randi() % 3]
			"archer":
				name = "Bow_Draw"
			_:
				name = LIGHT[randi() % LIGHT.size()]
	last_attack = Game.clock
	var every: Vector2 = ATTACK_EVERY.get(kind, ATTACK_EVERY["swordsman"])
	atk_cd = randf_range(every.x, every.y)
	set_block(false)
	if name == "Bow_Draw":
		var md: Dictionary = Moves.all()["Bow_Draw"]
		play_act("Bow_Draw", "draw", player, {"speed": float(md["len"]) / BOW_DRAW_SECS})
		return
	_chain_left = 1 if kind == "swordsman" and randf() < CHAIN_CHANCE else 0
	_cut(name)


func _cut(name: String) -> void:
	var c := Duel.cut(name, false)
	# the blow tracks the player until just before it lands, then it is committed
	play_act(name, "cut", player, {"contact": c["reach"], "cut": c, "track": float(c["hit"]) - 0.15})


## A swordsman's second cut follows the first once it has landed.
func _chain_step() -> void:
	if _chain_left <= 0 or act.get("kind", "") != "cut" or not act.done:
		return
	if act.t >= float(act.cut.get("next", act.len)) and not player.dead:
		_chain_left -= 1
		var others := LIGHT.duplicate()
		others.erase(act.name)
		_cut(others[randi() % others.size()])


func _end_act() -> void:
	var k: String = act.get("kind", "")
	super._end_act()
	if k == "draw" and not dead and broken_t <= 0.0 and open_t <= 0.0:
		play_act("Bow_Loose", "shoot", player)


func _act_hit() -> void:
	if act.kind == "shoot":
		_loose()
		return
	super._act_hit()


func _loose() -> void:
	var from := global_position + Vector3(0, 1.45, 0) + forward() * 0.55
	var aim := player.global_position + Vector3(0, 1.25, 0)
	Projectile.throw(get_parent(), "arrow", from, aim - from, self)
	arrows_shot += 1
	Game.play3d("bow", from, -4.0, 0.06)
	Game.play3d("arrow", from.lerp(aim, 0.5), -6.0, 0.1)


## While the archer draws, the string comes back with the right hand: the hand takes it where
## it touches it and lets go at the loose.
func _process(_delta: float) -> void:
	if style != "Bow" or weapon == null or not is_instance_valid(weapon) or not model.is_ancestor_of(weapon):
		return
	var k: String = act.get("kind", "")
	var pulling: bool = not dead and (k == "draw" or (k == "shoot" and not act.get("done", true)))
	if not pulling:
		if _on_string:
			_on_string = false
			Weapons.set_string(weapon, Vector3.INF)
		return
	if _hand_r < 0:
		_hand_r = skel.find_bone("hand_r")
	var hand: Transform3D = skel.global_transform * skel.get_bone_global_pose(_hand_r) * PoseAnim.grip_xform("r")
	var local := weapon.global_transform.affine_inverse() * hand.origin
	if not _on_string:
		var top: Vector3 = (weapon.get_node("TopTip") as Node3D).position
		var bot: Vector3 = (weapon.get_node("BottomTip") as Node3D).position
		_on_string = Geometry3D.get_closest_point_to_segment(local, top, bot).distance_to(local) < STRING_CATCH
	if _on_string:
		Weapons.set_string(weapon, local)


## The warning over the head: 1 a blow is coming (the bolt), 2 an unblockable one (the double
## bolt). Shown from the start of the move until the blow lands.
func warn() -> int:
	if dead or act.is_empty():
		return 0
	if act.kind == "draw":
		return 1
	if act.kind != "cut" or act.get("done", true):
		return 0
	return 2 if act.cut.get("unblockable", false) else 1


func on_cut_result(outcome: String, c: Dictionary, target: Actor) -> void:
	if outcome in ["blocked", "parried"]:
		_chain_left = 0
	super.on_cut_result(outcome, c, target)


# ---------------------------------------------------------------- defending

## Choose a defence against a player's cut: "dodge", "parry", "block" or "" by one roll over
## the table (dodge only against heavy cuts; parry more often while the player mashes).
func pick_defence(c: Dictionary) -> String:
	var dodge := DODGE_HEAVY if c.get("heavy", false) else 0.0
	var parry := 0.0
	var block := 0.0
	if kind != "archer":
		parry = PARRY_CHANCE_MASHED if player and player.mashing_t > 0.0 else PARRY_CHANCE
		block = BLOCK_CHANCE.get(kind, 0.0)
	var r := randf()
	if r < dodge:
		return "dodge"
	r -= dodge
	if r < parry:
		return "parry"
	r -= parry
	if r < block:
		return "block"
	return ""


## Watch the player's cut at this enemy: plan the defence when it starts, set it in time.
## Returns whether a cut is coming at this enemy.
func _watch_player_cut() -> bool:
	var pa: Dictionary = player.act
	var at_me: bool = pa.get("kind", "") == "cut" and pa.get("target") == self and not pa.get("done", true)
	if not at_me:
		_def = ""
		if blocking and _block_hold <= 0.0:
			set_block(false)
		return false
	if not is_same(pa, _def_for):
		_def_for = pa
		_def_done = false
		_def = pick_defence(pa.cut) if broken_t <= 0.0 and not (act.get("kind", "") in ["react", "broken", "recoil"]) else ""
	if _def == "" or _def_done:
		return true
	var left: float = float(pa.land) - float(pa.t)
	match _def:
		"block":
			if left <= BLOCK_LEAD and can_defend():
				set_block(true, pa.cut.get("zone", "M"))
				_block_hold = 0.5
				_def_done = true
		"parry":
			if left <= PARRY_LEAD:
				press_parry()
				_def_done = true
		"dodge":
			if left <= DODGE_LEAD and can_defend():
				var sides := ["B", "L", "R"]
				set_block(false)
				play_act(style + "Dodge_" + sides[randi() % 3], "dodge", player)
				invuln = 0.3
				_def_done = true
	return true


## A blocked heavy cut from the player can, rarely, turn into a blade lock.
func take_cut(c: Dictionary, from: Actor) -> String:
	var o := super.take_cut(c, from)
	if o == "blocked" and from is Player and not dead:
		if randf() < Duel.lock_chance(c, kind, Game.clock - last_lock):
			return "locked"
	return o


# ---------------------------------------------------------------- lock and finisher

## The enemy's half of a blade lock: stand LOCK_DIST from the player, blades crossed.
func start_lock(p: Player) -> void:
	in_lock = true
	last_lock = Game.clock
	_chain_left = 0
	set_block(false)
	var dir := p.flat_to(self).normalized()
	var dest := p.global_position + dir * Moves.LOCK_DIST
	dest.y = global_position.y
	play_act("Lock_Hold", "lock", p, {"len": 999.0, "dest": dest})


## The lock is over. The loser is thrown back and broken.
func end_lock(won_by_player: bool) -> void:
	if not in_lock:
		return
	in_lock = false
	if dead:
		return
	if won_by_player:
		var md: Dictionary = Moves.all()["Lock_Thrown"]
		guard = 0.0
		broken_t = Duel.BROKEN_SECS["enemy"] + float(md["len"])
		play_act("Lock_Thrown", "broken", player)
	else:
		play_act("Lock_Shove", "recoil", player)


## A paired finisher: this enemy plays the victim's half where it stands, and dies at its end.
func finished_by(p: Player, fin: String) -> void:
	var f: Dictionary = Moves.FINISHERS[fin]
	_fin_name = f["victim"]
	finishing = true
	act = {}
	set_block(false)
	broken_t = 0.0
	anim.upper("")
	anim.stop_full(0.0)
	var to := flat_to(p)
	if to.length() > 0.01:
		rotation.y = atan2(-to.x, -to.z)
	anim.down(_fin_name, true)
	_fin_left = float(Moves.all()[_fin_name]["len"])


func _animate() -> void:
	if not act.is_empty():
		anim.footwork(Vector2.ZERO)
		return
	var v := Vector3(velocity.x, 0, velocity.z)
	anim.footwork(Vector2(v.dot(forward().cross(Vector3.UP)), v.dot(forward())))
