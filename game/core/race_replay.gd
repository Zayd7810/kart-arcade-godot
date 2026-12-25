class_name RaceReplay
extends RefCounted
## Serialisable replay of a complete or partial race (step 6, docs §4.3).
## Stored as compact JSON in user://replays/: format version, race seed,
## circuit, rules and settings, slots (players & bots: characters, decks,
## bot skills), compact KartInput change records per kart, and expected
## final standings, times and state fingerprint for verification.

const FORMAT_VERSION: int = 1
const REPLAY_DIR: String = "user://replays"

const FLAG_DRIFT: int = 1
const FLAG_USE_ITEM: int = 2
const FLAG_USE_ABILITY: int = 4
const FLAG_AIM_ITEM_BACK: int = 8
const FLAG_LOOK_BACK: int = 16

const ITEMS_PRESET_PATH: String = "res://items/regles/entre_amis.tres"
const COMPETITION_PRESET_PATH: String = "res://items/regles/competition.tres"


class SlotInfo:
	extends RefCounted
	var kind: PlayerSlot.Kind = PlayerSlot.Kind.BOT
	var local_player_number: int = 0
	var display_name: String = ""
	var color: Color = Color.WHITE
	var character_path: String = ""
	var skill_path: String = ""
	var kart_stats_path: String = ""
	var kart_stats_diff: Dictionary[String, Variant] = {}
	var deck_name: String = ""
	var deck_six: bool = false
	var deck_items: Array[String] = []
	var team: int = -1


class Summary:
	extends RefCounted
	var path: String = ""
	var file_name: String = ""
	var valid: bool = false
	var error: String = ""
	var version: int = -1
	var created_at: String = ""
	var track_name: String = ""
	var laps: int = 0
	var elimination_enabled: bool = false
	var kart_count: int = 0
	var duration_seconds: float = 0.0
	var winner_name: String = ""


class LoadResult:
	extends RefCounted
	var ok: bool = false
	var error: String = ""
	var replay: RaceReplay


var version: int = FORMAT_VERSION
var created_at: String = ""
var race_seed: int = 0
var start_tick: int = 0
var tick_count: int = 0
var track_path: String = ""
var track_name: String = ""
var laps: int = 1

var has_items: bool = true
var item_preset_path: String = ""
var custom_rules_items: Array[String] = []
var has_custom_rules_items: bool = false
var unparried_attacks: bool = true
var strong_chance: float = 0.5
var strong_full_gap: float = 6.0
var roulette_time: float = 1.0
var box_respawn_time: float = 1.0
var has_rules_scalars: bool = false
var colour_boxes: bool = false
var deck_model: int = ItemRules.DeckModel.CLASSIC
var aim_back_enabled: bool = true
var slipstream_enabled: bool = false
var elimination_enabled: bool = false
var elimination_interval_ticks: int = Simulation.ticks(EliminationState.INTERVAL_SECONDS)
var key_enabled: bool = false
var duo_enabled: bool = false

var kart_stats_diff: Dictionary[String, Variant] = {}
var gauge_rules_diff: Dictionary[String, float] = {}
var slots: Array[SlotInfo] = []
## Per slot: Array of [rel_tick: int, throttle: float, brake: float, steer: float, flags: int].
var input_changes: Array[Array] = []

var end_tick: int = 0
var completed: bool = false
var standings := PackedInt32Array()
var finish_order := PackedInt32Array()
var finish_times := PackedFloat64Array()
var best_lap_times := PackedFloat64Array()
var final_hash: String = ""


## Serialises this replay into a JSON-safe Dictionary.
func to_dict() -> Dictionary:
	var encoded_slots: Array[Dictionary] = []
	for info: SlotInfo in slots:
		var slot_dict := {
			"kind": int(info.kind),
			"local_player_number": info.local_player_number,
			"display_name": info.display_name,
			"color": [
				_encode_float(info.color.r),
				_encode_float(info.color.g),
				_encode_float(info.color.b),
				_encode_float(info.color.a),
			],
			"character_path": info.character_path,
			"skill_path": info.skill_path,
			"kart_stats_path": info.kart_stats_path,
			"deck_name": info.deck_name,
			"deck_six": info.deck_six,
			"deck_items": info.deck_items.duplicate(),
		}
		if not info.kart_stats_diff.is_empty():
			slot_dict["kart_stats"] = _encode_stats_dict(info.kart_stats_diff)
		if info.team >= 0:
			slot_dict["team"] = info.team
		encoded_slots.append(slot_dict)
	var encoded_stats := _encode_stats_dict(kart_stats_diff)
	var encoded_gauge: Dictionary = {}
	for key: String in gauge_rules_diff:
		encoded_gauge[key] = _encode_float(gauge_rules_diff[key])
	var encoded_inputs: Array = []
	for slot_changes: Array in input_changes:
		var encoded_slot: Array = []
		for raw_entry: Variant in slot_changes:
			var e: Array = raw_entry
			encoded_slot.append([
				int(e[0]),
				_encode_float(float(e[1])),
				_encode_float(float(e[2])),
				_encode_float(float(e[3])),
				int(e[4]),
			])
		encoded_inputs.append(encoded_slot)
	var encoded_finish_times: Array = []
	for t: float in finish_times:
		encoded_finish_times.append(_encode_float(t))
	var encoded_best_laps: Array = []
	for t: float in best_lap_times:
		encoded_best_laps.append(_encode_float(t))
	var rules_dict := {
		"has_items": has_items,
		"item_preset_path": item_preset_path,
		"colour_boxes": colour_boxes,
		"deck_model": deck_model,
		"aim_back_enabled": aim_back_enabled,
		"slipstream_enabled": slipstream_enabled,
		"key_enabled": key_enabled,
	}
	if elimination_enabled:
		rules_dict["elimination_enabled"] = true
		rules_dict["elimination_interval_ticks"] = elimination_interval_ticks
	if duo_enabled:
		rules_dict["duo_enabled"] = true
	if has_custom_rules_items:
		rules_dict["custom_rules_items"] = custom_rules_items.duplicate()
	if has_rules_scalars:
		rules_dict["unparried_attacks"] = unparried_attacks
		rules_dict["strong_chance"] = _encode_float(strong_chance)
		rules_dict["strong_full_gap"] = _encode_float(strong_full_gap)
		rules_dict["roulette_time"] = _encode_float(roulette_time)
		rules_dict["box_respawn_time"] = _encode_float(box_respawn_time)
	return {
		"format": "projet-kart-replay",
		"version": version,
		"created_at": created_at,
		"race_seed": race_seed,
		"start_tick": start_tick,
		"tick_count": tick_count,
		"track_path": track_path,
		"track_name": track_name,
		"laps": laps,
		"rules": rules_dict,
		"kart_stats": encoded_stats,
		"gauge_rules": encoded_gauge,
		"slots": encoded_slots,
		"inputs": encoded_inputs,
		"expected": {
			"end_tick": end_tick,
			"completed": completed,
			"standings": Array(standings),
			"finish_order": Array(finish_order),
			"finish_times": encoded_finish_times,
			"best_lap_times": encoded_best_laps,
			"final_hash": final_hash,
		},
	}


func to_json() -> String:
	return JSON.stringify(to_dict())


func save_file(path: String) -> Error:
	var dir := path.get_base_dir()
	if not dir.is_empty():
		var dir_err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		if dir_err != OK:
			return dir_err
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_json())
	file.close()
	return OK


## Saves into `dir` with a unique timestamped filename.
## Returns {"ok": bool, "path": String, "error": String}.
func save_in_dir(dir: String = REPLAY_DIR) -> Dictionary:
	var base := _unique_filename(dir)
	var err := save_file(base)
	if err != OK:
		return {"ok": false, "path": "", "error": "Impossible d'écrire le fichier de replay (erreur %d)." % err}
	return {"ok": true, "path": base, "error": ""}


func _unique_filename(dir: String) -> String:
	var dt := Time.get_datetime_dict_from_system()
	var slug := track_path.get_file().get_basename()
	if slug.is_empty():
		slug = "course"
	var stem := "replay_%04d%02d%02d_%02d%02d%02d_%s" % [
		int(dt["year"]), int(dt["month"]), int(dt["day"]),
		int(dt["hour"]), int(dt["minute"]), int(dt["second"]), slug,
	]
	var candidate := dir.path_join(stem + ".json")
	var suffix := 2
	while FileAccess.file_exists(candidate):
		candidate = dir.path_join("%s_%d.json" % [stem, suffix])
		suffix += 1
	return candidate


static func load_file(path: String) -> LoadResult:
	var res := LoadResult.new()
	if not FileAccess.file_exists(path):
		res.error = "Fichier de replay introuvable : %s." % path.get_file()
		return res
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		res.error = "Impossible d'ouvrir le fichier de replay : %s." % path.get_file()
		return res
	var text := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		res.error = "Fichier de replay invalide (JSON illisible)."
		return res
	var dict: Dictionary = parser.data
	return from_dict(dict)


static func from_dict(data: Dictionary) -> LoadResult:
	var res := LoadResult.new()
	if not data.has("version"):
		res.error = "Fichier de replay refusé : numéro de version absent."
		return res
	var raw_ver: Variant = data["version"]
	if not _is_int_like(raw_ver):
		res.error = "Fichier de replay refusé : numéro de version invalide."
		return res
	var ver := int(raw_ver)
	if ver < FORMAT_VERSION:
		res.error = "Fichier de replay refusé : version trop ancienne (%d, attendue %d)." % [ver, FORMAT_VERSION]
		return res
	if ver > FORMAT_VERSION:
		res.error = "Fichier de replay refusé : version plus récente non prise en charge (%d, attendue %d)." % [ver, FORMAT_VERSION]
		return res

	for required: String in ["race_seed", "start_tick", "tick_count", "track_path", "laps", "rules", "slots", "inputs", "expected"]:
		if not data.has(required):
			res.error = "Fichier de replay incomplet : champ « %s » manquant." % required
			return res

	var replay := RaceReplay.new()
	replay.version = ver
	replay.created_at = str(data.get("created_at", ""))
	if not _is_int_like(data["race_seed"]) or not _is_int_like(data["start_tick"]) or not _is_int_like(data["tick_count"]):
		res.error = "Fichier de replay invalide : horodatage ou graine incorrecte."
		return res
	replay.race_seed = int(data["race_seed"])
	replay.start_tick = int(data["start_tick"])
	replay.tick_count = int(data["tick_count"])
	if replay.start_tick < 0 or replay.tick_count < 0:
		res.error = "Fichier de replay invalide : nombre de ticks négatif."
		return res

	if not (data["track_path"] is String):
		res.error = "Fichier de replay invalide : circuit non renseigné."
		return res
	replay.track_path = String(data["track_path"])
	if replay.track_path.is_empty() or not ResourceLoader.exists(replay.track_path):
		res.error = "Circuit introuvable pour ce replay : %s." % replay.track_path
		return res
	var loaded_track := load(replay.track_path) as TrackDef
	if loaded_track == null:
		res.error = "Impossible de charger le circuit : %s." % replay.track_path
		return res
	replay.track_name = str(data.get("track_name", loaded_track.display_name))
	if replay.track_name.is_empty():
		replay.track_name = loaded_track.display_name
	if not _is_int_like(data["laps"]) or int(data["laps"]) < 1:
		res.error = "Fichier de replay invalide : nombre de tours incorrect."
		return res
	replay.laps = int(data["laps"])

	if not (data["rules"] is Dictionary):
		res.error = "Fichier de replay invalide : section règles incorrecte."
		return res
	var rules_dict: Dictionary = data["rules"]
	replay.has_items = bool(rules_dict.get("has_items", true))
	replay.item_preset_path = str(rules_dict.get("item_preset_path", ""))
	if not replay.item_preset_path.is_empty():
		if not ResourceLoader.exists(replay.item_preset_path) or (load(replay.item_preset_path) as ItemRules) == null:
			res.error = "Règles d'objets introuvables : %s." % replay.item_preset_path
			return res
	if rules_dict.has("custom_rules_items"):
		replay.has_custom_rules_items = true
		if not (rules_dict["custom_rules_items"] is Array):
			res.error = "Fichier de replay invalide : liste d'objets."
			return res
		var raw_custom_items: Array = rules_dict["custom_rules_items"]
		for raw_item: Variant in raw_custom_items:
			var item_path := str(raw_item)
			if not ResourceLoader.exists(item_path) or (load(item_path) as ItemDef) == null:
				res.error = "Objet introuvable pour ce replay : %s." % item_path
				return res
			replay.custom_rules_items.append(item_path)
	if rules_dict.has("unparried_attacks"):
		replay.has_rules_scalars = true
		replay.unparried_attacks = bool(rules_dict["unparried_attacks"])
		var sc := _decode_float(rules_dict.get("strong_chance", 0.5))
		var sfg := _decode_float(rules_dict.get("strong_full_gap", 6.0))
		var rt := _decode_float(rules_dict.get("roulette_time", 1.0))
		var brt := _decode_float(rules_dict.get("box_respawn_time", 1.0))
		if not bool(sc["ok"]) or not bool(sfg["ok"]) or not bool(rt["ok"]) or not bool(brt["ok"]):
			res.error = "Fichier de replay invalide : réglages d'objets corrompus."
			return res
		replay.strong_chance = float(sc["value"])
		replay.strong_full_gap = float(sfg["value"])
		replay.roulette_time = float(rt["value"])
		replay.box_respawn_time = float(brt["value"])
	replay.colour_boxes = bool(rules_dict.get("colour_boxes", false))
	replay.deck_model = clampi(int(rules_dict.get("deck_model", ItemRules.DeckModel.CLASSIC)),
			0, ItemRules.DeckModel.size() - 1)
	replay.aim_back_enabled = bool(rules_dict.get("aim_back_enabled", true))
	replay.slipstream_enabled = bool(rules_dict.get("slipstream_enabled", false))
	replay.elimination_enabled = bool(rules_dict.get("elimination_enabled", false))
	if rules_dict.has("elimination_interval_ticks"):
		if not _is_int_like(rules_dict["elimination_interval_ticks"]) or int(rules_dict["elimination_interval_ticks"]) < 1:
			res.error = "Fichier de replay invalide : délai d'élimination."
			return res
		replay.elimination_interval_ticks = int(rules_dict["elimination_interval_ticks"])
	replay.key_enabled = rules_dict.get("key_enabled", false) == true
	replay.duo_enabled = rules_dict.get("duo_enabled", false) == true

	if data.has("kart_stats"):
		if not (data["kart_stats"] is Dictionary):
			res.error = "Fichier de replay invalide : réglages de kart."
			return res
		var stats_err := _decode_stats_dict(data["kart_stats"] as Dictionary, replay.kart_stats_diff)
		if not stats_err.is_empty():
			res.error = stats_err
			return res

	if data.has("gauge_rules"):
		if not (data["gauge_rules"] is Dictionary):
			res.error = "Fichier de replay invalide : réglages de jauge."
			return res
		var gauge_dict: Dictionary = data["gauge_rules"]
		for key: Variant in gauge_dict:
			var decoded := _decode_float(gauge_dict[key])
			if not bool(decoded["ok"]):
				res.error = "Fichier de replay invalide : réglage jauge « %s »." % String(key)
				return res
			replay.gauge_rules_diff[String(key)] = float(decoded["value"])

	if not (data["slots"] is Array) or not (data["inputs"] is Array):
		res.error = "Fichier de replay invalide : participants ou commandes."
		return res
	var raw_slots: Array = data["slots"]
	var raw_inputs: Array = data["inputs"]
	if raw_slots.is_empty() or raw_slots.size() != raw_inputs.size():
		res.error = "Fichier de replay invalide : nombre de karts incohérent."
		return res

	for i: int in raw_slots.size():
		if not (raw_slots[i] is Dictionary):
			res.error = "Fichier de replay invalide : participant %d." % i
			return res
		var sd: Dictionary = raw_slots[i]
		var info := SlotInfo.new()
		var k := int(sd.get("kind", PlayerSlot.Kind.BOT))
		info.kind = clampi(k, PlayerSlot.Kind.LOCAL_HUMAN, PlayerSlot.Kind.REMOTE) as PlayerSlot.Kind
		info.local_player_number = int(sd.get("local_player_number", 0))
		if info.kind == PlayerSlot.Kind.LOCAL_HUMAN \
				and (info.local_player_number < 1 or info.local_player_number > PlayerSlot.MAX_LOCAL_PLAYERS):
			res.error = "Fichier de replay invalide : numéro de joueur local."
			return res
		info.display_name = str(sd.get("display_name", "Kart %d" % (i + 1)))
		if sd.has("color") and sd["color"] is Array:
			var ca: Array = sd["color"]
			if ca.size() != 4:
				res.error = "Fichier de replay invalide : couleur du kart %d." % i
				return res
			var cr := _decode_float(ca[0])
			var cg := _decode_float(ca[1])
			var cb := _decode_float(ca[2])
			var calpha := _decode_float(ca[3])
			if not bool(cr["ok"]) or not bool(cg["ok"]) or not bool(cb["ok"]) or not bool(calpha["ok"]):
				res.error = "Fichier de replay invalide : couleur du kart %d." % i
				return res
			info.color = Color(float(cr["value"]), float(cg["value"]), float(cb["value"]), float(calpha["value"]))
		info.character_path = str(sd.get("character_path", ""))
		if not info.character_path.is_empty():
			if not ResourceLoader.exists(info.character_path) or (load(info.character_path) as CharacterDef) == null:
				res.error = "Personnage introuvable : %s." % info.character_path
				return res
		info.skill_path = str(sd.get("skill_path", ""))
		if not info.skill_path.is_empty():
			if not ResourceLoader.exists(info.skill_path) or (load(info.skill_path) as BotSkill) == null:
				res.error = "Niveau de bot introuvable : %s." % info.skill_path
				return res
		info.kart_stats_path = str(sd.get("kart_stats_path", ""))
		if not info.kart_stats_path.is_empty():
			if not ResourceLoader.exists(info.kart_stats_path) or (load(info.kart_stats_path) as KartStats) == null:
				res.error = "Type de kart introuvable : %s." % info.kart_stats_path
				return res
		if sd.has("kart_stats"):
			if not (sd["kart_stats"] is Dictionary):
				res.error = "Fichier de replay invalide : réglages du kart %d." % i
				return res
			var slot_stats_err := _decode_stats_dict(sd["kart_stats"] as Dictionary, info.kart_stats_diff)
			if not slot_stats_err.is_empty():
				res.error = slot_stats_err
				return res
		info.deck_name = str(sd.get("deck_name", ""))
		info.deck_six = bool(sd.get("deck_six", false))
		info.team = int(sd.get("team", -1)) if _is_int_like(sd.get("team", -1)) else -1
		if sd.has("deck_items"):
			if not (sd["deck_items"] is Array):
				res.error = "Fichier de replay invalide : deck du kart %d." % i
				return res
			var raw_deck_items: Array = sd["deck_items"]
			for raw_item: Variant in raw_deck_items:
				var item_path := str(raw_item)
				if not ResourceLoader.exists(item_path) or (load(item_path) as ItemDef) == null:
					res.error = "Objet de deck introuvable : %s." % item_path
					return res
				info.deck_items.append(item_path)
			var expected_slots := ItemDeck.Slot6.size() if info.deck_six else ItemDeck.Slot.size()
			if not info.deck_items.is_empty() and info.deck_items.size() != expected_slots:
				res.error = "Fichier de replay invalide : taille de deck incorrecte."
				return res
		replay.slots.append(info)

		if not (raw_inputs[i] is Array):
			res.error = "Fichier de replay invalide : commandes du kart %d." % i
			return res
		var slot_changes: Array = raw_inputs[i]
		var validated_changes: Array = []
		var prev_tick := -1
		for entry: Variant in slot_changes:
			if not (entry is Array):
				res.error = "Fichier de replay invalide : entrée de commande corrompue."
				return res
			var e: Array = entry
			if e.size() != 5:
				res.error = "Fichier de replay invalide : entrée de commande corrompue."
				return res
			if not _is_int_like(e[0]) or not _is_int_like(e[4]):
				res.error = "Fichier de replay invalide : tick ou indicateurs de commande."
				return res
			var t := int(e[0])
			if t <= prev_tick or t >= replay.tick_count:
				res.error = "Fichier de replay invalide : ordre des ticks de commande."
				return res
			prev_tick = t
			var thr := _decode_float(e[1])
			var brk := _decode_float(e[2])
			var str_val := _decode_float(e[3])
			if not bool(thr["ok"]) or not bool(brk["ok"]) or not bool(str_val["ok"]):
				res.error = "Fichier de replay invalide : valeur de commande corrompue."
				return res
			validated_changes.append([t, float(thr["value"]), float(brk["value"]), float(str_val["value"]), int(e[4])])
		replay.input_changes.append(validated_changes)

	if not (data["expected"] is Dictionary):
		res.error = "Fichier de replay invalide : résultat attendu."
		return res
	var exp: Dictionary = data["expected"]
	if not _is_int_like(exp.get("end_tick", -1)) or not exp.has("standings") \
			or not exp.has("finish_times") or not exp.has("final_hash"):
		res.error = "Fichier de replay invalide : empreinte ou classement final manquant."
		return res
	replay.end_tick = int(exp["end_tick"])
	if replay.end_tick != replay.start_tick + replay.tick_count:
		res.error = "Fichier de replay invalide : durée incohérente."
		return res
	replay.completed = bool(exp.get("completed", false))
	replay.final_hash = str(exp["final_hash"])
	if not (exp["standings"] is Array) or not (exp["finish_times"] is Array):
		res.error = "Fichier de replay invalide : format du classement."
		return res
	var exp_standings: Array = exp["standings"]
	var exp_times: Array = exp["finish_times"]
	if exp_standings.size() != replay.slots.size() or exp_times.size() != replay.slots.size():
		res.error = "Fichier de replay invalide : taille du classement."
		return res
	for v: Variant in exp_standings:
		if not _is_int_like(v):
			res.error = "Fichier de replay invalide : place dans le classement."
			return res
		replay.standings.append(int(v))
	if exp.has("finish_order") and exp["finish_order"] is Array:
		var exp_order: Array = exp["finish_order"]
		for v: Variant in exp_order:
			replay.finish_order.append(int(v))
	for v: Variant in exp_times:
		var dt := _decode_float(v)
		if not bool(dt["ok"]):
			res.error = "Fichier de replay invalide : temps final."
			return res
		replay.finish_times.append(float(dt["value"]))
	if exp.has("best_lap_times") and exp["best_lap_times"] is Array:
		var exp_best: Array = exp["best_lap_times"]
		for v: Variant in exp_best:
			var bl := _decode_float(v)
			if not bool(bl["ok"]):
				res.error = "Fichier de replay invalide : meilleur tour."
				return res
			replay.best_lap_times.append(float(bl["value"]))

	res.ok = true
	res.replay = replay
	return res


## Lightweight inspection for listing files in ReplaysScreen, refusing older
## or unreadable formats cleanly with an error message.
static func inspect_file(path: String) -> Summary:
	var summary := Summary.new()
	summary.path = path
	summary.file_name = path.get_file()
	var loaded := load_file(path)
	if not loaded.ok:
		summary.valid = false
		summary.error = loaded.error
		return summary
	var replay := loaded.replay
	summary.valid = true
	summary.version = replay.version
	summary.created_at = replay.created_at
	summary.track_name = replay.track_name
	summary.laps = replay.laps
	summary.elimination_enabled = replay.elimination_enabled
	summary.kart_count = replay.slots.size()
	if not replay.standings.is_empty():
		var leader := replay.standings[0]
		if leader >= 0 and leader < replay.slots.size():
			summary.winner_name = replay.slots[leader].display_name
			if leader < replay.finish_times.size() and replay.finish_times[leader] >= 0.0:
				summary.duration_seconds = replay.finish_times[leader]
	if summary.duration_seconds <= 0.0:
		var countdown := Simulation.ticks(RaceManager.COUNTDOWN_TIME)
		summary.duration_seconds = maxf(0.0, float(replay.tick_count - countdown) * Simulation.DT)
	return summary


## Lists every .json file in `dir` (valid or refused), newest filename first.
static func list_files(dir: String = REPLAY_DIR) -> Array[Summary]:
	var found: Array[Summary] = []
	var da := DirAccess.open(dir)
	if da == null:
		return found
	var names: Array[String] = []
	da.list_dir_begin()
	while true:
		var entry := da.get_next()
		if entry.is_empty():
			break
		if not da.current_is_dir() and entry.get_extension().to_lower() == "json":
			names.append(entry)
	da.list_dir_end()
	names.sort()
	names.reverse()
	for name: String in names:
		found.append(inspect_file(dir.path_join(name)))
	return found


func track_def() -> TrackDef:
	return load(track_path) as TrackDef


func build_kart_stats() -> KartStats:
	var stats := KartStats.new()
	for key: String in kart_stats_diff:
		stats.set(key, kart_stats_diff[key])
	return stats


## KartStats for `slot_index` (its base kart type plus any per-slot or shared tuning diff).
func build_slot_kart_stats(slot_index: int) -> KartStats:
	var info: SlotInfo = slots[slot_index] if slot_index >= 0 and slot_index < slots.size() else null
	var base: KartStats = null
	if info != null and not info.kart_stats_path.is_empty():
		base = load(info.kart_stats_path) as KartStats
	var stats := (base.duplicate() as KartStats) if base != null else KartStats.new()
	if info == null or info.kart_stats_diff.is_empty():
		for key: String in kart_stats_diff:
			stats.set(key, kart_stats_diff[key])
	if info != null:
		for key: String in info.kart_stats_diff:
			stats.set(key, info.kart_stats_diff[key])
	return stats


func build_gauge_rules() -> GaugeRules:
	var rules := GaugeRules.new()
	for key: String in gauge_rules_diff:
		rules.set(key, gauge_rules_diff[key])
	return rules


func build_item_rules() -> ItemRules:
	if not has_items:
		return null
	var base: ItemRules = null
	if not item_preset_path.is_empty():
		base = load(item_preset_path) as ItemRules
	var rules := (base.duplicate() as ItemRules) if base != null else ItemRules.new()
	if has_rules_scalars:
		rules.unparried_attacks = unparried_attacks
		rules.strong_chance = strong_chance
		rules.strong_full_gap = strong_full_gap
		rules.roulette_time = roulette_time
		rules.box_respawn_time = box_respawn_time
	if has_custom_rules_items:
		var list: Array[ItemDef] = []
		for path: String in custom_rules_items:
			var item := load(path) as ItemDef
			if item != null:
				list.append(item)
		rules.items = list
	rules.gauge = build_gauge_rules()
	return rules


func input_source(slot_index: int) -> ReplayInputSource:
	var raw: Array = input_changes[slot_index]
	var ticks := PackedInt32Array()
	var inputs: Array[KartInput] = []
	ticks.resize(raw.size())
	inputs.resize(raw.size())
	for j: int in raw.size():
		var e: Array = raw[j]
		ticks[j] = int(e[0])
		var flags := int(e[4])
		inputs[j] = KartInput.create(
				float(e[1]), float(e[2]), float(e[3]),
				(flags & FLAG_DRIFT) != 0,
				(flags & FLAG_USE_ITEM) != 0,
				(flags & FLAG_USE_ABILITY) != 0,
				(flags & FLAG_AIM_ITEM_BACK) != 0,
				(flags & FLAG_LOOK_BACK) != 0)
	return ReplayInputSource.from_changes(ticks, inputs, tick_count, start_tick)


func build_slots() -> Array[PlayerSlot]:
	var built: Array[PlayerSlot] = []
	for i: int in slots.size():
		var info := slots[i]
		var source := input_source(i)
		var slot := PlayerSlot.new(i, info.kind, source, info.local_player_number, info.display_name)
		if not info.character_path.is_empty():
			slot.character = load(info.character_path) as CharacterDef
		if not info.deck_items.is_empty():
			slot.deck = _build_deck(info)
		slot.kart_stats = build_slot_kart_stats(i)
		slot.team = info.team
		built.append(slot)
	return built


func local_player_indices() -> Array[int]:
	var indices: Array[int] = []
	for i: int in slots.size():
		if slots[i].kind == PlayerSlot.Kind.LOCAL_HUMAN:
			indices.append(i)
	return indices


static func _build_deck(info: SlotInfo) -> ItemDeck:
	var deck := ItemDeck.new()
	deck.display_name = info.deck_name
	if info.deck_six:
		for s: int in mini(info.deck_items.size(), ItemDeck.Slot6.size()):
			deck.put6(s, load(info.deck_items[s]) as ItemDef)
	else:
		for s: int in mini(info.deck_items.size(), ItemDeck.Slot.size()):
			var item := load(info.deck_items[s]) as ItemDef
			if s == ItemDeck.Slot.FREE:
				deck.free = item
			else:
				deck.put(s, item)
	return deck


## Compares the live RaceManager state at the end of playback against what this
## replay recorded.
func verify(manager: RaceManager) -> Dictionary:
	var progress := manager.progress
	var standings_match := progress != null and progress.standings == standings
	var times_match := progress != null and progress.finish_times == finish_times
	var actual_hash := state_fingerprint(manager)
	var hash_match := actual_hash == final_hash and manager.tick == end_tick
	return {
		"identical": standings_match and times_match and hash_match,
		"standings_match": standings_match,
		"times_match": times_match,
		"hash_match": hash_match,
		"actual_hash": actual_hash,
	}


## Deterministic SHA-256 fingerprint of the full simulation state at the
## current tick, using only value types (never Resource/Object pointers).
static func state_fingerprint(manager: RaceManager) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	var data: Array = [manager.tick, int(manager.phase)]
	if manager.progress != null:
		var p := manager.progress
		data.append_array([
			p.standings, p.finish_order, p.finish_times, p.best_lap_times,
			p.gates_passed, p.highest_gates_passed, p.race_distances,
		])
	for i: int in manager.karts.size():
		var state := manager.karts[i].state
		var effects_data: Array = []
		for running: RunningEffect in state.effects:
			var power_path := running.power.resource_path if running.power != null else ""
			var power_name := running.power.display_name if running.power != null else ""
			var effect_index := running.power.effects.find(running.effect) \
					if running.power != null and running.effect != null else -1
			effects_data.append([int(running.kind), power_path, power_name, effect_index,
					running.ticks_left, running.source, running.count])
		data.append_array([
			state.transform, state.velocity, state.steer, state.grounded, state.air_ticks,
			state.drift_direction, state.drift_charge, state.drift_button_ticks,
			state.boost_ticks, state.spin_ticks, state.slipstream_ticks, effects_data,
		])
	if manager.items.is_active():
		var held_paths: Array[String] = []
		for item: ItemDef in manager.items.held:
			held_paths.append(item.resource_path if item != null else "")
		data.append_array([held_paths, manager.items.uses_left, manager.items.ready_ticks,
				manager.items.box_back_ticks])
	if manager.abilities.is_active():
		data.append(manager.abilities.gauges)
	if manager.race_key.enabled:
		data.append(manager.race_key.fingerprint())
	for hazard: RacePowers.Hazard in manager.powers.hazards:
		data.append([hazard.owner, hazard.position, hazard.end_tick, hazard.bounces_left])
	data.append_array([
		manager.powers.clouds.size(), manager.powers.walls.size(),
		manager.powers.decoys.size(), manager.powers.clones.size(),
		manager.powers.rifts.size(),
	])
	if manager.elimination != null:
		var elim := manager.elimination
		data.append_array([
			elim.next_elimination_tick, elim.winner_index, elim.eliminated,
			elim.elimination_order, elim.elimination_ticks, elim.elimination_times,
		])
	if manager.teams != null:
		data.append(manager.teams.fingerprint())
	hashing.update(var_to_bytes(data))
	return hashing.finish().hex_encode()


static func encode_flags(input: KartInput) -> int:
	return (FLAG_DRIFT if input.drift else 0) \
		| (FLAG_USE_ITEM if input.use_item else 0) \
		| (FLAG_USE_ABILITY if input.use_ability else 0) \
		| (FLAG_AIM_ITEM_BACK if input.aim_item_back else 0) \
		| (FLAG_LOOK_BACK if input.look_back else 0)


static func _encode_stats_dict(stats_diff: Dictionary[String, Variant]) -> Dictionary:
	var encoded: Dictionary = {}
	for key: String in stats_diff:
		var val: Variant = stats_diff[key]
		if val is Vector3:
			var v: Vector3 = val
			encoded[key] = [_encode_float(v.x), _encode_float(v.y), _encode_float(v.z)]
		else:
			encoded[key] = _encode_float(float(val))
	return encoded


static func _decode_stats_dict(raw_dict: Dictionary, out_diff: Dictionary[String, Variant]) -> String:
	for key: Variant in raw_dict:
		var raw_val: Variant = raw_dict[key]
		if raw_val is Array:
			var vec: Array = raw_val
			if vec.size() != 3:
				return "Fichier de replay invalide : taille châssis."
			var vx := _decode_float(vec[0])
			var vy := _decode_float(vec[1])
			var vz := _decode_float(vec[2])
			if not bool(vx["ok"]) or not bool(vy["ok"]) or not bool(vz["ok"]):
				return "Fichier de replay invalide : vecteur châssis."
			out_diff[String(key)] = Vector3(float(vx["value"]), float(vy["value"]), float(vz["value"]))
		else:
			var decoded := _decode_float(raw_val)
			if not bool(decoded["ok"]):
				return "Fichier de replay invalide : réglage kart « %s »." % String(key)
			out_diff[String(key)] = float(decoded["value"])
	return ""


static func _encode_float(value: float) -> Variant:
	if value == 0.0 or value == 1.0 or value == -1.0 or value == 0.5 or value == -0.5 \
			or value == 0.25 or value == -0.25:
		return value
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_double(0, value)
	return bytes.hex_encode()


static func _decode_float(raw: Variant) -> Dictionary:
	if raw is float or raw is int:
		return {"ok": true, "value": float(raw)}
	if raw is String:
		var text: String = raw
		if text.length() == 16 and _is_hex(text):
			var bytes := text.hex_decode()
			if bytes.size() == 8:
				return {"ok": true, "value": bytes.decode_double(0)}
	return {"ok": false, "value": 0.0}


static func _is_hex(text: String) -> bool:
	for i: int in text.length():
		var c := text.unicode_at(i)
		var digit := (c >= 48 and c <= 57) or (c >= 65 and c <= 70) or (c >= 97 and c <= 102)
		if not digit:
			return false
	return true


static func _is_int_like(val: Variant) -> bool:
	if val is int:
		return true
	if val is float:
		var f := float(val)
		return is_finite(f) and floor(f) == f
	return false
