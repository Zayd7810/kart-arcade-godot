extends GutTest
## Time Trial mode end-to-end tests:
## - RaceMenu entry (button and T key) keeps chosen circuit, kart type & character;
## - solo kart without bots, item boxes, ulti gauge or slipstream, and no place on HUD;
## - accelerated race finishes, writes record & ghost, shows "Nouveau record !";
## - next run loads and replays half-transparent visual-only ghost, G toggles visibility
##   for the session, ghost disappears at the end of its recording, corrupted ghost ignored;
## - lap crossing deltas shown in green / red; Enter restarts and Backspace returns to menu.

const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const VITESSE: KartStats = preload("res://kart/stats/vitesse.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")

const TEST_DIR := "user://test_time_trial_ui"
const TEST_RECORDS := "user://test_time_trial_ui/records_chrono.cfg"
const TEST_GHOSTS := "user://test_time_trial_ui/fantomes"
const TEST_RACE_SETTINGS := "user://test_time_trial_ui/reglages_course.cfg"


func after_each() -> void:
	_remove_tree(TEST_DIR)


func _remove_tree(dir_path: String) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	while true:
		var entry := da.get_next()
		if entry.is_empty():
			break
		var child := dir_path.path_join(entry)
		if da.current_is_dir():
			_remove_tree(child)
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(child))
	da.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path))


func _session(laps: int = 1) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	var autopilot := AutopilotSource.new()
	session.set("player_source", autopilot)
	session.set("kart_settings_path", "user://absent_tt_kart.tres")
	session.set("camera_settings_path", "user://absent_tt_camera.cfg")
	session.set("gauge_settings_path", "user://absent_tt_jauge.tres")
	session.set("sound_settings_path", "user://absent_tt_son.cfg")
	session.set("quality_settings_path", "user://absent_tt_qualite.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("time_trial_records_path", TEST_RECORDS)
	session.set("ghosts_dir", TEST_GHOSTS)
	session.set("touch_enabled", false)
	session.set("level", -1)
	session.set("laps", laps)
	add_child_autofree(session)
	autopilot.kart = session.get("kart")
	autopilot.path = (session.get("track") as Track).path
	return session


func _press_and_release(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await wait_process_frames(2)


func test_menu_t_launches_solo_time_trial_without_bots_items_ultis_or_slipstream() -> void:
	var session := _session(1)
	var menu: RaceMenu = session.get("menu")
	var race_manager: RaceManager = session.get("race_manager")
	var autopilot: AutopilotSource = session.get("player_source")

	assert_true(menu.visible)
	assert_eq(menu._time_trial_button.text, "Contre-la-montre")

	# Pick kart type, character, enable slipstream, and switch circuit before pressing T.
	session.set("kart_types", [VITESSE, VITESSE, VITESSE, VITESSE] as Array[KartStats])
	session.set("characters", [GARDIEN, GARDIEN, GARDIEN, GARDIEN] as Array[CharacterDef])
	menu.switch_slipstream()
	assert_true(bool(session.get("slipstream_enabled")))

	await _press_and_release(KEY_C)
	var selected_track := (session.get("track") as Track).definition
	assert_same(selected_track, SessionScript.TRACKS[1], "C selects the circuit for time trial")

	await _press_and_release(KEY_T)
	assert_false(menu.visible, "T starts time trial from the menu")
	assert_true(bool(session.get("_in_time_trial")))
	assert_eq(race_manager.kart_count(), 1, "only player 1 in RaceManager")
	assert_eq(race_manager.karts.size(), 1)
	assert_eq((session.get("karts") as Array).size(), 1)
	assert_true(race_manager.slots[0].is_local_human())
	assert_eq(race_manager.slots[0].kart_stats.display_name, "Vitesse", "chosen kart type kept")
	assert_same(race_manager.slots[0].character, GARDIEN, "chosen character kept")
	assert_false(race_manager.items.is_active(), "no items in time trial")
	assert_true(race_manager.items.box_positions.is_empty(), "no item boxes")
	assert_false(race_manager.abilities.is_active(), "no ulti in time trial")
	assert_false(race_manager.slipstream_enabled, "slipstream disabled in time trial")

	var items_view: RaceItemsView = session.get_node("Objets")
	await wait_physics_frames(2)
	assert_true(items_view._boxes.is_empty(), "no box meshes rendered")

	var race_hud: RaceHud = session.get("race_hud")
	var hud: DrivingHud = session.get("hud")
	assert_true(race_hud.time_trial)
	race_manager.stop()
	race_manager.phase = RaceManager.Phase.RACING
	hud.set_help_shown(false)
	await wait_process_frames(2)
	assert_true(race_hud._lap.visible, "lap counter shown")
	assert_true(race_hud._time.visible, "race timer shown")
	assert_false(race_hud._place.visible, "no place on screen")
	assert_false(race_hud._gauge.visible, "ulti gauge hidden")
	autopilot.kart = session.get("kart")
	autopilot.path = (session.get("track") as Track).path


func test_time_trial_saves_record_and_ghost_then_replays_toggles_and_shows_deltas() -> void:
	var session := _session(2)
	var autopilot: AutopilotSource = session.get("player_source")
	var manager: RaceManager = session.get("race_manager")
	var results: ResultsPanel = session.get("results")

	await _press_and_release(KEY_T)
	autopilot.kart = session.get("kart")
	autopilot.path = (session.get("track") as Track).path
	assert_null(session.get("_ghost_view"), "no ghost before the first record")

	# Run 1 (2 laps) in accelerated simulation.
	manager.stop()
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(150.0):
		manager.step()
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "time trial race finished")
	assert_true(results.visible, "finish panel opens")
	assert_true(results.time_trial_mode)
	assert_true(results.time_trial_new_record)
	assert_eq(results._replay_status.text, "Nouveau record !")
	assert_false(results._table.visible)

	var track_id := TimeTrialRecords.track_key((session.get("track") as Track).definition)
	var saved_record := TimeTrialRecords.load_record(track_id, 2, TEST_RECORDS)
	assert_true(saved_record.has_best_time())
	assert_true(saved_record.has_best_lap())
	assert_eq(saved_record.lap_splits.size(), 2)

	var ghost_path := GhostRecording.file_path(track_id, 2, TEST_GHOSTS)
	assert_true(FileAccess.file_exists(ghost_path), "ghost file written on new record")
	var loaded_ghost := GhostRecording.load_file(ghost_path)
	assert_not_null(loaded_ghost)
	assert_gt(loaded_ghost.frames.size(), 10)
	assert_eq(loaded_ghost.frames[1].tick - loaded_ghost.frames[0].tick, 2, "recorded every 2 ticks")

	# Enter restarts time trial and loads the saved ghost.
	await _press_and_release(KEY_ENTER)
	manager.stop()
	assert_false(results.visible)
	assert_eq(manager.phase, RaceManager.Phase.COUNTDOWN)
	assert_eq(manager.karts.size(), 1, "ghost is not in RaceManager.karts")
	autopilot.kart = session.get("kart")
	var ghost_view: GhostKartView = session.get("_ghost_view")
	assert_not_null(ghost_view, "ghost loaded on next run")
	assert_true(ghost_view.visible, "ghost shown at countdown")
	assert_true(ghost_view.find_children("*", "CollisionShape3D", true, false).is_empty(),
			"ghost has no collision shapes")
	assert_true(ghost_view.find_children("*", "PhysicsBody3D", true, false).is_empty(),
			"ghost has no physics body")

	# G toggles ghost visibility and keeps it for the session.
	await _press_and_release(KEY_G)
	assert_false(ghost_view.visible, "G hides ghost")
	assert_false(bool(session.get("ghost_enabled")))
	await _press_and_release(KEY_G)
	assert_true(ghost_view.visible, "G shows ghost again")
	assert_true(bool(session.get("ghost_enabled")))

	# Step past the countdown and verify ghost moves and RaceHud shows record delta at lap 1.
	var start_pos := ghost_view.global_position
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()
	for _i: int in 30:
		manager.step()
	assert_gt(ghost_view.global_position.distance_to(start_pos), 1.0, "ghost moves after start signal")
	assert_lt(ghost_view.global_position.distance_to((session.get("kart") as Kart).global_position), 0.25,
			"ghost stays aligned with identical second run")

	# Make the player slightly slower on lap 2 by braking briefly? No, check delta sign helper & live lap crossing!
	while manager.progress.laps_done(0) < 1 and manager.tick < Simulation.ticks(90.0):
		manager.step()
	var race_hud: RaceHud = session.get("race_hud")
	await wait_process_frames(2)
	assert_true(race_hud._delta_label.visible, "record delta shown on lap crossing")

	# Step well past the ghost's recording end: ghost must disappear.
	var end_tick := manager.go_tick + loaded_ghost.duration_ticks + 5
	while manager.tick < end_tick:
		manager.step()
	assert_false(ghost_view.visible, "ghost disappears at the end of its recording")

	# Backspace returns to the main menu and restores 8 karts & abilities.
	await _press_and_release(KEY_BACKSPACE)
	var menu: RaceMenu = session.get("menu")
	assert_true(menu.visible)
	assert_false(bool(session.get("_in_time_trial")))
	assert_eq((session.get("karts") as Array).size(), 8)
	assert_true(manager.abilities.enabled)


func test_corrupted_ghost_file_is_ignored_without_error_and_hud_formats_deltas() -> void:
	assert_eq(RaceHud.format_delta(-0.42), "−0,42 s")
	assert_eq(RaceHud.format_delta(1.10), "+1,10 s")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_GHOSTS))
	var session := _session(1)
	var track_id := TimeTrialRecords.track_key((session.get("track") as Track).definition)
	var ghost_path := GhostRecording.file_path(track_id, 1, TEST_GHOSTS)
	var corrupt := FileAccess.open(ghost_path, FileAccess.WRITE)
	corrupt.store_string("corrupted-ghost-data")
	corrupt.close()

	await _press_and_release(KEY_T)
	assert_true(bool(session.get("_in_time_trial")))
	assert_null(session.get("_ghost_view"), "corrupted ghost file ignored cleanly")
	var race_hud: RaceHud = session.get("race_hud")
	race_hud._show_record_delta(-0.42, false)
	assert_eq(race_hud._delta_label.text, "−0,42 s")
	assert_eq(race_hud._delta_label.get_theme_color("font_color"), RaceHud.DELTA_FASTER_COLOR)
	race_hud._show_record_delta(1.10, false)
	assert_eq(race_hud._delta_label.text, "+1,10 s")
	assert_eq(race_hud._delta_label.get_theme_color("font_color"), RaceHud.DELTA_SLOWER_COLOR)
