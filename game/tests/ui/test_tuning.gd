extends GutTest
## The in-game settings menu (docs §7): every setting gets a French slider
## (kart, camera, ulti gauge), changes apply at once, and tuned values are
## saved and read back.

const SESSION := preload("res://ui/race_session.tscn")
const TEST_KART := "user://test_reglages_kart.tres"
const TEST_CAMERA := "user://test_reglages_camera.cfg"
const TEST_GAUGE := "user://test_reglages_jauge.tres"
const TEST_SOUND := "user://test_reglages_son.cfg"
const TEST_QUALITY := "user://test_reglages_qualite.cfg"


func after_each() -> void:
	# The gauge rules are shared by every race: back to the defaults.
	TuningStore.copy_values(GaugeRules.new(), RaceAbilities.DEFAULT_RULES)
	RaceAudio.set_volume(1.0)
	for path: String in [TEST_KART, TEST_CAMERA, TEST_GAUGE, TEST_SOUND, TEST_QUALITY]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _session() -> Node3D:
	var session: Node3D = SESSION.instantiate()
	session.set("player_source", InputSource.new())
	session.set("kart_settings_path", TEST_KART)
	session.set("camera_settings_path", TEST_CAMERA)
	session.set("gauge_settings_path", TEST_GAUGE)
	session.set("sound_settings_path", TEST_SOUND)
	session.set("quality_settings_path", TEST_QUALITY)
	session.set("race_settings_path", "user://absent_reglages_course.cfg")
	session.set("touch_enabled", false)
	session.set("level", 1)
	add_child_autofree(session)
	return session


func test_every_setting_has_a_french_name_and_every_name_a_setting() -> void:
	var kart_names: Array[String] = []
	for property: Dictionary in TuningStore.tunable_properties(KartStats.new()):
		kart_names.append(property["name"])
		assert_true(TuningPanel.GROUP_NAMES.has(property["group"]), "group %s named" % property["group"])
	var camera := ChaseCamera.new()
	var camera_names: Array[String] = []
	for property: Dictionary in TuningStore.tunable_properties(camera):
		camera_names.append(property["name"])
	camera.free()
	var unnamed: Array[String] = []
	for name: String in kart_names:
		if not TuningPanel.KART_LABELS.has(name):
			unnamed.append(name)
	for name: String in camera_names:
		if not TuningPanel.CAMERA_LABELS.has(name):
			unnamed.append(name)
	var stale: Array[String] = []
	for name: String in TuningPanel.KART_LABELS:
		if not kart_names.has(name):
			stale.append(name)
	for name: String in TuningPanel.CAMERA_LABELS:
		if not camera_names.has(name):
			stale.append(name)
	var gauge_names: Array[String] = []
	for property: Dictionary in TuningStore.tunable_properties(GaugeRules.new()):
		gauge_names.append(property["name"])
		assert_true(TuningPanel.GAUGE_GROUP_NAMES.has(property["group"]), "group %s named" % property["group"])
		if not TuningPanel.GAUGE_LABELS.has(property["name"]):
			unnamed.append(property["name"])
	for name: String in TuningPanel.GAUGE_LABELS:
		if not gauge_names.has(name):
			stale.append(name)
	assert_false(kart_names.has("weight"),
			"no weight slider: every kart shares the player's stats, so it would change nothing")
	assert_eq(unnamed, [] as Array[String], "settings without a French name")
	assert_eq(stale, [] as Array[String], "French names of settings that no longer exist")


func test_settings_ranges_come_from_the_code() -> void:
	var found := {}
	for property: Dictionary in TuningStore.tunable_properties(KartStats.new()):
		found[property["name"]] = property
	var top_speed: Dictionary = found["max_speed"]
	assert_eq(top_speed["min"], 5.0)
	assert_eq(top_speed["max"], 60.0)
	assert_eq(top_speed["step"], 0.5)
	assert_eq(top_speed["group"], "Engine")


func test_saved_kart_settings_come_back_and_absent_ones_change_nothing() -> void:
	var tuned := KartStats.new()
	tuned.max_speed = 31.5
	tuned.drift_slip_angle = 25.0
	assert_eq(TuningStore.save_kart(tuned, TEST_KART), OK)
	var fresh := KartStats.new()
	assert_true(TuningStore.load_kart(fresh, TEST_KART))
	assert_eq(fresh.max_speed, 31.5)
	assert_eq(fresh.drift_slip_angle, 25.0)
	var untouched := KartStats.new()
	assert_false(TuningStore.load_kart(untouched, "user://absent_reglages.tres"))
	assert_eq(untouched.max_speed, KartStats.new().max_speed)


func test_camera_settings_come_back() -> void:
	var camera: ChaseCamera = autofree(ChaseCamera.new())
	camera.distance = 9.0
	camera.follows_motion = false
	assert_eq(TuningStore.save_camera(camera, TEST_CAMERA), OK)
	var other: ChaseCamera = autofree(ChaseCamera.new())
	assert_true(TuningStore.load_camera(other, TEST_CAMERA))
	assert_eq(other.distance, 9.0)
	assert_false(other.follows_motion)


func test_the_gauge_sliders_tune_the_ulti_gauge_of_every_race_and_saving_keeps_them() -> void:
	var session := _session()
	var tuning: TuningPanel = session.get("tuning")
	var race_manager: RaceManager = session.get("race_manager")
	# A variable: a property read straight off the constant would be read
	# once, when the script is compiled.
	var rules: GaugeRules = RaceAbilities.DEFAULT_RULES
	assert_same(race_manager.abilities.rules(), rules, "the race fills its gauges by them")
	assert_same(tuning.gauge, rules, "and the menu tunes them")
	tuning.gauge_sliders["hit"].value = 0.25
	assert_eq(race_manager.abilities.rules().hit, 0.25, "at once")
	assert_string_contains(tuning._value_labels[tuning.gauge_sliders["hit"]].text, "25", "shown in percent")
	tuning.save()
	assert_true(FileAccess.file_exists(TEST_GAUGE), "gauge settings saved")
	tuning.reset_to_defaults()
	assert_eq(rules.hit, GaugeRules.new().hit, "back to the default")
	assert_true(TuningStore.load_gauge(rules, TEST_GAUGE))
	assert_eq(rules.hit, 0.25, "read back")
	var untouched := GaugeRules.new()
	assert_false(TuningStore.load_gauge(untouched, "user://absent_reglages_jauge.tres"))


func test_copied_settings_read_like_a_stats_file() -> void:
	var text := TuningStore.describe(KartStats.new())
	assert_string_contains(text, "max_speed = 30.0")
	assert_string_contains(text, "drift_turn_rate = 1.3")


func test_a_slider_changes_the_kart_at_once() -> void:
	var session := _session()
	var kart: Kart = session.get("kart")
	var tuning: TuningPanel = session.get("tuning")
	tuning.kart_sliders["max_speed"].value = 30.0
	assert_eq(kart.stats.max_speed, 30.0)
	var rest := kart.rest_height()
	tuning.kart_sliders["ride_height"].value = 0.5
	assert_almost_eq(kart.rest_height() - rest, 0.2, 1e-6, "and what derives from it")
	tuning.camera_sliders["distance"].value = 8.0
	var camera: ChaseCamera = session.get("camera")
	assert_eq(camera.distance, 8.0)


func test_defaults_undo_the_changes_and_saving_keeps_them() -> void:
	var session := _session()
	var kart: Kart = session.get("kart")
	var tuning: TuningPanel = session.get("tuning")
	tuning.kart_sliders["max_speed"].value = 30.0
	tuning.save()
	assert_true(FileAccess.file_exists(TEST_KART), "kart settings saved")
	assert_true(FileAccess.file_exists(TEST_CAMERA), "camera settings saved")
	tuning.reset_to_defaults()
	assert_eq(kart.stats.max_speed, KartStats.new().max_speed, "back to the default")
	assert_eq(tuning.kart_sliders["max_speed"].value, KartStats.new().max_speed, "slider too")
	# A new session reads the saved value back.
	var next := _session()
	var next_kart: Kart = next.get("kart")
	assert_eq(next_kart.stats.max_speed, 30.0)


func _press_tab(session: Node3D) -> void:
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.keycode = KEY_TAB
	tab.pressed = true
	session.call("_unhandled_input", tab)


## Network race (Wi-Fi local, piece 1): the developer menu closes and stays
## shut, from the keyboard and the touch button alike, and the kart keeps
## the settings it started with.
func test_a_network_race_closes_the_menu_and_keeps_it_shut() -> void:
	var session := _session()
	var tuning: TuningPanel = session.get("tuning")
	var kart: Kart = session.get("kart")
	var speed := kart.stats.max_speed
	_press_tab(session)
	assert_true(tuning.visible, "open before the network race")
	session.set("network_race", true)
	assert_false(tuning.visible, "a network race closes it")
	_press_tab(session)
	assert_false(tuning.visible, "Tab does not open it")
	session.call("_toggle_settings")
	assert_false(tuning.visible, "the touch button does not open it either")
	assert_eq(kart.stats.max_speed, speed, "the kart keeps its settings")
	session.set("network_race", false)
	_press_tab(session)
	assert_true(tuning.visible, "back to a local race, Tab opens it again")
	_press_tab(session)
	assert_false(tuning.visible, "and closes it")


func test_a_session_set_for_the_network_before_it_starts_never_opens_the_menu() -> void:
	var session: Node3D = SESSION.instantiate()
	session.set("player_source", InputSource.new())
	session.set("kart_settings_path", TEST_KART)
	session.set("camera_settings_path", TEST_CAMERA)
	session.set("gauge_settings_path", TEST_GAUGE)
	session.set("sound_settings_path", TEST_SOUND)
	session.set("quality_settings_path", TEST_QUALITY)
	session.set("race_settings_path", "user://absent_reglages_course.cfg")
	session.set("touch_enabled", false)
	session.set("level", 1)
	session.set("network_race", true)
	add_child_autofree(session)
	var tuning: TuningPanel = session.get("tuning")
	assert_true(tuning.locked)
	_press_tab(session)
	assert_false(tuning.visible)


func test_pause_freezes_the_race_and_tab_opens_the_menu() -> void:
	var session := _session()
	var tuning: TuningPanel = session.get("tuning")
	var race_manager: RaceManager = session.get("race_manager")
	assert_false(tuning.visible, "closed at start")
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.keycode = KEY_TAB
	tab.pressed = true
	session.call("_unhandled_input", tab)
	assert_true(tuning.visible, "Tab opens it")
	tuning.toggle_pause()
	assert_false(race_manager.running, "paused")
	assert_eq(tuning.pause_button.text, "Reprendre")
	tuning.toggle_pause()
	assert_true(race_manager.running)
