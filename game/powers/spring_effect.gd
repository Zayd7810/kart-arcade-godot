class_name SpringEffect
extends PowerEffect
## Launches the chassis above the suspension's reach, then lets normal
## air steering, gravity, collisions and landing take over.

const EDGE_MARGIN: float = 0.20
const PROBE_MARGIN: float = 0.05
const PATCH_TOP: float = 0.10
const LAUNCHED: int = 1
const AIRBORNE: int = 2

## Rise from the starting position on flat ground, in metres.
@export_range(0.6, 2.0, 0.05) var height: float = 1.10


func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var kart := powers.race.karts[index]
	# Keep the effect through touchdown (even if armed mid-air or on a descending road).
	var duration := 2.0 * _launch_speed(kart) / kart.stats.gravity + 2.5
	var ticks := Simulation.ticks(duration)
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect == self:
			running.ticks_left = maxi(running.ticks_left, ticks)
			running.source = index
			if running.count == AIRBORNE:
				running.count = 0
			return
	powers.add_lasting(index, power, self, ticks, index)


func move_kart(powers: RacePowers, index: int, running: RunningEffect, _input: KartInput) -> void:
	var race := powers.race
	var kart := race.karts[index]
	var room := _has_road_ahead(race, index, 2)
	if running.count == 0:
		if kart.is_grounded() and room and not powers.is_taken_over(index) and _lift(kart) < height:
			var lift := _lift(kart) + _suspension_compression(kart)
			kart.apply_contact(Vector3.UP * lift, Vector3.UP * (_launch_speed(kart) - kart.state.velocity.y))
			running.count = LAUNCHED
		return
	var rising_out_of_reach := running.count == LAUNCHED and kart.state.velocity.y > 0.0
	if running.count != 0 and (rising_out_of_reach or not kart.is_grounded()):
		if not kart.is_grounded():
			running.count = AIRBORNE
		if room:
			return
		# Come down before leaving the paved lane, even on an unwalled
		# inside bend. The kart keeps its horizontal velocity.
		var frame := _road_frame(race, index, kart.state.transform.origin)
		var clearance := (kart.state.transform.origin - frame.origin).dot(frame.basis.y) - kart.rest_height()
		var drop := maxf(0.0, clearance / maxf(frame.basis.y.y, 0.25))
		kart.apply_contact(Vector3.DOWN * drop, Vector3.DOWN * maxf(0.0, kart.state.velocity.y))
	running.count = 0
	running.ticks_left = 1


## A kart can still be low on its springs after a bump or a landing.
## Measure to the actual surface, which can be above the road frame on a ramp.
static func _suspension_compression(kart: Kart) -> float:
	var xform := kart.state.transform
	var rest := kart.rest_height()
	var ray := PhysicsRayQueryParameters3D.create(xform.origin, xform.origin - xform.basis.y * rest,
			PhysicsLayers.WORLD)
	ray.hit_back_faces = false
	var hit := kart.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return 0.0
	var road: Vector3 = hit["position"]
	return maxf(0.0, rest - xform.origin.distance_to(road)) / maxf(xform.basis.y.y, 0.25)


## For a ball/cone use its top. A patch's radius describes its footprint.
static func hazard_height(effect: HazardEffect) -> float:
	return PATCH_TOP if effect is SlipHazardEffect else effect.radius * 2.0


static func underside(kart: Kart, up: Vector3) -> float:
	var xform := kart.state.transform
	var half := kart.stats.chassis_size * 0.5
	var extent := absf(xform.basis.x.dot(up)) * half.x + absf(xform.basis.y.dot(up)) * half.y \
			+ absf(xform.basis.z.dot(up)) * half.z
	return xform.origin.dot(up) - extent


## Approximate times beyond the obstacle's top on the rising/falling arc.
func clearance_window(kart: Kart, top: float) -> Vector2:
	var speed := _launch_speed(kart)
	var gravity := kart.stats.gravity
	var rise := top - kart.stats.ride_height - _lift(kart)
	var square := speed * speed - 2.0 * gravity * rise
	if square <= 0.0:
		return Vector2.ZERO
	var root := sqrt(square)
	return Vector2(maxf(0.0, (speed - root) / gravity), (speed + root) / gravity)


func _lift(kart: Kart) -> float:
	return (kart.stats.max_extension + PROBE_MARGIN) / maxf(kart.state.transform.basis.y.y, 0.25)


func _launch_speed(kart: Kart) -> float:
	return sqrt(2.0 * kart.stats.gravity * maxf(0.0, height - _lift(kart))) \
			+ 0.5 * kart.stats.gravity * Simulation.DT


static func _road_frame(race: RaceManager, index: int, position: Vector3) -> Transform3D:
	var path := race.track.path
	var place := path.locate(position, race.track_distance(index))
	return path.frame_at(place[0], int(place[1]))


static func _has_road_ahead(race: RaceManager, index: int, ticks_ahead: int) -> bool:
	if race.track == null:
		return false
	var kart := race.karts[index]
	var xform := kart.state.transform
	var half := kart.stats.chassis_size * 0.5
	var road_half := race.track.definition.road_width * 0.5
	var flat_velocity := Vector3(kart.state.velocity.x, 0.0, kart.state.velocity.z)
	# Look far enough ahead to land before the next normal movement.
	for ahead: int in [0, ticks_ahead]:
		var position := xform.origin + flat_velocity * (ahead * Simulation.DT)
		var frame := _road_frame(race, index, position)
		var right := frame.basis.x
		var offset := (position - frame.origin).dot(right)
		var extent := absf(xform.basis.x.dot(right)) * half.x + absf(xform.basis.y.dot(right)) * half.y \
				+ absf(xform.basis.z.dot(right)) * half.z
		if absf(offset) + extent + EDGE_MARGIN >= road_half:
			return false
	return true
