class_name Actor
extends CharacterBody3D
## Shared body for the player and the guards: dressed model, layered animation, spine twist,
## the weapon in hand, and the fighting core: moves with root motion and a lunge to contact,
## cuts resolved by Duel (dodge, parry, block, guard break, clean), guard, armour, death.

signal fell

## Health and armour by kind. The ronin is the player.
const KINDS := {
	"ronin": {"hp": 100.0}, "swordsman": {"hp": 60.0}, "spearman": {"hp": 55.0},
	"samurai": {"hp": 70.0, "armour": 80.0}, "archer": {"hp": 25.0},
}
## A cut lands if its target is within the contact distance plus this, and in front.
const CUT_SLACK := 0.6
## The longest lunge a cut adds to reach its target.
const MAX_LUNGE := 2.5
## The body is drawn a frame behind the fight's clock: a blow lands this long after its move's
## hit time, so the clash, the sparks and the bounce come as the blade is seen to arrive.
const SHOWN_LAG := 1.0 / 60.0
## How long an attacker whose cut was parried stays thrown open.
const OPEN_SECS := 0.8
## A broken fighter gets this share of a full guard back when the stagger ends.
const GUARD_AFTER_BROKEN := 0.4

const GRIP_BASIS := Basis(Vector3(-0.999108, 0.024374, -0.034486), Vector3(-0.027735, 0.237099, 0.97109), Vector3(0.031846, 0.971181, -0.236212))
const GRIP_POS := Vector3(-0.030063, 0.087997, 0.032114)

var model: Node3D
var anim: Animator
var twist: AimTwist
var skel: Skeleton3D
var gun: Node3D
var muzzle: Node3D
var holster: Node3D
var hp := 100.0
var max_hp := 100.0
var is_down := false
var dead := false
var level: Level
var col: CollisionShape3D
var _head_bone := -1
var _chest_bone := -1
var kind := ""               # ronin (the player), swordsman, spearman, archer, samurai
var style := ""              # footwork set: "" katana, "Sp" spear, "Bow" bow
var weapon: Node3D           # what the main hand holds: katana, yari or yumi
var saya: Node3D             # the scabbard on the left hip (katana users)
var sheathed_hilt: Node3D    # the katana shown in its scabbard
var drawn := true
var guard := 100.0
var max_guard := 100.0
var armour := 0.0
var max_armour := 0.0
var parts_lost := 0
var broken_t := 0.0          # staggered and open after the guard ran out
var open_t := 0.0            # thrown open after a cut was parried: no defence
var act := {}                # the move under way: cut, recoil, react, parry, broken, dodge...
var blocking := false
var block_zone := "M"
var parry_at := -9.0         # clock time of the last parry press
var invuln := 0.0            # dodging: nothing lands
var clock := 0.0             # this fighter's own time, advanced by act_step
var _calm := 0.0             # seconds since the last blow, for the guard to refill


## Dress the body as a samurai fighter of this kind and arm it.
func setup_fighter(k: String) -> void:
	kind = k
	add_to_group("fighters")
	style = {"spearman": "Sp", "archer": "Bow"}.get(k, "")
	var st: Dictionary = KINDS.get(k, KINDS["ronin"])
	max_hp = st["hp"]
	hp = max_hp
	max_armour = st.get("armour", 0.0)
	armour = max_armour
	model = CharBuilder.build_fighter(k)
	model.rotation.y = PI  # models face +Z; Godot forward is -Z
	add_child(model)
	skel = model.get_node("Armature/Skeleton3D")
	anim = Animator.create(model, style)
	twist = AimTwist.new()
	skel.add_child(twist)
	_head_bone = skel.find_bone("Head")
	_chest_bone = skel.find_bone("spine_03")
	match k:
		"spearman":
			weapon = Weapons.yari()
			CharBuilder.attach(model, "hand_r", weapon)
			weapon.transform = PoseAnim.grip_xform("r")
		"archer":
			weapon = Weapons.yumi()
			CharBuilder.attach(model, "hand_l", weapon)
			weapon.transform = PoseAnim.grip_xform("l")
		_:
			weapon = Weapons.katana()
			CharBuilder.attach(model, "hand_r", weapon)
			weapon.transform = PoseAnim.grip_xform("r")
			_hang_saya()
	col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)


func _hang_saya() -> void:
	var skel_: Skeleton3D = skel
	var out := Weapons.SAYA_OUT.normalized()
	var up := (Vector3.UP - out * out.dot(Vector3.UP)).normalized()
	var sb := Basis(out.cross(up), out, up)
	var rest_inv := skel_.get_bone_global_rest(skel_.find_bone("pelvis")).affine_inverse()
	saya = Weapons.saya()
	CharBuilder.attach(model, "pelvis", saya)
	saya.transform = rest_inv * Transform3D(sb, Weapons.SAYA_MOUTH)
	sheathed_hilt = Weapons.katana(false)
	# the blade runs down into the scabbard (along -out), the edge up; the guard sits at the mouth
	var kb := Basis(out.cross(-up), -out, up)
	CharBuilder.attach(model, "pelvis", sheathed_hilt)
	sheathed_hilt.transform = rest_inv * Transform3D(kb, Weapons.SAYA_MOUTH + out * 0.032)
	set_drawn(true)


func set_drawn(on: bool) -> void:
	drawn = on
	if weapon:
		weapon.visible = on
	if sheathed_hilt:
		sheathed_hilt.visible = not on


func setup_body(body: String, outfit: String, hairs: Array, hair_color: Color, suppressed: bool, gear := "auto") -> void:
	model = CharBuilder.build(body, outfit, hairs, hair_color)
	model.rotation.y = PI  # models face +Z; Godot forward is -Z
	add_child(model)
	skel = model.get_node("Armature/Skeleton3D")
	if gear == "auto":
		gear = "hivis" if outfit.begins_with("guard") else "carrier"
	if gear != "":
		CharBuilder.add_gear(model, body, gear)
	anim = Animator.create(model)
	twist = AimTwist.new()
	skel.add_child(twist)
	_head_bone = skel.find_bone("Head")
	_chest_bone = skel.find_bone("spine_03")
	gun = make_pistol(suppressed)
	var att := CharBuilder.attach(model, "hand_r", gun)
	gun.transform = Transform3D(GRIP_BASIS, GRIP_POS)
	muzzle = gun.get_node("Muzzle")
	holster = Node3D.new()
	var hb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.17, 0.12)
	hb.mesh = bm
	hb.material_override = _mat(Color(0.05, 0.05, 0.05), 0.55)
	holster.add_child(hb)
	var ha := CharBuilder.attach(model, "thigh_r", holster)
	holster.position = Vector3(-0.1, 0.12, 0.0)
	col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)


static func _mat(c: Color, r: float, m := 0.0) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.albedo_color = c
	s.roughness = r
	s.metallic = m
	return s


## A compact 9 mm service pistol built at real size (about 19 cm long), grip at the origin,
## barrel along +Z. Optional suppressor.
static func make_pistol(suppressed: bool) -> Node3D:
	var g := Node3D.new()
	var poly := _mat(Color(0.06, 0.06, 0.065), 0.55, 0.1)
	var steel := _mat(Color(0.09, 0.09, 0.1), 0.32, 0.85)
	var parts := [
		[Vector3(0, -0.012, -0.012), Vector3(0.029, 0.105, 0.048), poly, -16.0],   # grip
		[Vector3(0, 0.03, 0.03), Vector3(0.027, 0.026, 0.15), poly, 0.0],          # frame
		[Vector3(0, 0.056, 0.042), Vector3(0.026, 0.03, 0.188), steel, 0.0],       # slide
		[Vector3(0, 0.074, 0.12), Vector3(0.004, 0.006, 0.008), steel, 0.0],        # front sight
		[Vector3(0, 0.074, -0.04), Vector3(0.018, 0.006, 0.008), steel, 0.0],       # rear sight
		[Vector3(0, 0.008, 0.045), Vector3(0.022, 0.004, 0.04), poly, 0.0],         # trigger guard
		[Vector3(0, 0.0, 0.062), Vector3(0.022, 0.022, 0.004), poly, 0.0],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		mi.mesh = bm
		mi.material_override = p[2]
		mi.position = p[0]
		mi.rotation_degrees.x = p[3]
		g.add_child(mi)
	var tip := 0.137
	if suppressed:
		var s := MeshInstance3D.new()
		s.name = "Suppressor"
		var cm := CylinderMesh.new()
		cm.top_radius = 0.016
		cm.bottom_radius = 0.016
		cm.height = 0.15
		cm.radial_segments = 14
		s.mesh = cm
		s.material_override = _mat(Color(0.07, 0.07, 0.075), 0.45, 0.6)
		s.rotation_degrees.x = 90
		s.position = Vector3(0, 0.056, 0.136 + 0.075)
		g.add_child(s)
		tip = 0.29
	var mz := Node3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, 0.056, tip)
	g.add_child(mz)
	for c in g.get_children():
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g


func forward() -> Vector3:
	return -global_transform.basis.z


func head_pos() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(_head_bone).origin + Vector3(0, 0.08, 0)


## Where the body is on the ground. A paired takedown leaves the body away from the root.
func body_pos() -> Vector3:
	var p := skel.global_transform * skel.get_bone_global_pose(1).origin
	return Vector3(p.x, global_position.y, p.z)


func chest_pos() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(_chest_bone).origin


## Twist the spine so the chest points along world direction d (keeps within limits).
func aim_toward(d: Vector3, max_yaw := 1.4) -> void:
	var f := forward()
	var flat := Vector3(d.x, 0, d.z)
	if flat.length() < 0.001:
		return
	var yaw := f.signed_angle_to(flat.normalized(), Vector3.UP)
	twist.yaw = lerpf(twist.yaw, clampf(yaw, -max_yaw, max_yaw), 0.35)
	var pitch := atan2(d.y, flat.length())
	twist.pitch = lerpf(twist.pitch, clampf(pitch, -0.9, 0.9), 0.35)


func relax_twist() -> void:
	twist.yaw = lerpf(twist.yaw, 0.0, 0.15)
	twist.pitch = lerpf(twist.pitch, 0.0, 0.15)


func face_dir(d: Vector3, delta: float, rate := 10.0) -> void:
	var flat := Vector3(d.x, 0, d.z)
	if flat.length() < 0.001:
		return
	var target := atan2(-flat.x, -flat.z)
	rotation.y = lerp_angle(rotation.y, target, clampf(rate * delta, 0, 1))


func set_collision_down() -> void:
	col.disabled = true
	collision_layer = 0


# ---------------------------------------------------------------- the fighting core

func is_player() -> bool:
	return kind == "ronin"


func is_open() -> bool:
	return open_t > 0.0


func flat_to(n: Node3D) -> Vector3:
	var d := n.global_position - global_position
	d.y = 0.0
	return d


## Can this fighter block or parry right now? Not mid-cut, staggered, broken or thrown open.
func can_defend() -> bool:
	return not dead and broken_t <= 0.0 and open_t <= 0.0 and not (act.get("kind", "") in ["cut", "react", "broken", "recoil"])


func set_block(on: bool, zone := "M") -> void:
	if on and (style == "Bow" or not can_defend()):
		on = false
	if on:
		block_zone = zone
		anim.upper("SpBlk_M" if style == "Sp" else Moves.BLOCKS.get(zone, "Blk_M"))
	elif blocking:
		anim.upper("")
	blocking = on


func press_parry() -> void:
	parry_at = clock


## Start a move. Root motion comes from its move channel; a cut with opts.contact also lunges
## so the target stands at that distance when it lands (never into a target already closer).
## opts: contact, cut (a Duel cut), speed, len (for loops), track (turn to the target until
## this time, then the blow is committed; the hit by default), dest (a paired move: first a
## quick step to this spot).
func play_act(name: String, act_kind: String, target: Actor = null, opts := {}) -> void:
	var md: Dictionary = Moves.all().get(name, {})
	var speed: float = opts.get("speed", 1.0)
	var yaw := rotation.y
	if target:
		var to := flat_to(target)
		if to.length() > 0.01:
			yaw = atan2(-to.x, -to.z)
			# a target well off to the side gets a quick turn now; a small one is steered
			if absf(angle_difference(rotation.y, yaw)) > 1.0:
				rotation.y = lerp_angle(rotation.y, yaw, 0.6)
	var hit: float = md.get("hit", -1.0)
	var length: float = opts.get("len", md.get("len", 0.5))
	act = {"name": name, "kind": act_kind, "target": target, "t": 0.0, "speed": speed,
		"hit": hit / speed if hit >= 0.0 else -1.0,
		"land": (hit + Moves.CUTS.get(name, {}).get("late", 0) / 60.0) / speed + SHOWN_LAG if hit >= 0.0 else -1.0,
		"len": length / speed, "yaw": yaw,
		"start": global_position, "extra": 0.0, "done": hit < 0.0, "md": md,
		"cut": opts.get("cut", {}), "contact": opts.get("contact", 0.0),
		"track": float(opts.get("track", hit)) / speed if hit >= 0.0 else 0.0}
	if opts.has("dest"):
		act.dest = opts.dest
	if target and opts.has("contact") and hit >= 0.0 and not md.is_empty():
		act.base_z = PoseAnim.sample(md, hit, "move").z
		act.lunge = true
		_aim_lunge(target)
	anim.full_once(name, speed)


## Point the lunge from where the move started at where the target stands now: its direction
## and how much further it must go so the target is at the contact distance when it lands.
## Never into a target already closer than that.
func _aim_lunge(target: Actor) -> void:
	var to: Vector3 = target.global_position - act.start
	to.y = 0.0
	if to.length() < 0.01:
		return
	act.yaw = atan2(-to.x, -to.z)
	var base: float = act.base_z
	act.extra = clampf(to.length() - float(act.contact) - base, -maxf(base, 0.0), MAX_LUNGE)


## Timers, guard refill, and the move under way. The subclasses call this every physics frame.
func act_step(delta: float) -> void:
	clock += delta
	invuln = maxf(invuln - delta, 0.0)
	open_t = maxf(open_t - delta, 0.0)
	if broken_t > 0.0:
		broken_t -= delta
		if broken_t <= 0.0:
			broken_t = 0.0
			guard = maxf(guard, max_guard * GUARD_AFTER_BROKEN)
	_calm += delta
	if _calm > Duel.GUARD_WAIT and broken_t <= 0.0 and not dead:
		guard = minf(max_guard, guard + Duel.GUARD_REGEN * delta)
	if act.is_empty() or dead:
		return
	act.t += delta
	var t: float = act.t
	var tg: Actor = act.target if is_instance_valid(act.target) else null
	# until the blow is committed, the lunge homes on its target
	if act.get("lunge", false) and tg and not tg.dead and t < act.track:
		_aim_lunge(tg)
	var off := Vector3.ZERO
	if not act.md.is_empty():
		off = PoseAnim.sample(act.md, minf(t, act.len) * act.speed, "move")
	var extra: float = act.extra * smoothstep(0.0, 1.0, clampf(t / act.hit, 0.0, 1.0)) if act.hit > 0.0 else 0.0
	var base: Vector3 = act.start
	if act.has("dest"):
		base = act.start.lerp(act.dest, smoothstep(0.0, 1.0, clampf(t / 0.16, 0.0, 1.0)))
	var want: Vector3 = base + Basis(Vector3.UP, act.yaw) * Vector3(-off.x, 0.0, -(off.z + extra))
	var v := (want - global_position) / maxf(delta, 0.001)
	velocity = Vector3(v.x, 0.0 if is_on_floor() else velocity.y - 9.8 * delta, v.z)
	move_and_slide()
	if act.kind == "cut":
		if tg and t < act.track:
			face_dir(flat_to(tg), delta, 22.0)
	else:
		rotation.y = lerp_angle(rotation.y, act.yaw, clampf(20.0 * delta, 0.0, 1.0))
	if not act.done and t >= act.land:
		act.done = true
		var was: Dictionary = act
		_act_hit()
		if act != was:
			return
	if t >= act.len:
		_end_act()


func _end_act() -> void:
	act = {}
	anim.stop_full()
	velocity = Vector3.ZERO


## The cut under way reaches its hit: it lands on the target if the target is still there.
func _act_hit() -> void:
	if act.kind != "cut":
		return
	var tg: Actor = act.target if is_instance_valid(act.target) else null
	var c: Dictionary = act.cut
	if tg == null or tg.dead or c.is_empty():
		return
	var to := flat_to(tg)
	if to.length() > float(act.contact) + CUT_SLACK or forward().dot(to.normalized()) < 0.3:
		return
	var o := tg.take_cut(c, self)
	on_cut_result(o, c, tg)


## What a defender sends to Duel.outcome.
func defend_state(attacker: Actor) -> Dictionary:
	var to := flat_to(attacker)
	var facing := forward().dot(to.normalized()) if to.length() > 0.01 else 1.0
	var ok := can_defend()
	return {"blocking": blocking and ok, "parry_age": clock - parry_at if ok and parry_at >= 0.0 else -1.0,
		"dodging": invuln > 0.0, "guard": guard, "facing": facing}


## A cut lands on this fighter. Returns the outcome (or "none" once dead).
func take_cut(c: Dictionary, from: Actor) -> String:
	if dead:
		return "none"
	var st := defend_state(from)
	var o := Duel.outcome(c, st)
	var zone: String = c.get("zone", "M")
	var at := zone_world(zone)
	var dir := -flat_to(from).normalized()
	_calm = 0.0
	match o:
		"parried":
			parry_at = -9.0
			if style == "Sp":
				play_act("SpBlk_M", "parry", from, {"len": 0.4})
			else:
				play_act(Moves.PARRIES.get(zone, "Par_M"), "parry", from)
			_fx("parry", at, dir)
		"blocked":
			guard -= float(c["guard"])
			_fx("clash", at, dir)
		"guard_break":
			_fx("break", at, dir)
			break_guard()
		"clean":
			var d := Duel.damage(c, armour)
			if armour > 0.0:
				armour = maxf(armour - d.y, 0.0)
				_shed_armour()
				_fx("armour", at, dir)
			hp -= d.x
			_fx("blood", at, dir)
			if hp <= 0.0:
				die(from, "Die_Back" if st["facing"] > 0.0 else "Die_Fwd")
			else:
				var z := "M" if zone == "H" else zone
				play_act(("Sp" if style == "Sp" else "") + "R_Cut_" + z, "react", from)
	return o


## The attacker hears how its cut went: a blocked blade recoils; a parried one is thrown open.
func on_cut_result(outcome: String, c: Dictionary, target: Actor) -> void:
	match outcome:
		"blocked":
			play_act(String(c["anim"]) + "_Bounce", "recoil", target)
		"parried":
			play_act(String(c["anim"]) + "_Parried", "recoil", target)
			open_t = OPEN_SECS
			guard -= Duel.PARRIED_GUARD
			_calm = 0.0
			if guard <= 0.0:
				break_guard()


## The guard runs out: staggered and open for a moment.
func break_guard() -> void:
	set_block(false)
	guard = 0.0
	parry_at = -9.0
	var secs: float = Duel.BROKEN_SECS["player" if is_player() else "enemy"]
	broken_t = secs
	var n := ("Sp" if style == "Sp" else "") + "Broken"
	var md: Dictionary = Moves.all()[n]
	play_act(n, "broken", null, {"speed": float(md["len"]) / secs})


func die(from: Actor, fall: String) -> void:
	if dead:
		return
	dead = true
	is_down = true
	hp = 0.0
	act = {}
	blocking = false
	broken_t = 0.0
	anim.upper("")
	anim.stop_full(0.1)
	anim.down(fall)
	set_collision_down()
	_drop(weapon)
	# the body meets the ground a moment after the fall starts
	var tr := get_tree()
	if tr:
		var at := global_position
		tr.create_timer(0.55).timeout.connect(func(): Game.play3d("body", at, -4.0, 0.1))
	fell.emit()


## Armour pieces come off as the armour wears down: one at 66%, another at 33%.
func _shed_armour() -> void:
	if max_armour <= 0.0:
		return
	var want := 0
	if armour <= max_armour * 0.66:
		want = 1
	if armour <= max_armour * 0.33:
		want = 2
	var parts: Array = model.get_meta("armour_parts", [])
	while parts_lost < want and parts_lost < parts.size():
		_drop(parts[parts_lost])
		parts_lost += 1


## Let go of a piece (the sword, an armour plate): it falls and lies flat on the ground.
func _drop(n: Node3D) -> void:
	if n == null or not is_instance_valid(n) or not is_inside_tree() or not model.is_ancestor_of(n):
		return
	var gt := n.global_transform
	n.get_parent().remove_child(n)
	n.name = "Dropped" + String(n.name)
	get_parent().add_child(n, true)
	n.global_transform = gt
	var along := Vector3(gt.basis.y.x, 0.0, gt.basis.y.z)
	if along.length() < 0.05:
		along = Vector3(gt.basis.z.x, 0.0, gt.basis.z.z)
	along = along.normalized() if along.length() > 0.001 else Vector3.FORWARD
	# its thin side (x) down, its length along the ground
	var lie := Basis(Vector3.UP, along, Vector3.UP.cross(along))
	var end := Transform3D(lie, Vector3(gt.origin.x, global_position.y + 0.03, gt.origin.z))
	var tw := n.create_tween()
	tw.tween_property(n, "global_transform", end, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## A zone's contact point (Moves.ZONE_PT, in this fighter's own space) in the world.
func zone_world(zone: String) -> Vector3:
	var p: Vector3 = Moves.ZONE_PT.get(zone, Moves.ZONE_PT["M"])
	return global_transform * Vector3(-p.x, p.y, -p.z)


## What a blow sounds and looks like where it lands: sparks and a ring where blades meet
## (bigger for a parry or a broken guard), a dull clack on armour, a little blood on a cut.
func _fx(what: String, at: Vector3, dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var w := get_parent() as Node3D
	match what:
		"clash":
			Fx.sparks(w, at, dir, false)
			Game.play3d("clash", at, -3.0, 0.08)
		"parry":
			Fx.sparks(w, at, dir, true)
			Game.play3d("parry", at, 0.0, 0.06)
		"break":
			Fx.sparks(w, at, dir, true)
			Game.play3d("clash", at, 2.0, 0.05)
		"armour":
			Fx.sparks(w, at, dir, false)
			Game.play3d("armour", at, -2.0, 0.1)
		"blood":
			Fx.blood(w, at, dir)
			Game.play3d("cut", at, -3.0, 0.1)
