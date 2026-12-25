class_name KeyboardInputSource
extends InputSource
## Keyboard for local player 1. Physical keys, so ZQSD on AZERTY and WASD on
## QWERTY land on the same positions; the arrows work too. Shift or Space
## drifts, E uses the item, R the ability.


func poll(_tick: int) -> KartInput:
	var input := KartInput.new()
	input.throttle = 1.0 if _any_pressed([KEY_W, KEY_UP]) else 0.0
	input.brake = 1.0 if _any_pressed([KEY_S, KEY_DOWN]) else 0.0
	var steer := 0.0
	if _any_pressed([KEY_A, KEY_LEFT]):
		steer -= 1.0
	if _any_pressed([KEY_D, KEY_RIGHT]):
		steer += 1.0
	input.steer = steer
	input.drift = _any_pressed([KEY_SHIFT, KEY_SPACE])
	input.use_item = _any_pressed([KEY_E])
	input.aim_item_back = input.use_item and input.brake > 0.0
	input.use_ability = _any_pressed([KEY_R])
	input.look_back = _any_pressed([KEY_V])
	return input


func _any_pressed(keys: Array[Key]) -> bool:
	for key: Key in keys:
		if Input.is_physical_key_pressed(key):
			return true
	return false
