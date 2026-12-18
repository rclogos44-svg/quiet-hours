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
	var t0 := Time.get_ticks_msec()
	var body: Node = load("res://assets/chars/Superhero_Male_FullBody.gltf").instantiate()
	PoseAnim.init_from(body.get_node("Armature/Skeleton3D"))
	var moves := Moves.all()
	for n in moves:
		_lib.add_animation(n, PoseAnim.bake(moves[n]))
	body.free()
	# one line in the console, to watch the start-up cost in the browser
	print("Quiet Hours: %d moves baked in %d ms" % [moves.size(), Time.get_ticks_msec() - t0])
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


# ---------------------------------------------------------------- samurai fighters
## Who wears what. hakama: "long" to the ankle, "short" to the knee over shin wraps.
const FIGHTERS := {
	"ronin": {"outfit": "ronin", "hair": ["Hair_SimpleParted", "Hair_Beard"], "hair_color": Color(0.07, 0.055, 0.05),
		"hakama": "long", "cloth": Color(0.12, 0.12, 0.135)},
	"swordsman": {"outfit": "swordsman", "hair": ["Hair_Buzzed"], "hair_color": Color(0.06, 0.05, 0.045),
		"hakama": "short", "cloth": Color(0.17, 0.13, 0.1), "plate": Color(0.09, 0.075, 0.07), "lace": Color(0.36, 0.1, 0.08)},
	"spearman": {"outfit": "spearman", "hair": ["Hair_Buzzed"], "hair_color": Color(0.06, 0.05, 0.045),
		"hakama": "short", "cloth": Color(0.17, 0.15, 0.11), "plate": Color(0.11, 0.085, 0.06), "lace": Color(0.5, 0.36, 0.1)},
	"archer": {"outfit": "archer", "hair": ["Hair_Buzzed"], "hair_color": Color(0.06, 0.05, 0.045),
		"hakama": "long", "cloth": Color(0.15, 0.17, 0.145)},
	"samurai": {"outfit": "samurai", "hair": [], "hair_color": Color(0.05, 0.04, 0.04),
		"hakama": "short", "cloth": Color(0.075, 0.06, 0.06), "plate": Color(0.03, 0.028, 0.028), "lace": Color(0.3, 0.05, 0.045)},
}

static var _shaders := {}


static func build_fighter(kind: String) -> Node3D:
	var f: Dictionary = FIGHTERS[kind]
	var root := build("Male", f.outfit, f.hair, f.hair_color)
	var parts: Array[Node3D] = []
	_hakama(root, f.hakama, f.cloth)
	match kind:
		"swordsman", "spearman":
			parts.append(_jingasa(root, f.plate))
			_do(root, f.plate, f.lace, 0.25, false)
			parts.append_array(_kusazuri(root, f.plate, f.lace, 5, 0.19, 0.25))
			_suneate(root, f.plate)
		"samurai":
			_do(root, f.plate, f.lace, 0.85, true)
			parts.append_array(_sode(root, f.plate, f.lace))
			parts.append_array(_kusazuri(root, f.plate, f.lace, 7, 0.26, 0.85))
			_kabuto(root, f.plate, f.lace)
			_suneate(root, f.plate)
		"archer":
			_hachimaki(root)
			_quiver(root)
	root.set_meta("armour_parts", parts)
	root.set_meta("kind", kind)
	return root


## A mesh fixed to a bone, placed in bind-pose character space (the body faces +Z).
static func _on_bone(root: Node3D, bone: String, mesh: Mesh, mat: Material, rest_xf: Transform3D) -> MeshInstance3D:
	var skel: Skeleton3D = root.get_node("Armature/Skeleton3D")
	var att: BoneAttachment3D = skel.get_node_or_null("Att_" + bone)
	if att == null:
		att = BoneAttachment3D.new()
		att.name = "Att_" + bone
		att.bone_name = bone
		skel.add_child(att)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = skel.get_bone_global_rest(skel.find_bone(bone)).affine_inverse() * rest_xf
	att.add_child(mi)
	return mi


static func _cone(r_top: float, r_bot: float, h: float, sides := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = sides
	c.rings = 2
	c.cap_top = false
	c.cap_bottom = false
	return c


## An open band (part of a cone) facing +Z when arc < 360: for helmet neck guards and masks.
static func _band(r_top: float, r_bot: float, h: float, arc_deg: float, back := false, segs := 18) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a0 := deg_to_rad(-arc_deg * 0.5) + (PI if back else 0.0)
	var a1 := deg_to_rad(arc_deg * 0.5) + (PI if back else 0.0)
	for i in segs:
		var u0 := lerpf(a0, a1, float(i) / segs)
		var u1 := lerpf(a0, a1, float(i + 1) / segs)
		var p := [Vector3(sin(u0) * r_top, h * 0.5, cos(u0) * r_top), Vector3(sin(u1) * r_top, h * 0.5, cos(u1) * r_top),
			Vector3(sin(u1) * r_bot, -h * 0.5, cos(u1) * r_bot), Vector3(sin(u0) * r_bot, -h * 0.5, cos(u0) * r_bot)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(float(i) / segs, 0.0 if k < 2 else 1.0))
			st.add_vertex(p[k])
	st.generate_normals()
	return st.commit()


## Plain, smooth cloth. Its hem trails the body a little: sway is set by a ClothSway (skeleton
## space, metres at the hem) and give scales it (a hem tucked into shin wraps moves less).
## One material per fighter, so each sways on its own.
static func _cloth_mat(c: Color, give: float) -> ShaderMaterial:
	if not _shaders.has("cloth"):
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode diffuse_burley, cull_disabled;
uniform vec3 base : source_color;
uniform vec3 sway = vec3(0.0);
uniform float give = 1.0;
void vertex() {
	VERTEX += sway * give * UV.y * UV.y;
}
void fragment() {
	ALBEDO = base * (FRONT_FACING ? 1.0 : 0.45);
	ROUGHNESS = 0.92;
}
"""
		_shaders["cloth"] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders["cloth"]
	m.set_shader_parameter("base", c)
	m.set_shader_parameter("give", give)
	return m


## Lacquered plates in rows, smooth: no grooves or brick grid. cover below 0.6: dark plates with
## a thin line of lacing between the rows; above: laced all over, rows parted by a thin dark line.
static func _armour_mat(plate: Color, lace: Color, cover: float) -> ShaderMaterial:
	var key := "arm" + str(plate) + str(lace) + str(cover)
	if _shaders.has(key):
		return _shaders[key]
	if not _shaders.has("armour"):
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode diffuse_burley, cull_disabled;
uniform vec3 plate : source_color;
uniform vec3 lace : source_color;
uniform float cover = 0.3;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float r = fract(lp.y / 0.05);
	float full = step(0.6, cover);
	vec3 row = mix(plate, lace, full);
	// each row a touch lighter at its top edge, and a thin soft line where two rows meet
	float shade = 0.9 + 0.1 * smoothstep(0.0, 0.6, r);
	float line = 1.0 - smoothstep(0.0, 0.07, r) * smoothstep(1.0, 0.93, r);
	vec3 c = mix(row * shade, mix(lace, plate * 0.6, full), line);
	ALBEDO = c;
	ROUGHNESS = mix(0.45, 0.85, full);
	SPECULAR = 0.35;
}
"""
		_shaders["armour"] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders["armour"]
	m.set_shader_parameter("plate", plate)
	m.set_shader_parameter("lace", lace)
	m.set_shader_parameter("cover", cover)
	_shaders[key] = m
	return m


## The hakama down the body, waist to hem, one row per height: [y, leg centre x, leg half-width,
## centre z, half-depth, legness]. Legness 0 is one round waist, 1 two separate legs. Fitted over
## the male body's legs with 3 cm or more to spare. Going down, the outer edge only ever widens
## to the knee (the long one to the hem; the short one gathers into the shin wraps below it).
const HAKAMA := {
	"long": [
		[1.045, 0.06, 0.12, -0.015, 0.14, 0.0],
		[0.95, 0.075, 0.14, -0.03, 0.155, 0.0],
		[0.86, 0.095, 0.14, -0.035, 0.155, 0.3],
		[0.76, 0.118, 0.118, -0.04, 0.152, 1.0],
		[0.66, 0.12, 0.125, -0.05, 0.15, 1.0],
		[0.54, 0.122, 0.135, -0.05, 0.155, 1.0],
		[0.42, 0.125, 0.15, -0.06, 0.165, 1.0],
		[0.25, 0.127, 0.168, -0.06, 0.18, 1.0],
		[0.12, 0.13, 0.185, -0.06, 0.195, 1.0],
	],
	# to the knee, gathered into the shin wraps
	"short": [
		[1.045, 0.06, 0.12, -0.015, 0.14, 0.0],
		[0.95, 0.075, 0.14, -0.03, 0.155, 0.0],
		[0.86, 0.095, 0.14, -0.035, 0.155, 0.3],
		[0.76, 0.118, 0.118, -0.04, 0.152, 1.0],
		[0.66, 0.12, 0.12, -0.05, 0.148, 1.0],
		[0.56, 0.122, 0.105, -0.055, 0.13, 1.0],
		[0.49, 0.127, 0.085, -0.068, 0.1, 1.0],
		[0.45, 0.128, 0.078, -0.072, 0.093, 1.0],
	],
}
## How much each hem trails the body.
const HAKAMA_GIVE := {"long": 1.0, "short": 0.35}
const HAKAMA_SEGS := 24
const HAKAMA_ROW := 0.025
## Where the legs part (top, bottom).
const HAKAMA_CROTCH := [0.83, 0.70]
static var _hakama_meshes := {}


## One smooth skinned piece over both legs: the waist rides the pelvis, each leg its thigh and
## then its shin, blended so it bends at the hip and knee with no seam.
static func _hakama(root: Node3D, kind: String, c: Color) -> void:
	var skel: Skeleton3D = root.get_node("Armature/Skeleton3D")
	if not _hakama_meshes.has(kind):
		_hakama_meshes[kind] = _hakama_mesh(skel, HAKAMA[kind])
	var made: Array = _hakama_meshes[kind]
	var mi := MeshInstance3D.new()
	mi.name = "Hakama"
	mi.mesh = made[0]
	mi.skin = made[1]
	mi.material_override = _cloth_mat(c, HAKAMA_GIVE[kind])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	var sway := ClothSway.new()
	sway.name = "ClothSway"
	sway.skel = skel
	sway.mat = mi.material_override
	skel.add_child(sway)


## A row's values at height y, by a smooth (Catmull-Rom) curve through the rows.
static func _hakama_row(rows: Array, y: float) -> Array:
	var n := rows.size()
	var i := 0
	while i < n - 2 and y < rows[i + 1][0]:
		i += 1
	var y0: float = rows[i][0]
	var y1: float = rows[i + 1][0]
	var t := clampf((y0 - y) / (y0 - y1), 0.0, 1.0)
	var out := [y]
	for f in range(1, 6):
		var p0: float = rows[i][f]
		var p1: float = rows[i + 1][f]
		var m0: float = (rows[i + 1][f] - rows[maxi(i - 1, 0)][f]) / (rows[maxi(i - 1, 0)][0] - rows[i + 1][0]) if i > 0 else (p1 - p0) / (y0 - y1)
		var m1: float = (rows[mini(i + 2, n - 1)][f] - rows[i][f]) / (rows[i][0] - rows[mini(i + 2, n - 1)][0]) if i + 2 < n else (p1 - p0) / (y0 - y1)
		var h := y0 - y1
		var t2 := t * t
		var t3 := t2 * t
		out.append((2 * t3 - 3 * t2 + 1) * p0 + (t3 - 2 * t2 + t) * h * m0 + (-2 * t3 + 3 * t2) * p1 + (t3 - t2) * h * m1)
	out[5] = clampf(out[5], 0.0, 1.0)
	return out


## The point at height y, angle a round the left leg (0 out to the side, PI/2 to the front).
## Above the crotch the two legs share one round waist, and each leg's inner side lies on the
## middle plane, unseen. s: 1 left leg, -1 right.
static func _hakama_point(rows: Array, y: float, a: float, s: float, inner_flat := true) -> Vector3:
	var r := _hakama_row(rows, y)
	var cx: float = r[1]
	var rx: float = r[2]
	var t: float = r[5]
	# outside, the waist's curve turns into the leg's; inside, the leg's curve slides out from
	# the middle, so the gap between the legs opens gently from the hips down to the crotch
	var x := lerpf((cx + rx) * cos(a), cx + rx * cos(a), t) if cos(a) >= 0.0 else t * cx + rx * cos(a)
	if t < 1.0 and inner_flat:
		x = maxf(x, 0.001)
	return Vector3(x * s, y, r[3] + r[4] * sin(a))


static func _hakama_mesh(skel: Skeleton3D, rows: Array) -> Array:
	var top: float = rows[0][0]
	var hem: float = rows[rows.size() - 1][0]
	# rows every 2.5 cm, twice as close where the legs part, so the arch between them is round
	var ys := PackedFloat32Array()
	var y_at := top
	while y_at > hem + 0.001:
		ys.append(y_at)
		y_at -= HAKAMA_ROW * (0.5 if y_at < HAKAMA_CROTCH[0] and y_at > HAKAMA_CROTCH[1] else 1.0)
	ys.append(hem)
	var n_rows := ys.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	var skin := Skin.new()
	for b in ["pelvis", "thigh_l", "calf_l", "thigh_r", "calf_r"]:
		skin.add_named_bind(b, skel.get_bone_global_rest(skel.find_bone(b)).affine_inverse())
	for leg in 2:
		var s := 1.0 if leg == 0 else -1.0
		var base := verts.size()
		for j in n_rows:
			var y := ys[j]
			var v := (top - y) / (top - hem)
			# the hips carry the waist; going down, the thigh takes over, then the shin
			var thigh := smoothstep(1.02, 0.82, y)
			var calf := smoothstep(0.62, 0.46, y)
			for k in HAKAMA_SEGS + 1:
				var a := TAU * k / HAKAMA_SEGS
				var p := _hakama_point(rows, y, a, s)
				# the normal of the smooth surface, before the inner side is laid flat
				var e := 0.004
				var da := _hakama_point(rows, y, a + e, s, false) - _hakama_point(rows, y, a - e, s, false)
				var dy := _hakama_point(rows, y + e, a, s, false) - _hakama_point(rows, y - e, a, s, false)
				var nrm := da.cross(dy).normalized()
				var r := _hakama_row(rows, y)
				var axis := Vector3(r[1] * r[5] * s, y, r[3])
				if nrm.dot(p - axis) < 0.0:
					nrm = -nrm
				verts.append(p)
				norms.append(nrm)
				uvs.append(Vector2(float(k) / HAKAMA_SEGS, v))
				bones.append_array([0, 1 + leg * 2, 2 + leg * 2, 0])
				weights.append_array([1.0 - thigh, thigh * (1.0 - calf), thigh * calf, 0.0])
		for j in n_rows - 1:
			for k in HAKAMA_SEGS:
				var a0 := base + j * (HAKAMA_SEGS + 1) + k
				var b0 := a0 + HAKAMA_SEGS + 1
				for tri in [[a0, b0, a0 + 1], [a0 + 1, b0, b0 + 1]]:
					# front faces wind clockwise seen from outside
					var fn := (verts[tri[1]] - verts[tri[0]]).cross(verts[tri[2]] - verts[tri[0]])
					if fn.dot(norms[tri[0]] + norms[tri[1]] + norms[tri[2]]) > 0.0:
						tri = [tri[0], tri[2], tri[1]]
					idx.append_array(tri)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return [mesh, skin]


static func _do(root: Node3D, plate: Color, lace: Color, cover: float, big: bool) -> void:
	var m := _armour_mat(plate, lace, cover)
	var h := 0.44 if big else 0.4
	_on_bone(root, "spine_02", _cone(0.2 if big else 0.19, 0.18, h, 20), m,
		Transform3D(Basis().scaled(Vector3(1, 1, 0.8)), Vector3(0, 1.04 + h * 0.5, -0.005)))
	# shoulder straps
	for s in [1.0, -1.0]:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.07, 0.025, 0.3)
		_on_bone(root, "spine_03", bm, m, Transform3D(Basis(), Vector3(0.11 * s, 1.48, -0.005)))


## Plates hanging around the hips from the bottom of the dō, a little flared.
static func _kusazuri(root: Node3D, plate: Color, lace: Color, n: int, h: float, cover: float) -> Array[Node3D]:
	var m := _armour_mat(plate, lace, cover)
	var out: Array[Node3D] = []
	var angs: Array = [-60.0, -30.0, 0.0, 30.0, 60.0] if n == 5 else [-75.0, -45.0, -15.0, 15.0, 45.0, 75.0, 180.0]
	for a in angs:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.13 if n == 5 else 0.12, h, 0.012)
		var r := deg_to_rad(a)
		var dir := Vector3(sin(r), 0, cos(r))
		var b := Basis(Vector3.UP, r) * Basis(Vector3.RIGHT, deg_to_rad(-11.0))
		var top := Vector3(0, 1.03, -0.02) + Vector3(dir.x * 0.2, 0, dir.z * 0.165)
		var mi := _on_bone(root, "pelvis", bm, m, Transform3D(b, top + b * Vector3(0, -h * 0.5, 0)))
		mi.name = "Kusazuri%d" % out.size()
		out.append(mi)
	return out


static func _sode(root: Node3D, plate: Color, lace: Color) -> Array[Node3D]:
	var m := _armour_mat(plate, lace, 0.85)
	var out: Array[Node3D] = []
	for s in [1.0, -1.0]:
		var side := "l" if s > 0 else "r"
		var bm := BoxMesh.new()
		bm.size = Vector3(0.025, 0.25, 0.22)
		# in the T-pose the outside of the upper arm faces up: the plate lies over it, its rows
		# running along the arm so they hang down when the arm drops
		var b := Basis(Vector3(0, 0, 1), deg_to_rad(-90.0 * s))
		var mi := _on_bone(root, "upperarm_" + side, bm, m, Transform3D(b, Vector3(0.33 * s, 1.52, -0.06)))
		mi.name = "Sode_" + side
		out.append(mi)
	return out


static func _kabuto(root: Node3D, plate: Color, lace: Color) -> void:
	var iron := _gm(Color(0.05, 0.045, 0.045), 0.35, 0.5)
	var bowl := SphereMesh.new()
	bowl.radius = 0.13
	bowl.height = 0.13
	bowl.is_hemisphere = true
	bowl.radial_segments = 18
	bowl.rings = 6
	_on_bone(root, "Head", bowl, _armour_mat(plate * 1.4, plate * 2.2, 0.0), Transform3D(Basis().scaled(Vector3(1, 0.9, 1.08)), Vector3(0, 1.735, 0.0)))
	var brim := _on_bone(root, "Head", _band(0.135, 0.15, 0.02, 120.0), iron, Transform3D(Basis(), Vector3(0, 1.73, 0.01)))
	brim.name = "Mabizashi"
	var sm := _armour_mat(plate, lace, 0.85)
	for i in 3:
		var y := 1.71 - i * 0.05
		_on_bone(root, "Head", _band(0.135 + i * 0.03, 0.165 + i * 0.03, 0.055, 250.0, true), sm,
			Transform3D(Basis().scaled(Vector3(1, 1, 1.05)), Vector3(0, y, -0.01)))
	for s in [1.0, -1.0]:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.012, 0.06, 0.07)
		_on_bone(root, "Head", bm, sm, Transform3D(Basis(Vector3.UP, deg_to_rad(40.0 * s)), Vector3(0.15 * s, 1.705, 0.05)))
	# face mask over the mouth and chin, and a throat guard below it
	_on_bone(root, "Head", _band(0.085, 0.075, 0.075, 170.0), iron, Transform3D(Basis(), Vector3(0, 1.645, 0.02)))
	_on_bone(root, "Head", _band(0.09, 0.115, 0.06, 220.0), sm, Transform3D(Basis(), Vector3(0, 1.585, 0.0)))


static func _jingasa(root: Node3D, plate: Color) -> Node3D:
	var hat := _on_bone(root, "Head", _cone(0.03, 0.28, 0.095, 20), _gm(plate * 1.2, 0.3, 0.05),
		Transform3D(Basis(), Vector3(0, 1.79, 0.0)))
	(hat.mesh as CylinderMesh).cap_bottom = true
	hat.name = "Jingasa"
	return hat


static func _suneate(root: Node3D, plate: Color) -> void:
	var m := _gm(plate * 1.15, 0.3, 0.1)
	for s in [1.0, -1.0]:
		var side := "l" if s > 0 else "r"
		_on_bone(root, "calf_" + side, _band(0.06, 0.055, 0.3, 160.0, false, 16), m, Transform3D(Basis(), Vector3(0.114 * s, 0.3, -0.02)))


static func _hachimaki(root: Node3D) -> void:
	var t := TorusMesh.new()
	t.inner_radius = 0.093
	t.outer_radius = 0.105
	t.rings = 18
	t.ring_segments = 6
	_on_bone(root, "Head", t, _gm(Color(0.82, 0.8, 0.75), 0.9), Transform3D(Basis().scaled(Vector3(1, 1, 1.12)), Vector3(0, 1.745, 0.0)))


static func _quiver(root: Node3D) -> void:
	var wood := _gm(Color(0.2, 0.13, 0.08), 0.6)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.11, 0.5, 0.07)
	var b := Basis(Vector3(0, 0, 1), deg_to_rad(-18.0))
	_on_bone(root, "spine_03", bm, wood, Transform3D(b, Vector3(-0.05, 1.18, -0.19)))
	var cane := _gm(Color(0.62, 0.52, 0.34), 0.6)
	var fl := _gm(Color(0.85, 0.83, 0.78), 0.85)
	for i in 5:
		var off := Vector3(-0.035 + i * 0.018, 0, 0.0)
		var c := CylinderMesh.new()
		c.top_radius = 0.004
		c.bottom_radius = 0.004
		c.height = 0.26
		c.radial_segments = 5
		var p := Vector3(-0.05, 1.18, -0.19) + b * (Vector3(0, 0.37, 0) + off)
		_on_bone(root, "spine_03", c, cane, Transform3D(b, p))
		if i % 2 == 0:
			var q := BoxMesh.new()
			q.size = Vector3(0.016, 0.07, 0.003)
			_on_bone(root, "spine_03", q, fl, Transform3D(b, p + b * Vector3(0, 0.1, 0)))
