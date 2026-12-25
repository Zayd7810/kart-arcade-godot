class_name RicochetEffect
extends HazardEffect
## A rolling hazard aimed along the nose of the kart. Its heading stays
## straight in the road plane until it meets a wall. Track coordinates
## keep it on its own ribbon, including across bridges and on retraces.

const WALL_MARGIN: float = 0.08 # Allow for the track mesh's chord error.
const FORK_CLEARANCE: float = 12.0
const MIN_UP: float = 0.57 # About 55 degrees of slope or bank.
const CONTACT_MARGIN: float = 0.01
const MAX_STEP: float = 0.5

@export_range(0, 8) var bounces: int = 2
## Allows launching from mid-air onto the track below.
@export var allow_air_launch: bool = true
## An empty fan is a single shot. Values are degrees from the kart's nose.
@export var fan := PackedFloat32Array()


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	_fire_shots(powers, index, power, false)


func fire_aimed_back(powers: RacePowers, index: int, power: PowerDef) -> void:
	_fire_shots(powers, index, power, true)


func _fire_shots(powers: RacePowers, index: int, power: PowerDef, aim_back: bool) -> void:
	var kart := powers.race.karts[index]
	if not allow_air_launch and not kart.is_grounded():
		return
	var frame := kart.state.transform
	var forward := _launch_heading(powers, index)
	if aim_back:
		forward = -forward
	var start := _muzzle(kart, forward)
	var angles := fan if not fan.is_empty() else PackedFloat32Array([0.0])
	for angle: float in angles:
		powers.add_hazard(self, power, index, start, forward.rotated(frame.basis.y, deg_to_rad(angle)), aim_back)


func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func can_start_aimed_back(_powers: RacePowers, _index: int) -> bool:
	return true


## The driver can fire anywhere, but a bot waits for a shot that can leave the muzzle.
func has_clear_muzzle(powers: RacePowers, index: int) -> bool:
	var shot := RacePowers.Hazard.new()
	shot.owner = index
	var forward := _launch_heading(powers, index)
	return prepare(powers, shot, _muzzle(powers.race.karts[index], forward), forward)


func _muzzle(kart: Kart, forward: Vector3) -> Vector3:
	return kart.state.transform.origin + forward * (kart.stats.chassis_size.z * 0.5 + radius + RacePowers.LAUNCH_GAP)


func _launch_heading(powers: RacePowers, index: int) -> Vector3:
	return -powers.race.karts[index].state.transform.basis.z


## Keep the route and the nearby longitudinal coordinates of the launcher.
## Test the short path from the kart to the muzzle so a shot cannot spawn
## through a wall. The floor probe never searches on another level.
func prepare(powers: RacePowers, shot: RacePowers.Hazard, where: Vector3, heading: Vector3,
		copy: RacePowers.Decoy = null) -> bool:
	var race := powers.race
	var path := race.track.path
	var from := where
	if copy != null:
		from = copy.frame.origin
		shot.route = copy.route
		shot.along = copy.along
	elif shot.owner >= 0:
		var kart := race.karts[shot.owner]
		from = kart.state.transform.origin
		shot.route = race.track_route(shot.owner)
		shot.along = race.track_distance(shot.owner)
	else:
		var place := path.locate(where)
		shot.along = place[0]
		shot.route = int(place[1])
	var frame := path.frame_at(shot.along, shot.route)
	var start_offset := (from - frame.origin).dot(frame.basis.x)
	var start := centre(frame, start_offset)
	var next := _coordinates(path, shot.along, shot.route, where)
	frame = path.frame_at(next[0], shot.route)
	var end := centre(frame, next[1])
	var max_up_gap := 8.0 if allow_air_launch else 1.2
	if absf((from - start).dot(Vector3.UP)) > max_up_gap or not _safe(race.track, shot.along, shot.route, start_offset) \
			or not _safe(race.track, next[0], shot.route, next[1]) or not powers.ricochet_path_clear(start, end) \
			or not _first_wall(powers, start, end, shot.owner).is_empty() or not powers.ricochet_supported(end - frame.basis.y * radius):
		return false
	shot.along = next[0]
	shot.offset = next[1]
	shot.position = end
	shot.previous = end
	shot.heading = heading.slide(frame.basis.y).normalized()
	shot.direction = signf(shot.heading.dot(-frame.basis.z))
	shot.bounces_left = bounces
	return not shot.heading.is_zero_approx()


## Sweep in small steps. At a contact, keep the incoming segment for the
## usual hazard and kart tests. The reflected heading is used next tick.
func advance(powers: RacePowers, shot: RacePowers.Hazard) -> bool:
	return _advance(powers, shot, speed * Simulation.DT)


func _advance(powers: RacePowers, shot: RacePowers.Hazard, travel: float) -> bool:
	var track := powers.race.track
	var path := track.path
	var count := maxi(1, ceili(travel / MAX_STEP))
	for step: int in count:
		var frame := path.frame_at(shot.along, shot.route)
		if not _safe(track, shot.along, shot.route, shot.offset):
			return false
		var heading := shot.heading.slide(frame.basis.y).normalized()
		var next := _road_step(path, shot, heading, travel / count)
		var hit_side := 0.0
		var part := 1.0
		var side := signf(next[1])
		var limit := edge_limit(track, next[0], shot.route, side)
		if absf(next[1]) > limit:
			if not has_border(path, shot.along, shot.route, side) or not has_border(path, next[0], shot.route, side) \
					or absf(shot.offset) > limit or is_equal_approx(next[1], shot.offset):
				return false
			part = clampf((side * limit - shot.offset) / (next[1] - shot.offset), 0.0, 1.0)
			hit_side = side
		var end := centre(path.frame_at(next[0], shot.route), next[1])
		var contact := _first_wall(powers, shot.position, end, shot.owner)
		var wall: RacePowers.Wall = null
		var normal := Vector3.ZERO
		if not contact.is_empty() and float(contact["part"]) <= part:
			part = contact["part"]
			wall = contact["wall"]
			normal = contact["normal"]
			if normal.is_zero_approx():
				return false # A wall appeared on top of the shot.
			part = maxf(0.0, part - CONTACT_MARGIN / (travel / count))
		var delta := wrapf(next[0] - shot.along, -path.total_length * 0.5, path.total_length * 0.5)
		var along := fposmod(shot.along + part * delta, path.total_length)
		var offset := lerpf(shot.offset, next[1], part)
		frame = path.frame_at(along, shot.route)
		if wall == null and hit_side != 0.0:
			normal = -frame.basis.x * hit_side
		end = centre(frame, offset)
		if not _safe(track, along, shot.route, offset) or not powers.ricochet_supported(end - frame.basis.y * radius) \
				or not powers.ricochet_path_clear(shot.position, end):
			return false
		shot.along = along
		shot.offset = offset
		shot.position = end
		if not normal.is_zero_approx():
			if wall != null:
				wall.hits_left -= 1
			if shot.bounces_left == 0:
				return false
			normal = normal.slide(frame.basis.y).normalized()
			shot.heading = heading.slide(frame.basis.y).bounce(normal).normalized()
			shot.direction = signf(shot.heading.dot(-frame.basis.z))
			shot.bounces_left -= 1
			powers.hazard_bounced.emit(shot)
			return true
		shot.heading = heading.slide(frame.basis.y).normalized()
		shot.direction = signf(shot.heading.dot(-frame.basis.z))
	return true


func _road_step(path: TrackPath, shot: RacePowers.Hazard, heading: Vector3, travel: float) -> PackedFloat64Array:
	var frame := path.frame_at(shot.along, shot.route)
	return _coordinates(path, shot.along, shot.route, centre(frame, shot.offset) + heading * travel)


func centre(frame: Transform3D, offset: float) -> Vector3:
	return frame.origin + frame.basis.x * offset + frame.basis.y * radius


## Project onto the nearby road plane, using the local radius and the
## branch's ratio of physical length to lap distance. No nearest-road search.
func _coordinates(path: TrackPath, along: float, route: int, point: Vector3) -> PackedFloat64Array:
	var next := along
	var offset := 0.0
	for attempt: int in 3:
		var frame := path.frame_at(next, route)
		var from_centre := point - centre(frame, 0.0)
		offset = from_centre.dot(frame.basis.x)
		if attempt == 2:
			break
		var stretch := maxf(1.0 - offset * path.curvature_at(next, route), 0.25) * path.stretch_at(next, route)
		next = fposmod(next - from_centre.dot(frame.basis.z) * frame.basis.z.slide(Vector3.UP).length() / stretch,
				path.total_length)
	return PackedFloat64Array([next, offset])


static func has_border(path: TrackPath, along: float, route: int, side: float) -> bool:
	return path.inside_side_at(along, route) != side


func edge_limit(track: Track, along: float, route: int, side: float) -> float:
	var definition := track.definition
	var half := definition.road_width * 0.5
	if has_border(track.path, along, route, side):
		var basis := track.path.frame_at(along, route).basis
		var right := basis.x.slide(Vector3.UP)
		var overhang := side * radius * basis.y.dot(right.normalized())
		return half + definition.shoulder_width - (radius + WALL_MARGIN + overhang) / right.length()
	return half - radius


func _safe(track: Track, along: float, route: int, offset: float) -> bool:
	return ribbon_is_safe(track.path, along, route) \
			and absf(offset) <= edge_limit(track, along, route, signf(offset)) + 0.001


static func ribbon_is_safe(path: TrackPath, along: float, route: int) -> bool:
	if path.frame_at(along, route).basis.y.y < MIN_UP:
		return false
	for fork: int in path.branch_starts.size():
		for seam: float in [path.branch_starts[fork], path.branch_ends[fork]]:
			if absf(wrapf(along - seam, -path.total_length * 0.5, path.total_length * 0.5)) < FORK_CLEARANCE:
				return false
	return true


## Swept point against the placed wall's local box widened by the shot
## radius. Using its actual 3D frame keeps walls on other levels out.
func _first_wall(powers: RacePowers, from: Vector3, to: Vector3, owner: int = -1) -> Dictionary:
	var first: Dictionary = {}
	var nearest := INF
	for wall: RacePowers.Wall in powers.walls:
		if wall.hits_left <= 0 or (owner >= 0 and powers.isolated_apart(owner, wall.owner)):
			continue
		var inverse := wall.frame.affine_inverse()
		var start := inverse * from
		var motion := inverse * to - start
		var extent := Vector3(wall.half_width() + radius, wall.effect.height * 0.5 + radius,
				wall.effect.thickness * 0.5 + radius)
		start.y -= wall.effect.height * 0.5
		var enter := 0.0
		var leave := 1.0
		var normal := Vector3.ZERO
		for axis: int in 3:
			if is_zero_approx(motion[axis]):
				if absf(start[axis]) > extent[axis]:
					leave = -1.0
				continue
			var side := signf(motion[axis])
			var near := (-side * extent[axis] - start[axis]) / motion[axis]
			var far := (side * extent[axis] - start[axis]) / motion[axis]
			if near > enter:
				enter = near
				normal = -side * wall.frame.basis[axis]
			leave = minf(leave, far)
		if enter <= leave and enter < nearest:
			nearest = enter
			first = {"part": enter, "normal": normal, "wall": wall}
	return first
