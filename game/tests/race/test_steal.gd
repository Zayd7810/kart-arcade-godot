extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const STEAL: ItemDef = preload("res://items/objets/vol_objet.tres")
const LONG_STEAL: ItemDef = preload("res://items/objets/vol_objet_longue_portee.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const TRIPLE: ItemDef = preload("res://items/objets/projectile_triple.tres")
const RICOCHET: ItemDef = preload("res://items/objets/ricochet.tres")
const INVERSION: ItemDef = preload("res://items/objets/inversion.tres")
const STRONG_FRAGILE: ItemDef = preload("res://items/objets/fragile_forte.tres")
const INK: ItemDef = preload("res://items/objets/encre.tres")
const FLASH: ItemDef = preload("res://items/objets/flash.tres")
const BOMB: ItemDef = preload("res://items/objets/bombe.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const DECOY: ItemDef = preload("res://items/objets/leurre.tres")
const RUSES: ItemDeck = preload("res://items/decks/optionnels/ruses.tres")
const DECOY_DECK: ItemDeck = preload("res://items/decks/optionnels/ruses_leurre.tres")
const OPTIONAL_DECKS: Array[ItemDeck] = [
	preload("res://items/decks/optionnels/eclat.tres"),
	preload("res://items/decks/optionnels/esquive.tres"),
	preload("res://items/decks/optionnels/impulsion.tres"),
	preload("res://items/decks/optionnels/tirs_croises.tres"),
	preload("res://items/decks/optionnels/trajectoires.tres"),
	preload("res://items/decks/optionnels/marques.tres"),
	preload("res://items/decks/optionnels/marques_inversion.tres"),
	preload("res://items/decks/optionnels/secours.tres"),
	RUSES,
	DECOY_DECK,
]


class Driver extends InputSource:
	var use_item: bool = false
	var aim_back: bool = false

	func poll(_tick: int) -> KartInput:
		var input := KartInput.new()
		input.use_item = use_item
		input.aim_item_back = aim_back
		return input


var _race: Lab.Race


func after_each() -> void:
	_dispose()


func _dispose() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(count: int = 3, bots: Array[int] = [], rules: ItemRules = Lab.ITEMS) -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		var slot := PlayerSlot.bot(i, Lab.MEDIUM) if bots.has(i) else PlayerSlot.local_human(i, i + 1, Driver.new())
		slots.append(slot)
	_race = Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	for i: int in count:
		_put(i, 34.0 - 4.0 * i)


func _put(index: int, along: float) -> void:
	var manager := _race.manager
	var kart := _race.karts[index]
	var state := kart.capture_state()
	state.transform = _race.track.path.frame_at(along).translated_local(Vector3.UP * kart.rest_height())
	state.grounded = true
	kart.restore_state(state)
	manager._positions[index] = state.transform.origin
	manager._track_distances[index] = along
	manager.progress.race_distances[index] = along
	manager.progress._rank()


func _give(index: int, item: ItemDef) -> void:
	var manager := _race.manager
	manager.items.held[index] = item
	manager.items.uses_left[index] = item.uses
	manager.items.ready_ticks[index] = manager.tick


func _press(index: int = 0) -> void:
	var manager := _race.manager
	var driver := manager.slots[index].input_source as Driver
	driver.use_item = true
	manager.step()
	driver.use_item = false


func test_steals_only_from_the_next_place_and_keeps_the_full_strong_version() -> void:
	await _start()
	var manager := _race.manager
	_put(1, 30.0)
	_put(2, 32.0)
	_give(0, STEAL)
	_give(1, PROJECTILE)
	_give(2, TRIPLE)
	_press()
	assert_eq(manager.progress.standings, PackedInt32Array([0, 2, 1]))
	assert_same(manager.items.usable_item(0), TRIPLE)
	assert_eq(manager.items.uses_left[0], 3)
	assert_null(manager.items.held[2])
	assert_eq(manager.items.uses_left[2], 0)
	assert_same(manager.items.held[1], PROJECTILE)


func test_empty_hands_do_not_skip_to_the_next_kart_and_the_attempt_is_spent() -> void:
	await _start()
	var items := _race.manager.items
	var reasons: Array[RaceItems.StealFailure] = []
	items.steal_failed.connect(func(_thief: int, reason: RaceItems.StealFailure) -> void: reasons.append(reason))
	_give(0, STEAL)
	_give(2, TRIPLE)
	_press()
	assert_null(items.held[0])
	assert_same(items.held[2], TRIPLE)
	assert_eq(reasons, [RaceItems.StealFailure.NO_AVAILABLE_ITEM])


func test_base_is_spent_out_of_reach_but_the_strong_steal_reaches_to_twenty_metres() -> void:
	await _start(2)
	var items := _race.manager.items
	var reasons: Array[RaceItems.StealFailure] = []
	items.steal_failed.connect(func(_thief: int, reason: RaceItems.StealFailure) -> void: reasons.append(reason))
	_put(1, 14.0)
	_give(0, STEAL)
	_give(1, TRIPLE)
	_press()
	assert_null(items.held[0])
	assert_same(items.held[1], TRIPLE)
	assert_eq(reasons, [RaceItems.StealFailure.OUT_OF_REACH])
	_race.manager.step()
	_give(0, LONG_STEAL)
	_press()
	assert_same(items.held[0], TRIPLE)
	assert_null(items.held[1])


func test_different_branches_levels_and_laps_are_out_of_reach() -> void:
	await _start(2)
	var manager := _race.manager
	var effect := STEAL.effects[0] as StealEffect
	assert_eq(effect.target_in_reach(manager.powers, 0), 1)
	manager._track_routes[1] = 1
	assert_eq(effect.target_in_reach(manager.powers, 0), -1)
	manager._track_routes[1] = 0
	var state := _race.karts[1].capture_state()
	state.transform.origin.y += RacePowers.HEIGHT_CLEARANCE + 0.1
	_race.karts[1].restore_state(state)
	assert_eq(effect.target_in_reach(manager.powers, 0), -1)
	_put(1, 30.0)
	manager.progress.race_distances[0] += _race.track.path.total_length
	assert_eq(effect.target_in_reach(manager.powers, 0), -1)


func test_shield_and_untouchability_answer_through_strike() -> void:
	await _start(2)
	var manager := _race.manager
	var stopped: Array[Vector2i] = []
	manager.powers.strike_stopped.connect(func(victim: int, by: int) -> void: stopped.append(Vector2i(victim, by)))
	_give(1, TRIPLE)
	manager.powers.fire(1, SHIELD)
	_give(0, STEAL)
	_press()
	assert_eq(stopped, [Vector2i(1, 0)])
	assert_false(manager.powers.is_protected(1))
	assert_same(manager.items.held[1], TRIPLE)
	assert_null(manager.items.held[0])
	manager.step()
	manager.powers.fire(1, STAR)
	_give(0, LONG_STEAL)
	_press()
	assert_eq(stopped, [Vector2i(1, 0)])
	assert_same(manager.items.held[1], TRIPLE)
	assert_null(manager.items.held[0])


func test_roulette_remaining_shots_and_running_effects_stay_with_the_victim() -> void:
	await _start(2)
	_put(1, 25.0)
	var manager := _race.manager
	var items := manager.items
	_give(0, STEAL)
	_give(1, TRIPLE)
	items.ready_ticks[1] += 2
	_press()
	assert_null(items.held[0])
	assert_same(items.held[1], TRIPLE)
	manager.step()
	_press(1)
	assert_eq(items.uses_left[1], 2)
	_give(0, STEAL)
	_press()
	assert_null(items.held[0])
	assert_same(items.held[1], TRIPLE)
	assert_eq(items.uses_left[1], 2)
	assert_eq(manager.powers.hazards.size(), 1)
	if not manager.powers.hazards.is_empty():
		assert_eq(manager.powers.hazards[0].owner, 1)
	manager.step()
	var repeater := TURBO.duplicate() as ItemDef
	var boost_repeat := BoostEffect.new()
	boost_repeat.repeat_for = 1.0
	boost_repeat.repeat_every = 0.25
	repeater.effects = [boost_repeat]
	_give(1, repeater)
	_press(1)
	assert_eq(_race.karts[1].state.effects[0].kind, RunningEffect.Kind.REPEAT)
	var running := _race.karts[1].state.effects[0]
	_give(0, STEAL)
	_press()
	assert_null(items.held[0])
	assert_true(_race.karts[1].state.effects.has(running))
	assert_true(_race.karts[0].state.effects.is_empty())


func test_stolen_item_can_fire_on_the_next_press_outside_the_thiefs_deck() -> void:
	await _start(2)
	var manager := _race.manager
	var deck := RUSES.duplicate() as ItemDeck
	deck.attack = BOMB
	manager.slots[0].deck = deck
	assert_true(deck.is_valid())
	assert_false(deck.items().has(PROJECTILE))
	assert_false(deck.items().has(TRIPLE))
	_give(0, STEAL)
	_give(1, TRIPLE)
	_press()
	assert_true(manager.powers.hazards.is_empty(), "the button that steals cannot fire the new item")
	manager.step()
	_press()
	assert_eq(manager.items.uses_left[0], 2)
	assert_eq(manager.powers.hazards.size(), 1)
	assert_eq(manager.powers.hazards[0].owner, 0)
	assert_same(manager.powers.hazards[0].power, TRIPLE)


func _boxes_after_attempt(use_steal: bool) -> PackedStringArray:
	await _start(2)
	var manager := _race.manager
	var items := manager.items
	_give(0, STEAL)
	_give(1, TRIPLE)
	if use_steal:
		_press()
		assert_same(items.held[0], TRIPLE)
	# Collect a real box in each family, with the same seed and the same
	# order in both runs. Use a box position reached only by kart zero.
	items.family_choice = RaceItems.FamilyChoice.BY_COLOUR
	items.box_positions = PackedVector3Array([_race.karts[0].state.transform.origin])
	items.box_back_ticks.resize(1)
	items.box_colours.resize(1)
	items.discard(1)
	var drawn := PackedStringArray()
	for roll: int in 24:
		items.discard(0)
		items.box_back_ticks[0] = 0
		items.box_colours[0] = roll % 3
		items.update()
		var item := items.held[0]
		drawn.append(item.resource_path if item != null else "")
		assert_not_null(item)
	_dispose()
	return drawn


func test_the_same_boxes_use_the_same_rng_sequence_with_or_without_a_steal() -> void:
	var without: PackedStringArray = await _boxes_after_attempt(false)
	var with_steal: PackedStringArray = await _boxes_after_attempt(true)
	assert_eq(with_steal, without)


func test_bot_waits_for_an_attack_then_steals_it_and_the_victim_keeps_driving() -> void:
	await _start(2, [0, 1])
	var manager := _race.manager
	_give(0, STEAL)
	_give(1, SHIELD)
	for i: int in 12:
		manager.step()
	assert_same(manager.items.held[0], STEAL)
	_give(1, TRIPLE)
	var taken: Array[ItemDef] = []
	manager.items.item_stolen.connect(func(_victim: int, _thief: int, item: ItemDef) -> void: taken.append(item))
	for i: int in 24:
		manager.step()
	assert_eq(taken, [TRIPLE])
	assert_null(manager.items.held[1])
	assert_gt(manager.get_input(1).throttle, 0.0)


func test_split_screen_shows_the_transfer_and_names_the_thief_to_the_victim() -> void:
	await _start()
	var manager := _race.manager
	var views: Array[PlayerView] = []
	for i: int in 3:
		var view := PlayerView.new()
		view.slot_index = i
		view.race_manager = manager
		view.kart = _race.karts[i]
		view.area = PlayerView.layout(3)[i]
		_race.world.add_child(view)
		views.append(view)
	var item_view := RaceItemsView.new()
	item_view.race_manager = manager
	_race.world.add_child(item_view)
	_give(0, STEAL)
	_give(1, TRIPLE)
	_press()
	for view: PlayerView in views:
		view.race_hud._process(0.0)
	assert_string_contains(views[0].race_hud._item.text, TRIPLE.display_name)
	assert_eq(views[1].race_hud._item.text, "")
	var message := views[1].race_hud._message
	assert_true(message.visible)
	assert_eq(message.text, "Objet volé par %s !" % manager.slots[0].display_name)
	assert_same(message.get_viewport(), views[1].viewport)
	assert_false(views[2].race_hud._message.visible)
	var token := item_view.get_node_or_null("Objet volé") as MeshInstance3D
	assert_not_null(token)
	if token != null:
		var label := token.get_child(0) as Label3D
		assert_eq(label.text, TRIPLE.display_name)
		item_view._move_stolen_item(0.0, token, label, 1, 0)
		var start := token.global_position
		item_view._move_stolen_item(0.5, token, label, 1, 0)
		assert_gt(token.global_position.y, start.y)
		item_view._move_stolen_item(1.0, token, label, 1, 0)
		assert_almost_eq(token.global_position, _race.karts[0].global_position + Vector3.UP * RaceItemsView.FLIGHT_HEIGHT, Vector3.ONE * 0.01)


func test_both_ruses_decks_offer_steal_and_its_strong_version_with_a_gap() -> void:
	assert_same(RUSES.defence, INK)
	assert_same(DECOY_DECK.defence, DECOY)
	assert_same(RUSES.attack, DECOY_DECK.attack)
	assert_same(RUSES.boost, DECOY_DECK.boost)
	assert_same(STEAL.strong_version, LONG_STEAL)
	assert_eq(STEAL.family, ItemDef.Family.DEFENCE)
	assert_eq(LONG_STEAL.family, STEAL.family)
	assert_eq(RaceAudio.power_sound(STEAL), &"grappin")
	for deck: ItemDeck in [RUSES, DECOY_DECK]:
		assert_true(deck.is_valid())
		assert_same(deck.free, STEAL)
		var rules := ItemRules.new()
		rules.items = deck.items()
		rules.strong_chance = 1.0
		assert_same(rules.draw(STEAL.family, 0.9, 0.0, 1, 8.0, deck), STEAL)
		assert_same(rules.draw(STEAL.family, 0.9, 0.0, 8, 8.0, deck), LONG_STEAL)
	for preset: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_false(preset.items.has(STEAL))
		assert_false(preset.decks.has(RUSES))
		assert_false(preset.decks.has(DECOY_DECK))


func test_a_stolen_ricochet_can_shoot_back_under_vision_and_inversion_and_break_fragile() -> void:
	await _start()
	var manager := _race.manager
	var thief := _race.karts[0]
	var follower := _race.karts[1]
	_put(0, 40.0)
	_put(1, 31.0)
	_put(2, 22.0)
	_give(0, STEAL)
	_give(1, RICOCHET)
	_press()
	assert_same(manager.items.usable_item(0), RICOCHET)
	assert_null(manager.items.usable_item(1))
	manager.step() # Release the button before the next press.

	manager.powers.fire(2, STRONG_FRAGILE)
	manager.powers.fire(1, INVERSION)
	assert_not_null(FragileEffect.on_kart(thief))
	assert_not_null(FragileEffect.on_kart(follower))
	var inversion := InversionEffect.on_kart(thief)
	assert_not_null(inversion)
	_put(2, 48.0)
	manager.powers.fire(2, INK)
	var ink := VisionEffect.on_kart(thief)
	assert_not_null(ink)
	manager.powers.fire(2, FLASH)
	for tick: int in 31:
		manager.step()
	var flash := VisionEffect.on_kart(thief)
	assert_not_null(flash)
	if flash != null:
		assert_same(flash.power, FLASH)

	var hits: Array[Vector2i] = []
	manager.powers.kart_hit.connect(func(victim: int, source: int) -> void: hits.append(Vector2i(victim, source)))
	var driver := manager.slots[0].input_source as Driver
	driver.aim_back = true
	_press()
	var shots := manager.powers.hazards
	assert_eq(shots.size(), 1)
	if not shots.is_empty():
		assert_true(shots[0].aimed_back)
		assert_eq(shots[0].direction, -1.0)
	for tick: int in 22:
		manager.step()
	assert_eq(hits, [Vector2i(1, 0)], "the Ricochet and Fragile register one hit")
	assert_null(FragileEffect.on_kart(follower))
	assert_gt(follower.state.spin_ticks, Simulation.ticks(0.75), "the reinforced mark sets the longer spin")
	assert_not_null(FragileEffect.on_kart(thief))
	assert_same(InversionEffect.on_kart(thief), inversion)
	assert_same(VisionEffect.on_kart(thief), flash)


func _record(replay: Array = [], decks: Array[ItemDeck] = [], race_seed: int = 31) -> Dictionary:
	var rules := Lab.ITEMS.duplicate() as ItemRules
	if decks.is_empty():
		rules.items = [STEAL, PROJECTILE, TURBO]
	else:
		rules.items = Lab.ITEMS.items.duplicate()
		for deck: ItemDeck in decks:
			for item: ItemDef in deck.items():
				if not rules.items.has(item):
					rules.items.append(item)
	var slots := Lab.bots(8 if decks.is_empty() else decks.size(), Lab.MEDIUM)
	var inputs: Array[Array] = []
	for i: int in slots.size():
		inputs.append([])
		if not decks.is_empty():
			slots[i].deck = decks[i]
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, race_seed, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	var laps := 1 if decks.is_empty() else 3
	manager.start_race(laps)
	var steals: Array[Array] = []
	manager.items.item_stolen.connect(func(victim: int, thief: int, item: ItemDef) -> void:
		steals.append([manager.tick, victim, thief, item.resource_path]))
	var used: Array[Array] = []
	manager.items.item_used.connect(func(slot: int, item: ItemDef) -> void:
		used.append([manager.tick, slot, item.resource_path]))
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(80.0 * laps):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.items.uses_left, manager.items.ready_ticks,
				manager.items.box_back_ticks]
		for i: int in slots.size():
			inputs[i].append(manager.get_input(i).copy())
			data.append(race.karts[i].state.to_array())
			var item := manager.items.held[i]
			data.append(item.resource_path if item != null else "")
		for shot: RacePowers.Hazard in manager.powers.hazards:
			data.append([shot.owner, shot.aimed_back, shot.position, shot.direction, shot.bounces_left])
		for copy: RacePowers.Decoy in manager.powers.decoys:
			data.append([copy.id, copy.owner, copy.frame, copy.end_tick])
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "steals": steals, "used": used, "finished": finished}


func test_a_race_with_steals_is_identical_with_the_same_seed_and_in_replay() -> void:
	var preset_items := Lab.ITEMS.items.duplicate()
	var first: Dictionary = await _record()
	var steals: Array = first["steals"]
	gut.p("Vols réussis : %d" % steals.size())
	assert_gt(steals.size(), 0)
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	for result: Dictionary in [again, replay]:
		assert_true(result["finished"])
		assert_eq(result["steals"], steals)
		assert_eq(result["hash"], first["hash"])
	assert_eq(Lab.ITEMS.items, preset_items, "the race leaves the shared preset alone")


func test_a_race_with_every_optional_deck_replays_identically() -> void:
	var first := await _record([], OPTIONAL_DECKS, 4)
	var replay := await _record(first["inputs"], OPTIONAL_DECKS, 4)
	assert_true(bool(first["finished"]))
	assert_true(bool(replay["finished"]))
	var users: Array[int] = []
	for use: Array in first["used"]:
		var slot: int = use[1]
		if not users.has(slot):
			users.append(slot)
	assert_eq(users.size(), OPTIONAL_DECKS.size(), "every deck had at least one item used")
	assert_eq(replay["used"], first["used"])
	assert_eq(replay["steals"], first["steals"])
	assert_eq(replay["hash"], first["hash"])
