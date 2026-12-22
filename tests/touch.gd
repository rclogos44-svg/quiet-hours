extends SceneTree
## Saved checks for the phone controls: they show only on a touch screen, fit every phone,
## and every button does what its key does. Touches go in as real screen touches.
## godot --headless --fixed-fps 60 -s tests/touch.gd
## Prints only problems and a one-line summary. Every bug found gets a check here.

var fails: Array[String] = []
var passes := 0
var G: Node
var main: Node
var p: Node
var tc: Node
const PHONE := Vector2i(844, 390)
## Small and big phones, a computer screen, and two phones held upright (the browser check
## showed everything piled up and off screen when upright).
const SCREENS := [Vector2(640, 360), Vector2(667, 375), Vector2(844, 390), Vector2(915, 412), Vector2(1280, 720),
	Vector2(390, 844), Vector2(360, 640)]
## What the touch layer may hold down; none may stay down once a finger is gone.
const HELD := ["fwd", "back", "left", "right", "sprint", "fire", "aim", "jump", "knife", "finish", "crouch"]


func _init() -> void:
	create_timer(300.0).timeout.connect(func():
		print("touch: timed out, %d passed, %d failed" % [passes, fails.size()])
		quit(1))
	_run()


func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
	else:
		fails.append(what)
		print("FAIL  ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func secs(s: float) -> void:
	await frames(int(round(s * 60.0)))


func touch(i: int, at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = down
	e.canceled = canceled
	Input.parse_input_event(e)


func drag(i: int, from: Vector2, to: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = to
	e.relative = to - from
	Input.parse_input_event(e)


## A finger slid from one point to another over a few frames.
func slide(i: int, from: Vector2, to: Vector2, steps := 6) -> void:
	var at := from
	for k in steps:
		var nxt := from.lerp(to, float(k + 1) / steps)
		drag(i, at, nxt)
		at = nxt
		await frames(1)


func tap(name: String, hold := 4) -> void:
	var c: Vector2 = tc.rect(name).get_center()
	touch(7, c, true)
	await frames(hold)
	touch(7, c, false)
	await frames(2)


func hspeed() -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()


func guards() -> Array:
	var out := []
	for g in get_nodes_in_group("guards"):
		if not g.is_queued_for_deletion():
			out.append(g)
	return out


func none_held() -> bool:
	for a in HELD:
		if Input.is_action_pressed(a):
			return false
	return true


## An empty plate and a settled player.
func fresh() -> void:
	tc.release_all()
	main.clear()
	await frames(3)
	for i in 180:
		if p.act.is_empty() and p.broken_t <= 0.0 and p._throw_t < 0.0:
			break
		await frames(1)
	if p.crouched:
		p.crouched = false
		p._set_crouch(false)
	p.global_position = Vector3(0, 0, 7)
	p.velocity = Vector3.ZERO
	p._move = Vector3.ZERO
	p.hp = p.max_hp
	p.cam_yaw = 0.0
	p.cam_pitch = -0.18
	await frames(2)


func _run() -> void:
	await process_frame
	seed(20261222)
	G = root.get_node("Game")
	G.test_mode = true
	root.size = PHONE

	# without a touch screen there are no touch controls
	var plain = load("res://scripts/main.gd").new()
	root.add_child(plain)
	await frames(3)
	plain.start()
	await frames(3)
	check(plain.get("touch") == null, "off_without_touch_screen: no touch controls on a computer")
	check(plain.hud.help_label.visible, "off_without_touch_screen: the key help shows")
	plain.queue_free()
	await frames(3)

	main = load("res://scripts/main.gd").new()
	main.set("touch_on", true)
	root.add_child(main)
	current_scene = main
	await frames(3)
	main.start()
	await frames(3)
	p = main.player
	tc = main.get("touch")
	check(tc != null, "on_with_touch_screen: the touch controls are there")
	if tc == null:
		print("touch: %d passed, %d failed" % [passes, fails.size()])
		quit(1)
		return
	check(root.get_visible_rect().size == Vector2(PHONE), "the test screen is phone size (%s)" % root.get_visible_rect().size)
	check(not Input.emulate_mouse_from_touch, "on_with_touch_screen: a touch is not also a mouse click while playing")
	check(not main.hud.help_label.visible, "on_with_touch_screen: the key help is hidden")

	fits_every_phone()
	hud_fits_every_phone()
	spawn_row_reads_in_order()
	await stick_moves_where_pushed()
	await half_push_is_slower()
	await far_push_sprints()
	await drag_looks_around()
	await move_and_look_together()
	await tap_cut_cuts()
	await hold_cut_heavy()
	await block_and_parry()
	await dodge_button()
	await knife_button()
	await crouch_button()
	await finish_only_when_possible()
	await lock_meter_clear_of_fighters()
	await lock_tapping_wins()
	await spawn_row()
	await finger_stays_on_its_button()
	await canceled_touch_lets_go()
	await pause_lets_everything_go()
	portrait_hint()

	print("touch: %d passed, %d failed" % [passes, fails.size()])
	quit(1 if fails.size() > 0 else 0)


## Every button on screen, at least 44 points both ways, none on top of another or of the
## stick, on small and big phones and a computer screen, with the spawn row open.
func fits_every_phone() -> void:
	for vs in SCREENS:
		var lay: Dictionary = tc.layout(vs, true)
		var names: Array = lay.keys().filter(func(n): return n != "stick" and n != "stick_zone")
		var screen := Rect2(Vector2.ZERO, vs)
		for n in names:
			var r: Rect2 = lay[n]
			check(screen.encloses(r), "fits_every_phone %s: %s is on screen (%s)" % [vs, n, r])
			check(r.size.x >= 44.0 and r.size.y >= 44.0, "fits_every_phone %s: %s is big enough to hit (%s)" % [vs, n, r.size])
		for i in names.size():
			for j in range(i + 1, names.size()):
				var a: String = names[i]
				var b: String = names[j]
				check(not tc.overlaps(lay[a], lay[b], a, b), "fits_every_phone %s: %s and %s don't overlap" % [vs, a, b])
			check(not tc.overlaps(lay[names[i]], lay["stick"], names[i], "stick"), "fits_every_phone %s: %s clear of the stick" % [vs, names[i]])
		check(lay["stick_zone"].encloses(lay["stick"]), "fits_every_phone %s: the stick rests in its zone" % vs)


func stick_moves_where_pushed() -> void:
	await fresh()
	var s: Rect2 = tc.rect("stick")
	var c := s.get_center()
	var r := s.size.x / 2
	var x0: Vector3 = p.global_position
	touch(0, c, true)
	await frames(1)
	await slide(0, c, c + Vector2(r, 0))
	await secs(0.6)
	var moved: Vector3 = p.global_position - x0
	moved.y = 0
	var right: Vector3 = Basis(Vector3.UP, p.cam_yaw).x
	check(moved.length() > 1.0, "stick_moves_where_pushed: the player moves (%.2f m)" % moved.length())
	check(moved.normalized().dot(right) > 0.9, "stick_moves_where_pushed: to the camera's right (%.2f)" % moved.normalized().dot(right))
	check(absf(hspeed() - p.JOG) < 0.6, "stick_moves_where_pushed: a full push jogs (%.2f)" % hspeed())
	touch(0, c + Vector2(r, 0), false)
	await secs(0.5)
	check(hspeed() < 0.2, "stick_moves_where_pushed: letting go stops (%.2f)" % hspeed())
	check(none_held(), "stick_moves_where_pushed: nothing held after letting go")
	# a touch anywhere in the left part of the screen is the stick, not only on its ring
	var c2: Vector2 = tc.layout(Vector2(PHONE), false)["stick_zone"].position + Vector2(30, 40)
	touch(0, c2, true)
	await frames(1)
	await slide(0, c2, c2 + Vector2(0, -r))
	await secs(0.4)
	var fwd: Vector3 = -Basis(Vector3.UP, p.cam_yaw).z
	var v := Vector3(p.velocity.x, 0, p.velocity.z)
	check(v.length() > 1.0 and v.normalized().dot(fwd) > 0.9, "stick_moves_where_pushed: the stick starts where the thumb lands; up is forward (%.2f)" % v.normalized().dot(fwd))
	touch(0, c2 + Vector2(0, -r), false)
	await secs(0.4)


func half_push_is_slower() -> void:
	await fresh()
	var s: Rect2 = tc.rect("stick")
	var c := s.get_center()
	var r := s.size.x / 2
	touch(0, c, true)
	await frames(1)
	await slide(0, c, c + Vector2(0, -r * 0.55))
	await secs(0.6)
	var v := hspeed()
	check(v > 0.15 * p.JOG and v < 0.75 * p.JOG, "half_push_is_slower: a half push moves slower than a jog (%.2f)" % v)
	touch(0, c + Vector2(0, -r * 0.55), false)
	await secs(0.3)
	# a tiny wobble doesn't move you
	touch(0, c, true)
	await frames(1)
	await slide(0, c, c + Vector2(r * 0.1, 0))
	await secs(0.4)
	check(hspeed() < 0.2, "half_push_is_slower: a tiny wobble doesn't creep (%.2f)" % hspeed())
	touch(0, c + Vector2(r * 0.1, 0), false)
	await frames(3)


func far_push_sprints() -> void:
	await fresh()
	var s: Rect2 = tc.rect("stick")
	var c := s.get_center()
	var r := s.size.x / 2
	touch(0, c, true)
	await frames(1)
	await slide(0, c, c + Vector2(0, -r * 1.8))
	await secs(0.8)
	check(hspeed() > p.JOG + 1.0, "far_push_sprints: pushing past the ring sprints (%.2f)" % hspeed())
	check(tc.sprinting, "far_push_sprints: the stick says so")
	touch(0, c + Vector2(0, -r * 1.8), false)
	await secs(0.4)
	check(none_held(), "far_push_sprints: nothing held after letting go")


func drag_looks_around() -> void:
	await fresh()
	var vs := Vector2(PHONE)
	var a := Vector2(vs.x * 0.6, vs.y * 0.45)
	var yaw0: float = p.cam_yaw
	var pitch0: float = p.cam_pitch
	var x0: Vector3 = p.global_position
	touch(1, a, true)
	await frames(1)
	await slide(1, a, a + Vector2(-120, 0))
	check(p.cam_yaw > yaw0 + 0.4, "drag_looks_around: dragging left turns the camera left (%.2f)" % (p.cam_yaw - yaw0))
	await slide(1, a + Vector2(-120, 0), a + Vector2(-120, 60))
	check(p.cam_pitch < pitch0 - 0.1, "drag_looks_around: dragging down looks down (%.2f)" % (p.cam_pitch - pitch0))
	check(not Input.is_action_pressed("fire") and p.act.is_empty(), "drag_looks_around: looking never cuts")
	touch(1, a + Vector2(-120, 60), false)
	await frames(3)
	check(p.global_position.distance_to(x0) < 0.05, "drag_looks_around: looking doesn't move the player")
	# a tap on open ground does nothing at all
	touch(1, a, true)
	await frames(3)
	touch(1, a, false)
	await frames(3)
	check(p.act.is_empty() and none_held(), "drag_looks_around: a tap on open ground does nothing")


func move_and_look_together() -> void:
	await fresh()
	var s: Rect2 = tc.rect("stick")
	var c := s.get_center()
	var r := s.size.x / 2
	var a := Vector2(PHONE.x * 0.6, PHONE.y * 0.45)
	var yaw0: float = p.cam_yaw
	var x0: Vector3 = p.global_position
	touch(0, c, true)
	touch(1, a, true)
	await frames(1)
	for k in 8:
		drag(0, c + Vector2(0, -r * k / 8.0), c + Vector2(0, -r * (k + 1) / 8.0))
		drag(1, a + Vector2(-10.0 * k, 0), a + Vector2(-10.0 * (k + 1), 0))
		await frames(1)
	await secs(0.4)
	check(p.global_position.distance_to(x0) > 0.5, "move_and_look_together: moving with one thumb")
	check(p.cam_yaw > yaw0 + 0.2, "move_and_look_together: and looking with the other")
	touch(0, c + Vector2(0, -r), false)
	touch(1, a + Vector2(-80, 0), false)
	await secs(0.3)


func tap_cut_cuts() -> void:
	await fresh()
	await tap("cut")
	var cut := false
	for i in 20:
		if p.act.get("kind", "") == "cut":
			cut = true
			break
		await frames(1)
	check(cut, "tap_cut_cuts: a tap on Cut is a cut")
	check(p.drawn, "tap_cut_cuts: the first cut draws the sword")
	await secs(1.2)
	await tap("cut")
	var name := ""
	for i in 20:
		if p.act.get("kind", "") == "cut":
			name = p.act.name
			break
		await frames(1)
	check(name in p.CHAIN, "tap_cut_cuts: then a light cut (%s)" % name)


func hold_cut_heavy() -> void:
	await fresh()
	p.set_drawn(true)
	await frames(2)
	await tap("cut", 30)
	var name := ""
	for i in 20:
		if p.act.get("kind", "") == "cut":
			name = p.act.name
			break
		await frames(1)
	check(name == "C_Heavy", "hold_cut_heavy: holding Cut is the heavy cut (%s)" % name)


func block_and_parry() -> void:
	await fresh()
	p.set_drawn(true)
	await frames(2)
	var c: Vector2 = tc.rect("block").get_center()
	var pa0: float = p.parry_at
	touch(2, c, true)
	await secs(0.3)
	check(p.blocking, "block_and_parry: holding Block blocks")
	check(p.parry_at > pa0, "block_and_parry: pressing it parries first")
	touch(2, c, false)
	await frames(4)
	check(not p.blocking, "block_and_parry: letting go stops blocking")


func dodge_button() -> void:
	await fresh()
	p._dodge_cd = 0.0
	await tap("dodge", 2)
	var dodged := false
	for i in 10:
		if p.act.get("kind", "") == "dodge":
			dodged = true
			break
		await frames(1)
	check(dodged, "dodge_button: Dodge dodges")


func knife_button() -> void:
	await fresh()
	var k0: int = p.knives
	await tap("knife", 2)
	await secs(0.6)
	check(p.knives == k0 - 1, "knife_button: Knife throws one (%d -> %d)" % [k0, p.knives])


func crouch_button() -> void:
	await fresh()
	await tap("crouch", 2)
	check(p.crouched, "crouch_button: Crouch crouches")
	await tap("crouch", 2)
	check(not p.crouched, "crouch_button: again stands up")


func finish_only_when_possible() -> void:
	await fresh()
	check(not tc.shown("finish"), "finish_only_when_possible: no Finish with nobody to finish")
	var g = main.spawn("swordsman", p.global_position + Vector3(0, 0, -1.8))
	await frames(2)
	g.broken_t = 3.0
	await frames(3)
	check(tc.shown("finish"), "finish_only_when_possible: Finish shows beside a broken enemy")
	check(main.hud.prompt_label.text == "" or not main.hud.prompt_label.visible, "finish_only_when_possible: no 'F' key prompt on a phone")
	await tap("finish", 2)
	var fin := false
	for i in 10:
		if p.act.get("kind", "") == "finish":
			fin = true
			break
		await frames(1)
	check(fin, "finish_only_when_possible: Finish finishes")
	await secs(3.0)


func lock_tapping_wins() -> void:
	await fresh()
	var g = main.spawn("swordsman", p.global_position + Vector3(0, 0, -2.2))
	await frames(2)
	p.begin_lock(g)
	await frames(2)
	check(main.hud.lock_label.text.to_lower().contains("tap"), "lock_tapping_wins: the lock says tap (%s)" % main.hud.lock_label.text)
	g.broken_t = 2.0
	await frames(2)
	check(not tc.shown("finish"), "lock_tapping_wins: no Finish button over the lock meter")
	g.broken_t = 0.0
	var m0: float = p.lock.meter
	var c: Vector2 = tc.rect("cut").get_center()
	# quick taps: down and up inside the same frame still count
	for k in 6:
		touch(7, c, true)
		touch(7, c, false)
		await frames(4)
	check(not p.lock.is_empty() and p.lock.meter > m0 + 0.05, "lock_tapping_wins: quick taps push the meter (%.2f -> %.2f)" % [m0, p.lock.meter if not p.lock.is_empty() else -1.0])
	var won := false
	for k in 60:
		if p.lock.is_empty():
			won = p.act.get("name", "") == "Lock_Shove"
			break
		touch(7, c, true)
		await frames(2)
		touch(7, c, false)
		await frames(3)
	check(won, "lock_tapping_wins: tapping fast wins the lock")
	await secs(1.0)


func spawn_row() -> void:
	await fresh()
	check(not tc.shown("sp_swordsman"), "spawn_row: closed at first")
	await tap("spawn", 2)
	check(tc.shown("sp_swordsman") and tc.shown("sp_heal"), "spawn_row: Spawn opens the row")
	var kinds := {"sp_swordsman": "swordsman", "sp_spearman": "spearman", "sp_samurai": "samurai", "sp_archer": "archer"}
	for b in kinds:
		var n0 := guards().size()
		await tap(b, 2)
		var gs := guards()
		check(gs.size() == n0 + 1 and gs.any(func(g): return g.kind == kinds[b]), "spawn_row: %s spawns one (%d)" % [b, gs.size()])
	check(tc.shown("sp_swordsman"), "spawn_row: the row stays open to spawn more")
	p.hp = 20.0
	await tap("sp_heal", 2)
	check(p.hp == p.max_hp, "spawn_row: Heal heals")
	await tap("sp_clear", 2)
	await frames(2)
	check(guards().is_empty(), "spawn_row: Clear clears (%d)" % guards().size())
	await tap("spawn", 2)
	check(not tc.shown("sp_swordsman"), "spawn_row: Spawn again closes it")
	# a closed row's buttons can't be hit
	var n1 := guards().size()
	var c: Vector2 = tc.layout(Vector2(PHONE), true)["sp_archer"].get_center()
	touch(7, c, true)
	await frames(2)
	touch(7, c, false)
	await frames(2)
	check(guards().size() == n1, "spawn_row: closed, its buttons do nothing")


## A finger that starts on a button stays that button until it lifts, wherever it slides.
func finger_stays_on_its_button() -> void:
	await fresh()
	p.set_drawn(true)
	var c: Vector2 = tc.rect("cut").get_center()
	var b: Vector2 = tc.rect("block").get_center()
	touch(3, c, true)
	await frames(2)
	await slide(3, c, b)
	await frames(2)
	check(Input.is_action_pressed("fire") and not Input.is_action_pressed("aim"), "finger_stays_on_its_button: sliding off Cut onto Block is still Cut")
	touch(3, b, false)
	await frames(3)
	check(none_held(), "finger_stays_on_its_button: lifting lets go of Cut")
	await secs(1.0)


## The phone can cancel a touch (a call, a system swipe): it must let go like a lift.
func canceled_touch_lets_go() -> void:
	await fresh()
	var s: Rect2 = tc.rect("stick")
	var c := s.get_center()
	touch(0, c, true)
	await frames(1)
	await slide(0, c, c + Vector2(0, -s.size.y / 2))
	touch(2, tc.rect("block").get_center(), true)
	await frames(3)
	touch(0, c, false, true)
	touch(2, tc.rect("block").get_center(), false, true)
	await frames(3)
	check(none_held(), "canceled_touch_lets_go: nothing stays held")


func pause_lets_everything_go() -> void:
	await fresh()
	var s: Rect2 = tc.rect("stick")
	var c := s.get_center()
	touch(0, c, true)
	await frames(1)
	await slide(0, c, c + Vector2(0, -s.size.y / 2))
	touch(2, tc.rect("block").get_center(), true)
	await frames(3)
	await tap("pause", 2)
	check(paused, "pause_lets_everything_go: the pause button pauses")
	check(none_held(), "pause_lets_everything_go: nothing stays held while paused")
	check(Input.emulate_mouse_from_touch, "pause_lets_everything_go: menu buttons take taps while paused")
	# the fingers lift while paused; then resume
	touch(0, c, false)
	touch(2, tc.rect("block").get_center(), false)
	main._toggle_pause()
	await frames(3)
	check(not paused, "pause_lets_everything_go: resumes")
	check(not Input.emulate_mouse_from_touch, "pause_lets_everything_go: back to touch controls")
	check(none_held(), "pause_lets_everything_go: nothing held after resuming")
	await secs(0.4)
	check(hspeed() < 0.2, "pause_lets_everything_go: the player stops (%.2f)" % hspeed())


func portrait_hint() -> void:
	check(tc.hint(Vector2(390, 844)) != "", "portrait_hint: held upright, it asks to turn the phone")
	check(tc.hint(Vector2(844, 390)) == "", "portrait_hint: sideways, no hint")


## The render showed the row backwards (Heal ... Swordsman): it reads like the keys 1-4, 0, R.
func spawn_row_reads_in_order() -> void:
	for vs in [Vector2(640, 360), Vector2(844, 390), Vector2(1280, 720)]:
		var lay: Dictionary = tc.layout(vs, true)
		var order: Array = tc.SPAWNS.duplicate()
		order.sort_custom(func(a, b): return lay[a].position.y < lay[b].position.y - 1.0 or (absf(lay[a].position.y - lay[b].position.y) <= 1.0 and lay[a].position.x < lay[b].position.x))
		check(order == tc.SPAWNS, "spawn_row_reads_in_order %s: left to right %s" % [vs, order])


## The render showed the lock meter and its words across the fighters' legs on a wide phone
## screen: on a phone they sit above the fighters' heads.
func lock_meter_clear_of_fighters() -> void:
	await fresh()
	var g = main.spawn("swordsman", p.global_position + Vector3(0, 0, -2.2))
	await frames(2)
	p.begin_lock(g)
	await secs(0.8)
	var r: Rect2 = main.hud.lock_rect(Vector2(PHONE))
	var cam = p.cam
	var top := INF
	for f in [p, g]:
		top = minf(top, cam.unproject_position(f.head_pos() + Vector3(0, 0.25, 0)).y)
	check(r.end.y < top, "lock_meter_clear_of_fighters: meter and words end above the heads (%.0f vs %.0f)" % [r.end.y, top])
	check(r.position.y > tc.layout(Vector2(PHONE), true)["sp_heal"].end.y, "lock_meter_clear_of_fighters: and below the open spawn row")
	p.end_lock(true)
	await secs(1.0)


## The health lines, knives and lock meter: on screen and clear of the buttons, every shape.
func hud_fits_every_phone() -> void:
	for vs in SCREENS:
		var lay: Dictionary = tc.layout(vs, true)
		var screen := Rect2(Vector2.ZERO, vs)
		var st: Rect2 = main.hud.status_rect(vs)
		var lk: Rect2 = main.hud.lock_rect(vs)
		check(screen.encloses(st), "hud_fits_every_phone %s: health and knives on screen (%s)" % [vs, st])
		check(screen.encloses(lk), "hud_fits_every_phone %s: the lock meter on screen (%s)" % [vs, lk])
		for n in lay:
			if n == "stick_zone":
				continue
			check(not tc.overlaps(lay[n], st, n, "status"), "hud_fits_every_phone %s: health and knives clear of %s" % [vs, n])
			# Finish never shows in a lock (lock_tapping_wins checks it)
			if not n in tc.SPAWNS and n != "finish":
				check(not tc.overlaps(lay[n], lk, n, "lock"), "hud_fits_every_phone %s: the lock meter clear of %s" % [vs, n])
