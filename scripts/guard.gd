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
	setup_body(cfg.body, cfg.outfit, hairs, hc, false)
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


func _physics_process(delta: float) -> void:
	if is_down or player == null:
		return
	stagger_t -= delta
	shoot_cd -= delta
	punch_cd -= delta
	_think -= delta
	if _think <= 0.0:
		_think = 0.1
		_perceive(0.1)
		_check_bodies()
	if stagger_t > 0.0:
		velocity = Vector3.ZERO
		_spd = 0.0
		_animate()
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
		var to: Vector3 = g.global_position - global_position
		var d := to.length()
		if d > 14.0:
			continue
		if forward().dot(Vector3(to.x, 0, to.z).normalized()) < FOV_COS:
			continue
		if not _los(eye, [g.global_position + Vector3(0, 0.3, 0)]):
			continue
		found_bodies.append(g)
		g.found_bodies.append(g)
		heightened = minf(heightened + 0.2, 0.5)
		meter = maxf(meter, 0.8)
		last_known = g.global_position
		Game.play2d("alert", -12.0)
		_set_state(INVESTIGATE)
		_go(g.global_position)
		_radio(g.global_position)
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
		# close range: fists
		_halt(delta)
		face_dir(to, delta, 10.0)
		gun.visible = false
		if punch_cd <= 0.0 and anim.full_busy <= 0.0:
			punch_cd = 1.25
			anim.upper_once("Punch_Jab" if randf() < 0.6 else "Punch_Cross")
			get_tree().create_timer(0.22, false).timeout.connect(_guard_punch_lands)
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


func _guard_punch_lands() -> void:
	if is_down or stagger_t > 0.0 or player.is_down:
		return
	var to := player.global_position - global_position
	if to.length() < 2.0 and forward().dot(to.normalized()) > 0.4:
		player.take_hit(12.0, global_position, true)
		Game.play3d("punch", player.chest_pos(), -2.0)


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
	stagger_t = maxf(stagger_t, t)
	anim.full_once("Hit_Head")


func take_punch(dmg: float, from: Player, heavy: bool) -> void:
	if is_down:
		return
	hp -= dmg
	if hp <= 0.0:
		_knock_out(false)
		return
	stagger_t = 0.55 if not heavy else 0.9
	anim.full_once("Hit_Knockback" if heavy else ("Hit_Head" if randf() < 0.5 else "Hit_Chest"))
	if state != ALERT:
		last_known = from.global_position
		_spot()
	var push := (global_position - from.global_position).normalized() * (0.35 if heavy else 0.12)
	global_position += Vector3(push.x, 0, push.z)


func take_bullet(head: bool, from: Player, _dir: Vector3) -> void:
	if is_down:
		return
	hp -= 100.0 if head else 38.0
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


func _knock_out(lethal: bool) -> void:
	is_down = true
	dead = lethal
	state = DOWNED
	velocity = Vector3.ZERO
	gun.visible = false
	twist.yaw = 0
	twist.pitch = 0
	anim.stop_full()
	anim.down("Death01")
	set_collision_down()
	label.text = ""
	get_tree().create_timer(0.7, false).timeout.connect(func(): Game.play3d("body", global_position, -4.0))
	Game.make_noise(global_position, 4.0, "body")


# ---------------------------------------------------------------- looks

func _animate() -> void:
	if is_down:
		return
	var name := idle_anim if (state == PATROL and post) or (state == PATROL and wait_t > 0.0) else "Idle"
	var speed := 1.0
	if _spd > 2.6:
		name = "Jog_Fwd"
		speed = _spd / 3.5
	elif _spd > 0.2:
		name = "Walk"
		speed = clampf(_spd / 1.4, 0.7, 1.4)
	anim.loco(name, speed)
	if state == ALERT and gun.visible:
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
