class_name Level
extends Node3D
## Pier 9: a rain-soaked container port at night. Built in code from boxes with real PBR
## textures (Poly Haven, CC0), sodium floodlights, moonlight, rain and a navmesh.

const T := "res://assets/tex/"

const MOON := 0.55            # moonlight; a little brighter so the dark stays readable
static var arena := false     # build the brawl baseplate instead of Pier 9
const ARENA_R := 19.0         # half the width of the plate people can stand on
var lights: Array = []          # [{pos, range, energy, dir, cos}] for stealth visibility
var beams: Array = []           # [{from, to, near_fade}] visible light beams, for tests
var patrols: Dictionary = {}    # name -> {points, idle_anim, wait}
var player_start := Vector3(-38.5, 0, 32.4)
var player_start_yaw := 0.0
var objective_pos := Vector3(27.6, 0.82, -25.6)
var exit_pos := Vector3(-38.0, 0, -33.6)
var nav: NavigationRegion3D
var mats := {}
var static_root: Node3D
var rain: GPUParticles3D
var _blink: Array = []
var _t := 0.0


func _ready() -> void:
	static_root = Node3D.new()
	static_root.name = "Static"
	add_child(static_root)
	if arena:
		_arena()
		return
	_materials()
	_environment()
	_ground()
	_water_and_dock()
	_containers()
	_warehouse()
	_truck_yard()
	_fence()
	_floodlights()
	_backdrop()
	_rain()
	_patrols()
	_navigation()


# ---------------------------------------------------------------- materials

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


func _materials() -> void:
	mats.wall_block = _pbr("concrete_block_wall", 3.0, Color(0.85, 0.85, 0.85), 0.9)
	mats.corrugated = _pbr("corrugated_iron_02", 2.0, Color(0.62, 0.66, 0.7), 0.75, 0.45)
	mats.floor_in = _pbr("brushed_concrete", 4.0, Color(0.8, 0.8, 0.78), 0.8)
	mats.planks = _pbr("dark_wooden_planks", 1.2, Color(0.9, 0.85, 0.8), 1.0)
	mats.shutter = _pbr("painted_metal_shutter", 3.0, Color(0.8, 0.82, 0.85), 0.8, 0.3)
	mats.plate = _pbr("metal_plate", 1.5, Color(0.7, 0.72, 0.74), 0.7, 0.6)
	mats.rust = _pbr("rusty_metal_02", 1.5, Color.WHITE, 0.95, 0.4)
	mats.painted = _pbr("concrete_floor_painted", 3.0, Color(0.9, 0.9, 0.88), 0.85)
	mats.dock = _pbr("concrete_block_wall", 4.0, Color(0.55, 0.56, 0.57), 0.6)
	for pair in [["red", Color(0.62, 0.2, 0.14)], ["blue", Color(0.16, 0.3, 0.52)], ["green", Color(0.2, 0.38, 0.28)],
			["grey", Color(0.55, 0.57, 0.58)], ["orange", Color(0.78, 0.42, 0.14)], ["white", Color(0.82, 0.82, 0.8)]]:
		var m := _pbr("container_side", 2.6, pair[1], 0.85, 0.35)
		mats["c_" + pair[0]] = m
	mats.steel_orange = _flat(Color(0.75, 0.33, 0.08), 0.5, 0.5)
	mats.steel_blue = _flat(Color(0.1, 0.2, 0.45), 0.5, 0.5)
	mats.steel = _flat(Color(0.35, 0.36, 0.38), 0.45, 0.8)
	mats.black = _flat(Color(0.05, 0.05, 0.055), 0.7)
	mats.rubber = _flat(Color(0.03, 0.03, 0.03), 0.9)
	mats.yellow = _flat(Color(0.85, 0.65, 0.08), 0.55, 0.2)
	mats.cardboard = _flat(Color(1, 1, 1), 0.95)
	mats.cardboard.albedo_texture = load("res://assets/tex_gen/cardboard.png")
	mats.cardboard.uv1_triplanar = true
	mats.cardboard.uv1_world_triplanar = true
	mats.cardboard.uv1_scale = Vector3.ONE / 1.3
	mats.glass = _flat(Color(0.5, 0.6, 0.65, 0.25), 0.05, 0.0)
	mats.glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats.screen = _flat(Color(0.02, 0.04, 0.06), 0.2, 0.0, Color(0.35, 0.7, 1.0), 2.2)
	mats.lamp = _flat(Color(1, 0.8, 0.5), 0.3, 0.0, Color(1.0, 0.72, 0.4), 6.0)
	mats.lamp_cool = _flat(Color(0.9, 0.95, 1), 0.3, 0.0, Color(0.8, 0.9, 1.0), 4.0)
	mats.red_light = _flat(Color(1, 0.1, 0.05), 0.3, 0.0, Color(1.0, 0.08, 0.04), 8.0)
	mats.wet_ground = _ground_shader()


func _ground_shader() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rgh : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D puddles : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float tile = 0.28;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = wp.xz * tile;
	float p = texture(puddles, wp.xz * 0.035).r;
	float pud = smoothstep(0.56, 0.66, p);
	float damp = smoothstep(0.35, 0.6, p);
	vec3 a = texture(alb, uv).rgb;
	ALBEDO = a * mix(0.62, 0.38, damp);
	float r = texture(rgh, uv).r;
	ROUGHNESS = mix(mix(r * 0.75, 0.22, damp), 0.03, pud);
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.9, pud);
	vec3 n = texture(nrm, uv).rgb;
	NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), pud);
	NORMAL_MAP_DEPTH = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("alb", load(T + "asphalt_02_albedo.jpg"))
	m.set_shader_parameter("nrm", load(T + "asphalt_02_normal.jpg"))
	m.set_shader_parameter("rgh", load(T + "asphalt_02_rough.jpg"))
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	fn.fractal_octaves = 4
	fn.seed = 11
	nt.noise = fn
	m.set_shader_parameter("puddles", nt)
	return m


# ---------------------------------------------------------------- helpers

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


# ---------------------------------------------------------------- world

func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.015, 0.02, 0.035)
	sm.sky_horizon_color = Color(0.09, 0.07, 0.07)
	sm.ground_bottom_color = Color(0.01, 0.01, 0.012)
	sm.ground_horizon_color = Color(0.07, 0.06, 0.06)
	sm.sun_angle_max = 0.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.5)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.45
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.14, 0.155, 0.19)
	env.fog_density = 0.018
	env.fog_sky_affect = 0.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.92
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 0.9)
	moon.light_energy = MOON
	moon.rotation_degrees = Vector3(-52, -35, 0)
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 45.0
	moon.shadow_blur = 1.5
	add_child(moon)


func _ground() -> void:
	# tiles so each piece is lit by its own nearby lights (Compatibility renderer limit)
	for gx in range(-48, 48, 12):
		for gz in range(-36, 36, 12):
			var mi := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(12, 12)
			mi.mesh = pm
			mi.material_override = mats.wet_ground
			mi.position = Vector3(gx + 6, 0, gz + 6)
			static_root.add_child(mi)
	var sb := StaticBody3D.new()
	sb.add_to_group("navsrc")
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(96, 1, 72)
	cs.shape = sh
	cs.position = Vector3(0, -0.5, 0)
	sb.add_child(cs)
	static_root.add_child(sb)
	# painted lane lines
	var paint := _flat(Color(0.75, 0.62, 0.2), 0.5)
	for x in range(-36, 40, 6):
		box(Vector3(x, 0.006, 22.5), Vector3(3.0, 0.01, 0.14), paint, false, 0, false)


func _water_and_dock() -> void:
	# quay wall and water to the north
	box(Vector3(0, -1.2, -35.5), Vector3(96, 2.4, 1.0), mats.dock)
	box(Vector3(0, 0.45, -35.1), Vector3(96, 0.9, 0.3), mats.dock)  # low kerb, blocks walking off
	var wsh := Shader.new()
	wsh.code = """
shader_type spatial;
uniform sampler2D n1 : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 a = wp.xz * 0.12 + vec2(TIME * 0.02, TIME * 0.013);
	vec2 b = wp.xz * 0.21 - vec2(TIME * 0.017, -TIME * 0.01);
	NORMAL_MAP = normalize(texture(n1, a).rgb + texture(n1, b).rgb - 1.0) * 0.5 + 0.5;
	ALBEDO = vec3(0.004, 0.008, 0.012);
	ROUGHNESS = 0.04;
	SPECULAR = 0.8;
}
"""
	var wm := ShaderMaterial.new()
	wm.shader = wsh
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 6.0
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	nt.noise = fn
	wm.set_shader_parameter("n1", nt)
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 160)
	w.mesh = pm
	w.material_override = wm
	w.position = Vector3(0, -1.6, -116)
	add_child(w)
	for x in range(-42, 44, 7):
		cyl(Vector3(x, 0.3, -34.4), 0.22, 0.6, mats.rust)
		var tyre := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.28
		tm.outer_radius = 0.5
		tyre.mesh = tm
		tyre.material_override = mats.rubber
		tyre.rotation_degrees = Vector3(90, 0, 0)
		tyre.position = Vector3(x + 3.5, -0.4, -36.05)
		add_child(tyre)
	# a moored work boat at the exit
	box(Vector3(-38, -1.0, -39.0), Vector3(4.2, 1.6, 9.0), mats.plate, false)
	box(Vector3(-38, 0.25, -40.0), Vector3(3.0, 1.4, 3.2), mats.c_white, false)
	box(Vector3(-38, 1.0, -40.0), Vector3(3.1, 0.12, 3.3), mats.black, false)
	var bl := omni(Vector3(-38, 1.4, -38.2), Color(0.6, 0.9, 1.0), 0.6, 5.0)
	bl.light_energy = 0.6
	# ladder marker post
	box(Vector3(-38, 0.6, -34.9), Vector3(0.6, 1.2, 0.08), mats.yellow, false)


func _container(pos: Vector3, yaw: float, color: String, stack := 1) -> void:
	for i in stack:
		var p := pos + Vector3(0, 1.3 + i * 2.6, 0)
		box(p, Vector3(2.44, 2.59, 12.19), mats["c_" + color], true, yaw)
		# corner castings and door bars give it a real silhouette
		var b := Basis(Vector3.UP, yaw)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var o := b * Vector3(sx * 1.17, sy * 1.24, sz * 6.04)
					box(p + o, Vector3(0.18, 0.16, 0.18), mats.steel, false, yaw, false)
		for k in 4:
			var o2 := b * Vector3(-0.9 + k * 0.6, 0, 6.11)
			box(p + o2, Vector3(0.05, 2.3, 0.05), mats.steel, false, yaw, false)


func _containers() -> void:
	var cols := ["red", "blue", "green", "grey", "orange", "white"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	# west block: rows running north-south with lanes between them
	var rows := [[-36.0, -22.0], [-36.0, -8.0], [-30.0, -22.0], [-30.0, 6.0], [-24.0, -8.0],
		[-24.0, 6.0], [-18.0, -22.0], [-18.0, 6.0], [-12.0, -8.0], [-36.0, 14.0]]
	for r in rows:
		var stack := 2 if rng.randf() < 0.45 else 1
		_container(Vector3(r[0], 0, r[1]), 0.0, cols[rng.randi() % cols.size()], stack)
	# a few lying east-west to make the lanes less regular
	_container(Vector3(-27.0, 0, 18.5), PI / 2, "blue", 1)
	_container(Vector3(-14.0, 0, -30.2), PI / 2, "grey", 2)
	_container(Vector3(-28.5, 0, -30.2), PI / 2, "red", 1)
	# north-east stack by the quay
	_container(Vector3(6.0, 0, -30.0), PI / 2, "green", 2)
	_container(Vector3(20.0, 0, -30.0), PI / 2, "orange", 1)
	# barrels and pallets as low cover
	for p in [Vector3(-21, 0, 0), Vector3(-21.6, 0, 0.7), Vector3(-9.3, 0, 2.4), Vector3(-33, 0, -1.2)]:
		cyl(p + Vector3(0, 0.45, 0), 0.3, 0.9, mats.rust)
	for p in [Vector3(-33.0, 0, 21.5), Vector3(-15.0, 0, 12.0), Vector3(-6.0, 0, -18.0)]:
		_pallet_stack(p, 2)


func _pallet_stack(p: Vector3, layers: int) -> void:
	for i in layers:
		box(p + Vector3(0, 0.07 + i * 0.95, 0), Vector3(1.2, 0.14, 1.0), mats.planks)
		box(p + Vector3(0, 0.55 + i * 0.95, 0), Vector3(1.1, 0.8, 0.9), mats.cardboard)


func _warehouse() -> void:
	# footprint x 0..30, z -28..-8; 8 m walls of corrugated steel on a block plinth
	var x0 := 0.0
	var x1 := 30.0
	var z0 := -28.0
	var z1 := -8.0
	var h := 8.0
	var t := 0.3
	box(Vector3(15, 0.02, -18), Vector3(30, 0.04, 20), mats.floor_in, false, 0, false)
	# north wall
	box(Vector3(15, h / 2, z0), Vector3(30, h, t), mats.corrugated)
	# east wall
	box(Vector3(x1, h / 2, -18), Vector3(t, h, 20), mats.corrugated)
	# west wall with a doorway at z -15..-13
	box(Vector3(x0, h / 2, -21.5), Vector3(t, h, 13), mats.corrugated)
	box(Vector3(x0, h / 2, -10.5), Vector3(t, h, 5), mats.corrugated)
	box(Vector3(x0, 5.0, -14), Vector3(t, 6.0, 2.0), mats.corrugated)
	# south wall: roll-up door (closed) at x 9..15, small door at x 23.5..25
	box(Vector3(4.5, h / 2, z1), Vector3(9, h, t), mats.corrugated)
	box(Vector3(12, 1.8, z1), Vector3(6, 3.6, t * 0.6), mats.shutter)
	box(Vector3(12, 5.8, z1), Vector3(6, 4.4, t), mats.corrugated)
	box(Vector3(19.25, h / 2, z1), Vector3(8.5, h, t), mats.corrugated)
	box(Vector3(27.5, h / 2, z1), Vector3(5, h, t), mats.corrugated)
	box(Vector3(24.25, 5.1, z1), Vector3(1.5, 5.8, t), mats.corrugated)
	# block plinth band
	for seg in [[Vector3(15, 0.6, z0 - 0.02), Vector3(30.1, 1.2, t + 0.06)]]:
		box(seg[0], seg[1], mats.wall_block, false)
	# roof
	box(Vector3(15, h + 0.2, -18), Vector3(31, 0.4, 21), mats.plate)
	# roof trusses
	for x in range(3, 30, 6):
		box(Vector3(x, h - 0.4, -18), Vector3(0.25, 0.5, 20), mats.steel, false, 0, false)
	# racking: two long runs of pallet racks with stock
	for run in [[-12.5, 4.0, 18.0], [-19.5, 4.0, 18.0]]:
		_rack_run(run[0], run[1], run[2])
	# office in the north-east corner: x 22..30, z -28..-20. Drywall, carpet tiles,
	# acoustic ceiling with fluorescent panels, a window onto the warehouse floor.
	var drywall := _flat(Color(0.6, 0.6, 0.57), 0.9)
	var carpet := _pbr("brushed_concrete", 0.3, Color(0.2, 0.22, 0.26), 1.0)
	var ceiling := _flat(Color(0.5, 0.5, 0.49), 0.95)
	# drywall lining over the warehouse's own corrugated north and east walls
	box(Vector3(26, 1.5, -27.8), Vector3(8.0, 3.0, 0.04), drywall, false)
	box(Vector3(29.8, 1.5, -24), Vector3(0.04, 3.0, 8.0), drywall, false)
	box(Vector3(22, 1.5, -26.0), Vector3(0.15, 3.0, 4.0), drywall)
	box(Vector3(22, 1.5, -20.6), Vector3(0.15, 3.0, 1.2), drywall)
	box(Vector3(22, 2.75, -22.6), Vector3(0.15, 0.5, 2.8), drywall)
	box(Vector3(23.0, 1.5, -20), Vector3(2.0, 3.0, 0.15), drywall)
	box(Vector3(29.0, 1.5, -20), Vector3(2.0, 3.0, 0.15), drywall)
	box(Vector3(26, 0.55, -20), Vector3(4.0, 1.1, 0.15), drywall)
	box(Vector3(26, 2.65, -20), Vector3(4.0, 0.7, 0.15), drywall)
	box(Vector3(26, 1.7, -19.98), Vector3(4.0, 1.2, 0.03), mats.glass, true, 0, false)
	for xx in [24.0, 26.0, 28.0]:
		box(Vector3(xx, 1.7, -20.0), Vector3(0.05, 1.2, 0.08), mats.steel, false, 0, false)
	box(Vector3(26, 3.05, -24), Vector3(8, 0.1, 8), ceiling, false)
	box(Vector3(26, 0.015, -24.0), Vector3(7.8, 0.03, 7.8), carpet, false, 0, false)
	for side in [[Vector3(22.09, 0.05, -24), Vector3(0.02, 0.1, 7.8)], [Vector3(29.77, 0.05, -24), Vector3(0.02, 0.1, 7.6)], [Vector3(26, 0.05, -27.77), Vector3(7.6, 0.1, 0.02)]]:
		box(side[0], side[1], mats.black, false, 0, false)
	# second desk with a monitor, chair, shelf of binders, whiteboard, wall clock, water cooler
	box(Vector3(24.2, 0.74, -26.9), Vector3(1.6, 0.05, 0.75), mats.planks)
	for dx in [-0.75, 0.75]:
		box(Vector3(24.2 + dx, 0.36, -26.9), Vector3(0.05, 0.72, 0.7), mats.steel, false)
	box(Vector3(24.2, 1.02, -27.15), Vector3(0.6, 0.36, 0.03), mats.black, false)
	box(Vector3(24.2, 1.02, -27.13), Vector3(0.56, 0.32, 0.01), mats.screen, false)
	box(Vector3(24.2, 0.8, -27.15), Vector3(0.06, 0.12, 0.06), mats.black, false)
	for c in [Vector3(27.6, 0, -24.8), Vector3(24.2, 0, -26.1)]:
		box(c + Vector3(0, 0.47, 0), Vector3(0.48, 0.07, 0.46), mats.black, false)
		box(c + Vector3(0, 0.78, 0.24), Vector3(0.46, 0.55, 0.05), mats.black, false)
		cyl(c + Vector3(0, 0.23, 0), 0.03, 0.44, mats.steel, false, 8)
		box(c + Vector3(0, 0.03, 0), Vector3(0.55, 0.04, 0.08), mats.steel, false)
		box(c + Vector3(0, 0.03, 0), Vector3(0.08, 0.04, 0.55), mats.steel, false)
	box(Vector3(22.25, 1.1, -26.4), Vector3(0.3, 2.2, 1.6), mats.steel)
	var binder_cols := [Color(0.1, 0.18, 0.4), Color(0.45, 0.08, 0.08), Color(0.12, 0.12, 0.12), Color(0.5, 0.45, 0.1)]
	for shelf in [0.5, 1.05, 1.6]:
		box(Vector3(22.42, shelf - 0.02, -26.4), Vector3(0.04, 0.02, 1.5), mats.steel, false, 0, false)
		for i in 9:
			box(Vector3(22.43, shelf + 0.15, -27.05 + i * 0.16), Vector3(0.26, 0.3, 0.05), _flat(binder_cols[(i + int(shelf * 7)) % 4], 0.7), false, 0, false)
	box(Vector3(29.765, 1.6, -24.5), Vector3(0.03, 1.0, 1.8), _flat(Color(0.92, 0.93, 0.93), 0.25), false, 0, false)
	box(Vector3(29.745, 1.55, -24.2), Vector3(0.01, 0.02, 0.9), _flat(Color(0.1, 0.2, 0.6), 0.6), false, 0, false)
	box(Vector3(29.745, 1.75, -24.8), Vector3(0.01, 0.02, 0.6), _flat(Color(0.6, 0.1, 0.1), 0.6), false, 0, false)
	var clock := cyl(Vector3(26, 2.5, -27.765), 0.16, 0.03, _flat(Color(0.9, 0.9, 0.88), 0.4), false, 24)
	clock.rotation_degrees.x = 90
	cyl(Vector3(29.5, 0.55, -27.5), 0.17, 1.1, _flat(Color(0.85, 0.86, 0.88), 0.5), true, 16)
	cyl(Vector3(29.5, 1.28, -27.5), 0.14, 0.36, _flat(Color(0.3, 0.5, 0.8, 0.6), 0.1), false, 16)
	for lp in [Vector3(25, 2.99, -24), Vector3(27.5, 2.99, -24)]:
		box(lp, Vector3(0.6, 0.02, 1.2), mats.lamp_cool, false, 0, false)
	# desk with the laptop (objective)
	box(Vector3(27.6, 0.74, -25.6), Vector3(1.8, 0.06, 0.8), mats.planks)
	for dx in [-0.85, 0.85]:
		box(Vector3(27.6 + dx, 0.36, -25.6), Vector3(0.06, 0.72, 0.75), mats.steel, false)
	box(Vector3(27.6, 0.785, -25.6), Vector3(0.36, 0.02, 0.25), mats.black, false)
	var scr := box(Vector3(27.6, 0.92, -25.72), Vector3(0.36, 0.24, 0.015), mats.screen, false)
	scr.rotation_degrees.x = -12
	omni(Vector3(26.2, 2.6, -24.2), Color(0.88, 0.94, 1.0), 2.2, 7.5, true)
	for i in 3:
		box(Vector3(29.5, 0.65, -21.2 - i * 0.55), Vector3(0.5, 1.3, 0.5), mats.steel)
	# inside lighting: hanging sodium lamps
	for p in [Vector3(7, 6.2, -13), Vector3(16, 6.2, -16), Vector3(7, 6.2, -24), Vector3(16, 6.2, -25)]:
		var shadow: bool = p == Vector3(16, 6.2, -16)
		spot(p, p - Vector3(0, 6.2, 0), Color(1.0, 0.72, 0.42), 4.5, 11.0, 60.0, shadow, false)
		box(p + Vector3(0, 0.15, 0), Vector3(0.6, 0.18, 0.6), mats.lamp, false)
		box(p + Vector3(0, 1.0, 0), Vector3(0.03, 1.6, 0.03), mats.steel, false)
	# exterior door light over the west door
	spot(Vector3(-0.6, 3.4, -14), Vector3(-3.5, 0, -14), Color(1.0, 0.75, 0.45), 2.2, 9.0, 55.0, true)
	box(Vector3(-0.35, 3.5, -14), Vector3(0.3, 0.2, 0.5), mats.lamp, false)


func _rack_run(z: float, xa: float, xb: float) -> void:
	var bay := 2.7
	var x := xa
	var rng := RandomNumberGenerator.new()
	rng.seed = int(z * 10)
	while x <= xb:
		for dz in [-0.55, 0.55]:
			box(Vector3(x, 2.4, z + dz), Vector3(0.1, 4.8, 0.1), mats.steel_blue, false)
		x += bay
	# beams
	for lvl in [0.15, 1.75, 3.35]:
		for dz in [-0.55, 0.55]:
			box(Vector3((xa + xb) / 2 + bay / 2, lvl, z + dz), Vector3(xb - xa + bay, 0.12, 0.08), mats.steel_orange, false)
	# collision for the whole run
	box(Vector3((xa + xb) / 2 + bay / 2, 2.4, z), Vector3(xb - xa + bay, 4.8, 1.2), StandardMaterial3D.new(), true).visible = false
	x = xa + bay / 2
	while x <= xb + 0.1:
		for lvl in [0.21, 1.81, 3.41]:
			if rng.randf() < 0.8:
				box(Vector3(x, lvl + 0.07, z), Vector3(1.2, 0.14, 1.0), mats.planks, false)
				var hgt := rng.randf_range(0.6, 1.2)
				box(Vector3(x, lvl + 0.14 + hgt / 2, z), Vector3(1.1, hgt, 0.95), mats.cardboard, false)
		x += bay


func _truck_yard() -> void:
	# two box trailers and a forklift on the east side
	for t in [[Vector3(14, 0, 8), 0.0], [Vector3(26, 0, 12), 0.18]]:
		var p: Vector3 = t[0]
		box(p + Vector3(0, 2.4, 0), Vector3(2.6, 2.8, 13.0), mats.c_white, true, t[1])
		var b := Basis(Vector3.UP, t[1])
		for zz in [-4.5, -3.2, 4.2]:
			for sx in [-1.0, 1.0]:
				var wheel := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.5
				cm.bottom_radius = 0.5
				cm.height = 0.35
				wheel.mesh = cm
				wheel.material_override = mats.rubber
				wheel.position = p + b * Vector3(sx * 1.05, 0.5, zz)
				wheel.rotation = Vector3(0, t[1], PI / 2)
				static_root.add_child(wheel)
		box(p + b * Vector3(0, 0.95, 0), Vector3(2.4, 0.25, 12.6), mats.steel, false, t[1])
	# forklift
	var f := Vector3(6.0, 0, -2.0)
	box(f + Vector3(0, 0.75, 0), Vector3(1.2, 1.1, 2.2), mats.yellow)
	box(f + Vector3(0, 1.95, 0.2), Vector3(1.1, 0.08, 1.4), mats.black, false)
	for sx in [-0.5, 0.5]:
		box(f + Vector3(sx, 1.1, 0.85), Vector3(0.06, 2.0, 0.06), mats.black, false)
		box(f + Vector3(sx * 0.6, 0.1, 1.7), Vector3(0.12, 0.05, 1.2), mats.steel, false)
	# concrete jersey barriers
	for p2 in [Vector3(-2.0, 0, 6.0), Vector3(-2.0, 0, 10.0), Vector3(36.0, 0, -4.0)]:
		box(p2 + Vector3(0, 0.4, 0), Vector3(0.6, 0.8, 3.6), mats.dock)
		box(p2 + Vector3(0, 0.05, 0), Vector3(0.8, 0.1, 3.6), mats.dock, false)
	# dumpsters by the warehouse
	for p3 in [Vector3(-2.2, 0, -19.5), Vector3(-2.2, 0, -22.4)]:
		box(p3 + Vector3(0, 0.7, 0), Vector3(1.6, 1.4, 2.4), _flat(Color(0.12, 0.25, 0.16), 0.6, 0.4))


func _fence() -> void:
	var tex := load("res://assets/tex_gen/chainlink.png")
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = tex
	fm.albedo_color = Color(0.6, 0.62, 0.64)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fm.alpha_scissor_threshold = 0.5
	fm.metallic = 0.7
	fm.roughness = 0.4
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.uv1_triplanar = true
	fm.uv1_world_triplanar = true
	fm.uv1_scale = Vector3.ONE / 0.6
	var runs := [
		[Vector3(-45, 0, 30), Vector3(-39.5, 0, 30)],    # gap at -39.5..-37.5 is the way in
		[Vector3(-37.5, 0, 30), Vector3(45, 0, 30)],
		[Vector3(-45, 0, 30), Vector3(-45, 0, -34.5)],
		[Vector3(45, 0, 30), Vector3(45, 0, -34.5)],
	]
	for r in runs:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var mid := (a + b) / 2
		var len := a.distance_to(b)
		var yaw := atan2(b.x - a.x, b.z - a.z)
		box(mid + Vector3(0, 1.25, 0), Vector3(0.04, 2.5, len), fm, true, yaw, false)
		var n := int(len / 3.0)
		for i in n + 1:
			var p := a.lerp(b, float(i) / max(n, 1))
			cyl(p + Vector3(0, 1.3, 0), 0.04, 2.6, mats.steel, false, 8)
		box(mid + Vector3(0, 2.55, 0), Vector3(0.05, 0.05, len), mats.steel, false, yaw, false)
	# cut fence flap at the entry
	var flap := box(Vector3(-38.5, 0.9, 30.6), Vector3(0.04, 1.8, 1.6), fm, false, PI / 2 + 0.5, false)
	flap.rotation_degrees.z = 12


func _floodlights() -> void:
	var sodium := Color(1.0, 0.66, 0.32)
	var spots := [
		[Vector3(-30.2, 9, -1.0), Vector3(-27, 0, -1.2), true],
		[Vector3(-12, 9, -26), Vector3(-10, 0, -22), true],
		[Vector3(8, 9, 14), Vector3(12, 0, 6), true],
		[Vector3(30, 9, 4), Vector3(26, 0, 4), false],
		[Vector3(-30, 9, -34.6), Vector3(-30, 0, -31), false],
		[Vector3(16, 9, -34.6), Vector3(14, 0, -32), false],
		[Vector3(-8, 9, 24), Vector3(-10, 0, 18), false],
	]
	for s in spots:
		var p: Vector3 = s[0]
		spot(p, s[1], sodium, 8.5, 24.0, 44.0, s[2])
		# pole, arm and lamp head
		cyl(Vector3(p.x, p.y / 2, p.z), 0.12, p.y, mats.steel, true, 10)
		var head := box(p + Vector3(0, 0.15, 0), Vector3(0.7, 0.3, 0.5), mats.black, false)
		head.look_at_from_position(p + Vector3(0, 0.15, 0), s[1])
		box(p + Vector3(0, -0.05, 0), Vector3(0.5, 0.06, 0.35), mats.lamp, false)
	# gantry crane silhouette on the quay with a blinking warning light
	var cx := -4.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(cx + sx * 6, 12, -33.5 + sz * 3.0), Vector3(0.8, 24, 0.8), mats.steel_orange, false)
	box(Vector3(cx, 24.5, -33.5), Vector3(14, 1.4, 8), mats.steel_orange, false)
	box(Vector3(cx, 24.5, -48), Vector3(3, 1.2, 30), mats.steel_orange, false)
	var rl := box(Vector3(cx, 25.6, -33.5), Vector3(0.3, 0.3, 0.3), mats.red_light, false)
	_blink.append(rl)


func _backdrop() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded;
uniform float seed = 1.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed) * 43758.5453); }
void fragment() {
	vec2 g = UV * vec2(28.0, 40.0);
	vec2 c = floor(g);
	vec2 f = fract(g);
	float lit = step(0.72, h(c));
	float win = step(0.2, f.x) * step(f.x, 0.8) * step(0.25, f.y) * step(f.y, 0.75);
	vec3 wc = mix(vec3(1.0, 0.75, 0.45), vec3(0.6, 0.75, 1.0), step(0.5, h(c + 7.0)));
	ALBEDO = vec3(0.012, 0.014, 0.02) + wc * lit * win * 0.9;
}
"""
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 14:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("seed", float(i) * 3.1)
		var w := rng.randf_range(14, 30)
		var hgt := rng.randf_range(25, 80)
		var ang := -PI * 0.15 + float(i) / 14.0 * PI * 1.3
		var r := rng.randf_range(150, 210)
		var p := Vector3(sin(ang) * r, hgt / 2 - 2, -cos(ang) * r)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, hgt, w)
		mi.mesh = bm
		mi.material_override = m
		mi.position = p
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _rain() -> void:
	rain = GPUParticles3D.new()
	rain.amount = 5000
	rain.lifetime = 0.9
	rain.preprocess = 1.0
	rain.visibility_aabb = AABB(Vector3(-20, -14, -20), Vector3(40, 30, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(18, 0.5, 18)
	pm.direction = Vector3(0.12, -1, 0.05)
	pm.spread = 2.0
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 19.0
	pm.gravity = Vector3(0, -9.8, 0)
	rain.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.012, 0.55)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.7, 0.75, 0.85, 0.22)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.billboard_keep_scale = true
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.6
	mat.distance_fade_max_distance = 4.0
	qm.material = mat
	rain.draw_pass_1 = qm
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain)


var inside := false


func is_inside(p: Vector3) -> bool:
	return p.x > 0.1 and p.x < 29.9 and p.z > -27.9 and p.z < -8.1 and p.y < 8.2


## Rain follows the camera. Indoors it is hidden (the roof keeps it off) and sounds muffled.
func follow_rain(p: Vector3, cam_pos := Vector3.INF) -> void:
	if rain:
		rain.global_position = p + Vector3(0, 9, 0)
		inside = is_inside(cam_pos if cam_pos != Vector3.INF else p)
		rain.visible = not inside


func _process(delta: float) -> void:
	_t += delta
	for b in _blink:
		b.visible = fmod(_t, 1.6) < 0.25


func _patrols() -> void:
	patrols = {
		"yard_a": {"pts": [Vector3(-27, 0, 12), Vector3(-9, 0, 12), Vector3(-9, 0, -1), Vector3(-27, 0, -1)], "body": "Male", "outfit": "guard_m"},
		"yard_b": {"pts": [Vector3(-39, 0, -15), Vector3(-27, 0, -15), Vector3(-21, 0, -15), Vector3(-21, 0, -1.5), Vector3(-33, 0, -1.5)], "body": "Female", "outfit": "guard_f"},
		"door": {"pts": [Vector3(-2.6, 0, -14.6)], "idle": "Idle_TalkingPhone", "face": Vector3(-8, 0, -12), "body": "Male", "outfit": "contractor"},
		"inside": {"pts": [Vector3(3, 0, -10.5), Vector3(20, 0, -10.5), Vector3(20, 0, -16), Vector3(3, 0, -16)], "body": "Male", "outfit": "guard_m"},
		"office": {"pts": [Vector3(25.5, 0, -22.0), Vector3(26.2, 0, -25.6)], "idle": "Idle_FoldArms", "wait": 6.0, "body": "Male", "outfit": "contractor"},
		"trucks": {"pts": [Vector3(4, 0, 2), Vector3(32, 0, 2), Vector3(32, 0, 20), Vector3(4, 0, 20)], "body": "Male", "outfit": "guard_m"},
		"quay": {"pts": [Vector3(-40, 0, -33.2), Vector3(-2, 0, -33.2)], "body": "Female", "outfit": "guard_f"},
		"fence": {"pts": [Vector3(-30, 0, 26), Vector3(38, 0, 26)], "body": "Male", "outfit": "contractor", "extra": true},
	}


func _navigation() -> void:
	nav = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = "navsrc"
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.filter_baking_aabb = AABB(Vector3(-46, -1, -36), Vector3(92, 6, 68))
	nav.navigation_mesh = nm
	add_child(nav)


func bake_nav() -> void:
	if nav:
		nav.bake_navigation_mesh(false)


## How lit a point is, 0 (black) to 1 (floodlit). Uses the level's known lights and line of sight.
func light_at(p: Vector3) -> float:
	var v := 0.12
	var space := get_world_3d().direct_space_state
	for l in lights:
		var d: float = p.distance_to(l.pos)
		if d > l.range:
			continue
		var k: float = 1.0 - (d / l.range) * (d / l.range)
		var f: float = k * k * l.energy * 0.33
		if l.cos > -1.5:
			var c: float = (p - l.pos).normalized().dot(l.dir)
			if c < l.cos:
				continue
			f *= smoothstep(l.cos, l.cos + 0.12, c)
		if f < 0.02:
			continue
		var from: Vector3 = l.pos + (p - l.pos).normalized() * 0.6
		var q := PhysicsRayQueryParameters3D.create(from, p, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		v += f
	return clampf(v, 0.0, 1.0)


# ---------------------------------------------------------------- brawl arena

## A plain lit baseplate for fist fights: a grey plate with a 1 m grid, a painted ring, a
## low rim, and an even overcast light so every move reads.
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
