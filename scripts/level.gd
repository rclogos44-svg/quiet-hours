class_name Level
extends Node3D
## The test baseplate: a plain lit plate with a 1 m grid, a painted ring and a low rim, under
## an even overcast light so every move reads. Built in code; the helpers below (boxes,
## cylinders, lights) are kept for the places built later.

const T := "res://assets/tex/"
const ARENA_R := 19.0         # half the width of the plate people can stand on
var lights: Array = []          # [{pos, range, energy, dir, cos}] lights placed with the helpers
var beams: Array = []           # [{from, to, near_fade}] visible light beams
var player_start := Vector3(0, 0, 7)
var player_start_yaw := 0.0
var mats := {}
var static_root: Node3D


func _ready() -> void:
	static_root = Node3D.new()
	static_root.name = "Static"
	add_child(static_root)
	_arena()


# ---------------------------------------------------------------- helpers

func _pbr(name: String, scale_m: float, tint := Color.WHITE, rough_mul := 1.0, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(T + name + "_albedo.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(T + name + "_normal.jpg")
	m.roughness_texture = load(T + name + "_rough.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = rough_mul
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / scale_m
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _flat(c: Color, rough := 0.6, metal := 0.0, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


func box(pos: Vector3, size: Vector3, mat: Material, collide := true, yaw := 0.0, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if collide:
		var sb := StaticBody3D.new()
		sb.add_to_group("navsrc")
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		sb.position = pos
		sb.rotation.y = yaw
		static_root.add_child(sb)
		sb.add_child(mi)
	else:
		mi.position = pos
		mi.rotation.y = yaw
		static_root.add_child(mi)
	return mi


func cyl(pos: Vector3, r: float, h: float, mat: Material, collide := true, sides := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = sides
	mi.mesh = cm
	mi.material_override = mat
	if collide:
		var sb := StaticBody3D.new()
		sb.add_to_group("navsrc")
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = r
		sh.height = h
		cs.shape = sh
		sb.add_child(cs)
		sb.position = pos
		static_root.add_child(sb)
		sb.add_child(mi)
	else:
		mi.position = pos
		static_root.add_child(mi)
	return mi


func spot(pos: Vector3, target: Vector3, color: Color, energy: float, rng: float, angle: float, shadow := false, cone := true) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.spot_range = rng
	l.spot_angle = angle
	l.spot_attenuation = 0.8
	l.spot_angle_attenuation = 0.6
	l.shadow_enabled = shadow
	l.shadow_bias = 0.04
	l.light_specular = 1.0
	add_child(l)
	l.look_at_from_position(pos, target, Vector3.UP if absf((target - pos).normalized().y) < 0.99 else Vector3.FORWARD)
	lights.append({"pos": pos, "range": rng, "energy": energy, "dir": (target - pos).normalized(), "cos": cos(deg_to_rad(angle))})
	if cone:
		_cone(pos, (target - pos).normalized(), rng * 0.85, angle, color)
	return l


func omni(pos: Vector3, color: Color, energy: float, rng: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	l.position = pos
	add_child(l)
	lights.append({"pos": pos, "range": rng, "energy": energy, "dir": Vector3.ZERO, "cos": -2.0})
	return l


## The visible beam under a lamp. It starts at the lens, stops just above the ground (so it
## never cuts through the floor with a hard edge), fades out along its length, and fades
## away near the camera so standing inside the beam does not fill the screen with a wedge.
func _cone(pos: Vector3, dir: Vector3, max_len: float, angle: float, color: Color) -> void:
	var length := max_len
	if dir.y < -0.05:
		length = minf(length, (pos.y - 0.3) / -dir.y)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color;
uniform float near_fade = 3.0;
varying float h;
void vertex() { h = UV.y; }
void fragment() {
	float edge = pow(abs(dot(NORMAL, VIEW)), 1.4);
	float fall = pow(1.0 - h, 1.25);
	float near = smoothstep(near_fade * 0.5, near_fade * 2.5, length(VERTEX));
	ALBEDO = col.rgb;
	ALPHA = col.a * edge * fall * near;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", Color(color.r, color.g, color.b, 0.16))
	m.set_shader_parameter("near_fade", 3.0)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.2
	cm.bottom_radius = tan(deg_to_rad(angle * 0.62)) * length
	cm.height = length
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 32
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	# cylinder's axis is Y; point -Y along dir
	mi.global_transform = Transform3D(b * Basis(Vector3.RIGHT, PI / 2.0), pos + dir * length * 0.5)
	beams.append({"from": pos, "to": pos + dir * length, "near_fade": 3.0})
	# soft glow at the lens, so the light reads as coming from the lamp
	var halo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.2, 2.2)
	halo.mesh = q
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.no_depth_test = false
	hm.disable_receive_shadows = true
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	gr.add_point(0.25, Color(1, 1, 1, 0.35))
	gt.gradient = gr
	hm.albedo_texture = gt
	hm.albedo_color = Color(color.r, color.g, color.b, 0.75)
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	halo.global_position = pos + dir * 0.15


# ---------------------------------------------------------------- the baseplate

## The plate: grey with a 1 m grid, a painted ring, a low rim and invisible walls, under
## an even overcast light.
func _arena() -> void:
	player_start = Vector3(0, 0, 7)
	player_start_yaw = 0.0
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.06, 0.07, 0.095)
	sm.sky_horizon_color = Color(0.2, 0.205, 0.22)
	sm.ground_bottom_color = Color(0.04, 0.04, 0.045)
	sm.ground_horizon_color = Color(0.14, 0.14, 0.15)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.43, 0.5)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.13, 0.135, 0.15)
	env.fog_density = 0.012
	env.fog_sky_affect = 0.3
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.light_energy = 1.5
	sun.rotation_degrees = Vector3(-58, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_blur = 1.2
	add_child(sun)
	# the plate
	var size := ARENA_R * 2.0 + 6.0
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	floor_mi.mesh = pm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley;
uniform float ring_r = 8.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float line(float v, float w) {
	float f = abs(fract(v - 0.5) - 0.5);
	float aa = fwidth(v) * 1.2;
	return 1.0 - smoothstep(w - aa, w + aa, f);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 p = wp.xz;
	vec3 base = vec3(0.19, 0.195, 0.2);
	// each 4 m panel a touch different, like real plate
	base *= 0.96 + 0.06 * hash(floor(p / 4.0));
	float g1 = max(line(p.x, 0.012), line(p.y, 0.012));
	float g4 = max(line(p.x / 4.0, 0.006), line(p.y / 4.0, 0.006));
	vec3 c = mix(base, base * 1.35, g1 * 0.7);
	c = mix(c, base * 1.6, g4);
	float r = length(p);
	float ring = 1.0 - smoothstep(0.06, 0.06 + fwidth(r) * 1.5, abs(r - ring_r));
	float spot = 1.0 - smoothstep(0.22, 0.22 + fwidth(r) * 1.5, r);
	c = mix(c, vec3(0.6), max(ring, spot) * 0.8);
	ALBEDO = c;
	ROUGHNESS = 0.82;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	floor_mi.material_override = m
	static_root.add_child(floor_mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(size, 1.0, size)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	static_root.add_child(body)
	# a low dark rim around the edge, and invisible walls just inside it
	var rim := _flat(Color(0.13, 0.135, 0.14), 0.7)
	var e := size / 2.0
	for side in [[Vector3(0, 0.12, -e), Vector3(size, 0.24, 0.5)], [Vector3(0, 0.12, e), Vector3(size, 0.24, 0.5)],
			[Vector3(-e, 0.12, 0), Vector3(0.5, 0.24, size)], [Vector3(e, 0.12, 0), Vector3(0.5, 0.24, size)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = side[1]
		mi.mesh = bm
		mi.material_override = rim
		mi.position = side[0]
		static_root.add_child(mi)
	for side in [[Vector3(0, 1.5, -ARENA_R - 0.5), Vector3(size, 3, 1)], [Vector3(0, 1.5, ARENA_R + 0.5), Vector3(size, 3, 1)],
			[Vector3(-ARENA_R - 0.5, 1.5, 0), Vector3(1, 3, size)], [Vector3(ARENA_R + 0.5, 1.5, 0), Vector3(1, 3, size)]]:
		var wb := StaticBody3D.new()
		var wc := CollisionShape3D.new()
		var wbs := BoxShape3D.new()
		wbs.size = side[1]
		wc.shape = wbs
		wb.position = side[0]
		wb.add_child(wc)
		static_root.add_child(wb)
