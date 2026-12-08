class_name Fx
## Short-lived visual effects: sparks where blades meet, a little blood on a clean cut and the
## marks it leaves on the ground (capped), muzzle flash, tracers, impact marks.

## Blood marks on the ground at most; past this the oldest fades away.
const MAX_MARKS := 40
const MARK_FADE := 0.8

static var _spark_mat: StandardMaterial3D
static var _mist_mat: StandardMaterial3D
static var _tracer_mat: StandardMaterial3D
static var _hole_mat: StandardMaterial3D
static var _drop_mat: StandardMaterial3D
static var _streak_mat: StandardMaterial3D
static var _mark_mat: StandardMaterial3D
static var _marks: Array[Node3D] = []


static func _init_mats() -> void:
	if _spark_mat:
		return
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color(1.0, 0.75, 0.4)
	_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mist_mat = StandardMaterial3D.new()
	_mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mist_mat.albedo_color = Color(0.45, 0.02, 0.02, 0.8)
	_mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mist_mat.vertex_color_use_as_albedo = true
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.85, 0.6, 0.5)
	_tracer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tracer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_hole_mat = StandardMaterial3D.new()
	_hole_mat.albedo_color = Color(0.02, 0.02, 0.02, 0.85)
	_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hole_mat.roughness = 0.9
	_drop_mat = StandardMaterial3D.new()
	_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop_mat.albedo_color = Color(0.36, 0.015, 0.02)
	_drop_mat.albedo_texture = _dot_texture()
	_drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_drop_mat.alpha_scissor_threshold = 0.5
	_drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_streak_mat = StandardMaterial3D.new()
	_streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_mat.albedo_color = Color(1.0, 0.82, 0.5)
	_mark_mat = StandardMaterial3D.new()
	_mark_mat.albedo_texture = _splat_texture()
	_mark_mat.albedo_color = Color(0.25, 0.01, 0.015, 0.92)
	_mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mark_mat.roughness = 0.25


## A splat: a rough blob with a few drops thrown off it, white with alpha (tinted by the
## material). Made once.
static func _splat_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var blobs := [[Vector2(0.5, 0.5), 0.26]]
	for i in 7:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.18, 0.4)
		blobs.append([Vector2(0.5, 0.5) + Vector2(cos(a), sin(a)) * r, rng.randf_range(0.025, 0.09)])
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n, (y + 0.5) / n)
			var v := -10.0
			for b in blobs:
				var d: float = p.distance_to(b[0]) / float(b[1])
				v = maxf(v, 1.0 - d)
			var edge := 0.12 * sin(p.x * 23.0 + p.y * 7.0) * sin(p.y * 19.0 - p.x * 5.0)
			var al := clampf((v + edge) * 6.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, al))
	return ImageTexture.create_from_image(img)


## A round dot, white with alpha.
static func _dot_texture() -> ImageTexture:
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if d < 0.9 else 0.0))
	return ImageTexture.create_from_image(img)


static func muzzle_flash(parent: Node3D, at: Node3D, big: bool) -> void:
	if Game.test_mode:
		return
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.35)
	l.light_energy = 3.5 if big else 0.6
	l.omni_range = 7.0 if big else 2.0
	parent.add_child(l)
	l.global_position = at.global_position
	var s := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18) if big else Vector2(0.06, 0.06)
	s.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.8, 0.45)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.3)
	m.emission_energy_multiplier = 4.0
	s.material_override = m
	parent.add_child(s)
	s.global_position = at.global_position
	var tw := parent.create_tween()
	tw.tween_interval(0.05)
	tw.tween_callback(l.queue_free)
	tw.tween_callback(s.queue_free)


static func tracer(parent: Node3D, a: Vector3, b: Vector3) -> void:
	if Game.test_mode or a.distance_to(b) < 0.5:
		return
	_init_mats()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var len := a.distance_to(b)
	bm.size = Vector3(0.012, 0.012, len)
	mi.mesh = bm
	mi.material_override = _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.look_at_from_position((a + b) / 2, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
	var tw := parent.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.2, 0.2, 1.0), 0.06)
	tw.tween_callback(mi.queue_free)


static func burst(parent: Node3D, at: Vector3, normal: Vector3, blood: bool) -> void:
	if Game.test_mode:
		return
	_init_mats()
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 14 if blood else 10
	p.lifetime = 0.45 if blood else 0.3
	p.explosiveness = 1.0
	p.direction = normal
	p.spread = 35.0 if blood else 55.0
	p.initial_velocity_min = 1.0 if blood else 2.5
	p.initial_velocity_max = 3.0 if blood else 6.0
	p.gravity = Vector3(0, -6, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05) if blood else Vector2(0.02, 0.02)
	q.material = _mist_mat if blood else _spark_mat
	p.mesh = q
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	var tw := parent.create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(p.queue_free)
	if not blood:
		var hole := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.05, 0.05)
		hole.mesh = qm
		hole.material_override = _hole_mat
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(hole)
		var up := Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT
		hole.look_at_from_position(at + normal * 0.01, at + normal, up)
		hole.rotate_object_local(Vector3.UP, PI)
		var tw2 := parent.create_tween()
		tw2.tween_interval(20.0)
		tw2.tween_callback(hole.queue_free)


## A blow landing: a puff of sweat thrown off along the blow and a quick pale flash at the
## contact point. Heavier blows throw more.
static func impact(parent: Node3D, at: Vector3, dir: Vector3, heavy: bool) -> void:
	if Game.test_mode:
		return
	_init_mats()
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 16 if heavy else 9
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = 30.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.5 if heavy else 3.0
	p.gravity = Vector3(0, -5, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.018)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.85, 0.88, 0.9, 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	p.mesh = q
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	var f := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(0.22, 0.22) if heavy else Vector2(0.14, 0.14)
	f.mesh = fq
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1, 1, 1, 0.55)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	f.material_override = fm
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(f)
	f.global_position = at
	var tw := parent.create_tween()
	tw.tween_property(f, "scale", Vector3(1.8, 1.8, 1.8), 0.07)
	tw.tween_callback(f.queue_free)
	tw.tween_interval(0.6)
	tw.tween_callback(p.queue_free)


## Where blades meet: a short spray of hot sparks along dir and a quick flash. big for a
## parry or a broken guard.
static func sparks(parent: Node3D, at: Vector3, dir: Vector3, big: bool) -> void:
	if Game.test_mode or parent == null or not parent.is_inside_tree():
		return
	_init_mats()
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 22 if big else 10
	p.lifetime = 0.22 if big else 0.16
	p.explosiveness = 1.0
	p.direction = (dir + Vector3(0, 0.5, 0)).normalized()
	p.spread = 65.0 if big else 45.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0 if big else 3.5
	p.gravity = Vector3(0, -9.8, 0)
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := BoxMesh.new()
	q.size = Vector3(0.005, 0.07, 0.005)
	q.material = _streak_mat
	p.mesh = q
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.78, 0.5)
	l.light_energy = 1.6 if big else 0.8
	l.omni_range = 2.5
	parent.add_child(l)
	l.global_position = at
	var tw := parent.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.09)
	tw.tween_callback(l.queue_free)
	tw.tween_interval(0.6)
	tw.tween_callback(p.queue_free)


## A clean cut: a small spray of drops thrown along dir, and up to two marks where they land.
## The marks are made in tests too (the cap is a rule); the spray is not.
static func blood(parent: Node3D, at: Vector3, dir: Vector3) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	_init_mats()
	var flat := Vector3(dir.x, 0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	if not Game.test_mode:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.emitting = false
		p.amount = 16
		p.lifetime = 0.6
		p.explosiveness = 0.9
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.direction = (flat + Vector3(0, 0.35, 0)).normalized()
		p.spread = 28.0
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 3.6
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.35
		p.scale_amount_max = 1.0
		var q := QuadMesh.new()
		q.size = Vector2(0.024, 0.024)
		q.material = _drop_mat
		p.mesh = q
		parent.add_child(p)
		p.global_position = at
		p.emitting = true
		var tw := parent.create_tween()
		tw.tween_interval(1.2)
		tw.tween_callback(p.queue_free)
	var space := parent.get_world_3d().direct_space_state
	for i in 2:
		var spot := at + flat * randf_range(0.25, 0.9) + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2))
		var ray := PhysicsRayQueryParameters3D.create(spot, spot - Vector3(0, 4.0, 0), 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		_mark(parent, hit.position, hit.normal, randf_range(0.12, 0.3) * (1.0 if i == 0 else 0.6))


static func _mark(parent: Node3D, at: Vector3, normal: Vector3, size: float) -> void:
	var m := MeshInstance3D.new()
	m.name = "BloodMark"
	var q := QuadMesh.new()
	q.size = Vector2(size, size * randf_range(0.6, 1.0))
	q.orientation = PlaneMesh.FACE_Y
	m.mesh = q
	m.material_override = _mark_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_to_group("blood_marks")
	parent.add_child(m, true)
	# a hair above the ground, each new one a hair above the last so they never flicker
	var up := normal.normalized()
	m.global_position = at + up * (0.004 + 0.0002 * (_marks.size() % 20))
	m.global_basis = Basis(Vector3.UP, randf() * TAU)
	_marks.append(m)
	while _marks.size() > MAX_MARKS:
		_fade_out(_marks.pop_front())


static func _fade_out(m: Node3D) -> void:
	if m == null or not is_instance_valid(m):
		return
	var mi := m as MeshInstance3D
	var mat: StandardMaterial3D = (mi.material_override as StandardMaterial3D).duplicate()
	mi.material_override = mat
	var tw := m.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, MARK_FADE)
	tw.tween_callback(m.queue_free)


## How many blood marks lie on the ground now.
static func mark_count() -> int:
	_marks = _marks.filter(func(m): return is_instance_valid(m))
	return _marks.size()


## Take every blood mark away at once (the baseplate's clear).
static func clear_marks() -> void:
	for m in _marks:
		if is_instance_valid(m):
			m.queue_free()
	_marks.clear()
