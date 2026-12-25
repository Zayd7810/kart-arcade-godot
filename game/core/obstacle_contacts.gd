class_name ObstacleContacts
extends RefCounted
## Karts against the moving obstacles of the track (TrackObstacle), worked
## out by the simulation itself, like KartContacts, never by the physics
## engine: the same on every run, and in replays. Each kart is a capsule
## along its length, as wide as its chassis, around its chassis centre; the
## ball is a sphere. A kart that runs into the ball (or that the ball runs
## into) is hit: it keeps `speed_kept` of its speed, is thrown across the
## road away from the ball, faster than the ball goes, and spins
## for `hit_time`. A kart still touching the ball but already moving away
## from it is only pushed out; so is a kart already spinning (the ball may
## catch up with a kart it threw, which slows down as it spins): a hit
## counts once, and a kart spinning from an item is only swept aside.
## Levers: a ghost goes through; an untouchable kart is pushed aside, with
## neither the spin nor the loss of speed. A shield does not help: the
## pendulum is part of the track, not an attack (RacePowers.strike()).

## Most a kart is moved per tick to undo an overlap.
const MAX_SHIFT: float = 0.6
## A kart less than this far across from the ball's centre is in front of
## it or behind it: the ball throws it the way it goes.
const SIDE_DEAD_ZONE: float = 0.3
const EPSILON: float = 1e-6


## Hits of race tick `tick`: one Vector2i(kart, obstacle) per kart newly hit.
static func resolve(karts: Array[Kart], track: Track, tick: int,
		driven_elsewhere: PackedByteArray = [], excluded: PackedByteArray = []) -> Array[Vector2i]:
	var hits: Array[Vector2i] = []
	var obstacles := track.definition.obstacles
	for o: int in obstacles.size():
		var obstacle := obstacles[o]
		var pivot := track.obstacle_pivots[o]
		var ball := obstacle.ball_at(pivot, tick)
		var ball_velocity := obstacle.ball_velocity(pivot, tick)
		for k: int in karts.size():
			if (k < driven_elsewhere.size() and driven_elsewhere[k] != 0) \
					or (k < excluded.size() and excluded[k] != 0):
				continue
			if _touch(karts[k], obstacle, pivot, ball, ball_velocity):
				hits.append(Vector2i(k, o))
	return hits


## Pushes kart `kart` out of the ball; true when it is a new hit.
static func _touch(kart: Kart, obstacle: TrackObstacle, pivot: Transform3D, ball: Vector3,
		ball_velocity: Vector3) -> bool:
	var levers := kart.levers()
	if levers.ghost:
		return false
	var xform := kart.state.transform
	var radius := kart.stats.chassis_size.x * 0.5
	var reach := obstacle.ball_radius + radius
	var half := maxf(0.0, kart.stats.chassis_size.z * 0.5 - radius)
	if xform.origin.distance_squared_to(ball) > (reach + half) * (reach + half):
		return false
	var forward := -xform.basis.z.normalized()
	var head := xform.origin + forward * half
	var tail := xform.origin - forward * half
	var closest := Geometry3D.get_closest_point_to_segment(ball, tail, head)
	var gap := closest - ball
	var overlap := reach - gap.length()
	if overlap <= 0.0:
		return false
	# A hit needs the kart and the ball closing on each other.
	var velocity := kart.state.velocity
	var flat_gap := Vector3(gap.x, 0.0, gap.z)
	var closing := (velocity - ball_velocity).dot(flat_gap)
	if flat_gap.length_squared() <= EPSILON:
		closing = -1.0
	var hit := closing < 0.0 and not kart.is_spinning()
	# Always pushed across the road, never back along it: from the kart's
	# side of the ball, or the way the ball goes when the kart is right in
	# front of it or behind it.
	var across := pivot.basis.x
	var lateral := gap.dot(across)
	var side := signf(lateral)
	if absf(lateral) < SIDE_DEAD_ZONE:
		var way := ball_velocity.dot(across)
		side = signf(way) if absf(way) > EPSILON else (side if side != 0.0 else 1.0)
	# Far enough across that the ball no longer reaches the kart.
	var rest := maxf(0.0, gap.length_squared() - lateral * lateral)
	var needed := sqrt(maxf(0.0, reach * reach - rest))
	var shift := clampf(side * needed - lateral, -MAX_SHIFT, MAX_SHIFT)
	var after := velocity
	if hit and not levers.untouchable:
		after.x *= obstacle.speed_kept
		after.z *= obstacle.speed_kept
	# Thrown away from the ball, faster than it goes across, on a hit;
	# otherwise only kept from closing on it.
	var ball_across := ball_velocity.dot(across) * side
	var wanted := ball_across + (obstacle.extra_push if hit else 0.0)
	var sideways := after.dot(across) * side
	if sideways < wanted:
		after += across * side * (wanted - sideways)
	if hit and not levers.untouchable:
		kart.spin_out(Simulation.ticks(obstacle.hit_time))
	kart.apply_contact(across * shift, after - velocity)
	return hit and not levers.untouchable
