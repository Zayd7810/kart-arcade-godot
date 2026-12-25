class_name ShrinkEffect
extends SquashEffect
## Shrink brick (docs §5.3, "Rétrécissement"): every other kart goes through
## RacePowers.strike() and, if hit, shrinks visually and slows down via levers
## without changing its physics shape against walls. Physical kart-to-kart
## contacts ignore shrunk karts, and a small contact zone matching its visual
## size makes a shrunk kart spin out via strike() when a normal kart touches it.

@export var touch_hit: HazardEffect


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var attack := RacePowers.Strike.new(index, power, self)
	for other: int in powers.targets(index, RacePowers.Target.OTHERS):
		powers.strike(other, attack)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	super.land(powers, victim, source, power)
	powers.add_shrink(self, power, victim)


func counts_as_hit() -> bool:
	return false


func ignores_kart_contacts() -> bool:
	return true


static func on_kart(kart: Kart) -> RunningEffect:
	if kart == null:
		return null
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is ShrinkEffect:
			return running
	return null


static func scale_of(kart: Kart) -> float:
	var running := on_kart(kart)
	if running == null:
		return 1.0
	return (running.effect as ShrinkEffect).visual_scale.x
