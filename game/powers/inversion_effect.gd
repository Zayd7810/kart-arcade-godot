class_name InversionEffect
extends MarkedShotEffect
## Reverses the steering command while the mark lasts.

const DURATION: float = 3.0
const MARK_COLOR := Color(1.0, 0.58, 0.92)


func _can_mark(_kart: Kart) -> bool:
	return true


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	var existing := on_kart(powers.race.karts[victim])
	if existing != null:
		existing.ticks_left = Simulation.ticks(DURATION)
	powers.add_lasting(victim, power, self, Simulation.ticks(DURATION), source)


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is InversionEffect:
			return running
	return null
