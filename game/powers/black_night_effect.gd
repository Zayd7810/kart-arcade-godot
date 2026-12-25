class_name BlackNightEffect
extends PowerEffect
## Darkens the other karts' views beyond their headlights. The launcher can
## still see the circuit under a dark sky. Bots affected react slightly slower and
## steer slightly less accurately, without ever changing kart physics.

const ROLE_LAUNCHER: int = 0
const ROLE_VICTIM: int = 1
const FADE_IN_TIME: float = 0.2

@export_range(0.5, 15.0, 0.1) var duration: float = 6.0
@export_range(0.0, 14.0, 0.1) var hold_time: float = 4.5
@export_range(0, 15) var steer_delay: int = 4
@export_range(0.0, 2.0, 0.05) var aim_error: float = 0.40


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	_apply_mark(powers, index, index, power, ROLE_LAUNCHER)
	var strike := RacePowers.Strike.new(index, power, self)
	for other: int in powers.targets(index, RacePowers.Target.OTHERS):
		powers.strike(other, strike)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	_apply_mark(powers, victim, source, power, ROLE_VICTIM)


func _apply_mark(powers: RacePowers, kart_index: int, source: int, power: PowerDef, role: int) -> void:
	var ticks := Simulation.ticks(duration)
	var previous := on_kart(powers.race.karts[kart_index])
	if previous != null:
		ticks = maxi(previous.ticks_left, ticks)
		powers.end_effect(kart_index, previous)
	powers.add_lasting(kart_index, power, self, ticks, source, role)


func counts_as_hit() -> bool:
	return false


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


func opacity(ticks_left: int) -> float:
	var fade_ticks := maxi(1, Simulation.ticks(duration) - Simulation.ticks(hold_time))
	var elapsed := Simulation.ticks(duration) - ticks_left
	var fade_in := smoothstep(0.0, float(Simulation.ticks(FADE_IN_TIME)), float(elapsed))
	return fade_in * smoothstep(0.0, float(fade_ticks), float(ticks_left))


func darkness(running: RunningEffect) -> float:
	return 0.0 if running.count == ROLE_LAUNCHER else opacity(running.ticks_left)


static func on_kart(kart: Kart) -> RunningEffect:
	if kart == null:
		return null
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is BlackNightEffect:
			return running
	return null


static func is_affected(kart: Kart) -> bool:
	var running := on_kart(kart)
	return running != null and running.count != ROLE_LAUNCHER
