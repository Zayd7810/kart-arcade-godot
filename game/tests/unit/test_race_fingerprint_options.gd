extends GutTest
## Unit tests for RaceFingerprint command-line argument parsing, file output
## comparison, and export inclusion (Wi-Fi local, piece 2).

const Fingerprint := preload("res://core/race_fingerprint.gd")

var _temp_files: Array[String] = []


func after_each() -> void:
	for path: String in _temp_files:
		var global_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(global_path):
			DirAccess.remove_absolute(global_path)
	_temp_files.clear()


func _temp_file(tag: String) -> String:
	var path := "user://test_empreinte_%s_%d.txt" % [tag, OS.get_process_id()]
	_temp_files.append(path)
	var global_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(global_path):
		DirAccess.remove_absolute(global_path)
	return path


func test_without_empreinte_flag_normal_game_startup_is_kept() -> void:
	for args: PackedStringArray in [
		PackedStringArray(),
		PackedStringArray(["banc", "circuit=gris"]),
		PackedStringArray(["capture", "menu"]),
		PackedStringArray(["quelque_chose.txt"]),
	]:
		var options := Fingerprint.parse_args(args, true)
		assert_false(options.enabled, "normal startup for %s" % [args])
		assert_eq(options.error, "")


func test_with_empreinte_flag_options_and_optional_file_are_parsed() -> void:
	var print_only := Fingerprint.parse_args(PackedStringArray(["--empreinte"]), true)
	assert_true(print_only.enabled)
	assert_eq(print_only.path, "")
	assert_true(print_only.rear_aim)
	assert_false(print_only.slipstream)
	assert_eq(print_only.error, "")

	var with_file := Fingerprint.parse_args(PackedStringArray(["--empreinte", "ref.txt"]), true)
	assert_true(with_file.enabled)
	assert_eq(with_file.path, "ref.txt")
	assert_true(with_file.rear_aim)
	assert_false(with_file.slipstream)
	assert_eq(with_file.error, "")

	var inline_file := Fingerprint.parse_args(PackedStringArray(["--empreinte=autre.txt", "--aspiration"]), true)
	assert_true(inline_file.enabled)
	assert_eq(inline_file.path, "autre.txt")
	assert_true(inline_file.rear_aim)
	assert_true(inline_file.slipstream)
	assert_eq(inline_file.error, "")

	var with_all_flags := Fingerprint.parse_args(PackedStringArray([
		"--aspiration", "--empreinte", "dossier/ref.txt", "--visee-devant-seulement",
	]), true)
	assert_true(with_all_flags.enabled)
	assert_eq(with_all_flags.path, "dossier/ref.txt")
	assert_false(with_all_flags.rear_aim)
	assert_true(with_all_flags.slipstream)
	assert_eq(with_all_flags.error, "")


func test_invalid_arguments_and_tool_mode_parsing() -> void:
	for bad_args: PackedStringArray in [
		PackedStringArray(["--empreinte", "--inconnu"]),
		PackedStringArray(["--empreinte", "a.txt", "b.txt"]),
		PackedStringArray(["--empreinte="]),
		PackedStringArray(["--empreinte", "--empreinte"]),
	]:
		var bad := Fingerprint.parse_args(bad_args, true)
		assert_true(bad.enabled)
		assert_ne(bad.error, "", "error expected for %s" % [bad_args])

	var tool_empty := Fingerprint.parse_args(PackedStringArray(), false)
	assert_true(tool_empty.enabled)
	assert_eq(tool_empty.path, "")
	assert_eq(tool_empty.error, "")

	var tool_with_file := Fingerprint.parse_args(PackedStringArray(["ref.txt", "--visee-devant-seulement"]), false)
	assert_true(tool_with_file.enabled)
	assert_eq(tool_with_file.path, "ref.txt")
	assert_false(tool_with_file.rear_aim)
	assert_eq(tool_with_file.error, "")


func test_apply_output_handles_missing_and_present_files() -> void:
	var refs := Fingerprint.references()
	var lines := PackedStringArray()
	for i: int in refs.size():
		lines.append("%s : %d ticks, %064x" % [refs[i].name, 1000 + i, i + 1])

	var no_file := Fingerprint.apply_output(lines, "")
	assert_eq(int(no_file["code"]), 0)
	assert_eq(String(no_file["action"]), "print")

	var path := _temp_file("apply")
	assert_false(FileAccess.file_exists(path))

	var saved := Fingerprint.apply_output(lines, path)
	assert_eq(int(saved["code"]), 0)
	assert_eq(String(saved["action"]), "saved")
	assert_true(FileAccess.file_exists(path))

	var empty_diffs: Array[String] = []
	var matched := Fingerprint.apply_output(lines, path)
	assert_eq(int(matched["code"]), 0)
	assert_eq(String(matched["action"]), "match")
	assert_eq(matched["differs"], empty_diffs)

	var expected_diff: Array[String] = [refs[2].name]
	var changed := lines.duplicate()
	changed[2] = "%s : 9999 ticks, %064x" % [refs[2].name, 999]
	var diff := Fingerprint.apply_output(changed, path)
	assert_eq(int(diff["code"]), 1)
	assert_eq(String(diff["action"]), "differ")
	assert_eq(diff["differs"], expected_diff)
	var editor_messages: PackedStringArray = diff["messages"]
	assert_eq(editor_messages[0], "DIFFÉRENTE : %s" % refs[2].name)
	var exported := Fingerprint.apply_output(changed, path, true)
	var exported_messages: PackedStringArray = exported["messages"]
	assert_eq(int(exported["code"]), 1)
	assert_eq(exported_messages[0], "Course différente : %s" % refs[2].name)


func test_compare_lines_detects_missing_lines_and_crlf() -> void:
	var refs := Fingerprint.references()
	var lines := PackedStringArray()
	for i: int in refs.size():
		lines.append("%s : %d ticks, %064x" % [refs[i].name, 1200 + i, i + 10])
	var empty_diffs: Array[String] = []
	var crlf_text := "\r\n".join(lines) + "\r\n"
	assert_eq(Fingerprint.compare_lines(lines, crlf_text), empty_diffs)

	var missing_diffs: Array[String] = [refs[6].name, refs[7].name]
	var truncated := "\n".join(lines.slice(0, 6)) + "\n"
	assert_eq(Fingerprint.compare_lines(lines, truncated), missing_diffs)


func test_fingerprint_script_and_resources_are_not_excluded_from_export() -> void:
	assert_true(FileAccess.file_exists("res://core/race_fingerprint.gd"))
	var config := ConfigFile.new()
	var err := config.load("res://export_presets.cfg")
	assert_eq(err, OK, "export_presets.cfg must load")
	if err != OK:
		return

	var resources_to_ship: Array[String] = [
		"core/race_fingerprint.gd",
		"ui/race_session.gd",
		Fingerprint.CIRCUIT.resource_path.trim_prefix("res://"),
		Fingerprint.LIMITS.resource_path.trim_prefix("res://"),
		Fingerprint.EASY.resource_path.trim_prefix("res://"),
		Fingerprint.MEDIUM.resource_path.trim_prefix("res://"),
		Fingerprint.HARD.resource_path.trim_prefix("res://"),
		Fingerprint.ITEMS.resource_path.trim_prefix("res://"),
		Fingerprint.COMPETITION.resource_path.trim_prefix("res://"),
	]

	var preset_count := 0
	for section: String in config.get_sections():
		if not config.has_section_key(section, "exclude_filter"):
			continue
		preset_count += 1
		var raw_filter := String(config.get_value(section, "exclude_filter", ""))
		var patterns: Array[String] = []
		for part: String in raw_filter.split(",", false):
			patterns.append(part.strip_edges())
		assert_true("tools/empreinte_courses.gd".matchn("tools/*"))
		for res_path: String in resources_to_ship:
			for pattern: String in patterns:
				assert_false(res_path.matchn(pattern),
						"%s must not match export exclude pattern %s in %s" % [res_path, pattern, section])
	assert_gt(preset_count, 0, "at least one export preset checked")
