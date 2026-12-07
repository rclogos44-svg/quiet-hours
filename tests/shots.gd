extends SceneTree
## Screenshots of key moments, for looking at the game. Run under a display:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tests/shots.gd -- OUT_DIR

var main: Node
var p: Player
var out := "/tmp/shots"
var G: Node


func frames(n: int) -> void:
	for i in n:
		await process_frame


func snap(name: String) -> void:
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])


func aim_cam(target: Vector3) -> void:
	var d := target - p.cam.global_position
	p.cam_yaw = atan2(-d.x, -d.z)
	p.cam_pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	G = root.get_node("Game")
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	G.data = {"points": 3, "perks": ["soft_steps"], "notoriety": 0, "runs": 0, "best": ""}
	G.test_mode = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(30)
	main._show_title()
	await frames(10)
	await snap("01_title")
	main._show_prep()
	await snap("02_prep")
	G.test_mode = false
	main.start_mission()
	p = main.player
	p.scripted = true
	p.max_hp = 99999.0
	p.hp = 99999.0
	await frames(40)
	await snap("03_start")
	if args.size() > 1 and args[1] == "quick":
		quit()
		return
	if args.size() > 1 and args[1] == "lights":
		for gg in get_nodes_in_group("guards"):
			gg.process_mode = Node.PROCESS_MODE_DISABLED
		# standing inside a floodlight's beam, looking up past the lamp (the owner's bug view)
		p.global_position = Vector3(9.6, 0, 11.6)
		await frames(10)
		aim_cam(Vector3(16, 6.5, 2))
		await frames(30)
		await snap("20_under_flood")
		p.global_position = Vector3(12.5, 0, 7.0)
		await frames(10)
		aim_cam(Vector3(8, 8.0, 14))
		await frames(30)
		await snap("21_look_at_lamp")
		# the same lamp from across the yard
		p.global_position = Vector3(-6, 0, 20)
		await frames(10)
		aim_cam(Vector3(10, 3.5, 9))
		await frames(30)
		await snap("22_flood_far")
		quit()
		return
	# container lane at night with a guard ahead
	var g: Guard = main.get_node("Guard_yard_a")
	g.global_position = Vector3(-27, 0, 4)
	g.pts = [g.global_position]
	g.pt_i = 0
	g.post = true
	g.face_at = Vector3(-27, 0, -6)
	g.rotation.y = 0.0
	p.global_position = Vector3(-27.4, 0, 14.5)
	p.rotation.y = 0
	p.cam_yaw = 0.0
	p.cam_pitch = -0.12
	p.crouched = true
	p._set_crouch(true)
	await frames(40)
	await snap("04_lane_crouch")
	# behind the guard, takedown prompt
	for gg in get_nodes_in_group("guards"):
		gg.meter = 0.0
		gg.state = Guard.PATROL
	p.global_position = g.global_position + Vector3(0.2, 0, 1.6)
	p.cam_yaw = 0.25
	await frames(20)
	await snap("05_takedown_prompt")
	p.ctl.takedown = true
	await frames(1)
	p.ctl.takedown = false
	await frames(12)
	await snap("06_takedown")
	await frames(60)
	await snap("07_after_takedown")
	# warehouse interior
	p.crouched = false
	p._set_crouch(false)
	p.global_position = Vector3(2.2, 0, -14)
	p.cam_yaw = -PI / 2
	p.cam_pitch = -0.08
	await frames(40)
	await snap("08_warehouse")
	# aiming at the inside guard
	var gi: Guard = main.get_node("Guard_inside")
	gi.global_position = Vector3(12, 0, -10.6)
	gi.pts = [gi.global_position]
	gi.post = true
	gi.face_at = Vector3(20, 0, -10.6)
	p.global_position = Vector3(5, 0, -10.4)
	p.ctl.weapon = "pistol"
	await frames(2)
	p.ctl.weapon = ""
	p.ctl.aim = true
	for i in 30:
		aim_cam(gi.head_pos())
		await frames(1)
	await snap("09_aim")
	p.ctl.fire = true
	await frames(1)
	p.ctl.fire = false
	await frames(2)
	await snap("10_shot")
	p.ctl.aim = false
	# office and the ledger
	p.global_position = Vector3(25.0, 0, -22.6)
	var d := Vector3(27.6, 0.9, -25.6) - Vector3(25.0, 1.6, -22.6)
	p.cam_yaw = atan2(-d.x, -d.z)
	p.cam_pitch = -0.25
	await frames(40)
	await snap("11_office")
	# fist fight on the truck yard
	var gt: Guard = main.get_node("Guard_trucks")
	gt.global_position = Vector3(20, 0, 23.5)
	gt.pts = [gt.global_position]
	gt.post = true
	p.global_position = Vector3(20, 0, 22.2)
	p.rotation.y = PI
	p.cam_yaw = PI - 0.5
	p.cam_pitch = -0.1
	p.ctl.weapon = "fists"
	await frames(2)
	p.ctl.weapon = ""
	await frames(10)
	p.ctl.fire = true
	await frames(1)
	p.ctl.fire = false
	await frames(16)
	await snap("12_punch")
	# quay and the boat
	p.global_position = Vector3(-33, 0, -32.6)
	p.cam_yaw = PI * 0.35
	p.cam_pitch = -0.05
	await frames(40)
	await snap("13_quay")
	quit()
