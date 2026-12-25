class_name BoomerangEffect
extends RicochetEffect
## Uses the rolling shot's floor, border and wall checks on both passes.

@export_range(0.1, 3.0, 0.05) var outbound_time: float = 1.0
@export_range(1.0, 80.0, 0.5) var return_speed: float = 46.0


func _launch_heading(powers: RacePowers, index: int) -> Vector3:
	var race := powers.race
	var tangent := -race.track.path.frame_at(race.track_distance(index), race.track_route(index)).basis.z
	var nose := super._launch_heading(powers, index)
	return tangent if nose.dot(tangent) >= 0.0 else -tangent


func prepare(powers: RacePowers, shot: RacePowers.Hazard, where: Vector3, heading: Vector3,
		copy: RacePowers.Decoy = null) -> bool:
	if not super.prepare(powers, shot, where, heading, copy) or shot.direction == 0.0:
		return false
	shot.bounces_left = 0
	shot.owner_safe_until = shot.end_tick
	return true


func speed_at(shot: RacePowers.Hazard, tick: int) -> float:
	var outbound_ticks := Simulation.ticks(outbound_time)
	var age := tick - shot.born_tick
	if age >= outbound_ticks:
		return return_speed
	# Midpoint of each tick: on a flat straight the integral is speed × time / 2.
	return speed * (1.0 - (float(age) + 0.5) / float(outbound_ticks))


func advance(powers: RacePowers, shot: RacePowers.Hazard) -> bool:
	var race := powers.race
	if not shot.returning and race.tick >= shot.born_tick + Simulation.ticks(outbound_time):
		shot.returning = true
		shot.pass_hits.clear()
		shot.direction = -shot.direction
	var travel := speed_at(shot, race.tick) * Simulation.DT
	if travel <= 0.0:
		return false
	if not shot.returning:
		var path := race.track.path
		shot.heading = -path.frame_at(shot.along, shot.route).basis.z * shot.direction
		return _advance(powers, shot, travel)
	return _advance_return(powers, shot, travel)


func _advance_return(powers: RacePowers, shot: RacePowers.Hazard, travel: float) -> bool:
	var race := powers.race
	var path := race.track.path
	if shot.owner < 0:
		shot.heading = -path.frame_at(shot.along, shot.route).basis.z * shot.direction
		return _advance(powers, shot, travel)
	if shot.owner >= race.karts.size() or race.is_eliminated(shot.owner):
		return false
	var track := race.track
	var owner_kart := race.karts[shot.owner]
	var owner_pos := owner_kart.state.transform.origin
	var catch_reach := owner_kart.stats.chassis_size.length() * 0.5 + radius + 0.3
	if shot.position.distance_to(owner_pos) <= catch_reach:
		return false
	var owner_route := race.track_route(shot.owner)
	if shot.route != owner_route:
		if shot.route == 0 and owner_route > 0 and path.on_branch(shot.along, owner_route):
			shot.route = owner_route
			shot.offset = path.lateral_offset(shot.position, shot.along, shot.route)
		elif shot.route > 0 and not path.on_branch(shot.along, shot.route):
			shot.route = 0
			shot.offset = path.lateral_offset(shot.position, shot.along, shot.route)
	var owner_along := race.track_distance(shot.owner)
	var length := path.total_length
	var along_delta := wrapf(owner_along - shot.along, -length * 0.5, length * 0.5)
	var stretch := maxf(1.0 - shot.offset * path.curvature_at(shot.along, shot.route), 0.25) \
			* path.stretch_at(shot.along, shot.route)
	var road_gap := absf(along_delta) * stretch
	var owner_offset := path.lateral_offset(owner_pos, owner_along, shot.route)
	var next_pos: Vector3
	if shot.position.distance_to(owner_pos) <= 14.0 and absf(road_gap) <= 18.0:
		var to_owner := owner_pos - shot.position
		var step_len := minf(travel, to_owner.length())
		next_pos = shot.position + to_owner.normalized() * step_len
		var loc := path.locate(next_pos, shot.along)
		shot.along = loc[0]
		shot.offset = path.lateral_offset(next_pos, shot.along, shot.route)
	else:
		var sign_dir := 1.0 if along_delta >= 0.0 else -1.0
		shot.direction = sign_dir
		var fwd_step := minf(travel, maxf(0.5, road_gap))
		var lat_diff := owner_offset - shot.offset
		var max_lat := travel * 0.65
		shot.offset += clampf(lat_diff, -max_lat, max_lat)
		var frame := path.frame_at(shot.along, shot.route)
		shot.along = fposmod(shot.along + sign_dir * fwd_step * frame.basis.z.slide(Vector3.UP).length() / stretch, length)
		var next_frame := path.frame_at(shot.along, shot.route)
		next_pos = next_frame.origin + next_frame.basis.x * shot.offset + next_frame.basis.y * radius
		var hit := powers.ground_hit_from(next_pos, maxf(next_pos.y, shot.position.y) + 4.0, 10.0)
		if not hit.is_empty() and hit["collider"] is TrackSurface:
			next_pos.y = (hit["position"] as Vector3).y + radius
	var contact := _first_wall(powers, shot.position, next_pos, shot.owner)
	if not contact.is_empty():
		var wall := contact["wall"] as RacePowers.Wall
		if wall != null:
			wall.hits_left -= 1
		return false
	shot.position = next_pos
	var move := shot.position - shot.previous
	if move.length_squared() > 1e-6:
		shot.heading = move.normalized()
	return true


func _road_step(path: TrackPath, shot: RacePowers.Hazard, _heading: Vector3, travel: float) -> PackedFloat64Array:
	var frame := path.frame_at(shot.along, shot.route)
	var stretch := maxf(1.0 - shot.offset * path.curvature_at(shot.along, shot.route), 0.25) \
			* path.stretch_at(shot.along, shot.route)
	var along := fposmod(shot.along + shot.direction * travel * frame.basis.z.slide(Vector3.UP).length() / stretch,
			path.total_length)
	return PackedFloat64Array([along, shot.offset])
