class_name ClothSway
extends Node
## Lets a hem trail the body a little and swing back when it stops: a soft spring on how fast
## the hips move, fed to the cloth shader's sway (skeleton space, metres at the hem). Gentle by
## design: a few centimetres, no cloth simulation.

## Seconds of motion the hem lags by, and at most this far.
const LAG := 0.035
const MOST := 0.08
## The spring that carries it: a little under critical damping, so it swings back once.
const STIFF := 70.0
const DAMP := 7.0

var skel: Skeleton3D
var mat: ShaderMaterial
var _bone := -1
var _last := Vector3.INF
var _off := Vector3.ZERO
var _vel := Vector3.ZERO


func _ready() -> void:
	_bone = skel.find_bone("pelvis")


func _process(delta: float) -> void:
	if delta <= 0.0 or _bone < 0:
		return
	var p := skel.global_transform * skel.get_bone_global_pose(_bone).origin
	# a jump across the plate (a spawn, getting back up) lasts one frame: the spring smooths it out
	var v := Vector3.ZERO if _last == Vector3.INF else (p - _last) / delta
	_last = p
	var local := skel.global_basis.inverse() * v
	local.y = 0.0
	var target := (-local * LAG).limit_length(MOST)
	_vel += (target - _off) * STIFF * delta
	_vel *= exp(-DAMP * delta)
	_off = (_off + _vel * delta).limit_length(MOST)
	mat.set_shader_parameter("sway", _off)
