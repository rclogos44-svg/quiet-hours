extends SceneTree
## Which hand falls short, by how much, at the worst frames of each named move.
## godot --headless -s tools/reach_probe.gd -- Move[,Move2]
func _init() -> void:
	var body: Node = load("res://assets/chars/Superhero_Male_FullBody.gltf").instantiate()
	PoseAnim.init_from(body.get_node("Armature/Skeleton3D"))
	var M := Moves.all()
	var names: PackedStringArray = OS.get_cmdline_user_args()[0].split(",")
	for n in names:
		var m: Dictionary = M[n]
		var out := []
		var times := []
		for k in int(ceil(m.len * 15.0)) + 1:
			times.append(minf(k / 15.0, m.len))
		for key in m.keys:
			times.append(key[0])
		for t in times:
			var pose := PoseAnim.pose_at(m, t)
			var p2 := PoseAnim._weapon_to_ik(pose)
			var s := PoseAnim.solve(pose)
			for side in ["l", "r"]:
				var key: String = "hand_" + side
				if not (p2.get("ik", {}) as Dictionary).has(key):
					continue
				var want: Vector3 = p2.ik[key]
				var got: Vector3 = s.global_O[PoseAnim._idx[key]]
				var sh: Vector3 = s.global_O[PoseAnim._idx["upperarm_" + side]]
				var miss := want.distance_to(got)
				if miss > 0.015:
					out.append("  t=%.2f %s short %.3f  shoulder %s -> wrist target %s (%.3f, max 0.493)" % [t, side, miss, sh, want, sh.distance_to(want)])
		print(n, ": ", "ok" if out.is_empty() else "")
		for o in out.slice(0, 6):
			print(o)
	quit()
