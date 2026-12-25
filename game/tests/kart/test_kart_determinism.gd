extends GutTest
## The same inputs from the same state must give the same motion, bit for bit,
## on the same machine (docs §4.3): replays and the network rely on it.

const Lab := preload("res://tests/support/driving_lab.gd")

const TICKS: int = 1800


## Builds a fresh arena, drives one kart through `inputs` and returns its state
## after every tick. The arena is freed before returning.
func _record_run(inputs: Array[KartInput]) -> Array:
	var world := Node3D.new()
	add_child(world)
	Lab.build_arena(world)
	await wait_physics_frames(2)
	var kart := Lab.spawn(world, Vector3(0.0, 0.0, 30.0))
	var states: Array = []
	for input: KartInput in inputs:
		kart.simulate(input)
		states.append(kart.capture_state().to_array())
	remove_child(world)
	world.free()
	return states


## Index of the first tick whose states differ, -1 if none.
func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_same_inputs_give_the_same_trajectory() -> void:
	var inputs := Lab.scripted_inputs(TICKS, 3)
	var first: Array = await _record_run(inputs)
	var second: Array = await _record_run(inputs)
	assert_eq(first.size(), TICKS)
	assert_eq(_first_difference(first, second), -1, "first tick that differs (-1: none)")


func test_different_inputs_give_different_trajectories() -> void:
	# Guards the comparison itself: it must be able to see a difference.
	var first: Array = await _record_run(Lab.scripted_inputs(TICKS, 3))
	var second: Array = await _record_run(Lab.scripted_inputs(TICKS, 4))
	assert_ne(_first_difference(first, second), -1)


func test_restoring_a_snapshot_replays_the_same_ticks() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	Lab.build_arena(world)
	await wait_physics_frames(2)
	var kart := Lab.spawn(world, Vector3(0.0, 0.0, 30.0))
	var inputs := Lab.scripted_inputs(1200, 5)
	for i: int in 600:
		kart.simulate(inputs[i])
	var snapshot := kart.capture_state()
	var first: Array = []
	for i: int in range(600, 1200):
		kart.simulate(inputs[i])
		first.append(kart.capture_state().to_array())
	kart.restore_state(snapshot)
	var second: Array = []
	for i: int in range(600, 1200):
		kart.simulate(inputs[i])
		second.append(kart.capture_state().to_array())
	assert_eq(_first_difference(first, second), -1, "first tick that differs after restoring (-1: none)")
