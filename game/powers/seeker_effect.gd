class_name SeekerEffect
extends RicochetEffect
## Guided shot locked onto the common target (ahead at any distance, or behind
## if in 1st). Arrives in <= 4 s across forks, sharp bends, slopes, shoulders
## and ramps; countered only by timed Spring/Dash, Shield or untouchable guard.

const FINAL_CAP_DISTANCE: float = 18.0
const MAX_CONTACT_GAP: float = 10.0
const TARGET_ARRIVAL: float = 3.4
const FINAL_CLOSING_CAP: float = 24.0
const COAST_DISTANCE: float = 6.0

@export_range(0.5, 20.0, 0.5) var lateral_speed: float = 8.0


func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func can_start_aimed_back(_powers: RacePowers, _index: int) -> bool:
	return true


func _launch_heading(powers: RacePowers, index: int) -> Vector3:
	var race := powers.race
	return -race.track.path.frame_at(race.track_distance(index), race.track_route(index)).basis.z


func _fire_shots(powers: RacePowers, index: int, power: PowerDef, _aim_back: bool) -> void:
	var kart := powers.race.karts[index]
	var forward := _launch_heading(powers, index)
	var aimed := powers.targets(index, RacePowers.Target.AHEAD_OR_BEHIND)
	if not aimed.is_empty() and powers.race.progress != null:
		if powers.race.progress.places[aimed[0]] > powers.race.progress.places[index]:
			forward = -forward
	var start := _muzzle(kart, forward)
	powers.add_hazard(self, power, index, start, forward, false)


func prepare(powers: RacePowers, shot: RacePowers.Hazard, where: Vector3, _heading: Vector3,
		copy: RacePowers.Decoy = null) -> bool:
	if shot.owner < 0:
		return false
	var race := powers.race
	var path := race.track.path
	var from := where
	var target := -1
	if copy == null:
		var kart := race.karts[shot.owner]
		from = kart.state.transform.origin
		shot.route = race.track_route(shot.owner)
		shot.along = race.track_distance(shot.owner)
		var aimed := powers.targets(shot.owner, RacePowers.Target.AHEAD_OR_BEHIND)
		if aimed.is_empty():
			return false
		target = aimed[0]
		shot.target_index = target
		var target_ahead := race.progress == null or race.progress.places[target] < race.progress.places[shot.owner]
		shot.target_decoy = decoy_ahead(powers, shot.owner, target) if target_ahead else null
		shot.direction = 1.0 if target_ahead else -1.0
	else:
		from = copy.frame.origin
		shot.route = copy.route
		shot.along = copy.along
		target = _target_from(race, shot.owner, copy.along, copy.route, copy.frame.origin)
		if target < 0:
			return false
		shot.target_index = target
		shot.target_decoy = null
		shot.direction = 1.0
	if shot.target_decoy != null:
		shot.target_index = -1
		if not super.prepare(powers, shot, where, _heading, copy):
			return false
		shot.bounces_left = 0
		shot.end_tick = shot.born_tick + Simulation.ticks(1.25)
		shot.owner_safe_until = shot.end_tick
		return true
	var frame := path.frame_at(shot.along, shot.route)
	shot.offset = (from - frame.origin).dot(frame.basis.x)
	var stretch := maxf(1.0 - shot.offset * path.curvature_at(shot.along, shot.route), 0.25) \
			* path.stretch_at(shot.along, shot.route)
	var lead := (where - from).dot(-frame.basis.z * shot.direction)
	if lead > 0.0:
		shot.along = fposmod(shot.along + shot.direction * lead / stretch, path.total_length)
	frame = path.frame_at(shot.along, shot.route)
	shot.position = frame.origin + frame.basis.x * shot.offset + frame.basis.y * radius
	var hit := powers.ground_hit_from(shot.position, maxf(from.y, shot.position.y) + 4.0, 10.0)
	if not hit.is_empty() and hit["collider"] is TrackSurface:
		shot.position.y = (hit["position"] as Vector3).y + radius
	elif not powers.race.karts[shot.owner].is_grounded():
		shot.position.y = from.y
	if not _first_wall(powers, from, shot.position, shot.owner).is_empty():
		shot.along = race.track_distance(shot.owner) if copy == null else copy.along
		shot.position = from
	shot.previous = shot.position
	shot.heading = (-frame.basis.z * shot.direction).normalized()
	shot.bounces_left = 0
	shot.seeker_coasting = false
	shot.owner_safe_until = shot.end_tick
	return true


func decoy_ahead(powers: RacePowers, owner: int, target: int,
		believes: Callable = Callable()) -> RacePowers.Decoy:
	if powers.decoys.is_empty():
		return null
	var race := powers.race
	var path := race.track.path
	var along := race.track_distance(owner)
	var route := race.track_route(owner)
	var reach := speed * lifetime
	var on_ribbon := func(decoy: RacePowers.Decoy) -> bool:
		var gap := fposmod(decoy.along - along, path.total_length)
		return (not believes.is_valid() or believes.call(decoy)) \
				and gap * path.stretch_at(along, route) <= 60.0 \
				and not _crosses_fork(path, along, gap)
	return powers.aimed_decoy(owner, reach, 1.0, 0.73, target, on_ribbon)


func target_ahead(race: RaceManager, owner: int) -> int:
	return _target_from(race, owner, race.track_distance(owner), race.track_route(owner),
			race.karts[owner].state.transform.origin)


func _target_from(race: RaceManager, owner: int, along: float, _route: int, _from: Vector3) -> int:
	var aimed := race.powers.targets(owner, RacePowers.Target.AHEAD_OR_BEHIND)
	if not aimed.is_empty():
		return aimed[0]
	var path := race.track.path
	var nearest := INF
	var target := -1
	for index: int in race.karts.size():
		if index == owner or (race.progress != null and race.progress.is_out(index)) \
				or race.powers.isolated_apart(owner, index):
			continue
		var gap := fposmod(race.track_distance(index) - along, path.total_length)
		if gap > 0.0 and gap < nearest:
			nearest = gap
			target = index
	return target


func _crosses_fork(path: TrackPath, from: float, gap: float) -> bool:
	for fork: int in path.branch_starts.size():
		for join: float in [path.branch_starts[fork], path.branch_ends[fork]]:
			if fposmod(join - from, path.total_length) <= gap:
				return true
	return false


func advance(powers: RacePowers, shot: RacePowers.Hazard) -> bool:
	var race := powers.race
	if shot.target_decoy != null:
		return _advance_decoy(powers, shot)
	var target := shot.target_index
	if target < 0 or powers.has_finished_slot(target) or powers.isolated_apart(shot.owner, target):
		return false
	var path := race.track.path
	var kart := race.karts[target]
	var there := race.track_distance(target)
	var route := race.track_route(target)
	var target_pos := kart.state.transform.origin
	_follow_route(path, shot, route)
	var gap := wrapf(there - shot.along, -path.total_length * 0.5, path.total_length * 0.5)
	var nearby := shot.route == route and absf(gap) <= FINAL_CAP_DISTANCE
	var distance := (maxf(0.0, gap * shot.direction) if nearby else
			fposmod((there - shot.along) * shot.direction, path.total_length)) * path.stretch_at(shot.along, shot.route)
	var frame := path.frame_at(shot.along, shot.route)
	var target_speed := maxf(0.0, kart.state.velocity.dot(-frame.basis.z * shot.direction))
	var elapsed := float(race.tick - shot.born_tick) * Simulation.DT
	var pursuit_speed := maxf(speed, target_speed + distance / maxf(0.15, TARGET_ARRIVAL - elapsed))
	if nearby:
		pursuit_speed = minf(pursuit_speed, maxf(speed, target_speed + FINAL_CLOSING_CAP))
	var travel := pursuit_speed * Simulation.DT
	shot.seeker_coasting = nearby and distance <= COAST_DISTANCE
	var dashing := shot.seeker_coasting and _is_dashing(kart)
	var wanted := path.lateral_offset(target_pos, there, route)
	var lateral := 0.0
	if not dashing:
		var step := maxf(lateral_speed, pursuit_speed * 0.4) * Simulation.DT
		lateral = clampf(wanted - shot.offset, -step, step)
		shot.offset += lateral
	var forward := sqrt(maxf(0.0, travel * travel - lateral * lateral))
	var target_reached := nearby and distance <= forward + kart.stats.chassis_size.z * 0.5 + radius
	var deadline := race.tick + 1 >= shot.born_tick + Simulation.ticks(4.0)
	var steps := maxi(1, ceili(forward / MAX_STEP))
	for _step: int in steps:
		var current := path.frame_at(shot.along, shot.route)
		var heading := -current.basis.z * shot.direction
		shot.along = _road_step(path, shot, heading, forward / steps)[0]
		_follow_route(path, shot, route)
	var end_frame := path.frame_at(shot.along, shot.route)
	var next := centre(end_frame, shot.offset)
	var contact := _first_wall(powers, shot.position, next, shot.owner)
	if not contact.is_empty():
		var wall := contact["wall"] as RacePowers.Wall
		wall.hits_left -= 1
		return false
	shot.position = next
	var motion := shot.position - shot.previous
	if not motion.is_zero_approx():
		shot.heading = motion.normalized()
	if target_reached or deadline:
		var dash_missed := dashing and not powers.touches(kart, shot.previous, shot.position, radius)
		if not dash_missed and not powers._spring_clears(target, shot):
			powers.strike(target, RacePowers.Strike.new(shot.owner, shot.power, self, shot))
		return false
	return true


func _follow_route(path: TrackPath, shot: RacePowers.Hazard, route: int) -> void:
	if shot.route > 0 and not path.on_branch(shot.along, shot.route):
		shot.route = 0
	if shot.route == 0 and route > 0 and path.on_branch(shot.along, route):
		shot.route = route


func _is_dashing(kart: Kart) -> bool:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is DashEffect and running.count != 0:
			return true
	return false


## A decoy, including the Clone, retains a last-moment geometric dodge.
func _advance_decoy(powers: RacePowers, shot: RacePowers.Hazard) -> bool:
	var copy := shot.target_decoy
	var path := powers.race.track.path
	if not powers.decoys.has(copy) or copy.end_tick <= powers.race.tick or copy.route != shot.route:
		return false
	var gap := wrapf(copy.along - shot.along, -path.total_length * 0.5, path.total_length * 0.5)
	var distance := gap * path.stretch_at(shot.along, shot.route)
	if gap < -copy.size.z or distance > 60.0 or _crosses_fork(path, shot.along, gap):
		return false
	shot.seeker_coasting = shot.seeker_coasting or distance <= COAST_DISTANCE
	var lateral := 0.0 if shot.seeker_coasting else clampf((copy.offset - shot.offset) / Simulation.DT,
			-3.5, 3.5)
	var decoy_speed := 37.0
	var forward := sqrt(decoy_speed * decoy_speed - lateral * lateral)
	var frame := path.frame_at(shot.along, shot.route)
	shot.heading = (-frame.basis.z * forward + frame.basis.x * lateral).normalized()
	return _advance(powers, shot, decoy_speed * Simulation.DT)


func _road_step(path: TrackPath, shot: RacePowers.Hazard, heading: Vector3, travel: float) -> PackedFloat64Array:
	var frame := path.frame_at(shot.along, shot.route)
	var stretch := maxf(1.0 - shot.offset * path.curvature_at(shot.along, shot.route), 0.25) \
			* path.stretch_at(shot.along, shot.route)
	var along := shot.along - heading.dot(frame.basis.z) * travel * frame.basis.z.slide(Vector3.UP).length() / stretch
	return PackedFloat64Array([fposmod(along, path.total_length), shot.offset + heading.dot(frame.basis.x) * travel])


## Geometric contact checks track gap without rejecting shoulder, slope or fork positions.
func can_touch(race: RaceManager, shot: RacePowers.Hazard, index: int) -> bool:
	if shot.target_decoy == null:
		return index == shot.target_index
	var path := race.track.path
	var gap := wrapf(race.track_distance(index) - shot.along, -path.total_length * 0.5, path.total_length * 0.5)
	return absf(gap) * path.stretch_at(shot.along, shot.route) <= MAX_CONTACT_GAP
