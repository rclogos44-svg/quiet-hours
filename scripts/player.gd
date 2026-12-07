class_name Player
extends Actor
## Third-person player: move, crouch, sprint, fists (jab, cross, hook, block), takedowns,
## a suppressed pistol (aim, fire, reload), interaction and health with regeneration.

signal changed

const WALK := 1.5
const JOG := 3.5
const SPRINT := 6.0
const CROUCH := 1.6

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
	"reload": false, "interact": false, "takedown": false, "weapon": "", "block": false}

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
var combo := 0
var combo_t := 0.0
var punch_t := 0.0
var punch_hit_at := 0.0
var punch_kind := ""
var hurt_t := 0.0
var stamina := 100.0
var blocking := false
var visibility := 0.5
var vis_raw := 0.5
var _vis_t := 0.0
var step_dist := 0.0
var takedown_t := 0.0
var interact_t := 0.0
var shake := 0.0
var fov_kick := 0.0
var prompt := ""
var target_guard: Node = null
var stats := {"takedowns": 0, "kills": 0, "ko": 0, "spotted": 0, "shots": 0, "damage": 0.0}
var _move := Vector3.ZERO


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
	if ctl.weapon != "" and ctl.weapon != weapon and takedown_t <= 0.0:
		weapon = ctl.weapon
		reloading = 0.0
		_weapon_visuals()
		changed.emit()
	if ctl.crouch:
		crouched = not crouched
		_set_crouch(crouched)
	aiming = ctl.aim and weapon == "pistol" and takedown_t <= 0.0
	blocking = ctl.aim and weapon == "fists" and takedown_t <= 0.0 and punch_t <= 0.0 and stamina > 5.0
	_movement(delta)
	_combat(delta)
	_interact(delta)
	_animate()
	_camera(delta)
	level.follow_rain(global_position, cam.global_position)


func _timers(delta: float) -> void:
	fire_cd -= delta
	combo_t -= delta
	takedown_t -= delta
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
	if punch_t > 0.0:
		punch_t -= delta
		if punch_hit_at > 0.0 and punch_t <= punch_hit_at:
			punch_hit_at = 0.0
			_punch_connect()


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
	if crouched:
		speed = CROUCH * (1.2 if Game.has_perk("soft_steps") else 1.0)
	elif ctl.walk or aiming or blocking:
		speed = WALK if not aiming else 2.0
	elif ctl.sprint and ctl.move.length() > 0.3:
		speed = SPRINT
	if takedown_t > 0.0 or (anim.full_busy > 0.0 and punch_t > 0.0 and punch_kind == "hook"):
		speed = 0.0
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
	if aiming or blocking or punch_t > 0.0:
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
	var hs := Vector2(velocity.x, velocity.z).length()
	var name := "Idle"
	var speed := 1.0
	if crouched:
		name = "Crouch_Fwd" if hs > 0.2 else "Crouch_Idle"
		speed = clampf(hs / 1.4, 0.6, 1.5)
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
	if aiming or (weapon == "pistol" and (fire_cd > -0.6 or reloading > 0.0)):
		anim.upper("Pistol_Aim_Neutral" if reloading <= 0.0 else "Pistol_Idle")
	elif blocking:
		anim.upper("Idle_Shield")
	else:
		anim.upper("")
	if aiming or blocking:
		aim_toward(_aim_vector(), 1.2)
	else:
		# look where the camera looks, head mostly
		twist.yaw = lerpf(twist.yaw, 0.0, 0.2)
		twist.pitch = lerpf(twist.pitch, 0.0, 0.2)


func _aim_vector() -> Vector3:
	return -cam.global_transform.basis.z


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

func _combat(_delta: float) -> void:
	target_guard = _takedown_target()
	if ctl.takedown and target_guard:
		_do_takedown(target_guard)
		return
	if weapon == "pistol":
		if ctl.reload and reloading <= 0.0 and mag < mag_size and reserve > 0:
			_start_reload()
		if ctl.fire and reloading <= 0.0 and fire_cd <= 0.0 and takedown_t <= 0.0:
			if mag <= 0:
				Game.play3d("empty", global_position, -6.0)
				fire_cd = 0.25
				if reserve > 0:
					_start_reload()
			else:
				_fire()
	else:
		if ctl.fire and punch_t <= 0.0 and takedown_t <= 0.0 and stamina > 8.0:
			_punch()


func _start_reload() -> void:
	reloading = 1.9 * (0.65 if Game.has_perk("fast_reload") else 1.0)
	anim.upper_once("Pistol_Reload")
	Game.play3d("reload", global_position, -8.0, 0.02)
	changed.emit()


func _fire() -> void:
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


func _punch() -> void:
	if combo_t <= 0.0:
		combo = 0
	var kinds := ["Punch_Jab", "Punch_Cross", "Melee_Hook"]
	punch_kind = ["jab", "cross", "hook"][combo]
	var n: String = kinds[combo]
	var hit_time := 0.0
	if punch_kind == "hook":
		var len := anim.full_once(n)
		punch_t = 0.62
		hit_time = 0.62 - 0.28
		len = len
	else:
		anim.upper_once(n)
		punch_t = 0.42 if punch_kind == "jab" else 0.5
		hit_time = punch_t - (0.14 if punch_kind == "jab" else 0.2)
	punch_hit_at = hit_time
	combo = (combo + 1) % 3
	combo_t = 0.9
	stamina -= 8.0
	Game.play3d("whoosh", global_position + Vector3(0, 1.4, 0), -12.0, 0.15)


func _punch_connect() -> void:
	var reach := 1.75 if punch_kind != "hook" else 1.95
	var best: Guard = null
	var bd := 99.0
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down:
			continue
		var to: Vector3 = g.global_position - global_position
		to.y = 0
		var d := to.length()
		if d > reach or d < 0.01:
			continue
		if forward().dot(to / d) < 0.35:
			continue
		if d < bd:
			bd = d
			best = g
	if best == null:
		return
	var dmg := {"jab": 14.0, "cross": 20.0, "hook": 34.0}[punch_kind] as float
	if Game.has_perk("iron_fists"):
		dmg *= 1.4
	best.take_punch(dmg, self, punch_kind == "hook")
	Game.play3d("punch_heavy" if punch_kind == "hook" else "punch", best.chest_pos(), 0.0, 0.1)
	Game.make_noise(global_position, 9.0, "fight")
	shake = 0.35 if punch_kind == "hook" else 0.18
	if not Game.test_mode:
		# hit-stop: a tiny freeze that sells the impact
		Engine.time_scale = 0.05
		get_tree().create_timer(0.055, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


func _takedown_target() -> Guard:
	if takedown_t > 0.0 or punch_t > 0.0:
		return null
	var reach := 2.6 if Game.has_perk("quick_hands") else 2.1
	var side := -0.1 if Game.has_perk("quick_hands") else 0.25
	var best: Guard = null
	var bd := 99.0
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down:
			continue
		var to: Vector3 = global_position - g.global_position
		to.y = 0
		var d := to.length()
		if d > reach:
			continue
		var staggered: bool = g.stagger_t > 0.0
		var behind: bool = g.forward().dot(to.normalized()) < -side
		if not (staggered or (behind and g.state != Guard.ALERT)):
			continue
		if d < bd:
			bd = d
			best = g
	return best


func _do_takedown(g: Guard) -> void:
	takedown_t = 1.0
	var behind := g.global_position - g.forward() * 0.85
	global_position = Vector3(behind.x, global_position.y, behind.z)
	face_dir(g.global_position - global_position, 1.0, 100.0)
	anim.full_once("Melee_Hook")
	g.taken_down(self)
	stats.takedowns += 1
	Game.play3d("takedown", g.head_pos(), 0.0, 0.05)
	Game.play3d("punch_heavy", g.head_pos(), 2.0, 0.05)
	Game.make_noise(global_position, 2.5, "takedown")
	Game.slowmo(0.3, 0.45)
	fov_kick = -10.0
	shake = 0.3
	if main:
		main.flash(0.25)


func take_hit(dmg: float, from: Vector3, melee: bool) -> void:
	if is_down:
		return
	if melee and blocking:
		dmg *= 0.2
		stamina -= 18.0
		Game.play3d("punch", chest_pos(), -6.0)
		if Game.has_perk("counter"):
			for g in get_tree().get_nodes_in_group("guards"):
				if not g.is_down and g.global_position.distance_to(global_position) < 2.2:
					g.stagger(0.9)
	else:
		Game.play3d("hurt", chest_pos(), -2.0)
		if melee and anim.full_busy <= 0.0:
			anim.full_once("Hit_Chest")
	hp -= dmg
	stats.damage += dmg
	hurt_t = 0.0
	shake = maxf(shake, 0.3)
	if main:
		main.hurt_flash(clampf(dmg / 30.0, 0.15, 0.6), from)
	if hp <= 0.0:
		hp = 0.0
		is_down = true
		anim.down("Death01")
		set_collision_down()
		if main:
			main.player_died()
	changed.emit()


# ---------------------------------------------------------------- interaction

func _interact(delta: float) -> void:
	prompt = ""
	if target_guard:
		prompt = "F  Takedown"
	var held: bool = ctl.interact
	# loot ammo from a downed guard
	for g in get_tree().get_nodes_in_group("guards"):
		if g.is_down and not g.looted and g.global_position.distance_to(global_position) < 1.6:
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
