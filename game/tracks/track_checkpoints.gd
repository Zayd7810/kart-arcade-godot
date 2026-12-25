class_name TrackCheckpoints
extends RefCounted
## Gates that make a lap count (docs §5.4). Gate 0 is the start and finish
## line; the others are spread evenly along the centre line, every
## TrackDef.checkpoint_spacing or so, except along the road the shortcut
## skips and the road a fork's branch doubles, so that every way round
## stays valid. For a gated shortcut, the road gates are mandatory until
## a kart crosses the open portal.
##
## Each gate is a straight line across the track, from the wall into the
## open grass beside the road (inside the loop, or TrackSegment.grass_side;
## from wall to wall where there is none): as far as a kart may stray from the road
## without being put back (`inner_reach` beyond the edge), but never into
## grass closer to another part of the track. Cutting a corner over the
## grass therefore still crosses its gates, while crossing the grass to skip
## part of the track misses at least one.

## Along a gate, grass whose closest point on the centre line is further
## than this from the gate's own belongs to another part of the track.
const CLAIM_DISTANCE: float = 30.0
## A kart further than this along the centre line from a gate is on
## another part of the track: it does not cross that gate.
const OWN_PART_DISTANCE: float = 2.0 * CLAIM_DISTANCE
## Step used to find where a gate's grass ends.
const REACH_STEP: float = 0.5

var track_length: float = 0.0
var portal_gates := PackedInt32Array()
## Per gate, gate 0 being the line: distance along the centre line, and from
## the start line (0 for the line itself).
var distances := PackedFloat64Array()
var lap_distances := PackedFloat64Array()
## Per gate: a point on the centre line, the way karts cross it, and its
## right-hand side.
var origins := PackedVector3Array()
var forwards := PackedVector3Array()
var rights := PackedVector3Array()
## Per gate: extent across the track, as signed offsets from `origins`
## (positive to the right).
var lows := PackedFloat64Array()
var highs := PackedFloat64Array()
var _nearby: Array[PackedInt32Array] = []
var _all_gates := PackedInt32Array()


func _init(track: Track, inner_reach: float, gated_shortcut: bool = false) -> void:
	var definition := track.definition
	var path := track.path
	track_length = path.total_length
	var spread := maxi(2, roundi(track_length / definition.checkpoint_spacing))
	for k: int in spread:
		var lap_distance := track_length * k / spread
		var distance := fposmod(definition.start_distance + lap_distance, track_length)
		if k > 0:
			if definition.doubled_by_branch(distance, track_length):
				continue
			if definition.skipped_by_shortcut(distance, track_length):
				if not gated_shortcut:
					continue
				portal_gates.append(distances.size())
		_add_gate(track, distance, lap_distance, inner_reach)
	_build_nearby()


func count() -> int:
	return distances.size()


## Superset of gates belonging to this part of the track. crossing() still
## applies the exact distance and plane checks on every candidate.
func nearby(along: float) -> PackedInt32Array:
	if not is_finite(along) or _nearby.is_empty():
		return _all_gates
	var cell := floori(fposmod(along, track_length) * _nearby.size() / track_length)
	return _nearby[mini(cell, _nearby.size() - 1)]


func _build_nearby() -> void:
	for gate: int in count():
		_all_gates.append(gate)
	if track_length <= 0.0:
		return
	var cells := maxi(1, ceili(track_length / OWN_PART_DISTANCE))
	var width := track_length / cells
	var half := track_length * 0.5
	for cell: int in cells:
		var center := (cell + 0.5) * width
		var candidates := PackedInt32Array()
		for gate: int in count():
			if absf(wrapf(center - distances[gate], -half, half)) <= OWN_PART_DISTANCE + width * 0.5 + 0.001:
				candidates.append(gate)
		_nearby.append(candidates)


## Share of the move from `from` to `to` at which it crosses gate `index`
## going forward, or -1.0 when it does not cross it, or crosses backward.
## `along`, where the kart is on the centre line after the move, keeps a
## gate to its own part of the track: a kart on a bridge passes over the
## gates of the road below, and under those of the bridge.
func crossing(index: int, from: Vector3, to: Vector3, along: float = NAN) -> float:
	if not is_nan(along) and absf(wrapf(along - distances[index], -track_length * 0.5,
			track_length * 0.5)) > OWN_PART_DISTANCE:
		return -1.0
	var origin := origins[index]
	var ahead := forwards[index]
	var before := (from - origin).dot(ahead)
	var after := (to - origin).dot(ahead)
	if before >= 0.0 or after < 0.0:
		return -1.0
	var share := before / (before - after)
	var across := (from.lerp(to, share) - origin).dot(rights[index])
	if across < lows[index] or across > highs[index]:
		return -1.0
	return share


## Length of the stretch from gate `index` to the next one (the line after
## the last gate).
func gap_after(index: int) -> float:
	var next := lap_distances[index + 1] if index + 1 < count() else track_length
	return next - lap_distances[index]


func _add_gate(track: Track, distance: float, lap_distance: float, inner_reach: float) -> void:
	var frame := track.path.frame_at(distance)
	var inside := track.path.inside_side_at(distance)
	var outer := absf(track.wall_offsets().y)
	var right := outer if inside <= 0.0 else _grass_reach(track, frame, distance, 1.0, inner_reach)
	var left := outer if inside >= 0.0 else _grass_reach(track, frame, distance, -1.0, inner_reach)
	distances.append(distance)
	lap_distances.append(lap_distance)
	origins.append(frame.origin)
	forwards.append(-frame.basis.z)
	rights.append(frame.basis.x)
	lows.append(-left)
	highs.append(right)


## How far from the centre line, toward `side`, the gate at `frame` reaches
## into open grass.
func _grass_reach(track: Track, frame: Transform3D, distance: float, side: float,
		inner_reach: float) -> float:
	var half_road := track.definition.road_width * 0.5
	var inner := half_road
	var depth := REACH_STEP
	while depth <= inner_reach:
		var point := frame.origin + frame.basis.x * side * (half_road + depth)
		var claimed := track.path.closest_distance(point)
		if absf(wrapf(claimed - distance, -track_length * 0.5, track_length * 0.5)) > CLAIM_DISTANCE:
			break
		inner = half_road + depth
		depth += REACH_STEP
	return inner
