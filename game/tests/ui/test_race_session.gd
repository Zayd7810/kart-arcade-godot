extends GutTest
## The playable race scene, run as the game runs it (engine ticks, not
## stepped by hand, unless said), with the test autopilot driving player 1.

const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")

## Countdown plus a little, in physics frames.
var _past_countdown: int = Simulation.ticks(RaceManager.COUNTDOWN_TIME) + 5


const FRIENDS: ItemRules = preload("res://items/regles/entre_amis.tres")
const COMPETITION: ItemRules = preload("res://items/regles/competition.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const TEST_RACE_SETTINGS := "user://test_reglages_course.cfg"


func after_each() -> void:
	if FileAccess.file_exists(TEST_RACE_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RACE_SETTINGS))


func _session(level: int = 1, touch: bool = false, laps: int = 0,
		race_settings: String = "user://absent_reglages_course.cfg") -> Node3D:
	var session: Node3D = SESSION.instantiate()
	var autopilot := AutopilotSource.new()
	if not touch:
		session.set("player_source", autopilot)
	# Never pick up the player's own tuning from the user folder.
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("quality_settings_path", "user://absent_reglages_qualite.cfg")
	session.set("race_settings_path", race_settings)
	session.set("touch_enabled", touch)
	session.set("level", level)
	session.set("laps", laps)
	add_child_autofree(session)
	autopilot.kart = session.get("kart")
	var track: Track = session.get("track")
	autopilot.path = track.path
	return session


func test_the_level_menu_opens_first_and_a_level_starts_the_countdown() -> void:
	var session := _session(-1)
	var menu: RaceMenu = session.get("menu")
	var race_manager: RaceManager = session.get("race_manager")
	assert_true(menu.visible, "the menu comes first")
	assert_false(race_manager.running, "everything waits on the grid")
	menu.level_chosen.emit(2)
	assert_false(menu.visible)
	assert_eq(race_manager.phase, RaceManager.Phase.COUNTDOWN)
	assert_true(race_manager.running)
	for slot: PlayerSlot in race_manager.slots:
		if slot.kind == PlayerSlot.Kind.BOT:
			assert_eq((slot.input_source as BotInputSource).skill.display_name, "Difficile")


func test_the_player_starts_at_the_back_and_every_kart_is_equilibre_by_default() -> void:
	var session := _session()
	var race_manager: RaceManager = session.get("race_manager")
	var karts: Array[Kart] = []
	karts.assign(session.get("karts"))
	assert_eq(karts.size(), 8, "the player and 7 bots")
	assert_eq(int(session.get("player_index")), 7, "player 1 is last on the grid")
	assert_true(race_manager.slots[7].is_local_human())
	for i: int in karts.size():
		assert_eq(karts[i].stats.display_name, "Équilibré", "default kart type is Équilibré")
		assert_eq(karts[i].stats.max_speed, SessionScript.KART_STATS.max_speed)
		assert_same(race_manager.slots[i].kart_stats, SessionScript.KART_STATS)


func test_the_race_counts_down_then_everyone_drives() -> void:
	var session := _session()
	var karts: Array[Kart] = []
	karts.assign(session.get("karts"))
	var grid: Array[Vector3] = []
	for racer: Kart in karts:
		grid.append(racer.global_position)
	await wait_physics_frames(_past_countdown - 10)
	for i: int in karts.size():
		assert_eq(karts[i].global_position, grid[i], "held during the countdown")
	await wait_physics_frames(250)
	for i: int in karts.size():
		assert_gt(karts[i].global_position.distance_to(grid[i]), 25.0, "kart %d off and away" % i)
	var race_hud: RaceHud = session.get("race_hud")
	assert_true(race_hud._place.text.ends_with("/ 8"), "place on screen")
	assert_true(race_hud._lap.text.begins_with("Tour 1"), "lap on screen")
	var hud: DrivingHud = session.get("hud")
	assert_true(hud._speed.text.ends_with("km/h"), "speed on screen")
	assert_false(hud.is_showing_help(), "the help steps aside once the race is on")


func test_the_camera_follows_the_player_from_behind_and_above() -> void:
	var session := _session()
	await wait_physics_frames(_past_countdown + 120)
	await wait_process_frames(5)
	var kart: Kart = session.get("kart")
	var camera: ChaseCamera = session.get("camera")
	var offset := camera.global_position - kart.global_position
	assert_between(offset.length(), 4.0, 10.0, "close behind")
	assert_gt(offset.y, 1.0, "above the kart")
	assert_lt(offset.dot(-kart.global_basis.z), 0.0, "behind it, not in front")


func test_on_a_touch_screen_the_kart_accelerates_by_itself() -> void:
	var session := _session(1, true)
	var kart: Kart = session.get("kart")
	var hud: DrivingHud = session.get("hud")
	var controls: TouchControls = session.get("touch_controls")
	assert_not_null(controls, "on-screen buttons")
	assert_true(hud.is_showing_performance(), "performance figures shown on phones")
	await wait_physics_frames(_past_countdown + 120)
	assert_gt(kart.get_forward_speed(), 15.0, "no finger on the screen, and it goes")
	session.call("_toggle_settings")
	assert_true(controls.blocked, "the menu over the buttons stands them down")


func test_touch_arrow_tracks_the_held_item_and_the_hint_is_shown_once() -> void:
	var session := _session(1, true, 0, TEST_RACE_SETTINGS)
	var controls: TouchControls = session.get("touch_controls")
	var manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	manager.stop()
	manager.items.held[player] = SEEKER
	await wait_process_frames(2)
	assert_false(controls.item_can_aim_back)
	assert_eq(controls._item_hint_left, 0.0)
	manager.items.held[player] = PROJECTILE
	await wait_process_frames(2)
	assert_true(controls.item_can_aim_back)
	assert_gt(controls._item_hint_left, 0.0)
	assert_true(bool(TuningStore.load_race(TEST_RACE_SETTINGS).get("item_aim_hint_seen", false)))
	manager.items.held[player] = null
	await wait_process_frames(2)
	assert_false(controls.item_can_aim_back)
	controls._process(TouchControls.ITEM_HINT_TIME)
	manager.items.held[player] = PROJECTILE
	await wait_process_frames(2)
	assert_true(controls.item_can_aim_back)
	var iso_effect := IsolationEffect.new()
	manager.powers.add_lasting(player, preload("res://abilities/ultis/isolement.tres"), iso_effect, 10, player,
			IsolationEffect.pack_state(0, IsolationEffect.DUEL_SHOTS))
	await wait_process_frames(2)
	assert_false(controls.item_can_aim_back, "duel shots aim automatically without rear-aim swipe hint")
	manager.powers.end_effect(player, IsolationEffect.on_kart(manager.karts[player]))
	await wait_process_frames(2)
	assert_true(controls.item_can_aim_back)
	assert_eq(controls._item_hint_left, 0.0, "the next projectile does not show it again")
	session.free()
	var again := _session(1, true, 0, TEST_RACE_SETTINGS)
	var again_controls: TouchControls = again.get("touch_controls")
	var again_manager: RaceManager = again.get("race_manager")
	again_manager.stop()
	again_manager.items.held[player] = PROJECTILE
	await wait_process_frames(2)
	assert_true(again_controls.item_can_aim_back)
	assert_eq(again_controls._item_hint_left, 0.0, "still remembered after reopening the game")


func test_restart_puts_everyone_back_on_the_grid_for_a_new_countdown() -> void:
	var session := _session()
	await wait_physics_frames(_past_countdown + 60)
	session.call("restart")
	var race_manager: RaceManager = session.get("race_manager")
	var track: Track = session.get("track")
	var karts: Array[Kart] = []
	karts.assign(session.get("karts"))
	assert_eq(race_manager.phase, RaceManager.Phase.COUNTDOWN)
	for i: int in karts.size():
		var slot := track.grid_transform(i)
		assert_almost_eq(karts[i].global_position.distance_to(slot.origin + Vector3.UP * karts[i].rest_height()),
				0.0, 1e-3, "kart %d on its grid slot" % i)
		assert_eq(karts[i].state.velocity, Vector3.ZERO)


func test_the_finish_screen_opens_when_the_player_finishes_and_fills_in() -> void:
	var session := _session(1, false, 1)
	var race_manager: RaceManager = session.get("race_manager")
	var results: ResultsPanel = session.get("results")
	var player := int(session.get("player_index"))
	# Stepped by hand from here, faster than the engine's own ticks.
	race_manager.stop()
	while not race_manager.progress.has_finished(player) and race_manager.tick < Simulation.ticks(90.0):
		race_manager.step()
	assert_true(race_manager.progress.has_finished(player), "the autopilot drove a lap")
	assert_true(results.visible, "the finish screen is up")
	assert_null(results.get_viewport().gui_get_focus_owner(),
			"no button under the thumb: Space (drift) or A (accelerate) must not restart the race")
	assert_eq(results._restart.focus_mode, Control.FOCUS_NONE)
	while race_manager.phase != RaceManager.Phase.FINISHED and race_manager.tick < Simulation.ticks(150.0):
		race_manager.step()
	results._refresh()
	assert_eq(race_manager.phase, RaceManager.Phase.FINISHED, "everyone home")
	for row: Array in results._rows:
		assert_ne((row[2] as Label).text, "en course", "every time filled in")
	assert_string_contains(results._title.text, "sur 8")


func test_the_level_menu_gives_the_race_up_and_keeps_it_from_running_behind() -> void:
	var session := _session()
	await wait_physics_frames(_past_countdown + 30)
	var race_manager: RaceManager = session.get("race_manager")
	var tuning: TuningPanel = session.get("tuning")
	assert_true(race_manager.is_racing())
	session.call("open_menu")
	assert_eq(race_manager.phase, RaceManager.Phase.FREE, "the race is given up")
	assert_null(race_manager.progress, "no laps left over")
	tuning.toggle()
	tuning.toggle_pause()
	assert_false(race_manager.running, "Reprendre cannot set it running behind the menu")
	assert_true(tuning.pause_button.disabled)
	var menu: RaceMenu = session.get("menu")
	menu.level_chosen.emit(0)
	assert_true(race_manager.running, "the menu starts the race")
	assert_false(tuning.pause_button.disabled, "and pausing works again")


func test_boxes_line_the_track_and_the_player_sees_the_item_in_hand_and_the_hits() -> void:
	var session := _session()
	await wait_physics_frames(2)
	var race_manager: RaceManager = session.get("race_manager")
	var items := race_manager.items
	assert_true(items.is_active(), "items in every race")
	assert_eq(items.box_positions.size(), 12, "three rows of four boxes")
	var view: RaceItemsView = session.get_node("Objets")
	assert_eq(view._boxes.size(), 12, "each one drawn")
	var player := int(session.get("player_index"))
	var race_hud: RaceHud = session.get("race_hud")
	items.held[player] = preload("res://items/objets/projectile.tres")
	items.uses_left[player] = 1
	items.ready_ticks[player] = 0
	await wait_process_frames(2)
	assert_true(race_hud._item.visible)
	assert_string_contains(race_hud._item.text, "Projectile")
	race_manager.powers.kart_hit.emit(player, 0)
	assert_eq(race_hud._message.text, "Touché par %s !" % race_manager.slots[0].display_name)
	race_manager.powers.kart_hit.emit(1, player)
	assert_eq(race_hud._message.text, "Tu as touché %s !" % race_manager.slots[1].display_name)
	var track: Track = session.get("track")
	var frame := track.path.frame_at(100.0)
	var trap: ItemDef = preload("res://items/objets/piege.tres")
	race_manager.powers.add_hazard(trap.hazard(), trap, -1, frame.origin, -frame.basis.z)
	var hazards_view: HazardsView = session.get_node("Dangers")
	await wait_physics_frames(2)
	assert_eq(hazards_view._hazards.size(), 1, "the trap is drawn")
	race_manager.powers.hazards.clear()
	await wait_physics_frames(2)
	assert_eq(hazards_view._hazards.size(), 0, "and goes with it")
	var rain: ItemDef = preload("res://items/objets/nuage.tres")
	race_manager.powers.kart_reached.emit(player, 0, rain)
	assert_eq(race_hud._message.text, "Nuage de %s !" % race_manager.slots[0].display_name)
	race_manager.powers.kart_reached.emit(1, player, rain)
	assert_eq(race_hud._message.text, "Nuage sur %s !" % race_manager.slots[1].display_name)
	race_manager.powers.add_cloud(rain.cloud(), rain, 0, player)
	var averse: ItemDef = preload("res://items/objets/averse.tres")
	race_manager.powers.add_cloud(averse.cloud(), averse, 0, -1)
	var clouds_view: CloudsView = session.get_node("Nuages")
	await wait_physics_frames(2)
	assert_eq(clouds_view._shows.size(), 2, "a track-wide rain and a cloud over a kart, drawn")
	race_manager.powers.clouds.clear()
	await wait_physics_frames(2)
	assert_eq(clouds_view._shows.size(), 0, "and gone with them")
	var wall: ItemDef = preload("res://items/objets/mur.tres")
	race_manager.powers.add_wall(wall.wall(), wall, 0)
	var walls_view: WallsView = session.get_node("Murs")
	await wait_physics_frames(2)
	assert_eq(walls_view._shows.size(), 1, "a wall, drawn")
	race_manager.powers.walls.clear()
	await wait_physics_frames(2)
	assert_eq(walls_view._shows.size(), 0, "and gone with it")


func test_the_level_menu_switches_the_item_rules_and_the_boxes_and_keeps_the_choice() -> void:
	var session := _session(-1, false, 0, TEST_RACE_SETTINGS)
	var menu: RaceMenu = session.get("menu")
	var race_manager: RaceManager = session.get("race_manager")
	var items := race_manager.items
	assert_same(items.rules, FRIENDS, "Entre amis by default")
	assert_eq(items.family_choice, RaceItems.FamilyChoice.BY_PLACE, "mystery boxes by default")
	assert_eq(menu._preset_button.text, "Règles : Entre amis")
	assert_eq(menu._boxes_button.text, "Boîtes : mystère")
	assert_string_contains(menu._option_hint.text, FRIENDS.description)
	menu.switch_preset()
	assert_string_contains(menu._option_hint.text, COMPETITION.description)
	menu.switch_boxes()
	assert_same(items.rules, COMPETITION)
	assert_eq(items.family_choice, RaceItems.FamilyChoice.BY_COLOUR)
	assert_eq(menu._preset_button.text, "Règles : Compétition")
	assert_eq(menu._boxes_button.text, "Boîtes : de couleur")
	assert_string_contains(menu._option_hint.text, "Boîtes de couleur")
	menu.level_chosen.emit(1)
	await wait_physics_frames(2)
	var view: RaceItemsView = session.get_node("Objets")
	var track: Track = session.get("track")
	var colours := track.item_box_families()
	for box: int in items.box_positions.size():
		assert_eq(items.box_family(box), colours[box], "box %d has its colour" % box)
		var material := view._boxes[box].material_override as StandardMaterial3D
		var shown := ItemDef.FAMILY_COLORS[colours[box]]
		if session.get("render_style") == CartoonStyle.Style.CARTOON:
			shown = CartoonStyle.vivid(shown)
		assert_eq(Color(material.albedo_color, 1.0), shown, "and shows it")
	# The next launch starts with the same choices.
	var again := _session(-1, false, 0, TEST_RACE_SETTINGS)
	var again_items: RaceItems = (again.get("race_manager") as RaceManager).items
	assert_same(again_items.rules, COMPETITION)
	assert_eq(again_items.family_choice, RaceItems.FamilyChoice.BY_COLOUR)
	assert_eq((again.get("menu") as RaceMenu)._boxes_button.text, "Boîtes : de couleur")
	menu = again.get("menu")
	menu.switch_preset()
	assert_same(again_items.rules, FRIENDS, "round again")


func test_the_keys_r_and_b_switch_the_items_in_the_level_menu() -> void:
	var session := _session(-1, false, 0, TEST_RACE_SETTINGS)
	var items: RaceItems = (session.get("race_manager") as RaceManager).items
	for keycode: Key in [KEY_R, KEY_B]:
		for pressed: bool in [true, false]:
			var key := InputEventKey.new()
			key.physical_keycode = keycode
			key.pressed = pressed
			Input.parse_input_event(key)
			await wait_process_frames(2)
	assert_same(items.rules, COMPETITION, "R: the rules")
	assert_eq(items.family_choice, RaceItems.FamilyChoice.BY_COLOUR, "B: the boxes")


func test_the_key_c_switches_the_circuit_in_the_level_menu_and_keeps_the_choice() -> void:
	var session := _session(-1, false, 0, TEST_RACE_SETTINGS)
	var menu: RaceMenu = session.get("menu")
	var tracks := SessionScript.TRACKS
	assert_same((session.get("track") as Track).definition, tracks[0], "the grey circuit by default")
	assert_string_contains(menu._track_button.text, tracks[0].display_name)
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_C
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)
	var track: Track = session.get("track")
	assert_same(track.definition, tracks[1], "C: the next circuit")
	assert_eq(session.get_children().filter(func(node: Node) -> bool: return node is Track).size(), 1,
			"the old circuit is gone")
	assert_string_contains(menu._title.text, tracks[1].display_name)
	assert_string_contains(menu._track_button.text, tracks[1].display_name)
	var race_manager: RaceManager = session.get("race_manager")
	assert_same(race_manager.track, track, "the race is on it")
	for kart: Kart in race_manager.karts:
		var distance := track.path.closest_distance(kart.global_position)
		assert_lt(absf(track.path.lateral_offset(kart.global_position, distance)), tracks[1].road_width * 0.5,
				"karts on its grid")
		assert_lt(distance, tracks[1].start_distance, "behind its start line")
	(session.get("player_source") as AutopilotSource).path = track.path
	menu.level_chosen.emit(1)
	await wait_physics_frames(_past_countdown + 60)
	var kart: Kart = session.get("kart")
	assert_gt(kart.get_forward_speed(), 5.0, "the race runs there")
	# The next launch starts on it.
	var again := _session(-1, false, 0, TEST_RACE_SETTINGS)
	assert_same((again.get("track") as Track).definition, tracks[1])


func test_the_level_menu_offers_the_looping_course_with_c() -> void:
	var session := _session(-1, false, 0, TEST_RACE_SETTINGS)
	var menu: RaceMenu = session.get("menu")
	for choice: int in 3:
		for pressed: bool in [true, false]:
			var key := InputEventKey.new()
			key.physical_keycode = KEY_C
			key.pressed = pressed
			Input.parse_input_event(key)
			await wait_process_frames(2)
	var track: Track = session.get("track")
	assert_same(track.definition, preload("res://tracks/essai_looping.tres"))
	assert_string_contains(menu._track_button.text, "Essai du looping")
	assert_string_contains(menu._title.text, "Essai du looping")


func test_every_kart_has_a_character_and_the_player_sees_the_ulti_gauge_glow_once_full() -> void:
	var session := _session()
	await wait_physics_frames(2)
	var race_manager: RaceManager = session.get("race_manager")
	race_manager.stop()
	var player := int(session.get("player_index"))
	for slot: PlayerSlot in race_manager.slots:
		assert_not_null(slot.character, "%s has a character, and so an ulti" % slot.display_name)
	var character := race_manager.slots[player].character
	var race_hud: RaceHud = session.get("race_hud")
	var bar: UltiGaugeBar = race_hud._gauge
	await wait_process_frames(2)
	assert_false(bar.visible, "no gauge during the countdown")
	race_manager.phase = RaceManager.Phase.RACING
	race_manager.abilities.gauges[player] = 0.4
	await wait_process_frames(2)
	assert_true(bar.visible, "under the item in hand")
	assert_eq(bar.shown_fill, 0.4)
	assert_false(bar.glowing)
	assert_string_contains(bar.text, character.display_name)
	assert_string_contains(bar.text, character.ulti.display_name)
	race_manager.abilities.gauges[player] = 1.0
	await wait_process_frames(2)
	assert_true(bar.glowing, "full, it glows")
	assert_string_contains(bar.text, "R ou Y", "and names the button")
	session.call("restart")
	assert_same(race_manager.slots[player].character, character, "the player keeps the character chosen")


func test_on_the_limits_circuit_the_pendulum_swings_with_the_race_and_the_player_is_told_of_a_hit() -> void:
	var limits: TrackDef = preload("res://tracks/circuit_limites.tres")
	TuningStore.save_track(limits.resource_path, TEST_RACE_SETTINGS)
	var session := _session(1, false, 0, TEST_RACE_SETTINGS)
	var track: Track = session.get("track")
	assert_same(track.definition, limits)
	var race_manager: RaceManager = session.get("race_manager")
	var ball: Node3D = track.get_node("Pendule 0/Boule")
	var obstacle := limits.obstacles[0]
	await wait_physics_frames(30)
	var tick := race_manager.tick - 1
	assert_gt(tick, 0, "the race runs")
	assert_almost_eq(ball.global_position.distance_to(obstacle.ball_at(track.obstacle_pivots[0], tick)), 0.0, 1e-3,
			"the ball swings with the race tick, countdown included")
	var player := int(session.get("player_index"))
	var race_hud: RaceHud = session.get("race_hud")
	race_manager.obstacle_hit.emit(player, 0)
	assert_eq(race_hud._message.text, "Touché par le pendule !")
	race_hud.notify("")
	race_manager.obstacle_hit.emit((player + 1) % race_manager.kart_count(), 0)
	assert_eq(race_hud._message.text, "", "only the kart hit is told")
