class_name SwapEffect
extends PowerEffect
## Locks the farthest safe kart ahead through strike(). After the warning,
## the two karts exchange poses if still on safe road. With no target, the
## usual short teleport applies.

const DELAY_TICKS: int = 90

## Maximum forward reach along the race/road in metres.
@export_range(10.0, 120.0, 1.0) var reach: float = 60.0
## Forward road teleport distance when no eligible target is in reach.
@export_range(12.0, 60.0, 1.0) var fallback_distance: float = 32.0

var _fallback: TeleportEffect


func _teleport() -> TeleportEffect:
	if _fallback == null:
		_fallback = TeleportEffect.new()
		_fallback.distance = fallback_distance
	elif not is_equal_approx(_fallback.distance, fallback_distance):
		_fallback.distance = fallback_distance
	return _fallback


## Farthest eligible kart ahead within `reach`; -1 when none.
func find_target(powers: RacePowers, index: int) -> int:
	if not TeleportEffect.is_kart_on_safe_road(powers, index):
		return -1
	var race := powers.race
	var path := race.track.path
	var progress := race.progress
	var from := race.track_distance(index)
	var length := path.total_length
	var best := -1
	var best_gap := 0.0
	for other: int in race.karts.size():
		if other == index or (progress != null and progress.is_out(other)) \
				or powers.isolated_apart(index, other):
			continue
		var there := race.track_distance(other)
		var span := wrapf(there - from, -length * 0.5, length * 0.5)
		if span <= 0.0 or span > reach:
			continue
		var gap := span
		if progress != null:
			gap = progress.race_distances[other] - progress.race_distances[index]
			if gap <= 0.0 or gap > reach:
				continue
		if not TeleportEffect.is_kart_on_safe_road(powers, other):
			continue
		if gap > best_gap:
			best_gap = gap
			best = other
	return best


func can_start(powers: RacePowers, index: int) -> bool:
	if pending_on(powers.race.karts[index]) != null or not _can_exchange(powers, index):
		return false
	var target := find_target(powers, index)
	if target >= 0:
		if powers.race.slots[index].kind == PlayerSlot.Kind.BOT:
			var counter := powers.race.abilities.usable_ulti(target)
			return counter == null or counter.bot_moment != PowerDef.BotMoment.INVISIBILITY
		return true
	return _teleport().find_landing(powers, index) != null


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var target := find_target(powers, index)
	if target >= 0:
		var outcome := powers.strike(target, RacePowers.Strike.new(index, power, self))
		if outcome != RacePowers.Outcome.LANDED:
			powers.swap_blocked.emit(index, target, outcome == RacePowers.Outcome.STOPPED)
		return
	_teleport().fire(powers, index, power)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	# The effects countdown also runs on the launch tick. Resolve just before
	# driving, after the buttons of the 90th tick have had a chance to counter.
	powers.add_lasting(source, power, self, DELAY_TICKS + 1, source, victim)


static func pending_on(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is SwapEffect:
			return running
	return null


static func warn_ticks(powers: RacePowers, index: int) -> int:
	var most := 0
	for caster: int in powers.race.karts.size():
		var pending := pending_on(powers.race.karts[caster])
		if pending != null and (caster == index or pending.count == index):
			most = maxi(most, pending.ticks_left)
	return most


static func cancel_for_ghost(powers: RacePowers, index: int) -> void:
	for caster: int in powers.race.karts.size():
		var pending := pending_on(powers.race.karts[caster])
		if pending != null and (caster == index or pending.count == index):
			powers.end_effect(caster, pending)
			powers.swap_cancelled.emit(caster, pending.count, true)


static func resolve_ready(powers: RacePowers) -> void:
	for caster: int in powers.race.karts.size():
		var pending := pending_on(powers.race.karts[caster])
		if pending == null or pending.ticks_left > 1:
			continue
		var target := pending.count
		powers.end_effect(caster, pending)
		powers.with_latest_driver_pose(caster, powers.with_latest_driver_pose.bind(target,
				_resolve.bind(powers, caster, target, pending.power)))


static func _can_exchange(powers: RacePowers, index: int) -> bool:
	return not powers._has_finished(index) and not powers.is_isolated(index) \
			and PuppetEffect.on_kart(powers.race.karts[index]) == null \
			and TeleportEffect.is_kart_on_safe_road(powers, index)


static func _resolve(powers: RacePowers, source: int, victim: int, power: PowerDef) -> void:
	if not _can_exchange(powers, source) or not _can_exchange(powers, victim):
		powers.swap_cancelled.emit(source, victim, false)
		return
	var race := powers.race
	var path := race.track.path
	var caster := race.karts[source]
	var target := race.karts[victim]
	var from_a := race.track_distance(source)
	var route_a := race.track_route(source)
	var from_b := race.track_distance(victim)
	var route_b := race.track_route(victim)
	var frame_a := path.frame_at(from_a, route_a)
	var frame_b := path.frame_at(from_b, route_b)
	var xform_a := caster.state.transform
	var xform_b := target.state.transform
	var vel_a := caster.state.velocity
	var vel_b := target.state.velocity
	var rot_a_to_b := frame_b.basis * frame_a.basis.transposed()
	var rot_b_to_a := frame_a.basis * frame_b.basis.transposed()
	var pos_for_a := xform_b.origin + frame_b.basis.y * (caster.rest_height() - target.rest_height())
	var pos_for_b := xform_a.origin + frame_a.basis.y * (target.rest_height() - caster.rest_height())
	var new_xform_a := Transform3D((rot_a_to_b * xform_a.basis).orthonormalized(), pos_for_a)
	var new_xform_b := Transform3D((rot_b_to_a * xform_b.basis).orthonormalized(), pos_for_b)
	# A locked target can fall behind while the warning is active.
	var span := wrapf(from_b - from_a, -path.total_length * 0.5, path.total_length * 0.5)
	powers.teleport_kart(source, new_xform_a, rot_a_to_b * vel_a, from_a, from_a + span, route_b)
	powers.teleport_kart(victim, new_xform_b, rot_b_to_a * vel_b, from_b, from_b - span, route_a)
	powers.kart_swapped.emit(source, victim, xform_a, xform_b, power.color)


func counts_as_hit() -> bool:
	return false


func survives_respawn() -> bool:
	return true
