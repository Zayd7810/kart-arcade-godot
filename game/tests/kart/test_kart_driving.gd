extends GutTest
## Driving behaviour of one kart (docs §4.4), simulated faster than real time
## on geometry built in code (docs §7). A kart with yaw 0 points toward -Z.

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)


## Gives the physics engine time to register the geometry built so far.
func _settle() -> void:
	await wait_physics_frames(2)


func _throttle(steer: float = 0.0, drift: bool = false) -> KartInput:
	return KartInput.create(1.0, 0.0, steer, drift)


func _brake(steer: float = 0.0) -> KartInput:
	return KartInput.create(0.0, 1.0, steer)


func _horizontal_speed(kart: Kart) -> float:
	return Vector2(kart.state.velocity.x, kart.state.velocity.z).length()


# --- Resting and straight line ---------------------------------------------------

func test_kart_dropped_on_the_ground_settles_at_ride_height() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world, Vector3(0.0, 0.5, 0.0))
	Lab.run(kart, KartInput.new(), 180)
	assert_true(kart.is_grounded(), "on the ground")
	assert_almost_eq(kart.global_position.y, kart.rest_height(), 0.005, "rests at ride height")
	assert_almost_eq(kart.state.velocity.length(), 0.0, 0.01, "motionless")
	assert_almost_eq(kart.global_basis.y.y, 1.0, 1e-4, "level")


func test_full_throttle_reaches_top_speed_and_never_exceeds_it() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	var stats := kart.stats
	var top := stats.max_speed
	var previous := 0.0
	var slowed_down := false
	var over_top := false
	var ticks_to_90_percent := -1
	for tick: int in 600:
		kart.simulate(_throttle())
		var speed := kart.get_forward_speed()
		slowed_down = slowed_down or speed < previous - 1e-4
		over_top = over_top or speed > top + 1e-3
		if ticks_to_90_percent < 0 and speed >= 0.9 * top:
			ticks_to_90_percent = tick + 1
		previous = speed
	assert_false(slowed_down, "speed only goes up")
	assert_false(over_top, "never above max_speed")
	assert_between(previous, 0.99 * top, top + 1e-3, "reaches top speed")
	# Same push law integrated finely: the kart must match it.
	var expected_seconds := 0.0
	var speed_model := 0.0
	var fine_dt := 0.0005
	while speed_model < 0.9 * top:
		speed_model += stats.acceleration * (1.0 - pow(speed_model / top, stats.acceleration_curve)) * fine_dt
		expected_seconds += fine_dt
	assert_almost_eq(ticks_to_90_percent * Simulation.DT, expected_seconds, 0.05,
			"time to reach 90 % of top speed")


func test_brake_stops_the_kart_then_reverses() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, _throttle(), 300)
	var start_speed := kart.get_forward_speed()
	var ticks_to_stop := 0
	while kart.get_forward_speed() > 0.0 and ticks_to_stop < 600:
		kart.simulate(_brake())
		ticks_to_stop += 1
	assert_almost_eq(ticks_to_stop * Simulation.DT, start_speed / kart.stats.brake_deceleration, 0.05,
			"stopping time")
	Lab.run(kart, _brake(), 120)
	assert_almost_eq(kart.get_forward_speed(), -kart.stats.reverse_max_speed, 0.01,
			"holding the brake reverses, up to reverse_max_speed")


func test_releasing_the_throttle_coasts_to_a_stop() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, _throttle(), 300)
	var start_speed := kart.get_forward_speed()
	Lab.run(kart, KartInput.new(), 60)
	assert_almost_eq(kart.get_forward_speed(), start_speed - kart.stats.coast_deceleration, 0.05,
			"loses coast_deceleration per second")
	Lab.run(kart, KartInput.new(), 600)
	assert_almost_eq(kart.get_forward_speed(), 0.0, 1e-6, "comes to a stop")


# --- Steering ----------------------------------------------------------------------

func test_steering_does_nothing_at_standstill() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, KartInput.create(0.0, 0.0, 1.0), 60)
	assert_almost_eq(Lab.heading_of(kart), 0.0, 1e-6, "no turning on the spot")


func test_steering_right_turns_right_and_left_turns_left() -> void:
	Track.ground(_world)
	await _settle()
	var right_kart := Lab.spawn(_world, Vector3(-50.0, 0.0, 0.0))
	var left_kart := Lab.spawn(_world, Vector3(50.0, 0.0, 0.0))
	Lab.run(right_kart, _throttle(), 120)
	Lab.run(left_kart, _throttle(), 120)
	Lab.run(right_kart, _throttle(1.0), 30)
	Lab.run(left_kart, _throttle(-1.0), 30)
	assert_gt(Lab.heading_of(right_kart), 0.5, "turned right")
	assert_lt(Lab.heading_of(left_kart), -0.5, "turned left")
	assert_gt(right_kart.global_position.x, -50.0, "moved right")
	assert_lt(left_kart.global_position.x, 50.0, "moved left")


func test_full_lock_turn_holds_its_line() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, _throttle(1.0), 600)
	var velocity := kart.state.velocity
	var slide_degrees := rad_to_deg(Lab.forward_of(kart).angle_to(Vector3(velocity.x, 0.0, velocity.z)))
	assert_lt(slide_degrees, 10.0, "outside a drift, the grip keeps the slide small")
	assert_gt(kart.get_forward_speed(), 0.75 * kart.stats.max_speed, "and keeps most of the speed")


func test_full_lock_during_a_boost_runs_wide_instead_of_spinning() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, _throttle(), 300)
	kart.state.boost_ticks = 1000
	var widest := 0.0
	for tick: int in 300:
		kart.simulate(_throttle(1.0))
		var velocity := kart.state.velocity
		widest = maxf(widest, Lab.forward_of(kart).angle_to(Vector3(velocity.x, 0.0, velocity.z)))
	assert_gt(kart.get_forward_speed(), kart.stats.max_speed, "still boosting")
	assert_lt(rad_to_deg(widest), 15.0, "the slide stays small at boost speed")


func test_steering_is_reversed_when_backing_up() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, _brake(), 90)
	Lab.run(kart, _brake(1.0), 30)
	assert_lt(Lab.heading_of(kart), -0.1, "backing up with the stick right swings the nose left")


# --- Drift -------------------------------------------------------------------------

func test_drift_charges_three_levels_and_fires_a_mini_turbo() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	var stats := kart.stats
	Lab.run(kart, _throttle(), 300)
	kart.simulate(_throttle(1.0, true))
	assert_eq(kart.state.drift_direction, 1, "a drift to the right starts")
	var levels_seen: Array[int] = [kart.get_drift_level()]
	for tick: int in 150:
		kart.simulate(_throttle(1.0, true))
		if levels_seen[-1] != kart.get_drift_level():
			levels_seen.append(kart.get_drift_level())
	var expected_levels: Array[int] = [0, 1, 2, 3]
	assert_eq(levels_seen, expected_levels, "levels climb one by one")
	assert_eq(kart.state.drift_direction, 1, "still drifting")
	kart.simulate(_throttle())
	assert_eq(kart.state.drift_direction, 0, "releasing the button ends the drift")
	assert_eq(kart.state.boost_ticks, Simulation.ticks(stats.mini_turbo_3_duration) - 1,
			"level 3 mini-turbo, already one tick in")
	assert_eq(kart.mini_turbo_level, 3, "the tick tells the referee which mini-turbo it fired (ulti gauge)")
	var best := 0.0
	for tick: int in 60:
		kart.simulate(_throttle())
		best = maxf(best, kart.get_forward_speed())
	assert_eq(kart.mini_turbo_level, 0, "for that tick only")
	assert_gt(best, stats.max_speed + 2.0, "the mini-turbo goes past top speed")


## Feedback from the first drive (27/10): drifts were too tight for anything
## but the hairpin. At speed, a drift must cover the grey circuit's turns,
## from the 12 m hairpin to the 60 m sweeping curve.
func test_a_drift_at_speed_spans_hairpins_to_sweeping_curves() -> void:
	Track.ground(_world)
	await _settle()
	var radii: Array[float] = []
	for steer: float in [1.0, -1.0]:
		var kart := Lab.spawn(_world, Vector3(200.0 * steer, 0.0, 0.0))
		Lab.run(kart, _throttle(), 300)
		kart.simulate(_throttle(1.0, true))
		Lab.run(kart, _throttle(steer, true), 30)
		var turned := Lab.run_and_measure_turn(kart, _throttle(steer, true), 60)
		radii.append(kart.state.velocity.length() / turned)
	assert_lt(radii[0], 13.0, "stick inward: tight enough for the hairpin")
	assert_gt(radii[1], 60.0, "stick outward: wide enough for the big curve")


func test_a_long_tight_drift_holds_its_slide_without_spinning_out() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, _throttle(), 300)
	kart.simulate(_throttle(1.0, true))
	var widest := 0.0
	var narrowest := INF
	for tick: int in 300:
		kart.simulate(_throttle(1.0, true))
		var velocity := kart.state.velocity
		var slide := Lab.forward_of(kart).angle_to(Vector3(velocity.x, 0.0, velocity.z))
		widest = maxf(widest, slide)
		if tick >= 60:
			narrowest = minf(narrowest, slide)
	var target := kart.stats.drift_slip_angle
	assert_eq(kart.state.drift_direction, 1, "still drifting after 5 s")
	assert_lt(rad_to_deg(widest), target + 20.0, "the slide settles instead of growing")
	assert_gt(rad_to_deg(narrowest), target * 0.8, "and it really slides")
	assert_gt(kart.get_forward_speed(), 0.6 * kart.stats.max_speed, "keeps going")


func test_short_drift_gives_no_mini_turbo() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, _throttle(), 300)
	Lab.run(kart, _throttle(1.0, true), 20)
	assert_eq(kart.state.drift_direction, 1, "drifting")
	kart.simulate(_throttle())
	assert_eq(kart.state.drift_direction, 0, "drift over")
	assert_eq(kart.state.boost_ticks, 0, "too short for level 1")
	assert_eq(kart.mini_turbo_level, 0, "no mini-turbo for the ulti gauge either")


## A fully charged right drift, set straight into the kart's state.
func _charged_drift(kart: Kart) -> void:
	var charged := kart.capture_state()
	charged.drift_direction = 1
	charged.drift_charge = kart.stats.drift_level_3_charge + 1.0
	charged.drift_button_ticks = 120
	kart.restore_state(charged)


func test_releasing_a_drift_as_it_dies_from_low_speed_fires_nothing() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world)
	_charged_drift(kart)
	kart.simulate(KartInput.new())
	assert_eq(kart.state.drift_direction, 0, "the drift is over")
	assert_eq(kart.state.boost_ticks, 0, "too slow on the release tick: no mini-turbo")


func test_releasing_a_drift_as_it_dies_from_a_long_jump_fires_nothing() -> void:
	Track.ground(_world)
	await _settle()
	var kart := Lab.spawn(_world, Vector3(0.0, 30.0, 0.0))
	_charged_drift(kart)
	var flying := kart.capture_state()
	flying.velocity = Lab.forward_of(kart) * kart.stats.max_speed
	flying.air_ticks = Simulation.ticks(kart.stats.drift_max_air_time)
	kart.restore_state(flying)
	kart.simulate(KartInput.create(1.0, 0.0, 0.0))
	assert_false(kart.is_grounded(), "still in the air")
	assert_eq(kart.state.drift_direction, 0, "the drift is over")
	assert_eq(kart.state.boost_ticks, 0, "airborne too long on the release tick: no mini-turbo")


func test_drift_needs_speed_and_a_side_picked_in_time() -> void:
	Track.ground(_world)
	await _settle()
	var slow := Lab.spawn(_world, Vector3(-100.0, 0.0, 0.0))
	Lab.run(slow, _throttle(), 20)
	Lab.run(slow, _throttle(1.0, true), 10)
	assert_eq(slow.state.drift_direction, 0, "too slow to drift")

	var late := Lab.spawn(_world, Vector3(0.0, 0.0, 0.0))
	Lab.run(late, _throttle(), 300)
	Lab.run(late, _throttle(0.0, true), 30)
	Lab.run(late, _throttle(1.0, true), 10)
	assert_eq(late.state.drift_direction, 0, "a side picked after the entry window starts nothing")

	var quick := Lab.spawn(_world, Vector3(100.0, 0.0, 0.0))
	Lab.run(quick, _throttle(), 300)
	Lab.run(quick, _throttle(0.0, true), 5)
	Lab.run(quick, _throttle(-1.0, true), 1)
	assert_eq(quick.state.drift_direction, -1, "a side picked inside the window starts a drift")


func test_steering_tightens_or_widens_a_drift() -> void:
	Track.ground(_world)
	await _settle()
	var inward := Lab.spawn(_world, Vector3(-100.0, 0.0, 0.0))
	var outward := Lab.spawn(_world, Vector3(100.0, 0.0, 0.0))
	for kart: Kart in [inward, outward]:
		Lab.run(kart, _throttle(), 300)
		kart.simulate(_throttle(1.0, true))
	var inward_turn := Lab.run_and_measure_turn(inward, _throttle(1.0, true), 60)
	var outward_turn := Lab.run_and_measure_turn(outward, _throttle(-1.0, true), 60)
	assert_eq(outward.state.drift_direction, 1, "steering outward keeps the drift")
	assert_gt(inward_turn, outward_turn + 0.5, "inward turns tighter than outward")
	assert_gt(outward_turn, 0.0, "an outward drift still turns toward its side")


func test_drift_entry_does_not_swing_outward() -> void:
	Track.ground(_world)
	await _settle()
	var end_positions: Array[Vector3] = []
	for side: float in [1.0, -1.0]:
		var kart := Lab.spawn(_world, Vector3(100.0 * side, 0.0, 0.0))
		Lab.run(kart, _throttle(), 300)
		var start_pos := kart.global_position
		var start_right := kart.global_basis.x
		var max_outward := 0.0
		for tick: int in Simulation.ticks(0.5):
			kart.simulate(_throttle(side, true))
			var lateral := (kart.global_position - start_pos).dot(start_right)
			max_outward = maxf(max_outward, -side * lateral)
		assert_eq(kart.state.drift_direction, int(side), "drifting toward side %d" % int(side))
		assert_lt(max_outward, 0.25, "outward displacement stays under 0.25 m (side %d)" % int(side))
		assert_gt((kart.global_position - start_pos).dot(start_right) * side, 0.0,
				"moves inward over the first 0.5 s (side %d)" % int(side))
		end_positions.append(kart.global_position - start_pos)
	assert_almost_eq(end_positions[0].x, -end_positions[1].x, 1e-3, "symmetric X motion")
	assert_almost_eq(end_positions[0].z, end_positions[1].z, 1e-3, "symmetric Z motion")


func test_drift_entry_turns_the_nose_inward() -> void:
	Track.ground(_world)
	await _settle()
	for side: float in [1.0, -1.0]:
		var kart := Lab.spawn(_world, Vector3(100.0 * side, 0.0, 0.0))
		Lab.run(kart, _throttle(), 300)
		var start_heading := Lab.heading_of(kart)
		Lab.run(kart, _throttle(side, true), Simulation.ticks(0.2))
		var nose_turn := wrapf(Lab.heading_of(kart) - start_heading, -PI, PI) * side
		var required := deg_to_rad(kart.stats.drift_slip_angle) * 0.7
		assert_eq(kart.state.drift_direction, int(side), "drifting toward side %d" % int(side))
		assert_gte(nose_turn, required,
				"after 0.2 s the nose turns inward by at least 70 %% of drift_slip_angle (side %d)" % int(side))


func test_full_drift_after_one_second_keeps_steady_slide_and_turns_inward() -> void:
	Track.ground(_world)
	await _settle()
	var legacy_stats := KartStats.new()
	legacy_stats.drift_entry_nose_share = 0.0
	for steer_hold: float in [1.0, 0.0, -1.0]:
		var kart := Lab.spawn(_world, Vector3(-100.0, 0.0, 0.0))
		var legacy := Lab.spawn(_world, Vector3(100.0, 0.0, 0.0), 0.0, legacy_stats)
		Lab.run(kart, _throttle(), 300)
		Lab.run(legacy, _throttle(), 300)
		kart.simulate(_throttle(1.0, true))
		legacy.simulate(_throttle(1.0, true))
		Lab.run(kart, _throttle(steer_hold, true), Simulation.ticks(1.0))
		Lab.run(legacy, _throttle(steer_hold, true), Simulation.ticks(1.0))
		assert_eq(kart.state.drift_direction, 1, "still drifting after 1 s (steer %.1f)" % steer_hold)
		var v_new := kart.state.velocity
		var v_old := legacy.state.velocity
		var slide_new := rad_to_deg(Lab.forward_of(kart).angle_to(Vector3(v_new.x, 0.0, v_new.z)))
		var slide_old := rad_to_deg(Lab.forward_of(legacy).angle_to(Vector3(v_old.x, 0.0, v_old.z)))
		assert_almost_eq(slide_new, slide_old, 2.0,
				"steady-state slide matches legacy after 1 s (steer %.1f)" % steer_hold)
		if steer_hold < 0.0:
			assert_almost_eq(slide_new, kart.stats.drift_slip_angle, 2.0,
					"wide drift sits within 2 degrees of drift_slip_angle")
		var turn_new := Lab.run_and_measure_turn(kart, _throttle(steer_hold, true), Simulation.ticks(0.5))
		var turn_old := Lab.run_and_measure_turn(legacy, _throttle(steer_hold, true), Simulation.ticks(0.5))
		assert_gt(turn_new, 0.0, "turns toward drift side (steer %.1f)" % steer_hold)
		assert_almost_eq(turn_new, turn_old, 0.05, "same full-drift turn (steer %.1f)" % steer_hold)
		assert_almost_eq(kart.get_forward_speed(), legacy.get_forward_speed(), 0.1,
				"same full-drift speed (steer %.1f)" % steer_hold)
		assert_almost_eq(kart.state.drift_charge, legacy.state.drift_charge, 1e-5,
				"same mini-turbo charge (steer %.1f)" % steer_hold)
		kart.free()
		legacy.free()


func test_drift_entry_nose_share_zero_reproduces_legacy_drift() -> void:
	Track.ground(_world)
	await _settle()
	var legacy_stats := KartStats.new()
	legacy_stats.drift_entry_nose_share = 0.0
	var kart := Lab.spawn(_world, Vector3(-100.0, 0.0, 0.0), 0.0, legacy_stats)
	Lab.run(kart, _throttle(), 300)
	var start_pos := kart.global_position
	var max_left := 0.0
	var dt := Simulation.DT
	var input := _throttle(1.0, true)
	for tick: int in Simulation.ticks(0.5):
		var prev_heading := Lab.heading_of(kart)
		var prev_vel := kart.state.velocity
		var prev_steer := kart.state.steer
		kart.simulate(input)
		assert_eq(kart._drift_entry_nose_turn(kart.global_basis, kart.is_grounded()), 0.0,
				"zero entry share adds no nose kick")
		var next_steer := move_toward(prev_steer, input.steer, legacy_stats.steer_response * dt)
		var expected_yaw := (legacy_stats.drift_turn_rate + legacy_stats.drift_steer_range * next_steer) * dt
		var actual_yaw := wrapf(Lab.heading_of(kart) - prev_heading, -PI, PI)
		assert_almost_eq(actual_yaw, expected_yaw, 1e-5, "yaw follows base drift rate only")
		var v_f_after_turn := prev_vel.dot(-kart.global_basis.z)
		var v_s_after_turn := prev_vel.dot(kart.global_basis.x)
		var target := -deg_to_rad(legacy_stats.drift_slip_angle)
		var slip_before := atan2(v_s_after_turn, v_f_after_turn)
		var expected_slip := target + (slip_before - target) * exp(-legacy_stats.drift_grip * dt)
		var expected_speed := maxf(kart._update_forward_speed(Vector2(v_f_after_turn, v_s_after_turn).length(), input)
				- legacy_stats.drift_drag * dt, 0.0)
		var expected_motion := Vector2(cos(expected_slip), sin(expected_slip)) * expected_speed
		assert_eq(kart._drift_motion(v_f_after_turn, v_s_after_turn, input), expected_motion,
				"drift motion at share 0 matches legacy formula bit-for-bit")
		var actual_slip := atan2(kart.state.velocity.dot(kart.global_basis.x),
				kart.state.velocity.dot(-kart.global_basis.z))
		assert_almost_eq(actual_slip, expected_slip, 1e-5, "simulated slip follows legacy decay")
		max_left = maxf(max_left, start_pos.x - kart.global_position.x)
	assert_gt(max_left, 0.4, "share 0 reproduces the legacy outward swing")


func test_drift_entry_in_air_and_with_steer_lever_stays_coherent() -> void:
	Track.ground(_world)
	await _settle()
	var air_kart := Lab.spawn(_world, Vector3(-100.0, 0.0, 0.0))
	Lab.run(air_kart, _throttle(), 120)
	air_kart.simulate(_throttle(1.0, true))
	var lifted := air_kart.capture_state()
	lifted.transform.origin.y += 8.0
	air_kart.restore_state(lifted)
	var kart_turn := 0.0
	var path_turn := 0.0
	var prev_heading := Lab.heading_of(air_kart)
	var prev_path := atan2(air_kart.state.velocity.x, -air_kart.state.velocity.z)
	for tick: int in 12:
		air_kart.simulate(_throttle(1.0, true))
		assert_false(air_kart.is_grounded(), "in the air during drift entry")
		var heading := Lab.heading_of(air_kart)
		var path := atan2(air_kart.state.velocity.x, -air_kart.state.velocity.z)
		kart_turn += wrapf(heading - prev_heading, -PI, PI)
		path_turn += wrapf(path - prev_path, -PI, PI)
		prev_heading = heading
		prev_path = path
	assert_gt(kart_turn, deg_to_rad(5.0), "still turns inward in the air")
	assert_almost_eq(path_turn / kart_turn, air_kart.stats.air_carve, 0.01,
			"air path still bends by air_carve of total nose turn")

	var frozen_kart := Lab.spawn(_world, Vector3(100.0, 0.0, 0.0))
	var freeze := LeverEffect.new()
	freeze.levers = KartLevers.new()
	freeze.levers.steer_factor = 0.0
	frozen_kart.add_effect(RunningEffect.create(RunningEffect.Kind.LASTING, null, freeze, 600, -1))
	Lab.run(frozen_kart, _throttle(), 120)
	var before_heading := Lab.heading_of(frozen_kart)
	Lab.run(frozen_kart, _throttle(1.0, true), 12)
	assert_eq(frozen_kart.state.drift_direction, 1, "drift started")
	assert_almost_eq(Lab.heading_of(frozen_kart), before_heading, 1e-5,
			"steer_factor 0 keeps the nose straight even on drift entry")


# --- Surfaces ----------------------------------------------------------------------

func test_grass_lowers_top_speed() -> void:
	Track.ground(_world, Track.GRASS)
	await _settle()
	var kart := Lab.spawn(_world)
	Lab.run(kart, _throttle(), 600)
	var cap := kart.stats.max_speed * Track.GRASS.speed_factor
	assert_between(kart.get_forward_speed(), 0.75 * cap, cap + 1e-3, "slower on grass")


func test_driving_onto_grass_slows_the_kart_down() -> void:
	Track.strip(_world, 60.0, -100.0)
	Track.strip(_world, -100.0, -600.0, Track.GRASS)
	await _settle()
	var kart := Lab.spawn(_world, Vector3(0.0, 0.0, 50.0))
	var ticks := 0
	while kart.global_position.z > -100.0 and ticks < 900:
		kart.simulate(_throttle())
		ticks += 1
	var speed_on_entry := kart.get_forward_speed()
	Lab.run(kart, _throttle(), 180)
	assert_gt(speed_on_entry, 0.8 * kart.stats.max_speed, "fast on the road")
	assert_lt(kart.get_forward_speed(), kart.stats.max_speed * Track.GRASS.speed_factor + 1e-3,
			"slowed to the grass speed")


func test_booster_pad_gives_a_boost() -> void:
	Track.ground(_world)
	Track.box(_world, Vector3(10.0, 0.04, 6.0), Vector3(0.0, 0.0, -63.0), Track.BOOSTER)
	await _settle()
	var kart := Lab.spawn(_world)
	var best := 0.0
	var boosted := false
	for tick: int in 400:
		kart.simulate(_throttle())
		best = maxf(best, kart.get_forward_speed())
		boosted = boosted or kart.is_boosting()
	assert_true(boosted, "the pad gives a boost")
	assert_gt(best, kart.stats.max_speed + 4.0, "the boost goes past top speed")


# --- Ground, air, landings -------------------------------------------------------------

func test_kart_follows_rolling_ground_without_taking_off() -> void:
	Track.ground(_world)
	Track.waves(_world, 0.0, -240.0, 0.6, 24.0)
	await _settle()
	var kart := Lab.spawn(_world, Vector3(0.0, 0.0, 40.0))
	var airborne_ticks := 0
	var lowest_up := 1.0
	for tick: int in 900:
		kart.simulate(_throttle())
		var z := kart.global_position.z
		if z < 0.0 and z > -240.0:
			airborne_ticks += 0 if kart.is_grounded() else 1
			lowest_up = minf(lowest_up, kart.global_basis.y.y)
	assert_eq(airborne_ticks, 0, "always on the ground")
	assert_gt(lowest_up, cos(deg_to_rad(15.0)), "only tilts with the slopes")
	assert_lt(kart.global_position.z, -240.0, "got through")


func test_jump_flies_and_lands_cleanly() -> void:
	Track.ground(_world)
	Track.ramp(_world, -40.0, 12.0, 2.5)
	await _settle()
	var kart := Lab.spawn(_world, Vector3(0.0, 0.0, 20.0))
	var flight := 0
	var longest_flight := 0
	var takeoff_speed := 0.0
	var landed_at := -1
	var bounces := 0
	var speed_after := 0.0
	var up_after := 0.0
	for tick: int in 600:
		var was_grounded := kart.is_grounded()
		var speed_before := _horizontal_speed(kart)
		kart.simulate(_throttle())
		if not kart.is_grounded():
			if was_grounded and landed_at < 0:
				takeoff_speed = speed_before
			flight += 1
		else:
			if flight >= 20 and landed_at < 0:
				landed_at = tick
			longest_flight = maxi(longest_flight, flight)
			flight = 0
		if landed_at >= 0 and tick > landed_at and tick <= landed_at + 120:
			bounces += 0 if kart.is_grounded() else 1
			if tick == landed_at + 30:
				speed_after = _horizontal_speed(kart)
			if tick == landed_at + 60:
				up_after = kart.global_basis.y.y
	assert_gt(longest_flight, 20, "the ramp launches the kart")
	assert_eq(bounces, 0, "no bounce after landing")
	assert_gt(speed_after, 0.75 * takeoff_speed, "keeps its speed through the landing")
	assert_gt(up_after, 0.999, "lands level")


func test_steering_in_the_air_is_much_weaker() -> void:
	Track.ground(_world)
	Track.ramp(_world, -40.0, 12.0, 2.5)
	await _settle()
	var flyer := Lab.spawn(_world, Vector3(0.0, 0.0, 20.0))
	var ticks := 0
	while (flyer.is_grounded() or flyer.global_position.z > -40.0) and ticks < 600:
		flyer.simulate(_throttle())
		ticks += 1
	var driver := Lab.spawn(_world, Vector3(200.0, 0.0, 20.0))
	Lab.run(driver, _throttle(), ticks)
	# The applied steering ramps up over a few ticks: measure at full lock.
	Lab.run(flyer, _throttle(1.0), 10)
	Lab.run(driver, _throttle(1.0), 10)
	var air_turn := Lab.run_and_measure_turn(flyer, _throttle(1.0), 8)
	var ground_turn := Lab.run_and_measure_turn(driver, _throttle(1.0), 8)
	assert_false(flyer.is_grounded(), "measured in the air")
	assert_almost_eq(air_turn / ground_turn, flyer.stats.air_steer_factor, 0.1,
			"air steering is air_steer_factor times the ground steering")


func test_kart_never_tips_over_whatever_the_driver_does() -> void:
	Lab.build_arena(_world)
	await _settle()
	var kart := Lab.spawn(_world, Vector3(0.0, 0.0, 30.0))
	var lowest_up := 1.0
	var broken := false
	var sank := false
	var escaped := false
	for input: KartInput in Lab.scripted_inputs(3600, 11):
		kart.simulate(input)
		var p := kart.global_position
		lowest_up = minf(lowest_up, kart.global_basis.y.y)
		broken = broken or not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z))
		sank = sank or p.y < 0.2
		escaped = escaped or absf(p.x) > 25.0 or p.z > 50.0 or p.z < -350.0
	assert_false(broken, "the position stays finite")
	assert_false(sank, "never sinks into the ground")
	assert_false(escaped, "never goes through a wall")
	assert_gt(lowest_up, cos(deg_to_rad(55.0)), "never tips over")


# --- Walls -------------------------------------------------------------------------

func test_kart_hitting_a_wall_at_a_shallow_angle_turns_along_it() -> void:
	Track.ground(_world)
	Track.wall_facing_left(_world, 3.0, 20.0, -600.0)
	await _settle()
	var kart := Lab.spawn(_world, Vector3.ZERO, -12.0)
	var closest := -INF
	var through := false
	for tick: int in 360:
		kart.simulate(_throttle())
		closest = maxf(closest, kart.global_position.x)
		# Whatever its heading, the chassis centre stays at least half a width
		# from the wall face.
		through = through or kart.global_position.x > 3.0 - kart.stats.chassis_size.x * 0.5 + 0.05
	var half := kart.stats.chassis_size * 0.5
	var angle := deg_to_rad(12.0)
	assert_false(through, "the chassis never goes into the wall")
	assert_gt(closest, 3.0 - (half.x * cos(angle) + half.z * sin(angle)) - 0.1, "it does reach the wall")
	assert_almost_eq(Lab.heading_of(kart), 0.0, deg_to_rad(2.0), "the hit turned it along the wall")
	assert_lt(kart.global_position.z, -100.0, "keeps going along the wall")
	assert_gt(kart.get_forward_speed(), 0.85 * kart.stats.max_speed, "a scrape costs little speed")


func test_head_on_wall_stops_the_kart_without_letting_it_through() -> void:
	Track.ground(_world)
	Track.wall_across(_world, -30.0)
	await _settle()
	var kart := Lab.spawn(_world)
	var furthest := INF
	for tick: int in 300:
		kart.simulate(_throttle())
		furthest = minf(furthest, kart.global_position.z)
	var half_length := kart.stats.chassis_size.z * 0.5
	assert_gt(furthest, -30.0 + half_length - 0.05, "stops at the wall")
	assert_lt(absf(kart.get_forward_speed()), 3.0, "pressed against the wall, barely moving")
