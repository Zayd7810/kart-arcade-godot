extends GutTest
## Road that holds (circuit des limites, part 3, piece 1): loops, walls and
## ceilings. Gravity still pulls down the world; on a road that holds
## (TrackSurface.sticky), the kart lies flat on it whatever way it faces,
## its motion turns with it, and the road holds it against its weight only
## as hard as its speed allows (Kart._stick_hold, KartStats.stick_speed):
## fast, it sticks; too slow, it floats away, then falls. Courses built in
## code (tests/support/track_builder.gd).

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

## Of the test ceiling and wall.
const CEILING_Y: float = 12.0
const LOOP_WIDTH: float = 8.0
const LOOP_SHIFT: float = 10.0

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)


# --- The rule ------------------------------------------------------------------

func test_the_hold_grows_as_the_square_of_the_speed() -> void:
	var kart := _kart_alone()
	var stats := kart.stats
	assert_almost_eq(kart._stick_hold(stats.stick_speed), stats.gravity, 1e-9,
			"the whole weight at stick_speed")
	assert_almost_eq(kart._stick_hold(stats.stick_speed * 0.5), stats.gravity * 0.25, 1e-9,
			"a quarter of it at half that speed")
	assert_eq(kart._stick_hold(0.0), 0.0, "nothing at a standstill")
	stats.stick_speed = 0.0
	assert_eq(kart._stick_hold(0.0), INF, "stick_speed 0: held at any speed")


func test_on_a_flat_road_that_holds_driving_is_the_same() -> void:
	var inputs := Lab.scripted_inputs(900, 7)
	var plain := await _drive_flat(false, inputs)
	var holding := await _drive_flat(true, inputs)
	var same := true
	for i: int in plain.size():
		if not plain[i].equals(holding[i]):
			same = false
			gut.p("first difference at tick %d" % i)
			break
	assert_true(same, "same states, tick by tick, as on plain road")


# --- Ceiling -------------------------------------------------------------------

func test_a_fast_kart_holds_to_a_ceiling() -> void:
	var kart := await _under_ceiling(22.0)
	var ticks := Simulation.ticks(3.0)
	var lost := 0
	for i: int in ticks:
		kart.simulate(KartInput.create(1.0, 0.0, 0.0))
		if not kart.is_grounded():
			lost += 1
	assert_eq(lost, 0, "on the ceiling all along")
	assert_lt(kart.global_basis.y.y, -0.99, "still upside down")
	assert_almost_eq(_gap_to_ceiling(kart), kart.rest_height(), 0.05, "at ride height")
	assert_gt(kart.get_forward_speed(), 22.0, "the engine still drives it")


func test_a_stopped_kart_falls_from_a_ceiling() -> void:
	var kart := await _under_ceiling(0.0)
	var held := _ticks_held(kart, KartInput.new(), Simulation.ticks(2.0))
	assert_lt(held, Simulation.ticks(0.3), "off the ceiling within 0.3 s")
	Lab.run(kart, KartInput.new(), Simulation.ticks(0.5))
	assert_lt(kart.global_position.y, CEILING_Y - 2.0, "and falling")


func test_a_slow_kart_floats_then_falls() -> void:
	var stopped := _ticks_held(await _under_ceiling(0.0), KartInput.new(), Simulation.ticks(3.0))
	var kart := await _under_ceiling(13.0)
	var floated := 0.0
	var held := 0
	for i: int in Simulation.ticks(3.0):
		kart.simulate(KartInput.new())
		if not kart.is_grounded():
			break
		held += 1
		floated = maxf(floated, _gap_to_ceiling(kart) - kart.rest_height())
	gut.p("held %d ticks (stopped: %d), floated %.2f m" % [held, stopped, floated])
	assert_gt(held, stopped + Simulation.ticks(0.1), "holds on for longer than a stopped kart")
	assert_lt(held, Simulation.ticks(1.5), "but falls")
	assert_gt(floated, 0.2, "floating away first")


func test_a_kart_slowing_down_falls_below_stick_speed() -> void:
	var kart := await _under_ceiling(24.0)
	var speed := 0.0
	for i: int in Simulation.ticks(6.0):
		speed = kart.get_forward_speed()
		kart.simulate(KartInput.new())
		if not kart.is_grounded():
			break
	gut.p("fell at %.1f m/s" % speed)
	assert_false(kart.is_grounded(), "fell once too slow")
	assert_lt(speed, kart.stats.stick_speed, "not before stick_speed")
	assert_gt(speed, kart.stats.stick_speed * 0.6, "not long after")


func test_with_stick_speed_zero_a_stopped_kart_hangs_on() -> void:
	var stats := KartStats.new()
	stats.stick_speed = 0.0
	var kart := await _under_ceiling(0.0, stats)
	assert_eq(_ticks_held(kart, KartInput.new(), Simulation.ticks(2.0)), Simulation.ticks(2.0),
			"held at any speed")
	assert_almost_eq(_gap_to_ceiling(kart), kart.rest_height(), 0.05, "at ride height")


# --- Wall ----------------------------------------------------------------------

func test_a_fast_kart_drives_along_a_wall() -> void:
	var kart := await _on_wall(22.0)
	var start_y := kart.global_position.y
	var held := _ticks_held(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(2.0))
	assert_eq(held, Simulation.ticks(2.0), "on the wall all along")
	assert_almost_eq(kart.global_position.y, start_y, 0.3, "without sliding down it")
	assert_almost_eq(kart.global_position.x, kart.rest_height(), 0.05, "at ride height")


func test_a_stopped_kart_slides_off_a_wall() -> void:
	var kart := await _on_wall(0.0)
	var start_y := kart.global_position.y
	Lab.run(kart, KartInput.new(), Simulation.ticks(0.6))
	assert_lt(kart.global_position.y, start_y - 3.5, "it slides down nearly as it would fall")


func test_the_slower_the_more_it_slides_down_a_wall() -> void:
	var drops: Array[float] = []
	for speed: float in [6.0, 10.0, 14.0, 18.0]:
		var kart := await _on_wall(speed)
		var start_y := kart.global_position.y
		# Throttle at the speed it has: it neither speeds up much nor slows.
		Lab.run(kart, KartInput.create(0.3, 0.0, 0.0), Simulation.ticks(0.8))
		drops.append(start_y - kart.global_position.y)
		kart.queue_free()
	gut.p("dropped %s" % [drops])
	for i: int in range(1, drops.size()):
		assert_lt(drops[i], drops[i - 1], "less at %d than at %d" % [i, i - 1])
	assert_lt(drops[drops.size() - 1], 0.3, "barely at all from 18 m/s")


# --- Loop ----------------------------------------------------------------------

func test_a_kart_going_fast_drives_round_a_loop_without_steering() -> void:
	var run := await _drive_loop(8.0, 80.0)
	gut.p("entered at %.1f m/s, %.1f at the top, out at %.1f" % [run.entry_speed, run.top_speed,
			run.exit_speed])
	assert_true(run.went_round, "all the way round")
	assert_eq(run.air_ticks, 0, "on the road all along")
	assert_lt(run.lowest_up, -0.99, "upside down at the top")
	assert_lt(run.highest_gap, 0.1, "never floating off the road")
	assert_gt(run.top_speed, 12.0, "still going at the top")
	assert_almost_eq(run.end.x, LOOP_SHIFT, 1.0, "out on the lane beside the one it came in on")
	assert_almost_eq(run.end.y, run.kart.rest_height() - 0.0, 0.05, "on the road after it")


func test_the_loop_costs_only_what_gravity_takes() -> void:
	# Coasting from the bottom, without steering, the kart only loses what
	# coasting costs over the way, and what climbing takes: following the
	# loop costs none.
	# A small loop and a kart allowed to go faster than its usual top
	# speed, so that it gets to the top without the engine.
	var frames := Track.loop_course(_world, 0.0, 6.0, LOOP_WIDTH, LOOP_SHIFT)
	await wait_physics_frames(2)
	var fast := KartStats.new()
	fast.max_speed = 40.0
	var kart := Lab.spawn(_world, Vector3(0.0, 0.0, 1.0), 0.0, fast)
	kart.state.velocity = Vector3(0.0, 0.0, -30.0)
	var index := 0
	var stats := kart.stats
	var travelled := 0.0
	var previous := kart.global_position
	while index < frames.size() / 2:
		index = Lab.closest_frame(frames, kart.global_position, index)
		kart.simulate(KartInput.new())
		travelled += kart.global_position.distance_to(previous)
		previous = kart.global_position
	var climbed := kart.global_position.y - kart.rest_height()
	var expected := sqrt(30.0 * 30.0 - 2.0 * stats.gravity * climbed
			- 2.0 * stats.coast_deceleration * travelled)
	gut.p("at the top: %.2f m/s, expected %.2f" % [kart.state.velocity.length(), expected])
	assert_almost_eq(kart.state.velocity.length(), expected, 0.5, "only gravity and coasting")


func test_a_kart_too_slow_falls_from_the_loop() -> void:
	var run := await _drive_loop(12.0, 15.0, _slow_loop_stats())
	gut.p("entered at %.1f m/s, %d ticks in the air" % [run.entry_speed, run.air_ticks])
	assert_gt(run.air_ticks, Simulation.ticks(0.5), "fell from the loop")
	assert_gt(run.highest_gap, 3.0, "far from its road")


func test_with_stick_speed_zero_a_slow_kart_never_falls_from_the_loop() -> void:
	var stats := _slow_loop_stats()
	stats.stick_speed = 0.0
	var run := await _drive_loop(12.0, 15.0, stats)
	assert_eq(run.air_ticks, 0, "held at any speed")
	assert_true(run.went_round, "and round it goes")


func _slow_loop_stats() -> KartStats:
	var stats := KartStats.new()
	stats.max_speed = 24.0
	stats.acceleration = 18.0
	return stats


func test_a_loop_of_plain_road_is_a_wall() -> void:
	var run := await _drive_loop(8.0, 80.0, null, false)
	assert_gt(run.lowest_up, 0.0, "never upside down: past max_ground_angle plain road is a wall")
	assert_false(run.went_round, "and it does not go round")


func test_a_loop_runs_the_same_from_a_saved_state() -> void:
	var frames := Track.loop_course(_world, 0.0, 8.0, LOOP_WIDTH, LOOP_SHIFT)
	await wait_physics_frames(2)
	var kart := Lab.spawn(_world, Vector3(0.0, 0.0, 60.0))
	var index := 0
	# Up to the top of the loop.
	while index < frames.size() / 2:
		kart.simulate(_loop_input())
		if kart.global_position.z < 0.0 or index > 0:
			index = Lab.closest_frame(frames, kart.global_position, index)
	var saved := kart.capture_state()
	var saved_index := index
	var first: Array[KartState] = []
	for i: int in 60:
		kart.simulate(_loop_input())
		index = Lab.closest_frame(frames, kart.global_position, index)
		first.append(kart.capture_state())
	kart.restore_state(saved)
	index = saved_index
	var same := true
	for i: int in 60:
		kart.simulate(_loop_input())
		index = Lab.closest_frame(frames, kart.global_position, index)
		same = same and kart.state.equals(first[i])
	assert_true(same, "restored at the top, it goes on exactly as before")


# --- Helpers -------------------------------------------------------------------

class LoopRun:
	var kart: Kart
	var entry_speed: float = -1.0
	var top_speed: float = -1.0
	var exit_speed: float = -1.0
	var air_ticks: int = 0
	var lowest_up: float = 1.0
	## Furthest the chassis got from its ride height above the road, metres.
	var highest_gap: float = 0.0
	var went_round: bool = false
	var end: Vector3


func _kart_alone() -> Kart:
	Track.ground(_world)
	return Lab.spawn(_world)


## States tick by tick of a kart driven by `inputs` on flat ground, plain or
## holding.
func _drive_flat(sticky: bool, inputs: Array[KartInput]) -> Array[KartState]:
	var place := Node3D.new()
	_world.add_child(place)
	var ground := Track.ground(place)
	ground.sticky = sticky
	await wait_physics_frames(2)
	var kart := Lab.spawn(place, Vector3(0.0, 0.0, 0.0))
	var states: Array[KartState] = []
	for input: KartInput in inputs:
		kart.simulate(input)
		states.append(kart.capture_state())
	place.queue_free()
	await wait_physics_frames(2)
	return states


## A kart upside down under a ceiling of road that holds, at ride height,
## going `speed` toward -Z.
func _under_ceiling(speed: float, stats: KartStats = null) -> Kart:
	var ceiling := Track.box(_world, Vector3(60.0, 2.0, 2000.0), Vector3(0.0, CEILING_Y + 1.0, -900.0))
	ceiling.sticky = true
	await wait_physics_frames(2)
	var kart := Lab.spawn(_world, Vector3.ZERO, 0.0, stats)
	var upside_down := Basis(Vector3(-1.0, 0.0, 0.0), Vector3.DOWN, Vector3(0.0, 0.0, 1.0))
	kart.place(Transform3D(upside_down, Vector3(0.0, CEILING_Y - kart.rest_height(), 0.0)))
	kart.state.velocity = Vector3(0.0, 0.0, -speed)
	return kart


func _gap_to_ceiling(kart: Kart) -> float:
	return CEILING_Y - kart.global_position.y


## A kart on a vertical wall of road that holds (its face at x = 0, looking
## toward +X), 12 m up, going `speed` toward -Z along it.
func _on_wall(speed: float) -> Kart:
	if _world.get_child_count() == 0:
		Track.ground(_world)
		var wall := Track.box(_world, Vector3(2.0, 40.0, 2000.0), Vector3(-1.0, 20.0, -900.0))
		wall.sticky = true
		await wait_physics_frames(2)
	var kart := Lab.spawn(_world)
	var on_wall := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3(0.0, 0.0, 1.0))
	kart.place(Transform3D(on_wall, Vector3(kart.rest_height(), 12.0, 0.0)))
	kart.state.velocity = Vector3(0.0, 0.0, -speed)
	return kart


## Ticks the kart stays on its road under `input`, up to `ticks`.
func _ticks_held(kart: Kart, input: KartInput, ticks: int) -> int:
	for i: int in ticks:
		kart.simulate(input)
		if not kart.is_grounded():
			return i
	return ticks


## Full throttle, without ever steering: the loop takes the kart round.
static func _loop_input() -> KartInput:
	return KartInput.create(1.0, 0.0, 0.0)


## A kart of `stats` started `run_up` metres before a loop of `radius`
## (plain road unless `sticky`), full throttle until 50 m past it.
func _drive_loop(radius: float, run_up: float, stats: KartStats = null,
		sticky: bool = true) -> LoopRun:
	var frames := Track.loop_course(_world, 0.0, radius, LOOP_WIDTH, LOOP_SHIFT)
	if not sticky:
		for child: Node in _world.get_children():
			if child is TrackSurface:
				(child as TrackSurface).sticky = false
	await wait_physics_frames(2)
	var run := LoopRun.new()
	run.kart = Lab.spawn(_world, Vector3(0.0, 0.0, run_up), 0.0, stats)
	var kart := run.kart
	var index := 0
	var top := frames.size() / 2
	for tick: int in Simulation.ticks(15.0):
		kart.simulate(_loop_input())
		if kart.global_position.z < 0.0 or index > 0:
			index = Lab.closest_frame(frames, kart.global_position, index)
		if index > 0 and index < frames.size() - 3:
			if run.entry_speed < 0.0:
				run.entry_speed = kart.state.velocity.length()
			if not kart.is_grounded():
				run.air_ticks += 1
			run.lowest_up = minf(run.lowest_up, kart.global_basis.y.y)
			var frame := frames[index]
			run.highest_gap = maxf(run.highest_gap,
					(kart.global_position - frame.origin).dot(frame.basis.y) - kart.rest_height())
			if run.top_speed < 0.0 and index >= top:
				run.top_speed = kart.state.velocity.length()
		if index >= frames.size() - 3:
			if run.exit_speed < 0.0:
				run.exit_speed = kart.state.velocity.length()
			if kart.global_position.z < -50.0:
				run.went_round = absf(kart.global_position.x - LOOP_SHIFT) < LOOP_WIDTH * 0.5
				break
	run.end = kart.global_position
	return run
