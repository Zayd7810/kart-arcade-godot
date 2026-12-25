class_name DuelShotEffect
extends HazardEffect
## Basic straight-running projectile used during an Isolation duel: hits only the
## duel partner through RacePowers.strike() and ends the duel with victory for
## the shooter on a landed hit.

@export var shot_color := Color(0.95, 0.25, 0.45, 1.0)


func advance(powers: RacePowers, hazard: RacePowers.Hazard) -> bool:
	var from := hazard.position
	var to := from + hazard.heading * speed * Simulation.DT
	var ground := powers.ground_hit_from(to, from.y - radius + 1.0, 2.0)
	if ground.is_empty():
		return false
	var surface: Vector3 = ground["position"]
	to.y = surface.y + radius
	if not powers.ricochet_path_clear(from, to):
		return false
	hazard.position = to
	var path := powers.race.track.path
	var location := path.locate(to, hazard.along)
	hazard.along = location[0]
	hazard.route = int(location[1])
	hazard.offset = path.lateral_offset(to, hazard.along, hazard.route)
	return true


func land(powers: RacePowers, victim: int, source: int, _power: PowerDef) -> void:
	IsolationEffect.resolve_hit(powers, source, victim)
