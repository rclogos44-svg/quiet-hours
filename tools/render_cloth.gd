extends SceneTree
## Close-ups of the fighters' clothes, held in poses that bend the hips and knees:
## the waist from the front, the legs from the side, a deep step, and a cut at its hit.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tools/render_cloth.gd -- OUT_DIR

var out := "/tmp/cloth"
var vp: SubViewport
var cam: Camera3D


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(1200, 800)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.34, 0.37)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.ambient_light_energy = 0.45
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
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.36, 0.34, 0.31)
	fl.material_override = fm
	w.add_child(fl)
	cam = Camera3D.new()
	cam.fov = 30
	w.add_child(cam)

	var kinds := ["ronin", "swordsman", "samurai"]
	var bodies: Array[Node3D] = []
	for i in kinds.size():
		var b := CharBuilder.build_fighter(kinds[i])
		if "nobody" in args:   # the clothes alone, to see what is the body showing through
			for mi in b.find_children("SuperHero_*", "MeshInstance3D", true, false):
				mi.visible = false
		b.position = Vector3(-1.4 + i * 1.4, 0, 0)
		w.add_child(b)
		bodies.append(b)
	var ap: AnimationPlayer = bodies[0].get_node("Anim")
	var names := ap.get_animation_list()
	print("anims: ", " ".join(names))
	# held poses: idle, a walk mid-stride, a deep cut at its hit
	var poses := [["Idle", 0.3], [_find(names, ["Walk"]), 0.25], [_find(names, ["C_Kesa", "Kesa"]), 0.55], [_find(names, ["C_Heavy", "Heavy"]), 0.55]]
	for pz in poses:
		if pz[0] == "":
			continue
		for b in bodies:
			var p: AnimationPlayer = b.get_node("Anim")
			p.play(pz[0])
			p.seek(p.current_animation_length * pz[1], true)
			p.pause()
		for i in 6:
			await process_frame
		var tag := String(pz[0]).to_lower()
		await shot(Vector3(0, 1.1, 5.2), Vector3(0, 0.75, 0), tag + "_front")
		await shot(Vector3(5.2, 1.0, 0.6), Vector3(0, 0.7, 0), tag + "_side")
		await shot(Vector3(-1.4, 1.15, 1.6), Vector3(-1.4, 0.85, 0), tag + "_waist")
	quit()


func _find(names: PackedStringArray, wants: Array) -> String:
	for want in wants:
		for n in names:
			if n == want:
				return n
	for want in wants:
		for n in names:
			if n.contains(want):
				return n
	return ""


func shot(at: Vector3, look: Vector3, name: String) -> void:
	cam.look_at_from_position(at, look)
	await process_frame
	await process_frame
	vp.get_texture().get_image().save_png(out + "/" + name + ".png")
