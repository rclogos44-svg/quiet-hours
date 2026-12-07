extends SceneTree
## Contact sheet of a move: frames across, side view on top, front-quarter view below.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tools/anim_sheet.gd -- OUT_DIR Move[,Move2] [frames] ["t1;t2;..."]
## A paired move also shows its victim (Moves.PAIRS).

func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var names: PackedStringArray = args[1].split(",")
	var nf := int(args[2]) if args.size() > 2 else 6
	var times: PackedStringArray = args[3].split(";") if args.size() > 3 else PackedStringArray()
	if not times.is_empty():
		nf = times.size()
	DirAccess.make_dir_recursive_absolute(out)
	var lib := CharBuilder.anim_lib()
	var W := 300
	var H := 380
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.32, 0.35)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.45
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	w.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.55, 0.55)
	fl.material_override = fm
	w.add_child(fl)
	# grid lines every 0.5 m so heights and distances can be read
	for i in range(-8, 9):
		for axis in 2:
			var l := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.01, 0.002, 8) if axis == 0 else Vector3(8, 0.002, 0.01)
			l.mesh = bm
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color(0.35, 0.35, 0.35)
			l.material_override = lm
			l.position = Vector3(i * 0.5, 0.002, 0) if axis == 0 else Vector3(0, 0.002, i * 0.5)
			w.add_child(l)
	var cam := Camera3D.new()
	cam.fov = 42
	w.add_child(cam)
	for name in names:
		var a := CharBuilder.build("Male", "operator", ["Hair_SimpleParted", "Hair_Beard"])
		w.add_child(a)
		var v: Node3D = null
		var pair: Dictionary = Moves.PAIRS.get(name, {})
		if pair.has("victim"):
			v = CharBuilder.build("Male", "guard_m", ["Hair_Buzzed"])
			w.add_child(v)
			v.transform = pair.get("victim_xf", Transform3D.IDENTITY)
		var len: float = lib.get_animation(name).length
		var sheet := Image.create(W * nf, H * 2, false, Image.FORMAT_RGBA8)
		for f in nf:
			var t := len * f / float(maxi(nf - 1, 1))
			if not times.is_empty():
				t = float(times[f])
			for pair_node in [[a, name], [v, pair.get("victim", "")]]:
				if pair_node[0] == null:
					continue
				var ap: AnimationPlayer = pair_node[0].get_node("Anim")
				ap.play(pair_node[1])
				ap.seek(t, true)
				ap.pause()
			var mv: Vector3 = PoseAnim.sample(Moves.all()[name], t, "move") if Moves.all().has(name) else Vector3.ZERO
			a.position = mv
			for row in 2:
				var c: Vector3 = Vector3(0, 0.9, 0.6)
				if row == 0:
					cam.look_at_from_position(c + Vector3(5.2, 0.4, 0), c)
				else:
					cam.look_at_from_position(c + Vector3(-2.6, 0.7, 4.4), c)
				for i in 3:
					await process_frame
				var img := vp.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(f * W, row * H))
		sheet.save_png("%s/%s.png" % [out, name])
		a.queue_free()
		if v:
			v.queue_free()
		await process_frame
	quit()
