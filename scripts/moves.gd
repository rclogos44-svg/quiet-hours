class_name Moves
## Our own fight moves and takedowns, as keyframed poses for PoseAnim. Character space: the body
## faces +Z, +X is its left. Rotations in degrees: +X bends the spine forward and swings a leg
## back; +Z lifts the left arm; +Y turns the front toward the body's left.

# paired moves: the victim's animation and where the victim stands (attacker's character space)
const PAIRS := {
	"T_Slam": {"victim": "V_Slam", "down": "V_Slam_Down", "hit": 1.36},
	"T_Backbreaker": {"victim": "V_Backbreaker", "down": "V_BB_Down", "hit": 1.05},
}

# fighting stance, left foot forward (shared by several moves)
## Orthodox boxing stance, from boxing guides: feet a little wider than the shoulders, lead
## toes at the target, rear foot turned out 45 degrees with the heel just off the floor,
## knees bent, a slight forward lean, chin tucked, lead hand in front of the face, rear
## hand at the chin, elbows in.
const STANCE := {
	"hips": Vector3(0, -0.085, 0.02), "pelvis": Vector3(0, -28, 0),
	"spine_01": Vector3(6, 0, 0), "spine_02": Vector3(6, 0, 0), "spine_03": Vector3(4, 0, 0),
	"neck_01": Vector3(8, 16, 0), "Head": Vector3(4, 10, 0),
	"foot_l": Vector3(0, -8, 0), "foot_r": Vector3(10, -45, 0), "ball_r": Vector3(-10, 0, 0),
	"hand_l": Vector3(-90, -90, 0), "hand_r": Vector3(-90, 90, 0),
	"fist_l": 1.0, "fist_r": 1.0,
	"ik": {"foot_l": Vector3(0.13, 0.086, 0.2), "foot_r": Vector3(-0.21, 0.1, -0.2),
		"hand_l": Vector3(0.07, 1.44, 0.4), "hand_r": Vector3(-0.1, 1.39, 0.2)},
	"pole": {"hand_l": Vector3(0.3, -1, -0.15), "hand_r": Vector3(-0.3, -1, -0.15)},
}


static func with(base: Dictionary, over: Dictionary) -> Dictionary:
	var d := base.duplicate(true)
	for k in over:
		if (k == "ik" or k == "pole") and d.has(k):
			for kk in over[k]:
				d[k][kk] = over[k][kk]
		else:
			d[k] = over[k]
	return d


static func eul(b: Basis) -> Vector3:
	var e := b.get_euler()
	return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))


static func _feet(base: Dictionary, l: Vector3, r: Vector3) -> Dictionary:
	return with(base, {"ik": {"foot_l": l, "foot_r": r}})


const SHUFFLE_LEN := 0.42
const SHUFFLE_SPEED := 1.0   # metres a second the footwork loops are made for


## One step-and-drag cycle toward dir (character space). Each foot is planted (its spot slides
## back under the moving root) or swinging low to its next spot; the stance never crosses.
static func _shuffle(S: Dictionary, dir: Vector3, lead: String) -> Dictionary:
	var T := SHUFFLE_LEN
	var s := SHUFFLE_SPEED * T
	var trail := "foot_r" if lead == "foot_l" else "foot_l"
	var win := {lead: Vector2(0.0, 0.42), trail: Vector2(0.5, 0.92)}
	# where each foot sits relative to the root, in strides, averaged over the cycle
	var centre := 0.0
	for f in win:
		var w: Vector2 = win[f]
		centre += ((1.0 - w.y) + (w.y - w.x) * 0.5 - 0.5) * 0.5
	var keys := []
	var n := 12
	for k in n + 1:
		var u := float(k) / n
		var ik := {}
		var dip := 0.0
		for f in win:
			var w: Vector2 = win[f]
			var a := clampf((u - w.x) / (w.y - w.x), 0.0, 1.0)
			var lift := sin(PI * a) * 0.05
			dip += sin(PI * a) * 0.012
			ik[f] = S.ik[f] + dir * s * (smoothstep(0.0, 1.0, a) - u - centre) + Vector3(0, lift, 0)
		var hips: Vector3 = S.hips + Vector3(0, -dip, 0) + dir * 0.025 * sin(TAU * u)
		keys.append([u * T, with(S, {"hips": hips, "ik": ik, "ease": "linear"})])
	return {"len": T, "loop": true, "keys": keys}


## A blow to the side of the head. side +1: the head is knocked toward the body's left
## (a left hook landing on the right cheek), -1 toward the right. k scales how hard.
static func _head_hit(S: Dictionary, side: float, k := 1.0) -> Dictionary:
	var sx := side
	var snap := with(S, {"hips": Vector3(0.05 * sx * k, -0.11, -0.03), "pelvis": Vector3(0, -28 + 14 * sx * k, 0),
		"spine_01": Vector3(-2, 6 * sx * k, -4 * sx * k), "spine_02": Vector3(-4, 12 * sx * k, -8 * sx * k),
		"spine_03": Vector3(-4, 6 * sx * k, -6 * sx * k), "neck_01": Vector3(-6, 16 + 26 * sx * k, -18 * sx * k),
		"Head": Vector3(-4, 10 + 12 * sx * k, -12 * sx * k),
		"ik": {"hand_l": Vector3(0.22 + 0.06 * sx, 1.46, 0.32), "hand_r": Vector3(-0.22 + 0.06 * sx, 1.41, 0.12),
			"foot_l": Vector3(0.13, 0.086, 0.28), "foot_r": Vector3(-0.21, 0.13, -0.26)},
		"move": Vector3(0.08 * sx * k, 0, -0.08 * k), "ease": "out"})
	return {"len": 0.52, "keys": [
		[0.0, S],
		[0.09, snap],
		[0.22, with(S, {"hips": Vector3(0.03 * sx, -0.11, -0.02), "spine_02": Vector3(2, 6 * sx, -4 * sx),
			"neck_01": Vector3(0, 16 + 10 * sx, -6 * sx), "ik": {"foot_l": Vector3(0.13, 0.086, 0.3)},
			"move": Vector3(0.12 * sx * k, 0, -0.12 * k)})],
		[0.38, with(S, {"ik": {"foot_l": Vector3(0.13, 0.12, 0.24)}, "move": Vector3(0.13 * sx * k, 0, -0.13 * k)})],
		[0.52, with(S, {"move": Vector3(0.13 * sx * k, 0, -0.13 * k)})]]}


static var _cache := {}


static func all() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var m := {}
	var S := STANCE
	# breathing: a little sink and the hands drift down a touch
	var s2 := with(S, {"hips": Vector3(0, -0.1, 0.02), "ik": {"hand_l": Vector3(0.07, 1.425, 0.395), "hand_r": Vector3(-0.1, 1.375, 0.195)}})
	m["Fight_Idle"] = {"len": 1.0, "loop": true, "keys": [[0.0, S], [0.5, s2], [1.0, S]]}
	# footwork in the stance: the foot nearest the way you go steps first, the other follows
	m["Fight_Fwd"] = _shuffle(S, Vector3(0, 0, 1), "foot_l")
	m["Fight_Back"] = _shuffle(S, Vector3(0, 0, -1), "foot_r")
	m["Fight_Left"] = _shuffle(S, Vector3(1, 0, 0), "foot_l")
	m["Fight_Right"] = _shuffle(S, Vector3(-1, 0, 0), "foot_r")
	# shell guard: both gloves up against the face, chin down, elbows over the ribs
	var shell := with(S, {"hips": Vector3(0, -0.11, 0.0), "spine_01": Vector3(9, 0, 0), "spine_02": Vector3(9, 0, 0),
		"neck_01": Vector3(14, 14, 0), "ik": {"hand_l": Vector3(0.06, 1.5, 0.27), "hand_r": Vector3(-0.07, 1.49, 0.2)},
		"pole": {"hand_l": Vector3(0.1, -1, 0.2), "hand_r": Vector3(-0.1, -1, 0.2)}})
	m["Fight_Guard"] = {"len": 1.0, "loop": true, "keys": [[0.0, shell],
		[0.5, with(shell, {"hips": Vector3(0, -0.12, 0.0)})], [1.0, shell]]}

	# ---- straight punches and the lead hook, all from and back to the stance
	var jab := {"hips": Vector3(0, -0.095, 0.07), "pelvis": Vector3(0, -38, 0), "spine_01": Vector3(6, -4, 0),
		"spine_02": Vector3(8, -6, 0), "neck_01": Vector3(8, 24, 0), "Head": Vector3(4, 12, 0),
		"ik": {"hand_l": Vector3(-0.01, 1.5, 0.8), "hand_r": Vector3(-0.08, 1.42, 0.2), "foot_r": Vector3(-0.21, 0.1, -0.3)},
		"pole": {"hand_l": Vector3(0.6, -1, 0)}}
	m["F_Jab"] = {"len": 0.46, "keys": [
		[0.0, S],
		[0.12, with(S, with(jab, {"move": Vector3(0, 0, 0.1), "ease": "out"}))],
		[0.2, with(S, with(jab, {"ik": {"hand_l": Vector3(0.0, 1.49, 0.72)}, "move": Vector3(0, 0, 0.1)}))],
		[0.33, with(S, {"ik": {"foot_r": Vector3(-0.21, 0.13, -0.25)}, "move": Vector3(0, 0, 0.1)})],
		[0.46, with(S, {"move": Vector3(0, 0, 0.1)})]]}
	var cross := {"hips": Vector3(0, -0.1, 0.08), "pelvis": Vector3(0, 14, 0), "spine_01": Vector3(8, 6, 0),
		"spine_02": Vector3(8, 10, 0), "neck_01": Vector3(8, -4, 0), "Head": Vector3(4, 0, 0),
		"foot_r": Vector3(28, -12, 0), "ball_r": Vector3(-34, 0, 0),
		"ik": {"hand_r": Vector3(0.03, 1.5, 0.78), "hand_l": Vector3(0.1, 1.44, 0.24), "foot_r": Vector3(-0.19, 0.14, -0.2)},
		"pole": {"hand_r": Vector3(-0.6, -1, 0)}}
	m["F_Cross"] = {"len": 0.52, "keys": [
		[0.0, S],
		[0.06, with(S, {"hips": Vector3(0, -0.1, 0.0), "pelvis": Vector3(0, -33, 0)})],
		[0.16, with(S, with(cross, {"move": Vector3(0, 0, 0.06), "ease": "out"}))],
		[0.26, with(S, with(cross, {"pelvis": Vector3(0, 10, 0), "ik": {"hand_r": Vector3(0.01, 1.49, 0.68)}, "move": Vector3(0, 0, 0.06)}))],
		[0.52, with(S, {"move": Vector3(0, 0, 0.06)})]]}
	var hook := {"hips": Vector3(0, -0.11, 0.03), "pelvis": Vector3(0, 10, 0), "spine_01": Vector3(4, 14, 0),
		"spine_02": Vector3(4, 18, -4), "neck_01": Vector3(8, 2, 0), "foot_l": Vector3(0, -40, 0),
		"ik": {"hand_l": Vector3(-0.12, 1.48, 0.54), "hand_r": Vector3(-0.1, 1.42, 0.18)}, "pole": {"hand_l": Vector3(1, 0.7, 0)}}
	m["F_HookL"] = {"len": 0.56, "keys": [
		[0.0, S],
		[0.08, with(S, {"hips": Vector3(0, -0.11, 0.0), "pelvis": Vector3(0, -42, 0), "spine_02": Vector3(4, -10, 0),
			"ik": {"hand_l": Vector3(0.18, 1.44, 0.36)}, "pole": {"hand_l": Vector3(1, 0.2, 0)}})],
		[0.19, with(S, with(hook, {"ease": "out"}))],
		[0.3, with(S, with(hook, {"pelvis": Vector3(0, 16, 0), "spine_02": Vector3(4, 22, -4),
			"ik": {"hand_l": Vector3(-0.24, 1.46, 0.4)}, "pole": {"hand_l": Vector3(1, 0.7, -0.3)}}))],
		[0.56, S]]}

	# ---- fight moves (player)
	m["F_Uppercut"] = {"len": 0.62, "keys": [
		[0.0, S],
		[0.16, with(S, {"hips": Vector3(0, -0.17, 0.03), "pelvis": Vector3(0, -34, 0), "spine_02": Vector3(10, -4, 8),
			"ik": {"hand_r": Vector3(-0.16, 1.02, 0.18)}, "pole": {"hand_r": Vector3(-0.6, -1, 0)}})],
		[0.3, with(S, {"hips": Vector3(0, -0.04, 0.1), "pelvis": Vector3(0, 16, 0), "spine_02": Vector3(2, 10, -4),
			"hand_r": Vector3(0, -90, -90), "ik": {"hand_r": Vector3(-0.02, 1.58, 0.58)}, "pole": {"hand_r": Vector3(-0.6, -1, 0)}, "move": Vector3(0, 0, 0.18), "ease": "out"})],
		[0.42, with(S, {"hips": Vector3(0, -0.05, 0.08), "pelvis": Vector3(0, 12, 0), "hand_r": Vector3(0, -90, -90),
			"ik": {"hand_r": Vector3(-0.04, 1.66, 0.48)}, "pole": {"hand_r": Vector3(-0.6, -1, 0)}, "move": Vector3(0, 0, 0.2)})],
		[0.62, with(S, {"move": Vector3(0, 0, 0.2)})]]}
	m["F_FrontKick"] = {"len": 0.72, "keys": [
		[0.0, S],
		[0.18, with(S, {"hips": Vector3(0, -0.04, -0.03), "pelvis": Vector3(0, -10, 0), "spine_02": Vector3(-6, 0, 0),
			"ik": {"foot_r": Vector3(-0.12, 0.6, 0.22)}, "pole": {"foot_r": Vector3(-0.1, 0.4, 1)}})],
		[0.32, with(S, {"hips": Vector3(0, -0.02, -0.08), "pelvis": Vector3(0, -6, 0), "spine_01": Vector3(-8, 0, 0), "spine_02": Vector3(-8, 0, 0),
			"foot_r": Vector3(-60, 0, 0), "ik": {"foot_r": Vector3(-0.08, 1.0, 0.82)}, "pole": {"foot_r": Vector3(-0.1, 1, 0.3)}, "ease": "out"})],
		[0.46, with(S, {"hips": Vector3(0, -0.04, -0.03), "ik": {"foot_r": Vector3(-0.12, 0.58, 0.26)}, "pole": {"foot_r": Vector3(-0.1, 0.4, 1)}})],
		[0.72, S]]}
	m["F_Roundhouse"] = {"len": 0.82, "keys": [
		[0.0, S],
		[0.16, with(S, {"pelvis": Vector3(0, 40, 0), "spine_01": Vector3(0, -12, 0), "spine_02": Vector3(0, -12, 0), "neck_01": Vector3(0, -20, 0),
			"foot_l": Vector3(0, 70, 0), "ik": {"foot_r": Vector3(-0.38, 0.62, -0.02)}, "pole": {"foot_r": Vector3(-1, 0.3, 0.4)}})],
		[0.33, with(S, {"hips": Vector3(0, 0.0, 0.0), "pelvis": Vector3(0, 82, -22), "spine_01": Vector3(0, -18, -8), "spine_02": Vector3(0, -18, -8),
			"spine_03": Vector3(0, -14, -6), "neck_01": Vector3(0, -32, 10), "foot_l": Vector3(0, 95, 0), "foot_r": Vector3(40, 0, 0),
			"ik": {"foot_r": Vector3(-0.02, 1.08, 0.84), "hand_r": Vector3(-0.42, 1.05, -0.2), "hand_l": Vector3(0.04, 1.48, 0.28)},
			"pole": {"foot_r": Vector3(0, 1, 0)}, "ease": "out"})],
		[0.5, with(S, {"pelvis": Vector3(0, 45, 0), "foot_l": Vector3(0, 60, 0), "ik": {"foot_r": Vector3(-0.32, 0.6, 0.12)}, "pole": {"foot_r": Vector3(-1, 0.3, 0.4)}})],
		[0.82, S]]}
	m["F_Counter"] = {"len": 0.72, "keys": [
		[0.0, S],
		[0.12, with(S, {"spine_02": Vector3(-4, -6, 0), "hand_l": Vector3(-90, -60, 40),
			"ik": {"hand_l": Vector3(0.26, 1.62, 0.36), "hand_r": Vector3(-0.12, 1.38, 0.1)}, "pole": {"hand_l": Vector3(1, -0.3, 0)}})],
		[0.3, with(S, {"hips": Vector3(0, -0.08, 0.07), "pelvis": Vector3(0, 22, 0), "spine_01": Vector3(6, 8, 0), "spine_02": Vector3(6, 8, 0),
			"foot_r": Vector3(30, -20, 0), "ball_r": Vector3(-34, 0, 0), "ik": {"hand_r": Vector3(-0.02, 1.5, 0.66), "hand_l": Vector3(0.12, 1.42, 0.2), "foot_r": Vector3(-0.17, 0.14, -0.22)},
			"move": Vector3(0, 0, 0.25), "ease": "out"})],
		[0.44, with(S, {"hips": Vector3(0, -0.08, 0.05), "pelvis": Vector3(0, 16, 0), "ik": {"hand_r": Vector3(-0.04, 1.48, 0.56)}, "move": Vector3(0, 0, 0.27)})],
		[0.72, with(S, {"move": Vector3(0, 0, 0.27)})]]}
	m["F_Dodge"] = {"len": 0.46, "keys": [
		[0.0, S],
		[0.12, with(S, {"hips": Vector3(0, -0.02, 0), "spine_02": Vector3(10, 0, 0),
			"ik": {"foot_l": Vector3(0.16, 0.2, 0.12), "foot_r": Vector3(-0.18, 0.22, -0.18)}})],
		[0.3, with(S, {"hips": Vector3(0, -0.22, 0), "spine_02": Vector3(18, 0, 0),
			"ik": {"foot_l": Vector3(0.2, 0.086, 0.18), "foot_r": Vector3(-0.2, 0.086, -0.26)}})],
		[0.46, S]]}

	# ---- enemy: a telegraphed haymaker (wind-up 0.55 s, lands at 0.8 s)
	var wind := with(S, {"hips": Vector3(0, -0.06, -0.06), "pelvis": Vector3(0, -45, 0), "spine_02": Vector3(-4, -10, 0),
		"ik": {"hand_r": Vector3(-0.34, 1.56, -0.2), "hand_l": Vector3(0.12, 1.42, 0.36)}, "pole": {"hand_r": Vector3(-1, -0.2, -0.3)}})
	m["E_Swing"] = {"len": 1.15, "keys": [
		[0.0, S], [0.55, wind], [0.62, with(wind, {"ik": {"hand_r": Vector3(-0.36, 1.58, -0.24)}})],
		[0.8, with(S, {"hips": Vector3(0, -0.1, 0.08), "pelvis": Vector3(0, 30, 0), "spine_02": Vector3(8, 14, 0),
			"hand_r": Vector3(-90, 160, 0), "ik": {"hand_r": Vector3(0.06, 1.5, 0.56), "foot_r": Vector3(-0.21, 0.1, -0.5)},
			"pole": {"hand_r": Vector3(-0.3, 0.2, -1)}, "move": Vector3(0, 0, 0.3), "ease": "in"})],
		[0.9, with(S, {"pelvis": Vector3(0, 40, 0), "ik": {"hand_r": Vector3(0.28, 1.38, 0.36), "foot_r": Vector3(-0.21, 0.1, -0.5)}, "move": Vector3(0, 0, 0.3)})],
		[1.15, with(S, {"move": Vector3(0, 0, 0.3)})]]}
	# ---- enemy: a quick jab with a short tell (a dip and the glove drawn back), stepping in
	m["E_Jab"] = {"len": 0.66, "keys": [
		[0.0, S],
		[0.18, with(S, {"hips": Vector3(0, -0.12, -0.03), "pelvis": Vector3(0, -22, 0), "spine_02": Vector3(10, 0, 0),
			"ik": {"hand_l": Vector3(0.12, 1.4, 0.28)}})],
		[0.3, with(S, with(jab, {"move": Vector3(0, 0, 0.32), "ease": "out"}))],
		[0.38, with(S, with(jab, {"ik": {"hand_l": Vector3(0.0, 1.49, 0.72)}, "move": Vector3(0, 0, 0.32)}))],
		[0.5, with(S, {"ik": {"foot_r": Vector3(-0.21, 0.13, -0.25)}, "move": Vector3(0, 0, 0.32)})],
		[0.66, with(S, {"move": Vector3(0, 0, 0.32)})]]}

	# ---- getting hit. The blow lands at 0; the body gives way fast, is pushed back (root
	# motion) and comes back to the stance. A planted foot keeps its spot while the root slides.
	m["R_Face"] = {"len": 0.5, "keys": [
		[0.0, S],
		[0.08, with(S, {"hips": Vector3(0, -0.1, -0.05), "spine_01": Vector3(-4, 0, 0), "spine_02": Vector3(-10, 0, 0),
			"spine_03": Vector3(-8, 0, 0), "neck_01": Vector3(-20, 12, 0), "Head": Vector3(-14, 4, 0),
			"ik": {"hand_l": Vector3(0.25, 1.48, 0.3), "hand_r": Vector3(-0.27, 1.42, 0.08), "foot_l": Vector3(0.13, 0.086, 0.32),
				"foot_r": Vector3(-0.21, 0.16, -0.3)}, "move": Vector3(0, 0, -0.12), "ease": "out"})],
		[0.2, with(S, {"hips": Vector3(0, -0.11, -0.02), "spine_02": Vector3(-4, 0, 0), "neck_01": Vector3(-6, 14, 0),
			"ik": {"foot_l": Vector3(0.13, 0.086, 0.38)}, "move": Vector3(0, 0, -0.18)})],
		[0.36, with(S, {"ik": {"foot_l": Vector3(0.13, 0.12, 0.28)}, "move": Vector3(0, 0, -0.2)})],
		[0.5, with(S, {"move": Vector3(0, 0, -0.2)})]]}
	m["R_HeadL"] = _head_hit(S, 1.0)
	m["R_HeadR"] = _head_hit(S, -1.0)
	m["R_Uppercut"] = {"len": 0.66, "keys": [
		[0.0, S],
		[0.1, with(S, {"hips": Vector3(0, -0.04, -0.07), "spine_01": Vector3(-8, 0, 0), "spine_02": Vector3(-14, 0, 0),
			"spine_03": Vector3(-10, 0, 0), "neck_01": Vector3(-34, 6, 0), "Head": Vector3(-18, 0, 0),
			"foot_r": Vector3(30, -40, 0), "ball_r": Vector3(-30, 0, 0),
			"ik": {"hand_l": Vector3(0.3, 1.46, 0.28), "hand_r": Vector3(-0.32, 1.4, 0.06), "foot_l": Vector3(0.13, 0.086, 0.36),
				"foot_r": Vector3(-0.21, 0.16, -0.22)}, "move": Vector3(0, 0, -0.16), "ease": "out"})],
		[0.26, with(S, {"hips": Vector3(0, -0.12, -0.04), "spine_02": Vector3(-6, 0, 0), "neck_01": Vector3(-14, 12, 0),
			"ik": {"hand_l": Vector3(0.2, 1.4, 0.3), "foot_l": Vector3(0.13, 0.086, 0.46), "foot_r": Vector3(-0.21, 0.1, -0.24)},
			"move": Vector3(0, 0, -0.26)})],
		[0.44, with(S, {"ik": {"foot_l": Vector3(0.13, 0.13, 0.32)}, "move": Vector3(0, 0, -0.28)})],
		[0.66, with(S, {"move": Vector3(0, 0, -0.28)})]]}
	m["R_Body"] = {"len": 0.7, "keys": [
		[0.0, S],
		[0.12, with(S, {"hips": Vector3(0, -0.15, -0.12), "spine_01": Vector3(20, 0, 0), "spine_02": Vector3(18, 0, 0),
			"spine_03": Vector3(10, 0, 0), "neck_01": Vector3(-6, 10, 0), "hand_l": Vector3(-30, -90, 0), "hand_r": Vector3(-30, 90, 0),
			"ik": {"hand_l": Vector3(0.1, 1.08, 0.3), "hand_r": Vector3(-0.1, 1.06, 0.26), "foot_l": Vector3(0.13, 0.086, 0.5),
				"foot_r": Vector3(-0.21, 0.18, -0.24)}, "move": Vector3(0, 0, -0.3), "ease": "out"})],
		[0.3, with(S, {"hips": Vector3(0, -0.16, -0.1), "spine_01": Vector3(16, 0, 0), "spine_02": Vector3(14, 0, 0),
			"hand_l": Vector3(-40, -90, 0), "hand_r": Vector3(-40, 90, 0),
			"ik": {"hand_l": Vector3(0.1, 1.14, 0.3), "hand_r": Vector3(-0.1, 1.12, 0.26), "foot_l": Vector3(0.13, 0.086, 0.56), "foot_r": Vector3(-0.21, 0.1, -0.22)},
			"move": Vector3(0, 0, -0.42)})],
		[0.5, with(S, {"hips": Vector3(0, -0.12, -0.03), "ik": {"foot_l": Vector3(0.13, 0.14, 0.34)}, "move": Vector3(0, 0, -0.45)})],
		[0.7, with(S, {"move": Vector3(0, 0, -0.45)})]]}
	# a big blow from the left side: the head whips over, the body stumbles away with a
	# cross-step and catches itself
	var big := _head_hit(S, -1.0, 1.6)
	m["R_Stagger"] = {"len": 0.92, "keys": [
		[0.0, S],
		[0.1, big.keys[1][1]],
		[0.32, with(S, {"hips": Vector3(-0.06, -0.15, -0.02), "spine_02": Vector3(4, -10, 10), "neck_01": Vector3(-6, -14, 16),
			"ik": {"foot_r": Vector3(-0.5, 0.086, -0.32), "foot_l": Vector3(0.38, 0.12, 0.3), "hand_l": Vector3(0.34, 1.36, 0.26), "hand_r": Vector3(-0.42, 1.3, 0.0)},
			"move": Vector3(-0.32, 0, -0.26)})],
		[0.54, with(S, {"hips": Vector3(0, -0.13, 0.0), "spine_02": Vector3(6, -4, 4),
			"ik": {"foot_l": Vector3(0.13, 0.086, 0.2), "foot_r": Vector3(-0.21, 0.1, -0.2)}, "move": Vector3(-0.44, 0, -0.34)})],
		[0.92, with(S, {"move": Vector3(-0.46, 0, -0.36)})]]}
	# a blow taken on the gloves
	m["R_Block"] = {"len": 0.36, "keys": [
		[0.0, shell],
		[0.07, with(shell, {"hips": Vector3(0, -0.12, -0.04), "spine_02": Vector3(4, 0, 0), "neck_01": Vector3(8, 14, 0),
			"ik": {"hand_l": Vector3(0.06, 1.52, 0.2), "hand_r": Vector3(-0.07, 1.51, 0.14), "foot_l": Vector3(0.13, 0.086, 0.28)},
			"move": Vector3(0, 0, -0.08), "ease": "out"})],
		[0.36, with(shell, {"move": Vector3(0, 0, -0.1)})]]}

	# ---- takedowns
	# knockout punch: an overhand right to the jaw of someone in front (victim 1 m ahead)
	m["T_KOPunch"] = {"len": 1.25, "keys": [
		[0.0, S],
		[0.32, with(S, {"hips": Vector3(0, -0.1, -0.08), "pelvis": Vector3(0, -48, 0), "spine_02": Vector3(-5, -14, -6),
			"ik": {"hand_r": Vector3(-0.32, 1.72, -0.16), "hand_l": Vector3(0.1, 1.4, 0.55)}, "pole": {"hand_r": Vector3(-1, 0.2, -0.4)}})],
		[0.46, with(S, {"hips": Vector3(0, -0.15, 0.14), "pelvis": Vector3(0, 32, 0), "spine_01": Vector3(8, 8, 0), "spine_02": Vector3(10, 12, 0),
			"foot_r": Vector3(35, -25, 0), "ball_r": Vector3(-40, 0, 0), "hand_r": Vector3(-60, 90, 0),
			"ik": {"hand_r": Vector3(0.02, 1.56, 0.74), "hand_l": Vector3(0.14, 1.36, 0.3), "foot_r": Vector3(-0.16, 0.16, -0.2)},
			"pole": {"hand_r": Vector3(-0.6, 0.6, -0.3)}, "move": Vector3(0, 0, 0.2), "ease": "in"})],
		[0.64, with(S, {"hips": Vector3(0, -0.16, 0.14), "pelvis": Vector3(0, 40, 0), "spine_02": Vector3(20, 20, 0),
			"ik": {"hand_r": Vector3(0.26, 1.2, 0.58), "foot_r": Vector3(-0.16, 0.14, -0.2)}, "foot_r": Vector3(30, -25, 0), "ball_r": Vector3(-34, 0, 0), "move": Vector3(0, 0, 0.22)})],
		[1.25, with(S, {"move": Vector3(0, 0, 0.22)})]]}
	# pistol whip: the gun hand comes down hard across the head of someone in front
	var gun_ready := with(S, {"hand_r": Vector3(-90, 90, 0), "ik": {"hand_r": Vector3(-0.16, 1.2, 0.34)}})
	m["T_PistolWhip"] = {"len": 1.0, "keys": [
		[0.0, gun_ready],
		[0.28, with(S, {"hips": Vector3(0, -0.06, -0.04), "pelvis": Vector3(0, -30, 0), "spine_02": Vector3(-6, -10, -6),
			"hand_r": Vector3(-170, 90, 0), "ik": {"hand_r": Vector3(-0.24, 1.9, 0.02), "hand_l": Vector3(0.12, 1.4, 0.5)}, "pole": {"hand_r": Vector3(-1, 0.4, 0)}})],
		[0.42, with(S, {"hips": Vector3(0, -0.13, 0.1), "pelvis": Vector3(0, 28, 0), "spine_02": Vector3(14, 22, 0),
			"hand_r": Vector3(-30, 100, 0), "ik": {"hand_r": Vector3(0.08, 1.5, 0.62)}, "pole": {"hand_r": Vector3(-0.8, 0.3, -0.3)},
			"move": Vector3(0, 0, 0.15), "ease": "in"})],
		[0.58, with(S, {"hips": Vector3(0, -0.14, 0.1), "pelvis": Vector3(0, 36, 0), "spine_02": Vector3(20, 24, 0),
			"hand_r": Vector3(0, 110, 0), "ik": {"hand_r": Vector3(0.3, 1.08, 0.4)}, "move": Vector3(0, 0, 0.16)})],
		[1.0, with(gun_ready, {"move": Vector3(0, 0, 0.16)})]]}
	# flying kick from a sprint: off the left foot, right leg straight out at chest height
	var run := with(S, {"hips": Vector3(0, -0.05, 0), "pelvis": Vector3(0, 0, 0), "spine_01": Vector3(10, 0, 0), "spine_02": Vector3(6, 0, 0), "neck_01": Vector3(-10, 0, 0),
		"foot_r": Vector3(30, 0, 0), "ik": {"foot_l": Vector3(0.11, 0.086, 0.28), "foot_r": Vector3(-0.11, 0.26, -0.32),
		"hand_l": Vector3(0.2, 1.2, -0.1), "hand_r": Vector3(-0.16, 1.35, 0.3)}})
	m["T_FlyKick"] = {"len": 1.15, "keys": [
		[0.0, run],
		[0.12, with(run, {"hips": Vector3(0, 0.14, 0.04), "spine_01": Vector3(0, 0, 0), "foot_l": Vector3(40, 0, 0),
			"ik": {"foot_l": Vector3(0.11, 0.3, -0.12), "foot_r": Vector3(-0.1, 0.78, 0.24), "hand_l": Vector3(0.14, 1.62, 0.3), "hand_r": Vector3(-0.22, 1.5, 0.05)},
			"pole": {"foot_r": Vector3(-0.1, 0.5, 1)}, "move": Vector3(0, 0, 0.3)})],
		[0.34, with(run, {"hips": Vector3(0, 0.44, 0.06), "spine_01": Vector3(-10, 0, 0), "spine_02": Vector3(-6, 0, 0), "neck_01": Vector3(8, 0, 0),
			"foot_r": Vector3(-75, 0, 0), "foot_l": Vector3(30, 0, 0),
			"ik": {"foot_r": Vector3(-0.06, 1.36, 0.88), "foot_l": Vector3(0.13, 0.9, 0.0), "hand_l": Vector3(0.12, 1.86, 0.3), "hand_r": Vector3(-0.26, 1.72, 0.0)},
			"pole": {"foot_r": Vector3(0, 1, 0.2), "foot_l": Vector3(0.1, 0.3, 1)}, "move": Vector3(0, 0, 1.3), "ease": "out"})],
		[0.58, with(S, {"hips": Vector3(0, -0.2, 0.04), "spine_02": Vector3(16, 0, 0), "pelvis": Vector3(0, -10, 0),
			"ik": {"foot_l": Vector3(0.14, 0.086, 0.06), "foot_r": Vector3(-0.15, 0.086, 0.34), "hand_l": Vector3(0.35, 1.3, 0.2), "hand_r": Vector3(-0.3, 1.25, 0.25)},
			"move": Vector3(0, 0, 1.62), "ease": "in"})],
		[1.15, with(S, {"move": Vector3(0, 0, 1.72)})]]}
	# superman punch: rear knee comes forward, snaps back, and the right hand flies straight out
	m["T_Superman"] = {"len": 1.05, "keys": [
		[0.0, run],
		[0.13, with(run, {"hips": Vector3(0, 0.06, 0.04), "ik": {"foot_r": Vector3(-0.1, 0.62, 0.32), "hand_r": Vector3(-0.14, 1.45, 0.02)},
			"pole": {"foot_r": Vector3(-0.1, 0.4, 1)}, "move": Vector3(0, 0, 0.35)})],
		[0.31, with(run, {"hips": Vector3(0, 0.22, 0.16), "spine_01": Vector3(14, 0, 0), "spine_02": Vector3(12, 8, 0), "pelvis": Vector3(0, 12, 0),
			"foot_r": Vector3(60, 0, 0), "hand_r": Vector3(-90, 90, 0),
			"ik": {"foot_r": Vector3(-0.12, 0.78, -0.72), "foot_l": Vector3(0.12, 0.5, 0.26), "hand_r": Vector3(-0.02, 1.7, 0.9), "hand_l": Vector3(0.26, 1.42, -0.08)},
			"pole": {"foot_r": Vector3(0, -1, 0), "foot_l": Vector3(0.1, 0.2, 1)}, "move": Vector3(0, 0, 1.2), "ease": "out"})],
		[0.52, with(S, {"hips": Vector3(0, -0.17, 0.06), "spine_02": Vector3(12, 0, 0),
			"ik": {"foot_l": Vector3(0.14, 0.086, 0.3), "foot_r": Vector3(-0.15, 0.086, -0.12)}, "move": Vector3(0, 0, 1.45), "ease": "in"})],
		[1.05, with(S, {"move": Vector3(0, 0, 1.5)})]]}

	# body slam from behind: grab, lift, press overhead, flip and slam them on their back in front
	var stand := {"hips": Vector3(0, -0.04, 0), "spine_02": Vector3(4, 0, 0),
		"hand_l": Vector3(0, -40, 0), "hand_r": Vector3(0, 40, 0), "fist_l": 0.3, "fist_r": 0.3,
		"ik": {"foot_l": Vector3(0.13, 0.086, 0.02), "foot_r": Vector3(-0.13, 0.086, -0.06),
			"hand_l": Vector3(0.2, 1.18, 0.38), "hand_r": Vector3(-0.2, 1.18, 0.38)}}
	var squat := with(stand, {"hips": Vector3(0, -0.3, 0.04), "spine_01": Vector3(14, 0, 0), "spine_02": Vector3(14, 0, 0),
		"ik": {"foot_l": Vector3(0.2, 0.086, 0.04), "foot_r": Vector3(-0.2, 0.086, -0.08), "hand_l": Vector3(0.2, 0.86, 0.46), "hand_r": Vector3(-0.2, 0.98, 0.46)}})
	m["T_Slam"] = {"len": 2.1, "keys": [
		[0.0, stand], [0.3, squat],
		[0.7, with(squat, {"hips": Vector3(0, -0.12, 0.02), "spine_01": Vector3(2, 0, 0), "spine_02": Vector3(0, 0, 0),
			"ik": {"hand_l": Vector3(0.2, 1.36, 0.32), "hand_r": Vector3(-0.2, 1.36, 0.32)}})],
		[1.05, with(squat, {"hips": Vector3(0, -0.06, 0), "spine_01": Vector3(-6, 0, 0), "spine_02": Vector3(-6, 0, 0),
			"hand_l": Vector3(180, 0, 0), "hand_r": Vector3(180, 0, 0),
			"ik": {"hand_l": Vector3(0.24, 2.12, 0.16), "hand_r": Vector3(-0.24, 2.12, 0.16)}, "pole": {"hand_l": Vector3(1, 0, -0.3), "hand_r": Vector3(-1, 0, -0.3)}})],
		[1.36, with(squat, {"hips": Vector3(0, -0.36, 0.14), "spine_01": Vector3(24, 0, 0), "spine_02": Vector3(24, 0, 0), "neck_01": Vector3(-14, 0, 0),
			"ik": {"hand_l": Vector3(0.24, 0.62, 0.92), "hand_r": Vector3(-0.24, 0.62, 0.92), "foot_l": Vector3(0.2, 0.086, 0.12), "foot_r": Vector3(-0.2, 0.086, -0.12)}, "ease": "in"})],
		[1.6, with(squat, {"hips": Vector3(0, -0.32, 0.12), "spine_01": Vector3(20, 0, 0), "spine_02": Vector3(20, 0, 0),
			"ik": {"hand_l": Vector3(0.26, 0.72, 0.7), "hand_r": Vector3(-0.26, 0.72, 0.7), "foot_l": Vector3(0.2, 0.086, 0.12), "foot_r": Vector3(-0.2, 0.086, -0.12)}})],
		[2.1, with(S, {})]]}
	# victim: stands 0.45 m in front, back turned; ends on their back, head toward the attacker
	var v_stand := {"hips": Vector3(0, 0, 0.45), "upperarm_l": Vector3(0, 0, -72), "upperarm_r": Vector3(0, 0, 72),
		"lowerarm_l": Vector3(0, -12, 0), "lowerarm_r": Vector3(0, 12, 0)}
	var v_grab := with(v_stand, {"spine_02": Vector3(-8, 0, 0), "neck_01": Vector3(-10, 0, 0), "upperarm_l": Vector3(0, -20, -58), "upperarm_r": Vector3(0, 20, 58),
		"lowerarm_l": Vector3(0, -60, 0), "lowerarm_r": Vector3(0, 60, 0)})
	var v_air := {"upperarm_l": Vector3(0, -15, -45), "upperarm_r": Vector3(0, 15, 45), "lowerarm_l": Vector3(0, -40, 0), "lowerarm_r": Vector3(0, 40, 0),
		"thigh_l": Vector3(-20, 0, 0), "thigh_r": Vector3(-10, 0, 0), "calf_l": Vector3(40, 0, 0), "calf_r": Vector3(30, 0, 0)}
	var v_lie := {"pelvis": Vector3(270, 0, 0), "hips": Vector3(0, -0.84, 1.16), "upperarm_l": Vector3(0, 30, -70), "upperarm_r": Vector3(0, -30, 70),
		"lowerarm_l": Vector3(0, -20, 0), "lowerarm_r": Vector3(0, 20, 0), "thigh_l": Vector3(-6, 0, 8), "thigh_r": Vector3(-4, 0, -6),
		"calf_l": Vector3(10, 0, 0), "calf_r": Vector3(6, 0, 0), "neck_01": Vector3(0, 20, 0)}
	m["V_Slam"] = {"len": 2.1, "keys": [
		[0.0, v_stand], [0.3, v_grab],
		[0.7, with(v_air, {"hips": Vector3(0, 0.46, 0.38), "thigh_l": Vector3(-30, 0, 0), "calf_l": Vector3(50, 0, 0)})],
		[1.05, with(v_air, {"pelvis": Vector3(90, 0, 0), "hips": Vector3(0, 1.3, 0.2), "spine_02": Vector3(-8, 0, 0)})],
		[1.36, with(v_lie, {"hips": Vector3(0, -0.8, 1.16), "ease": "in"})],
		[1.48, with(v_lie, {"hips": Vector3(0, -0.78, 1.16)})],
		[1.6, v_lie], [2.1, v_lie]]}
	m["V_Slam_Down"] = {"len": 0.5, "loop": true, "keys": [[0.0, v_lie], [0.5, v_lie]]}

	# backbreaker from behind: scoop them up across the chest, drop to the left knee, their back
	# lands across the right knee, then roll them off onto the ground
	var kneel := {"hips": Vector3(0, -0.45, 0.0), "spine_01": Vector3(14, 0, 0), "spine_02": Vector3(10, 0, 0),
		"foot_l": Vector3(65, 0, 0), "ball_l": Vector3(-85, 0, 0), "fist_l": 0.3, "fist_r": 0.3,
		"ik": {"foot_r": Vector3(-0.17, 0.086, 0.48), "foot_l": Vector3(0.12, 0.17, -0.42),
			"hand_l": Vector3(0.22, 0.78, 0.42), "hand_r": Vector3(-0.46, 0.72, 0.4)},
		"pole": {"foot_l": Vector3(0, -1, 0.5), "foot_r": Vector3(-0.1, 0.2, 1)}}
	m["T_Backbreaker"] = {"len": 2.3, "keys": [
		[0.0, stand],
		[0.3, with(squat, {"ik": {"hand_l": Vector3(0.16, 0.94, 0.5), "hand_r": Vector3(-0.22, 1.2, 0.5)}})],
		[0.75, with(stand, {"hips": Vector3(0, -0.08, 0), "spine_02": Vector3(-6, 0, 0),
			"ik": {"hand_l": Vector3(0.26, 1.16, 0.36), "hand_r": Vector3(-0.32, 1.16, 0.36)}})],
		# the left foot swings back off the floor on the way down
		[0.92, with(stand, {"hips": Vector3(0, -0.22, 0), "spine_02": Vector3(-2, 0, 0), "foot_l": Vector3(30, 0, 0),
			"ik": {"foot_l": Vector3(0.12, 0.3, -0.25), "hand_l": Vector3(0.24, 1.0, 0.4), "hand_r": Vector3(-0.38, 0.95, 0.38)}})],
		[1.05, with(kneel, {"ease": "in"})],
		[1.4, with(kneel, {"hips": Vector3(0, -0.44, 0.0)})],
		[1.75, with(kneel, {"spine_01": Vector3(22, 0, 0), "ik": {"hand_l": Vector3(0.2, 0.62, 0.72), "hand_r": Vector3(-0.3, 0.6, 0.72)}})],
		# getting up: the back foot stays planted on its toes while the knee comes off the floor
		[2.0, with(kneel, {"hips": Vector3(0, -0.26, 0.0), "spine_01": Vector3(10, 0, 0), "foot_l": Vector3(40, 0, 0), "ball_l": Vector3(-40, 0, 0),
			"ik": {"foot_l": Vector3(0.13, 0.2, -0.3), "hand_l": Vector3(0.12, 1.3, 0.3), "hand_r": Vector3(-0.14, 1.28, 0.22)}})],
		[2.3, with(S, {})]]}
	# held face up across the chest: spine toward the attacker's left, face to the sky
	var across := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)).get_rotation_quaternion()
	var v_carry := {"pelvis": across, "hips": Vector3(-0.08, 0.3, 0.46), "neck_01": Vector3(-25, 0, 0),
		"upperarm_l": Vector3(0, 60, -20), "upperarm_r": Vector3(0, -60, 20), "lowerarm_l": Vector3(0, 0, -20), "lowerarm_r": Vector3(0, 0, 20),
		"thigh_l": Vector3(6, 0, 0), "thigh_r": Vector3(2, 0, 0), "calf_l": Vector3(78, 0, 0), "calf_r": Vector3(70, 0, 0)}
	var v_knee := with(v_carry, {"hips": Vector3(-0.24, -0.23, 0.43), "spine_01": Vector3(-12, 0, 0), "spine_02": Vector3(-12, 0, 0),
		"spine_03": Vector3(-10, 0, 0), "neck_01": Vector3(-24, 0, 0), "upperarm_l": Vector3(0, 80, -10), "upperarm_r": Vector3(0, -80, 10),
		"thigh_l": Vector3(12, 0, 0), "thigh_r": Vector3(6, 0, 0), "calf_l": Vector3(55, 0, 0), "calf_r": Vector3(62, 0, 0)})
	var v_bb_lie := {"pelvis": across, "hips": Vector3(-0.2, -0.83, 0.95), "upperarm_l": Vector3(0, 30, -60), "upperarm_r": Vector3(0, -30, 60),
		"lowerarm_l": Vector3(0, -20, 0), "lowerarm_r": Vector3(0, 20, 0), "thigh_l": Vector3(-4, 0, 6), "thigh_r": Vector3(-8, 0, -4),
		"calf_l": Vector3(8, 0, 0), "calf_r": Vector3(14, 0, 0), "neck_01": Vector3(0, -25, 0)}
	m["V_Backbreaker"] = {"len": 2.3, "keys": [
		[0.0, v_stand], [0.3, v_grab], [0.75, v_carry],
		[1.05, with(v_knee, {"ease": "in"})],
		[1.14, with(v_knee, {"hips": Vector3(-0.15, -0.27, 0.43)})],
		[1.4, v_knee],
		[1.75, v_bb_lie], [2.3, v_bb_lie]]}
	m["V_BB_Down"] = {"len": 0.5, "loop": true, "keys": [[0.0, v_bb_lie], [0.5, v_bb_lie]]}
	_cache = m
	return m
