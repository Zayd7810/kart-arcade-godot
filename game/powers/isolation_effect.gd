class_name IsolationEffect
extends PowerEffect
## Isolates the two karts in place. The first landed duel shot wins.
## If neither hits in time or one finishes, the duel ends without a winner.

const MAX_HEIGHT_GAP: float = 5.0
const DUEL_SHOTS: int = 3
const PARTNER_STRIDE: int = 100

@export_range(1.0, 15.0, 0.25) var duration: float = 10.0
@export_range(5.0, 150.0, 1.0) var reach: float = 100.0
@export_range(0.5, 5.0, 0.1) var reward_boost: float = 3.0
@export var reward_effect: LeverEffect
@export_range(0.5, 6.0, 0.1) var penalty_duration: float = 2.5
@export var penalty_effect: LeverEffect
@export var shot_effect: DuelShotEffect


static func pack_state(partner: int, ammo: int) -> int:
	return partner + maxi(ammo, 0) * PARTNER_STRIDE


static func ammo_of(kart: Kart) -> int:
	var running := on_kart(kart)
	return (running.count / PARTNER_STRIDE) if running != null and running.count >= 0 else 0


func can_start(powers: RacePowers, index: int) -> bool:
	return target_ahead(powers, index) >= 0


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var victim := target_ahead(powers, index)
	if victim < 0:
		return
	powers.strike(victim, RacePowers.Strike.new(index, power, self))


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	var race := powers.race
	if race == null or source < 0 or source == victim:
		return
	var ticks := maxi(1, Simulation.ticks(duration))
	powers.add_lasting(source, power, self, ticks, source, pack_state(victim, DUEL_SHOTS))
	powers.add_lasting(victim, power, self, ticks, source, pack_state(source, DUEL_SHOTS))
	race.karts[source].state.slipstream_ticks = 0
	race.karts[victim].state.slipstream_ticks = 0
	powers.isolation_started.emit(source, victim, power)


## Fires one duel projectile for `index` if still isolated and holding ammo.
func fire_duel_shot(powers: RacePowers, index: int, running: RunningEffect) -> void:
	var race := powers.race
	if race == null or shot_effect == null:
		return
	var kart := race.karts[index]
	var partner := partner_of(kart)
	var ammo := ammo_of(kart)
	if partner < 0 or ammo <= 0 or kart.is_spinning() or powers.charging(index) != null:
		return
	var xform := kart.state.transform
	var heading := powers._flat_forward(xform)
	if shoots_back(powers, index, partner):
		heading = -heading
	var muzzle := kart.stats.chassis_size.z * 0.5 + shot_effect.radius + RacePowers.LAUNCH_GAP
	var start := xform.origin + heading * muzzle
	if powers.shot_blocked(xform.origin, start, 0.0, index):
		return
	var hazard := powers.add_hazard(shot_effect, running.power, index, start, heading)
	if hazard == null:
		return
	hazard.heading = heading
	hazard.target_index = partner
	running.count = pack_state(partner, ammo - 1)
	powers.share_lasting(index, running)
	powers.duel_shot_fired.emit(index, running.power)


static func shoots_back(powers: RacePowers, index: int, partner: int) -> bool:
	var shooter := powers.race.karts[index].state.transform
	var target := powers.race.karts[partner].state.transform.origin
	return powers._flat_forward(shooter).dot(target - shooter.origin) < 0.0


## Resolves the duel when its last active tick completes without a hit: no winner or penalty.
func resolve_expired(powers: RacePowers, index: int, running: RunningEffect) -> void:
	var race := powers.race
	if race == null:
		return
	var partner := partner_of(race.karts[index])
	var partner_running := _partner_running(race.karts[partner], index) \
			if partner >= 0 and partner < race.karts.size() else null
	powers.end_effect(index, running)
	if partner_running == null:
		return
	powers.end_effect(partner, partner_running)
	_clear_duel_shots(powers, index, partner)
	powers.isolation_ended.emit(-1, -1, running.power)


func tick_lasting(powers: RacePowers, index: int, running: RunningEffect) -> void:
	var race := powers.race
	if race == null:
		return
	var partner := partner_of(race.karts[index])
	if partner < 0 or partner >= race.karts.size() or _partner_running(race.karts[partner], index) == null:
		if race.karts[index].state.effects.has(running):
			powers.end_effect(index, running)


func resolve_on_finish(powers: RacePowers, finisher: int, running: RunningEffect) -> void:
	var race := powers.race
	if race == null:
		return
	var partner := partner_of(race.karts[finisher])
	var partner_running := _partner_running(race.karts[partner], finisher) \
			if partner >= 0 and partner < race.karts.size() else null
	powers.end_effect(finisher, running)
	if partner_running == null:
		return
	powers.end_effect(partner, partner_running)
	_clear_duel_shots(powers, finisher, partner)
	powers.isolation_ended.emit(-1, -1, running.power)


static func resolve_hit(powers: RacePowers, winner: int, loser: int) -> void:
	var race := powers.race
	if race == null or winner < 0 or loser < 0 or winner == loser:
		return
	var win_running := _partner_running(race.karts[winner], loser)
	var lose_running := _partner_running(race.karts[loser], winner)
	if win_running == null or lose_running == null:
		return
	var iso := win_running.effect as IsolationEffect
	var power := win_running.power
	powers.end_effect(winner, win_running)
	powers.end_effect(loser, lose_running)
	_clear_duel_shots(powers, winner, loser)
	if iso != null:
		iso._apply_duel_outcome(powers, winner, loser, power)


static func _clear_duel_shots(powers: RacePowers, kart_a: int, kart_b: int) -> void:
	var tick := powers.race.tick if powers.race != null else 0
	for hazard: RacePowers.Hazard in powers.hazards:
		if hazard.effect is DuelShotEffect and (hazard.owner == kart_a or hazard.owner == kart_b):
			hazard.target_index = -1
			hazard.end_tick = tick


func ends_on_finish() -> bool:
	return true


func survives_respawn() -> bool:
	return true


func counts_as_hit() -> bool:
	return false


## Kart immediately ahead in standings within `reach` on the same route and
## elevation level, while neither kart is already in an isolation duel.
func target_ahead(powers: RacePowers, index: int) -> int:
	var race := powers.race
	if race == null or race.track == null or race.progress == null \
			or is_isolated(powers, index) or _is_driven_by_power(powers, index):
		return -1
	var ahead := powers.targets(index, RacePowers.Target.NEXT_AHEAD)
	if ahead.is_empty():
		return -1
	var victim := ahead[0]
	if is_isolated(powers, victim) or _is_driven_by_power(powers, victim) \
			or race.track_route(index) != race.track_route(victim):
		return -1
	var caster := race.karts[index]
	var target := race.karts[victim]
	var gap := target.state.transform.origin - caster.state.transform.origin
	if gap.length_squared() > reach * reach or absf(gap.y) > MAX_HEIGHT_GAP:
		return -1
	var race_gap := race.progress.race_distances[victim] - race.progress.race_distances[index]
	if race_gap < -2.0 or race_gap > reach * 1.25:
		return -1
	return victim


static func _is_driven_by_power(powers: RacePowers, index: int) -> bool:
	return powers.is_taken_over(index) or PuppetEffect.on_kart(powers.race.karts[index]) != null


func _apply_duel_outcome(powers: RacePowers, winner: int, loser: int, power: PowerDef) -> void:
	if not powers._has_finished(winner) and reward_boost > 0.0:
		var ticks := maxi(1, Simulation.ticks(reward_boost))
		powers.boost_kart(winner, ticks)
		if reward_effect != null:
			powers.add_lasting(winner, power, reward_effect, ticks, winner)
	if not powers._has_finished(loser) and penalty_effect != null and penalty_duration > 0.0:
		powers.add_lasting(loser, power, penalty_effect, maxi(1, Simulation.ticks(penalty_duration)), winner)
	powers.isolation_ended.emit(winner, loser, power)


static func _partner_running(kart: Kart, other_index: int) -> RunningEffect:
	var running := on_kart(kart)
	return running if running != null and partner_of(kart) == other_index else null


static func on_kart(kart: Kart) -> RunningEffect:
	if kart == null:
		return null
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is IsolationEffect:
			return running
	return null


static func partner_of(kart: Kart) -> int:
	var running := on_kart(kart)
	return (running.count % PARTNER_STRIDE) if running != null and running.count >= 0 else -1


static func is_isolated(powers: RacePowers, index: int) -> bool:
	if powers == null or powers.race == null or index < 0 or index >= powers.race.karts.size():
		return false
	return on_kart(powers.race.karts[index]) != null
