extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const Ground := preload("res://tests/support/track_builder.gd")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SUPER_STAR: ItemDef = preload("res://items/objets/etoile_super.tres")
const OIL: ItemDef = preload("res://items/objets/flaque_huile.tres")
const BLIZZARD: ItemDef = preload("res://tests/fixtures/trainee_glace.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/eclat.tres")
const MUD: SurfaceDef = preload("res://tracks/surfaces/boue.tres")
const GRASS: SurfaceDef = preload("res://tracks/surfaces/herbe.tres")


class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(slots: Array[PlayerSlot] = []) -> RaceManager:
	if slots.is_empty():
		for i: int in 3:
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, Driver.new()))
	_race = Lab.build(self, slots, 31, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	return manager


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0,
		lift: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along)
	var kart := _race.karts[index]
	var origin := frame.origin + frame.basis.x * across + Vector3.UP * (kart.rest_height() + lift)
	kart.place(Transform3D(frame.basis, origin))
	var state := kart.capture_state()
	state.velocity = -frame.basis.z * speed
	kart.restore_state(state)


func _step(seconds: float) -> void:
	for i: int in Simulation.ticks(seconds):
		_race.manager.step()


func test_the_deck_and_versions_are_resources() -> void:
	assert_true(DECK.is_valid())
	assert_eq(DECK.items(), [PROJECTILE, SHIELD, STAR, OIL] as Array[ItemDef])
	var rules := ItemRules.new()
	rules.items = DECK.items()
	for pair: Array in [[STAR, SUPER_STAR]]:
		var base: ItemDef = pair[0]
		var strong: ItemDef = pair[1]
		assert_same(rules.draw(base.family, 0.95, 0.0, 1, 0.0, DECK), base)
		assert_same(rules.draw(base.family, 0.95, 0.0, 8, 8.0, DECK), strong)
		assert_null(strong.strong_version)
		assert_eq(strong.family, base.family)
	assert_null(SHIELD.strong_version)
	assert_null(OIL.strong_version)
	assert_lt(STAR.boost_time(), TURBO.boost_time())
	assert_gt(SUPER_STAR.boost_time(), STAR.boost_time())


func test_shield_stops_one_shot_without_reflecting_it_and_expires() -> void:
	var manager: RaceManager = await _start()
	_put(0, 30.0)
	_put(1, 50.0)
	_put(2, 100.0)
	var powers := manager.powers
	var kart := _race.karts[1]
	powers.fire(1, SHIELD)
	assert_true(powers.is_protected(1))
	powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 0, kart.state.transform.origin, Vector3.FORWARD)
	manager.step()
	assert_false(kart.is_spinning())
	assert_false(powers.is_protected(1), "the shield is spent")
	assert_eq(powers.hazards.size(), 0, "the shot was stopped without being sent back")
	var shot := RacePowers.Strike.new(0, PROJECTILE, PROJECTILE.hazard())
	assert_eq(powers.strike(1, shot), RacePowers.Outcome.LANDED)
	assert_true(kart.is_spinning())
	_put(1, 50.0)
	powers.fire(1, SHIELD)
	var duration := (SHIELD.effects[0] as ShieldEffect).duration
	_step(duration - Simulation.DT)
	assert_true(powers.is_protected(1))
	manager.step()
	assert_false(powers.is_protected(1), "an unused shield expires")


func test_both_stars_boost_and_let_a_projectile_pass_until_their_time_is_up() -> void:
	var manager: RaceManager = await _start()
	_put(1, 150.0)
	_put(2, 250.0)
	var projectile := RacePowers.Strike.new(1, PROJECTILE, PROJECTILE.hazard())
	for item: ItemDef in [STAR, SUPER_STAR]:
		_put(0, 20.0)
		manager.powers.fire(0, item)
		var kart := _race.karts[0]
		assert_true(kart.is_boosting())
		assert_true(kart.is_all_terrain())
		assert_eq(manager.powers.strike(0, projectile), RacePowers.Outcome.PASSED)
		_step(item.boost_time())
		assert_false(kart.is_boosting())
		assert_false(kart.is_all_terrain())
		assert_eq(manager.powers.strike(0, projectile), RacePowers.Outcome.LANDED)


func test_star_drives_as_fast_on_grass_and_mud_as_on_road() -> void:
	var manager: RaceManager = await _start()
	var frame := _race.track.path.frame_at(35.0)
	var surface := Ground.ground(_race.world, null, 40.0, frame.origin + Vector3.UP * 0.08)
	await wait_physics_frames(2)
	_put(1, 150.0)
	_put(2, 250.0)
	var driver := manager.slots[0].input_source as Driver
	driver.input.throttle = 1.0
	for item: ItemDef in [STAR, SUPER_STAR]:
		var on_road := 0.0
		for ground: SurfaceDef in [null, GRASS, MUD]:
			surface.surface = ground
			_put(0, 20.0, 0.0, 25.0, 0.08)
			manager.powers.fire(0, item)
			_step(0.55)
			var speed := _race.karts[0].get_forward_speed()
			if ground == null:
				on_road = speed
			else:
				assert_almost_eq(speed, on_road, 0.02, ground.display_name)
			_put(0, 20.0, 0.0, 25.0, 0.08)
			manager.powers.fire(0, TURBO)
			_step(0.55)
			if ground != null:
				assert_lt(_race.karts[0].get_forward_speed(), on_road - 2.0, ground.display_name)


func test_super_star_shoves_a_kart_sideways_without_spinning_it() -> void:
	var manager: RaceManager = await _start()
	_put(2, 200.0)
	var shifts: Array[float] = []
	var frame := _race.track.path.frame_at(35.0)
	for item: ItemDef in [null, STAR, SUPER_STAR]:
		_put(0, 33.6, 0.0, 25.0)
		_put(1, 35.0, 0.6, 10.0)
		var kart := _race.karts[1]
		var before := kart.state.transform.origin
		if item != null:
			manager.powers.fire(0, item)
		assert_eq(KartContacts.resolve(_race.karts), 1)
		shifts.append((kart.state.transform.origin - before).dot(frame.basis.x))
		assert_false(kart.is_spinning())
	assert_gt(shifts[1], shifts[0])
	assert_gt(shifts[2], shifts[1])


func test_oil_stays_for_other_karts_and_only_slips_the_wheels_that_cross_it() -> void:
	var manager: RaceManager = await _start()
	_put(0, 40.0, 1.0)
	_put(1, 65.0)
	_put(2, 80.0)
	var powers := manager.powers
	powers.fire(0, OIL)
	assert_eq(powers.hazards.size(), 1)
	var patch := powers.hazards[0]
	assert_between(patch.along, 35.0, 39.0, "dropped behind its owner")
	assert_almost_eq(patch.offset, 1.0, 0.05)
	var reached: Array[int] = []
	powers.kart_reached.connect(func(victim: int, _owner: int, _power: PowerDef) -> void: reached.append(victim))
	_put(0, 45.0)
	_put(1, patch.along, patch.offset, 0.0, 2.0)
	manager.step()
	assert_eq(reached, [] as Array[int], "a kart above the patch stays dry")
	_put(1, patch.along, patch.offset)
	_step(0.7)
	assert_eq(reached, [1] as Array[int], "reported once while on the patch")
	assert_almost_eq(_race.karts[1].levers().grip_factor, 0.25, 0.001)
	assert_false(_race.karts[1].is_spinning())
	_put(2, patch.along, patch.offset)
	powers.fire(2, SHIELD)
	_step(0.15)
	assert_false(powers.is_protected(2), "the shield is spent")
	assert_eq(_race.karts[2].levers().grip_factor, 1.0, "shielded for this crossing")
	_put(2, patch.along, patch.offset + 5.0)
	manager.step()
	_put(1, 65.0)
	_put(2, patch.along, patch.offset, 18.0)
	manager.step()
	assert_eq(reached, [1, 2] as Array[int], "another crossing can be affected")
	_step(0.3)
	assert_almost_eq(_race.karts[2].levers().grip_factor, 0.25, 0.001, "still slippery off the patch")
	assert_almost_eq(_race.karts[2].levers().steer_factor, 0.5, 0.001)
	_step(2.0)
	assert_eq(_race.karts[2].levers().grip_factor, 1.0)
	assert_true(powers.hazards.has(patch), "crossings leave the patch in place")


func test_blizzard_leaves_ten_visible_ice_patches_and_they_expire() -> void:
	var manager: RaceManager = await _start()
	_put(0, 10.0, 0.0, 16.0)
	_put(1, 240.0)
	_put(2, 320.0)
	var driver := manager.slots[0].input_source as Driver
	driver.input.throttle = 1.0
	manager.powers.fire(0, BLIZZARD)
	_step(4.2)
	var patches := manager.powers.hazards
	assert_eq(patches.size(), 10)
	for i: int in range(1, patches.size()):
		assert_same(patches[i].power, BLIZZARD)
		assert_almost_eq(float(patches[i].born_tick - patches[i - 1].born_tick),
				float(Simulation.ticks(0.4)), 1.0)
		assert_gt(patches[i].position.distance_to(patches[i - 1].position), 3.0)
	var view := HazardsView.new()
	view.race_manager = manager
	_race.world.add_child(view)
	view._show_hazards(manager.powers)
	assert_eq(view._hazards.size(), 10)
	var first := patches[0]
	var mesh: MeshInstance3D = view._hazards[first]
	assert_lt((mesh.mesh as CylinderMesh).height, 0.1)
	assert_lt(mesh.position.y, first.position.y)
	_put(1, first.along, first.offset)
	manager.step()
	assert_almost_eq(_race.karts[1].levers().grip_factor, 0.35, 0.001)
	_step(3.0)
	assert_false(patches.has(first))
	_step(4.0)
	assert_true(patches.is_empty())


func test_a_bot_times_defence_for_a_shot_or_a_follower_on_its_line() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM),
			PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new())]
	var manager: RaceManager = await _start(slots)
	var bot := slots[0].input_source as BotInputSource
	_put(0, 40.0, 0.0, 9.0)
	_put(1, 30.0, 5.0)
	manager.step()
	bot.begin(manager, 0)
	assert_false(bot._moment_has_come(SHIELD))
	assert_false(bot._moment_has_come(OIL))
	assert_false(bot._moment_has_come(BLIZZARD))
	_put(1, 30.0)
	manager.step()
	assert_true(bot._moment_has_come(OIL))
	assert_true(bot._moment_has_come(BLIZZARD))
	var frame := _race.track.path.frame_at(28.0)
	manager.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 1, frame.origin, -frame.basis.z)
	assert_true(bot._moment_has_come(SHIELD))


func test_a_bot_steers_around_a_slippery_patch() -> void:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.trap_awareness = 1.0
	skill.line_wander = 0.0
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, skill)]
	var manager: RaceManager = await _start(slots)
	var bot := slots[0].input_source as BotInputSource
	_put(0, 25.0, 0.0, 16.0)
	bot.begin(manager, 0)
	var line := bot.current_line()
	var ahead := _race.track.path.frame_at(50.0)
	var index := line.closest_index(ahead.origin)
	var patch := manager.powers.add_hazard(BLIZZARD.hazard(), BLIZZARD, -1, line.points[index], -ahead.basis.z)
	var noticed := false
	var slipped := false
	for i: int in Simulation.ticks(2.2):
		manager.step()
		noticed = noticed or bot._passing_hazard
		slipped = slipped or _race.karts[0].levers().grip_factor < 1.0
	assert_true(noticed)
	assert_gt(manager.track_distance(0), patch.along + 4.0)
	assert_false(slipped)


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = DECK.items()
	# Exercise the two defences and their strong draw in the same race.
	rules.middle_families.y = 55.0
	rules.last_families.y = 30.0
	rules.strong_chance = 0.75
	rules.strong_full_gap = 1.0
	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in replay.size():
		var frames: Array[KartInput] = []
		frames.assign(replay[i])
		slots[i] = PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames))
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(3)
	var used: Dictionary[String, int] = {}
	manager.items.item_used.connect(func(_index: int, item: ItemDef) -> void:
		used[item.display_name] = used.get(item.display_name, 0) + 1)
	var inputs: Array = [[], [], [], [], [], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var affected := [0]
	manager.powers.kart_reached.connect(func(_index: int, _owner: int, power: PowerDef) -> void:
		if power == OIL:
			affected[0] += 1)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(160.0):
		manager.step()
		var tick_data: Array = [manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			(inputs[i] as Array).append(manager.get_input(i).copy())
			tick_data.append(race.karts[i].state.to_array())
			var item := manager.items.held[i]
			tick_data.append(item.display_name if item != null else "")
		for hazard: RacePowers.Hazard in manager.powers.hazards:
			tick_data.append([hazard.id, hazard.position, hazard.end_tick, hazard.crossings])
		hashes.update(var_to_bytes(tick_data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "used": used, "finished": finished, "affected": affected[0]}


func test_eight_bots_use_the_items_in_a_repeatable_race_and_replay() -> void:
	var first: Dictionary = await _record()
	gut.p("Objets utilisés : %s ; passages sur les plaques : %s" % [first["used"], first["affected"]])
	assert_true(first["finished"])
	for item: ItemDef in [SHIELD, STAR, SUPER_STAR, OIL]:
		assert_gt(int(first["used"].get(item.display_name, 0)), 0, item.display_name)
	assert_gt(int(first["affected"]), 0)
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(replay["finished"])
	assert_eq(again["hash"], first["hash"], "same seed")
	assert_eq(replay["hash"], first["hash"], "recorded inputs")
