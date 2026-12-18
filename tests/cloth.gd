extends SceneTree
## Saved checks on the fighters' clothes: the hakama is one smooth piece that bends with the
## legs, and its hem trails a little behind the body and settles.
## godot --headless --fixed-fps 60 -s tests/cloth.gd
## Prints only problems and a one-line summary.

var fails: Array[String] = []
var passes := 0
var world: Node3D
## Loaded once the Game autoload exists (Actor's effects use it).
var fighter: GDScript
const KINDS := ["ronin", "swordsman", "spearman", "archer", "samurai"]


func _init() -> void:
	create_timer(200.0).timeout.connect(func(): print("cloth: timed out"); quit(1))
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


func _run() -> void:
	await process_frame
	fighter = load("res://scripts/actor.gd")
	world = Node3D.new()
	root.add_child(world)
	for k in KINDS:
		var a: Node3D = make(k, Vector3.ZERO)
		one_piece(a, k)
		smooth_normals(a, k)
		weights(a, k)
		a.free()
	await sway_trails_and_settles()
	await sway_ignores_teleport()
	print("cloth: %d passed, %d failed" % [passes, fails.size()])
	quit(1 if fails.size() > 0 else 0)


func make(k: String, at: Vector3) -> Node3D:
	var a: Node3D = fighter.new()
	a.position = at
	world.add_child(a)
	a.setup_fighter(k)
	return a


func hakama(a: Node3D) -> MeshInstance3D:
	return a.model.find_child("Hakama", true, false) as MeshInstance3D


func cloth_meshes(a: Node3D) -> Array:
	var out := []
	for mi in a.model.find_children("*", "MeshInstance3D", true, false):
		var m: Material = (mi as MeshInstance3D).material_override
		if m is ShaderMaterial and (m as ShaderMaterial).shader.code.contains("uniform vec3 base"):
			out.append(mi)
	return out


## One skinned piece, not a stack of rigid tubes that part at the knee.
func one_piece(a: Node3D, k: String) -> void:
	var h := hakama(a)
	check(h != null, "%s: has a Hakama mesh" % k)
	if h == null:
		return
	check(h.skin != null and h.skin.get_bind_count() >= 5, "%s: the hakama is skinned to the pelvis and both legs" % k)
	check(cloth_meshes(a).size() == 1, "%s: the hakama is the only cloth piece (got %d)" % [k, cloth_meshes(a).size()])
	check(a.model.find_child("HakamaTop", true, false) == null, "%s: no separate hakama top" % k)
	check(not (h.material_override as ShaderMaterial).shader.code.contains("fract("), "%s: no stripes in the cloth shader" % k)


## No ridges: across every face that shows, the corner normals stay close.
func smooth_normals(a: Node3D, k: String) -> void:
	var h := hakama(a)
	if h == null:
		check(false, "%s: smooth normals (no hakama)" % k)
		return
	var arr := h.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var worst := 0.0
	for t in range(0, idx.size(), 3):
		var ids := [idx[t], idx[t + 1], idx[t + 2]]
		# the inner faces where the two legs meet above the crotch lie on the middle plane, unseen;
		# a face with a corner off it shows, like the ones that meet at the front centre
		if ids.all(func(i): return absf(v[i].x) < 0.002):
			continue
		for e in [[0, 1], [1, 2], [2, 0]]:
			worst = maxf(worst, rad_to_deg(n[ids[e[0]]].angle_to(n[ids[e[1]]])))
	check(worst < 30.0, "%s: neighbouring hakama normals within 30 deg (worst %.1f)" % [k, worst])


## The waist moves with the hips, the hem with the shin, and every vertex's weights add to one.
func weights(a: Node3D, k: String) -> void:
	var h := hakama(a)
	if h == null:
		check(false, "%s: weights (no hakama)" % k)
		return
	var arr := h.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var bad_sum := 0
	var bad_top := 0
	var bad_hem := 0
	for i in v.size():
		var total := 0.0
		var by := {}
		for j in 4:
			total += w[i * 4 + j]
			var nm := String(h.skin.get_bind_name(bones[i * 4 + j]))
			by[nm] = by.get(nm, 0.0) + w[i * 4 + j]
		if absf(total - 1.0) > 0.01:
			bad_sum += 1
		if uv[i].y < 0.001 and by.get("pelvis", 0.0) < 0.99:
			bad_top += 1
		# a wide hem crosses the middle on its inner side, so only the outer half shows its side
		var shin: float = by.get("calf_l", 0.0) + by.get("calf_r", 0.0)
		if absf(v[i].x) > 0.1:
			shin = by.get("calf_l" if v[i].x > 0.0 else "calf_r", 0.0)
		if uv[i].y > 0.999 and shin < 0.99:
			bad_hem += 1
	check(bad_sum == 0, "%s: hakama weights add to one (%d off)" % [k, bad_sum])
	check(bad_top == 0, "%s: the hakama waist follows the pelvis (%d off)" % [k, bad_top])
	check(bad_hem == 0, "%s: the hakama hem follows its shin (%d off)" % [k, bad_hem])


func sway_of(a: Node3D) -> Vector3:
	if hakama(a) == null:
		return Vector3.ZERO
	var m := hakama(a).material_override as ShaderMaterial
	var s: Variant = m.get_shader_parameter("sway")
	return a.skel.global_basis * (s if s is Vector3 else Vector3.ZERO)


## Running, the hem trails behind; stopped, it swings back and comes to rest. A fighter
## standing by does not sway with it.
func sway_trails_and_settles() -> void:
	var a := make("ronin", Vector3.ZERO)
	var still := make("archer", Vector3(0, 0, 3))
	await frames(5)
	var most := 0.0
	var trail := 0.0
	for i in 30:
		a.position.x += 4.0 / 60.0
		await frames(1)
		var s := sway_of(a)
		most = maxf(most, s.length())
		trail = s.x
	check(trail < -0.01, "running +X, the hem trails toward -X (x %.3f)" % trail)
	check(most <= 0.09, "the hem sways at most 9 cm (%.3f)" % most)
	# standing, the hips only breathe: a few millimetres at most
	check(sway_of(still).length() < 0.005, "a fighter standing by barely sways (%.4f)" % sway_of(still).length())
	await frames(150)
	check(sway_of(a).length() < 0.005, "stopped, the hem comes to rest (%.4f)" % sway_of(a).length())
	a.free()
	still.free()


## A fighter moved across the plate in one frame (a spawn, getting back up) does not whip its hem.
func sway_ignores_teleport() -> void:
	var a := make("samurai", Vector3.ZERO)
	var base := 0.0
	for i in 25:
		await frames(1)
		base = maxf(base, sway_of(a).length())
	a.position = Vector3(10, 0, 4)
	var most := 0.0
	for i in 20:
		await frames(1)
		most = maxf(most, sway_of(a).length())
	check(most < base + 0.004, "a jump across the plate does not swing the hem (%.4f, standing %.4f)" % [most, base])
	a.free()
