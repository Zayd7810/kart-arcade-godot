extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const DECOY: ItemDef = preload("res://items/objets/leurre.tres")
const DOUBLE: ItemDef = preload("res://items/objets/leurre_double.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/ruses_leurre.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const GRAPPLE: ItemDef = preload("res://items/objets/grappin.tres")
const MARK: ItemDef = preload("res://items/objets/inversion.tres")
const POTATO: ItemDef = preload("res://items/objets/patate_chaude.tres")

var _race: Lab.Race
var _powers: RacePowers
var _hits: Array[Vector2i] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(skill: BotSkill = Lab.MEDIUM, seed_value: int = 31) -> void:
	_race = Lab.build(self, Lab.bots(2, skill), seed_value, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	_powers = manager.powers
	_hits.clear()
	_powers.kart_hit.connect(func(victim: int, source: int) -> void: _hits.append(Vector2i(victim, source)))
	_place(0, 20.0)
	_place(1, 35.0)
	manager.progress.places[0] = 2
	manager.progress.places[1] = 1


func _place(index: int, along: float, across: float = 0.0, speed: float = 0.0) -> void:
	var kart := _race.karts[index]
	var frame := _race.track.path.frame_at(along)
	var state := kart.capture_state()
	state.transform = frame.translated_local(Vector3(across, kart.rest_height(), 0.0))
	state.velocity = -frame.basis.z * speed
	state.grounded = true
	kart.restore_state(state)
	_race.manager._positions[index] = state.transform.origin
	_race.manager._track_distances[index] = fposmod(along, _race.track.path.total_length)


func _advance(ticks: int) -> void:
	for i: int in ticks:
		_race.manager.tick += 1
		_powers.update()


func _give(index: int, item: ItemDef) -> void:
	var items := _race.manager.items
	items.held[index] = item
	items.uses_left[index] = 1
	items.ready_ticks[index] = _race.manager.tick


func test_copy_rolls_for_four_seconds_through_karts_and_is_out_of_standings_and_gates() -> void:
	await _start()
	var manager := _race.manager
	for slot: PlayerSlot in manager.slots:
		slot.input_source = ReplayInputSource.new([])
	_place(0, 1.0)
	_place(1, 3.0)
	manager.step()
	var gates := manager.progress.gates_passed.duplicate()
	var standings := manager.progress.standings.duplicate()
	assert_true(_powers.can_fire(1, DECOY))
	_powers.fire(1, DECOY)
	assert_eq(_powers.decoys.size(), 1)
	var copy := _powers.decoys[0]
	assert_gt(copy.along, _race.track.path.total_length - 6.0)
	for i: int in 20:
		manager.step()
	assert_true(_powers.decoys.has(copy))
	assert_between(copy.along, 1.0, 3.0, "The copy rolled across the start line and through a kart")
	assert_false(_race.karts[0].is_spinning())
	assert_eq(manager.progress.gates_passed, gates)
	assert_eq(manager.progress.standings, standings)
	assert_eq(manager.kart_count(), 2)
	_advance(Simulation.ticks(4.0) - 21)
	assert_true(_powers.decoys.has(copy))
	_advance(1)
	assert_true(_powers.decoys.is_empty())


func test_both_marks_are_consumed_by_the_nearest_copy_and_do_not_reach_any_kart() -> void:
	await _start()
	_place(1, 33.0)
	for shot: ItemDef in [MARK, POTATO]:
		_powers.fire(1, DECOY)
		var effect := shot.effects[0] as MarkedShotEffect
		assert_eq(effect.aimed_kart(_powers, 0), 1, "A real target was available beyond the copy")
		assert_true(_powers.can_fire(0, shot))
		_powers.fire(0, shot)
		assert_true(_powers.decoys.is_empty())
		assert_true(_hits.is_empty())
		assert_null(InversionEffect.on_kart(_race.karts[1]))
		assert_null(HotPotatoEffect.on_kart(_race.karts[1]))


func test_hook_fires_straight_into_the_copy_and_reels_back_empty() -> void:
	await _start()
	_powers.fire(1, DECOY)
	assert_true(_powers.can_fire(0, GRAPPLE))
	_powers.fire(0, GRAPPLE)
	assert_eq(_powers.hooks.size(), 1)
	assert_false(_powers.hooks[0].attached)
	_advance(25)
	assert_true(_powers.hooks.is_empty())
	assert_true(_powers.decoys.is_empty())
	assert_true(_hits.is_empty())


func test_projectile_on_the_line_spends_its_hit_on_the_copy() -> void:
	await _start()
	_powers.fire(1, DECOY)
	_powers.fire(0, PROJECTILE)
	_advance(22)
	assert_true(_powers.hazards.is_empty())
	assert_true(_powers.decoys.is_empty())
	assert_true(_hits.is_empty())
	assert_false(_race.karts[1].is_spinning())


func test_projectile_beside_the_copy_keeps_going() -> void:
	await _start()
	_place(0, 20.0, -3.0)
	_powers.fire(1, DECOY)
	_powers.fire(0, PROJECTILE)
	_advance(22)
	assert_eq(_powers.hazards.size(), 1)
	assert_eq(_powers.decoys.size(), 1)


func test_double_copy_covers_two_lines_and_uses_the_regular_version_roll() -> void:
	await _start()
	assert_eq(DECK.defence, DECOY)
	assert_eq(DECOY.strong_version, DOUBLE)
	assert_eq(RaceAudio.power_sound(DECOY), &"piege_pose")
	_powers.fire(1, DOUBLE)
	assert_eq(_powers.decoys.size(), 2)
	assert_ne(_powers.decoys[0].along, _powers.decoys[1].along)
	assert_gt(absf(_powers.decoys[0].offset - _powers.decoys[1].offset), 1.5)
	assert_eq(_powers.decoys[0].end_tick, _powers.decoys[1].end_tick)
	_powers.fire(0, MARK)
	assert_eq(_powers.decoys.size(), 1)
	assert_true(_hits.is_empty())


func test_bots_believe_copies_at_different_rates_and_can_aim_at_one() -> void:
	await _start()
	_powers.fire(1, DECOY)
	var copy := _powers.decoys[0]
	_place(1, 75.0)
	var easy := BotInputSource.new(Lab.EASY)
	var hard := BotInputSource.new(Lab.HARD)
	easy.begin(_race.manager, 0)
	hard.begin(_race.manager, 0)
	var easy_belief := 0
	var hard_belief := 0
	var constructed_id := 0
	for id: int in range(1, 201):
		copy.id = id
		easy_belief += int(easy._believes_decoy(copy))
		hard_belief += int(hard._believes_decoy(copy))
		if constructed_id == 0 and easy._believes_decoy(copy) and not hard._believes_decoy(copy):
			constructed_id = id
	assert_gt(easy_belief, 145)
	assert_lt(hard_belief, 50)
	assert_gt(constructed_id, 0)
	copy.id = constructed_id
	_powers.fire(1, preload("res://items/objets/bouclier.tres"))
	assert_true(easy._has_mark_shot(MARK))
	assert_false(hard._has_mark_shot(MARK))
	assert_true(easy._kart_in_line(PROJECTILE, 1.0))
	assert_false(hard._kart_in_line(PROJECTILE, 1.0))
	var line := easy._lines[0]
	var position := _race.karts[0].state.transform.origin
	var here := line.closest_index(position)
	var there := line.closest_index(copy.frame.origin)
	var across := (position - line.points[here]).dot(line.rights[here])
	for bot: BotInputSource in [easy, hard]:
		bot._index = here
		bot._avoid_traffic(KartInput.new(), line, position, 24.0, across, there)
	assert_gt(absf(easy._passing), 0.0, "The Easy bot moves aside for the copy")
	assert_eq(hard._passing, 0.0, "The Hard bot holds its line")


func test_bot_deploys_for_a_follower_or_projectile_from_behind() -> void:
	await _start()
	var bot := _race.manager.slots[1].input_source as BotInputSource
	_give(1, DECOY)
	_place(0, 3.0)
	assert_false(bot._moment_has_come(DECOY))
	_place(0, 26.0)
	assert_true(bot._moment_has_come(DECOY))
	_place(0, 20.0)
	_powers.fire(0, PROJECTILE)
	_place(0, 3.0)
	assert_true(bot._moment_has_come(DECOY))
	assert_false(bot._use_item(_race.manager.tick, KartInput.new()))
	_race.manager.tick = bot._item_go_tick
	assert_true(bot._use_item(_race.manager.tick, KartInput.new()))


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = [DECOY]
	rules.strong_chance = 1.0
	var slots := Lab.bots(8, Lab.MEDIUM)
	var inputs: Array[Array] = []
	for i: int in slots.size():
		inputs.append([])
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(1)
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var copy_ticks := 0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(80.0):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			inputs[i].append(manager.get_input(i).copy())
			data.append(race.karts[i].state.to_array())
			var held := manager.items.held[i]
			data.append(held.resource_path if held != null else "")
		for copy: RacePowers.Decoy in manager.powers.decoys:
			data.append([copy.id, copy.owner, copy.frame, copy.end_tick])
			copy_ticks += 1
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "copies": copy_ticks, "finished": finished}


func test_same_seed_and_replay_keep_the_same_copies_and_finish() -> void:
	var first: Dictionary = await _record()
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_gt(first["copies"] as int, 0)
	assert_true(first["finished"])
	for result: Dictionary in [again, replay]:
		assert_true(result["finished"])
		assert_eq(result["copies"], first["copies"])
		assert_eq(result["hash"], first["hash"])


func test_decoy_places_beside_when_behind_is_blocked_and_never_refuses() -> void:
	await _start()
	var manager := _race.manager
	# Park in mid-air or with a placed wall right behind kart 0: still places decoy cleanly.
	_place(0, 30.0)
	_place(1, 26.5) # occupies spot directly 3.5 m behind kart 0
	var kart := _race.karts[0]
	var air := kart.capture_state()
	air.transform.origin.y += 2.0
	air.grounded = false
	kart.restore_state(air)
	assert_true(_powers.can_fire(0, DOUBLE), "never refused in air or with blocked behind")
	_powers.fire(0, DOUBLE)
	assert_eq(_powers.decoys.size(), 2, "falls back to free nearby spots")
	for copy: RacePowers.Decoy in _powers.decoys:
		assert_gt(copy.frame.origin.distance_to(_race.karts[1].state.transform.origin), 1.0)
