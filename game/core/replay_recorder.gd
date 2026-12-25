class_name ReplayRecorder
extends RefCounted
## Records a race as it runs (tick by tick via RaceManager.tick_processed)
## into a compact RaceReplay without touching KartState, driving or items.

var _manager: RaceManager
var _replay: RaceReplay
const NEUTRAL_CHANGE: Array = [0, 0.0, 0.0, 0.0, 0]
var _changes: Array[Array] = []
var _tick_count: int = 0
var _active: bool = false
var _finished_captured: bool = false


## Starts recording the race that `manager.start_race()` has just initialised.
func begin(manager: RaceManager, colors: Array[Color] = [], preset_path: String = "") -> void:
	stop()
	_manager = manager
	_replay = RaceReplay.new()
	_replay.race_seed = manager.race_seed
	_replay.start_tick = manager.tick
	_replay.track_path = manager.track.source_definition().resource_path if manager.track != null else ""
	_replay.track_name = manager.track.definition.display_name if manager.track != null else ""
	_replay.laps = manager.progress.laps if manager.progress != null else 1
	_replay.slipstream_enabled = manager.slipstream_enabled
	_replay.elimination_enabled = manager.elimination != null
	_replay.elimination_interval_ticks = manager.elimination.interval_ticks \
			if manager.elimination != null else manager.elimination_interval_ticks
	_replay.key_enabled = manager.race_key.enabled
	_replay.duo_enabled = manager.teams != null

	var rules := manager.items.rules
	_replay.has_items = rules != null
	if rules != null:
		_replay.item_preset_path = _resolve_preset_path(rules, preset_path)
		_replay.colour_boxes = manager.items.family_choice == RaceItems.FamilyChoice.BY_COLOUR
		_replay.deck_model = manager.items.deck_model
		_replay.aim_back_enabled = true
		_replay.has_rules_scalars = true
		_replay.unparried_attacks = rules.unparried_attacks
		_replay.strong_chance = rules.strong_chance
		_replay.strong_full_gap = rules.strong_full_gap
		_replay.roulette_time = rules.roulette_time
		_replay.box_respawn_time = rules.box_respawn_time
		var base := load(_replay.item_preset_path) as ItemRules if not _replay.item_preset_path.is_empty() else null
		if base == null or rules.items != base.items:
			_replay.has_custom_rules_items = true
			for item: ItemDef in rules.items:
				_replay.custom_rules_items.append(item.resource_path)

	_capture_gauge_rules(manager)
	_capture_slots(manager, colors)

	_changes.clear()
	for i: int in manager.slots.size():
		_changes.append([])
	_tick_count = 0
	_finished_captured = false
	_active = true
	if not manager.tick_processed.is_connected(_on_tick_processed):
		manager.tick_processed.connect(_on_tick_processed)


func stop() -> void:
	if _manager != null and _manager.tick_processed.is_connected(_on_tick_processed):
		_manager.tick_processed.disconnect(_on_tick_processed)
	_active = false


func is_recording() -> bool:
	return _active


func recorded_ticks() -> int:
	return _tick_count


func _on_tick_processed(_new_tick: int) -> void:
	if not _active or _finished_captured or _manager == null:
		return
	if _manager.phase == RaceManager.Phase.FREE:
		return
	var rel_tick := _tick_count
	for i: int in _manager.slots.size():
		var inp := _manager.get_input(i)
		var entries := _changes[i]
		var last: Array = NEUTRAL_CHANGE if entries.is_empty() else entries.back()
		var throttle := inp.throttle
		var brake := inp.brake
		var steer := inp.steer
		var flags := RaceReplay.encode_flags(inp)
		if throttle != last[1] or brake != last[2] or steer != last[3] or flags != last[4]:
			entries.append([rel_tick, throttle, brake, steer, flags])
	_tick_count += 1
	if _manager.phase == RaceManager.Phase.FINISHED:
		_capture_end_snapshot(_manager)
		_finished_captured = true


## Returns a complete RaceReplay snapshot of everything recorded so far.
func build_replay() -> RaceReplay:
	if _replay == null:
		return null
	if not _finished_captured and _manager != null:
		_capture_end_snapshot(_manager)
	var out := RaceReplay.new()
	out.version = _replay.version
	var dt := Time.get_datetime_dict_from_system()
	out.created_at = "%02d/%02d/%04d %02d:%02d" % [
		int(dt["day"]), int(dt["month"]), int(dt["year"]), int(dt["hour"]), int(dt["minute"]),
	]
	out.race_seed = _replay.race_seed
	out.start_tick = _replay.start_tick
	out.tick_count = _tick_count
	out.track_path = _replay.track_path
	out.track_name = _replay.track_name
	out.laps = _replay.laps
	out.has_items = _replay.has_items
	out.item_preset_path = _replay.item_preset_path
	out.custom_rules_items = _replay.custom_rules_items.duplicate()
	out.has_custom_rules_items = _replay.has_custom_rules_items
	out.has_rules_scalars = _replay.has_rules_scalars
	out.unparried_attacks = _replay.unparried_attacks
	out.strong_chance = _replay.strong_chance
	out.strong_full_gap = _replay.strong_full_gap
	out.roulette_time = _replay.roulette_time
	out.box_respawn_time = _replay.box_respawn_time
	out.colour_boxes = _replay.colour_boxes
	out.deck_model = _replay.deck_model
	out.aim_back_enabled = _replay.aim_back_enabled
	out.slipstream_enabled = _replay.slipstream_enabled
	out.elimination_enabled = _replay.elimination_enabled
	out.elimination_interval_ticks = _replay.elimination_interval_ticks
	out.key_enabled = _replay.key_enabled
	out.duo_enabled = _replay.duo_enabled
	out.kart_stats_diff = _replay.kart_stats_diff.duplicate()
	out.gauge_rules_diff = _replay.gauge_rules_diff.duplicate()
	out.slots = _replay.slots.duplicate()
	out.input_changes.clear()
	for slot_changes: Array in _changes:
		out.input_changes.append(slot_changes.duplicate(true))
	out.end_tick = _replay.end_tick
	out.completed = _replay.completed
	out.standings = _replay.standings.duplicate()
	out.finish_order = _replay.finish_order.duplicate()
	out.finish_times = _replay.finish_times.duplicate()
	out.best_lap_times = _replay.best_lap_times.duplicate()
	out.final_hash = _replay.final_hash
	return out


func _capture_end_snapshot(manager: RaceManager) -> void:
	_replay.end_tick = _replay.start_tick + _tick_count
	_replay.completed = manager.phase == RaceManager.Phase.FINISHED
	if manager.progress != null:
		_replay.standings = manager.progress.standings.duplicate()
		_replay.finish_order = manager.progress.finish_order.duplicate()
		_replay.finish_times = manager.progress.finish_times.duplicate()
		_replay.best_lap_times = manager.progress.best_lap_times.duplicate()
	_replay.final_hash = RaceReplay.state_fingerprint(manager)


func _capture_slot_kart_stats(manager: RaceManager, slot_index: int, info: RaceReplay.SlotInfo) -> void:
	var slot := manager.slots[slot_index]
	var slot_stats := slot.kart_stats
	var kart_stats := manager.karts[slot_index].stats if slot_index < manager.karts.size() else null
	var path_source := slot_stats if slot_stats != null and not slot_stats.resource_path.is_empty() else kart_stats
	if path_source != null and not path_source.resource_path.is_empty():
		info.kart_stats_path = path_source.resource_path
	var live_stats := kart_stats if kart_stats != null else slot_stats
	if live_stats == null:
		return
	var defaults: KartStats = (load(info.kart_stats_path) as KartStats) if not info.kart_stats_path.is_empty() else null
	if defaults == null:
		defaults = KartStats.new()
	for prop: Dictionary in TuningStore.tunable_properties(defaults):
		var prop_name := String(prop["name"])
		var val := float(live_stats.get(prop_name))
		if val != float(defaults.get(prop_name)):
			info.kart_stats_diff[prop_name] = val
	if live_stats.weight != defaults.weight:
		info.kart_stats_diff["weight"] = live_stats.weight
	if live_stats.chassis_size != defaults.chassis_size:
		info.kart_stats_diff["chassis_size"] = live_stats.chassis_size


func _capture_gauge_rules(manager: RaceManager) -> void:
	var rules := manager.abilities.rules()
	var defaults := GaugeRules.new()
	for prop: Dictionary in TuningStore.tunable_properties(defaults):
		var name := String(prop["name"])
		var val := float(rules.get(name))
		if val != float(defaults.get(name)):
			_replay.gauge_rules_diff[name] = val


func _capture_slots(manager: RaceManager, colors: Array[Color]) -> void:
	_replay.slots.clear()
	for i: int in manager.slots.size():
		var slot := manager.slots[i]
		var info := RaceReplay.SlotInfo.new()
		info.kind = slot.kind
		info.local_player_number = slot.local_player_number
		info.display_name = slot.display_name
		info.team = manager.teams.team_of(i) if manager.teams != null else -1
		info.color = colors[i] if i < colors.size() else Color.WHITE
		info.character_path = slot.character.resource_path if slot.character != null else ""
		if slot.kind == PlayerSlot.Kind.BOT and slot.input_source is BotInputSource:
			var bot := slot.input_source as BotInputSource
			info.skill_path = bot.skill.resource_path if bot.skill != null else ""
		if slot.deck != null:
			info.deck_name = slot.deck.display_name
			info.deck_six = slot.deck.has_six_slots()
			var deck_items := slot.deck.items6() if info.deck_six else slot.deck.items()
			for item: ItemDef in deck_items:
				info.deck_items.append(item.resource_path)
		_capture_slot_kart_stats(manager, i, info)
		_replay.slots.append(info)


static func _resolve_preset_path(rules: ItemRules, preset_path: String) -> String:
	if not preset_path.is_empty():
		return preset_path
	if not rules.resource_path.is_empty():
		return rules.resource_path
	return RaceReplay.ITEMS_PRESET_PATH if rules.unparried_attacks else RaceReplay.COMPETITION_PRESET_PATH
