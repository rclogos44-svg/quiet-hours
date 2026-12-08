extends SceneTree
## Saved pose checks (no game running): grips, blade contact, stance ends, foot slide.
## godot --headless --fixed-fps 60 -s tests/moves_check.gd
## Prints only problems and a one-line summary. Every bug found gets a check here.

var fails: Array[String] = []
var passes := 0


func _init() -> void:
	var body: Node = load("res://assets/chars/Superhero_Male_FullBody.gltf").instantiate()
	PoseAnim.init_from(body.get_node("Armature/Skeleton3D"))
	body.free()
	grip_follows_weapon_frame()
	fighters_build()
	grab_lets_go()
	animator_uses_style()
	var M := Moves.all()
	for n in Moves.CUTS:
		blades_meet(M, n)
	for n in M:
		var m: Dictionary = M[n]
		if m.get("down", false):
			continue
		if m.get("loop", false):
			if n.contains("Fight_") and not n.ends_with("Idle"):
				footwork_no_slide(M, n)
		else:
			starts_ends_in_stance(M, n)
		hands_on_weapon(M, n)
	lock_blades_meet(M)
	print("moves_check: %d passed, %d failed" % [passes, fails.size()])
	quit(1 if fails.size() > 0 else 0)


func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
	else:
		fails.append(what)
		print("FAIL  ", what)


func _frame_err(got: Transform3D, want: Transform3D) -> Vector2:
	var dp := got.origin.distance_to(want.origin)
	var da := maxf(got.basis.y.normalized().angle_to(want.basis.y.normalized()),
		got.basis.z.normalized().angle_to(want.basis.z.normalized()))
	return Vector2(dp, rad_to_deg(da))


static func frame(w: Vector3, wd: Vector3, we: Vector3) -> Transform3D:
	var y := wd.normalized()
	var z := (we - y * y.dot(we)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), w)


## The solved weapon frame matches the requested one, and the second hand is on the handle.
func grip_follows_weapon_frame() -> void:
	var cases := [
		# chudan: grip low in front, blade up toward the throat, edge down
		[Vector3(-0.04, 1.08, 0.38), Vector3(0.0, 0.55, 1.0), Vector3(0, -1, 0.4)],
		# jodan: over the head, blade back and up, edge forward
		[Vector3(-0.05, 1.78, 0.12), Vector3(0.0, 0.6, -0.8), Vector3(0, 0.8, 0.6)],
		# end of a kesa cut: low in front, a little left, blade down-left, edge down
		# (within the arms' reach without a torso turn)
		[Vector3(0.0, 1.12, 0.22), Vector3(0.7, -0.3, 0.6), Vector3(0.3, -1, 0)],
	]
	for i in cases.size():
		var c: Array = cases[i]
		var pose := {"w": c[0], "wd": c[1], "we": c[2], "two": Weapons.TWO_KATANA}
		var want := frame(c[0], c[1], c[2])
		var got := PoseAnim.weapon_frame(pose, "r")
		var e := _frame_err(got, want)
		check(e.x < 0.015 and e.y < 4.0, "grip_follows_weapon_frame case %d: off %.3f m, %.1f deg" % [i, e.x, e.y])
		var lf := PoseAnim.weapon_frame(pose, "l")
		var on_handle := want.origin + want.basis.y.normalized() * Weapons.TWO_KATANA
		check(lf.origin.distance_to(on_handle) < 0.03, "grip_follows_weapon_frame case %d: left hand %.3f m off the handle" % [i, lf.origin.distance_to(on_handle)])


## Every fighter builds, with its breakable armour, and stays cheap to draw.
func fighters_build() -> void:
	var want := {"ronin": [0, 0], "swordsman": [4, 99], "spearman": [4, 99], "archer": [0, 99], "samurai": [8, 99]}
	for kind in want:
		var c: Node3D = CharBuilder.build_fighter(kind)
		var parts: Array = c.get_meta("armour_parts", [])
		check(parts.size() >= want[kind][0] and parts.size() <= want[kind][1], "fighters_build %s: %d armour parts" % [kind, parts.size()])
		var meshes := c.find_children("*", "MeshInstance3D", true, false).size()
		check(meshes <= 32, "fighters_build %s: %d meshes (budget 32)" % [kind, meshes])
		check(c.has_node("Armature/Skeleton3D") and c.has_node("Anim"), "fighters_build %s: skeleton and animation player" % kind)
		c.free()


## The edge of a weapon at time t of a move, as a segment in that body's character space.
func edge_at(m: Dictionary, t: float, spear := false) -> Array:
	var pose := PoseAnim.pose_at(m, t)
	var f := PoseAnim.weapon_frame(pose, m.get("main", "r"))
	var e: Vector2 = Weapons.YARI_HEAD if spear else Weapons.KATANA_EDGE
	return [f * Vector3(0, e.x, 0), f * Vector3(0, e.y, 0)]


## Closest points of two segments: [distance, param on a, param on b].
static func seg_seg(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Array:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var c := d1.dot(r)
	var b := d1.dot(d2)
	var den := a * e - b * b
	var s := clampf((b * f - c * e) / den, 0.0, 1.0) if den > 1e-9 else 0.0
	var t := (b * s + f) / e
	if t < 0.0:
		t = 0.0
		s = clampf(-c / a, 0.0, 1.0)
	elif t > 1.0:
		t = 1.0
		s = clampf((b - c) / a, 0.0, 1.0)
	return [(p1 + d1 * s).distance_to(p2 + d2 * t), s, t]


## At a cut's hit, with the defender at the contact distance in its block, the two edges cross
## on the working part of each blade, and the attacker's point is clear of the defender's body.
func blades_meet(M: Dictionary, cut: String) -> void:
	var m: Dictionary = M[cut]
	var info: Dictionary = Moves.CUTS[cut]
	var D: float = Moves.CONTACT[info.reach]
	var a := edge_at(m, m.hit, info.reach == "spear")
	var blk: Dictionary = M[Moves.BLOCKS[info.zone]]
	var b := edge_at(blk, 0.0)
	var def := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, D))
	var r := seg_seg(a[0], a[1], def * (b[0] as Vector3), def * (b[1] as Vector3))
	check(r[0] < 0.06, "blades_meet_%s: edges %.3f m apart at the hit" % [cut, r[0]])
	check(r[1] >= 0.35 and r[1] <= 0.95, "blades_meet_%s: contact at %d%% of the attacker's edge" % [cut, int(r[1] * 100)])
	check(r[2] >= 0.15 and r[2] <= 0.8, "blades_meet_%s: contact at %d%% of the defender's edge" % [cut, int(r[2] * 100)])
	var tip: Vector3 = a[1]
	var on := Geometry3D.get_closest_point_to_segment(tip, Vector3(0, 0.9, D), Vector3(0, 1.72, D))
	check(tip.distance_to(on) > 0.25, "tip_clear_%s: the point is %.2f m from the defender's spine" % [cut, tip.distance_to(on)])


func _limbs(m: Dictionary, t: float) -> Array:
	var pose := PoseAnim.pose_at(m, t)
	var s := PoseAnim.solve(pose)
	var out := []
	for b in ["hand_l", "hand_r", "foot_l", "foot_r"]:
		out.append(s.global_O[PoseAnim._idx[b]])
	return out


## Actions start and end in their style's stance (hands and feet), so they blend without a pop.
## A move made from another move's pose ("from", "to") starts or ends on that pose instead.
func starts_ends_in_stance(M: Dictionary, n: String) -> void:
	var m: Dictionary = M[n]
	var home: String = m.get("home", "")
	if home == "":
		return
	var st := _limbs(M[home], 0.0)
	var ends := []
	if not m.get("start_free", false):
		ends.append([0.0, _limbs(M[m.from[0]], m.from[1]) if m.has("from") else st, m.from[0] if m.has("from") else home])
	ends.append([m.len, _limbs(M[m.to[0]], m.to[1]) if m.has("to") else st, m.to[0] if m.has("to") else home])
	for e in ends:
		var l := _limbs(m, e[0])
		var worst := 0.0
		for i in 4:
			worst = maxf(worst, (l[i] as Vector3).distance_to(e[1][i]))
		check(worst < 0.03, "starts_ends_in_stance_%s: %.3f m off %s at t=%.2f" % [n, worst, e[2], e[0]])


## In a blade lock both fighters play the same pose facing each other; the blades must cross.
func lock_blades_meet(M: Dictionary) -> void:
	var m: Dictionary = M["Lock_Hold"]
	var other := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, Moves.LOCK_DIST))
	var worst := 0.0
	for t in [0.0, 0.3, 0.6]:
		var a := edge_at(m, t)
		var r := seg_seg(a[0], a[1], other * (a[0] as Vector3), other * (a[1] as Vector3))
		worst = maxf(worst, r[0])
	check(worst < 0.06, "lock_blades_meet: the crossed blades are %.3f m apart" % worst)


## A footwork loop moves the root at the loop's speed; a planted foot must not slide over the
## ground (it slides back under the moving root at exactly that speed).
func footwork_no_slide(M: Dictionary, n: String) -> void:
	var m: Dictionary = M[n]
	var dir: Vector3 = m.dir
	var worst := 0.0
	for foot in ["foot_l", "foot_r"]:
		var w: Vector2 = m.swing[foot]
		var prev := Vector3.INF
		for k in 25:
			var u := float(k) / 24.0
			if u > w.x - 0.01 and u < w.y + 0.01:
				prev = Vector3.INF
				continue
			var t: float = u * m.len
			var s := PoseAnim.solve(PoseAnim.pose_at(m, t))
			var world: Vector3 = s.global_O[PoseAnim._idx[foot]] + dir * Moves.SHUFFLE_SPEED * t
			if prev != Vector3.INF:
				worst = maxf(worst, Vector2(world.x - prev.x, world.z - prev.z).length())
			prev = world
	check(worst < 0.03, "footwork_no_slide_%s: a planted foot slides %.3f m" % [n, worst])


## Every frame of a move that holds a weapon: the weapon is where the pose asks (the arms
## reach), and with two hands the second hand is on the handle.
func hands_on_weapon(M: Dictionary, n: String) -> void:
	var m: Dictionary = M[n]
	if not m.keys[0][1].has("w"):
		return
	var main: String = m.get("main", "r")
	var worst := 0.0
	var worst2 := 0.0
	var times := []
	for k in int(ceil(m.len * 15.0)) + 1:
		times.append(minf(k / 15.0, m.len))
	for key in m.keys:
		times.append(key[0])
	if m.has("hit"):
		times.append(m.hit)
	for t in times:
		var pose := PoseAnim.pose_at(m, t)
		var want := Transform3D(PoseAnim._wframe(pose.wd, pose.we), pose.w)
		var got := PoseAnim.weapon_frame(pose, main)
		worst = maxf(worst, got.origin.distance_to(want.origin))
		var two: float = pose.get("two", 0.0)
		if absf(two) > 0.001 and pose.get("grab", 1.0) > 0.999:
			var other := "l" if main == "r" else "r"
			var lf := PoseAnim.weapon_frame(pose, other)
			worst2 = maxf(worst2, lf.origin.distance_to(want.origin + want.basis.y * two))
	check(worst < 0.02, "reach_%s: the weapon is %.3f m from where the pose puts it" % [n, worst])
	check(worst2 < 0.04, "two_hands_%s: the second hand is %.3f m off the handle" % [n, worst2])


## "grab" 0 lets the second hand go to its own IK target; 1 puts it on the handle.
func grab_lets_go() -> void:
	var free := Vector3(0.25, 1.1, 0.1)
	var pose := {"w": Vector3(0.0, 1.12, 0.32), "wd": Vector3(0, 0.5, 0.86), "we": Vector3(0, -0.86, 0.5),
		"two": Weapons.TWO_KATANA, "ik": {"hand_l": free}}
	var on := PoseAnim.weapon_frame(pose, "l").origin
	var handle: Vector3 = pose.w + (pose.wd as Vector3).normalized() * Weapons.TWO_KATANA
	check(on.distance_to(handle) < 0.03, "grab_lets_go: no grab means the hand is on the handle (%.3f)" % on.distance_to(handle))
	pose["grab"] = 0.0
	var wrist := PoseAnim.bone_pos(pose, "hand_l")
	check(wrist.distance_to(free) < 0.01, "grab_lets_go: grab 0 puts the wrist on its own target (%.3f)" % wrist.distance_to(free))
	pose["grab"] = 0.5
	var half := PoseAnim.bone_pos(pose, "hand_l")
	pose["grab"] = 1.0
	var full := PoseAnim.bone_pos(pose, "hand_l")
	check(half.distance_to((free + full) * 0.5) < 0.01, "grab_lets_go: grab 0.5 is halfway (%.3f)" % half.distance_to((free + full) * 0.5))


## Each fighter's animation tree uses its own style's footwork, and every animation the tree
## names exists in the fighter's animation player.
func animator_uses_style() -> void:
	for style in ["", "Sp", "Bow"]:
		var kind: String = {"": "swordsman", "Sp": "spearman", "Bow": "archer"}[style]
		var model := CharBuilder.build_fighter(kind)
		root.add_child(model)
		var tree := Animator.create(model, style)
		var ap: AnimationPlayer = model.get_node("Anim")
		var bt: AnimationNodeBlendTree = tree.tree_root
		var fw: AnimationNodeBlendSpace2D = bt.get_node("a_Fight")
		var names := []
		for i in fw.get_blend_point_count():
			names.append(String((fw.get_blend_point_node(i) as AnimationNodeAnimation).animation))
		check(names.has(style + "Fight_Fwd"), "animator_uses_style: %s footwork is %s" % [kind, names])
		var missing := []
		for n in bt.get_node_list():
			var node := bt.get_node(n)
			if node is AnimationNodeAnimation:
				var a := String((node as AnimationNodeAnimation).animation)
				if not ap.has_animation(a) and not missing.has(a):
					missing.append(a)
		for i in fw.get_blend_point_count():
			var a: String = names[i]
			if not ap.has_animation(a):
				missing.append(a)
		check(missing.is_empty(), "animator_uses_style: %s tree names missing animations %s" % [kind, missing])
		model.queue_free()
