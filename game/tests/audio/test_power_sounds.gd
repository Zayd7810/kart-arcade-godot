extends GutTest
## Sounds of the items, ultis and pendulum (docs/technique.md "Bruitages",
## morceau 3): read from the referee's signals and the track, the sound of
## a power chosen by its bricks (RaceAudio.BRICK_SOUNDS) unless its card has
## its own (PowerDef.sound).

const Lab := preload("res://tests/support/race_lab.gd")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")

var _races: Array = []


func after_each() -> void:
	for race: Lab.Race in _races:
		race.dispose()
	_races.clear()


func _race(race_seed: int, circuit: TrackDef = Lab.CIRCUIT) -> Lab.Race:
	var race := Lab.build(self, Lab.bots(8, Lab.MEDIUM), race_seed, Lab.ITEMS, circuit)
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


func _files(folder: String) -> Array[PowerDef]:
	var found: Array[PowerDef] = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".tres"):
			found.append(load(folder + file) as PowerDef)
	return found


func test_every_brick_has_its_line_in_the_table() -> void:
	var bricks: Array[StringName] = []
	var bases: Array[StringName] = [&"PowerEffect"]
	var classes := ProjectSettings.get_global_class_list()
	var grew := true
	while grew:
		grew = false
		for entry: Dictionary in classes:
			if StringName(entry["base"]) in bases and not StringName(entry["class"]) in bases:
				bases.append(StringName(entry["class"]))
				bricks.append(StringName(entry["class"]))
				grew = true
	assert_gt(bricks.size(), 3, "the bricks are found")
	for brick: StringName in bricks:
		assert_true(RaceAudio.BRICK_SOUNDS.has(brick), "%s: a line in RaceAudio.BRICK_SOUNDS" % brick)
	for sound_name: StringName in RaceAudio.BRICK_SOUNDS.values():
		assert_true(sound_name == &"" or SoundBank.SOUNDS.has(sound_name), "%s is a sound of the bank" % sound_name)


func test_every_item_and_ulti_sounds_and_a_card_can_have_its_own() -> void:
	for power: PowerDef in _files("res://items/objets/"):
		var sound_name := RaceAudio.power_sound(power)
		if power.boost_time() > 0.0 and power.effects.size() == 1:
			assert_eq(sound_name, &"", "%s: a plain turbo is heard by its whoosh" % power.display_name)
		else:
			assert_true(SoundBank.SOUNDS.has(sound_name), "%s sounds (%s)" % [power.display_name, sound_name])
	assert_eq(RaceAudio.power_sound(load("res://items/objets/projectile.tres")), &"objet_lance", "from its brick")
	assert_eq(RaceAudio.power_sound(load("res://items/objets/piege.tres")), &"piege_pose", "its own")
	assert_eq(RaceAudio.power_sound(load("res://items/objets/fusee.tres")), &"fusee", "the autopilot's, not the boost's whoosh")
	assert_eq(RaceAudio.power_sound(load("res://items/objets/nuage.tres")), &"nuage")
	assert_eq(RaceAudio.power_sound(load("res://items/objets/soin.tres")), &"soin")
	assert_eq(RaceAudio.power_sound(load("res://items/objets/mur.tres")), &"mur_pose")
	var ultis: Dictionary[StringName, bool] = {}
	var powers := _files("res://abilities/ultis/")
	for ulti: PowerDef in powers:
		var sound_name := RaceAudio.power_sound(ulti)
		assert_true(SoundBank.SOUNDS.has(sound_name), "%s sounds" % ulti.display_name)
		ultis[sound_name] = true
	assert_eq(powers.size(), 16, "three original ultis and thirteen catalogue ultis")
	assert_eq(ultis.size(), powers.size(), "each ulti has a sound of its own")
	assert_eq(RaceAudio.power_sound(preload("res://abilities/ultis/clone.tres")), &"ulti_clone")
	assert_eq(RaceAudio.power_sound(load("res://abilities/ultis/rembobinage.tres")), &"ulti_rembobinage")
	var faille: PowerDef = load("res://abilities/ultis/faille.tres")
	assert_eq(faille.sound, &"", "faille uses its brick sound")
	assert_eq(RaceAudio.power_sound(faille), &"ulti_faille")
	assert_eq(RaceAudio.power_sound(load("res://abilities/ultis/gardien.tres")), &"ulti_gardien",
			"the card wins over its shield brick")
	assert_eq(RaceAudio.power_sound(load("res://abilities/ultis/invisibilite.tres")), &"teleportation",
			"Invisibility gets its sound from its brick")
	var marionnettiste: PowerDef = load("res://abilities/ultis/marionnettiste.tres")
	assert_eq(marionnettiste.sound, &"", "Marionnettiste sounds through its brick")
	assert_eq(RaceAudio.power_sound(marionnettiste), &"marionnettiste")
	assert_eq(RaceAudio.power_sound(load("res://abilities/ultis/ivresse.tres")), &"ivresse",
			"from its brick")
	assert_eq(RaceAudio.power_sound(load("res://abilities/ultis/meteores.tres")), &"ulti_meteores",
			"from its meteor brick")


func test_the_referee_signals_sound_near_and_the_players_own_only_for_them() -> void:
	var race: Lab.Race = await _race(31)
	var audio := _listener(race, [0])
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))
	var items := race.manager.items
	var abilities := race.manager.abilities
	var powers := race.manager.powers
	var item: ItemDef = load("res://items/objets/bombe.tres")
	items.item_ready.emit(1, item)
	abilities.gauge_filled.emit(1)
	assert_eq(played.size(), 0, "a bot's item ready and gauge full are its own")
	items.item_ready.emit(0, item)
	abilities.gauge_filled.emit(0)
	assert_eq(played, [&"objet_pret", &"jauge_pleine"] as Array[StringName])
	played.clear()
	race.karts[1].global_position = race.karts[0].global_position + Vector3(3.0, 0.0, 0.0)
	items.box_taken.emit(1, 0)
	items.item_used.emit(1, item)
	abilities.ulti_used.emit(1, abilities.ulti(1) if abilities.ulti(1) != null else load("res://abilities/ultis/fonceur.tres"))
	powers.kart_hit.emit(1, 0)
	powers.strike_stopped.emit(1, 0)
	var hazard := RacePowers.Hazard.new()
	hazard.position = race.karts[1].global_position
	powers.hazard_exploded.emit(hazard)
	powers.hazard_bounced.emit(hazard)
	assert_eq(played.slice(0, 2), [&"boite", &"objet_lance"] as Array[StringName])
	assert_true(String(played[2]).begins_with("ulti_"), "the ulti of its character")
	assert_eq(played.slice(3), [&"kart_touche", &"bouclier_pare", &"explosion", &"atterrissage"] as Array[StringName])
	played.clear()
	race.karts[2].global_position = race.karts[0].global_position + Vector3(0.0, 300.0, 0.0)
	powers.kart_hit.emit(2, 0)
	assert_eq(played.size(), 0, "far from every local player: not heard")


func test_the_pendulum_whooshes_at_the_bottom_of_each_swing_and_thuds_when_it_hits() -> void:
	var race: Lab.Race = await _race(32, LIMITS)
	var audio := _listener(race, [0])
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))
	var obstacle: TrackObstacle = LIMITS.obstacles[0]
	var ball := obstacle.ball_at(race.track.obstacle_pivots[0], 0)
	race.karts[0].global_position = ball + Vector3(0.0, 2.0, 0.0)
	var swings := 0
	for tick: int in range(1, obstacle.period_ticks() * 2 + 1):
		audio._played_this_tick.clear()
		audio.listen_obstacles(tick)
		if (obstacle.angle_at(tick) >= 0.0) != (obstacle.angle_at(tick - 1) >= 0.0):
			swings += 1
	assert_eq(swings, 4, "two swings each way in two periods")
	assert_eq(played.count(&"pendule_passe"), 4, "a whoosh each time it sweeps by")
	audio._on_obstacle_hit(0, 0)
	assert_eq(played.back(), &"pendule_frappe")


func test_a_race_with_items_sounds_of_boxes_hits_and_the_pendulum() -> void:
	var race: Lab.Race = await _race(33, LIMITS)
	var audio := _listener(race, [0, 1, 2, 3, 4, 5, 6, 7])
	var counts: Dictionary[StringName, int] = {}
	audio.sound_played.connect(func(sound_name: StringName) -> void:
		counts[sound_name] = counts.get(sound_name, 0) + 1)
	for t: int in Simulation.ticks(RaceManager.COUNTDOWN_TIME + 90.0):
		race.manager.step()
		audio.update(Simulation.DT)
	gut.p("sons entendus : %s" % counts)
	for wanted: StringName in [&"boite", &"objet_pret", &"pendule_passe"]:
		assert_true(counts.has(wanted), "%s heard" % wanted)
	assert_true(counts.has(&"objet_lance") or counts.has(&"piege_pose") or counts.has(&"objet_effet"),
			"an item used")
