extends GutTest

const SESSION := preload("res://ui/race_session.tscn")
const Session := preload("res://ui/race_session.gd")
const SETTINGS := "user://test_cle_menu.cfg"


func before_each() -> void:
	_remove_settings()


func after_each() -> void:
	_remove_settings()


func _remove_settings() -> void:
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))


func test_menu_preference_applies_to_each_local_hud_and_is_ignored_in_time_trial() -> void:
	var session := SESSION.instantiate() as Session
	session.level = -1
	session.race_settings_path = SETTINGS
	session.touch_enabled = false
	add_child_autofree(session)
	var sources: Array[InputSource] = [InputSource.new(), InputSource.new(), InputSource.new(), InputSource.new()]
	session.set_players(sources)
	session.open_menu()
	assert_eq(session.menu._key_button.text, "Clé : coupée")
	session.menu.switch_key()
	assert_eq(session.menu._key_button.text, "Clé : activée")
	assert_true(TuningStore.load_race(SETTINGS).get("key_enabled") == true)
	session.start_race(1)
	var manager := session.race_manager
	manager.stop()
	manager.phase = RaceManager.Phase.RACING
	assert_true(manager.race_key.enabled)
	await wait_process_frames(2)
	assert_eq(session.views.size(), 4)
	for view: PlayerView in session.views:
		assert_true(view.race_hud._key.visible)
		assert_eq(view.race_hud._key.text, "Clé : à prendre")
	manager.race_key.carrier = 1
	await wait_process_frames(2)
	for view: PlayerView in session.views:
		assert_string_contains(view.race_hud._key.text, manager.slots[1].display_name)
		assert_string_contains(view.race_hud._key.text, "(2e)")
	manager.race_key.consume(manager.tick)
	await wait_process_frames(2)
	for view: PlayerView in session.views:
		assert_eq(view.race_hud._key.text, "Clé : revient dans 10 s")
	session.start_time_trial()
	assert_false(manager.race_key.enabled)
	assert_true(session.key_enabled, "the preference is kept for the next local race")
	assert_same(session.track.definition, Session.TRACKS[0])
	await wait_process_frames(2)
	assert_false(session.views[0].race_hud._key.visible)


func test_grand_prix_applies_menu_key_option_across_cup_races() -> void:
	var session := SESSION.instantiate() as Session
	session.level = -1
	session.laps = 1
	session.race_settings_path = SETTINGS
	session.touch_enabled = false
	add_child_autofree(session)
	session.open_menu()
	session.menu.switch_key()
	assert_true(session.key_enabled)

	session.start_cup(1, null, 77)
	var manager := session.race_manager
	manager.stop()
	assert_true(manager.key_enabled)
	assert_true(manager.race_key.enabled, "race 1 (circuit gris) enables key and portal")
	manager.phase = RaceManager.Phase.RACING
	await wait_process_frames(2)
	assert_true(session.views[0].race_hud._key.visible)

	for i: int in manager.kart_count():
		manager.progress.record_finish(i, 40.0 + float(i), 20.0)
	session.show_cup_standings()
	session.next_cup_race()
	manager.stop()
	assert_true(manager.key_enabled)
	assert_false(manager.race_key.enabled, "race 2 (circuit limites) has no portal")

	for i: int in manager.kart_count():
		manager.progress.record_finish(i, 45.0 + float(i), 22.0)
	session.show_cup_standings()
	session.next_cup_race()
	manager.stop()
	assert_true(manager.key_enabled)
	assert_true(manager.race_key.enabled, "race 3 (circuit gris) keeps the menu key option active")
	manager.phase = RaceManager.Phase.RACING
	await wait_process_frames(2)
	assert_true(session.views[0].race_hud._key.visible)

	session.open_menu()
	session.menu.switch_key()
	assert_false(session.key_enabled)
	session.start_cup(1, null, 78)
	manager.stop()
	assert_false(manager.key_enabled)
	assert_false(manager.race_key.enabled, "menu key off stays off in Grand Prix")
