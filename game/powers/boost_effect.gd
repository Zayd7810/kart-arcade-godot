class_name BoostEffect
extends PowerEffect
## Turbo brick (docs §5.3): a boost for the kart that used the power, as
## long as the longest boost running (mini-turbos, start boost:
## Kart.add_boost). A hit ends it, as it ends any boost. Its variants are
## files: longer, three in a row (PowerDef.uses), or with levers on top
## (with a LeverEffect beside it: all-terrain, faster...).

@export_range(0.1, 5.0, 0.05) var duration: float = 1.5


func fire(powers: RacePowers, index: int, _power: PowerDef) -> void:
	powers.boost_kart(index, Simulation.ticks(duration))
