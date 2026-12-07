class_name CharBuilder
## Builds a dressed, animated human from the CC0 base characters and animation libraries.

static var _lib: AnimationLibrary
static var _mats := {}

const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Pistol_Idle",
	"Idle_TalkingPhone", "Idle_FoldArms", "Walk_Carry", "Idle_Shield", "Walk_Formal", "Idle_Torch",
	"Idle_Talking", "Jump", "Zombie_Idle"]


static func anim_lib() -> AnimationLibrary:
	if _lib:
		return _lib
	_lib = AnimationLibrary.new()
	for p in ["res://assets/anim/UAL1.glb", "res://assets/anim/UAL2.glb"]:
		var s: Node = load(p).instantiate()
		var ap: AnimationPlayer = s.get_node("AnimationPlayer")
		for n in ap.get_animation_list():
			if _lib.has_animation(n):
				continue
			var a: Animation = ap.get_animation(n).duplicate()
			# keep the character in place: drop root-bone translation tracks
			for t in range(a.get_track_count() - 1, -1, -1):
				var path := String(a.track_get_path(t))
				if path.ends_with(":root") and a.track_get_type(t) == Animation.TYPE_POSITION_3D:
					a.remove_track(t)
			a.loop_mode = Animation.LOOP_LINEAR if n in LOOPS else Animation.LOOP_NONE
			_lib.add_animation(n, a)
		s.free()
	# our own moves, baked from keyframed poses on the male skeleton
	var body: Node = load("res://assets/chars/Superhero_Male_FullBody.gltf").instantiate()
	PoseAnim.init_from(body.get_node("Armature/Skeleton3D"))
	var moves := Moves.all()
	for n in moves:
		_lib.add_animation(n, PoseAnim.bake(moves[n]))
	body.free()
	return _lib


static func _material(body: String, outfit: String) -> StandardMaterial3D:
	var key := body + outfit
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/chars/outfits/%s_albedo.png" % outfit)
	m.normal_enabled = true
	m.normal_texture = load("res://assets/chars/outfits/%s_normal.png" % body)
	m.normal_scale = 1.0
	m.roughness_texture = load("res://assets/chars/outfits/%s_rough.png" % outfit)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = 1.0
	m.rim_enabled = true
	m.rim = 0.08
	m.rim_tint = 0.7
	_mats[key] = m
	return m


## body: "Male" or "Female". hair: a file in assets/chars/hair without extension, or "".
static func build(body: String, outfit: String, hairs: Array, hair_color := Color(0.25, 0.18, 0.12)) -> Node3D:
	var root: Node3D = load("res://assets/chars/Superhero_%s_FullBody.gltf" % body).instantiate()
	var skel: Skeleton3D = root.get_node("Armature/Skeleton3D")
	var biggest: MeshInstance3D
	for c in skel.get_children():
		if c is MeshInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if biggest == null or c.mesh.get_faces().size() > biggest.mesh.get_faces().size():
				biggest = c
	biggest.material_override = _material(body, outfit)
	var brow := skel.get_node_or_null("Eyebrows") as MeshInstance3D
	if brow:
		var bm: Material = brow.mesh.surface_get_material(0)
		if bm is StandardMaterial3D:
			var b2: StandardMaterial3D = bm.duplicate()
			b2.albedo_color = hair_color * 0.8
			b2.albedo_texture = load("res://assets/chars/T_Hair_1_BaseColor.png")
			brow.material_override = b2
	var head := skel.find_bone("Head")
	var head_rest := skel.get_bone_global_rest(head)
	var att := BoneAttachment3D.new()
	att.name = "HeadAttach"
	att.bone_name = "Head"
	skel.add_child(att)
	for h in hairs:
		var hs: Node = load("res://assets/chars/hair/%s.gltf" % h).instantiate()
		for mi in hs.find_children("*", "MeshInstance3D", true, false):
			var mesh_i: MeshInstance3D = mi
			var copy := MeshInstance3D.new()
			copy.mesh = mesh_i.mesh
			copy.transform = head_rest.affine_inverse() * mesh_i.global_transform if mesh_i.is_inside_tree() else head_rest.affine_inverse() * _acc_xform(mesh_i, hs)
			var mat: Material = mesh_i.mesh.surface_get_material(0)
			if mat is StandardMaterial3D:
				var hm: StandardMaterial3D = mat.duplicate()
				hm.albedo_color = hair_color
				hm.roughness = 0.65
				copy.material_override = hm
			att.add_child(copy)
		hs.free()
	var ap := AnimationPlayer.new()
	ap.name = "Anim"
	root.add_child(ap)
	ap.root_node = NodePath("..")
	ap.add_animation_library("", anim_lib())
	return root


static func _acc_xform(n: Node, stop: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur := n
	while cur and cur != stop:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## A hand attachment for weapons.
static func attach(root: Node3D, bone: String, child: Node3D) -> BoneAttachment3D:
	var skel: Skeleton3D = root.get_node("Armature/Skeleton3D")
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	skel.add_child(att)
	att.add_child(child)
	return att


static func _gm(c: Color, r: float, m := 0.0) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.albedo_color = c
	s.roughness = r
	s.metallic = m
	return s


## Body armour or a hi-vis vest as real geometry on the chest bone, so clothing reads as
## clothing (not a painted bodysuit). Positions are in bind-pose model space (faces +Z).
static func add_gear(root: Node3D, body: String, kind: String) -> void:
	var skel: Skeleton3D = root.get_node("Armature/Skeleton3D")
	var bone := skel.find_bone("spine_03")
	var inv := skel.get_bone_global_rest(bone).affine_inverse()
	var att := BoneAttachment3D.new()
	att.bone_name = "spine_03"
	skel.add_child(att)
	var f := 0.0 if body == "Male" else 0.022   # chest depth
	var dy := 0.0 if body == "Male" else -0.03
	var parts := []
	if kind == "carrier":
		var nylon := _gm(Color(0.07, 0.075, 0.07), 0.85)
		var webbing := _gm(Color(0.04, 0.04, 0.04), 0.9)
		parts = [
			[Vector3(0, 1.27 + dy, 0.152 + f), Vector3(0.29, 0.30, 0.05), nylon],
			[Vector3(0, 1.30 + dy, -0.188), Vector3(0.29, 0.32, 0.045), nylon],
			[Vector3(0.178, 1.19 + dy, -0.02), Vector3(0.035, 0.14, 0.27), nylon],
			[Vector3(-0.178, 1.19 + dy, -0.02), Vector3(0.035, 0.14, 0.27), nylon],
			[Vector3(0.1, 1.495 + dy * 2, -0.025), Vector3(0.055, 0.028, 0.34), webbing],
			[Vector3(-0.1, 1.495 + dy * 2, -0.025), Vector3(0.055, 0.028, 0.34), webbing],
		]
		for x in [-0.085, 0.0, 0.085]:
			parts.append([Vector3(x, 1.19 + dy, 0.198 + f), Vector3(0.074, 0.12, 0.045), nylon])
			parts.append([Vector3(x, 1.245 + dy, 0.2 + f), Vector3(0.078, 0.02, 0.05), webbing])
		for yy in [1.32, 1.36, 1.40]:
			parts.append([Vector3(0, yy + dy, 0.178 + f), Vector3(0.27, 0.012, 0.004), webbing])
		parts.append([Vector3(0.11, 1.36 + dy, 0.19 + f), Vector3(0.05, 0.09, 0.03), webbing])  # radio
	else:
		var hv := _gm(Color(0.78, 0.85, 0.08), 0.75)
		hv.emission_enabled = true
		hv.emission = Color(0.6, 0.7, 0.05)
		hv.emission_energy_multiplier = 0.12
		var strip := _gm(Color(0.85, 0.86, 0.85), 0.25, 0.6)
		parts = [
			[Vector3(0.078, 1.26 + dy, 0.138 + f), Vector3(0.14, 0.38, 0.018), hv],
			[Vector3(-0.078, 1.26 + dy, 0.138 + f), Vector3(0.14, 0.38, 0.018), hv],
			[Vector3(0, 1.28 + dy, -0.172), Vector3(0.36, 0.40, 0.018), hv],
			[Vector3(0.2, 1.25 + dy, -0.02), Vector3(0.018, 0.28, 0.27), hv],
			[Vector3(-0.2, 1.25 + dy, -0.02), Vector3(0.018, 0.28, 0.27), hv],
			[Vector3(0.1, 1.49 + dy * 2, -0.02), Vector3(0.06, 0.02, 0.32), hv],
			[Vector3(-0.1, 1.49 + dy * 2, -0.02), Vector3(0.06, 0.02, 0.32), hv],
		]
		for yy in [1.15, 1.31]:
			parts.append([Vector3(0.078, yy + dy, 0.149 + f), Vector3(0.14, 0.035, 0.006), strip])
			parts.append([Vector3(-0.078, yy + dy, 0.149 + f), Vector3(0.14, 0.035, 0.006), strip])
			parts.append([Vector3(0, yy + 0.02 + dy, -0.183), Vector3(0.36, 0.035, 0.006), strip])
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		mi.mesh = bm
		mi.material_override = p[2]
		mi.transform = inv * Transform3D(Basis(), p[0])
		att.add_child(mi)
