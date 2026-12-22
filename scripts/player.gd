class_name Player
extends Actor
## The ronin, third person: move, crouch, sprint, and the sword. The fighting is mostly
## automatic: you choose when and what kind (a light cut, a heavy cut, a block or parry, a
## dodge, a finisher, a knife); the game picks the cut, its angle and the lunge to the enemy.

signal changed

const WALK := 1.5
const JOG := 3.5
const SPRINT := 6.0
const CROUCH := 2.4
const FIGHT_MOVE := 1.8      # footwork speed with an enemy locked
const LOCK_RANGE := 6.0
const FIGHT_RANGE := 9.0     # a live enemy this close puts you in a fight
const REACH := 5.0           # the furthest a cut lunges to find its target
## Taps chain these light cuts in order; each may start at the "next" time of the one before.
const CHAIN := ["C_Kesa", "C_Kiriage", "C_Shomen", "C_Tsuki"]
const HEAVY_HOLD := 0.3      # LMB held this long makes the heavy cut
const CHAIN_GAP := 0.6       # a pause this long between cuts starts the chain again
const QUEUE_SECS := 0.5      # a press waits this long at most for the move under way
## Mashing: this many presses inside MASH_SECS fumbles the chain, and enemies parry more for
## MASH_PARRY_SECS. There is a short beat before the next cut.
const MASH_PRESSES := 5
const MASH_SECS := 0.7
const MASH_PARRY_SECS := 1.5
const FUMBLE_LOCK := 0.35
const DODGE_INVULN := 0.3
const DODGE_CD := 0.5        # after a dodge ends, before the next
const SHEATHE_AFTER := 6.0   # seconds with no live enemy within SHEATHE_RANGE
const SHEATHE_RANGE := 15.0
const FINISH_RANGE := 2.5
const CAM_ARM := 3.1
const CAM_FIGHT := 3.6
const CAM_FINISH := 2.2
## In a blade lock or a finisher the camera swings round to look across the two fighters,
## this far round from behind the player, so neither body hides the blades.
const CAM_CINE_YAW := 1.2
const CAM_CINE := 3.0
## Throwing knives: how many you carry, how far one looks for a target near where the camera
## looks, and when in the throw it leaves the hand (Throw_Knife's hit).
const KNIVES := 5
const GET_UP_GRACE := 1.0      # after getting back up, blows miss for this long
const KNIFE_RANGE := 18.0
const KNIFE_CONE := 0.45
const KNIFE_RELEASE := 0.3
## Where the left hand lets go, in character space (+X the body's left, +Z forward).
const KNIFE_HAND := Vector3(0.1, 1.42, 0.5)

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
## What the controls say this frame. fire and aim are held buttons; the rest are presses.
var ctl := {"move": Vector2.ZERO, "sprint": false, "walk": false, "crouch": false, "fire": false, "aim": false,
	"dodge": false, "finish": false, "knife": false}

var crouched := false
var lock_target: Actor = null   # the enemy the body squares up to while fighting
var footwork := false
var fighting := false
var mashing_t := 0.0
var fumbles := 0
var hurt_t := 0.0
var shake := 0.0
var fov_kick := 0.0
var prompt := ""
var cam_close_t := 0.0          # a finisher: the camera closes in
var stats := {"kills": 0, "damage": 0.0}
## A blade lock under way: the enemy, the meter (0 lost, 1 won, starts at 0.5) and its time.
var lock := {}
var _fin_flip := false
var _presses: Array[float] = []
var _fumbled := false
var _mash_lock := 0.0
var _hold_t := -1.0             # how long LMB has been held; -1 when up or used
var _queued := ""
var _queued_t := 0.0
var _chain_i := 0
var _since_cut := 99.0
var _dodge_cd := 0.0
var _calm_t := 0.0
var _fire_was := false
var _aim_was := false
var _move := Vector3.ZERO
var step_dist := 0.0
var knives := KNIVES
var _throw_t := -1.0            # time into a knife throw; -1 when not throwing
var _throw_target: Actor = null
var _throw_dir := Vector3.ZERO
var _knife_in_hand: Node3D


func setup(lvl: Level) -> void:
	level = lvl
	collision_layer = 2
	collision_mask = 1
	setup_fighter("ronin")
	cam_rig = Node3D.new()
	cam_rig.top_level = true
	add_child(cam_rig)
	cam_pitch_node = Node3D.new()
	cam_rig.add_child(cam_pitch_node)
	arm = SpringArm3D.new()
	arm.spring_length = CAM_ARM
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
	set_drawn(false)
	_knife_in_hand = Weapons.knife()
	CharBuilder.attach(model, "hand_l", _knife_in_hand)
	_knife_in_hand.transform = PoseAnim.grip_xform("l")
	_knife_in_hand.visible = false


func _unhandled_input(e: InputEvent) -> void:
	if scripted or dead:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(e.relative)


## Mouse look. Browsers can report one huge jump right after the pointer locks, so the
## first moment after capture is ignored, and so is any single event that is a spike.
func look(rel: Vector2) -> void:
	if _look_grace > 0.0 or rel.length() > 250.0:
		return
	var s := 0.0022
	cam_yaw -= rel.x * s
	cam_pitch = clampf(cam_pitch - rel.y * s, -1.2, 0.75)


## Touch look (the phone's drag): turn by these angles, in radians. No spike guard: a drag
## has no pointer-lock jump.
func turn(dyaw: float, dpitch: float) -> void:
	cam_yaw -= dyaw
	cam_pitch = clampf(cam_pitch - dpitch, -1.2, 0.75)


func _read_input() -> void:
	if scripted:
		return
	ctl.move = Input.get_vector("left", "right", "back", "fwd")
	ctl.sprint = Input.is_action_pressed("sprint")
	ctl.walk = Input.is_action_pressed("walk")
	ctl.crouch = Input.is_action_just_pressed("crouch")
	ctl.fire = Input.is_action_pressed("fire")
	ctl.aim = Input.is_action_pressed("aim")
	ctl.dodge = Input.is_action_just_pressed("jump")
	ctl.finish = Input.is_action_just_pressed("finish")
	ctl.knife = Input.is_action_just_pressed("knife")


func _physics_process(delta: float) -> void:
	_read_input()
	if dead:
		velocity = Vector3.ZERO
		_camera(delta)
		return
	_timers(delta)
	act_step(delta)
	if not lock.is_empty():
		_lock_tick(delta)
		_animate()
		_camera(delta)
		return
	if ctl.crouch and act.is_empty():
		crouched = not crouched
		_set_crouch(crouched)
	if act.is_empty():
		_movement(delta)
	_combat(delta)
	_animate()
	_camera(delta)


func _timers(delta: float) -> void:
	_dodge_cd -= delta
	_mash_lock -= delta
	mashing_t = maxf(mashing_t - delta, 0.0)
	cam_close_t -= delta
	hurt_t += delta
	# health comes back slowly once the fight is over
	if hurt_t > 4.0 and not fighting and hp < max_hp:
		hp = minf(max_hp, hp + 6.0 * delta)
		changed.emit()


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
	lock_target = _lock_target() if fighting and drawn and not crouched and not sprinting else null
	footwork = lock_target != null
	if crouched:
		speed = CROUCH
	elif footwork:
		speed = FIGHT_MOVE * (0.6 if blocking else 1.0)
	elif ctl.walk or blocking:
		speed = WALK
	elif sprinting:
		speed = SPRINT
	var target := dir * speed
	var accel := 14.0 if target.length() > velocity.length() else 18.0
	_move = _move.move_toward(target, accel * delta)
	velocity.x = _move.x
	velocity.z = _move.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	var hs := Vector2(velocity.x, velocity.z).length()
	if footwork:
		face_dir(flat_to(lock_target), delta, 12.0)
	elif blocking:
		face_dir(-Basis(Vector3.UP, cam_yaw).z, delta, 14.0)
	elif hs > 0.2:
		face_dir(Vector3(velocity.x, 0, velocity.z), delta, 10.0)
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
		Game.make_noise(global_position, radius, "step")
		Game.play3d("step%d" % (randi() % 3 + 1), global_position, -14.0 if crouched else (-4.0 if hs > 5.0 else -9.0), 0.12, 25.0)


func _animate() -> void:
	if not act.is_empty():
		anim.footwork(Vector2.ZERO)
		relax_twist()
		return
	var hs := Vector2(velocity.x, velocity.z).length()
	if footwork and hs < 4.8:
		# squared up: footwork in the direction of travel, relative to where the body faces
		var v := Vector3(velocity.x, 0, velocity.z)
		anim.footwork(Vector2(v.dot(forward().cross(Vector3.UP)), v.dot(forward())))
		relax_twist()
		return
	if fighting and drawn and hs < 0.2 and not crouched:
		anim.footwork(Vector2.ZERO)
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
	anim.loco(name, speed)
	relax_twist()


## The enemy in the lock or the finisher under way, for the side-on camera.
func _cine_target() -> Node3D:
	var g = null
	if not lock.is_empty():
		g = lock.enemy
	elif act.get("kind", "") == "finish":
		g = act.target
	if g == null or not is_instance_valid(g):
		return null
	return g


func _camera(delta: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if captured and not _was_captured:
		_look_grace = 0.2
	_was_captured = captured
	_look_grace = maxf(_look_grace - delta, 0.0)
	var height := 1.62 if not crouched else 1.15
	var target := global_position + Vector3(0, height, 0)
	var length := 2.4 if crouched else CAM_ARM
	if fighting and lock_target and is_instance_valid(lock_target) and not lock_target.dead:
		# keep you and the enemy you're fighting in frame: look between you, pulled back
		target = target.lerp(lock_target.global_position + Vector3(0, height, 0), 0.35)
		length = CAM_FIGHT
	if cam_close_t > 0.0:
		length = CAM_FINISH
	var other := _cine_target()
	if other:
		var to := flat_to(other)
		if to.length() > 0.05:
			var side_yaw := atan2(-to.x, -to.z) + CAM_CINE_YAW
			var k := clampf(5.0 * delta, 0, 1)
			cam_yaw = lerp_angle(cam_yaw, side_yaw, k)
			cam_pitch = lerpf(cam_pitch, -0.12, k)
			target = (global_position + other.global_position) * 0.5 + Vector3(0, 1.35, 0)
			length = CAM_CINE
	cam_rig.global_position = cam_rig.global_position.lerp(target, clampf(12.0 * delta, 0, 1)) if cam_rig.global_position.distance_to(target) < 3.0 else target
	cam_rig.rotation = Vector3(0, cam_yaw, 0)
	cam_pitch_node.rotation = Vector3(cam_pitch, 0, 0)
	arm.position = arm.position.lerp(Vector3(0.42, 0.08, 0), clampf(10.0 * delta, 0, 1))
	arm.spring_length = lerpf(arm.spring_length, length, clampf(6.0 * delta, 0, 1))
	cam.fov = lerpf(cam.fov, 70.0 + fov_kick, clampf(12.0 * delta, 0, 1))
	fov_kick = lerpf(fov_kick, 0.0, clampf(6.0 * delta, 0, 1))
	shake = maxf(0.0, shake - delta * 2.5)
	cam.h_offset = randf_range(-1, 1) * shake * 0.08
	cam.v_offset = randf_range(-1, 1) * shake * 0.08


# ---------------------------------------------------------------- the sword

func _combat(delta: float) -> void:
	var near := 99.0
	for e in enemies():
		near = minf(near, flat_to(e).length())
	fighting = near < FIGHT_RANGE
	_calm_t = 0.0 if near < SHEATHE_RANGE else _calm_t + delta
	if drawn and _calm_t > SHEATHE_AFTER and act.is_empty() and not blocking:
		set_drawn(false)
		Game.play3d("sheathe", global_position + Vector3(0, 1.0, 0), -8.0, 0.06)
	if act.get("kind", "") == "cut":
		_since_cut = 0.0
	else:
		_since_cut += delta
	if _fumbled and act.is_empty():
		# lost the rhythm: the chain goes and there is a beat before the next cut
		_fumbled = false
		fumbles += 1
		_mash_lock = FUMBLE_LOCK
		_chain_i = 0
		_queued = ""
		changed.emit()

	# LMB: a tap is a light cut on release; a hold of HEAVY_HOLD is the heavy cut
	var fire_down: bool = ctl.fire
	var pressed := fire_down and not _fire_was
	var released := not fire_down and _fire_was
	_fire_was = fire_down
	if pressed:
		_press()
		_hold_t = 0.0
	elif fire_down and _hold_t >= 0.0:
		_hold_t += delta
		if _hold_t >= HEAVY_HOLD:
			_hold_t = -1.0
			_queue("C_Heavy")
	if released and _hold_t >= 0.0:
		_hold_t = -1.0
		_queue("")
	if not fire_down:
		_hold_t = -1.0

	# RMB: a press is a parry; held, a block that meets the cut coming in
	var aim_down: bool = ctl.aim
	if aim_down and not _aim_was:
		_calm_t = 0.0
		if not drawn:
			set_drawn(true)
			Game.play3d("draw", global_position + Vector3(0, 1.0, 0), -6.0, 0.06)
		press_parry()
	_aim_was = aim_down
	var free: bool = (act.is_empty() or act.kind == "parry") and _throw_t < 0.0
	if aim_down and free and drawn:
		set_block(true, incoming_zone())
	elif blocking:
		set_block(false)

	if ctl.knife:
		_start_throw()
	_throw_tick(delta)

	if ctl.dodge and _dodge_cd <= 0.0 and broken_t <= 0.0 and open_t <= 0.0 and (act.is_empty() or act.kind in ["parry", "recoil"]):
		_dodge()
		return
	var fin := _finish_target()
	prompt = "F  Finish" if fin else ""
	if ctl.finish and fin and can_attack() and (act.is_empty() or act.kind in ["parry", "recoil", "cut"]):
		_finish(fin)
		return
	_start_queued()


## Counts presses; too many too fast fumbles the chain and makes enemies parry more.
func _press() -> void:
	_presses.append(clock)
	while not _presses.is_empty() and clock - _presses[0] > MASH_SECS:
		_presses.pop_front()
	if _presses.size() >= MASH_PRESSES:
		mashing_t = MASH_PARRY_SECS
		_fumbled = true


func can_attack() -> bool:
	return not dead and broken_t <= 0.0 and open_t <= 0.0 and _mash_lock <= 0.0 and _throw_t < 0.0


## Ask for a cut: "" for the next light cut of the chain, or a named one.
func _queue(name: String) -> void:
	_queued = name if name != "" else "light"
	_queued_t = clock
	_start_queued()


func _start_queued() -> void:
	if _queued == "":
		return
	if clock - _queued_t > QUEUE_SECS or _fumbled:
		_queued = ""
		return
	if not can_attack():
		return
	if act.is_empty():
		_start_cut(_queued)
		return
	if act.kind == "cut" and act.done:
		var c: Dictionary = act.cut
		var at: float = act.len if act.name == CHAIN.back() else float(c.get("next", act.len)) / float(act.speed)
		if act.t >= at:
			_start_cut(_queued)


func _start_cut(which: String) -> void:
	_queued = ""
	_calm_t = 0.0   # a swing is not calm: the sword stays out for SHEATHE_AFTER after it
	var name := which
	if not drawn:
		name = "C_Draw"
		set_drawn(true)
		Game.play3d("draw", global_position + Vector3(0, 1.0, 0), -4.0, 0.06)
		_chain_i = 0
	elif which == "light":
		if _since_cut > CHAIN_GAP and act.is_empty():
			_chain_i = 0
		name = CHAIN[_chain_i % CHAIN.size()]
		_chain_i += 1
	set_block(false)
	var tg := _pick_target()
	var c := Duel.cut(name, true)
	play_act(name, "cut", tg, {"contact": c["reach"], "cut": c})
	Game.play3d("whoosh", global_position + Vector3(0, 1.4, 0), -12.0 if name != "C_Heavy" else -6.0, 0.15)


## The zone of the soonest cut coming at you, or M with none.
func incoming_zone() -> String:
	var best := "M"
	var soon := 9.0
	for e in enemies():
		var a: Dictionary = e.act
		if a.get("kind", "") == "cut" and a.get("target") == self and not a.get("done", true):
			var left: float = a.land - a.t
			if left < soon:
				soon = left
				best = a.cut.get("zone", "M")
	return best


func _dodge() -> void:
	var tg := lock_target if lock_target and is_instance_valid(lock_target) and not lock_target.dead else null
	var f := forward()
	if tg:
		f = flat_to(tg).normalized()
	var dir := _input_dir() if ctl.move.length() > 0.3 else -f
	var right := f.cross(Vector3.UP)
	var side := dir.dot(right)
	var d := "B"
	if absf(side) > absf(dir.dot(f)) * 0.8:
		d = "R" if side > 0.0 else "L"
	set_block(false)
	play_act(style + "Dodge_" + d, "dodge", tg)
	invuln = DODGE_INVULN
	_dodge_cd = float(act.len) + DODGE_CD
	_queued = ""
	Game.play3d("whoosh", global_position + Vector3(0, 0.6, 0), -14.0, 0.15)


func take_cut(c: Dictionary, from: Actor) -> String:
	var hp0 := hp
	var o := super.take_cut(c, from)
	match o:
		"clean":
			hurt_t = 0.0
			shake = maxf(shake, 0.35)
			stats.damage += hp0 - hp
			if main and main.has_method("hurt_flash"):
				main.hurt_flash(clampf((hp0 - hp) / 30.0, 0.15, 0.6), from.global_position)
		"blocked", "parried":
			shake = maxf(shake, 0.12)
		"guard_break":
			shake = maxf(shake, 0.3)
	if o != "dodged":
		_queued = ""
	changed.emit()
	return o


func on_cut_result(outcome: String, c: Dictionary, target: Actor) -> void:
	if outcome == "locked":
		begin_lock(target)
		return
	super.on_cut_result(outcome, c, target)
	match outcome:
		"clean":
			shake = maxf(shake, 0.3 if c.get("heavy", false) else 0.18)
			_hit_stop(0.07 if c.get("heavy", false) else 0.045)
			if target.dead:
				stats.kills += 1
		"blocked", "guard_break":
			shake = maxf(shake, 0.15)
		"parried":
			shake = maxf(shake, 0.25)
	changed.emit()


func die(from: Actor, fall: String) -> void:
	if dead:
		return
	abort_lock()
	_cancel_throw()
	super.die(from, fall)
	changed.emit()
	if main and main.has_method("player_died"):
		main.player_died()


## Back up after a fall (on the baseplate): full health and guard, solid again, a moment of
## grace to stand, and the sword back in hand (the dropped one goes).
func get_up() -> void:
	if not dead:
		return
	dead = false
	is_down = false
	hp = max_hp
	guard = max_guard
	broken_t = 0.0
	open_t = 0.0
	act = {}
	invuln = GET_UP_GRACE
	hurt_t = 0.0
	col.disabled = false
	collision_layer = 2
	anim.revive()
	if weapon == null or not is_instance_valid(weapon) or not model.is_ancestor_of(weapon):
		if weapon and is_instance_valid(weapon):
			weapon.queue_free()
		weapon = Weapons.katana()
		CharBuilder.attach(model, "hand_r", weapon)
		weapon.transform = PoseAnim.grip_xform("r")
	set_drawn(true)
	changed.emit()


## A tiny freeze on contact that sells the blow.
func _hit_stop(secs: float) -> void:
	if Game.test_mode:
		return
	Engine.time_scale = 0.05
	get_tree().create_timer(secs, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


# ---------------------------------------------------------------- lock and finisher

## A lock or a finisher always has the sword in hand.
func _hand_on_sword() -> void:
	if not drawn:
		set_drawn(true)
		Game.play3d("draw", global_position + Vector3(0, 1.0, 0), -6.0, 0.06)
		_calm_t = 0.0


## A blade lock with this enemy: both hold, blades crossed, faces close, and LMB presses push.
func begin_lock(g: Actor) -> void:
	if g == null or not is_instance_valid(g) or g.dead:
		return
	set_block(false)
	_queued = ""
	_cancel_throw()
	_hand_on_sword()
	lock = {"enemy": g, "meter": 0.5, "t": 0.0}
	_fire_was = ctl.fire
	play_act("Lock_Hold", "lock", g, {"len": 999.0})
	cam_close_t = 999.0
	g.start_lock(self)
	Game.play3d("grind", (global_position + g.global_position) * 0.5 + Vector3(0, 1.4, 0), -2.0, 0.05)
	changed.emit()


func _lock_tick(delta: float) -> void:
	var g = lock.enemy
	if g == null or not is_instance_valid(g) or g.dead:
		abort_lock()
		return
	var fire_down: bool = ctl.fire
	var presses := 1 if fire_down and not _fire_was else 0
	_fire_was = fire_down
	var push := Duel.LOCK_PUSH_SAMURAI if g.kind == "samurai" else Duel.LOCK_PUSH
	lock.meter = Duel.lock_step(lock.meter, presses, push, delta)
	lock.t += delta
	if presses > 0:
		shake = maxf(shake, 0.08)
	if lock.meter >= 1.0:
		end_lock(true)
	elif lock.meter <= 0.0:
		end_lock(false)
	elif lock.t >= Duel.LOCK_MAX:
		end_lock(lock.meter > 0.5)


## The lock is over: the winner shoves, the loser is thrown back with the guard broken.
func end_lock(won: bool) -> void:
	if lock.is_empty():
		return
	var g = lock.enemy
	lock = {}
	cam_close_t = 0.0
	Game.play3d("clash", global_position + Vector3(0, 1.4, 0) + forward() * 0.5, 0.0, 0.05)
	if won:
		play_act("Lock_Shove", "recoil", g if is_instance_valid(g) else null)
	else:
		var md: Dictionary = Moves.all()["Lock_Thrown"]
		guard = 0.0
		broken_t = Duel.BROKEN_SECS["player"] + float(md["len"])
		play_act("Lock_Thrown", "broken", g if is_instance_valid(g) else null)
	if g != null and is_instance_valid(g):
		g.end_lock(won)
	changed.emit()


## The enemy died or vanished mid-lock: let go and stand ready.
func abort_lock() -> void:
	if lock.is_empty():
		return
	lock = {}
	cam_close_t = 0.0
	if act.get("kind", "") == "lock":
		_end_act()
	changed.emit()


## Whether F would finish someone now.
func can_finish() -> bool:
	return lock.is_empty() and _finish_target() != null


## A broken enemy close enough to finish.
func _finish_target() -> Actor:
	var best: Actor = null
	var bd := FINISH_RANGE
	for g in enemies():
		if g.broken_t <= 0.0 or not g.has_method("finished_by") or g.get("finishing"):
			continue
		var d := flat_to(g).length()
		if d < bd:
			bd = d
			best = g
	return best


## A paired finishing cut: step in to the move's distance, square on, and end it.
func _finish(g: Actor) -> void:
	var fin := "Fin_Thrust" if not _fin_flip else "Fin_Kesa"
	_fin_flip = not _fin_flip
	var dist: float = Moves.FINISHERS[fin]["dist"]
	var dir := flat_to(g).normalized()
	var dest := g.global_position - dir * dist
	dest.y = global_position.y
	rotation.y = atan2(-dir.x, -dir.z)
	set_block(false)
	_queued = ""
	_hand_on_sword()
	play_act(fin, "finish", g, {"dest": dest})
	invuln = float(act.len)
	cam_close_t = float(act.len)
	Game.slowmo(0.35, 0.4)
	g.finished_by(self, fin)


func _act_hit() -> void:
	if act.kind == "finish":
		var g = act.target
		if g != null and is_instance_valid(g):
			g._fx("blood", g.zone_world("M"), -flat_to(g).normalized())
			shake = maxf(shake, 0.3)
			stats.kills += 1
		return
	super._act_hit()


# ---------------------------------------------------------------- knives

## Q: a knife from the belt at the enemy you face or look at, or where the camera looks.
## Not in the middle of another move, a lock, or while broken.
func _start_throw() -> void:
	if knives <= 0 or _throw_t >= 0.0 or dead or not lock.is_empty() or broken_t > 0.0 or not act.is_empty():
		return
	knives -= 1
	_calm_t = 0.0
	_throw_t = 0.0
	_throw_target = _knife_target()
	_throw_dir = flat_to(_throw_target) if _throw_target else -Basis(Vector3.UP, cam_yaw).z
	set_block(false)
	anim.upper_once("Throw_Knife")
	_knife_in_hand.visible = true
	changed.emit()


## The throw under way: turn to it, let go at KNIFE_RELEASE. A move that takes over the body
## (hurt, a dodge, a cut) stops it and the knife goes back in the belt.
func _throw_tick(delta: float) -> void:
	if _throw_t < 0.0:
		return
	if not act.is_empty():
		_cancel_throw()
		return
	var t0 := _throw_t
	_throw_t += delta
	if _throw_target and is_instance_valid(_throw_target) and not _throw_target.dead:
		_throw_dir = flat_to(_throw_target)
	face_dir(_throw_dir, delta, 16.0)
	if t0 < KNIFE_RELEASE and _throw_t >= KNIFE_RELEASE:
		_release_knife()
	if _throw_t >= float(Moves.all()["Throw_Knife"]["len"]):
		_throw_t = -1.0


func _release_knife() -> void:
	_knife_in_hand.visible = false
	var from := global_transform * Vector3(-KNIFE_HAND.x, KNIFE_HAND.y, -KNIFE_HAND.z)
	Projectile.throw(get_parent(), "knife", from, _knife_aim(from), self)
	Game.play3d("knife_throw", from, -6.0, 0.1)


func _cancel_throw() -> void:
	if _throw_t < 0.0:
		return
	if _throw_t < KNIFE_RELEASE:
		knives += 1
	_throw_t = -1.0
	_knife_in_hand.visible = false
	changed.emit()


## The way to throw from here: at the target's chest (leading it a little), or at what the
## camera looks at; raised so the knife's fall brings it onto the point.
func _knife_aim(from: Vector3) -> Vector3:
	var point: Vector3
	var tg := _throw_target
	if tg and is_instance_valid(tg) and not tg.dead:
		point = tg.global_position + Vector3(0, 1.2, 0)
		var lead := from.distance_to(point) / Projectile.KNIFE_SPEED
		point += Vector3(tg.velocity.x, 0, tg.velocity.z) * lead
	else:
		var o := cam.global_position
		var f := -cam.global_transform.basis.z
		var q := PhysicsRayQueryParameters3D.create(o, o + f * 40.0, 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		point = hit.position if not hit.is_empty() else o + f * 40.0
	var t := from.distance_to(point) / Projectile.KNIFE_SPEED
	point.y += 0.5 * Projectile.KNIFE_GRAVITY * t * t
	return point - from


## The enemy a knife goes to: the one you're squared up to, or the live enemy nearest the
## middle of the view, within KNIFE_RANGE and in clear sight.
func _knife_target() -> Actor:
	if lock_target and is_instance_valid(lock_target) and not lock_target.dead:
		return lock_target
	var cf := -Basis(Vector3.UP, cam_yaw).z
	var best: Actor = null
	var bs := 1e9
	for g in enemies():
		var to := flat_to(g)
		var d := to.length()
		if d > KNIFE_RANGE or d < 0.01:
			continue
		var ang := cf.angle_to(to / d)
		if ang > KNIFE_CONE or not _clear_line(g):
			continue
		var score := ang * 10.0 + d * 0.15
		if score < bs:
			bs = score
			best = g
	return best


# ---------------------------------------------------------------- targets

## The live enemies.
func enemies() -> Array:
	var out := []
	for g in get_tree().get_nodes_in_group("guards"):
		if g is Actor and not g.dead:
			out.append(g)
	return out


## Who the body squares up to: close and near where the camera looks. Sticky, so the lock
## does not flick between two enemies at the same distance.
func _lock_target() -> Actor:
	var cf := -Basis(Vector3.UP, cam_yaw).z
	var best: Actor = null
	var bs := 1e9
	for g in enemies():
		var to := flat_to(g)
		var d := to.length()
		if d > LOCK_RANGE or d < 0.01:
			continue
		var score := d + cf.angle_to(to / d) * 1.5 - (1.0 if g == lock_target else 0.0)
		if score < bs:
			bs = score
			best = g
	return best


## Where the player is pushing, or where the camera looks.
func _input_dir() -> Vector3:
	var m: Vector2 = ctl.move
	if m.length() > 0.3:
		return (Basis(Vector3.UP, cam_yaw) * Vector3(m.x, 0, -m.y)).normalized()
	return -Basis(Vector3.UP, cam_yaw).z


func _clear_line(g: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.2, 0), g.global_position + Vector3(0, 1.2, 0), 1)
	q.exclude = [get_rid(), (g as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## The enemy a cut goes to: close, and in the direction you push (or the camera looks).
func _pick_target() -> Actor:
	var want := _input_dir()
	var best: Actor = null
	var bs := 1e9
	for g in enemies():
		var to := flat_to(g)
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
