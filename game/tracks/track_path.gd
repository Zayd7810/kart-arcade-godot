class_name TrackPath
extends RefCounted
## Centre line of a track, built from its segments like a pen that never
## lifts: it starts at the origin heading toward -Z, straights go ahead and
## arcs turn (positive angles to the right). Seen from above it is made of
## straights and arcs only; over that, it climbs (TrackSegment.rise) and the
## road leans across (TrackSegment.bank), slope and lean blending smoothly
## from one piece to the next. Distances are measured from above, along the
## line's shadow on the ground (a slope of 20 % makes the road 2 % longer).
## Distances wrap around the loop: frame_at(total_length) is frame_at(0).
## A frame's basis follows the kart convention: -Z ahead, +X to the right
## along the road's surface, +Y out of it; its origin is on the road surface.
## Flat pieces give exactly the frames they gave before relief existed.
##
## A track with forks (TrackBranch) has one more path per fork, open-ended,
## from where it leaves the loop to where it joins it again. Places on it
## are still told in distances along the loop, plus a route (0 the loop, k
## the k-th branch): along a branch, the stretch of loop it doubles is
## spread evenly over the branch's length, so that the standings, gates and
## bots compare karts on either way.
##
## A piece may drive back over an earlier one on the same road, end to start
## (TrackSegment.retrace: a head-on stretch): its frames are that piece's,
## turned round. Where two parts of the line far apart share road (that
## stretch, and where roads meet in a V at its ends), a point on the road
## belongs to the part nearest the kart's place at the tick before (`hint`
## in locate()): a kart stays on the side of the trip it was on.
##
## A loop (TrackSegment.loop_radius) goes once round a level cylinder, as a
## helix of even pitch: the way straight ahead on that cylinder. Its axis is
## turned by a small angle (loop_tilt()) from across the way in, and its
## pitch is worked out at the height of a kart's centre, which rides on a
## smaller cylinder: a kart that does not steer then goes round and comes
## out in the middle of the lane beside. Its frames face the way such a kart
## goes (exactly the heading of the pieces either side at its ends), their
## origin on the road's centre line, their up toward the axis; distances
## along it are measured along that line, not from above. The road is a
## band of the cylinder, its edges along the axis (loop_across()). A point
## is placed on it by its angle round the axis, the turn being picked by
## its place along the axis: the top and the bottom are told apart.

## Longest step between samples used for geometry, in metres.
const SAMPLE_STEP: float = 2.0
## Largest turn between samples on arcs, in degrees.
const SAMPLE_ANGLE: float = 3.0
## Road surfaces further than this above or below a point, measured across
## the road, belong to another level of the track (a bridge over the road,
## the road under a bridge): closest_distance() counts them as much further.
const LEVEL_GAP: float = 5.0
## Metres added per metre beyond LEVEL_GAP.
const LEVEL_PENALTY: float = 10.0
## Places on the road closer than this along the line are one part of it;
## further apart, two parts sharing road (see locate()).
const SAME_PLACE: float = 30.0
## Height of a kart's centre above the road at rest (Kart.rest_height() with
## the script's settings, test): the pitch of a loop is worked out there.
const KART_CENTRE_HEIGHT: float = 0.55
## Largest turn between samples round a loop, in degrees.
const LOOP_SAMPLE_ANGLE: float = 2.0
const PROJECTION_CELL: float = 24.0
const MAX_INDEXED_CELLS: int = 4096


class Piece:
	var start_distance: float = 0.0
	var length: float = 0.0
	var origin: Vector3 = Vector3.ZERO
	## Radians, clockwise from -Z.
	var heading: float = 0.0
	## Radians, positive to the right, 0 for straights.
	var turn: float = 0.0
	var radius: float = 0.0
	var start_height: float = 0.0
	## Rise per metre.
	var grade: float = 0.0
	## Radians, positive lowers the right edge.
	var bank: float = 0.0
	## Length of the transition from the previous piece, centred on this
	## piece's start.
	var blend: float = 0.0
	## No slope or lean, including the blends at both ends.
	var flat_surface: bool = false
	var can_lean: bool
	## Side of the open grass: +1 right, -1 left, 0 walls on both sides.
	var inside: float = 0.0
	var bridge: bool = false
	## Piece this one drives back over (TrackSegment.retrace), -1 for none;
	## and on that piece, the one driving back over it.
	var source: int = -1
	var twin: int = -1
	## Its road holds karts (TrackSegment.holds()).
	var holds: bool = false
	## A loop (TrackSegment.loop_radius): radius of its road, 0 for none;
	## axis of its cylinder and the way round it at its start, both level;
	## its tilt (loop_tilt()); how far along the axis its centre line goes
	## per radian round; metres of centre line per radian round.
	var loop_radius: float = 0.0
	var axis: Vector3 = Vector3.ZERO
	var round_way: Vector3 = Vector3.ZERO
	var tilt: float = 0.0
	var climb: float = 0.0
	var per_radian: float = 0.0
	## Bounds of the flat centre line, for rejecting distant projections.
	var flat_min: Vector3 = Vector3.ZERO
	var flat_max: Vector3 = Vector3.ZERO
	var flat_forward: Vector3
	var flat_right: Vector3
	var flat_center: Vector3


var total_length: float = 0.0
## Sum of all turns, in degrees: +360 for a loop driven clockwise.
var total_turn: float = 0.0
## The paths of the forks, route k being branches[k - 1], and the stretch
## of loop each one doubles (TrackBranch.from and to).
var branches: Array[TrackPath] = []
var branch_starts := PackedFloat64Array()
var branch_ends := PackedFloat64Array()
var _pieces: Array[Piece] = []
var _piece_starts := PackedFloat64Array()
var _projection_pieces := PackedInt32Array()
var _helix_pieces := PackedInt32Array()
var _projection_grid: Dictionary[Vector2i, PackedInt32Array] = {}
var _has_projection_grid: bool
var _has_lean: bool
## Half the road's width: a leaning road pivots on its lower edge.
var _half_width: float = 0.0
## A branch: open-ended, starting where it leaves the loop.
var _open: bool = false
## inside_side() of the loop.
var _loop_inside: float = 0.0


## `road_width` only matters where the road leans: see TrackSegment.bank.
## With `loop`, the path is a branch of that loop starting at `start` (a
## frame of the loop): it does not wrap round.
func _init(segments: Array[TrackSegment], road_width: float = 0.0, loop: TrackPath = null,
		start: Transform3D = Transform3D.IDENTITY) -> void:
	_half_width = road_width * 0.5
	var origin := Vector3.ZERO
	var heading := 0.0
	var height := 0.0
	if loop != null:
		_open = true
		_loop_inside = loop.inside_side()
		var forward := -start.basis.z
		heading = atan2(forward.x, -forward.z)
		origin = Vector3(start.origin.x, 0.0, start.origin.z)
		height = start.origin.y
	for i: int in segments.size():
		var segment := segments[i]
		var piece := Piece.new()
		piece.start_distance = total_length
		_piece_starts.append(total_length)
		if segment.is_retrace():
			assert(segment.retrace < i and not segments[segment.retrace].is_retrace()
					and not segments[segment.retrace].is_loop(),
					"a piece can only drive back over an earlier piece of its own, never a loop")
			var source := _pieces[segment.retrace]
			source.twin = i
			piece.source = segment.retrace
			piece.origin = _flat_frame_in(source, source.length).origin
			piece.heading = source.heading + source.turn + PI
			piece.turn = -source.turn
			piece.radius = source.radius
			piece.length = source.length
			piece.start_height = source.start_height + segments[segment.retrace].rise
			piece.grade = -source.grade
			piece.bank = -source.bank
			piece.bridge = source.bridge
			piece.holds = source.holds
			_pieces.append(piece)
			origin = source.origin
			heading = source.heading + PI
			height = source.start_height
			total_length += piece.length
			total_turn -= segments[segment.retrace].angle
			continue
		piece.origin = origin
		piece.heading = heading
		piece.holds = segment.holds()
		piece.start_height = height
		if segment.is_loop():
			_start_loop(piece, segment)
			_pieces.append(piece)
			origin += right_of(heading) * segment.loop_shift \
					+ direction(heading) * segment.loop_shift * tan(piece.tilt)
			total_length += piece.length
			continue
		assert(absf(segment.bank) <= 80.0 or segment.stick,
				"a road leaning beyond 80° must hold (TrackSegment.stick)")
		piece.turn = deg_to_rad(segment.angle)
		piece.radius = segment.radius
		piece.length = segment.path_length()
		piece.start_height = height
		piece.grade = segment.grade()
		piece.bank = deg_to_rad(segment.bank)
		piece.bridge = segment.bridge
		piece.flat_forward = direction(heading)
		piece.flat_right = right_of(heading)
		piece.flat_center = piece.origin + piece.flat_right * signf(piece.turn) * piece.radius
		_pieces.append(piece)
		origin = _flat_frame_in(piece, piece.length).origin
		if piece.length > 0.0:
			_set_flat_bounds(piece, origin)
		heading += piece.turn
		height += segment.rise
		total_length += piece.length
		total_turn += segment.angle
	if not _open:
		_loop_inside = 1.0 if total_turn > 0.0 else -1.0
	for i: int in _pieces.size():
		var piece := _pieces[i]
		piece.blend = minf(segments[i].transition, minf(piece.length, _previous(i).length))
		if _open and i == 0:
			piece.blend = 0.0
		piece.inside = -_pieces[piece.source].inside if piece.source >= 0 else _grass_side(segments[i])
		if piece.loop_radius > 0.0:
			assert(_level(_previous(i)) and _level(_next(i)),
					"the pieces either side of a loop must be level: neither slope nor lean")
	for i: int in _pieces.size():
		var piece := _pieces[i]
		var before := _previous(i)
		var after := _next(i)
		piece.flat_surface = not piece.holds and piece.loop_radius <= 0.0 and _level(piece) \
				and (piece.blend <= 0.0 or _level(before)) \
				and (after.blend <= 0.0 or _level(after))
		piece.can_lean = piece.loop_radius > 0.0 or piece.bank != 0.0 \
				or (piece.blend > 0.0 and before.bank != 0.0) \
				or (after.blend > 0.0 and after.bank != 0.0)
		if piece.source >= 0:
			piece.can_lean = _pieces[piece.source].can_lean
		_has_lean = _has_lean or piece.can_lean
		if piece.length > 0.0 and piece.source < 0:
			_projection_pieces.append(i)
			if piece.loop_radius > 0.0:
				_helix_pieces.append(i)
	_build_projection_grid()


## For a bounded search, every flat piece within half the road's width is
## included. Cells deliberately overhang that bound by one metre. The exact
## test in _closest still decides and helices always take part in the search.
func _build_projection_grid() -> void:
	if _half_width <= 0.0 or not is_finite(_half_width):
		return
	var padding := Vector3(_half_width + 1.0, 0.0, _half_width + 1.0)
	for index: int in _projection_pieces:
		var piece := _pieces[index]
		if piece.loop_radius > 0.0:
			continue
		var low := piece.flat_min - padding
		var high := piece.flat_max + padding
		if not low.is_finite() or not high.is_finite() \
				or maxf(low.abs().length(), high.abs().length()) > 1000000.0:
			_projection_grid.clear()
			return
		var first := _projection_cell(low)
		var last := _projection_cell(high)
		if (last.x - first.x + 1) * (last.y - first.y + 1) > MAX_INDEXED_CELLS:
			_projection_grid.clear()
			return
		for x: int in range(first.x, last.x + 1):
			for z: int in range(first.y, last.y + 1):
				var key := Vector2i(x, z)
				var indices: PackedInt32Array = _projection_grid.get(key, PackedInt32Array())
				indices.append(index)
				_projection_grid[key] = indices
	if not _helix_pieces.is_empty():
		for key: Vector2i in _projection_grid:
			var indices := _projection_grid[key]
			indices.append_array(_helix_pieces)
			indices.sort()
			_projection_grid[key] = indices
	_has_projection_grid = true


static func _projection_cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / PROJECTION_CELL), floori(point.z / PROJECTION_CELL))


## Sets up loop `piece` from `segment`, its pen at the loop's start.
func _start_loop(piece: Piece, segment: TrackSegment) -> void:
	assert(segment.loop_radius > KART_CENTRE_HEIGHT * 2.0 and segment.loop_shift != 0.0,
			"a loop needs a radius and must come out to the side")
	piece.loop_radius = segment.loop_radius
	piece.tilt = loop_tilt(segment.loop_radius, segment.loop_shift)
	var ahead := direction(piece.heading)
	var right := right_of(piece.heading)
	piece.axis = right * cos(piece.tilt) + ahead * sin(piece.tilt)
	piece.round_way = ahead * cos(piece.tilt) - right * sin(piece.tilt)
	piece.climb = (segment.loop_radius - KART_CENTRE_HEIGHT) * tan(piece.tilt)
	piece.per_radian = sqrt(segment.loop_radius * segment.loop_radius + piece.climb * piece.climb)
	piece.length = TAU * piece.per_radian


## Angle between a loop's axis and across the way in (radians, + when it
## comes out to the right): a kart's centre, KART_CENTRE_HEIGHT above the
## road, going straight ahead on the cylinder, comes out `shift` to the side
## after one turn.
static func loop_tilt(radius: float, shift: float) -> float:
	return asin(shift / (TAU * (radius - KART_CENTRE_HEIGHT)))


## Length of the centre line of a loop of `radius` coming out `shift` to the
## side: along its road.
static func loop_length(radius: float, shift: float) -> float:
	var climb := (radius - KART_CENTRE_HEIGHT) * tan(loop_tilt(radius, shift))
	return TAU * sqrt(radius * radius + climb * climb)


static func _level(piece: Piece) -> bool:
	return piece.grade == 0.0 and piece.bank == 0.0


## The centre line of `definition`, leaning roads and forks included.
static func of(definition: TrackDef) -> TrackPath:
	var path := TrackPath.new(definition.segments, definition.road_width)
	for branch: TrackBranch in definition.branches:
		assert(branch.from >= 0.0 and branch.to > branch.from and branch.to <= path.total_length,
				"a branch must leave and join the loop in order, not across its start")
		path.branches.append(TrackPath.new(branch.segments, definition.road_width, path,
				path.frame_at(branch.from)))
		path.branch_starts.append(branch.from)
		path.branch_ends.append(branch.to)
	return path


static func direction(heading: float) -> Vector3:
	return Vector3(sin(heading), 0.0, -cos(heading))


static func right_of(heading: float) -> Vector3:
	return Vector3(cos(heading), 0.0, sin(heading))


## Position and orientation of the centre line `distance` metres along it,
## on route `route` where that fork runs (see the class notes).
func frame_at(distance: float, route: int = 0) -> Transform3D:
	if route > 0 and on_branch(distance, route):
		return branches[route - 1].frame_at(_into_branch(distance, route))
	var along := _along(distance)
	var index := _piece_index(along)
	return _frame_in(index, along - _pieces[index].start_distance)


## True when the frame may have a non-horizontal right axis, including the
## blend with its neighbours, retraced pieces and the helix.
func can_lean_at(distance: float, route: int = 0) -> bool:
	if route > 0 and on_branch(distance, route):
		return branches[route - 1].can_lean_at(_into_branch(distance, route))
	return _has_lean and _pieces[_piece_index(_along(distance))].can_lean


## Number of ways round: the loop and its forks.
func route_count() -> int:
	return branches.size() + 1


## True when `distance` along the loop lies within the stretch fork `route`
## doubles, both ends included.
func on_branch(distance: float, route: int) -> bool:
	if route <= 0:
		return false
	var span := branch_ends[route - 1] - branch_starts[route - 1]
	return fposmod(distance - branch_starts[route - 1], total_length) <= span


## Distance along the branch of fork `route` for `distance` along the loop.
func _into_branch(distance: float, route: int) -> float:
	var span := branch_ends[route - 1] - branch_starts[route - 1]
	var into := fposmod(distance - branch_starts[route - 1], total_length)
	return into * branches[route - 1].total_length / span


## Where the last segment really ends, without wrapping: equals frame_at(0)
## when the segments close the loop.
func end_frame() -> Transform3D:
	var last := _pieces.size() - 1
	return _frame_in(last, _pieces[last].length)


## Start and end distances of segment `index`.
func segment_range(index: int) -> Vector2:
	var piece := _pieces[index]
	return Vector2(piece.start_distance, piece.start_distance + piece.length)


## +1 when the inside of the loop is on the right of the direction of travel
## (loop driven clockwise), -1 otherwise; a branch gives its loop's.
func inside_side() -> float:
	return _loop_inside


## Side of the open grass `distance` metres along (TrackSegment.grass_side),
## on route `route`: +1 right, -1 left, 0 when walls stand on both sides.
func inside_side_at(distance: float, route: int = 0) -> float:
	if route > 0 and on_branch(distance, route):
		return branches[route - 1].inside_side_at(_into_branch(distance, route))
	return _pieces[_piece_index(_along(distance))].inside


## Same for segment `index`.
func segment_inside_side(index: int) -> float:
	return _pieces[index].inside


## True where the road passes over another part of itself.
func is_bridge(index: int) -> bool:
	return _pieces[index].bridge


## True for a piece driven back over an earlier one (TrackSegment.retrace).
func is_retrace(index: int) -> bool:
	return _pieces[index].source >= 0


## True when the road of segment `index` holds karts (TrackSegment.holds()).
func holds(index: int) -> bool:
	return _pieces[index].holds


## True for a loop (TrackSegment.loop_radius).
func is_loop(index: int) -> bool:
	return _pieces[index].loop_radius > 0.0


## Of loop `index`: the way its road's edges lie from its centre line, along
## the axis, scaled so that a point `s` times it from the centre line is `s`
## to the side of it (lateral_offset()). Edges along the axis make the road
## of flat quads.
func loop_across(index: int) -> Vector3:
	var piece := _pieces[index]
	return piece.axis / cos(piece.tilt)


## True when some piece drives back over another: parts of the line far
## apart then share road.
func has_retrace() -> bool:
	for piece: Piece in _pieces:
		if piece.source >= 0:
			return true
	return false


## True when `distance` on `route` lies on a stretch driven both ways.
func is_two_way(distance: float, route: int = 0) -> bool:
	if route > 0 and on_branch(distance, route):
		return branches[route - 1].is_two_way(_into_branch(distance, route))
	var piece := _pieces[_piece_index(_along(distance))]
	return piece.source >= 0 or piece.twin >= 0


func segment_count() -> int:
	return _pieces.size()


## Index of the segment `distance` metres along.
func segment_at(distance: float) -> int:
	return _piece_index(_along(distance))


## Distances from `from` to `to` (to > from, within one lap) close enough
## together for smooth geometry, both ends and every segment joint included.
func sample_between(from: float, to: float) -> PackedFloat64Array:
	var samples := PackedFloat64Array([from])
	for piece: Piece in _pieces:
		var a := maxf(from, piece.start_distance)
		var b := minf(to, piece.start_distance + piece.length)
		if b <= a:
			continue
		var count := ceili((b - a) / SAMPLE_STEP)
		if piece.turn != 0.0:
			count = maxi(count, ceili(rad_to_deg((b - a) / piece.radius) / SAMPLE_ANGLE))
		elif piece.loop_radius > 0.0:
			count = maxi(count, ceili(rad_to_deg((b - a) / piece.per_radian) / LOOP_SAMPLE_ANGLE))
		for k: int in range(1, count + 1):
			samples.append(a + (b - a) * k / count)
	return samples


## Distance along the centre line of the point closest to `point`, seen from
## above, the road of another level (LEVEL_GAP) counting as much further:
## where the road passes over itself, a kart belongs to the road it is on.
## The branches count too: a point closest to one gets the distance along
## the loop of its place on the branch (see the class notes). With a `hint`
## (where the kart was along the loop at the tick before), a point on road
## that two parts of the loop share goes to the part nearest the hint;
## without one, to the part driven first.
func closest_distance(point: Vector3, hint: float = -1.0) -> float:
	return locate(point, hint)[0]


## The same, with the route it belongs to: [0] the distance along the loop,
## [1] the route (0 the loop, k the k-th fork's branch). On a tie the loop
## wins. In doubles, as distances always are (a Vector2 would round them).
func locate(point: Vector3, hint: float = -1.0) -> PackedFloat64Array:
	# A kart on the road usually has a projection within half the road's
	# width. Start there, and search without the bound for off-road karts.
	var limit := _half_width if hint >= 0.0 and _half_width > 0.0 else INF
	var found := _closest(point, hint, limit)
	if (found[1] == INF or (limit < INF and _apart(found[0], hint) > SAME_PLACE)) and limit < INF:
		found = _closest(point, hint)
	var place := PackedFloat64Array([found[0], 0.0])
	for k: int in branches.size():
		var on := branches[k]._closest(point, -1.0, found[1])
		if on[1] < found[1]:
			found = on
			var span := branch_ends[k] - branch_starts[k]
			place = PackedFloat64Array([fposmod(branch_starts[k] + on[0] * span / branches[k].total_length,
					total_length), k + 1])
	return place


## Distance along this path of the point closest to `point` ([0]), and how
## far that is, a road on another level counting as much further ([1]).
## With a `hint`, among the parts of the path whose road `point` stands on,
## the closest place of the part nearest the hint (see locate()).
## Search for a gap strictly smaller than `limit`; report INF if none.
func _closest(point: Vector3, hint: float, limit: float = INF) -> PackedFloat64Array:
	var best := 0.0
	var best_gap := limit
	var best_origin := Vector3.ZERO
	# The same place on the pass back over the best piece, -1 for none.
	var best_twin := -1.0
	var flat := Vector3(point.x, 0.0, point.z)
	var with_hint := hint >= 0.0 and _half_width > 0.0
	var road_limit := _half_width if limit <= _half_width else _half_width * 2.0
	var max_gap := maxf(limit, road_limit) if with_hint else limit
	var max_gap_sq := max_gap * max_gap
	# Places whose road `point` stands on, and how far: distance, gap, ...
	var on_road := PackedFloat64Array()
	var on_origins := PackedVector3Array()
	var candidates := _projection_pieces
	if _has_projection_grid and limit <= _half_width and absf(flat.x) < 1000001.0 \
			and absf(flat.z) < 1000001.0:
		candidates = _projection_grid.get(_projection_cell(flat), _helix_pieces)
	for index: int in candidates:
		var piece := _pieces[index]
		var is_helix := piece.loop_radius > 0.0
		# A helix is projected in its own frame, so its gap has no flat bound.
		if not is_helix and flat.distance_squared_to(flat.clamp(piece.flat_min, piece.flat_max)) > max_gap_sq:
			continue
		var local: float
		var gap: float
		var frame: Transform3D
		if is_helix:
			local = _loop_local(piece, point)
			frame = _loop_frame(piece, local)
			gap = _loop_gap(piece, local, point - frame.origin)
		elif piece.turn == 0.0:
			local = clampf((flat - piece.origin).dot(piece.flat_forward), 0.0, piece.length)
		else:
			var side := signf(piece.turn)
			var outward := flat - piece.flat_center
			if outward.length_squared() < 1e-6:
				local = 0.0
			else:
				var right := -outward.normalized() * side
				var swept := (atan2(right.z, right.x) - piece.heading) * side
				var span := absf(piece.turn)
				swept = wrapf(swept, span * 0.5 - PI, span * 0.5 + PI)
				local = clampf(swept, 0.0, span) * piece.radius
		if not is_helix:
			frame = _flat_frame_in(piece, local)
			gap = flat.distance_to(frame.origin)
		var maybe_on_road := with_hint and gap <= road_limit
		if gap >= best_gap and not maybe_on_road:
			continue
		if not is_helix:
			frame = _raise_frame(index, local, frame)
		gap += level_penalty(point, frame.origin, frame.basis.y)
		if maybe_on_road and gap <= road_limit:
			on_road.append(piece.start_distance + local)
			on_road.append(gap)
			if road_limit > _half_width:
				on_origins.append(frame.origin)
			if piece.twin >= 0:
				on_road.append(_pieces[piece.twin].start_distance + piece.length - local)
				on_road.append(gap)
				if road_limit > _half_width:
					on_origins.append(frame.origin)
		if gap < best_gap:
			best_gap = gap
			best_origin = frame.origin
			max_gap = maxf(best_gap, road_limit) if with_hint else best_gap
			max_gap_sq = max_gap * max_gap
			best = piece.start_distance + local
			best_twin = -1.0
			if piece.twin >= 0:
				best_twin = _pieces[piece.twin].start_distance + piece.length - local
	if best_gap == limit:
		return PackedFloat64Array([0.0, INF])
	# Nearest a stretch driven both ways, on its road or not (its shoulders,
	# between its walls): the pass nearest the hint.
	if hint >= 0.0 and best_twin >= 0.0 and _apart(best_twin, hint) < _apart(best, hint):
		best = best_twin
	if on_road.size() > 2 and limit > _half_width:
		var kept := PackedFloat64Array()
		if best_gap <= _half_width:
			for k: int in range(0, on_road.size(), 2):
				if on_road[k + 1] <= _half_width or on_origins[k >> 1].distance_to(best_origin) <= _half_width:
					kept.append(on_road[k])
					kept.append(on_road[k + 1])
		else:
			var near_gap := best_gap + 2.0
			for k: int in range(0, on_road.size(), 2):
				if on_road[k + 1] <= near_gap and on_origins[k >> 1].distance_to(best_origin) <= _half_width:
					kept.append(on_road[k])
					kept.append(on_road[k + 1])
		on_road = kept
	if on_road.size() <= 2:
		return PackedFloat64Array([best, best_gap])
	var near := on_road[0]
	for k: int in range(2, on_road.size(), 2):
		if _apart(on_road[k], hint) < _apart(near, hint):
			near = on_road[k]
	if _apart(best, near) <= SAME_PLACE:
		return PackedFloat64Array([best, best_gap])
	var found := PackedFloat64Array([near, INF])
	for k: int in range(0, on_road.size(), 2):
		if _apart(on_road[k], near) <= SAME_PLACE and on_road[k + 1] < found[1]:
			found = PackedFloat64Array([on_road[k], on_road[k + 1]])
	return found


## How far apart two distances along this path are: round the loop, or
## straight along a branch.
func _apart(a: float, b: float) -> float:
	if _open:
		return absf(a - b)
	return absf(wrapf(a - b, -total_length * 0.5, total_length * 0.5))


## Metres to add to the distance of `point` from the road at `origin` when
## the road's plane (normal `up`) is on another level.
static func level_penalty(point: Vector3, origin: Vector3, up: Vector3) -> float:
	var height := absf((point - origin).dot(up))
	return maxf(0.0, height - LEVEL_GAP) * LEVEL_PENALTY


## Signed distance of `point` from the centre line at `distance` on route
## `route`, positive to the right.
func lateral_offset(point: Vector3, distance: float, route: int = 0) -> float:
	var frame := frame_at(distance, route)
	return (point - frame.origin).dot(frame.basis.x)


## Tightest arc radius met between two distances (wrapping round the loop),
## INF when there are only straights.
func tightest_radius_between(from: float, to: float) -> float:
	var tightest := INF
	var start := fposmod(from, total_length)
	var end := start + (to - from)
	for lap: int in 2:
		var offset := lap * total_length
		for piece: Piece in _pieces:
			if piece.turn == 0.0:
				continue
			var a := piece.start_distance + offset
			if a < end and a + piece.length > start:
				tightest = minf(tightest, piece.radius)
	return tightest


## Curvature of the centre line `distance` metres along it, on route
## `route`, in 1/m: positive where it turns right, 0 on straights.
func curvature_at(distance: float, route: int = 0) -> float:
	if route > 0 and on_branch(distance, route):
		return branches[route - 1].curvature_at(_into_branch(distance, route))
	var piece := _pieces[_piece_index(_along(distance))]
	return signf(piece.turn) / piece.radius if piece.turn != 0.0 else 0.0


## Metres of road driven per metre along the loop, `distance` along it on
## route `route`: 1 on the loop, more on a branch longer than the stretch
## it doubles.
func stretch_at(distance: float, route: int = 0) -> float:
	if route > 0 and on_branch(distance, route):
		return branches[route - 1].total_length / (branch_ends[route - 1] - branch_starts[route - 1])
	return 1.0


## `distance` brought within the path: round the loop, or clamped to the
## ends of a branch.
func _along(distance: float) -> float:
	return clampf(distance, 0.0, total_length) if _open else fposmod(distance, total_length)


func _piece_index(along: float) -> int:
	return maxi(0, _piece_starts.bsearch(along, false) - 1)


func _grass_side(segment: TrackSegment) -> float:
	if segment.bridge or segment.is_loop():
		return 0.0
	match segment.grass_side:
		TrackSegment.GrassSide.LEFT:
			return -1.0
		TrackSegment.GrassSide.RIGHT:
			return 1.0
		TrackSegment.GrassSide.NONE:
			return 0.0
	return inside_side()


## The piece before `index`: round the loop, itself at a branch's start.
func _previous(index: int) -> Piece:
	if _open and index == 0:
		return _pieces[0]
	return _pieces[(index - 1 + _pieces.size()) % _pieces.size()]


## The piece after `index`: round the loop, itself at a branch's end.
func _next(index: int) -> Piece:
	if _open and index == _pieces.size() - 1:
		return _pieces[index]
	return _pieces[(index + 1) % _pieces.size()]


## Frame `local` metres into piece `index`: its flat frame, raised to the
## road's height, then pitched up the slope and leant across. A piece driven
## back over another takes that one's frames, turned round.
func _frame_in(index: int, local: float) -> Transform3D:
	var piece := _pieces[index]
	if piece.source >= 0:
		var there := _frame_in(piece.source, piece.length - local)
		return Transform3D(Basis(-there.basis.x, there.basis.y, -there.basis.z), there.origin)
	if piece.loop_radius > 0.0:
		return _loop_frame(piece, local)
	return _raise_frame(index, local, _flat_frame_in(piece, local))


func _raise_frame(index: int, local: float, frame: Transform3D) -> Transform3D:
	var piece := _pieces[index]
	if piece.flat_surface:
		frame.origin.y += piece.start_height
		return frame
	var grade := _blended(index, local, true)
	var bank := _blended(index, local, false)
	if grade != 0.0:
		var forward := (-frame.basis.z + Vector3.UP * grade).normalized()
		frame.basis = Basis(frame.basis.x, (-forward).cross(frame.basis.x), -forward)
	var lift := 0.0
	if bank != 0.0:
		frame.basis = frame.basis.rotated(-frame.basis.z, bank)
		lift = _half_width * absf(frame.basis.x.y)
	frame.origin.y += _height_in(index, local) + lift
	return frame


## Frame `local` metres round loop `piece`: on its centre line, up toward
## the axis, facing the way a kart that does not steer goes (see the class
## notes).
static func _loop_frame(piece: Piece, local: float) -> Transform3D:
	var angle := local / piece.per_radian
	var outward := Vector3.DOWN * cos(angle) + piece.round_way * sin(angle)
	var position := piece.origin + Vector3.UP * (piece.start_height + piece.loop_radius) \
			+ outward * piece.loop_radius + piece.axis * (piece.climb * angle)
	var forward := (piece.round_way * cos(angle) + Vector3.UP * sin(angle)) * cos(piece.tilt) \
			+ piece.axis * sin(piece.tilt)
	var up := -outward
	return Transform3D(Basis(forward.cross(up), up, -forward), position)


## Metres round loop `piece` of the place on its road nearest `point`: its
## angle round the axis, on the turn its place along the axis falls in (the
## top and the bottom are told apart), within the loop.
static func _loop_local(piece: Piece, point: Vector3) -> float:
	var from_axis := point - piece.origin - Vector3.UP * (piece.start_height + piece.loop_radius)
	var angle := atan2(from_axis.dot(piece.round_way), -from_axis.y)
	var by_axis := from_axis.dot(piece.axis) / piece.climb
	angle += TAU * roundf((by_axis - angle) / TAU)
	return clampf(angle, 0.0, TAU) * piece.per_radian


## How far the offset `off` from the centre line of loop `piece`, `local` metres
## round it (_loop_local()), along the road's surface (how far above it is
## the level gap): to the side as lateral_offset() measures it, and round
## the cylinder beyond the loop's ends.
static func _loop_gap(piece: Piece, local: float, off: Vector3) -> float:
	var angle := local / piece.per_radian
	var round_now := piece.round_way * cos(angle) + Vector3.UP * sin(angle)
	return Vector2(off.dot(piece.axis) * cos(piece.tilt), off.dot(round_now)).length()


## Height of the centre line before any lean: the rises, with the change of
## slope spread over each joint's transition. A smoothstep blend of the
## slope keeps the height at both ends of a transition where the straight
## slopes would have put it.
func _height_in(index: int, local: float) -> float:
	var piece := _pieces[index]
	var height := piece.start_height + piece.grade * local
	if piece.blend > 0.0 and local < piece.blend * 0.5:
		height += _blend_offset(_previous(index).grade, piece.grade, piece.blend, local)
	var next := _next(index)
	if next.blend > 0.0 and local > piece.length - next.blend * 0.5:
		height += _blend_offset(piece.grade, next.grade, next.blend, local - piece.length)
	return height


## Slope (rise per metre) or lean (radians) `local` metres into piece
## `index`.
func _blended(index: int, local: float, grade: bool) -> float:
	var piece := _pieces[index]
	if piece.blend > 0.0 and local < piece.blend * 0.5:
		return lerpf(_value(_previous(index), grade), _value(piece, grade),
				_smooth(local / piece.blend + 0.5))
	var next := _next(index)
	if next.blend > 0.0 and local > piece.length - next.blend * 0.5:
		return lerpf(_value(piece, grade), _value(next, grade),
				_smooth((local - piece.length) / next.blend + 0.5))
	return _value(piece, grade)


static func _value(piece: Piece, grade: bool) -> float:
	return piece.grade if grade else piece.bank


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


## Height gained over the straight slopes, `x` metres from the centre of a
## transition `span` metres long between slopes `before` and `after`: zero
## at both ends of it.
static func _blend_offset(before: float, after: float, span: float, x: float) -> float:
	if after == before:
		return 0.0
	var t := x / span + 0.5
	return (after - before) * (span * (t * t * t - t * t * t * t * 0.5) - maxf(x, 0.0))


## A straight fits between its ends. On an arc, each point is at most half
## a sample step from a sample along the line. Pad by a full step to also
## cover rounding at the bounds.
static func _set_flat_bounds(piece: Piece, end: Vector3) -> void:
	var low := piece.origin.min(end)
	var high := piece.origin.max(end)
	if piece.turn != 0.0:
		var steps := ceili(piece.length / SAMPLE_STEP)
		for k: int in range(1, steps):
			var point := _flat_frame_in(piece, piece.length * k / steps).origin
			low = low.min(point)
			high = high.max(point)
	var padding := Vector3(SAMPLE_STEP, 0.0, SAMPLE_STEP)
	piece.flat_min = low - padding
	piece.flat_max = high + padding


static func _flat_frame_in(piece: Piece, local: float) -> Transform3D:
	if piece.turn == 0.0:
		return Transform3D(Basis(piece.flat_right, Vector3.UP, -piece.flat_forward),
				piece.origin + piece.flat_forward * local)
	var side := signf(piece.turn)
	var heading := piece.heading + side * local / piece.radius
	var right := right_of(heading)
	var position := piece.flat_center - right * side * piece.radius
	return Transform3D(Basis(right, Vector3.UP, -direction(heading)), position)
