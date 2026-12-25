extends GutTest
## Unit tests for RaceReplay JSON format (step 6, docs §4.3):
## - lossless write + read round trip (metadata, settings, slots, exact inputs);
## - compact change-only input storage;
## - clean refusal with message for older, newer, corrupt or incomplete files.

const TEST_DIR := "user://test_replay_format"
const CIRCUIT_LIMITS := "res://tracks/circuit_limites.tres"
const CIRCUIT_GRIS := "res://tracks/circuit_gris.tres"
const FONCEUR := "res://abilities/personnages/fonceur.tres"
const GARDIEN := "res://abilities/personnages/gardien.tres"
const MEDIUM_SKILL := "res://input/bots/moyen.tres"
const CLASSIC_DECK := preload("res://items/decks/classique.tres")
const MODEL_A_DECK := preload("res://items/decks/modele_a/equilibre_a.tres")


func after_each() -> void:
	_remove_dir(TEST_DIR)


func _remove_dir(dir_path: String) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	while true:
		var entry := da.get_next()
		if entry.is_empty():
			break
		if not da.current_is_dir():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path.path_join(entry)))
	da.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path))


func test_file_write_and_read_round_trip_is_lossless() -> void:
	var replay := RaceReplay.new()
	replay.created_at = "28/11/2026 14:30"
	replay.race_seed = 42
	replay.start_tick = 120
	replay.tick_count = 200
	replay.end_tick = 320
	replay.completed = true
	replay.track_path = CIRCUIT_LIMITS
	replay.track_name = "Circuit des limites"
	replay.laps = 2
	replay.has_items = true
	replay.item_preset_path = RaceReplay.COMPETITION_PRESET_PATH
	replay.has_custom_rules_items = true
	replay.custom_rules_items = ["res://items/objets/projectile.tres", "res://items/objets/ricochet.tres"]
	replay.has_rules_scalars = true
	replay.unparried_attacks = false
	replay.strong_chance = 0.15
	replay.strong_full_gap = 8.0
	replay.roulette_time = 1.0
	replay.box_respawn_time = 1.5
	replay.colour_boxes = true
	replay.deck_model = ItemRules.DeckModel.MODEL_A
	replay.aim_back_enabled = true
	replay.kart_stats_diff = {"max_speed": 28.5, "chassis_size": Vector3(1.2, 0.5, 1.85)}
	replay.gauge_rules_diff = {"per_second": 0.0125, "hit": 0.2}

	var human := RaceReplay.SlotInfo.new()
	human.kind = PlayerSlot.Kind.LOCAL_HUMAN
	human.local_player_number = 1
	human.display_name = "Toi"
	human.color = Color(0.85, 0.22, 0.2, 1.0)
	human.character_path = FONCEUR
	human.deck_name = MODEL_A_DECK.display_name
	human.deck_six = true
	for item: ItemDef in MODEL_A_DECK.items6():
		human.deck_items.append(item.resource_path)

	var bot := RaceReplay.SlotInfo.new()
	bot.kind = PlayerSlot.Kind.BOT
	bot.local_player_number = 0
	bot.display_name = "Bleu"
	bot.color = Color(0.2, 0.45, 0.95, 1.0)
	bot.character_path = GARDIEN
	bot.skill_path = MEDIUM_SKILL
	bot.deck_name = CLASSIC_DECK.display_name
	bot.deck_six = false
	for item: ItemDef in CLASSIC_DECK.items():
		bot.deck_items.append(item.resource_path)

	replay.slots = [human, bot]

	# Non-trivial IEEE-754 floats to verify zero precision loss across JSON.
	var in_a := KartInput.create(0.3333333333333333, 0.0, -0.7777777777777778, true, false, true, true)
	var in_b := KartInput.create(1.0, 0.1415926535897932, 0.6543210987654321, false, true, false, true, true)
	replay.input_changes = [
		[
			[0, in_a.throttle, in_a.brake, in_a.steer, RaceReplay.encode_flags(in_a)],
			[55, in_b.throttle, in_b.brake, in_b.steer, RaceReplay.encode_flags(in_b)],
		],
		[
			[10, 1.0, 0.0, 0.25, 0],
		],
	]
	replay.standings = PackedInt32Array([1, 0])
	replay.finish_order = PackedInt32Array([1, 0])
	replay.finish_times = PackedFloat64Array([41.12345678901234, 42.98765432109876])
	replay.best_lap_times = PackedFloat64Array([20.11111111111111, 21.22222222222222])
	replay.final_hash = "abc123def456"

	var path := TEST_DIR.path_join("round_trip.json")
	assert_eq(replay.save_file(path), OK)
	var loaded := RaceReplay.load_file(path)
	assert_true(loaded.ok, loaded.error)
	var back := loaded.replay
	assert_not_null(back)
	assert_eq(back.version, RaceReplay.FORMAT_VERSION)
	assert_eq(back.created_at, replay.created_at)
	assert_eq(back.race_seed, 42)
	assert_eq(back.start_tick, 120)
	assert_eq(back.tick_count, 200)
	assert_eq(back.end_tick, 320)
	assert_true(back.completed)
	assert_eq(back.track_path, CIRCUIT_LIMITS)
	assert_eq(back.laps, 2)
	assert_true(back.colour_boxes)
	assert_eq(back.deck_model, ItemRules.DeckModel.MODEL_A)
	assert_false(back.unparried_attacks)
	assert_eq(back.custom_rules_items, replay.custom_rules_items)
	assert_eq(back.kart_stats_diff["max_speed"], 28.5)
	assert_eq(back.kart_stats_diff["chassis_size"], Vector3(1.2, 0.5, 1.85))
	assert_eq(back.gauge_rules_diff["per_second"], 0.0125)
	assert_eq(back.standings, replay.standings)
	assert_eq(back.finish_order, replay.finish_order)
	assert_eq(back.finish_times, replay.finish_times)
	assert_eq(back.best_lap_times, replay.best_lap_times)
	assert_eq(back.final_hash, replay.final_hash)

	var built_slots := back.build_slots()
	assert_eq(built_slots.size(), 2)
	assert_eq(built_slots[0].kind, PlayerSlot.Kind.LOCAL_HUMAN)
	assert_eq(built_slots[0].local_player_number, 1)
	assert_eq(built_slots[0].character.resource_path, FONCEUR)
	assert_true(built_slots[0].deck.is_valid6(ItemRules.DeckModel.MODEL_A))
	assert_eq(built_slots[1].kind, PlayerSlot.Kind.BOT)
	assert_true(built_slots[1].deck.matches(CLASSIC_DECK))

	var src0 := built_slots[0].input_source as ReplayInputSource
	assert_eq(src0.frame_count(), 200)
	assert_true(src0.poll(120).equals(in_a), "bit-exact float input at start_tick")
	assert_true(src0.poll(174).equals(in_a), "held across unchanged ticks")
	assert_true(src0.poll(175).equals(in_b), "bit-exact change at tick + 55")
	assert_true(src0.poll(319).equals(in_b), "held until last tick")
	assert_true(src0.poll(320).is_neutral(), "past end returns neutral")
	# Restarting playback from start_tick works identically.
	assert_true(src0.poll(120).equals(in_a), "re-polling from start_tick resets cursor")

	var src1 := built_slots[1].input_source as ReplayInputSource
	assert_true(src1.poll(125).is_neutral(), "before first change is neutral")
	assert_true(src1.poll(130).equals(KartInput.create(1.0, 0.0, 0.25)))


func test_compact_recorder_stores_only_input_changes() -> void:
	var manager: RaceManager = add_child_autofree(RaceManager.new())
	var hold := KartInput.create(1.0, 0.0, -0.5, true)
	var frames: Array[KartInput] = []
	for i: int in 40:
		frames.append(hold.copy())
	var slots: Array[PlayerSlot] = [
		PlayerSlot.local_human(0, 1, ReplayInputSource.new(frames)),
	]
	manager.setup(1, slots)
	var recorder := ReplayRecorder.new()
	recorder.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	for i: int in 40:
		manager.step()
	var built := recorder.build_replay()
	assert_eq(built.tick_count, 40)
	assert_eq((built.input_changes[0] as Array).size(), 1, "40 identical ticks compress to 1 change entry")
	var src := built.input_source(0)
	for i: int in 40:
		assert_true(src.poll(i).equals(hold))


func test_older_or_invalid_replay_files_are_refused_cleanly_with_a_message() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))

	var old_path := TEST_DIR.path_join("old.json")
	_write_raw(old_path, JSON.stringify({
		"format": "projet-kart-replay",
		"version": RaceReplay.FORMAT_VERSION - 1,
		"race_seed": 1,
		"start_tick": 0,
		"tick_count": 10,
		"track_path": CIRCUIT_GRIS,
		"laps": 1,
	}))
	var old_res := RaceReplay.load_file(old_path)
	assert_false(old_res.ok, "older version must be refused")
	assert_null(old_res.replay)
	assert_string_contains(old_res.error.to_lower(), "ancienne")

	var future_path := TEST_DIR.path_join("future.json")
	_write_raw(future_path, JSON.stringify({"version": RaceReplay.FORMAT_VERSION + 1}))
	var future_res := RaceReplay.load_file(future_path)
	assert_false(future_res.ok)
	assert_ne(future_res.error, "")

	var no_ver_path := TEST_DIR.path_join("no_version.json")
	_write_raw(no_ver_path, JSON.stringify({"race_seed": 1}))
	var no_ver_res := RaceReplay.load_file(no_ver_path)
	assert_false(no_ver_res.ok)
	assert_ne(no_ver_res.error, "")

	var bad_json_path := TEST_DIR.path_join("corrupt.json")
	_write_raw(bad_json_path, "{not valid json")
	var bad_json_res := RaceReplay.load_file(bad_json_path)
	assert_false(bad_json_res.ok)
	assert_ne(bad_json_res.error, "")

	var missing_track_path := TEST_DIR.path_join("missing_track.json")
	_write_raw(missing_track_path, JSON.stringify({
		"version": RaceReplay.FORMAT_VERSION,
		"race_seed": 1,
		"start_tick": 0,
		"tick_count": 0,
		"track_path": "res://tracks/circuit_inexistant.tres",
		"laps": 1,
		"rules": {"has_items": false},
		"slots": [{"kind": 1}],
		"inputs": [[]],
		"expected": {"end_tick": 0, "standings": [0], "finish_times": [-1.0], "final_hash": "x"},
	}))
	var missing_track_res := RaceReplay.load_file(missing_track_path)
	assert_false(missing_track_res.ok)
	assert_string_contains(missing_track_res.error, "Circuit introuvable")

	var absent_res := RaceReplay.load_file(TEST_DIR.path_join("does_not_exist.json"))
	assert_false(absent_res.ok)
	assert_ne(absent_res.error, "")


func _write_raw(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()
