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

	await enemies_on_own_layer()
	await two_attackers_max()
	await enemies_block_parry_dodge()
	await spear_keeps_reach()
	await crush_breaks_block()
	await crush_parryable()
	await archer_keeps_distance_and_shoots()
	await arrow_blockable()
	await lock_rare_and_spammable()
	await finisher_kills_broken()
	await target_freed_mid_cut()
	await cut_follows_moving_target()
	await death_during_lock()

	await knife_hits_and_interrupts()
	await knife_kills_archer()
	await knife_count_floor()
	await knife_pickup()
	await pickup_after_clear()
	await blood_marks_capped()
	await bow_string_follows_hand()
	await lock_and_finish_draw_the_sword()
	await lock_camera_side_on()
	await finisher_camera_side_on()
	await blades_meet_when_a_cut_lands()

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
	load("res://scripts/projectile.gd").clear_all(world)
	load("res://scripts/fx.gd").clear_marks()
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


# --- Enemies with their own brains ---------------------------------------------

## The player as in with_player, then real enemies (AI on) of these kinds at these spots.
func with_enemies(list: Array) -> Array:
	await with_player([])
	var out := []
	for e in list:
		var g: CharacterBody3D = load("res://scripts/guard.gd").new()
		g.position = e[1]
		world.add_child(g)
		g.setup_enemy(null, p, e[0])
		var to: Vector3 = -flat(e[1])
		g.rotation.y = atan2(-to.x, -to.z)
		out.append(g)
	p.max_hp = 9999.0
	p.hp = 9999.0
	await frames(2)
	return out


## Stop everything a fighter is doing (a blade lock too) and put it back to full guard,
## square on.
func calm(a, at: Vector3) -> void:
	if "lock" in a and not a.lock.is_empty():
		a.end_lock(true)
	if "in_lock" in a:
		a.in_lock = false
	a.act = {}
	a.anim.stop_full(0.0)
	a.set_block(false)
	a.broken_t = 0.0
	a.open_t = 0.0
	a.invuln = 0.0
	a.guard = a.max_guard
	a.global_position = at
	a.velocity = Vector3.ZERO
	var to: Vector3 = -flat(at) if at.length() > 0.01 else Vector3(0, 0, 1)
	a.rotation.y = atan2(-to.x, -to.z)


func enemies_on_own_layer() -> void:
	var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 3.0)]])
	var g = gs[0]
	check(g.collision_layer == 4 and (p.collision_mask & 4) == 0, "enemies_on_own_layer: enemy layer %d, player mask %d" % [g.collision_layer, p.collision_mask])
	await secs(1.0)
	check(p.global_position.y < 0.1, "enemies_on_own_layer: the player stays on the ground (y %.2f)" % p.global_position.y)


func two_attackers_max() -> void:
	var list := []
	for i in 5:
		var a := TAU * i / 5.0
		list.append(["swordsman", Vector3(sin(a), 0, cos(a)) * 3.0])
	var gs: Array = await with_enemies(list)
	var most := 0
	var starts := 0
	var was := {}
	for f in 600:
		await frames(1)
		var n := 0
		for g in gs:
			var cutting: bool = g.act.get("kind", "") == "cut"
			if cutting:
				n += 1
				if not was.get(g, false):
					starts += 1
			was[g] = cutting
		most = maxi(most, n)
	check(most <= 2, "two_attackers_max: %d attacked at once" % most)
	check(starts >= 4, "two_attackers_max: they attack (%d cuts in 10 s)" % starts)


## The player cuts g n times (square on, everyone calm before each); counts the outcomes.
func outcomes_of(g, name: String, n: int) -> Dictionary:
	var count := {}
	for i in n:
		calm(p, Vector3.ZERO)
		calm(g, Vector3(0, 0, 2.4))
		g.atk_cd = 99.0
		await frames(2)
		var c := Duel.cut(name, true)
		p.play_act(name, "cut", g, {"contact": c["reach"], "cut": c})
		var hp0: float = g.hp
		var g0: float = g.guard
		var o := "clean"
		var chose := ""
		for f in 90:
			await frames(1)
			if not p.act.get("done", false) and p.act.get("name", "") == name:
				chose = g._def
			if p.act.get("done", false) or p.act.get("name", "") != name:
				break
		await frames(2)
		if g.in_lock or not p.lock.is_empty():
			o = "blocked"       # blocked, then the blades locked
		elif g.act.get("kind", "") == "dodge":
			o = "dodged"
		elif g.act.get("kind", "") == "parry":
			o = "parried"
		elif g.guard < g0 - 0.5:
			o = "blocked"
		elif g.hp < hp0:
			o = "clean"
		else:
			o = "other"
		count[o] = count.get(o, 0) + 1
		var want: String = {"block": "blocked", "parry": "parried", "dodge": "dodged", "": "clean"}[chose]
		if want == o:
			count["kept"] = count.get("kept", 0) + 1
		else:
			print("  outcomes_of: chose '%s', got %s" % [chose, o])
	return count


## How often pick_defence chooses each defence over many rolls.
func rolled(g, c: Dictionary, n: int) -> Dictionary:
	var out := {"block": 0.0, "parry": 0.0, "dodge": 0.0, "": 0.0}
	for i in n:
		out[g.pick_defence(c)] += 1.0 / n
	return out


func enemies_block_parry_dodge() -> void:
	var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 2.4)]])
	var g = gs[0]
	g.max_hp = 9999.0
	g.hp = 9999.0
	# the odds of each choice, over many rolls, against the table
	var r := rolled(g, Duel.CUTS["C_Kesa"], 4000)
	check(absf(r["block"] - 0.6) < 0.03 and absf(r["parry"] - 0.15) < 0.03 and r["dodge"] == 0.0, "enemies_block_parry_dodge: light cut odds %s" % [r])
	r = rolled(g, Duel.CUTS["C_Heavy"], 4000)
	check(absf(r["dodge"] - 0.3) < 0.03 and absf(r["parry"] - 0.15) < 0.03, "enemies_block_parry_dodge: heavy cut odds %s" % [r])
	p.mashing_t = 99.0
	r = rolled(g, Duel.CUTS["C_Kesa"], 4000)
	p.mashing_t = 0.0
	check(absf(r["parry"] - 0.45) < 0.03, "enemies_block_parry_dodge: parry odds while mashing %s" % [r])
	# over real cuts each defence happens, at about the table's rate, and is what was chosen
	var n := 40
	var light := await outcomes_of(g, "C_Kesa", n)
	var blk := float(light.get("blocked", 0)) / n
	var par := float(light.get("parried", 0)) / n
	check(light.get("blocked", 0) > 0 and light.get("parried", 0) > 0 and light.get("clean", 0) > 0, "enemies_block_parry_dodge: light cuts are blocked, parried and land %s" % [light])
	check(absf(blk - 0.6) <= 0.2 and absf(par - 0.15) <= 0.15, "enemies_block_parry_dodge: rates block %.2f parry %.2f %s" % [blk, par, light])
	check(light.get("kept", 0) >= n - 1, "enemies_block_parry_dodge: each defence chosen is the one that happens (%d of %d)" % [light.get("kept", 0), n])
	var heavy := await outcomes_of(g, "C_Heavy", 30)
	check(heavy.get("dodged", 0) > 0, "enemies_block_parry_dodge: heavy cuts get dodged %s" % [heavy])
	check(heavy.get("kept", 0) >= 29, "enemies_block_parry_dodge: heavy: chosen defences happen (%d of 30)" % heavy.get("kept", 0))
	# a broken enemy doesn't defend
	var broken := 0
	for i in 10:
		calm(p, Vector3.ZERO)
		calm(g, Vector3(0, 0, 2.4))
		g.atk_cd = 99.0
		g.broken_t = 5.0
		await frames(2)
		var c := Duel.cut("C_Kesa", true)
		var hp0: float = g.hp
		p.play_act("C_Kesa", "cut", g, {"contact": c["reach"], "cut": c})
		for f in 60:
			await frames(1)
			if p.act.get("done", false):
				break
		if g.hp < hp0:
			broken += 1
	check(broken == 10, "enemies_block_parry_dodge: a broken enemy takes every cut (%d of 10)" % broken)


func spear_keeps_reach() -> void:
	var gs: Array = await with_enemies([["spearman", Vector3(0, 0, 3.6)]])
	var g = gs[0]
	var hits := []
	var closest := 99.0
	for f in 600:
		await frames(1)
		var d: float = flat(g.global_position - p.global_position).length()
		closest = minf(closest, d)
		if g.act.get("kind", "") == "cut" and g.act.get("done", false) and absf(g.act.t - g.act.land) < 0.02:
			hits.append(d)
	check(hits.size() >= 1, "spear_keeps_reach: the spearman attacks (%d)" % hits.size())
	var ok := true
	for d in hits:
		if absf(d - Moves.CONTACT["spear"]) > 0.2:
			ok = false
	check(ok, "spear_keeps_reach: thrusts land at %s m (want %.1f)" % [hits, Moves.CONTACT["spear"]])
	check(closest > 1.9, "spear_keeps_reach: never closer than %.2f m" % closest)


func crush_breaks_block() -> void:
	var gs: Array = await with_enemies([["samurai", Vector3(0, 0, 2.6)]])
	var g = gs[0]
	p.ctl.aim = true
	await frames(10)
	g.attack("H_Crush")
	check(g.warn() == 2, "crush_breaks_block: the crush shows the double bolt (%d)" % g.warn())
	for f in 120:
		await frames(1)
		if g.act.get("done", false):
			break
	await frames(2)
	check(p.broken_t > 0.0, "crush_breaks_block: the block breaks (broken_t %.2f)" % p.broken_t)
	p.ctl.aim = false


func crush_parryable() -> void:
	var gs: Array = await with_enemies([["samurai", Vector3(0, 0, 2.6)]])
	var g = gs[0]
	g.attack("H_Crush")
	var c: Dictionary = g.act.cut
	await until_hit(g, c, 0.12)
	await tap("aim", 2)
	await secs(0.15)
	check(g.act.get("name", "") == "H_Crush_Parried", "crush_parryable: the samurai plays %s" % g.act.get("name", ""))
	check(p.broken_t <= 0.0 and p.hp == p.max_hp, "crush_parryable: the player is unhurt")


func archer_keeps_distance_and_shoots() -> void:
	var gs: Array = await with_enemies([["archer", Vector3(0, 0, 6.0)]])
	var g = gs[0]
	var hp0: float = p.hp
	await secs(7.0)
	var d: float = flat(g.global_position - p.global_position).length()
	check(d >= 8.5, "archer_keeps_distance_and_shoots: backed off to %.1f m" % d)
	check(g.arrows_shot >= 1, "archer_keeps_distance_and_shoots: shot %d arrows" % g.arrows_shot)
	check(p.hp < hp0, "archer_keeps_distance_and_shoots: an arrow hit a player standing still")
	check(g.warn() >= 0, "archer_keeps_distance_and_shoots: warn() answers")


func arrow_blockable() -> void:
	var gs: Array = await with_enemies([["archer", Vector3(0, 0, 11.0)]])
	var g = gs[0]
	p.ctl.aim = true
	var hp0: float = p.hp
	var shot0: int = g.arrows_shot
	for f in 480:
		await frames(1)
		if g.arrows_shot > shot0 and get_nodes_in_group("projectiles").is_empty():
			break
	await frames(5)
	check(g.arrows_shot > shot0, "arrow_blockable: an arrow came")
	check(p.hp == hp0, "arrow_blockable: a block stops it (hp %.0f of %.0f)" % [p.hp, hp0])
	var cost: float = load("res://scripts/projectile.gd").ARROW["guard"]
	check(p.guard < p.max_guard and p.guard >= p.max_guard - cost - 0.01, "arrow_blockable: it costs %.0f guard (guard %.1f)" % [cost, p.guard])
	p.ctl.aim = false


func lock_rare_and_spammable() -> void:
	# forced locks: spamming wins, doing nothing loses
	for spam in [true, false]:
		var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 2.0)]])
		var g = gs[0]
		g.atk_cd = 99.0
		p.begin_lock(g)
		await frames(2)
		check(g.in_lock and p.act.get("name", "") == "Lock_Hold", "lock_rare_and_spammable: both hold (%s)" % p.act.get("name", ""))
		var gap: float = flat(g.global_position - p.global_position).length()
		await secs(0.3)
		gap = flat(g.global_position - p.global_position).length()
		check(absf(gap - Moves.LOCK_DIST) < 0.1, "lock_rare_and_spammable: they stand %.2f m apart" % gap)
		var f := 0
		while not p.lock.is_empty() and f < 360:
			if spam and f % 7 == 0:
				p.ctl.fire = true
			elif spam and f % 7 == 3:
				p.ctl.fire = false
			await frames(1)
			f += 1
		p.ctl.fire = false
		await frames(2)
		if spam:
			check(g.broken_t > 0.0 and p.broken_t <= 0.0, "lock_rare_and_spammable: 9 presses a second wins (enemy broken %.2f)" % g.broken_t)
		else:
			check(p.broken_t > 0.0 and g.broken_t <= 0.0, "lock_rare_and_spammable: no presses loses (player broken %.2f)" % p.broken_t)
		check(f < 4.2 * 60.0, "lock_rare_and_spammable: over in %.1f s" % (f / 60.0))
	# rare: right after a lock, blocked heavy cuts don't lock again
	var gs2: Array = await with_enemies([["samurai", Vector3(0, 0, 2.4)]])
	var g2 = gs2[0]
	g2.player = null      # no brain: it holds the block it is given, so every heavy cut is blocked
	var locks := 0
	for i in 12:
		calm(p, Vector3.ZERO)
		calm(g2, Vector3(0, 0, 2.4))
		g2.atk_cd = 99.0
		g2.set_block(true, "H")
		await frames(2)
		var c := Duel.cut("C_Heavy", true)
		p.play_act("C_Heavy", "cut", g2, {"contact": c["reach"], "cut": c})
		for k in 90:
			await frames(1)
			if not p.lock.is_empty():
				locks += 1
				break
			if p.act.get("done", false) or p.act.get("name", "") != "C_Heavy":
				break
		if not p.lock.is_empty():
			p.end_lock(true)
	check(locks == 0, "lock_rare_and_spammable: no lock within 25 s of the last (%d)" % locks)
	# and once the gap has passed, a blocked heavy cut sometimes does lock (samurai: 0.3)
	locks = 0
	var tries := 0
	for i in 16:
		calm(p, Vector3.ZERO)
		calm(g2, Vector3(0, 0, 2.4))
		g2.atk_cd = 99.0
		g2.set_block(true, "H")
		load("res://scripts/guard.gd").last_lock = -99.0
		await frames(2)
		var c := Duel.cut("C_Heavy", true)
		p.play_act("C_Heavy", "cut", g2, {"contact": c["reach"], "cut": c})
		for k in 90:
			await frames(1)
			if not p.lock.is_empty():
				locks += 1
				break
			if p.act.get("done", false) or p.act.get("name", "") != "C_Heavy":
				break
		if g2.blocking or not p.lock.is_empty() or g2.guard < g2.max_guard:
			tries += 1
		if not p.lock.is_empty():
			check(g2.in_lock and p.act.get("name", "") == "Lock_Hold", "lock_rare_and_spammable: a natural lock holds both")
			p.end_lock(true)
	check(locks >= 1 and locks <= 10, "lock_rare_and_spammable: %d natural locks in %d blocked heavy cuts" % [locks, tries])


func finisher_kills_broken() -> void:
	var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 2.2)]])
	var g = gs[0]
	g.atk_cd = 99.0
	p.ctl.fire = false
	await tap("finish", 1)
	check(p.act.is_empty() or not p.act.get("kind", "") == "finish", "finisher_kills_broken: no finisher on an enemy that isn't broken")
	g.break_guard()
	var falls := [0]
	g.fell.connect(func(): falls[0] += 1)
	await tap("finish", 1)
	var fin: String = p.act.get("name", "")
	check(fin in Moves.FINISHERS, "finisher_kills_broken: plays a finisher (%s)" % fin)
	if not fin in Moves.FINISHERS:
		return
	await frames(15)
	var gap: float = flat(g.global_position - p.global_position).length()
	check(absf(gap - Moves.FINISHERS[fin]["dist"]) < 0.12, "finisher_kills_broken: paired at %.2f m (want %.2f)" % [gap, Moves.FINISHERS[fin]["dist"]])
	await secs(0.8)
	check(not g.dead, "finisher_kills_broken: not dead mid-move")
	await secs(2.5)
	check(g.dead and falls[0] == 1, "finisher_kills_broken: dead at the end (%s, fell %d)" % [g.dead, falls[0]])


func target_freed_mid_cut() -> void:
	var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 2.6)], ["swordsman", Vector3(3.0, 0, 0.5)]])
	var g = gs[0]
	await tap("fire")
	await frames(4)
	g.free()
	await secs(1.0)
	check(p.act.is_empty() or p.act.get("kind", "") != "cut" or p.act.get("t", 0.0) < 0.7, "target_freed_mid_cut: the cut ends")
	await tap("fire")
	await frames(3)
	check(p.act.get("kind", "") == "cut", "target_freed_mid_cut: the player cuts again (%s)" % p.act.get("name", ""))


func death_during_lock() -> void:
	var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 2.0)]])
	var g = gs[0]
	g.atk_cd = 99.0
	p.begin_lock(g)
	await secs(0.5)
	g.die(p, "Die_Back")
	await frames(3)
	check(p.lock.is_empty(), "death_during_lock: the lock ends when the enemy dies")
	check(p.act.get("name", "") != "Lock_Hold", "death_during_lock: the player lets go (%s)" % p.act.get("name", ""))
	check(p.cam_close_t <= 0.0, "death_during_lock: the camera goes back")


## The player's cut homes on its target until it lands: a target stepping back is still met.
func cut_follows_moving_target() -> void:
	var ab: Array = await pair("ronin", "swordsman", 2.4)
	var a = ab[0]
	var b = ab[1]
	var c := Duel.cut("C_Heavy", true)
	a.play_act("C_Heavy", "cut", b, {"contact": c["reach"], "cut": c})
	var d := -1.0
	for i in 90:
		if not a.act.get("done", false):
			b.velocity = Vector3(0, 0, 1.2)
			b.move_and_slide()
		await frames(1)
		if a.act.get("done", false):
			d = dist(a, b)
			break
	check(absf(d - Moves.CONTACT["sword"]) <= 0.15, "cut_follows_moving_target: hit at %.2f m from a target stepping back" % d)


# --- Knives, blood -----------------------------------------------------------------

## Throw a knife (Q) and wait until it has flown and come to rest or gone.
func throw_knife() -> void:
	await tap("knife", 1)
	await secs(0.9)


func knife_hits_and_interrupts() -> void:
	var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 6.0)]])
	var g = gs[0]
	g.max_hp = 200.0
	g.hp = 200.0
	g.attack("C_Shomen")
	var n0: int = p.knives
	await tap("knife", 1)
	check(p.knives == n0 - 1, "knife_hits_and_interrupts: one knife thrown (%d -> %d)" % [n0, p.knives])
	await secs(0.6)
	check(is_equal_approx(g.hp, 200.0 - 35.0), "knife_hits_and_interrupts: 35 damage (hp %.0f)" % g.hp)
	check(g.act.get("kind", "") != "cut", "knife_hits_and_interrupts: the attack is stopped (%s)" % g.act.get("name", ""))


func knife_kills_archer() -> void:
	var gs: Array = await with_enemies([["archer", Vector3(0, 0, 9.0)]])
	var g = gs[0]
	g.atk_cd = 99.0
	await throw_knife()
	check(g.dead, "knife_kills_archer: one knife kills an archer (hp %.0f)" % g.hp)


func knife_count_floor() -> void:
	await with_enemies([])
	check(p.knives == 5, "knife_count_floor: start with 5 (%d)" % p.knives)
	for i in 7:
		await tap("knife", 1)
		await secs(0.75)
	check(p.knives == 0, "knife_count_floor: never below 0 (%d)" % p.knives)
	check(get_nodes_in_group("knives").size() == 5, "knife_count_floor: only 5 knives flew (%d)" % get_nodes_in_group("knives").size())


func knife_pickup() -> void:
	await with_enemies([])
	await throw_knife()
	check(p.knives == 4, "knife_pickup: thrown (%d)" % p.knives)
	var ks := get_nodes_in_group("knives")
	check(ks.size() == 1 and ks[0].stuck, "knife_pickup: it lies where it fell")
	if ks.is_empty():
		return
	var at: Vector3 = ks[0].global_position
	p.global_position = Vector3(at.x, 0, at.z) + Vector3(1.6, 0, 0)
	await frames(3)
	check(p.knives == 4, "knife_pickup: not picked up from 1.6 m")
	p.global_position = Vector3(at.x, 0, at.z) + Vector3(0.9, 0, 0)
	await frames(3)
	check(p.knives == 5 and get_nodes_in_group("knives").is_empty(), "knife_pickup: picked up within 1.2 m (%d)" % p.knives)


func pickup_after_clear() -> void:
	await with_enemies([])
	await throw_knife()
	await throw_knife()
	check(p.knives == 3, "pickup_after_clear: two thrown (%d)" % p.knives)
	load("res://scripts/projectile.gd").clear_all(world)
	await frames(2)
	check(get_nodes_in_group("knives").is_empty() and p.knives == 5, "pickup_after_clear: clearing gives the lying knives back (%d)" % p.knives)
	await throw_knife()
	var ks := get_nodes_in_group("knives")
	if ks.size() == 1:
		var at: Vector3 = ks[0].global_position
		p.global_position = Vector3(at.x, 0, at.z)
		await frames(3)
	check(p.knives == 5, "pickup_after_clear: a knife thrown after a clear can be picked up (%d)" % p.knives)


func blood_marks_capped() -> void:
	await with_enemies([])
	var Fx = load("res://scripts/fx.gd")
	Fx.clear_marks()
	for i in 60:
		Fx.blood(world, Vector3(randf_range(-3, 3), 1.3, randf_range(-3, 3)), Vector3(1, 0, 0))
	await frames(2)
	check(Fx.mark_count() <= Fx.MAX_MARKS and Fx.mark_count() >= Fx.MAX_MARKS - 2, "blood_marks_capped: %d marks (cap %d)" % [Fx.mark_count(), Fx.MAX_MARKS])
	await secs(1.2)
	var on_plate := 0
	for n in world.get_children():
		if n.is_in_group("blood_marks"):
			on_plate += 1
	check(on_plate <= Fx.MAX_MARKS, "blood_marks_capped: old marks fade and go; at most %d after the fade (%d)" % [Fx.MAX_MARKS, on_plate])
	Fx.clear_marks()
	await frames(2)
	check(Fx.mark_count() == 0, "blood_marks_capped: clear removes them")


func bow_string_follows_hand() -> void:
	var gs: Array = await with_enemies([["archer", Vector3(0, 0, 10.0)]])
	var g = gs[0]
	var s: Node3D = g.weapon.get_node("StringTop")
	var rest: Transform3D = s.transform
	var moved := 0.0
	var drew := false
	for i in 600:
		await frames(1)
		var k: String = g.act.get("kind", "")
		if k == "draw":
			drew = true
			moved = maxf(moved, s.transform.origin.distance_to(rest.origin))
		elif drew and k != "shoot":
			break
	check(drew, "bow_string_follows_hand: the archer draws")
	check(moved > 0.05, "bow_string_follows_hand: the string comes back with the hand (%.3f m)" % moved)
	await frames(2)
	check(s.transform.is_equal_approx(rest), "bow_string_follows_hand: it rests again after the loose")


## Render found: a lock (and a finisher) begun with the sword sheathed left the ronin
## pushing with empty hands.
func lock_and_finish_draw_the_sword() -> void:
	var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 2.0)]])
	var g = gs[0]
	g.atk_cd = 99.0
	p.set_drawn(false)
	p.begin_lock(g)
	await frames(2)
	check(p.drawn, "lock_and_finish_draw_the_sword: a lock puts the sword in hand")
	p.end_lock(true)
	await secs(1.0)
	gs = await with_enemies([["swordsman", Vector3(0, 0, 2.2)]])
	g = gs[0]
	g.atk_cd = 99.0
	g.break_guard()
	p.set_drawn(false)
	await tap("finish", 1)
	check(p.act.get("kind", "") == "finish", "lock_and_finish_draw_the_sword: the finisher starts (%s)" % p.act.get("name", ""))
	check(p.drawn, "lock_and_finish_draw_the_sword: a finisher puts the sword in hand")


## The angle between where the camera looks (flat) and the line from the player to g.
func cam_angle_to_pair(g: Node3D) -> float:
	var f: Vector3 = -p.cam.global_transform.basis.z
	f.y = 0.0
	var to: Vector3 = flat(g.global_position - p.global_position)
	return f.normalized().angle_to(to.normalized())


## Render found: in a lock the camera sat behind the player, whose back hid the crossed
## blades and the enemy. It swings round to look across the two.
func lock_camera_side_on() -> void:
	var gs: Array = await with_enemies([["samurai", Vector3(0, 0, 2.0)]])
	var g = gs[0]
	g.atk_cd = 99.0
	await secs(0.3)
	check(cam_angle_to_pair(g) < 0.4, "lock_camera_side_on: behind the player before (%.2f)" % cam_angle_to_pair(g))
	p.begin_lock(g)
	await secs(1.0)
	var a := cam_angle_to_pair(g)
	check(a > 0.9 and a < 1.6, "lock_camera_side_on: side on in the lock (%.2f rad)" % a)
	p.end_lock(true)


func finisher_camera_side_on() -> void:
	var gs: Array = await with_enemies([["swordsman", Vector3(0, 0, 2.2)]])
	var g = gs[0]
	g.atk_cd = 99.0
	g.break_guard()
	await tap("finish", 1)
	await secs(0.6)
	var a := cam_angle_to_pair(g)
	check(p.act.get("kind", "") == "finish" and a > 0.9 and a < 1.6, "finisher_camera_side_on: side on in the finisher (%.2f rad)" % a)


func blade_of(a) -> Array:
	return [a.weapon.find_child("Base", true, false).global_position, a.weapon.find_child("Tip", true, false).global_position]


## The clash comes as the blades are seen to meet, not while the blade is still in the air: in the
## frame drawn as a blocked cut lands, its blade is close to the block (the body is drawn a frame
## behind the fight's clock, and an overhead cut swings 30-40 cm a frame as it comes down).
func blades_meet_when_a_cut_lands() -> void:
	for n in ["C_Shomen", "C_Heavy", "C_Kesa", "C_Kiriage", "C_Tsuki", "C_Draw"]:
		var ab := await pair("ronin", "swordsman", 2.4)
		var a = ab[0]
		var b = ab[1]
		var c := Duel.cut(n, true)
		b.set_block(true, c["zone"])
		await frames(20)
		a.play_act(n, "cut", b, {"contact": c["reach"], "cut": c})
		var gap := -1.0
		for i in 90:
			# at the start of a frame's physics the pose is the last one drawn, and done says
			# whether the cut landed in that frame
			await physics_frame
			if a.act.get("name", "") != n or a.act.get("done", false):
				var ps := Geometry3D.get_closest_points_between_segments(blade_of(a)[0], blade_of(a)[1], blade_of(b)[0], blade_of(b)[1])
				gap = ps[0].distance_to(ps[1])
				break
		var most := 0.15 if Moves.CUTS[n]["zone"] == "H" else 0.26
		check(gap >= 0.0 and gap < most, "%s: blades %.2f m apart as it lands on the block (under %.2f)" % [n, gap, most])
