extends SceneTree
## Renders the sword fight on the baseplate for a harsh look: the five fighters, the stance,
## every cut at contact against its block, a parry, a guard break, a blade lock, a finisher,
## blood, the HUD in a fight, and a crowd of every kind.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --fixed-fps 60 -s tests/sword_shots.gd -- OUT_DIR

var out := "/tmp/sword_shots"
var main: Node
var p: Node
var cam: Camera3D
var fighter: GDScript
var staged: Array = []
## Where the staged pairs stand, away from the player.
const STAGE := Vector3(-9, 0, -6)


func _init() -> void:
	create_timer(400.0).timeout.connect(func(): print("sword_shots: timed out"); quit(1))
	_run()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func secs(s: float) -> void:
	await frames(int(round(s * 60.0)))


func snap(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out + "/" + name + ".png")


## The free camera, here, looking there; the HUD hidden.
func look(at: Vector3, target: Vector3) -> void:
	main.hud.visible = false
	cam.current = true
	cam.look_at_from_position(at, target)


## The game's own camera, HUD on.
func game_view() -> void:
	main.hud.visible = true
	p.cam.current = true


## A fighter with no brain at pos, facing toward face.
func make(kind: String, pos: Vector3, face: Vector3) -> Node:
	var a: CharacterBody3D = fighter.new()
	a.position = pos
	main.add_child(a)
	a.setup_fighter(kind)
	a.collision_layer = 4
	a.collision_mask = 1
	var d := face - pos
	a.rotation.y = atan2(-d.x, -d.z)
	staged.append(a)
	return a


func clear_stage() -> void:
	for a in staged:
		if is_instance_valid(a):
			a.queue_free()
	staged.clear()
	main.clear()
	await frames(2)


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else out
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	fighter = GDScript.new()
	fighter.source_code = "extends Actor\nfunc _physics_process(delta: float) -> void:\n\tact_step(delta)\n"
	fighter.reload()
	main = load("res://scripts/main.gd").new()
	root.add_child(main)
	current_scene = main
	await frames(2)
	main.start()
	p = main.player
	p.scripted = true
	main.hud.toast("", 0.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cam = Camera3D.new()
	cam.fov = 45
	main.add_child(cam)
	await frames(10)

	await lineup()
	await stance()
	await cuts()
	await parry()
	await guard_break()
	await blood()
	await lock()
	await finisher()
	await hud_fight()
	await crowd()
	print("sword_shots: done")
	quit()


func lineup() -> void:
	var kinds := ["ronin", "swordsman", "spearman", "samurai", "archer"]
	for i in kinds.size():
		var a = make(kinds[i], STAGE + Vector3(-2.4 + i * 1.2, 0, 0), STAGE + Vector3(-2.4 + i * 1.2, 0, 5))
		a.anim.footwork(Vector2.ZERO)
	await secs(0.5)
	look(STAGE + Vector3(0, 1.3, 6.4), STAGE + Vector3(0, 0.95, 0))
	await snap("01_fighters")
	look(STAGE + Vector3(4.6, 1.5, 4.4), STAGE + Vector3(0, 0.95, 0))
	await snap("02_fighters_three_quarter")
	await clear_stage()


func stance() -> void:
	p.global_position = Vector3(0, 0, 7)
	p.set_drawn(true)
	var g = main.spawn("swordsman", Vector3(0, 0, 4.2))
	g.atk_cd = 99.0
	await secs(1.0)
	game_view()
	await snap("03_stance_game_view")
	look(Vector3(3.4, 1.4, 5.6), Vector3(0, 1.0, 5.6))
	await snap("04_stance_side")
	await clear_stage()


func attacker_for(c: Dictionary, name: String) -> String:
	if name.begins_with("C_"):
		return "ronin"
	if c.style == "spear":
		return "spearman"
	return "samurai" if name == "H_Crush" else "swordsman"


## Each cut just before it lands, against a block at the height it comes in.
func cuts() -> void:
	var i := 0
	for name in Duel.CUTS:
		var c: Dictionary = Duel.CUTS[name]
		var a = make(attacker_for(c, name), STAGE, STAGE + Vector3(0, 0, 1))
		var b = make("swordsman", STAGE + Vector3(0, 0, float(c.reach)), STAGE)
		await frames(3)
		b.set_block(true, c.zone)
		await frames(8)
		a.play_act(name, "cut", b, {"contact": c.reach, "cut": c})
		# snap() runs two more frames, so the picture is the frame drawn as the blow lands
		while a.act.get("name", "") == name and a.act.t < float(a.act.land) - 2.0 / 60.0:
			await frames(1)
		var mid: Vector3 = (a.global_position + b.global_position) * 0.5
		var side: Vector3 = (b.global_position - a.global_position).cross(Vector3.UP).normalized()
		look(mid - side * 3.3 + Vector3(0, 1.3, 0), mid + Vector3(0, 1.1, 0))
		i += 1
		await snap("05_cut_%02d_%s" % [i, name])
		await clear_stage()


func parry() -> void:
	var a = make("swordsman", STAGE, STAGE + Vector3(0, 0, 1))
	var b = make("ronin", STAGE + Vector3(0, 0, 1.5), STAGE)
	await frames(5)
	var c: Dictionary = Duel.CUTS["C_Shomen"]
	a.play_act("C_Shomen", "cut", b, {"contact": c.reach, "cut": Duel.cut("C_Shomen", false)})
	while a.act.t < float(a.act.hit) - 0.08:
		await frames(1)
	b.press_parry()
	await secs(0.2)
	var mid: Vector3 = (a.global_position + b.global_position) * 0.5
	look(mid + Vector3(3.2, 1.3, 0.3), mid + Vector3(0, 1.1, 0))
	await snap("06_parry")
	await clear_stage()


func guard_break() -> void:
	var a = make("ronin", STAGE, STAGE + Vector3(0, 0, 1))
	var b = make("swordsman", STAGE + Vector3(0, 0, 1.5), STAGE)
	await frames(5)
	b.guard = 10.0
	b.set_block(true, "H")
	await frames(5)
	var c: Dictionary = Duel.cut("C_Heavy", true)
	a.play_act("C_Heavy", "cut", b, {"contact": c.reach, "cut": c})
	while a.act.t < float(a.act.hit) + 0.3:
		await frames(1)
	var mid: Vector3 = (a.global_position + b.global_position) * 0.5
	look(mid + Vector3(3.2, 1.3, -0.4), mid + Vector3(0, 1.0, 0))
	await snap("07_guard_break")
	await clear_stage()


func blood() -> void:
	var a = make("ronin", STAGE, STAGE + Vector3(0, 0, 1))
	var b = make("swordsman", STAGE + Vector3(0, 0, 1.5), STAGE)
	b.max_hp = 999.0
	b.hp = 999.0
	await frames(5)
	var c: Dictionary = Duel.cut("C_Kesa", true)
	a.play_act("C_Kesa", "cut", b, {"contact": c.reach, "cut": c})
	while a.act.t < float(a.act.hit) + 0.1:
		await frames(1)
	var mid: Vector3 = (a.global_position + b.global_position) * 0.5
	look(mid + Vector3(2.6, 1.4, 1.2), mid + Vector3(0, 1.0, 0))
	await snap("08_blood_cut")
	await secs(1.2)
	look(mid + Vector3(1.6, 2.2, 1.6), mid + Vector3(0, 0.2, 0))
	await snap("09_blood_ground")
	await clear_stage()


func lock() -> void:
	p.global_position = Vector3(0, 0, 7)
	p.cam_yaw = 0.0
	p.rotation.y = 0.0
	var g = main.spawn("samurai", Vector3(0, 0, 4.8))
	await frames(5)
	p.begin_lock(g)
	await secs(0.5)
	p.lock.meter = 0.62
	game_view()
	await snap("10_lock_game_view")
	look(Vector3(2.6, 1.5, 6.2), Vector3(0, 1.2, 5.9))
	await snap("11_lock_side")
	p.end_lock(true)
	await secs(0.6)
	await clear_stage()


func finisher() -> void:
	p.global_position = Vector3(0, 0, 7)
	p.cam_yaw = 0.0
	var g = main.spawn("swordsman", Vector3(0, 0, 5.2))
	await frames(5)
	g.break_guard()
	await frames(3)
	p.ctl.finish = true
	await frames(2)
	p.ctl.finish = false
	if p.act.get("kind", "") == "finish":
		while p.act.t < float(p.act.hit) + 0.05:
			await frames(1)
	game_view()
	await snap("12_finisher_game_view")
	look(Vector3(3.0, 1.4, 6.0), Vector3(0, 1.0, 6.0))
	await snap("13_finisher_side")
	await secs(2.0)
	await clear_stage()


func hud_fight() -> void:
	p.global_position = Vector3(0, 0, 7)
	p.cam_yaw = 0.0
	p.hp = 64.0
	p.guard = 55.0
	p.knives = 3
	p.set_drawn(true)
	var g = main.spawn("swordsman", Vector3(0.3, 0, 4.6))
	g.guard = 45.0
	main.spawn("samurai", Vector3(-2.2, 0, 3.4))
	# wait for a bolt over someone
	for f in 360:
		await frames(1)
		var any := false
		for o in get_nodes_in_group("guards"):
			if o.warn() > 0:
				any = true
		if any and p.lock_target != null:
			break
	game_view()
	await snap("14_hud_fight")
	await clear_stage()


func crowd() -> void:
	p.global_position = Vector3(0, 0, 7)
	p.cam_yaw = 0.0
	p.hp = 999.0
	p.max_hp = 999.0
	for k in ["swordsman", "spearman", "samurai", "archer", "swordsman", "spearman", "samurai", "archer"]:
		main.spawn(k)
	await secs(4.0)
	game_view()
	await snap("15_crowd_game_view")
	look(Vector3(9, 9, 20), Vector3(0, 0.5, 4))
	await snap("16_crowd_high")
