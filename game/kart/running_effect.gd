class_name RunningEffect
extends RefCounted
## One effect under way on a kart (docs §5.3, "la prise"), kept in KartState
## so that what a replay or the network captures holds it: which brick of
## which item or ulti, how long it has left, which kart caused it. Three
## kinds: an effect that lasts on a kart (levers, a shield...), a brick
## fired again every so often (on the kart that fired it), and a power
## charging before it goes off (on the kart that used it). RacePowers adds,
## counts down and ends them; the kart only reads the levers of those that
## last on it. A new brick never needs to change this: what it has to
## remember from one tick to the next goes in `count`.

enum Kind { LASTING, REPEAT, CHARGE }

var kind := Kind.LASTING
## The item or ulti it comes from.
var power: PowerDef
## The brick; null for a charge (the whole power goes off at its end).
var effect: PowerEffect
var ticks_left: int = 0
## Kart it came from; -1 for none.
var source: int = -1
## Free for the brick: repeats so far, hits it may still stop...
var count: int = 0


static func create(p_kind: Kind, p_power: PowerDef, p_effect: PowerEffect, ticks: int,
		p_source: int) -> RunningEffect:
	var running := RunningEffect.new()
	running.kind = p_kind
	running.power = p_power
	running.effect = p_effect
	running.ticks_left = ticks
	running.source = p_source
	return running


## Driving levers it sets on the kart it lasts on; null for none.
func levers() -> KartLevers:
	return effect.kart_levers() if kind == Kind.LASTING and effect != null else null


## A hit (spin-out) ends it: a charge always (the power is wasted), the
## others as their brick says.
func ends_on_hit() -> bool:
	return kind == Kind.CHARGE or (effect != null and effect.ends_on_hit)


## Flat form, for exact comparisons and, later, the network (which will
## name the power and the brick rather than hold them).
func to_array() -> Array:
	return [kind, power, effect, ticks_left, source, count]


static func from_array(data: Array) -> RunningEffect:
	assert(data.size() == 6, "RunningEffect.from_array expects 6 values")
	var restored := RunningEffect.create(data[0], data[1], data[2], data[3], data[4])
	restored.count = data[5]
	return restored
