class_name Guard
extends Actor
## Guard AI. Sees with a cone that shrinks in the dark, hears footsteps and shots, fills a
## suspicion meter instead of spotting instantly, investigates, fights with fists or a
## pistol, searches when the player slips away, and reacts to bodies.

enum { PATROL, SUSPICIOUS, INVESTIGATE, ALERT, SEARCH, DOWNED }

const VIEW_RANGE := 19.0
const FOV_COS := 0.57        # about 55 degrees either side
const PERIPH_COS := 0.17     # about 80 degrees: slow peripheral vision

var state := PATROL
var meter := 0.0             # 0..1 how sure they are they saw someone
var pts: Array = []
var pt_i := 0
var wait_t := 0.0
var wait_at := 2.0
var idle_anim := "Idle"
var face_at := Vector3.ZERO
var post := false
var agent: NavigationAgent3D
var player: Player
var last_known := Vector3.ZERO
var sees_player := false
var lost_t := 0.0
var search_t := 0.0
var sus_t := 0.0
var stagger_t := 0.0
var shoot_cd := 0.0
var aim_t := 0.0
var shots_in_row := 0
var shots_fired := 0
var hits_landed := 0
var punch_cd := 0.0
var heightened := 0.0
var looted := false
var found_bodies: Array = []
var killed := false
var label: Label3D
var _think := 0.0
var _seen_dist := 99.0
var _spd := 0.0
var swing_t := -1.0          # seconds into an attack (atk); -1 when not attacking
var atk := ""                # the attack under way: E_Jab or E_Swing
var _next_atk := ""
var _swing_landed := false
var dazed_t := 0.0           # rocked by a heavy blow or a counter: open to a knockout
var guard_t := 0.0           # covering up: light blows land on the gloves
var _clean_hits: Array = []
var _riposte := false
var _motion := {}            # root motion of the attack or reaction playing
var brawl := false           # unarmed arena fighter: always after the player
var circle_sign := 1.0
var _circle_t := 0.0
var ring := 3.0
static var last_swing := -9.0
static var max_attackers := 2

## Enemy attacks. from..to is the counter window (the bolt over the head); after commit the
## attack no longer tracks you and a light blow will not stop it.
const ATTACKS := {
	"E_Jab": {"hit": 0.3, "len": 0.66, "from": 0.06, "to": 0.26, "commit": 0.18, "dmg": 8.0, "react": "R_Face"},
	"E_Swing": {"hit": 0.8, "len": 1.15, "from": 0.12, "to": 0.76, "commit": 0.62, "dmg": 15.0, "react": "R_Stagger"},
}
const CONTACT := 1.0         # root to root when a blow lands


func setup(lvl: Level, p: Player, cfg: Dictionary, notoriety: int) -> void:
	level = lvl
	player = p
	collision_layer = 4
	collision_mask = 1 | 2
	add_to_group("guards")
	var hairs := ["Hair_Buzzed"] if cfg.body == "Male" else ["Hair_Buns"]
	if cfg.outfit == "contractor":
		hairs = ["Hair_SimpleParted", "Hair_Beard"]
	var hc: Color = [Color(0.08, 0.06, 0.05), Color(0.3, 0.2, 0.12), Color(0.15, 0.1, 0.07)][randi() % 3]
	brawl = cfg.get("brawl", false)
	setup_body(cfg.body, cfg.outfit, hairs, hc, false, "" if brawl else "auto")
	pts = cfg.pts
	idle_anim = cfg.get("idle", "Idle")
	wait_at = cfg.get("wait", 2.5)
	post = pts.size() == 1
	face_at = cfg.get("face", Vector3.ZERO)
	heightened = clampf(notoriety * 0.04, 0.0, 0.3)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.7
	agent.target_desired_distance = 0.9
	agent.avoidance_enabled = false
	add_child(agent)
	gun.visible = false
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0016
	label.font_size = 48
	label.outline_size = 10
	label.position = Vector3(0, 2.25, 0)
	label.font = load("res://assets/fonts/Inter.ttf")
	add_child(label)
	Game.noise.connect(_on_noise)
	_think = randf() * 0.1
	circle_sign = 1.0 if randf() < 0.5 else -1.0
	ring = randf_range(2.7, 3.6)
	if brawl:
		state = ALERT
		label.visible = false
		punch_cd = randf_range(0.6, 2.0)


func _physics_process(delta: float) -> void:
	if is_down or player == null:
		return
	stagger_t -= delta
	dazed_t -= delta
	guard_t -= delta
	shoot_cd -= delta
	punch_cd -= delta
	_think -= delta
	if swing_t >= 0.0:
		_swing_tick(delta)
	if not brawl and _think <= 0.0:
		_think = 0.1
		_perceive(0.1)
		_check_bodies()
	if not _motion.is_empty():
		_motion_step(delta)
		_animate()
		_update_label()
		return
	if brawl:
		_brawl(delta)
		velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
		move_and_slide()
		_animate()
		return
	if stagger_t > 0.0 or swing_t >= 0.0:
		velocity = Vector3.ZERO
		_spd = 0.0
		if swing_t >= 0.0 and swing_t < 0.55:
			face_dir(player.global_position - global_position, delta, 6.0)
		_animate()
		_update_label()
		return
	match state:
		PATROL:
			_patrol(delta)
		SUSPICIOUS:
			_suspicious(delta)
		INVESTIGATE:
			_investigate(delta)
		ALERT:
			_alert(delta)
		SEARCH:
			_search(delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	_animate()
	_update_label()


# ---------------------------------------------------------------- perception

func _perceive(dt: float) -> void:
	sees_player = false
	if player.is_down:
		meter = maxf(0.0, meter - dt * 0.3)
		if state == ALERT:
			_set_state(SEARCH)
		return
	var eye := global_position + Vector3(0, 1.62, 0)
	var targets := [player.chest_pos(), player.head_pos()]
	var to: Vector3 = targets[0] - eye
	var d := to.length()
	var rng := VIEW_RANGE * (0.42 + 0.58 * player.visibility) * (1.0 + heightened)
	if state in [ALERT, SEARCH]:
		rng *= 1.35
	if d < rng and d > 0.01:
		var flat_f := forward()
		var c := flat_f.dot(Vector3(to.x, 0, to.z).normalized())
		var periph := 1.0
		if c < FOV_COS:
			periph = 0.35 if c > PERIPH_COS else 0.0
		if d < 1.8:
			periph = maxf(periph, 0.6)  # you feel someone right behind you
		if periph > 0.0 and _los(eye, targets):
			sees_player = true
			_seen_dist = d
			var rate := (0.3 + 2.0 * player.visibility) * pow(1.0 - d / rng, 0.6) * periph
			if d < 3.0:
				rate += 1.6 * periph
			if state in [ALERT, SEARCH, INVESTIGATE]:
				rate *= 1.8
			meter = minf(1.0, meter + rate * dt)
	if not sees_player:
		var decay := 0.18 if state != SEARCH else 0.08
		meter = maxf(0.0, meter - decay * dt)
	if sees_player:
		if meter >= 1.0:
			last_known = player.global_position
			lost_t = 0.0
			if state != ALERT:
				_spot()
		elif meter >= 0.3 and state == PATROL:
			last_known = player.global_position
			_set_state(SUSPICIOUS)
		elif state in [SUSPICIOUS, INVESTIGATE, SEARCH]:
			last_known = player.global_position


func _los(eye: Vector3, targets: Array) -> bool:
	var space := get_world_3d().direct_space_state
	for t in targets:
		var q := PhysicsRayQueryParameters3D.create(eye, t, 1)
		if space.intersect_ray(q).is_empty():
			return true
	return false


func _spot() -> void:
	meter = 1.0
	var was := state
	_set_state(ALERT)
	aim_t = 0.75 if was != SEARCH else 0.45
	shots_in_row = 0
	player.stats.spotted += 1
	Game.play2d("alert", -8.0)
	_radio(player.global_position)


## Nearby guards hear the shout or the radio and come in alert.
func _radio(pos: Vector3) -> void:
	for g in get_tree().get_nodes_in_group("guards"):
		if g == self or g.is_down:
			continue
		if g.global_position.distance_to(global_position) < 24.0 and g.state != ALERT:
			g.hear_alarm(pos)


func hear_alarm(pos: Vector3) -> void:
	last_known = pos
	meter = maxf(meter, 0.6)
	_set_state(INVESTIGATE)
	_go(pos)


func _on_noise(pos: Vector3, radius: float, kind: String) -> void:
	if is_down or state == ALERT:
		return
	var d := global_position.distance_to(pos)
	if d > radius * (1.0 + heightened):
		return
	last_known = pos
	if kind == "shot" or kind == "fight":
		meter = maxf(meter, 0.7)
		_set_state(INVESTIGATE)
		_go(pos)
	elif state == PATROL or state == SEARCH:
		meter = maxf(meter, 0.32)
		_set_state(SUSPICIOUS)


func _check_bodies() -> void:
	if state == ALERT:
		return
	var eye := global_position + Vector3(0, 1.62, 0)
	for g in get_tree().get_nodes_in_group("guards"):
		if g == self or not g.is_down or g in found_bodies:
			continue
		var bp: Vector3 = g.body_pos()
		var to: Vector3 = bp - global_position
		var d := to.length()
		if d > 14.0:
			continue
		if forward().dot(Vector3(to.x, 0, to.z).normalized()) < FOV_COS:
			continue
		if not _los(eye, [bp + Vector3(0, 0.3, 0)]):
			continue
		found_bodies.append(g)
		g.found_bodies.append(g)
		heightened = minf(heightened + 0.2, 0.5)
		meter = maxf(meter, 0.8)
		last_known = bp
		Game.play2d("alert", -12.0)
		_set_state(INVESTIGATE)
		_go(bp)
		_radio(bp)
		return


# ---------------------------------------------------------------- behaviour

func _set_state(s: int) -> void:
	state = s
	sus_t = 0.0
	if s == SEARCH:
		search_t = 22.0
		_go(_search_point())
	if s == PATROL:
		pt_i = pt_i % pts.size()
		_go(pts[pt_i])


func _go(p: Vector3) -> void:
	agent.target_position = p


func _move_along(speed: float, delta: float) -> bool:
	if agent.is_navigation_finished():
		_halt(delta)
		return true
	var nxt := agent.get_next_path_position()
	var d := nxt - global_position
	d.y = 0
	if d.length() < 0.05:
		_halt(delta)
		return agent.is_navigation_finished()
	var v := d.normalized() * speed
	velocity.x = move_toward(velocity.x, v.x, 10.0 * delta)
	velocity.z = move_toward(velocity.z, v.z, 10.0 * delta)
	face_dir(Vector3(velocity.x, 0, velocity.z), delta, 6.0)
	_spd = Vector2(velocity.x, velocity.z).length()
	return false


func _halt(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 12.0 * delta)
	velocity.z = move_toward(velocity.z, 0, 12.0 * delta)
	_spd = Vector2(velocity.x, velocity.z).length()


func _patrol(delta: float) -> void:
	if post:
		_go(pts[0])
		if _move_along(1.4, delta):
			if face_at != Vector3.ZERO:
				face_dir(face_at - global_position, delta, 3.0)
		return
	pt_i = pt_i % pts.size()
	if wait_t > 0.0:
		wait_t -= delta
		_halt(delta)
		if wait_t <= 0.0:
			pt_i = (pt_i + 1) % pts.size()
			_go(pts[pt_i])
		return
	if agent.target_position.distance_to(pts[pt_i]) > 0.5:
		_go(pts[pt_i])
	if _move_along(1.35, delta):
		wait_t = wait_at


func _suspicious(delta: float) -> void:
	_halt(delta)
	face_dir(last_known - global_position, delta, 4.0)
	sus_t += delta
	if sus_t > 1.6:
		if meter > 0.25:
			_set_state(INVESTIGATE)
			_go(last_known)
		else:
			_set_state(PATROL)


func _investigate(delta: float) -> void:
	if agent.target_position.distance_to(last_known) > 1.5:
		_go(last_known)
	var fast := meter > 0.6
	if _move_along(3.2 if fast else 1.6, delta):
		sus_t += delta
		face_dir(Vector3(sin(sus_t * 1.3), 0, cos(sus_t * 1.3)), delta, 2.0)
		if sus_t > 3.0:
			_set_state(SEARCH if meter > 0.4 else PATROL)


func _search(delta: float) -> void:
	search_t -= delta
	if search_t <= 0.0:
		heightened = minf(heightened + 0.1, 0.5)
		meter = 0.0
		_set_state(PATROL)
		return
	if _move_along(1.9, delta):
		sus_t += delta
		if sus_t > 1.8:
			sus_t = 0.0
			_go(_search_point())


func _search_point() -> Vector3:
	var map := get_world_3d().navigation_map
	for i in 6:
		var p := last_known + Vector3(randf_range(-9, 9), 0, randf_range(-9, 9))
		var q := NavigationServer3D.map_get_closest_point(map, p)
		if q.distance_to(p) < 2.0:
			return q
	return last_known


func _alert(delta: float) -> void:
	gun.visible = true
	if sees_player and meter >= 0.5:
		last_known = player.global_position
		lost_t = 0.0
	else:
		lost_t += delta
	var to := player.global_position - global_position
	var d := to.length()
	if lost_t > 5.0:
		_set_state(SEARCH)
		return
	if sees_player and d < 2.3:
		# close range: a wound-up haymaker the player can read and counter
		_halt(delta)
		face_dir(to, delta, 10.0)
		gun.visible = false
		if punch_cd <= 0.0 and anim.full_busy <= 0.0 and _my_turn():
			_start_attack()
		return
	if sees_player and d < 16.0:
		_halt(delta)
		face_dir(to, delta, 8.0)
		aim_toward(player.chest_pos() - (global_position + Vector3(0, 1.45, 0)), 1.0)
		aim_t -= delta
		if aim_t <= 0.0 and shoot_cd <= 0.0:
			_shoot()
		return
	# chase to the last known position
	if agent.target_position.distance_to(last_known) > 1.0:
		_go(last_known)
	_move_along(4.2, delta)


# ---------------------------------------------------------------- fist fights

## Only a few people attack at once, and never two starts at the same moment, so a crowd
## fight stays readable. Nobody starts one while the player is mid-takedown.
func _my_turn() -> bool:
	if player.in_takedown() or Game.clock - last_swing < 0.25:
		return false
	var busy := 0
	for g in get_tree().get_nodes_in_group("guards"):
		if g != self and not g.is_down and g.swing_t >= 0.0:
			busy += 1
	return busy < max_attackers


## A quick jab or a big haymaker. Both step in, and track the player until they commit.
func _start_attack(kind := "") -> void:
	if kind == "":
		kind = "E_Jab" if randf() < 0.55 else "E_Swing"
	var a: Dictionary = ATTACKS[kind]
	var md: Dictionary = Moves.all()[kind]
	atk = kind
	_next_atk = ""
	swing_t = 0.0
	_swing_landed = false
	last_swing = Game.clock
	punch_cd = a.len + (randf_range(0.5, 1.4) if brawl else 1.0)
	_motion = {"md": md, "t": 0.0, "prev": Vector3.ZERO, "yaw": rotation.y, "len": md.len, "track": true,
		"hit": a.hit, "commit": a.commit}
	anim.full_once(kind, 1.0, 0.05)
	Game.play3d("whoosh", global_position + Vector3(0, 1.4, 0), -16.0 if kind == "E_Swing" else -20.0, 0.2)


func _swing_tick(delta: float) -> void:
	swing_t += delta
	var a: Dictionary = ATTACKS.get(atk, ATTACKS.E_Swing)
	if swing_t >= a.hit and not _swing_landed:
		_swing_landed = true
		_swing_lands()
	if swing_t >= a.len:
		swing_t = -1.0
		atk = ""


func counterable() -> bool:
	if is_down or swing_t < 0.0 or atk == "":
		return false
	var a: Dictionary = ATTACKS[atk]
	return swing_t >= a.from and swing_t <= a.to


func _cancel_swing() -> void:
	swing_t = -1.0
	atk = ""
	_motion = {}


func _swing_lands() -> void:
	if is_down or player.is_down or player.invuln > 0.0:
		return
	var to := player.global_position - global_position
	to.y = 0
	if to.length() < CONTACT + 0.5 and forward().dot(to.normalized()) > 0.5:
		var a: Dictionary = ATTACKS[atk]
		player.take_hit(a.dmg if brawl else a.dmg + 2.0, global_position, true, a.react)
		Game.play3d("punch_heavy" if atk == "E_Swing" else "punch", player.chest_pos(), -2.0)


## Root motion for the attack or reaction playing: the move's own step, plus, while an
## attack is still tracking, a lunge that keeps the blow on the player.
func _motion_step(delta: float) -> void:
	var m := _motion
	m.t += delta
	var t: float = m.t
	var off := PoseAnim.sample(m.md, t, "move")
	var d_off: Vector3 = off - m.prev
	m.prev = off
	if m.get("turn", false):
		rotation.y = lerp_angle(rotation.y, m.yaw, clampf(18.0 * delta, 0.0, 1.0))
	var v := Basis(Vector3.UP, m.yaw) * Vector3(-d_off.x, 0, -d_off.z) / maxf(delta, 0.001)
	if m.get("track", false) and t < m.commit and not player.is_down:
		var to := player.global_position - global_position
		to.y = 0
		face_dir(to, delta, 10.0)
		m.yaw = rotation.y
		var rest := PoseAnim.sample(m.md, m.hit, "move").z - off.z
		var gap := clampf(to.length() - CONTACT - rest, -0.6, 1.0)
		v += forward() * clampf(gap / maxf(m.hit - t, 0.15), -2.5, 3.0)
	_spd = 0.0
	velocity.x = v.x
	velocity.z = v.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	if t >= m.len:
		_motion = {}


## Play a hit reaction: turn to face the blow and get pushed back by it.
func _react(name: String, from: Node3D) -> void:
	var md: Dictionary = Moves.all().get(name, {})
	if md.is_empty():
		return
	var to := from.global_position - global_position
	to.y = 0
	var yaw := atan2(-to.x, -to.z) if to.length() > 0.01 else rotation.y
	_motion = {"md": md, "t": 0.0, "prev": Vector3.ZERO, "yaw": yaw, "len": md.len, "turn": true}
	anim.full_once(name, 1.0, 0.03)


## The player read the swing: it stops dead and the counter blow is on its way.
func countered() -> void:
	_cancel_swing()
	stagger_t = maxf(stagger_t, 0.6)
	dazed_t = maxf(dazed_t, 0.9)
	anim.stop_full(0.1)


func _brawl(delta: float) -> void:
	var to := player.global_position - global_position
	to.y = 0
	var d := maxf(to.length(), 0.01)
	if player.is_down:
		_halt(delta)
		return
	if stagger_t > 0.0 or swing_t >= 0.0:
		_halt(delta)
		return
	# they blocked a flurry: punch straight back
	if _riposte and d < 2.3 and not player.in_takedown():
		_riposte = false
		_start_attack("E_Jab")
		return
	_circle_t -= delta
	if _circle_t <= 0.0:
		_circle_t = randf_range(1.2, 3.0)
		if randf() < 0.4:
			circle_sign = -circle_sign
	var turn := punch_cd <= 0.0 and _my_turn()
	if turn and _next_atk == "":
		_next_atk = "E_Jab" if randf() < 0.55 else "E_Swing"
	if turn and d < 2.1:
		_halt(delta)
		_start_attack(_next_atk)
		return
	var want := 1.5 if turn else ring
	var dir := Vector3.ZERO
	var speed := 0.0
	if d > want + 0.35:
		dir = to / d
		speed = 3.8 if d > 5.0 else 2.4
	elif d < want - 0.35:
		dir = -to / d
		speed = 1.5
	else:
		dir = to.cross(Vector3.UP).normalized() * circle_sign
		speed = 1.2
	# keep out of each other's way
	for g in get_tree().get_nodes_in_group("guards"):
		if g == self or g.is_down:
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


func _shoot() -> void:
	shoot_cd = randf_range(0.6, 0.95)
	shots_in_row += 1
	shots_fired += 1
	anim.upper_once("Pistol_Shoot")
	var mpos := muzzle.global_position
	var d := global_position.distance_to(player.global_position)
	var p := 0.14 + 0.11 * shots_in_row
	p = minf(p, 0.62)
	if player.crouched:
		p *= 0.75
	if Vector2(player.velocity.x, player.velocity.z).length() > 4.5:
		p *= 0.7
	p *= clampf(1.15 - d / 22.0, 0.35, 1.0)
	var target := player.chest_pos()
	var hit := randf() < p
	if not hit:
		target += Vector3(randf_range(-1, 1), randf_range(-0.6, 0.9), randf_range(-1, 1)).normalized() * randf_range(0.5, 1.4)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(mpos, mpos + (target - mpos).normalized() * 60.0, 1 | 2)
	q.exclude = [get_rid()]
	var r := space.intersect_ray(q)
	var end: Vector3 = r.position if not r.is_empty() else mpos + (target - mpos).normalized() * 60.0
	Fx.muzzle_flash(get_parent(), muzzle, true)
	Fx.tracer(get_parent(), mpos, end)
	Game.play3d("shot", mpos, 0.0, 0.06, 90.0)
	Game.make_noise(global_position, 40.0, "guard_shot")
	if not r.is_empty():
		if r.collider == player:
			hits_landed += 1
			player.take_hit(randf_range(12.0, 17.0), global_position, false)
			Fx.burst(get_parent(), end, (mpos - end).normalized(), true)
		else:
			Fx.burst(get_parent(), end, r.normal, false)
			if end.distance_to(player.global_position) < 3.0:
				Game.play3d("ricochet", end, -4.0)


# ---------------------------------------------------------------- getting hurt

func stagger(t: float) -> void:
	_cancel_swing()
	stagger_t = maxf(stagger_t, t)
	dazed_t = maxf(dazed_t, t)
	_react("R_Face", player)


## A blow from the player. react is the reaction it calls for. Three clean light blows in a
## row and they cover up: light blows then land on the gloves and they punch back; a heavy
## blow breaks the guard and leaves them rocked. A light blow will not stop an attack that
## is already committed. Returns whether it landed clean.
func take_punch(dmg: float, from: Player, heavy: bool, react := "R_Face") -> bool:
	if is_down:
		return false
	if guard_t > 0.0 and not heavy and swing_t < 0.0:
		hp -= dmg * 0.2
		stagger_t = 0.3
		_riposte = true
		_react("R_Block", from)
		return false
	if swing_t >= 0.0 and swing_t >= ATTACKS[atk].commit and not heavy:
		hp -= dmg
		if hp <= 0.0:
			knocked_out_by(from, "Death01", 0.0)
		return true
	_cancel_swing()
	hp -= dmg
	if hp <= 0.0:
		knocked_out_by(from, "Hit_Knockback" if heavy else "Death01", 0.5 if heavy else 0.0)
		return true
	if heavy:
		guard_t = 0.0
		dazed_t = 1.1
		_clean_hits.clear()
	else:
		_clean_hits.append(Game.clock)
		while not _clean_hits.is_empty() and Game.clock - _clean_hits[0] > 1.8:
			_clean_hits.pop_front()
		if _clean_hits.size() >= 3 and (brawl or state == ALERT):
			guard_t = 1.8
			_clean_hits.clear()
	_react(react, from)
	var md: Dictionary = Moves.all().get(react, {"len": 0.5})
	stagger_t = maxf(stagger_t, md.len * (1.0 if heavy else 0.75))
	if state != ALERT:
		last_known = from.global_position
		_spot()
	return true


func take_bullet(head: bool, from: Player, _dir: Vector3) -> void:
	if is_down:
		return
	hp -= 100.0 if head else 38.0
	_cancel_swing()
	if hp <= 0.0:
		killed = true
		from.stats.kills += 1
		Game.data.notoriety += 1
		_knock_out(true)
		return
	stagger_t = 0.35
	anim.full_once("Hit_Chest")
	last_known = from.global_position
	if state != ALERT:
		_spot()


func taken_down(by: Player) -> void:
	by.stats.ko += 1
	face_dir(global_position - by.global_position, 1.0, 100.0)
	_knock_out(false)


## Out cold from a blow: face the hitter and fall away from them, sliding back a little.
func knocked_out_by(by: Player, fall: String, push := 0.0) -> void:
	if is_down:
		return
	by.stats.ko += 1
	face_dir(by.global_position - global_position, 1.0, 100.0)
	_knock_out(false, fall)
	if push > 0.0:
		var back := -forward() * push
		create_tween().tween_property(self, "global_position", global_position + back, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## Caught in a paired takedown: stand on the attacker's root and play the victim's half.
func paired_down(by: Player, victim_anim: String, root: Vector3, yaw: float) -> void:
	if is_down:
		return
	by.stats.ko += 1
	global_position = root
	rotation.y = yaw
	_knock_out(false, victim_anim, true)


## Caught but not out yet (the blow is still coming): freeze and stop swinging.
func held(t: float) -> void:
	_cancel_swing()
	_motion = {}
	stagger_t = maxf(stagger_t, t)
	velocity = Vector3.ZERO
	anim.stop_full()


func _knock_out(lethal: bool, fall := "Death01", snap := false) -> void:
	is_down = true
	dead = lethal
	state = DOWNED
	velocity = Vector3.ZERO
	gun.visible = false
	twist.yaw = 0
	twist.pitch = 0
	_cancel_swing()
	guard_t = 0.0
	anim.stop_full()
	anim.down(fall, snap)
	set_collision_down()
	label.text = ""
	get_tree().create_timer(0.7, false).timeout.connect(func(): Game.play3d("body", body_pos(), -4.0))
	Game.make_noise(global_position, 4.0, "body")


# ---------------------------------------------------------------- looks

func _animate() -> void:
	if is_down:
		return
	var name := idle_anim if (state == PATROL and post) or (state == PATROL and wait_t > 0.0) else "Idle"
	var fighting := brawl or (state == ALERT and not gun.visible)
	if fighting and (_spd <= 2.6 or not _motion.is_empty()):
		# squared up: footwork in the direction of travel, relative to where the body faces
		var v := Vector3(velocity.x, 0, velocity.z) if _motion.is_empty() else Vector3.ZERO
		anim.footwork(Vector2(v.dot(forward().cross(Vector3.UP)), v.dot(forward())))
		anim.upper("Fight_Guard" if guard_t > 0.0 else "")
		relax_twist()
		return
	var speed := 1.0
	if _spd > 2.6:
		name = "Jog_Fwd"
		speed = _spd / 3.5
	elif _spd > 0.2:
		name = "Walk"
		speed = clampf(_spd / 1.4, 0.7, 1.4)
		# backing off while facing the player: walk backwards
		if Vector3(velocity.x, 0, velocity.z).normalized().dot(forward()) < -0.3:
			speed = -speed
	anim.loco(name, speed)
	if fighting:
		anim.upper("")
		relax_twist()
	elif state == ALERT and gun.visible:
		anim.upper("Pistol_Aim_Neutral")
	else:
		anim.upper("")
		if state in [SUSPICIOUS, INVESTIGATE, SEARCH] and last_known != Vector3.ZERO:
			aim_toward(last_known + Vector3(0, 1.2, 0) - (global_position + Vector3(0, 1.5, 0)), 0.8)
		else:
			relax_twist()


func _update_label() -> void:
	match state:
		SUSPICIOUS, INVESTIGATE:
			label.text = "?"
			label.modulate = Color(1, 1, 1, 0.9)
		SEARCH:
			label.text = "?"
			label.modulate = Color(1.0, 0.72, 0.3, 0.9)
		ALERT:
			label.text = "!"
			label.modulate = Color(1.0, 0.25, 0.2, 1.0)
		_:
			label.text = ""
