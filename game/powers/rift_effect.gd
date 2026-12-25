class_name RiftEffect
extends PowerEffect
## Opens an entry portal just ahead of the launcher on the road for `duration`
## seconds; every kart that drives through it exits `distance` metres further
## along the same road via RacePowers.teleport_kart(), keeping its speed
## rotated along the exit road. Reuses TeleportEffect's prudent road and
## landing checks: if the exit is unsafe, it does not open and the ulti gauge
## stays full. Crossing is not a strike().

const ENTRANCE_LEAD: float = 12.0
const MIN_BOT_RADIUS: float = 55.0
const BOT_EXTRA_CHECK: float = 10.0

@export_range(12.0, 80.0, 1.0) var distance: float = 50.0
@export_range(0.5, 10.0, 0.1) var duration: float = 3.0
@export_range(2.0, 10.0, 0.2) var portal_width: float = 5.0
@export_range(1.5, 5.0, 0.1) var portal_height: float = 2.4


class Open:
	var entrance_along: float
	var exit_along: float
	var route: int
	var low: float
	var high: float
	var exit_offset: float
	var entrance_frame: Transform3D
	var exit_frame: Transform3D


func can_start(powers: RacePowers, index: int) -> bool:
	return find_open(powers, index) != null


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var opened := find_open(powers, index)
	if opened == null:
		return
	powers.add_rift(self, power, index, opened)
	powers.add_lasting(index, power, self, maxi(1, Simulation.ticks(duration)), index)


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


## Validates the launcher's pose, the road span up to the exit, the entrance
## road surface, and a safe landing at the exit 50 m ahead of the entrance.
func find_open(powers: RacePowers, index: int) -> Open:
	if not TeleportEffect.on_road_for_teleport(powers, index):
		return null
	var race := powers.race
	var track := race.track
	var path := track.path
	var kart := race.karts[index]
	var from := race.track_distance(index)
	var route := race.track_route(index)
	var stretch := path.stretch_at(from, route)
	var entrance_span := ENTRANCE_LEAD / stretch
	var entrance_along := fposmod(from + entrance_span, path.total_length)
	var exit_stretch := path.stretch_at(entrance_along, route)
	var total_span := entrance_span + distance / exit_stretch
	if total_span >= path.total_length * 0.5 or not TeleportEffect.road_allows(track, from, total_span, route):
		return null
	var start := path.frame_at(from, route)
	var kart_offset := (kart.state.transform.origin - start.origin).dot(start.basis.x)
	var road_half := track.definition.road_width * 0.5
	var half := minf(portal_width * 0.5, road_half)
	var bound := maxf(road_half - half, 0.0)
	var centre := clampf(kart_offset, -bound, bound)
	var ent_frame := path.frame_at(entrance_along, route)
	var ent_foot := ent_frame.origin + ent_frame.basis.x * centre
	var ground := _road_ground(track, ent_foot, ent_frame.basis.y, entrance_along, route)
	if is_nan(ground.x):
		return null
	var exit_along_raw := from + total_span
	var exit_along := fposmod(exit_along_raw, path.total_length)
	var landing := TeleportEffect.try_landing(powers, index, exit_along_raw, ent_frame, centre,
			TeleportEffect.chassis_shape(kart), Vector2(-bound, bound))
	if landing == null:
		return null
	var exit_offset := path.lateral_offset(landing.where.origin, exit_along, route)
	var exit_frame := path.frame_at(exit_along, route)
	var exit_ground := landing.where.origin - exit_frame.basis.y * kart.rest_height()
	var opened := Open.new()
	opened.entrance_along = entrance_along
	opened.exit_along = exit_along
	opened.route = route
	opened.low = centre - half
	opened.high = centre + half
	opened.exit_offset = exit_offset
	opened.entrance_frame = Transform3D(ent_frame.basis.orthonormalized(), ground)
	opened.exit_frame = Transform3D(exit_frame.basis.orthonormalized(), exit_ground)
	return opened


## Checks if kart `index` crossed `rift`'s entrance plane moving from `from`
## to `to` on the same route, passage and direction, and teleports it to the
## exit 50 m ahead.
func cross(powers: RacePowers, rift: RacePowers.Rift, index: int, from: Vector3, to: Vector3) -> bool:
	if rift.crossed[index] != 0 or powers._has_finished(index):
		return false
	var race := powers.race
	if race.track_route(index) != rift.route:
		return false
	var path := race.track.path
	var kart_along := race.track_distance(index)
	if absf(wrapf(kart_along - rift.along, -path.total_length * 0.5, path.total_length * 0.5)) > TrackPath.SAME_PLACE:
		return false
	var origin := rift.frame.origin
	var ahead := -rift.frame.basis.z
	var before_d := (from - origin).dot(ahead)
	var after_d := (to - origin).dot(ahead)
	if before_d >= 0.0 or after_d < 0.0:
		return false
	var kart := race.karts[index]
	var share := before_d / (before_d - after_d)
	var cross_pos := from.lerp(to, share)
	var across := (cross_pos - origin).dot(rift.frame.basis.x)
	var up := (cross_pos - origin).dot(rift.frame.basis.y)
	if absf(across) > rift.half_width() + kart.stats.chassis_size.x * 0.4 \
			or up < -0.5 or up > portal_height + 0.5:
		return false
	if kart.state.transform.basis.z.dot(rift.frame.basis.z) <= 0.0 \
			or not TeleportEffect.on_road_for_teleport(powers, index):
		return false
	var start := path.frame_at(kart_along, rift.route)
	var half := rift.half_width()
	var outlet := Vector2(rift.exit_offset - half, rift.exit_offset + half)
	var landing := TeleportEffect.try_landing(powers, index, rift.exit_along, start,
			rift.exit_offset + across, TeleportEffect.chassis_shape(kart), outlet)
	if landing == null:
		return false
	rift.crossed[index] = 1
	var before_xform := kart.state.transform
	var span := fposmod(landing.along - kart_along, path.total_length)
	powers.teleport_kart(index, landing.where, landing.rotation * kart.state.velocity,
			kart_along, kart_along + span, rift.route)
	powers.kart_teleported.emit(index, before_xform, landing.where, rift.power.color)
	return true


## Used by bots: looks for a long, smooth stretch ahead where opening the
## rift is safe.
func straight_ahead(powers: RacePowers, index: int) -> bool:
	if find_open(powers, index) == null:
		return false
	var race := powers.race
	var kart := race.karts[index]
	if kart.state.drift_direction != 0:
		return false
	var path := race.track.path
	var from := race.track_distance(index)
	var route := race.track_route(index)
	var frame := path.frame_at(from, route)
	if kart.state.transform.basis.z.dot(frame.basis.z) < 0.96:
		return false
	var stretch := path.stretch_at(from, route)
	var check_dist := ENTRANCE_LEAD + distance + BOT_EXTRA_CHECK
	var span := check_dist / stretch
	if route == 0:
		return path.tightest_radius_between(from, from + span) >= MIN_BOT_RADIUS
	var start := fposmod(from - path.branch_starts[route - 1], path.total_length) * stretch
	var branch := path.branches[route - 1]
	return start + check_dist < branch.total_length \
			and branch.tightest_radius_between(start, start + check_dist) >= MIN_BOT_RADIUS


static func _road_ground(track: Track, foot: Vector3, up: Vector3, along: float, route: int) -> Vector3:
	var reach := up * TeleportEffect.FLOOR_REACH
	var ray := PhysicsRayQueryParameters3D.create(foot + reach, foot - reach, PhysicsLayers.WORLD)
	ray.hit_back_faces = false
	var hit := track.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or not hit["collider"] is TrackSurface:
		return Vector3(NAN, NAN, NAN)
	var normal: Vector3 = hit["normal"]
	if normal.dot(up) < 0.75:
		return Vector3(NAN, NAN, NAN)
	var ground: Vector3 = hit["position"]
	var found := track.path.locate(ground, along)
	var correction := wrapf(found[0] - along, -track.path.total_length * 0.5, track.path.total_length * 0.5)
	if int(found[1]) != route or absf(correction) > TeleportEffect.FLOOR_REACH:
		return Vector3(NAN, NAN, NAN)
	return ground
