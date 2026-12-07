class_name Player
extends Actor
## Third-person player: move, crouch, sprint, fists (jab, cross, hook, block), takedowns,
## a suppressed pistol (aim, fire, reload), interaction and health with regeneration.

signal changed

const WALK := 1.5
const JOG := 3.5
const SPRINT := 6.0
const CROUCH := 2.4
const FIGHT_MOVE := 1.8      # footwork speed with an enemy locked
const LOCK_RANGE := 6.0

var main: Node
var cam_rig: Node3D
var cam_pitch_node: Node3D
var arm: SpringArm3D
var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := -0.18
var _look_grace := 0.0
var _was_captured := false
var scripted := false
var ctl := {"move": Vector2.ZERO, "sprint": false, "walk": false, "crouch": false, "aim": false, "fire": false,
	"reload": false, "interact": false, "takedown": false, "weapon": "", "block": false, "counter": false, "dodge": false}

var weapon := "fists"
var crouched := false
var aiming := false
var mag := 12
var reserve := 24
var mag_size := 12
var suppressor := 30
var reloading := 0.0
var fire_cd := 0.0
var spread := 0.0
var act := {}                # the move being done right now (strike, counter, dodge, takedown)
var combo_hits := 0
var combo_clock := 0.0
var best_combo := 0
var _combo_spent := 0
var invuln := 0.0
var no_guns := false
var arena := false
var takedown_kind := ""
var _strike_i := 0
var _queued := false
var _td_flip := false
var _air_flip := false
var _dodge_cd := 0.0
var _fight_t := 0.0
var _fighting := false
var hurt_t := 0.0
var stamina := 100.0
var blocking := false
var visibility := 0.5
var vis_raw := 0.5
var _vis_t := 0.0
var step_dist := 0.0
var interact_t := 0.0
var shake := 0.0
var fov_kick := 0.0
var prompt := ""
var target_guard: Node = null
var stats := {"takedowns": 0, "kills": 0, "ko": 0, "spotted": 0, "shots": 0, "damage": 0.0}
var _move := Vector3.ZERO
var lock_guard: Guard = null   # the enemy the body squares up to while fighting
var footwork := false
var _presses: Array = []
var _mash_lock := 0.0
var fumbles := 0
var _shot_wait := 0.0
var last_shot_facing := 1.0      # how well the body faced the shot when it went off (dot)


func setup(lvl: Level) -> void:
	level = lvl
	collision_layer = 2
	collision_mask = 1
	setup_body("Male", "operator", ["Hair_SimpleParted", "Hair_Beard"], Color(0.2, 0.14, 0.1), true)
	max_hp = 100.0 + (40.0 if Game.has_perk("thick_skin") else 0.0)
	hp = max_hp
	if Game.has_perk("extra_mags"):
		reserve += 24
		suppressor += 15
	cam_rig = Node3D.new()
	cam_rig.top_level = true
	add_child(cam_rig)
	cam_pitch_node = Node3D.new()
	cam_rig.add_child(cam_pitch_node)
	arm = SpringArm3D.new()
	arm.spring_length = 3.1
	arm.collision_mask = 1
	arm.margin = 0.15
	var sph := SphereShape3D.new()
	sph.radius = 0.2
	arm.shape = sph
	cam_pitch_node.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 70
	cam.near = 0.05
	cam.far = 400
	arm.add_child(cam)
	arm.add_excluded_object(get_rid())
	_weapon_visuals()


func _unhandled_input(e: InputEvent) -> void:
	if scripted or is_down:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(e.relative)


## Mouse look. Browsers can report one huge jump right after the pointer locks, so the
## first moment after capture is ignored, and so is any single event that is a spike.
func look(rel: Vector2) -> void:
	if _look_grace > 0.0 or rel.length() > 250.0:
		return
	var s := 0.0022 * (0.6 if aiming else 1.0)
	cam_yaw -= rel.x * s
	cam_pitch = clampf(cam_pitch - rel.y * s, -1.2, 0.75)


func _read_input() -> void:
	if scripted:
		return
	var v := Input.get_vector("left", "right", "back", "fwd")
	ctl.move = v
	ctl.sprint = Input.is_action_pressed("sprint")
	ctl.walk = Input.is_action_pressed("walk")
	ctl.crouch = Input.is_action_just_pressed("crouch")
	ctl.aim = Input.is_action_pressed("aim")
	ctl.fire = Input.is_action_just_pressed("fire")
	ctl.reload = Input.is_action_just_pressed("reload")
	ctl.interact = Input.is_action_pressed("interact")
	ctl.takedown = Input.is_action_just_pressed("takedown")
	ctl.counter = Input.is_action_just_pressed("aim")
	ctl.dodge = Input.is_action_just_pressed("jump")
	ctl.weapon = ""
	if Input.is_action_just_pressed("fists"):
		ctl.weapon = "fists"
	elif Input.is_action_just_pressed("pistol"):
		ctl.weapon = "pistol"
	elif Input.is_action_just_pressed("swap"):
		ctl.weapon = "pistol" if weapon == "fists" else "fists"


func _physics_process(delta: float) -> void:
	if level == null:
		return
	_read_input()
	_vis_t -= delta
	if _vis_t <= 0.0:
		_vis_t = 0.15
		vis_raw = level.light_at(global_position + Vector3(0, 1.0 if not crouched else 0.6, 0))
	_update_visibility()
	if is_down:
		velocity = Vector3.ZERO
		_camera(delta)
		return
	_timers(delta)
	if no_guns and ctl.weapon == "pistol":
		ctl.weapon = ""
	if ctl.weapon != "" and ctl.weapon != weapon and act.is_empty():
		weapon = ctl.weapon
		reloading = 0.0
		_weapon_visuals()
		changed.emit()
	if ctl.crouch and act.is_empty():
		crouched = not crouched
		_set_crouch(crouched)
	aiming = ctl.aim and weapon == "pistol" and act.is_empty()
	blocking = ctl.aim and weapon == "fists" and (act.is_empty() or act.kind == "block") and stamina > 5.0
	if act.is_empty():
		_movement(delta)
	else:
		_act_step(delta)
	_combat(delta)
	_interact(delta)
	_animate()
	_camera(delta)
	level.follow_rain(global_position, cam.global_position)


func _timers(delta: float) -> void:
	fire_cd -= delta
	invuln -= delta
	_dodge_cd -= delta
	_mash_lock -= delta
	combo_clock -= delta
	if combo_clock <= 0.0 and combo_hits > 0:
		combo_hits = 0
		_combo_spent = 0
	spread = maxf(0.0, spread - delta * 3.0)
	hurt_t += delta
	if hurt_t > 4.0 and hp < max_hp:
		hp = minf(max_hp, hp + 10.0 * delta)
		changed.emit()
	stamina = minf(100.0, stamina + (8.0 if blocking else 25.0) * delta)
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			var need := mag_size - mag
			var take := mini(need, reserve)
			mag += take
			reserve -= take
			changed.emit()


func _update_visibility() -> void:
	var v := vis_raw
	if Game.has_perk("shadow") and v < 0.5:
		v *= 0.7
	var speed := Vector2(velocity.x, velocity.z).length()
	var m := 1.0
	if crouched:
		m *= 0.62
	if speed > 4.5:
		m *= 1.3
	elif speed < 0.3:
		m *= 0.85
	visibility = clampf(v * m, 0.02, 1.0)


func _set_crouch(on: bool) -> void:
	var cap: CapsuleShape3D = col.shape
	cap.height = 1.25 if on else 1.8
	col.position.y = cap.height / 2


func _movement(delta: float) -> void:
	var basis_y := Basis(Vector3.UP, cam_yaw)
	var dir := basis_y * Vector3(ctl.move.x, 0, -ctl.move.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var speed := JOG
	if crouched and ctl.sprint and ctl.move.length() > 0.3:
		crouched = false
		_set_crouch(false)
	var sprinting: bool = ctl.sprint and ctl.move.length() > 0.3
	lock_guard = _lock_target() if _fighting and weapon == "fists" and not crouched and not sprinting else null
	footwork = lock_guard != null
	if crouched:
		speed = CROUCH * (1.2 if Game.has_perk("soft_steps") else 1.0)
	elif footwork:
		speed = FIGHT_MOVE * (0.6 if blocking else 1.0)
	elif ctl.walk or aiming or blocking or _aim_hold():
		speed = WALK if not (aiming or _aim_hold()) else 2.0
	elif ctl.sprint and ctl.move.length() > 0.3:
		speed = SPRINT
	var target := dir * speed
	var accel := 14.0 if target.length() > velocity.length() else 18.0
	_move = _move.move_toward(target, accel * delta)
	velocity.x = _move.x
	velocity.z = _move.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	var hs := Vector2(velocity.x, velocity.z).length()
	# where the body faces
	var aim_dir := -Basis(Vector3.UP, cam_yaw).z
	if footwork:
		face_dir(_flat_to(lock_guard), delta, 12.0)
	elif _shot_wait > 0.0:
		face_dir(aim_dir, delta, 25.0)
	elif aiming or blocking or _aim_hold():
		face_dir(aim_dir, delta, 14.0)
	elif hs > 0.2:
		face_dir(Vector3(velocity.x, 0, velocity.z), delta, 10.0)
	# footsteps and the noise they make
	step_dist += hs * delta
	var stride := 0.75 if hs < 2.5 else (1.05 if hs < 5.0 else 1.5)
	if step_dist > stride:
		step_dist = 0.0
		var radius := 1.8
		if crouched:
			radius = 0.6
		elif hs > 5.0:
			radius = 11.0
		elif hs > 2.5:
			radius = 5.5
		if Game.has_perk("soft_steps"):
			radius *= 0.5
		Game.make_noise(global_position, radius, "step")
		Game.play3d("step%d" % (randi() % 3 + 1), global_position, -14.0 if crouched else (-4.0 if hs > 5.0 else -9.0), 0.12, 25.0)


func _animate() -> void:
	if not act.is_empty():
		anim.footwork(Vector2.ZERO)
		anim.upper("Fight_Guard" if act.kind == "block" else "")
		relax_twist()
		return
	var hs := Vector2(velocity.x, velocity.z).length()
	if footwork and hs < 4.8:
		# squared up: footwork in the direction of travel, relative to where the body faces
		var v := Vector3(velocity.x, 0, velocity.z)
		anim.footwork(Vector2(v.dot(forward().cross(Vector3.UP)), v.dot(forward())))
		anim.upper("Fight_Guard" if blocking else "")
		relax_twist()
		return
	var name := "Idle"
	var speed := 1.0
	if crouched:
		name = "Crouch_Fwd" if hs > 0.2 else "Crouch_Idle"
		speed = clampf(hs / 1.4, 0.6, 1.9)
	elif hs > 4.8:
		name = "Sprint"
		speed = hs / 6.0
	elif hs > 2.2:
		name = "Jog_Fwd"
		speed = hs / 3.5
	elif hs > 0.2:
		name = "Walk"
		speed = clampf(hs / 1.5, 0.7, 1.6)
	# running backwards while facing the aim: play the walk in reverse
	if hs > 0.2 and (aiming or blocking):
		var vd := Vector3(velocity.x, 0, velocity.z).normalized()
		if vd.dot(forward()) < -0.3:
			speed = -speed
	anim.loco(name, speed)
	if aiming or _shot_wait > 0.0 or (weapon == "pistol" and (fire_cd > -0.6 or reloading > 0.0)):
		anim.upper("Pistol_Aim_Neutral" if reloading <= 0.0 else "Pistol_Idle")
	elif blocking:
		anim.upper("Fight_Guard")
	else:
		anim.upper("")
	if aiming or blocking or _shot_wait > 0.0 or _aim_hold():
		aim_toward(_aim_vector(), 1.2)
	else:
		# look where the camera looks, head mostly
		twist.yaw = lerpf(twist.yaw, 0.0, 0.2)
		twist.pitch = lerpf(twist.pitch, 0.0, 0.2)


func _aim_vector() -> Vector3:
	return -cam.global_transform.basis.z


## Just fired from the hip: keep facing and pointing where the shots go for a moment.
func _aim_hold() -> bool:
	return weapon == "pistol" and fire_cd > -0.6


## The body (and so the gun) points along the camera's aim, near enough to fire.
func _facing_aim() -> bool:
	var a := -Basis(Vector3.UP, cam_yaw).z
	return forward().dot(a) > cos(0.35)


func _camera(delta: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if captured and not _was_captured:
		_look_grace = 0.2
	_was_captured = captured
	_look_grace = maxf(_look_grace - delta, 0.0)
	var height := 1.62 if not crouched else 1.15
	var target := global_position + Vector3(0, height, 0)
	cam_rig.global_position = cam_rig.global_position.lerp(target, clampf(18.0 * delta, 0, 1)) if cam_rig.global_position.distance_to(target) < 3.0 else target
	cam_rig.rotation = Vector3(0, cam_yaw, 0)
	cam_pitch_node.rotation = Vector3(cam_pitch, 0, 0)
	var shoulder := 0.55 if aiming else 0.42
	var length := 1.35 if aiming else (2.4 if crouched else 3.1)
	arm.position = arm.position.lerp(Vector3(shoulder, 0.08, 0), clampf(10.0 * delta, 0, 1))
	arm.spring_length = lerpf(arm.spring_length, length, clampf(10.0 * delta, 0, 1))
	var fov := (52.0 if aiming else 70.0) + fov_kick
	cam.fov = lerpf(cam.fov, fov, clampf(12.0 * delta, 0, 1))
	fov_kick = lerpf(fov_kick, 0.0, clampf(6.0 * delta, 0, 1))
	shake = maxf(0.0, shake - delta * 2.5)
	cam.h_offset = randf_range(-1, 1) * shake * 0.08
	cam.v_offset = randf_range(-1, 1) * shake * 0.08


func _weapon_visuals() -> void:
	gun.visible = weapon == "pistol"
	holster.visible = true


# ---------------------------------------------------------------- combat
## Freeflow fighting. A strike picks the enemy you push toward (or the one the camera faces),
## closes the gap and lands. Hits build a combo. Read a wind-up and press RMB to counter,
## hold RMB to block, Space to dodge. F does the takedown that fits the moment.

## Each strike says how the one it lands on reacts: a jab snaps the head back, a cross or a
## hook knocks it sideways, an uppercut lifts it, a kick folds the body, a roundhouse sends it
## stumbling.
## next: the earliest the following strike may cut in (the blow has landed and the limb is
## on its way back, so the blend between them stays smooth).
const STRIKES := [
	{"anim": "F_Jab", "hit": 0.12, "next": 0.2, "len": 0.46, "dmg": 12.0, "contact": 0.95, "react": "R_Face"},
	{"anim": "F_Cross", "hit": 0.16, "next": 0.25, "len": 0.52, "dmg": 17.0, "contact": 0.92, "react": "R_HeadR"},
	{"anim": "F_HookL", "hit": 0.19, "next": 0.34, "len": 0.56, "dmg": 22.0, "contact": 0.7, "react": "R_HeadL"},
	{"anim": "F_Uppercut", "hit": 0.3, "next": 0.4, "len": 0.56, "dmg": 26.0, "contact": 0.8, "heavy": true, "react": "R_Uppercut"},
	{"anim": "F_FrontKick", "hit": 0.32, "next": 0.44, "len": 0.62, "dmg": 24.0, "contact": 1.1, "heavy": true, "react": "R_Body"},
	{"anim": "F_Roundhouse", "hit": 0.33, "next": 0.5, "len": 0.72, "dmg": 30.0, "contact": 1.05, "heavy": true, "react": "R_Stagger"},
]
## Mashing: this many presses inside MASH_SECS throws the rhythm off. The strike under way
## does not chain, the combo is lost, and there is a short stumble before the next one.
const MASH_PRESSES := 5
const MASH_SECS := 0.7
const CHAIN := [0, 1, 2, 3, 0, 1, 4, 2, 5]
const REACH := 5.0
const COMBO_TAKEDOWN := 5
const TAKEDOWNS := {
	"slam": {"anim": "T_Slam", "victim": "V_Slam", "hit": 1.36, "len": 2.1},
	"backbreaker": {"anim": "T_Backbreaker", "victim": "V_Backbreaker", "hit": 1.05, "len": 2.3},
	"ko": {"anim": "T_KOPunch", "hit": 0.46, "len": 1.05, "contact": 0.9, "fall": "Hit_Knockback", "push": 0.9},
	"whip": {"anim": "T_PistolWhip", "hit": 0.42, "len": 0.9, "contact": 0.85, "fall": "Death01", "push": 0.0},
	"flykick": {"anim": "T_FlyKick", "hit": 0.34, "len": 1.0, "contact": 1.05, "fall": "Hit_Knockback", "push": 1.8},
	"superman": {"anim": "T_Superman", "hit": 0.31, "len": 0.95, "contact": 1.05, "fall": "Hit_Knockback", "push": 1.3},
}


func _combat(delta: float) -> void:
	_fight_t -= delta
	if _fight_t <= 0.0:
		_fight_t = 0.25
		_fighting = weapon == "fists" and _enemy_near(9.0)
	target_guard = _takedown_target()
	var fists := weapon == "fists"
	if not act.is_empty():
		var k: String = act.kind
		var shaken: bool = k in ["hurt", "block"] and act.t > 0.12
		if fists and ctl.get("counter", false) and (k in ["strike", "dodge"] or shaken):
			var c := _counter_target()
			if c:
				_counter(c)
				return
		if ctl.get("dodge", false) and shaken and _dodge_cd <= 0.0 and stamina > 10.0:
			_dodge()
			return
		if fists and ctl.fire and k == "strike":
			_press()
			_queued = true
		return
	if ctl.get("dodge", false) and _dodge_cd <= 0.0 and stamina > 10.0:
		_dodge()
		return
	if ctl.takedown and target_guard:
		_do_takedown(target_guard, takedown_kind)
		return
	if fists and ctl.get("counter", false):
		var c := _counter_target()
		if c:
			_counter(c)
			return
	if weapon == "pistol":
		if ctl.reload and reloading <= 0.0 and mag < mag_size and reserve > 0:
			_start_reload()
		if ctl.fire and reloading <= 0.0 and fire_cd <= 0.0:
			if mag <= 0:
				Game.play3d("empty", global_position, -6.0)
				fire_cd = 0.25
				if reserve > 0:
					_start_reload()
			else:
				_shot_wait = 0.3
		# the body turns to the aim first, so the gun and the shot always agree
		if _shot_wait > 0.0:
			_shot_wait -= delta
			if reloading > 0.0 or mag <= 0:
				_shot_wait = 0.0
			elif _facing_aim() or _shot_wait <= 0.0:
				_shot_wait = 0.0
				_fire()
	elif ctl.fire and stamina > 6.0 and _mash_lock <= 0.0:
		_press()
		_strike(_pick_target())


func _start_reload() -> void:
	reloading = 1.9 * (0.65 if Game.has_perk("fast_reload") else 1.0)
	anim.upper_once("Pistol_Reload")
	Game.play3d("reload", global_position, -8.0, 0.02)
	changed.emit()


func _fire() -> void:
	last_shot_facing = forward().dot(-Basis(Vector3.UP, cam_yaw).z)
	mag -= 1
	stats.shots += 1
	fire_cd = 0.2
	var steady := 0.6 if Game.has_perk("steady") else 1.0
	var sp := (0.004 if aiming else 0.035) + spread
	if crouched:
		sp *= 0.7
	sp *= steady
	var origin := cam.global_position
	var dir := _aim_vector()
	dir = (dir + Vector3(randf_range(-sp, sp), randf_range(-sp, sp), randf_range(-sp, sp))).normalized()
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 120.0, 1 | 4)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var aim_point: Vector3 = hit.position if not hit.is_empty() else origin + dir * 120.0
	# the bullet leaves the muzzle; check nothing is in the way of the muzzle itself
	var mpos := muzzle.global_position
	var q2 := PhysicsRayQueryParameters3D.create(mpos, aim_point + (aim_point - mpos).normalized() * 0.2, 1 | 4)
	q2.exclude = [get_rid()]
	var hit2 := space.intersect_ray(q2)
	if not hit2.is_empty():
		hit = hit2
		aim_point = hit2.position
	var loud := suppressor <= 0
	if not loud:
		suppressor -= 1
	Fx.muzzle_flash(get_parent(), muzzle, loud)
	Fx.tracer(get_parent(), mpos, aim_point)
	Game.play3d("shot" if loud else "shot_sup", mpos, 2.0 if loud else -6.0, 0.05, 90.0 if loud else 25.0)
	Game.make_noise(global_position, 45.0 if loud else 6.5, "shot" if loud else "shot_quiet")
	anim.upper_once("Pistol_Shoot")
	spread = minf(spread + 0.025 * steady, 0.08)
	cam_pitch = clampf(cam_pitch + 0.012 * steady, -1.2, 0.75)
	shake = 0.25 if loud else 0.12
	if not hit.is_empty():
		var c = hit.collider
		if c is Guard:
			var hc: Vector3 = c.head_pos() - Vector3(0, 0.03, 0)
			var o := mpos
			var dd := (aim_point - o).normalized()
			var closest := o + dd * maxf(0.0, (hc - o).dot(dd))
			var head := closest.distance_to(hc) < 0.15
			c.take_bullet(head, self, dir)
			Fx.burst(get_parent(), aim_point, -dir, true)
			if head:
				Game.slowmo(0.25, 0.35)
				fov_kick = -6.0
		else:
			Fx.burst(get_parent(), aim_point, hit.normal, false)
			Game.make_noise(aim_point, 4.0, "impact")
	changed.emit()


func in_takedown() -> bool:
	return act.get("kind", "") in ["takedown", "paired"]


func combo_ready() -> bool:
	return combo_hits - _combo_spent >= COMBO_TAKEDOWN


## Counts presses; too many too fast marks the strike under way as a fumble.
func _press() -> void:
	_presses.append(Game.clock)
	while not _presses.is_empty() and Game.clock - _presses[0] > MASH_SECS:
		_presses.pop_front()
	if _presses.size() >= MASH_PRESSES and act.get("kind", "") == "strike":
		act.fumble = true


## Who the body squares up to: close, alert, and near where the camera looks. Sticky, so the
## lock does not flick between two enemies at the same distance.
func _lock_target() -> Guard:
	var cf := -Basis(Vector3.UP, cam_yaw).z
	var best: Guard = null
	var bs := 1e9
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down or (g.state != Guard.ALERT and not g.brawl):
			continue
		var to := _flat_to(g)
		var d := to.length()
		if d > LOCK_RANGE or d < 0.01:
			continue
		var score := d + cf.angle_to(to / d) * 1.5 - (1.0 if g == lock_guard else 0.0)
		if score < bs:
			bs = score
			best = g
	return best


func _enemy_near(r: float) -> bool:
	if arena:
		return true
	for g in get_tree().get_nodes_in_group("guards"):
		if not g.is_down and g.state == Guard.ALERT and g.global_position.distance_to(global_position) < r:
			return true
	return false


func _flat_to(n: Node3D) -> Vector3:
	var to := n.global_position - global_position
	to.y = 0
	return to


## Where the player is pushing, or where the camera looks.
func _input_dir() -> Vector3:
	var m: Vector2 = ctl.move
	if m.length() > 0.3:
		return (Basis(Vector3.UP, cam_yaw) * Vector3(m.x, 0, -m.y)).normalized()
	return -Basis(Vector3.UP, cam_yaw).z


func _clear_line(g: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.2, 0), g.global_position + Vector3(0, 1.2, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## The enemy a strike goes to: close, and in the direction you push.
func _pick_target() -> Guard:
	var want := _input_dir()
	var best: Guard = null
	var bs := 1e9
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down:
			continue
		var to := _flat_to(g)
		var d := to.length()
		if d > REACH or d < 0.01:
			continue
		var ang := want.angle_to(to / d)
		if ang > 1.25 and d > 1.6:
			continue
		if d > 1.6 and not _clear_line(g):
			continue
		var score := d + ang * 2.2
		if score < bs:
			bs = score
			best = g
	return best


func _counter_target() -> Guard:
	var best: Guard = null
	var bd := 3.2
	for g in get_tree().get_nodes_in_group("guards"):
		if not g.counterable():
			continue
		var d := _flat_to(g).length()
		if d < bd:
			bd = d
			best = g
	return best


## Start a move. The root follows the move's own "move" channel plus a lunge that puts the
## blow on the target at the hit time.
func _begin(anim_name: String, kind: String, g: Guard, hit: float, len: float, contact := 1.0, speed := 1.0) -> void:
	var md: Dictionary = Moves.all().get(anim_name, {})
	var yaw := rotation.y
	if g:
		var to := _flat_to(g)
		if to.length() > 0.01:
			yaw = atan2(-to.x, -to.z)
	# a target well off to the side gets a quick turn now; a small one is steered smoothly
	if absf(angle_difference(rotation.y, yaw)) > 1.0:
		rotation.y = lerp_angle(rotation.y, yaw, 0.6)
	act = {"name": anim_name, "kind": kind, "target": g, "t": 0.0, "hit": hit, "len": len, "contact": contact,
		"speed": speed, "yaw": yaw, "start": global_position, "extra": 0.0, "done": false, "md": md}
	if g and kind != "paired":
		var base := PoseAnim.sample(md, hit * speed, "move").z if not md.is_empty() else 0.0
		act.extra = clampf(_flat_to(g).length() - contact - base, -0.4, REACH)
	_move = Vector3.ZERO
	anim.full_once(anim_name, speed)


func _act_step(delta: float) -> void:
	act.t += delta
	var t: float = act.t
	var g = act.target
	if g != null and not is_instance_valid(g):
		g = null
	var want: Vector3 = act.start
	if act.kind == "dodge":
		var u := clampf(t / 0.5, 0.0, 1.0)
		want = act.start + act.dir * 3.0 * (1.0 - (1.0 - u) * (1.0 - u))
	elif act.kind == "paired":
		# a quick step in behind them, then stand still for the rest of the move
		want = act.start.lerp(act.dest, smoothstep(0.0, 1.0, clampf(t / 0.16, 0.0, 1.0))) if t <= 0.2 else global_position
	else:
		var off := Vector3.ZERO
		if not act.md.is_empty():
			off = PoseAnim.sample(act.md, t * act.speed, "move")
		var extra: float = act.extra * smoothstep(0.0, 1.0, clampf(t / act.hit, 0.0, 1.0)) if act.hit > 0.0 else 0.0
		want = act.start + Basis(Vector3.UP, act.yaw) * Vector3(-off.x, 0, -(off.z + extra))
	var v := (want - global_position) / maxf(delta, 0.001)
	velocity = Vector3(v.x, 0.0 if is_on_floor() else velocity.y - 9.8 * delta, v.z)
	move_and_slide()
	if act.kind == "paired":
		rotation.y = act.yaw
	elif act.kind in ["hurt", "block"]:
		rotation.y = lerp_angle(rotation.y, act.yaw, clampf(20.0 * delta, 0.0, 1.0))
	elif g and t < act.hit:
		face_dir(_flat_to(g), delta, 22.0)
	if act.hit > 0.0 and t >= act.hit and not act.done:
		act.done = true
		_act_hit()
	if act.is_empty():
		return
	# the next strike cuts in as soon as this one has landed
	if act.kind == "strike" and act.done and _queued and not act.get("fumble", false) and t >= act.get("next", act.hit + 0.08):
		_queued = false
		act = {}
		_strike(_pick_target())
		return
	if t >= act.len:
		_end_act()


func _end_act() -> void:
	if act.get("fumble", false):
		# lost the rhythm: the combo goes and there is a beat before the next strike
		fumbles += 1
		_mash_lock = 0.35
		combo_hits = 0
		_combo_spent = 0
		combo_clock = 0.0
		_presses.clear()
		changed.emit()
	act = {}
	_queued = false
	anim.stop_full()
	velocity = Vector3.ZERO


func _strike(g: Guard) -> void:
	if combo_clock <= 0.0:
		_strike_i = 0
	var s: Dictionary = STRIKES[CHAIN[_strike_i % CHAIN.size()]]
	if g and _flat_to(g).length() > 2.8:
		s = STRIKES[4 if _strike_i % 2 == 0 else 5]   # a long gap is covered with a kick
	_strike_i += 1
	stamina -= 6.0
	_begin(s.anim, "strike", g, s.hit, s.len, s.get("contact", 1.0), s.get("speed", 1.0))
	act.dmg = s.dmg
	act.heavy = s.get("heavy", false)
	act.react = s.get("react", "R_Face")
	act.next = s.get("next", s.hit + 0.08)
	Game.play3d("whoosh", global_position + Vector3(0, 1.4, 0), -12.0, 0.15)


func _counter(g: Guard) -> void:
	g.countered()
	_begin("F_Counter", "counter", g, 0.3, 0.6, 0.85)
	act.dmg = 30.0
	act.heavy = true
	act.react = "R_HeadR"
	invuln = 0.5
	Game.play3d("punch", chest_pos(), -10.0, 0.1)


func _dodge() -> void:
	var dir := _input_dir() if ctl.move.length() > 0.3 else -forward()
	var yaw := atan2(-dir.x, -dir.z)
	rotation.y = yaw
	act = {"name": "Roll", "kind": "dodge", "target": null, "t": 0.0, "hit": -1.0, "len": 0.62, "yaw": yaw,
		"start": global_position, "dir": dir, "done": true, "md": {}}
	anim.full_once("Roll", 1.7)
	invuln = 0.5
	_dodge_cd = 0.3
	stamina -= 10.0
	Game.play3d("whoosh", global_position + Vector3(0, 0.6, 0), -14.0, 0.15)


func _act_hit() -> void:
	var g = act.target
	if g != null and not is_instance_valid(g):
		g = null
	match act.kind:
		"strike", "counter":
			if g == null or g.is_down:
				g = _nearest_in_front(1.9)
			if g == null or _flat_to(g).length() > act.contact + 0.75:
				return
			var dmg: float = act.dmg * (1.4 if Game.has_perk("iron_fists") else 1.0)
			var react: String = act.get("react", "R_Face")
			g.take_punch(dmg, self, act.heavy, react)
			var at: Vector3 = g.chest_pos() if react == "R_Body" else g.head_pos() - Vector3(0, 0.08, 0)
			Fx.impact(get_parent(), at, _flat_to(g).normalized(), act.heavy)
			combo_hits += 1
			combo_clock = 2.5
			best_combo = maxi(best_combo, combo_hits)
			Game.play3d("punch_heavy" if act.heavy else "punch", g.chest_pos(), 0.0, 0.1)
			Game.make_noise(global_position, 9.0, "fight")
			shake = 0.32 if act.heavy else 0.18
			_hit_stop(0.06 if act.heavy else 0.045)
			changed.emit()
		"takedown":
			if g and not g.is_down:
				g.knocked_out_by(self, act.fall, act.push)
			_takedown_fx(g)
		"paired":
			_takedown_fx(g)


func _nearest_in_front(reach: float) -> Guard:
	var best: Guard = null
	var bd := reach
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down:
			continue
		var to := _flat_to(g)
		var d := to.length()
		if d < bd and d > 0.01 and forward().dot(to / d) > 0.3:
			bd = d
			best = g
	return best


## A tiny freeze on contact that sells the impact.
func _hit_stop(secs: float) -> void:
	if Game.test_mode:
		return
	Engine.time_scale = 0.05
	get_tree().create_timer(secs, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


func _takedown_fx(g) -> void:
	var at: Vector3 = g.head_pos() if g else global_position + Vector3(0, 1.5, 0)
	Game.play3d("takedown", at, 0.0, 0.05)
	Game.play3d("punch_heavy", at, 2.0, 0.05)
	Game.make_noise(global_position, 2.5, "takedown")
	Game.slowmo(0.3, 0.4)
	fov_kick = -9.0
	shake = 0.4
	if main:
		main.flash(0.2)


## Who F would take down right now, and how (takedown_kind):
## air (sprinting at them), behind (unaware, from behind), front (dazed, or a 5-hit combo),
## whip (any of those with the pistol out).
func _takedown_target() -> Guard:
	takedown_kind = ""
	if not act.is_empty():
		return null
	var hs := Vector2(velocity.x, velocity.z).length()
	var guards := get_tree().get_nodes_in_group("guards")
	if hs > 4.8 and weapon == "fists" and not crouched:
		var best: Guard = null
		var bd := 4.8
		for g in guards:
			if g.is_down:
				continue
			var to := _flat_to(g)
			var d := to.length()
			if d < bd and d > 0.5 and forward().dot(to / d) > 0.8 and _clear_line(g):
				bd = d
				best = g
		if best:
			takedown_kind = "air"
			return best
	var reach := 2.6 if Game.has_perk("quick_hands") else 2.1
	var side := -0.1 if Game.has_perk("quick_hands") else 0.25
	var pick: Guard = null
	var kind := ""
	var bd2 := 99.0
	for g in guards:
		if g.is_down:
			continue
		var to: Vector3 = global_position - g.global_position
		to.y = 0
		var d := to.length()
		var k := ""
		# from behind: an unaware guard, or in the arena anyone who turns their back
		if d <= reach and g.forward().dot(to.normalized()) < -side and (g.state != Guard.ALERT or g.brawl) and g.swing_t < 0.0:
			k = "behind"
		elif d <= reach + 0.4 and g.dazed_t > 0.0:
			k = "front"
		elif d <= 3.5 and combo_ready():
			k = "front"
		if k == "":
			continue
		# from behind beats the rest; then the closest
		var score := d - (10.0 if k == "behind" else 0.0)
		if score < bd2:
			bd2 = score
			pick = g
			kind = k
	if pick and weapon == "pistol":
		kind = "whip"
	takedown_kind = kind
	return pick


func _do_takedown(g: Guard, kind: String) -> void:
	stats.takedowns += 1
	_queued = false
	var key := "ko"
	match kind:
		"air":
			key = "superman" if _air_flip else "flykick"
			_air_flip = not _air_flip
		"behind":
			key = "backbreaker" if _td_flip else "slam"
			_td_flip = not _td_flip
		"whip":
			key = "whip"
	if kind == "front" and g.dazed_t <= 0.0:
		_combo_spent = combo_hits
	var td: Dictionary = TAKEDOWNS[key]
	if td.has("victim"):
		# stand right behind them, facing the way they face; both play their half
		var dest := g.global_position - g.forward() * 0.45
		dest.y = global_position.y
		act = {"name": td.anim, "kind": "paired", "target": g, "t": 0.0, "hit": td.hit, "len": td.len,
			"yaw": g.rotation.y, "start": global_position, "dest": dest, "done": false, "md": {}}
		rotation.y = g.rotation.y
		g.paired_down(self, td.victim, dest, g.rotation.y)
		anim.full_once(td.anim)
	else:
		g.held(td.hit + 0.2)
		_begin(td.anim, "takedown", g, td.hit, td.len, td.contact)
		act.fall = td.fall
		act.push = td.push
	invuln = 0.4
	Game.play3d("whoosh", global_position + Vector3(0, 1.3, 0), -10.0, 0.1)
	changed.emit()


## react: the reaction a melee blow plays (R_Face, R_HeadR, ...). Bullets only flinch.
func take_hit(dmg: float, from: Vector3, melee: bool, react := "R_Face") -> void:
	if is_down:
		return
	if melee and invuln > 0.0:
		return
	if melee and blocking:
		dmg *= 0.2
		stamina -= 18.0
		Game.play3d("punch", chest_pos(), -6.0)
		_hurt("R_Block", from, "block")
		if Game.has_perk("counter"):
			for g in get_tree().get_nodes_in_group("guards"):
				if not g.is_down and g.global_position.distance_to(global_position) < 2.2:
					g.stagger(0.9)
	else:
		Game.play3d("hurt", chest_pos(), -2.0)
		combo_hits = 0
		_combo_spent = 0
		combo_clock = 0.0
		if melee:
			_hurt(react, from, "hurt")
			Fx.impact(get_parent(), head_pos() - Vector3(0, 0.08, 0), (global_position - from).normalized(), dmg > 14.0)
	hp -= dmg
	stats.damage += dmg
	hurt_t = 0.0
	shake = maxf(shake, 0.3)
	if main:
		main.hurt_flash(clampf(dmg / 30.0, 0.15, 0.6), from)
	if hp <= 0.0:
		hp = 0.0
		is_down = true
		act = {}
		anim.stop_full()
		anim.down("Death01")
		set_collision_down()
		if main:
			main.player_died()
	changed.emit()


## Knocked back by a blow: the reaction plays with its push, away from where it came from.
## A strike or a counter under way is lost; a takedown or a roll carries on.
func _hurt(name: String, from: Vector3, kind: String) -> void:
	if in_takedown() or act.get("kind", "") == "dodge":
		return
	var md: Dictionary = Moves.all().get(name, {})
	if md.is_empty():
		return
	var to := from - global_position
	to.y = 0
	var yaw := atan2(-to.x, -to.z) if to.length() > 0.01 else rotation.y
	act = {"name": name, "kind": kind, "target": null, "t": 0.0, "hit": -1.0, "len": md.len, "yaw": yaw,
		"start": global_position, "extra": 0.0, "done": true, "md": md, "speed": 1.0}
	_queued = false
	_move = Vector3.ZERO
	anim.full_once(name, 1.0, 0.03)


# ---------------------------------------------------------------- interaction

func _interact(delta: float) -> void:
	prompt = ""
	if target_guard:
		prompt = "F  " + {"air": "Superman punch" if _air_flip else "Flying kick", "whip": "Pistol whip",
			"front": "Knockout", "behind": "Takedown"}.get(takedown_kind, "Takedown")
	var held: bool = ctl.interact
	# loot ammo from a downed guard
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down and not g.looted and not g.brawl and g.body_pos().distance_to(global_position) < 1.6:
			prompt = "E  Take ammo"
			if held:
				g.looted = true
				reserve += 6
				Game.play2d("pickup", -6.0)
				changed.emit()
			return
	if main == null:
		return
	if not main.has_ledger and global_position.distance_to(level.objective_pos) < 1.6:
		prompt = "Hold E  Copy the ledger"
		if held:
			interact_t += delta
			prompt = "Copying  %d%%" % int(interact_t / 2.0 * 100)
			if interact_t >= 2.0:
				main.got_ledger()
		else:
			interact_t = 0.0
		return
	interact_t = 0.0
	if main.has_ledger and Vector2(global_position.x - level.exit_pos.x, global_position.z - level.exit_pos.z).length() < 2.6:
		prompt = "E  Leave on the boat"
		if held:
			main.extract()
