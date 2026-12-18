class_name Moves
## Our own sword moves, as keyframed poses for PoseAnim. Character space: the body faces +Z,
## +X is its left. Rotations in degrees: +X bends the spine forward and swings a leg back; +Z
## lifts the left arm; +Y turns the front toward the body's left.
##
## Every cut is aimed: at its hit time the blade passes through the defender's contact point for
## its zone (ZONE_PT, mapped into the attacker's space at CONTACT), and each zone has a block
## whose blade passes through the same point, so the two blades cross where tests can measure.
##
## Move fields besides PoseAnim's: "home" (the stance it starts and ends in), "hit" (when a cut
## lands or a throw lets go), "from" / "to" ([move, time] it starts or ends on instead of the
## stance), "down" (a fall that stays down), "main" ("l" for the bow hand).

## Root-to-root distance at a cut's hit.
const CONTACT := {"sword": 1.5, "spear": 2.3}
## Where blades meet, in the defender's own space, for each zone it is cut at.
const ZONE_PT := {
	"L": Vector3(0.32, 1.45, 0.42), "R": Vector3(-0.32, 1.40, 0.42),
	"H": Vector3(0.0, 1.85, 0.35), "M": Vector3(-0.05, 1.2, 0.55),
}
## The cuts: the zone of the defender they land on, and their reach. late: frames after the hit
## key that the blade comes down onto a high block (measured with tools/contact_probe.gd).
const CUTS := {
	"C_Kesa": {"zone": "L", "reach": "sword"}, "C_Kiriage": {"zone": "R", "reach": "sword"},
	"C_Shomen": {"zone": "H", "reach": "sword", "late": 1}, "C_Tsuki": {"zone": "M", "reach": "sword"},
	"C_Heavy": {"zone": "H", "reach": "sword", "late": 1}, "C_Draw": {"zone": "R", "reach": "sword"},
	"Sp_Thrust": {"zone": "M", "reach": "spear"}, "Sp_Sweep": {"zone": "L", "reach": "spear"},
	"H_Crush": {"zone": "H", "reach": "sword", "late": 1},
}
## The block (an upper-body loop) and the parry that meet each zone.
const BLOCKS := {"L": "Blk_L", "R": "Blk_R", "H": "Blk_H", "M": "Blk_M"}
const PARRIES := {"L": "Par_L", "R": "Par_R", "H": "Par_H", "M": "Par_M"}
## Two fighters in a blade lock stand this far apart, blades crossed halfway.
const LOCK_DIST := 0.95
## Paired finishers: the victim's move and how far ahead it stands, facing back.
const FINISHERS := {
	"Fin_Thrust": {"victim": "V_Fin_Thrust", "dist": 0.95, "hit": 0.42},
	"Fin_Kesa": {"victim": "V_Fin_Kesa", "dist": 1.2, "hit": 0.5},
}
## The front and back foot of each style's stance.
const FEET := {"": ["foot_r", "foot_l"], "Sp": ["foot_l", "foot_r"], "Bow": ["foot_l", "foot_r"]}
const STYLES := ["", "Sp", "Bow"]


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


## Where a zone's contact point is in the attacker's own space at the hit.
static func zone_at(zone: String, reach: String) -> Vector3:
	var z: Vector3 = ZONE_PT[zone]
	return Vector3(-z.x, z.y, CONTACT[reach] - z.z)


## Weapon channels: the grip point, the blade direction, a hint for the edge (made square to the
## blade when solved) and where the second hand holds the handle.
static func _wp(w: Vector3, wd: Vector3, we: Vector3, two := Weapons.TWO_KATANA) -> Dictionary:
	return {"w": w, "wd": wd.normalized(), "we": we, "two": two}


## A hit: the grip is at w and the blade points through the contact point P, which must sit on
## the working part of the blade (0.55..0.7 m along a sword, on the head of a spear).
static func _aim(P: Vector3, w: Vector3, we: Vector3, reach := "sword") -> Dictionary:
	var along := P.distance_to(w)
	var ok: Vector2 = Vector2(0.55, 0.7) if reach == "sword" else Vector2(1.66, 1.8)
	if along < ok.x or along > ok.y:
		push_error("Moves: contact %.2f m along the blade (want %.2f..%.2f)" % [along, ok.x, ok.y])
	return _wp(w, P - w, we, Weapons.TWO_KATANA if reach == "sword" else Weapons.TWO_YARI)


## The blade turned about its grip by deg around axis (character space), the grip moved by dw.
static func _turn(p: Dictionary, axis: Vector3, deg: float, dw := Vector3.ZERO) -> Dictionary:
	var b := Basis(axis.normalized(), deg_to_rad(deg))
	return with(p, {"w": (p.w as Vector3) + dw, "wd": b * (p.wd as Vector3), "we": b * (p.we as Vector3)})


## The weapon channels of a pose.
static func _wof(p: Dictionary) -> Dictionary:
	var d := {}
	for k in ["w", "wd", "we", "two"]:
		if p.has(k):
			d[k] = p[k]
	return d


# ------------------------------------------------------------------ stances

## Chudan: right foot forward, the left heel off the floor, the left hand a fist ahead of the
## navel and the point at the opponent's throat.
static func sword_stance() -> Dictionary:
	var gl := Vector3(0.03, 1.06, 0.25)
	var wd := Vector3(0, 0.574, 0.819)
	return with(_wp(gl - wd * Weapons.TWO_KATANA, wd, Vector3(0, -0.82, 0.57)), {
		"hips": Vector3(0, -0.07, 0.0), "pelvis": Vector3(0, 12, 0),
		"spine_01": Vector3(3, -4, 0), "spine_02": Vector3(3, -4, 0), "spine_03": Vector3(0, -3, 0),
		"neck_01": Vector3(-2, -1, 0),
		"foot_r": Vector3(0, 4, 0), "foot_l": Vector3(14, 22, 0), "ball_l": Vector3(-14, 0, 0),
		"fist_l": 1.0, "fist_r": 1.0,
		"ik": {"foot_r": Vector3(-0.12, 0.0865, 0.2), "foot_l": Vector3(0.13, 0.105, -0.24)},
		"pole": {"hand_l": Vector3(0.5, -1, -0.3), "hand_r": Vector3(-0.5, -1, -0.3)}})


## The spear low and level at the opponent's chest, the right hand back at the hip, the body
## turned so the left side leads.
static func spear_stance() -> Dictionary:
	var w := Vector3(-0.1, 1.0, -0.2)
	var wd := (Vector3(0.0, 1.3, 2.3) - w).normalized()
	return with(_wp(w, wd, Vector3(0.3, -1, 0), Weapons.TWO_YARI), {
		"hips": Vector3(0, -0.06, 0.0), "pelvis": Vector3(0, -30, 0),
		"spine_01": Vector3(3, -4, 0), "spine_02": Vector3(4, -4, 0), "spine_03": Vector3(2, 0, 0),
		"neck_01": Vector3(0, 18, 0), "Head": Vector3(0, 14, 0),
		"foot_l": Vector3(0, -6, 0), "foot_r": Vector3(0, -50, 0),
		"fist_l": 1.0, "fist_r": 1.0,
		"ik": {"foot_l": Vector3(0.08, 0.0865, 0.26), "foot_r": Vector3(-0.2, 0.0865, -0.22)},
		"pole": {"hand_l": Vector3(0.3, -1, -0.2), "hand_r": Vector3(-0.6, -1, 0.3)}})


## The bow held low in the left hand, the right hand loose by the hip.
static func bow_stance() -> Dictionary:
	return with(_wp(Vector3(0.24, 1.0, 0.24), Vector3(0.15, 0.95, 0.27), Vector3(0, 0, 1), 0.0), {
		"hips": Vector3(0, -0.04, 0.0), "pelvis": Vector3(0, -15, 0),
		"spine_02": Vector3(2, 4, 0), "neck_01": Vector3(0, 8, 0), "Head": Vector3(0, 6, 0),
		"foot_l": Vector3(0, -4, 0), "foot_r": Vector3(0, -30, 0),
		"hand_r": Vector3(0, 0, 80), "fist_l": 1.0, "fist_r": 0.35,
		"ik": {"foot_l": Vector3(0.1, 0.0865, 0.16), "foot_r": Vector3(-0.15, 0.0865, -0.18),
			"hand_r": Vector3(-0.24, 1.0, 0.06)},
		"pole": {"hand_l": Vector3(0.6, -1, -0.4)}})


static func stance(style: String) -> Dictionary:
	match style:
		"Sp":
			return spear_stance()
		"Bow":
			return bow_stance()
	return sword_stance()


# ------------------------------------------------------------------ building blocks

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
	return {"len": T, "loop": true, "keys": keys, "dir": dir, "swing": win}


## An action whose feet step over the ground while the root moves by step. Each row is
## [t, pose, root, front, back]: the pose's changes from the stance S, and how far (0..1 of step)
## the root and each foot have gone. A foot part way through its step is lifted.
static func _act(S: Dictionary, style: String, step: Vector3, rows: Array, extra := {}) -> Dictionary:
	var F: String = FEET[style][0]
	var B: String = FEET[style][1]
	var keys := []
	for r in rows:
		var over: Dictionary = r[1]
		var p := with(S, over)
		var mv: Vector3 = step * float(r[2])
		var base: Dictionary = over.get("ik", {})
		var fr := [float(r[3]), float(r[4])]
		var i := 0
		for f in [F, B]:
			var a: float = fr[i]
			i += 1
			var at: Vector3 = base.get(f, S.ik[f])
			p.ik[f] = at + step * a - mv + Vector3(0, sin(PI * clampf(a, 0.0, 1.0)) * 0.06, 0)
		p["move"] = mv
		keys.append([r[0], p])
	var m := {"len": rows[rows.size() - 1][0], "keys": keys, "home": style + "Fight_Idle"}
	if style == "Bow":
		m["main"] = "l"
	for k in extra:
		m[k] = extra[k]
	return m


## A sword cut: from the stance through a wind-up to the hit, a follow-through and back.
static func _cut(S: Dictionary, step: float, wind: Dictionary, hit: Dictionary, follow: Dictionary, t: Array) -> Dictionary:
	return _act(S, "", Vector3(0, 0, step), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[t[0], wind, 0.25, 0.35, 0.0],
		[t[1], with(hit, {"ease": "in"}), 1.0, 1.0, 0.0],
		[t[2], follow, 1.0, 1.0, 0.55],
		[t[3], {"ease": "smooth"}, 1.0, 1.0, 1.0]], {"hit": t[1]})


## The pose at a cut's hit, ready to start another move from.
static func _hit_pose(cut: Dictionary) -> Dictionary:
	var H := PoseAnim.pose_at(cut, cut.hit)
	for k in ["move", "ease", "_main"]:
		H.erase(k)
	return H


## In a move that starts from another move's pose, the feet start where that pose left them and
## come back under the stance by the end.
static func _ease_feet(m: Dictionary, S: Dictionary) -> void:
	var first: Dictionary = m.keys[0][1]
	var n: int = m.keys.size()
	for i in range(1, n):
		var u := float(i) / float(n - 1)
		var p: Dictionary = m.keys[i][1]
		for f in ["foot_l", "foot_r"]:
			var from: Vector3 = first.ik[f]
			var lift := Vector3(0, sin(PI * u) * 0.04, 0) if i < n - 1 else Vector3.ZERO
			p.ik[f] = from.lerp(S.ik[f], smoothstep(0.0, 1.0, u)) + lift


## A blocked cut springs back off the other blade and returns to the stance.
static func _bounce(cut: Dictionary, name: String, S: Dictionary) -> Dictionary:
	var H := _hit_pose(cut)
	var side := (H.wd as Vector3).cross(Vector3.UP)
	var axis := side.normalized() if side.length() > 0.2 else Vector3(1, 0, 0)
	var rec := _turn(_wof(H), axis, 14.0, -(H.wd as Vector3) * 0.07 + Vector3(0, 0.05, 0))
	var style: String = cut.home.trim_suffix("Fight_Idle")
	var m := _act(S, style, Vector3(0, 0, -0.1), [
		[0.0, H, 0.0, 0.0, 0.0],
		[0.1, with(H, with(rec, {"ease": "out", "spine_02": Vector3(-3, 0, 0)})), 0.5, 0.0, 0.0],
		[0.45, {"ease": "smooth", "grab": 1.0}, 1.0, 0.0, 0.0]], {"from": [name, cut.hit]})
	_ease_feet(m, S)
	return m


## A parried cut: the blade is beaten up and out to one side, the body hangs open (the
## defender's chance), then gathers itself back into the stance.
static func _parried(cut: Dictionary, name: String, S: Dictionary, wide: Vector3) -> Dictionary:
	var H := _hit_pose(cut)
	var style: String = cut.home.trim_suffix("Fight_Idle")
	var thrown: Dictionary
	if style == "Sp":
		thrown = _wp(Vector3(-0.1, 1.12, -0.14), Vector3(0.4 * wide.x, 0.5, 0.75), Vector3(0.3, -1, 0), 0.4)
	else:
		thrown = _wp(Vector3(0.06 if wide.x > 0.0 else -0.18, 1.4, 0.18), Vector3(0.5 * wide.x, 0.8, -0.1),
			Vector3(0, -0.5, 1))
	var open := {"pelvis": S.pelvis, "spine_01": Vector3(-4, 4 * wide.x, 0), "spine_02": Vector3(-6, 6 * wide.x, 3 * wide.x),
		"spine_03": Vector3(-2, 0, 0), "neck_01": Vector3(-10, 0, 0), "Head": Vector3(-4, 0, 0),
		"hips": (S.hips as Vector3) + Vector3(0, 0.0, -0.04)}
	var sagged := _turn(thrown, Vector3(1, 0, 0), 8.0, Vector3(0, -0.04, 0.02))
	var m := _act(S, style, Vector3(0, 0, -0.3), [
		[0.0, H, 0.0, 0.0, 0.0],
		[0.14, with(thrown, with(open, {"ease": "out"})), 0.45, 0.0, 0.0],
		[0.5, with(sagged, open), 0.85, 0.0, 0.5],
		[0.85, with(_turn(sagged, Vector3(1, 0, 0), 20.0, Vector3(0, -0.12, 0.04)), {"spine_02": Vector3(2, 2 * wide.x, 0)}), 1.0, 0.0, 1.0],
		[1.15, {"ease": "smooth", "grab": 1.0}, 1.0, 0.0, 1.0]], {"from": [name, cut.hit]})
	_ease_feet(m, S)
	return m


static var _cache := {}


static func all() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var m := {}
	for style in STYLES:
		_footwork(m, style)
	var S := sword_stance()
	_sword_cuts(m, S)
	_spear_cuts(m, spear_stance())
	_blocks(m, S)
	for style in ["", "Sp"]:
		_reactions(m, style)
	for style in STYLES:
		_dodges(m, style)
	var lie := _deaths(m)
	_finishers(m, S, lie)
	_lock(m, S)
	_knife(m, S)
	_bow(m, bow_stance())
	for n in CUTS:
		var c: Dictionary = m[n]
		var home: Dictionary = stance(c.home.trim_suffix("Fight_Idle"))
		var wide: Vector3 = {"L": Vector3(-1, 0, 0), "R": Vector3(1, 0, 0), "H": Vector3(1, 0, 0), "M": Vector3(1, 0, 0)}[CUTS[n].zone]
		m[n + "_Bounce"] = _bounce(c, n, home)
		m[n + "_Parried"] = _parried(c, n, home, wide)
	_cache = m
	return m


static func _footwork(m: Dictionary, P: String) -> void:
	var S := stance(P)
	var F: String = FEET[P][0]
	var B: String = FEET[P][1]
	var s2 := with(S, {"hips": (S.hips as Vector3) + Vector3(0, -0.012, 0), "w": (S.w as Vector3) + Vector3(0, -0.01, -0.004)})
	m[P + "Fight_Idle"] = {"len": 1.6, "loop": true, "keys": [[0.0, S], [0.8, s2], [1.6, S]]}
	# the foot nearest the way you go steps first, the other follows
	m[P + "Fight_Fwd"] = _shuffle(S, Vector3(0, 0, 1), F)
	m[P + "Fight_Back"] = _shuffle(S, Vector3(0, 0, -1), B)
	m[P + "Fight_Left"] = _shuffle(S, Vector3(1, 0, 0), "foot_l")
	m[P + "Fight_Right"] = _shuffle(S, Vector3(-1, 0, 0), "foot_r")
	if P == "Bow":
		for k in ["Idle", "Fwd", "Back", "Left", "Right"]:
			m["BowFight_" + k]["main"] = "l"


# ------------------------------------------------------------------ the sword

static func _sword_cuts(m: Dictionary, S: Dictionary) -> void:
	var P: Vector3
	# Kesa: down on a diagonal from above the right shoulder, into the left side of the neck
	P = zone_at("L", "sword")
	var kesa_hit := with(_aim(P, Vector3(-0.02, 1.27, 0.5), Vector3(0.7, -0.7, 0.2)), {
		"pelvis": Vector3(0, 18, 0), "spine_01": Vector3(7, 4, 0), "spine_02": Vector3(7, 4, -4),
		"spine_03": Vector3(2, 0, -2), "hips": Vector3(0, -0.11, 0.07)})
	var kesa_wind := with(_wp(Vector3(-0.2, 1.6, 0.16), Vector3(-0.35, 0.75, -0.55), Vector3(-0.6, 0.4, 0.3)), {
		"pelvis": Vector3(0, 22, 0), "spine_02": Vector3(-2, 8, 4), "hips": Vector3(0, -0.07, 0.0)})
	var kesa_follow := with(_wp(Vector3(0.06, 1.04, 0.32), Vector3(0.65, -0.55, 0.5), Vector3(0.6, -0.6, -0.3)), {
		"pelvis": Vector3(0, 24, 0), "spine_01": Vector3(10, 6, 0), "spine_02": Vector3(8, 6, -4),
		"hips": Vector3(0, -0.12, 0.07)})
	m["C_Kesa"] = _cut(S, 0.3, kesa_wind, kesa_hit, kesa_follow, [0.15, 0.27, 0.4, 0.62])

	# Kiriage: rising on a diagonal from low on the left, into the right side of the chest
	P = zone_at("R", "sword")
	var kir_hit := with(_aim(P, Vector3(0.0, 1.24, 0.52), Vector3(-0.5, 0.85, 0.1)), {
		"pelvis": Vector3(0, 24, 0), "spine_01": Vector3(10, 8, 0), "spine_02": Vector3(10, 6, 4),
		"hips": Vector3(0, -0.12, 0.1)})
	var kir_wind := with(_wp(Vector3(0.14, 1.0, 0.22), Vector3(0.45, -0.55, -0.35), Vector3(-0.3, -0.4, 0.6)), {
		"pelvis": Vector3(0, 32, 0), "spine_01": Vector3(10, 6, 0), "spine_02": Vector3(8, 6, -4),
		"hips": Vector3(0, -0.12, 0.02)})
	var kir_follow := with(_wp(Vector3(-0.1, 1.46, 0.3), Vector3(-0.5, 0.75, 0.35), Vector3(-0.3, 0.9, -0.1)), {
		"pelvis": Vector3(0, 24, 0), "spine_02": Vector3(0, 8, 4), "hips": Vector3(0, -0.08, 0.03)})
	m["C_Kiriage"] = _cut(S, 0.3, kir_wind, kir_hit, kir_follow, [0.14, 0.27, 0.4, 0.62])

	# Shomen: straight down from overhead onto the head
	P = zone_at("H", "sword")
	var men_hit := with(_aim(P, Vector3(0.0, 1.5, 0.56), Vector3(0, -1, 0.1)), {
		"pelvis": Vector3(0, 14, 0), "spine_01": Vector3(12, 0, 0), "spine_02": Vector3(10, 0, 0),
		"hips": Vector3(0, -0.11, 0.09)})
	var men_wind := with(_wp(Vector3(0.0, 1.74, 0.18), Vector3(0.0, 0.8, -0.6), Vector3(0, 0.6, 0.8)), {
		"spine_01": Vector3(-2, -3, 0), "spine_02": Vector3(-4, -3, 0), "hips": Vector3(0, -0.06, -0.02)})
	var men_follow := with(_wp(Vector3(0.0, 1.16, 0.46), Vector3(0.0, -0.15, 1.0), Vector3(0, -1, -0.15)), {
		"spine_01": Vector3(10, -3, 0), "spine_02": Vector3(8, -3, 0), "hips": Vector3(0, -0.12, 0.05)})
	m["C_Shomen"] = _cut(S, 0.32, men_wind, men_hit, men_follow, [0.15, 0.28, 0.4, 0.62])

	# Tsuki: a straight thrust at the middle
	P = zone_at("M", "sword")
	var tsuki_hit := with(_aim(P, Vector3(0.02, 1.16, 0.33), Vector3(0, -1, 0)), {
		"pelvis": Vector3(0, 8, 0), "spine_01": Vector3(8, -4, 0), "spine_02": Vector3(6, -4, 0),
		"hips": Vector3(0, -0.11, 0.06)})
	var tsuki_wind := with(_wp(Vector3(0.0, 1.12, 0.18), Vector3(0.0, 0.12, 1.0), Vector3(0, -1, 0.1)), {
		"pelvis": Vector3(0, 16, 0), "spine_01": Vector3(2, -4, 0), "hips": Vector3(0, -0.08, -0.02)})
	m["C_Tsuki"] = _cut(S, 0.36, tsuki_wind, tsuki_hit, with(tsuki_hit, {"w": Vector3(0.02, 1.15, 0.31)}),
		[0.11, 0.24, 0.36, 0.58])

	# the heavy cut: the sword goes right up and back over the head, holds, then comes down
	var heavy_hit := with(men_hit, with(_aim(zone_at("H", "sword"), Vector3(0.0, 1.5, 0.57), Vector3(0, -1, 0.1)), {
		"spine_01": Vector3(14, 0, 0), "spine_02": Vector3(11, 0, 0), "hips": Vector3(0, -0.13, 0.1)}))
	var jodan := with(_wp(Vector3(0.0, 1.88, -0.02), Vector3(0.0, 0.45, -0.9), Vector3(0, 0.9, 0.45)), {
		"spine_01": Vector3(-4, -2, 0), "spine_02": Vector3(-6, -2, 0), "neck_01": Vector3(4, 0, 0),
		"hips": Vector3(0, -0.05, -0.04)})
	var heavy_follow := with(_wp(Vector3(0.0, 1.0, 0.44), Vector3(0.0, -0.45, 0.9), Vector3(0, -0.9, -0.45)), {
		"spine_01": Vector3(14, -3, 0), "spine_02": Vector3(10, -3, 0), "hips": Vector3(0, -0.15, 0.06)})
	m["C_Heavy"] = _act(S, "", Vector3(0, 0, 0.45), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[0.3, jodan, 0.0, 0.0, 0.0],
		[0.48, with(jodan, {"w": Vector3(0.0, 1.9, -0.04), "hips": Vector3(0, -0.06, -0.05)}), 0.1, 0.15, 0.0],
		[0.62, with(heavy_hit, {"ease": "in"}), 1.0, 1.0, 0.0],
		[0.8, heavy_follow, 1.0, 1.0, 0.5],
		[1.1, {"ease": "smooth"}, 1.0, 1.0, 1.0]], {"hit": 0.62})

	# the armoured samurai's crushing blow: raised high and held still (the warning), then down
	var crush_hit := with(heavy_hit, {"hips": Vector3(0, -0.14, 0.1)})
	var high := with(jodan, {"w": Vector3(-0.04, 1.92, -0.06), "wd": Vector3(-0.1, 0.6, -0.8).normalized(),
		"spine_02": Vector3(-8, 2, 0)})
	m["H_Crush"] = _act(S, "", Vector3(0, 0, 0.5), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[0.4, high, 0.0, 0.0, 0.0],
		[0.82, with(high, {"w": Vector3(-0.04, 1.94, -0.08)}), 0.05, 0.1, 0.0],
		[0.98, with(crush_hit, {"ease": "in"}), 1.0, 1.0, 0.0],
		[1.2, heavy_follow, 1.0, 1.0, 0.5],
		[1.55, {"ease": "smooth"}, 1.0, 1.0, 1.0]], {"hit": 0.98})

	# the draw cut: the right hand on the hilt at the left hip, the blade out flat across to the
	# right while the left hand holds the scabbard back, then both hands to the stance
	P = zone_at("R", "sword")
	var out := Weapons.SAYA_OUT.normalized()
	var up := (Vector3.UP - out * out.dot(Vector3.UP)).normalized()
	var on_hilt := with(_wp(Weapons.SAYA_MOUTH + out * 0.032, -out, Vector3(1, -1, 0.3)), {
		"grab": 0.0, "hips": Vector3(0, -0.05, 0.03), "pelvis": Vector3(0, 14, 0), "spine_01": Vector3(8, 6, 0),
		"spine_02": Vector3(6, 8, 0),
		"ik": {"hand_l": Weapons.SAYA_MOUTH + Vector3(0.03, -0.03, -0.04)},
		"hand_l": Vector3(0, 0, -80)})
	var half_out := with(on_hilt, with(_wp(Vector3(0.04, 1.22, 0.36), Vector3(0.6, -0.25, -0.75), Vector3(0, 1, 0)), {
		"pelvis": Vector3(0, 4, 0), "spine_02": Vector3(2, 4, 0), "ik": {"hand_l": Vector3(0.2, 0.98, 0.02)}}))
	var draw_hit := with(on_hilt, with(_aim(P, Vector3(0.02, 1.3, 0.5), Vector3(-1, 0.1, 0.1)), {
		"pelvis": Vector3(0, 20, 0), "spine_01": Vector3(8, 6, 0), "spine_02": Vector3(6, 4, 0),
		"hips": Vector3(0, -0.11, 0.08), "ik": {"hand_l": Vector3(0.22, 0.98, -0.06)}}))
	var draw_follow := with(draw_hit, with(_wp(Vector3(-0.28, 1.34, 0.3), Vector3(-0.85, 0.1, 0.4), Vector3(-0.4, 0.1, -0.85)), {
		"pelvis": Vector3(0, -8, 0), "spine_02": Vector3(4, -12, 0)}))
	m["C_Draw"] = _act(S, "", Vector3(0, 0, 0.3), [
		[0.0, on_hilt, 0.0, 0.0, 0.0],
		[0.1, half_out, 0.4, 0.5, 0.0],
		[0.22, with(draw_hit, {"ease": "linear"}), 1.0, 1.0, 0.0],
		[0.36, draw_follow, 1.0, 1.0, 0.5],
		[0.7, {"grab": 1.0, "ease": "smooth"}, 1.0, 1.0, 1.0]], {"hit": 0.22, "start_free": true})


static func _spear_cuts(m: Dictionary, S: Dictionary) -> void:
	var P := zone_at("M", "spear")
	var thrust_hit := with(_aim(P, Vector3(0.06, 1.18, 0.0), Vector3(1, 0, 0), "spear"), {
		"two": 0.42, "pelvis": Vector3(0, -40, 0), "spine_01": Vector3(8, -6, 0), "spine_02": Vector3(6, -6, 0),
		"hips": Vector3(0, -0.1, 0.06)})
	var chamber := with(_wp(Vector3(-0.12, 1.04, -0.3), (S.wd as Vector3), Vector3(1, 0, 0), Weapons.TWO_YARI), {
		"pelvis": Vector3(0, -26, 0), "hips": Vector3(0, -0.07, -0.03)})
	m["Sp_Thrust"] = _act(S, "Sp", Vector3(0, 0, 0.35), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[0.16, chamber, 0.1, 0.2, 0.0],
		[0.34, with(thrust_hit, {"ease": "in"}), 1.0, 1.0, 0.0],
		[0.48, with(thrust_hit, {"two": 0.45}), 1.0, 1.0, 0.5],
		[0.75, {"ease": "smooth"}, 1.0, 1.0, 1.0]], {"hit": 0.34})
	# a diagonal swing of the head down from high on the right
	P = zone_at("L", "spear")
	var sweep_hit := with(_aim(P, Vector3(0.08, 1.24, 0.18), Vector3(-0.8, -0.5, 0), "spear"), {
		"two": 0.42, "pelvis": Vector3(0, -20, 0), "spine_01": Vector3(6, -8, 0), "spine_02": Vector3(6, -8, -4),
		"hips": Vector3(0, -0.1, 0.05)})
	var raised := with(_wp(Vector3(0.12, 1.2, -0.12), Vector3(-0.45, 0.7, 0.55), Vector3(-0.6, 0.2, -0.3), 0.5), {
		"pelvis": Vector3(0, -12, 0), "spine_02": Vector3(-2, 6, 4), "hips": Vector3(0, -0.06, -0.02)})
	var low := with(_wp(Vector3(-0.06, 1.1, 0.08), Vector3(0.35, -0.25, 0.9), Vector3(0.3, -1, 0), 0.4), {
		"pelvis": Vector3(0, -38, 0), "spine_01": Vector3(10, -6, 0), "hips": Vector3(0, -0.12, 0.05)})
	m["Sp_Sweep"] = _act(S, "Sp", Vector3(0, 0, 0.3), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[0.22, raised, 0.1, 0.2, 0.0],
		[0.4, with(sweep_hit, {"ease": "in"}), 1.0, 1.0, 0.0],
		[0.55, low, 1.0, 1.0, 0.5],
		[0.85, {"ease": "smooth"}, 1.0, 1.0, 1.0]], {"hit": 0.4})


## Blocks hold the blade across the zone's contact point; the parries snap there and beat out.
static func _blocks(m: Dictionary, S: Dictionary) -> void:
	var blk := {
		"L": [Vector3(0.15, 1.19, 0.36), Vector3(0.6, 0.0, 0.8), {"spine_02": Vector3(3, 6, 0), "spine_03": Vector3(0, 4, 0)}],
		"R": [Vector3(-0.17, 1.12, 0.36), Vector3(-0.6, 0.0, 0.8), {"spine_02": Vector3(3, -10, 0), "spine_03": Vector3(0, -6, 0)}],
		"H": [Vector3(0.19, 1.69, 0.31), Vector3(0.0, 0.8, 0.6), {"spine_02": Vector3(-2, 8, 0), "neck_01": Vector3(6, 0, 0)}],
		"M": [Vector3(0.04, 1.04, 0.4), Vector3(0.2, -0.6, 0.8), {"spine_02": Vector3(4, -4, 0)}],
	}
	for z in blk:
		var spec: Array = blk[z]
		var pt: Vector3 = ZONE_PT[z]
		var B := with(S, with(_wp(spec[0], pt - (spec[0] as Vector3), spec[1]), spec[2]))
		var B2 := with(B, {"w": (B.w as Vector3) + Vector3(0, -0.006, 0)})
		m["Blk_" + z] = {"len": 1.2, "loop": true, "keys": [[0.0, B], [0.6, B2], [1.2, B]], "home": "Fight_Idle"}
		var out: Vector3 = {"L": Vector3(1, 0.2, 0), "R": Vector3(-1, 0.2, 0), "H": Vector3(0, 1, 0), "M": Vector3(-1, 0, 0)}[z]
		var axis := (B.wd as Vector3).cross(out).normalized()
		var beat := _turn(B, axis, 28.0, out * (0.04 if z == "H" else 0.12))
		m["Par_" + z] = {"len": 0.4, "home": "Fight_Idle", "keys": [
			[0.0, S], [0.08, with(B, {"ease": "out"})], [0.18, with(beat, {"ease": "out"})], [0.4, S]]}
	# the spear shaft held across the body, rising to the left
	var Sp := spear_stance()
	var sb := with(Sp, with(_wp(Vector3(-0.14, 1.04, 0.14), Vector3(0.55, 0.75, 0.35), Vector3(0, 0, 1), 0.55), {
		"pelvis": Vector3(0, -18, 0), "spine_02": Vector3(2, 4, 0)}))
	m["SpBlk_M"] = {"len": 1.2, "loop": true, "home": "SpFight_Idle",
		"keys": [[0.0, sb], [0.6, with(sb, {"w": (sb.w as Vector3) + Vector3(0, -0.006, 0)})], [1.2, sb]]}


# ------------------------------------------------------------------ taking blows

static func _reactions(m: Dictionary, P: String) -> void:
	var S := stance(P)
	# a spear pivots about the back hand: the same turn swings its front hand much further
	var k := 0.4 if P == "Sp" else 1.0
	for side_name in ["L", "R"]:
		var sx := 1.0 if side_name == "L" else -1.0
		# cut on the left: knocked to the right and back, the left shoulder driven back
		var tw := sx * k
		var jolt := with(_turn(_wof(S), Vector3(0, 0, 1), -22.0 * tw, Vector3(-0.03 * sx, -0.1, -0.12 if P == "" else -0.2)), {
			"hips": (S.hips as Vector3) + Vector3(-0.04 * sx, -0.02, -0.04),
			"spine_01": Vector3(-4, 8 * tw, -4 * sx), "spine_02": Vector3(-8, 12 * tw, -8 * sx),
			"spine_03": Vector3(-4, 6 * tw, -4 * sx), "neck_01": Vector3(-10, 14 * sx, -12 * sx),
			"Head": Vector3(-4, 6 * sx, -6 * sx), "ease": "out"})
		var sag := with(_turn(_wof(S), Vector3(0, 0, 1), -10.0 * sx * k, Vector3(-0.02 * sx, -0.06, -0.06)), {
			"hips": (S.hips as Vector3) + Vector3(-0.02 * sx, -0.03, -0.02),
			"spine_02": Vector3(4, 6 * sx, -4 * sx), "neck_01": Vector3(6, 6 * sx, -4 * sx)})
		m[P + "R_Cut_" + side_name] = _act(S, P, Vector3(-0.1 * sx, 0, -0.26), [
			[0.0, {}, 0.0, 0.0, 0.0],
			[0.09, jolt, 0.35, 0.0, 0.0],
			[0.3, sag, 0.85, 0.3, 1.0],
			[0.62, {"ease": "smooth"}, 1.0, 1.0, 1.0]])
	var fold := with(_turn(_wof(S), Vector3(1, 0, 0), 30.0 * k, Vector3(0, -0.16 if P == "" else -0.1, -0.1 if P == "" else -0.16)), {
		"hips": (S.hips as Vector3) + Vector3(0, -0.06, -0.1),
		"spine_01": Vector3(20, 0, 0), "spine_02": Vector3(18, 0, 0), "spine_03": Vector3(8, 0, 0),
		"neck_01": Vector3(-14, 0, 0), "Head": Vector3(-6, 0, 0), "ease": "out"})
	m[P + "R_Cut_M"] = _act(S, P, Vector3(0, 0, -0.32), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[0.1, fold, 0.35, 0.0, 0.0],
		[0.34, with(fold, {"spine_02": Vector3(8, 0, 0), "spine_01": Vector3(8, 0, 0)}), 0.85, 0.3, 1.0],
		[0.66, {"ease": "smooth"}, 1.0, 1.0, 1.0]])
	# guard broken: the blade beaten down and aside, the body staggers back and hangs open
	var beaten := with(_wp(Vector3(-0.12, 1.02, 0.14) if P == "" else Vector3(-0.1, 1.0, -0.1),
			Vector3(-0.45, -0.55, 0.7) if P == "" else Vector3(0.15, -0.2, 0.97),
			Vector3(-0.6, -0.2, -0.5) if P == "" else Vector3(0.3, -1, 0), 0.4 if P == "Sp" else (S.two as float)), {
		"hips": (S.hips as Vector3) + Vector3(0, -0.04, -0.04),
		"spine_01": Vector3(2, -4, 0), "spine_02": Vector3(0, -6, -4), "neck_01": Vector3(-8, 6, 0),
		"Head": Vector3(-6, 4, 0), "ease": "out"})
	var hang := with(beaten, {"spine_01": Vector3(12, -4, 0), "spine_02": Vector3(10, -4, 0),
		"neck_01": Vector3(10, 0, 0), "w": (beaten.w as Vector3) + Vector3(0.04, -0.04, 0.04),
		"hips": (S.hips as Vector3) + Vector3(0, -0.07, -0.05), "ease": "smooth"})
	m[P + "Broken"] = _act(S, P, Vector3(0, 0, -0.4), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[0.12, beaten, 0.4, 0.0, 0.0],
		[0.42, hang, 0.85, 0.2, 1.0],
		[0.72, hang, 1.0, 1.0, 1.0],
		[1.0, {"ease": "smooth"}, 1.0, 1.0, 1.0]])


## A short quick step, not a roll: 1.2 m in 0.45 s. The foot on the side you go pushes off and
## lands first, the other follows; planted feet stay put on the ground.
static func _dodges(m: Dictionary, P: String) -> void:
	var S := stance(P)
	var dirs := {"B": Vector3(0, 0, -1), "L": Vector3(1, 0, 0), "R": Vector3(-1, 0, 0)}
	for k in dirs:
		var d: Vector3 = dirs[k]
		var D := d * 1.2
		var T := 0.45
		var lead: String = {"B": FEET[P][1], "L": "foot_l", "R": "foot_r"}[k]
		var trail := "foot_r" if lead == "foot_l" else "foot_l"
		var win := {lead: Vector2(0.04, 0.55), trail: Vector2(0.3, 0.86)}
		var keys := []
		var n := 9
		for i in n + 1:
			var u := float(i) / n
			var root := 1.0 - pow(1.0 - u, 2.2)
			var ik := {}
			for f in win:
				var w: Vector2 = win[f]
				var a := clampf((u - w.x) / (w.y - w.x), 0.0, 1.0)
				ik[f] = (S.ik[f] as Vector3) + D * (smoothstep(0.0, 1.0, a) - root) + Vector3(0, sin(PI * a) * 0.07, 0)
			var bob := sin(PI * u)
			var p := with(S, {"ik": ik, "move": D * root, "ease": "linear",
				"hips": (S.hips as Vector3) + Vector3(0, -0.07 * bob, 0) - d * 0.04 * bob,
				"spine_01": Vector3(2.0 + 8.0 * d.z * bob, 0, 8.0 * d.x * bob), "spine_02": Vector3(3, 0, 4.0 * d.x * bob)})
			keys.append([u * T, p])
		m[P + "Dodge_" + k] = {"len": T, "keys": keys, "home": P + "Fight_Idle"}
		if P == "Bow":
			m[P + "Dodge_" + k]["main"] = "l"


## Falls that stay down. The arms go loose (no weapon channels: the weapon stays in the hand).
## Returns the poses the finisher victims end in.
static func _deaths(m: Dictionary) -> Dictionary:
	var up := {"hips": Vector3(0, -0.06, 0), "spine_01": Vector3(-6, 0, 0), "spine_02": Vector3(-8, 0, 0),
		"neck_01": Vector3(-14, 0, 0), "upperarm_l": Vector3(0, 10, -60), "upperarm_r": Vector3(0, -10, 60),
		"lowerarm_l": Vector3(0, -30, 0), "lowerarm_r": Vector3(0, 30, 0), "fist_r": 0.8,
		"ik": {"foot_l": Vector3(0.13, 0.0865, -0.1), "foot_r": Vector3(-0.12, 0.0865, 0.12)}}
	# backwards: the knees go, then down on the back, head to one side
	var sag := with(up, {"hips": Vector3(0, -0.36, -0.14), "spine_01": Vector3(-10, 0, 4), "spine_02": Vector3(-12, 0, 4),
		"neck_01": Vector3(-20, 10, 0), "upperarm_l": Vector3(0, 30, -40), "upperarm_r": Vector3(0, -30, 40),
		"ik": {"foot_l": Vector3(0.15, 0.0865, 0.0), "foot_r": Vector3(-0.14, 0.0865, 0.1)}})
	var back_lie := {"pelvis": Vector3(-90, 0, 0), "hips": Vector3(0, -0.8, -0.72), "spine_01": Vector3(4, 0, 0),
		"spine_02": Vector3(2, 0, 0), "neck_01": Vector3(0, 30, 0), "Head": Vector3(0, 20, 0),
		"upperarm_l": Vector3(0, 0, -20), "upperarm_r": Vector3(0, 0, 20), "lowerarm_l": Vector3(0, -30, 0),
		"lowerarm_r": Vector3(0, 30, 0), "fist_r": 0.6, "foot_l": Vector3(-70, 10, 0), "foot_r": Vector3(-70, -10, 0),
		"ik": {"foot_l": Vector3(0.22, 0.09, 0.12), "foot_r": Vector3(-0.2, 0.09, 0.2)},
		"pole": {"foot_l": Vector3(0.3, 1, 0), "foot_r": Vector3(-0.3, 1, 0)}}
	m["Die_Back"] = {"len": 1.5, "down": true, "keys": [
		[0.0, up], [0.35, sag], [0.8, with(back_lie, {"hips": Vector3(0, -0.66, -0.6), "pelvis": Vector3(-60, 0, 0), "ease": "in"})],
		[1.0, back_lie], [1.5, back_lie]]}
	# forwards: doubled over, to the knees, then face down
	var hunch := with(up, {"spine_01": Vector3(20, 0, 0), "spine_02": Vector3(16, 0, 0), "neck_01": Vector3(10, 0, 0)})
	var knees := {"hips": Vector3(0, -0.5, 0.06), "pelvis": Vector3(10, 0, 0), "spine_01": Vector3(20, 0, 0),
		"spine_02": Vector3(14, 0, 0), "neck_01": Vector3(10, 0, 0),
		"upperarm_l": Vector3(0, -20, -70), "upperarm_r": Vector3(0, 20, 70), "fist_r": 0.8,
		"ik": {"foot_l": Vector3(0.14, 0.09, -0.45), "foot_r": Vector3(-0.14, 0.09, -0.45)},
		"foot_l": Vector3(70, 0, 0), "foot_r": Vector3(70, 0, 0)}
	var face_lie := {"pelvis": Vector3(90, 0, 0), "hips": Vector3(0, -0.8, 0.5), "spine_01": Vector3(-2, 0, 0),
		"neck_01": Vector3(-10, 70, 0), "upperarm_l": Vector3(0, 0, -30), "upperarm_r": Vector3(0, 0, 30),
		"lowerarm_l": Vector3(0, 20, 0), "lowerarm_r": Vector3(0, -20, 0), "fist_r": 0.6,
		"ik": {"foot_l": Vector3(0.18, 0.08, -0.38), "foot_r": Vector3(-0.16, 0.08, -0.36)},
		"foot_l": Vector3(100, 0, 0), "foot_r": Vector3(100, 0, 0),
		"pole": {"foot_l": Vector3(0.2, -1, 0), "foot_r": Vector3(-0.2, -1, 0)}}
	m["Die_Fwd"] = {"len": 1.6, "down": true, "keys": [
		[0.0, up], [0.3, hunch], [0.7, with(knees, {"ease": "in"})], [0.85, knees],
		[1.2, with(face_lie, {"ease": "in"})], [1.6, face_lie]]}
	return {"up": up, "back": back_lie, "face": face_lie}


static func _finishers(m: Dictionary, S: Dictionary, lie: Dictionary) -> void:
	var up: Dictionary = lie.up
	# the thrust: in under the ribs, held, drawn out; a flick of the blade and back to guard
	var into := with(_wp(Vector3(0.0, 1.14, 0.3), Vector3(0.0, -0.06, 1.0), Vector3(0, -1, 0)), {
		"pelvis": Vector3(0, 6, 0), "spine_01": Vector3(8, -4, 0), "spine_02": Vector3(6, -4, 0),
		"hips": Vector3(0, -0.12, 0.06)})
	var pull := with(_wp(Vector3(-0.04, 1.12, 0.14), Vector3(0.0, 0.0, 1.0), Vector3(0, -1, 0)), {
		"hips": Vector3(0, -0.09, 0.0)})
	var flick := with(_wp(Vector3(-0.24, 1.02, 0.3), Vector3(-0.45, -0.55, 0.7), Vector3(-0.6, -0.4, -0.3)), {
		"spine_02": Vector3(4, -6, 0), "hips": Vector3(0, -0.1, 0.0), "grab": 0.0,
		"ik": {"hand_l": Weapons.SAYA_MOUTH + Vector3(0.03, -0.05, -0.05)}, "hand_l": Vector3(0, 0, -80)})
	m["Fin_Thrust"] = _act(S, "", Vector3(0, 0, -0.45), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[0.22, with(_wp(Vector3(-0.04, 1.1, 0.1), Vector3(0, 0.05, 1), Vector3(0, -1, 0)), {"hips": Vector3(0, -0.08, -0.02)}), 0.0, 0.0, 0.0],
		[0.42, with(into, {"ease": "in"}), 0.0, 0.0, 0.0],
		[0.95, with(into, {"hips": Vector3(0, -0.13, 0.08)}), 0.0, 0.0, 0.0],
		[1.2, pull, 0.2, 0.0, 0.3],
		[1.5, flick, 0.8, 0.6, 1.0],
		[2.0, {"ease": "smooth", "grab": 1.0}, 1.0, 1.0, 1.0]], {"hit": 0.42})
	var struck := with(up, {"hips": Vector3(0, -0.1, -0.04), "spine_01": Vector3(16, 0, 0), "spine_02": Vector3(18, 0, 0),
		"neck_01": Vector3(-10, 0, 0), "upperarm_l": Vector3(0, -30, -50), "upperarm_r": Vector3(0, 30, 50),
		"lowerarm_l": Vector3(0, -60, 0), "lowerarm_r": Vector3(0, 60, 0)})
	var kneel := with(struck, {"hips": Vector3(0, -0.5, 0.0), "pelvis": Vector3(6, 0, 0), "spine_01": Vector3(24, 0, 0),
		"upperarm_l": Vector3(0, -10, -70), "upperarm_r": Vector3(0, 10, 70),
		"ik": {"foot_l": Vector3(0.14, 0.09, -0.5), "foot_r": Vector3(-0.14, 0.09, -0.48)},
		"foot_l": Vector3(70, 0, 0), "foot_r": Vector3(70, 0, 0)})
	m["V_Fin_Thrust"] = {"len": 2.4, "down": true, "keys": [
		[0.0, up], [0.42, with(struck, {"ease": "out"})], [0.95, struck], [1.25, with(struck, {"hips": Vector3(0, -0.16, -0.02)})],
		[1.65, with(kneel, {"ease": "in"})], [1.85, kneel], [2.25, with(lie.face, {"ease": "in"})], [2.4, lie.face]]}
	# the diagonal: from high on the right through the shoulder, the body spun and dropped
	var kesa: Dictionary = m["C_Kesa"]
	var k_hit := _hit_pose(kesa)
	var k_wind := _hit_pose({"keys": kesa.keys, "hit": kesa.keys[1][0]})
	k_hit.erase("ik")
	k_wind.erase("ik")
	var through := with(_wp(Vector3(0.04, 1.02, 0.3), Vector3(0.75, -0.55, 0.35), Vector3(0.5, -0.6, -0.5)), {
		"pelvis": Vector3(0, 26, 0), "spine_01": Vector3(12, 6, 0), "spine_02": Vector3(10, 6, -4),
		"hips": Vector3(0, -0.15, 0.08)})
	m["Fin_Kesa"] = _act(S, "", Vector3(0, 0, 0.2), [
		[0.0, {}, 0.0, 0.0, 0.0],
		[0.3, with(k_wind, {"w": Vector3(-0.2, 1.64, 0.14)}), 0.2, 0.3, 0.0],
		[0.5, with(k_hit, {"ease": "in"}), 0.8, 1.0, 0.0],
		[0.68, with(through, {"ease": "out"}), 1.0, 1.0, 0.0],
		[1.2, with(through, {"hips": Vector3(0, -0.12, 0.03)}), 1.0, 1.0, 0.4],
		[1.6, flick, 1.0, 1.0, 1.0],
		[2.1, {"ease": "smooth", "grab": 1.0}, 1.0, 1.0, 1.0]], {"hit": 0.5})
	var spun := with(up, {"pelvis": Vector3(0, -30, 0), "spine_01": Vector3(-8, -14, 10), "spine_02": Vector3(-10, -16, 12),
		"neck_01": Vector3(-20, -20, 10), "upperarm_l": Vector3(0, 40, -10), "upperarm_r": Vector3(0, -20, 60),
		"hips": Vector3(-0.08, -0.12, -0.08)})
	m["V_Fin_Kesa"] = {"len": 2.0, "down": true, "keys": [
		[0.0, up], [0.5, up], [0.68, with(spun, {"ease": "out"})], [1.0, with(spun, {"hips": Vector3(-0.1, -0.38, -0.2)})],
		[1.45, with(lie.back, {"ease": "in"})], [2.0, lie.back]]}


## The blade lock: close in, blades crossed near the guards halfway between the two, leaning in.
static func _lock(m: Dictionary, S: Dictionary) -> void:
	var Q := Vector3(0.0, 1.36, LOCK_DIST * 0.5)
	var wd := Vector3(-0.45, 0.8, 0.35).normalized()
	var L := with(S, with(_wp(Q - wd * 0.22, wd, Vector3(0, 0, 1)), {
		"hips": Vector3(0, -0.12, 0.06), "pelvis": Vector3(0, 6, 0), "spine_01": Vector3(10, -2, 0),
		"spine_02": Vector3(8, -2, 0), "spine_03": Vector3(4, 0, 0), "neck_01": Vector3(-14, 0, 0),
		"Head": Vector3(-6, 0, 0), "pole": {"hand_l": Vector3(0.8, -1, 0), "hand_r": Vector3(-0.8, -1, 0)}}))
	var L2 := with(L, {"hips": Vector3(0, -0.13, 0.075), "spine_01": Vector3(11, -2, 0)})
	m["Lock_Hold"] = {"len": 0.9, "loop": true, "home": "Fight_Idle", "keys": [[0.0, L], [0.45, L2], [0.9, L]]}
	var shove := with(_wp(Q - wd * 0.22 + Vector3(0, 0.02, 0.2), wd, Vector3(0, 0, 1)), {
		"hips": Vector3(0, -0.1, 0.12), "spine_01": Vector3(12, -2, 0), "spine_02": Vector3(10, -2, 0),
		"neck_01": Vector3(-10, 0, 0)})
	m["Lock_Shove"] = _act(S, "", Vector3(0, 0, 0.2), [
		[0.0, L, 0.0, 0.0, 0.0],
		[0.16, with(shove, {"ease": "out"}), 0.6, 0.8, 0.0],
		[0.6, {"ease": "smooth"}, 1.0, 1.0, 1.0]], {"from": ["Lock_Hold", 0.0]})
	var flung := with(_turn(_wof(L), Vector3(1, 0, 0), -40.0, Vector3(0.08, 0.2, -0.22)), {
		"hips": Vector3(0, -0.06, -0.1), "spine_01": Vector3(-10, 6, 0), "spine_02": Vector3(-12, 8, 0),
		"neck_01": Vector3(-6, 0, 0), "Head": Vector3(-8, 0, 0)})
	m["Lock_Thrown"] = _act(S, "", Vector3(0, 0, -0.9), [
		[0.0, L, 0.0, 0.0, 0.0],
		[0.14, with(flung, {"ease": "out"}), 0.35, 0.0, 0.2],
		[0.42, with(flung, {"spine_01": Vector3(2, 4, 0), "spine_02": Vector3(-2, 4, 0), "hips": Vector3(0, -0.12, -0.04)}), 0.8, 0.4, 1.0],
		[0.85, {"ease": "smooth"}, 1.0, 1.0, 1.0]], {"from": ["Lock_Hold", 0.0]})


## A knife off the obi with the left hand, thrown overarm; the right hand keeps the sword up.
static func _knife(m: Dictionary, S: Dictionary) -> void:
	m["Throw_Knife"] = {"len": 0.62, "home": "Fight_Idle", "hit": 0.3, "keys": [
		[0.0, S],
		[0.1, with(S, {"grab": 0.0, "fist_l": 0.6, "spine_02": Vector3(2, -8, 0), "hand_l": Vector3(-90, 0, -90),
			"ik": {"hand_l": Vector3(-0.02, 1.02, 0.16)}})],
		[0.22, with(S, {"grab": 0.0, "fist_l": 0.7, "spine_02": Vector3(-4, 14, 0), "hand_l": Vector3(-150, 0, -30),
			"ik": {"hand_l": Vector3(0.3, 1.62, -0.02)}, "pole": {"hand_l": Vector3(1, 0, -0.4)}})],
		[0.3, with(S, {"grab": 0.0, "fist_l": 0.0, "spine_02": Vector3(6, -10, 0), "hand_l": Vector3(-20, 0, -90),
			"ik": {"hand_l": Vector3(0.1, 1.42, 0.5)}, "pole": {"hand_l": Vector3(1, -0.5, 0)}, "ease": "in"})],
		[0.42, with(S, {"grab": 0.0, "fist_l": 0.2, "spine_02": Vector3(6, -8, 0), "hand_l": Vector3(20, 0, -90),
			"ik": {"hand_l": Vector3(0.0, 1.2, 0.46)}})],
		[0.62, with(S, {"grab": 1.0})]]}


## The archer: an arrow from the quiver, nocked, the bow raised, a full draw to the jaw with the
## body side on; the loose snaps the hand back.
static func _bow(m: Dictionary, S: Dictionary) -> void:
	var turned := {"pelvis": Vector3(0, -45, 0), "spine_01": Vector3(0, -10, 0), "spine_02": Vector3(0, -10, 0),
		"spine_03": Vector3(0, -8, 0), "neck_01": Vector3(0, 40, 0), "Head": Vector3(-2, 30, 0)}
	var reach := with(S, {"hand_r": Vector3(0, 0, 40), "fist_r": 0.7, "ik": {"hand_r": Vector3(-0.24, 1.08, -0.16)},
		"spine_02": Vector3(0, -12, 0), "pole": {"hand_r": Vector3(-1, -0.4, 0.4)}})
	var nock := with(S, with(_wp(Vector3(0.12, 1.3, 0.46), Vector3(0.2, 0.97, 0.1), Vector3(0, 0, 1), 0.0), {
		"hand_r": Vector3(0, 0, 90), "fist_r": 0.6, "ik": {"hand_r": Vector3(0.06, 1.3, 0.34)},
		"pole": {"hand_r": Vector3(-1, -0.6, 0)}}))
	var full := with(S, with(turned, with(_wp(Vector3(0.04, 1.48, 0.68), Vector3(0.1, 0.99, 0.0), Vector3(0, 0, 1), 0.0), {
		"hand_r": Vector3(0, 90, 90), "fist_r": 0.6, "ik": {"hand_r": Vector3(-0.03, 1.5, 0.08)},
		"pole": {"hand_l": Vector3(0.4, -1, -0.2), "hand_r": Vector3(-0.3, 0.3, -1)}})))
	m["Bow_Draw"] = {"len": 1.2, "home": "BowFight_Idle", "main": "l", "to": ["Bow_Loose", 0.0], "keys": [
		[0.0, S], [0.3, reach], [0.55, nock], [0.8, with(full, {"ik": {"hand_r": Vector3(0.0, 1.46, 0.36)}})],
		[1.2, full]]}
	var after := with(full, {"ik": {"hand_r": Vector3(-0.1, 1.52, -0.02)}, "fist_r": 0.0, "ease": "out"})
	m["Bow_Loose"] = {"len": 0.8, "home": "BowFight_Idle", "main": "l", "hit": 0.03, "from": ["Bow_Draw", 1.2], "keys": [
		[0.0, full], [0.08, after], [0.35, with(after, {"ease": "smooth"})], [0.8, S]]}
