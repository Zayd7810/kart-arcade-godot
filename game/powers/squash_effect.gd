class_name SquashEffect
extends PowerEffect
## Lasting mark that scales a kart's look (flattened or shrunk) and slows it
## down through driving levers, without changing its physics shape.

@export_range(0.1, 15.0, 0.05) var duration: float = 3.0
@export var visual_scale := Vector3(1.2, 0.35, 1.1)
@export var levers: KartLevers
@export var mark_title: String = "Aplati"
@export var mark_color := Color(1.0, 0.55, 0.25)


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	land(powers, index, index, power)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	var existing := on_kart(powers.race.karts[victim])
	if existing != null and existing.effect != self:
		powers.end_effect(victim, existing)
	powers.add_lasting(victim, power, self, Simulation.ticks(duration), source)


func kart_levers() -> KartLevers:
	return levers


func kart_scale() -> Vector3:
	return visual_scale


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


static func on_kart(kart: Kart) -> RunningEffect:
	if kart == null:
		return null
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is SquashEffect:
			return running
	return null
