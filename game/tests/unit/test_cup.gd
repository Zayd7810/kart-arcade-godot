extends GutTest
## Grand Prix cup unit tests:
## - CupDef loaded from coupe_essai.tres and custom .tres without code;
## - points table (12 places and fewer than 12 karts) and accumulation;
## - tie-breaker by better place in the most recent race;
## - deterministic per-race seeds;
## - reversed starting grid from race 2 onward and slot mapping.

const COUPE_ESSAI: CupDef = preload("res://cups/coupe_essai.tres")
const GRIS: TrackDef = preload("res://tracks/circuit_gris.tres")
const LIMITES: TrackDef = preload("res://tracks/circuit_limites.tres")
const ANGLES: TrackDef = preload("res://tracks/circuit_angles.tres")
const LOOPING: TrackDef = preload("res://tracks/essai_looping.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")

const TEST_DIR := "user://test_cup_unit"


func after_each() -> void:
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


func test_coupe_essai_tres_loads_with_four_alternating_tracks() -> void:
	assert_not_null(COUPE_ESSAI)
	assert_true(COUPE_ESSAI.is_valid())
	assert_eq(COUPE_ESSAI.display_name, "Coupe d'essai")
	assert_eq(COUPE_ESSAI.race_count(), 4)
	assert_eq(COUPE_ESSAI.tracks, [GRIS, LIMITES, GRIS, LIMITES] as Array[TrackDef])
	assert_eq(COUPE_ESSAI.laps, 0)
	assert_eq(COUPE_ESSAI.laps_for(0), GRIS.laps)
	assert_eq(COUPE_ESSAI.laps_for(1), LIMITES.laps)
	assert_eq(COUPE_ESSAI.laps_for(1, 1), 1)


func test_new_cup_loads_from_tres_without_code() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var path := TEST_DIR.path_join("coupe_perso.tres")
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file)
	file.store_string("""[gd_resource type="Resource" script_class="CupDef" load_steps=5 format=3]

[ext_resource type="Script" path="res://core/cup_def.gd" id="1_cup"]
[ext_resource type="Script" path="res://tracks/track_def.gd" id="2_track"]
[ext_resource type="Resource" path="res://tracks/circuit_angles.tres" id="3_angles"]
[ext_resource type="Resource" path="res://tracks/essai_looping.tres" id="4_loop"]

[resource]
script = ExtResource("1_cup")
display_name = "Coupe perso"
tracks = Array[ExtResource("2_track")]([ExtResource("3_angles"), ExtResource("4_loop")])
laps = 2
""")
	file.close()

	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as CupDef
	assert_not_null(loaded)
	assert_true(loaded.is_valid())
	assert_eq(loaded.display_name, "Coupe perso")
	assert_eq(loaded.race_count(), 2)
	assert_same(loaded.track_at(0), ANGLES)
	assert_same(loaded.track_at(1), LOOPING)
	assert_eq(loaded.laps, 2)
	assert_eq(loaded.laps_for(0), 2)


func test_points_table_and_fewer_than_12_karts() -> void:
	assert_eq(CupState.POINTS_BY_PLACE, [15, 12, 10, 8, 7, 6, 5, 4, 3, 2, 1, 0] as Array[int])
	for i: int in 12:
		assert_eq(CupState.points_for_place(i), CupState.POINTS_BY_PLACE[i])
	assert_eq(CupState.points_for_place(12), 0)
	assert_eq(CupState.points_for_place(-1), 0)

	var slots: Array[PlayerSlot] = []
	for i: int in 4:
		slots.append(PlayerSlot.bot(i, null, "Bot %d" % (i + 1)))
	var state := CupState.new()
	state.setup(COUPE_ESSAI, 10, slots)

	# Race 1 finishing order: slot 2 first, slot 0 second, slot 3 third, slot 1 fourth.
	state.record_race(PackedInt32Array([2, 0, 3, 1]))
	assert_eq(state.entrants[2].points, 15)
	assert_eq(state.entrants[0].points, 12)
	assert_eq(state.entrants[3].points, 10)
	assert_eq(state.entrants[1].points, 8)
	var ranked := state.standings()
	assert_eq(ranked[0].id, 2)
	assert_eq(ranked[1].id, 0)
	assert_eq(ranked[2].id, 3)
	assert_eq(ranked[3].id, 1)


func test_tiebreaker_prefers_better_finish_in_last_race() -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 4:
		slots.append(PlayerSlot.bot(i, null, "K%d" % i))
	var state := CupState.new()
	state.setup(COUPE_ESSAI, 7, slots)

	# Race 1: K0 1st (15), K1 2nd (12), K2 3rd (10), K3 4th (8).
	state.record_race(PackedInt32Array([0, 1, 2, 3]))
	assert_true(state.advance())
	# Reversed grid for Race 2 is [3, 2, 1, 0].
	assert_eq(state.grid_order(), [3, 2, 1, 0] as Array[int])

	# Race 2: grid slot 2 (K1) finishes 1st (+15 -> 27), grid slot 3 (K0) finishes 2nd (+12 -> 27),
	# grid slot 1 (K2) 3rd (+10 -> 20), grid slot 0 (K3) 4th (+8 -> 16).
	state.record_race(PackedInt32Array([2, 3, 1, 0]))
	assert_eq(state.entrants[0].points, 27)
	assert_eq(state.entrants[1].points, 27)
	assert_eq(state.entrants[0].last_race_place, 2)
	assert_eq(state.entrants[1].last_race_place, 1)

	var ranked := state.standings()
	assert_eq(ranked[0].id, 1, "tie broken by 1st place in last race")
	assert_eq(ranked[1].id, 0)


func test_race_seeds_are_deterministic_distinct_and_reproducible() -> void:
	var seeds_a: Array[int] = []
	var seeds_b: Array[int] = []
	for i: int in 4:
		var sa := CupState.race_seed_for(42, i)
		var sb := CupState.race_seed_for(42, i)
		assert_eq(sa, sb, "same cup seed & race index give identical race seed")
		assert_gt(sa, 0, "race seed must be positive for RaceManager.start_race")
		assert_false(seeds_a.has(sa), "each race in the cup gets a distinct seed")
		seeds_a.append(sa)
		seeds_b.append(CupState.race_seed_for(99, i))
	assert_ne(seeds_a, seeds_b, "different cup seeds give different race seeds")


func test_reversed_grid_keeps_entrant_identities_from_race_2_onward() -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 7:
		var bot := PlayerSlot.bot(i, null, "Bot %d" % i)
		bot.character = FONCEUR
		slots.append(bot)
	var human := PlayerSlot.new(7, PlayerSlot.Kind.LOCAL_HUMAN, InputSource.new(), 1, "Toi")
	human.character = GARDIEN
	slots.append(human)

	var state := CupState.new()
	state.setup(COUPE_ESSAI, 1, slots)
	assert_eq(state.grid_order(), [0, 1, 2, 3, 4, 5, 6, 7] as Array[int], "race 1 keeps initial grid")

	# Non-symmetric finish order: 1st = bot 2, 2nd = bot 0, 3rd = human (7), last = bot 5.
	state.record_race(PackedInt32Array([2, 0, 7, 1, 3, 4, 6, 5]))
	assert_true(state.advance())
	# Overall standings: [2, 0, 7, 1, 3, 4, 6, 5] -> reversed: [5, 6, 4, 3, 1, 7, 0, 2].
	assert_eq(state.grid_order(), [5, 6, 4, 3, 1, 7, 0, 2] as Array[int])
	var built := state.build_race_slots([InputSource.new()])
	assert_eq(built[0].display_name, "Bot 5", "overall last starts in pole position")
	assert_eq(built[5].display_name, "Toi", "human placed at reversed overall rank")
	assert_same(built[5].character, GARDIEN)
	assert_eq(built[7].display_name, "Bot 2", "overall leader starts last")
	assert_same(built[7].character, FONCEUR)
