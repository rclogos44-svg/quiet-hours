extends SceneTree
func _init():
	for p in ["res://assets/chars/Superhero_Male_FullBody.gltf", "res://assets/anim/UAL1.glb"]:
		var s = load(p).instantiate()
		print("== ", p)
		_dump(s, 0)
		var ap = s.find_child("AnimationPlayer", true, false)
		if ap:
			var a = ap.get_animation(ap.get_animation_list()[1])
			print("anim ", ap.get_animation_list()[1], " tracks ", a.get_track_count(), " e.g. ", a.track_get_path(0), " ", a.track_get_path(1), " root ", ap.root_node)
	quit()
func _dump(n, d):
	if d < 5:
		print("  ".repeat(d), n.name, " (", n.get_class(), ")")
		for c in n.get_children():
			if not (c is Skeleton3D and d > 1) or true:
				if c.get_class() != "BoneAttachment3D":
					_dump(c, d + 1)
