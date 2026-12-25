class_name InvisibilityEffect
extends LeverEffect
## Visibility lasts alongside the existing untouchable and ghost levers.


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	super.fire(powers, index, power)
	SwapEffect.cancel_for_ghost(powers, index)


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is InvisibilityEffect:
			return running
	return null
