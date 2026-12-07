extends SceneTree
func _init():
	var c := CharBuilder.build("Male", "operator", [])
	root.add_child(c)
	await process_frame
	var ap: AnimationPlayer = c.get_node("Anim")
	var sk: Skeleton3D = c.get_node("Armature/Skeleton3D")
	for an in ["Pistol_Aim_Neutral", "Pistol_Idle"]:
		ap.play(an); ap.seek(0.3, true); ap.pause()
		await process_frame
		var h := sk.get_bone_global_pose(sk.find_bone("hand_r"))
		var m := sk.get_bone_global_pose(sk.find_bone("middle_01_r")).origin
		var i := sk.get_bone_global_pose(sk.find_bone("index_01_r")).origin
		var th := sk.get_bone_global_pose(sk.find_bone("thumb_02_r")).origin
		print(an, " hand ", h.origin, " basis x ", h.basis.x, " y ", h.basis.y, " z ", h.basis.z)
		print("  middle ", m, " index ", i, " thumb ", th)
		# desired: gun forward +Z (character forward), up +Y
		var want := Basis(Vector3(1,0,0), Vector3(0,1,0), Vector3(0,0,1))
		var off := h.basis.inverse() * want
		var grip := (m + th) * 0.5
		print("  offset basis ", off, " grip local ", h.affine_inverse() * grip)
	quit()
