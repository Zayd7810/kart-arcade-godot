extends GutTest


func test_new_input_is_neutral() -> void:
	var input := KartInput.new()
	assert_eq(input.throttle, 0.0)
	assert_eq(input.brake, 0.0)
	assert_eq(input.steer, 0.0)
	assert_false(input.drift)
	assert_false(input.use_item)
	assert_false(input.use_ability)
	assert_false(input.aim_item_back)
	assert_false(input.look_back)
	assert_true(input.is_neutral())


func test_values_are_clamped_to_their_range() -> void:
	var input := KartInput.create(3.0, -1.0, -7.5)
	assert_eq(input.throttle, 1.0)
	assert_eq(input.brake, 0.0)
	assert_eq(input.steer, -1.0)
	input.steer = 2.0
	assert_eq(input.steer, 1.0)


func test_array_round_trip_keeps_every_field() -> void:
	var input := KartInput.create(0.75, 0.25, -0.5, true, true, true, true, true)
	var restored := KartInput.from_array(input.to_array())
	assert_true(restored.equals(input))
	assert_false(restored.is_neutral())
	assert_true(restored.aim_item_back)
	assert_true(restored.look_back)


func test_legacy_input_array_fires_forward_even_when_braking() -> void:
	var input := KartInput.from_array([0.0, 1.0, 0.0, false, true, false])
	assert_true(input.use_item)
	assert_eq(input.brake, 1.0)
	assert_false(input.aim_item_back)


func test_copy_is_independent() -> void:
	var input := KartInput.create(1.0, 0.0, 0.3)
	var copied := input.copy()
	copied.steer = -1.0
	assert_eq(input.steer, 0.3)
	assert_false(copied.equals(input))
