class_name PoseAnim
## Bakes keyframed poses into Animations for the mannequin skeleton, so every fight move and
## takedown is our own. Character space: the body faces +Z, +X is its left, +Y is up, metres.
##
## A move is {"len": seconds, "loop": bool, "keys": [[time, pose], ...]}. A pose may hold:
##   "hips": Vector3          pelvis offset from its rest position
##   "<bone>": Vector3        rotation in degrees (Euler YXZ, character axes) from rest, applied in
##                            the parent's frame (forward kinematics)
##   "ik": {"foot_l": Vector3, "hand_r": Vector3, ...}
##                            ankle / wrist targets; that limb is solved with two-bone IK and the
##                            foot or hand rotation in the pose becomes absolute (character axes)
##   "pole": {"hand_r": Vector3, ...}   which way the knee or elbow bends (optional)
##   "fist_l", "fist_r": 0..1 finger curl
##   "move": Vector3          root motion for gameplay (read with sample(), not baked)
##   "ease": "smooth" | "linear" | "in" | "out"   how this key is reached from the one before
## Missing values ease back to rest; an IK target missing from a key holds its neighbour's value.

const FPS := 30.0
const POLES := {
	"foot_l": Vector3(0.12, 0.0, 1.0), "foot_r": Vector3(-0.12, 0.0, 1.0),
	"hand_l": Vector3(0.5, -1.0, -0.7), "hand_r": Vector3(-0.5, -1.0, -0.7),
}
const CHAINS := {
	"foot_l": ["thigh_l", "calf_l", "foot_l"], "foot_r": ["thigh_r", "calf_r", "foot_r"],
	"hand_l": ["upperarm_l", "lowerarm_l", "hand_l"], "hand_r": ["upperarm_r", "lowerarm_r", "hand_r"],
}
const FINGERS := ["index", "middle", "ring", "pinky"]
const CURL := [62.0, 88.0, 58.0]

static var _names: PackedStringArray = []
static var _parent: PackedInt32Array = []
static var _g: Array[Transform3D] = []       # global rest
static var _idx := {}
static var _children := {}


static func init_from(skel: Skeleton3D) -> void:
	_names.clear()
	_parent.clear()
	_g.clear()
	_idx.clear()
	_children.clear()
	for i in skel.get_bone_count():
		_names.append(skel.get_bone_name(i))
		_parent.append(skel.get_bone_parent(i))
		_g.append(skel.get_bone_global_rest(i))
		_idx[skel.get_bone_name(i)] = i
		_children[i] = []
	for i in _names.size():
		if _parent[i] >= 0:
			_children[_parent[i]].append(i)


static func ready() -> bool:
	return _names.size() > 0


# ---------------------------------------------------------------- sampling

static func _ease(u: float, kind: String) -> float:
	match kind:
		"linear":
			return u
		"in":
			return u * u
		"out":
			return 1.0 - (1.0 - u) * (1.0 - u)
	return u * u * (3.0 - 2.0 * u)


static func _quat(v: Variant) -> Quaternion:
	if v is Quaternion:
		return v
	return _rot(v).get_rotation_quaternion()


static func _lerp_val(a: Variant, b: Variant, u: float) -> Variant:
	if a is float or a is int:
		return lerpf(float(a), float(b), u)
	if a is Quaternion or b is Quaternion:
		return _quat(a).slerp(_quat(b), u)
	return (a as Vector3).lerp(b as Vector3, u)


static func _default(ch: String) -> Variant:
	if ch.begins_with("fist"):
		return 0.0
	return Vector3.ZERO


## The pose at time t, every channel interpolated.
static func pose_at(move: Dictionary, t: float) -> Dictionary:
	var keys: Array = move.keys
	if t <= keys[0][0]:
		return _merge(keys[0][1], keys[0][1], 0.0)
	for i in keys.size() - 1:
		var t0: float = keys[i][0]
		var t1: float = keys[i + 1][0]
		if t <= t1:
			var u := 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			var k1: Dictionary = keys[i + 1][1]
			return _merge(keys[i][1], k1, _ease(u, k1.get("ease", "smooth")))
	var last: Dictionary = keys[keys.size() - 1][1]
	return _merge(last, last, 0.0)


static func _merge(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var out := {}
	for ch in a.keys() + b.keys():
		if out.has(ch) or ch == "ease":
			continue
		if ch == "ik" or ch == "pole":
			var da: Dictionary = a.get(ch, {})
			var db: Dictionary = b.get(ch, {})
			var sub := {}
			for k in da.keys() + db.keys():
				if sub.has(k):
					continue
				var va: Vector3 = da.get(k, db.get(k))
				var vb: Vector3 = db.get(k, da.get(k))
				sub[k] = va.lerp(vb, u)
			out[ch] = sub
			continue
		out[ch] = _lerp_val(a.get(ch, _default(ch)), b.get(ch, _default(ch)), u)
	return out


## One gameplay channel (such as "move") at time t.
static func sample(move: Dictionary, t: float, ch: String) -> Vector3:
	var p := pose_at(move, t)
	return p.get(ch, Vector3.ZERO)


# ---------------------------------------------------------------- solving

static func _rot(v: Variant) -> Basis:
	if v is Quaternion:
		return Basis(v as Quaternion)
	var e: Vector3 = v
	return Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))


static func _finger_rot(pose: Dictionary, name: String) -> Variant:
	var side := "l" if name.ends_with("_l") else "r"
	var f: float = pose.get("fist_" + side, 0.0)
	if f <= 0.0:
		return null
	var sgn := -1.0 if side == "l" else 1.0
	for k in FINGERS:
		for j in 3:
			if name == "%s_0%d_%s" % [k, j + 1, side]:
				return Vector3(0, 0, sgn * CURL[j] * f)
	if name == "thumb_01_" + side:
		return Vector3(0, -sgn * 18.0 * f, sgn * 20.0 * f)
	if name == "thumb_02_" + side or name == "thumb_03_" + side:
		return Vector3(0, -sgn * 32.0 * f, 0)
	return null


static func _delta(pose: Dictionary, i: int) -> Basis:
	var n := _names[i]
	if pose.has(n):
		return _rot(pose[n])
	var fr: Variant = _finger_rot(pose, n)
	if fr != null:
		return _rot(fr)
	return Basis.IDENTITY


static func _fk(pose: Dictionary, i: int, P: Array, O: Array) -> void:
	var p := _parent[i]
	var D := _delta(pose, i)
	if p < 0:
		P[i] = D * _g[i].basis
		O[i] = _g[i].origin
	else:
		var pinv := _g[p].basis.inverse()
		P[i] = (P[p] as Basis) * pinv * D * _g[i].basis
		O[i] = (O[p] as Vector3) + (P[p] as Basis) * (pinv * (_g[i].origin - _g[p].origin))
	if _names[i] == "pelvis":
		O[i] = (O[i] as Vector3) + (pose.get("hips", Vector3.ZERO) as Vector3)


static func _fk_below(pose: Dictionary, i: int, P: Array, O: Array) -> void:
	for c in _children[i]:
		_fk(pose, c, P, O)
		_fk_below(pose, c, P, O)


static func _bone_axis(i: int, j: int) -> Vector3:
	# direction from bone i to its child j, in bone i's own rest frame
	return _g[i].basis.inverse() * (_g[j].origin - _g[i].origin).normalized()


static func _ik(pose: Dictionary, chain_key: String, target: Vector3, P: Array, O: Array) -> void:
	var ch: Array = CHAINS[chain_key]
	var a: int = _idx[ch[0]]
	var b: int = _idx[ch[1]]
	var c: int = _idx[ch[2]]
	var l1 := _g[a].origin.distance_to(_g[b].origin)
	var l2 := _g[b].origin.distance_to(_g[c].origin)
	var A: Vector3 = O[a]
	var to := target - A
	var d := clampf(to.length(), absf(l1 - l2) + 0.002, l1 + l2 - 0.002)
	var dir := to.normalized()
	var pole: Vector3 = (pose.get("pole", {}) as Dictionary).get(chain_key, POLES[chain_key])
	var pp := pole - dir * dir.dot(pole)
	if pp.length() < 0.0001:
		pp = Vector3(0, 0, 1) if absf(dir.z) < 0.9 else Vector3(0, 1, 0)
	pp = pp.normalized()
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var ang := acos(ca)
	var K := A + dir * (l1 * cos(ang)) + pp * (l1 * sin(ang))
	var T := A + dir * d
	# upper bone
	var cur1: Vector3 = (P[a] as Basis) * _bone_axis(a, b)
	P[a] = Basis(Quaternion(cur1.normalized(), (K - A).normalized())) * (P[a] as Basis)
	_fk(pose, b, P, O)
	var cur2: Vector3 = (P[b] as Basis) * _bone_axis(b, c)
	P[b] = Basis(Quaternion(cur2.normalized(), (T - (O[b] as Vector3)).normalized())) * (P[b] as Basis)
	_fk(pose, c, P, O)
	# end bone keeps an absolute orientation
	P[c] = _delta(pose, c) * _g[c].basis
	_fk_below(pose, c, P, O)


## Local bone rotations (and the pelvis position) for one pose.
static func solve(pose: Dictionary) -> Dictionary:
	var n := _names.size()
	var P := []
	var O := []
	P.resize(n)
	O.resize(n)
	for i in n:
		_fk(pose, i, P, O)
	var ik: Dictionary = pose.get("ik", {})
	for k in ["foot_l", "foot_r", "hand_l", "hand_r"]:
		if ik.has(k):
			_ik(pose, k, ik[k], P, O)
	var rots := {}
	for i in n:
		var p := _parent[i]
		var local: Basis = (P[i] as Basis) if p < 0 else (P[p] as Basis).inverse() * (P[i] as Basis)
		rots[i] = local.orthonormalized().get_rotation_quaternion()
	var pel: int = _idx["pelvis"]
	var root := _parent[pel]
	var lp: Vector3 = (O[pel] as Vector3) - (O[root] as Vector3)
	lp = (P[root] as Basis).inverse() * lp
	return {"rots": rots, "pelvis_pos": lp, "global_O": O}


## Where a bone ends up (character space) in a pose: for checks and tests.
static func bone_pos(pose: Dictionary, bone: String) -> Vector3:
	var s := solve(pose)
	return s.global_O[_idx[bone]]


static func bake(move: Dictionary) -> Animation:
	var len: float = move.len
	var anim := Animation.new()
	anim.length = len
	anim.loop_mode = Animation.LOOP_LINEAR if move.get("loop", false) else Animation.LOOP_NONE
	var tracks := {}
	for i in _names.size():
		if _names[i].contains("leaf"):
			continue
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("Armature/Skeleton3D:" + _names[i]))
		tracks[i] = t
	var tp := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(tp, NodePath("Armature/Skeleton3D:pelvis"))
	var steps := int(ceil(len * FPS))
	for s in steps + 1:
		var t := minf(s / FPS, len)
		var r := solve(pose_at(move, t))
		for i in tracks:
			anim.rotation_track_insert_key(tracks[i], t, r.rots[i])
		anim.position_track_insert_key(tp, t, r.pelvis_pos)
	return anim
