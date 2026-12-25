class_name PuppetEffect
extends PowerEffect
## Puppeteer brick (docs/conception/objets-ulti.md, "Marionnettiste"): takes
## control of the driving inputs (throttle, brake, steer, drift; not items or
## ultis) of the kart just ahead within `reach` for `duration` seconds, via
## RacePowers.strike() so shields and untouchability block it. Meanwhile, the
## launcher's own kart is safely driven along the road by `autopilot` (the
## Rocket's AutopilotEffect) without altering the launcher's raw recorded
## input.

const MARK_COLOR := Color(0.85, 0.25, 0.95)
## Vertical tolerance to avoid targeting karts on another level (bridges).
const MAX_HEIGHT_GAP: float = 5.0

## How long the target is controlled, in seconds.
@export_range(0.5, 10.0, 0.1) var duration: float = 2.0
## Maximum Euclidean reach to the kart just ahead, in metres.
@export_range(5.0, 80.0, 1.0) var reach: float = 40.0
## Autopilot applied to the launcher while controlling the target.
@export var autopilot: AutopilotEffect


func can_start(powers: RacePowers, index: int) -> bool:
	return target_ahead(powers, index) >= 0


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var victim := target_ahead(powers, index)
	if victim >= 0:
		powers.strike(victim, RacePowers.Strike.new(index, power, self))


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	var ticks := Simulation.ticks(duration)
	powers.add_lasting(victim, power, self, ticks, source)
	if autopilot != null and source >= 0:
		powers.add_lasting(source, power, autopilot, ticks, source)


func tick_lasting(powers: RacePowers, victim: int, running: RunningEffect) -> void:
	if running.source < 0 or running.source >= powers.race.karts.size():
		return
	var master := powers.race.karts[running.source]
	if running.ticks_left <= 0:
		_clear_autopilot(powers, running.source, running.power)
		return
	if (autopilot != null and not _has_effect(master, autopilot, running.power)) \
			or powers.isolated_apart(victim, running.source):
		# The launcher spun out, respawned or finished: release the puppet too.
		powers.end_effect(victim, running)


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


## The kart just ahead in the standings within `reach` on the same route and
## level, neither already puppeted nor while `index` already controls one.
func target_ahead(powers: RacePowers, index: int) -> int:
	var race := powers.race
	if race == null or controlled_by(powers, index) >= 0:
		return -1
	var ahead := powers.targets(index, RacePowers.Target.NEXT_AHEAD)
	if ahead.is_empty():
		return -1
	var victim := ahead[0]
	var target := race.karts[victim]
	if on_kart(target) != null:
		return -1
	if race.track != null and race.track_route(index) != race.track_route(victim):
		return -1
	var gap := target.state.transform.origin - race.karts[index].state.transform.origin
	if gap.length_squared() > reach * reach or absf(gap.y) > MAX_HEIGHT_GAP:
		return -1
	return victim


func _clear_autopilot(powers: RacePowers, master_index: int, power: PowerDef) -> void:
	if autopilot == null or master_index < 0 or master_index >= powers.race.karts.size():
		return
	var master := powers.race.karts[master_index]
	for running: RunningEffect in master.state.effects.duplicate():
		if running.kind == RunningEffect.Kind.LASTING and running.effect == autopilot and running.power == power:
			powers.end_effect(master_index, running)


static func _has_effect(kart: Kart, effect: PowerEffect, power: PowerDef) -> bool:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect == effect and running.power == power:
			return true
	return false


## The lasting PuppetEffect on `kart`, or null.
static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is PuppetEffect:
			return running
	return null


## Slot index of the kart currently puppeted by `master`, or -1 for none.
static func controlled_by(powers: RacePowers, master: int) -> int:
	if powers == null or powers.race == null:
		return -1
	for i: int in powers.race.karts.size():
		var running := on_kart(powers.race.karts[i])
		if running != null and running.source == master:
			return i
	return -1


## RunningEffect on the kart currently puppeted by `master`, or null.
static func running_for_master(powers: RacePowers, master: int) -> RunningEffect:
	if powers == null or powers.race == null:
		return null
	for kart: Kart in powers.race.karts:
		var running := on_kart(kart)
		if running != null and running.source == master:
			return running
	return null
