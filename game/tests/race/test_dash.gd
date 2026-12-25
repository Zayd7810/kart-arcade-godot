extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const DASH: ItemDef = preload("res://items/objets/dash.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/esquive.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const STRAIGHT: float = 34.0


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _driver := Driver.new()


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(bot: BotSkill = null) -> void:
	_driver.input = KartInput.new()
	var player := PlayerSlot.local_human(0, 1, _driver) if bot == null else PlayerSlot.bot(0, bot)
	var slots: Array[PlayerSlot] = [player, PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new())]
	_race = Lab.build(self, slots, 31, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	_put(0, STRAIGHT)
	_put(1, 10.0)
	if bot != null:
		player.input_source.begin(manager, 0)
	manager.step()


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0, lift: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along)
	var kart := _race.karts[index]
	var origin := frame.origin + frame.basis.x * across + frame.basis.y * (kart.rest_height() + lift)
	kart.place(Transform3D(frame.basis, origin))
	var state := kart.capture_state()
	state.velocity = -frame.basis.z * speed
	kart.restore_state(state)


func _steps(ticks: int) -> void:
	for i: int in ticks:
		_race.manager.step()


func _give_dash() -> void:
	var items := _race.manager.items
	items.held[0] = DASH
	items.uses_left[0] = 1
	items.ready_ticks[0] = _race.manager.tick


func _offset() -> float:
	var manager := _race.manager
	return _race.track.path.lateral_offset(_race.karts[0].state.transform.origin,
			manager.track_distance(0), manager.track_route(0))


func test_dash_is_a_defence_with_one_version_in_an_optional_deck() -> void:
	assert_true(DECK.is_valid())
	assert_same(DECK.defence, DASH)
	assert_eq(DASH.family, ItemDef.Family.DEFENCE)
	assert_eq(DASH.bot_moment, PowerDef.BotMoment.DODGE_HAZARD)
	assert_eq(DASH.uses, 1)
	assert_null(DASH.strong_version)
	assert_false(Lab.ITEMS.items.has(DASH))
	assert_false(Lab.COMPETITION.items.has(DASH))
	assert_false(Lab.ITEMS.decks.has(DECK))
	assert_false(Lab.COMPETITION.decks.has(DECK))
	var rules := ItemRules.new()
	rules.items = DECK.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(DASH.family, 0.0, 0.0, 1, 0.0, DECK), DASH)
	assert_same(rules.draw(DASH.family, 0.0, 0.0, 8, 10.0, DECK), DASH, "still the same at maximum help")
	assert_eq(RaceAudio.power_sound(DASH), &"dash")


func test_step_follows_the_first_steer_for_twelve_ticks_and_does_not_boost() -> void:
	await _start()
	# Compare with the same moving kart and steering, including the turn
	# back the tick after the button press.
	var results: Array[Vector3] = []
	var speeds: Array[float] = []
	for use_dash: bool in [false, true]:
		_put(0, STRAIGHT, 0.0, 18.0)
		if use_dash:
			_give_dash()
		_driver.input = KartInput.create(0.0, 0.0, -1.0, false, use_dash)
		_steps(1)
		var kart := _race.karts[0]
		if use_dash:
			assert_eq(kart.state.effects[0].ticks_left, 11)
			assert_eq(kart.state.effects[0].count, -1)
			assert_false(_race.manager.powers.is_protected(0))
		_driver.input = KartInput.create(0.0, 0.0, 1.0)
		_steps(10)
		if use_dash:
			assert_eq(kart.state.effects[0].ticks_left, 1)
		_steps(1)
		assert_true(kart.state.effects.is_empty())
		results.append(kart.state.transform.origin)
		speeds.append(kart.get_forward_speed())
	assert_almost_eq(results[1].x - results[0].x, -4.0, 0.03)
	assert_almost_eq(results[1].z, results[0].z, 0.03)
	assert_almost_eq(speeds[1], speeds[0], 0.03)


func test_neutral_moves_right_at_centre_and_toward_the_centre_at_the_edge() -> void:
	await _start()
	for across: float in [0.0, 6.0]:
		_put(0, STRAIGHT, across)
		_give_dash()
		_driver.input.use_item = true
		_steps(1)
		_driver.input.use_item = false
		_steps(20)
		var expected := 4.0 if across == 0.0 else across - 4.0
		assert_almost_eq(_offset(), expected, 0.03)


func test_outward_dash_stops_at_the_road_edge_on_either_side() -> void:
	await _start()
	var road_half := _race.track.definition.road_width * 0.5
	var kart := _race.karts[0]
	var chassis_half := kart.stats.chassis_size.x * 0.5
	for side: float in [-1.0, 1.0]:
		var start := road_half - chassis_half - 0.55
		_put(0, STRAIGHT, start * side)
		_give_dash()
		_driver.input = KartInput.create(0.0, 0.0, side, false, true)
		_steps(1)
		_driver.input = KartInput.new()
		for tick: int in 20:
			_steps(1)
			assert_lt(absf(_offset()) + chassis_half, road_half, "chassis within road")
		assert_almost_eq(absf(_offset()) - start, 0.4, 0.015, "shortened near the edge")


func test_dash_cannot_move_a_kart_in_the_air() -> void:
	await _start()
	_put(0, STRAIGHT, 0.0, 10.0, 3.0)
	_give_dash()
	_driver.input.use_item = true
	_steps(12)
	assert_false(_race.karts[0].is_grounded())
	assert_almost_eq(_offset(), 0.0, 0.015)


func test_a_real_projectile_hits_without_the_dash_and_misses_with_it() -> void:
	await _start()
	for dodge: bool in [false, true]:
		_put(0, STRAIGHT)
		_put(1, STRAIGHT - 12.5)
		_steps(1)
		_race.manager.powers.fire(1, PROJECTILE)
		if dodge:
			_give_dash()
		_driver.input.use_item = dodge
		_steps(24)
		assert_eq(_race.karts[0].is_spinning(), not dodge, "same shot and timing")
		assert_eq(_race.manager.powers.hazards.size(), int(dodge), "the missed shot keeps going")


func test_a_bot_saves_the_dash_and_uses_it_against_a_shot() -> void:
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	await _start(skill)
	_give_dash()
	var used_ticks: Array[int] = []
	var manager := _race.manager
	manager.items.item_used.connect(func(index: int, item: ItemDef) -> void:
		if index == 0 and item == DASH:
			used_ticks.append(manager.tick))
	_steps(Simulation.ticks(DASH.bot_wait_max + 1.0))
	assert_same(manager.items.usable_item(0), DASH, "no blind use when the wait would normally end")
	assert_true(used_ticks.is_empty())
	_put(0, STRAIGHT, 0.0, 16.0)
	_put(1, STRAIGHT - 15.0, -0.4)
	_steps(1)
	manager.powers.fire(1, PROJECTILE)
	_steps(30)
	assert_eq(used_ticks.size(), 1, "the approaching shot prompted one press")
	assert_gt(_offset(), 0.9, "toward the side away from the shot")
	assert_false(_race.karts[0].is_spinning())


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = DECK.items()
	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots.size():
		slots[i].deck = DECK
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	# This seed produces real dodges with both forward and rear shots enabled.
	var race := Lab.build(self, slots, 11, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(2)
	var used := [0]
	manager.items.item_used.connect(func(_index: int, item: ItemDef) -> void:
		if item == DASH:
			used[0] += 1)
	var inputs: Array = [[], [], [], [], [], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var dashing_ticks := 0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(125.0):
		manager.step()
		var tick_data: Array = [manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			(inputs[i] as Array).append(manager.get_input(i).copy())
			var kart := race.karts[i]
			tick_data.append(kart.state.to_array())
			var item := manager.items.held[i]
			tick_data.append(item.display_name if item != null else "")
			for running: RunningEffect in kart.state.effects:
				if running.power == DASH and running.count != 0:
					dashing_ticks += 1
		for hazard: RacePowers.Hazard in manager.powers.hazards:
			tick_data.append([hazard.id, hazard.position, hazard.end_tick])
		hashes.update(var_to_bytes(tick_data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "used": used[0],
		"finished": finished, "dashing_ticks": dashing_ticks}


func test_a_full_race_with_dash_is_identical_with_the_same_seed_and_replayed() -> void:
	var first: Dictionary = await _record()
	gut.p("Dash utilisés : %d, ticks en cours : %d" % [first["used"], first["dashing_ticks"]])
	assert_true(first["finished"])
	assert_gt(int(first["used"]), 0)
	assert_gt(int(first["dashing_ticks"]), 0)
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["hash"], first["hash"], "same seed")
	assert_eq(replay["hash"], first["hash"], "recorded inputs")
