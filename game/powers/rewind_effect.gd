class_name RewindEffect
extends PowerEffect
## Restore the carrier's driving exactly three seconds ago, if that
## position still has road under it and is free at the current tick.

const CLEARANCE: float = 0.20
const FLOOR_TOLERANCE: float = 0.30
const CHASSIS_TOLERANCE: float = 0.04
const FALLBACK_STEP: float = 2.0
const FALLBACK_MAX_DISTANCE: float = 60.0
const LATERAL_STEP: float = 1.5


func can_start(powers: RacePowers, index: int) -> bool:
	return landing(powers, index) != null


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	land(powers, index, index, power)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	var point := landing(powers, victim)
	if point == null:
		return
	if powers.race.is_driven_elsewhere(victim):
		powers.request_rewind(victim, source, power, self)
		return
	apply_rewind(powers, victim, source, power, point)


func apply_rewind(powers: RacePowers, victim: int, source: int, power: PowerDef,
		point: RewindHistory.Point) -> void:
	var race := powers.race
	var before := race.karts[victim].state.transform
	race.rewind_kart(victim, point)
	show_rewind(powers, victim, source, power, before, point.state.transform)


static func show_rewind(powers: RacePowers, victim: int, source: int, power: PowerDef,
		before: Transform3D, after: Transform3D) -> void:
	powers.kart_teleported.emit(victim, before, after, power.color)
	if source != victim and source >= 0:
		powers.kart_rewound.emit(victim, source, before, after, power)


func landing(powers: RacePowers, index: int) -> RewindHistory.Point:
	var race := powers.race
	var point := race.abilities.rewind_point(index)
	if point == null or race.track == null or race.has_road_advance(index) \
			or powers.is_taken_over(index) or powers.is_springing(index):
		return null
	var kart := race.karts[index]
	var space := race.track.get_world_3d().direct_space_state
	var shape := _chassis_shape(kart)
	if _is_point_safe(powers, index, point.state, space, kart, shape):
		return point
	return _nearest_safe_point(powers, index, point, space, kart, shape)


static func _chassis_shape(kart: Kart) -> PhysicsShapeQueryParameters3D:
	var shape := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = (kart.stats.chassis_size - Vector3.ONE * CHASSIS_TOLERANCE).max(Vector3.ONE * 0.01)
	shape.shape = box
	shape.collision_mask = PhysicsLayers.WORLD
	return shape


static func _is_point_safe(powers: RacePowers, index: int, saved: KartState,
		space: PhysicsDirectSpaceState3D, kart: Kart, shape: PhysicsShapeQueryParameters3D) -> bool:
	var where := saved.transform
	# A freshly placed kart has yet to find the ground on its first tick.
	if (not saved.grounded and saved.air_ticks > 0) or where.origin.y < RaceManager.FALL_HEIGHT:
		return false
	var down := -where.basis.y
	var ray := PhysicsRayQueryParameters3D.create(where.origin,
			where.origin + down * (kart.rest_height() + FLOOR_TOLERANCE), PhysicsLayers.WORLD)
	ray.hit_back_faces = false
	var hit := space.intersect_ray(ray)
	var ground := hit.get("collider") as TrackSurface
	if ground == null or ground.surface == Track.GRASS:
		return false
	var normal: Vector3 = hit["normal"]
	if normal.dot(-down) < 0.75 or not powers.landing_is_clear(index, where.origin, CLEARANCE):
		return false
	shape.transform = where
	return space.intersect_shape(shape, 1).is_empty()


func _nearest_safe_point(powers: RacePowers, index: int, base: RewindHistory.Point,
		space: PhysicsDirectSpaceState3D, kart: Kart, shape: PhysicsShapeQueryParameters3D) -> RewindHistory.Point:
	var race := powers.race
	var path := race.track.path
	var total := path.total_length
	var road_half := race.track.definition.road_width * 0.5
	var max_offset := maxf(0.0, road_half - kart.stats.chassis_size.x * 0.5 - CLEARANCE)
	var orig_frame := path.frame_at(base.distance, base.route)
	var orig_offset := clampf((base.state.transform.origin - orig_frame.origin).dot(orig_frame.basis.x),
			-max_offset, max_offset)
	var offsets := _lateral_candidates(orig_offset, max_offset)
	var stretch := path.stretch_at(base.distance, base.route)
	var step := 0.0
	while step <= FALLBACK_MAX_DISTANCE:
		var signs: Array[float] = [0.0]
		if not is_zero_approx(step):
			signs = [-step, step]
		for signed_step: float in signs:
			var cand_route := base.route
			var cand_along := fposmod(base.distance + signed_step / stretch, total)
			if cand_route > 0 and not path.on_branch(cand_along, cand_route):
				cand_route = 0
			var cand_frame := path.frame_at(cand_along, cand_route)
			var rot := cand_frame.basis * orig_frame.basis.transposed()
			var cand_basis := (rot * base.state.transform.basis).orthonormalized() \
					if base.state.transform.basis.y.dot(cand_frame.basis.y) >= 0.5 else cand_frame.basis
			for offset: float in offsets:
				var probe := cand_frame.origin + cand_frame.basis.x * offset
				var ray := PhysicsRayQueryParameters3D.create(
						probe + cand_frame.basis.y * (kart.rest_height() + 1.5),
						probe - cand_frame.basis.y * 1.5, PhysicsLayers.WORLD)
				ray.hit_back_faces = false
				var hit := space.intersect_ray(ray)
				var ground := hit.get("collider") as TrackSurface
				if ground == null or ground.surface == Track.GRASS:
					continue
				var normal: Vector3 = hit["normal"]
				if normal.dot(cand_frame.basis.y) < 0.75:
					continue
				var origin: Vector3 = (hit["position"] as Vector3) + normal * kart.rest_height()
				if origin.y < RaceManager.FALL_HEIGHT or not powers.landing_is_clear(index, origin, CLEARANCE):
					continue
				shape.transform = Transform3D(cand_basis, origin)
				if not space.intersect_shape(shape, 1).is_empty():
					continue
				var vel := rot * base.state.velocity
				vel -= cand_frame.basis.y * vel.dot(cand_frame.basis.y)
				var point := RewindHistory.Point.new()
				point.tick = base.tick
				point.distance = cand_along
				point.route = cand_route
				point.gates = _adjusted_gates(race, index, base, signed_step)
				point.state = base.state.copy()
				point.state.transform = Transform3D(cand_basis, origin)
				point.state.velocity = vel
				point.state.grounded = true
				point.state.air_ticks = 0
				return point
		step += FALLBACK_STEP
	return null


static func _lateral_candidates(preferred: float, max_offset: float) -> Array[float]:
	var candidates: Array[float] = []
	for value: float in [preferred, 0.0]:
		var clamped := clampf(value, -max_offset, max_offset)
		if not candidates.has(clamped):
			candidates.append(clamped)
	var lat := LATERAL_STEP
	while lat <= max_offset + 0.001:
		for side: float in [lat, -lat]:
			var clamped := clampf(side, -max_offset, max_offset)
			if not candidates.has(clamped):
				candidates.append(clamped)
		lat += LATERAL_STEP
	return candidates


static func _adjusted_gates(race: RaceManager, index: int, base: RewindHistory.Point,
		signed_step: float) -> int:
	if race.progress == null or is_zero_approx(signed_step):
		return base.gates
	var progress := race.progress
	var checkpoints := race.checkpoints
	var count := checkpoints.count()
	var length := checkpoints.track_length
	var gates := base.gates
	if signed_step < 0.0:
		while gates > 0:
			var prev := posmod(gates - 1, count)
			var past := wrapf(base.distance - checkpoints.distances[prev], -length * 0.5, length * 0.5)
			if past + signed_step >= 0.0:
				break
			gates -= 1
	else:
		var limit := progress.gates_passed[index]
		while gates < limit:
			var next := gates % count
			var until := wrapf(checkpoints.distances[next] - base.distance, -length * 0.5, length * 0.5)
			if until > signed_step:
				break
			gates += 1
	return gates
