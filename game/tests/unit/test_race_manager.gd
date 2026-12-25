extends GutTest

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

class ThrottleSource extends InputSource:
	var polls: int = 0

	func poll(_tick: int) -> KartInput:
		polls += 1
		return KartInput.create(1.0, 0.0, 0.0)


func _make_manager(race_seed: int, slots: Array[PlayerSlot]) -> RaceManager:
	var manager: RaceManager = autofree(RaceManager.new())
	manager.setup(race_seed, slots)
	return manager


func _bots(count: int) -> Array[PlayerSlot]:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		slots.append(PlayerSlot.bot(i))
	return slots


func _draw_sequence(manager: RaceManager, count: int) -> Array[int]:
	var draws: Array[int] = []
	for i: int in count:
		draws.append(manager.roll_range(0, 1_000_000))
	return draws


func test_same_seed_gives_same_draws() -> void:
	var a := _make_manager(42, _bots(8))
	var b := _make_manager(42, _bots(8))
	assert_eq(_draw_sequence(a, 200), _draw_sequence(b, 200))


func test_different_seeds_give_different_draws() -> void:
	var a := _make_manager(1, _bots(8))
	var b := _make_manager(2, _bots(8))
	assert_ne(_draw_sequence(a, 50), _draw_sequence(b, 50))


func test_setup_again_restarts_the_draws() -> void:
	var manager := _make_manager(7, _bots(2))
	var first := _draw_sequence(manager, 20)
	manager.setup(7, _bots(2))
	assert_eq(_draw_sequence(manager, 20), first)


func test_kart_count_is_not_fixed() -> void:
	for count: int in [1, 8, 12]:
		var manager := _make_manager(0, _bots(count))
		manager.step()
		assert_eq(manager.kart_count(), count)


func test_step_collects_each_slot_input() -> void:
	var recorded: Array[KartInput] = [
		KartInput.create(1.0, 0.0, -0.5),
		KartInput.create(0.0, 1.0, 0.5, true),
	]
	var slots: Array[PlayerSlot] = [
		PlayerSlot.local_human(0, 1, ReplayInputSource.new(recorded)),
		PlayerSlot.bot(1),
	]
	var manager := _make_manager(0, slots)

	manager.step()
	assert_eq(manager.tick, 1)
	assert_true(manager.get_input(0).equals(recorded[0]))
	assert_true(manager.get_input(1).is_neutral())

	manager.step()
	assert_true(manager.get_input(0).equals(recorded[1]))

	manager.step()
	assert_true(manager.get_input(0).is_neutral(), "past the recording, input is neutral")


func test_step_drives_each_kart_with_its_slot_input() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	Track.ground(world)
	await wait_physics_frames(2)
	var driven := Lab.spawn(world, Vector3(-10.0, 0.0, 0.0))
	var idle := Lab.spawn(world, Vector3(10.0, 0.0, 0.0))
	var full_throttle: Array[KartInput] = []
	for i: int in 120:
		full_throttle.append(KartInput.create(1.0, 0.0, 0.0))
	var slots: Array[PlayerSlot] = [
		PlayerSlot.local_human(0, 1, ReplayInputSource.new(full_throttle)),
		PlayerSlot.bot(1),
	]
	var manager := _make_manager(0, slots)
	var karts: Array[Kart] = [driven, idle]
	manager.set_karts(karts)
	for i: int in 120:
		manager.step()
	assert_lt(driven.global_position.z, -20.0, "slot 0's throttle drove kart 0 forward")
	assert_almost_eq(idle.global_position.z, 0.0, 1e-3, "the bot does nothing yet, kart 1 stays put")


func test_setup_again_detaches_the_karts() -> void:
	var manager := _make_manager(0, _bots(1))
	var karts: Array[Kart] = [autofree(Kart.new())]
	manager.set_karts(karts)
	manager.driven_elsewhere = PackedByteArray([1])
	manager.setup(0, _bots(1))
	assert_eq(manager.karts.size(), 0)
	assert_true(manager.driven_elsewhere.is_empty())


func test_remote_kart_is_neither_polled_nor_simulated() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	Track.ground(world)
	await wait_physics_frames(2)
	var remote := Lab.spawn(world, Vector3.ZERO)
	var source := ThrottleSource.new()
	var slots: Array[PlayerSlot] = [PlayerSlot.new(0, PlayerSlot.Kind.REMOTE, source)]
	var manager := _make_manager(0, slots)
	manager.set_karts([remote])
	manager.driven_elsewhere = PackedByteArray([1])
	var before := remote.capture_state()
	before.velocity = Vector3(0.0, 0.0, -10.0)
	remote.restore_state(before)
	for _i: int in 30:
		manager.step()
	assert_eq(source.polls, 0)
	assert_eq(remote.state.to_array(), before.to_array())


func test_local_humans_are_counted_among_slots() -> void:
	var slots: Array[PlayerSlot] = [
		PlayerSlot.local_human(0, 1, InputSource.new()),
		PlayerSlot.local_human(1, 2, InputSource.new()),
		PlayerSlot.bot(2),
	]
	var manager := _make_manager(0, slots)
	assert_eq(manager.local_human_count(), 2)
	assert_eq(slots[1].local_player_number, 2)
	assert_eq(slots[2].local_player_number, 0)
