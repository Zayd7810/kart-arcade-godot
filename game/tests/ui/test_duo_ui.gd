extends GutTest
## UI tests for Duo mode:
## - menu toggle (default off, U key, saved in settings, disabled in network mode);
## - ignored in Elimination and Time Trial, active in ordinary race and Grand Prix;
## - team pennant on karts, teammate name and team scores in every split-screen HUD;
## - ordinary race ResultsPanel shows kart + team standings (winner highlighted);
## - Grand Prix ResultsPanel adds overall team standings and shows winning team on podium.

const SESSION := preload("res://ui/race_session.tscn")
const Session := preload("res://ui/race_session.gd")
const SETTINGS := "user://test_duo_menu.cfg"
const TT_RECORDS := "user://test_duo_tt_records.cfg"
const TT_GHOSTS := "user://test_duo_tt_ghosts"


func before_each() -> void:
	_clean_files()


func after_each() -> void:
	_clean_files()


func _clean_files() -> void:
	for path: String in [SETTINGS, TT_RECORDS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var da := DirAccess.open(TT_GHOSTS)
	if da != null:
		da.list_dir_begin()
		while true:
			var entry := da.get_next()
			if entry.is_empty():
				break
			if not da.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(TT_GHOSTS.path_join(entry)))
		da.list_dir_end()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TT_GHOSTS))


func _press_and_release(keycode: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = keycode
	down.keycode = keycode
	down.pressed = true
	Input.parse_input_event(down)
	await wait_process_frames(1)
	var up := InputEventKey.new()
	up.physical_keycode = keycode
	up.keycode = keycode
	up.pressed = false
	Input.parse_input_event(up)
	await wait_process_frames(1)


func test_menu_option_persists_disabled_in_network_and_ignored_in_elim_and_time_trial() -> void:
	var session := SESSION.instantiate() as Session
	session.level = -1
	session.laps = 1
	session.race_settings_path = SETTINGS
	session.time_trial_records_path = TT_RECORDS
	session.ghosts_dir = TT_GHOSTS
	session.touch_enabled = false
	add_child_autofree(session)
	session.open_menu()

	assert_false(session.duo_enabled, "Duo is off by default")
	assert_eq(session.menu._duo_button.text, "Duo : coupé")
	assert_false(session.menu._duo_button.disabled)

	# Network race grays out Duo.
	session.network_race = true
	assert_true(session.menu._duo_button.disabled, "Duo is disabled in network races")
	session.menu.switch_duo()
	assert_false(session.duo_enabled, "cannot toggle Duo while disabled for network")
	session.network_race = false
	assert_false(session.menu._duo_button.disabled)

	# Toggle with U key and persist in settings.
	await _press_and_release(KEY_U)
	assert_true(session.duo_enabled)
	assert_eq(session.menu._duo_button.text, "Duo : activé")
	assert_true(TuningStore.load_race(SETTINGS).get("duo") == true)

	# Ignored in Elimination.
	session.start_elimination(1)
	var manager := session.race_manager
	manager.stop()
	assert_false(manager.duo_enabled, "Duo is ignored in Elimination")
	assert_null(manager.teams)
	assert_true(session.duo_enabled, "preference remains saved")

	# Ignored in Time Trial.
	session.start_time_trial()
	manager.stop()
	assert_false(manager.duo_enabled, "Duo is ignored in Time Trial")
	assert_null(manager.teams)
	assert_true(session.duo_enabled, "preference remains saved")


func test_split_screen_hud_kart_badges_and_results_panel_in_duo_race() -> void:
	var session := SESSION.instantiate() as Session
	session.level = -1
	session.laps = 1
	session.race_settings_path = SETTINGS
	session.touch_enabled = false
	session.player_sources = [InputSource.new(), InputSource.new()]
	add_child_autofree(session)
	session.open_menu()
	session.menu.switch_duo()
	session.start_race(1)
	var manager := session.race_manager
	manager.stop()
	manager.phase = RaceManager.Phase.RACING
	assert_not_null(manager.teams)
	assert_true(manager.teams.are_teammates(session.player_indices[0], session.player_indices[1]))

	# Every kart shows its team pennant with its team colour.
	for i: int in session.karts.size():
		var visual: KartVisual = null
		for child: Node in session.karts[i].get_children():
			if child is KartVisual:
				visual = child as KartVisual
				break
		assert_not_null(visual)
		assert_true(visual.has_team_badge(), "kart %d displays team flag in Duo" % i)
		var expected_color := manager.teams.team_color(manager.teams.team_of(i))
		assert_eq(visual.team_badge_color(), expected_color)

	# Every split-screen view HUD displays teammate name and team scores.
	await wait_process_frames(2)
	assert_eq(session.views.size(), 2)
	for view_idx: int in session.views.size():
		var hud := session.views[view_idx].race_hud
		var partner_slot := manager.teams.teammate_of(session.player_indices[view_idx])
		assert_true(hud._team_box.visible, "team HUD box visible in view %d" % view_idx)
		assert_string_contains(hud._teammate_label.text, manager.slots[partner_slot].display_name)
		assert_eq(hud._team_scores.size(), manager.teams.team_count())
		assert_string_contains(hud._team_scores[0].text, "pts")

	# Finish race and check ResultsPanel shows both kart standings and team standings.
	for i: int in manager.kart_count():
		manager.progress.record_finish(i, 40.0 + float(i), 20.0)
	session.results.open()
	assert_true(session.results.visible)
	assert_true(session.results._table.visible)
	assert_true(session.results._team_table.visible)
	assert_true(session.results._team_winner_label.visible)
	assert_string_contains(session.results._team_winner_label.text, "Équipe gagnante")

	# Returning to menu clears team badges.
	session.open_menu()
	for kart: Kart in session.karts:
		for child: Node in kart.get_children():
			if child is KartVisual:
				assert_false((child as KartVisual).has_team_badge())


func test_grand_prix_duo_displays_team_standings_and_final_podium() -> void:
	var session := SESSION.instantiate() as Session
	session.level = -1
	session.laps = 1
	session.race_settings_path = SETTINGS
	session.touch_enabled = false
	session.player_sources = [InputSource.new(), InputSource.new()]
	add_child_autofree(session)
	session.open_menu()
	session.menu.switch_duo()

	var test_cup := CupDef.new()
	test_cup.display_name = "Coupe Duo"
	test_cup.tracks = [Session.TRACKS[0], Session.TRACKS[0]]
	test_cup.laps = 1
	session.start_cup(1, test_cup, 55)
	var manager := session.race_manager
	manager.stop()
	assert_true(manager.duo_enabled)
	assert_not_null(manager.teams)
	var p1_slot := session.player_indices[0]
	var p2_slot := session.player_indices[1]
	assert_true(manager.teams.are_teammates(p1_slot, p2_slot))

	# Race 1 finish -> race results + team standings -> overall standings.
	for i: int in manager.kart_count():
		manager.progress.record_finish(i, 30.0 + float(i), 15.0)
	session.results.open()
	assert_true(session.results._team_table.visible)
	session.show_cup_standings()
	assert_true(session.results._cup_table.visible)
	assert_true(session.results._cup_team_table.visible, "Grand Prix shows overall team standings")

	# Race 2 (reversed grid): J1 and J2 remain teammates!
	session.next_cup_race()
	manager.stop()
	assert_true(manager.duo_enabled)
	assert_true(manager.teams.are_teammates(session.player_indices[0], session.player_indices[1]),
			"cup teams remain fixed despite reversed starting grid")

	for i: int in manager.kart_count():
		manager.progress.record_finish(i, 32.0 + float(i), 16.0)
	session.show_cup_standings()
	assert_true(session.results.cup_finished)
	assert_true(session.results._cup_team_table.visible)
	assert_string_contains(session.results._cup_subtitle.text, "Podium")
	assert_string_contains(session.results._cup_subtitle.text, "Équipe gagnante")
