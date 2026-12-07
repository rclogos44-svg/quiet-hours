extends SceneTree
## Saved combat playtest, run in the brawl arena:
## godot --headless --fixed-fps 60 -s tests/combat.gd
## Prints only problems and a one-line summary. Every bug found gets a check here.

var main: Node
var G: Node
var p: Player
var fails: Array[String] = []
var passes := 0
var notes: Array[String] = []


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
	await frames(int(s * 60))


func reset_ctl() -> void:
	p.ctl = {"move": Vector2.ZERO, "sprint": false, "walk": false, "crouch": false, "aim": false, "fire": false,
		"reload": false, "interact": false, "takedown": false, "weapon": "", "block": false, "counter": false, "dodge": false}


func tap(key: String) -> void:
	p.ctl[key] = true
	await frames(1)
	p.ctl[key] = false


func put(a: Node3D, pos: Vector3, look_at := Vector3.INF) -> void:
	# a move under way would carry them back to where it started
	if a is Player:
		a.act = {}
		a.anim.stop_full(0.0)
	if a is Guard:
		a._motion = {}
	a.global_position = pos
	a.velocity = Vector3.ZERO
	if look_at != Vector3.INF:
		var d := look_at - pos
		a.rotation.y = atan2(-d.x, -d.z)


func thugs() -> Array:
	return get_nodes_in_group("guards")


## Remove every fighter, then add exactly the ones a test needs, frozen until it lets them go.
func only(positions: Array) -> Array:
	for g in thugs():
		g.remove_from_group("guards")
		g.queue_free()
	await frames(2)
	var out := []
	for pos in positions:
		var g := Guard.new()
		main.add_child(g)
		g.global_position = pos
		g.setup(main.level, p, {"pts": [pos], "body": "Male", "outfit": "contractor", "brawl": true}, 0)
		g.max_hp = 60.0
		g.hp = 60.0
		g.punch_cd = 99.0
		g.stagger_t = 99.0
		out.append(g)
	await frames(3)
	return out


func flat_dist(a: Node3D, b: Node3D) -> float:
	var d := a.global_position - b.global_position
	return Vector2(d.x, d.z).length()


func wait_act_done(limit := 4.0) -> void:
	var t := 0.0
	while not p.act.is_empty() and t < limit:
		await frames(1)
		t += 1.0 / 60.0


func _run() -> void:
	await process_frame
	seed(20261207)
	G = root.get_node("Game")
	G.test_mode = true
	G.data = {"points": 1, "perks": [], "notoriety": 0, "runs": 0, "best": "", "brawl_best": 0}
	var main_script: GDScript = load("res://scripts/main.gd")
	main_script.mode = "brawl"
	var scn: PackedScene = load("res://scenes/main.tscn")
	main = scn.instantiate()
	root.add_child(main)
	current_scene = main
	await frames(5)
	main.start_brawl()
	main.auto_waves = false
	p = main.player
	p.scripted = true
	reset_ctl()
	await frames(10)

	# --- the moves themselves: every custom animation is there and no joint goes through the floor
	var lib := CharBuilder.anim_lib()
	var moves := Moves.all()
	var low_name := ""
	var low := 9.0
	var torso := ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head"]
	for n in moves:
		check(lib.has_animation(n), "the move %s is baked into the library" % n)
		var md: Dictionary = moves[n]
		var t := 0.0
		while t <= md.len + 0.001:
			var O: Array = PoseAnim.solve(PoseAnim.pose_at(md, t)).global_O
			for i in O.size():
				var y: float = (O[i] as Vector3).y
				var bn: String = PoseAnim._names[i]
				var floor_y := 0.07 if bn in torso else -0.01
				if y - floor_y < low:
					low = y - floor_y
					low_name = "%s %s at %.2f s (%.2f m)" % [n, bn, t, y]
			t += 1.0 / 15.0
	check(low >= 0.0, "no joint of any move goes through the floor (lowest: %s)" % low_name)
	check(lib.get_animation("Fight_Idle").loop_mode == Animation.LOOP_LINEAR, "the fight stance loops")

	# --- the arena
	var lvl: Level = main.level
	check(Level.arena and lvl.rain == null, "brawl builds the bare arena, no rain")
	var space := lvl.get_world_3d().direct_space_state
	check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 1, 0), Vector3(0, -1, 0))).is_empty(), "the plate has a floor to stand on")
	check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 1, 0), Vector3(30, 1, 0), 1)).is_empty(), "walls keep everyone on the plate")
	check(main.wave == 1 and thugs().size() == 2, "wave 1 sends 2 fighters (got %d)" % thugs().size())
	var armed := false
	for g in thugs():
		armed = armed or g.gun.visible or not g.brawl
	check(not armed, "arena fighters are unarmed")
	p.ctl.weapon = "pistol"
	await frames(2)
	p.ctl.weapon = ""
	check(p.weapon == "fists", "no pistol in the arena")
	var d0 := flat_dist(p, thugs()[0])
	await secs(2.0)
	check(flat_dist(p, thugs()[0]) < d0 - 2.0, "fighters close in on you")

	# --- only a couple swing at once, even in a crowd
	var crowd := await only([Vector3(2, 0, 4), Vector3(-2, 0, 4), Vector3(0, 0, 10), Vector3(2, 0, 10), Vector3(-2, 0, 10), Vector3(0, 0, 3)])
	for g in crowd:
		g.stagger_t = 0.0
		g.punch_cd = 0.0
	put(p, Vector3(0, 0, 7))
	p.hp = 9999.0
	p.max_hp = 9999.0
	var most := 0
	var swings0 := 0
	var t_crowd := 0.0
	while t_crowd < 8.0:
		var n_sw := 0
		for g in crowd:
			if g.swing_t >= 0.0:
				n_sw += 1
				if g.swing_t == 0.0:
					swings0 += 1
		most = maxi(most, n_sw)
		await frames(1)
		t_crowd += 1.0 / 60.0
	check(most <= 2, "never more than 2 swing at once (most %d)" % most)
	check(swings0 >= 4, "a crowd keeps attacking (%d swings in 8 s)" % swings0)
	notes.append("crowd of 6: %d swings in 8 s, at most %d at once" % [swings0, most])
	p.max_hp = 100.0
	p.hp = 100.0

	# --- strikes go where you push and close the gap
	var two := await only([Vector3(3.2, 0, 0), Vector3(-3.2, 0, 0)])
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	p.cam_yaw = 0.0
	p.ctl.move = Vector2(1, 0)
	check(p._pick_target() == two[0], "pushing right picks the fighter on the right")
	p.ctl.move = Vector2(-1, 0)
	check(p._pick_target() == two[1], "pushing left picks the fighter on the left")
	p.ctl.move = Vector2.ZERO
	var one: Array = await only([Vector3(0, 0, -3.5)])
	var g1: Guard = one[0]
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	p.cam_yaw = 0.0
	put(g1, Vector3(0, 0, -3.5), Vector3(0, 0, 0))
	var hp0: float = g1.hp
	await tap("fire")
	var t_hit := 0.0
	while not p.act.get("done", true) and t_hit < 1.0:
		await frames(1)
		t_hit += 1.0 / 60.0
	# measured to where they stood: a heavy blow then shoves them back
	var gap := Vector2(p.global_position.x, p.global_position.z + 3.5).length()
	check(gap > 0.7 and gap < 1.4, "a strike lunges in to arm's length (%.2f m)" % gap)
	check(g1.hp < hp0, "the strike lands from 3.5 m")
	check(p.combo_hits == 1, "a landed strike counts in the combo")
	await wait_act_done()

	# --- a chain builds the combo, the combo opens a takedown
	g1.hp = 500.0
	g1.max_hp = 500.0
	var names := {}
	for i in 6:
		await tap("fire")
		names[p.act.get("name", "")] = true
		await secs(0.4)
	check(p.combo_hits >= 5, "six presses in a row build a combo (got %d)" % p.combo_hits)
	check(names.size() >= 4, "the chain mixes moves (%s)" % ", ".join(names.keys()))
	await wait_act_done()
	check(p.combo_ready(), "a 5-hit combo opens a takedown")
	g1.stagger_t = 0.0
	g1.dazed_t = 0.0
	g1.hp = 60.0
	put(g1, g1.global_position, p.global_position)
	await frames(2)
	check(p.target_guard == g1 and p.takedown_kind == "front", "the combo takedown is offered (%s)" % p.takedown_kind)
	check(p.prompt == "F  Knockout", "the prompt names the knockout (%s)" % p.prompt)
	await tap("takedown")
	check(p.act.get("name", "") == "T_KOPunch", "F with a combo throws the knockout punch")
	await secs(0.7)
	check(g1.is_down, "the knockout punch drops them")
	check(not p.combo_ready(), "the takedown spends the combo")
	await wait_act_done()
	await secs(2.6)
	check(p.combo_hits == 0, "the combo runs out after 2.5 s without a hit")

	# --- reading a swing: counter, block, dodge, or eat it
	one = await only([Vector3(0, 0, -1.5)])
	var gs: Guard = one[0]
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	put(gs, Vector3(0, 0, -1.5), Vector3(0, 0, 0))
	gs.stagger_t = 0.0
	gs.punch_cd = 99.0
	gs._start_attack("E_Swing")
	await secs(0.3)
	check(gs.counterable(), "a wind-up opens the counter window (bolt shows)")
	var php := p.hp
	await tap("counter")
	check(p.act.get("kind", "") == "counter" and gs.swing_t < 0.0, "RMB in the window counters and stops the swing")
	await secs(0.5)
	check(gs.hp < 60.0, "the counter hits back")
	await secs(0.8)
	check(p.hp >= php, "a countered swing does no damage")
	await wait_act_done()

	put(gs, Vector3(0, 0, -1.5), Vector3(0, 0, 0))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	gs.stagger_t = 0.0
	gs.hp = 60.0
	p.hp = 100.0
	p.combo_hits = 3
	p.combo_clock = 2.0
	gs._start_attack("E_Swing")
	await secs(1.0)
	check(p.hp < 100.0 and p.hp > 80.0, "an unread swing lands (hp %.0f)" % p.hp)
	check(p.combo_hits == 0, "getting hit breaks the combo")

	p.hp = 100.0
	gs.stagger_t = 0.0
	put(gs, Vector3(0, 0, -1.5), Vector3(0, 0, 0))
	p.ctl.aim = true
	await frames(2)
	gs._start_attack("E_Swing")
	await secs(1.0)
	p.ctl.aim = false
	check(p.hp >= 96.0 and p.hp < 100.0, "holding RMB blocks most of a swing (hp %.0f)" % p.hp)

	p.hp = 100.0
	gs.stagger_t = 0.0
	put(gs, Vector3(0, 0, -1.5), Vector3(0, 0, 0))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	gs._start_attack("E_Swing")
	await secs(0.45)
	var pos0 := p.global_position
	p.ctl.move = Vector2(1, 0)
	await tap("dodge")
	p.ctl.move = Vector2.ZERO
	check(p.act.get("kind", "") == "dodge", "Space dodges")
	await secs(0.8)
	check(p.hp >= 100.0, "a dodge gets out of the swing")
	var rolled := p.global_position.distance_to(pos0)
	check(rolled > 2.2 and rolled < 3.6, "the dodge covers about 3 m (%.2f)" % rolled)
	await wait_act_done()

	# --- takedowns from behind alternate: body slam, then backbreaker
	for key in ["slam", "backbreaker"]:
		one = await only([Vector3(0, 0, -3)])
		var gb: Guard = one[0]
		put(gb, Vector3(0, 0, -3), Vector3(0, 0, -8))
		put(p, Vector3(0.3, 0, -1.4), Vector3(0, 0, -3))
		await frames(2)
		p.target_guard = p._takedown_target()
		check(p.target_guard == gb and p.takedown_kind == "behind", "%s: offered from behind (%s)" % [key, p.takedown_kind])
		var root0 := gb.global_position
		await tap("takedown")
		var want: String = Player.TAKEDOWNS[key].anim
		check(p.act.get("name", "") == want, "%s: F from behind plays %s (got %s)" % [key, want, p.act.get("name", "")])
		await frames(2)
		check(gb.is_down and not gb.dead, "%s: the victim is out, not dead" % key)
		await secs(0.4)
		var lead := p.global_position.distance_to(gb.global_position)
		check(lead < 0.1, "%s: victim and attacker share one root while paired (%.2f m)" % [key, lead])
		await wait_act_done()
		await secs(0.3)
		var bp := gb.body_pos()
		var ahead := (bp - p.global_position)
		check(ahead.length() > 0.6 and ahead.length() < 1.6, "%s: the body ends up on the ground in front (%.2f m)" % [key, ahead.length()])
		check(p.global_position.distance_to(root0 + Vector3(0, 0, 1)) < 1.5, "%s: the attacker stays put" % key)
		var pel := gb.skel.global_transform * gb.skel.get_bone_global_pose(1).origin
		check(pel.y < 0.35, "%s: the body lies on the ground (pelvis %.2f m)" % [key, pel.y])

	# --- sprinting into someone: flying kick, then superman punch
	for key in ["flykick", "superman"]:
		one = await only([Vector3(0, 0, -6)])
		var gk: Guard = one[0]
		gk.stagger_t = 0.0
		gk.punch_cd = 99.0
		put(p, Vector3(0, 0, 4), Vector3(0, 0, -6))
		p.cam_yaw = 0.0
		p.ctl.move = Vector2(0, 1)
		p.ctl.sprint = true
		var t_run := 0.0
		while t_run < 3.0 and p.takedown_kind != "air":
			await frames(1)
			t_run += 1.0 / 60.0
		check(p.takedown_kind == "air", "%s: sprinting at a fighter offers the flying takedown" % key)
		var want_prompt := "F  Flying kick" if key == "flykick" else "F  Superman punch"
		check(p.prompt == want_prompt, "%s: prompt says %s (got %s)" % [key, want_prompt, p.prompt])
		await tap("takedown")
		p.ctl.move = Vector2.ZERO
		p.ctl.sprint = false
		check(p.act.get("name", "") == Player.TAKEDOWNS[key].anim, "%s: plays %s" % [key, Player.TAKEDOWNS[key].anim])
		await secs(0.7)
		check(gk.is_down, "%s: knocks them out" % key)
		await wait_act_done()

	# --- pistol whip: a takedown with the gun out (allowed outside the arena)
	p.no_guns = false
	p.ctl.weapon = "pistol"
	await frames(2)
	p.ctl.weapon = ""
	one = await only([Vector3(0, 0, -1.8)])
	var gw: Guard = one[0]
	put(gw, Vector3(0, 0, -1.8), Vector3(0, 0, -8))
	put(p, Vector3(0, 0, -0.4), Vector3(0, 0, -5))
	await frames(2)
	p.target_guard = p._takedown_target()
	check(p.takedown_kind == "whip", "with the pistol out the takedown is a pistol whip (%s)" % p.takedown_kind)
	await frames(1)
	check(p.prompt == "F  Pistol whip", "prompt says pistol whip (%s)" % p.prompt)
	await tap("takedown")
	check(p.act.get("name", "") == "T_PistolWhip", "F plays the pistol whip")
	await secs(0.7)
	check(gw.is_down and not gw.dead, "the pistol whip knocks out, like a standard takedown")
	await wait_act_done()
	p.ctl.weapon = "fists"
	await frames(2)
	p.ctl.weapon = ""
	p.no_guns = true

	# --- footwork: the loops step and drag without the planted foot sliding
	var dirs := {"Fight_Fwd": Vector3(0, 0, 1), "Fight_Back": Vector3(0, 0, -1), "Fight_Left": Vector3(1, 0, 0), "Fight_Right": Vector3(-1, 0, 0)}
	for fw in dirs:
		var dir: Vector3 = dirs[fw]
		var md: Dictionary = moves[fw]
		check(lib.get_animation(fw).loop_mode == Animation.LOOP_LINEAR, "%s loops" % fw)
		var slide := 0.0
		var lifted := {"foot_l": false, "foot_r": false}
		for f in ["foot_l", "foot_r"]:
			var anchor := Vector3.INF
			var t := 0.0
			while t <= md.len:
				var at: Vector3 = PoseAnim.pose_at(md, t).ik[f]
				var world := at + dir * Moves.SHUFFLE_SPEED * t
				if at.y <= Moves.STANCE.ik[f].y + 0.004:
					if anchor == Vector3.INF:
						anchor = world
					slide = maxf(slide, Vector2(world.x - anchor.x, world.z - anchor.z).length())
				else:
					lifted[f] = true
					anchor = Vector3.INF
				t += 1.0 / 60.0
		check(slide < 0.03, "%s: a planted foot stays put (slides %.3f m)" % [fw, slide])
		check(lifted.foot_l and lifted.foot_r, "%s: both feet step" % fw)
	# every strike and reaction starts from the stance and comes back to it
	for mv in ["F_Jab", "F_Cross", "F_HookL", "F_Uppercut", "R_Face", "R_HeadL", "R_HeadR", "R_Body", "R_Stagger", "R_Uppercut", "E_Jab"]:
		var md: Dictionary = moves[mv]
		var a0: Dictionary = PoseAnim.pose_at(md, 0.0)
		var a1: Dictionary = PoseAnim.pose_at(md, md.len)
		var off := 0.0
		for limb in ["hand_l", "hand_r", "foot_l", "foot_r"]:
			off = maxf(off, (a0.ik[limb] as Vector3).distance_to(Moves.STANCE.ik[limb]))
			off = maxf(off, (a1.ik[limb] as Vector3).distance_to(Moves.STANCE.ik[limb]))
		check(off < 0.005, "%s starts and ends in the stance (%.3f m off)" % [mv, off])

	# --- squared up: you face the one you fight and step around them, so do they
	one = await only([Vector3(0, 0, -3)])
	var gf: Guard = one[0]
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	p.cam_yaw = 0.0
	p.ctl.move = Vector2(1, 0)
	await secs(1.0)
	var to_f := gf.global_position - p.global_position
	to_f.y = 0
	check(p.footwork and p.lock_guard == gf, "with a fighter close you square up to them")
	check(p.forward().dot(to_f.normalized()) > 0.95, "strafing keeps you facing them")
	var lat: Vector2 = p.anim.get("parameters/a_Fight/blend_position")
	check(lat.x > 0.6 and lat.x > absf(lat.y) * 1.5, "moving sideways plays the side step (blend %.2f, %.2f)" % [lat.x, lat.y])
	check(p.anim.get("parameters/loco/current_state") == "Fight", "the fight footwork is playing")
	p.ctl.move = Vector2.ZERO
	gf.stagger_t = 0.0
	put(gf, Vector3(0, 0, -3), p.global_position)
	await secs(1.5)
	var gb2: Vector2 = gf.anim.get("parameters/a_Fight/blend_position")
	check(gf.anim.get("parameters/loco/current_state") == "Fight" and absf(gb2.x) > 0.5, "circling fighters side-step around you (blend %.2f, %.2f)" % [gb2.x, gb2.y])
	gf.stagger_t = 99.0

	# --- a blow moves the one it lands on: a reaction that fits it and a push, never a jump
	gf.hp = 500.0
	gf.max_hp = 500.0
	for blow in [["F_Jab", "R_Face", 0.1, 0.45], ["F_FrontKick", "R_Body", 0.3, 0.9]]:
		put(gf, Vector3(0, 0, -1.0), Vector3(0, 0, 5))
		put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
		gf._clean_hits.clear()
		var at0 := gf.global_position
		p._begin(blow[0], "strike", gf, 0.12 if blow[0] == "F_Jab" else 0.32, 0.6, 0.95 if blow[0] == "F_Jab" else 1.1)
		p.act.dmg = 10.0
		p.act.heavy = blow[0] != "F_Jab"
		p.act.react = blow[1]
		var jump := 0.0
		var last := gf.global_position
		var saw := ""
		var hit_seen := false
		for i in 90:
			await frames(1)
			jump = maxf(jump, gf.global_position.distance_to(last))
			last = gf.global_position
			if gf.anim.playing() != "" and saw == "":
				saw = gf.anim.playing()
			hit_seen = hit_seen or not gf._motion.is_empty()
			if hit_seen and gf._motion.is_empty():
				break
		var pushed := Vector2(gf.global_position.x - at0.x, gf.global_position.z - at0.z).length()
		check(saw == blow[1], "%s: they react with %s (%s)" % [blow[0], blow[1], saw])
		check(pushed > blow[2] and pushed < blow[3], "%s: the blow pushes them back (%.2f m)" % [blow[0], pushed])
		check(jump < 0.1, "%s: no jump in their position (%.3f m in a frame)" % [blow[0], jump])
		await wait_act_done()

	# --- a chain flows: no pop in the hands from one blow to the next
	put(gf, Vector3(0, 0, -1.6), Vector3(0, 0, 5))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	gf.guard_t = 0.0
	var hb := p.skel.find_bone("hand_l")
	var prev := Vector3.INF
	var pop := 0.0
	var pop_at := ""
	await secs(0.5)
	for i in 4:
		p.ctl.fire = true
		for k in 15:
			await frames(1)
			p.ctl.fire = false
			# in the skeleton's own frame: turning toward the target is steering, not a pop
			var hp3: Vector3 = p.skel.get_bone_global_pose(hb).origin
			if prev != Vector3.INF and hp3.distance_to(prev) > pop:
				pop = hp3.distance_to(prev)
				pop_at = "strike %d frame %d %s t=%.2f" % [i, k, p.act.get("name", "-"), p.act.get("t", -1.0)]
			prev = hp3
	notes.append("biggest hand step in a chain: %.3f m (%s)" % [pop, pop_at])
	check(pop < 0.13, "a chain flows without a pop in the hands (%.3f m in a frame)" % pop)
	await wait_act_done()

	# --- spam does not win: they cover up, punch back, and mashing throws you off
	put(gf, Vector3(0, 0, -1.4), Vector3(0, 0, 5))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	gf._clean_hits.clear()
	gf.guard_t = 0.0
	for i in 3:
		gf.take_punch(5.0, p, false, "R_Face")
		await frames(2)
	check(gf.guard_t > 0.0, "three clean light blows and they cover up")
	var hpg := gf.hp
	var clean := gf.take_punch(10.0, p, false, "R_Face")
	check(not clean and hpg - gf.hp <= 2.01, "a light blow on the cover is blocked (%.1f taken)" % (hpg - gf.hp))
	gf.stagger_t = 0.0
	gf.punch_cd = 99.0
	put(gf, Vector3(0, 0, -1.4), Vector3(0, 0, 5))
	var riposte := false
	for i in 60:
		await frames(1)
		riposte = riposte or gf.atk == "E_Jab"
	check(riposte, "after blocking they punch straight back")
	await secs(1.0)
	await wait_act_done()
	put(gf, Vector3(0, 0, -1.4), Vector3(0, 0, 5))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	gf.guard_t = 1.0
	gf.take_punch(10.0, p, true, "R_Uppercut")
	check(gf.guard_t <= 0.0 and gf.dazed_t > 0.0, "a heavy blow breaks the cover and rocks them")
	await frames(2)
	p.target_guard = p._takedown_target()
	check(p.takedown_kind == "front", "a rocked fighter can be knocked out (%s)" % p.takedown_kind)
	await secs(1.5)

	# a light blow does not stop a swing that is already coming
	put(gf, Vector3(0, 0, -1.4), Vector3(0, 0, 5))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	p.hp = 100.0
	gf.stagger_t = 0.0
	gf.guard_t = 0.0
	gf._clean_hits.clear()
	gf._start_attack("E_Swing")
	await secs(0.66)
	gf.take_punch(5.0, p, false, "R_Face")
	check(gf.swing_t >= 0.0, "a committed swing carries through a jab")
	await secs(0.3)
	check(p.hp < 100.0, "and it still lands")
	check(p.act.get("kind", "") == "hurt" and p.act.get("name", "") == "R_Stagger", "a haymaker staggers you (%s)" % p.act.get("name", ""))
	var pp0 := p.global_position
	await wait_act_done()
	var pback := Vector2(p.global_position.x - pp0.x, p.global_position.z - pp0.z).length()
	check(pback > 0.15 and pback < 0.8, "the blow pushes you back (%.2f m)" % pback)
	gf.stagger_t = 99.0
	gf.punch_cd = 99.0

	# mashing: presses far faster than the blows lose the rhythm
	put(gf, Vector3(0, 0, -1.4), Vector3(0, 0, 5))
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	p.hp = 100.0
	var f0 := p.fumbles
	for i in 8:
		await tap("fire")
		await frames(3)
	await wait_act_done()
	check(p.fumbles > f0, "mashing fumbles the chain")
	check(p.combo_hits == 0, "a fumble loses the combo")
	put(gf, Vector3(0, 0, -1.4), Vector3(0, 0, 5))
	f0 = p.fumbles
	for i in 5:
		await tap("fire")
		await secs(0.3)
	check(p.fumbles == f0, "pressing in time with the blows never fumbles")
	await wait_act_done()

	# --- a crowd is a real threat: from wave 3 three can come at once, and they land
	var crowd2 := await only([Vector3(2, 0, -3), Vector3(-2, 0, -3), Vector3(0, 0, 3), Vector3(3, 0, 1)])
	Guard.max_attackers = 3
	for g in crowd2:
		g.stagger_t = 0.0
		g.punch_cd = 0.0
	put(p, Vector3(0, 0, 0))
	p.hp = 9999.0
	p.max_hp = 9999.0
	var most3 := 0
	var n_hits := 0
	var hp_last := p.hp
	var t3 := 0.0
	while t3 < 8.0:
		var n_sw := 0
		for g in crowd2:
			if g.swing_t >= 0.0:
				n_sw += 1
		most3 = maxi(most3, n_sw)
		if p.hp < hp_last:
			n_hits += 1
		hp_last = p.hp
		await frames(1)
		t3 += 1.0 / 60.0
	check(most3 == 3, "three can attack at once in later waves (most %d)" % most3)
	check(n_hits >= 6, "standing still in a crowd gets you hit often (%d hits in 8 s)" % n_hits)
	notes.append("crowd of 4, 3 at once: %d hits on an idle player in 8 s" % n_hits)
	Guard.max_attackers = 2
	p.max_hp = 100.0
	p.hp = 100.0

	# bug (browser playtest): a fighter circling behind you stood in the camera and filled the screen
	var cam_g: Array = await only([Vector3(0, 0, 0)])
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	p.cam_yaw = 0.0
	await frames(5)
	var cpos := p.cam.global_position
	put(cam_g[0], Vector3(cpos.x, 0, cpos.z), p.global_position)
	cam_g[0].stagger_t = 0.0
	cam_g[0].punch_cd = 99.0
	await secs(1.5)
	var cd2 := Vector2(cam_g[0].global_position.x - p.cam.global_position.x, cam_g[0].global_position.z - p.cam.global_position.z).length()
	check(cd2 > 1.2, "fighters keep out of the camera's spot (%.2f m from it)" % cd2)

	# --- the gun: the body turns to the aim before a shot, so it never fires the other way
	put(p, Vector3(0, 0, 0), Vector3(0, 0, 5))
	p.no_guns = false
	p.ctl.weapon = "pistol"
	await frames(2)
	p.ctl.weapon = ""
	await only([Vector3(30, 0, 30)])
	put(p, Vector3(0, 0, 0), Vector3(0, 0, 5))
	p.cam_yaw = 0.0
	p.mag = 12
	var shots0: int = p.stats.shots
	await tap("fire")
	var tw := 0.0
	while p.stats.shots == shots0 and tw < 0.5:
		await frames(1)
		tw += 1.0 / 60.0
	check(p.stats.shots == shots0 + 1, "a hip shot goes off (after %.2f s)" % tw)
	check(p.last_shot_facing > 0.93, "the body faced the shot when it went off (%.2f)" % p.last_shot_facing)
	await secs(0.4)
	check(p.forward().dot(Vector3(0, 0, -1)) > 0.95, "and keeps facing where it shot")
	p.ctl.weapon = "fists"
	await frames(2)
	p.ctl.weapon = ""
	p.no_guns = true

	# --- crouching moves at a fair pace now
	put(p, Vector3(0, 0, 0), Vector3(0, 0, -5))
	p.ctl.crouch = true
	await frames(1)
	p.ctl.crouch = false
	p.ctl.move = Vector2(0, 1)
	await secs(0.6)
	var c0 := p.global_position
	await secs(1.0)
	p.ctl.move = Vector2.ZERO
	var cspeed := Vector2(p.global_position.x - c0.x, p.global_position.z - c0.z).length()
	check(p.crouched and cspeed > 2.1 and cspeed < 2.7, "crouched you move at about 2.4 m/s (%.2f)" % cspeed)
	p.ctl.crouch = true
	await frames(1)
	p.ctl.crouch = false

	# --- waves: clear one and the next comes, bigger, and the bodies are cleared
	for g in thugs():
		g.queue_free()
		g.remove_from_group("guards")
	await frames(2)
	main.wave = 1
	main.auto_waves = true
	main.next_wave()
	await frames(3)
	for g in thugs():
		g._knock_out(false)
	var w0: int = main.wave
	await secs(3.0)
	check(main.wave == w0 + 1, "a cleared wave brings the next (wave %d)" % main.wave)
	check(thugs().size() == mini(main.wave + 1, 7), "the next wave is bigger (%d fighters)" % thugs().size())
	var any_down := false
	for g in thugs():
		any_down = any_down or g.is_down
	check(not any_down, "the last wave's bodies are cleared away")
	var nearest := 99.0
	for g in thugs():
		nearest = minf(nearest, flat_dist(p, g))
	# bug: a fighter could spawn right beside the player and the camera
	check(nearest > 7.0, "a new wave spawns away from you (nearest %.1f m)" % nearest)
	main.next_wave()
	main.next_wave()
	check(Guard.max_attackers == 3, "from wave 3 up to three attack at once")

	# --- going down in the arena ends the run with a score
	p.invuln = 0.0
	p.take_hit(500.0, p.global_position + Vector3(0, 0, -1), true)
	check(p.is_down, "enough damage puts you down")
	await secs(2.6)
	check(main.done and main.menu != null, "the arena shows the result")
	check(int(G.data.brawl_best) == main.wave, "the best wave is kept (%d)" % int(G.data.brawl_best))

	main_script.mode = "job"
	print("notes: ", "; ".join(notes))
	print("%s  %d passed, %d failed" % ["PASS" if fails.is_empty() else "FAIL", passes, fails.size()])
	quit(0 if fails.is_empty() else 1)
