class_name GiantEffect
extends PowerEffect
## Giant brick (docs §5.3, "Géant"): the kart grows visually, goes a little
## faster (while still slowing on grass and mud), becomes untouchable to items,
## and crushes karts touched by its enlarged visual zone via RacePowers.strike()
## once per kart and per activation, without changing its physics shape.

@export_range(0.5, 20.0, 0.1) var duration: float = 6.0
@export_range(1.0, 4.0, 0.05) var visual_scale: float = 1.8
@export var levers: KartLevers
@export var squash: PowerEffect


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var squashed := SquashEffect.on_kart(powers.race.karts[index])
	if squashed != null:
		powers.end_effect(index, squashed)
	powers.add_lasting(index, power, self, Simulation.ticks(duration), index)
	powers.add_giant(self, power, index)


func kart_levers() -> KartLevers:
	return levers


func kart_scale() -> Vector3:
	return Vector3.ONE * visual_scale


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


static func on_kart(kart: Kart) -> RunningEffect:
	if kart == null:
		return null
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is GiantEffect:
			return running
	return null


static func scale_of(kart: Kart) -> float:
	var running := on_kart(kart)
	if running == null:
		return 1.0
	return (running.effect as GiantEffect).visual_scale
