extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const FANTOME: CharacterDef = preload("res://abilities/personnages/fantome.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const FRAGILE: ItemDef = preload("res://items/objets/fragile.tres")
const DURATION_TICKS: int = 300


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _drivers: Array[Driver] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


func _start(ghost_is_bot: bool = false) -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 3:
		var driver := Driver.new()
		_drivers.append(driver)
		if i == 1 and ghost_is_bot:
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver))
		else:
			slots.append(PlayerSlot.local_human(i, i + 1, driver))
	slots[1].character = FANTOME
	_race = Lab.build(self, slots, 3, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick + 1
	_put(0, 25.0)
	_put(1, 35.0)
	_put(2, 45.0)


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0) -> void:
	var kart := _race.karts[index]
	var frame := _race.track.path.frame_at(along)
	kart.place(frame.translated_local(Vector3(across, kart.rest_height(), 0.0)))
	var state := kart.capture_state()
	state.velocity = -frame.basis.z * speed
	kart.restore_state(state)
	var manager := _race.manager
	manager._positions[index] = state.transform.origin
	manager._track_distances[index] = along
	manager._track_routes[index] = 0


func _activate() -> void:
	_race.manager.abilities.gauges[1] = 1.0
	_drivers[1].input.use_ability = true
	_race.manager.step()
	_drivers[1].input.use_ability = false


func _step(ticks: int) -> void:
	for i: int in ticks:
		_race.manager.step()


func test_ulti_button_empties_the_gauge_and_protects_for_five_seconds() -> void:
	await _start()
	var manager := _race.manager
	var powers := manager.powers
	_activate()
	assert_eq(manager.abilities.gauges[1], 0.0)
	assert_true(manager.abilities.is_acting(1))
	assert_eq(InvisibilityEffect.on_kart(_race.karts[1]).ticks_left, DURATION_TICKS - 1)
	_step(DURATION_TICKS - 2)
	assert_eq(InvisibilityEffect.on_kart(_race.karts[1]).ticks_left, 1)
	# A trap already under the kart still passes on the final protected tick.
	var trap := SEMEUR.ulti.hazard()
	var target := _race.karts[1]
	var shot := powers.add_hazard(trap, SEMEUR.ulti, 0, target.position, -target.basis.z)
	assert_not_null(shot)
	_step(1)
	assert_false(powers.is_invisible(1))
	assert_false(target.is_spinning())
	assert_has(powers.hazards, shot)
	_step(1)
	assert_true(target.is_spinning(), "now the trap can strike")


func test_invisible_karts_leave_item_boxes_for_others() -> void:
	for ghost_is_bot: bool in [false, true]:
		await _start(ghost_is_bot)
		var manager := _race.manager
		var items := manager.items
		var ghost := _race.karts[1]
		_activate()
		var pose := ghost.capture_state()
		pose.transform.origin = items.box_positions[0]
		ghost.restore_state(pose)
		watch_signals(items)
		items._take_boxes(manager.tick)
		assert_null(items.held[1])
		assert_true(items.is_box_there(0))
		assert_signal_not_emitted(items, "box_taken")
		manager.powers.end_effect(1, InvisibilityEffect.on_kart(ghost))
		items._take_boxes(manager.tick)
		assert_signal_emitted_with_parameters(items, "box_taken", [1, 0])
		assert_not_null(items.held[1])
		after_each()


func test_strike_passes_for_a_shot_a_mark_and_another_ulti() -> void:
	await _start()
	_activate()
	var powers := _race.manager.powers
	var hits: Array[int] = []
	powers.kart_hit.connect(func(victim: int, _by: int) -> void: hits.append(victim))
	for power: PowerDef in [PROJECTILE, FRAGILE, SEMEUR.ulti]:
		var effect := power.hazard() as PowerEffect if power.hazard() != null else power.effects[0]
		var strike := RacePowers.Strike.new(0, power, effect)
		assert_eq(powers.strike(1, strike), RacePowers.Outcome.PASSED, power.display_name)
	assert_true(hits.is_empty())
	assert_null(FragileEffect.on_kart(_race.karts[1]))
	assert_false(_race.karts[1].is_spinning())


func test_invisibility_spares_its_kart_from_the_seeker_without_redirecting_it() -> void:
	await _start()
	_put(0, 205.0)
	_put(1, 215.0)
	_put(2, 225.0)
	_step(1)
	var powers := _race.manager.powers
	var seeker := SEEKER.hazard() as SeekerEffect
	assert_eq(seeker.target_ahead(_race.manager, 0), 1)
	powers.fire(0, SEEKER)
	assert_eq(powers.hazards.size(), 1)
	if powers.hazards.is_empty():
		return
	assert_eq(powers.hazards[0].target_index, 1)
	_activate()
	_step(30)
	assert_true(powers.hazards.is_empty())
	assert_false(_race.karts[1].is_spinning())
	powers.fire(0, SEEKER)
	assert_eq(powers.hazards.size(), 1)
	if not powers.hazards.is_empty():
		assert_eq(powers.hazards[0].target_index, 1)
	_step(30)
	assert_false(_race.karts[1].is_spinning())
	assert_false(_race.karts[2].is_spinning())


func test_rolling_projectile_goes_through_the_invisible_kart_and_hits_the_next() -> void:
	await _start()
	_activate()
	var powers := _race.manager.powers
	var hits: Array[int] = []
	powers.kart_hit.connect(func(victim: int, _by: int) -> void: hits.append(victim))
	powers.fire(0, PROJECTILE)
	_step(40)
	assert_eq(hits, [2] as Array[int])
	assert_false(_race.karts[1].is_spinning())


func test_kart_can_cross_the_invisible_kart_without_pushing_or_being_pushed() -> void:
	await _start()
	_put(2, 70.0)
	_put(0, 30.0, 0.0, 19.0)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	_activate()
	var manager := _race.manager
	var hidden_position := _race.karts[1].position
	var contacts := 0
	for i: int in 32:
		manager.step()
		contacts += manager.contacts
	assert_eq(contacts, 0)
	assert_almost_eq(_race.karts[1].position.distance_to(hidden_position), 0.0, 0.05)
	assert_gt(manager.track_distance(0), manager.track_distance(1) + 3.0)
	assert_gt(_race.karts[0].get_forward_speed(), 19.0)


func test_overlap_on_return_uses_the_normal_bounded_separation() -> void:
	await _start()
	_activate()
	_step(DURATION_TICKS - 2)
	_put(0, 35.0, 0.15)
	var manager := _race.manager
	_step(1)
	assert_eq(manager.contacts, 0, "the last invisible tick")
	var before := _race.karts[1].position.distance_to(_race.karts[0].position)
	_step(1)
	assert_eq(manager.contacts, 1)
	var after := _race.karts[1].position.distance_to(_race.karts[0].position)
	assert_gt(after, before + 0.1)
	assert_lte(after - before, KartContacts.MAX_SHIFT * 2.0 + 0.001)
	_step(12)
	assert_eq(manager.contacts, 0, "the karts have separated")


func test_a_bot_neither_aims_at_nor_steers_around_an_invisible_kart() -> void:
	await _start()
	var manager := _race.manager
	var bot := BotInputSource.new(Lab.MEDIUM)
	_put(0, 30.0, 0.0, 19.0)
	_put(1, 35.0)
	_put(2, 100.0)
	bot.begin(manager, 0)
	assert_true(bot._kart_in_line(PROJECTILE, 1.0))
	bot.poll(manager.tick)
	assert_gt(absf(bot._passing), 0.0)
	_activate()
	bot.begin(manager, 0)
	assert_false(bot._kart_in_line(PROJECTILE, 1.0))
	bot.poll(manager.tick)
	assert_eq(bot._passing, 0.0)


func test_a_bot_saves_its_full_gauge_then_uses_it_when_a_shot_approaches() -> void:
	await _start()
	var manager := _race.manager
	_put(0, 20.0)
	_put(2, 100.0)
	var bot := BotInputSource.new(Lab.MEDIUM)
	bot.begin(manager, 1)
	manager.abilities.gauges[1] = 1.0
	assert_false(bot._use_ulti(manager.tick))
	manager.tick += Simulation.ticks(1.3)
	assert_false(bot._use_ulti(manager.tick), "alone and unthreatened")
	manager.powers.fire(0, PROJECTILE)
	assert_true(bot._use_ulti(manager.tick), "projectile less than a second away")
	var inputs: Array[KartInput] = [KartInput.new(), KartInput.new(), KartInput.new()]
	inputs[1].use_ability = true
	manager.abilities.use(inputs)
	assert_true(manager.powers.is_invisible(1))


func _record(replay: Array = []) -> Dictionary:
	var slots := Lab.bots(4, Lab.MEDIUM)
	slots[3].character = FANTOME
	for i: int in replay.size():
		var frames: Array[KartInput] = []
		frames.assign(replay[i])
		slots[i].input_source = ReplayInputSource.new(frames)
	var rules := Lab.ITEMS.duplicate() as ItemRules
	rules.gauge = GaugeRules.new()
	rules.gauge.per_second = 0.18
	_race = Lab.build(self, slots, 7, rules)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	var frames_by_kart: Array = [[], [], [], []]
	var ticks_hidden: Array[int] = []
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(60.0):
		manager.step()
		var state: Array = [manager.progress.places, manager.abilities.gauges]
		for i: int in slots.size():
			(frames_by_kart[i] as Array).append(manager.get_input(i).copy())
			state.append(_race.karts[i].capture_state().to_array())
		digest.update(var_to_bytes(state))
		if manager.powers.is_invisible(3):
			ticks_hidden.append(manager.tick)
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"finished": finished, "states": digest.finish(), "hidden": ticks_hidden, "inputs": frames_by_kart}


func test_full_race_with_invisibility_is_repeatable_and_replays_identically() -> void:
	var first: Dictionary = await _record()
	assert_true(first.finished)
	assert_gt((first.hidden as Array).size(), 0)
	var second: Dictionary = await _record()
	assert_true(second.finished)
	assert_eq(second.hidden, first.hidden)
	assert_eq(second.states, first.states)
	var replay: Dictionary = await _record(first.inputs)
	assert_true(replay.finished)
	assert_eq(replay.hidden, first.hidden)
	assert_eq(replay.states, first.states)
