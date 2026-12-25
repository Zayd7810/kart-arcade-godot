class_name DrunkEffect
extends PowerEffect
## Intoxication brick (docs §5.3, "Ivresse"): strikes all other racing karts
## through the gate, applying a visual wobble and colour bleed in their own
## views and soft steering (lag and deterministic drift) applied before
## simulate() in RacePowers.prepare_driving.

@export_range(0.5, 15.0, 0.1) var duration: float = 6.0
@export_range(0.0, 2.0, 0.05) var fade_in: float = 0.35
@export_range(0.0, 3.0, 0.05) var fade_out: float = 0.85
## Soft steering: delay in ticks and deterministic drift.
@export_range(0, 20) var steer_lag: int = 9
@export_range(0.0, 0.5, 0.01) var steer_drift: float = 0.20
## Bot reflexes and line precision penalty, matching Ink (VisionEffect).
@export_range(0, 15) var bot_steer_delay: int = 4
@export_range(0.0, 2.0, 0.05) var bot_aim_error: float = 0.55
## Bot trigger: at least bot_pack_count unprotected racing karts within
## bot_pack_reach metres along the track.
@export_range(5.0, 100.0, 1.0) var bot_pack_reach: float = 35.0
@export_range(1, 7) var bot_pack_count: int = 2


func can_start(powers: RacePowers, index: int) -> bool:
	return not powers.targets(index, RacePowers.Target.OTHERS).is_empty()


func good_shot(powers: RacePowers, index: int) -> bool:
	var race := powers.race
	if race.track == null:
		return false
	var length := race.track.path.total_length
	var here := race.track_distance(index)
	var near := 0
	for other: int in powers.targets(index, RacePowers.Target.OTHERS):
		if powers.is_protected(other, index) or powers.passes(other, null):
			continue
		var gap := absf(wrapf(race.track_distance(other) - here, -length * 0.5, length * 0.5))
		if gap <= bot_pack_reach:
			near += 1
			if near >= bot_pack_count:
				return true
	return false


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var strike := RacePowers.Strike.new(index, power, self)
	for victim: int in powers.targets(index, RacePowers.Target.OTHERS):
		powers.strike(victim, strike)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	powers.add_lasting(victim, power, self, Simulation.ticks(duration), source)


func tick_lasting(_powers: RacePowers, _index: int, running: RunningEffect) -> void:
	running.count += 1


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


## Smooth visual intensity in [0, 1] from remaining ticks (no flashing).
func intensity(ticks_left: int) -> float:
	var total := maxi(1, Simulation.ticks(duration))
	var fade_in_ticks := Simulation.ticks(fade_in)
	var fade_out_ticks := maxi(1, Simulation.ticks(fade_out))
	var elapsed := total - ticks_left
	var rise := 1.0 if fade_in_ticks <= 0 else smoothstep(0.0, float(fade_in_ticks), float(elapsed + 1))
	var fall := smoothstep(0.0, float(fade_out_ticks), float(ticks_left))
	return minf(rise, fall)


static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is DrunkEffect:
			return running
	return null
