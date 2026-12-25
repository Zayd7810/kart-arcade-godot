extends GutTest
## Gates and lap bookkeeping (docs §5.4, §7): where the gates of the grey
## circuit stand, and what RaceProgress makes of karts driving round, taking
## the shortcut, cutting across the grass or going back and forth.

const CIRCUIT: TrackDef = preload("res://tracks/circuit_gris.tres")
## Metres between two positions fed to the bookkeeping, as a kart moves.
const STEP: float = 0.5

var _track: Track
var _gates: TrackCheckpoints


func before_each() -> void:
	_track = Track.new()
	_track.definition = CIRCUIT
	_track.build()
	_gates = TrackCheckpoints.new(_track, RaceManager.OFF_COURSE_DISTANCE)


func after_each() -> void:
	_track.free()


func test_nearby_gate_index_keeps_crossings_at_both_exact_distance_limits() -> void:
	for gate: int in _gates.count():
		var origin := _gates.origins[gate]
		var forward := _gates.forwards[gate]
		for side: float in [-1.0, 1.0]:
			for edge: float in [-0.0001, 0.0, 0.0001]:
				var along := _gates.distances[gate] + side * (TrackCheckpoints.OWN_PART_DISTANCE + edge)
				if _gates.crossing(gate, origin - forward, origin + forward, along) >= 0.0:
					assert_true(_gates.nearby(along).has(gate), "gate %d at %.6f" % [gate, along])


func _centre(distance: float, offset: float = 0.0) -> Vector3:
	var frame := _track.path.frame_at(distance)
	return frame.origin + frame.basis.x * offset


## Points every STEP metres along the centre line, from `from` to `to`
## (to > from, may run past a lap), shifted sideways by `offset`.
func _along(from: float, to: float, offset: float = 0.0) -> PackedVector3Array:
	var points := PackedVector3Array()
	var at := from
	while at <= to:
		points.append(_centre(at, offset))
		at += STEP
	return points


func _straight(from: Vector3, to: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array()
	var steps := ceili(from.distance_to(to) / STEP)
	for i: int in range(1, steps + 1):
		points.append(from.lerp(to, float(i) / steps))
	return points


## Feeds the moves along `points` to `progress` for kart 0, one tick each.
## Returns how many times the kart was reported for skipping a gate.
func _drive(progress: RaceProgress, points: PackedVector3Array, first_tick: int = 0,
		driven_elsewhere: PackedByteArray = []) -> int:
	var skipped := 0
	for i: int in range(1, points.size()):
		var from := PackedVector3Array([points[i - 1]])
		var to := PackedVector3Array([points[i]])
		var along := PackedFloat64Array([_track.path.closest_distance(points[i])])
		skipped += progress.update(first_tick + i, from, to, along, driven_elsewhere).size()
	return skipped


func _progress(laps: int = 1, karts: int = 1) -> RaceProgress:
	return RaceProgress.new(_gates, laps, karts, 0)


# --- Where the gates stand -------------------------------------------------------

func test_gate_zero_is_the_start_line_and_gates_go_round_the_loop() -> void:
	var start := CIRCUIT.start_distance
	assert_almost_eq(_gates.distances[0], start, 1e-6, "gate 0 is the start line")
	assert_eq(_gates.lap_distances[0], 0.0)
	assert_gte(_gates.count(), 8, "gates all round the loop")
	var longest := 0.0
	for i: int in _gates.count():
		longest = maxf(longest, _gates.gap_after(i))
		if i > 0:
			assert_gt(_gates.lap_distances[i], _gates.lap_distances[i - 1], "gates in order from the line")
	assert_lt(longest, _track.path.total_length * 0.5,
			"no stretch between gates longer than half a lap, or ahead and behind get mixed up")


func test_no_gate_stands_on_the_road_the_shortcut_skips() -> void:
	for i: int in _gates.count():
		assert_false(CIRCUIT.skipped_by_shortcut(_gates.distances[i], _track.path.total_length),
				"gate at %.0f m" % _gates.distances[i])


func test_gates_span_the_road_the_verge_and_the_inside_grass() -> void:
	var half := CIRCUIT.road_width * 0.5
	var inside := _track.path.inside_side()
	var outer := absf(_track.wall_offsets().y)
	for i: int in _gates.count():
		var inner_end := _gates.highs[i] if inside > 0.0 else -_gates.lows[i]
		var outer_end := -_gates.lows[i] if inside > 0.0 else _gates.highs[i]
		assert_almost_eq(outer_end, outer, 1e-6, "gate %d reaches the outer wall" % i)
		assert_gt(inner_end, half + 10.0, "gate %d reaches well into the inside grass" % i)
		assert_lte(inner_end, half + RaceManager.OFF_COURSE_DISTANCE + 1e-6,
				"gate %d stops where karts get put back" % i)


func test_gates_never_reach_grass_of_another_part_of_the_track() -> void:
	var length := _track.path.total_length
	var inside := _track.path.inside_side()
	var strays := 0
	for i: int in _gates.count():
		var inner_end := _gates.highs[i] if inside > 0.0 else -_gates.lows[i]
		var depth := 0.0
		while depth <= inner_end:
			var point := _gates.origins[i] + _gates.rights[i] * inside * depth
			var claimed := _track.path.closest_distance(point)
			if absf(wrapf(claimed - _gates.distances[i], -length * 0.5, length * 0.5)) \
					> TrackCheckpoints.CLAIM_DISTANCE:
				strays += 1
			depth += 1.0
	assert_eq(strays, 0, "every point of a gate is closest to the gate's own part of the track")


func test_a_gate_counts_forward_crossings_within_its_span_only() -> void:
	var gate := 3
	var origin := _gates.origins[gate]
	var ahead := _gates.forwards[gate]
	var side := _gates.rights[gate]
	assert_almost_eq(_gates.crossing(gate, origin - ahead, origin + ahead), 0.5, 1e-6, "forward, half-way")
	assert_lt(_gates.crossing(gate, origin + ahead, origin - ahead), 0.0, "backward")
	assert_lt(_gates.crossing(gate, origin - ahead * 2.0, origin - ahead), 0.0, "not reaching it")
	var beyond := side * (_gates.highs[gate] + 1.0)
	assert_lt(_gates.crossing(gate, origin - ahead + beyond, origin + ahead + beyond), 0.0, "past its end")


# --- Laps ------------------------------------------------------------------------

func test_crossing_the_line_starts_lap_one_and_a_full_loop_completes_it() -> void:
	var progress := _progress(2)
	var start := CIRCUIT.start_distance
	assert_eq(progress.current_lap(0), 0, "behind the line at the start")
	assert_lt(progress.race_distances[0], 0.001)
	assert_eq(_drive(progress, _along(start - 10.0, start + 5.0)), 0)
	assert_eq(progress.current_lap(0), 1)
	assert_eq(progress.laps_done(0), 0)
	assert_eq(_drive(progress, _along(start + 5.0, start + _track.path.total_length + 5.0, 2.0)), 0)
	assert_eq(progress.laps_done(0), 1, "one lap, a little off the centre line")
	assert_eq(progress.current_lap(0), 2)
	assert_false(progress.has_finished(0))
	assert_gt(progress.last_lap_times[0], 0.0, "lap time booked")


func test_the_last_lap_finishes_the_race() -> void:
	var progress := _progress(1)
	var start := CIRCUIT.start_distance
	_drive(progress, _along(start - 10.0, start + _track.path.total_length + 5.0, -3.0))
	assert_true(progress.has_finished(0))
	assert_true(progress.all_finished())
	assert_eq(progress.finish_order, PackedInt32Array([0]))
	# The line is 10 m in, at STEP metres per tick: reached at the end of
	# tick 20 (ticks count from 1 here).
	assert_almost_eq(progress.finish_times[0] - progress.best_lap_times[0], 21.0 * Simulation.DT,
			0.1 * Simulation.DT, "the only lap runs from crossing the line to crossing it again")


func test_remote_positions_neither_book_gates_nor_report_skipped_ones() -> void:
	var remote := _progress(1)
	var local := _progress(1)
	var start := CIRCUIT.start_distance
	var points := _along(start - 5.0, start + _track.path.total_length + 5.0)
	var skipped := _gates.distances[2]
	var jump := _along(skipped - 2.0, skipped + 2.0)
	var mask := PackedByteArray([1])
	assert_eq(_drive(remote, jump, 0, mask), 0)
	assert_eq(_drive(_progress(), jump), 1, "a local kart would be put back")
	assert_eq(_drive(remote, points, 0, mask), 0)
	assert_eq(remote.gates_passed[0], 0)
	assert_eq(remote.laps_done(0), 0)
	assert_false(remote.has_finished(0))
	assert_eq(remote.race_distances[0], 0.0)
	var all_local := _progress(1)
	assert_eq(_drive(local, points), _drive(all_local, points, 0, PackedByteArray()))
	assert_true(local.has_finished(0))
	assert_eq(all_local.finish_times, local.finish_times)
	assert_eq(all_local.best_lap_times, local.best_lap_times)
	assert_eq(all_local.gates_passed, local.gates_passed)
	assert_eq(all_local.standings, local.standings)


func test_received_progress_and_finish_rank_remote_karts() -> void:
	var progress := _progress(2, 3)
	var lap := _gates.count()
	progress.receive_progress(1, lap + 1, lap + 1, _gates.track_length, 16.0, 16.0)
	assert_eq(progress.standings, PackedInt32Array([1, 0, 2]))
	assert_eq(progress.laps_done(1), 1)
	progress.receive_progress(1, 2, lap + 1, -1.0, 16.0, 16.0)
	assert_eq(progress.standings, PackedInt32Array([0, 2, 1]), "distance can fall during a rewind")
	assert_eq(progress.laps_done(1), 1, "the completed lap is kept")
	progress.receive_progress(1, lap + 1, lap + 1, _gates.track_length, 16.0, 16.0)
	assert_eq(progress.laps_done(1), 1, "catching up doesn't count a new lap")
	progress.record_finish(0, 35.0, 17.0)
	progress.record_finish(1, 34.0, 16.0)
	assert_eq(progress.standings, PackedInt32Array([1, 0, 2]))
	assert_eq(progress.places, PackedInt32Array([2, 1, 3]))
	assert_eq(progress.finish_order, PackedInt32Array([0, 1]))
	progress.receive_progress(1, 2 * lap + 1, 2 * lap + 1, 0.0, 18.0, 12.0)
	assert_eq(progress.last_lap_times[1], 18.0)
	assert_eq(progress.best_lap_times[1], 16.0, "a later snapshot keeps the reliable result")


func test_the_shortcut_is_a_valid_way_round() -> void:
	var progress := _progress(1)
	var start := CIRCUIT.start_distance
	var points := _along(start - 10.0, CIRCUIT.shortcut_from)
	points.append_array(_straight(_centre(CIRCUIT.shortcut_from), _centre(CIRCUIT.shortcut_to)))
	points.append_array(_along(CIRCUIT.shortcut_to, start + _track.path.total_length + 5.0))
	assert_eq(_drive(progress, points), 0, "nothing skipped")
	assert_true(progress.has_finished(0), "the lap counts")


func test_cutting_across_the_grass_to_skip_a_stretch_is_caught() -> void:
	var progress := _progress(1)
	var start := CIRCUIT.start_distance
	var points := _along(start - 10.0, 110.0)
	points.append_array(_straight(_centre(110.0), _centre(330.0)))
	var gates_before := progress.gates_passed[0]
	var skipped := _drive(progress, points)
	assert_gt(skipped, 0, "crossing a gate further on proves part of the track was skipped")
	var missed := progress.next_gate(0)
	assert_lt(_gates.distances[missed], 330.0, "a gate before the cut's end is still to cross")
	assert_lt(progress.race_distances[0], _gates.lap_distances[missed] + 0.001,
			"the standings do not count the skipped stretch")
	_drive(progress, _along(330.0, start + _track.path.total_length + 5.0))
	assert_eq(progress.laps_done(0), 0, "driving on to the line does not make the lap count")
	assert_gt(progress.gates_passed[0], gates_before)


func test_going_back_and_forth_over_the_line_adds_no_lap() -> void:
	var progress := _progress(3)
	var start := CIRCUIT.start_distance
	_drive(progress, _along(start - 10.0, start + 5.0))
	for i: int in 3:
		var back := _along(start - 5.0, start + 5.0)
		back.reverse()
		_drive(progress, back)
		_drive(progress, _along(start - 5.0, start + 5.0))
	assert_eq(progress.current_lap(0), 1)
	assert_eq(progress.laps_done(0), 0)
	assert_eq(progress.gates_passed[0], 1, "the line counts once, at the start")


func test_a_kart_moved_by_hand_crosses_no_gate() -> void:
	var progress := _progress(1)
	var start := CIRCUIT.start_distance
	var from := PackedVector3Array([_centre(start - 10.0)])
	var to := PackedVector3Array([_centre(start + 10.0)])
	progress.update(1, from, to, PackedFloat64Array([start + 10.0]))
	assert_eq(progress.gates_passed[0], 0, "a 20 m jump in one tick is not driving")


func test_crossing_times_are_placed_within_their_tick() -> void:
	var progress := RaceProgress.new(_gates, 1, 1, 100)
	var line := _gates.origins[0]
	var ahead := _gates.forwards[0]
	# During tick 160, from 0.25 m before the line to 0.75 m after it.
	progress.update(160, PackedVector3Array([line - ahead * 0.25]), PackedVector3Array([line + ahead * 0.75]),
			PackedFloat64Array([CIRCUIT.start_distance]))
	assert_almost_eq(progress.lap_start_times[0], (60.0 + 0.25) * Simulation.DT, 1e-9)


# --- Standings -------------------------------------------------------------------

func test_standings_follow_who_is_furthest_and_finishers_stay_first() -> void:
	var progress := _progress(1, 3)
	var start := CIRCUIT.start_distance
	var tick := 0
	var spots := PackedFloat64Array([start - 6.0, start - 2.0, start - 10.0])
	# Karts 0, 1, 2 drive side by side, at their own pace: 2 slowest, 1 fastest.
	var paces := PackedFloat64Array([0.45, 0.5, 0.3])
	for step: int in 400:
		tick += 1
		var from := PackedVector3Array()
		var to := PackedVector3Array()
		var along := PackedFloat64Array()
		for k: int in 3:
			from.append(_centre(spots[k], k * 2.0 - 2.0))
			spots[k] += paces[k]
			to.append(_centre(spots[k], k * 2.0 - 2.0))
			along.append(fposmod(spots[k], _track.path.total_length))
		progress.update(tick, from, to, along)
	assert_eq(progress.standings, PackedInt32Array([1, 0, 2]))
	assert_eq(progress.places, PackedInt32Array([2, 1, 3]))
	# Kart 2 is given the finish (as if it had done the lap first).
	progress.finish_times[2] = 1.0
	progress.finish_order.append(2)
	progress.update(tick + 1, PackedVector3Array([_centre(spots[0]), _centre(spots[1]), _centre(spots[2])]),
			PackedVector3Array([_centre(spots[0]), _centre(spots[1]), _centre(spots[2])]),
			PackedFloat64Array([spots[0], spots[1], spots[2]]))
	assert_eq(progress.standings[0], 2, "a finished kart ranks ahead of those still racing")


func test_put_back_spot_never_lies_past_the_next_gate() -> void:
	var progress := _progress(1)
	var start := CIRCUIT.start_distance
	_drive(progress, _along(start - 10.0, start + 5.0))
	var next := progress.next_gate(0)
	var gate := _gates.distances[next]
	assert_almost_eq(progress.clamp_before_next_gate(0, gate + 10.0, 3.0), gate - 3.0, 1e-6,
			"a spot past the next gate comes back before it")
	assert_almost_eq(progress.clamp_before_next_gate(0, gate - 12.0, 3.0), gate - 12.0, 1e-6,
			"a spot before it stays")
