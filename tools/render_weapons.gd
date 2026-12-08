extends SceneTree
## Renders the weapons, alone and held in a still pose, so Claude can critique them.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tools/render_weapons.gd -- OUT_DIR

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/weapons"
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(900, 700)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.2, 0.24, 0.3)
	sm.sky_horizon_color = Color(0.5, 0.52, 0.55)
	sm.ground_horizon_color = Color(0.3, 0.3, 0.3)
	sm.ground_bottom_color = Color(0.12, 0.12, 0.12)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 1.3
	w.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.6
	w.add_child(fill)
	var cam := Camera3D.new()
	w.add_child(cam)
	# 1: the weapons laid side by side
	var items := [Weapons.katana(), Weapons.saya(), Weapons.knife(), Weapons.arrow()]
	for i in items.size():
		var it: Node3D = items[i]
		w.add_child(it)
		it.position = Vector3(-0.3 + i * 0.2, 0.25 if i != 1 else 1.0, 0)
		it.rotation_degrees.y = 70
	cam.position = Vector3(0, 0.55, 1.15)
	cam.look_at(Vector3(0, 0.5, 0))
	await _shot(vp, out + "/w1_katana_saya_knife_arrow.png")
	for it in items:
		it.queue_free()
	var big := [Weapons.yari(), Weapons.yumi()]
	big[0].position = Vector3(-0.4, 0.5, 0)
	big[1].position = Vector3(0.4, 0.75, 0)
	big[1].rotation_degrees.y = 90
	for it in big:
		w.add_child(it)
	cam.position = Vector3(0, 1.1, 3.6)
	cam.look_at(Vector3(0, 1.05, 0))
	await _shot(vp, out + "/w2_yari_yumi.png")
	for it in big:
		it.queue_free()
	# 2: held, in a still chudan pose
	var c := CharBuilder.build("Male", "operator", [])
	w.add_child(c)
	var k := Weapons.katana()
	CharBuilder.attach(c, "hand_r", k)
	k.transform = PoseAnim.grip_xform("r")
	var pose := {"hips": Vector3(0, -0.06, 0), "fist_l": 0.75, "fist_r": 0.75,
		"w": Vector3(-0.04, 1.08, 0.36), "wd": Vector3(0.0, 0.55, 1.0), "we": Vector3(0, -1, 0.4), "two": Weapons.TWO_KATANA,
		"ik": {"foot_l": Vector3(0.13, 0.086, -0.18), "foot_r": Vector3(-0.12, 0.086, 0.14)}}
	var anim := PoseAnim.bake({"len": 0.1, "keys": [[0.0, pose]]})
	var ap: AnimationPlayer = c.get_node("Anim")
	var lib := AnimationLibrary.new()
	lib.add_animation("Hold", anim)
	ap.add_animation_library("t", lib)
	ap.play("t/Hold")
	for v in [[Vector3(-1.4, 1.3, 1.6), "w3_held_front34.png"], [Vector3(1.8, 1.2, 0.2), "w4_held_side.png"], [Vector3(-0.35, 1.25, 0.75), "w5_hands_close.png"]]:
		cam.position = v[0]
		cam.look_at(Vector3(0, 1.1, 0.25))
		await _shot(vp, out + "/" + v[1])
	quit()


func _shot(vp: SubViewport, path: String) -> void:
	for i in 4:
		await process_frame
	vp.get_texture().get_image().save_png(path)
