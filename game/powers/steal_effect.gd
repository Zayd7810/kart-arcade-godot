class_name StealEffect
extends PowerEffect
## Takes the unused item of the very next kart in the standings.

@export_range(1.0, 40.0, 0.5) var reach: float = 12.0


## Both the race gap and the physical distance have to be close. This
## excludes lapped karts, parallel branches and karts on another level.
func target_in_reach(powers: RacePowers, index: int) -> int:
	var race := powers.race
	var progress := race.progress
	if progress == null or race.track == null:
		return -1
	var next := progress.places[index]
	if next >= progress.standings.size():
		return -1
	var victim := progress.standings[next]
	if progress.is_out(victim) or powers.is_invisible(victim) or powers.isolated_apart(index, victim) \
			or race.track_route(index) != race.track_route(victim):
		return -1
	var gap := progress.race_distances[index] - progress.race_distances[victim]
	var from := race.karts[index].state.transform.origin
	var to := race.karts[victim].state.transform.origin
	if gap > reach or from.distance_squared_to(to) > reach * reach \
			or absf(from.y - to.y) > RacePowers.HEIGHT_CLEARANCE:
		return -1
	return -1 if powers.shot_blocked(from, to, 0.0, index) else victim


func good_shot(powers: RacePowers, index: int, believes: Callable = Callable()) -> bool:
	var victim := target_in_reach(powers, index)
	if believes.is_valid() and powers.aimed_decoy(index, reach, -1.0, 0.55, victim, believes) != null:
		return true
	if victim < 0:
		return false
	var item := powers.race.items.stealable_item(victim)
	return item != null and item.family == ItemDef.Family.ATTACK \
			and not powers.is_protected(victim, index) and not powers.passes(victim, null)


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var items := powers.race.items
	var victim := target_in_reach(powers, index)
	var copy := powers.aimed_decoy(index, reach, -1.0, 0.55, victim)
	if copy != null:
		powers.hit_decoy(copy, index)
		items.steal_failed.emit(index, RaceItems.StealFailure.DECOY)
	elif victim < 0:
		items.steal_failed.emit(index, RaceItems.StealFailure.OUT_OF_REACH)
	elif items.stealable_item(victim) == null:
		items.steal_failed.emit(index, RaceItems.StealFailure.NO_AVAILABLE_ITEM)
	elif powers.strike(victim, RacePowers.Strike.new(index, power, self)) != RacePowers.Outcome.LANDED:
		items.steal_failed.emit(index, RaceItems.StealFailure.PROTECTED)


func land(powers: RacePowers, victim: int, source: int, _power: PowerDef) -> void:
	powers.race.items.transfer_stolen_item(victim, source)


func counts_as_hit() -> bool:
	return false
