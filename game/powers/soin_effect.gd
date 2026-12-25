class_name SoinEffect
extends PowerEffect
## Purifies ongoing negative effects on the launcher (without interrupting an
## active spin-out) and grants short immunity against new hostile effects.

@export_range(0.1, 10.0, 0.05) var duration: float = 2.0


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.clear_negative_effects(index)
	powers.add_lasting(index, power, self, Simulation.ticks(duration), index)


func ends_on_finish() -> bool:
	return true


static func is_negative(effect: PowerEffect) -> bool:
	return effect is InversionEffect \
		or effect is VisionEffect \
		or effect is CloudEffect \
		or effect is SlipHazardEffect \
		or effect is FragileEffect \
		or effect is HotPotatoEffect \
		or effect is DrunkEffect \
		or effect is SquashEffect \
		or effect is ShrinkEffect \
		or effect is PuppetEffect


static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is SoinEffect:
			return running
	return null
