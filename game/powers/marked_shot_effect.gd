class_name MarkedShotEffect
extends PowerEffect
## Instant shot at the kart just ahead in the standings, if it is in sight.

const AIM_DOT: float = 0.90

@export_range(1.0, 60.0, 0.5) var reach: float = 18.0
## Uses RacePowers.Target.AHEAD_OR_BEHIND at any distance, without a cone.
@export var use_common_target: bool = false


func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func good_shot(powers: RacePowers, index: int, believes: Callable = Callable()) -> bool:
	var victim := aimed_kart(powers, index)
	var decoy_reach := 60.0 if use_common_target else reach
	if believes.is_valid() and powers.aimed_decoy(index, decoy_reach, 1.0, AIM_DOT, victim, believes) != null:
		return true
	return victim >= 0 and not powers.is_protected(victim, index)


func aimed_kart(powers: RacePowers, index: int) -> int:
	if use_common_target:
		var found := powers.targets(index, RacePowers.Target.AHEAD_OR_BEHIND)
		return -1 if found.is_empty() else found[0]
	var ahead := powers.targets(index, RacePowers.Target.NEXT_AHEAD)
	if ahead.is_empty():
		return -1
	var victim := ahead[0]
	var race := powers.race
	var target := race.karts[victim]
	if race.track == null or not _can_mark(target) or race.track_route(index) != race.track_route(victim):
		return -1
	var shooter := race.karts[index].state.transform
	var to := target.state.transform.origin
	var gap := to - shooter.origin
	if gap.length_squared() > reach * reach or absf(gap.y) > RacePowers.HEIGHT_CLEARANCE \
			or gap.normalized().dot(-shooter.basis.z) < AIM_DOT:
		return -1
	if powers.shot_blocked(shooter.origin, to, 0.0, index):
		return -1
	return victim


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var victim := aimed_kart(powers, index)
	var decoy_reach := 60.0 if use_common_target else reach
	var decoy := powers.aimed_decoy(index, decoy_reach, 1.0, AIM_DOT, victim)
	if decoy != null:
		powers.hit_decoy(decoy, index)
	elif victim >= 0:
		powers.strike(victim, RacePowers.Strike.new(index, power, self))


func _can_mark(_kart: Kart) -> bool:
	return true
