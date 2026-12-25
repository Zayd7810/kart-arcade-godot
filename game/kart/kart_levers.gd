class_name KartLevers
extends Resource
## The fixed levers through which items and ultis act on a kart (docs §5.3,
## "la prise"). A brick never touches the driving itself: it puts an effect
## on the kart for a while (RunningEffect, kept in KartState) that sets some
## of these, and they are read back every tick: by the kart for its driving,
## by KartContacts for the pushes between karts, by RacePowers for hits.
## Several effects at once add up: factors multiply, a switch is on when any
## effect turns it on. Neutral by default: a lever left alone changes
## nothing, to the last bit (a factor of exactly 1).

## Top speed, boosted or not.
@export_range(0.5, 2.0, 0.01) var speed_factor: float = 1.0
@export_range(0.0, 3.0, 0.01) var acceleration_factor: float = 1.0
## Grip of the tyres, against sliding and for turning (low: a slippery road).
@export_range(0.0, 2.0, 0.01) var grip_factor: float = 1.0
## How fast the kart turns for a given steering (negative: the other way).
@export_range(-1.0, 2.0, 0.01) var steer_factor: float = 1.0
## Grass and sand slow the kart no more than the road (all-terrain).
@export var ignore_rough: bool = false
## Nothing reaches the kart: hazards and blasts go through it, attacks from
## other karts do not land (RacePowers.strike).
@export var untouchable: bool = false
## Other karts go through it, and it through them (KartContacts).
@export var ghost: bool = false
## Its weight when it pushes or is pushed by other karts.
@export_range(0.2, 5.0, 0.05) var weight_factor: float = 1.0


## Back to neutral.
func reset() -> void:
	speed_factor = 1.0
	acceleration_factor = 1.0
	grip_factor = 1.0
	steer_factor = 1.0
	ignore_rough = false
	untouchable = false
	ghost = false
	weight_factor = 1.0


## Adds `other` on top of these.
func combine(other: KartLevers) -> void:
	speed_factor *= other.speed_factor
	acceleration_factor *= other.acceleration_factor
	grip_factor *= other.grip_factor
	steer_factor *= other.steer_factor
	ignore_rough = ignore_rough or other.ignore_rough
	untouchable = untouchable or other.untouchable
	ghost = ghost or other.ghost
	weight_factor *= other.weight_factor
