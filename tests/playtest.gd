extends SceneTree
## Saved playtest. Run: godot --headless --fixed-fps 60 -s tests/playtest.gd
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


func guard(n: String) -> Guard:
	return main.get_node("Guard_" + n)


func put(a: Node3D, pos: Vector3, look_at := Vector3.INF) -> void:
	a.global_position = pos
	a.velocity = Vector3.ZERO
	if look_at != Vector3.INF:
		var d := look_at - pos
		a.rotation.y = atan2(-d.x, -d.z)


func calm_all() -> void:
	for g in get_nodes_in_group("guards"):
		if g.is_down:
			continue
		g.meter = 0.0
		g.heightened = 0.0
		g.state = Guard.PATROL
		g.found_bodies.clear()
		g.stagger_t = 0.0
		g.lost_t = 0.0


## Park every guard far away so a test sees only the guards it uses.
func park_others(keep: Array) -> void:
	var i := 0
	for g in get_nodes_in_group("guards"):
		if g in keep or g.is_down:
			continue
		g.global_position = Vector3(40, 0, 28 - i * 1.2)
		g.pts = [g.global_position]
		g.post = true
		i += 1


func _run() -> void:
	await process_frame
	seed(20261207)  # repeatable runs
	G = root.get_node("Game")
	G.test_mode = true
	G.data = {"points": 1, "perks": [], "notoriety": 0, "runs": 0, "best": ""}
	var scn: PackedScene = load("res://scenes/main.tscn")
	main = scn.instantiate()
	root.add_child(main)
	current_scene = main
	await frames(5)
	main.start_mission()
	p = main.player
	p.scripted = true
	reset_ctl()
	await frames(10)
	var map := p.get_world_3d().navigation_map
	var lvl: Level = main.level

	# --- animation actually drives the skeleton (bug: transitions started with no input -> T-pose)
	var ub := p.skel.find_bone("upperarm_l")
	var posed := not p.skel.get_bone_pose_rotation(ub).is_equal_approx(p.skel.get_bone_rest(ub).basis.get_rotation_quaternion())
	check(posed, "the player is animated, not in a T-pose")
	var gq: Guard = get_nodes_in_group("guards")[0]
	var ugb := gq.skel.find_bone("upperarm_l")
	check(not gq.skel.get_bone_pose_rotation(ugb).is_equal_approx(gq.skel.get_bone_rest(ugb).basis.get_rotation_quaternion()), "guards are animated, not in a T-pose")

	# --- world and navigation
	var polys := lvl.nav.navigation_mesh.get_polygon_count()
	check(polys > 50, "navmesh baked (%d polygons)" % polys)
	var reach := func(a: Vector3, b: Vector3) -> bool:
		var path := NavigationServer3D.map_get_path(map, a, b, true)
		return path.size() > 0 and path[path.size() - 1].distance_to(b) < 1.2
	check(reach.call(lvl.player_start, lvl.objective_pos * Vector3(1, 0, 1) + Vector3(-1.0, 0, 0.6)), "office desk reachable on foot from the start")
	check(reach.call(lvl.player_start, lvl.exit_pos), "boat reachable from the start")
	for k in lvl.patrols:
		for pt in lvl.patrols[k].pts:
			var q := NavigationServer3D.map_get_closest_point(map, pt)
			check(q.distance_to(pt) < 0.8, "patrol point %s %s on the navmesh" % [k, pt])
	check(get_nodes_in_group("guards").size() == 7, "7 guards at notoriety 0 (got %d)" % get_nodes_in_group("guards").size())

	# --- light beams (bug: the beam ran through the ground and, seen from inside, was a big hard-edged wedge)
	var beams_ok := lvl.beams.size() > 0
	for bm in lvl.beams:
		if bm.to.y < 0.2 or bm.near_fade < 2.0:
			beams_ok = false
	check(beams_ok, "every light beam stops above the ground and fades near the camera")
	var flood_max := 0.0
	for l in lvl.lights:
		flood_max = maxf(flood_max, l.energy)
	check(flood_max <= 9.0, "floodlights are dimmed (brightest %.1f)" % flood_max)

	# --- the start faces the gap in the fence (bug: holding W from the start walked into the fence)
	var hit := lvl.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(lvl.player_start + Vector3(0, 1, 0), lvl.player_start + Vector3(0, 1, 0) + Vector3(-sin(lvl.player_start_yaw), 0, -cos(lvl.player_start_yaw)) * 8.0, 1))
	check(hit.is_empty(), "walking straight ahead from the start goes through the gap")

	# --- mouse look (bug: in the browser one huge jump after pointer lock threw the camera at the sky)
	var pitch0: float = p.cam_pitch
	p._look_grace = 0.0
	p.look(Vector2(0, -600))
	check(is_equal_approx(p.cam_pitch, pitch0), "a single huge mouse jump is ignored")
	p.look(Vector2(0, 10))
	check(p.cam_pitch < pitch0, "moving the mouse down looks down")
	p._look_grace = 0.2
	var pitch1: float = p.cam_pitch
	p.look(Vector2(0, 20))
	check(is_equal_approx(p.cam_pitch, pitch1), "mouse moves right after capture are ignored")
	p._look_grace = 0.0
	p.cam_pitch = pitch0

	# --- movement
	calm_all()
	park_others([])
	put(p, Vector3(-40, 0, 26))
	p.cam_yaw = 0.0
	p.ctl.move = Vector2(0, 1)
	await secs(1.0)
	var moved := p.global_position.distance_to(Vector3(-40, 0, 26))
	check(moved > 2.5 and moved < 4.5, "jog 1 s covers 2.5-4.5 m (got %.2f)" % moved)
	p.ctl.sprint = true
	var a := p.global_position
	await secs(1.0)
	check(p.global_position.distance_to(a) > 4.5, "sprint is faster than jog")
	reset_ctl()
	await tap("crouch")
	await frames(2)
	check(p.crouched and (p.col.shape as CapsuleShape3D).height < 1.5, "crouch lowers the body")
	a = p.global_position
	p.ctl.move = Vector2(0, 1)
	await secs(1.0)
	var cd := p.global_position.distance_to(a)
	# owner, 2026-12-07: "make it so you move quicker while crouched" (was 1.6 m/s, now 2.4)
	check(cd > 1.9 and cd < 3.1, "crouch-walk is brisk but under a jog (%.2f m in 1 s)" % cd)
	p.ctl.sprint = true
	await frames(3)
	check(not p.crouched, "sprinting stands you up")
	reset_ctl()

	# --- bounds: run into the fence and the quay
	put(p, Vector3(10, 0, 27))
	p.cam_yaw = PI
	p.ctl.move = Vector2(0, 1)
	p.ctl.sprint = true
	await secs(2.0)
	check(p.global_position.z < 29.8, "fence stops you (z %.2f)" % p.global_position.z)
	put(p, Vector3(10, 0, -32))
	p.cam_yaw = 0.0
	await secs(2.0)
	check(p.global_position.z > -35.2 and p.global_position.y > -0.5, "quay kerb stops you falling in")
	reset_ctl()
	await frames(5)

	# --- light: dark lane vs floodlit spot
	var dark := lvl.light_at(Vector3(-33, 1, 10))
	var lit := lvl.light_at(Vector3(-27, 1, -1.2))
	check(lit > dark + 0.25, "floodlight makes you more visible (dark %.2f, lit %.2f)" % [dark, lit])
	notes.append("light: dark lane %.2f, under flood %.2f" % [dark, lit])

	# --- detection: lit and in front -> spotted; crouched in the dark behind -> not
	var g := guard("yard_a")
	park_others([g])
	calm_all()
	g.pts = [Vector3(-27, 0, 6)]
	g.post = true
	put(g, Vector3(-27, 0, 6), Vector3(-27, 0, -2))
	g.face_at = Vector3(-27, 0, -2)
	put(p, Vector3(-27, 0, -1.5))
	var t := 0.0
	while t < 4.0 and g.state != Guard.ALERT:
		await frames(6)
		t += 0.1
	check(g.state == Guard.ALERT, "guard spots you standing in a floodlight 7.5 m ahead (%.1f s)" % t)
	notes.append("spotted under flood at 7.5 m in %.1f s" % t)
	calm_all()
	put(p, Vector3(-30, 0, 12))
	await frames(10)
	calm_all()
	put(g, Vector3(-33, 0, 2), Vector3(-33, 0, -6))
	g.pts = [Vector3(-33, 0, 2)]
	g.face_at = Vector3(-33, 0, -6)
	if not p.crouched:
		await tap("crouch")
	put(p, Vector3(-33, 0, 6.0))
	await secs(4.0)
	check(g.state == Guard.PATROL and g.meter < 0.3, "crouched in the dark 4 m behind a guard stays unseen (meter %.2f)" % g.meter)
	# a dark lane 9 m in front, crouched: suspicion builds slowly, not instantly
	calm_all()
	put(p, Vector3(-33, 0, -6.0))
	await secs(0.6)
	check(g.state != Guard.ALERT, "not spotted instantly in dim light at 8 m (room for error)")

	# --- takedown from behind
	calm_all()
	put(g, Vector3(-33, 0, 2), Vector3(-33, 0, -6))
	put(p, Vector3(-33, 0, 3.6))
	await frames(3)
	check(p._takedown_target() == g, "takedown is offered from behind at 1.6 m")
	put(p, Vector3(-33.9, 0, 3.7))
	await frames(2)
	check(p._takedown_target() == g, "takedown still offered a bit off-line (room for error)")
	await tap("takedown")
	await secs(0.3)
	check(g.is_down and not g.dead, "takedown knocks out, not kills")
	for i in 240:
		if p.act.is_empty():
			break
		await frames(1)
	check(p.act.is_empty(), "the takedown ends and gives control back")
	check(p.stats.ko == 1, "stats count the knock-out")
	# loot
	put(p, g.body_pos() + Vector3(0.8, 0, 0))
	var before: int = p.reserve
	p.ctl.interact = true
	await frames(3)
	p.ctl.interact = false
	check(p.reserve == before + 6, "E takes ammo from a downed guard")

	# --- another guard finds the body
	var g2 := guard("yard_b")
	park_others([g2])
	calm_all()
	put(p, Vector3(-40, 0, 26))
	put(g2, g.global_position + Vector3(2.5, 0, -7), g.global_position)
	g2.pts = [g2.global_position]
	g2.post = true
	await secs(1.0)
	check(g2.state == Guard.INVESTIGATE or g2.state == Guard.SEARCH, "a guard who sees a body investigates (state %d)" % g2.state)

	# --- fist fight: combo knocks a guard out
	calm_all()
	var g3 := guard("trucks")
	park_others([g3])
	put(g3, Vector3(20, 0, 24), Vector3(20, 0, 20))
	g3.pts = [g3.global_position]
	g3.post = true
	if p.crouched:
		await tap("crouch")
	put(p, Vector3(20, 0, 22.7), Vector3(20, 0, 24))
	p.weapon = "fists"
	p.cam_yaw = PI
	var hits := 0
	for i in 16:
		if g3.is_down:
			break
		p.stamina = 100.0
		put(p, g3.global_position + Vector3(0, 0, -1.25), g3.global_position)
		p.cam_yaw = PI
		await tap("fire")
		await secs(0.7)
		hits += 1
	check(g3.is_down and not g3.dead, "fists knock a guard out (%d punches)" % hits)
	notes.append("punches to knock out: %d" % hits)
	check(p.hp > 0, "you survive a fist fight")

	# --- pistol: headshot, ammo, reload, odd inputs
	calm_all()
	var g4 := guard("quay")
	park_others([g4])
	put(g4, Vector3(-20, 0, -27.5), Vector3(-30, 0, -27.5))
	g4.pts = [g4.global_position]
	g4.post = true
	g4.face_at = Vector3(-30, 0, -27.5)
	put(p, Vector3(-20, 0, -21.0))
	p.ctl.weapon = "pistol"
	await frames(2)
	p.ctl.weapon = ""
	check(p.weapon == "pistol" and p.gun.visible, "2 draws the pistol")
	p.ctl.aim = true
	# aim the camera at the guard's head
	for i in 20:
		var hp_ := g4.head_pos()
		var d := hp_ - p.cam.global_position
		p.cam_yaw = atan2(-d.x, -d.z)
		p.cam_pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await frames(1)
	var mag0: int = p.mag
	await tap("fire")
	await frames(3)
	check(p.mag == mag0 - 1, "a shot uses one round")
	check(g4.is_down and g4.dead, "an aimed headshot drops the guard")
	check(p.stats.kills == 1 and G.data.notoriety == 1, "a kill raises notoriety")
	await secs(0.3)
	await tap("reload")
	await frames(2)
	p.ctl.weapon = "fists"
	await frames(2)
	p.ctl.weapon = "pistol"
	await frames(2)
	p.ctl.weapon = ""
	check(p.reloading <= 0.0, "switching weapons cancels a reload")
	await tap("reload")
	await secs(2.2)
	check(p.mag == 12, "reload fills the magazine")
	# mash fire: no crash, cooldown respected
	var shots0: int = p.stats.shots
	for i in 30:
		p.ctl.fire = true
		await frames(1)
		p.ctl.fire = false
	check(p.stats.shots - shots0 <= 4, "mashing fire respects the 0.2 s cooldown (%d shots in 0.5 s)" % (p.stats.shots - shots0))
	reset_ctl()

	# --- a loud shot brings guards to investigate
	calm_all()
	var g5 := guard("inside")
	park_others([g5])
	put(g5, Vector3(10, 0, -16), Vector3(20, 0, -16))
	g5.pts = [g5.global_position]
	g5.post = true
	p.suppressor = 0
	put(p, Vector3(-8, 0, -4))
	p.cam_yaw = PI / 2
	p.cam_pitch = -0.5
	await secs(0.3)
	var s0: int = p.stats.shots
	await tap("fire")
	await frames(4)
	check(p.stats.shots == s0 + 1, "the loud test shot fired")
	check(g5.state == Guard.INVESTIGATE, "a loud shot 20 m away makes a guard investigate (state %d)" % g5.state)
	p.suppressor = 30
	calm_all()
	put(g5, Vector3(10, 0, -16), Vector3(20, 0, -16))
	await frames(3)
	calm_all()
	await tap("fire")
	await frames(4)
	check(g5.state == Guard.PATROL, "a suppressed shot 20 m away goes unheard")

	# --- getting shot, then healing
	calm_all()
	put(g5, Vector3(8, 0, -10.6), Vector3(16, 0, -10.6))
	g5.pts = [g5.global_position]
	put(p, Vector3(16.5, 0, -10.6))
	p.hp = p.max_hp
	var g_hits0: int = g5.hits_landed
	var g_shots0: int = g5.shots_fired
	var ts := 0.0
	while ts < 6.0 and g5.state != Guard.ALERT:
		await frames(6)
		ts += 0.1
	notes.append("spotted under a warehouse lamp at 8.5 m in %.1f s" % ts)
	await secs(6.0)
	check(g5.state == Guard.ALERT, "an inside guard spots you under a warehouse lamp")
	var hurt := p.max_hp - p.hp
	check(not p.is_down, "6 s under fire does not kill you outright (room for error, hp %.0f)" % p.hp)
	notes.append("damage from one guard in 6 s at 8.5 m inside: %.0f (%d shots, %d hits)" % [hurt, g5.shots_fired - g_shots0, g5.hits_landed - g_hits0])
	# Hits are random and health heals 4 s after a hit, so count hits (not lost health) and
	# allow up to 4 s more. (bug: the old check failed about 1 run in 16 by luck)
	var extra := 0.0
	while g5.hits_landed == g_hits0 and extra < 4.0 and not p.is_down:
		await frames(6)
		extra += 0.1
	check(g5.hits_landed > g_hits0, "an alerted guard can hurt you (%d hits from %d shots in %.0f s)" % [g5.hits_landed - g_hits0, g5.shots_fired - g_shots0, 6.0 + extra])
	put(p, Vector3(-40, 0, 26))
	g5.is_down = true
	var hp_low := p.hp
	await secs(7.0)
	check(p.hp > hp_low or p.hp >= p.max_hp, "health comes back after a few seconds out of danger")
	g5.is_down = false

	# --- objective and extraction
	put(p, Vector3(27.0, 0, -24.8))
	p.ctl.interact = true
	await secs(2.3)
	check(main.has_ledger, "holding E for 2 s at the desk copies the ledger")
	p.ctl.interact = false
	put(p, lvl.exit_pos + Vector3(0, 0, 1.0))
	await frames(2)
	p.ctl.interact = true
	await frames(3)
	check(main.done, "E at the boat ends the job")

	print("notes: ", "; ".join(notes))
	print("%s  %d passed, %d failed" % ["PASS" if fails.is_empty() else "FAIL", passes, fails.size()])
	quit(0 if fails.is_empty() else 1)
