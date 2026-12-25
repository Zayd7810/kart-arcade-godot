extends GutTest
## Grand Prix scene & end-to-end tests:
## - RaceMenu button & G key launch Grand Prix while respecting settings and
##   disabling in network mode;
## - accelerated full 4-race bot cup: fixed characters/kart types, reversed grid
##   from race 2, coherent final points sum, podium and return to menu;
## - abandoning mid-cup returns to menu and clears cup state;
## - an ordinary race after a cup matches the exact same race before a cup.

const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const MEDIUM: BotSkill = preload("res://input/bots/moyen.tres")
const VITESSE: KartStats = preload("res://kart/stats/vitesse.tres")
const MANIABILITE: KartStats = preload("res://kart/stats/maniabilite.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")

const TEST_DIR := "user://test_grand_prix_ui"
const TEST_REPLAYS := "user://test_grand_prix_ui/replays"
const TEST_RACE_SETTINGS := "user://test_grand_prix_ui/reglages_course.cfg"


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
		session.set("player_source", BotInputSource.new(MEDIUM))
	session.set("kart_settings_path", "user://absent_gp_kart.tres")
	session.set("camera_settings_path", "user://absent_gp_camera.cfg")
	session.set("gauge_settings_path", "user://absent_gp_jauge.tres")
	session.set("sound_settings_path", "user://absent_gp_son.cfg")
	session.set("quality_settings_path", "user://absent_gp_qualite.cfg")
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


func test_menu_grand_prix_button_and_g_key_respect_settings_and_network_lock() -> void:
	var sources: Array[InputSource] = [BotInputSource.new(MEDIUM), BotInputSource.new(MEDIUM)]
	var session := _session(sources, -1, 1)
	var menu: RaceMenu = session.get("menu")
	var manager: RaceManager = session.get("race_manager")

	assert_true(menu.visible)
	assert_eq(menu._grand_prix_button.text, "Grand prix")
	assert_false(menu._grand_prix_button.disabled)

	# Network race greys out the button and blocks G.
	session.set("network_race", true)
	assert_true(menu._grand_prix_button.disabled)
	await _press_and_release(KEY_G)
	assert_true(menu.visible, "G does nothing when network_race disables Grand Prix")
	assert_false(bool(session.get("_in_cup")))
	session.set("network_race", false)
	assert_false(menu._grand_prix_button.disabled)

	# Configure local players' kart types, characters and slipstream before pressing G.
	session.set("kart_types", [VITESSE, MANIABILITE, VITESSE, MANIABILITE] as Array[KartStats])
	session.set("characters", [GARDIEN, FONCEUR, GARDIEN, FONCEUR] as Array[CharacterDef])
	menu.switch_slipstream()
	assert_true(bool(session.get("slipstream_enabled")))

	await _press_and_release(KEY_G)
	manager.stop()
	assert_false(menu.visible, "G launches Grand Prix from menu")
	assert_true(bool(session.get("_in_cup")))
	assert_eq(manager.kart_count(), 8)
	assert_eq(manager.local_human_count(), 2)
	assert_eq((session.get("views") as Array).size(), 2)
	assert_true(manager.slipstream_enabled)
	var p_indices: Array = session.get("player_indices")
	var p0 := int(p_indices[0])
	var p1 := int(p_indices[1])
	assert_eq(manager.slots[p0].kart_stats.display_name, "Vitesse")
	assert_eq(manager.slots[p1].kart_stats.display_name, "Maniabilité")
	assert_same(manager.slots[p0].character, GARDIEN)
	assert_same(manager.slots[p1].character, FONCEUR)


func test_full_four_race_cup_with_bots_reversed_grid_podium_and_menu_return() -> void:
	var session := _session([], -1, 1)
	var manager: RaceManager = session.get("race_manager")
	var results: ResultsPanel = session.get("results")
	var menu: RaceMenu = session.get("menu")
	var cup := SessionScript.CUPS[0]

	await _press_and_release(KEY_G)
	assert_true(bool(session.get("_in_cup")))
	var cup_state: CupState = session.get("_cup_state")
	assert_not_null(cup_state)

	var fixed_identity: Dictionary[String, Array] = {}
	var expected_points: Dictionary[String, int] = {}

	for race_idx: int in cup.race_count():
		manager.stop()
		await wait_physics_frames(2)
		assert_same((session.get("track") as Track).definition, cup.track_at(race_idx),
				"race %d uses expected circuit" % (race_idx + 1))

		if race_idx == 0:
			for slot: PlayerSlot in manager.slots:
				fixed_identity[slot.display_name] = [
					slot.character,
					slot.kart_stats.display_name if slot.kart_stats != null else "",
					slot.deck.display_name if slot.deck != null else "",
				]
				expected_points[slot.display_name] = 0
		else:
			# Participants keep their fixed character, kart type and deck across races.
			for slot: PlayerSlot in manager.slots:
				var kept: Array = fixed_identity[slot.display_name]
				assert_same(slot.character, kept[0], "%s keeps character in race %d" % [slot.display_name, race_idx + 1])
				assert_eq(slot.kart_stats.display_name, kept[1], "%s keeps kart type in race %d" % [slot.display_name, race_idx + 1])
				assert_eq(slot.deck.display_name, kept[2], "%s keeps deck in race %d" % [slot.display_name, race_idx + 1])
			# Starting grid follows reversed overall standings.
			var ranked_before := cup_state.standings()
			var expected_grid: Array[String] = []
			for entrant: CupState.Entrant in ranked_before:
				expected_grid.append(entrant.display_name)
			if CupState.REVERSE_GRID:
				expected_grid.reverse()
			for grid_idx: int in manager.slots.size():
				assert_eq(manager.slots[grid_idx].display_name, expected_grid[grid_idx],
						"race %d grid slot %d matches reversed standings" % [race_idx + 1, grid_idx])

		var max_tick := manager.go_tick + Simulation.ticks(150.0)
		while manager.phase != RaceManager.Phase.FINISHED and manager.tick < max_tick:
			manager.step()
		assert_eq(manager.phase, RaceManager.Phase.FINISHED, "race %d finishes completely" % (race_idx + 1))
		assert_true(results.visible, "results panel opens after race %d" % (race_idx + 1))
		assert_eq(results.cup_view, ResultsPanel.CupView.RACE)
		assert_eq(results._restart.text, "Classement général")

		if race_idx == 0:
			var replay_res: Dictionary = session.call("save_current_replay")
			assert_true(bool(replay_res["ok"]), "cup race remains recordable as a replay")

		for place: int in manager.progress.standings.size():
			var slot_idx := manager.progress.standings[place]
			var name := manager.slots[slot_idx].display_name
			expected_points[name] += CupState.points_for_place(place)

		# Enter opens overall standings.
		await _press_and_release(KEY_ENTER)
		assert_eq(results.cup_view, ResultsPanel.CupView.STANDINGS)
		assert_true(results._cup_table.visible)
		for entrant: CupState.Entrant in cup_state.entrants:
			assert_eq(entrant.points, expected_points[entrant.display_name],
					"points sum matches after race %d for %s" % [race_idx + 1, entrant.display_name])

		if race_idx < cup.race_count() - 1:
			assert_eq(results._restart.text, "Course suivante")
			assert_string_contains(results._cup_subtitle.text, "Course %d / %d" % [race_idx + 2, cup.race_count()])
			assert_string_contains(results._cup_subtitle.text, cup.track_at(race_idx + 1).display_name)
			await _press_and_release(KEY_ENTER)
		else:
			assert_true(cup_state.is_finished())
			assert_false(results._restart.visible, "no next-race button after final race")
			assert_eq(results._menu_button.text, "Retour au menu")
			assert_string_contains(results._title.text, "Classement final")
			assert_string_contains(results._cup_subtitle.text, "Podium")
			await _press_and_release(KEY_ENTER)
			assert_true(menu.visible, "returns to menu after final standings")
			assert_false(bool(session.get("_in_cup")))
			assert_null(session.get("_cup_state"))


func test_abandon_mid_cup_returns_to_menu_and_clears_state() -> void:
	var session := _session([], -1, 1)
	var manager: RaceManager = session.get("race_manager")
	var menu: RaceMenu = session.get("menu")

	await _press_and_release(KEY_G)
	manager.stop()
	await wait_physics_frames(2)

	# Finish race 1 and advance to race 2 (which switches track to Circuit des limites).
	var max_tick := manager.go_tick + Simulation.ticks(150.0)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < max_tick:
		manager.step()
	await _press_and_release(KEY_ENTER)
	await _press_and_release(KEY_ENTER)
	manager.stop()
	assert_same((session.get("track") as Track).definition, SessionScript.TRACKS[2])

	# Abandon race 2 with Backspace.
	await _press_and_release(KEY_BACKSPACE)
	assert_true(menu.visible)
	assert_false(bool(session.get("_in_cup")))
	assert_null(session.get("_cup_state"))
	assert_false((session.get("results") as ResultsPanel).cup_mode)
	assert_same((session.get("track") as Track).definition, SessionScript.TRACKS[0],
			"original selected track is restored")
	var p_indices: Array = session.get("player_indices")
	assert_eq(p_indices, [7], "local player back at the back of the grid")


func test_ordinary_race_after_cup_matches_same_seed_before_cup() -> void:
	# Reference ordinary race at seed 1 before any cup.
	var ref_session := _session([], -1, 1)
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

	# Second session: enter a cup, reach race 2, abandon, then run ordinary race at seed 1.
	var after_session := _session([], -1, 1)
	var after_manager: RaceManager = after_session.get("race_manager")
	after_session.call("start_cup", 1)
	after_manager.stop()
	await wait_physics_frames(2)
	while after_manager.phase != RaceManager.Phase.FINISHED and after_manager.tick < Simulation.ticks(150.0):
		after_manager.step()
	after_session.call("show_cup_standings")
	after_session.call("next_cup_race")
	after_manager.stop()
	after_session.call("open_menu")

	after_session.set("_races", 0)
	after_session.call("start_race", 1)
	after_manager.stop()
	await wait_physics_frames(2)
	while after_manager.phase != RaceManager.Phase.FINISHED and after_manager.tick < Simulation.ticks(150.0):
		after_manager.step()
	assert_eq(after_manager.phase, RaceManager.Phase.FINISHED)
	assert_eq(RaceReplay.state_fingerprint(after_manager), ref_hash,
			"ordinary race after cup has identical state fingerprint for same seed")
	assert_eq(after_manager.progress.standings, ref_standings)
	assert_eq(after_manager.progress.finish_times, ref_times)
