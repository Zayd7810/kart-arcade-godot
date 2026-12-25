class_name RaceProgress
extends RefCounted
## Laps, gates, times and standings of every kart in a race (docs §5.4).
## The RaceManager feeds it once per tick with where each kart was before
## and after the tick; it only keeps the books, it moves nothing.
##
## Karts start behind the line: crossing it starts lap 1. A lap counts when
## a kart has crossed every gate in order and then the line again. Crossing
## a gate further on than the one expected proves that a part of the track
## was skipped: update() reports the kart, and the referee puts it back
## before the gate it missed.
## Times are in seconds from the start signal, to a fraction of a tick: a
## crossing is placed where it happened within its tick.

## A kart moving further than this in one tick was moved by hand, not
## driven (top speed is well under 1 m per tick): it crosses no gate.
const MAX_MOVE: float = 5.0

var checkpoints: TrackCheckpoints
var laps: int = 1
## True in Elimination mode: laps keep counting up without finishing the race.
var endless: bool = false
## Non-null in Elimination mode: ranks alive karts ahead of eliminated ones.
var elimination: EliminationState = null
## Tick of the start signal: the first tick karts may move.
var start_tick: int = 0

## Per kart: gates crossed in order since the start, the line included.
var gates_passed := PackedInt32Array()
## Per kart: highest gate count reached so far (so a swap backward across
## the finish line never loses a lap or double-counts one).
var highest_gates_passed := PackedInt32Array()
## Per kart: race time when the current lap began, and of the finish (-1
## while racing).
var lap_start_times := PackedFloat64Array()
var finish_times := PackedFloat64Array()
## Per kart: time of the last full lap and of the best one (-1: none yet).
var last_lap_times := PackedFloat64Array()
var best_lap_times := PackedFloat64Array()
## Per kart: metres of race covered (negative behind the line at the
## start), as the standings see it: a kart never gets further than the next
## gate it has to cross.
var race_distances := PackedFloat64Array()
## Kart indices, leader first.
var standings := PackedInt32Array()
## Per kart: place in the standings, from 1.
var places := PackedInt32Array()
## Karts in the order they finished.
var finish_order := PackedInt32Array()
var _order: Array[int] = []

## While a kart retraces its steps, the gates it has physically reached.
## Booked gates and lap times stay intact until it catches up.
var _rewind_gates: Dictionary[int, int] = {}

## The head of the race: the furthest race distance any kart has reached,
## when it got there, and when it first reached each whole metre before
## (index: metres of race). Gaps to the leader are read from it.
var _head_distance: float = 0.0
var _head_time: float = 0.0
var _head_times := PackedFloat64Array()
## Race time at the end of the last tick booked.
var _now: float = 0.0


func _init(p_checkpoints: TrackCheckpoints, p_laps: int, kart_count: int, p_start_tick: int) -> void:
	checkpoints = p_checkpoints
	laps = p_laps
	start_tick = p_start_tick
	# Packed arrays are values: each one is sized on its own.
	gates_passed.resize(kart_count)
	gates_passed.fill(0)
	highest_gates_passed.resize(kart_count)
	highest_gates_passed.fill(0)
	places.resize(kart_count)
	lap_start_times.resize(kart_count)
	lap_start_times.fill(0.0)
	finish_times.resize(kart_count)
	finish_times.fill(-1.0)
	last_lap_times.resize(kart_count)
	last_lap_times.fill(-1.0)
	best_lap_times.resize(kart_count)
	best_lap_times.fill(-1.0)
	race_distances.resize(kart_count)
	race_distances.fill(0.0)
	for i: int in kart_count:
		_order.append(i)
	_rank()


func kart_count() -> int:
	return gates_passed.size()


## Laps fully driven by kart `index`.
func laps_done(index: int) -> int:
	return maxi(0, (maxi(gates_passed[index], highest_gates_passed[index]) - 1) / checkpoints.count())


## Lap kart `index` is driving, from 1 (0 before it crossed the line).
func current_lap(index: int) -> int:
	if maxi(gates_passed[index], highest_gates_passed[index]) == 0:
		return 0
	if endless:
		return laps_done(index) + 1
	return mini(laps_done(index) + 1, laps)


func has_started(index: int) -> bool:
	return maxi(gates_passed[index], highest_gates_passed[index]) > 0


func has_finished(index: int) -> bool:
	return finish_times[index] >= 0.0


func is_eliminated(index: int) -> bool:
	return elimination != null and elimination.is_eliminated(index)


func is_out(index: int) -> bool:
	return has_finished(index) or is_eliminated(index)


func alive_count() -> int:
	return elimination.alive_count() if elimination != null else kart_count()


func refresh_standings() -> void:
	_rank()


func all_finished() -> bool:
	return finish_order.size() == kart_count()


## Latest progress from the driver. A reliable finish keeps its own best time.
func receive_progress(index: int, gates: int, highest: int, distance: float,
		last_lap: float, best_lap: float, lap_start: float = 0.0) -> void:
	var final_gate := laps * checkpoints.count() + 1
	if highest > final_gate or absf(distance) > (laps + 1) * checkpoints.track_length:
		return
	if has_finished(index):
		if highest == final_gate:
			last_lap_times[index] = last_lap
		return
	gates_passed[index] = gates
	highest_gates_passed[index] = highest
	race_distances[index] = distance
	lap_start_times[index] = lap_start
	last_lap_times[index] = last_lap
	best_lap_times[index] = best_lap
	_rank()


func record_finish(index: int, time: float, best_lap: float) -> void:
	gates_passed[index] = laps * checkpoints.count() + 1
	highest_gates_passed[index] = gates_passed[index]
	race_distances[index] = laps * checkpoints.track_length
	finish_times[index] = time
	best_lap_times[index] = best_lap
	finish_order.append(index)
	_rank()


func apply_results(times: PackedFloat64Array, best_laps: PackedFloat64Array,
		final_standings: PackedInt32Array, arrivals: PackedInt32Array) -> void:
	finish_times = times
	best_lap_times = best_laps
	finish_order = arrivals
	_set_standings(final_standings)


## Gate kart `index` has to cross next.
func next_gate(index: int) -> int:
	return driven_gates(index) % checkpoints.count()


func driven_gates(index: int) -> int:
	if not _rewind_gates.is_empty() and _rewind_gates.has(index):
		return _rewind_gates[index]
	return gates_passed[index]


func rewind_to_gates(index: int, driven: int) -> void:
	highest_gates_passed[index] = maxi(highest_gates_passed[index], gates_passed[index])
	var reached := clampi(driven, 0, highest_gates_passed[index])
	if reached < gates_passed[index]:
		_rewind_gates[index] = reached
	else:
		gates_passed[index] = reached
		_rewind_gates.erase(index)


## Race time at the start of tick `tick`.
func time_at(tick: int) -> float:
	return (tick - start_tick) * Simulation.DT


## Books the moves of tick `tick`: kart i went from `from[i]` to `to[i]` and
## is now `along[i]` metres along the centre line. Returns the karts that
## crossed a gate beyond the one they had to cross next.
func update(tick: int, from: PackedVector3Array, to: PackedVector3Array,
		along: PackedFloat64Array, driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
	var skipped := PackedInt32Array()
	var gate_count := checkpoints.count()
	for i: int in kart_count():
		if (i < driven_elsewhere.size() and driven_elsewhere[i] != 0) or is_out(i):
			continue
		# A kart moved by hand (tests, tools) rather than driven crosses nothing.
		var a := from[i]
		var b := to[i]
		var position := along[i]
		if a.distance_to(b) <= MAX_MOVE:
			var expected := next_gate(i)
			var share := checkpoints.crossing(expected, a, b, position)
			if share >= 0.0:
				_pass_gate(i, expected, (tick - start_tick + share) * Simulation.DT)
			else:
				for candidate: int in checkpoints.nearby(position):
					var ahead := posmod(candidate - expected, gate_count)
					if ahead > 0 and ahead <= gate_count / 2 \
							and checkpoints.crossing(candidate, a, b, position) >= 0.0:
						skipped.append(i)
						break
		race_distances[i] = _race_distance(i, position)
	_rank()
	_advance_head(tick)
	return skipped


## A kart that crossed the open portal can skip the gates on the long way.
func book_portal_pass(index: int, tick: int) -> void:
	var expected := next_gate(index)
	while checkpoints.portal_gates.has(expected):
		_pass_gate(index, expected, time_at(tick))
		expected = next_gate(index)


## Book a jump at the given tick boundary. Rifts arrive after update() has
## already booked the driven part of the tick, so refresh the standings then.
func book_road_advances(tick: int, advances: Dictionary[int, PackedFloat64Array],
		along: PackedFloat64Array, rerank: bool = false, driven_elsewhere: PackedByteArray = []) -> void:
	for i: int in kart_count():
		if i < driven_elsewhere.size() and driven_elsewhere[i] != 0:
			continue
		if advances.has(i) and not is_out(i):
			var span := advances[i]
			if span[1] >= 0.0:
				_pass_road_gates(i, span[0], span[1], time_at(tick))
			else:
				_retreat_road_gates(i, span[0], -span[1])
			if rerank or has_finished(i):
				race_distances[i] = _race_distance(i, along[i])
	if rerank:
		_rank()
		_advance_head(tick - 1, true)


## Rolls back gates crossed backward during a swap so standings and next_gate
## stay exact, while highest_gates_passed preserves completed laps.
func _retreat_road_gates(index: int, from: float, distance: float) -> void:
	var length := checkpoints.track_length
	var count := checkpoints.count()
	highest_gates_passed[index] = maxi(highest_gates_passed[index], gates_passed[index])
	var driven := driven_gates(index)
	while driven > 0:
		var prev := posmod(driven - 1, count)
		var past := wrapf(from - checkpoints.distances[prev], -length * 0.5, length * 0.5)
		if past - distance >= 0.0:
			break
		driven -= 1
	if _rewind_gates.has(index):
		rewind_to_gates(index, driven)
	else:
		gates_passed[index] = driven


## A road advance may start only between the previous and expected gates.
## It cannot make up for a gate the kart has already gone around.
func can_advance_on_road(index: int, from: float) -> bool:
	if is_out(index):
		return false
	var next := next_gate(index)
	var previous := posmod(next - 1, checkpoints.count())
	var until_gate := fposmod(checkpoints.distances[next] - from, checkpoints.track_length)
	return until_gate <= checkpoints.gap_after(previous)


## Authorized movement along the centre line, booked at the start of the
## tick. Use the same ordered gates and lap timing as ordinary driving.
func _pass_road_gates(index: int, from: float, distance: float, time: float) -> void:
	var next := next_gate(index)
	var until_gate := fposmod(checkpoints.distances[next] - from, checkpoints.track_length)
	while until_gate <= distance:
		_pass_gate(index, next, time)
		if has_finished(index):
			return
		until_gate += checkpoints.gap_after(next)
		next = next_gate(index)


## Seconds since the head of the race was where kart `index` is now: its
## gap to the leader, the same through slow stretches as on fast ones.
## 0 for the leader, and before anyone crossed the line.
func gap_to_leader(index: int) -> float:
	if _head_times.is_empty():
		return 0.0
	var distance := clampf(race_distances[index], 0.0, _head_distance)
	var metre := floori(distance)
	var passed: float
	if metre + 1 < _head_times.size():
		passed = lerpf(_head_times[metre], _head_times[metre + 1], distance - metre)
	else:
		var last := _head_times.size() - 1
		var span := _head_distance - last
		passed = lerpf(_head_times[last], _head_time, (distance - last) / span) if span > 0.0 else _head_time
	return maxf(_now - passed, 0.0)


## Where to put kart `index` back on the road: `distance` along the centre
## line, unless that lies past the next gate it has to cross (it got round
## that gate), in which case `margin` metres before that gate. Karts put back
## never land beyond a gate they missed.
func clamp_before_next_gate(index: int, distance: float, margin: float) -> float:
	var length := checkpoints.track_length
	var next := next_gate(index)
	var gate_distance := checkpoints.distances[next]
	var past := wrapf(distance - gate_distance, -length * 0.5, length * 0.5)
	if past <= -margin or past > checkpoints.gap_after(next):
		return distance
	return gate_distance - margin


func _pass_gate(index: int, gate: int, time: float) -> void:
	if not _rewind_gates.is_empty() and _rewind_gates.has(index):
		var crossed := _rewind_gates[index] + 1
		rewind_to_gates(index, crossed)
		return
	var already_reached := gates_passed[index] < highest_gates_passed[index]
	gates_passed[index] += 1
	if gates_passed[index] > highest_gates_passed[index]:
		highest_gates_passed[index] = gates_passed[index]
	if already_reached or gate != 0:
		return
	if gates_passed[index] == 1:
		lap_start_times[index] = time
		return
	var lap_time := time - lap_start_times[index]
	last_lap_times[index] = lap_time
	if best_lap_times[index] < 0.0 or lap_time < best_lap_times[index]:
		best_lap_times[index] = lap_time
	lap_start_times[index] = time
	if not endless and laps_done(index) >= laps:
		finish_times[index] = time
		finish_order.append(index)


## Metres covered: the line and gates crossed, plus the way from the last
## gate, never beyond the next one.
func _race_distance(index: int, distance: float) -> float:
	var length := checkpoints.track_length
	var from_line := fposmod(distance - checkpoints.distances[0], length)
	var passed := driven_gates(index)
	if passed == 0:
		return minf(wrapf(from_line, -length * 0.5, length * 0.5), 0.0)
	var last := (passed - 1) % checkpoints.count()
	var lap := (passed - 1) / checkpoints.count()
	var last_distance := checkpoints.lap_distances[last]
	var beyond := clampf(wrapf(from_line - last_distance, -length * 0.5, length * 0.5),
			0.0, checkpoints.gap_after(last))
	return lap * length + last_distance + beyond


## Moves the head of the race on to the furthest kart after tick `tick`,
## timing each metre it passed within the tick, as if at a steady speed.
func _advance_head(tick: int, instantaneous: bool = false) -> void:
	_now = time_at(tick + 1)
	var furthest := _head_distance
	for i: int in race_distances.size():
		if not is_eliminated(i):
			furthest = maxf(furthest, race_distances[i])
	if furthest <= _head_distance:
		return
	var from_time := _now if instantaneous else time_at(tick)
	var travel_time := 0.0 if instantaneous else Simulation.DT
	var span := furthest - _head_distance
	var metre := _head_times.size()
	while metre <= furthest:
		_head_times.append(from_time + travel_time * clampf((metre - _head_distance) / span, 0.0, 1.0))
		metre += 1
	_head_distance = furthest
	_head_time = _now


## Finished karts first, by finish time; then the furthest along. Ties go
## to the lower index, so the order never depends on the sort itself.
func _rank() -> void:
	# Reuse the last order. The comparison breaks ties by slot, so its
	# result is independent of the order at the start of the sort.
	_order.sort_custom(_ahead_of)
	_set_standings(PackedInt32Array(_order))


func _set_standings(order: PackedInt32Array) -> void:
	standings = order
	for place: int in order.size():
		places[order[place]] = place + 1


func _ahead_of(a: int, b: int) -> bool:
	if elimination != null:
		var elim_a := elimination.is_eliminated(a)
		var elim_b := elimination.is_eliminated(b)
		if elim_a != elim_b:
			return not elim_a
		if elim_a:
			return elimination.elimination_rank(a) > elimination.elimination_rank(b)
	var a_done := has_finished(a)
	var b_done := has_finished(b)
	if a_done != b_done:
		return a_done
	if a_done:
		if finish_times[a] != finish_times[b]:
			return finish_times[a] < finish_times[b]
		return a < b
	if race_distances[a] != race_distances[b]:
		return race_distances[a] > race_distances[b]
	return a < b
