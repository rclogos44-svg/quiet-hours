class_name Projectile
extends Node3D
## Something thrown or loosed: an arrow now (knives join it later). It flies straight and
## resolves on the first fighter of the other side its path passes through, like a cut:
## dodged (it flies on), blocked or parried (it drops), or clean. It sticks where it hits
## the ground or a wall. Projectiles ignore each other.

const ARROW_SPEED := 30.0
## An arrow, as a cut: it comes at the middle, costs a blocker 15 guard, and hurts.
const ARROW := {"anim": "", "zone": "M", "dmg": 15.0, "guard": 15.0, "heavy": false, "unblockable": false}
## A fighter's body, for hits: a vertical segment this far up, this thick.
const BODY := Vector2(0.3, 1.75)
const BODY_R := 0.32

var kind := "arrow"
var vel := Vector3.ZERO
var shooter: Actor
var life := 4.0
var stuck := false


static func throw(parent: Node, k: String, from: Vector3, dir: Vector3, owner: Actor) -> Projectile:
	var p := Projectile.new()
	p.kind = k
	p.shooter = owner
	p.vel = dir.normalized() * ARROW_SPEED
	p.add_child(Weapons.arrow())
	p.position = from
	parent.add_child(p)
	p.add_to_group("projectiles")
	p._orient()
	return p


## The arrow's +Y (its shaft) along its flight.
func _orient() -> void:
	var y := vel.normalized()
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	global_transform.basis = Basis(x, y, x.cross(y))


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if stuck:
		return
	var a := global_position
	var b := a + vel * delta
	# a fighter of the other side in the way
	var best: Actor = null
	var bt := 2.0
	for f in get_tree().get_nodes_in_group("fighters"):
		if not (f is Actor) or f == shooter or f.dead:
			continue
		if shooter and is_instance_valid(shooter) and f.is_player() == shooter.is_player():
			continue
		var base: Vector3 = f.global_position
		var pts := Geometry3D.get_closest_points_between_segments(a, b, base + Vector3(0, BODY.x, 0), base + Vector3(0, BODY.y, 0))
		if pts[0].distance_to(pts[1]) < BODY_R:
			var t := a.distance_to(pts[0]) / maxf(a.distance_to(b), 0.0001)
			if t < bt:
				bt = t
				best = f
	# the ground or a wall
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var wall_t := 2.0
	if not hit.is_empty():
		wall_t = a.distance_to(hit.position) / maxf(a.distance_to(b), 0.0001)
	if best and bt <= wall_t:
		var from: Actor = shooter if shooter and is_instance_valid(shooter) else null
		var o: String = best.take_cut(ARROW, from if from else best)
		if o == "dodged":
			global_position = b
			return
		if o == "clean":
			queue_free()
			return
		# blocked or parried: it glances off and drops
		_drop(a.lerp(b, bt))
		return
	if not hit.is_empty():
		global_position = hit.position - vel.normalized() * 0.25
		stuck = true
		life = 12.0
		return
	global_position = b


func _drop(at: Vector3) -> void:
	stuck = true
	life = 6.0
	remove_from_group("projectiles")
	global_position = at
	var tw := create_tween()
	var ground := Vector3(at.x, 0.03, at.z) + vel.normalized() * -0.4
	tw.tween_property(self, "global_position", ground, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "rotation", Vector3(PI * 0.5, rotation.y + 1.2, 0.0), 0.35)
