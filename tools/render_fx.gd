extends SceneTree
## Renders the fight effects up close: the archer's string at full draw, a knife in the hand
## mid-throw, a cut's blood and the marks it leaves, and a parry's sparks.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --fixed-fps 60 -s tools/render_fx.gd -- OUT_DIR

var vp: SubViewport
var cam: Camera3D
var out := "/tmp/fx"


func _init() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func shot(at: Vector3, look: Vector3, name: String) -> void:
	cam.position = at
	cam.look_at(look)
	cam.current = true
	await process_frame
	await process_frame
	vp.get_texture().get_image().save_png(out + "/" + name)


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else out
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(1000, 640)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	current_scene = w
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.45, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	w.add_child(sun)
	var floor_ := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	fs.shape = box
	fs.position.y = -0.5
	floor_.add_child(fs)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fm.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.47, 0.42)
	fm.material_override = mat
	floor_.add_child(fm)
	w.add_child(floor_)
	cam = Camera3D.new()
	cam.fov = 45
	w.add_child(cam)

	# the player, for knives (its own camera is turned off below)
	var p = load("res://scripts/player.gd").new()
	p.position = Vector3(0, 0, 0)
	w.add_child(p)
	p.setup(null)
	p.scripted = true
	p.rotation.y = PI
	p.cam_yaw = PI
	# an archer that does nothing on its own, drawing
	var g = load("res://scripts/guard.gd").new()
	g.position = Vector3(6, 0, 0)
	w.add_child(g)
	g.setup_enemy(null, p, "archer")
	g.player = null
	g.rotation.y = -PI * 0.5
	await frames(10)

	g.play_act("Bow_Draw", "draw", null, {"speed": 1.0})
	await frames(int(float(g.act.len) * 60.0) - 3)
	await shot(g.global_position + Vector3(-1.3, 1.6, -1.6), g.global_position + Vector3(0, 1.4, 0), "fx1_full_draw.png")

	# held two frames: a press set from an idle frame is gone before one physics step sees it
	p.ctl.knife = true
	await frames(2)
	p.ctl.knife = false
	await frames(11)
	await shot(p.global_position + Vector3(-1.4, 1.6, 1.9), p.global_position + Vector3(0, 1.35, 0), "fx2_knife_in_hand.png")
	await frames(60)

	var Fx = load("res://scripts/fx.gd")
	var at := Vector3(-3, 1.3, 3)
	for i in 3:
		Fx.blood(w, at + Vector3(0, -i * 0.15, 0), Vector3(1, 0, 0.3))
		await frames(4)
	await frames(3)
	await shot(at + Vector3(0.6, 0.6, 2.6), at + Vector3(0.6, -0.6, 0), "fx3_blood_spray.png")
	await frames(90)
	await shot(at + Vector3(0.6, 1.6, 1.6), at + Vector3(0.6, -1.2, 0), "fx4_blood_marks.png")

	var sp := Vector3(3, 1.4, 4)
	Fx.sparks(w, sp, Vector3(0, 0, 1), true)
	await frames(4)
	await shot(sp + Vector3(0.4, 0.2, 2.2), sp, "fx5_parry_sparks.png")
	quit()
