class_name Animator
extends AnimationTree
## Layered animation: full-body locomotion (with fight footwork blended by direction), an
## upper-body pose (stance, blocks), upper-body one-shots (a thrown knife), full-body actions
## (cuts, parries, reactions, dodges, finishers) and a final "down" pose (dead).
## The style picks the fighter's footwork and stance: "" sword, "Sp" spear, "Bow" bow.
## Actions play in two slots that cross-fade, so one blow flows into the next without a pop.

const LOCO := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Pistol_Idle",
	"Idle_TalkingPhone", "Idle_FoldArms", "Walk_Formal", "Idle_Torch", "Idle_Talking", "Walk_Carry", "Fight"]
const UPPER := ["Pistol_Aim_Neutral", "Pistol_Idle", "Blk_L", "Blk_R", "Blk_H", "Blk_M", "SpBlk_M", "Lock_Hold"]
## Fight footwork: blend position x = to the right, y = forward, 1 = the loops' own speed.
const FOOTWORK := {"Fight_Idle": Vector2.ZERO, "Fight_Fwd": Vector2(0, 1), "Fight_Back": Vector2(0, -1),
	"Fight_Left": Vector2(-1, 0), "Fight_Right": Vector2(1, 0)}
const ACT_XFADE := 0.13
## Dead poses. The finisher victims play their whole move here and stay on its last frame.
const DOWN := ["Die_Back", "Die_Fwd", "V_Fin_Thrust", "V_Fin_Kesa"]

var _uanim: AnimationNodeAnimation
var _slots: Array[AnimationNodeAnimation] = []
var _slot := 0
var _act: AnimationNodeTransition
var _mix_tw: Tween
var _feet := Vector2.ZERO
var _loco_now := ""
var _upper_on := false
var full_busy := 0.0
var _life: AnimationNodeTransition
var style := ""


static func create(char_root: Node3D, fight_style := "") -> Animator:
	var t := Animator.new()
	t.name = "Tree"
	t.style = fight_style
	char_root.add_child(t)
	t.anim_player = t.get_path_to(char_root.get_node("Anim"))
	t.root_node = NodePath("..")
	t._build(char_root)
	t.active = true
	# transitions start with no input selected; pick one for each
	t.set("parameters/life/transition_request", "alive")
	t.set("parameters/upper/transition_request", fight_style + "Fight_Idle")
	t.set("parameters/act/transition_request", "s0")
	t.loco("Idle")
	return t


func _build(char_root: Node3D) -> void:
	var skel: Skeleton3D = char_root.get_node("Armature/Skeleton3D")
	var bt := AnimationNodeBlendTree.new()

	var loco := AnimationNodeTransition.new()
	loco.xfade_time = 0.22
	for n in LOCO:
		loco.add_input(n)
		if n == "Fight":
			var bs := AnimationNodeBlendSpace2D.new()
			bs.sync = true
			bs.min_space = Vector2(-1, -1)
			bs.max_space = Vector2(1, 1)
			for k in FOOTWORK:
				var fa := AnimationNodeAnimation.new()
				fa.animation = style + k
				bs.add_blend_point(fa, FOOTWORK[k])
			bt.add_node("a_" + n, bs)
			continue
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
	var uppers: Array = UPPER + [style + "Fight_Idle"]
	for n in uppers:
		upper.add_input(n)
		var a := AnimationNodeAnimation.new()
		a.animation = n
		bt.add_node("u_" + n, a)
	bt.add_node("upper", upper)
	for i in uppers.size():
		bt.connect_node("upper", i, "u_" + uppers[i])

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
	_uanim.animation = "Throw_Knife"
	bt.add_node("uanim", _uanim)
	bt.add_node("uone", uo)
	bt.connect_node("uone", 0, "ublend")
	bt.connect_node("uone", 1, "uanim")

	# two action slots that cross-fade into each other, mixed over everything above
	_act = AnimationNodeTransition.new()
	_act.xfade_time = ACT_XFADE
	for i in 2:
		var a := AnimationNodeAnimation.new()
		a.animation = style + "Fight_Idle"
		_slots.append(a)
		bt.add_node("s%d" % i, a)
		var sc := AnimationNodeTimeScale.new()
		bt.add_node("sscale%d" % i, sc)
		bt.connect_node("sscale%d" % i, 0, "s%d" % i)
		_act.add_input("s%d" % i)
		_act.set_input_reset(i, true)
	bt.add_node("act", _act)
	for i in 2:
		bt.connect_node("act", i, "sscale%d" % i)
	var mix := AnimationNodeBlend2.new()
	bt.add_node("actmix", mix)
	bt.connect_node("actmix", 0, "uone")
	bt.connect_node("actmix", 1, "act")

	var life := AnimationNodeTransition.new()
	_life = life
	life.xfade_time = 0.18
	life.add_input("alive")
	bt.add_node("life", life)
	bt.connect_node("life", 0, "actmix")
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


## Fight footwork: v is the move in the body's own frame (x right, y forward) in metres a
## second. The blend follows it and the loops speed up past their own pace.
func footwork(v: Vector2) -> void:
	var r := v / Moves.SHUFFLE_SPEED
	var k := maxf(r.length(), 1.0)
	_feet = _feet.lerp(r / k, 0.25)
	set("parameters/a_Fight/blend_position", _feet)
	loco("Fight", minf(k, 1.9))


## Play a full-body action. It cross-fades from whatever is showing, including the action
## before it. Returns how long it lasts.
func full_once(n: String, speed := 1.0, fade := 0.07) -> float:
	var mixed: float = get("parameters/actmix/blend_amount")
	_slot = 1 - _slot
	_slots[_slot].animation = n
	set("parameters/sscale%d/scale" % _slot, speed)
	# coming from no action at all: the slot itself needs no fade, the mix does it
	_act.xfade_time = ACT_XFADE if mixed > 0.5 else 0.0
	set("parameters/act/transition_request", "s%d" % _slot)
	_tween_mix(1.0, fade)
	var ap: AnimationPlayer = get_node(anim_player)
	var len := ap.get_animation(n).length if ap.has_animation(n) else 0.5
	full_busy = len / speed
	return full_busy


func stop_full(fade := 0.2) -> void:
	_tween_mix(0.0, fade)
	full_busy = 0.0


func playing() -> String:
	var mixed: float = get("parameters/actmix/blend_amount")
	return String(_slots[_slot].animation) if mixed > 0.5 and full_busy > 0.0 else ""


func _tween_mix(to: float, secs: float) -> void:
	if _mix_tw and _mix_tw.is_valid():
		_mix_tw.kill()
	if secs <= 0.0:
		set("parameters/actmix/blend_amount", to)
		return
	_mix_tw = create_tween()
	_mix_tw.tween_property(self, "parameters/actmix/blend_amount", to, secs)


## Switch to a down pose. snap skips the cross-fade, for paired moves that start where the
## body already stands.
func down(n: String, snap := false) -> void:
	if snap:
		_life.xfade_time = 0.0
		get_tree().create_timer(0.2, true, false, true).timeout.connect(func(): _life.xfade_time = 0.18)
	set("parameters/life/transition_request", n)


func revive() -> void:
	set("parameters/life/transition_request", "alive")


func _process(delta: float) -> void:
	if full_busy > 0.0:
		full_busy -= delta
