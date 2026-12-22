extends SceneTree
## Saved checks for the test baseplate: spawning each enemy, clearing, falling and getting
## back up, the HUD, and mouse look.
## godot --headless --fixed-fps 60 -s tests/baseplate.gd
## Prints only problems and a one-line summary. Every bug found gets a check here.

var fails: Array[String] = []
var passes := 0
var G: Node
var main: Node
var p: Node
const KINDS := ["swordsman", "spearman", "samurai", "archer"]


func _init() -> void:
	# a script error ends _run early; never hang the run
	create_timer(240.0).timeout.connect(func():
		print("baseplate: timed out, %d passed, %d failed" % [passes, fails.size()])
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


func flat(a: Vector3) -> Vector3:
	return Vector3(a.x, 0, a.z)


## A key as the game gets it.
func key(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	main._unhandled_input(e)


func guards() -> Array:
	var out := []
	for g in get_nodes_in_group("guards"):
		if not g.is_queued_for_deletion():
			out.append(g)
	return out


func _run() -> void:
	await process_frame
	seed(20261209)
	G = root.get_node("Game")
	G.test_mode = true
	main = load("res://scripts/main.gd").new()
	root.add_child(main)
	current_scene = main
	await frames(3)
	main.start()
	await frames(3)
	p = main.player
	check(p != null and p.is_inside_tree(), "the baseplate starts with the player on it")
	# the test drives the controls (real input would overwrite them every frame)
	p.scripted = true

	await spawn_each_kind()
	await spawn_twelve_still_two_attackers()
	await clear_mid_lock()
	await death_and_back_up()
	await hud_lock_meter_shows()
	await sword_stays_out_after_a_swing()
	no_mouse_jump_after_capture()

	print("baseplate: %d passed, %d failed" % [passes, fails.size()])
	quit(1 if fails.size() > 0 else 0)


## An empty plate and a settled player (whatever move the last check left it in has ended).
func fresh() -> void:
	key("spawn0")
	await frames(3)
	for i in 180:
		if p.act.is_empty() and p.broken_t <= 0.0 and p._throw_t < 0.0:
			break
		await frames(1)
	p.global_position = Vector3(0, 0, 7)
	p.hp = p.max_hp
	p.max_hp = 100.0
	p.hp = 100.0


func spawn_each_kind() -> void:
	await fresh()
	for i in KINDS.size():
		key("spawn%d" % (i + 1))
		await frames(2)
	var gs := guards()
	check(gs.size() == 4, "spawn_each_kind: keys 1-4 spawn four enemies (%d)" % gs.size())
	var kinds := []
	for g in gs:
		kinds.append(g.kind)
		var d := flat(g.global_position - p.global_position).length()
		check(d >= 9.0 - 0.3 and d <= 12.0 + 0.3, "spawn_each_kind: %s spawns 9-12 m away (%.1f)" % [g.kind, d])
		var lim: float = load("res://scripts/level.gd").ARENA_R
		check(absf(g.global_position.x) <= lim and absf(g.global_position.z) <= lim, "spawn_each_kind: %s is on the plate (%s)" % [g.kind, g.global_position])
		for o in gs:
			if o != g:
				check(flat(o.global_position - g.global_position).length() >= 1.5, "spawn_each_kind: %s keeps 1.5 m from the next one" % g.kind)
	kinds.sort()
	var want := KINDS.duplicate()
	want.sort()
	check(kinds == want, "spawn_each_kind: 1 swordsman, 2 spearman, 3 samurai, 4 archer (%s)" % [kinds])
	var at := Vector3(3, 0, 3)
	var g2 = main.spawn("samurai", at)
	await frames(2)
	check(g2 != null and flat(g2.global_position).distance_to(flat(at)) < 0.3, "spawn_each_kind: a spawn can be placed")
	check(g2.armour > 0.0, "spawn_each_kind: the samurai wears armour")


func spawn_twelve_still_two_attackers() -> void:
	await fresh()
	p.max_hp = 99999.0
	p.hp = 99999.0
	for i in 12:
		main.spawn("swordsman")
	await frames(2)
	check(guards().size() == 12, "spawn_twelve_still_two_attackers: twelve on the plate (%d)" % guards().size())
	var most := 0
	var cuts := 0
	for f in 600:
		await frames(1)
		var n := 0
		for g in guards():
			if g.act.get("kind", "") == "cut":
				n += 1
				if g.act.t < 0.02:
					cuts += 1
		most = maxi(most, n)
	check(cuts > 0, "spawn_twelve_still_two_attackers: they attack (%d cuts)" % cuts)
	check(most <= 2, "spawn_twelve_still_two_attackers: at most two cut at once (%d)" % most)


func clear_mid_lock() -> void:
	await fresh()
	var g = main.spawn("swordsman", p.global_position + Vector3(0, 0, 2.2))
	await frames(2)
	# a knife out on the plate, and some blood
	p.ctl.knife = true
	await frames(2)
	p.ctl.knife = false
	await secs(0.6)
	check(p.knives == 4 and get_nodes_in_group("knives").size() == 1, "clear_mid_lock: a knife is out (%d)" % p.knives)
	load("res://scripts/fx.gd").blood(main, p.global_position + Vector3(0, 1.3, 0), Vector3(1, 0, 0))
	p.begin_lock(g)
	await frames(2)
	check(not p.lock.is_empty() and g.in_lock, "clear_mid_lock: locked")
	key("spawn0")
	await frames(3)
	check(guards().is_empty(), "clear_mid_lock: 0 clears the enemies (%d)" % guards().size())
	check(p.lock.is_empty() and p.act.get("kind", "") != "lock", "clear_mid_lock: the lock ends")
	check(get_nodes_in_group("projectiles").is_empty() and get_nodes_in_group("knives").is_empty(), "clear_mid_lock: no arrows or knives left")
	check(load("res://scripts/fx.gd").mark_count() == 0, "clear_mid_lock: no blood left")
	check(p.knives == 5, "clear_mid_lock: the knives are back (%d)" % p.knives)
	var x0: Vector3 = p.global_position
	p.ctl.move = Vector2(0, 1)
	await secs(0.5)
	p.ctl.move = Vector2.ZERO
	check(p.global_position.distance_to(x0) > 0.5, "clear_mid_lock: the player can move again")


func death_and_back_up() -> void:
	await fresh()
	var g = main.spawn("swordsman")
	main.spawn("archer")
	await frames(2)
	p.hp = 1.0
	var c: Dictionary = Duel.cut("C_Kesa", false)
	p.take_cut(c, g)
	await frames(2)
	check(p.dead, "death_and_back_up: the player falls")
	check(main.hud.big_text() == "You fell", "death_and_back_up: 'You fell' (%s)" % main.hud.big_text())
	await secs(1.6)
	check(p.dead, "death_and_back_up: still down before 2 s")
	await secs(0.6)
	check(not p.dead and p.hp == p.max_hp, "death_and_back_up: back up at full health after 2 s (%.0f)" % p.hp)
	check(p.collision_layer == 2 and not p.col.disabled, "death_and_back_up: solid again")
	check(p.weapon != null and is_instance_valid(p.weapon) and p.model.is_ancestor_of(p.weapon), "death_and_back_up: sword in hand")
	check(guards().size() == 2, "death_and_back_up: the enemies stay (%d)" % guards().size())
	check(main.hud.big_text() == "", "death_and_back_up: the text goes")
	p.hp = 20.0
	key("heal")
	await frames(1)
	check(p.hp == p.max_hp, "death_and_back_up: R heals (%.0f)" % p.hp)
	# the enemies fight on
	var cut := false
	for f in 600:
		await frames(1)
		for o in guards():
			if o.act.get("kind", "") in ["cut", "draw"]:
				cut = true
		if cut:
			break
	check(cut, "death_and_back_up: the enemies come on again")


func hud_lock_meter_shows() -> void:
	await fresh()
	var g = main.spawn("swordsman", p.global_position + Vector3(0, 0, 2.2))
	await frames(2)
	check(not main.hud.lock_shown(), "hud_lock_meter_shows: no meter without a lock")
	p.begin_lock(g)
	await frames(2)
	check(main.hud.lock_shown(), "hud_lock_meter_shows: the meter shows in a lock")
	check(main.hud.lock_label.text == "Spam left click", "hud_lock_meter_shows: it says so (%s)" % main.hud.lock_label.text)
	p.end_lock(true)
	await frames(2)
	check(not main.hud.lock_shown(), "hud_lock_meter_shows: gone after the lock")


## In the browser one huge jump after pointer lock threw the camera at the sky.
func no_mouse_jump_after_capture() -> void:
	var pitch0: float = p.cam_pitch
	p._look_grace = 0.0
	p.look(Vector2(0, -600))
	check(is_equal_approx(p.cam_pitch, pitch0), "no_mouse_jump_after_capture: a single huge mouse jump is ignored")
	p.look(Vector2(0, 10))
	check(p.cam_pitch < pitch0, "no_mouse_jump_after_capture: moving the mouse down looks down")
	p._look_grace = 0.2
	var pitch1: float = p.cam_pitch
	p.look(Vector2(0, 20))
	check(is_equal_approx(p.cam_pitch, pitch1), "no_mouse_jump_after_capture: mouse moves right after capture are ignored")
	p._look_grace = 0.0
	p.cam_pitch = pitch0


## On an empty plate every cut put the sword straight back: the calm timer that sheathes it
## after SHEATHE_AFTER seconds was never reset by swinging, so each tap was a draw cut.
func sword_stays_out_after_a_swing() -> void:
	await fresh()
	await secs(7.0)
	p.ctl.fire = true
	await frames(3)
	p.ctl.fire = false
	await frames(3)
	check(p.act.get("name", "") == "C_Draw", "sword_stays_out_after_a_swing: the first cut draws (%s)" % p.act.get("name", ""))
	for i in 120:
		if p.act.is_empty():
			break
		await frames(1)
	await secs(0.5)
	check(p.drawn, "sword_stays_out_after_a_swing: the sword stays out after the cut")
	p.ctl.fire = true
	await frames(3)
	p.ctl.fire = false
	await frames(3)
	check(p.act.get("name", "") in p.CHAIN, "sword_stays_out_after_a_swing: the next tap is a light cut (%s)" % p.act.get("name", ""))
	for i in 120:
		if p.act.is_empty():
			break
		await frames(1)
	await secs(p.SHEATHE_AFTER + 0.5)
	check(not p.drawn, "sword_stays_out_after_a_swing: and goes away after %.0f calm seconds" % p.SHEATHE_AFTER)
