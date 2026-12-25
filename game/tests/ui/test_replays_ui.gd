extends GutTest
## UI and RaceSession integration for step 6 (visible replay):
## - ReplaysScreen opened from RaceMenu lists files and refuses older versions;
## - saving a replay from the finish screen writes a valid file;
## - watching a replay drives every kart with ReplayInputSource, supports
##   camera kart switching, pause and fast-forward x2/x4 with no effect on the
##   result, restart, and displays "IDENTIQUE" at the end.

const SESSION := preload("res://ui/race_session.tscn")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const TEST_REPLAYS := "user://test_replays_ui"
const TEST_RACE_SETTINGS := "user://test_replay_reglages_course.cfg"


func after_each() -> void:
	var da := DirAccess.open(TEST_REPLAYS)
	if da != null:
		da.list_dir_begin()
		while true:
			var entry := da.get_next()
			if entry.is_empty():
				break
			if not da.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_REPLAYS.path_join(entry)))
		da.list_dir_end()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_REPLAYS))
	if FileAccess.file_exists(TEST_RACE_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RACE_SETTINGS))


func _session(level: int = -1, laps: int = 1) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	var autopilot := AutopilotSource.new()
	session.set("player_source", autopilot)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("replays_dir", TEST_REPLAYS)
	session.set("touch_enabled", false)
	session.set("level", level)
	session.set("laps", laps)
	add_child_autofree(session)
	autopilot.kart = session.get("kart")
	var track: Track = session.get("track")
	autopilot.path = track.path
	return session


func _make_dummy_replay(seed_val: int, track_name: String) -> RaceReplay:
	var r := RaceReplay.new()
	r.created_at = "28/11/2026 14:00"
	r.race_seed = seed_val
	r.start_tick = 0
	r.tick_count = 10
	r.end_tick = 10
	r.completed = true
	r.track_path = "res://tracks/circuit_gris.tres"
	r.track_name = track_name
	r.laps = 1
	r.has_items = false
	var slot := RaceReplay.SlotInfo.new()
	slot.kind = PlayerSlot.Kind.BOT
	slot.display_name = "Bot 1"
	r.slots = [slot]
	r.input_changes = [[]]
	r.standings = PackedInt32Array([0])
	r.finish_order = PackedInt32Array([0])
	r.finish_times = PackedFloat64Array([1.0])
	r.best_lap_times = PackedFloat64Array([1.0])
	r.final_hash = "dummy"
	return r


func test_replays_screen_from_menu_lists_files_and_refuses_older_format() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_REPLAYS))
	assert_eq(_make_dummy_replay(1, "Circuit gris").save_file(TEST_REPLAYS.path_join("replay_20261128_100000_gris.json")), OK)
	assert_eq(_make_dummy_replay(2, "Circuit gris 2").save_file(TEST_REPLAYS.path_join("replay_20261128_110000_gris.json")), OK)
	var old_file := FileAccess.open(TEST_REPLAYS.path_join("replay_20261128_090000_ancien.json"), FileAccess.WRITE)
	old_file.store_string(JSON.stringify({"version": 0, "race_seed": 1}))
	old_file.close()

	var session := _session(-1)
	var menu: RaceMenu = session.get("menu")
	var replays: ReplaysScreen = session.get("replays_screen")
	assert_true(menu.visible)
	assert_false(replays.visible)
	assert_eq(menu._replays_button.text, "Replays")

	menu._replays_button.pressed.emit()
	assert_false(menu.visible)
	assert_true(replays.visible)
	assert_eq(replays.list_count(), 3, "lists both valid replays and the old file")
	assert_string_contains(replays.row_text(0), "Circuit gris 2")
	assert_string_contains(replays.row_text(2), "Refusé")

	# Selecting and activating the old file refuses cleanly with a message.
	replays.select(2)
	assert_false(replays.activate_selected(), "old version must be refused")
	assert_true(replays.visible, "stays on Replays screen")
	assert_string_contains(replays.error_text().to_lower(), "ancienne")

	# Closing returns to the main menu.
	replays.close_screen()
	assert_false(replays.visible)
	assert_true(menu.visible)

	var select_button := InputEventJoypadButton.new()
	select_button.button_index = JOY_BUTTON_BACK
	select_button.pressed = true
	menu._unhandled_input(select_button)
	assert_true(replays.visible, "Select opens Replays from the main menu")


func test_save_replay_and_playback_with_pause_fast_forward_and_camera_switch() -> void:
	var session := _session(1, 1)
	var manager: RaceManager = session.get("race_manager")
	var results: ResultsPanel = session.get("results")
	var replays: ReplaysScreen = session.get("replays_screen")
	var replay_hud: ReplayHud = session.get("replay_hud")

	# Run the 1-lap race fast to completion.
	manager.stop()
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(120.0):
		manager.step()
	assert_eq(manager.phase, RaceManager.Phase.FINISHED)
	results.open()
	assert_true(results.visible)
	assert_true(results._save_replay.visible)
	assert_false(results._save_replay.disabled)
	assert_eq(results._save_replay.focus_mode, Control.FOCUS_NONE)

	results._save_replay.pressed.emit()
	assert_true(results._save_replay.disabled, "button confirms save")
	var listed := RaceReplay.list_files(TEST_REPLAYS)
	assert_eq(listed.size(), 1, "one replay saved in folder")
	assert_true(listed[0].valid)

	# Open the Replays screen and launch the recorded replay.
	session.call("open_replays")
	assert_true(replays.visible)
	assert_eq(replays.list_count(), 1)
	assert_true(replays.activate_selected())
	assert_false(replays.visible)
	assert_true(bool(session.get("_in_replay")))
	assert_true(replay_hud.visible)

	for slot: PlayerSlot in manager.slots:
		assert_true(slot.input_source is ReplayInputSource, "every kart driven by ReplayInputSource")

	# Camera switch changes watched kart and HUD target.
	var initial_kart: Kart = session.get("kart")
	var initial_slot := int(session.get("player_index"))
	session.call("switch_replay_kart", 1)
	var next_slot := int(session.get("player_index"))
	var cam := session.get("camera") as ChaseCamera
	var rh := session.get("race_hud") as RaceHud
	var audio := session.get("audio") as RaceAudio
	assert_ne(next_slot, initial_slot)
	assert_ne(session.get("kart"), initial_kart)
	assert_same(cam.target, session.get("kart"))
	assert_eq(rh.player_index, next_slot)
	assert_eq(replay_hud.watched_slot, next_slot)
	assert_eq(audio.player_indices, [next_slot] as Array[int])
	var follows_motion := cam.follows_motion
	_send_key(session, KEY_C)
	assert_eq(cam.follows_motion, not follows_motion)

	# Keyboard shortcuts during replay: number key switches kart, Space pauses, V cycles speed.
	_send_key(session, KEY_2)
	assert_eq(int(session.get("player_index")), 1)
	_send_key(session, KEY_RIGHT)
	assert_eq(int(session.get("player_index")), 2)
	_send_key(session, KEY_SPACE)
	assert_false(manager.running, "Space toggles pause")
	_send_key(session, KEY_SPACE)
	assert_true(manager.running, "Space resumes")
	_send_key(session, KEY_V)
	assert_eq(manager.playback_speed, 2, "V cycles x1 -> x2")
	_send_key(session, KEY_V)
	assert_eq(manager.playback_speed, 4, "V cycles x2 -> x4")
	_send_key(session, KEY_V)
	assert_eq(manager.playback_speed, 1, "V cycles x4 -> x1")

	# Pause freezes the simulation completely.
	session.call("toggle_replay_pause")
	assert_false(manager.running)
	await wait_physics_frames(1)
	var paused_tick := manager.tick
	await wait_physics_frames(6)
	assert_eq(manager.tick, paused_tick, "pause prevents ticks from advancing")

	# Resume + x2 and x4 speed advance 2 and 4 ticks per physics frame.
	session.call("toggle_replay_pause")
	assert_true(manager.running)
	session.call("set_replay_speed", 2)
	await get_tree().physics_frame
	var before_x2 := manager.tick
	for i: int in 5:
		await get_tree().physics_frame
	assert_eq(manager.tick - before_x2, 10, "x2 advances 2 ticks per physics frame")

	session.call("set_replay_speed", 4)
	var before_x4 := manager.tick
	for i: int in 5:
		await get_tree().physics_frame
	assert_eq(manager.tick - before_x4, 20, "x4 advances 4 ticks per physics frame")

	# Continue at x4 through the race, including the exact stop on the last tick.
	var active_replay: RaceReplay = session.get("_active_replay")
	while manager.running and manager.tick < active_replay.end_tick:
		manager._physics_process(Simulation.DT)
	assert_eq(manager.tick, active_replay.end_tick)
	assert_false(manager.running)
	assert_true(results.visible, "finish screen opens at the end of the replay")
	assert_true(results.replay_mode)
	assert_true(results.replay_check_ok, "pause and x2/x4 left the final result identical")
	assert_string_contains(results.replay_check_text, "IDENTIQUE")

	# Restarting the replay resets to start_tick cleanly.
	session.call("restart_replay")
	assert_false(results.visible)
	assert_eq(manager.tick, active_replay.start_tick)
	assert_true(manager.running)

	# Leaving replay mode returns cleanly to the main menu with 8 karts.
	session.call("open_menu")
	assert_false(bool(session.get("_in_replay")))
	assert_false(replay_hud.visible)
	assert_true((session.get("menu") as RaceMenu).visible)
	assert_eq((session.get("karts") as Array).size(), 8)


func _send_key(target: Node, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.pressed = true
	target.call("_unhandled_input", ev)
