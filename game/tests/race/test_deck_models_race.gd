extends GutTest
## Race behaviour of deck models 4c (docs §5.3):
## - all three modes always draw 3 numbers in order (family, item, version);
## - bots receive valid decks for each model on DECK_STREAM;
## - full bot races in A and B finish cleanly, never give the leader a strong
##   item, and are bit-for-bit identical for the same seed and in replay.

const Lab := preload("res://tests/support/race_lab.gd")
const CLASSIC: ItemDeck = preload("res://items/decks/classique.tres")
const EQUILIBRE_A: ItemDeck = preload("res://items/decks/modele_a/equilibre_a.tres")
const CLASSIQUE_B: ItemDeck = preload("res://items/decks/modele_b/classique_b.tres")
const KARTS: int = 8


class StraightDriver extends InputSource:
	func poll(_tick: int) -> KartInput:
		return KartInput.create(1.0, 0.0, 0.0)


var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _dispose() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	await wait_physics_frames(2)


func test_all_three_models_draw_the_same_three_numbers_per_box_in_order() -> void:
	var decks: Dictionary[int, ItemDeck] = {
		ItemRules.DeckModel.CLASSIC: CLASSIC,
		ItemRules.DeckModel.MODEL_A: EQUILIBRE_A,
		ItemRules.DeckModel.MODEL_B: CLASSIQUE_B,
	}
	var next_rolls: Array[float] = []
	for model: int in [ItemRules.DeckModel.CLASSIC, ItemRules.DeckModel.MODEL_A, ItemRules.DeckModel.MODEL_B]:
		var slots: Array[PlayerSlot] = []
		for k: int in 4:
			var slot := PlayerSlot.new(k, PlayerSlot.Kind.BOT, StraightDriver.new())
			slot.deck = decks[model]
			slots.append(slot)
		_race = Lab.build(self, slots, 19, Lab.ITEMS)
		await wait_physics_frames(2)
		var manager := _race.manager
		manager.items.deck_model = model
		manager.start_race(1)
		manager.phase = RaceManager.Phase.RACING
		var definition := _race.track.definition
		var row: float = definition.item_rows[0]
		for k: int in 4:
			var frame := _race.track.path.frame_at(row - 10.0)
			var offset := (k - (definition.item_row_boxes - 1) * 0.5) * definition.item_box_spacing
			var racer := _race.karts[k]
			racer.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * racer.rest_height()))
		var expected_rng := RandomNumberGenerator.new()
		expected_rng.seed = 19
		var boxes_taken := [0]
		manager.items.box_taken.connect(func(slot: int, _box: int) -> void:
			boxes_taken[0] += 1
			var family_roll := expected_rng.randf()
			var item_roll := expected_rng.randf()
			var strong_roll := expected_rng.randf()
			var place := manager.progress.places[slot]
			var gap := manager.progress.gap_to_leader(slot)
			var family := ItemRules.pick_family(Lab.ITEMS.family_weights(place, 4), family_roll)
			var deck: ItemDeck = decks[model]
			var expected: ItemDef
			match model:
				ItemRules.DeckModel.CLASSIC:
					expected = Lab.ITEMS.draw(family, item_roll, strong_roll, place, gap, deck)
				ItemRules.DeckModel.MODEL_A:
					expected = Lab.ITEMS.draw_a(family, item_roll, strong_roll, place, gap, deck)
				ItemRules.DeckModel.MODEL_B:
					expected = Lab.ITEMS.draw_b(family, item_roll, strong_roll, place, gap, deck)
			assert_same(manager.items.held[slot], expected, "model %d uses the rolls in order" % model)
		)
		for tick: int in Simulation.ticks(2.5):
			manager.step()
		assert_eq(boxes_taken[0], 4, "model %d: all 4 karts took one box" % model)
		next_rolls.append(manager.roll_unit())
		await _dispose()
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	for i: int in 12:
		rng.randf()
	var expected := rng.randf()
	for i: int in next_rolls.size():
		assert_eq(next_rolls[i], expected, "model %d drew exactly 3 numbers per box (12 total)" % i)


func test_bot_decks_are_valid_in_every_model() -> void:
	for model: int in [ItemRules.DeckModel.CLASSIC, ItemRules.DeckModel.MODEL_A, ItemRules.DeckModel.MODEL_B]:
		var slots := Lab.bots(KARTS, Lab.MEDIUM)
		_race = Lab.build(self, slots, 7, Lab.ITEMS)
		_race.manager.items.deck_model = model
		_race.manager.bot_decks = Lab.ITEMS.ready_decks(model)
		await wait_physics_frames(2)
		_race.manager.start_race()
		for slot: PlayerSlot in _race.manager.slots:
			assert_not_null(slot.deck, "model %d: every bot got a deck" % model)
			if model == ItemRules.DeckModel.CLASSIC:
				assert_true(slot.deck.is_valid())
			else:
				assert_true(slot.deck.is_valid6(model), "model %d: %s valid" % [model, slot.deck.display_name])
		await _dispose()


func _record_full_race(model: int, race_seed: int, replay: Dictionary = {}) -> Dictionary:
	var slots: Array[PlayerSlot] = []
	for i: int in KARTS:
		if replay.is_empty():
			slots.append(PlayerSlot.bot(i, Lab.MEDIUM))
		else:
			var frames: Array[KartInput] = []
			frames.assign(replay["inputs"][i])
			var slot := PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames))
			slot.deck = replay["decks"][i]
			slots.append(slot)
	_race = Lab.build(self, slots, race_seed, Lab.ITEMS)
	_race.manager.items.deck_model = model
	if replay.is_empty():
		_race.manager.bot_decks = Lab.ITEMS.ready_decks(model)
	await wait_physics_frames(2)
	var manager := _race.manager
	var off_deck := [0]
	var leader_strong := [0]
	var used := [0]
	manager.items.box_taken.connect(func(slot: int, _box: int) -> void:
		var item := manager.items.held[slot]
		var deck := manager.slots[slot].deck
		var place := manager.progress.places[slot]
		if model == ItemRules.DeckModel.MODEL_A:
			var in_deck := false
			for held: ItemDef in deck.items6():
				in_deck = in_deck or item == held or (held.has_strong_form and item == held.strong_version)
			if not in_deck:
				off_deck[0] += 1
			if place == 1 and Lab.ITEMS.is_strong(item):
				leader_strong[0] += 1
		elif model == ItemRules.DeckModel.MODEL_B:
			if not deck.items6().has(item):
				off_deck[0] += 1
			if place == 1 and item != deck.item6(item.family * 2):
				leader_strong[0] += 1
	)
	manager.items.item_used.connect(func(_slot: int, _item: ItemDef) -> void: used[0] += 1)
	manager.start_race()
	var decks: Array = []
	for slot: PlayerSlot in manager.slots:
		decks.append(slot.deck)
	var inputs: Array = []
	for i: int in KARTS:
		inputs.append([])
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var max_ticks := Simulation.ticks(100.0 * manager.progress.laps)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < max_ticks:
		manager.step()
		var data: Array = [manager.progress.places, manager.progress.race_distances]
		for i: int in KARTS:
			(inputs[i] as Array).append(manager.get_input(i).copy())
			data.append(_race.karts[i].capture_state().to_array())
		hashes.update(var_to_bytes(data))
	var phase := manager.phase
	var times := manager.progress.finish_times.duplicate()
	await _dispose()
	return {
		"phase": phase,
		"hash": hashes.finish(),
		"times": times,
		"inputs": inputs,
		"decks": decks,
		"used": used[0],
		"off_deck": off_deck[0],
		"leader_strong": leader_strong[0],
	}


func test_full_bot_race_in_model_a_is_deterministic_and_replays_identically() -> void:
	var first := await _record_full_race(ItemRules.DeckModel.MODEL_A, 21)
	assert_eq(first["phase"], RaceManager.Phase.FINISHED)
	assert_gt(int(first["used"]), 0)
	assert_eq(int(first["off_deck"]), 0)
	assert_eq(int(first["leader_strong"]), 0)
	var again := await _record_full_race(ItemRules.DeckModel.MODEL_A, 21)
	assert_eq(again["hash"], first["hash"])
	assert_eq(again["times"], first["times"])
	assert_eq(again["decks"], first["decks"])
	var replay := await _record_full_race(ItemRules.DeckModel.MODEL_A, 21, first)
	assert_eq(replay["hash"], first["hash"])
	assert_eq(replay["times"], first["times"])


func test_full_bot_race_in_model_b_is_deterministic_and_replays_identically() -> void:
	var first := await _record_full_race(ItemRules.DeckModel.MODEL_B, 23)
	assert_eq(first["phase"], RaceManager.Phase.FINISHED)
	assert_gt(int(first["used"]), 0)
	assert_eq(int(first["off_deck"]), 0)
	assert_eq(int(first["leader_strong"]), 0)
	var again := await _record_full_race(ItemRules.DeckModel.MODEL_B, 23)
	assert_eq(again["hash"], first["hash"])
	assert_eq(again["times"], first["times"])
	assert_eq(again["decks"], first["decks"])
	var replay := await _record_full_race(ItemRules.DeckModel.MODEL_B, 23, first)
	assert_eq(replay["hash"], first["hash"])
	assert_eq(replay["times"], first["times"])
