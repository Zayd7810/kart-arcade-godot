extends GutTest
## The referee running a race (docs §5.4): countdown and start boost, laps
## and finish, karts put back before a gate they skipped, finished players
## driven home, and the gap to the leader in seconds (docs §5.3).

const Lab := preload("res://tests/support/race_lab.gd")

## Fastest a test moves a kart by hand while still "driving" it (RaceProgress
## takes longer jumps for teleports).
const HAND_STEP: float = 4.0

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _one_kart(source: InputSource) -> RaceManager:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, source)]
	_race = Lab.build(self, slots, 3)
	await wait_physics_frames(2)
	return _race.manager


## Inputs: nothing for `idle` ticks, then full throttle for `pressed` ticks.
func _throttle_after(idle: int, pressed: int) -> ReplayInputSource:
	var frames: Array[KartInput] = []
	for i: int in idle:
		frames.append(KartInput.new())
	for i: int in pressed:
		frames.append(KartInput.create(1.0, 0.0, 0.0))
	return ReplayInputSource.new(frames)


func _skip_countdown(manager: RaceManager) -> void:
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()


## Sets kart 0 at `point`, at rest, facing along the track there, then runs
## one tick.
func _hand_step(manager: RaceManager, point: Vector3) -> void:
	var kart := _race.karts[0]
	var frame := _race.track.path.frame_at(_race.track.path.closest_distance(point))
	var moved := kart.capture_state()
	moved.transform = Transform3D(frame.basis, point + Vector3.UP * kart.rest_height())
	moved.velocity = Vector3.ZERO
	kart.restore_state(moved)
	manager.step()


func _hand_drive(manager: RaceManager, from: float, to: float) -> void:
	var at := from
	while at <= to:
		_hand_step(manager, _race.track.path.frame_at(at).origin)
		at += HAND_STEP


# --- Start -------------------------------------------------------------------------

func test_the_countdown_holds_the_karts_then_lets_them_go() -> void:
	var manager: RaceManager = await _one_kart(_throttle_after(0, 600))
	var started := [0]
	manager.race_started.connect(func() -> void: started[0] += 1)
	manager.start_race(1)
	var kart := _race.karts[0]
	var grid := kart.global_position
	assert_eq(manager.go_tick, manager.tick + Simulation.ticks(RaceManager.COUNTDOWN_TIME))
	assert_eq(manager.progress.start_tick, manager.go_tick)
	assert_almost_eq(manager.countdown_left(), RaceManager.COUNTDOWN_TIME, 1e-6)
	for i: int in Simulation.ticks(RaceManager.COUNTDOWN_TIME):
		manager.step()
	assert_eq(kart.global_position, grid, "accelerator down, yet held on the grid")
	assert_eq(started[0], 0)
	manager.step()
	assert_eq(started[0], 1, "the start signal goes after the countdown")
	assert_true(manager.is_racing())
	for i: int in 60:
		manager.step()
	assert_gt(kart.global_position.distance_to(grid), 5.0, "then the kart goes")


func test_waiting_holds_the_grid_and_only_the_signal_arms_a_full_countdown() -> void:
	var countdown := Simulation.ticks(RaceManager.COUNTDOWN_TIME)
	var manager: RaceManager = await _one_kart(_throttle_after(0, 600))
	watch_signals(manager)
	manager.start_race(1, 42, true)
	var kart := _race.karts[0]
	var grid := kart.global_position
	for i: int in countdown + 11:
		manager.step()
	assert_true(manager.waiting_for_start)
	assert_eq(manager.countdown_left(), 0.0)
	assert_eq(kart.global_position, grid)
	assert_eq(manager._throttle_since[0], -1)
	assert_false(kart.is_boosting())
	assert_signal_not_emitted(manager, "race_started")
	var go_tick := manager.tick + countdown
	manager.start_countdown()
	assert_false(manager.waiting_for_start)
	assert_eq(manager.countdown_left(), RaceManager.COUNTDOWN_TIME)
	assert_eq(manager.go_tick, go_tick)
	assert_eq(manager.progress.start_tick, go_tick)
	for i: int in countdown:
		manager.step()
	assert_eq(manager.tick, go_tick)
	assert_eq(kart.global_position, grid)
	assert_signal_not_emitted(manager, "race_started")
	manager.step()
	assert_signal_emit_count(manager, "race_started", 1)
	assert_signal_not_emitted(manager, "start_boost_given")
	assert_false(kart.is_boosting())
	manager.start_race(1)
	assert_eq(manager.go_tick, manager.tick + countdown, "offline start at a nonzero tick")
	assert_eq(manager.progress.start_tick, manager.go_tick)


func test_pressing_at_the_right_moment_gives_a_start_boost() -> void:
	var countdown := Simulation.ticks(RaceManager.COUNTDOWN_TIME)
	var press := countdown - Simulation.ticks(RaceManager.START_BOOST_WINDOW * 0.6)
	var manager: RaceManager = await _one_kart(_throttle_after(press, 600))
	var boosted := [0]
	manager.start_boost_given.connect(func(_slot: int) -> void: boosted[0] += 1)
	manager.start_race(1)
	_skip_countdown(manager)
	assert_eq(boosted[0], 1)
	assert_true(_race.karts[0].is_boosting(), "boost running right after the start")
	assert_gt(_race.karts[0].state.boost_ticks, Simulation.ticks(RaceManager.START_BOOST_TIME) - 3)


func test_pressing_too_early_or_too_late_gives_no_boost() -> void:
	var countdown := Simulation.ticks(RaceManager.COUNTDOWN_TIME)
	for press: int in [0, countdown - Simulation.ticks(RaceManager.START_BOOST_WINDOW) - 5, countdown + 5]:
		var manager: RaceManager = await _one_kart(_throttle_after(press, 900))
		manager.start_race(1)
		_skip_countdown(manager)
		for i: int in 10:
			manager.step()
		assert_false(_race.karts[0].is_boosting(), "pressed at tick %d of the countdown: no boost" % press)
		# One race at a time: two tracks in the same place would mix.
		_race.dispose()
		_race = null
		await wait_physics_frames(2)


# --- Laps and finish ------------------------------------------------------------------

func test_a_full_lap_finishes_a_one_lap_race() -> void:
	var manager: RaceManager = await _one_kart(InputSource.new())
	var events: Array[String] = []
	manager.lap_completed.connect(func(_slot: int, lap: int) -> void: events.append("tour %d" % lap))
	manager.kart_finished.connect(func(_slot: int) -> void: events.append("arrivée"))
	manager.race_finished.connect(func() -> void: events.append("fin"))
	manager.start_race(1)
	_skip_countdown(manager)
	var start := _race.track.definition.start_distance
	_hand_drive(manager, start - 8.0, start + _race.track.path.total_length + 3.0)
	assert_eq(events, ["tour 1", "arrivée", "fin"] as Array[String])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED)
	assert_gt(manager.progress.finish_times[0], 0.0)


func test_skipping_part_of_the_track_puts_the_kart_back_before_the_gate_missed() -> void:
	var manager: RaceManager = await _one_kart(InputSource.new())
	var missed := [0]
	manager.checkpoint_missed.connect(func(_slot: int) -> void: missed[0] += 1)
	manager.start_race(1)
	_skip_countdown(manager)
	var path := _race.track.path
	_hand_drive(manager, _race.track.definition.start_distance - 8.0, 110.0)
	# Straight across the grass inside the loop, to the far side.
	var from := path.frame_at(110.0).origin
	var to := path.frame_at(330.0).origin
	var steps := ceili(from.distance_to(to) / HAND_STEP)
	for i: int in range(1, steps + 1):
		_hand_step(manager, from.lerp(to, float(i) / steps))
		if missed[0] > 0:
			break
	assert_eq(missed[0], 1, "caught crossing a gate further on")
	var gate := manager.checkpoints.distances[manager.progress.next_gate(0)]
	var back := path.frame_at(gate - RaceManager.RESPAWN_SETBACK).origin
	var kart := _race.karts[0]
	assert_lt(Vector2(kart.global_position.x - back.x, kart.global_position.z - back.z).length(), 0.5,
			"put back on the road just before the gate it missed")
	assert_eq(kart.state.velocity, Vector3.ZERO)


func test_a_kart_put_back_after_a_fall_never_lands_past_a_gate_it_missed() -> void:
	var manager: RaceManager = await _one_kart(InputSource.new())
	manager.start_race(1)
	_skip_countdown(manager)
	var start := _race.track.definition.start_distance
	_hand_drive(manager, start - 8.0, start + 2.0)
	var next_gate := manager.checkpoints.distances[manager.progress.next_gate(0)]
	# Lifted by hand (no gate crossed) onto the road past the next gate.
	_hand_step(manager, _race.track.path.frame_at(next_gate + 20.0).origin)
	_hand_step(manager, _race.track.path.frame_at(next_gate + 21.0).origin)
	_hand_step(manager, Vector3(0.0, RaceManager.FALL_HEIGHT - 5.0, 0.0))
	var back := _race.track.path.frame_at(next_gate - RaceManager.RESPAWN_SETBACK).origin
	var kart := _race.karts[0]
	assert_lt(Vector2(kart.global_position.x - back.x, kart.global_position.z - back.z).length(), 0.5,
			"back before the gate, not where it fell")


func test_a_remote_kart_is_never_put_back() -> void:
	var manager: RaceManager = await _one_kart(InputSource.new())
	manager.driven_elsewhere = PackedByteArray([1])
	manager.start_race(1)
	_skip_countdown(manager)
	var kart := _race.karts[0]
	var path := _race.track.path
	watch_signals(manager)
	var from := path.frame_at(110.0).origin
	var to := path.frame_at(330.0).origin
	_hand_drive(manager, _race.track.definition.start_distance - 8.0, 110.0)
	var steps := ceili(from.distance_to(to) / HAND_STEP)
	var point := from
	for i: int in range(1, steps + 1):
		point = from.lerp(to, float(i) / steps)
		_hand_step(manager, point)
	assert_signal_not_emitted(manager, "checkpoint_missed")
	assert_eq(kart.global_position, point + Vector3.UP * kart.rest_height())
	for position: Vector3 in [Vector3(0.0, RaceManager.FALL_HEIGHT - 5.0, 0.0),
			Vector3(500.0, 0.0, 500.0)]:
		_hand_step(manager, position)
		assert_eq(kart.global_position, position + Vector3.UP * kart.rest_height())
		var before := kart.capture_state()
		for _i: int in Simulation.ticks(RaceManager.OFF_COURSE_TIME) + 5:
			manager.step()
		assert_eq(kart.state.to_array(), before.to_array())
	assert_signal_not_emitted(manager, "kart_respawned")


func test_a_finished_player_is_driven_home_by_a_bot() -> void:
	var manager: RaceManager = await _one_kart(InputSource.new())
	manager.start_race(1)
	_skip_countdown(manager)
	var start := _race.track.definition.start_distance
	_hand_drive(manager, start - 8.0, start + _race.track.path.total_length + 3.0)
	assert_true(manager.progress.has_finished(0))
	for i: int in 180:
		manager.step()
	assert_gt(_race.karts[0].get_forward_speed(), 10.0, "the player's own input is idle, yet the kart drives on")


func test_without_a_race_karts_drive_freely() -> void:
	var manager: RaceManager = await _one_kart(_throttle_after(0, 300))
	manager.place_on_grid()
	for i: int in 120:
		manager.step()
	assert_eq(manager.phase, RaceManager.Phase.FREE)
	assert_null(manager.progress, "no laps in free driving")
	assert_gt(_race.karts[0].get_forward_speed(), 10.0, "no countdown either")


# --- Gap to the leader -------------------------------------------------------------

## Metres along the centre line at race time `time` for a kart starting 5 m
## behind the line: 20 m/s, slowed to 6 m/s from 3 to 6 s (a sandy stretch).
func _distance_at(time: float) -> float:
	var start := _race.track.definition.start_distance - 5.0
	var fast := minf(time, 3.0) + maxf(time - 6.0, 0.0)
	var slow := clampf(time - 3.0, 0.0, 3.0)
	return start + 20.0 * fast + 6.0 * slow


func test_the_gap_to_the_leader_is_in_seconds_through_slow_stretches_as_on_fast_ones() -> void:
	var manager: RaceManager = await _one_kart(InputSource.new())
	var path := _race.track.path
	var progress := RaceProgress.new(manager.checkpoints, 3, 2, 0)
	# Kart 0 leads; kart 1 drives the very same way 2 s later.
	var from := PackedVector3Array([path.frame_at(_distance_at(0.0)).origin, path.frame_at(_distance_at(0.0)).origin])
	var gaps: Dictionary[float, float] = {}
	var metres: Dictionary[float, float] = {}
	for tick: int in Simulation.ticks(8.0):
		var time := (tick + 1) * Simulation.DT
		var along := PackedFloat64Array([_distance_at(time), _distance_at(maxf(time - 2.0, 0.0))])
		var to := PackedVector3Array([path.frame_at(along[0]).origin, path.frame_at(along[1]).origin])
		progress.update(tick, from, to, along)
		from = to
		if tick == 10:
			assert_eq(progress.gap_to_leader(1), 0.0, "nobody over the line yet: no gap")
		for moment: float in [2.5, 4.0, 5.5, 7.5]:
			if tick == Simulation.ticks(moment):
				gaps[moment] = progress.gap_to_leader(1)
				metres[moment] = progress.race_distances[0] - progress.race_distances[1]
				assert_eq(progress.gap_to_leader(0), 0.0, "the leader has no gap")
	for moment: float in gaps:
		assert_almost_eq(gaps[moment], 2.0, 0.05, "at %.1f s, %.0f m behind" % [moment, metres[moment]])
	assert_gt(metres[2.5] - metres[5.5], 20.0, "far fewer metres behind in the slow stretch, the same seconds")
