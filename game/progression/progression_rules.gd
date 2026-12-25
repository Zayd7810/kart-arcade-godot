class_name ProgressionRules
extends RefCounted
## Pure, deterministic, UI-free career and reward logic.
## Reads all thresholds, money amounts, and [à trancher] options from data
## (ProgressionSettings / CareerDef / ChapterDef / StageDef) and uses only
## caller-supplied RandomNumberGenerator instances (never RaceManager).

const DEFAULT_SETTINGS_PATH: String = "res://progression/reglages_progression.tres"
const STARTING_CHAPTER_KEY: StringName = &"depart"


static func default_settings() -> ProgressionSettings:
	if ResourceLoader.exists(DEFAULT_SETTINGS_PATH):
		var loaded: ProgressionSettings = load(DEFAULT_SETTINGS_PATH) as ProgressionSettings
		if loaded != null:
			return loaded
	return ProgressionSettings.new()


## Populates a fresh profile from data-driven starting values in ProgressionSettings.
static func initialize_profile(profile: PlayerProfile, career_or_settings: Resource) -> void:
	if profile == null:
		return
	var settings: ProgressionSettings = _resolve_settings(career_or_settings as CareerDef, career_or_settings as ProgressionSettings)
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	if profile.progression.initialized:
		return
	profile.money = maxi(profile.money, settings.starting_money)
	for driver: CharacterDef in settings.starting_drivers:
		if driver != null and not driver.resource_path.is_empty():
			unlock_driver(profile, driver.resource_path)
	if profile.driver_path.is_empty() and not profile.progression.unlocked_drivers.is_empty():
		profile.driver_path = profile.progression.unlocked_drivers[0]
	for kart: KartStats in settings.starting_kart_types:
		if kart != null and not kart.resource_path.is_empty():
			unlock_kart_type(profile, kart.resource_path)
	for it: ItemDef in settings.starting_items:
		if it != null and not it.resource_path.is_empty():
			unlock_item(profile, it.resource_path, STARTING_CHAPTER_KEY)
	profile.progression.initialized = true


## Single entry point for applying the outcome of a career stage to `profile`.
## Returns a summary Dictionary of everything earned and unlocked in this call.
static func apply_stage_result(
	profile: PlayerProfile,
	stage: StageDef,
	result: Dictionary,
	career: CareerDef = null,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	assert(profile != null, "ProgressionRules.apply_stage_result requires a PlayerProfile.")
	assert(stage != null, "ProgressionRules.apply_stage_result requires a StageDef.")
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	var settings: ProgressionSettings = _resolve_settings(career, result.get("settings") as ProgressionSettings)
	var active_rng: RandomNumberGenerator = rng if rng != null else _local_rng()
	var chapter: ChapterDef = career.find_chapter_for_stage(stage.id) if career != null else null
	var chapter_id: StringName = chapter.id if chapter != null else &"hors_chapitre"

	var total_points: int = maxi(0, int(result.get("total_points", 0)))
	var medal: int = clampi(int(result["medal"]), StageDef.Medal.NONE, StageDef.Medal.GOLD) if result.has("medal") else stage.medal_for_points(total_points)
	var duel_won: bool = bool(result.get("duel_won", total_points >= stage.pass_points))
	var passed: bool = bool(result["passed"]) if result.has("passed") else stage.is_passed(total_points, duel_won)

	var prev_record: Dictionary = profile.progression.get_stage_record(stage.id)
	var was_passed: bool = bool(prev_record.get("passed", false))
	var first_clear: bool = passed and not was_passed
	var prev_best_points: int = int(prev_record.get("best_points", 0))
	var prev_best_medal: int = int(prev_record.get("medal", StageDef.Medal.NONE))
	var prev_rewarded_medal: int = int(prev_record.get("best_rewarded_medal", StageDef.Medal.NONE))

	var stage_money: int = 0
	var new_rewarded_medal: int = prev_rewarded_medal
	if first_clear:
		stage_money = stage.first_clear_money + settings.medal_bonus(medal)
		new_rewarded_medal = maxi(prev_rewarded_medal, medal)
	elif passed:
		var base_replay: int = stage.replay_money if stage.replay_money > 0 else roundi(float(stage.first_clear_money) * settings.replay_money_ratio)
		var medal_upgrade_bonus: int = maxi(0, settings.medal_bonus(medal) - settings.medal_bonus(prev_rewarded_medal))
		stage_money = base_replay + medal_upgrade_bonus
		new_rewarded_medal = maxi(prev_rewarded_medal, medal)
	else:
		stage_money = roundi(float(stage.first_clear_money) * settings.fail_money_ratio)

	profile.money += stage_money

	profile.progression.stage_results[String(stage.id)] = {
		"passed": was_passed or passed,
		"best_points": maxi(prev_best_points, total_points) if passed else prev_best_points,
		"medal": maxi(prev_best_medal, medal) if passed else prev_best_medal,
		"attempts": int(prev_record.get("attempts", 0)) + 1,
		"clears": int(prev_record.get("clears", 0)) + (1 if passed else 0),
		"best_rewarded_medal": new_rewarded_medal,
	}

	var newly_unlocked_drivers: Array[String] = []
	var newly_duel_won_drivers: Array[String] = []
	var newly_unlocked_karts: Array[String] = []
	var newly_unlocked_items: Array[String] = []
	var newly_trial_items: Array[String] = []
	var newly_unlocked_cosmetics: Array[String] = []
	var newly_completed_chapters: Array[String] = []
	var chests_earned: Array[Dictionary] = []
	var chest_money: int = 0
	var duplicate_cosmetic_money: int = 0
	var chapter_bonus_money: int = 0

	if passed:
		if stage.is_duel and stage.duel_driver != null:
			var duel_path: String = stage.duel_driver.resource_path
			if unlock_driver(profile, duel_path):
				newly_unlocked_drivers.append(duel_path)
			if record_duel_win(profile, duel_path):
				newly_duel_won_drivers.append(duel_path)
		if stage.unlock_driver != null:
			var drv_path: String = stage.unlock_driver.resource_path
			if unlock_driver(profile, drv_path):
				newly_unlocked_drivers.append(drv_path)
		if stage.unlock_kart != null:
			var krt_path: String = stage.unlock_kart.resource_path
			if unlock_kart_type(profile, krt_path):
				newly_unlocked_karts.append(krt_path)
		if stage.trial_item != null:
			var tr_path: String = stage.trial_item.resource_path
			if start_trial_item(profile, tr_path, chapter_id):
				newly_trial_items.append(tr_path)

		# Chests: normal on first pass, gold on first gold medal (both if gold on first pass).
		var stage_key: String = String(stage.id)
		var chest_state: Dictionary = (profile.progression.opened_chests.get(stage_key, {"normal": false, "gold": false}) as Dictionary).duplicate()
		var earn_normal: bool = first_clear and not bool(chest_state.get("normal", false))
		var earn_gold: bool = medal == StageDef.Medal.GOLD and not bool(chest_state.get("gold", false))

		if earn_normal:
			chest_state["normal"] = true
			profile.progression.opened_chests[stage_key] = chest_state
			var loot_normal: Dictionary = open_chest(profile, &"normal", chapter, career, settings, active_rng, stage)
			chests_earned.append(loot_normal)
			_accumulate_chest_loot(loot_normal, newly_unlocked_items, newly_unlocked_cosmetics)
			chest_money += int(loot_normal.get("money", 0))
			duplicate_cosmetic_money += int(loot_normal.get("duplicate_money", 0))

		if earn_gold:
			chest_state["gold"] = true
			profile.progression.opened_chests[stage_key] = chest_state
			var loot_gold: Dictionary = open_chest(profile, &"gold", chapter, career, settings, active_rng, stage)
			chests_earned.append(loot_gold)
			_accumulate_chest_loot(loot_gold, newly_unlocked_items, newly_unlocked_cosmetics)
			chest_money += int(loot_gold.get("money", 0))
			duplicate_cosmetic_money += int(loot_gold.get("duplicate_money", 0))

		# Chapter completion check.
		if chapter != null and not profile.progression.is_chapter_completed(chapter.id) and _is_chapter_cleared(profile, chapter):
			profile.progression.completed_chapters.append(String(chapter.id))
			newly_completed_chapters.append(String(chapter.id))
			if chapter.completion_money_bonus > 0:
				profile.money += chapter.completion_money_bonus
				chapter_bonus_money += chapter.completion_money_bonus
			if chapter.unlock_kart_type != null:
				var ch_kart_path: String = chapter.unlock_kart_type.resource_path
				if unlock_kart_type(profile, ch_kart_path):
					newly_unlocked_karts.append(ch_kart_path)
			if chapter.grants_mega_chest_on_complete and not profile.progression.is_chapter_chest_opened(chapter.id):
				profile.progression.opened_chapter_chests.append(String(chapter.id))
				var loot_mega: Dictionary = open_chest(profile, &"mega", chapter, career, settings, active_rng, stage)
				chests_earned.append(loot_mega)
				_accumulate_chest_loot(loot_mega, newly_unlocked_items, newly_unlocked_cosmetics)
				chest_money += int(loot_mega.get("money", 0))
				duplicate_cosmetic_money += int(loot_mega.get("duplicate_money", 0))

	# Mastery updates (optional fields in `result`).
	if result.get("item_hits") is Dictionary:
		var hits: Dictionary = result["item_hits"] as Dictionary
		for item_key: Variant in hits.keys():
			record_item_use(profile, String(item_key), int(hits[item_key]))
	if result.get("driver_path") is String and int(result.get("podium_count", 0)) > 0:
		record_driver_podium(profile, String(result["driver_path"]), int(result.get("podium_count", 0)))
	if result.get("kart_path") is String:
		var races_done: int = int(result.get("races_completed", stage.events.size()))
		if races_done > 0:
			record_kart_race(profile, String(result["kart_path"]), races_done)

	return {
		"stage_id": String(stage.id),
		"total_points": total_points,
		"medal": medal,
		"passed": passed,
		"first_clear": first_clear,
		"money_earned": stage_money + chest_money + duplicate_cosmetic_money + chapter_bonus_money,
		"stage_money": stage_money,
		"chest_money": chest_money,
		"chapter_bonus_money": chapter_bonus_money,
		"duplicate_cosmetic_money": duplicate_cosmetic_money,
		"chests_earned": chests_earned,
		"unlocked_drivers": newly_unlocked_drivers,
		"duel_won_drivers": newly_duel_won_drivers,
		"unlocked_karts": newly_unlocked_karts,
		"unlocked_items": newly_unlocked_items,
		"trial_items_added": newly_trial_items,
		"unlocked_cosmetics": newly_unlocked_cosmetics,
		"completed_chapters": newly_completed_chapters,
	}


## Opens a chest ("normal", "gold", "mega", "daily") using the caller's RNG.
static func open_chest(
	profile: PlayerProfile,
	chest_kind: StringName,
	chapter: ChapterDef,
	career: CareerDef,
	settings: ProgressionSettings,
	rng: RandomNumberGenerator,
	stage: StageDef = null
) -> Dictionary:
	assert(profile != null, "open_chest requires a PlayerProfile.")
	var active_settings: ProgressionSettings = _resolve_settings(career, settings)
	var active_rng: RandomNumberGenerator = rng if rng != null else _local_rng()
	if profile.progression == null:
		profile.progression = ProgressionState.new()

	var money: int = _roll_chest_money(chest_kind, active_settings, active_rng)
	profile.money += money
	profile.progression.total_chests_opened += 1

	var unlocked_items: Array[String] = []
	if chapter != null:
		unlocked_items = _roll_chest_items(profile, chest_kind, chapter, active_settings, active_rng, stage)

	var cosmetics_unlocked: Array[String] = []
	var duplicate_money: int = 0
	var cosmetic_id: String = _roll_chest_cosmetic(chest_kind, chapter, career, active_settings, active_rng)
	if not cosmetic_id.is_empty():
		if grant_cosmetic(profile, cosmetic_id):
			cosmetics_unlocked.append(cosmetic_id)
		else:
			duplicate_money = active_settings.duplicate_cosmetic_money
			profile.money += duplicate_money

	return {
		"kind": String(chest_kind),
		"money": money,
		"unlocked_items": unlocked_items,
		"cosmetics": cosmetics_unlocked,
		"duplicate_money": duplicate_money,
	}


## Quick race fixed reward proportional to race duration, plus optional daily chest.
static func apply_quick_race_result(
	profile: PlayerProfile,
	duration_seconds: float,
	podium: bool,
	settings: ProgressionSettings = null,
	day_key: String = "",
	chapter: ChapterDef = null,
	career: CareerDef = null,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	assert(profile != null, "apply_quick_race_result requires a PlayerProfile.")
	var active_settings: ProgressionSettings = _resolve_settings(career, settings)
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	var money_earned: int = roundi(maxf(0.0, duration_seconds) / 60.0 * float(active_settings.quick_race_money_per_minute))
	profile.money += money_earned

	var daily_chest: Dictionary = {}
	if active_settings.daily_chest_enabled:
		if not day_key.is_empty() and profile.progression.daily_chest_day != day_key:
			profile.progression.daily_chest_day = day_key
			profile.progression.daily_podiums = 0
			profile.progression.daily_chest_claimed = false
		if podium and not profile.progression.daily_chest_claimed:
			profile.progression.daily_podiums += 1
			if profile.progression.daily_podiums >= active_settings.daily_chest_podiums_required:
				profile.progression.daily_chest_claimed = true
				daily_chest = open_chest(profile, &"daily", chapter, career, active_settings, rng)

	return {
		"money_earned": money_earned + int(daily_chest.get("money", 0)) + int(daily_chest.get("duplicate_money", 0)),
		"daily_chest": daily_chest,
	}


static func unlock_driver(profile: PlayerProfile, driver_path: String) -> bool:
	if profile == null or driver_path.is_empty():
		return false
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	if profile.progression.unlocked_drivers.has(driver_path):
		return false
	profile.progression.unlocked_drivers.append(driver_path)
	return true


static func record_duel_win(profile: PlayerProfile, driver_path: String) -> bool:
	if profile == null or driver_path.is_empty():
		return false
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	if profile.progression.duel_won_drivers.has(driver_path):
		return false
	profile.progression.duel_won_drivers.append(driver_path)
	return true


static func unlock_kart_type(profile: PlayerProfile, kart_path: String) -> bool:
	if profile == null or kart_path.is_empty():
		return false
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	if profile.progression.unlocked_kart_types.has(kart_path):
		return false
	profile.progression.unlocked_kart_types.append(kart_path)
	return true


static func unlock_item(profile: PlayerProfile, item_path: String, chapter_id: StringName) -> bool:
	if profile == null or item_path.is_empty():
		return false
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	_remove_trial_item(profile.progression, item_path)
	if profile.progression.is_item_unlocked(item_path):
		return false
	var ch_key: String = String(chapter_id) if not chapter_id.is_empty() else String(STARTING_CHAPTER_KEY)
	var list: Array = []
	if profile.progression.unlocked_items_by_chapter.has(ch_key) and profile.progression.unlocked_items_by_chapter[ch_key] is Array:
		list = (profile.progression.unlocked_items_by_chapter[ch_key] as Array).duplicate()
	list.append(item_path)
	profile.progression.unlocked_items_by_chapter[ch_key] = list
	return true


static func start_trial_item(profile: PlayerProfile, item_path: String, chapter_id: StringName) -> bool:
	if profile == null or item_path.is_empty():
		return false
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	if profile.progression.is_item_unlocked(item_path):
		return false
	var ch_key: String = String(chapter_id) if not chapter_id.is_empty() else String(STARTING_CHAPTER_KEY)
	var list: Array = []
	if profile.progression.trial_items_by_chapter.has(ch_key) and profile.progression.trial_items_by_chapter[ch_key] is Array:
		list = (profile.progression.trial_items_by_chapter[ch_key] as Array).duplicate()
	if list.has(item_path):
		return false
	list.append(item_path)
	profile.progression.trial_items_by_chapter[ch_key] = list
	return true


static func grant_cosmetic(profile: PlayerProfile, cosmetic_id: String) -> bool:
	if profile == null or cosmetic_id.is_empty():
		return false
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	if profile.progression.owned_cosmetics.has(cosmetic_id):
		return false
	profile.progression.owned_cosmetics.append(cosmetic_id)
	return true


static func record_item_use(profile: PlayerProfile, item_path: String, count: int = 1) -> int:
	if profile == null or item_path.is_empty() or count <= 0:
		return 0
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	var updated: int = profile.progression.get_item_mastery(item_path) + count
	profile.progression.item_mastery[item_path] = updated
	return updated


static func record_driver_podium(profile: PlayerProfile, driver_path: String, count: int = 1) -> int:
	if profile == null or driver_path.is_empty() or count <= 0:
		return 0
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	var updated: int = profile.progression.get_driver_mastery(driver_path) + count
	profile.progression.driver_mastery[driver_path] = updated
	return updated


static func record_kart_race(profile: PlayerProfile, kart_path: String, count: int = 1) -> int:
	if profile == null or kart_path.is_empty() or count <= 0:
		return 0
	if profile.progression == null:
		profile.progression = ProgressionState.new()
	var updated: int = profile.progression.get_kart_mastery(kart_path) + count
	profile.progression.kart_mastery[kart_path] = updated
	return updated


## Returns mastery tier (0 = none, 1 = bronze, 2 = silver, 3 = gold) from settings thresholds.
static func mastery_tier(count: int, settings: ProgressionSettings = null) -> int:
	var active_settings: ProgressionSettings = settings if settings != null else default_settings()
	var tier: int = 0
	for threshold: int in active_settings.mastery_thresholds:
		if count >= threshold:
			tier += 1
	return tier


static func _resolve_settings(career: CareerDef, explicit_settings: ProgressionSettings) -> ProgressionSettings:
	if explicit_settings != null:
		return explicit_settings
	if career != null and career.settings != null:
		return career.settings
	return default_settings()


static func _local_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng


static func _is_chapter_cleared(profile: PlayerProfile, chapter: ChapterDef) -> bool:
	if chapter == null or chapter.stages.is_empty():
		return false
	for st: StageDef in chapter.stages:
		if st == null or not profile.progression.is_stage_passed(st.id):
			return false
	return true


static func _remove_trial_item(state: ProgressionState, item_path: String) -> void:
	for ch_key: Variant in state.trial_items_by_chapter.keys():
		var raw: Variant = state.trial_items_by_chapter[ch_key]
		if raw is Array:
			var arr: Array = (raw as Array).duplicate()
			if arr.has(item_path):
				arr.erase(item_path)
				state.trial_items_by_chapter[ch_key] = arr


static func _roll_chest_money(chest_kind: StringName, settings: ProgressionSettings, rng: RandomNumberGenerator) -> int:
	match chest_kind:
		&"gold":
			return rng.randi_range(settings.gold_chest_money_min, settings.gold_chest_money_max)
		&"mega":
			return rng.randi_range(settings.chapter_chest_money_min, settings.chapter_chest_money_max)
		&"daily":
			return settings.daily_chest_money_bonus
		_:
			return rng.randi_range(settings.normal_chest_money_min, settings.normal_chest_money_max)


static func _roll_chest_items(
	profile: PlayerProfile,
	chest_kind: StringName,
	chapter: ChapterDef,
	settings: ProgressionSettings,
	rng: RandomNumberGenerator,
	stage: StageDef
) -> Array[String]:
	var unlocked: Array[String] = []
	var ch_key: String = String(chapter.id)

	match settings.item_drop_mode:
		ProgressionSettings.ItemDropMode.GUARANTEED_AT_STAGES:
			if stage != null and stage.guaranteed_item != null:
				var gp: String = stage.guaranteed_item.resource_path
				if unlock_item(profile, gp, chapter.id):
					unlocked.append(gp)
			if chest_kind == &"mega":
				for it: ItemDef in chapter.chapter_items:
					if it != null and unlock_item(profile, it.resource_path, chapter.id):
						unlocked.append(it.resource_path)
		ProgressionSettings.ItemDropMode.RANDOM_POOL:
			var pool: Array[String] = _locked_chapter_item_paths(profile, chapter, true)
			var chance: float = 1.0 if chest_kind == &"mega" else (settings.gold_chest_item_chance if chest_kind == &"gold" else settings.normal_chest_item_chance)
			if not pool.is_empty() and rng.randf() <= chance:
				var picked: String = pool[rng.randi_range(0, pool.size() - 1)]
				if unlock_item(profile, picked, chapter.id):
					unlocked.append(picked)
		ProgressionSettings.ItemDropMode.GUARANTEED_WITH_RARE_PITY:
			var base_pool: Array[String] = _locked_chapter_item_paths(profile, chapter, false)
			if chest_kind == &"mega":
				for base_path: String in base_pool:
					if unlock_item(profile, base_path, chapter.id):
						unlocked.append(base_path)
			elif not base_pool.is_empty():
				var base_chance: float = settings.gold_chest_item_chance if chest_kind == &"gold" else settings.normal_chest_item_chance
				if rng.randf() <= base_chance:
					var base_pick: String = base_pool[rng.randi_range(0, base_pool.size() - 1)]
					if unlock_item(profile, base_pick, chapter.id):
						unlocked.append(base_pick)
			if chapter.rare_item != null and not profile.progression.is_item_unlocked(chapter.rare_item.resource_path):
				var since: int = profile.progression.get_chests_since_rare(chapter.id) + 1
				var guaranteed_pity: bool = since >= settings.rare_pity_threshold
				if guaranteed_pity or rng.randf() <= settings.rare_item_chance:
					var rare_path: String = chapter.rare_item.resource_path
					if unlock_item(profile, rare_path, chapter.id):
						unlocked.append(rare_path)
					profile.progression.chests_since_rare[ch_key] = 0
				else:
					profile.progression.chests_since_rare[ch_key] = since

	return unlocked


static func _locked_chapter_item_paths(profile: PlayerProfile, chapter: ChapterDef, include_rare: bool) -> Array[String]:
	var pool: Array[String] = []
	for it: ItemDef in chapter.chapter_items:
		if it != null and not it.resource_path.is_empty() and not profile.progression.is_item_unlocked(it.resource_path):
			pool.append(it.resource_path)
	if include_rare and chapter.rare_item != null and not chapter.rare_item.resource_path.is_empty():
		if not profile.progression.is_item_unlocked(chapter.rare_item.resource_path) and not pool.has(chapter.rare_item.resource_path):
			pool.append(chapter.rare_item.resource_path)
	return pool


static func _roll_chest_cosmetic(
	chest_kind: StringName,
	chapter: ChapterDef,
	career: CareerDef,
	settings: ProgressionSettings,
	rng: RandomNumberGenerator
) -> String:
	var guaranteed: bool = chest_kind == &"gold" or chest_kind == &"mega"
	if not guaranteed and rng.randf() > settings.normal_chest_cosmetic_chance:
		return ""
	var chapter_pool: PackedStringArray = chapter.chapter_cosmetics if chapter != null else PackedStringArray()
	var general_pool: PackedStringArray = career.general_cosmetics if career != null else PackedStringArray()
	if chest_kind == &"mega" and not chapter_pool.is_empty():
		return chapter_pool[rng.randi_range(0, chapter_pool.size() - 1)]
	var chapter_share: float = settings.gold_chest_chapter_cosmetic_share if chest_kind == &"gold" else settings.normal_chest_chapter_cosmetic_share
	var use_chapter: bool = not chapter_pool.is_empty() and (general_pool.is_empty() or rng.randf() <= chapter_share)
	if use_chapter:
		return chapter_pool[rng.randi_range(0, chapter_pool.size() - 1)]
	if not general_pool.is_empty():
		return general_pool[rng.randi_range(0, general_pool.size() - 1)]
	return ""


static func _accumulate_chest_loot(
	loot: Dictionary,
	unlocked_items: Array[String],
	unlocked_cosmetics: Array[String]
) -> void:
	for it_path: Variant in (loot.get("unlocked_items", []) as Array):
		var s: String = String(it_path)
		if not unlocked_items.has(s):
			unlocked_items.append(s)
	for cos_id: Variant in (loot.get("cosmetics", []) as Array):
		var c: String = String(cos_id)
		if not unlocked_cosmetics.has(c):
			unlocked_cosmetics.append(c)
