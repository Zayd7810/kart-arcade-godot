class_name SlipHazardEffect
extends HazardEffect
## A patch on the ground: karts slide while on it and a little beyond it.
## Several karts can cross the same patch before its lifetime runs out.

@export var levers: KartLevers
@export_range(0.05, 3.0, 0.05) var slide_after: float = 0.5


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	powers.add_slipping(victim, power, self, slide_after, source)


func kart_levers() -> KartLevers:
	return levers


func counts_as_hit() -> bool:
	return false
