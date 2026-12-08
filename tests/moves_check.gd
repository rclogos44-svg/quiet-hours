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
