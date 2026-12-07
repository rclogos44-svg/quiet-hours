extends SceneTree
## Renders characters from several angles to PNGs so Claude can look at them.
## xvfb-run -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tools/render_char.gd -- out_dir [anim] [time]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/render"
	var anim := args[1] if args.size() > 1 else "Idle"
	var t := float(args[2]) if args.size() > 2 else 0.4
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(560, 760)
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
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	w.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.5
	w.add_child(fill)
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 10)
	floor_m.mesh = pm
	w.add_child(floor_m)
	var chars := []
	var specs := [["Male", "operator", ["Hair_SimpleParted", "Hair_Beard"], -1.0],
		["Male", "guard_m", ["Hair_Buzzed"], 0.0],
		["Female", "guard_f", ["Hair_Buns"], 1.0]]
	for s in specs:
		var c := CharBuilder.build(s[0], s[1], s[2])
		w.add_child(c)
		c.position.x = s[3]
		chars.append(c)
	await process_frame
	for c in chars:
		var ap: AnimationPlayer = c.get_node("Anim")
		ap.play(anim)
		ap.seek(t, true)
		ap.pause()
	var cam := Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	var shots := {"front": [Vector3(0, 1.1, 5.2), Vector3(0, 0.95, 0)],
		"threequarter": [Vector3(3.8, 1.5, 3.8), Vector3(0, 0.95, 0)],
		"back": [Vector3(0.5, 1.3, -5.2), Vector3(0, 0.95, 0)],
		"face": [Vector3(-0.85, 1.7, 0.75), Vector3(-1.0, 1.62, 0)],
		"face2": [Vector3(0.15, 1.7, 0.75), Vector3(0.0, 1.62, 0)]}
	for k in shots:
		cam.look_at_from_position(shots[k][0], shots[k][1])
		cam.fov = 40 if not k.begins_with("face") else 30
		for i in 4:
			await process_frame
		vp.get_texture().get_image().save_png("%s/%s.png" % [out, k])
	quit()
