extends SceneTree
## Renders the five samurai fighters side by side (front, three-quarter, back), armed.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tools/render_fighters.gd -- OUT_DIR [loco anim]

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame   # the Game autoload is in the tree by now
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/fighters"
	var an := args[1] if args.size() > 1 else "Idle"
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 760)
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
	sun.rotation_degrees = Vector3(-40, 25, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	w.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.55
	w.add_child(fill)
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_m.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.36, 0.34, 0.31)
	floor_m.material_override = fm
	w.add_child(floor_m)
	var kinds := ["ronin", "swordsman", "spearman", "archer", "samurai"]
	# loaded, not named: Actor uses the Game autoload, which a -s script cannot see at compile time
	var actor_s: GDScript = load("res://scripts/actor.gd")
	for i in kinds.size():
		var a: Node3D = actor_s.new()
		w.add_child(a)
		a.setup_fighter(kinds[i])
		a.position = Vector3(-2.4 + i * 1.2, 0, 0)
		a.rotation.y = PI   # face the camera (+Z)
		a.anim.loco(an)
	var cam := Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	for v in [[Vector3(0, 1.3, 6.3), "f1_front.png"], [Vector3(4.2, 1.5, 4.6), "f2_three_quarter.png"], [Vector3(0, 1.4, -6.3), "f3_back.png"]]:
		cam.position = v[0]
		cam.look_at(Vector3(0, 0.95, 0))
		for i in (40 if v[1] == "f1_front.png" else 4):
			await process_frame
		vp.get_texture().get_image().save_png(out + "/" + v[1])
	quit()
