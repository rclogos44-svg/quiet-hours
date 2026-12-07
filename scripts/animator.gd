class_name Animator
extends AnimationTree
## Layered animation: full-body locomotion, an upper-body pose (aim, guard), upper-body
## one-shots (shoot, reload, jab while moving), full-body one-shots (hits, takedowns)
## and a final "down" pose (knocked out or dead).

const LOCO := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Pistol_Idle",
	"Idle_TalkingPhone", "Idle_FoldArms", "Walk_Formal", "Idle_Torch", "Idle_Talking", "Walk_Carry"]
const UPPER := ["Pistol_Aim_Neutral", "Pistol_Idle", "Idle_Shield", "Sword_Block"]
const DOWN := ["Death01", "Hit_Knockback"]

var _uanim: AnimationNodeAnimation
var _fanim: AnimationNodeAnimation
var _loco_now := ""
var _upper_on := false
var full_busy := 0.0


static func create(char_root: Node3D) -> Animator:
	var t := Animator.new()
	t.name = "Tree"
	char_root.add_child(t)
	t.anim_player = t.get_path_to(char_root.get_node("Anim"))
	t.root_node = NodePath("..")
	t._build(char_root)
	t.active = true
	# transitions start with no input selected; pick one for each
	t.set("parameters/life/transition_request", "alive")
	t.set("parameters/upper/transition_request", "Pistol_Idle")
	t.loco("Idle")
	return t


func _build(char_root: Node3D) -> void:
	var skel: Skeleton3D = char_root.get_node("Armature/Skeleton3D")
	var bt := AnimationNodeBlendTree.new()

	var loco := AnimationNodeTransition.new()
	loco.xfade_time = 0.22
	for n in LOCO:
		loco.add_input(n)
		var a := AnimationNodeAnimation.new()
		a.animation = n
		bt.add_node("a_" + n, a)
	bt.add_node("loco", loco)
	for i in LOCO.size():
		bt.connect_node("loco", i, "a_" + LOCO[i])

	var ts := AnimationNodeTimeScale.new()
	bt.add_node("lscale", ts)
	bt.connect_node("lscale", 0, "loco")

	var upper := AnimationNodeTransition.new()
	upper.xfade_time = 0.15
	for n in UPPER:
		upper.add_input(n)
		var a := AnimationNodeAnimation.new()
		a.animation = n
		bt.add_node("u_" + n, a)
	bt.add_node("upper", upper)
	for i in UPPER.size():
		bt.connect_node("upper", i, "u_" + UPPER[i])

	var ub := AnimationNodeBlend2.new()
	ub.filter_enabled = true
	var uo := AnimationNodeOneShot.new()
	uo.filter_enabled = true
	uo.fadein_time = 0.06
	uo.fadeout_time = 0.18
	for b in skel.get_bone_count():
		var bn := skel.get_bone_name(b)
		var lower := false
		for k in ["thigh", "calf", "foot", "ball", "pelvis", "root"]:
			if bn.begins_with(k):
				lower = true
		if not lower:
			ub.set_filter_path(NodePath("Armature/Skeleton3D:" + bn), true)
			uo.set_filter_path(NodePath("Armature/Skeleton3D:" + bn), true)
	bt.add_node("ublend", ub)
	bt.connect_node("ublend", 0, "lscale")
	bt.connect_node("ublend", 1, "upper")

	_uanim = AnimationNodeAnimation.new()
	_uanim.animation = "Pistol_Shoot"
	bt.add_node("uanim", _uanim)
	bt.add_node("uone", uo)
	bt.connect_node("uone", 0, "ublend")
	bt.connect_node("uone", 1, "uanim")

	_fanim = AnimationNodeAnimation.new()
	_fanim.animation = "Hit_Chest"
	bt.add_node("fanim", _fanim)
	var fo := AnimationNodeOneShot.new()
	fo.fadein_time = 0.08
	fo.fadeout_time = 0.22
	bt.add_node("fone", fo)
	bt.connect_node("fone", 0, "uone")
	bt.connect_node("fone", 1, "fanim")

	var life := AnimationNodeTransition.new()
	life.xfade_time = 0.18
	life.add_input("alive")
	bt.add_node("life", life)
	bt.connect_node("life", 0, "fone")
	for i in DOWN.size():
		life.add_input(DOWN[i])
		life.set_input_reset(i + 1, true)
		var a := AnimationNodeAnimation.new()
		a.animation = DOWN[i]
		bt.add_node("d_" + DOWN[i], a)
		bt.connect_node("life", i + 1, "d_" + DOWN[i])
	bt.connect_node("output", 0, "life")
	tree_root = bt


func loco(n: String, speed := 1.0) -> void:
	if n != _loco_now:
		_loco_now = n
		set("parameters/loco/transition_request", n)
	set("parameters/lscale/scale", speed)


func upper(n: String) -> void:
	if n == "":
		if _upper_on:
			_upper_on = false
			create_tween().tween_property(self, "parameters/ublend/blend_amount", 0.0, 0.18)
		return
	set("parameters/upper/transition_request", n)
	if not _upper_on:
		_upper_on = true
		create_tween().tween_property(self, "parameters/ublend/blend_amount", 1.0, 0.12)


func upper_once(n: String) -> void:
	_uanim.animation = n
	set("parameters/uone/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func full_once(n: String) -> float:
	_fanim.animation = n
	set("parameters/fone/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	var ap: AnimationPlayer = get_node(anim_player)
	var len := ap.get_animation(n).length if ap.has_animation(n) else 0.5
	full_busy = len
	return len


func stop_full() -> void:
	set("parameters/fone/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	full_busy = 0.0


func down(n: String) -> void:
	set("parameters/life/transition_request", n)


func revive() -> void:
	set("parameters/life/transition_request", "alive")


func _process(delta: float) -> void:
	if full_busy > 0.0:
		full_busy -= delta
