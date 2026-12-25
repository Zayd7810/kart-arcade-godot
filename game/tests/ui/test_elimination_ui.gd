extends GutTest
## Elimination mode scene & end-to-end UI tests:
## - RaceMenu button & E key keep ordinary settings and disable in network mode;
## - 5 s warning shows HUD countdown, last kart name in red, and red 3D mark;
## - eliminated human player disappears, sees leader with "Éliminé · X", and keys do nothing;
## - ResultsPanel shows winner + "éliminé à ..." in reverse elimination order;
## - an ordinary race after Elimination matches the exact same seed before Elimination.

const SESSION := preload("res://ui/race_session.tscn")
const MEDIUM: BotSkill = preload("res://input/bots/moyen.tres")
const VITESSE: KartStats = preload("res://kart/stats/vitesse.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")

const TEST_DIR := "user://test_elimination_ui"
const TEST_REPLAYS := "user://test_elimination_ui/replays"
const TEST_RACE_SETTINGS := "user://test_elimination_ui/reglages_course.cfg"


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


func _session(sources: Array[InputSource] = [], level: int = -1, laps: int = 1) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	if not sources.is_empty():
		session.set("player_sources", sources)
	else:
		session.set("player_source", KeyboardInputSource.new())
	session.set("kart_settings_path", "user://absent_elim_kart.tres")
	session.set("camera_settings_path", "user://absent_elim_camera.cfg")
	session.set("gauge_settings_path", "user://absent_elim_jauge.tres")
	session.set("sound_settings_path", "user://absent_elim_son.cfg")
	session.set("quality_settings_path", "user://absent_elim_qualite.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("replays_dir", TEST_REPLAYS)
	session.set("touch_enabled", false)
	session.set("level", level)
	session.set("laps", laps)
	add_child_autofree(session)
	return session


func _press_and_release(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await wait_process_frames(2)


func test_menu_button_and_e_key_keep_settings_and_block_network() -> void:
	var sources: Array[InputSource] = [BotInputSource.new(MEDIUM), BotInputSource.new(MEDIUM)]
	var session := _session(sources, -1, 1)
	var menu: RaceMenu = session.get("menu")
	var manager: RaceManager = session.get("race_manager")

	assert_true(menu.visible)
	assert_eq(menu._elimination_button.text, "Élimination")
	assert_false(menu._elimination_button.disabled)

	# Network race greys out the button and ignores E.
	session.set("network_race", true)
	assert_true(menu._elimination_button.disabled)
	await _press_and_release(KEY_E)
	assert_true(menu.visible, "E does nothing when network_race disables Elimination")
	assert_false(bool(session.get("_in_elimination")))
	session.set("network_race", false)
	assert_false(menu._elimination_button.disabled)

	# Choose custom settings before launching Elimination with E.
	session.set("kart_types", [VITESSE, VITESSE, VITESSE, VITESSE] as Array[KartStats])
	session.set("characters", [GARDIEN, GARDIEN, GARDIEN, GARDIEN] as Array[CharacterDef])
	menu.switch_slipstream()
	assert_true(bool(session.get("slipstream_enabled")))

	await _press_and_release(KEY_E)
	manager.stop()
	assert_false(menu.visible, "E launches Elimination from menu")
	assert_true(bool(session.get("_in_elimination")))
	assert_not_null(manager.elimination)
	assert_eq(manager.kart_count(), 8)
	assert_eq(manager.local_human_count(), 2)
	assert_eq((session.get("views") as Array).size(), 2)
	assert_true(manager.slipstream_enabled)
	var p_indices: Array = session.get("player_indices")
	assert_eq(manager.slots[int(p_indices[0])].kart_stats.display_name, "Vitesse")
	assert_same(manager.slots[int(p_indices[0])].character, GARDIEN)


func test_warning_hud_red_mark_eliminated_spectator_and_results() -> void:
	var session := _session([], -1, 1)
	var manager: RaceManager = session.get("race_manager")
	var results: ResultsPanel = session.get("results")
	var elim_view: EliminationView = session.get_node("Elimination")

	await _press_and_release(KEY_E)
	manager.stop()
	await wait_physics_frames(2)

	var views: Array = session.get("views")
	var view: PlayerView = views[0]
	var race_hud: RaceHud = view.race_hud
	var human_slot: int = session.get("player_index")
	var elim := manager.elimination

	# Step into the 5 s warning before first elimination at 30 s (human stays idle -> last).
	var warn_tick := manager.go_tick + Simulation.ticks(26.0)
	while manager.tick < warn_tick:
		manager.step()
	await wait_process_frames(2)

	assert_true(elim.is_warning(manager.tick))
	var at_risk := elim.last_alive(manager.progress)
	assert_eq(at_risk, human_slot, "idle human is currently last")
	assert_true(race_hud._elimination_countdown.visible, "warning countdown visible in HUD")
	assert_string_contains(race_hud._elimination_countdown.text, "Élimination dans")
	assert_eq(race_hud._elimination_countdown.get_theme_color("font_color"), RaceHud.ELIMINATION_DANGER_COLOR)
	var last_row: Label = race_hud._standings[7]
	assert_eq(last_row.get_theme_color("font_color"), RaceHud.ELIMINATION_DANGER_COLOR,
			"last kart's name turns red in standings during warning")
	assert_true(elim_view.warning_mark.visible, "red 3D mark shown above last kart")
	assert_eq(elim_view.warning_target_slot, human_slot)
	assert_eq(elim_view.warning_mark.modulate, EliminationView.MARK_COLOR)

	# Step to exact 30 s elimination of the human player.
	var first_elim_tick := manager.go_tick + Simulation.ticks(30.0)
	while manager.tick < first_elim_tick:
		manager.step()
	await wait_process_frames(2)

	assert_true(manager.is_eliminated(human_slot))
	assert_false(manager.karts[human_slot].visible, "eliminated kart disappears from track")
	assert_eq(race_hud._place.text, "Éliminé · 8e")
	assert_eq(race_hud._message.text, "Éliminé · 8e")
	var leader_slot := manager.progress.standings[0]
	assert_same(view.camera.target, manager.karts[leader_slot],
			"eliminated human player's view follows the race leader")

	# Pressing and releasing driving/item/ulti keys must have no effect on the eliminated kart.
	var frozen_pos := manager.karts[human_slot].state.transform.origin
	for key: Key in [KEY_W, KEY_D, KEY_E, KEY_R]:
		var down := InputEventKey.new()
		down.physical_keycode = key
		down.pressed = true
		Input.parse_input_event(down)
	for _i: int in 20:
		manager.step()
	for key: Key in [KEY_W, KEY_D, KEY_E, KEY_R]:
		var up := InputEventKey.new()
		up.physical_keycode = key
		up.pressed = false
		Input.parse_input_event(up)
	await wait_process_frames(2)
	assert_eq(manager.karts[human_slot].state.transform.origin, frozen_pos,
			"eliminated human player cannot act with keys")
	assert_true(manager.karts[human_slot].state.velocity.is_zero_approx())

	# Finish the full Elimination race up to the single survivor.
	var max_tick := manager.go_tick + Simulation.ticks(220.0)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < max_tick:
		manager.step()
	await wait_process_frames(2)
	assert_eq(manager.phase, RaceManager.Phase.FINISHED)
	assert_true(results.visible, "ResultsPanel opens at end of Elimination")
	assert_eq((results._rows[0][2] as Label).text, "Vainqueur")
	assert_eq((results._rows[7][2] as Label).text, "éliminé à 0:30")
	var replay_res: Dictionary = session.call("save_current_replay")
	assert_true(bool(replay_res["ok"]), "Elimination race can be saved as replay")


func test_ordinary_race_after_elimination_matches_before() -> void:
	var ref_session := _session([BotInputSource.new(MEDIUM)], -1, 1)
	var ref_manager: RaceManager = ref_session.get("race_manager")
	ref_session.call("start_race", 1)
	ref_manager.stop()
	await wait_physics_frames(2)
	while ref_manager.phase != RaceManager.Phase.FINISHED and ref_manager.tick < Simulation.ticks(150.0):
		ref_manager.step()
	assert_eq(ref_manager.phase, RaceManager.Phase.FINISHED)
	var ref_hash := RaceReplay.state_fingerprint(ref_manager)
	var ref_standings := ref_manager.progress.standings.duplicate()
	var ref_times := ref_manager.progress.finish_times.duplicate()
	remove_child(ref_session)
	ref_session.free()
	await wait_physics_frames(2)

	var after_session := _session([BotInputSource.new(MEDIUM)], -1, 1)
	var after_manager: RaceManager = after_session.get("race_manager")
	await _press_and_release(KEY_E)
	after_manager.stop()
	await wait_physics_frames(2)
	var first_elim := after_manager.go_tick + Simulation.ticks(30.0)
	while after_manager.tick < first_elim:
		after_manager.step()
	assert_true(after_manager.is_eliminated(after_manager.elimination.elimination_order[0]))

	# Return to menu via Backspace, then start an ordinary race at the same seed (seed 1).
	await _press_and_release(KEY_BACKSPACE)
	assert_false(bool(after_session.get("_in_elimination")))
	assert_null(after_manager.elimination)
	after_session.set("_races", 0)
	after_session.call("start_race", 1)
	after_manager.stop()
	await wait_physics_frames(2)
	while after_manager.phase != RaceManager.Phase.FINISHED and after_manager.tick < Simulation.ticks(150.0):
		after_manager.step()

	assert_eq(after_manager.phase, RaceManager.Phase.FINISHED)
	assert_eq(after_manager.progress.standings, ref_standings)
	assert_eq(after_manager.progress.finish_times, ref_times)
	assert_eq(RaceReplay.state_fingerprint(after_manager), ref_hash,
			"ordinary race after Elimination matches before Elimination bit-for-bit")
