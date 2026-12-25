class_name TrapTrailEffect
extends HazardEffect
## The first drop is a regular trap. Its repeats cycle through existing hazards
## and ground traps that apply the original vision marks on contact.

@export var ink: HazardEffect
@export var oil: PowerDef
@export var flash: HazardEffect


func fire_repeat(powers: RacePowers, index: int, power: PowerDef, ordinal: int) -> void:
	match ordinal % 4:
		0:
			fire(powers, index, power)
		1:
			ink.fire(powers, index, power)
		2:
			oil.hazard().fire(powers, index, oil)
		3:
			flash.fire(powers, index, power)
