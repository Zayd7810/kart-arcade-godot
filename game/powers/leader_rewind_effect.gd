class_name LeaderRewindEffect
extends RewindEffect
## Rewinds the leading kart 3 s back through the strike() gate, using the
## same landing checks and rewind mechanism as Retour en arrière.


func can_start(powers: RacePowers, index: int) -> bool:
	var victim := _leader(powers, index)
	return victim >= 0 and landing(powers, victim) != null


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var victim := _leader(powers, index)
	if victim >= 0:
		powers.strike(victim, RacePowers.Strike.new(index, power, self))


static func _leader(powers: RacePowers, index: int) -> int:
	var targets := powers.targets(index, RacePowers.Target.LEADER)
	return targets[0] if not targets.is_empty() else -1
