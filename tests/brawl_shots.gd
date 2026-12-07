extends SceneTree
## Screenshots of the fighting, for a harsh look. Run under a display:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --fixed-fps 60 -s tests/brawl_shots.gd -- OUT_DIR

var main: Node
var p: Player
var out := "/tmp/shots"
var G: Node


func pframes(n: int) -> void:
	for i in n:
		await physics_frame


func snap(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])


func only(positions: Array) -> Array:
	for g in get_nodes_in_group("guards"):
		g.remove_from_group("guards")
		g.queue_free()
	await pframes(2)
	var res := []
	var i := 0
	for pos in positions:
		var g := Guard.new()
		main.add_child(g)
		g.global_position = pos
		g.setup(main.level, p, {"pts": [pos], "body": "Male" if i % 3 != 2 else "Female",
			"outfit": ["contractor", "guard_m", "guard_f"][i % 3], "brawl": true}, 0)
		g.punch_cd = 99.0
		g.stagger_t = 99.0
		res.append(g)
		i += 1
	await pframes(3)
	return res


func put(a: Node3D, pos: Vector3, look_at := Vector3.INF) -> void:
	a.global_position = pos
	a.velocity = Vector3.ZERO
	if look_at != Vector3.INF:
		var d := look_at - pos
		a.rotation.y = atan2(-d.x, -d.z)


func view(yaw: float, pitch := -0.22) -> void:
	p.cam_yaw = yaw
	p.cam_pitch = pitch
	p.cam_rig.global_position = p.global_position + Vector3(0, 1.62, 0)


## Do a takedown on a fresh victim and photograph it at the given move times.
func takedown_shot(kind: String, weapon: String, times: Array, names: Array, cam_yaw: float) -> void:
	var gs: Array
	if kind == "behind":
		gs = await only([Vector3(0, 0, -2)])
		put(gs[0], Vector3(0, 0, -2), Vector3(0, 0, -8))
		put(p, Vector3(0, 0, -0.6), Vector3(0, 0, -5))
	elif kind == "air":
		gs = await only([Vector3(0, 0, -4.2)])
		put(gs[0], Vector3(0, 0, -4.2), Vector3(0, 0, 0))
		put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	else:
		gs = await only([Vector3(0, 0, -1.6)])
		put(gs[0], Vector3(0, 0, -1.6), Vector3(0, 0, 0))
		put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	p.weapon = weapon
	p._weapon_visuals()
	view(cam_yaw)
	await pframes(20)
	var key := ""
	match kind:
		"behind":
			key = "backbreaker" if p._td_flip else "slam"
			p._td_flip = not p._td_flip
		"air":
			key = "superman" if p._air_flip else "flykick"
			p._air_flip = not p._air_flip
		"whip":
			key = "whip"
		_:
			key = "ko"
	var td: Dictionary = Player.TAKEDOWNS[key]
	if td.has("victim"):
		var g: Guard = gs[0]
		var dest := g.global_position - g.forward() * 0.45
		p.act = {"name": td.anim, "kind": "paired", "target": g, "t": 0.0, "hit": td.hit, "len": td.len,
			"yaw": g.rotation.y, "start": p.global_position, "dest": dest, "done": false, "md": {}}
		p.rotation.y = g.rotation.y
		g.paired_down(p, td.victim, dest, g.rotation.y)
		p.anim.full_once(td.anim)
	else:
		gs[0].held(td.hit + 0.2)
		p._begin(td.anim, "takedown", gs[0], td.hit, td.len, td.contact)
		p.act.fall = td.fall
		p.act.push = td.push
	var t := 0.0
	for i in times.size():
		var frames_to := int(round((times[i] - t) * 60.0))
		await pframes(frames_to)
		t = times[i]
		p.cam_yaw = cam_yaw
		await snap(names[i])
	while not p.act.is_empty():
		await pframes(1)


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	G = root.get_node("Game")
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	G.data = {"points": 1, "perks": [], "notoriety": 0, "runs": 0, "best": "", "brawl_best": 3}
	G.test_mode = true
	var ms: GDScript = load("res://scripts/main.gd")
	ms.mode = "job"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await pframes(30)
	main._show_title()
	await pframes(10)
	await snap("29_title")
	main.queue_free()
	await pframes(2)
	ms.mode = "brawl"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await pframes(10)
	main.start_brawl()
	main.auto_waves = false
	p = main.player
	p.scripted = true
	p.max_hp = 99999.0
	p.hp = 99999.0
	await pframes(90)
	await snap("30_arena")
	# a crowd circling, fists up
	var crowd := await only([Vector3(2, 0, -3), Vector3(-3, 0, -2), Vector3(0, 0, -5), Vector3(3.5, 0, 1)])
	for g in crowd:
		g.stagger_t = 0.0
	put(p, Vector3(0, 0, 1.5), Vector3(0, 0, -3))
	view(0.0)
	await pframes(150)
	view(0.0)
	await snap("31_crowd")
	# a wind-up with the counter bolt over the head
	var one: Array = await only([Vector3(0.5, 0, -1.4)])
	put(one[0], Vector3(0.5, 0, -1.4), Vector3(0, 0, 0))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	one[0].stagger_t = 0.0
	view(-0.3)
	await pframes(10)
	one[0]._start_swing()
	await pframes(33)
	await snap("32_windup_bolt")
	await pframes(60)
	# a roundhouse landing, with the combo count up
	one = await only([Vector3(0, 0, -1.5)])
	put(one[0], Vector3(0, 0, -1.5), Vector3(0, 0, 0))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	one[0].hp = 999.0
	p.combo_hits = 6
	p.combo_clock = 2.5
	p._begin("F_Roundhouse", "strike", one[0], 0.33, 0.72, 1.05)
	p.act.dmg = 1.0
	p.act.heavy = false
	view(0.9)
	await pframes(20)
	await snap("33_roundhouse")
	while not p.act.is_empty():
		await pframes(1)
	if args.size() > 1 and args[1] == "quick":
		quit()
		return
	# the takedowns
	await takedown_shot("behind", "fists", [0.3, 1.05, 1.5], ["34_slam_grab", "35_slam_press", "36_slam_down"], 1.2)
	await takedown_shot("behind", "fists", [0.75, 1.3, 2.1], ["37_bb_carry", "38_bb_knee", "39_bb_after"], 1.3)
	await takedown_shot("front", "fists", [0.3, 0.46], ["40_ko_windup", "41_ko_impact"], 1.3)
	await takedown_shot("air", "fists", [0.34], ["42_flykick"], 1.45)
	await takedown_shot("air", "fists", [0.31], ["43_superman"], 1.45)
	await takedown_shot("whip", "pistol", [0.28, 0.42], ["44_whip_up", "45_whip_hit"], 1.2)
	quit()
