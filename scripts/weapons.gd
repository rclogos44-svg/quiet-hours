class_name Weapons
## The weapons, built in code at real size. Every weapon's origin is where the main hand holds
## it; +Y runs along the blade (or shaft, or bow) and +Z is the edge (or toward the target).

const KATANA_EDGE := Vector2(0.06, 0.76)   # where the cutting edge runs along +Y
const YARI_HEAD := Vector2(1.55, 1.85)
const TWO_KATANA := -0.155                 # the left hand, below the right
const TWO_YARI := 0.6                      # the left hand, ahead of the right
const BOW_TIPS := Vector2(-0.7, 1.3)
## The scabbard is thrust through the obi on the left hip, edge up: the hilt points forward
## and a little in, the tip back and down. Character space, standing at rest.
const SAYA_MOUTH := Vector3(0.15, 1.0, 0.12)
const SAYA_OUT := Vector3(-0.22, 0.42, 1.0)

static var _mats := {}


static func _mat(key: String, c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	_mats[key] = m
	return m


static func _steel() -> StandardMaterial3D:
	if _mats.has("steel"):
		return _mats.steel
	# not mirror-bright: it has to read as steel under any light, with or without a sky
	var m := _mat("steel", Color(0.86, 0.87, 0.88), 0.3, 0.78)
	m.vertex_color_use_as_albedo = true
	return m


static func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _cyl(r_top: float, r_bot: float, h: float, sides := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c


static func _marker(parent: Node3D, name: String, y: float) -> void:
	var m := Marker3D.new()
	m.name = name
	m.position = Vector3(0, y, 0)
	parent.add_child(m)


## A blade swept along +Y. profile(u) gives the cross-section at u in 0..1 as points in the
## XZ plane (closed loop); centre(u) bends it. Vertex colour carries a pale band at the edge.
static func _swept(y0: float, y1: float, steps: int, profile: Callable, centre: Callable, edge_band := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in steps + 1:
		var u := float(i) / steps
		var y := lerpf(y0, y1, u)
		var c: Vector2 = centre.call(u)
		var pts: Array = profile.call(u)
		var ring := []
		for p in pts:
			var q: Vector2 = p
			ring.append(Vector3(q.x + c.x, y, q.y + c.y))
		rings.append(ring)
	var n: int = (rings[0] as Array).size()
	for i in steps:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		for k in n:
			var k2 := (k + 1) % n
			var quad := [a[k], b[k], b[k2], a[k], b[k2], a[k2]]
			for v in quad:
				var vv: Vector3 = v
				var z_rel := vv.z - (centre.call(clampf(inverse_lerp(y0, y1, vv.y), 0, 1)) as Vector2).y
				var pale := edge_band > 0.0 and z_rel > edge_band
				st.set_color(Color(1.0, 1.0, 1.02) if pale else Color(0.74, 0.75, 0.77))
				st.add_vertex(vv)
	# cap the base
	var base: Array = rings[0]
	for k in range(1, n - 1):
		for v in [base[0], base[k + 1], base[k]]:
			st.set_color(Color(0.6, 0.6, 0.62))
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## The katana: a curved blade with a ridge and a pale tempered edge, a round guard, a collar, a
## wrapped grip and an end cap. blade=false gives just the hilt, for the sword in its scabbard.
static func katana(blade := true) -> Node3D:
	var k := Node3D.new()
	k.name = "Katana"
	var len := KATANA_EDGE.y - KATANA_EDGE.x
	if blade:
		var prof := func(u: float) -> Array:
			# width spine->edge narrows toward the point; the last 6% closes to the tip
			var w := lerpf(0.031, 0.024, u)
			var t := lerpf(0.0072, 0.0052, u)
			var tip := clampf((u - 0.94) / 0.06, 0.0, 1.0)
			w *= 1.0 - tip * 0.97
			t *= 1.0 - tip * 0.9
			var back := -w * 0.5
			var edge := w * 0.5
			var ridge := back + w * 0.36
			return [Vector2(0.0, edge), Vector2(t * 0.5, ridge), Vector2(t * 0.42, back),
				Vector2(-t * 0.42, back), Vector2(-t * 0.5, ridge)]
		var bend := func(u: float) -> Vector2:
			return Vector2(0.0, -0.06 * u * u)   # the point sweeps back toward the spine
		_mesh(k, _swept(KATANA_EDGE.x, KATANA_EDGE.y, 24, prof, bend, 0.0085), _steel())
	# habaki (collar), tsuba (guard), grip and cap
	_mesh(k, _cyl(0.012, 0.013, 0.026, 10), _mat("brass", Color(0.55, 0.42, 0.2), 0.35, 0.8), Vector3(0, 0.048, 0))
	var tsuba := _mesh(k, _cyl(0.038, 0.038, 0.006, 20), _mat("iron", Color(0.07, 0.065, 0.06), 0.5, 0.7), Vector3(0, 0.032, 0))
	tsuba.scale = Vector3(1.0, 1.0, 0.88)
	var grip := _mesh(k, _cyl(0.0135, 0.0145, 0.24, 12), _wrap_mat(), Vector3(0, -0.091, 0))
	grip.scale = Vector3(0.8, 1.0, 1.0)
	_mesh(k, _cyl(0.0125, 0.0135, 0.018, 12), _mat("iron", Color(0.07, 0.065, 0.06), 0.5, 0.7), Vector3(0, -0.218, 0))
	_marker(k, "Base", KATANA_EDGE.x)
	_marker(k, "Tip", KATANA_EDGE.y)
	if blade:
		k.set_meta("edge", KATANA_EDGE)
	k.set_meta("len", len)
	return k


## The grip wrap: dark cord crossing over pale ray skin, in diamonds.
static func _wrap_mat() -> ShaderMaterial:
	if _mats.has("wrap"):
		return _mats.wrap
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley;
uniform vec3 cord : source_color = vec3(0.05, 0.045, 0.05);
uniform vec3 skin : source_color = vec3(0.72, 0.69, 0.6);
void fragment() {
	vec2 p = vec2(UV.x * 4.0, UV.y * 9.0);
	float a = abs(fract(p.x + p.y) - 0.5);
	float b = abs(fract(p.x - p.y) - 0.5);
	float d = min(a, b);
	float on = smoothstep(0.17, 0.22, d);
	ALBEDO = mix(cord, skin, on * 0.85);
	ROUGHNESS = mix(0.8, 0.6, on);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	_mats.wrap = m
	return m


## The scabbard: black lacquer, its mouth at the origin, running down -Y (the sword goes in
## edge up). Hung on the left hip.
static func saya() -> Node3D:
	var s := Node3D.new()
	s.name = "Saya"
	var lac := _mat("lacquer", Color(0.035, 0.03, 0.03), 0.28, 0.1)
	var body := _mesh(s, _cyl(0.0175, 0.016, 0.74, 12), lac, Vector3(0, -0.37, 0))
	body.scale = Vector3(0.72, 1.0, 1.0)
	_mesh(s, _cyl(0.018, 0.018, 0.02, 12), _mat("horn", Color(0.14, 0.12, 0.1), 0.4), Vector3(0, -0.01, 0)).scale = Vector3(0.74, 1, 1)
	_mesh(s, _cyl(0.016, 0.014, 0.02, 12), _mat("horn", Color(0.14, 0.12, 0.1), 0.4), Vector3(0, -0.745, 0)).scale = Vector3(0.74, 1, 1)
	return s


## The spear: a dark shaft and a straight three-sided head.
static func yari() -> Node3D:
	var y := Node3D.new()
	y.name = "Yari"
	var shaft_len := YARI_HEAD.x - 0.05 + 0.45
	_mesh(y, _cyl(0.0145, 0.0165, shaft_len, 10), _mat("shaft", Color(0.16, 0.06, 0.04), 0.45, 0.05),
		Vector3(0, -0.45 + shaft_len * 0.5, 0))
	_mesh(y, _cyl(0.018, 0.0165, 0.06, 10), _mat("iron", Color(0.07, 0.065, 0.06), 0.5, 0.7), Vector3(0, YARI_HEAD.x - 0.03, 0))
	_mesh(y, _cyl(0.017, 0.017, 0.04, 10), _mat("iron", Color(0.07, 0.065, 0.06), 0.5, 0.7), Vector3(0, -0.43, 0))
	var prof := func(u: float) -> Array:
		var w := lerpf(0.013, 0.0, pow(u, 1.3))
		return [Vector2(0.0, w), Vector2(w * 0.87, -w * 0.5), Vector2(-w * 0.87, -w * 0.5)]
	var straight := func(_u: float) -> Vector2:
		return Vector2.ZERO
	_mesh(y, _swept(YARI_HEAD.x, YARI_HEAD.y, 8, prof, straight), _steel())
	_marker(y, "Base", YARI_HEAD.x)
	_marker(y, "Tip", YARI_HEAD.y)
	y.set_meta("edge", YARI_HEAD)
	return y


## The bow: tall and asymmetric, held a third of the way up. Its string is two thin pieces
## that set_string() moves to the drawing hand.
static func yumi() -> Node3D:
	var b := Node3D.new()
	b.name = "Yumi"
	var prof := func(u: float) -> Array:
		var w := 0.014 * (1.0 - 0.45 * absf(u - 0.35) / 0.65)
		var t := 0.011 * (1.0 - 0.4 * absf(u - 0.35) / 0.65)
		return [Vector2(-w, t), Vector2(w, t), Vector2(w, -t), Vector2(-w, -t)]
	var curve := func(u: float) -> Vector2:
		# the grip is the front of the bow; the limbs sweep back toward the string, then the
		# tips flick forward a little
		var y := lerpf(BOW_TIPS.x, BOW_TIPS.y, u)
		var span := BOW_TIPS.y if y > 0.0 else -BOW_TIPS.x
		var r := absf(y) / span
		return Vector2(0.0, -0.2 * r * r + 0.035 * pow(r, 8.0))
	var wood := _mat("bow", Color(0.36, 0.2, 0.09), 0.5)
	_mesh(b, _swept(BOW_TIPS.x, BOW_TIPS.y, 28, prof, curve), wood)
	_mesh(b, _cyl(0.016, 0.016, 0.12, 8), _mat("leather", Color(0.12, 0.08, 0.06), 0.8), Vector3(0, 0.0, 0.0))
	var top := Marker3D.new()
	top.name = "TopTip"
	top.position = Vector3(0, BOW_TIPS.y - 0.02, -0.2 + 0.035)
	b.add_child(top)
	var bot := Marker3D.new()
	bot.name = "BottomTip"
	bot.position = Vector3(0, BOW_TIPS.x + 0.02, -0.2 + 0.035)
	b.add_child(bot)
	var smat := _mat("string", Color(0.85, 0.82, 0.72), 0.7)
	for n in ["StringTop", "StringBottom"]:
		var mi := _mesh(b, _cyl(0.0015, 0.0015, 1.0, 4), smat)
		mi.name = n
	set_string(b, Vector3.INF)
	return b


## Point the bow's string at a nock point (bow-local), or rest it straight when INF.
static func set_string(bow: Node3D, nock: Vector3) -> void:
	var top: Vector3 = (bow.get_node("TopTip") as Node3D).position
	var bot: Vector3 = (bow.get_node("BottomTip") as Node3D).position
	if nock == Vector3.INF:
		nock = top.lerp(bot, 0.65)
	for pair in [["StringTop", top], ["StringBottom", bot]]:
		var mi: MeshInstance3D = bow.get_node(pair[0])
		var a: Vector3 = pair[1]
		var d := nock - a
		var l := maxf(d.length(), 0.001)
		var up := d / l
		var side := up.cross(Vector3(1, 0, 0))
		if side.length() < 0.01:
			side = up.cross(Vector3(0, 0, 1))
		side = side.normalized()
		mi.transform = Transform3D(Basis(side, up, side.cross(up)).scaled(Vector3(1, l, 1)), a + d * 0.5)


static func arrow() -> Node3D:
	var a := Node3D.new()
	a.name = "Arrow"
	_mesh(a, _cyl(0.004, 0.004, 0.9, 6), _mat("cane", Color(0.62, 0.52, 0.34), 0.6), Vector3(0, 0.45, 0))
	_mesh(a, _cyl(0.0, 0.007, 0.05, 6), _mat("iron", Color(0.07, 0.065, 0.06), 0.5, 0.7), Vector3(0, 0.925, 0))
	var feather := _mat("feather", Color(0.85, 0.83, 0.78), 0.85)
	feather.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var q := QuadMesh.new()
		q.size = Vector2(0.018, 0.12)
		var f := _mesh(a, q, feather, Vector3(0, 0.08, 0), Vector3(0, i * 120.0, 0))
		f.position += Basis(Vector3.UP, deg_to_rad(i * 120.0)) * Vector3(0.009, 0, 0)
	_marker(a, "Tip", 0.95)
	return a


## A plain throwing knife: a leaf blade and a cord-wrapped handle, 20 cm.
static func knife() -> Node3D:
	var k := Node3D.new()
	k.name = "Knife"
	var prof := func(u: float) -> Array:
		var w := 0.011 * sin(PI * clampf(u * 0.8 + 0.2, 0.0, 1.0))
		var t := 0.0025 * (1.0 - u)
		return [Vector2(0.0, w), Vector2(t, 0.0), Vector2(0.0, -w), Vector2(-t, 0.0)]
	var straight := func(_u: float) -> Vector2:
		return Vector2.ZERO
	_mesh(k, _swept(0.0, 0.12, 8, prof, straight), _steel())
	_mesh(k, _cyl(0.0075, 0.0075, 0.08, 8), _mat("cord", Color(0.1, 0.08, 0.07), 0.9), Vector3(0, -0.04, 0))
	_marker(k, "Tip", 0.12)
	return k
