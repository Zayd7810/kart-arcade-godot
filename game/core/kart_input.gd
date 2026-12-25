class_name KartInput
extends RefCounted
## Commands for one kart during one simulation tick (docs §4.1, rule 2).
## Karts never read devices: an InputSource produces one of these per tick,
## which is also what replays record and what the network will carry.

var throttle: float = 0.0:
	set(value):
		throttle = clampf(value, 0.0, 1.0)

var brake: float = 0.0:
	set(value):
		brake = clampf(value, 0.0, 1.0)

var steer: float = 0.0:
	set(value):
		steer = clampf(value, -1.0, 1.0)

var drift: bool = false
var use_item: bool = false
var use_ability: bool = false
## Direction requested on the tick of the item press.
var aim_item_back: bool = false
## Player holds rear-view camera while racing.
var look_back: bool = false


static func create(p_throttle: float, p_brake: float, p_steer: float,
		p_drift: bool = false, p_use_item: bool = false,
		p_use_ability: bool = false, p_aim_item_back: bool = false,
		p_look_back: bool = false) -> KartInput:
	var input := KartInput.new()
	input.throttle = p_throttle
	input.brake = p_brake
	input.steer = p_steer
	input.drift = p_drift
	input.use_item = p_use_item
	input.use_ability = p_use_ability
	input.aim_item_back = p_aim_item_back
	input.look_back = p_look_back
	return input


func copy() -> KartInput:
	return KartInput.create(throttle, brake, steer, drift, use_item, use_ability, aim_item_back, look_back)


func equals(other: KartInput) -> bool:
	return other != null \
		and throttle == other.throttle \
		and brake == other.brake \
		and steer == other.steer \
		and drift == other.drift \
		and use_item == other.use_item \
		and use_ability == other.use_ability \
		and aim_item_back == other.aim_item_back \
		and look_back == other.look_back


func is_neutral() -> bool:
	return equals(KartInput.new())


## Flat form used by replays (and later the network).
func to_array() -> Array:
	return [throttle, brake, steer, drift, use_item, use_ability, aim_item_back, look_back]


static func from_array(data: Array) -> KartInput:
	assert(data.size() in [6, 7, 8], "KartInput.from_array expects 6, 7 or 8 values")
	var aim_back := bool(data[6]) if data.size() >= 7 else false
	var rear_view := bool(data[7]) if data.size() >= 8 else false
	return KartInput.create(data[0], data[1], data[2], data[3], data[4], data[5], aim_back, rear_view)
