class_name DecoyEffect
extends PowerEffect
## A moving copy on the road, owned and advanced by the socket.

@export_range(0.5, 10.0, 0.5) var lifetime: float = 4.0
@export_range(1, 2) var copies: int = 1


func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.launch_decoys(index, self, power)
