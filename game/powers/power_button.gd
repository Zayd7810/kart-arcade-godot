class_name PowerButton
extends RefCounted
## One button of every kart that sets a power off (the item's, later the
## ulti's): a power goes off at a fresh press, never while the button is
## held down (docs §5.3, "la prise"). Whether the kart may then set it off
## is the socket's to say (RacePowers.can_fire).

## Per kart: the button was down during the last tick.
var _down := PackedByteArray()


## For `count` karts, every button up.
func reset(count: int) -> void:
	_down.resize(count)
	_down.fill(0)


## Whether the button of kart `index`, `is_down` this tick, was just
## pressed. Call it once per kart and tick.
func pressed(index: int, is_down: bool) -> bool:
	var fresh := is_down and _down[index] == 0
	_down[index] = 1 if is_down else 0
	return fresh
