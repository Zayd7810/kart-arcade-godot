extends GutTest
## Split screen on PC (docs §4.5): 1 to 4 local players, one view each with
## its camera and race display, bots up to 8 karts, a finish screen for all.

const SESSION := preload("res://ui/race_session.tscn")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const FANTOME: CharacterDef = preload("res://abilities/personnages/fantome.tres")
const FRAGILE: ItemDef = preload("res://items/objets/fragile.tres")

var _past_countdown: int = Simulation.ticks(RaceManager.COUNTDOWN_TIME) + 5


## A race of `players` local players, each driven by the test autopilot
## (or `sources` when given), straight to the countdown unless `level` < 0.
func _session(players: int, level: int = 1, laps: int = 0, given: Array[InputSource] = [],
		stacked: bool = false, race_settings: String = "user://absent_reglages_course.cfg") -> Node3D:
	var session: Node3D = SESSION.instantiate()
	session.set("stacked_views", stacked)
	var autopilots: Array[AutopilotSource] = []
	var sources := given.duplicate()
	if sources.is_empty() and players > 0:
		for player: int in players:
			var autopilot := AutopilotSource.new()
			autopilots.append(autopilot)
			sources.append(autopilot)
	session.set("player_sources", sources)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("quality_settings_path", "user://absent_reglages_qualite.cfg")
	session.set("race_settings_path", race_settings)
	session.set("touch_enabled", false)
	session.set("level", level)
	session.set("laps", laps)
	add_child_autofree(session)
	var track: Track = session.get("track")
	for player: int in autopilots.size():
		autopilots[player].kart = _karts(session)[_indices(session)[player]]
		autopilots[player].path = track.path
	return session


func _karts(session: Node3D) -> Array[Kart]:
	var karts: Array[Kart] = []
	karts.assign(session.get("karts"))
	return karts


func _indices(session: Node3D) -> Array[int]:
	var indices: Array[int] = []
	indices.assign(session.get("player_indices"))
	return indices


func _views(session: Node3D) -> Array[PlayerView]:
	var views: Array[PlayerView] = []
	views.assign(session.get("views"))
	return views


func test_the_layouts_share_the_screen_without_overlap() -> void:
	assert_eq(PlayerView.layout(1), [PlayerView.FULL] as Array[Rect2], "alone: full screen")
	var two := PlayerView.layout(2)
	assert_eq(two.size(), 2)
	assert_eq(two[0].size, Vector2(0.5, 1.0), "two: side by side, full height")
	assert_lt(two[0].position.x, two[1].position.x, "player 1 on the left")
	for count: int in [2, 3, 4]:
		var areas := PlayerView.layout(count)
		assert_eq(areas.size(), count)
		var covered := 0.0
		for i: int in count:
			assert_true(PlayerView.FULL.encloses(areas[i]), "view %d on screen" % i)
			covered += areas[i].get_area()
			for j: int in range(i + 1, count):
				assert_false(areas[i].intersects(areas[j]), "views %d and %d apart" % [i, j])
		assert_almost_eq(covered, 0.25 * count if count > 2 else 1.0, 1e-6)
	assert_eq(PlayerView.layout(4)[2].position, Vector2(0.0, 0.5), "grid: player 3 bottom left")
	assert_lt(PlayerView.scale_for(4), PlayerView.scale_for(2))
	assert_lt(PlayerView.scale_for(2), PlayerView.scale_for(1))


func test_bots_always_fill_up_to_8_karts_behind_which_the_players_start() -> void:
	for config: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(3, 0), Vector2i(4, 0)]:
		var players := config.x
		var session := _session(players, 1, 0, [], config.y == 1)
		var race_manager: RaceManager = session.get("race_manager")
		assert_eq(race_manager.kart_count(), 8, "%d players: 8 karts" % players)
		assert_eq(race_manager.local_human_count(), players)
		var indices := _indices(session)
		for player: int in players:
			var slot := race_manager.slots[indices[player]]
			assert_eq(indices[player], 8 - players + player, "local players at the back of the grid")
			assert_eq(slot.local_player_number, player + 1)
			assert_eq(slot.display_name, "Toi" if players == 1 else "Joueur %d" % (player + 1))
		for i: int in 8 - players:
			assert_true(race_manager.slots[i].input_source is BotInputSource, "slot %d is a bot" % i)
		var karts := _karts(session)
		for i: int in karts.size():
			assert_eq(karts[i].stats.display_name, "Équilibré", "every kart defaults to Équilibré")
			assert_eq(karts[i].stats.max_speed, preload("res://kart/stats/equilibre.tres").max_speed)
		session.free()


func test_alone_the_view_draws_straight_into_the_window() -> void:
	var session := _session(1)
	var views := _views(session)
	assert_eq(views.size(), 1)
	assert_false(views[0].is_split())
	assert_null(views[0].viewport, "no extra picture to render")
	assert_same(views[0].camera.get_viewport(), session.get_viewport())


func test_rear_aim_caption_is_shown_only_in_the_view_of_the_player_holding_the_item() -> void:
	var session := _session(4)
	var views := _views(session)
	var manager: RaceManager = session.get("race_manager")
	manager.stop()
	manager.items.held[views[0].slot_index] = PROJECTILE
	manager.items.held[views[1].slot_index] = SEEKER
	await wait_process_frames(2)
	var label := views[0].race_hud._item
	assert_string_contains(label.text, "↓ ou frein + objet")
	assert_lt(label.get_minimum_size().x, views[0].viewport.get_visible_rect().size.x)
	assert_eq(views[1].race_hud._item.text, SEEKER.display_name)
	assert_eq(views[2].race_hud._item.text, "")


func test_each_player_gets_a_view_of_the_same_world_with_their_own_camera_and_display() -> void:
	for players: int in [2, 3, 4]:
		var session := _session(players)
		var views := _views(session)
		var karts := _karts(session)
		var indices := _indices(session)
		assert_eq(views.size(), players)
		var cameras: Array[ChaseCamera] = []
		for player: int in players:
			var view := views[player]
			assert_true(view.is_split())
			assert_not_null(view.viewport, "a picture of its own")
			assert_same(view.camera.get_viewport(), view.viewport, "its camera renders it")
			assert_true(view.camera.is_current())
			assert_same(view.viewport.find_world_3d(), session.get_viewport().find_world_3d(),
					"one shared 3D world, not a copy")
			assert_same(view.camera.target, karts[indices[player]], "behind the player's own kart")
			assert_eq(view.race_hud.player_index, indices[player], "the player's own place and laps")
			assert_same(view.race_hud.get_viewport(), view.viewport, "the display sits in the view")
			assert_same(view.screen_effects.kart, karts[indices[player]], "the screen effects of the player's own kart")
			assert_same(view.screen_effects.get_viewport(), view.viewport, "in the view: only that player sees them")
			assert_false(view.hud.help_allowed, "no room for the help in a split view")
			assert_false(cameras.has(view.camera))
			cameras.append(view.camera)
			var rect := Rect2(view.picture.position, view.picture.size)
			var screen := session.get_viewport().get_visible_rect().size
			assert_true(Rect2(Vector2.ZERO, screen).encloses(rect), "player %d's picture on screen" % (player + 1))
			assert_almost_eq(rect.size.x, screen.x * 0.5, PlayerView.GAP + 1.0, "half the width")
			assert_gt(view.viewport.size_2d_override.x, roundi(rect.size.x),
					"displays laid out as on a bigger screen, then shrunk")
		session.free()


func test_fantome_is_half_visible_to_its_owner_only_and_stays_in_the_standings() -> void:
	var session := _session(2)
	var manager: RaceManager = session.get("race_manager")
	manager.stop()
	manager.phase = RaceManager.Phase.RACING
	var views := _views(session)
	var owner := views[0].slot_index
	var kart := views[0].kart
	var model: KartVisual
	for child: Node in kart.get_children():
		if child is KartVisual:
			model = child
	assert_not_null(model)
	var mesh := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mask := mesh.layers
	var material := mesh.material_override as StandardMaterial3D
	var mark := FRAGILE.effects[0]
	mark.land(manager.powers, owner, 0, FRAGILE)
	manager.powers.fire(owner, FANTOME.ulti)
	await wait_process_frames(2)
	assert_ne(mesh.layers & views[0].camera.cull_mask, 0)
	assert_eq(mesh.layers & views[1].camera.cull_mask, 0)
	assert_eq(mesh.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var translucent := mesh.material_override as StandardMaterial3D
	assert_eq(translucent.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)
	assert_almost_eq(translucent.albedo_color.a, 0.5, 0.001)
	var mark_view: FragileMarksView = session.get_node("Fragile")
	assert_false(mark_view._signs[kart].visible)
	var rank := manager.progress.places[owner] - 1
	assert_string_contains(views[1].race_hud._standings[rank].text, manager.slots[owner].display_name)
	manager.powers.end_effect(owner, InvisibilityEffect.on_kart(kart))
	await wait_process_frames(2)
	assert_eq(mesh.layers, mask)
	assert_ne(mesh.layers & views[1].camera.cull_mask, 0)
	assert_same(mesh.material_override, material)
	assert_true(mark_view._signs[kart].visible)


func test_every_camera_follows_its_own_kart_once_the_race_is_on() -> void:
	var session := _session(4)
	await wait_physics_frames(_past_countdown + 150)
	await wait_process_frames(5)
	var karts := _karts(session)
	var indices := _indices(session)
	var views := _views(session)
	for player: int in 4:
		var racer := karts[indices[player]]
		var offset := views[player].camera.global_position - racer.global_position
		# A little looser than alone: the four autopilots drive nose to tail and
		# bump into each other, which the camera smooths out.
		assert_between(offset.length(), 4.0, 12.0, "player %d's camera close behind" % (player + 1))
		assert_gt(offset.y, 1.0)
		assert_true(views[player].race_hud._place.text.ends_with("/ 8"), "player %d's place on screen" % (player + 1))
		assert_gt(racer.get_forward_speed(), 10.0, "player %d drives" % (player + 1))


## Seen in a 4-player capture of the limits circuit (piece 7c): the end of the
## standings ran behind the speed in a quarter-screen view.
func test_the_speed_never_hides_the_standings() -> void:
	var window := get_tree().root
	var size_before := window.size
	# The game's own window (headless, the window is square).
	window.size = Vector2i(1280, 720)
	for config: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(3, 0), Vector2i(4, 0)]:
		var players := config.x
		var session := _session(players, 1, 0, [], config.y == 1)
		await wait_process_frames(2)
		for view: PlayerView in _views(session):
			view.race_hud._process(0.0)
			view.hud._process(0.0)
			var last: Label = view.race_hud._standings.back()
			var standings := Rect2(last.position, last.get_combined_minimum_size())
			var speed := view.hud._speed
			view.hud._speed.text = "188 km/h"
			var shown := Rect2(speed.position, speed.get_combined_minimum_size())
			assert_lt(standings.end.y, shown.position.y, "%d players: standings above the speed" % players)
			var height := view.get_viewport().get_visible_rect().size.y if view.viewport == null 					else float(view.viewport.size_2d_override.y)
			assert_lt(view.hud._drift.position.y + view.hud._drift.get_combined_minimum_size().y, height + 0.5,
					"%d players: drift on screen" % players)
			assert_gt(view.hud._drift.position.y, shown.end.y - 1.0, "%d players: drift below the speed" % players)
		session.free()
	window.size = size_before


func test_a_camera_switch_belongs_to_one_player() -> void:
	var session := _session(2)
	var views := _views(session)
	var before := views[0].camera.follows_motion
	session.call("toggle_camera", 1)
	assert_ne(views[1].camera.follows_motion, before)
	assert_eq(views[0].camera.follows_motion, before, "player 1's camera untouched")


func test_the_finish_screen_waits_for_every_player_and_shows_them_all() -> void:
	var idle := InputSource.new()
	var autopilot := AutopilotSource.new()
	var sources: Array[InputSource] = [autopilot, idle]
	var session := _session(2, 1, 1, sources)
	var race_manager: RaceManager = session.get("race_manager")
	var results: ResultsPanel = session.get("results")
	var indices := _indices(session)
	var track: Track = session.get("track")
	autopilot.kart = _karts(session)[indices[0]]
	autopilot.path = track.path
	race_manager.stop()
	while not race_manager.progress.has_finished(indices[0]) and race_manager.tick < Simulation.ticks(90.0):
		race_manager.step()
	assert_true(race_manager.progress.has_finished(indices[0]), "player 1 drove a lap")
	assert_false(results.visible, "player 2 still racing: the finish screen waits")
	var views := _views(session)
	# Once the "Arrivée" notice is over, the message stays.
	views[0].race_hud._process(RaceHud.MESSAGE_TIME + 0.1)
	assert_true(views[0].race_hud._message.visible)
	assert_string_contains(views[0].race_hud._message.text, "on attend les autres")

	# Player 2 gets going too.
	var second := AutopilotSource.new()
	second.kart = _karts(session)[indices[1]]
	second.path = track.path
	race_manager.slots[indices[1]].input_source = second
	while not race_manager.progress.has_finished(indices[1]) and race_manager.tick < Simulation.ticks(200.0):
		race_manager.step()
	assert_true(race_manager.progress.has_finished(indices[1]), "player 2 drove a lap")
	assert_true(results.visible, "everyone home: the finish screen is up")
	assert_eq(results.player_indices, indices)
	results._refresh()
	assert_string_contains(results._title.text, "Joueur 1")
	assert_string_contains(results._title.text, "Joueur 2")
	var highlighted := 0
	for row: Array in results._rows:
		if (row[1] as Label).get_theme_color("font_color") == ResultsPanel.PLAYER_COLOR:
			highlighted += 1
	assert_eq(highlighted, 2, "both players' rows stand out")


func test_two_players_can_share_the_screen_one_above_the_other() -> void:
	var two := PlayerView.layout(2, true)
	assert_eq(two.size(), 2)
	assert_eq(two[0], Rect2(0.0, 0.0, 1.0, 0.5), "player 1 on top, full width")
	assert_eq(two[1], Rect2(0.0, 0.5, 1.0, 0.5), "player 2 below")
	assert_false(two[0].intersects(two[1]), "views apart")
	assert_eq(PlayerView.layout(1, true), [PlayerView.FULL] as Array[Rect2], "alone: still full screen")
	assert_eq(PlayerView.layout(4, true), PlayerView.layout(4), "3 or 4: still the grid")
	# Half-height views: the same text size as the grid, so the displays get
	# the room they have there from top to bottom.
	assert_eq(PlayerView.scale_for(2, true), PlayerView.scale_for(4))
	assert_eq(PlayerView.scale_for(2), 0.8, "side by side unchanged")


func test_stacked_views_each_frame_their_own_kart_and_keep_their_displays_short() -> void:
	var window := get_tree().root
	var size_before := window.size
	window.size = Vector2i(1280, 720)
	var session := _session(2, 1, 0, [], true)
	await wait_physics_frames(_past_countdown + 150)
	await wait_process_frames(5)
	var karts := _karts(session)
	var indices := _indices(session)
	var views := _views(session)
	assert_eq(views.size(), 2)
	for player: int in 2:
		var view := views[player]
		var racer := karts[indices[player]]
		assert_eq(view.area, PlayerView.layout(2, true)[player])
		assert_almost_eq(view.text_scale, 0.6, 1e-6)
		assert_not_null(view.viewport, "player %d draws into their own view" % (player + 1))
		assert_gt(view.viewport.size.x, view.viewport.size.y * 3, "a wide, low view")
		var offset := view.camera.global_position - racer.global_position
		assert_between(offset.length(), 4.0, 12.0, "player %d's camera close behind" % (player + 1))
		# The kart is in the picture, not cut by the edge of its half.
		var seen := view.camera.unproject_position(racer.global_position)
		var size := view.viewport.get_visible_rect().size
		assert_false(view.camera.is_position_behind(racer.global_position))
		assert_between(seen.x, size.x * 0.3, size.x * 0.7, "player %d's kart in the middle" % (player + 1))
		assert_between(seen.y, size.y * 0.3, size.y * 0.95, "player %d's kart inside the view" % (player + 1))
	window.size = size_before


func test_the_two_player_layout_is_chosen_on_the_players_screen_and_kept() -> void:
	var settings := "user://essai_disposition_course.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings))
	var session := _session(0, -1, 0, [], false, settings)
	var join: JoinScreen = session.get("join")
	assert_false(join.is_layout_shown(), "alone: nothing to choose")
	join.toggle_layout()
	assert_false(join.stacked, "alone: the choice stays as it was")
	for pad: int in [0, 1, 2]:
		join._unhandled_input(_pad_button(pad, JOY_BUTTON_A))
	assert_eq(join.roster.player_count(), 3)
	assert_false(join.is_layout_shown(), "three players: the grid")
	join._unhandled_input(_pad_button(2, JOY_BUTTON_B))
	assert_true(join.is_layout_shown(), "two players: the choice is shown")
	assert_eq(join.layout_text(), "Côte à côte", "side by side by default")
	join._unhandled_input(_pad_button(1, JOY_BUTTON_X))
	assert_eq(join.layout_text(), "Haut et bas")
	assert_true(bool(session.get("stacked_views")))
	join.confirm()
	var views := _views(session)
	assert_eq(views.size(), 2)
	assert_eq(views[0].area, Rect2(0.0, 0.0, 1.0, 0.5), "player 1 on top")
	assert_eq(views[1].area, Rect2(0.0, 0.5, 1.0, 0.5))
	session.free()

	# Kept for the next time the game starts.
	var next := _session(0, -1, 0, [], false, settings)
	var next_join: JoinScreen = next.get("join")
	assert_true(bool(next.get("stacked_views")), "read back from the race settings")
	assert_true(next_join.stacked)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.pressed = true
	next_join._unhandled_input(_pad_button(0, JOY_BUTTON_A))
	next_join._unhandled_input(_pad_button(1, JOY_BUTTON_A))
	assert_eq(next_join.roster.player_count(), 2)
	next_join._unhandled_input(key)
	assert_eq(next_join.layout_text(), "Côte à côte", "D switches back")
	next_join.confirm()
	assert_eq(_views(next)[0].area, Rect2(0.0, 0.0, 0.5, 1.0), "side by side again")
	assert_false(bool(TuningStore.load_race(settings).get("stacked_views", true)))
	next.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings))


func test_gamepads_join_on_the_players_screen_then_the_level_menu_follows() -> void:
	var session := _session(0, -1)
	var join: JoinScreen = session.get("join")
	var menu: RaceMenu = session.get("menu")
	var race_manager: RaceManager = session.get("race_manager")
	assert_true(join.visible, "the players screen comes first")
	assert_false(menu.visible)
	assert_false(race_manager.running, "everything waits on the grid")
	for pad: int in [0, 1, 2]:
		join._unhandled_input(_pad_button(pad, JOY_BUTTON_A))
	assert_eq(join.roster.player_count(), 3, "first gamepad with the keyboard, then two more players")
	assert_eq(join._devices[2].text, "Manette 3")
	assert_eq(join._devices[3].text, "Appuie sur A")
	join._unhandled_input(_pad_button(2, JOY_BUTTON_B))
	join._unhandled_input(_pad_button(2, JOY_BUTTON_A))
	join._unhandled_input(_pad_button(0, JOY_BUTTON_START))
	assert_false(join.visible)
	assert_true(menu.visible, "then the bots' level")
	assert_string_contains(menu._title.text, "3 joueurs et 5 bots")
	assert_eq(_views(session).size(), 3, "one view each")
	assert_eq(int(session.call("player_of_pad", 1)), 1, "gamepad 2 is player 2's")
	assert_eq(int(session.call("player_of_pad", 9)), 0, "an unknown gamepad falls back on player 1")
	var player_2 := race_manager.slots[_indices(session)[1]].input_source as GamepadInputSource
	assert_eq(player_2.device, 1)

	menu.players_requested.emit()
	assert_true(join.visible, "back to the players screen from the level menu")
	assert_false(menu.visible)
	join._unhandled_input(_pad_button(1, JOY_BUTTON_B))
	join._unhandled_input(_pad_button(2, JOY_BUTTON_B))
	join.confirm()
	assert_eq(_views(session).size(), 1, "alone again: full screen")
	assert_string_contains(menu._title.text, "toi contre 7 bots")
	menu.level_chosen.emit(0)
	assert_eq(race_manager.phase, RaceManager.Phase.COUNTDOWN)
	assert_true(race_manager.running)


func test_with_3_or_4_views_shadows_reach_less_far() -> void:
	var two := _session(2)
	var sun_two: DirectionalLight3D = two.get("_sun")
	var four := _session(4)
	var sun_four: DirectionalLight3D = four.get("_sun")
	assert_lt(sun_four.directional_shadow_max_distance, sun_two.directional_shadow_max_distance)


func _pad_button(device: int, button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = true
	return event


func test_one_sound_for_the_screen_with_the_engine_of_each_local_player() -> void:
	var session := _session(3)
	await wait_physics_frames(Simulation.ticks(RaceManager.COUNTDOWN_TIME) + 60)
	var audios := session.find_children("*", "RaceAudio", true, false)
	assert_eq(audios.size(), 1, "one sound for every view")
	var audio := audios[0] as RaceAudio
	assert_eq(audio.player_indices, _indices(session), "it listens to the local players")
	assert_eq(audio.engines.size(), 3, "one engine each")
	for engine: AudioStreamPlayer in audio.engines:
		assert_true(engine.playing, "running during the race")
