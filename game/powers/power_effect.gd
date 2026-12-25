class_name PowerEffect
extends Resource
## One brick of an item or an ulti (docs §5.3, "la prise"): a kind of effect,
## coded once, whose settings make its variants (files, or parts of one). A
## power (PowerDef) is made of one or more bricks, fired in turn when it
## goes off. What every brick shares comes from the socket (RacePowers):
## - when: at once, after the power's charge, or again every so often for a
##   while (repeat_for, repeat_every);
## - who: the kart that used the power, the karts around it, all the others,
##   those ahead in the race (RacePowers.Target), or a spot on the track;
## - the gate every effect on another kart goes through, where its defences
##   answer (RacePowers.strike);
## - the memory of effects under way on each kart (RunningEffect, in
##   KartState), counted down by the referee;
## - the driving levers (KartLevers), the only way a brick acts on driving.
## A brick fires (fire(): what it does, from the kart that used the power),
## lands (land(): what it does to a kart it reached, once through the gate),
## and, while it lasts on a kart, may set levers (kart_levers()) and stop
## what strikes the kart (guard()). Its look on screen comes with it: a
## bubble round the kart, a tint over its player's screen (below), or a view
## of its own (the hazards: HazardsView).
## Every brick must stay the same in a replayed race (ticks only, no random
## number but the referee's), be usable by the bots (PowerDef.bot_moment),
## leave a counter to any attack (bar the exceptions of docs §5.3), show on
## screen, and allow a strong version (another file).

## Fired again every repeat_every seconds for repeat_for seconds after it
## first fires (0: once), from the kart that used the power.
@export_range(0.0, 30.0, 0.05) var repeat_for: float = 0.0
@export_range(0.05, 10.0, 0.05) var repeat_every: float = 0.5
## While it lasts on a kart, or fires again, a hit (spin-out) ends it.
@export var ends_on_hit: bool = false

@export_group("Look")
## While it lasts on a kart: a bubble round it in this colour (alpha 0:
## none), and this tint over the screen of the player whose kart it is
## (alpha 0: none).
@export var aura_color := Color(1.0, 1.0, 1.0, 0.0)
@export var screen_color := Color(0.0, 0.0, 0.0, 0.0)


## What the brick does when `power` goes off for kart `index`, and again at
## each repeat.
func fire(_powers: RacePowers, _index: int, _power: PowerDef) -> void:
	pass


func fire_aimed_back(powers: RacePowers, index: int, power: PowerDef) -> void:
	fire(powers, index, power)


## A repeat may choose a different brick according to its place in the sequence.
func fire_repeat(powers: RacePowers, index: int, power: PowerDef, _ordinal: int) -> void:
	fire(powers, index, power)


## Whether the kart may spend a use on this brick right now.
func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func can_start_aimed_back(powers: RacePowers, index: int) -> bool:
	return can_start(powers, index)


## What it does to kart `victim`, reached from kart `source` (-1: nobody's),
## once through the gate.
func land(_powers: RacePowers, _victim: int, _source: int, _power: PowerDef) -> void:
	pass


## Driving levers it sets on a kart while it lasts there; null for none.
func kart_levers() -> KartLevers:
	return null


## Visual scale of the kart while this brick lasts on it (cosmetic only).
func kart_scale() -> Vector3:
	return Vector3.ONE


## Lasting on kart `victim` as `running`, it is asked whether it stops
## `strike` before it lands: true to stop it. It may end itself
## (RacePowers.end_effect), or keep count of what it stopped in
## running.count.
func guard(_powers: RacePowers, _victim: int, _running: RunningEffect, _strike: RacePowers.Strike) -> bool:
	return false


## Lasting on a kart, it takes over its commands (an autopilot): the
## socket asks drive() for them every tick, before the karts move
## (RacePowers.prepare_driving).
func takes_over() -> bool:
	return false


## Lasting on kart `index`, and taking over its commands (takes_over()):
## changes `input`, a copy of what its player or bot asked for this tick,
## into what the kart does. Worked out from the race alone (karts, track),
## nothing kept from one tick to the next.
func drive(_powers: RacePowers, _index: int, _input: KartInput) -> void:
	pass


## Applies a lasting effect's movement after driving, before contacts and hits.
func move_kart(_powers: RacePowers, _index: int, _running: RunningEffect, _input: KartInput) -> void:
	pass


## Advances a lasting effect after its countdown. At zero it has already been removed.
func tick_lasting(_powers: RacePowers, _index: int, _running: RunningEffect) -> void:
	pass


## A contact reported by the referee, after the countdown of lasting effects.
func on_kart_contact(_powers: RacePowers, _index: int, _other: int, _running: RunningEffect) -> void:
	pass


## A mark can end when its carrier crosses the finishing line.
func ends_on_finish() -> bool:
	return false


func survives_respawn() -> bool:
	return false


## Landing on a kart, it counts as a hit (RacePowers.kart_hit: the gauges
## fill, the screens say so); false for one that only hinders (rain:
## RacePowers.kart_reached).
func counts_as_hit() -> bool:
	return true


## Lasting on a kart, it shields it from attacks (untouchable, or guard()
## stops them): the bots do not waste a shot on it.
func protects() -> bool:
	var levers := kart_levers()
	return levers != null and levers.untouchable


## Lasting on a kart, it skips kart-to-kart physical pushes (KartContacts)
## without becoming a ghost to walls or track obstacles.
func ignores_kart_contacts() -> bool:
	return false


## Whether a lasting instance counts down to expiration on its own.
func expires_by_time() -> bool:
	return true


## Whether this power blocks normal gauge gain while active on its owner.
func counts_as_acting() -> bool:
	return true
