class_name InputSource
extends RefCounted
## Base class for anything that drives a kart: keyboard, gamepad, touch, bot,
## replay, and later the network. The default implementation returns a
## neutral input, so a slot without a real source simply coasts.


## Called once per simulation tick by the RaceManager.
func poll(_tick: int) -> KartInput:
	return KartInput.new()
