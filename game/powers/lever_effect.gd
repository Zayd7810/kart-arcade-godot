class_name LeverEffect
extends PowerEffect
## Brick that sets driving levers (KartLevers) on karts for a while (docs
## §5.3, "la prise"): on the kart that used the power, or on others, through
## the gate for these (target). The all-terrain of the all-terrain turbo is
## one: for as long as its boost, its kart ignores what grass and sand take
## away, until a hit ends it. Many ideas are files of it: faster, heavier in
## the pushes, untouchable (hazards go through), a ghost (karts go through),
## a slippery road for those ahead (grip)...
## Given again to a kart it already lasts on, it lasts the longer of the two.

@export var target := RacePowers.Target.SELF
## Reach of RacePowers.Target.AROUND, from the kart that used the power.
@export_range(0.5, 50.0, 0.5) var radius: float = 10.0
## How long it lasts on each kart it reaches.
@export_range(0.05, 30.0, 0.05) var duration: float = 2.0
@export var levers: KartLevers


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	for victim: int in powers.targets(index, target, radius):
		if victim == index:
			land(powers, victim, index, power)
		else:
			powers.strike(victim, RacePowers.Strike.new(index, power, self))


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	powers.add_lasting(victim, power, self, Simulation.ticks(duration), source)


func kart_levers() -> KartLevers:
	return levers
