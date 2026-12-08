class_name Actor
extends CharacterBody3D
## Shared body for the player and the guards: dressed model, layered animation, spine twist,
## a pistol in the right hand, health, hit reactions, knock-out and death.

const GRIP_BASIS := Basis(Vector3(-0.999108, 0.024374, -0.034486), Vector3(-0.027735, 0.237099, 0.97109), Vector3(0.031846, 0.971181, -0.236212))
const GRIP_POS := Vector3(-0.030063, 0.087997, 0.032114)

var model: Node3D
var anim: Animator
var twist: AimTwist
var skel: Skeleton3D
var gun: Node3D
var muzzle: Node3D
var holster: Node3D
var hp := 100.0
var max_hp := 100.0
var is_down := false
var dead := false
var level: Level
var col: CollisionShape3D
var _head_bone := -1
var _chest_bone := -1
var kind := ""               # ronin (the player), swordsman, spearman, archer, samurai
var style := ""              # footwork set: "" katana, "Sp" spear, "Bow" bow
var weapon: Node3D           # what the main hand holds: katana, yari or yumi
var saya: Node3D             # the scabbard on the left hip (katana users)
var sheathed_hilt: Node3D    # the katana shown in its scabbard
var drawn := true


## Dress the body as a samurai fighter of this kind and arm it.
func setup_fighter(k: String) -> void:
	kind = k
	style = {"spearman": "Sp", "archer": "Bow"}.get(k, "")
	model = CharBuilder.build_fighter(k)
	model.rotation.y = PI  # models face +Z; Godot forward is -Z
	add_child(model)
	skel = model.get_node("Armature/Skeleton3D")
	anim = Animator.create(model)
	twist = AimTwist.new()
	skel.add_child(twist)
	_head_bone = skel.find_bone("Head")
	_chest_bone = skel.find_bone("spine_03")
	match k:
		"spearman":
			weapon = Weapons.yari()
			CharBuilder.attach(model, "hand_r", weapon)
			weapon.transform = PoseAnim.grip_xform("r")
		"archer":
			weapon = Weapons.yumi()
			CharBuilder.attach(model, "hand_l", weapon)
			weapon.transform = PoseAnim.grip_xform("l")
		_:
			weapon = Weapons.katana()
			CharBuilder.attach(model, "hand_r", weapon)
			weapon.transform = PoseAnim.grip_xform("r")
			_hang_saya()
	col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)


## The scabbard is thrust through the obi on the left hip, edge up: the hilt points forward
## and a little in, the tip back and down.
const SAYA_MOUTH := Vector3(0.15, 1.0, 0.12)
const SAYA_OUT := Vector3(-0.22, 0.42, 1.0)

func _hang_saya() -> void:
	var skel_: Skeleton3D = skel
	var out := SAYA_OUT.normalized()
	var up := (Vector3.UP - out * out.dot(Vector3.UP)).normalized()
	var sb := Basis(out.cross(up), out, up)
	var rest_inv := skel_.get_bone_global_rest(skel_.find_bone("pelvis")).affine_inverse()
	saya = Weapons.saya()
	CharBuilder.attach(model, "pelvis", saya)
	saya.transform = rest_inv * Transform3D(sb, SAYA_MOUTH)
	sheathed_hilt = Weapons.katana(false)
	# the blade runs down into the scabbard (along -out), the edge up; the guard sits at the mouth
	var kb := Basis(out.cross(-up), -out, up)
	CharBuilder.attach(model, "pelvis", sheathed_hilt)
	sheathed_hilt.transform = rest_inv * Transform3D(kb, SAYA_MOUTH + out * 0.032)
	set_drawn(true)


func set_drawn(on: bool) -> void:
	drawn = on
	if weapon:
		weapon.visible = on
	if sheathed_hilt:
		sheathed_hilt.visible = not on


func setup_body(body: String, outfit: String, hairs: Array, hair_color: Color, suppressed: bool, gear := "auto") -> void:
	model = CharBuilder.build(body, outfit, hairs, hair_color)
	model.rotation.y = PI  # models face +Z; Godot forward is -Z
	add_child(model)
	skel = model.get_node("Armature/Skeleton3D")
	if gear == "auto":
		gear = "hivis" if outfit.begins_with("guard") else "carrier"
	if gear != "":
		CharBuilder.add_gear(model, body, gear)
	anim = Animator.create(model)
	twist = AimTwist.new()
	skel.add_child(twist)
	_head_bone = skel.find_bone("Head")
	_chest_bone = skel.find_bone("spine_03")
	gun = make_pistol(suppressed)
	var att := CharBuilder.attach(model, "hand_r", gun)
	gun.transform = Transform3D(GRIP_BASIS, GRIP_POS)
	muzzle = gun.get_node("Muzzle")
	holster = Node3D.new()
	var hb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.17, 0.12)
	hb.mesh = bm
	hb.material_override = _mat(Color(0.05, 0.05, 0.05), 0.55)
	holster.add_child(hb)
	var ha := CharBuilder.attach(model, "thigh_r", holster)
	holster.position = Vector3(-0.1, 0.12, 0.0)
	col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)


static func _mat(c: Color, r: float, m := 0.0) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.albedo_color = c
	s.roughness = r
	s.metallic = m
	return s


## A compact 9 mm service pistol built at real size (about 19 cm long), grip at the origin,
## barrel along +Z. Optional suppressor.
static func make_pistol(suppressed: bool) -> Node3D:
	var g := Node3D.new()
	var poly := _mat(Color(0.06, 0.06, 0.065), 0.55, 0.1)
	var steel := _mat(Color(0.09, 0.09, 0.1), 0.32, 0.85)
	var parts := [
		[Vector3(0, -0.012, -0.012), Vector3(0.029, 0.105, 0.048), poly, -16.0],   # grip
		[Vector3(0, 0.03, 0.03), Vector3(0.027, 0.026, 0.15), poly, 0.0],          # frame
		[Vector3(0, 0.056, 0.042), Vector3(0.026, 0.03, 0.188), steel, 0.0],       # slide
		[Vector3(0, 0.074, 0.12), Vector3(0.004, 0.006, 0.008), steel, 0.0],        # front sight
		[Vector3(0, 0.074, -0.04), Vector3(0.018, 0.006, 0.008), steel, 0.0],       # rear sight
		[Vector3(0, 0.008, 0.045), Vector3(0.022, 0.004, 0.04), poly, 0.0],         # trigger guard
		[Vector3(0, 0.0, 0.062), Vector3(0.022, 0.022, 0.004), poly, 0.0],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		mi.mesh = bm
		mi.material_override = p[2]
		mi.position = p[0]
		mi.rotation_degrees.x = p[3]
		g.add_child(mi)
	var tip := 0.137
	if suppressed:
		var s := MeshInstance3D.new()
		s.name = "Suppressor"
		var cm := CylinderMesh.new()
		cm.top_radius = 0.016
		cm.bottom_radius = 0.016
		cm.height = 0.15
		cm.radial_segments = 14
		s.mesh = cm
		s.material_override = _mat(Color(0.07, 0.07, 0.075), 0.45, 0.6)
		s.rotation_degrees.x = 90
		s.position = Vector3(0, 0.056, 0.136 + 0.075)
		g.add_child(s)
		tip = 0.29
	var mz := Node3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, 0.056, tip)
	g.add_child(mz)
	for c in g.get_children():
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g


func forward() -> Vector3:
	return -global_transform.basis.z


func head_pos() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(_head_bone).origin + Vector3(0, 0.08, 0)


## Where the body is on the ground. A paired takedown leaves the body away from the root.
func body_pos() -> Vector3:
	var p := skel.global_transform * skel.get_bone_global_pose(1).origin
	return Vector3(p.x, global_position.y, p.z)


func chest_pos() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(_chest_bone).origin


## Twist the spine so the chest points along world direction d (keeps within limits).
func aim_toward(d: Vector3, max_yaw := 1.4) -> void:
	var f := forward()
	var flat := Vector3(d.x, 0, d.z)
	if flat.length() < 0.001:
		return
	var yaw := f.signed_angle_to(flat.normalized(), Vector3.UP)
	twist.yaw = lerpf(twist.yaw, clampf(yaw, -max_yaw, max_yaw), 0.35)
	var pitch := atan2(d.y, flat.length())
	twist.pitch = lerpf(twist.pitch, clampf(pitch, -0.9, 0.9), 0.35)


func relax_twist() -> void:
	twist.yaw = lerpf(twist.yaw, 0.0, 0.15)
	twist.pitch = lerpf(twist.pitch, 0.0, 0.15)


func face_dir(d: Vector3, delta: float, rate := 10.0) -> void:
	var flat := Vector3(d.x, 0, d.z)
	if flat.length() < 0.001:
		return
	var target := atan2(-flat.x, -flat.z)
	rotation.y = lerp_angle(rotation.y, target, clampf(rate * delta, 0, 1))


func set_collision_down() -> void:
	col.disabled = true
	collision_layer = 0
