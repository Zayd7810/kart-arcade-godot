class_name ProgressionState
extends RefCounted
## Structured progression state owned by PlayerProfile.
## Holds only plain Variant-compatible data (no simulation or UI references).

var initialized: bool = false
## stage_id (String) -> { "passed": bool, "best_points": int, "medal": int,
##   "attempts": int, "clears": int, "best_rewarded_medal": int }
var stage_results: Dictionary = {}
## Unique chapter IDs completed (all stages passed).
var completed_chapters: Array[String] = []
## Resource paths of unlocked CharacterDef.
var unlocked_drivers: Array[String] = []
## Resource paths of drivers specifically won in a 1v1 duel.
var duel_won_drivers: Array[String] = []
## Resource paths of unlocked KartStats.
var unlocked_kart_types: Array[String] = []
## chapter_id (String) -> Array[String] of unlocked ItemDef resource paths.
var unlocked_items_by_chapter: Dictionary = {}
## chapter_id (String) -> Array[String] of ItemDef resource paths currently "à l'essai".
var trial_items_by_chapter: Dictionary = {}
## stage_id (String) -> { "normal": bool, "gold": bool }
var opened_chests: Dictionary = {}
## chapter_id (String) for end-of-chapter mega chests already opened.
var opened_chapter_chests: Array[String] = []
## chapter_id (String) -> int count of chests opened without pulling the rare item.
var chests_since_rare: Dictionary = {}
var total_chests_opened: int = 0
## Cosmetic IDs owned by the player.
var owned_cosmetics: Array[String] = []
## Mastery counters: resource_path / ID -> int.
var item_mastery: Dictionary = {}
var driver_mastery: Dictionary = {}
var kart_mastery: Dictionary = {}
## Optional daily chest progress (when daily_chest_enabled is true in settings).
var daily_podiums: int = 0
var daily_chest_day: String = ""
var daily_chest_claimed: bool = false


func is_stage_passed(stage_id: StringName) -> bool:
	var key: String = String(stage_id)
	if not stage_results.has(key):
		return false
	var rec: Dictionary = stage_results[key] as Dictionary
	return bool(rec.get("passed", false))


func get_stage_best_points(stage_id: StringName) -> int:
	var key: String = String(stage_id)
	if not stage_results.has(key):
		return 0
	var rec: Dictionary = stage_results[key] as Dictionary
	return int(rec.get("best_points", 0))


func get_stage_medal(stage_id: StringName) -> int:
	var key: String = String(stage_id)
	if not stage_results.has(key):
		return StageDef.Medal.NONE
	var rec: Dictionary = stage_results[key] as Dictionary
	return clampi(int(rec.get("medal", StageDef.Medal.NONE)), StageDef.Medal.NONE, StageDef.Medal.GOLD)


func get_stage_record(stage_id: StringName) -> Dictionary:
	var key: String = String(stage_id)
	if not stage_results.has(key):
		return {}
	return (stage_results[key] as Dictionary).duplicate(true)


func is_chapter_completed(chapter_id: StringName) -> bool:
	return completed_chapters.has(String(chapter_id))


func is_driver_unlocked(driver_path: String) -> bool:
	return not driver_path.is_empty() and unlocked_drivers.has(driver_path)


func is_driver_won_in_duel(driver_path: String) -> bool:
	return not driver_path.is_empty() and duel_won_drivers.has(driver_path)


func is_kart_unlocked(kart_path: String) -> bool:
	return not kart_path.is_empty() and unlocked_kart_types.has(kart_path)


func is_item_unlocked(item_path: String) -> bool:
	if item_path.is_empty():
		return false
	for ch_key: Variant in unlocked_items_by_chapter.keys():
		var arr: Variant = unlocked_items_by_chapter[ch_key]
		if arr is Array and (arr as Array).has(item_path):
			return true
	return false


func get_chapter_unlocked_items(chapter_id: StringName) -> Array[String]:
	var result: Array[String] = []
	var key: String = String(chapter_id)
	if not unlocked_items_by_chapter.has(key):
		return result
	var raw: Variant = unlocked_items_by_chapter[key]
	if raw is Array:
		for entry: Variant in (raw as Array):
			if entry is String and not String(entry).is_empty():
				result.append(String(entry))
	return result


func get_all_unlocked_items() -> Array[String]:
	var result: Array[String] = []
	for ch_key: Variant in unlocked_items_by_chapter.keys():
		var raw: Variant = unlocked_items_by_chapter[ch_key]
		if raw is Array:
			for entry: Variant in (raw as Array):
				if entry is String and not String(entry).is_empty() and not result.has(String(entry)):
					result.append(String(entry))
	return result


func get_trial_items(chapter_id: StringName = &"") -> Array[String]:
	var result: Array[String] = []
	if not chapter_id.is_empty():
		var key: String = String(chapter_id)
		var raw: Variant = trial_items_by_chapter.get(key, [])
		if raw is Array:
			for entry: Variant in (raw as Array):
				if entry is String and not String(entry).is_empty():
					result.append(String(entry))
		return result
	for ch_key: Variant in trial_items_by_chapter.keys():
		var raw_any: Variant = trial_items_by_chapter[ch_key]
		if raw_any is Array:
			for entry: Variant in (raw_any as Array):
				if entry is String and not String(entry).is_empty() and not result.has(String(entry)):
					result.append(String(entry))
	return result


func is_item_on_trial(item_path: String, chapter_id: StringName = &"") -> bool:
	if item_path.is_empty():
		return false
	return get_trial_items(chapter_id).has(item_path)


func is_chest_opened(stage_id: StringName, kind: StringName) -> bool:
	var key: String = String(stage_id)
	if not opened_chests.has(key):
		return false
	var rec: Dictionary = opened_chests[key] as Dictionary
	return bool(rec.get(String(kind), false))


func is_chapter_chest_opened(chapter_id: StringName) -> bool:
	return opened_chapter_chests.has(String(chapter_id))


func get_chests_since_rare(chapter_id: StringName) -> int:
	return maxi(0, int(chests_since_rare.get(String(chapter_id), 0)))


func has_cosmetic(cosmetic_id: String) -> bool:
	return not cosmetic_id.is_empty() and owned_cosmetics.has(cosmetic_id)


func get_item_mastery(item_path: String) -> int:
	return maxi(0, int(item_mastery.get(item_path, 0)))


func get_driver_mastery(driver_path: String) -> int:
	return maxi(0, int(driver_mastery.get(driver_path, 0)))


func get_kart_mastery(kart_path: String) -> int:
	return maxi(0, int(kart_mastery.get(kart_path, 0)))


func to_dict() -> Dictionary:
	return {
		"initialized": initialized,
		"stage_results": stage_results.duplicate(true),
		"completed_chapters": _untyped_array(completed_chapters),
		"unlocked_drivers": _untyped_array(unlocked_drivers),
		"duel_won_drivers": _untyped_array(duel_won_drivers),
		"unlocked_kart_types": _untyped_array(unlocked_kart_types),
		"unlocked_items_by_chapter": unlocked_items_by_chapter.duplicate(true),
		"trial_items_by_chapter": trial_items_by_chapter.duplicate(true),
		"opened_chests": opened_chests.duplicate(true),
		"opened_chapter_chests": _untyped_array(opened_chapter_chests),
		"chests_since_rare": chests_since_rare.duplicate(true),
		"total_chests_opened": maxi(0, total_chests_opened),
		"owned_cosmetics": _untyped_array(owned_cosmetics),
		"item_mastery": item_mastery.duplicate(true),
		"driver_mastery": driver_mastery.duplicate(true),
		"kart_mastery": kart_mastery.duplicate(true),
		"daily_podiums": maxi(0, daily_podiums),
		"daily_chest_day": daily_chest_day,
		"daily_chest_claimed": daily_chest_claimed,
	}


static func _untyped_array(arr: Array[String]) -> Array:
	var out: Array = []
	for s: String in arr:
		out.append(s)
	return out


static func from_dict(data: Dictionary) -> ProgressionState:
	var state := ProgressionState.new()
	if data.get("initialized", false) is bool:
		state.initialized = bool(data.get("initialized", false))
	state.stage_results = _sanitize_stage_results(data.get("stage_results", {}))
	state.completed_chapters = _sanitize_string_array(data.get("completed_chapters", []))
	state.unlocked_drivers = _sanitize_string_array(data.get("unlocked_drivers", []))
	state.duel_won_drivers = _sanitize_string_array(data.get("duel_won_drivers", []))
	state.unlocked_kart_types = _sanitize_string_array(data.get("unlocked_kart_types", []))
	state.unlocked_items_by_chapter = _sanitize_string_array_dict(data.get("unlocked_items_by_chapter", {}))
	state.trial_items_by_chapter = _sanitize_string_array_dict(data.get("trial_items_by_chapter", {}))
	state.opened_chests = _sanitize_opened_chests(data.get("opened_chests", {}))
	state.opened_chapter_chests = _sanitize_string_array(data.get("opened_chapter_chests", []))
	state.chests_since_rare = _sanitize_int_dict(data.get("chests_since_rare", {}))
	if data.get("total_chests_opened", 0) is int:
		state.total_chests_opened = maxi(0, int(data.get("total_chests_opened", 0)))
	state.owned_cosmetics = _sanitize_string_array(data.get("owned_cosmetics", []))
	state.item_mastery = _sanitize_int_dict(data.get("item_mastery", {}))
	state.driver_mastery = _sanitize_int_dict(data.get("driver_mastery", {}))
	state.kart_mastery = _sanitize_int_dict(data.get("kart_mastery", {}))
	if data.get("daily_podiums", 0) is int:
		state.daily_podiums = maxi(0, int(data.get("daily_podiums", 0)))
	if data.get("daily_chest_day", "") is String:
		state.daily_chest_day = String(data.get("daily_chest_day", ""))
	if data.get("daily_chest_claimed", false) is bool:
		state.daily_chest_claimed = bool(data.get("daily_chest_claimed", false))
	return state


static func _sanitize_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (raw is Array):
		return out
	for entry: Variant in (raw as Array):
		if entry is String:
			var s: String = String(entry)
			if not s.is_empty() and not out.has(s):
				out.append(s)
	return out


static func _sanitize_string_array_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k: Variant in src.keys():
		if k is String:
			var arr: Array[String] = _sanitize_string_array(src[k])
			out[String(k)] = _untyped_array(arr)
	return out


static func _sanitize_int_dict(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k: Variant in src.keys():
		if k is String and src[k] is int:
			out[String(k)] = maxi(0, int(src[k]))
	return out


static func _sanitize_stage_results(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k: Variant in src.keys():
		if not (k is String) or not (src[k] is Dictionary):
			continue
		var d: Dictionary = src[k] as Dictionary
		out[String(k)] = {
			"passed": bool(d.get("passed", false)),
			"best_points": maxi(0, int(d.get("best_points", 0))),
			"medal": clampi(int(d.get("medal", StageDef.Medal.NONE)), StageDef.Medal.NONE, StageDef.Medal.GOLD),
			"attempts": maxi(0, int(d.get("attempts", 0))),
			"clears": maxi(0, int(d.get("clears", 0))),
			"best_rewarded_medal": clampi(int(d.get("best_rewarded_medal", StageDef.Medal.NONE)), StageDef.Medal.NONE, StageDef.Medal.GOLD),
		}
	return out


static func _sanitize_opened_chests(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k: Variant in src.keys():
		if not (k is String) or not (src[k] is Dictionary):
			continue
		var d: Dictionary = src[k] as Dictionary
		out[String(k)] = {
			"normal": bool(d.get("normal", false)),
			"gold": bool(d.get("gold", false)),
		}
	return out
