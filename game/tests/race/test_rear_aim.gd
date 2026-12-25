extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const RICOCHET: ItemDef = preload("res://items/objets/ricochet.tres")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const BOOMERANG: ItemDef = preload("res://items/objets/boomerang.tres")
const INVERSION: ItemDef = preload("res://items/objets/inversion.tres")
const HOT_POTATO: ItemDef = preload("res://items/objets/patate_chaude.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(circuit: TrackDef = Lab.CIRCUIT, skill: BotSkill = null) -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, InputSource.new()),
			PlayerSlot.local_human(1, 2, InputSource.new()), PlayerSlot.local_human(2, 3, InputSource.new())]
	if skill != null:
		slots[0] = PlayerSlot.bot(0, skill)
	_race = Lab.build(self, slots, 31, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	_put(_race, 0, 40.0)
	_put(_race, 1, 31.0)
	_put(_race, 2, 65.0, 4.0)
	if skill != null:
		slots[0].input_source.begin(manager, 0)
	manager.step()


func _put(race: Lab.Race, index: int, along: float, offset: float = 0.0, pace: float = 0.0) -> void:
	var frame := race.track.path.frame_at(along)
	var kart := race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + frame.basis.y * kart.rest_height()))
	var state := kart.capture_state()
	state.velocity = -frame.basis.z * pace
	kart.restore_state(state)
	race.manager._track_distances[index] = along
	race.manager._track_routes[index] = 0


func _give(manager: RaceManager, item: ItemDef, index: int = 0) -> void:
	manager.items.held[index] = item
	manager.items.ready_ticks[index] = manager.tick
	manager.items.uses_left[index] = item.uses


func _press(item: ItemDef, input: KartInput) -> void:
	_give(_race.manager, item)
	var frames: Array[KartInput] = []
	frames.resize(_race.manager.tick)
	frames.append(input)
	_race.manager.slots[0].input_source = ReplayInputSource.new(frames)
	_race.manager.step()


func test_rear_aim_is_opt_in_for_each_item_and_variant() -> void:
	assert_false(ItemDef.new().can_aim_back)
	for item: ItemDef in [PROJECTILE, PROJECTILE.strong_version, RICOCHET, RICOCHET.strong_version]:
		assert_true(item.can_aim_back, item.display_name)
	for item: ItemDef in [SEEKER, BOOMERANG, BOOMERANG.strong_version,
			INVERSION, HOT_POTATO, HOT_POTATO.strong_version]:
		assert_false(item.can_aim_back, item.display_name)


func _assert_rear_shot_hits_follower(item: ItemDef) -> void:
	await _start()
	_press(item, KartInput.create(0.0, 0.0, 0.0, false, true, false, true))
	var powers := _race.manager.powers
	assert_eq(powers.hazards.size(), 1)
	if powers.hazards.is_empty():
		return
	var shot := powers.hazards[0]
	assert_eq(shot.direction, -1.0)
	assert_lt(shot.along, _race.manager.track_distance(0))
	assert_true(shot.aimed_back)
	assert_gt(shot.owner_safe_until, _race.manager.tick)
	var launch_along := shot.along
	for tick: int in 22:
		_race.manager.step()
	assert_lt(shot.along, launch_along)
	assert_true(_race.karts[1].is_spinning(), "the following kart is hit")
	assert_false(_race.karts[0].is_spinning(), "the launcher is protected")


func test_projectile_launches_back_and_hits_the_follower() -> void:
	await _assert_rear_shot_hits_follower(PROJECTILE)


func test_ricochet_launches_back_and_hits_the_follower() -> void:
	await _assert_rear_shot_hits_follower(RICOCHET)


func test_inverted_kart_can_shoot_back_and_hit_a_kart_carrying_both_marks() -> void:
	await _start()
	var manager := _race.manager
	var powers := manager.powers
	manager.start_race(1)
	manager.tick = manager.go_tick
	manager.phase = RaceManager.Phase.RACING
	_put(_race, 0, 40.0)
	_put(_race, 1, 31.0)
	_put(_race, 2, 22.0)
	manager.step()
	manager.progress.places = PackedInt32Array([1, 2, 3])
	powers.fire(1, INVERSION)
	powers.fire(2, INVERSION)
	powers.fire(2, HOT_POTATO)
	assert_not_null(InversionEffect.on_kart(_race.karts[0]))
	var follower := _race.karts[1]
	var inversion := InversionEffect.on_kart(follower)
	var potato := HotPotatoEffect.on_kart(follower)
	assert_not_null(inversion)
	assert_not_null(potato)
	if inversion == null or potato == null:
		return
	var fuse := potato.ticks_left
	var marked_at := manager.tick
	var raw := KartInput.create(0.0, 1.0, 0.4, false, true, false, true)
	_press(RICOCHET, raw)
	assert_true(manager.get_input(0).equals(raw))
	assert_true(manager._driving_inputs[0].equals(
			KartInput.create(0.0, 1.0, -0.4, false, true, false, true)))
	assert_eq(powers.hazards.size(), 1)
	if not powers.hazards.is_empty():
		assert_true(powers.hazards[0].aimed_back)
	for tick: int in 22:
		manager.step()
	assert_true(follower.is_spinning())
	assert_same(InversionEffect.on_kart(follower), inversion)
	assert_same(HotPotatoEffect.on_kart(follower), potato)
	assert_eq(potato.ticks_left, fuse - (manager.tick - marked_at))


func test_ricochet_fan_stays_behind_on_one_press() -> void:
	await _start()
	_press(RICOCHET.strong_version, KartInput.create(0.0, 0.0, 0.0, false, true, false, true))
	var shots := _race.manager.powers.hazards
	assert_eq(shots.size(), 3)
	for shot: RacePowers.Hazard in shots:
		assert_true(shot.aimed_back)
		assert_eq(shot.direction, -1.0)
		assert_eq(shot.bounces_left, 2)


func test_seeker_ignores_rear_aim_and_locks_ahead() -> void:
	await _start()
	var manager := _race.manager
	manager.progress = Lab.FixedStandings.new(manager.checkpoints, 1, 3, manager.go_tick)
	manager.progress.places = PackedInt32Array([2, 3, 1])
	_press(SEEKER, KartInput.create(0.0, 0.0, 0.0, false, true, false, true))
	var shots := _race.manager.powers.hazards
	assert_eq(shots.size(), 1)
	if not shots.is_empty():
		assert_false(shots[0].aimed_back)
		assert_eq(shots[0].direction, 1.0)
		assert_eq(shots[0].target_index, 2)


func test_legacy_replay_with_brake_launches_projectile_forward() -> void:
	await _start()
	_press(PROJECTILE, KartInput.from_array([0.0, 1.0, 0.0, false, true, false]))
	var shots := _race.manager.powers.hazards
	assert_eq(shots.size(), 1)
	if not shots.is_empty():
		assert_eq(shots[0].direction, 1.0)
		assert_false(shots[0].aimed_back)


func test_rear_projectile_and_ricochet_stop_before_a_fork() -> void:
	await _start(LIMITS)
	var manager := _race.manager
	var join := _race.track.path.branch_starts[0]
	_put(_race, 0, join + RicochetEffect.FORK_CLEARANCE + 9.0)
	manager.step()
	for item: ItemDef in [PROJECTILE, RICOCHET]:
		manager.powers.fire(0, item, true)
	assert_eq(manager.powers.hazards.size(), 2, "both shots leave their launcher")
	for tick: int in 25:
		manager.step()
	assert_true(manager.powers.hazards.is_empty(), "neither shot goes through the overlap")


func test_rear_shots_stay_on_their_own_pass_through_the_two_way_section() -> void:
	await _start(LIMITS)
	var manager := _race.manager
	var path := _race.track.path
	var retrace := 32
	var start := path.segment_range(retrace).x
	var other_way := path.segment_range(LIMITS.segments[retrace].retrace).y
	_put(_race, 0, start + 18.0)
	_put(_race, 1, other_way - 10.0)
	manager.step()
	for item: ItemDef in [PROJECTILE, RICOCHET]:
		manager.powers.fire(0, item, true)
	assert_eq(manager.powers.hazards.size(), 2)
	for tick: int in 15:
		manager.step()
	assert_false(_race.karts[1].is_spinning(), "the overlapping pass is on a different stretch")
	assert_eq(manager.powers.hazards.size(), 2, "neither shot changed to the overlapping pass")
	for shot: RacePowers.Hazard in manager.powers.hazards:
		assert_between(shot.along, start, start + 10.0)


func test_bots_choose_rear_aim_for_a_follower_and_prioritize_the_front() -> void:
	await _start(Lab.CIRCUIT, Lab.MEDIUM)
	var manager := _race.manager
	var bot := manager.slots[0].input_source as BotInputSource
	_put(_race, 2, 300.0)
	for item: ItemDef in [PROJECTILE, RICOCHET]:
		_give(manager, item)
		bot._item_ready_tick = manager.tick - 1
		assert_false(bot._use_item(manager.tick, KartInput.new()), "the bot waits before reacting")
		var command := KartInput.new()
		assert_true(bot._use_item(bot._item_go_tick, command), item.display_name)
		assert_true(command.aim_item_back)
		bot._use_item(bot._item_go_tick, KartInput.new())
	_put(_race, 2, 55.0)
	assert_false(bot._rear_shot_pays(PROJECTILE), "there is a viable target ahead")
	assert_false(bot._rear_shot_pays(RICOCHET), "the front target takes priority even away from a wall")


func _record(replay: Array = []) -> Dictionary:
	var slots := Lab.bots(3, Lab.HARD)
	var inputs: Array = []
	for i: int in slots.size():
		inputs.append([])
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			for sample: Array in replay[i]:
				frames.append(KartInput.from_array(sample))
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 31, ItemRules.new())
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(1)
	var inverted_rear_presses := 0
	var rear_frames := 0
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(70.0):
		if manager.tick == manager.go_tick + 1:
			for i: int in slots.size():
				_put(race, i, 38.0 - i * 7.0, 0.0, 14.0)
			_give(manager, RICOCHET)
		if manager.tick == manager.go_tick + 2:
			_give(manager, INVERSION, 1)
		manager.step()
		var tick_data: Array = [manager.items.uses_left, manager.progress.finish_times]
		for i: int in slots.size():
			var command := manager.get_input(i)
			(inputs[i] as Array).append(command.to_array())
			if command.use_item and command.aim_item_back and InversionEffect.on_kart(race.karts[i]) != null:
				inverted_rear_presses += 1
			tick_data.append(race.karts[i].state.to_array())
		for shot: RacePowers.Hazard in manager.powers.hazards:
			rear_frames += int(shot.aimed_back)
			tick_data.append([shot.direction, shot.aimed_back, shot.position, shot.along, shot.route, shot.owner])
		hashes.update(var_to_bytes(tick_data))
	var result := {"hash": hashes.finish(), "inputs": inputs, "inverted_rear_presses": inverted_rear_presses,
			"rear_frames": rear_frames, "finished": manager.phase == RaceManager.Phase.FINISHED}
	race.dispose()
	return result


func test_race_with_inversion_and_rear_aim_is_identical_with_the_same_seed_and_in_replay() -> void:
	var original := await _record()
	assert_gt(int(original["inverted_rear_presses"]), 0)
	assert_gt(int(original["rear_frames"]), 0)
	assert_true(bool(original["finished"]))
	var same_seed := await _record()
	var replay := await _record(original["inputs"])
	for result: Dictionary in [same_seed, replay]:
		assert_true(bool(result["finished"]))
		assert_eq(result["inverted_rear_presses"], original["inverted_rear_presses"])
		assert_eq(result["rear_frames"], original["rear_frames"])
		assert_eq(result["hash"], original["hash"])
