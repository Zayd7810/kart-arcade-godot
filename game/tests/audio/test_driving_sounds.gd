extends GutTest
## Driving sounds (docs/technique.md "Bruitages", morceau 2): skid and
## mini-turbo, boosts, grounds, jumps and landings, bumps. All read from the
## karts after each tick; nothing in the race changes.

const Lab := preload("res://tests/support/race_lab.gd")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")

var _races: Array = []


func after_each() -> void:
	for race: Lab.Race in _races:
		race.dispose()
	_races.clear()


func _race(race_seed: int, circuit: TrackDef = Lab.CIRCUIT, rules: ItemRules = Lab.ITEMS) -> Lab.Race:
	var race := Lab.build(self, Lab.bots(8, Lab.MEDIUM), race_seed, rules, circuit)
	_races.append(race)
	await wait_physics_frames(2)
	race.manager.set_physics_process(false)
	race.manager.start_race(2)
	race.manager.running = true
	return race


func _listener(race: Lab.Race, players: Array[int]) -> RaceAudio:
	var audio := RaceAudio.new()
	audio.set_process(false)
	race.world.add_child(audio)
	audio.race_manager = race.manager
	audio.set_players(players)
	return audio


## Steps the race `seconds`, the sound following it; returns every sound
## played.
func _run(race: Lab.Race, audio: RaceAudio, seconds: float) -> Array[StringName]:
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))
	for t: int in Simulation.ticks(seconds):
		race.manager.step()
		audio.update(Simulation.DT)
	return played


func test_a_race_of_bots_sounds_of_drifts_boosts_jumps_and_bumps() -> void:
	var race: Lab.Race = await _race(11, LIMITS)
	var audio := _listener(race, [0, 1, 2, 3, 4, 5, 6, 7])
	var played := _run(race, audio, RaceManager.COUNTDOWN_TIME + 60.0)
	var counts: Dictionary[StringName, int] = {}
	for sound_name: StringName in played:
		counts[sound_name] = counts.get(sound_name, 0) + 1
	gut.p("sons entendus : %s" % counts)
	for wanted: StringName in [&"turbo", &"mini_turbo", &"mini_turbo_niveau", &"saut", &"atterrissage"]:
		assert_true(counts.has(wanted), "%s heard" % wanted)
	assert_true(counts.has(&"choc_mur") or counts.has(&"choc_kart"), "a bump heard")
	assert_lt(counts.get(&"choc_mur", 0) + counts.get(&"choc_kart", 0), 160,
			"bumps only now and then, not every turn")
	assert_lt(counts.get(&"turbo", 0), 200, "a booster pad whooshes once, not every tick")


## A race just past its start, the sound noting every kart, then kart 0
## standing for the local player.
func _noted(race_seed: int) -> Array:
	var race: Lab.Race = await _race(race_seed, Lab.CIRCUIT, null)
	var audio := _listener(race, [0])
	_run(race, audio, RaceManager.COUNTDOWN_TIME + 1.0)
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))
	return [race, audio, played]


func test_a_jump_then_a_landing_louder_the_harder_it_falls() -> void:
	var noted: Array = await _noted(21)
	var race: Lab.Race = noted[0]
	var audio: RaceAudio = noted[1]
	var played: Array[StringName] = noted[2]
	var kart := race.karts[0]
	kart.state.grounded = false
	kart.state.velocity.y = 6.0
	audio.listen_kart(0)
	assert_eq(played, [&"saut"] as Array[StringName], "leaving the ground upward: a jump")
	kart.state.air_ticks = Simulation.ticks(1.0)
	kart.state.velocity.y = -10.0
	audio.listen_kart(0)
	kart.state.grounded = true
	audio.listen_kart(0)
	assert_eq(played, [&"saut", &"atterrissage"] as Array[StringName], "back down after a while: a landing")
	played.clear()
	kart.state.grounded = false
	kart.state.velocity.y = 0.5
	audio.listen_kart(0)
	kart.state.grounded = true
	audio.listen_kart(0)
	assert_eq(played.size(), 0, "a bump in the road lifting the wheels for a tick is neither")


func test_a_sudden_change_of_speed_is_a_bump_against_a_wall_or_a_kart() -> void:
	var noted: Array = await _noted(22)
	var race: Lab.Race = noted[0]
	var audio: RaceAudio = noted[1]
	var played: Array[StringName] = noted[2]
	var kart := race.karts[0]
	for other: int in range(1, 8):
		race.karts[other].global_position += Vector3(0.0, 200.0, 0.0)
	kart.state.velocity += kart.global_basis.z * 8.0
	audio.listen_kart(0)
	assert_eq(played, [&"choc_mur"] as Array[StringName], "nobody near: a wall")
	kart.state.velocity -= kart.global_basis.z * 8.0
	audio.listen_kart(0)
	assert_eq(played.size(), 1, "one bump at a time")
	for t: int in Simulation.ticks(RaceAudio.BUMP_PAUSE):
		audio.listen_kart(0)
	race.karts[1].global_position = kart.global_position + kart.global_basis.x * 1.5
	kart.state.velocity += kart.global_basis.x * 6.0
	audio.listen_kart(0)
	assert_eq(played.back(), &"choc_kart", "a kart alongside: against it")


func test_no_bump_for_a_hit_a_respawn_or_the_pendulum_which_sound_otherwise() -> void:
	var noted: Array = await _noted(23)
	var race: Lab.Race = noted[0]
	var audio: RaceAudio = noted[1]
	var played: Array[StringName] = noted[2]
	var kart := race.karts[0]
	kart.state.spin_ticks = 30
	kart.state.velocity *= 0.1
	audio.listen_kart(0)
	audio._on_kart_respawned(0)
	kart.state.velocity = Vector3.ZERO
	audio.listen_kart(0)
	kart.state.velocity = kart.global_basis.z * 10.0
	audio._on_obstacle_hit(0, 0)
	audio.listen_kart(0)
	assert_false(played.has(&"choc_mur") or played.has(&"choc_kart"), "%s" % [played])


func test_a_booster_pad_whooshes_once_and_a_mini_turbo_has_its_sounds() -> void:
	var noted: Array = await _noted(24)
	var race: Lab.Race = noted[0]
	var audio: RaceAudio = noted[1]
	var played: Array[StringName] = noted[2]
	var kart := race.karts[0]
	kart.state.boost_ticks = Simulation.ticks(1.0)
	audio._played_this_tick.clear()
	audio.listen_kart(0)
	for t: int in 20:
		audio._played_this_tick.clear()
		kart.state.boost_ticks = Simulation.ticks(1.0)
		audio.listen_kart(0)
	assert_eq(played, [&"turbo"] as Array[StringName], "topped up every tick on the pad: one whoosh")
	played.clear()
	kart.state.drift_direction = 1
	kart.state.drift_charge = kart.stats.drift_level_1_charge + 0.01
	audio.listen_kart(0)
	kart.state.drift_charge = kart.stats.drift_level_2_charge + 0.01
	audio.listen_kart(0)
	kart.mini_turbo_level = 2
	audio._played_this_tick.clear()
	audio.listen_kart(0)
	assert_eq(played, [&"mini_turbo_niveau", &"mini_turbo_niveau", &"mini_turbo"] as Array[StringName])
	assert_almost_eq(audio.last_pitches[-2], RaceAudio.LEVEL_PITCH[2] * SoundBank.pitch_of(&"mini_turbo_niveau"), 0.001,
			"the second level beeps higher")


func test_a_bot_far_from_every_local_player_is_not_heard_and_its_levels_never() -> void:
	var noted: Array = await _noted(25)
	var race: Lab.Race = noted[0]
	var audio: RaceAudio = noted[1]
	var played: Array[StringName] = noted[2]
	var bot := race.karts[5]
	bot.state.drift_direction = 1
	bot.state.drift_charge = bot.stats.drift_level_1_charge + 0.01
	audio.listen_kart(5)
	assert_eq(played.size(), 0, "a bot's drift levels are its own")
	bot.global_position = race.karts[0].global_position + Vector3(0.0, 0.0, RaceAudio.HEARING_DISTANCE + 10.0)
	bot.state.boost_ticks = Simulation.ticks(1.5)
	audio.listen_kart(5)
	assert_eq(played.size(), 0, "too far: not heard")
	bot.global_position = race.karts[0].global_position + Vector3(0.0, 0.0, 5.0)
	bot.state.boost_ticks = Simulation.ticks(3.0)
	audio.listen_kart(5)
	assert_eq(played, [&"turbo"] as Array[StringName], "near: heard")


func test_the_ground_under_the_wheels_is_read_and_rolls_its_sound() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	var Builder := preload("res://tests/support/track_builder.gd")
	var Driving := preload("res://tests/support/driving_lab.gd")
	Builder.strip(world, 20.0, -20.0, Builder.GRASS)
	Builder.strip(world, 80.0, 40.0)
	await wait_physics_frames(2)
	var kart := Driving.spawn(world)
	var route_kart := Driving.spawn(world, Vector3(0.0, 0.0, 60.0))
	kart.simulate(KartInput.new())
	route_kart.simulate(KartInput.new())
	assert_eq(kart.ground_surface, Builder.GRASS, "grass under its wheels, read by the kart")
	assert_eq(RaceAudio.rolling_sound(kart), &"", "standing still: silent")
	kart.state.velocity = -kart.global_basis.z * 10.0
	assert_eq(RaceAudio.rolling_sound(kart), &"sol_herbe")
	assert_eq(RaceAudio.rolling_sound(route_kart), &"", "the road rolls quietly")
	for surface_name: String in ["boue", "glace", "herbe", "sable"]:
		var surface: SurfaceDef = load("res://tracks/surfaces/%s.tres" % surface_name)
		assert_true(SoundBank.SOUNDS.has(surface.rolling_sound), "%s rolls a sound of the bank" % surface_name)
