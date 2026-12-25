class_name GamepadInputSource
extends InputSource
## Gamepads. RT or A accelerates, LT or B brakes and reverses, the left stick
## steers, LB or RB drifts, X uses the item and Y the ability.
## With ANY_DEVICE it listens to every connected device at once, so the pad
## in the player's hands works even when a virtual pad (Steam Input, vJoy),
## a wheel or a second pad got a lower device id.

const ANY_DEVICE: int = -1
const STICK_DEAD_ZONE: float = 0.15

var device: int


func _init(p_device: int = ANY_DEVICE) -> void:
	device = p_device


func poll(_tick: int) -> KartInput:
	if device != ANY_DEVICE:
		return read_device(device)
	var devices: Array[int] = []
	devices.assign(Input.get_connected_joypads())
	return read_devices(devices)


## Every device in `devices` merged: strongest pedal, the stick pushed the
## furthest (an idle device does not water it down), buttons combined.
static func read_devices(devices: Array[int]) -> KartInput:
	var merged := KartInput.new()
	for pad: int in devices:
		var input := read_device(pad)
		merged.throttle = maxf(merged.throttle, input.throttle)
		merged.brake = maxf(merged.brake, input.brake)
		if absf(input.steer) > absf(merged.steer):
			merged.steer = input.steer
		merged.drift = merged.drift or input.drift
		merged.use_item = merged.use_item or input.use_item
		merged.aim_item_back = merged.aim_item_back or input.aim_item_back
		merged.use_ability = merged.use_ability or input.use_ability
		merged.look_back = merged.look_back or input.look_back
	return merged


static func read_device(pad: int) -> KartInput:
	var input := KartInput.new()
	input.throttle = maxf(Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT),
			1.0 if Input.is_joy_button_pressed(pad, JOY_BUTTON_A) else 0.0)
	input.brake = maxf(Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT),
			1.0 if Input.is_joy_button_pressed(pad, JOY_BUTTON_B) else 0.0)
	input.steer = shape_stick(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X))
	input.drift = Input.is_joy_button_pressed(pad, JOY_BUTTON_RIGHT_SHOULDER) \
			or Input.is_joy_button_pressed(pad, JOY_BUTTON_LEFT_SHOULDER)
	input.use_item = Input.is_joy_button_pressed(pad, JOY_BUTTON_X)
	input.aim_item_back = input.use_item and (input.brake > STICK_DEAD_ZONE \
			or Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_DOWN) \
			or Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y) > 0.5)
	input.use_ability = Input.is_joy_button_pressed(pad, JOY_BUTTON_Y)
	input.look_back = Input.is_joy_button_pressed(pad, JOY_BUTTON_DPAD_UP) \
			or Input.is_joy_button_pressed(pad, JOY_BUTTON_RIGHT_STICK)
	return input


## Ignores the dead zone, then stretches the rest of the travel back to the
## full range, so small moves past the dead zone still steer gently.
static func shape_stick(value: float) -> float:
	var size := absf(value)
	if size <= STICK_DEAD_ZONE:
		return 0.0
	return signf(value) * minf((size - STICK_DEAD_ZONE) / (1.0 - STICK_DEAD_ZONE), 1.0)
