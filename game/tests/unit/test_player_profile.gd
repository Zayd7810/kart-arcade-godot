extends GutTest
## Unit tests for PlayerProfile persistence and tolerance to missing/corrupted files.

const TEST_PROFILE := "user://test_player_profile.cfg"


func before_each() -> void:
	_cleanup()


func after_each() -> void:
	_cleanup()


func _cleanup() -> void:
	if FileAccess.file_exists(TEST_PROFILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE))


func test_default_values_and_missing_file_return_fresh_profile() -> void:
	var fresh := PlayerProfile.new()
	assert_eq(fresh.driver_path, "")
	assert_eq(fresh.money, 0)
	assert_eq(fresh.career, {})
	assert_eq(fresh.unlocks, {})

	var missing := PlayerProfile.load_from("user://absent_test_player_profile.cfg")
	assert_eq(missing.driver_path, "")
	assert_eq(missing.money, 0)
	assert_eq(missing.career, {})
	assert_eq(missing.unlocks, {})


func test_save_and_reload_round_trips_all_fields() -> void:
	var saved := PlayerProfile.new()
	saved.driver_path = "res://abilities/personnages/gardien.tres"
	saved.money = 450
	saved.career = {"chapter": 2, "step": 3}
	saved.unlocks = {"karts": ["vitesse"]}
	assert_eq(saved.save(TEST_PROFILE), OK)
	assert_true(FileAccess.file_exists(TEST_PROFILE))

	var loaded := PlayerProfile.load_from(TEST_PROFILE)
	assert_eq(loaded.driver_path, "res://abilities/personnages/gardien.tres")
	assert_eq(loaded.money, 450)
	assert_eq(loaded.career, {"chapter": 2, "step": 3})
	assert_eq(loaded.unlocks, {"karts": ["vitesse"]})


func test_corrupted_random_bytes_and_truncated_text_return_fresh_profile() -> void:
	var f_bin := FileAccess.open(TEST_PROFILE, FileAccess.WRITE)
	f_bin.store_buffer(PackedByteArray([0, 255, 13, 99, 17, 0, 42, 200, 128]))
	f_bin.close()
	var from_bin := PlayerProfile.load_from(TEST_PROFILE)
	assert_eq(from_bin.driver_path, "")
	assert_eq(from_bin.money, 0)
	assert_eq(from_bin.career, {})
	assert_eq(from_bin.unlocks, {})

	var f_trunc := FileAccess.open(TEST_PROFILE, FileAccess.WRITE)
	f_trunc.store_string("[profil]\nversion=1\ndriver_path=\"res://abilities/personnages/fonceur")
	f_trunc.close()
	var from_trunc := PlayerProfile.load_from(TEST_PROFILE)
	assert_eq(from_trunc.driver_path, "")
	assert_eq(from_trunc.money, 0)


func test_unknown_version_returns_fresh_profile() -> void:
	var file := ConfigFile.new()
	file.set_value(PlayerProfile.SECTION, "version", PlayerProfile.FORMAT_VERSION + 99)
	file.set_value(PlayerProfile.SECTION, "driver_path", "res://abilities/personnages/fonceur.tres")
	file.set_value(PlayerProfile.SECTION, "money", 999)
	assert_eq(file.save(TEST_PROFILE), OK)

	var loaded := PlayerProfile.load_from(TEST_PROFILE)
	assert_eq(loaded.driver_path, "")
	assert_eq(loaded.money, 0)
	assert_eq(loaded.career, {})
	assert_eq(loaded.unlocks, {})


func test_v2_progression_fields_round_trip_identically() -> void:
	var saved := PlayerProfile.new()
	saved.driver_path = "res://abilities/personnages/fonceur.tres"
	saved.money = 725
	var p := saved.progression
	p.initialized = true
	p.stage_results = {
		"exemple_etape_1": {
			"passed": true,
			"best_points": 28,
			"medal": StageDef.Medal.GOLD,
			"attempts": 2,
			"clears": 1,
			"best_rewarded_medal": StageDef.Medal.GOLD,
		},
	}
	p.completed_chapters = ["exemple_chapitre_1"]
	p.unlocked_drivers = ["res://abilities/personnages/fonceur.tres", "res://abilities/personnages/horloger.tres"]
	p.duel_won_drivers = ["res://abilities/personnages/horloger.tres"]
	p.unlocked_kart_types = ["res://kart/stats/equilibre.tres", "res://kart/stats/vitesse.tres"]
	p.unlocked_items_by_chapter = {
		"depart": ["res://items/objets/projectile.tres", "res://items/objets/turbo.tres"],
		"exemple_chapitre_1": ["res://items/objets/bouclier.tres"],
	}
	p.trial_items_by_chapter = {
		"exemple_chapitre_1": ["res://items/objets/dash.tres"],
	}
	p.opened_chests = {
		"exemple_etape_1": {"normal": true, "gold": true},
	}
	p.opened_chapter_chests = ["exemple_chapitre_1"]
	p.chests_since_rare = {"exemple_chapitre_1": 4}
	p.total_chests_opened = 3
	p.owned_cosmetics = ["peinture_exemple_or", "klaxon_exemple_retro"]
	p.item_mastery = {"res://items/objets/projectile.tres": 27}
	p.driver_mastery = {"res://abilities/personnages/fonceur.tres": 5}
	p.kart_mastery = {"res://kart/stats/equilibre.tres": 12}
	p.daily_podiums = 2
	p.daily_chest_day = "2026-12-02"
	p.daily_chest_claimed = false

	assert_eq(saved.save(TEST_PROFILE), OK)
	var loaded := PlayerProfile.load_from(TEST_PROFILE)
	var lp := loaded.progression
	assert_eq(loaded.driver_path, saved.driver_path)
	assert_eq(loaded.money, 725)
	assert_true(lp.initialized)
	assert_eq(lp.stage_results, p.stage_results)
	assert_eq(lp.completed_chapters, p.completed_chapters)
	assert_eq(lp.unlocked_drivers, p.unlocked_drivers)
	assert_eq(lp.duel_won_drivers, p.duel_won_drivers)
	assert_eq(lp.unlocked_kart_types, p.unlocked_kart_types)
	assert_eq(lp.unlocked_items_by_chapter, p.unlocked_items_by_chapter)
	assert_eq(lp.trial_items_by_chapter, p.trial_items_by_chapter)
	assert_eq(lp.opened_chests, p.opened_chests)
	assert_eq(lp.opened_chapter_chests, p.opened_chapter_chests)
	assert_eq(lp.chests_since_rare, p.chests_since_rare)
	assert_eq(lp.total_chests_opened, 3)
	assert_eq(lp.owned_cosmetics, p.owned_cosmetics)
	assert_eq(lp.item_mastery, p.item_mastery)
	assert_eq(lp.driver_mastery, p.driver_mastery)
	assert_eq(lp.kart_mastery, p.kart_mastery)
	assert_eq(lp.daily_podiums, 2)
	assert_eq(lp.daily_chest_day, "2026-12-02")
	assert_false(lp.daily_chest_claimed)


func test_migration_from_format_v1_preserves_all_fields() -> void:
	var v1 := ConfigFile.new()
	v1.set_value(PlayerProfile.SECTION, "version", 1)
	v1.set_value(PlayerProfile.SECTION, "driver_path", "res://abilities/personnages/gardien.tres")
	v1.set_value(PlayerProfile.SECTION, "money", 340)
	v1.set_value(PlayerProfile.SECTION, "career", {"completed_chapters": ["c0"]})
	v1.set_value(PlayerProfile.SECTION, "unlocks", {
		"karts": ["res://kart/stats/vitesse.tres"],
		"drivers": ["res://abilities/personnages/semeur.tres"],
		"cosmetics": ["peinture_exemple_rouge"],
	})
	assert_eq(v1.save(TEST_PROFILE), OK)

	var migrated := PlayerProfile.load_from(TEST_PROFILE)
	assert_eq(migrated.driver_path, "res://abilities/personnages/gardien.tres")
	assert_eq(migrated.money, 340)
	assert_eq(migrated.career, {"completed_chapters": ["c0"]})
	assert_true(migrated.progression.is_driver_unlocked("res://abilities/personnages/gardien.tres"))
	assert_true(migrated.progression.is_driver_unlocked("res://abilities/personnages/semeur.tres"))
	assert_true(migrated.progression.is_kart_unlocked("res://kart/stats/vitesse.tres"))
	assert_true(migrated.progression.has_cosmetic("peinture_exemple_rouge"))
	assert_true(migrated.progression.is_chapter_completed(&"c0"))

	# Saving migrated profile writes current format version and reloads cleanly.
	assert_eq(migrated.save(TEST_PROFILE), OK)
	var after_save := PlayerProfile.load_from(TEST_PROFILE)
	assert_eq(after_save.driver_path, "res://abilities/personnages/gardien.tres")
	assert_eq(after_save.money, 340)
	assert_true(after_save.progression.is_driver_unlocked("res://abilities/personnages/gardien.tres"))
	assert_true(after_save.progression.is_kart_unlocked("res://kart/stats/vitesse.tres"))


func test_minimal_v1_profile_migrates_cleanly() -> void:
	var v1 := ConfigFile.new()
	v1.set_value(PlayerProfile.SECTION, "version", 1)
	v1.set_value(PlayerProfile.SECTION, "driver_path", "")
	v1.set_value(PlayerProfile.SECTION, "money", 80)
	v1.set_value(PlayerProfile.SECTION, "career", {})
	v1.set_value(PlayerProfile.SECTION, "unlocks", {})
	assert_eq(v1.save(TEST_PROFILE), OK)

	var migrated := PlayerProfile.load_from(TEST_PROFILE)
	assert_eq(migrated.money, 80)
	assert_eq(migrated.driver_path, "")
	assert_eq(migrated.progression.unlocked_drivers, [] as Array[String])
	assert_eq(migrated.progression.stage_results, {})
