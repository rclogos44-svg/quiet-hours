extends SceneTree
## Saved sword-fight checks on a bare floor, with fighters driven by the test (no AI):
## godot --headless --fixed-fps 60 -s tests/sword.gd
## Prints only problems and a one-line summary. Every bug found gets a check here.

var fails: Array[String] = []
var passes := 0
var world: Node3D
var G: Node
## A fighter with no brain: it only runs its moves. Built once the Game autoload exists
## (Actor's effects use it), so this script names no game class at compile time but Duel.
var fighter: GDScript


func _init() -> void:
	_run()


func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
	else:
		fails.append(what)
		print("FAIL  ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func secs(s: float) -> void:
	await frames(int(round(s * 60.0)))


func flat(a: Vector3) -> Vector3:
	return Vector3(a.x, 0, a.z)


## A fresh pair: a at the origin facing +Z, b this far ahead facing back at a.
func pair(kind_a: String, kind_b: String, dist: float) -> Array:
	for c in world.get_children():
		if c is CharacterBody3D or c.name.begins_with("Dropped"):
			c.free()
	var a: CharacterBody3D = fighter.new()
	world.add_child(a)
	a.setup_fighter(kind_a)
	var b: CharacterBody3D = fighter.new()
	world.add_child(b)
	b.setup_fighter(kind_b)
	a.global_position = Vector3.ZERO
	b.global_position = Vector3(0, 0, dist)
	a.rotation.y = PI          # forward (-Z) turned to +Z
	b.rotation.y = 0.0
	await frames(3)
	return [a, b]


func dist(a, b) -> float:
	return flat(a.global_position - b.global_position).length()


## Start a's cut at b and wait for its hit. Returns the distance at the hit frame.
func cut_at(a, b, name: String) -> float:
	var c := Duel.cut(name, a.kind == "ronin")
	a.play_act(name, "cut", b, {"contact": c["reach"], "cut": c})
	var d := -1.0
	for i in 120:
		await frames(1)
		if a.act.get("done", false) or a.act.get("name", "") != name:
			d = dist(a, b)
			break
	return d


func _run() -> void:
	await process_frame
	seed(20261208)
	G = root.get_node("Game")
	G.test_mode = true
	fighter = GDScript.new()
	fighter.source_code = "extends Actor\nfunc _physics_process(delta: float) -> void:\n\tact_step(delta)\n"
	fighter.reload()
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var floor_ := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	fs.shape = box
	fs.position.y = -0.5
	floor_.add_child(fs)
	world.add_child(floor_)
	await frames(2)

	await recoils_dont_jump()
	await cut_lunges_to_contact()
	await cut_not_lunged_into_close_target()
	await blocked_cut_bounces()
	await clean_cut_reacts_and_pushes()
	await parried_attacker_open()
	await guard_break_then_broken()
	await guard_refills()
	await armour_absorbs()
	await armour_parts_fall()
	await death_falls_once()

	print("sword: %d passed, %d failed" % [passes, fails.size()])
	quit(1 if fails.size() > 0 else 0)


func cut_lunges_to_contact() -> void:
	for name in ["C_Kesa", "C_Shomen", "C_Heavy"]:
		var ab: Array = await pair("ronin", "swordsman", 3.2)
		var d: float = await cut_at(ab[0], ab[1], name)
		check(absf(d - Moves.CONTACT["sword"]) <= 0.12, "cut_lunges_to_contact: %s hit at %.2f m (want %.2f)" % [name, d, Moves.CONTACT["sword"]])
	var sp: Array = await pair("spearman", "ronin", 4.0)
	var d2: float = await cut_at(sp[0], sp[1], "Sp_Thrust")
	check(absf(d2 - Moves.CONTACT["spear"]) <= 0.12, "cut_lunges_to_contact: Sp_Thrust hit at %.2f m (want %.2f)" % [d2, Moves.CONTACT["spear"]])


func cut_not_lunged_into_close_target() -> void:
	var ab: Array = await pair("ronin", "swordsman", 1.0)
	var d: float = await cut_at(ab[0], ab[1], "C_Kesa")
	check(d >= 0.95, "cut_not_lunged_into_close_target: a target at 1.0 m was closed to %.2f m" % d)


func blocked_cut_bounces() -> void:
	var ab: Array = await pair("ronin", "swordsman", 2.6)
	var a = ab[0]
	var b = ab[1]
	b.set_block(true, "L")
	var g0: float = b.guard
	await cut_at(a, b, "C_Kesa")
	await frames(1)
	check(a.act.get("name", "") == "C_Kesa_Bounce", "blocked_cut_bounces: attacker plays %s" % a.act.get("name", "nothing"))
	check(is_equal_approx(b.guard, g0 - Duel.CUTS["C_Kesa"]["guard"]), "blocked_cut_bounces: guard %.1f -> %.1f" % [g0, b.guard])
	check(b.hp == b.max_hp, "blocked_cut_bounces: a block takes no health")


func clean_cut_reacts_and_pushes() -> void:
	var ab: Array = await pair("ronin", "swordsman", 2.6)
	var a = ab[0]
	var b = ab[1]
	await cut_at(a, b, "C_Kesa")
	var start := flat(b.global_position)
	var last := start
	var jump := 0.0
	var played: String = b.act.get("name", "")
	for i in 90:
		await frames(1)
		var now := flat(b.global_position)
		jump = maxf(jump, now.distance_to(last))
		last = now
		if b.act.is_empty():
			break
	var push := last.distance_to(start)
	check(played.begins_with("R_Cut_"), "clean_cut_reacts_and_pushes: reaction %s" % played)
	check(push >= 0.1 and push <= 0.6, "clean_cut_reacts_and_pushes: pushed %.2f m" % push)
	check(jump <= 0.1, "clean_cut_reacts_and_pushes: jumped %.3f m in one frame" % jump)
	check(is_equal_approx(b.hp, b.max_hp - Duel.CUTS["C_Kesa"]["dmg"]), "clean_cut_reacts_and_pushes: hp %.1f" % b.hp)
	var away := (last - flat(a.global_position)).length() > (start - flat(a.global_position)).length()
	check(away, "clean_cut_reacts_and_pushes: pushed away from the attacker")


func parried_attacker_open() -> void:
	var ab: Array = await pair("swordsman", "ronin", 2.6)
	var a = ab[0]
	var b = ab[1]
	var c := Duel.cut("C_Kesa", false)
	a.play_act("C_Kesa", "cut", b, {"contact": c["reach"], "cut": c})
	var pressed := false
	for i in 120:
		await frames(1)
		if not pressed and a.act.get("t", 0.0) >= c["hit"] - 0.1:
			b.press_parry()
			pressed = true
		if a.act.get("name", "") != "C_Kesa":
			break
	check(a.act.get("name", "") == "C_Kesa_Parried", "parried_attacker_open: attacker plays %s" % a.act.get("name", "nothing"))
	check(b.act.get("name", "").begins_with("Par_"), "parried_attacker_open: defender plays %s" % b.act.get("name", "nothing"))
	check(is_equal_approx(a.guard, a.max_guard - Duel.PARRIED_GUARD), "parried_attacker_open: attacker guard %.1f" % a.guard)
	var open := 0.0
	while a.is_open() and open < 3.0:
		await frames(1)
		open += 1.0 / 60.0
	check(open >= 0.7, "parried_attacker_open: open for %.2f s" % open)
	# open means no defence: a block held while open does nothing
	var ab2: Array = await pair("swordsman", "ronin", 2.6)
	ab2[0].open_t = 0.8
	ab2[0].set_block(true, "L")
	var o: Dictionary = ab2[0].defend_state(ab2[1])
	check(not o["blocking"], "parried_attacker_open: an open fighter can't block")


func guard_break_then_broken() -> void:
	var ab: Array = await pair("ronin", "swordsman", 2.6)
	var a = ab[0]
	var b = ab[1]
	b.set_block(true, "L")
	b.guard = 10.0
	await cut_at(a, b, "C_Kesa")
	await frames(1)
	check(b.broken_t > 0.0, "guard_break_then_broken: broken_t %.2f" % b.broken_t)
	check(b.act.get("name", "") == "Broken", "guard_break_then_broken: plays %s" % b.act.get("name", "nothing"))
	check(not b.blocking, "guard_break_then_broken: the block drops")
	await secs(Duel.BROKEN_SECS["enemy"] + 0.1)
	check(b.broken_t <= 0.0 and b.guard > 0.0, "guard_break_then_broken: recovers with some guard (%.1f)" % b.guard)
	var sp: Array = await pair("samurai", "ronin", 2.6)
	sp[1].set_block(true, "H")
	var c := Duel.cut("H_Crush", false)
	sp[0].play_act("H_Crush", "cut", sp[1], {"contact": c["reach"], "cut": c})
	for i in 150:
		await frames(1)
		if sp[0].act.get("done", false):
			break
	await frames(1)
	check(sp[1].broken_t > 0.0, "guard_break_then_broken: the crush breaks a full block")


func guard_refills() -> void:
	var ab: Array = await pair("ronin", "swordsman", 2.6)
	var b = ab[1]
	b.guard = 40.0
	await secs(Duel.GUARD_WAIT - 0.2)
	check(is_equal_approx(b.guard, 40.0), "guard_refills: waits before refilling (%.1f)" % b.guard)
	await secs(1.2)
	check(b.guard > 50.0 and b.guard < 70.0, "guard_refills: refills about 20 a second (%.1f)" % b.guard)


func armour_absorbs() -> void:
	var ab: Array = await pair("ronin", "samurai", 2.6)
	var a = ab[0]
	var b = ab[1]
	check(b.armour > 0.0, "armour_absorbs: a samurai wears armour")
	var hp0: float = b.hp
	var ar0: float = b.armour
	var c: Dictionary = Duel.CUTS["C_Kesa"]
	b.take_cut(c, a)
	check(hp0 - b.hp <= c["dmg"] * 0.15 + 0.001, "armour_absorbs: health fell %.2f" % (hp0 - b.hp))
	check(is_equal_approx(ar0 - b.armour, c["dmg"]), "armour_absorbs: armour fell %.2f" % (ar0 - b.armour))


func armour_parts_fall() -> void:
	var ab: Array = await pair("ronin", "samurai", 2.6)
	var a = ab[0]
	var b = ab[1]
	var c: Dictionary = Duel.CUTS["C_Kesa"]
	var full: float = b.armour
	var seen_66 := false
	while b.armour > 0.0 and not b.dead:
		b.take_cut(c, a)
		await frames(1)
		if b.armour <= full * 0.66 and b.armour > full * 0.33 and not seen_66:
			seen_66 = true
			check(b.parts_lost == 1, "armour_parts_fall: one part off at %.0f%% (%d)" % [b.armour / full * 100.0, b.parts_lost])
		if b.armour <= full * 0.33:
			break
	check(b.parts_lost == 2, "armour_parts_fall: two parts off at 33%% (%d)" % b.parts_lost)
	var on_body := 0
	for p in b.model.get_meta("armour_parts"):
		if is_instance_valid(p) and b.model.is_ancestor_of(p):
			on_body += 1
	check(on_body == b.model.get_meta("armour_parts").size() - 2, "armour_parts_fall: the fallen parts left the body")
	await secs(1.0)
	var low := true
	for n in world.get_children():
		if n.name.begins_with("Dropped") and (n as Node3D).global_position.y > 0.3:
			low = false
	check(low, "armour_parts_fall: fallen parts lie on the ground")


func death_falls_once() -> void:
	var ab: Array = await pair("ronin", "swordsman", 2.6)
	var a = ab[0]
	var b = ab[1]
	var falls := [0]
	b.fell.connect(func(): falls[0] += 1)
	b.hp = 10.0
	await cut_at(a, b, "C_Kesa")
	await frames(2)
	check(b.dead, "death_falls_once: dies")
	b.take_cut(Duel.CUTS["C_Kesa"], a)
	b.die(a, "Die_Back")
	await frames(2)
	check(falls[0] == 1, "death_falls_once: fell %d times" % falls[0])
	check(b.hp == 0.0, "death_falls_once: hp %.1f" % b.hp)
	check(b.col.disabled, "death_falls_once: no collision once down")
	check(not b.model.is_ancestor_of(b.weapon), "death_falls_once: the sword is dropped")
	var life: String = b.anim.get("parameters/life/current_state")
	check(life == "Die_Back", "death_falls_once: falls backward when cut from the front (%s)" % life)


## Every recoil, bounce or parry move starts where the body is: no jump in one frame.
func recoils_dont_jump() -> void:
	for blocked in [true, false]:
		for name in ["C_Kesa", "C_Kiriage", "C_Shomen", "C_Tsuki", "C_Heavy"]:
			var ab: Array = await pair("ronin", "swordsman", 2.6)
			var a = ab[0]
			var b = ab[1]
			if blocked:
				b.set_block(true, Duel.CUTS[name]["zone"])
			var c := Duel.cut(name, true)
			a.play_act(name, "cut", b, {"contact": c["reach"], "cut": c})
			var last := flat(a.global_position)
			var jump := 0.0
			var pressed := false
			for i in 150:
				await frames(1)
				if not blocked and not pressed and a.act.get("t", 0.0) >= c["hit"] - 0.1:
					b.press_parry()
					pressed = true
				var now := flat(a.global_position)
				jump = maxf(jump, now.distance_to(last))
				last = now
				if a.act.is_empty():
					break
			check(jump <= 0.1, "recoils_dont_jump: %s %s jumped %.3f m in one frame" % [name, "blocked" if blocked else "parried", jump])
