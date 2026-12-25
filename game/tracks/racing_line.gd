class_name RacingLine
extends RefCounted
## A way round a track for the bots (docs §5.2), drawn from its centre line
## (TrackPath): a closed line of points about SPACING apart, kept inside the
## road with a margin, and pulled toward the least curvature, which gives the
## classic outside, apex, outside through every turn. Along it: how much it
## turns, the ground it runs on, and its turns, where bots may drift.
## Patches of other ground on the road (TrackPatch) bend it: it keeps off
## mud and ice where the road leaves room beside them, and runs over
## booster pads.
## One line follows the road all the way; when the track has a shortcut, a
## second one takes it, and each fork (TrackBranch) has one down its branch.
## Lines depend on the track's data only, so each is computed once per
## TrackDef and shared.

const SPACING: float = 2.0
## Room kept between the line and the road's edges, from the kart's centre.
const EDGE_MARGIN: float = 1.6
## The same on the narrower shortcut.
const SHORTCUT_EDGE_MARGIN: float = 1.0
## On road driven both ways (TrackSegment.retrace), the line keeps at least
## this far right of the middle, so that karts going each way pass ...
const KEEP_RIGHT: float = 1.0
## ... moving over to its half within this many metres before, and back out
## within as many after.
const KEEP_RIGHT_RAMP: float = 25.0
## Room kept between the line (the kart's centre) and the edge of a patch
## that slows karts down (mud, ice), from this far before it to as far after
## (within its piece).
const SLOW_PATCH_MARGIN: float = 2.0
const SLOW_PATCH_LEAD: float = 4.0
## How far inside a booster pad's edges the line runs, at least.
const PAD_MARGIN: float = 0.65
## Point spacings of the successive smoothing passes, coarse to fine.
const SMOOTHING_SPACINGS: Array[float] = [16.0, 8.0, 4.0, 2.0]
const SMOOTHING_SWEEPS: Array[int] = [400, 300, 300, 400]
## Sweeps between two updates of the smoothing weights.
const WEIGHT_REFRESH: int = 10
## Bends tighter than this radius (m) weigh much more in the smoothing.
const PEAK_RADIUS: float = 25.0
## A turn is where the line bends tighter than this (1/m) ...
const TURN_CURVATURE: float = 1.0 / 90.0
## ... by at least this angle overall (radians).
const TURN_MIN_ANGLE: float = deg_to_rad(40.0)

static var _cache: Dictionary = {}

## True for the line through the shortcut.
var through_shortcut: bool = false
## The way the line takes at a fork (TrackPath.locate): 0 when it keeps to
## the loop, k down the k-th fork's branch.
var route: int = 0
var length: float = 0.0
## Per point: where it is, which way the line goes there (unit, flat), the
## line's right-hand side (along the road's surface where it leans), its
## curvature (1/m, positive turning right), the
## distance along the line from point 0, the ground under it (its grip and
## speed factors, the seconds of boost it gives), and the room left to each
## side before the margin (for bots moving off the line).
var points := PackedVector3Array()
var tangents := PackedVector3Array()
var rights := PackedVector3Array()
## Horizontal points and road normals used for nearest-point searches.
var _flat_points := PackedVector2Array()
var _projection_ups := PackedVector3Array()
var _flat_steps := PackedVector2Array()
var _flat_step_squares := PackedFloat64Array()
var _gaps := PackedFloat64Array()
const SEARCH_BLOCK: int = 8
var _search_lows := PackedVector2Array()
var _search_highs := PackedVector2Array()
var curvatures := PackedFloat64Array()
var distances := PackedFloat64Array()
var grip_factors := PackedFloat64Array()
var speed_factors := PackedFloat64Array()
var boost_times := PackedFloat64Array()
## Per point: room on each side of the line, edge margins kept, and kept off
## the mud and ice the line goes round; on the left, where the road is
## driven both ways, up to the middle (KEEP_RIGHT) ...
var room_left := PackedFloat64Array()
var room_right := PackedFloat64Array()
## ... or up to the road's left edge: to go round a kart coming the other way.
var road_left := PackedFloat64Array()
## Per point: 1 on road driven both ways, down to 0 KEEP_RIGHT_RAMP away.
var both_ways := PackedFloat64Array()
## Per point: where it is along the centre line (TrackPath distances).
var alongs := PackedFloat64Array()
## On a holding road, lengths and turns are measured in the road's frame.
var holds_road: bool = false
var holding_points := PackedByteArray()
var loop_points := PackedByteArray()
## True when parts of the line far apart share road (TrackPath.has_retrace):
## a search over the whole line then keeps to where the kart is along the
## track.
var shares_road: bool = false
var _track_length: float = 0.0
## How much the road leans across at each point (radians, unsigned).
var leans := PackedFloat64Array()
## Turns: first point, number of points, side (+1 right, -1 left), angle
## turned (radians, unsigned).
var turn_starts := PackedInt32Array()
var turn_lengths := PackedInt32Array()
var turn_sides := PackedInt32Array()
var turn_angles := PackedFloat64Array()
## Greatest lean of the road along each turn (radians, unsigned).
var turn_leans := PackedFloat64Array()
var _turns_by_point := PackedInt32Array()
var _next_turns_by_point := PackedInt32Array()
## Jumps (TrackSegment.ramp_height): first point on the ramp, where its edge
## is along the line (a distance, as `distances`), its height and its slope
## (height over length). Where the kart lands depends on its speed:
## flight_end().
var jump_starts := PackedInt32Array()
var jump_lips := PackedFloat64Array()
var jump_heights := PackedFloat64Array()
var jump_slopes := PackedFloat64Array()
## Per point: the jump whose edge lies between it and the next point, or -1;
## the slope of the ramp it is on (0 off ramps).
var lip_jumps := PackedInt32Array()
var ramp_slopes := PackedFloat64Array()


## The lines of `track`: following the road, then through the shortcut if
## it has one, then down each fork's branch. Computed once per TrackDef.
static func lines_of(track: Track) -> Array[RacingLine]:
	var definition := track.definition
	if not _cache.has(definition):
		var lines: Array[RacingLine] = [RacingLine.new(track, false)]
		if definition.has_shortcut():
			lines.append(RacingLine.new(track, true))
		for k: int in definition.branches.size():
			lines.append(RacingLine.new(track, false, k + 1))
		_cache[definition] = lines
	var found: Array[RacingLine] = []
	found.assign(_cache[definition])
	return found


func _init(track: Track, p_through_shortcut: bool, p_route: int = 0) -> void:
	through_shortcut = p_through_shortcut
	route = p_route
	shares_road = track.path.has_retrace()
	_track_length = track.path.total_length
	var reference := _Reference.new(track, through_shortcut, route)
	var offsets := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	var count := 4
	for level: int in SMOOTHING_SPACINGS.size():
		var previous := offsets
		var previous_count := count
		count = maxi(8, roundi(reference.length / SMOOTHING_SPACINGS[level]))
		offsets = PackedFloat64Array()
		offsets.resize(count)
		for i: int in count:
			# Carried over from the coarser pass, linearly.
			var at := float(i) * previous_count / count
			var below := floori(at)
			offsets[i] = lerpf(previous[below % previous_count], previous[(below + 1) % previous_count], at - below)
		offsets = _smooth(reference, count, offsets, SMOOTHING_SWEEPS[level])
	_build(reference, count, offsets)


## Point closest to `position` (in 3D on holding roads, from above elsewhere,
## with the penalty for another level), searching `before` points
## behind and `after` ahead of `hint`, or the whole line when `hint` < 0.
## There, where parts of the line share road (`shares_road`), `along` (the
## kart's distance along the centre line, as the referee locates it) keeps
## the search within TrackPath.SAME_PLACE of the point nearest that place.
func closest_index(position: Vector3, hint: int = -1, before: int = 6, after: int = 24,
		along: float = -1.0) -> int:
	if hint < 0 and along >= 0.0 and shares_road:
		var span := ceili(TrackPath.SAME_PLACE / SPACING)
		return closest_index(position, _index_along(along), span, span)
	var count := points.size()
	var best := 0
	var best_gap := INF
	var flat := Vector2(position.x, position.z)
	var from := 0 if hint < 0 else hint - before
	var to := count if hint < 0 else hint + after + 1
	var best_offset := from
	if hint >= 0 and hint >= from and hint < to:
		best = posmod(hint, count)
		best_gap = position.distance_squared_to(points[best]) if holding_points[best] \
				else flat.distance_squared_to(_flat_points[best])
		var penalty := TrackPath.level_penalty(position, points[best], _projection_ups[best])
		if penalty > 0.0:
			best_gap = pow(sqrt(best_gap) + penalty, 2.0)
		if best_gap < INF:
			best_offset = hint
		else:
			best_gap = INF
			best = 0
	var start := from
	while start < to:
		var index := posmod(start, count)
		var block := index / SEARCH_BLOCK
		var end := mini(mini((block + 1) * SEARCH_BLOCK, count), index + to - start)
		# The horizontal bound also applies to points measured in 3D on
		# holding roads. Leave a margin for rounding in the squared distance.
		var lower := flat.distance_squared_to(flat.clamp(_search_lows[block], _search_highs[block]))
		if lower <= best_gap + maxf(best_gap, 1.0) * 0.00001:
			for i: int in range(index, end):
				var gap := position.distance_squared_to(points[i]) if holding_points[i] \
						else flat.distance_squared_to(_flat_points[i])
				var offset := start + i - index
				if gap > best_gap or (gap == best_gap and offset >= best_offset):
					continue
				var penalty := TrackPath.level_penalty(position, points[i], _projection_ups[i])
				if penalty > 0.0:
					gap = pow(sqrt(gap) + penalty, 2.0)
				if gap < best_gap or (gap == best_gap and offset < best_offset):
					best_gap = gap
					best_offset = offset
					best = i
		start += end - index
	return best


## Point whose place along the centre line is nearest `along`.
func _index_along(along: float) -> int:
	var best := 0
	var best_gap := INF
	for i: int in alongs.size():
		var gap := absf(wrapf(alongs[i] - along, -_track_length * 0.5, _track_length * 0.5))
		if gap < best_gap:
			best_gap = gap
			best = i
	return best


## Point at or just before a distance along the track.
func index_at_track_distance(along: float) -> int:
	return alongs.bsearch(fposmod(along, _track_length), false) - 1


## How far `position` is from point `index`, using the same road geometry
## and level penalty as closest_index().
func gap_to(index: int, position: Vector3) -> float:
	var gap := position.distance_to(points[index]) if holding_points[index] \
			else _flat_points[index].distance_to(Vector2(position.x, position.z))
	return gap + TrackPath.level_penalty(position, points[index], _projection_ups[index])


## Position along the line of the point `ahead` metres past point `index`
## and `share` of the way to the next one, as [point index, share].
func advance(index: int, share: float, ahead: float) -> Vector2:
	var along := fposmod(distances[index] + share * _gaps[index] + ahead, length)
	var i := clampi(distances.bsearch(along, false) - 1, 0, points.size() - 1)
	return Vector2(i, clampf((along - distances[i]) / _gaps[i], 0.0, 1.0))


## Horizontal projection onto the chord from this point to the next.
func share_at(index: int, position: Vector3) -> float:
	var square := _flat_step_squares[index]
	if square < 1e-6:
		return 0.0
	var delta := Vector2(position.x, position.z) - _flat_points[index]
	return clampf(delta.dot(_flat_steps[index]) / square, 0.0, 1.0)


## Point between point `index` and the next one, `share` of the way.
func point_at(index: int, share: float) -> Vector3:
	return points[index].lerp(points[(index + 1) % points.size()], share)


## Points from point `from` to point `to` going forward.
func points_between(from: int, to: int) -> int:
	return posmod(to - from, points.size())


## Seconds a kart of `stats` takes from point `from` to point `to` going
## forward, coming in at top speed (or at `plan`, if lower): it speeds up as
## fast as the kart does, never above `plan` (target speeds, one per point,
## metres per second), nor above the top speed of the ground under the line,
## raised while the boost of a booster pad on it lasts. A jump ramp slows it
## down; in the air it neither speeds up nor brakes (air drag only), down to
## where it lands at its speed.
func drive_time(from: int, to: int, plan: PackedFloat64Array, stats: KartStats) -> float:
	var speed := minf(plan[from], stats.max_speed)
	var boost := 0.0
	var time := 0.0
	var landing := -1
	for k: int in points_between(from, to):
		var i := (from + k) % points.size()
		if landing < 0 and lip_jumps[i] >= 0:
			landing = flight_end(lip_jumps[i], speed, stats.gravity)
		if landing >= 0:
			if i != landing:
				# In the air: no engine, no brakes, a little drag.
				var flown := _gap(i) / maxf(speed, 1.0)
				speed *= 1.0 - stats.air_drag * flown
				time += flown
				boost -= flown
				continue
			landing = -1
		boost = maxf(boost, boost_times[i])
		var top := stats.max_speed * speed_factors[i] + (stats.boost_speed_bonus if boost > 0.0 else 0.0)
		var step := _gap(i) / maxf(speed, 1.0)
		if speed > top:
			speed = maxf(top, speed - stats.over_speed_deceleration * step)
		elif boost > 0.0:
			speed = minf(top, speed + stats.boost_acceleration * step)
		else:
			speed = minf(top, speed + stats.acceleration * (1.0 - pow(speed / top, stats.acceleration_curve)) * step)
		# Climbing a ramp slows the kart down.
		speed -= stats.gravity * sin(atan(ramp_slopes[i])) * step
		speed = minf(speed, plan[i])
		var spent := _gap(i) / maxf(speed, 1.0)
		time += spent
		boost -= spent
	return time


## Turn that point `index` lies in, or -1.
func turn_at(index: int) -> int:
	return _turns_by_point[posmod(index, points.size())]


## Next turn starting after point `index` (the one it is in excluded), or -1.
func next_turn(index: int) -> int:
	return _next_turns_by_point[posmod(index, points.size())]


## Last point of turn `turn`.
func turn_end(turn: int) -> int:
	return (turn_starts[turn] + turn_lengths[turn] - 1) % points.size()


func _gap(index: int) -> float:
	return _gaps[index]


## Least-curvature pull, Gauss-Seidel style: each point moves sideways toward
## where the second differences around it vanish, then back within its room.
static func _smooth(reference: _Reference, count: int, initial: PackedFloat64Array,
		sweeps: int) -> PackedFloat64Array:
	var offsets := initial
	var centres := PackedVector3Array()
	var sides := PackedVector3Array()
	var lows := PackedFloat64Array()
	var highs := PackedFloat64Array()
	for i: int in count:
		var sample := reference.sample(reference.length * i / count)
		centres.append(sample.origin)
		sides.append(sample.right)
		lows.append(sample.low)
		highs.append(sample.room)
	var points := PackedVector3Array()
	points.resize(count)
	for i: int in count:
		points[i] = centres[i] + sides[i] * offsets[i]
	var nominal := reference.length / count
	var weights := PackedFloat64Array()
	weights.resize(count)
	weights.fill(1.0)
	for sweep: int in sweeps:
		if sweep % WEIGHT_REFRESH == 0:
			# Points bunch up on the inside of a turn and spread on the
			# outside: weighting each second difference by its spacing
			# makes the pull measure curvature, not just bends per point.
			# Tight bends weigh more again: what limits a kart's speed is
			# the tightest bend, so the pull flattens peaks first. Weights
			# move halfway (geometric mean) at each refresh, or the pull
			# swings from one bend to the next.
			for i: int in count:
				var before := points[(i - 1 + count) % count]
				var after := points[(i + 1) % count]
				var spacing := maxf((points[i].distance_to(after) + points[i].distance_to(before)) * 0.5,
						nominal * 0.1)
				var bend := (before - points[i] * 2.0 + after).length() / (spacing * spacing)
				var wanted_weight := pow(nominal / spacing, 4.0) * (1.0 + pow(bend * PEAK_RADIUS, 2.0))
				weights[i] = sqrt(weights[i] * wanted_weight)
		for i: int in count:
			var before := (i - 1 + count) % count
			var after := (i + 1) % count
			var w_before := weights[before]
			var w_here := weights[i]
			var w_after := weights[after]
			var wanted := (2.0 * w_here * (points[before] + points[after])
					- w_before * (points[(i - 2 + count) % count] - 2.0 * points[before])
					- w_after * (points[(i + 2) % count] - 2.0 * points[after])) \
					/ (w_before + 4.0 * w_here + w_after)
			var offset := clampf((wanted - centres[i]).dot(sides[i]), lows[i], highs[i])
			offsets[i] = offset
			points[i] = centres[i] + sides[i] * offset
	return offsets


func _build(reference: _Reference, count: int, offsets: PackedFloat64Array) -> void:
	var ups := PackedVector3Array()
	var ramps: Array[TrackSegment] = []
	var locals := PackedFloat64Array()
	for i: int in count:
		var sample := reference.sample(reference.length * i / count)
		holding_points.append(int(sample.holds))
		loop_points.append(int(sample.in_loop))
		holds_road = holds_road or sample.holds
		ramps.append(sample.segment if sample.segment != null and _on_ramp(sample.segment, sample.local) else null)
		locals.append(sample.local)
		var point := sample.origin + sample.right * offsets[i]
		points.append(point)
		_flat_points.append(Vector2(point.x, point.z))
		ups.append(sample.up)
		var ground := sample.ground(offsets[i])
		grip_factors.append(ground.grip_factor if ground != null else 1.0)
		speed_factors.append(ground.speed_factor if ground != null else 1.0)
		boost_times.append(ground.boost_duration if ground != null else 0.0)
		alongs.append(sample.along)
		room_left.append(offsets[i] - sample.free_low)
		road_left.append(offsets[i] - sample.road_low)
		both_ways.append(sample.both_ways)
		room_right.append(sample.free_high - offsets[i])
	for start: int in range(0, count, SEARCH_BLOCK):
		var low := _flat_points[start]
		var high := low
		for i: int in range(start + 1, mini(start + SEARCH_BLOCK, count)):
			low = low.min(_flat_points[i])
			high = high.max(_flat_points[i])
		_search_lows.append(low)
		_search_highs.append(high)
	for i: int in count:
		distances.append(length)
		var next := (i + 1) % count
		var flat_step := _flat_points[next] - _flat_points[i]
		_flat_steps.append(flat_step)
		_flat_step_squares.append(flat_step.length_squared())
		if holding_points[i] or holding_points[next]:
			length += points[i].distance_to(points[next])
		else:
			length += _flat_points[i].distance_to(_flat_points[next])
	for i: int in count:
		_gaps.append((distances[i + 1] if i + 1 < count else length) - distances[i])
		var ahead := points[(i + 1) % count] - points[(i - 1 + count) % count]
		var tangent := Vector3(ahead.x, 0.0, ahead.z).normalized()
		if holding_points[i]:
			tangent = ahead.slide(ups[i]).normalized()
		tangents.append(tangent)
		var right := Vector3(-tangent.z, 0.0, tangent.x) if ups[i] == Vector3.UP \
				else tangent.cross(ups[i]).normalized()
		rights.append(right)
		_projection_ups.append(right.cross(tangent).normalized())
		leans.append(asin(clampf(absf(right.y), 0.0, 1.0)))
	var raw := PackedFloat64Array()
	for i: int in count:
		var previous := (i - 1 + count) % count
		var next := (i + 1) % count
		var before := points[i] - points[previous]
		var after := points[next] - points[i]
		if loop_points[i] or loop_points[previous] or loop_points[next]:
			# The helix is taken with the wheel straight. Its pitch and
			# change of height at the joints must not create a braking turn.
			raw.append(0.0)
			continue
		if holding_points[i]:
			before = before.slide(ups[i])
			after = after.slide(ups[i])
			var span := (before.length() + after.length()) * 0.5
			raw.append(-before.signed_angle_to(after, ups[i]) / maxf(span, 0.01))
			continue
		var turn := wrapf(_heading(after) - _heading(before), -PI, PI)
		var span := (Vector2(before.x, before.z).length() + Vector2(after.x, after.z).length()) * 0.5
		raw.append(turn / maxf(span, 0.01))
	for i: int in count:
		if loop_points[i]:
			curvatures.append(0.0)
			continue
		var total := 0.0
		for k: int in range(-2, 3):
			total += raw[(i + k + count) % count] * (3 - absi(k))
		curvatures.append(total / 9.0)
	_find_turns()
	_find_jumps(ramps, locals)


## Whether `local` metres into `segment` is on its jump ramp.
static func _on_ramp(segment: TrackSegment, local: float) -> bool:
	if segment.ramp_height <= 0.0 or segment.is_arc():
		return false
	return absf(local - segment.length * 0.5) <= segment.ramp_length * 0.5


## Each run of points on one ramp is a jump (`ramps`: the piece whose ramp
## each point is on, or null; `locals`: metres into that piece).
func _find_jumps(ramps: Array[TrackSegment], locals: PackedFloat64Array) -> void:
	var count := points.size()
	lip_jumps.resize(count)
	lip_jumps.fill(-1)
	ramp_slopes.resize(count)
	ramp_slopes.fill(0.0)
	for i: int in count:
		var ramp := ramps[i]
		if ramp == null or ramps[(i - 1 + count) % count] == ramp:
			continue
		var last := i
		while ramps[(last + 1) % count] == ramp and (last + 1) % count != i:
			last = (last + 1) % count
		var lip_local := (ramp.length + ramp.ramp_length) * 0.5
		var lip := fposmod(distances[last] + lip_local - locals[last], length)
		jump_starts.append(i)
		jump_lips.append(lip)
		jump_heights.append(ramp.ramp_height)
		jump_slopes.append(ramp.ramp_height / ramp.ramp_length)
		for k: int in points_between(i, last) + 1:
			ramp_slopes[(i + k) % count] = jump_slopes[-1]
		lip_jumps[_index_at(lip)] = jump_starts.size() - 1


## Point at or just before distance `along` on the line.
func _index_at(along: float) -> int:
	return clampi(distances.bsearch(fposmod(along, length), false) - 1, 0, points.size() - 1)


## Point where a kart leaving the edge of jump `jump` at `speed` (m/s, along
## the ramp) comes down on the road under `gravity`, with no air drag: the
## first point whose road it is no longer above.
func flight_end(jump: int, speed: float, gravity: float) -> int:
	var lip := jump_lips[jump]
	var i := _index_at(lip)
	var next := (i + 1) % points.size()
	var share := clampf((lip - distances[i]) / _gap(i), 0.0, 1.0)
	var road := lerpf(points[i].y, points[next].y, share)
	var pitch := atan((points[next].y - points[i].y) / maxf(_gap(i), 0.01))
	var launch := pitch + atan(jump_slopes[jump])
	var across := maxf(speed * cos(launch), 1.0)
	var rising := speed * sin(launch)
	var height := road + jump_heights[jump] * cos(pitch)
	for k: int in range(1, points.size()):
		var j := (i + k) % points.size()
		var time := fposmod(distances[j] - lip, length) / across
		if height + (rising - 0.5 * gravity * time) * time <= points[j].y:
			return j
	return next


## Metres from the edge of jump `jump` to where it lands at `speed`.
func flight_length(jump: int, speed: float, gravity: float) -> float:
	return fposmod(distances[flight_end(jump, speed, gravity)] - jump_lips[jump], length)


## The jump whose ramp starts less than `reach` metres past `along` (a
## distance on the line), or whose ramp `along` is on; -1 for none.
func jump_ahead(along: float, reach: float) -> int:
	for jump: int in jump_starts.size():
		var to_ramp := fposmod(distances[jump_starts[jump]] - along, length)
		var to_lip := fposmod(jump_lips[jump] - along, length)
		if to_ramp <= reach or to_lip < to_ramp:
			return jump
	return -1


## Bends tighter than TURN_CURVATURE and turning by TURN_MIN_ANGLE, one way.
func _find_turns() -> void:
	var count := points.size()
	# Start the scan on the straightest point, so no turn wraps past it.
	var start := 0
	for i: int in count:
		if absf(curvatures[i]) < absf(curvatures[start]):
			start = i
	var k := 0
	while k < count:
		var i := (start + k) % count
		if absf(curvatures[i]) < TURN_CURVATURE:
			k += 1
			continue
		var side := 1 if curvatures[i] > 0.0 else -1
		var first := k
		var angle := 0.0
		while k < count:
			var j := (start + k) % count
			if absf(curvatures[j]) < TURN_CURVATURE or (curvatures[j] > 0.0) != (side > 0):
				break
			angle += absf(curvatures[j]) * _gap(j)
			k += 1
		if angle >= TURN_MIN_ANGLE:
			turn_starts.append((start + first) % count)
			turn_lengths.append(k - first)
			turn_sides.append(side)
			turn_angles.append(angle)
			var lean := 0.0
			for m: int in range(first, k):
				lean = maxf(lean, leans[(start + m) % count])
			turn_leans.append(lean)
	_index_turns()


## The line is fixed. Resolve its turn queries once for all bots.
func _index_turns() -> void:
	var count := points.size()
	_turns_by_point.resize(count)
	_turns_by_point.fill(-1)
	_next_turns_by_point.resize(count)
	_next_turns_by_point.fill(-1)
	var first_start := count
	var first_turn := -1
	for turn: int in turn_starts.size():
		var start := turn_starts[turn]
		_next_turns_by_point[start] = turn
		if start < first_start:
			first_start = start
			first_turn = turn
		for offset: int in turn_lengths[turn]:
			_turns_by_point[(start + offset) % count] = turn
	# Walk backwards from the finish. A point on a turn's start only sees it
	# as the next turn from points strictly behind it.
	var next := first_turn
	for i: int in range(count - 1, -1, -1):
		var starts_here := _next_turns_by_point[i]
		_next_turns_by_point[i] = -1 if starts_here == next else next
		if starts_here >= 0:
			next = starts_here


## Heading of a flat direction: 0 toward -Z, positive turned right.
static func _heading(direction: Vector3) -> float:
	return atan2(direction.x, -direction.z)


## What the line is drawn around: the centre line, or the centre line with
## the shortcut's straight in place of the road it skips, or with a fork's
## branch in place of the stretch it doubles. Sampled by its own length,
## `along`, from the centre line's start.
class _Reference:
	var length: float = 0.0
	var _path: TrackPath
	var _definition: TrackDef
	var _road_room: float = 0.0
	var _shortcut_room: float = 0.0
	## Shortcut or branch: where it leaves and joins the centre line;
	## shortcut only: its ends.
	var _leave: float = -1.0
	var _join: float = 0.0
	var _chord_from := Vector3.ZERO
	var _chord_to := Vector3.ZERO
	## Branch only: its path and its segments.
	var _branch: TrackPath = null
	var _branch_segments: Array[TrackSegment] = []
	## Stretches of the centre line driven both ways, as [start, end].
	var _both_ways := PackedVector2Array()

	class Sample:
		var origin: Vector3
		var right: Vector3
		var up: Vector3
		## Furthest the line may go right of the middle ...
		var room: float
		## ... and left of it (negative), or least it keeps right of it
		## where the road is driven both ways; over a booster pad, both
		## within the pad.
		var low: float
		## Room for bots moving off the line: as the line's, but the whole
		## road where it runs over a pad ...
		var free_low: float
		var free_high: float
		## ... and on the left up to the road's edge, even where the road is
		## driven both ways (mud and ice still kept off).
		var road_low: float
		## 1 on road driven both ways, down to 0 KEEP_RIGHT_RAMP away.
		var both_ways: float
		## Ground of the piece (null for plain road), and the piece with its
		## patches, `local` metres into it (null for none).
		var surface: SurfaceDef
		var segment: TrackSegment
		var local: float
		var holds: bool = false
		var in_loop: bool = false
		## Distance along the centre line (spread evenly along a branch or
		## the shortcut).
		var along: float

		## The ground `offset` metres right of the middle (null: plain road).
		func ground(offset: float) -> SurfaceDef:
			if segment != null:
				for patch: TrackPatch in Track.patches_across(segment, local):
					if offset >= patch.left and offset <= patch.right:
						return patch.surface
			return surface

		## Bounds as they are without patches, then off the mud and ice of
		## `segment`'s patches where the road leaves room beside them (on
		## the side with more), then onto a booster pad.
		func lay_patches() -> void:
			free_low = low
			free_high = room
			road_low = -room
			if segment == null:
				return
			for patch: TrackPatch in segment.patches:
				if not _slows(patch.surface) or local < patch.start - SLOW_PATCH_LEAD \
						or local > patch.start + patch.length + SLOW_PATCH_LEAD:
					continue
				var keep_left := patch.left - SLOW_PATCH_MARGIN
				var keep_right := patch.right + SLOW_PATCH_MARGIN
				var space_left := keep_left - free_low
				var space_right := free_high - keep_right
				if space_right >= space_left and space_right >= 0.0:
					free_low = maxf(free_low, keep_right)
					road_low = maxf(road_low, keep_right)
				elif space_left >= 0.0:
					free_high = minf(free_high, keep_left)
			low = free_low
			room = free_high
			for patch: TrackPatch in segment.patches:
				if patch.surface == null or patch.surface.boost_duration <= 0.0 or local < patch.start \
						or local > patch.start + patch.length:
					continue
				var inset := minf(PAD_MARGIN, (patch.right - patch.left) * 0.35)
				var from := maxf(free_low, patch.left + inset)
				var to := minf(free_high, patch.right - inset)
				if from <= to:
					low = from
					room = to

		## Ground that slows a kart down, or loosens its grip.
		static func _slows(ground: SurfaceDef) -> bool:
			return ground != null and ground.boost_duration <= 0.0 and (ground.speed_factor < 1.0
					or ground.acceleration_factor < 1.0 or ground.grip_factor < 1.0 or ground.drag > 0.0)

	func _init(track: Track, through_shortcut: bool, route: int) -> void:
		_path = track.path
		_definition = track.definition
		_road_room = _definition.road_width * 0.5 - EDGE_MARGIN
		_shortcut_room = maxf(0.0, _definition.shortcut_width * 0.5 - SHORTCUT_EDGE_MARGIN)
		length = _path.total_length
		for i: int in _definition.segments.size():
			if _path.is_retrace(i):
				_both_ways.append(_path.segment_range(i))
				_both_ways.append(_path.segment_range(_definition.segments[i].retrace))
		if through_shortcut and _definition.has_shortcut():
			_leave = fposmod(_definition.shortcut_from, length)
			_join = fposmod(_definition.shortcut_to, length)
			_chord_from = _path.frame_at(_leave).origin
			_chord_to = _path.frame_at(_join).origin
			assert(_join > _leave, "the shortcut must not span the centre line's start")
			length = _leave + _chord_from.distance_to(_chord_to) + (_path.total_length - _join)
		elif route > 0:
			_branch = _path.branches[route - 1]
			_branch_segments = _definition.branches[route - 1].segments
			_leave = _path.branch_starts[route - 1]
			_join = _path.branch_ends[route - 1]
			length = _leave + _branch.total_length + (_path.total_length - _join)

	func sample(along: float) -> Sample:
		var found := Sample.new()
		var distance := along
		if _branch != null and along > _leave:
			if along < _leave + _branch.total_length:
				var into := along - _leave
				var branch_frame := _branch.frame_at(into)
				found.origin = branch_frame.origin
				found.right = branch_frame.basis.x
				found.up = branch_frame.basis.y
				found.room = _road_room
				found.low = -_road_room
				_ground_on(found, _branch, _branch_segments, into)
				found.along = _leave + into * (_join - _leave) / _branch.total_length
				return found
			distance = _join + along - _leave - _branch.total_length
		elif _leave >= 0.0 and along > _leave:
			var chord := _chord_from.distance_to(_chord_to)
			if along < _leave + chord:
				var direction := (_chord_to - _chord_from) / chord
				found.origin = _chord_from + direction * (along - _leave)
				found.right = Vector3(-direction.z, 0.0, direction.x)
				found.up = Vector3.UP
				found.room = _shortcut_room
				found.low = -_shortcut_room
				found.surface = _definition.shortcut_surface
				found.lay_patches()
				found.along = _leave + (along - _leave) * (_join - _leave) / chord
				return found
			distance = _join + along - _leave - chord
		var frame := _path.frame_at(distance)
		found.origin = frame.origin
		found.right = frame.basis.x
		found.up = frame.basis.y
		found.room = _road_room
		found.both_ways = _keeping_right(distance)
		found.low = lerpf(-_road_room, KEEP_RIGHT, found.both_ways)
		_ground_on(found, _path, _definition.segments, distance)
		found.along = fposmod(distance, _path.total_length)
		return found

	## 1 on road driven both ways, `distance` along the centre line, down to
	## 0 KEEP_RIGHT_RAMP away from it.
	func _keeping_right(distance: float) -> float:
		var along := fposmod(distance, _path.total_length)
		var keeping := 0.0
		for span: Vector2 in _both_ways:
			var outside := maxf(span.x - along, along - span.y)
			outside = minf(outside, minf(span.x + _path.total_length - along, along + _path.total_length - span.y))
			keeping = maxf(keeping, clampf(1.0 - outside / KEEP_RIGHT_RAMP, 0.0, 1.0))
		return keeping

	## Ground of `found`, `distance` along `path` made of `segments`: its
	## piece's, with that piece's patches; then its bounds.
	static func _ground_on(found: Sample, path: TrackPath, segments: Array[TrackSegment], distance: float) -> void:
		var along := fposmod(distance, path.total_length)
		for i: int in segments.size():
			var span := path.segment_range(i)
			if along >= span.x and along < span.y:
				var own := segments[i]
				found.holds = path.holds(i)
				found.in_loop = path.is_loop(i)
				if own.is_retrace():
					found.surface = segments[own.retrace].surface
				else:
					found.surface = own.surface
					found.segment = own
					found.local = along - span.x
				break
		found.lay_patches()
		if found.holds:
			# Keep a steady centre line through the changing road plane.
			found.low = clampf(0.0, found.low, found.room)
			found.room = found.low
