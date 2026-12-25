class_name TouchInputSource
extends InputSource
## Touch screen, variant A (docs §4.6): the kart accelerates by itself, the
## left and right buttons steer, brake slows down then reverses, drift
## drifts, item uses the item, ulti the ulti. Reads the buttons held on a TouchControls
## overlay.

var controls: TouchControls


func _init(p_controls: TouchControls = null) -> void:
	controls = p_controls


func poll(_tick: int) -> KartInput:
	if controls == null or not controls.is_visible_in_tree():
		return KartInput.new()
	var steer := 0.0
	if controls.is_held(TouchControls.Pad.LEFT):
		steer -= 1.0
	if controls.is_held(TouchControls.Pad.RIGHT):
		steer += 1.0
	var braking := controls.is_held(TouchControls.Pad.BRAKE)
	var item := controls.poll_item()
	return KartInput.create(0.0 if braking else 1.0, 1.0 if braking else 0.0, steer,
			controls.is_held(TouchControls.Pad.DRIFT), item >= 0,
			controls.is_held(TouchControls.Pad.ULTI), item == 1)
