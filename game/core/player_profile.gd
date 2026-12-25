class_name PlayerProfile
extends RefCounted
## Persistent player profile stored in user://profil.cfg (ConfigFile).
## Read and written only by UI screens; never read by RaceManager or simulation.

const DEFAULT_PATH: String = "user://profil.cfg"
const FORMAT_VERSION: int = 2
const MIN_SUPPORTED_VERSION: int = 1
const SECTION: String = "profil"
const PROGRESSION_SECTION: String = "progression"

## Resource path of the selected CharacterDef (empty when none is chosen yet).
var driver_path: String = ""
var money: int = 0
## Legacy v1 dictionaries preserved for backwards compatibility and v1 migration.
var career: Dictionary = {}
var unlocks: Dictionary = {}
## Structured progression state (career, unlocks, chests, cosmetics, mastery).
var progression: ProgressionState = ProgressionState.new()


## Saves the profile at `path`. Creates parent directories if needed.
func save(path: String = DEFAULT_PATH) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var dir := path.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var file := ConfigFile.new()
	file.set_value(SECTION, "version", FORMAT_VERSION)
	file.set_value(SECTION, "driver_path", driver_path)
	file.set_value(SECTION, "money", maxi(0, money))
	file.set_value(SECTION, "career", career.duplicate(true))
	file.set_value(SECTION, "unlocks", unlocks.duplicate(true))
	if progression == null:
		progression = ProgressionState.new()
	var prog_dict: Dictionary = progression.to_dict()
	for key: Variant in prog_dict.keys():
		file.set_value(PROGRESSION_SECTION, String(key), prog_dict[key])
	return file.save(path)


## Loads a profile from `path`. Missing, corrupted, or unknown-version files
## safely return a fresh default profile without raising errors.
## Version 1 profiles are migrated in-memory to version 2 without losing data.
static func load_from(path: String = DEFAULT_PATH) -> PlayerProfile:
	var profile := PlayerProfile.new()
	if path.is_empty() or not FileAccess.file_exists(path):
		return profile
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.is_empty() or raw.has(0):
		return profile
	var text := raw.get_string_from_utf8()
	if text.is_empty() or not _looks_like_valid_cfg(text):
		return profile
	var file := ConfigFile.new()
	if file.parse(text) != OK or not file.has_section(SECTION):
		return profile
	var raw_version: Variant = file.get_value(SECTION, "version", -1)
	if not (raw_version is int):
		return profile
	var version: int = int(raw_version)
	if version < MIN_SUPPORTED_VERSION or version > FORMAT_VERSION:
		return profile
	var raw_driver: Variant = file.get_value(SECTION, "driver_path", "")
	if raw_driver is String:
		profile.driver_path = String(raw_driver)
	var raw_money: Variant = file.get_value(SECTION, "money", 0)
	if raw_money is int:
		profile.money = maxi(0, int(raw_money))
	var raw_career: Variant = file.get_value(SECTION, "career", {})
	if raw_career is Dictionary:
		profile.career = (raw_career as Dictionary).duplicate(true)
	var raw_unlocks: Variant = file.get_value(SECTION, "unlocks", {})
	if raw_unlocks is Dictionary:
		profile.unlocks = (raw_unlocks as Dictionary).duplicate(true)
	if version == 1:
		_migrate_from_v1(profile)
	elif file.has_section(PROGRESSION_SECTION):
		var prog_dict: Dictionary = {}
		for key: String in file.get_section_keys(PROGRESSION_SECTION):
			prog_dict[key] = file.get_value(PROGRESSION_SECTION, key)
		profile.progression = ProgressionState.from_dict(prog_dict)
	return profile


## Migrates a format v1 profile (driver_path, money, career, unlocks) into
## the v2 ProgressionState while preserving the legacy fields intact.
static func _migrate_from_v1(profile: PlayerProfile) -> void:
	var state := ProgressionState.new()
	if not profile.driver_path.is_empty():
		state.unlocked_drivers.append(profile.driver_path)
	for driver_key: String in ["drivers", "pilotes"]:
		if profile.unlocks.get(driver_key) is Array:
			for entry: Variant in (profile.unlocks[driver_key] as Array):
				if entry is String and not String(entry).is_empty() and not state.unlocked_drivers.has(String(entry)):
					state.unlocked_drivers.append(String(entry))
	for kart_key: String in ["karts", "kart_types"]:
		if profile.unlocks.get(kart_key) is Array:
			for entry: Variant in (profile.unlocks[kart_key] as Array):
				if entry is String and not String(entry).is_empty() and not state.unlocked_kart_types.has(String(entry)):
					state.unlocked_kart_types.append(String(entry))
	if profile.unlocks.get("cosmetics") is Array:
		for entry: Variant in (profile.unlocks["cosmetics"] as Array):
			if entry is String and not String(entry).is_empty() and not state.owned_cosmetics.has(String(entry)):
				state.owned_cosmetics.append(String(entry))
	if profile.unlocks.get("items") is Array:
		var migrated_items: Array = []
		for entry: Variant in (profile.unlocks["items"] as Array):
			if entry is String and not String(entry).is_empty() and not migrated_items.has(String(entry)):
				migrated_items.append(String(entry))
		if not migrated_items.is_empty():
			state.unlocked_items_by_chapter["v1_migrated"] = migrated_items
	if profile.career.get("completed_chapters") is Array:
		for entry: Variant in (profile.career["completed_chapters"] as Array):
			if entry is String and not String(entry).is_empty() and not state.completed_chapters.has(String(entry)):
				state.completed_chapters.append(String(entry))
	for stage_key: String in ["stages", "stage_results"]:
		if profile.career.get(stage_key) is Dictionary:
			state.stage_results = ProgressionState._sanitize_stage_results(profile.career[stage_key])
			break
	profile.progression = state


## Pre-validates ConfigFile text structure so truncated or random files never
## trigger engine ConfigFile::parse errors.
static func _looks_like_valid_cfg(text: String) -> bool:
	var in_string := false
	var escaped := false
	var brace_depth := 0
	var bracket_depth := 0
	for i: int in text.length():
		var ch := text[i]
		var code := text.unicode_at(i)
		if code < 32 and ch != "\n" and ch != "\r" and ch != "\t":
			return false
		if in_string:
			if escaped:
				escaped = false
			elif ch == "\\":
				escaped = true
			elif ch == "\"":
				in_string = false
		else:
			if ch == "\"":
				in_string = true
			elif ch == "{":
				brace_depth += 1
			elif ch == "}":
				brace_depth -= 1
				if brace_depth < 0:
					return false
			elif ch == "[":
				bracket_depth += 1
			elif ch == "]":
				bracket_depth -= 1
				if bracket_depth < 0:
					return false
	if in_string or escaped or brace_depth != 0 or bracket_depth != 0:
		return false
	var lines := text.split("\n")
	var has_section := false
	var depth := 0
	for raw_line: String in lines:
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with(";") or line.begins_with("#"):
			continue
		if depth == 0:
			if line.begins_with("[") and line.ends_with("]") and line.length() > 2:
				has_section = true
			elif not has_section:
				return false
			else:
				var eq := line.find("=")
				if eq <= 0 or eq == line.length() - 1:
					return false
				var key := line.substr(0, eq).strip_edges()
				var val := line.substr(eq + 1).strip_edges()
				if key.is_empty() or val.is_empty():
					return false
				if not (val.begins_with("\"") or val.begins_with("{") or val.begins_with("[")
						or val == "true" or val == "false" or val == "null" or val.is_valid_float()):
					return false
		depth += _structural_delta(line)
		if depth < 0:
			return false
	return has_section and depth == 0


static func _structural_delta(line: String) -> int:
	var delta := 0
	var in_str := false
	var esc := false
	for i: int in line.length():
		var ch := line[i]
		if in_str:
			if esc:
				esc = false
			elif ch == "\\":
				esc = true
			elif ch == "\"":
				in_str = false
		else:
			if ch == "\"":
				in_str = true
			elif ch == "{" or ch == "[":
				delta += 1
			elif ch == "}" or ch == "]":
				delta -= 1
	return delta
