extends GutTest
## A kart's state, effects of items and ultis under way included: copied,
## flattened and restored whole, as replays and the network will need.

const TURBO: ItemDef = preload("res://items/objets/turbo_tout_terrain.tres")


func _sample() -> KartState:
	var state := KartState.new()
	state.transform = Transform3D(Basis(Vector3.UP, 0.3), Vector3(1.0, 2.0, 3.0))
	state.velocity = Vector3(4.0, -0.5, 6.0)
	state.steer = -0.25
	state.grounded = true
	state.air_ticks = 3
	state.drift_direction = -1
	state.drift_charge = 1.25
	state.drift_button_ticks = 40
	state.boost_ticks = 12
	state.spin_ticks = 30
	state.slipstream_ticks = 45
	var lasting := RunningEffect.create(RunningEffect.Kind.LASTING, TURBO, TURBO.effects[1], 18, 2)
	lasting.count = 1
	state.effects.append(lasting)
	state.effects.append(RunningEffect.create(RunningEffect.Kind.CHARGE, TURBO, null, 7, 0))
	return state


func test_copy_is_equal_and_independent() -> void:
	var state := _sample()
	var copied := state.copy()
	assert_true(copied.equals(state))
	copied.velocity.x = 99.0
	assert_eq(state.velocity.x, 4.0, "changing the copy leaves the original alone")
	assert_false(copied.equals(state))


func test_effects_under_way_are_copied_not_shared() -> void:
	var state := _sample()
	var copied := state.copy()
	assert_ne(copied.effects[0], state.effects[0], "a copy of each")
	copied.effects[0].ticks_left -= 1
	assert_eq(state.effects[0].ticks_left, 18, "counting the copy down leaves the original alone")
	assert_false(copied.equals(state))
	copied.effects[0].ticks_left += 1
	assert_true(copied.equals(state))
	copied.effects.pop_back()
	assert_false(copied.equals(state), "one effect fewer: another state")


func test_array_round_trip_keeps_every_field() -> void:
	var state := _sample()
	var restored := KartState.from_array(state.to_array())
	assert_true(restored.equals(state))
	assert_eq(restored.effects.size(), 2)
	assert_same(restored.effects[0].power, TURBO, "the power it came from")
	assert_same(restored.effects[0].effect, TURBO.effects[1], "and its brick")
	assert_eq(restored.effects[0].source, 2)
	assert_eq(restored.effects[0].count, 1)
	assert_eq(restored.effects[1].kind, RunningEffect.Kind.CHARGE)
	assert_eq(restored.slipstream_ticks, 45)
	assert_false(restored.equals(KartState.new()))


func test_slipstream_ticks_are_part_of_state_comparison_and_copy() -> void:
	var state := _sample()
	var copied := state.copy()
	assert_eq(copied.slipstream_ticks, 45)
	copied.slipstream_ticks = 0
	assert_false(copied.equals(state))
	assert_eq(state.slipstream_ticks, 45)
