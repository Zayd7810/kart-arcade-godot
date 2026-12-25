class_name TuningStore
extends RefCounted
## Reading, copying and saving the settings tuned in game (docs §7): the kart's
## KartStats, the player's camera and how the ulti gauges fill (GaugeRules);
## and the race choices of the level menu
## (how items are handed out) and each player's deck and character. The exported game cannot write into its
## own files, so tuned values live in the user folder (user://) and are read
## back at start; "Copier" puts them on the clipboard in .tres form, ready to
## become the defaults in kart/stats/.

const KART_PATH: String = "user://reglages_kart.tres"
const CAMERA_PATH: String = "user://reglages_camera.cfg"
const GAUGE_PATH: String = "user://reglages_jauge.tres"
## Sound volume (RaceAudio.set_volume), 0 to 1.
const SOUND_PATH: String = "user://reglages_son.cfg"
const SOUND_SECTION: String = "son"
## Graphics quality preset (GraphicsQuality.Level).
const QUALITY_PATH: String = "user://reglages_qualite.cfg"
const QUALITY_SECTION: String = "qualite"
const CAMERA_SECTION: String = "camera"
const RACE_PATH: String = "user://reglages_course.cfg"
const RACE_SECTION: String = "course"
const NETWORK_SECTION: String = "wifi"
## Decks go in the same file, one per player number (joueur_1 to joueur_4):
## the item file names, slot by slot (ItemDeck.item_names / item_names6).
const DECK_SECTION: String = "decks"
const DECK_A_SECTION: String = "decks_a"
const DECK_B_SECTION: String = "decks_b"
## Characters and kart types too, one per player number: each file's basename.
const CHARACTER_SECTION: String = "personnages"
const KART_TYPE_SECTION: String = "karts"


## Every script property of `object` with a numeric range, in declaration
## order: {name, min, max, step, group}. These become the settings sliders.
static func tunable_properties(object: Object) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var group := ""
	for property: Dictionary in object.get_property_list():
		var usage: int = property["usage"]
		if usage & PROPERTY_USAGE_GROUP:
			group = property["name"]
			continue
		if not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or property["hint"] != PROPERTY_HINT_RANGE:
			continue
		var bounds := String(property["hint_string"]).split(",")
		found.append({
			"name": property["name"],
			"min": bounds[0].to_float(),
			"max": bounds[1].to_float(),
			"step": bounds[2].to_float() if bounds.size() > 2 else 0.01,
			"group": group,
		})
	return found


## Copies every saved script property from `source` to `target`, so objects
## already in use (the kart's stats) change in place.
static func copy_values(source: Object, target: Object) -> void:
	for property: Dictionary in source.get_property_list():
		var usage: int = property["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
			target.set(property["name"], source.get(property["name"]))


## Loads tuned kart values saved at `path` into `stats`. False when there are
## none (first launch) or the file does not hold a KartStats.
static func load_kart(stats: KartStats, path: String = KART_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as KartStats
	if saved == null:
		return false
	copy_values(saved, stats)
	return true


static func save_kart(stats: KartStats, path: String = KART_PATH) -> Error:
	return ResourceSaver.save(stats.duplicate(), path)


## Loads tuned gauge values saved at `path` into `gauge`. False when there
## are none or the file does not hold a GaugeRules.
static func load_gauge(gauge: GaugeRules, path: String = GAUGE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as GaugeRules
	if saved == null:
		return false
	copy_values(saved, gauge)
	return true


static func save_gauge(gauge: GaugeRules, path: String = GAUGE_PATH) -> Error:
	return ResourceSaver.save(gauge.duplicate(), path)


static func load_camera(camera: ChaseCamera, path: String = CAMERA_PATH) -> bool:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return false
	for property: Dictionary in tunable_properties(camera):
		var name: String = property["name"]
		var value := float(file.get_value(CAMERA_SECTION, name, camera.get(name)))
		camera.set(name, clampf(value, property["min"], property["max"]))
	camera.follows_motion = bool(file.get_value(CAMERA_SECTION, "follows_motion", camera.follows_motion))
	return true


static func save_camera(camera: ChaseCamera, path: String = CAMERA_PATH) -> Error:
	var file := ConfigFile.new()
	for property: Dictionary in tunable_properties(camera):
		file.set_value(CAMERA_SECTION, property["name"], camera.get(property["name"]))
	file.set_value(CAMERA_SECTION, "follows_motion", camera.follows_motion)
	return file.save(path)


## Sets the sound effects volume saved at `path`. False when none is.
static func load_sound(path: String = SOUND_PATH) -> bool:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return false
	RaceAudio.set_volume(float(file.get_value(SOUND_SECTION, "bruitages", 1.0)))
	return true


static func save_sound(path: String = SOUND_PATH) -> Error:
	var file := ConfigFile.new()
	file.set_value(SOUND_SECTION, "bruitages", RaceAudio.volume())
	return file.save(path)


## Returns the saved graphics quality level, or the platform default when none
## is saved yet.
static func load_quality(path: String = QUALITY_PATH, fallback_os: String = OS.get_name()) -> int:
	var fallback := GraphicsQuality.default_level(fallback_os)
	var file := ConfigFile.new()
	if file.load(path) != OK or not file.has_section_key(QUALITY_SECTION, "niveau"):
		return fallback
	return GraphicsQuality.from_key(str(file.get_value(QUALITY_SECTION, "niveau", "")), fallback)


static func save_quality(level: int, path: String = QUALITY_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(QUALITY_SECTION, "niveau", GraphicsQuality.key_name(level))
	return file.save(path)


## Returns the saved render style (CartoonStyle.Style), or the default one.
static func load_style(path: String = QUALITY_PATH) -> int:
	var file := ConfigFile.new()
	if file.load(path) != OK or not file.has_section_key(QUALITY_SECTION, "style"):
		return CartoonStyle.DEFAULT_STYLE
	return CartoonStyle.from_key(str(file.get_value(QUALITY_SECTION, "style", "")))


## Saves the render style next to the quality level, keeping the other keys.
static func save_style(style: int, path: String = QUALITY_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(QUALITY_SECTION, "style", CartoonStyle.key_name(style))
	return file.save(path)


## The race choices saved at `path`: {"item_preset": int, "colour_boxes":
## bool, "deck_model": int, "track": String (path of its TrackDef), "stacked_views":
## bool (2 players one above the other), "slipstream": bool, "key_enabled": bool},
## each one only when saved.
static func load_race(path: String = RACE_PATH) -> Dictionary:
	var file := ConfigFile.new()
	var found := {}
	if file.load(path) != OK:
		return found
	for name: String in ["item_preset", "colour_boxes", "deck_model", "track", "stacked_views",
			"item_aim_hint_seen", "slipstream", "key_enabled", "duo"]:
		if file.has_section_key(RACE_SECTION, name):
			found[name] = file.get_value(RACE_SECTION, name)
	return found


## The deck model chosen (ItemRules.DeckModel).
static func save_deck_model(model: int, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(RACE_SECTION, "deck_model", model)
	return file.save(path)


static func load_network_name(path: String = RACE_PATH) -> String:
	var file := ConfigFile.new()
	file.load(path)
	var fallback := NetRaceConfig.clean_name(OS.get_environment("COMPUTERNAME"))
	if fallback.is_empty():
		fallback = "Joueur"
	var saved := NetRaceConfig.clean_name(str(file.get_value(NETWORK_SECTION, "nom", fallback)))
	return saved if not saved.is_empty() else fallback


static func save_network_name(player_name: String, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(NETWORK_SECTION, "nom", NetRaceConfig.clean_name(player_name))
	return file.save(path)


static func load_network_latency(path: String = RACE_PATH) -> NetLatencySim.Settings:
	var file := ConfigFile.new()
	file.load(path)
	return NetLatencySim.Settings.new(
			int(file.get_value(NETWORK_SECTION, "retard_ms", 0)),
			int(file.get_value(NETWORK_SECTION, "gigue_ms", 0)),
			int(file.get_value(NETWORK_SECTION, "perte_pct", 0)))


static func save_network_latency(latency: NetLatencySim.Settings, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(NETWORK_SECTION, "retard_ms", latency.delay_ms)
	file.set_value(NETWORK_SECTION, "gigue_ms", latency.jitter_ms)
	file.set_value(NETWORK_SECTION, "perte_pct", latency.loss_percent)
	return file.save(path)


## The circuit chosen, by the path of its TrackDef.
static func save_track(track_path: String, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(RACE_SECTION, "track", track_path)
	return file.save(path)


## How two players share the screen: one above the other, or side by side.
static func save_stacked_views(stacked: bool, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(RACE_SECTION, "stacked_views", stacked)
	return file.save(path)


static func save_item_aim_hint(path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(RACE_SECTION, "item_aim_hint_seen", true)
	return file.save(path)


## Whether slipstreaming behind other karts is active in races.
static func save_slipstream(enabled: bool, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(RACE_SECTION, "slipstream", enabled)
	return file.save(path)


static func save_key_enabled(enabled: bool, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(RACE_SECTION, "key_enabled", enabled)
	return file.save(path)


## Whether Duo (teams of two) is active in ordinary races and Grand Prix.
static func save_duo(enabled: bool, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(RACE_SECTION, "duo", enabled)
	return file.save(path)


static func save_race(item_preset: int, colour_boxes: bool, path: String = RACE_PATH) -> Error:
	var file := ConfigFile.new()
	# Whatever else the file holds (the decks) stays.
	file.load(path)
	file.set_value(RACE_SECTION, "item_preset", item_preset)
	file.set_value(RACE_SECTION, "colour_boxes", colour_boxes)
	return file.save(path)


static func _deck_section(model: int) -> String:
	match model:
		ItemRules.DeckModel.MODEL_A:
			return DECK_A_SECTION
		ItemRules.DeckModel.MODEL_B:
			return DECK_B_SECTION
	return DECK_SECTION


## The deck saved for each player number (index 0 for player 1), made of
## the items of `pool`: null for a player with none saved, or whose saved
## deck no longer holds (an item gone or of another family).
static func load_decks(pool: Array[ItemDef], path: String = RACE_PATH,
		model: int = ItemRules.DeckModel.CLASSIC) -> Array[ItemDeck]:
	var decks: Array[ItemDeck] = []
	decks.resize(PlayerSlot.MAX_LOCAL_PLAYERS)
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return decks
	var section := _deck_section(model)
	for player: int in decks.size():
		var key := "joueur_%d" % (player + 1)
		if not file.has_section_key(section, key):
			continue
		var names: Variant = file.get_value(section, key)
		if names is PackedStringArray or names is Array:
			decks[player] = ItemDeck.from_names(PackedStringArray(names), pool) \
					if model == ItemRules.DeckModel.CLASSIC \
					else ItemDeck.from_names6(PackedStringArray(names), pool, model)
	return decks


## Saves every deck of `decks` (index 0 for player 1; null ones skipped).
static func save_decks(decks: Array[ItemDeck], path: String = RACE_PATH,
		model: int = ItemRules.DeckModel.CLASSIC) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	var section := _deck_section(model)
	for player: int in decks.size():
		if decks[player] != null:
			var names := decks[player].item_names() if model == ItemRules.DeckModel.CLASSIC else decks[player].item_names6()
			file.set_value(section, "joueur_%d" % (player + 1), names)
	return file.save(path)


static func _load_saved_names(section: String, path: String) -> PackedStringArray:
	var names := PackedStringArray()
	names.resize(PlayerSlot.MAX_LOCAL_PLAYERS)
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return names
	for player: int in names.size():
		names[player] = str(file.get_value(section, "joueur_%d" % (player + 1), ""))
	return names


static func _save_resource_names(section: String, items: Array, path: String) -> Error:
	var file := ConfigFile.new()
	file.load(path)
	for player: int in items.size():
		var item := items[player] as Resource
		if item != null:
			file.set_value(section, "joueur_%d" % (player + 1),
					item.resource_path.get_file().get_basename())
	return file.save(path)


## The character saved for each player number (index 0 for player 1), one
## of `pool`: null for a player with none saved, or one no longer in `pool`.
static func load_characters(pool: Array[CharacterDef], path: String = RACE_PATH) -> Array[CharacterDef]:
	var characters: Array[CharacterDef] = []
	characters.resize(PlayerSlot.MAX_LOCAL_PLAYERS)
	var saved := _load_saved_names(CHARACTER_SECTION, path)
	for player: int in characters.size():
		for character: CharacterDef in pool:
			if saved[player] != "" and character.resource_path.get_file().get_basename() == saved[player]:
				characters[player] = character
	return characters


## Saves every character of `characters` (index 0 for player 1; null ones
## skipped).
static func save_characters(characters: Array[CharacterDef], path: String = RACE_PATH) -> Error:
	return _save_resource_names(CHARACTER_SECTION, characters, path)


## The kart type saved for each player number (index 0 for player 1), one
## of `pool`: null for a player with none saved, or one no longer in `pool`.
static func load_kart_types(pool: Array[KartStats], path: String = RACE_PATH) -> Array[KartStats]:
	var types: Array[KartStats] = []
	types.resize(PlayerSlot.MAX_LOCAL_PLAYERS)
	var saved := _load_saved_names(KART_TYPE_SECTION, path)
	for player: int in types.size():
		for kart_type: KartStats in pool:
			if saved[player] != "" and kart_type.resource_path.get_file().get_basename() == saved[player]:
				types[player] = kart_type
	return types


## Saves every kart type of `types` (index 0 for player 1; null ones skipped).
static func save_kart_types(types: Array[KartStats], path: String = RACE_PATH) -> Error:
	return _save_resource_names(KART_TYPE_SECTION, types, path)


## The tuned values as .tres lines ("max_speed = 26.0"), to paste into a
## file of kart/stats/ or into a message.
static func describe(stats: KartStats) -> String:
	var lines := PackedStringArray()
	for property: Dictionary in tunable_properties(stats):
		var name: String = property["name"]
		lines.append("%s = %s" % [name, var_to_str(stats.get(name))])
	return "\n".join(lines)
