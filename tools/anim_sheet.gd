extends SceneTree
## Contact sheet of a move, played by armed fighters: frames across, side view on top and a
## front-quarter view below. A cut shows its defender at contact distance in the matching block;
## a finisher shows its victim; the lock shows both fighters locked.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tools/anim_sheet.gd -- OUT_DIR Move[,Move2] [frames | "t1;t2;..." | hit]

func _init() -> void:
	_run()


func _kind_for(name: String) -> String:
	if name.begins_with("Sp"):
		return "spearman"
	if name.begins_with("Bow"):
		return "archer"
	if name.begins_with("H_"):
		return "samurai"
	return "ronin"


func _fighter(w: Node3D, kind: String) -> Actor:
	var a := Actor.new()
	w.add_child(a)
	a.setup_fighter(kind)
	a.anim.active = false
	return a


func _pose(a: Actor, anim: String, t: float) -> void:
	var ap: AnimationPlayer = a.model.get_node("Anim")
	ap.play(anim)
	ap.seek(t, true)
	ap.pause()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var names: PackedStringArray = args[1].split(",")
	var spec: String = args[2] if args.size() > 2 else "6"
	DirAccess.make_dir_recursive_absolute(out)
	var M := Moves.all()
	var W := 360
	var H := 400
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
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
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	w.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14, 14)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.5, 0.49, 0.46)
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
	cam.fov = 40
	w.add_child(cam)
	for name in names:
		var m: Dictionary = M[name]
		var a := _fighter(w, _kind_for(name))
		a.rotation.y = PI
		# the partner: a defender in the block for a cut, the victim of a finisher, the other side of a lock
		var b: Actor = null
		var b_anim := ""
		var b_z := 0.0
		if Moves.CUTS.has(name):
			var info: Dictionary = Moves.CUTS[name]
			b = _fighter(w, "swordsman")
			b_anim = Moves.BLOCKS[info.zone]
			b_z = PoseAnim.sample(m, m.hit, "move").z + Moves.CONTACT[info.reach]
		elif Moves.FINISHERS.has(name):
			b = _fighter(w, "swordsman")
			b_anim = Moves.FINISHERS[name].victim
			b_z = Moves.FINISHERS[name].dist
		elif name.begins_with("Lock_"):
			b = _fighter(w, "swordsman")
			b_anim = "Lock_Hold"
			b_z = Moves.LOCK_DIST
		if b:
			b.position = Vector3(0, 0, b_z)
		var times: Array = []
		if spec == "hit":
			times = [m.hit]
		elif spec.contains(";") or spec.contains("."):
			for x in spec.split(";"):
				times.append(float(x))
		else:
			var nf := int(spec)
			for f in nf:
				times.append(m.len * f / float(maxi(nf - 1, 1)))
		var sheet := Image.create(W * times.size(), H * 2, false, Image.FORMAT_RGBA8)
		for f in times.size():
			var t: float = times[f]
			_pose(a, name, t)
			a.position = PoseAnim.sample(m, t, "move")
			if b:
				_pose(b, b_anim, t if b_anim != "Lock_Hold" and not b_anim.begins_with("Blk") else 0.0)
			var c := Vector3(0, 1.1, (b_z * 0.5) if b else 0.4)
			for row in 2:
				if row == 0:
					cam.look_at_from_position(c + Vector3(4.6, 0.25, 0), c)
				else:
					cam.look_at_from_position(c + Vector3(-2.6, 0.6, -3.4), c)
				for i in 3:
					await process_frame
				var img := vp.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(f * W, row * H))
		sheet.save_png("%s/%s.png" % [out, name])
		a.queue_free()
		if b:
			b.queue_free()
		await process_frame
	quit()
