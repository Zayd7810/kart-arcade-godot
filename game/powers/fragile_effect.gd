class_name FragileEffect
extends PowerEffect
## One lasting mark per kart. A new application refreshes its fuse.

const DURATION: float = 5.0
## Speed into a fixed wall, or relative closing speed along a kart contact.
## Matches the onset of a solid hit on an item wall (RacePowers.WALL_HIT_SPEED).
const IMPACT_SPEED: float = 4.0
const MARK_COLOR := Color(1.0, 0.79, 0.3)

@export var impact: HazardEffect


func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func _targets(powers: RacePowers, index: int) -> PackedInt32Array:
	var ahead := powers.targets(index, RacePowers.Target.AHEAD)
	if not ahead.is_empty():
		return ahead
	return powers.targets(index, RacePowers.Target.AHEAD_OR_BEHIND)


func good_shot(powers: RacePowers, index: int) -> bool:
	var list := _targets(powers, index)
	var needed := 2 if not powers.targets(index, RacePowers.Target.AHEAD).is_empty() else 1
	var available := 0
	for victim: int in list:
		if not powers.is_protected(victim, index) and on_kart(powers.race.karts[victim]) == null:
			available += 1
			if available >= needed:
				return true
	return false


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var strike := RacePowers.Strike.new(index, power, self)
	for victim: int in _targets(powers, index):
		powers.strike(victim, strike)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	var existing := on_kart(powers.race.karts[victim])
	if existing != null:
		powers.end_effect(victim, existing)
	powers.add_lasting(victim, power, self, Simulation.ticks(DURATION), source)


func counts_as_hit() -> bool:
	return false


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is FragileEffect:
			return running
	return null


## The mark already passed the gate. Its impact is part of the same hit
## when a projectile or an item wall already accounts for the collision.
static func break_mark(powers: RacePowers, index: int, report_hit: bool = true) -> void:
	var running := on_kart(powers.race.karts[index])
	if running == null:
		return
	powers.end_effect(index, running)
	var mark := running.effect as FragileEffect
	mark.impact.land(powers, index, running.source, running.power)
	if report_hit:
		powers.kart_hit.emit(index, running.source)
