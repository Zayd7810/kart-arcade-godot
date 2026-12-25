extends GutTest
## Devices turned into KartInput: keyboard, gamepad, and both together.

const USED_KEYS: Array[Key] = [KEY_W, KEY_UP, KEY_S, KEY_DOWN, KEY_A, KEY_D, KEY_SHIFT, KEY_E]


## Answers the same input every tick.
class FixedSource:
	extends InputSource
	var answer: KartInput

	func _init(p_answer: KartInput) -> void:
		answer = p_answer

	func poll(_tick: int) -> KartInput:
		return answer.copy()


func after_each() -> void:
	for key: Key in USED_KEYS:
		_key(key, false)
	for pad: int in 2:
		_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0, pad)
		_pad_axis(JOY_AXIS_LEFT_X, 0.0, pad)
		_pad_axis(JOY_AXIS_LEFT_Y, 0.0, pad)
		_pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0, pad)
		_pad_button(JOY_BUTTON_B, false, pad)
		_pad_button(JOY_BUTTON_X, false, pad)
		_pad_button(JOY_BUTTON_DPAD_DOWN, false, pad)
		_pad_button(JOY_BUTTON_RIGHT_SHOULDER, false, pad)


func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pad_axis(axis: JoyAxis, value: float, pad: int = 0) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = pad
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pad_button(button: JoyButton, pressed: bool, pad: int = 0) -> void:
	var event := InputEventJoypadButton.new()
	event.device = pad
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_keyboard_uses_physical_key_positions() -> void:
	var keyboard := KeyboardInputSource.new()
	assert_true(keyboard.poll(0).is_neutral(), "nothing pressed, nothing sent")
	_key(KEY_W, true)
	_key(KEY_D, true)
	_key(KEY_SHIFT, true)
	var input := keyboard.poll(0)
	assert_eq(input.throttle, 1.0, "Z on AZERTY, W on QWERTY")
	assert_eq(input.steer, 1.0, "D steers right")
	assert_true(input.drift, "Shift drifts")
	_key(KEY_A, true)
	assert_eq(keyboard.poll(0).steer, 0.0, "left and right together cancel out")


func test_gamepad_reads_triggers_buttons_and_stick() -> void:
	var pad := GamepadInputSource.new(0)
	_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.6)
	_pad_axis(JOY_AXIS_LEFT_X, -1.0)
	_pad_button(JOY_BUTTON_B, true)
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	var input := pad.poll(0)
	assert_almost_eq(input.throttle, 0.6, 1e-6, "RT is a progressive throttle")
	assert_eq(input.brake, 1.0, "B brakes")
	assert_eq(input.steer, -1.0, "stick fully left")
	assert_true(input.drift, "RB drifts")


func test_keyboard_aims_back_with_down_or_brake_and_still_brakes() -> void:
	var keyboard := KeyboardInputSource.new()
	for key: Key in [KEY_DOWN, KEY_S]:
		_key(key, true)
		assert_eq(keyboard.poll(0).brake, 1.0)
		assert_false(keyboard.poll(0).aim_item_back)
		_key(KEY_E, true)
		var firing := keyboard.poll(1)
		assert_true(firing.use_item)
		assert_true(firing.aim_item_back)
		assert_eq(firing.brake, 1.0)
		_key(key, false)
		assert_false(keyboard.poll(2).aim_item_back)
		_key(KEY_E, false)


func test_gamepad_aims_back_with_down_or_brake_and_keeps_the_pedal() -> void:
	var pad := GamepadInputSource.new(0)
	_pad_button(JOY_BUTTON_X, true)
	assert_false(pad.poll(0).aim_item_back)
	_pad_button(JOY_BUTTON_DPAD_DOWN, true)
	assert_true(pad.poll(1).aim_item_back)
	assert_eq(pad.poll(1).brake, 0.0, "the d-pad does not brake")
	_pad_button(JOY_BUTTON_DPAD_DOWN, false)
	_pad_axis(JOY_AXIS_LEFT_Y, 0.8)
	assert_true(pad.poll(2).aim_item_back)
	_pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	_pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.6)
	var firing := GamepadInputSource.read_devices([0, 1])
	assert_true(firing.aim_item_back)
	assert_almost_eq(firing.brake, 0.6, 1e-6, "the trigger still brakes progressively")
	_pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_pad_button(JOY_BUTTON_B, true)
	assert_true(pad.poll(3).aim_item_back)
	assert_eq(pad.poll(3).brake, 1.0)


func test_any_gamepad_listens_to_every_device_not_just_the_first() -> void:
	# Device 0 plays an idle virtual pad; the player holds device 1.
	_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8, 1)
	_pad_axis(JOY_AXIS_LEFT_X, 1.0, 1)
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, true, 1)
	var devices: Array[int] = [0, 1]
	var input := GamepadInputSource.read_devices(devices)
	assert_almost_eq(input.throttle, 0.8, 1e-6, "the second pad's trigger drives")
	assert_eq(input.steer, 1.0, "the idle first pad does not dilute the stick")
	assert_true(input.drift)


func test_stick_ignores_its_dead_zone_and_keeps_full_range() -> void:
	assert_eq(GamepadInputSource.shape_stick(0.1), 0.0, "inside the dead zone")
	assert_almost_eq(GamepadInputSource.shape_stick(0.2), 0.05 / 0.85, 1e-6, "gentle just past it")
	assert_eq(GamepadInputSource.shape_stick(-1.0), -1.0, "full lock stays full lock")
	assert_almost_eq(GamepadInputSource.shape_stick(0.575), 0.5, 1e-6, "halfway past the dead zone")


func test_combined_source_keeps_the_strongest_pedal_and_adds_steering() -> void:
	var sources: Array[InputSource] = [
		FixedSource.new(KartInput.create(0.4, 0.0, 0.7, false, true, false, true)),
		FixedSource.new(KartInput.create(1.0, 0.2, 0.6, true)),
	]
	var input := CombinedInputSource.new(sources).poll(0)
	assert_eq(input.throttle, 1.0)
	assert_eq(input.brake, 0.2)
	assert_eq(input.steer, 1.0, "steering adds up, within range")
	assert_true(input.drift)
	assert_true(input.use_item)
	assert_true(input.aim_item_back)
