extends GutTest
## Tests for the "ulti ready" indicator in 3D world space (UltiReadyView) and
## in RaceHud standings, across single/split screen, bots, invisibility,
## acting state, Sosie persistence, and race finish.

const SESSION := preload("res://ui/race_session.tscn")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const FANTOME: CharacterDef = preload("res://abilities/personnages/fantome.tres")
const SOSIE: CharacterDef = preload("res://abilities/personnages/sosie.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")


func _session(players: int) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	var sources: Array[InputSource] = []
	for _i: int in players:
		sources.append(InputSource.new())
	session.set("player_sources", sources)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("quality_settings_path", "user://absent_reglages_qualite.cfg")
	session.set("race_settings_path", "user://absent_reglages_course.cfg")
	session.set("touch_enabled", false)
	session.set("level", -1)
	add_child_autofree(session)
	return session


func _ulti_ready_view(session: Node3D) -> UltiReadyView:
	for child: Node in session.get_children():
		if child is UltiReadyView:
			return child as UltiReadyView
	return null


func _views(session: Node3D) -> Array[PlayerView]:
	var found: Array[PlayerView] = []
	found.assign(session.get("views"))
	return found


func _indices(session: Node3D) -> Array[int]:
	var found: Array[int] = []
	found.assign(session.get("player_indices"))
	return found


func _place_of(progress: RaceProgress, slot_index: int) -> int:
	return progress.places[slot_index] - 1


func test_world_and_hud_icons_show_for_players_and_bots_in_split_screen() -> void:
	var session := _session(2)
	var manager: RaceManager = session.get("race_manager")
	var indices := _indices(session)
	var p0 := indices[0]
	var p1 := indices[1]
	var bot0 := 0
	var bot1 := 1
	manager.start_race(1)
	manager.slots[p0].character = FONCEUR
	manager.slots[p1].character = FANTOME
	manager.slots[bot0].character = GARDIEN
	manager.slots[bot1].character = SOSIE
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	await wait_process_frames(2)

	var world_view := _ulti_ready_view(session)
	assert_not_null(world_view, "RaceSession adds UltiReadyView")
	var views := _views(session)
	assert_eq(views.size(), 2, "two split-screen views")

	# Below 100 %: no 3D or HUD icons shown.
	manager.abilities.gauges[p0] = 0.9
	manager.abilities.gauges[bot0] = 0.5
	await wait_process_frames(2)
	assert_false(world_view.has_sign(p0))
	assert_false(world_view.has_sign(bot0))
	for view: PlayerView in views:
		assert_false(view.race_hud.is_ready_shown(_place_of(manager.progress, p0)))
		assert_false(view.race_hud.is_ready_shown(_place_of(manager.progress, bot0)))

	# Full gauge on player 0 and bot 0: shown in 3D in character colour and in every split HUD.
	manager.abilities.gauges[p0] = 1.0
	manager.abilities.gauges[bot0] = 1.0
	await wait_process_frames(2)
	assert_true(world_view.has_sign(p0), "player 0 ready icon in 3D")
	assert_true(world_view.has_sign(bot0), "bot 0 ready icon in 3D")
	assert_eq(world_view.sign_for(p0).text, UltiReadyView.SYMBOL)
	assert_eq(world_view.sign_for(p0).modulate, FONCEUR.color)
	assert_eq(world_view.sign_for(bot0).modulate, GARDIEN.color)
	for view: PlayerView in views:
		var rank0 := _place_of(manager.progress, p0)
		var rank_bot := _place_of(manager.progress, bot0)
		assert_true(view.race_hud.is_ready_shown(rank0), "player 0 icon in split HUD")
		assert_true(view.race_hud.is_ready_shown(rank_bot), "bot 0 icon in split HUD")
		assert_eq(view.race_hud.ready_badge(rank0).text, UltiReadyView.SYMBOL)
		assert_eq(view.race_hud.ready_badge(rank0).get_theme_color("font_color"), FONCEUR.color)
		assert_eq(view.race_hud.ready_badge(rank_bot).get_theme_color("font_color"), GARDIEN.color)

	# While an ulti is acting (even if gauge were set back to 1.0): icons stay hidden.
	manager.powers.fire(p0, FONCEUR.ulti)
	assert_true(manager.abilities.is_acting(p0))
	await wait_process_frames(2)
	assert_false(world_view.has_sign(p0), "hidden while ulti is acting")
	assert_false(views[0].race_hud.is_ready_shown(_place_of(manager.progress, p0)))

	# Invisible kart (Fantôme) hides the 3D sign even if gauge is forced full.
	manager.powers.fire(p1, FANTOME.ulti)
	manager.abilities.gauges[p1] = 1.0
	await wait_process_frames(2)
	assert_false(world_view.has_sign(p1), "invisible kart never shows 3D ulti sign")

	# Sosie with an active Clone keeps filling and shows ready icon again at 100 % so Clone can be recast.
	manager.powers.fire(bot1, SOSIE.ulti)
	manager.abilities.gauges[bot1] = 1.0
	await wait_process_frames(2)
	assert_true(world_view.has_sign(bot1), "Sosie shows ready icon when ready to recast Clone")
	assert_true(views[1].race_hud.is_ready_shown(_place_of(manager.progress, bot1)))

	# Finished kart hides its ready icon.
	manager.progress.finish_times[bot0] = 45.0
	await wait_process_frames(2)
	assert_false(world_view.has_sign(bot0), "finished kart hides 3D ready icon")
	assert_false(views[0].race_hud.is_ready_shown(_place_of(manager.progress, bot0)))
