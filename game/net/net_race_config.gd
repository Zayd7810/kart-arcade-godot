class_name NetRaceConfig
extends RefCounted
## The complete grid and settings sent by the host at the start.

const SETTINGS_TYPES: Dictionary = {
	"track_path": TYPE_STRING, "laps": TYPE_INT, "item_preset": TYPE_INT,
	"colour_boxes": TYPE_BOOL, "deck_model": TYPE_INT, "slipstream": TYPE_BOOL,
	"bot_level": TYPE_INT,
}
const MAX_NAME_LENGTH: int = 32
const ITEM_FOLDER: String = "res://items/objets/"

static var _item_files: PackedStringArray

var protocol: int = NetLobby.PROTOCOL
var track_path: String
var laps: int = 3
var item_preset: int = 0
var colour_boxes: bool = false
var deck_model: int = 0
var slipstream: bool = false
var bot_level: int = 1
var race_seed: int = 0
var players: Array[Dictionary] = []


func to_dict() -> Dictionary:
	var data := settings_dict()
	data["protocol"] = protocol
	data["race_seed"] = race_seed
	var roster: Array[Dictionary] = []
	for player: Dictionary in players:
		roster.append(player_dict(player))
	data["players"] = roster
	return data


func settings_dict() -> Dictionary:
	return {
		"track_path": track_path, "laps": laps, "item_preset": item_preset,
		"colour_boxes": colour_boxes, "deck_model": deck_model, "slipstream": slipstream,
		"bot_level": bot_level,
	}


static func from_dict(data: Dictionary) -> NetRaceConfig:
	if typeof(data.get("protocol")) != TYPE_INT or data["protocol"] != NetLobby.PROTOCOL:
		return null
	if typeof(data.get("race_seed")) != TYPE_INT or data["race_seed"] < 0:
		return null
	var config := from_settings(data)
	if config == null:
		return null
	var roster := read_roster(data.get("players"))
	if roster.is_empty():
		return null
	config.race_seed = data["race_seed"]
	config.players = roster
	return config


static func from_settings(data: Dictionary) -> NetRaceConfig:
	for key: String in SETTINGS_TYPES:
		if typeof(data.get(key)) != SETTINGS_TYPES[key]:
			return null
	if resource_index(RaceSession.TRACKS, data["track_path"]) < 0 \
			or not int(data["laps"]) in range(1, 10) \
			or not int(data["item_preset"]) in range(RaceSession.ITEM_PRESETS.size()) \
			or not int(data["deck_model"]) in range(ItemRules.DeckModel.size()) \
			or not int(data["bot_level"]) in range(RaceSession.SKILLS.size()):
		return null
	var config := NetRaceConfig.new()
	for key: String in SETTINGS_TYPES:
		config.set(key, data[key])
	return config


static func read_roster(value: Variant) -> Array[Dictionary]:
	var roster: Array[Dictionary] = []
	if not value is Array or value.is_empty() or value.size() > RaceSession.KART_COUNT:
		return roster
	var ids: Array[int] = []
	for entry: Variant in value:
		if not entry is Dictionary or not valid_player(entry):
			return []
		var id: int = entry["peer_id"]
		if ids.has(id) or (roster.is_empty() and id != 1):
			return []
		ids.append(id)
		roster.append(player_dict(entry))
	return roster


static func player_dict(player: Dictionary) -> Dictionary:
	return {"peer_id": player["peer_id"], "name": player["name"],
		"character_path": player["character_path"], "kart_stats_path": player["kart_stats_path"],
		"decks": player["decks"].duplicate()}


static func valid_player(player: Dictionary) -> bool:
	if typeof(player.get("peer_id")) != TYPE_INT or player["peer_id"] <= 0:
		return false
	for key: String in ["name", "character_path", "kart_stats_path"]:
		if typeof(player.get(key)) != TYPE_STRING:
			return false
	var player_name: String = player["name"]
	return not player_name.is_empty() and player_name == clean_name(player_name) \
			and resource_index(RaceSession.CHARACTERS, player["character_path"]) >= 0 \
			and resource_index(RaceSession.KART_TYPES, player["kart_stats_path"]) >= 0 \
			and valid_decks(player.get("decks"))


## Send each saved model so a change of model in the room keeps each player’s choice.
static func deck_paths(deck: ItemDeck, model: int) -> PackedStringArray:
	var paths := PackedStringArray()
	if deck == null:
		return paths
	var classic := model == ItemRules.DeckModel.CLASSIC
	for i: int in (ItemDeck.Slot.size() if classic else ItemDeck.Slot6.size()):
		var item := deck.item(i) if classic else deck.item6(i)
		paths.append(item.resource_path if item != null else "")
	return paths


static func read_deck(paths: PackedStringArray, model: int) -> ItemDeck:
	var classic := model == ItemRules.DeckModel.CLASSIC
	if paths.size() != (ItemDeck.Slot.size() if classic else ItemDeck.Slot6.size()):
		return null
	var deck := ItemDeck.new()
	for i: int in paths.size():
		var item := read_item(paths[i])
		if item == null:
			return null
		if classic:
			deck.put(i, item)
		else:
			deck.put6(i, item)
	return deck if (deck.is_valid() if classic else deck.is_valid6(model)) else null


static func valid_decks(value: Variant) -> bool:
	if not value is Array or value.size() != ItemRules.DeckModel.size():
		return false
	for model: int in ItemRules.DeckModel.size():
		var paths: Variant = value[model]
		if not paths is PackedStringArray or (not paths.is_empty() and read_deck(paths, model) == null):
			return false
	return true


static func empty_decks() -> Array[PackedStringArray]:
	return [PackedStringArray(), PackedStringArray(), PackedStringArray()]


static func read_item(path: String) -> ItemDef:
	if not path.begins_with(ITEM_FOLDER):
		return null
	if _item_files.is_empty():
		_item_files = ResourceLoader.list_directory(ITEM_FOLDER)
	var file := path.trim_prefix(ITEM_FOLDER)
	if not file.ends_with(".tres") or not _item_files.has(file):
		return null
	return load(path) as ItemDef


static func read_power(path: String) -> PowerDef:
	if path.begins_with(ITEM_FOLDER):
		return read_item(path)
	for character: CharacterDef in RaceSession.CHARACTERS:
		if character.ulti != null and character.ulti.resource_path == path:
			return character.ulti
	return null


static func resource_index(catalogue: Array, path: String) -> int:
	for index: int in catalogue.size():
		var resource: Resource = catalogue[index]
		if resource.resource_path == path:
			return index
	return -1


static func clean_name(value: String) -> String:
	return value.replace("|", " ").replace("\n", " ").replace("\r", " ").strip_edges() \
			.left(MAX_NAME_LENGTH).strip_edges()
