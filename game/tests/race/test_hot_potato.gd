extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const BASE: ItemDef = preload("res://items/objets/patate_chaude.tres")
const STRONG: ItemDef = preload("res://items/objets/patate_chaude_forte.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/marques.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")

class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _drivers: Array[Driver] = []
var _reached: Array[Vector2i] = []
var _hits: Array[Vector2i] = []
var _stopped: Array[Vector2i] = []
var _warnings: Array[int] = []
var _explosions: Array[int] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(bot_slot: int = -1, count: int = 3) -> void:
	var slots: Array[PlayerSlot] = []
	_drivers.clear()
	_reached.clear()
	_hits.clear()
	_stopped.clear()
	_warnings.clear()
	_explosions.clear()
	for i: int in count:
		var driver := Driver.new()
		_drivers.append(driver)
		if i == bot_slot:
			var skill := BotSkill.new()
			skill.reaction_time = 0.10
			skill.line_wander = 0.0
			skill.turn_error = 0.0
			slots.append(PlayerSlot.bot(i, skill))
		else:
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver))
	_race = Lab.build(self, slots, 31, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	manager.powers.kart_reached.connect(
			func(victim: int, by: int, _power: PowerDef) -> void: _reached.append(Vector2i(victim, by)))
	manager.powers.kart_hit.connect(
			func(victim: int, by: int) -> void: _hits.append(Vector2i(victim, by)))
	manager.powers.strike_stopped.connect(
			func(victim: int, by: int) -> void: _stopped.append(Vector2i(victim, by)))
	manager.powers.potato_warning.connect(func(_where: Vector3) -> void: _warnings.append(manager.tick))
	manager.powers.potato_exploded.connect(func(_where: Vector3) -> void: _explosions.append(manager.tick))
	for i: int in count:
		_put(i, 20.0 + 14.0 * i)
		manager.progress.places[i] = count - i


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0, lift: float = 0.0) -> void:
	var kart := _race.karts[index]
	var frame := _race.track.path.frame_at(along)
	var state := kart.capture_state()
	state.transform = frame.translated_local(Vector3(across, kart.rest_height() + lift, 0.0))
	state.velocity = -frame.basis.z * speed
	state.grounded = lift == 0.0
	kart.restore_state(state)
	var manager := _race.manager
	manager._positions[index] = state.transform.origin
	manager._track_distances[index] = fposmod(along, _race.track.path.total_length)


func _give(item: ItemDef = BASE) -> void:
	var manager := _race.manager
	manager.items.held[0] = item
	manager.items.uses_left[0] = 1
	manager.items.ready_ticks[0] = manager.tick


func _steps(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func _mark(index: int) -> RunningEffect:
	return HotPotatoEffect.on_kart(_race.karts[index])


func test_a_shot_marks_only_the_kart_just_ahead() -> void:
	await _start()
	_give()
	_drivers[0].input.use_item = true
	_steps(1)
	assert_null(_race.manager.items.held[0])
	assert_null(_mark(0))
	assert_not_null(_mark(1))
	assert_null(_mark(2))
	assert_eq(_mark(1).ticks_left, Simulation.ticks(3.0) - 1)
	assert_eq(_reached, [Vector2i(1, 0)])
	assert_false(_race.karts[1].is_spinning())


func test_shield_blocks_the_shot_and_untouchability_lets_it_through() -> void:
	await _start()
	var powers := _race.manager.powers
	powers.fire(1, SHIELD)
	powers.fire(0, BASE)
	assert_eq(_stopped, [Vector2i(1, 0)])
	assert_null(_mark(1))
	assert_false(powers.is_protected(1))
	powers.fire(1, STAR)
	powers.fire(0, BASE)
	assert_null(_mark(1))
	assert_eq(_reached.size(), 0)


func test_real_contact_transfers_the_same_fuse_once_and_locks_the_previous_carrier() -> void:
	await _start(-1, 4)
	var manager := _race.manager
	manager.powers.fire(0, BASE)
	_steps(20)
	_put(2, 34.0, 0.9, 0.0, 1.1)
	_steps(1)
	assert_not_null(_mark(1), "karts above the contact height do not pass the potato")
	assert_null(_mark(2))
	var running := _mark(1)
	var remaining := running.ticks_left
	_put(2, 34.0, 0.9)
	_put(3, 34.0, 1.8)
	_steps(1)
	assert_gte(manager.contacts, 2)
	assert_null(_mark(1))
	assert_same(_mark(2), running)
	assert_null(_mark(3), "a single pass in this tick")
	assert_eq(_mark(2).ticks_left, remaining - 1)
	_put(3, 75.0)
	_put(2, 34.0, 0.9)
	_put(1, 34.0)
	_steps(1)
	assert_null(_mark(1), "no immediate return")
	assert_not_null(_mark(2))
	_steps(Simulation.ticks(HotPotatoEffect.RETURN_LOCK))
	_put(1, 34.0)
	_put(2, 34.0, 0.9)
	_steps(1)
	assert_not_null(_mark(1), "return possible after the lock")
	assert_null(_mark(2))


func test_shield_blocks_a_contact_pass_without_stealing_the_fuse() -> void:
	await _start()
	var powers := _race.manager.powers
	powers.fire(0, BASE)
	powers.fire(2, SHIELD)
	_put(2, 34.0, 0.9)
	_steps(1)
	assert_not_null(_mark(1))
	assert_null(_mark(2))
	assert_eq(_stopped, [Vector2i(2, 1)])


func test_the_three_second_explosion_spins_only_the_final_carrier() -> void:
	await _start()
	var manager := _race.manager
	var launch := manager.tick
	manager.powers.fire(0, BASE)
	_steps(65)
	_put(2, 34.0, 0.9)
	_steps(1)
	assert_not_null(_mark(2))
	_put(1, 34.0, -3.0)
	_put(2, 34.0, 0.0)
	_steps(113)
	assert_eq(_mark(2).ticks_left, 1)
	assert_eq(_warnings, [launch + 119, launch + 149, launch + 164])
	assert_true(_explosions.is_empty())
	_steps(1)
	assert_null(_mark(2))
	assert_eq(_explosions, [launch + 179])
	assert_eq(_hits, [Vector2i(2, -1)])
	assert_eq(_race.karts[2].state.spin_ticks, Simulation.ticks(0.75))
	assert_false(_race.karts[0].is_spinning())
	assert_false(_race.karts[1].is_spinning())


func test_the_carrier_keeps_the_fuse_when_put_back_on_the_road() -> void:
	await _start()
	var manager := _race.manager
	manager.powers.fire(0, BASE)
	_steps(11)
	manager._respawn_at(1, 45.0)
	assert_eq(_mark(1).ticks_left, Simulation.ticks(3.0) - 11)


func test_finishing_removes_the_mark_even_on_the_last_tick_of_its_fuse() -> void:
	await _start()
	var manager := _race.manager
	manager.powers.fire(0, BASE)
	_mark(1).ticks_left = 1
	_put(1, manager.checkpoints.distances[0] - 0.10, 0.0, 18.0)
	manager.progress.gates_passed[1] = manager.checkpoints.count()
	manager.progress.finish_times[0] = 0.0
	manager.progress.finish_times[2] = 0.0
	manager.progress.finish_order = PackedInt32Array([0, 2])
	_steps(1)
	assert_eq(manager.phase, RaceManager.Phase.FINISHED)
	assert_true(manager.progress.has_finished(1))
	assert_null(_mark(1))
	assert_true(_explosions.is_empty())
	assert_false(_race.karts[1].is_spinning())


func test_strong_version_has_longer_spin_both_reach_anywhere_and_second_potato_explodes_first() -> void:
	await _start()
	var powers := _race.manager.powers
	# Base reaches far ahead without alignment & is never refused.
	_put(1, 240.0, 5.0)
	assert_true(powers.can_fire(0, BASE))
	assert_true(powers.can_fire(0, STRONG))
	powers.fire(0, STRONG)
	assert_same(_mark(1).power, STRONG)
	assert_eq(_mark(1).ticks_left, Simulation.ticks(3.0))
	# Firing again on a kart already carrying a potato immediately explodes the old one and attaches the new one.
	assert_true(_explosions.is_empty())
	assert_true(powers.can_fire(0, BASE))
	powers.fire(0, BASE)
	assert_eq(_explosions.size(), 1, "existing potato explodes immediately on second hit")
	assert_eq(_hits, [Vector2i(1, -1)])
	assert_eq(_race.karts[1].state.spin_ticks, Simulation.ticks(1.15), "exploded potato used STRONG spin duration")
	assert_not_null(_mark(1))
	assert_same(_mark(1).power, BASE, "new potato attaches with fresh fuse")
	assert_eq(_mark(1).ticks_left, Simulation.ticks(3.0))

	# In 1st place: targets closest kart behind.
	_race.manager.progress.places = PackedInt32Array([1, 2, 3])
	_put(0, 320.0)
	_put(2, 180.0)
	assert_true(powers.can_fire(0, BASE))
	powers.fire(0, BASE)
	assert_same(_mark(1).power, BASE)
	assert_eq(_explosions.size(), 2)
	assert_null(_mark(2))


func test_optional_deck_only_gives_the_strong_version_behind() -> void:
	assert_true(DECK.is_valid())
	assert_eq(DECK.items().size(), 4)
	assert_same(DECK.attack, BASE)
	assert_same(BASE.strong_version, STRONG)
	assert_eq(BASE.family, ItemDef.Family.ATTACK)
	assert_eq(STRONG.family, BASE.family)
	assert_true(SoundBank.SOUNDS.has(&"patate_alerte"))
	assert_eq(RaceAudio.power_sound(BASE), &"objet_lance")
	assert_false(Lab.ITEMS.items.has(BASE))
	assert_false(Lab.COMPETITION.decks.has(DECK))
	var rules := ItemRules.new()
	rules.items = DECK.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(BASE.family, 0.0, 0.0, 1, 8.0, DECK), BASE)
	assert_same(rules.draw(BASE.family, 0.0, 0.0, 8, 8.0, DECK), STRONG)


func test_bot_holds_its_shot_for_an_unprotected_target_without_cone() -> void:
	await _start(0)
	var manager := _race.manager
	_give()
	_put(0, 20.0)
	_put(1, 200.0, 7.0)
	manager.progress = Lab.FixedStandings.new(manager.checkpoints, 1, 3, manager.go_tick)
	manager.progress.places = PackedInt32Array([3, 2, 1])
	manager.powers.fire(1, SHIELD)
	_steps(10)
	assert_same(manager.items.held[0], BASE, "bot holds while target is shielded")
	_race.karts[1].state.effects.clear()
	_steps(20)
	assert_null(manager.items.held[0], "fires cleanly without cone once unprotected")
	assert_eq(_reached, [Vector2i(1, 0)])


func test_carrier_bot_steers_toward_and_passes_to_a_nearby_kart() -> void:
	await _start(1)
	var manager := _race.manager
	_put(1, 34.0, 0.0, 13.0)
	_put(2, 43.0, 2.4, 6.0)
	manager.powers.fire(0, BASE)
	for i: int in 100:
		manager.step()
		if _mark(2) != null:
			break
	assert_eq(_reached, [Vector2i(1, 0), Vector2i(2, 1)])
	assert_not_null(_mark(2))


func test_other_bot_moves_out_of_reach_of_a_carrier_coming_from_behind() -> void:
	await _start(2)
	var manager := _race.manager
	_put(1, 34.0, 0.0, 17.0)
	_put(2, 41.5, 0.45, 9.0)
	_drivers[1].input.throttle = 1.0
	manager.powers.fire(0, BASE)
	var widest_gap := 0.0
	for i: int in 65:
		manager.step()
		var frame := _race.track.path.frame_at(manager.track_distance(2))
		var gap := _race.karts[2].state.transform.origin - _race.karts[1].state.transform.origin
		if absf(gap.dot(frame.basis.z)) < 4.0:
			widest_gap = maxf(widest_gap, absf(gap.dot(frame.basis.x)))
	assert_gt(widest_gap, 1.5, "the bot gives the carrier space while they are alongside")
	assert_null(_mark(2))
	assert_not_null(_mark(1))


func test_timer_tracks_the_carrier_from_all_cameras() -> void:
	await _start()
	var view := HotPotatoesView.new()
	view.race_manager = _race.manager
	_race.world.add_child(view)
	_race.manager.powers.fire(0, BASE)
	view._process(0.0)
	var timer := view._markers[1].timer
	assert_eq(timer.text, "3.0")
	assert_false(timer.fixed_size, "timers shrink with distance when several carriers are visible")
	assert_eq(timer.billboard, BaseMaterial3D.BILLBOARD_ENABLED)
	assert_lt(view._markers[1].spark.scale.x, 0.25, "the spark stays smaller than the potato")
	_put(2, 34.0, 0.9)
	_steps(30)
	view._process(0.0)
	assert_false(view._markers.has(1))
	assert_eq(view._markers[2].timer.text, "2.5")


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = [BASE]
	rules.strong_chance = 1.0
	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots.size():
		slots[i].deck = DECK
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(1)
	var events: Array[Vector3i] = []
	var explosions: Array[int] = []
	manager.powers.kart_reached.connect(
			func(victim: int, by: int, _power: PowerDef) -> void: events.append(Vector3i(manager.tick, victim, by)))
	manager.powers.potato_exploded.connect(func(_where: Vector3) -> void: explosions.append(manager.tick))
	var inputs: Array = [[], [], [], [], [], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(125.0):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			(inputs[i] as Array).append(manager.get_input(i).copy())
			data.append(race.karts[i].state.to_array())
			var held := manager.items.held[i]
			data.append(held.resource_path if held != null else "")
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "events": events, "explosions": explosions, "finished": finished}


func test_race_with_active_potatoes_is_identical_with_the_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	var events: Array = first["events"]
	var explosions: Array = first["explosions"]
	gut.p("Attaches et passages = %d, explosions = %d" % [events.size(), explosions.size()])
	assert_gt(events.size(), 0)
	assert_gt(explosions.size(), 0)
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	for result: Dictionary in [again, replay]:
		assert_true(result["finished"])
		assert_eq(result["events"], events)
		assert_eq(result["explosions"], explosions)
		assert_eq(result["hash"], first["hash"])
