class_name TimeTrialRecords
extends RefCounted
## Best total time, best lap and lap splits per circuit and lap count, stored
## in user://records_chrono.cfg with ConfigFile (like TuningStore).

const DEFAULT_PATH: String = "user://records_chrono.cfg"


class Record extends RefCounted:
	var best_time: float = -1.0
	var best_lap: float = -1.0
	var lap_splits := PackedFloat64Array()

	func has_best_time() -> bool:
		return best_time >= 0.0

	func has_best_lap() -> bool:
		return best_lap >= 0.0


class SaveResult extends RefCounted:
	var new_best_time: bool = false
	var new_best_lap: bool = false
	var previous_best_time: float = -1.0
	var previous_best_lap: float = -1.0
	var record := Record.new()
	var error: Error = OK


static func track_key(definition: TrackDef) -> String:
	if definition == null:
		return "circuit"
	if not definition.resource_path.is_empty():
		return definition.resource_path.get_file().get_basename()
	var cleaned := definition.display_name.strip_edges().to_lower().replace(" ", "_")
	return cleaned if not cleaned.is_empty() else "circuit"


static func section_name(track_id: String, laps: int) -> String:
	return "%s_%d" % [track_id, maxi(1, laps)]


static func load_record(track_id: String, laps: int, path: String = DEFAULT_PATH) -> Record:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return Record.new()
	return _read_record(file, track_id, laps)


static func save_run(track_id: String, laps: int, total_time: float, best_lap: float,
		lap_splits: PackedFloat64Array = PackedFloat64Array(),
		path: String = DEFAULT_PATH) -> SaveResult:
	var result := SaveResult.new()
	var file := ConfigFile.new()
	file.load(path)
	var previous := _read_record(file, track_id, laps)
	result.previous_best_time = previous.best_time
	result.previous_best_lap = previous.best_lap

	var updated := Record.new()
	updated.best_time = previous.best_time
	updated.best_lap = previous.best_lap
	updated.lap_splits = previous.lap_splits.duplicate()

	if is_finite(total_time) and total_time >= 0.0 \
			and (not previous.has_best_time() or total_time < previous.best_time):
		result.new_best_time = true
		updated.best_time = total_time
		updated.lap_splits = lap_splits.duplicate() if lap_splits.size() == maxi(1, laps) \
				else PackedFloat64Array()

	if is_finite(best_lap) and best_lap >= 0.0 \
			and (not previous.has_best_lap() or best_lap < previous.best_lap):
		result.new_best_lap = true
		updated.best_lap = best_lap

	var section := section_name(track_id, laps)
	if updated.has_best_time():
		file.set_value(section, "best_time", updated.best_time)
	if updated.has_best_lap():
		file.set_value(section, "best_lap", updated.best_lap)
	if not updated.lap_splits.is_empty():
		file.set_value(section, "lap_splits", updated.lap_splits)
	elif file.has_section_key(section, "lap_splits"):
		file.erase_section_key(section, "lap_splits")

	var dir := path.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	result.error = file.save(path)
	result.record = updated
	return result


static func _read_record(file: ConfigFile, track_id: String, laps: int) -> Record:
	var record := Record.new()
	var section := section_name(track_id, laps)
	if not file.has_section(section):
		return record
	record.best_time = _valid_time(file.get_value(section, "best_time", -1.0))
	record.best_lap = _valid_time(file.get_value(section, "best_lap", -1.0))
	if file.has_section_key(section, "lap_splits"):
		var raw: Variant = file.get_value(section, "lap_splits")
		var splits := PackedFloat64Array()
		var ok := false
		if raw is PackedFloat64Array:
			var arr: PackedFloat64Array = raw
			ok = true
			for val: float in arr:
				if not is_finite(val) or val < 0.0:
					ok = false
					break
				splits.append(val)
		elif raw is Array:
			var arr: Array = raw
			ok = true
			for item: Variant in arr:
				var val := _valid_time(item)
				if val < 0.0:
					ok = false
					break
				splits.append(val)
		if ok and splits.size() == maxi(1, laps):
			record.lap_splits = splits
	return record


static func _valid_time(raw: Variant) -> float:
	if raw is float or raw is int:
		var value := float(raw)
		if is_finite(value) and value >= 0.0:
			return value
	return -1.0
