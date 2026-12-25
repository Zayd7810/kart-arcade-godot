extends GutTest


func test_encodes_multiple_seats_at_float32_precision() -> void:
	var first := NetKartState.new()
	first.position = Vector3(1.2, 9.5, -42.25)
	first.orientation = Quaternion(Vector3.UP, 1.2)
	first.velocity = Vector3(-0.5, 20.0, 9.1)
	first.steer = -0.321123456789
	first.grounded = true
	first.drift_direction = -1
	first.drift_charge = 0.234567891234
	first.boost_ticks = 900
	first.spin_ticks = 437
	first.gates_passed = 23
	first.highest_gates_passed = 25
	first.race_distance = 623.321123456789
	first.lap_start_time = 61.432109876543
	first.last_lap_time = 31.234567891234
	first.best_lap_time = 30.432109876543
	first.driving = KartInput.create(0.75, 0.25, -0.5, true, false, false, false, true)
	first.racing = true
	first.rewind_tick = 123455
	first.warp_tick = 123452
	var second := NetKartState.new()
	second.position = Vector3(-9.0, 0.125, 205.0)
	second.drift_direction = 1
	var states: Dictionary[int, NetKartState] = {0: first, 7: second}
	var data := NetKartState.encode(123456, states)
	assert_eq(data.size(), 5 + 2 * 114)
	var decoded := NetKartState.decode(data)
	assert_not_null(decoded)
	if decoded == null:
		return
	assert_eq(decoded.tick, 123456)
	assert_eq(decoded.states.keys(), [0, 7])
	var result := decoded.states[0]
	assert_eq(result.position, first.position)
	assert_eq(result.orientation, first.orientation)
	assert_eq(result.velocity, first.velocity)
	assert_eq(result.steer, _float32(first.steer))
	assert_eq(result.grounded, first.grounded)
	assert_eq(result.drift_direction, first.drift_direction)
	assert_eq(result.drift_charge, _float32(first.drift_charge))
	assert_eq(result.boost_ticks, first.boost_ticks)
	assert_eq(result.spin_ticks, first.spin_ticks)
	assert_eq(result.gates_passed, first.gates_passed)
	assert_eq(result.highest_gates_passed, first.highest_gates_passed)
	assert_eq(result.race_distance, _float32(first.race_distance))
	assert_eq(result.lap_start_time, first.lap_start_time)
	assert_eq(result.last_lap_time, first.last_lap_time)
	assert_eq(result.best_lap_time, first.best_lap_time)
	assert_true(result.driving.equals(first.driving))
	assert_true(result.racing)
	assert_eq(result.rewind_tick, 123455)
	assert_eq(result.warp_tick, 123452)
	assert_false(decoded.states[7].racing)
	assert_eq(decoded.states[7].position, second.position)
	assert_eq(decoded.states[7].drift_direction, 1)
	assert_false(decoded.states[7].grounded)
	assert_eq(decoded.states[7].last_lap_time, -1.0)
	assert_eq(decoded.states[7].best_lap_time, -1.0)
	assert_eq(NetKartState.encode(decoded.tick, decoded.states), data)


func test_rejects_empty_truncated_and_malformed_packets() -> void:
	var states: Dictionary[int, NetKartState] = {1: NetKartState.new(), 2: NetKartState.new()}
	var good := NetKartState.encode(20, states)
	for size: int in good.size():
		assert_null(NetKartState.decode(good.slice(0, size)), "truncated to %d bytes" % size)
	var bad := good.duplicate()
	bad.append(0)
	assert_null(NetKartState.decode(bad), "trailing byte")
	bad = good.duplicate()
	bad[NetKartState.HEADER_BYTES + NetKartState.ENTRY_BYTES] = 1
	assert_null(NetKartState.decode(bad), "duplicate seat")
	bad = good.duplicate()
	bad[NetKartState.HEADER_BYTES] = RaceSession.KART_COUNT
	assert_null(NetKartState.decode(bad), "out of grid")
	states[1].position.x = INF
	assert_null(NetKartState.decode(NetKartState.encode(20, states)), "non-finite position")
	states[1].position = Vector3.ZERO
	states[1].orientation = Quaternion(0.0, 0.0, 0.0, 0.0)
	assert_null(NetKartState.decode(NetKartState.encode(20, states)), "invalid quaternion")
	states[1].orientation = Quaternion.IDENTITY
	states[1].race_distance = INF
	assert_null(NetKartState.decode(NetKartState.encode(20, states)), "non-finite race distance")
	states[1].race_distance = 0.0
	states[1].lap_start_time = -1.0
	assert_null(NetKartState.decode(NetKartState.encode(20, states)), "invalid start of lap")
	states[1].lap_start_time = 0.0
	states[1].last_lap_time = NAN
	assert_null(NetKartState.decode(NetKartState.encode(20, states)), "non-finite lap time")
	states[1].last_lap_time = 0.0
	states[1].warp_tick = 21
	assert_null(NetKartState.decode(NetKartState.encode(20, states)), "a jump cannot come from the future")


func test_rejects_snapshots_from_protocol_five_and_six() -> void:
	var states: Dictionary[int, NetKartState] = {2: NetKartState.new()}
	var packet := NetKartState.encode(20, states)
	assert_null(NetKartState.decode(packet.slice(0, 5 + 102)))
	assert_null(NetKartState.decode(packet.slice(0, 5 + 110)))


func _float32(value: float) -> float:
	return PackedFloat32Array([value])[0]
