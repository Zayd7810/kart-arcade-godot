extends GutTest
## Unit tests for career data resources and ProgressionRules (pure, no UI, no RaceManager).

const CAREER_PATH := "res://progression/carriere_exemple.tres"
const SETTINGS_PATH := "res://progression/reglages_progression.tres"
const GRIS: TrackDef = preload("res://tracks/circuit_gris.tres")
const LIMITES: TrackDef = preload("res://tracks/circuit_limites.tres")
const BOUCLIER: ItemDef = preload("res://items/objets/bouclier.tres")
const DASH: ItemDef = preload("res://items/objets/dash.tres")
const FUSEE: ItemDef = preload("res://items/objets/fusee.tres")
const REMBOBINEUR: CharacterDef = preload("res://abilities/personnages/rembobineur.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const VITESSE: KartStats = preload("res://kart/stats/vitesse.tres")
const EQUILIBRE: KartStats = preload("res://kart/stats/equilibre.tres")


func _seeded_rng(seed_val: int = 42) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	return rng


func test_example_career_loads_and_references_valid_tracks_and_modes() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	assert_not_null(career, "carriere_exemple.tres loads")
	assert_true(career.is_valid(), "example career passes validation")
	assert_true(career.display_name.contains("exemple"), "example career clearly marked as example")
	assert_eq(career.chapters.size(), 1)

	var chapter: ChapterDef = career.chapters[0]
	assert_eq(chapter.stages.size(), 3, "example chapter has 3 stages")
	assert_true(chapter.note.to_lower().contains("exemple"))

	var seen_modes: Array[int] = []
	var seen_tracks: Array[TrackDef] = []
	for st: StageDef in chapter.stages:
		assert_true(st.is_valid())
		assert_true(st.display_name.to_lower().contains("exemple"))
		assert_not_null(st.bot_skill)
		for ev: StageEventDef in st.events:
			assert_not_null(ev.track)
			assert_true(RaceSession.TRACKS.has(ev.track), "track exists in RaceSession.TRACKS")
			assert_true(ev.mode >= StageEventDef.Mode.RACE and ev.mode <= StageEventDef.Mode.DUEL)
			if not seen_modes.has(ev.mode):
				seen_modes.append(ev.mode)
			if not seen_tracks.has(ev.track):
				seen_tracks.append(ev.track)

	assert_true(seen_tracks.has(GRIS), "uses circuit_gris")
	assert_true(seen_tracks.has(LIMITES), "uses circuit_limites")
	assert_true(seen_modes.has(StageEventDef.Mode.GRAND_PRIX), "includes Grand Prix")
	assert_true(seen_modes.has(StageEventDef.Mode.ELIMINATION), "includes Elimination")
	assert_true(seen_modes.has(StageEventDef.Mode.TIME_TRIAL), "includes Time Trial")


func test_initialize_profile_reads_starting_values_from_settings_data() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	var settings: ProgressionSettings = career.settings.duplicate(true) as ProgressionSettings
	settings.starting_money = 125

	var profile := PlayerProfile.new()
	ProgressionRules.initialize_profile(profile, settings)

	assert_eq(profile.money, 125)
	assert_true(profile.progression.initialized)
	assert_eq(profile.progression.unlocked_drivers.size(), settings.starting_drivers.size())
	assert_true(profile.progression.is_kart_unlocked(EQUILIBRE.resource_path))
	assert_eq(profile.progression.get_all_unlocked_items().size(), settings.starting_items.size())
	assert_false(profile.driver_path.is_empty())


func test_first_clear_gives_rewards_and_replay_gives_less_money() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	var stage: StageDef = career.chapters[0].stages[0]
	var profile := PlayerProfile.new()
	ProgressionRules.initialize_profile(profile, career)
	var start_money: int = profile.money

	# First clear with Silver medal.
	var first := ProgressionRules.apply_stage_result(
		profile,
		stage,
		{"total_points": stage.silver_points},
		career,
		_seeded_rng(10)
	)
	assert_true(bool(first["passed"]))
	assert_true(bool(first["first_clear"]))
	assert_eq(int(first["medal"]), StageDef.Medal.SILVER)
	assert_eq(int(first["stage_money"]), stage.first_clear_money + career.settings.medal_bonus(StageDef.Medal.SILVER))
	assert_eq((first["chests_earned"] as Array).size(), 1, "first pass below gold grants normal chest only")
	assert_eq((first["chests_earned"] as Array)[0]["kind"], "normal")
	assert_gt(profile.money, start_money)

	# Replay with same Silver medal: strictly less stage money and no second normal chest.
	var replay := ProgressionRules.apply_stage_result(
		profile,
		stage,
		{"total_points": stage.silver_points},
		career,
		_seeded_rng(11)
	)
	assert_true(bool(replay["passed"]))
	assert_false(bool(replay["first_clear"]))
	assert_lt(int(replay["stage_money"]), int(first["stage_money"]), "replay grants less money than first clear")
	assert_eq((replay["chests_earned"] as Array).size(), 0, "no chest on replay at same medal")


func test_gold_on_first_clear_grants_both_normal_and_gold_chests() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	var stage: StageDef = career.chapters[0].stages[0]
	var profile := PlayerProfile.new()
	ProgressionRules.initialize_profile(profile, career)

	var res := ProgressionRules.apply_stage_result(
		profile,
		stage,
		{"total_points": stage.gold_points},
		career,
		_seeded_rng(7)
	)
	assert_eq(int(res["medal"]), StageDef.Medal.GOLD)
	var chests: Array = res["chests_earned"] as Array
	assert_eq(chests.size(), 2, "gold on first clear opens both normal and gold chests")
	assert_eq(chests[0]["kind"], "normal")
	assert_eq(chests[1]["kind"], "gold")
	assert_true(profile.progression.is_chest_opened(stage.id, &"normal"))
	assert_true(profile.progression.is_chest_opened(stage.id, &"gold"))
	assert_false((res["unlocked_cosmetics"] as Array).is_empty(), "gold chest guarantees a cosmetic")

	# Replaying with gold does not re-open either chest.
	var replay := ProgressionRules.apply_stage_result(
		profile,
		stage,
		{"total_points": stage.gold_points},
		career,
		_seeded_rng(8)
	)
	assert_eq((replay["chests_earned"] as Array).size(), 0)


func test_unlock_driver_duel_kart_type_and_item() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	var chapter: ChapterDef = career.chapters[0]
	var profile := PlayerProfile.new()
	ProgressionRules.initialize_profile(profile, career)

	assert_false(profile.progression.is_driver_unlocked(REMBOBINEUR.resource_path))
	assert_false(profile.progression.is_kart_unlocked(VITESSE.resource_path))
	assert_false(profile.progression.is_item_unlocked(BOUCLIER.resource_path))

	# Clear all 3 stages: stage 3 is a duel awarding Horloger, chapter completion unlocks Vitesse + mega chest.
	for st: StageDef in chapter.stages:
		ProgressionRules.apply_stage_result(
			profile,
			st,
			{"total_points": st.gold_points, "duel_won": true},
			career,
			_seeded_rng(99)
		)

	assert_true(profile.progression.is_driver_unlocked(REMBOBINEUR.resource_path), "duel driver unlocked")
	assert_true(profile.progression.is_driver_won_in_duel(REMBOBINEUR.resource_path), "duel win recorded")
	assert_true(profile.progression.is_kart_unlocked(VITESSE.resource_path), "chapter kart tier unlocked")
	assert_true(profile.progression.is_chapter_completed(chapter.id), "chapter marked completed")
	assert_true(profile.progression.is_chapter_chest_opened(chapter.id), "chapter mega chest opened")
	assert_true(profile.progression.is_item_unlocked(BOUCLIER.resource_path), "chapter item unlocked")
	assert_true(profile.progression.is_item_unlocked(DASH.resource_path), "chapter item unlocked")


func test_trial_item_activates_and_clears_when_permanently_unlocked() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	var chapter: ChapterDef = career.chapters[0]
	var profile := PlayerProfile.new()
	ProgressionRules.initialize_profile(profile, career)

	assert_true(ProgressionRules.start_trial_item(profile, DASH.resource_path, chapter.id))
	assert_true(profile.progression.is_item_on_trial(DASH.resource_path, chapter.id))
	assert_false(profile.progression.is_item_unlocked(DASH.resource_path))

	# Unlocking the item permanently moves it out of trial into the chapter collection.
	assert_true(ProgressionRules.unlock_item(profile, DASH.resource_path, chapter.id))
	assert_true(profile.progression.is_item_unlocked(DASH.resource_path))
	assert_false(profile.progression.is_item_on_trial(DASH.resource_path, chapter.id))
	assert_true(profile.progression.get_chapter_unlocked_items(chapter.id).has(DASH.resource_path))


func test_mastery_counters_increment_and_resolve_tiers_from_settings() -> void:
	var settings := ResourceLoader.load(SETTINGS_PATH) as ProgressionSettings
	var profile := PlayerProfile.new()
	var item_path := BOUCLIER.resource_path
	var driver_path := FONCEUR.resource_path
	var kart_path := EQUILIBRE.resource_path

	ProgressionRules.record_item_use(profile, item_path, 25)
	ProgressionRules.record_driver_podium(profile, driver_path, 3)
	ProgressionRules.record_kart_race(profile, kart_path, 100)

	assert_eq(profile.progression.get_item_mastery(item_path), 25)
	assert_eq(profile.progression.get_driver_mastery(driver_path), 3)
	assert_eq(profile.progression.get_kart_mastery(kart_path), 100)
	assert_eq(ProgressionRules.mastery_tier(25, settings), 1, "25 reaches bronze")
	assert_eq(ProgressionRules.mastery_tier(100, settings), 2, "100 reaches silver")
	assert_eq(ProgressionRules.mastery_tier(300, settings), 3, "300 reaches gold")


func test_item_drop_mode_configurable_by_data_without_code_changes() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	var custom_career := career.duplicate(true) as CareerDef
	var custom_settings := career.settings.duplicate(true) as ProgressionSettings
	custom_settings.item_drop_mode = ProgressionSettings.ItemDropMode.GUARANTEED_AT_STAGES
	custom_career.settings = custom_settings

	var profile := PlayerProfile.new()
	ProgressionRules.initialize_profile(profile, custom_career)
	var stage1: StageDef = custom_career.chapters[0].stages[0]
	var res := ProgressionRules.apply_stage_result(
		profile,
		stage1,
		{"total_points": stage1.bronze_points},
		custom_career,
		_seeded_rng(1)
	)
	assert_true((res["unlocked_items"] as Array).has(stage1.guaranteed_item.resource_path))

	# Mode C rare pity threshold works deterministically with caller RNG.
	var pity_settings := career.settings.duplicate(true) as ProgressionSettings
	pity_settings.item_drop_mode = ProgressionSettings.ItemDropMode.GUARANTEED_WITH_RARE_PITY
	pity_settings.rare_item_chance = 0.0
	pity_settings.rare_pity_threshold = 3
	var p2 := PlayerProfile.new()
	for i: int in 2:
		ProgressionRules.open_chest(p2, &"normal", custom_career.chapters[0], custom_career, pity_settings, _seeded_rng(100 + i))
		assert_false(p2.progression.is_item_unlocked(FUSEE.resource_path), "not yet at pity threshold")
	ProgressionRules.open_chest(p2, &"normal", custom_career.chapters[0], custom_career, pity_settings, _seeded_rng(103))
	assert_true(p2.progression.is_item_unlocked(FUSEE.resource_path), "pity triggers at chest 3")


func test_progression_scripts_have_no_access_to_race_manager() -> void:
	var files: Array[String] = [
		"res://core/player_profile.gd",
		"res://progression/progression_settings.gd",
		"res://progression/stage_event_def.gd",
		"res://progression/stage_def.gd",
		"res://progression/chapter_def.gd",
		"res://progression/career_def.gd",
		"res://progression/progression_state.gd",
		"res://progression/progression_rules.gd",
	]
	for path: String in files:
		var content: String = FileAccess.get_file_as_string(path)
		assert_false(content.is_empty(), "%s readable" % path)
		# Strip comments before checking references to RaceManager.
		var code_only := ""
		for line: String in content.split("\n"):
			var trimmed := line.strip_edges()
			if not trimmed.begins_with("#"):
				code_only += line + "\n"
		assert_false(code_only.contains("RaceManager"), "%s never touches RaceManager" % path)


func test_replay_upgrade_to_gold_grants_only_gold_chest_and_medal_diff() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	var stage: StageDef = career.chapters[0].stages[0]
	var profile := PlayerProfile.new()
	ProgressionRules.initialize_profile(profile, career)

	# First pass: Bronze (grants normal chest + bronze medal bonus).
	var first := ProgressionRules.apply_stage_result(
		profile, stage, {"total_points": stage.bronze_points}, career, _seeded_rng(1)
	)
	assert_eq((first["chests_earned"] as Array).size(), 1)
	assert_true(profile.progression.is_chest_opened(stage.id, &"normal"))
	assert_false(profile.progression.is_chest_opened(stage.id, &"gold"))

	# Replay with Gold: grants ONLY gold chest + replay money + (gold - bronze) bonus.
	var second := ProgressionRules.apply_stage_result(
		profile, stage, {"total_points": stage.gold_points}, career, _seeded_rng(2)
	)
	var chests: Array = second["chests_earned"] as Array
	assert_eq(chests.size(), 1)
	assert_eq(chests[0]["kind"], "gold")
	var expected_replay := roundi(float(stage.first_clear_money) * career.settings.replay_money_ratio)
	var expected_bonus := career.settings.medal_bonus(StageDef.Medal.GOLD) - career.settings.medal_bonus(StageDef.Medal.BRONZE)
	assert_eq(int(second["stage_money"]), expected_replay + expected_bonus)


func test_duplicate_cosmetic_converts_to_money_and_quick_race_scales_with_duration() -> void:
	var career := ResourceLoader.load(CAREER_PATH) as CareerDef
	var dup_career := career.duplicate(true) as CareerDef
	var dup_chapter := career.chapters[0].duplicate(true) as ChapterDef
	dup_chapter.chapter_cosmetics = PackedStringArray(["unique_skin"])
	dup_career.general_cosmetics = PackedStringArray()
	dup_career.chapters = [dup_chapter]

	var profile := PlayerProfile.new()
	ProgressionRules.grant_cosmetic(profile, "unique_skin")
	var before_money: int = profile.money
	var loot := ProgressionRules.open_chest(
		profile, &"gold", dup_chapter, dup_career, dup_career.settings, _seeded_rng(5)
	)
	assert_eq((loot["cosmetics"] as Array).size(), 0)
	assert_eq(int(loot["duplicate_money"]), dup_career.settings.duplicate_cosmetic_money)
	assert_eq(profile.money, before_money + int(loot["money"]) + dup_career.settings.duplicate_cosmetic_money)

	# Quick race duration scaling + configurable daily chest.
	var qr_settings := dup_career.settings.duplicate(true) as ProgressionSettings
	qr_settings.daily_chest_enabled = true
	qr_settings.daily_chest_podiums_required = 2
	var qr_profile := PlayerProfile.new()
	var qr1 := ProgressionRules.apply_quick_race_result(qr_profile, 120.0, true, qr_settings, "2026-12-02", dup_chapter, dup_career, _seeded_rng(1))
	assert_eq(int(qr1["money_earned"]), qr_settings.quick_race_money_per_minute * 2)
	assert_true((qr1["daily_chest"] as Dictionary).is_empty())
	var qr2 := ProgressionRules.apply_quick_race_result(qr_profile, 60.0, true, qr_settings, "2026-12-02", dup_chapter, dup_career, _seeded_rng(2))
	assert_false((qr2["daily_chest"] as Dictionary).is_empty(), "daily chest awarded on Nth podium")
