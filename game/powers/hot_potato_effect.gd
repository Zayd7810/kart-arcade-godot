class_name HotPotatoEffect
extends MarkedShotEffect
## A single mark per kart. The running instance itself changes hands, so the
## fuse keeps counting down. Its source and count remember the last pass.

const FUSE: float = 3.0
const RETURN_LOCK: float = 0.6
## Only the carrier spins out, using the same impact brick as the Bomb.
@export var impact: HazardEffect


func _can_mark(_kart: Kart) -> bool:
	return true


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	var kart := powers.race.karts[victim]
	var existing := on_kart(kart)
	if existing != null:
		var where := kart.state.transform.origin
		var old := existing.effect as HotPotatoEffect
		powers.end_effect(victim, existing)
		powers.potato_exploded.emit(where)
		if old != null and old.impact != null:
			old.impact.land(powers, victim, -1, existing.power)
		powers.kart_hit.emit(victim, -1)
	powers.add_lasting(victim, power, self, Simulation.ticks(FUSE), source)


func counts_as_hit() -> bool:
	return false


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


func tick_lasting(powers: RacePowers, index: int, running: RunningEffect) -> void:
	if powers.is_invisible(index):
		return
	var where := powers.race.karts[index].state.transform.origin
	if running.ticks_left == 0:
		powers.potato_exploded.emit(where)
		impact.land(powers, index, -1, running.power)
		powers.kart_hit.emit(index, -1)
	elif running.ticks_left == 60 or running.ticks_left == 30 or running.ticks_left == 15:
		powers.potato_warning.emit(where)


func on_kart_contact(powers: RacePowers, index: int, other: int, running: RunningEffect) -> void:
	var tick := powers.race.tick
	# Just received: no second pass during this tick, even in a pile-up.
	if running.count == tick + 1 or return_locked(running, other, tick) \
			or on_kart(powers.race.karts[other]) != null:
		return
	var strike := RacePowers.Strike.new(index, running.power, self)
	powers.strike(other, strike, _transfer.bind(powers, index, other, running))


func _transfer(powers: RacePowers, index: int, other: int, running: RunningEffect) -> void:
	powers.end_effect(index, running)
	running.source = index
	running.count = powers.race.tick + 1
	powers.start_lasting(other, running)


static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is HotPotatoEffect:
			return running
	return null


static func return_locked(running: RunningEffect, other: int, tick: int) -> bool:
	return running.count > 0 and running.source == other \
			and tick < running.count - 1 + Simulation.ticks(RETURN_LOCK)
