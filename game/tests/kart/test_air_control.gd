extends GutTest
## Control in the air (circuit des limites, part 2, piece 5b): steering in
## the air turns the kart, and bends its path by KartStats.air_carve of that
## turn, without gaining or losing speed; in a drift too.

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	Track.ground(_world)
	Track.ramp(_world, -40.0, 12.0, 2.5)
	await wait_physics_frames(2)


## A kart of `stats` driven flat out off the ramp, until it has been in the
## air for a few ticks.
func _launch(stats: KartStats) -> Kart:
	var kart := Lab.spawn(_world, Vector3(0.0, 0.0, 60.0), 0.0, stats)
	var ticks := 0
	while (kart.is_grounded() or kart.global_position.z > -40.0) and ticks < 900:
		kart.simulate(KartInput.create(1.0, 0.0, 0.0))
		ticks += 1
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), 3)
	assert_false(kart.is_grounded(), "in the air")
	return kart


static func _path_heading(kart: Kart) -> float:
	return atan2(kart.state.velocity.x, -kart.state.velocity.z)


static func _flat_speed(kart: Kart) -> float:
	return Vector2(kart.state.velocity.x, kart.state.velocity.z).length()


## Turn of the kart and of its path over `ticks` ticks of `input` in the air
## (radians, positive to the right), and the flat speed at the end against
## what the air drag alone leaves.
func _steer_in_the_air(kart: Kart, input: KartInput, ticks: int) -> Array[float]:
	var kart_turn := 0.0
	var path_turn := 0.0
	var heading := Lab.heading_of(kart)
	var path := _path_heading(kart)
	var expected := _flat_speed(kart)
	for i: int in ticks:
		kart.simulate(input)
		assert_false(kart.is_grounded(), "still in the air")
		expected *= 1.0 - kart.stats.air_drag * Simulation.DT
		kart_turn += wrapf(Lab.heading_of(kart) - heading, -PI, PI)
		path_turn += wrapf(_path_heading(kart) - path, -PI, PI)
		heading = Lab.heading_of(kart)
		path = _path_heading(kart)
	return [kart_turn, path_turn, _flat_speed(kart), expected]


func test_the_path_bends_by_air_carve_of_the_kart_s_turn() -> void:
	var stats := KartStats.new()
	assert_almost_eq(stats.air_carve, 0.5, 1e-6, "half the turn by default")
	var kart := _launch(stats)
	var turns := _steer_in_the_air(kart, KartInput.create(1.0, 0.0, 1.0), 20)
	assert_gt(turns[0], deg_to_rad(4.0), "the kart turns right")
	assert_almost_eq(turns[1] / turns[0], 0.5, 0.01, "its path half as much")
	assert_almost_eq(turns[2], turns[3], 1e-3, "no speed gained or lost")


func test_with_no_air_carve_only_the_kart_turns() -> void:
	var stats := KartStats.new()
	stats.air_carve = 0.0
	var kart := _launch(stats)
	var turns := _steer_in_the_air(kart, KartInput.create(1.0, 0.0, -1.0), 20)
	assert_lt(turns[0], -deg_to_rad(4.0), "the kart turns left")
	assert_almost_eq(turns[1], 0.0, 1e-6, "its path does not")
	assert_almost_eq(turns[2], turns[3], 1e-3, "air drag only")


func test_with_full_air_carve_the_path_follows_the_nose() -> void:
	var stats := KartStats.new()
	stats.air_carve = 1.0
	var kart := _launch(stats)
	var turns := _steer_in_the_air(kart, KartInput.create(1.0, 0.0, 1.0), 20)
	assert_almost_eq(turns[1], turns[0], 0.002, "the path turns as much as the kart")


func test_a_drift_in_the_air_bends_the_path_too() -> void:
	# A drift started on flat ground, away from the ramp, then lifted into
	# the air as it is.
	var kart := Lab.spawn(_world, Vector3(60.0, 0.0, 60.0), 0.0, KartStats.new())
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), 90)
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.6, true), 20)
	assert_eq(kart.state.drift_direction, 1, "drifting right")
	var lifted := kart.state.copy()
	lifted.transform.origin.y += 6.0
	kart.restore_state(lifted)
	var turns := _steer_in_the_air(kart, KartInput.create(1.0, 0.0, 0.6, true), 15)
	assert_eq(kart.state.drift_direction, 1, "still drifting")
	assert_gt(turns[0], deg_to_rad(2.0), "the kart turns right")
	assert_almost_eq(turns[1] / turns[0], 0.5, 0.01, "its path half as much")


func test_it_lands_heading_where_it_steered() -> void:
	var kart := _launch(KartStats.new())
	Lab.run(kart, KartInput.create(1.0, 0.0, 1.0), 20)
	var ticks := 0
	while not kart.is_grounded() and ticks < 300:
		kart.simulate(KartInput.create(1.0, 0.0, 0.0))
		ticks += 1
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), 60)
	assert_true(kart.is_grounded(), "landed")
	assert_gt(kart.global_position.x, 1.0, "carried off to the right of the ramp's line")
	assert_gt(_path_heading(kart), deg_to_rad(4.0), "and still going that way")
