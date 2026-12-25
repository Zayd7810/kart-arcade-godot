class_name ShieldEffect
extends PowerEffect
## Shield brick (docs §5.3, the Guardian's ulti): for a while it lasts on
## the kart that used the power and, at the gate (RacePowers.strike), stops
## the first strike that comes, whatever its kind (a hazard, a blast, an
## attack of a kind invented later), then it is gone. A hazard running
## along the road that it stops runs back the way it came, the kart's own
## now (RacePowers.send_back). While it lasts, the bots do not waste a shot
## on the kart. A spin-out does not end it: nothing struck the kart through
## it. Its variants are files: longer, stopping two strikes (a strong
## version), stopping without sending back.

## How long it lasts on the kart.
@export_range(0.1, 30.0, 0.05) var duration: float = 8.0
## Strikes it stops before it is gone (ignored when unlimited is true).
@export_range(1, 5) var stops: int = 1
## When true, blocks every strike until duration runs out.
@export var unlimited: bool = false
## A hazard running along the road that it stops runs back the way it came.
@export var sends_back: bool = true


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.add_lasting(index, power, self, Simulation.ticks(duration), index)


func guard(powers: RacePowers, victim: int, running: RunningEffect, strike: RacePowers.Strike) -> bool:
	if sends_back and strike.hazard != null:
		powers.send_back(strike.hazard, victim)
	running.count += 1
	if not unlimited and running.count >= stops:
		powers.end_effect(victim, running)
	return true


func protects() -> bool:
	return true
