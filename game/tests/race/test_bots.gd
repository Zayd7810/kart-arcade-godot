extends GutTest
## Bots (docs §5.2): they lap the circuit at every level, brake before the
## hairpin, drift, take the shortcut by choice, only read their kart, and
## draw their choices from a stream of their own. Levels change precision
## and reflexes, never the kart. Where boxes have colours, they go for the
## box that what is around them calls for. They steer round the traps and
## bombs they see, throw a bomb at karts ahead, roll a back ball at one
## behind, keep an all-terrain turbo for the shortcut, never shoot at a kart
## shielded from it, and use a shield when a hazard comes at them.

const Lab := preload("res://tests/support/race_lab.gd")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const BOMB: ItemDef = preload("res://items/objets/bombe.tres")
const BALL: ItemDef = preload("res://items/objets/boule_arriere.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _bot_race(slots: Array[PlayerSlot], race_seed: int = 5) -> RaceManager:
	_race = Lab.build(self, slots, race_seed)
	await wait_physics_frames(2)
	return _race.manager


## A copy of `skill` that always (1) or never (0) takes the shortcut.
func _with_shortcut(skill: BotSkill, chance: float) -> BotSkill:
	var copy := skill.duplicate() as BotSkill
	copy.shortcut_chance = chance
	return copy


func _near_shortcut_middle(position: Vector3) -> bool:
	var definition := _race.track.definition
	var middle := _race.track.path.frame_at(definition.shortcut_from).origin.lerp(
			_race.track.path.frame_at(definition.shortcut_to).origin, 0.5)
	return Vector2(position.x - middle.x, position.z - middle.z).length() < definition.shortcut_width


func test_shared_effect_observations_match_the_live_roster_and_refresh() -> void:
	var manager := await _bot_race(Lab.bots(4, Lab.MEDIUM))
	manager.start_race()
	var puppet := PuppetEffect.new()
	var hidden := InvisibilityEffect.new()
	var tiny := ShrinkEffect.new()
	var giant := GiantEffect.new()
	var isolation := IsolationEffect.new()
	var potato := HotPotatoEffect.new()
	_race.karts[1].state.effects = [
		RunningEffect.create(RunningEffect.Kind.LASTING, null, puppet, 5, 0),
		RunningEffect.create(RunningEffect.Kind.LASTING, null, puppet, 5, 2),
		RunningEffect.create(RunningEffect.Kind.LASTING, null, hidden, 5, 0),
		RunningEffect.create(RunningEffect.Kind.LASTING, null, giant, 5, 1),
		RunningEffect.create(RunningEffect.Kind.CHARGE, null, null, 5, 1),
	]
	_race.karts[2].state.effects = [
		RunningEffect.create(RunningEffect.Kind.LASTING, null, tiny, 5, 0),
		RunningEffect.create(RunningEffect.Kind.LASTING, null, isolation, 5, 0),
		RunningEffect.create(RunningEffect.Kind.LASTING, null, potato, 5, 0),
	]
	_race.karts[2].state.effects[1].count = 3
	_race.karts[3].state.effects.append(RunningEffect.create(RunningEffect.Kind.LASTING, null, puppet, 5, 0))
	var observed := BotEffects.new()
	observed.refresh(_race.karts)
	for i: int in 4:
		assert_eq(observed.puppet_victims[i], PuppetEffect.controlled_by(manager.powers, i))
		assert_eq(observed.isolation_partners[i], manager.powers.isolated_partner(i))
		assert_eq((observed.traffic[i] & BotEffects.Traffic.HIDDEN) != 0,
				manager.powers.is_invisible(i) or ShrinkEffect.on_kart(_race.karts[i]) != null)
		assert_eq((observed.traffic[i] & BotEffects.Traffic.GIANT) != 0,
				GiantEffect.on_kart(_race.karts[i]) != null)
	assert_true(observed.has_charge)
	assert_true(observed.has_potato)
	assert_true(observed.has_traffic_effects)
	_race.karts[1].state.effects.clear()
	_race.karts[2].state.effects.clear()
	observed.refresh(_race.karts)
	assert_eq(observed.puppet_victims[0], 3)
	assert_eq(observed.isolation_partners[2], -1)
	assert_false(observed.has_charge)
	assert_false(observed.has_potato)
	assert_false(observed.has_traffic_effects)


func test_item_aim_checks_range_and_lateral_room_independently() -> void:
	var manager := await _bot_race(Lab.bots(2, Lab.MEDIUM))
	manager.start_race()
	var path := _race.track.path
	var bot := manager.slots[0].input_source as BotInputSource
	var driver := path.frame_at(30.0)
	manager.teleport_on_road(0, driver, Vector3.ZERO, 30.0, 30.0, 0)
	var rival := path.frame_at(42.0)
	rival.origin += rival.basis.x * 4.0
	manager.teleport_on_road(1, rival, Vector3.ZERO, 42.0, 42.0, 0)
	assert_false(bot._kart_near(1.0, 1.0, 10.0, INF))
	assert_false(bot._kart_near(1.0, 1.0, 15.0, 2.0))
	assert_true(bot._kart_near(1.0, 1.0, 15.0, 5.0))
	assert_true(bot._kart_near(1.0, 1.0, 15.0, INF))
	assert_false(bot._hazard_coming())


func test_searching_racing_line_blocks_matches_scanning_the_requested_window() -> void:
	var limits := load("res://tracks/circuit_limites.tres") as TrackDef
	for definition: TrackDef in [Lab.CIRCUIT, limits]:
		var track: Track = autofree(Track.new())
		track.definition = definition
		track.build()
		for line: RacingLine in RacingLine.lines_of(track):
			var mismatches := 0
			for i: int in range(0, line.points.size(), 5):
				for range_size: Vector2i in [Vector2i(6, 24), Vector2i(0, 64)]:
					var here := line.points[i] + line.rights[i] * 5.0
					var expected := _scan_racing_line(line, here, i, range_size)
					if line.closest_index(here, i, range_size.x, range_size.y) != expected:
						mismatches += 1
			assert_eq(mismatches, 0, definition.display_name)


func test_cached_projection_and_lookahead_match_the_line_geometry() -> void:
	for definition: TrackDef in [Lab.CIRCUIT, RaceFingerprint.LIMITS]:
		var track: Track = autofree(Track.new())
		track.definition = definition
		track.build()
		var mismatches := 0
		for line: RacingLine in RacingLine.lines_of(track):
			var count := line.points.size()
			for index: int in count:
				var from := line.points[index]
				var step := line.points[(index + 1) % count] - from
				var flat := Vector2(step.x, step.z)
				var position := from + step * 0.4 + line.rights[index] * 1.5
				var square := flat.length_squared()
				var share := 0.0 if square < 1e-6 else clampf(
						Vector2(position.x - from.x, position.z - from.z).dot(flat) / square, 0.0, 1.0)
				var next_distance := line.distances[index + 1] if index + 1 < count else line.length
				var along := fposmod(line.distances[index] + share * (next_distance - line.distances[index]) + 14.0, line.length)
				var target := clampi(line.distances.bsearch(along, false) - 1, 0, count - 1)
				var after_target := line.distances[target + 1] if target + 1 < count else line.length
				var fraction := clampf((along - line.distances[target]) / (after_target - line.distances[target]), 0.0, 1.0)
				if line.share_at(index, position) != share or line.advance(index, share, 14.0) != Vector2(target, fraction):
					mismatches += 1
		assert_eq(mismatches, 0, definition.display_name)


func test_indexed_turns_match_a_scan_including_across_the_finish_line() -> void:
	var limits := load("res://tracks/circuit_limites.tres") as TrackDef
	for definition: TrackDef in [Lab.CIRCUIT, limits]:
		var track: Track = autofree(Track.new())
		track.definition = definition
		track.build()
		for line: RacingLine in RacingLine.lines_of(track):
			var mismatches := 0
			for i: int in range(-1, line.points.size() + 1):
				var current := -1
				var next := -1
				var nearest := line.points.size()
				for turn: int in line.turn_starts.size():
					var start := line.turn_starts[turn]
					if line.points_between(start, i) < line.turn_lengths[turn]:
						current = turn
					var gap := line.points_between(i, start)
					if gap > 0 and gap < nearest:
						nearest = gap
						next = turn
				if line.turn_at(i) != current or line.next_turn(i) != next:
					mismatches += 1
			assert_eq(mismatches, 0, definition.display_name)


func test_wet_corner_cache_tracks_grip_tuning_and_the_distance_to_the_turn() -> void:
	var manager := await _bot_race(Lab.bots(1, Lab.MEDIUM))
	manager.start_race()
	var bot := manager.slots[0].input_source as BotInputSource
	var line := bot.current_line()
	var stats := _race.karts[0].stats
	var turn := line.turn_starts[0]
	for grip: float in [0.6, 0.6, 0.35]:
		for offset: int in [2, 1, 0]:
			bot._index = posmod(turn - offset, line.points.size())
			assert_eq(bot._slippery_speed(line, 0.0, 40.0, grip),
					_scan_wet_speed(bot, line, stats, grip), "same braking speed as a fresh calculation")
	stats.max_grip *= 0.5
	assert_eq(bot._slippery_speed(line, 0.0, 40.0, 0.35),
			_scan_wet_speed(bot, line, stats, 0.35), "the corner calculation uses the current kart settings")


func _scan_wet_speed(bot: BotInputSource, line: RacingLine, stats: KartStats, grip: float) -> float:
	var result := INF
	var top := stats.max_speed + stats.boost_speed_bonus
	var braking := stats.brake_deceleration * bot.skill.brake_share
	for k: int in 21:
		var i := (bot._index + k) % line.points.size()
		var corner := bot._corner_speed(absf(line.curvatures[i]), line.grip_factors[i] * grip, stats, top, false)
		result = minf(result, sqrt(corner * corner + 2.0 * braking * k * RacingLine.SPACING))
	return result


func _scan_racing_line(line: RacingLine, position: Vector3, hint: int, window: Vector2i) -> int:
	var best := 0
	var best_gap := INF
	var flat := Vector2(position.x, position.z)
	for offset: int in range(hint - window.x, hint + window.y + 1):
		var index := posmod(offset, line.points.size())
		var gap := position.distance_squared_to(line.points[index]) if line.holding_points[index] \
				else flat.distance_squared_to(line._flat_points[index])
		if gap >= best_gap:
			continue
		var penalty := TrackPath.level_penalty(position, line.points[index], line._projection_ups[index])
		if penalty > 0.0:
			gap = pow(sqrt(gap) + penalty, 2.0)
		if gap < best_gap:
			best_gap = gap
			best = index
	return best


func test_ordinary_traffic_only_makes_a_bot_pass_when_it_is_catching_up_ahead() -> void:
	var manager := await _bot_race(Lab.bots(2, Lab.MEDIUM))
	manager.start_race()
	var bot := manager.slots[0].input_source as BotInputSource
	var line := bot.current_line()
	var at := 10
	bot._index = at
	var here := line.points[at]
	var tangent := line.tangents[at]
	var other := _race.karts[1].state
	var input := KartInput.new()
	other.transform.origin = here - tangent * 5.0
	other.velocity = tangent * 10.0
	bot._avoid_traffic(input, line, here, 20.0, 0.0, at)
	assert_eq(bot._passing, 0.0, "a slower kart behind us is clear")
	other.transform.origin = here + tangent * 5.0
	other.velocity = tangent * 20.0
	bot._avoid_traffic(input, line, here, 20.0, 0.0, at)
	assert_eq(bot._passing, 0.0, "a kart ahead at the same speed is clear")
	other.velocity = tangent * 10.0
	bot._avoid_traffic(input, line, here, 20.0, 0.0, at)
	assert_ne(bot._passing, 0.0, "a slower kart ahead still calls for passing")


func test_a_bot_of_each_level_laps_the_circuit_alone() -> void:
	for skill: BotSkill in [Lab.EASY, Lab.MEDIUM, Lab.HARD]:
		var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, skill)]
		var manager: RaceManager = await _bot_race(slots)
		var put_back := [0]
		manager.kart_respawned.connect(func(_slot: int) -> void: put_back[0] += 1)
		manager.start_race(1)
		var finished := _race.run(60.0)
		var time := manager.progress.finish_times[0]
		gut.p("Bot %s seul, un tour : %.2f s" % [skill.display_name, time])
		assert_true(finished, "%s: lap done" % skill.display_name)
		assert_eq(put_back[0], 0, "%s: never put back on the road" % skill.display_name)
		assert_between(time, 20.0, 35.0, "%s: a sensible lap time" % skill.display_name)
		_race.dispose()
		_race = null
		await wait_physics_frames(2)


## Drives one lap of the road (no shortcut) with a single bot of `skill`,
## and reports: braking input on the way down to the hairpin, slowest speed
## in it, drifts started, mini-turbos fired.
func _road_lap(skill: BotSkill) -> Dictionary:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, _with_shortcut(skill, 0.0))]
	var manager: RaceManager = await _bot_race(slots)
	manager.start_race(1)
	var kart := _race.karts[0]
	var hairpin := _race.track.path.segment_range(11)
	var report := {"braked": false, "slowest": INF, "drifts": 0, "turbos": 0, "finished": false}
	var was_drifting := false
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(60.0):
		manager.step()
		var along := manager.track_distance(0)
		if along > hairpin.x - 50.0 and along < hairpin.x and manager.get_input(0).brake > 0.0:
			report["braked"] = true
		if along > hairpin.x and along < hairpin.y:
			report["slowest"] = minf(report["slowest"], kart.get_forward_speed())
		var drifting := kart.state.drift_direction != 0
		if drifting and not was_drifting:
			report["drifts"] += 1
		if was_drifting and not drifting and kart.is_boosting():
			report["turbos"] += 1
		was_drifting = drifting
	report["finished"] = manager.progress.has_finished(0)
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return report


func test_a_bot_brakes_before_the_hairpin_when_it_does_not_drift_it() -> void:
	var no_drift := Lab.MEDIUM.duplicate() as BotSkill
	no_drift.drift_chance = 0.0
	var report: Dictionary = await _road_lap(no_drift)
	assert_true(report["finished"])
	assert_true(report["braked"], "brakes on the way down to the hairpin")
	assert_lt(report["slowest"], KartStats.new().max_speed * 0.7, "and takes it well below top speed")
	assert_eq(report["drifts"], 0)


func test_bots_drift_through_turns_and_get_mini_turbos() -> void:
	var report: Dictionary = await _road_lap(Lab.MEDIUM)
	gut.p("Bot Moyen par la route : %.1f m/s au plus lent dans l'épingle, %d dérapages, %d mini-turbos"
			% [report["slowest"], report["drifts"], report["turbos"]])
	assert_true(report["finished"])
	assert_gte(report["drifts"], 3, "drifts through turns")
	assert_gte(report["turbos"], 2, "and gets mini-turbos out of them")
	assert_lt(report["slowest"], KartStats.new().max_speed * 0.85, "the hairpin is still taken slower")


func test_a_bots_delayed_commands_follow_the_drift_entry_press() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, _with_shortcut(Lab.MEDIUM, 0.0))]
	var manager := await _bot_race(slots)
	manager.start_race(1)
	var kart := _race.karts[0]
	while kart.state.drift_direction == 0 and manager.tick < Simulation.ticks(10.0):
		manager.step()
	var side := kart.state.drift_direction
	assert_ne(side, 0, "the entry press reached the kart")
	var bot := slots[0].input_source as BotInputSource
	var follows_line := false
	for queued: KartInput in bot._queue:
		assert_true(queued.drift, "keep the drift button held")
		if queued.steer * side < Kart.DRIFT_STEER_THRESHOLD:
			follows_line = true
	assert_true(follows_line, "queued steering can already open the turn")


func test_the_shortcut_is_a_choice_and_counts_when_taken() -> void:
	for chance: float in [1.0, 0.0]:
		var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, _with_shortcut(Lab.MEDIUM, chance))]
		var manager: RaceManager = await _bot_race(slots)
		manager.start_race(1)
		var through := false
		while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(60.0):
			manager.step()
			through = through or _near_shortcut_middle(_race.karts[0].global_position)
		assert_true(manager.progress.has_finished(0), "lap done (shortcut chance %.0f)" % chance)
		assert_eq(through, chance > 0.5, "through the shortcut only when it chose to")
		_race.dispose()
		_race = null
		await wait_physics_frames(2)


func test_a_bot_only_reads_its_kart() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM), PlayerSlot.bot(1, Lab.MEDIUM)]
	var manager: RaceManager = await _bot_race(slots)
	manager.start_race(1)
	var watcher := BotInputSource.new(Lab.MEDIUM)
	watcher.begin(manager, 0)
	var changed := 0
	for tick: int in 900:
		var before: Array = [_race.karts[0].capture_state().to_array(), _race.karts[1].capture_state().to_array()]
		watcher.poll(manager.tick)
		var after: Array = [_race.karts[0].capture_state().to_array(), _race.karts[1].capture_state().to_array()]
		if before != after:
			changed += 1
		manager.step()
	assert_eq(changed, 0, "deciding never moves a kart")


func test_bots_draw_from_streams_of_their_own() -> void:
	var manager: RaceManager = await _bot_race(Lab.bots(4, Lab.MEDIUM), 11)
	manager.start_race(1)
	_race.run(10.0)
	var fresh: RaceManager = autofree(RaceManager.new())
	fresh.setup(11, Lab.bots(4, Lab.MEDIUM))
	var draws: Array[int] = []
	var expected: Array[int] = []
	for i: int in 20:
		draws.append(manager.roll_range(0, 1_000_000))
		expected.append(fresh.roll_range(0, 1_000_000))
	assert_eq(draws, expected, "10 s of bot driving drew nothing from the race's shared generator")
	assert_ne(manager.seed_for(0), manager.seed_for(1), "each bot its own stream")
	assert_eq(manager.seed_for(2), fresh.seed_for(2), "made from the race seed alone")


func test_levels_change_precision_and_reflexes_not_the_kart() -> void:
	var kart_settings: Array[String] = []
	for property: Dictionary in KartStats.new().get_property_list():
		kart_settings.append(String(property["name"]))
	for property: Dictionary in BotSkill.new().get_property_list():
		var name := String(property["name"])
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and name != "display_name":
			assert_false(name in kart_settings, "%s is not a kart setting" % name)
	var manager: RaceManager = await _bot_race(Lab.bots(3, Lab.HARD))
	manager.start_race(1)
	_race.run(20.0)
	var untouched := KartStats.new()
	for kart: Kart in _race.karts:
		for property: Dictionary in TuningStore.tunable_properties(untouched):
			var name: String = property["name"]
			assert_eq(kart.stats.get(name), untouched.get(name), "bots drive the stock kart: %s" % name)


func test_switching_lines_forgets_a_drift_meant_for_the_other_line() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM)]
	var manager: RaceManager = await _bot_race(slots)
	manager.start_race(1)
	var bot := manager.slots[0].input_source as BotInputSource
	bot._drift_turn = 6
	bot._drift_wanted = true
	bot._drift_press_ticks = 3
	bot._switch_line(1)
	assert_eq(bot.current_line(), RacingLine.lines_of(_race.track)[1], "now on the shortcut line")
	assert_eq(bot._drift_turn, -1, "the turn number meant the other line")
	assert_false(bot._drift_wanted)
	assert_eq(bot._drift_press_ticks, 0)
	# Even handed a turn number the line does not have, a drift just ends.
	bot._drift_turn = 99
	var state := _race.karts[0].capture_state()
	state.drift_direction = 1
	_race.karts[0].restore_state(state)
	assert_false(bot._keep_drifting(bot.current_line(), 0.0, 0.0, 0.0, 0.0, _race.karts[0].stats))


func test_bots_plan_again_when_the_kart_is_tuned() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM)]
	var manager: RaceManager = await _bot_race(slots)
	manager.start_race(1)
	_race.run(4.0)
	var bot := manager.slots[0].input_source as BotInputSource
	var before := bot._grip_speeds[0].duplicate()
	var kart := _race.karts[0]
	kart.stats.max_grip = 25.0
	kart.stats.brake_deceleration = 15.0
	kart.apply_stats()
	manager.step()
	var slower := 0
	for i: int in before.size():
		if bot._grip_speeds[0][i] < before[i] - 0.1:
			slower += 1
	assert_gt(slower, before.size() / 4, "less grip and weaker brakes: slower through turns, braking earlier")


func test_bots_of_one_level_share_their_speed_plans() -> void:
	var manager: RaceManager = await _bot_race(Lab.bots(8, Lab.MEDIUM))
	BotInputSource._plan_cache.clear()
	manager.start_race(1)
	var lines := RacingLine.lines_of(_race.track).size()
	assert_eq(BotInputSource._plan_cache.size(), lines * 2,
			"two plans (grip, drift) per line for the whole pack, not per bot")
	var first := manager.slots[0].input_source as BotInputSource
	var last := manager.slots[7].input_source as BotInputSource
	assert_eq(first._grip_speeds[0], last._grip_speeds[0])


## A bot alone on the jump straight, with a trap put on its line 40 m ahead
## of it (as far as it looks at full speed): true when it drives into it.
## It drives as precisely as it can, so that only `awareness` decides.
## `trap` lies there: the trap unless told otherwise.
func _drives_into_trap(awareness: float, trap: ItemDef = TRAP) -> bool:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.trap_awareness = awareness
	skill.line_wander = 0.0
	skill.turn_error = 0.0
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, _with_shortcut(skill, 0.0))]
	# Boxes that give nothing: the bot keeps its hands free.
	_race = Lab.build(self, slots, 5, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	while (manager.track_distance(0) < 120.0 or manager.track_distance(0) > 300.0) \
			and manager.tick < Simulation.ticks(30.0):
		manager.step()
	assert_lt(manager.tick, Simulation.ticks(30.0), "the bot reached the jump straight")
	var bot := manager.slots[0].input_source as BotInputSource
	var line := bot.current_line()
	var index := line.closest_index(_race.karts[0].state.transform.origin)
	var ahead := line.advance(index, 0.0, 40.0)
	var spot := line.point_at(int(ahead.x), ahead.y)
	manager.powers.add_hazard(trap.hazard(), trap, -1, spot, Vector3.FORWARD)
	var hits := [0]
	manager.powers.kart_hit.connect(func(_slot: int, _by: int) -> void: hits[0] += 1)
	_race.run(3.0)
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return hits[0] > 0


func test_a_bot_steers_round_a_trap_it_sees() -> void:
	assert_true(await _drives_into_trap(0.0), "unseen, the trap on its line catches it")
	assert_false(await _drives_into_trap(1.0), "seen, the bot goes round it")


func test_a_bot_steers_clear_of_a_bomb_it_sees() -> void:
	# A bomb lying there already, not about to go off by itself.
	var lying := BOMB.hazard().duplicate() as HazardEffect
	lying.throw_distance = 0.0
	lying.lifetime = 30.0
	var bomb := BOMB.duplicate() as ItemDef
	bomb.effects = [lying]
	assert_true(await _drives_into_trap(0.0, bomb), "unseen, the bomb on its line goes off under it")
	assert_false(await _drives_into_trap(1.0, bomb), "seen, the bot goes round it, out of its blast")


## Two bots driving off along the start straight, the second `gap` metres
## behind the first, both up to speed when kart `holder` gets `item`:
## seconds until it used it (INF: not within ITEM_HOLD_MAX and a bit). One
## bot alone with `gap` 0. Kart `shielded` (-1: none) is untouchable from
## then on.
func _seconds_to_use(item: ItemDef, gap: float, holder: int = 0, shielded: int = -1) -> float:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, skill)]
	if gap > 0.0:
		slots.append(PlayerSlot.bot(1, skill))
	# Boxes that give nothing: only the item given counts.
	_race = Lab.build(self, slots, 5, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	var path := _race.track.path
	var start := _race.track.definition.start_distance
	for i: int in slots.size():
		var frame := path.frame_at(start - gap * i)
		var kart := _race.karts[i]
		kart.place(Transform3D(frame.basis, frame.origin + Vector3.UP * kart.rest_height()))
		(slots[i].input_source as BotInputSource).begin(manager, i)
	_race.run(2.0)
	if shielded >= 0:
		manager.powers.fire(shielded, _shield(20.0))
	var items := manager.items
	items.held[holder] = item
	items.uses_left[holder] = item.uses
	items.ready_ticks[holder] = manager.tick
	var given := manager.tick
	var used := [-1]
	var book := func(slot: int, _item: ItemDef) -> void:
		if slot == holder and used[0] < 0:
			used[0] = manager.tick
	items.item_used.connect(book)
	var last := manager.tick + Simulation.ticks(BotInputSource.ITEM_HOLD_MAX + 1.0)
	while used[0] < 0 and manager.tick < last:
		manager.step()
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return INF if used[0] < 0 else (used[0] - given) * Simulation.DT


func test_a_bot_throws_its_bomb_at_karts_ahead_and_rolls_its_back_ball_at_one_behind() -> void:
	var bomb_ahead: float = await _seconds_to_use(BOMB, 12.0, 1)
	var bomb_alone: float = await _seconds_to_use(BOMB, 0.0)
	var ball_behind: float = await _seconds_to_use(BALL, 10.0, 0)
	var ball_alone: float = await _seconds_to_use(BALL, 0.0)
	gut.p("Bombe : lancée après %.1f s avec un kart devant, %.1f s seul ; boule arrière : %.1f s avec un kart derrière, %.1f s seul"
			% [bomb_ahead, bomb_alone, ball_behind, ball_alone])
	assert_lt(bomb_ahead, 2.0, "a kart 12 m ahead: the bomb goes over it soon")
	assert_lt(ball_behind, 2.0, "a kart 10 m behind: the ball goes back at it soon")
	for alone: float in [bomb_alone, ball_alone]:
		assert_between(alone, BotInputSource.ITEM_HOLD_MAX - 0.5, BotInputSource.ITEM_HOLD_MAX + 0.5,
				"nobody about: kept until it goes anyway")


## An item that makes its kart untouchable for `seconds`: hazards go
## through it, and the bots are told to use it when one comes.
func _shield(seconds: float) -> ItemDef:
	var levers := KartLevers.new()
	levers.untouchable = true
	var lever := LeverEffect.new()
	lever.levers = levers
	lever.duration = seconds
	var shield := ItemDef.new()
	shield.display_name = "Intouchable"
	shield.effects = [lever]
	shield.bot_moment = PowerDef.BotMoment.HAZARD_COMING
	shield.bot_wait_max = 30.0
	return shield


func test_a_bot_never_wastes_a_shot_on_a_kart_shielded_from_it() -> void:
	var open: float = await _seconds_to_use(PROJECTILE, 12.0, 1)
	var shielded: float = await _seconds_to_use(PROJECTILE, 12.0, 1, 0)
	gut.p("Projectile : tiré après %.1f s sur un kart devant, %.1f s quand ce kart est intouchable" % [open, shielded])
	assert_lt(open, 2.0, "a kart 12 m ahead in line: shot at soon")
	assert_gt(shielded, BotInputSource.ITEM_HOLD_MAX - 0.5, "untouchable: kept until it goes anyway")


## Two bots up the start straight, 15 m apart: the front one holds a power
## used when a hazard comes (an untouchable one, unless `shield` is null),
## the back one a projectile, given a moment later. Returns whether the
## front one was hit, and whether it used its power.
func _projectile_from_behind(shield: ItemDef) -> Dictionary:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	skill.item_aim = 3.0
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, skill), PlayerSlot.bot(1, skill)]
	_race = Lab.build(self, slots, 5, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	var path := _race.track.path
	var start := _race.track.definition.start_distance
	for i: int in 2:
		var frame := path.frame_at(start - 15.0 * i)
		var kart := _race.karts[i]
		kart.place(Transform3D(frame.basis, frame.origin + Vector3.UP * kart.rest_height()))
		(slots[i].input_source as BotInputSource).begin(manager, i)
	var items := manager.items
	if shield != null:
		items.held[0] = shield
		items.uses_left[0] = 1
		items.ready_ticks[0] = manager.tick
	_race.run(1.5)
	items.held[1] = PROJECTILE
	items.uses_left[1] = 1
	items.ready_ticks[1] = manager.tick
	var hit := [false]
	var used := [false]
	manager.powers.kart_hit.connect(func(slot: int, _by: int) -> void: hit[0] = hit[0] or slot == 0)
	items.item_used.connect(func(slot: int, _item: ItemDef) -> void: used[0] = used[0] or slot == 0)
	_race.run(4.0)
	var shot := items.held[1] == null
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"hit": hit[0], "used": used[0], "shot": shot}


func test_a_bot_holding_a_shield_uses_it_when_a_hazard_comes_at_it() -> void:
	var bare: Dictionary = await _projectile_from_behind(null)
	assert_true(bare["shot"] and bare["hit"], "without anything, the projectile from behind hits it")
	var shielded: Dictionary = await _projectile_from_behind(_shield(1.5))
	assert_true(shielded["shot"], "shot at all the same: it was not untouchable yet")
	assert_true(shielded["used"], "it saw the projectile coming and used its power")
	assert_false(shielded["hit"], "in time: the projectile went through it")


## One bot that never takes the shortcut by itself, given `item` at the
## start of a one-lap race: whether it went through the shortcut, and how
## far from it the bot was when it used the item (INF: never).
func _shortcut_with(item: ItemDef) -> Dictionary:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, _with_shortcut(Lab.MEDIUM, 0.0))]
	_race = Lab.build(self, slots, 5, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()
	var items := manager.items
	items.held[0] = item
	items.uses_left[0] = item.uses
	items.ready_ticks[0] = manager.tick
	var definition := _race.track.definition
	var path := _race.track.path
	var from := path.frame_at(definition.shortcut_from).origin
	var to := path.frame_at(definition.shortcut_to).origin
	var off := [INF]
	var book := func(_slot: int, _item: ItemDef) -> void:
		var at := _race.karts[0].global_position
		var flat := Vector3(at.x, 0.0, at.z)
		var closest := Geometry3D.get_closest_point_to_segment(flat, Vector3(from.x, 0.0, from.z),
				Vector3(to.x, 0.0, to.z))
		off[0] = minf(off[0], closest.distance_to(flat))
	items.item_used.connect(book)
	var through := false
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(60.0):
		manager.step()
		through = through or _near_shortcut_middle(_race.karts[0].global_position)
	var finished := manager.progress.has_finished(0)
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"through": through, "off": off[0], "finished": finished}


func test_a_bot_keeps_an_all_terrain_turbo_for_the_shortcut_and_takes_it_for_it() -> void:
	var plain: Dictionary = await _shortcut_with(preload("res://items/objets/turbo.tres"))
	var all_terrain: Dictionary = await _shortcut_with(preload("res://items/objets/turbo_tout_terrain.tres"))
	gut.p("Bot qui ne prend jamais le raccourci : turbo utilisé à %.0f m du raccourci, turbo tout-terrain à %.0f m"
			% [plain["off"], all_terrain["off"]])
	assert_true(plain["finished"] and all_terrain["finished"], "laps done")
	assert_false(plain["through"], "with a turbo: the road, as its level wants")
	assert_gt(plain["off"], 20.0, "and the turbo goes on the road")
	assert_true(all_terrain["through"], "with an all-terrain turbo in hand: the shortcut")
	assert_lt(all_terrain["off"], 12.0, "where it goes, as it turns into the sand (not on the sand across the road)")


func test_with_no_rough_ground_left_before_the_finish_a_bot_uses_its_all_terrain_turbo_as_a_turbo() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, _with_shortcut(Lab.MEDIUM, 0.0))]
	_race = Lab.build(self, slots, 5, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	# Past the sand across the road and the fork of the shortcut, last lap.
	while manager.tick < Simulation.ticks(40.0) and (manager.phase == RaceManager.Phase.COUNTDOWN
			or manager.track_distance(0) < 470.0 or manager.track_distance(0) > 520.0):
		manager.step()
	var items := manager.items
	var item: ItemDef = preload("res://items/objets/turbo_tout_terrain.tres")
	items.held[0] = item
	items.uses_left[0] = 1
	items.ready_ticks[0] = manager.tick
	var used := [false]
	items.item_used.connect(func(_slot: int, _item: ItemDef) -> void: used[0] = true)
	_race.run(30.0)
	assert_true(manager.progress.has_finished(0), "lap done")
	assert_true(used[0], "nothing left off the road before the finish: it went like a turbo")


## The family each bot got from the first row of boxes (boxes of colour,
## or mystery boxes), driving from the start line, alone or as a pair 8 m
## apart (front bot first); -1 for none.
func _families_from_first_row(race_seed: int, pair: bool, colours: bool = true) -> Array[int]:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM)]
	if pair:
		slots.append(PlayerSlot.bot(1, Lab.MEDIUM))
	_race = Lab.build(self, slots, race_seed, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR if colours else RaceItems.FamilyChoice.BY_PLACE
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	var path := _race.track.path
	var start := _race.track.definition.start_distance
	for i: int in slots.size():
		var frame := path.frame_at(start - 8.0 * i)
		var kart := _race.karts[i]
		kart.place(Transform3D(frame.basis, frame.origin + Vector3.UP * kart.rest_height()))
		(slots[i].input_source as BotInputSource).begin(manager, i)
	var families: Array[int] = []
	families.resize(slots.size())
	families.fill(-1)
	var book := func(slot: int, _box: int) -> void:
		if families[slot] < 0:
			families[slot] = manager.items.held[slot].family
	manager.items.box_taken.connect(book)
	var last := manager.tick + Simulation.ticks(8.0)
	while families.has(-1) and manager.tick < last:
		manager.step()
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return families


func test_with_colours_bots_go_for_the_box_their_situation_calls_for() -> void:
	var alone := [0, 0, 0]
	var front := [0, 0, 0]
	var behind := [0, 0, 0]
	var missed := [0]
	var runs := 10
	for race_seed: int in range(1, runs + 1):
		var got: Array[int] = await _families_from_first_row(race_seed, false)
		var pair: Array[int] = await _families_from_first_row(race_seed, true)
		for k: int in 3:
			var family: int = [got[0], pair[0], pair[1]][k]
			if family < 0:
				missed[0] += 1
			else:
				var counts: Array = [alone, front, behind][k]
				counts[family] += 1
	gut.p("Familles (attaque, défense, turbo) sur %d départs : seul %s, devant %s, derrière %s, sans boîte %d"
			% [runs, alone, front, behind, missed[0]])
	assert_eq(missed[0], 0, "every bot took a box")
	assert_gte(alone[ItemDef.Family.BOOST], 7, "alone: a boost, mostly")
	assert_gte(front[ItemDef.Family.DEFENCE], 7, "followed close: defence, mostly")
	assert_gte(behind[ItemDef.Family.ATTACK], 6, "right behind a kart: attack, mostly")


func test_with_mystery_boxes_a_bot_right_behind_another_goes_for_another_box() -> void:
	var both := 0
	var runs := 10
	for race_seed: int in range(1, runs + 1):
		var got: Array[int] = await _families_from_first_row(race_seed, true, false)
		if not got.has(-1):
			both += 1
	gut.p("Boîtes mystère, deux bots à 8 m l'un de l'autre : tous deux servis %d fois sur %d" % [both, runs])
	assert_eq(both, runs, "the one behind does not drive into the box the other just took")
