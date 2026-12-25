extends GutTest


func _state(x: float, angle: float = 0.0) -> NetKartState:
	var state := NetKartState.new()
	state.position.x = x
	state.orientation = Quaternion(Vector3.UP, angle)
	return state


func test_ignores_an_older_tick_and_a_duplicate() -> void:
	var buffer := RemoteKartBuffer.new()
	assert_null(buffer.sample(100))
	assert_true(buffer.receive(10, _state(1.0), 101))
	assert_false(buffer.receive(8, _state(9.0), 102))
	assert_false(buffer.receive(10, _state(9.0), 103))
	assert_eq(buffer.sample(104).position.x, 1.0)
	assert_true(buffer.jumped, "first sample resets physics interpolation")
	assert_eq(buffer.sample(105).position.x, 1.0)
	assert_false(buffer.jumped)


func test_interpolates_across_one_missing_packet() -> void:
	var buffer := RemoteKartBuffer.new()
	var before := _state(0.0)
	var after := _state(4.0, PI * 0.5)
	before.velocity.x = 2.0
	before.steer = -0.5
	before.spin_ticks = 4
	after.velocity.x = 6.0
	after.steer = 0.5
	after.grounded = true
	after.drift_direction = 1
	after.drift_charge = 2.0
	after.boost_ticks = 8
	buffer.receive(10, before, 100)
	buffer.receive(14, after, 104)
	assert_eq(buffer.sample(105).spin_ticks, 4)
	var middle := buffer.sample(106)
	assert_eq(buffer.read_tick, 12.0)
	assert_eq(middle.position.x, 2.0)
	assert_almost_eq(middle.orientation.angle_to(Quaternion(Vector3.UP, PI * 0.25)), 0.0, 1e-3)
	assert_eq(middle.velocity.x, 4.0)
	assert_eq(middle.steer, 0.0)
	assert_true(middle.grounded)
	assert_eq(middle.drift_direction, 1)
	assert_eq(middle.drift_charge, 2.0)
	assert_eq(middle.boost_ticks, 8)


func test_extrapolates_no_more_than_six_ticks() -> void:
	var buffer := RemoteKartBuffer.new()
	var state := _state(1.0)
	state.velocity.x = 30.0
	buffer.receive(40, state, 100)
	assert_eq(buffer.sample(104).position.x, 1.0)
	assert_eq(buffer.sample(107).position.x, 2.5)
	assert_eq(buffer.sample(110).position.x, 4.0)
	assert_eq(buffer.sample(125).position.x, 4.0)


func test_jumps_at_the_teleport_tick_and_marks_it_once() -> void:
	var buffer := RemoteKartBuffer.new()
	buffer.receive(10, _state(0.0), 100)
	buffer.receive(12, _state(6.1), 102)
	assert_eq(buffer.sample(104).position.x, 0.0)
	assert_eq(buffer.sample(105).position.x, 0.0)
	assert_false(buffer.jumped)
	assert_almost_eq(buffer.sample(106).position.x, 6.1, 1e-6)
	assert_true(buffer.jumped)
	assert_almost_eq(buffer.sample(107).position.x, 6.1, 1e-6)
	assert_false(buffer.jumped)


func test_clock_uses_a_bounded_adaptive_delay_and_never_reverses() -> void:
	var buffer := RemoteKartBuffer.new()
	buffer.receive(50, _state(0.0), 100)
	buffer.sample(100)
	assert_eq(buffer.read_tick, 46.0)
	assert_eq(buffer.delay_ticks, 4)
	buffer.receive(52, _state(1.0), 108)
	buffer.sample(108)
	assert_eq(buffer.delay_ticks, 5, "late packets increase the delay")
	assert_eq(buffer.read_tick, 53.0, "the reader slows gradually")
	buffer.receive(60, _state(2.0), 109)
	buffer.sample(109)
	assert_eq(buffer.read_tick, 54.25, "a better offset catches up gradually")
	for local_tick: int in range(110, 270):
		if local_tick % 2 == 0:
			buffer.receive(local_tick - 56, _state(2.0), local_tick)
		var previous := buffer.read_tick
		buffer.sample(local_tick)
		assert_gte(buffer.read_tick, previous, "local tick %d" % local_tick)
	assert_eq(buffer.read_tick, 209.0, "the old best offset expires")
	assert_eq(buffer.delay_ticks, 4, "quiet links return to four ticks")
	buffer.receive(270, _state(3.0), 270)
	buffer.sample(270)
	assert_eq(buffer.delay_ticks, RemoteKartBuffer.MAX_DELAY_TICKS)
	assert_eq(buffer.read_tick, 210.25, "even a large clock correction stays gradual")


func test_missing_updates_do_not_turn_continuous_travel_into_a_teleport() -> void:
	var buffer := RemoteKartBuffer.new()
	buffer.receive(2, _state(0.0), 2)
	buffer.sample(6)
	var previous := buffer.sample(49).position.x
	assert_true(buffer.contact_uncertain, "a frozen pose cannot supply a new bounce")
	buffer.receive(50, _state(20.0), 50)
	for tick: int in range(50, 72):
		var current := buffer.sample(tick).position.x
		assert_false(buffer.jumped)
		assert_between(current - previous, 0.0, 1.41)
		previous = current
	assert_eq(previous, 20.0)
	buffer.receive(72, _state(20.0), 72)
	buffer.sample(72)
	assert_false(buffer.contact_uncertain, "normal contacts resume with fresh data")


func test_warp_marker_survives_missing_packets_and_is_played_once() -> void:
	var buffer := RemoteKartBuffer.new()
	buffer.receive(2, _state(0.0), 2)
	buffer.sample(6)
	assert_false(buffer.receive(2, _state(1.0), 7))
	var after := _state(5.0)
	after.warp_tick = 26
	buffer.receive(30, after, 30)
	buffer.receive(32, after, 32)
	assert_eq(buffer.sample(33).position.x, 0.0)
	assert_false(buffer.jumped)
	assert_eq(buffer.sample(34).position.x, 5.0)
	assert_true(buffer.jumped)
	assert_eq(buffer.sample(36).position.x, 5.0)
	assert_false(buffer.jumped)
