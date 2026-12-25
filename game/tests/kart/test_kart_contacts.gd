extends GutTest
## Karts touching each other (docs §4.4): resolved by the simulation, not the
## physics engine. They push, trade speed along the contact, and never fly
## off or get pushed through a wall.

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

var _world: Node3D


func _flat_world() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	Track.ground(_world)
	await wait_physics_frames(2)


## A referee without a track: it steps the karts and resolves contacts.
func _referee(karts: Array[Kart], inputs: Array[KartInput]) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in karts.size():
		var frames: Array[KartInput] = []
		for tick: int in 600:
			frames.append(inputs[i])
		slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames)))
	var manager: RaceManager = autofree(RaceManager.new())
	manager.setup(0, slots)
	manager.set_karts(karts)
	return manager


func _set_velocity(kart: Kart, velocity: Vector3) -> void:
	var state := kart.capture_state()
	state.velocity = velocity
	kart.restore_state(state)


func _flat_gap(a: Kart, b: Kart) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


func test_overlapping_karts_are_eased_apart_without_being_thrown() -> void:
	await _flat_world()
	var a := Lab.spawn(_world, Vector3(0.0, 0.0, 0.0))
	var b := Lab.spawn(_world, Vector3(0.8, 0.0, 0.0))
	var karts: Array[Kart] = [a, b]
	var manager := _referee(karts, [KartInput.new(), KartInput.new()] as Array[KartInput])
	var fastest := 0.0
	for tick: int in 20:
		manager.step()
		fastest = maxf(fastest, maxf(a.state.velocity.length(), b.state.velocity.length()))
	assert_gt(_flat_gap(a, b), a.stats.chassis_size.x - 0.05, "side by side, no longer overlapping")
	assert_lt(fastest, 0.5, "parted, not thrown")


func test_a_kart_running_into_another_from_behind_pushes_it_on() -> void:
	await _flat_world()
	var rear := Lab.spawn(_world, Vector3(0.0, 0.0, 0.0))
	var front := Lab.spawn(_world, Vector3(0.0, 0.0, -3.0))
	_set_velocity(rear, Vector3(0.0, 0.0, -20.0))
	_set_velocity(front, Vector3(0.0, 0.0, -10.0))
	var karts: Array[Kart] = [rear, front]
	var manager := _referee(karts, [KartInput.new(), KartInput.new()] as Array[KartInput])
	var before := Vector2.ZERO
	var after := Vector2.ZERO
	for tick: int in 60:
		before = Vector2(rear.get_forward_speed(), front.get_forward_speed())
		manager.step()
		if manager.contacts > 0:
			after = Vector2(rear.get_forward_speed(), front.get_forward_speed())
			break
	assert_ne(after, Vector2.ZERO, "they touched")
	assert_gt(after.y - before.y, 3.0, "the front kart got pushed on")
	assert_lt(after.x, before.x - 3.0, "the rear kart lost speed")
	assert_gt(after.x, 0.0, "still going forward: no bounce back")
	var closing_before := before.x - before.y
	var closing_after := after.x - after.y
	assert_gt(closing_after, -closing_before * KartContacts.BOUNCE - 0.6, "parting slowly at most")
	assert_almost_eq(after.x + after.y, before.x + before.y, 0.6, "equal weights: speed is traded, not made")


func test_side_by_side_karts_lean_on_each_other_without_flying_apart() -> void:
	await _flat_world()
	var pusher := Lab.spawn(_world, Vector3(-0.7, 0.0, 0.0))
	var pushed := Lab.spawn(_world, Vector3(0.7, 0.0, 0.0))
	_set_velocity(pusher, Vector3(0.0, 0.0, -15.0))
	_set_velocity(pushed, Vector3(0.0, 0.0, -15.0))
	var karts: Array[Kart] = [pusher, pushed]
	var manager := _referee(karts, [KartInput.create(1.0, 0.0, 0.6), KartInput.create(1.0, 0.0, 0.0)] as Array[KartInput])
	var touched := false
	var widest_slide := 0.0
	var closest := INF
	var lowest_up := 1.0
	for tick: int in 90:
		manager.step()
		touched = touched or manager.contacts > 0
		widest_slide = maxf(widest_slide, absf(pushed.state.velocity.dot(pushed.global_basis.x)))
		closest = minf(closest, _flat_gap(pusher, pushed))
		lowest_up = minf(lowest_up, minf(pusher.global_basis.y.y, pushed.global_basis.y.y))
	assert_true(touched, "the pusher steered into its neighbour")
	assert_lt(widest_slide, 5.0, "a shove, not a launch")
	assert_gt(closest, 0.9, "never driving through each other")
	assert_gt(lowest_up, 0.95, "both stay upright")


func test_karts_at_different_heights_do_not_touch() -> void:
	await _flat_world()
	var low := Lab.spawn(_world, Vector3.ZERO)
	var high := Lab.spawn(_world, Vector3(0.3, 0.0, 0.0))
	var state := high.capture_state()
	state.transform.origin.y += KartContacts.HEIGHT_CLEARANCE + 0.5
	high.restore_state(state)
	var karts: Array[Kart] = [low, high]
	assert_eq(KartContacts.resolve(karts), 0, "one passes over the other (a jump)")


func test_the_heavier_kart_is_pushed_less() -> void:
	await _flat_world()
	var heavy_stats := KartStats.new()
	heavy_stats.weight = 2.0
	var heavy := Lab.spawn(_world, Vector3.ZERO, 0.0, heavy_stats)
	var light := Lab.spawn(_world, Vector3(1.0, 0.0, 0.0))
	var heavy_from := heavy.global_position
	var light_from := light.global_position
	var karts: Array[Kart] = [heavy, light]
	assert_eq(KartContacts.resolve(karts), 1)
	var heavy_moved := heavy.global_position.distance_to(heavy_from)
	var light_moved := light.global_position.distance_to(light_from)
	assert_gt(heavy_moved, 0.0)
	assert_almost_eq(light_moved / heavy_moved, 2.0, 0.01, "twice the weight, half the push")


func test_a_kart_rammed_into_a_wall_is_not_pushed_through_it() -> void:
	await _flat_world()
	Track.wall_across(_world, -10.0, true)
	await wait_physics_frames(2)
	var stuck := Lab.spawn(_world, Vector3(0.0, 0.0, -8.95))
	var rammer := Lab.spawn(_world, Vector3(0.0, 0.0, -2.0))
	_set_velocity(rammer, Vector3(0.0, 0.0, -18.0))
	var karts: Array[Kart] = [stuck, rammer]
	var manager := _referee(karts, [KartInput.new(), KartInput.create(1.0, 0.0, 0.0)] as Array[KartInput])
	var furthest := 0.0
	for tick: int in 120:
		manager.step()
		furthest = minf(furthest, stuck.global_position.z)
	var half_length := stuck.stats.chassis_size.z * 0.5
	assert_gt(furthest, -10.0 + half_length - 0.1, "the nose of the kart in front stays this side of the wall")
	assert_gt(rammer.global_position.z, stuck.global_position.z, "and the rammer stays behind it")


func test_contact_mask_only_discards_the_remote_share() -> void:
	await _flat_world()
	var a := Lab.spawn(_world, Vector3.ZERO)
	var b := Lab.spawn(_world, Vector3(0.0, 0.0, -1.6))
	_set_velocity(a, Vector3(0.0, 0.0, -15.0))
	var karts: Array[Kart] = [a, b]
	var a_before := a.capture_state()
	var b_before := b.capture_state()
	var pairs: Array[Vector2i] = []
	var speeds: Array[float] = []
	assert_eq(KartContacts.resolve(karts, pairs, speeds), 1)
	var a_after := a.capture_state()
	var b_after := b.capture_state()
	for mask: PackedByteArray in [PackedByteArray(), PackedByteArray([0, 1])]:
		a.restore_state(a_before)
		b.restore_state(b_before)
		var actual_pairs: Array[Vector2i] = []
		var actual_speeds: Array[float] = []
		assert_eq(KartContacts.resolve(karts, actual_pairs, actual_speeds, mask), 1)
		assert_eq(actual_pairs, pairs)
		assert_eq(actual_speeds, speeds)
		assert_eq(a.state.to_array(), a_after.to_array(), "identical share for the local kart")
		var expected := b_after if mask.is_empty() else b_before
		assert_eq(b.state.to_array(), expected.to_array())


func test_a_local_kart_stops_against_a_remote_kart_without_moving_it() -> void:
	await _flat_world()
	var local := Lab.spawn(_world, Vector3.ZERO)
	var remote := Lab.spawn(_world, Vector3(0.0, 0.0, -3.0))
	_set_velocity(local, Vector3(0.0, 0.0, -24.0))
	var karts: Array[Kart] = [local, remote]
	var throttle := KartInput.create(1.0, 0.0, 0.0)
	var manager := _referee(karts, [throttle, throttle] as Array[KartInput])
	manager.driven_elsewhere = PackedByteArray([0, 1])
	var remote_before := remote.capture_state()
	var contact_ticks := 0
	var closest_after_impact := INF
	var fastest_after_impact := 0.0
	for _i: int in 100:
		var speed_before := local.state.velocity.length()
		manager.step()
		if manager.contacts > 0:
			if contact_ticks == 0:
				assert_lte(local.state.velocity.length(), speed_before, "the impact costs speed")
			contact_ticks += 1
		assert_gt(local.global_position.z, remote.global_position.z, "never passes through")
		if contact_ticks >= 10:
			closest_after_impact = minf(closest_after_impact, _flat_gap(local, remote))
			fastest_after_impact = maxf(fastest_after_impact, local.state.velocity.length())
	assert_gt(contact_ticks, 10, "contact persists under throttle")
	assert_gte(closest_after_impact, local.stats.chassis_size.z - 0.06, "overlap stays below 6 cm")
	assert_lt(fastest_after_impact, 0.5, "the local kart has come to a stop")
	assert_eq(remote.state.to_array(), remote_before.to_array(), "the remote kart did not move")


func test_closest_points_between_segments() -> void:
	var crossing := KartContacts.closest_points(Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1))
	assert_almost_eq(crossing[0].distance_to(crossing[1]), 0.0, 1e-6, "crossing segments meet")
	var parallel := KartContacts.closest_points(Vector2(0, 0), Vector2(2, 0), Vector2(1, 1), Vector2(3, 1))
	assert_almost_eq(parallel[0].distance_to(parallel[1]), 1.0, 1e-6, "parallel, one apart")
	var ends := KartContacts.closest_points(Vector2(0, 0), Vector2(1, 0), Vector2(3, 0), Vector2(4, 0))
	assert_eq(ends[0], Vector2(1, 0))
	assert_eq(ends[1], Vector2(3, 0))
	var points := KartContacts.closest_points(Vector2(0, 0), Vector2(0, 0), Vector2(0, 2), Vector2(0, 2))
	assert_almost_eq(points[0].distance_to(points[1]), 2.0, 1e-6, "two points")
