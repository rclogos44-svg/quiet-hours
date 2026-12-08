class_name Projectile
extends Node3D
## Something thrown or loosed: an arrow or a throwing knife. It resolves on the first fighter
## of the other side its path passes through, like a cut: dodged (it flies on), blocked or
## parried (it drops), or clean. It sticks where it hits the ground or a wall. Projectiles
## ignore each other.
##
## Knives are the player's: they fall a little in flight, hit for sure unless dodged (too
## quick to block), make a loud noise where they land, and lie there to be picked up.

const ARROW_SPEED := 30.0
const KNIFE_SPEED := 24.0
const KNIFE_GRAVITY := 9.8 * 0.5
## An arrow, as a cut: it comes at the middle, costs a blocker 15 guard, and hurts.
const ARROW := {"anim": "", "zone": "M", "dmg": 15.0, "guard": 15.0, "heavy": false, "unblockable": false}
## A knife: only a dodge avoids it, and the blow stops what the fighter was doing.
const KNIFE := {"anim": "", "zone": "M", "dmg": 35.0, "guard": 0.0, "heavy": false, "unblockable": false, "sure": true}
## How far a knife that lands is heard.
const KNIFE_NOISE := 12.0
## A lying knife is picked up by walking within this distance of it.
const PICKUP := 1.2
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
	if k == "knife":
		p.vel = dir.normalized() * KNIFE_SPEED
		p.life = 8.0
		p.add_child(Weapons.knife())
		p.add_to_group("knives")
	else:
		p.vel = dir.normalized() * ARROW_SPEED
		p.add_child(Weapons.arrow())
	p.position = from
	parent.add_child(p)
	p.add_to_group("projectiles")
	p._orient()
	return p


## Remove every arrow and knife under this node. The player's knives go back to the player.
static func clear_all(parent: Node) -> void:
	for n in parent.get_children():
		if n is Projectile:
			n._give_back()
			n.remove_from_group("projectiles")
			n.remove_from_group("knives")
			n.queue_free()


## Shaft or blade (+Y) along the flight.
func _orient() -> void:
	var y := vel.normalized()
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	global_transform.basis = Basis(x, y, x.cross(y))


func _physics_process(delta: float) -> void:
	if stuck:
		if kind == "knife":
			_maybe_picked_up()
			return
		life -= delta
		if life <= 0.0:
			queue_free()
		return
	life -= delta
	if life <= 0.0:
		# lost in flight (off the edge, into the sky): a knife comes back rather than run out
		_give_back()
		queue_free()
		return
	if kind == "knife":
		vel.y -= KNIFE_GRAVITY * delta
		_orient()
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
		var o: String = best.take_cut(KNIFE if kind == "knife" else ARROW, from if from else best)
		if o == "dodged":
			global_position = b
			return
		if kind == "knife":
			# it falls at the fighter's feet, to be picked up again
			_drop(a.lerp(b, bt), best.global_position.y)
			return
		if o == "clean":
			queue_free()
			return
		# blocked or parried: it glances off and drops
		_drop(a.lerp(b, bt), best.global_position.y)
		return
	if not hit.is_empty():
		global_position = hit.position - vel.normalized() * (0.06 if kind == "knife" else 0.25)
		stuck = true
		life = 12.0
		if kind == "knife":
			Game.make_noise(hit.position, KNIFE_NOISE, "knife")
			Game.play3d("knife_thud", hit.position, -2.0, 0.1)
		else:
			Game.play3d("knife_thud", hit.position, -10.0, 0.15)
		return
	global_position = b


func _drop(at: Vector3, floor_y: float) -> void:
	stuck = true
	life = 6.0
	remove_from_group("projectiles")
	global_position = at
	var tw := create_tween()
	var ground := Vector3(at.x, floor_y + 0.03, at.z) + Vector3(vel.x, 0, vel.z).normalized() * -0.4
	tw.tween_property(self, "global_position", ground, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "rotation", Vector3(PI * 0.5, rotation.y + 1.2, 0.0), 0.35)


## A lying knife goes back into the thrower's belt when the thrower walks over it.
func _maybe_picked_up() -> void:
	if shooter == null or not is_instance_valid(shooter) or shooter.dead or not ("knives" in shooter):
		return
	var d := shooter.global_position - global_position
	if Vector2(d.x, d.z).length() <= PICKUP and absf(d.y) < 1.5:
		_give_back()
		Game.play3d("pickup", global_position, -6.0, 0.1)
		remove_from_group("knives")
		remove_from_group("projectiles")
		queue_free()


func _give_back() -> void:
	if kind != "knife" or is_queued_for_deletion():
		return
	if shooter != null and is_instance_valid(shooter) and "knives" in shooter:
		var p: Variant = shooter
		p.knives += 1
		if p.has_signal("changed"):
			p.changed.emit()
	kind = ""
