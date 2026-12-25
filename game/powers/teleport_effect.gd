class_name TeleportEffect
extends PowerEffect
## Instantaneous travel along the kart's current road. Only the landing
## needs to be empty. Route boundaries and ramps must be driven normally.

const MIN_DISTANCE: float = 12.0
const RETREAT_STEP: float = 3.0
const JOIN_MARGIN: float = 8.0
const RAMP_MARGIN: float = 6.0
const CLEARANCE: float = 0.20
const FLOOR_REACH: float = 0.45
const MIN_UP: float = 0.30
const MIN_BOT_RADIUS: float = 250.0

## Nominal metres along the centre line of the current road.
@export_range(12.0, 40.0, 1.0) var distance: float = 28.0
## Searches first after nominal, then just before it, regardless of jumps/air.
@export var always_find_safe: bool = false


class Landing:
	var where: Transform3D
	var along: float
	var rotation: Basis
	var route: int = -1


func can_start(powers: RacePowers, index: int) -> bool:
	if always_find_safe:
		return true
	return find_landing(powers, index) != null


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var landing := find_landing(powers, index)
	if landing == null:
		return
	var race := powers.race
	var kart := race.karts[index]
	var before := kart.state.transform
	var vel := landing.rotation * kart.state.velocity
	if always_find_safe and not kart.is_grounded():
		var up := landing.where.basis.y.normalized()
		vel -= up * minf(0.0, vel.dot(up))
	var from := race.track_distance(index)
	# A missed checkpoint stays missed even if we can land farther along the road.
	var credited_from := from if race.can_teleport_on_road(index, from) else landing.along
	powers.teleport_kart(index, landing.where, vel, credited_from, landing.along, landing.route)
	powers.kart_teleported.emit(index, before, landing.where, power.color)


## Used only for a bot's voluntary use. A shot from behind gives it a
## reason to jump even on a bend.
func straight_ahead(race: RaceManager, index: int) -> bool:
	var kart := race.karts[index]
	var path := race.track.path
	var from := race.track_distance(index)
	var route := race.track_route(index)
	var frame := path.frame_at(from, route)
	if kart.state.drift_direction != 0 or kart.state.transform.basis.z.dot(frame.basis.z) < 0.98:
		return false
	var span := distance / path.stretch_at(from, route)
	if route == 0:
		return path.tightest_radius_between(from, from + span) >= MIN_BOT_RADIUS
	var start := fposmod(from - path.branch_starts[route - 1], path.total_length) * path.stretch_at(from, route)
	# Branches are open paths. Stay on this one before looking for a bend.
	var branch := path.branches[route - 1]
	return start + distance < branch.total_length \
			and branch.tightest_radius_between(start, start + distance) >= MIN_BOT_RADIUS


func find_landing(powers: RacePowers, index: int) -> Landing:
	var race := powers.race
	var track := race.track
	if track == null:
		return null
	if always_find_safe:
		return _find_safe_anywhere(powers, index)
	var kart := race.karts[index]
	if not on_road_for_teleport(powers, index):
		return null
	var path := track.path
	var from := race.track_distance(index)
	var route := race.track_route(index)
	var stretch := path.stretch_at(from, route)
	var span := distance / stretch
	if span >= path.total_length * 0.5 or not road_allows(track, from, span, route):
		return null
	var start := path.frame_at(from, route)
	var offset := (kart.state.transform.origin - start.origin).dot(start.basis.x)
	var shape := chassis_shape(kart)
	var travel := distance
	while true:
		var landing := try_landing(powers, index, from + travel / stretch, start, offset, shape)
		if landing != null:
			return landing
		if travel <= MIN_DISTANCE:
			break
		travel = maxf(MIN_DISTANCE, travel - RETREAT_STEP)
	return null


func _find_safe_anywhere(powers: RacePowers, index: int) -> Landing:
	var race := powers.race
	var track := race.track
	var kart := race.karts[index]
	var path := track.path
	var from := race.track_distance(index)
	var route := race.track_route(index)
	var stretch := path.stretch_at(from, route)
	var start := path.frame_at(from, route)
	var offset := (kart.state.transform.origin - start.origin).dot(start.basis.x)
	var shape := chassis_shape(kart)
	var step := 1.0
	var landing := _try_safe_spot(powers, index, from, start, route, stretch, offset, shape, distance)
	if landing != null:
		return landing
	var max_after := minf(distance + 120.0, path.total_length * 0.45 * stretch)
	var probe := distance + step
	while probe <= max_after:
		landing = _try_safe_spot(powers, index, from, start, route, stretch, offset, shape, probe)
		if landing != null:
			return landing
		probe += step
	probe = distance - step
	while probe >= 2.0:
		landing = _try_safe_spot(powers, index, from, start, route, stretch, offset, shape, probe)
		if landing != null:
			return landing
		probe -= step
	return null


func _try_safe_spot(powers: RacePowers, index: int, from: float, start: Transform3D, route: int,
		stretch: float, offset: float, shape: PhysicsShapeQueryParameters3D, travel: float) -> Landing:
	var race := powers.race
	var track := race.track
	var path := track.path
	var along := fposmod(from + travel / stretch, path.total_length)
	var target_route := route if route == 0 or path.on_branch(along, route) else 0
	if path.is_two_way(along, target_route):
		return null
	if not _spot_allows_landing(track, along, target_route):
		return null
	var candidate := try_landing(powers, index, from + travel / stretch, start, offset, shape,
			Vector2(-INF, INF), target_route, true)
	if candidate == null:
		return null
	var speed := powers.race.karts[index].state.velocity.length()
	if not powers.race.karts[index].is_grounded() and speed > 0.1:
		var dest_frame := path.frame_at(candidate.along, target_route)
		candidate.rotation = dest_frame.basis * powers.race.karts[index].state.transform.basis.transposed()
	return candidate


static func _spot_allows_landing(track: Track, along: float, route: int) -> bool:
	var path := track.path
	if path.frame_at(along, route).basis.y.y < MIN_UP:
		return false
	var definition := track.definition
	var length := path.total_length
	for i: int in path.branches.size():
		if _near_join(along, 0.0, path.branch_starts[i], length) \
				or _near_join(along, 0.0, path.branch_ends[i], length):
			return false
	if definition.has_shortcut() and (_near_join(along, 0.0, definition.shortcut_from, length) \
			or _near_join(along, 0.0, definition.shortcut_to, length)):
		return false
	var local := path if route == 0 else path.branches[route - 1]
	var pos := along if route == 0 else fposmod(along - path.branch_starts[route - 1], length) \
			* path.stretch_at(along, route)
	var segments := definition.segments if route == 0 else definition.branches[route - 1].segments
	for i: int in segments.size():
		if segments[i].ramp_height <= 0.0:
			continue
		var bounds := local.segment_range(i)
		var middle := (bounds.x + bounds.y) * 0.5
		var radius := segments[i].ramp_length * 0.5 + RAMP_MARGIN
		if fposmod(middle - pos + radius, local.total_length) <= 2.0 * radius:
			return false
	return true


## True when kart `index` stands cleanly on a plain, forward, single-way road
## away from fork joins, ramps, shortcuts and holding effects.
static func is_kart_on_safe_road(powers: RacePowers, index: int) -> bool:
	var race := powers.race
	var track := race.track
	var kart := race.karts[index]
	if track == null or not kart.is_grounded() or powers.is_taken_over(index) \
			or powers.is_springing(index) or powers.is_grappling(index):
		return false
	var path := track.path
	var along := race.track_distance(index)
	var route := race.track_route(index)
	if not race.can_teleport_on_road(index, along):
		return false
	if path.is_two_way(along, route):
		return false
	var frame := path.frame_at(along, route)
	if frame.basis.y.y < MIN_UP:
		return false
	var xform := kart.state.transform
	var offset := (xform.origin - frame.origin).dot(frame.basis.x)
	var road_half := track.definition.road_width * 0.5
	if absf(offset) > road_half + CLEARANCE or xform.basis.z.dot(frame.basis.z) <= 0.0 \
			or absf((xform.origin - frame.origin).dot(frame.basis.y) - kart.rest_height()) > FLOOR_REACH:
		return false
	if _on_shortcut(track, xform.origin - frame.basis.y * kart.rest_height()):
		return false
	var length := path.total_length
	for i: int in path.branches.size():
		if _near_join(along, 0.0, path.branch_starts[i], length) \
				or _near_join(along, 0.0, path.branch_ends[i], length):
			return false
	var definition := track.definition
	if definition.has_shortcut() and (_near_join(along, 0.0, definition.shortcut_from, length) \
			or _near_join(along, 0.0, definition.shortcut_to, length)):
		return false
	var local := path if route == 0 else path.branches[route - 1]
	var pos := along if route == 0 else fposmod(along - path.branch_starts[route - 1], length) \
			* path.stretch_at(along, route)
	var segments := definition.segments if route == 0 else definition.branches[route - 1].segments
	for i: int in segments.size():
		if segments[i].ramp_height <= 0.0:
			continue
		var bounds := local.segment_range(i)
		var middle := (bounds.x + bounds.y) * 0.5
		var radius := segments[i].ramp_length * 0.5 + RAMP_MARGIN
		if fposmod(middle - pos + radius, local.total_length) <= 2.0 * radius:
			return false
	return true


## Shared by the road jump and rift; fixed scenery is checked separately.
static func chassis_shape(kart: Kart) -> PhysicsShapeQueryParameters3D:
	var shape := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = kart.stats.chassis_size + Vector3.ONE * CLEARANCE
	shape.shape = box
	shape.collision_mask = PhysicsLayers.WORLD
	return shape


static func on_road_for_teleport(powers: RacePowers, index: int) -> bool:
	var race := powers.race
	var track := race.track
	var kart := race.karts[index]
	if track == null or not kart.is_grounded() or powers.is_taken_over(index) or powers.is_springing(index):
		return false
	var path := track.path
	var from := race.track_distance(index)
	var route := race.track_route(index)
	if not race.can_teleport_on_road(index, from):
		return false
	var start := path.frame_at(from, route)
	var xform := kart.state.transform
	var offset := (xform.origin - start.origin).dot(start.basis.x)
	var road_half := track.definition.road_width * 0.5
	if absf(offset) > road_half + CLEARANCE or xform.basis.z.dot(start.basis.z) <= 0.0 \
			or absf((xform.origin - start.origin).dot(start.basis.y) - kart.rest_height()) > FLOOR_REACH:
		return false
	return not _on_shortcut(track, xform.origin - start.basis.y * kart.rest_height())


static func try_landing(powers: RacePowers, index: int, along: float, start: Transform3D,
		offset: float, shape: PhysicsShapeQueryParameters3D, outlet := Vector2(-INF, INF),
		landing_route: int = -1, align_airborne: bool = false) -> Landing:
	var race := powers.race
	var track := race.track
	var kart := race.karts[index]
	var route := race.track_route(index) if landing_route < 0 else landing_route
	var frame := track.path.frame_at(along, route)
	var rotation := frame.basis * start.basis.transposed()
	var basis := frame.basis.orthonormalized() if align_airborne and not kart.is_grounded() \
			else (rotation * kart.state.transform.basis).orthonormalized()
	var half := kart.stats.chassis_size * 0.5
	var extent := absf(basis.x.dot(frame.basis.x)) * half.x + absf(basis.y.dot(frame.basis.x)) * half.y \
			+ absf(basis.z.dot(frame.basis.x)) * half.z
	var room := track.definition.road_width * 0.5 - extent - CLEARANCE
	var low := maxf(-room, outlet.x)
	var high := minf(room, outlet.y)
	if low > high:
		return null
	var centre := clampf(offset, low, high)
	var inward := -1.0 if centre > 0.0 else 1.0
	var space := track.get_world_3d().direct_space_state
	for shift: float in [0.0, 1.5 * inward, -1.5 * inward, 3.0 * inward, -3.0 * inward]:
		var across := centre + shift
		if across < low or across > high:
			continue
		var foot := frame.origin + frame.basis.x * across
		var reach := frame.basis.y * FLOOR_REACH
		var ray := PhysicsRayQueryParameters3D.create(foot + reach, foot - reach, PhysicsLayers.WORLD)
		ray.hit_back_faces = false
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or not hit["collider"] is TrackSurface:
			continue
		var normal: Vector3 = hit["normal"]
		if normal.dot(frame.basis.y) < 0.75:
			continue
		var ground: Vector3 = hit["position"]
		var position := ground + frame.basis.y * kart.rest_height()
		var found := track.path.locate(position, fposmod(along, track.path.total_length))
		var correction := wrapf(found[0] - along, -track.path.total_length * 0.5, track.path.total_length * 0.5)
		if int(found[1]) != route or absf(correction) > FLOOR_REACH:
			continue
		shape.transform = Transform3D(basis, position)
		if not powers.landing_is_clear(index, position, CLEARANCE) or not space.intersect_shape(shape, 1).is_empty():
			continue
		var landing := Landing.new()
		landing.where = shape.transform
		landing.along = along + correction
		landing.rotation = rotation
		landing.route = landing_route
		return landing
	return null


static func road_allows(track: Track, from: float, span: float, route: int) -> bool:
	var path := track.path
	var definition := track.definition
	var length := path.total_length
	for i: int in path.branches.size():
		if _near_join(from, span, path.branch_starts[i], length) or _near_join(from, span, path.branch_ends[i], length):
			return false
	if definition.has_shortcut() and (_near_join(from, span, definition.shortcut_from, length) \
			or _near_join(from, span, definition.shortcut_to, length)):
		return false
	var local := path
	var start := from
	var travel := span
	var segments := definition.segments
	if route > 0:
		local = path.branches[route - 1]
		var stretch := path.stretch_at(from, route)
		start = fposmod(from - path.branch_starts[route - 1], length) * stretch
		travel = span * stretch
		segments = definition.branches[route - 1].segments
		if start + travel >= local.total_length:
			return false
	for i: int in segments.size():
		if segments[i].ramp_height <= 0.0:
			continue
		var bounds := local.segment_range(i)
		var middle := (bounds.x + bounds.y) * 0.5
		var radius := segments[i].ramp_length * 0.5 + RAMP_MARGIN
		if fposmod(middle - start + radius, local.total_length) <= travel + 2.0 * radius:
			return false
	var steps := ceili(travel / TrackPath.SAMPLE_STEP)
	for i: int in range(steps + 1):
		if local.frame_at(start + travel * i / steps).basis.y.y < MIN_UP:
			return false
	return true


static func _near_join(from: float, span: float, join: float, length: float) -> bool:
	return fposmod(join - from + JOIN_MARGIN, length) <= span + 2.0 * JOIN_MARGIN


## The grey circuit's shortcut has no track_route index of its own.
static func _on_shortcut(track: Track, foot: Vector3) -> bool:
	var definition := track.definition
	if not definition.has_shortcut():
		return false
	var a := track.path.frame_at(definition.shortcut_from).origin
	var b := track.path.frame_at(definition.shortcut_to).origin
	var closest := Geometry3D.get_closest_point_to_segment(foot, a, b)
	return foot.distance_to(closest) <= definition.shortcut_width * 0.5
