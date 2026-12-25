extends GutTest
## UI and integration tests for MainMenu ("E"), MenuTheme, and RaceSession integration.

const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const TEST_PROFILE := "user://test_main_menu_profil.cfg"
const TEST_RACE_SETTINGS := "user://test_main_menu_course.cfg"


func before_each() -> void:
	_cleanup()


func after_each() -> void:
	_cleanup()


func _cleanup() -> void:
	for path: String in [TEST_PROFILE, TEST_RACE_SETTINGS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _session(with_main_menu: bool = true, level: int = -1, touch: bool = false) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	session.set("player_source", AutopilotSource.new())
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("quality_settings_path", "user://absent_reglages_qualite.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("profile_path", TEST_PROFILE)
	session.set("touch_enabled", touch)
	session.set("show_main_menu", with_main_menu)
	session.set("level", level)
	add_child_autofree(session)
	var autopilot: AutopilotSource = session.get("player_source")
	autopilot.kart = session.get("kart")
	autopilot.path = (session.get("track") as Track).path
	return session


func _press_key(keycode: Key, ctrl: bool = false, shift: bool = false) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = keycode
		key.keycode = keycode
		key.ctrl_pressed = ctrl
		key.shift_pressed = shift
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(1)


func _press_pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await wait_process_frames(1)


func test_five_tabs_in_order_home_default_and_tab_switching_with_wrap() -> void:
	var session := _session(true)
	var main_menu: MainMenu = session.get("main_menu")
	var race_menu: RaceMenu = session.get("menu")
	assert_true(main_menu.visible)
	assert_false(race_menu.visible)

	var titles: Array[String] = []
	for btn: Button in main_menu._tab_buttons:
		titles.append(btn.text)
	assert_eq(titles, ["Boutique", "Collection", "Accueil", "Carrière", "Classé"])
	assert_eq(main_menu.active_tab, MainMenu.Tab.HOME, "Home tab is active by default")

	await wait_process_frames(2)
	assert_lt(main_menu._tab_bar_panel.size.x, main_menu.get_viewport().get_visible_rect().size.x * 0.8,
			"tab bar does not take the full screen width")

	# Gamepad RB / LB switching with wrap-around.
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(main_menu.active_tab, MainMenu.Tab.CAREER)
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(main_menu.active_tab, MainMenu.Tab.RANKED)
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(main_menu.active_tab, MainMenu.Tab.SHOP, "RB wraps from Ranked to Shop")
	await _press_pad(JOY_BUTTON_LEFT_SHOULDER)
	assert_eq(main_menu.active_tab, MainMenu.Tab.RANKED, "LB wraps from Shop to Ranked")

	# Keyboard Q / E switching.
	await _press_key(KEY_E)
	assert_eq(main_menu.active_tab, MainMenu.Tab.SHOP)
	await _press_key(KEY_E)
	assert_eq(main_menu.active_tab, MainMenu.Tab.COLLECTION)
	await _press_key(KEY_Q)
	assert_eq(main_menu.active_tab, MainMenu.Tab.SHOP)
	await _press_key(KEY_Q)
	assert_eq(main_menu.active_tab, MainMenu.Tab.RANKED)

	# Ctrl+Tab / Ctrl+Shift+Tab also switch tabs.
	await _press_key(KEY_TAB, true, false)
	assert_eq(main_menu.active_tab, MainMenu.Tab.SHOP)
	await _press_key(KEY_TAB, true, true)
	assert_eq(main_menu.active_tab, MainMenu.Tab.RANKED)


func test_career_and_soon_tabs_are_disabled_hero_slot_exists_and_buttons_are_touch_sized() -> void:
	var session := _session(true)
	var main_menu: MainMenu = session.get("main_menu")
	await wait_process_frames(2)

	# Career tile is disabled, non-focusable, and pressing it emits nothing.
	assert_true(main_menu._career_tile.disabled)
	assert_eq(main_menu._career_tile.focus_mode, Control.FOCUS_NONE)
	assert_ne(main_menu.get_viewport().gui_get_focus_owner(), main_menu._career_tile)
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	assert_ne(main_menu.get_viewport().gui_get_focus_owner(), main_menu._career_tile)
	watch_signals(main_menu)
	main_menu._career_tile.pressed.emit()
	assert_signal_emit_count(main_menu, "quick_race_requested", 0)
	assert_signal_emit_count(main_menu, "mode_race_requested", 0)

	# Safe margins respect >= 24 px.
	assert_gte(main_menu._margins.get_theme_constant("margin_left"), 24)
	assert_gte(main_menu._margins.get_theme_constant("margin_top"), 24)
	assert_gte(main_menu._margins.get_theme_constant("margin_right"), 24)
	assert_gte(main_menu._margins.get_theme_constant("margin_bottom"), 24)

	# Shop / Career / Ranked placeholders are disabled and non-clickable.
	assert_true(main_menu._shop_placeholder.disabled)
	assert_eq(main_menu._shop_placeholder.focus_mode, Control.FOCUS_NONE)
	assert_true(main_menu._career_placeholder.disabled)
	assert_eq(main_menu._career_placeholder.focus_mode, Control.FOCUS_NONE)
	assert_true(main_menu._ranked_placeholder.disabled)
	assert_eq(main_menu._ranked_placeholder.focus_mode, Control.FOCUS_NONE)
	assert_true(main_menu._cosmetics_placeholder.disabled)
	assert_eq(main_menu._cosmetics_placeholder.focus_mode, Control.FOCUS_NONE)

	# HeroSlot placeholder exists as an empty Control.
	var hero := main_menu.find_child("HeroSlot", true, false) as Control
	assert_not_null(hero)
	assert_eq(hero.get_child_count(), 0, "HeroSlot stays empty for future 3D preview")

	# Touch buttons are at least 48 dp tall.
	var touch_buttons: Array[Button] = []
	touch_buttons.append_array(main_menu._tab_buttons)
	touch_buttons.append_array([
		main_menu._settings_button,
		main_menu._quit_friends_button,
		main_menu._quick_race_tile,
		main_menu._friends_tile,
		main_menu._deck_button,
		main_menu._friends_players_button,
		main_menu._friends_gp_button,
		main_menu._friends_elim_button,
		main_menu._friends_duo_button,
		main_menu._friends_tt_button,
		main_menu._friends_replays_button,
	])
	for btn: Button in touch_buttons:
		assert_gte(btn.custom_minimum_size.y, 48.0, "button %s >= 48 px" % btn.name)


func test_friends_space_hides_tabs_and_money_shows_banner_and_quit_returns_home() -> void:
	var session := _session(true)
	var main_menu: MainMenu = session.get("main_menu")
	await wait_process_frames(2)

	main_menu._friends_tile.pressed.emit()
	await wait_process_frames(1)
	assert_true(main_menu.in_friends)
	assert_false(main_menu._tab_bar_panel.visible, "tabs hidden in Entre amis")
	assert_false(main_menu._money_badge.visible, "money hidden in Entre amis")
	assert_true(main_menu._friends_banner.visible, "banner visible in Entre amis")
	assert_true(main_menu._quit_friends_button.visible, "Quitter button visible in Entre amis")

	# Pressing LB/RB while in Entre amis does not switch tabs.
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	assert_true(main_menu.in_friends)

	main_menu._quit_friends_button.pressed.emit()
	await wait_process_frames(1)
	assert_false(main_menu.in_friends)
	assert_eq(main_menu.active_tab, MainMenu.Tab.HOME)
	assert_true(main_menu._tab_bar_panel.visible)
	assert_true(main_menu._money_badge.visible)
	assert_false(main_menu._friends_banner.visible)


func test_selecting_driver_in_collection_updates_profile_and_player_one_character() -> void:
	var session := _session(true)
	var main_menu: MainMenu = session.get("main_menu")
	var manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))

	main_menu.select_tab(MainMenu.Tab.COLLECTION, false)
	await wait_process_frames(1)
	assert_eq(main_menu._driver_buttons.size(), SessionScript.CHARACTERS.size())

	var target_char := SessionScript.CHARACTERS[4]
	main_menu._driver_buttons[4].pressed.emit()
	await wait_process_frames(1)

	var reloaded := PlayerProfile.load_from(TEST_PROFILE)
	assert_eq(reloaded.driver_path, target_char.resource_path, "profile persisted chosen driver")
	assert_same(manager.slots[player].character, target_char, "slot character updated")
	var chars: Array[CharacterDef] = []
	chars.assign(session.get("characters"))
	assert_same(chars[0], target_char, "characters[0] updated")


func test_quick_race_from_main_menu_opens_race_menu_and_starts_normal_race() -> void:
	var session := _session(true)
	var main_menu: MainMenu = session.get("main_menu")
	var race_menu: RaceMenu = session.get("menu")
	var manager: RaceManager = session.get("race_manager")

	assert_true(main_menu.visible)
	assert_false(race_menu.visible)
	assert_false(manager.running)

	main_menu._quick_race_tile.pressed.emit()
	await wait_process_frames(1)
	assert_false(main_menu.visible)
	assert_true(race_menu.visible)

	# Back button on RaceMenu returns to MainMenu.
	race_menu._main_menu_button.pressed.emit()
	await wait_process_frames(1)
	assert_true(main_menu.visible)
	assert_false(race_menu.visible)

	# Re-enter Quick Race and start a race with chosen bot level.
	main_menu._quick_race_tile.pressed.emit()
	await wait_process_frames(1)
	race_menu.level_chosen.emit(1)
	await wait_physics_frames(2)
	assert_false(race_menu.visible)
	assert_false(main_menu.visible)
	assert_true(manager.running)
	assert_eq(manager.phase, RaceManager.Phase.COUNTDOWN)


func test_races_without_main_menu_still_work_as_before() -> void:
	var direct := _session(false, 1)
	var main_menu: MainMenu = direct.get("main_menu")
	var manager: RaceManager = direct.get("race_manager")
	assert_false(main_menu.visible)
	assert_true(manager.running)
	assert_eq(manager.phase, RaceManager.Phase.COUNTDOWN)

	var menu_first := _session(false, -1)
	var m_main: MainMenu = menu_first.get("main_menu")
	var m_race: RaceMenu = menu_first.get("menu")
	assert_false(m_main.visible)
	assert_true(m_race.visible, "default show_main_menu=false preserves RaceMenu startup")


func test_gamepad_dpad_a_b_settings_and_sounds_and_friends_modes() -> void:
	var session := _session(true)
	var main_menu: MainMenu = session.get("main_menu")
	var race_menu: RaceMenu = session.get("menu")
	var tuning: TuningPanel = session.get("tuning")
	var audio: RaceAudio = session.get("audio")
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))

	await wait_process_frames(2)
	assert_eq(played.size(), 0, "opening main menu is silent")
	assert_same(main_menu.get_viewport().gui_get_focus_owner(), main_menu._quick_race_tile)

	# D-pad down moves focus to Entre amis, A enters Entre amis, B exits back to Accueil.
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	assert_same(main_menu.get_viewport().gui_get_focus_owner(), main_menu._friends_tile)
	assert_true(played.has(&"menu_deplacement"))
	await _press_pad(JOY_BUTTON_A)
	assert_true(main_menu.in_friends)
	assert_true(played.has(&"menu_valider"))
	await _press_pad(JOY_BUTTON_B)
	assert_false(main_menu.in_friends)
	assert_true(played.has(&"menu_retour"))

	# Settings button opens TuningPanel.
	assert_false(tuning.visible)
	main_menu._settings_button.pressed.emit()
	await wait_process_frames(1)
	assert_true(tuning.visible)
	main_menu._settings_button.pressed.emit()
	await wait_process_frames(1)
	assert_false(tuning.visible)

	# Collection -> Karts updates kart_types[0], Objets opens DeckScreen and returns to Collection.
	main_menu.select_tab(MainMenu.Tab.COLLECTION, false)
	main_menu.select_collection_sub(MainMenu.CollectionSub.KARTS, false)
	await wait_process_frames(1)
	main_menu._kart_buttons[1].pressed.emit()
	await wait_process_frames(1)
	var ktypes: Array[KartStats] = []
	ktypes.assign(session.get("kart_types"))
	assert_same(ktypes[0], SessionScript.KART_TYPES[1])

	main_menu.select_collection_sub(MainMenu.CollectionSub.ITEMS, false)
	await wait_process_frames(1)
	main_menu._deck_button.pressed.emit()
	var deck_screen: DeckScreen = session.get("deck_screen")
	assert_true(deck_screen.visible)
	assert_false(main_menu.visible)
	deck_screen.confirm()
	assert_false(deck_screen.visible)
	assert_true(main_menu.visible)
	assert_eq(main_menu.active_tab, MainMenu.Tab.COLLECTION)

	# Entre amis -> Grand prix opens RaceMenu with Grand prix ready.
	main_menu.enter_friends()
	main_menu._friends_gp_button.pressed.emit()
	await wait_process_frames(1)
	assert_false(main_menu.visible)
	assert_true(race_menu.visible)
	assert_true(race_menu.friends_mode)
	assert_eq(race_menu.selected_mode, &"grand_prix")
	assert_same(race_menu.get_viewport().gui_get_focus_owner(), race_menu._launch_button)
	race_menu._main_menu_button.pressed.emit()
	await wait_process_frames(1)
	assert_true(main_menu.visible)
	assert_true(main_menu.in_friends)

	# Entre amis -> Replays opens ReplaysScreen and closing returns to Entre amis.
	main_menu.enter_friends()
	main_menu._friends_replays_button.pressed.emit()
	var replays: ReplaysScreen = session.get("replays_screen")
	assert_true(replays.visible)
	assert_true(replays.friends_mode)
	replays.close_screen()
	assert_true(main_menu.visible)
	assert_true(main_menu.in_friends)


func test_quick_race_mode_picker_setup_cards_advanced_collapse_and_escape_navigation() -> void:
	var session := _session(true)
	var main_menu: MainMenu = session.get("main_menu")
	var race_menu: RaceMenu = session.get("menu")
	var manager: RaceManager = session.get("race_manager")
	await wait_process_frames(2)

	# Quick Race opens Mode Picker page first.
	main_menu._quick_race_tile.pressed.emit()
	await wait_process_frames(1)
	assert_true(race_menu.visible)
	assert_false(race_menu.friends_mode)
	assert_eq(race_menu.active_page, RaceMenu.Page.MODE_SELECT)

	# Choosing Elimination opens Setup page with Elimination mode selected.
	race_menu._mode_tiles[&"elimination"].pressed.emit()
	await wait_process_frames(1)
	assert_eq(race_menu.active_page, RaceMenu.Page.SETUP)
	assert_eq(race_menu.selected_mode, &"elimination")
	assert_true(race_menu._back_to_modes_button.visible)
	assert_string_contains(race_menu._launch_button.text, "Élimination")

	# Escape returns one step (Setup -> Mode Picker -> MainMenu).
	await _press_key(KEY_ESCAPE)
	assert_true(race_menu.visible)
	assert_eq(race_menu.active_page, RaceMenu.Page.MODE_SELECT)
	await _press_key(KEY_ESCAPE)
	assert_false(race_menu.visible)
	assert_true(main_menu.visible)

	# Re-enter Quick Race -> Course, check laps +/-, bot level select, and collapsible advanced settings.
	main_menu._quick_race_tile.pressed.emit()
	await wait_process_frames(1)
	race_menu._mode_tiles[&"race"].pressed.emit()
	await wait_process_frames(1)
	assert_eq(race_menu.selected_mode, &"race")
	assert_false(race_menu.advanced_expanded)
	assert_false(race_menu._advanced_body.visible)

	# Step laps up and check session laps updates.
	var initial_laps := race_menu.laps
	race_menu._laps_plus_button.pressed.emit()
	assert_eq(race_menu.laps, initial_laps + 1)
	assert_eq(int(session.get("laps")), initial_laps + 1)

	# Expand Advanced settings and verify contextual hint updates per option.
	race_menu._advanced_toggle.pressed.emit()
	assert_true(race_menu.advanced_expanded)
	assert_true(race_menu._advanced_body.visible)
	race_menu._key_button.pressed.emit()
	assert_string_contains(race_menu._option_hint.text, "Clé activée")

	# Touch minimum heights are respected on new controls too.
	for btn: Button in [
		race_menu._main_menu_button,
		race_menu._back_to_modes_button,
		race_menu._track_button,
		race_menu._laps_minus_button,
		race_menu._laps_plus_button,
		race_menu._deck_button,
		race_menu._advanced_toggle,
		race_menu._launch_button,
	]:
		assert_gte(btn.custom_minimum_size.y, MenuTheme.TOUCH_MIN_HEIGHT, "button %s >= 56 px" % btn.name)

	# Select Difficile and press Launch -> starts Countdown.
	race_menu._buttons[2].pressed.emit()
	assert_string_contains(race_menu._option_hint.text, RaceMenu.LEVELS[2][1])
	race_menu._launch_button.pressed.emit()
	await wait_physics_frames(2)
	assert_false(race_menu.visible)
	assert_true(manager.running)
	assert_eq(manager.phase, RaceManager.Phase.COUNTDOWN)


func test_friends_join_and_escape_back_to_friends_space() -> void:
	var session := _session(true)
	var main_menu: MainMenu = session.get("main_menu")
	var join: JoinScreen = session.get("join")
	var race_menu: RaceMenu = session.get("menu")
	await wait_process_frames(2)

	main_menu.enter_friends()
	main_menu._friends_players_button.pressed.emit()
	await wait_process_frames(1)
	assert_true(join.visible)
	assert_true(join.friends_mode)
	assert_gte(join._back_button.custom_minimum_size.y, MenuTheme.TOUCH_MIN_HEIGHT)
	assert_gte(join._continue_button.custom_minimum_size.y, MenuTheme.TOUCH_MIN_HEIGHT)

	# Escape from JoinScreen returns to Entre amis.
	await _press_key(KEY_ESCAPE)
	assert_false(join.visible)
	assert_true(main_menu.visible)
	assert_true(main_menu.in_friends)

	# Confirming JoinScreen opens RaceMenu Setup in Friends mode.
	main_menu._friends_players_button.pressed.emit()
	await wait_process_frames(1)
	join.confirm()
	await wait_process_frames(1)
	assert_false(join.visible)
	assert_true(race_menu.visible)
	assert_true(race_menu.friends_mode)
