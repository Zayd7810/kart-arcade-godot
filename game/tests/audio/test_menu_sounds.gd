extends GutTest
## Menu sounds, the sound volume and the pause (docs/technique.md
## "Bruitages", morceau 4).

const SESSION := preload("res://ui/race_session.tscn")
const Lab := preload("res://tests/support/race_lab.gd")
const TEST_SOUND := "user://test_reglages_son_audio.cfg"
## Where the settings menu saves the rest in its test, removed after it.
const TEST_OTHERS: Array[String] = ["user://test_audio_reglages_kart.tres",
		"user://test_audio_reglages_camera.cfg", "user://test_audio_reglages_jauge.tres",
		"user://test_audio_reglages_course.cfg"]

var _races: Array = []


func after_each() -> void:
	RaceAudio.set_volume(1.0)
	for race: Lab.Race in _races:
		race.dispose()
	_races.clear()
	for path: String in TEST_OTHERS + [TEST_SOUND]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _session() -> Node3D:
	var session: Node3D = SESSION.instantiate()
	session.set("player_source", InputSource.new())
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_OTHERS[3])
	session.set("touch_enabled", false)
	session.set("level", -1)
	add_child_autofree(session)
	return session


func test_the_menus_sound_moving_confirming_and_going_back() -> void:
	var session := _session()
	var audio: RaceAudio = session.get("audio")
	var menu: RaceMenu = session.get("menu")
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))
	assert_true(menu.visible)
	assert_eq(played.size(), 0, "opening the menu is silent")
	menu._buttons[2].grab_focus()
	assert_eq(played, [&"menu_deplacement"] as Array[StringName], "moving to another button")
	menu.switch_boxes()
	assert_eq(played.back(), &"menu_valider", "a choice")
	session.call("open_decks")
	var decks: DeckScreen = session.get("deck_screen")
	played.clear()
	decks.move(0, 1)
	decks.set_ready(0, true)
	assert_eq(played, [&"menu_deplacement", &"menu_valider"] as Array[StringName],
			"the deck screen: a move, then ready, which closes it")
	var results: ResultsPanel = session.get("results")
	played.clear()
	results.menu_requested.emit()
	assert_true(played.has(&"menu_retour"), "back to the menu from the finish")
	for sound_name: StringName in [&"menu_deplacement", &"menu_valider", &"menu_retour"]:
		assert_true(SoundBank.SOUNDS.has(sound_name))


func test_the_volume_turns_every_sound_down_and_is_saved_in_the_user_folder() -> void:
	RaceAudio.set_volume(0.5)
	assert_almost_eq(RaceAudio.volume(), 0.5, 0.01)
	var bus := AudioServer.get_bus_index(RaceAudio.BUS)
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), linear_to_db(0.5), 0.01, "on the bus of every sound")
	assert_eq(TuningStore.save_sound(TEST_SOUND), OK)
	RaceAudio.set_volume(0.0)
	assert_true(AudioServer.is_bus_mute(bus), "at nought: silent")
	assert_eq(RaceAudio.volume(), 0.0)
	assert_true(TuningStore.load_sound(TEST_SOUND))
	assert_almost_eq(RaceAudio.volume(), 0.5, 0.01, "read back")
	assert_false(AudioServer.is_bus_mute(bus))
	assert_false(TuningStore.load_sound("user://absent_reglages_son.cfg"), "none saved: left as it is")


func test_the_settings_menu_has_the_volume_slider() -> void:
	var session := _session()
	var tuning: TuningPanel = session.get("tuning")
	tuning.set("sound_settings_path", TEST_SOUND)
	tuning.kart_settings_path = TEST_OTHERS[0]
	tuning.camera_settings_path = TEST_OTHERS[1]
	tuning.gauge_settings_path = TEST_OTHERS[2]
	tuning.sound_slider.value = 0.3
	assert_almost_eq(RaceAudio.volume(), 0.3, 0.01, "applied at once")
	tuning.save()
	assert_true(FileAccess.file_exists(TEST_SOUND), "saved with the other settings")
	tuning.reset_to_defaults()
	assert_almost_eq(RaceAudio.volume(), 1.0, 0.01, "back to full by default")
	TuningStore.copy_values(GaugeRules.new(), RaceAbilities.DEFAULT_RULES)


func test_the_pause_cuts_the_race_sounds_but_not_the_menus() -> void:
	var race := Lab.build(self, Lab.bots(8, Lab.MEDIUM), 41, Lab.ITEMS)
	_races.append(race)
	await wait_physics_frames(2)
	race.manager.set_physics_process(false)
	race.manager.start_race(1)
	race.manager.running = true
	var audio := RaceAudio.new()
	audio.set_process(false)
	race.world.add_child(audio)
	audio.race_manager = race.manager
	audio.set_players([0] as Array[int])
	audio.update(Simulation.DT)
	audio.play(&"explosion")
	assert_true(audio.engines[0].playing)
	race.manager.running = false
	audio.update(Simulation.DT)
	var still: Array[String] = []
	for child: Node in audio.get_children():
		if child is AudioStreamPlayer and (child as AudioStreamPlayer).playing:
			still.append(child.name)
	assert_eq(still.size(), 0, "paused: nothing of the race plays (%s)" % [still])
	audio.play_menu(&"menu_valider")
	assert_true(audio.get_node("VoixMenus").playing, "the menus still sound")
