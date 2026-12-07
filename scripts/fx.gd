class_name Fx
## Short-lived visual effects: muzzle flash, tracers, sparks, hit mist, impact marks.

static var _spark_mat: StandardMaterial3D
static var _mist_mat: StandardMaterial3D
static var _tracer_mat: StandardMaterial3D
static var _hole_mat: StandardMaterial3D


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
