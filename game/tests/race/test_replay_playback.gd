extends GutTest
## Full-race replay verification from a saved file (step 6, docs §4.3):
## - bot races with items and ultis end with identical standings, finish times
##   and final state, including with mixed kart types, slipstream and deck B;
## - a race started at a non-zero tick on the limits circuit (with pendulum)
##   also replays identically.

const Lab := preload("res://tests/support/race_lab.gd")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")
const KART_TYPES: Array[KartStats] = [
	preload("res://kart/stats/equilibre.tres"),
	preload("res://kart/stats/vitesse.tres"),
	preload("res://kart/stats/acceleration.tres"),
	preload("res://kart/stats/maniabilite.tres"),
]
const CHARACTERS: Array[CharacterDef] = [
	preload("res://abilities/personnages/fonceur.tres"),
	preload("res://abilities/personnages/gardien.tres"),
	preload("res://abilities/personnages/semeur.tres"),
	preload("res://abilities/personnages/noctambule.tres"),
	preload("res://abilities/personnages/artificier.tres"),
	preload("res://abilities/personnages/rembobineur.tres"),
	preload("res://abilities/personnages/fetard.tres"),
	preload("res://abilities/personnages/comete.tres"),
]
const TEST_DIR := "user://test_replay_playback"

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	var da := DirAccess.open(TEST_DIR)
	if da != null:
		da.list_dir_begin()
		while true:
			var entry := da.get_next()
			if entry.is_empty():
				break
			if not da.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR.path_join(entry)))
		da.list_dir_end()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))


func test_bot_race_with_items_and_ultis_replays_from_file_identically() -> void:
	await _check_bot_race_from_file(false)


func test_mixed_karts_slipstream_and_ultis_replay_from_file_identically() -> void:
	await _check_bot_race_from_file(true)


func _check_bot_race_from_file(mixed_karts: bool) -> void:
	var rules := Lab.ITEMS.duplicate() as ItemRules
	var fast_gauge := GaugeRules.new()
	fast_gauge.per_second = 0.035
	rules.gauge = fast_gauge

	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots.size():
		slots[i].character = CHARACTERS[i % CHARACTERS.size()]

	_race = Lab.build(self, slots, 19, rules, Lab.CIRCUIT)
	var manager := _race.manager
	var deck_model := ItemRules.DeckModel.MODEL_B if mixed_karts else ItemRules.DeckModel.CLASSIC
	manager.items.deck_model = deck_model
	manager.bot_decks = rules.ready_decks(deck_model)
	manager.slipstream_enabled = mixed_karts
	if mixed_karts:
		manager.bot_kart_types = KART_TYPES
	await wait_physics_frames(2)

	var items_used := [0]
	var ultis_used := [0]
	manager.items.item_used.connect(func(_s: int, _item: ItemDef) -> void: items_used[0] += 1)
	manager.abilities.ulti_used.connect(func(_s: int, _ulti: PowerDef) -> void: ultis_used[0] += 1)

	manager.start_race(1)
	var recorder := ReplayRecorder.new()
	recorder.begin(manager, [], RaceReplay.ITEMS_PRESET_PATH)
	var wake_ticks := _run_to_tick(manager, manager.tick + Simulation.ticks(90.0))
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "original bot race finishes")
	assert_gt(items_used[0], 0, "items were used")
	assert_gt(ultis_used[0], 0, "ultis were used")
	if mixed_karts:
		assert_gt(wake_ticks, 0, "at least one bot gained a slipstream bonus")

	var replay := recorder.build_replay()
	var recorded_types: Array[String] = []
	for kart: Kart in _race.karts:
		recorded_types.append(kart.stats.resource_path)
	var path := TEST_DIR.path_join("bots_items_ultis.json")
	assert_eq(replay.save_file(path), OK)
	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	var loaded := RaceReplay.load_file(path)
	assert_true(loaded.ok, loaded.error)
	var back := loaded.replay
	assert_true(back.completed)
	assert_eq(back.slipstream_enabled, mixed_karts)
	assert_eq(back.deck_model, deck_model)
	if mixed_karts:
		for type: KartStats in KART_TYPES:
			assert_has(recorded_types, type.resource_path, "the original race uses every kart type")
		for i: int in back.slots.size():
			assert_eq(back.slots[i].kart_stats_path, recorded_types[i], "slot keeps its kart type")

	var replay_slots := back.build_slots()
	var replay_rules := back.build_item_rules()
	_race = Lab.build(self, replay_slots, back.race_seed, replay_rules, back.track_def())
	_race.manager.items.deck_model = back.deck_model
	_race.manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR if back.colour_boxes \
			else RaceItems.FamilyChoice.BY_PLACE
	for i: int in _race.karts.size():
		var kart := _race.karts[i]
		kart.stats = replay_slots[i].kart_stats
		kart.apply_stats()
	await wait_physics_frames(2)

	var r_manager := _race.manager
	r_manager.slipstream_enabled = back.slipstream_enabled
	var r_items_used := [0]
	var r_ultis_used := [0]
	r_manager.items.item_used.connect(func(_s: int, _item: ItemDef) -> void: r_items_used[0] += 1)
	r_manager.abilities.ulti_used.connect(func(_s: int, _ulti: PowerDef) -> void: r_ultis_used[0] += 1)
	r_manager.tick = back.start_tick
	r_manager.start_race(back.laps, back.race_seed)
	var replay_wake_ticks := _run_to_tick(r_manager, back.end_tick)

	assert_eq(r_manager.phase, RaceManager.Phase.FINISHED)
	assert_eq(replay_wake_ticks, wake_ticks, "same number of ticks with an active slipstream bonus")
	assert_eq(r_items_used[0], items_used[0], "same item uses")
	assert_eq(r_ultis_used[0], ultis_used[0], "same ulti triggers")
	var check := back.verify(r_manager)
	assert_true(bool(check["standings_match"]), "same standings")
	assert_true(bool(check["times_match"]), "same finish times")
	assert_true(bool(check["hash_match"]), "same final state fingerprint")
	assert_true(bool(check["identical"]), "replay verified identical")

	# Guard the comparison: nudging a kart must make verify() detect a mismatch.
	_race.karts[0].state.velocity += Vector3(1.0, 0.0, 0.0)
	var tampered := back.verify(_race.manager)
	assert_false(bool(tampered["identical"]))
	assert_false(bool(tampered["hash_match"]))


func _run_to_tick(manager: RaceManager, end_tick: int) -> int:
	var wake_ticks := 0
	while manager.tick < end_tick and manager.phase != RaceManager.Phase.FINISHED:
		manager.step()
		if manager.slipstream_enabled:
			for kart: Kart in manager.karts:
				if kart.state.slipstream_ticks > Slipstream.BUILDUP_TICKS:
					wake_ticks += 1
					break
	return wake_ticks


func test_restarted_race_with_pendulum_replays_from_file_identically() -> void:
	var slots := Lab.bots(8, Lab.MEDIUM)
	_race = Lab.build(self, slots, 17, Lab.ITEMS, LIMITS)
	_race.manager.bot_decks = Lab.ITEMS.decks
	await wait_physics_frames(2)

	var manager := _race.manager
	# Simulate a restarted race whose tick does not start at zero.
	manager.tick = 137
	manager.start_race(1)
	var recorder := ReplayRecorder.new()
	recorder.begin(manager, [], RaceReplay.ITEMS_PRESET_PATH)
	assert_true(_race.run(120.0), "limits race finishes")

	var path := TEST_DIR.path_join("limits_restarted.json")
	assert_eq(recorder.build_replay().save_file(path), OK)
	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	var loaded := RaceReplay.load_file(path)
	assert_true(loaded.ok, loaded.error)
	var back := loaded.replay
	assert_eq(back.start_tick, 137)

	_race = Lab.build(self, back.build_slots(), back.race_seed, back.build_item_rules(), back.track_def())
	await wait_physics_frames(2)
	var r_manager := _race.manager
	r_manager.tick = back.start_tick
	r_manager.start_race(back.laps, back.race_seed)
	while r_manager.tick < back.end_tick:
		r_manager.step()

	var check := back.verify(r_manager)
	assert_true(bool(check["identical"]), "pendulum phase and finish match identically")
