extends GutTest
## The driving levers (KartLevers, docs §5.3 "la prise"): the one way items
## and ultis act on driving. The kart reads them every tick from the effects
## lasting on it (top speed, acceleration, grip, steering, all-terrain);
## KartContacts reads ghost and weight. Several add up. Left neutral, they
## change nothing, to the last bit. Effects are put on the kart by hand
## here; the referee counts them down in a race (RacePowers).

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	Track.ground(_world)
	await wait_physics_frames(2)


## An effect lasting on `kart` that sets `levers`.
func _lasting(kart: Kart, levers: KartLevers) -> RunningEffect:
	var lever := LeverEffect.new()
	lever.levers = levers
	var running := RunningEffect.create(RunningEffect.Kind.LASTING, null, lever, Simulation.ticks(60.0), -1)
	kart.add_effect(running)
	return running


func _levers(field: String, value: Variant) -> KartLevers:
	var levers := KartLevers.new()
	levers.set(field, value)
	return levers


func test_levers_add_up_factors_multiply_and_a_switch_is_on_when_any_turns_it_on() -> void:
	var kart := Lab.spawn(_world)
	assert_eq(kart.levers().speed_factor, 1.0, "neutral without any effect")
	_lasting(kart, _levers("speed_factor", 1.2))
	_lasting(kart, _levers("speed_factor", 0.5))
	_lasting(kart, _levers("ghost", true))
	_lasting(kart, KartLevers.new())
	var levers := kart.levers()
	assert_almost_eq(levers.speed_factor, 0.6, 1e-9)
	assert_true(levers.ghost)
	assert_false(levers.untouchable)
	assert_eq(levers.grip_factor, 1.0)


func test_neutral_levers_change_nothing_to_the_last_bit() -> void:
	var kart := Lab.spawn(_world)
	var inputs := Lab.scripted_inputs(600, 3)
	var start := kart.capture_state()
	var plain: Array = []
	for input: KartInput in inputs:
		kart.simulate(input)
		plain.append(kart.state.to_array().slice(0, 10))
	kart.restore_state(start)
	_lasting(kart, KartLevers.new())
	var with_levers: Array = []
	for input: KartInput in inputs:
		kart.simulate(input)
		with_levers.append(kart.state.to_array().slice(0, 10))
	assert_eq(with_levers, plain, "the same ten seconds of driving, drifts and all")


func test_the_speed_lever_changes_the_top_speed_and_the_acceleration_lever_how_soon_it_comes() -> void:
	var stats := KartStats.new()
	var plain := Lab.spawn(_world, Vector3(-12.0, 0.0, 0.0))
	var fast := Lab.spawn(_world, Vector3(-4.0, 0.0, 0.0))
	var quick := Lab.spawn(_world, Vector3(4.0, 0.0, 0.0))
	_lasting(fast, _levers("speed_factor", 1.2))
	_lasting(quick, _levers("acceleration_factor", 2.0))
	var throttle := KartInput.create(1.0, 0.0, 0.0)
	for kart: Kart in [plain, fast, quick]:
		Lab.run(kart, throttle, Simulation.ticks(1.0))
	assert_gt(quick.get_forward_speed(), plain.get_forward_speed() * 1.3, "twice the push: faster up to speed")
	for kart: Kart in [plain, fast, quick]:
		Lab.run(kart, throttle, Simulation.ticks(9.0))
	assert_almost_eq(plain.get_forward_speed(), stats.max_speed, 0.3)
	assert_almost_eq(fast.get_forward_speed(), stats.max_speed * 1.2, 0.3, "a fifth faster")
	assert_almost_eq(quick.get_forward_speed(), stats.max_speed, 0.3, "no faster in the end")


func test_less_grip_turns_less_at_speed_and_a_reversed_steering_turns_the_other_way() -> void:
	var plain := Lab.spawn(_world, Vector3(-12.0, 0.0, 0.0))
	var slippery := Lab.spawn(_world, Vector3(0.0, 0.0, 0.0))
	var reversed := Lab.spawn(_world, Vector3(12.0, 0.0, 0.0))
	_lasting(slippery, _levers("grip_factor", 0.3))
	_lasting(reversed, _levers("steer_factor", -1.0))
	var turns: Array[float] = []
	for kart: Kart in [plain, slippery, reversed]:
		Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(3.0))
		turns.append(Lab.run_and_measure_turn(kart, KartInput.create(1.0, 0.0, 1.0), Simulation.ticks(0.5)))
	assert_gt(turns[0], 0.3, "steering right turns right")
	assert_lt(turns[1], turns[0] * 0.6, "a slippery road: the tyres hold a wider turn")
	assert_lt(turns[2], -0.3, "reversed: steering right turns left")


## Two karts side by side, overlapping, the right one driving into the
## left one at 6 m/s.
func _pair() -> Array[Kart]:
	var left := Lab.spawn(_world, Vector3(0.0, 0.0, 0.0))
	var right := Lab.spawn(_world, Vector3(0.9, 0.0, 0.0))
	var state := right.capture_state()
	state.velocity = Vector3(-6.0, 0.0, 0.0)
	right.restore_state(state)
	return [left, right]


func test_a_ghost_goes_through_the_other_karts() -> void:
	var karts := _pair()
	assert_eq(KartContacts.resolve(karts), 1, "they touch")
	karts = _pair()
	_lasting(karts[0], _levers("ghost", true))
	var before := karts[1].capture_state()
	assert_eq(KartContacts.resolve(karts), 0, "a ghost: no contact")
	assert_true(karts[1].state.equals(before), "nothing pushed")


func test_a_heavier_kart_is_pushed_less_and_pushes_more() -> void:
	var even := _pair()
	var left_start := even[0].state.velocity
	var right_start := even[1].state.velocity
	KartContacts.resolve(even)
	var even_left := (even[0].state.velocity - left_start).length()
	var even_right := (even[1].state.velocity - right_start).length()
	assert_almost_eq(even_left, even_right, 1e-4, "the same weight: the same push")
	var heavy := _pair()
	_lasting(heavy[0], _levers("weight_factor", 3.0))
	KartContacts.resolve(heavy)
	var heavy_left := (heavy[0].state.velocity - left_start).length()
	var heavy_right := (heavy[1].state.velocity - right_start).length()
	assert_almost_eq(heavy_left * 3.0, heavy_right, 1e-3, "three times as heavy: a third of the push")
	assert_gt(heavy_right, even_right, "and the light one bounces off harder")
