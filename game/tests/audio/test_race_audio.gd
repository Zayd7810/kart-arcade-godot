extends GutTest
## Sound effects (docs/technique.md "Bruitages"): the sounds the game makes
## itself, and the race's sound, which listens to the race and changes
## nothing in it.

const Lab := preload("res://tests/support/race_lab.gd")

var _races: Array = []


func after_each() -> void:
	for race: Lab.Race in _races:
		race.dispose()
	_races.clear()


## A race of 8 medium bots on the grey circuit (or `circuit`), countdown
## started, stepped by hand (the referee's own physics frames would step it a
## second time).
func _race(race_seed: int, laps: int = 1, circuit: TrackDef = Lab.CIRCUIT) -> Lab.Race:
	var race := Lab.build(self, Lab.bots(8, Lab.MEDIUM), race_seed, Lab.ITEMS, circuit)
	_races.append(race)
	await wait_physics_frames(2)
	race.manager.set_physics_process(false)
	race.manager.start_race(laps)
	race.manager.running = true
	return race


func _listener(race: Lab.Race, players: Array[int]) -> RaceAudio:
	var audio := RaceAudio.new()
	audio.set_process(false)
	race.world.add_child(audio)
	audio.race_manager = race.manager
	audio.set_players(players)
	return audio


## Sum of where every kart is and how it moves, tick after tick.
func _fingerprint(race: Lab.Race, ticks: int, audio: RaceAudio = null) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	for t: int in ticks:
		race.manager.step()
		if audio != null:
			audio.update(Simulation.DT)
		for kart: Kart in race.karts:
			var values := PackedFloat64Array([kart.state.transform.origin.x, kart.state.transform.origin.y,
					kart.state.transform.origin.z, kart.state.velocity.x, kart.state.velocity.y,
					kart.state.velocity.z, kart.state.steer, kart.state.drift_charge, kart.state.boost_ticks,
					kart.state.spin_ticks])
			hash.update(values.to_byte_array())
	return hash.finish().hex_encode()


func test_every_sound_loads_from_a_free_file_with_its_licence() -> void:
	var licence := FileAccess.get_file_as_string(SoundBank.FOLDER + "LICENCE.md")
	for sound_name: StringName in SoundBank.names():
		var stream := SoundBank.get_sound(sound_name)
		assert_not_null(stream, "%s loads" % sound_name)
		if stream != null:
			assert_gt(stream.get_length(), 0.02, "%s lasts" % sound_name)
		var file := String(SoundBank.SOUNDS[sound_name]["file"])
		assert_true(licence.contains(file), "%s: its origin is written down" % file)
		assert_true(SoundBank.pitch_of(sound_name) > 0.0)
	assert_same(SoundBank.get_sound(&"bip"), SoundBank.get_sound(&"bip"), "loaded once, then kept")


func test_the_engine_loops() -> void:
	var engine := SoundBank.get_sound(&"moteur") as AudioStreamWAV
	assert_not_null(engine)
	assert_eq(engine.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_gt(engine.loop_end, engine.mix_rate / 4, "the whole clip loops")


func test_a_race_heard_is_the_same_race_as_one_not_heard() -> void:
	var quiet: Lab.Race = await _race(7)
	var silent := _fingerprint(quiet, Simulation.ticks(25.0))
	quiet.dispose()
	_races.erase(quiet)
	var heard: Lab.Race = await _race(7)
	var audio := _listener(heard, [0, 3])
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))
	assert_eq(_fingerprint(heard, Simulation.ticks(25.0), audio), silent,
			"listening to the race changes nothing in it")
	assert_true(played.has(&"depart"), "and it was heard all the same")


## Every sound of the game heard, on the circuit that has them all (jumps,
## pads, mud, ice, the pendulum), four local players: still the same race.
func test_a_race_heard_on_the_limits_circuit_is_the_same_race() -> void:
	var limits: TrackDef = load("res://tracks/circuit_limites.tres")
	var quiet: Lab.Race = await _race(9, 2, limits)
	var silent := _fingerprint(quiet, Simulation.ticks(45.0))
	quiet.dispose()
	_races.erase(quiet)
	var heard: Lab.Race = await _race(9, 2, limits)
	var audio := _listener(heard, [0, 2, 4, 6])
	var played: Dictionary[StringName, bool] = {}
	audio.sound_played.connect(func(sound_name: StringName) -> void: played[sound_name] = true)
	assert_eq(_fingerprint(heard, Simulation.ticks(45.0), audio), silent,
			"listening to the race changes nothing in it")
	gut.p("sons entendus : %s" % [played.keys()])
	for wanted: StringName in [&"turbo", &"saut", &"atterrissage", &"mini_turbo"]:
		assert_true(played.has(wanted), "%s heard" % wanted)


func test_the_countdown_beeps_three_times_then_the_start_sounds() -> void:
	var race: Lab.Race = await _race(2)
	var audio := _listener(race, [0])
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))
	audio.update(Simulation.DT)
	for t: int in Simulation.ticks(RaceManager.COUNTDOWN_TIME) + 30:
		race.manager.step()
		audio.update(Simulation.DT)
	var told := played.filter(func(sound_name: StringName) -> bool: return sound_name in [&"bip", &"depart"])
	assert_eq(told, [&"bip", &"bip", &"bip", &"depart"])


func test_each_local_player_has_an_engine_that_rises_with_the_speed() -> void:
	var race: Lab.Race = await _race(3)
	var audio := _listener(race, [1, 5])
	assert_eq(audio.engines.size(), 2, "one engine per local player, one sound for the screen")
	audio.update(Simulation.DT)
	var idle := audio.engines[0].pitch_scale
	for t: int in Simulation.ticks(RaceManager.COUNTDOWN_TIME + 4.0):
		race.manager.step()
		audio.update(Simulation.DT)
	assert_gt(race.karts[1].get_forward_speed(), 10.0, "the kart is under way")
	assert_gt(audio.engines[0].pitch_scale, idle + 0.4, "its engine is higher")
	assert_ne(audio.engines[0].pitch_scale, audio.engines[1].pitch_scale, "two engines kept apart")
	race.manager.running = false
	audio.update(Simulation.DT)
	for engine: AudioStreamPlayer in audio.engines:
		assert_false(engine.playing, "engines quiet while the race stands still (menus, pause)")
	audio.set_players([2] as Array[int])
	assert_eq(audio.engines.size(), 1, "seated again: as many engines as players")


func test_a_sound_of_the_race_fades_with_the_distance_to_the_nearest_local_player() -> void:
	var race: Lab.Race = await _race(4)
	var audio := _listener(race, [0, 7])
	var near := race.karts[7].global_position
	assert_almost_eq(audio.hearing(near), 1.0, 0.01, "at a local kart: full")
	var mid := near + Vector3(RaceAudio.HEARING_DISTANCE / 2.0, 30.0, 0.0)
	var mid_level := audio.hearing(mid)
	assert_true(mid_level > 0.0 and mid_level < 0.9, "farther: quieter")
	var far := near + Vector3(0.0, 500.0, 0.0)
	assert_eq(audio.hearing(far), 0.0)
	assert_false(audio.play_at(&"bip", far), "too far: nothing plays")


func test_laps_and_the_finish_sound_only_for_local_players() -> void:
	var race: Lab.Race = await _race(5, 2)
	var audio := _listener(race, [0])
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))
	audio._on_lap_completed(3, 1)
	audio._on_kart_finished(3)
	assert_eq(played.size(), 0, "a bot's lap and finish are not told")
	audio._on_lap_completed(0, 1)
	audio._on_lap_completed(0, 2)
	audio._on_kart_finished(0)
	assert_eq(played, [&"dernier_tour", &"arrivee"] as Array[StringName],
			"before the last lap, then the finish alone")
