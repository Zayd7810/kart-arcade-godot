extends GutTest
## Web export adaptations: default quality, hidden Wi-Fi menu, and the web-only
## Perf toggle button on DrivingHud.

const SESSION := preload("res://ui/race_session.tscn")


func test_web_default_graphics_quality_is_medium() -> void:
	assert_eq(GraphicsQuality.default_level("Web"), GraphicsQuality.Level.MEDIUM)
	assert_eq(GraphicsQuality.default_level("web"), GraphicsQuality.Level.MEDIUM)


func test_driving_hud_web_perf_button_is_hidden_by_default_and_toggles_when_enabled() -> void:
	var hud := DrivingHud.new()
	add_child_autofree(hud)
	assert_false(hud.is_web_perf_button_shown(), "hidden on PC and Android")
	assert_false(hud.is_showing_performance())

	hud.set_web_perf_button(true)
	assert_true(hud.is_web_perf_button_shown(), "visible on Web")
	hud._perf_button.pressed.emit()
	assert_true(hud.is_showing_performance(), "tapping Perf opens performance overlay")
	hud._perf_button.pressed.emit()
	assert_false(hud.is_showing_performance(), "tapping Perf again closes performance overlay")


func test_race_menu_hides_network_button_when_unavailable() -> void:
	var menu := RaceMenu.new()
	menu.network_available = false
	add_child_autofree(menu)
	assert_false(menu._network_button.visible, "Wi-Fi button hidden")

	var pc_menu := RaceMenu.new()
	pc_menu.network_available = true
	add_child_autofree(pc_menu)
	assert_not_null(pc_menu._network_button)


func test_race_session_web_mode_hides_network_and_enables_perf_button() -> void:
	var session: Node3D = SESSION.instantiate()
	session.set("kart_settings_path", "user://absent_web_kart.tres")
	session.set("camera_settings_path", "user://absent_web_camera.cfg")
	session.set("gauge_settings_path", "user://absent_web_jauge.tres")
	session.set("sound_settings_path", "user://absent_web_son.cfg")
	session.set("quality_settings_path", "user://absent_web_qualite.cfg")
	session.set("race_settings_path", "user://absent_web_course.cfg")
	session.set("platform_name", "Windows")
	session.set("web_mode", true)
	session.set("touch_enabled", true)
	session.set("level", -1)
	add_child_autofree(session)

	var menu: RaceMenu = session.get("menu")
	var hud: DrivingHud = session.get("hud")
	assert_false(menu.network_available, "Wi-Fi local disabled in Web mode even on Windows")
	assert_false(menu._network_button.visible, "Wi-Fi button hidden")
	assert_true(hud.is_web_perf_button_shown(), "Perf button shown in Web mode")
	assert_true(hud.is_showing_performance(), "performance display starts visible on touch screens")
