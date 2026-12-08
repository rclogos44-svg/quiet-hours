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
	# bodies are placed before they enter the world, so none starts inside another
	var a: CharacterBody3D = fighter.new()
	a.position = Vector3.ZERO
	world.add_child(a)
	a.setup_fighter(kind_a)
	var b: CharacterBody3D = fighter.new()
	b.position = Vector3(0, 0, dist)
	world.add_child(b)
	b.setup_fighter(kind_b)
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

	await tap_chain_order()
	await hold_makes_heavy()
	await mash_fumbles_and_raises_parry()
	await block_zone_follows_incoming()
	await parry_press_in_window_parries()
	await late_parry_is_block()
	await dodge_avoids_and_cools_down()
	await draw_cut_when_sheathed()
	await body_faces_target_when_cutting()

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


# --- The player's controls -----------------------------------------------------

var p: CharacterBody3D


func reset_ctl() -> void:
	p.ctl = {"move": Vector2.ZERO, "sprint": false, "walk": false, "crouch": false, "fire": false, "aim": false,
		"dodge": false, "finish": false, "knife": false}


## The player at the origin facing +Z (camera too), sword drawn, and brainless enemies in the
## "guards" group at these positions, facing the player. Enemies can't die unless asked.
func with_player(enemies: Array) -> Array:
	for c in world.get_children():
		if c is CharacterBody3D or c.name.begins_with("Dropped"):
			c.free()
	p = load("res://scripts/player.gd").new()
	world.add_child(p)
	p.setup(null)
	p.scripted = true
	reset_ctl()
	p.global_position = Vector3.ZERO
	p.rotation.y = PI
	p.cam_yaw = PI
	p.set_drawn(true)
	var out := []
	for e in enemies:
		var g: CharacterBody3D = fighter.new()
		g.position = e[1]
		world.add_child(g)
		g.setup_fighter(e[0])
		g.add_to_group("guards")
		var to: Vector3 = -flat(e[1])
		g.rotation.y = atan2(-to.x, -to.z)
		g.max_hp = 9999.0
		g.hp = 9999.0
		out.append(g)
	await frames(3)
	return out


func tap(key: String, hold := 3) -> void:
	p.ctl[key] = true
	await frames(hold)
	p.ctl[key] = false


## The cuts the player starts over the next n seconds, in order.
func cuts_over(n: float, presses: Array) -> Array:
	var seen := []
	var last := ""
	var f := 0
	var total := int(n * 60.0)
	var press_at := []
	for t in presses:
		press_at.append(int(round(t * 60.0)))
	while f < total:
		if press_at.has(f):
			p.ctl.fire = true
		elif press_at.has(f - 3):
			p.ctl.fire = false
		await frames(1)
		f += 1
		var n_: String = p.act.get("name", "") if p.act.get("kind", "") == "cut" else ""
		if n_ != "" and (n_ != last or p.act.get("t", 1.0) < 0.02):
			if n_ != last or seen.is_empty():
				seen.append(n_)
		last = n_
	p.ctl.fire = false
	return seen


func tap_chain_order() -> void:
	await with_player([["swordsman", Vector3(0, 0, 2.6)]])
	var seen := await cuts_over(2.4, [0.0, 0.3, 0.6, 0.9])
	check(seen == ["C_Kesa", "C_Kiriage", "C_Shomen", "C_Tsuki"], "tap_chain_order: %s" % [seen])
	await secs(1.5)
	seen = await cuts_over(0.6, [0.0])
	check(seen == ["C_Kesa"], "tap_chain_order: a pause starts the chain again (%s)" % [seen])


func hold_makes_heavy() -> void:
	await with_player([["swordsman", Vector3(0, 0, 2.6)]])
	p.ctl.fire = true
	await secs(0.25)
	check(p.act.is_empty(), "hold_makes_heavy: nothing yet while the hold is short (%s)" % p.act.get("name", ""))
	await secs(0.1)
	check(p.act.get("name", "") == "C_Heavy", "hold_makes_heavy: held 0.35 s gives %s" % p.act.get("name", "nothing"))
	await secs(0.2)
	p.ctl.fire = false
	await frames(2)
	check(p.act.get("name", "") == "C_Heavy", "hold_makes_heavy: letting go adds no light cut (%s)" % p.act.get("name", ""))


func mash_fumbles_and_raises_parry() -> void:
	await with_player([["swordsman", Vector3(0, 0, 2.6)]])
	var presses := []
	for i in 8:
		presses.append(i * 0.1)
	var seen := await cuts_over(1.6, presses)
	check(p.mashing_t > 0.0, "mash_fumbles_and_raises_parry: mashing_t %.2f" % p.mashing_t)
	check(p.fumbles >= 1, "mash_fumbles_and_raises_parry: fumbles %d" % p.fumbles)
	check(seen.size() <= 2, "mash_fumbles_and_raises_parry: mashing chained %s" % [seen])
	await secs(Player_MASH_PARRY())
	check(p.mashing_t <= 0.0, "mash_fumbles_and_raises_parry: it wears off")


func Player_MASH_PARRY() -> float:
	return p.MASH_PARRY_SECS + 0.1


## Start enemy g's cut at the player. Returns the cut.
func enemy_cut(g, name: String) -> Dictionary:
	var c := Duel.cut(name, false)
	g.play_act(name, "cut", p, {"contact": c["reach"], "cut": c})
	return c


## Wait until g's cut is this many seconds from landing.
func until_hit(g, c: Dictionary, before: float) -> void:
	for i in 120:
		if g.act.get("t", 0.0) >= c["hit"] - before:
			return
		await frames(1)


func block_zone_follows_incoming() -> void:
	var gs: Array = await with_player([["swordsman", Vector3(0, 0, 2.6)]])
	var g = gs[0]
	p.ctl.aim = true
	await frames(30)
	check(p.blocking and p.block_zone == "M", "block_zone_follows_incoming: idle block is M (%s %s)" % [p.blocking, p.block_zone])
	var c := enemy_cut(g, "C_Kiriage")
	await until_hit(g, c, 0.1)
	check(p.block_zone == Duel.CUTS["C_Kiriage"]["zone"], "block_zone_follows_incoming: blocks %s against a %s cut" % [p.block_zone, Duel.CUTS["C_Kiriage"]["zone"]])
	await secs(0.2)
	check(g.act.get("name", "") == "C_Kiriage_Bounce", "block_zone_follows_incoming: the cut is blocked (%s)" % g.act.get("name", ""))
	p.ctl.aim = false


func parry_press_in_window_parries() -> void:
	var gs: Array = await with_player([["swordsman", Vector3(0, 0, 2.6)]])
	var g = gs[0]
	var c := enemy_cut(g, "C_Shomen")
	await until_hit(g, c, 0.12)
	await tap("aim", 2)
	await secs(0.15)
	check(g.act.get("name", "") == "C_Shomen_Parried", "parry_press_in_window_parries: enemy plays %s" % g.act.get("name", ""))
	check(p.act.get("name", "").begins_with("Par_"), "parry_press_in_window_parries: player plays %s" % p.act.get("name", ""))
	check(p.hp == p.max_hp and is_equal_approx(p.guard, p.max_guard), "parry_press_in_window_parries: costs nothing (hp %.0f guard %.0f)" % [p.hp, p.guard])


func late_parry_is_block() -> void:
	var gs: Array = await with_player([["swordsman", Vector3(0, 0, 2.6)]])
	var g = gs[0]
	var c := enemy_cut(g, "C_Kesa")
	await until_hit(g, c, 0.27)
	p.ctl.aim = true      # pressed too soon for a parry, and held
	await secs(0.4)
	check(g.act.get("name", "") == "C_Kesa_Bounce", "late_parry_is_block: enemy plays %s" % g.act.get("name", ""))
	check(is_equal_approx(p.guard, p.max_guard - c["guard"]), "late_parry_is_block: guard %.1f" % p.guard)
	p.ctl.aim = false


func dodge_avoids_and_cools_down() -> void:
	var gs: Array = await with_player([["swordsman", Vector3(0, 0, 2.6)]])
	var g = gs[0]
	var c := enemy_cut(g, "C_Kesa")
	await until_hit(g, c, 0.1)
	var at := flat(p.global_position)
	await tap("dodge", 1)
	check(p.act.get("kind", "") == "dodge" and p.act.get("name", "") == "Dodge_B", "dodge_avoids_and_cools_down: dodges back (%s)" % p.act.get("name", ""))
	for i in 60:
		await frames(1)
		if p.act.is_empty():
			break
	check(p.hp == p.max_hp, "dodge_avoids_and_cools_down: the cut misses (hp %.0f)" % p.hp)
	var moved := flat(p.global_position).distance_to(at)
	check(moved > 0.8, "dodge_avoids_and_cools_down: moved %.2f m" % moved)
	await tap("dodge", 1)
	check(p.act.is_empty(), "dodge_avoids_and_cools_down: no second dodge at once (%s)" % p.act.get("name", ""))
	await secs(Player_DODGE_CD())
	p.ctl.move = Vector2(1, 0)
	await tap("dodge", 1)
	p.ctl.move = Vector2.ZERO
	check(p.act.get("name", "") in ["Dodge_L", "Dodge_R"], "dodge_avoids_and_cools_down: a side dodge after the cooldown (%s)" % p.act.get("name", ""))


func Player_DODGE_CD() -> float:
	return p.DODGE_CD + 0.05


func draw_cut_when_sheathed() -> void:
	await with_player([["swordsman", Vector3(0, 0, 2.6)]])
	p.set_drawn(false)
	await tap("fire")
	await frames(1)
	check(p.act.get("name", "") == "C_Draw" and p.drawn, "draw_cut_when_sheathed: first cut %s, drawn %s" % [p.act.get("name", ""), p.drawn])
	# no enemy near for a while: the sword goes back
	await with_player([["swordsman", Vector3(0, 0, 30.0)]])
	await secs(p.SHEATHE_AFTER - 1.0)
	check(p.drawn, "draw_cut_when_sheathed: still drawn after %.0f s" % (p.SHEATHE_AFTER - 1.0))
	await secs(1.5)
	check(not p.drawn, "draw_cut_when_sheathed: sheathed with no enemy near")


func body_faces_target_when_cutting() -> void:
	var at := Vector3(2.5 * sin(deg_to_rad(60.0)), 0, 2.5 * cos(deg_to_rad(60.0)))
	var gs: Array = await with_player([["swordsman", at]])
	var g = gs[0]
	await tap("fire")
	var dot := -2.0
	for i in 60:
		await frames(1)
		if p.act.get("done", false):
			dot = p.forward().dot(flat(g.global_position - p.global_position).normalized())
			break
	check(dot > 0.9, "body_faces_target_when_cutting: facing dot %.2f at the hit" % dot)
