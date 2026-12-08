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
	outcome_parry_window()
	outcome_block_costs_guard()
	outcome_unblockable()
	outcome_from_behind()
	damage_armour_first()
	lock_rare()
	lock_needs_spam()
	outcome_sure_only_dodged()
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


# --- Fight rules (Duel) -------------------------------------------------------

## A defender facing the attacker, guard full, doing nothing.
func _d(over := {}) -> Dictionary:
	return Moves.with({"blocking": false, "parry_age": -1.0, "dodging": false, "guard": 100.0, "facing": 1.0}, over)


func outcome_parry_window() -> void:
	var cut: Dictionary = Duel.CUTS["C_Kesa"]
	check(Duel.outcome(cut, _d({"parry_age": 0.0})) == "parried", "outcome_parry_window: a press as it lands parries")
	check(Duel.outcome(cut, _d({"parry_age": Duel.PARRY_WINDOW})) == "parried", "outcome_parry_window: a press at the window's edge parries")
	var late := Duel.outcome(cut, _d({"parry_age": Duel.PARRY_WINDOW + 0.05}))
	check(late == "clean", "outcome_parry_window: an old press without a block is clean, got " + late)
	late = Duel.outcome(cut, _d({"parry_age": Duel.PARRY_WINDOW + 0.05, "blocking": true}))
	check(late == "blocked", "outcome_parry_window: an old press while blocking is a block, got " + late)
	check(Duel.outcome(cut, _d({"dodging": true})) == "dodged", "outcome_parry_window: a dodge avoids")


func outcome_block_costs_guard() -> void:
	var cut: Dictionary = Duel.CUTS["C_Kesa"]
	var g: float = cut["guard"]
	check(Duel.outcome(cut, _d({"blocking": true})) == "blocked", "outcome_block_costs_guard: a full guard blocks")
	check(Duel.outcome(cut, _d({"blocking": true, "guard": g + 1.0})) == "blocked", "outcome_block_costs_guard: guard above the cost blocks")
	check(Duel.outcome(cut, _d({"blocking": true, "guard": g})) == "guard_break", "outcome_block_costs_guard: guard equal to the cost breaks")
	var heavy: Dictionary = Duel.CUTS["C_Heavy"]
	check(heavy["guard"] > cut["guard"] * 2.0, "outcome_block_costs_guard: a heavy cut costs far more guard")
	check(Duel.outcome(heavy, _d({"blocking": true, "guard": 50.0})) == "guard_break", "outcome_block_costs_guard: a heavy cut breaks half a guard")


func outcome_unblockable() -> void:
	var crush: Dictionary = Duel.CUTS["H_Crush"]
	check(crush["unblockable"], "outcome_unblockable: H_Crush is unblockable")
	check(not Duel.CUTS["C_Heavy"]["unblockable"], "outcome_unblockable: the player's heavy cut is blockable")
	var o := Duel.outcome(crush, _d({"blocking": true}))
	check(o == "guard_break", "outcome_unblockable: a block against it breaks, got " + o)
	check(Duel.outcome(crush, _d({"parry_age": 0.1})) == "parried", "outcome_unblockable: it can be parried")
	check(Duel.outcome(crush, _d({"dodging": true})) == "dodged", "outcome_unblockable: it can be dodged")


func outcome_from_behind() -> void:
	var cut: Dictionary = Duel.CUTS["C_Kesa"]
	var back := {"facing": -1.0}
	check(Duel.outcome(cut, _d(Moves.with(back, {"blocking": true}))) == "clean", "outcome_from_behind: a block facing away is clean")
	check(Duel.outcome(cut, _d(Moves.with(back, {"parry_age": 0.05}))) == "clean", "outcome_from_behind: a parry facing away is clean")
	check(Duel.outcome(cut, _d(Moves.with(back, {"dodging": true}))) == "dodged", "outcome_from_behind: a dodge still avoids")


func damage_armour_first() -> void:
	var cut: Dictionary = Duel.CUTS["C_Kesa"]
	var heavy: Dictionary = Duel.CUTS["C_Heavy"]
	var d := Duel.damage(cut, 80.0)
	check(is_equal_approx(d.x, cut["dmg"] * 0.15) and is_equal_approx(d.y, cut["dmg"]), "damage_armour_first: light cut on armour %s" % d)
	d = Duel.damage(heavy, 80.0)
	check(is_equal_approx(d.x, heavy["dmg"] * 0.15) and is_equal_approx(d.y, heavy["dmg"] * 2.0), "damage_armour_first: heavy cut on armour %s" % d)
	d = Duel.damage(cut, 0.0)
	check(is_equal_approx(d.x, cut["dmg"]) and d.y == 0.0, "damage_armour_first: no armour %s" % d)
	check(cut["dmg"] == 26.0 and cut["guard"] == 20.0 and heavy["dmg"] == 45.0 and heavy["guard"] == 55.0, "damage_armour_first: player cut values")
	var e := Duel.cut("C_Kesa", false)
	check(e["dmg"] == 20.0 and e["guard"] == 18.0 and Duel.CUTS["C_Kesa"]["dmg"] == 26.0, "damage_armour_first: enemy cut values %s" % e)
	check(Duel.CUTS["H_Crush"]["dmg"] == 34.0 and Duel.CUTS["Sp_Thrust"]["dmg"] == 20.0, "damage_armour_first: crush and spear values")
	check(Duel.CUTS["Sp_Thrust"]["reach"] == 2.3 and Duel.CUTS["C_Kesa"]["reach"] == 1.5, "damage_armour_first: reach")
	var M := Moves.all()
	for n in Duel.CUTS:
		var c: Dictionary = Duel.CUTS[n]
		check(c["hit"] == M[c["anim"]]["hit"] and c["len"] == M[c["anim"]]["len"] and c["hit"] < c["next"] and c["next"] < c["len"] and c["zone"] == Moves.CUTS[n]["zone"], "damage_armour_first: %s timing from its move" % n)


func lock_rare() -> void:
	var heavy: Dictionary = Duel.CUTS["C_Heavy"]
	for k in ["swordsman", "samurai", "spearman", "archer"]:
		check(Duel.lock_chance(heavy, k, 10.0) == 0.0, "lock_rare: no lock within 25 s (%s)" % k)
	check(Duel.lock_chance(Duel.CUTS["C_Kesa"], "swordsman", 100.0) == 0.0, "lock_rare: light cuts never lock")
	check(is_equal_approx(Duel.lock_chance(heavy, "swordsman", 30.0), 0.2), "lock_rare: swordsman 0.2")
	check(is_equal_approx(Duel.lock_chance(heavy, "samurai", 30.0), 0.3), "lock_rare: samurai 0.3")
	check(Duel.lock_chance(heavy, "spearman", 30.0) == 0.0 and Duel.lock_chance(heavy, "archer", 30.0) == 0.0, "lock_rare: spear and bow never lock")


## Presses at an even rate, 60 frames a second: did the meter reach 1 within LOCK_MAX?
func _lock_win(rate: float, push: float) -> bool:
	var meter := 0.5
	var dt := 1.0 / 60.0
	var due := 0.0
	var t := 0.0
	while t < Duel.LOCK_MAX:
		t += dt
		due += rate * dt
		var n := int(due)
		due -= n
		meter = Duel.lock_step(meter, n, push, dt)
		if meter >= 1.0:
			return true
	return false


func lock_needs_spam() -> void:
	check(not _lock_win(5.0, Duel.LOCK_PUSH), "lock_needs_spam: 5 presses a second doesn't win")
	check(_lock_win(9.0, Duel.LOCK_PUSH), "lock_needs_spam: 9 presses a second wins")
	check(not _lock_win(6.0, Duel.LOCK_PUSH_SAMURAI), "lock_needs_spam: a samurai pushes harder")
	check(Duel.lock_step(0.02, 0, Duel.LOCK_PUSH, 0.5) == 0.0 and Duel.lock_step(0.99, 3, Duel.LOCK_PUSH, 0.0) == 1.0, "lock_needs_spam: the meter stays 0..1")


## A thrown knife is "sure": too quick and small to block or parry, so only a dodge avoids it.
func outcome_sure_only_dodged() -> void:
	var k := {"anim": "", "zone": "M", "dmg": 35.0, "guard": 0.0, "heavy": false, "unblockable": false, "sure": true}
	var o := Duel.outcome(k, _d({"blocking": true}))
	check(o == "clean", "outcome_sure_only_dodged: a block does not stop it, got " + o)
	o = Duel.outcome(k, _d({"parry_age": 0.05, "blocking": true}))
	check(o == "clean", "outcome_sure_only_dodged: a parry does not stop it, got " + o)
	check(Duel.outcome(k, _d({"dodging": true})) == "dodged", "outcome_sure_only_dodged: a dodge avoids it")
