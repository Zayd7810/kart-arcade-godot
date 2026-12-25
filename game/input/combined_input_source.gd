class_name CombinedInputSource
extends InputSource
## Several devices driving the same kart, such as keyboard and gamepad for
## player 1: the strongest pedal wins, steering adds up, buttons combine.

var sources: Array[InputSource] = []


func _init(p_sources: Array[InputSource] = []) -> void:
	sources = p_sources


func poll(tick: int) -> KartInput:
	var merged := KartInput.new()
	var steer := 0.0
	for source: InputSource in sources:
		var input := source.poll(tick)
		merged.throttle = maxf(merged.throttle, input.throttle)
		merged.brake = maxf(merged.brake, input.brake)
		steer += input.steer
		merged.drift = merged.drift or input.drift
		merged.use_item = merged.use_item or input.use_item
		merged.aim_item_back = merged.aim_item_back or input.aim_item_back
		merged.use_ability = merged.use_ability or input.use_ability
	merged.steer = steer
	return merged
