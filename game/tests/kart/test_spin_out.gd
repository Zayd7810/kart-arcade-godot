extends GutTest
## A kart hit by an item spins out (Kart.spin_out(), called by the referee):
## no control, a hard slowdown, no boost and no drift, then it drives again.

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	Track.ground(_world)
	await wait_physics_frames(2)


## A kart at full speed on flat ground, heading toward -Z.
func _kart_at_speed() -> Kart:
	var kart := Lab.spawn(_world)
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(4.0))
	return kart


func test_a_hit_kart_slows_down_hard_and_ignores_its_driver() -> void:
	var kart := _kart_at_speed()
	var speed := kart.get_forward_speed()
	var heading := -kart.global_basis.z
	kart.spin_out(Simulation.ticks(1.0))
	assert_true(kart.is_spinning())
	Lab.run(kart, KartInput.create(1.0, 0.0, 1.0), Simulation.ticks(0.5))
	var expected := speed - kart.stats.spin_deceleration * 0.5
	assert_almost_eq(kart.get_forward_speed(), expected, 0.5, "the hit slows it, the throttle does nothing")
	assert_almost_eq((-kart.global_basis.z).angle_to(heading), 0.0, 0.01, "the steering does nothing either")
	Lab.run(kart, KartInput.create(1.0, 0.0, 1.0), Simulation.ticks(0.5))
	assert_false(kart.is_spinning(), "over after its time")
	var slowest := kart.get_forward_speed()
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(0.5))
	assert_gt(kart.get_forward_speed(), slowest + 3.0, "then it drives again")


func test_a_hit_takes_the_boost_and_the_drift_without_a_mini_turbo() -> void:
	var kart := _kart_at_speed()
	kart.add_boost(Simulation.ticks(2.0))
	Lab.run(kart, KartInput.create(1.0, 0.0, 1.0, true), Simulation.ticks(1.5))
	assert_ne(kart.state.drift_direction, 0, "drifting")
	assert_gt(kart.get_drift_level(), 0, "with a charge")
	kart.spin_out(Simulation.ticks(0.5))
	assert_false(kart.is_boosting(), "boost lost")
	assert_eq(kart.state.drift_direction, 0, "drift lost")
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(0.5))
	assert_false(kart.is_boosting(), "letting go of drift after the hit fires nothing")


func test_no_boost_while_spinning_out_and_the_longest_hit_wins() -> void:
	var kart := _kart_at_speed()
	kart.spin_out(Simulation.ticks(1.0))
	kart.add_boost(Simulation.ticks(1.0))
	assert_false(kart.is_boosting())
	kart.spin_out(Simulation.ticks(0.2))
	assert_eq(kart.state.spin_ticks, Simulation.ticks(1.0), "a shorter hit does not cut a longer one")


func test_placing_the_kart_ends_the_spin() -> void:
	var kart := _kart_at_speed()
	kart.spin_out(Simulation.ticks(1.0))
	kart.place(Transform3D(Basis.IDENTITY, Vector3.UP * kart.rest_height()))
	assert_false(kart.is_spinning(), "put back on the road, it drives at once")
