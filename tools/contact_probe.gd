extends SceneTree
## How far the cutting blade is from the blocking blade around the frame each cut lands.
## godot --headless --fixed-fps 60 -s tools/contact_probe.gd
## Prints, per cut, the gap in the frame drawn as the hit lands (sparks, sound) and the nearest the
## blades come within 6 frames of it. (Against a spearman it measures only the spear's head.)

var world: Node3D
var fighter: GDScript


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# a fighter with no brain: it only runs its moves
	fighter = GDScript.new()
	fighter.source_code = "extends Actor\nfunc _physics_process(delta: float) -> void:\n\tact_step(delta)\n"
	fighter.reload()
	world = Node3D.new()
	root.add_child(world)
	var floor_b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40, 1, 40)
	cs.shape = bs
	cs.position.y = -0.5
	floor_b.add_child(cs)
	world.add_child(floor_b)
	for n in ["C_Kesa", "C_Kiriage", "C_Shomen", "C_Heavy", "C_Tsuki", "C_Draw"]:
		for d_kind in ["swordsman", "spearman"]:
			await probe(n, d_kind)
	quit()


func blade(a: Node3D) -> Array:
	var w: Node3D = a.weapon
	var b: Node3D = w.find_child("Base", true, false)
	var t: Node3D = w.find_child("Tip", true, false)
	return [b.global_position, t.global_position]


func seg_dist(a: Array, b: Array) -> float:
	var ps := Geometry3D.get_closest_points_between_segments(a[0], a[1], b[0], b[1])
	return ps[0].distance_to(ps[1])


func probe(n: String, d_kind: String) -> void:
	for c in world.get_children():
		if c is CharacterBody3D:
			c.free()
	var a: CharacterBody3D = fighter.new()
	a.position = Vector3.ZERO
	world.add_child(a)
	a.setup_fighter("ronin")
	var b: CharacterBody3D = fighter.new()
	b.position = Vector3(0, 0, 2.4)
	world.add_child(b)
	b.setup_fighter(d_kind)
	a.rotation.y = PI
	b.rotation.y = 0.0
	for i in 20:
		await physics_frame
	var c := Duel.cut(n, true)
	b.set_block(true, c["zone"])
	for i in 20:
		await physics_frame
	a.play_act(n, "cut", b, {"contact": c["reach"], "cut": c})
	var gaps := []
	var hit_i := -1
	for i in 90:
		# at the start of a frame's physics the pose is the one the last frame drew, and done
		# says whether the hit was resolved in that frame
		await physics_frame
		gaps.append(seg_dist(blade(a), blade(b)))
		if hit_i < 0 and a.act.get("done", false):
			hit_i = i
		if hit_i >= 0 and i > hit_i + 6:
			break
	if hit_i < 0:
		print("%-10s vs %-9s  no hit" % [n, d_kind])
		return
	var near := 9.0
	var near_at := 0
	for i in range(maxi(hit_i - 6, 0), mini(hit_i + 7, gaps.size())):
		if gaps[i] < near:
			near = gaps[i]
			near_at = i - hit_i
	print("%-10s vs %-9s  gap at hit %.3f m   nearest %.3f m at %+d frames   (frames before: %s)" % [n, d_kind, gaps[hit_i], near, near_at,
		", ".join(gaps.slice(maxi(hit_i - 4, 0), hit_i + 3).map(func(g): return "%.2f" % g))])
