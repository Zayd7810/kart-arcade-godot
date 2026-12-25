extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const BASE: ItemDef = preload("res://items/objets/inversion.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/marques_inversion.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SOIN: ItemDef = preload("res://items/objets/soin.tres")
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
const TICKS: int = 180

class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input


var _race: Lab.Race
var _drivers: Array[Driver] = []
var _hits: Array[Vector2i] = []
var _stopped: Array[Vector2i] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(bot_slot: int = -1, skill: BotSkill = Lab.MEDIUM) -> void:
	var slots: Array[PlayerSlot] = []
	_drivers.clear()
	_hits.clear()
	_stopped.clear()
	for i: int in 3:
		var driver := Driver.new()
		_drivers.append(driver)
		slots.append(PlayerSlot.bot(i, skill) if i == bot_slot else PlayerSlot.local_human(i, i + 1, driver))
	_race = Lab.build(self, slots, 31, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	manager.powers.kart_hit.connect(func(victim: int, by: int) -> void: _hits.append(Vector2i(victim, by)))
	manager.powers.strike_stopped.connect(func(victim: int, by: int) -> void: _stopped.append(Vector2i(victim, by)))
	for i: int in 3:
		_put(i, 20.0 + 12.0 * i)
		manager.progress.places[i] = 3 - i


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0) -> void:
	var kart := _race.karts[index]
	var frame := _race.track.path.frame_at(along)
	var state := kart.capture_state()
	state.transform = frame.translated_local(Vector3(across, kart.rest_height(), 0.0))
	state.velocity = -frame.basis.z * speed
	state.grounded = true
	kart.restore_state(state)
	_race.manager._positions[index] = state.transform.origin
	_race.manager._track_distances[index] = fposmod(along, _race.track.path.total_length)


func _give(item: ItemDef = BASE) -> void:
	var manager := _race.manager
	manager.items.held[0] = item
	manager.items.uses_left[0] = 1
	manager.items.ready_ticks[0] = manager.tick


func _mark(index: int) -> RunningEffect:
	return InversionEffect.on_kart(_race.karts[index])


func test_an_item_shot_marks_only_the_kart_just_ahead() -> void:
	await _start()
	_give()
	_drivers[0].input.use_item = true
	_race.manager.step()
	assert_null(_race.manager.items.held[0])
	assert_eq(_hits, [Vector2i(1, 0)])
	assert_null(_mark(0))
	assert_not_null(_mark(1))
	assert_eq(_mark(1).ticks_left, TICKS - 1)
	assert_null(_mark(2))
	assert_false(_race.karts[1].is_spinning())


func test_shield_and_untouchability_block_the_mark() -> void:
	await _start()
	var powers := _race.manager.powers
	powers.fire(1, SHIELD)
	powers.fire(0, BASE)
	assert_eq(_stopped, [Vector2i(1, 0)])
	assert_false(powers.is_protected(1))
	assert_null(_mark(1))
	powers.fire(1, STAR)
	powers.fire(0, BASE)
	assert_null(_mark(1))
	assert_true(_hits.is_empty())


func test_the_human_command_is_inverted_for_180_ticks_and_recorded_before_inversion() -> void:
	await _start()
	var manager := _race.manager
	var raw := KartInput.create(0.4, 0.6, 0.8, true, true, true)
	_drivers[1].input = raw
	_give()
	_drivers[0].input.use_item = true
	var expected := KartInput.create(0.4, 0.6, -0.8, true, true, true)
	var inverted_ticks := 0
	var raw_ticks := 0
	for i: int in TICKS:
		manager.step()
		if i == 0:
			assert_lt(_race.karts[1].state.steer, 0.0, "the kart actually reads left on the shot's tick")
		inverted_ticks += int(manager._driving_inputs[1].equals(expected))
		raw_ticks += int(manager.get_input(1).equals(KartInput.create(0.4, 0.6, 0.8, true, true, true)))
	assert_eq(inverted_ticks, TICKS, "only steering changes, including on the last tick")
	assert_eq(raw_ticks, TICKS, "the source input is untouched and recorded before inversion")
	assert_null(_mark(1))
	manager.step()
	assert_true(manager._driving_inputs[1].equals(raw), "the next tick uses normal steering")
	for i: int in 20:
		manager.step()
	assert_gt(_race.karts[1].state.steer, 0.0)


func test_a_new_drift_starts_opposite_and_a_running_drift_keeps_its_side() -> void:
	await _start()
	var manager := _race.manager
	_put(1, 32.0, 0.0, 16.0)
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.8, true)
	manager.powers.fire(0, BASE)
	manager.step()
	assert_eq(_race.karts[1].state.drift_direction, -1, "the new drift starts left")
	_drivers[1].input.steer = -0.8
	manager.step()
	assert_eq(_race.karts[1].state.drift_direction, -1, "inverted countersteer does not flip an ongoing drift")
	_drivers[1].input.drift = false
	manager.step()
	assert_eq(_race.karts[1].state.drift_direction, 0, "releasing drift still ends it")


func test_the_mark_survives_respawn_but_never_inverts_an_autopilot() -> void:
	await _start()
	var manager := _race.manager
	manager.powers.fire(0, BASE)
	manager.step()
	manager._respawn_at(1, 32.0)
	assert_not_null(_mark(1))
	assert_eq(_mark(1).ticks_left, TICKS - 1)
	manager.powers.fire(1, ROCKET)
	manager.step()
	assert_true(manager.powers.is_taken_over(1))
	assert_true(manager._driving_inputs[1].equals(manager.get_input(1)))
	manager.powers.kart_finished(1)
	assert_null(_mark(1))


func test_reaches_common_target_anywhere_and_resets_timer_on_rehit() -> void:
	await _start()
	var powers := _race.manager.powers
	assert_null(BASE.strong_version, "single form only")
	assert_false(BASE.has_strong_form)
	# Far target ahead (> 200 m) without cone alignment is still hit.
	_put(1, 240.0, 4.0)
	assert_true(powers.can_fire(0, BASE))
	powers.fire(0, BASE)
	var mark := _mark(1)
	assert_not_null(mark)
	assert_same(mark.power, BASE)
	assert_eq(mark.ticks_left, TICKS)
	# Advance part of duration, then hit again: resets 3 s timer & never refused.
	for i: int in 60:
		_race.manager.step()
	assert_lt(mark.ticks_left, TICKS - 50)
	_race.manager.progress.places = PackedInt32Array([3, 2, 1])
	assert_true(powers.can_fire(0, BASE), "never refused even when target is already inverted")
	powers.fire(0, BASE)
	assert_eq(_mark(1).ticks_left, TICKS, "re-hit resets 3 s timer")
	# Soin blocks Inversion while active.
	powers.fire(2, SOIN)
	_race.manager.progress.places = PackedInt32Array([3, 1, 2])
	powers.fire(0, BASE)
	assert_null(_mark(2), "Soin blocks Inversion")
	# In 1st place: hits closest kart behind at any distance.
	_race.manager.progress.places = PackedInt32Array([1, 2, 3])
	_put(0, 320.0)
	_put(1, 40.0)
	assert_true(powers.can_fire(0, BASE))
	powers.fire(0, BASE)
	assert_eq(_mark(1).ticks_left, TICKS)


func test_marques_contains_inversion_single_form_and_always_draws_it() -> void:
	assert_true(DECK.is_valid())
	assert_eq(DECK.attack.display_name, "Patate chaude")
	assert_same(DECK.free, BASE)
	assert_null(BASE.strong_version)
	assert_eq(BASE.family, ItemDef.Family.ATTACK)
	assert_eq(RaceAudio.power_sound(BASE), &"inversion")
	for preset: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_false(preset.items.has(BASE))
		assert_false(preset.decks.has(DECK))
	var rules := ItemRules.new()
	rules.items = DECK.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(BASE.family, 0.99, 0.0, 1, 8.0, DECK), BASE)
	assert_same(rules.draw(BASE.family, 0.99, 0.0, 8, 8.0, DECK), BASE)


func test_bot_waits_for_an_unprotected_kart_then_shoots_without_cone() -> void:
	await _start(0)
	var manager := _race.manager
	_give()
	_put(0, 20.0)
	_put(1, 200.0, 5.0)
	manager.progress = Lab.FixedStandings.new(manager.checkpoints, 1, 3, manager.go_tick)
	manager.progress.places = PackedInt32Array([3, 2, 1])
	manager.powers.fire(1, SHIELD)
	for i: int in 10:
		manager.step()
	assert_same(manager.items.held[0], BASE, "waits while shielded")
	_race.karts[1].state.effects.clear()
	for i: int in 20:
		manager.step()
	assert_null(manager.items.held[0], "fires cleanly without cone at long distance")
	assert_eq(_hits, [Vector2i(1, 0)])


func test_an_easy_bot_compensates_and_stays_on_the_road_in_a_bend() -> void:
	await _start(1, Lab.EASY)
	var manager := _race.manager
	var entry := _race.track.path.segment_range(11).x - 9.0
	_put(0, entry - 10.0)
	_put(1, entry, 0.0, 13.0)
	_put(2, 76.0)
	manager.powers.fire(0, BASE)
	assert_not_null(_mark(1), "the bot was shot at the entry to the hairpin")
	var moved_ahead := 0.0
	var widest := 0.0
	var compensated := 0
	var respawns: Array[int] = []
	manager.kart_respawned.connect(func(index: int) -> void: respawns.append(index))
	for i: int in TICKS:
		manager.step()
		var along := manager.track_distance(1)
		var frame := _race.track.path.frame_at(along, manager.track_route(1))
		var across := (_race.karts[1].state.transform.origin - frame.origin).dot(frame.basis.x)
		widest = maxf(widest, absf(across))
		moved_ahead = maxf(moved_ahead, along - entry)
		if absf(manager.get_input(1).steer) > 0.1:
			compensated += 1
	assert_gt(compensated, 60, "the bot had to steer during the mark")
	assert_gt(moved_ahead, 28.0, "it goes around the bend")
	assert_lt(widest, _race.track.definition.road_width * 0.5)
	assert_false(respawns.has(1))
	assert_null(_mark(1))


func test_only_the_marked_view_shows_the_timer_and_the_world_shows_the_sign() -> void:
	await _start()
	var manager := _race.manager
	var views: Array[PlayerView] = []
	for i: int in 2:
		var view := PlayerView.new()
		view.slot_index = i
		view.race_manager = manager
		view.kart = _race.karts[i]
		view.area = PlayerView.layout(2)[i]
		_race.world.add_child(view)
		views.append(view)
	var signs := InversionsView.new()
	signs.race_manager = manager
	_race.world.add_child(signs)
	manager.powers.fire(0, BASE)
	for view: PlayerView in views:
		view.race_hud._process(0.0)
	signs._process(0.0)
	assert_false(views[0].race_hud._inversion.visible)
	assert_true(views[1].race_hud._inversion.visible)
	assert_eq(views[1].race_hud._inversion.text, "Direction inversée  ·  3,0 s")
	assert_same(views[1].race_hud.get_viewport(), views[1].viewport)
	assert_eq(signs._signs.size(), 1)
	assert_eq(signs._signs[_race.karts[1]].billboard, BaseMaterial3D.BILLBOARD_ENABLED)
	for i: int in 42:
		manager.step()
	views[1].race_hud._process(0.0)
	assert_eq(views[1].race_hud._inversion.text, "Direction inversée  ·  2,3 s")
	for i: int in TICKS - 42:
		manager.step()
	views[1].race_hud._process(0.0)
	signs._process(0.0)
	assert_false(views[1].race_hud._inversion.visible)
	assert_true(signs._signs.is_empty())


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = [BASE]
	rules.strong_chance = 1.0
	var slots := Lab.bots(8, Lab.MEDIUM)
	var inputs: Array[Array] = []
	for i: int in slots.size():
		slots[i].deck = DECK
		inputs.append([])
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(1)
	var hits: Array[Vector3i] = []
	manager.powers.kart_hit.connect(
			func(victim: int, by: int) -> void: hits.append(Vector3i(manager.tick, victim, by)))
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var inverted_ticks := 0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(80.0):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			var raw := manager.get_input(i)
			inputs[i].append(raw.copy())
			if manager.phase == RaceManager.Phase.RACING and manager._driving_inputs[i].steer != raw.steer:
				inverted_ticks += 1
			data.append(race.karts[i].state.to_array())
			var held := manager.items.held[i]
			data.append(held.resource_path if held != null else "")
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "hits": hits, "inverted": inverted_ticks, "finished": finished}


func test_a_race_with_inversion_is_identical_with_the_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	var hits: Array = first["hits"]
	gut.p("Touches d'Inversion = %d, commandes inversées = %d ticks" % [hits.size(), first["inverted"]])
	assert_gt(hits.size(), 0)
	assert_gt(first["inverted"] as int, 0)
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	for result: Dictionary in [again, replay]:
		assert_true(result["finished"])
		assert_eq(result["hits"], hits)
		assert_eq(result["inverted"], first["inverted"])
		assert_eq(result["hash"], first["hash"])
