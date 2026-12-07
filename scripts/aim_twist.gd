class_name AimTwist
extends SkeletonModifier3D
## Turns the spine and head toward where the character is aiming or looking,
## on top of the animation, so legs can run one way while the chest faces another.

var yaw := 0.0      # radians, + turns left (toward +X of a +Z-facing body)
var pitch := 0.0    # radians, + looks up
var head_only := false
var _bones: Array[int] = []
var _head := -1


func _ready() -> void:
	var s := get_skeleton()
	for n in ["spine_01", "spine_02", "spine_03"]:
		_bones.append(s.find_bone(n))
	_head = s.find_bone("neck_01")


func _process_modification() -> void:
	var s := get_skeleton()
	if s == null:
		return
	var parts: Array[int] = [] if head_only else _bones
	var n := parts.size() + 1
	var all: Array[int] = parts.duplicate()
	all.append(_head)
	for b in all:
		if b < 0:
			continue
		var gp := s.get_bone_global_pose(b)
		var rot := Basis(Vector3.UP, yaw / n) * Basis(Vector3.RIGHT, -pitch / n)
		gp.basis = rot * gp.basis
		s.set_bone_global_pose(b, gp)
