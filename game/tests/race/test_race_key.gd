extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const BOMB: ItemDef = preload("res://items/objets/bombe.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const STEAL: ItemDef = preload("res://items/objets/vol_objet.tres")

var _race: Lab.Race
var _manager: RaceManager
var _key: RaceKey


class Driver extends InputSource:
	var gas: float = 0.0

	func poll(_tick: int) -> KartInput:
		return KartInput.create(gas, 0.0, 0.0)


func after_each() -> void:
	_dispose()


func _dispose() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_manager = null
	_key = null


func _start(enabled: bool = true, circuit: TrackDef = Lab.CIRCUIT, network: bool = false) -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 3:
		slots.append(PlayerSlot.local_human(i, i + 1, Driver.new()))
	_race = Lab.build(self, slots, 17, Lab.ITEMS, circuit)
	_manager = _race.manager
	_key = _manager.race_key
	_manager.key_enabled = enabled
	await wait_physics_frames(2)
	_manager.start_race(3, -1, network)
	_manager.phase = RaceManager.Phase.RACING
	_manager.tick = _manager.go_tick
	_manager.progress.gates_passed.fill(1)
	await wait_physics_frames(2)


func _put(slot: int, pose: Transform3D, speed: float = 0.0) -> void:
	var state := _race.karts[slot].capture_state()
	state.transform = pose
	state.grounded = true
	state.velocity = -pose.basis.z * speed
	_race.karts[slot].restore_state(state)
	_manager._positions[slot] = pose.origin
	_manager._locate(slot)


func _move_to_key(slot: int) -> void:
	var point := _key.position
	var pose := Transform3D(Basis.IDENTITY, point + Vector3.BACK * 1.5)
	_put(slot, pose)
	var before := _manager._positions.duplicate()
	_put(slot, Transform3D(Basis.IDENTITY, point))
	_key.update(_manager, before)
	_put(slot, _race.track.grid_transform(slot))


func _attack(item: ItemDef, victim: int = 1) -> RacePowers.Outcome:
	return _manager.powers.strike(victim, RacePowers.Strike.new(0, item, item.effects[0]))


func test_leader_ignores_the_only_key_and_eligible_carrier_keeps_it_when_leading() -> void:
	await _start()
	_move_to_key(0)
	assert_true(_key.is_available())
	_move_to_key(1)
	assert_eq(_key.carrier, 1)
	assert_false(_key.is_available())
	_move_to_key(2)
	assert_eq(_key.carrier, 1)
	_manager.progress.places[1] = 1
	_key.prepare(_manager)
	assert_eq(_key.carrier, 1)


func test_key_expires_at_the_line_even_on_the_last_lap_and_returns_in_ten_seconds() -> void:
	await _start()
	for lap: int in [1, 3]:
		_manager.progress.gates_passed[1] = (_manager.progress.checkpoints.count() * (lap - 1)) + 1
		_move_to_key(1)
		assert_eq(_key.carrier_lap, lap)
		_manager.progress.gates_passed[1] += _manager.progress.checkpoints.count()
		if lap == 3:
			_manager.progress.finish_times[1] = 100.0
		_key.update(_manager, _manager._positions)
		assert_eq(_key.carrier, -1)
		assert_eq(_key.return_at, _manager.tick + 600)
		_manager.tick += 599
		_key.prepare(_manager)
		assert_false(_key.is_available())
		_manager.tick += 1
		_key.prepare(_manager)
		assert_true(_key.is_available())
		assert_eq(_key.position, _key.home)


func _gate_pose(distance: float, across: float = 0.0) -> Transform3D:
	return _key.gate_frame.translated_local(Vector3(across, _race.karts[0].rest_height(), distance))


func _gate_obstruction() -> Object:
	var query := PhysicsRayQueryParameters3D.create(_gate_pose(4.0).origin,
			_gate_pose(-4.0).origin, PhysicsLayers.WORLD)
	var hit := _race.track.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") as Object


func _portal_motion(slot: int) -> void:
	_put(slot, _gate_pose(0.25))
	var before := _manager._positions.duplicate()
	_put(slot, _gate_pose(-0.25))
	_key.check_passages(_manager, before)


func test_closed_portal_is_a_wall_then_the_carrier_and_follower_can_cross() -> void:
	await _start()
	assert_eq(_gate_obstruction(), _key._wall)
	var crossed: Array[int] = []
	_key.passed.connect(func(slot: int) -> void: crossed.append(slot))
	_portal_motion(2)
	assert_true(crossed.is_empty())
	_move_to_key(1)
	_put(1, _gate_pose(20.1))
	_key.prepare(_manager)
	assert_false(_key.is_open(_manager.tick))
	_put(1, _gate_pose(19.9))
	_key.prepare(_manager)
	assert_true(_key.is_open(_manager.tick))
	await wait_physics_frames(2)
	assert_null(_gate_obstruction())
	_portal_motion(1)
	assert_eq(_key.carrier, -1)
	assert_eq(_key.opened_until, _manager.tick + 121)
	_manager.tick += 120
	_key.prepare(_manager)
	_portal_motion(2)
	assert_eq(crossed, [1, 2] as Array[int])
	_manager.tick += 1
	_key.prepare(_manager)
	await wait_physics_frames(2)
	assert_eq(_gate_obstruction(), _key._wall)
	_portal_motion(0)
	assert_eq(crossed, [1, 2] as Array[int])


func test_driving_into_the_closed_portal_stops_the_kart() -> void:
	await _start()
	var slot := 2
	var driver := _manager.slots[slot].input_source as Driver
	driver.gas = 1.0
	_manager.progress.gates_passed[slot] = _manager.checkpoints.portal_gates[0]
	_put(slot, _gate_pose(8.0), 22.0)
	for _step: int in 60:
		_manager.step()
	var point := _race.karts[slot].state.transform.origin
	assert_between(_key.distance_to_gate(point), 0.1, 3.0)
	assert_lt(absf(_race.karts[slot].get_forward_speed()), 2.0)


func test_portal_pass_books_gates_that_the_closed_shortcut_cannot_skip() -> void:
	await _start()
	var expected := _manager.checkpoints.portal_gates[0]
	_manager.progress.gates_passed[1] = expected
	_manager.progress.gates_passed[2] = expected
	_portal_motion(2)
	assert_eq(_manager.progress.next_gate(2), expected)
	_move_to_key(1)
	_put(1, _gate_pose(18.0))
	_key.prepare(_manager)
	_portal_motion(1)
	assert_eq(_manager.progress.next_gate(1), _manager.checkpoints.portal_gates[-1] + 1)


func test_seeker_projectile_and_explosion_drop_the_key() -> void:
	await _start()
	for attack: ItemDef in [SEEKER, PROJECTILE, BOMB]:
		_move_to_key(1)
		assert_eq(_key.carrier, 1)
		_put(1, _race.track.path.frame_at(240.0).translated_local(Vector3.UP))
		if attack == BOMB:
			var blast := RacePowers.Hazard.new()
			blast.owner = 0
			blast.position = _race.karts[1].state.transform.origin
			blast.power = BOMB
			blast.effect = BOMB.effects[0] as HazardEffect
			_manager.powers._explode(blast)
		else:
			assert_eq(_attack(attack), RacePowers.Outcome.LANDED)
		assert_eq(_key.carrier, -1, attack.display_name)
		assert_eq(_key.ground_until, _manager.tick + 300)
		assert_ne(_key.position, _key.home)
		_move_to_key(1)
		assert_eq(_key.carrier, -1, "the victim cannot retake it on the drop tick")
		_manager.tick += 299
		_key.prepare(_manager)
		assert_ne(_key.position, _key.home)
		_manager.tick += 1
		_key.prepare(_manager)
		assert_eq(_key.position, _key.home)


func test_another_kart_can_recover_the_dropped_key_and_keep_its_object() -> void:
	await _start()
	_move_to_key(1)
	_attack(SEEKER)
	_manager.items.held[2] = PROJECTILE
	_move_to_key(2)
	assert_eq(_key.carrier, 2)
	assert_eq(_key.ground_until, -1)
	assert_same(_manager.items.held[2], PROJECTILE)


func test_shield_and_untouchable_protect_the_key_and_steal_only_takes_the_item() -> void:
	await _start()
	_move_to_key(1)
	_manager.powers.fire(1, SHIELD)
	assert_eq(_attack(SEEKER), RacePowers.Outcome.STOPPED)
	assert_eq(_key.carrier, 1)
	_manager.powers.fire(1, STAR)
	assert_eq(_attack(BOMB), RacePowers.Outcome.PASSED)
	assert_eq(_key.carrier, 1)
	_race.karts[1].state.effects.clear()
	_manager.items.held[1] = PROJECTILE
	_manager.items.uses_left[1] = PROJECTILE.uses
	_manager.items.ready_ticks[1] = _manager.tick
	_put(0, _race.track.path.frame_at(205.0).translated_local(Vector3.UP))
	_put(1, _race.track.path.frame_at(199.0).translated_local(Vector3.UP))
	_manager.powers.fire(0, STEAL)
	assert_same(_manager.items.held[0], PROJECTILE)
	assert_eq(_key.carrier, 1)


func test_rewind_moves_the_kart_but_keeps_the_race_key_and_held_item() -> void:
	await _start()
	var rewind := RewindHistory.Point.new()
	rewind.state = _race.karts[1].capture_state()
	rewind.distance = _manager.track_distance(1)
	rewind.gates = _manager.progress.driven_gates(1)
	_move_to_key(1)
	_manager.items.held[1] = SHIELD
	_manager.rewind_kart(1, rewind)
	assert_eq(_key.carrier, 1)
	assert_same(_manager.items.held[1], SHIELD)


func test_disabled_rule_and_unconfigured_track_and_network_have_no_portal_state() -> void:
	await _start(false)
	assert_false(_key.enabled)
	assert_null(_race.track.get_node_or_null("Portail"))
	_dispose()
	await _start(true, RaceFingerprint.LIMITS)
	assert_false(_key.enabled)
	_dispose()
	await _start(true, Lab.CIRCUIT, true)
	assert_false(_key.enabled)


func test_trial_layout_is_longer_and_rebuilds_back_to_the_reference() -> void:
	await _start()
	var track := _race.track
	var base := TrackPath.of(Lab.CIRCUIT)
	assert_same(track.source_definition(), Lab.CIRCUIT)
	assert_almost_eq(track.path.total_length - base.total_length, 40.0, 0.001)
	assert_almost_eq(track.path.frame_at(track.definition.shortcut_to).origin,
			base.frame_at(Lab.CIRCUIT.shortcut_to).origin, Vector3.ONE * 0.001)
	assert_almost_eq(track.path.frame_at(0.0).origin,
			track.path.frame_at(track.path.total_length - 0.001).origin, Vector3.ONE * 0.01)
	_manager.end_race()
	assert_false(_key.enabled)
	assert_same(track.definition, Lab.CIRCUIT)
	assert_almost_eq(track.path.total_length, base.total_length, 0.001)


func test_bots_seek_the_key_by_skill_and_avoid_the_closed_portal() -> void:
	await _start()
	var pickup := _race.track.path.frame_at(_race.track.definition.portal.key_distance - 20.0)
	_put(1, pickup.translated_local(Vector3.UP))
	var counts: Array[int] = []
	for skill: BotSkill in [Lab.EASY, Lab.MEDIUM, Lab.HARD]:
		var seeking := 0
		var bot := BotInputSource.new(skill)
		for seed_value: int in range(1, 61):
			_manager.race_seed = seed_value
			bot.begin(_manager, 1)
			seeking += int(bot._key_target(pickup.origin) != Vector3.INF)
		counts.append(seeking)
	assert_between(counts[0], 1, 16)
	assert_between(counts[1], 17, 40)
	assert_between(counts[2], 43, 60)
	var line_bot := BotInputSource.new(Lab.HARD)
	line_bot.begin(_manager, 1)
	var before_fork := _race.track.path.frame_at(_race.track.definition.shortcut_from - 12.0)
	_put(1, before_fork.translated_local(Vector3.UP))
	line_bot._choose_route()
	assert_false(line_bot.current_line().through_shortcut)
	_move_to_key(1)
	_put(1, before_fork.translated_local(Vector3.UP))
	line_bot._choose_route()
	assert_true(line_bot.current_line().through_shortcut)
	var follower := BotInputSource.new(Lab.HARD)
	follower.begin(_manager, 2)
	_put(1, _gate_pose(2.0), 22.0)
	_put(2, _gate_pose(9.0), 22.0)
	_key.prepare(_manager)
	follower._choose_route()
	assert_true(follower.current_line().through_shortcut)


func test_key_is_recreated_identically_from_seed_and_serialized_replay() -> void:
	var first := await _run_bots()
	assert_true(first.key_enabled)
	assert_true(first.completed)
	_dispose()
	var second := await _run_bots()
	assert_eq(first.final_hash, second.final_hash)
	assert_eq(first.finish_times, second.finish_times)
	_dispose()
	var loaded := RaceReplay.from_dict(JSON.parse_string(first.to_json()) as Dictionary)
	assert_true(loaded.ok, loaded.error)
	if not loaded.ok:
		return
	var replay := loaded.replay
	assert_true(replay.key_enabled)
	_race = Lab.build(self, replay.build_slots(), replay.race_seed, replay.build_item_rules())
	_manager = _race.manager
	_manager.key_enabled = replay.key_enabled
	await wait_physics_frames(2)
	_manager.tick = replay.start_tick
	_manager.start_race(replay.laps, replay.race_seed)
	while _manager.tick < replay.end_tick:
		_manager.step()
	assert_true(bool(replay.verify(_manager)["identical"]))


func test_elimination_key_carrier_loses_it_eliminated_cannot_take_and_first_alive_is_blocked() -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 4:
		slots.append(PlayerSlot.local_human(i, i + 1, Driver.new()))
	_race = Lab.build(self, slots, 23, Lab.ITEMS, Lab.CIRCUIT)
	_manager = _race.manager
	_key = _manager.race_key
	_manager.key_enabled = true
	_manager.elimination_enabled = true
	_manager.elimination_interval_ticks = Simulation.ticks(2.0)
	await wait_physics_frames(2)
	_manager.start_race(1)
	_manager.tick = _manager.go_tick
	_manager.phase = RaceManager.Phase.RACING
	_manager.progress.gates_passed.fill(1)
	for i: int in 4:
		_put(i, _race.track.path.frame_at(60.0 - float(i) * 10.0).translated_local(Vector3.UP))
	_manager.step()
	assert_eq(_manager.progress.standings, PackedInt32Array([0, 1, 2, 3]))
	_move_to_key(3)
	assert_eq(_key.carrier, 3)

	var first_elim_tick := _manager.go_tick + Simulation.ticks(2.0)
	while _manager.tick < first_elim_tick:
		_manager.step()
	assert_true(_manager.is_eliminated(3))
	assert_eq(_key.carrier, -1, "eliminated carrier loses the key")
	assert_eq(_key.return_at, _manager.tick + RaceKey.RETURN_TICKS,
			"lost key uses the end-of-lap return delay")
	_manager.tick += RaceKey.RETURN_TICKS
	_key.prepare(_manager)
	assert_true(_key.is_available())
	assert_eq(_key.position, _key.home)

	assert_false(_key.can_take(_manager, 3), "eliminated kart cannot take the key")
	_move_to_key(3)
	assert_eq(_key.carrier, -1)
	var alive_leader := _manager.elimination.first_alive(_manager.progress)
	assert_eq(_manager.progress.places[alive_leader], 1)
	assert_false(_key.can_take(_manager, alive_leader), "first alive kart cannot take the key")
	_move_to_key(alive_leader)
	assert_eq(_key.carrier, -1)
	_move_to_key(1)
	assert_eq(_key.carrier, 1, "an alive non-leader kart can take the key")


func test_elimination_with_key_replays_identically() -> void:
	_race = Lab.build(self, Lab.bots(4, Lab.HARD), 31)
	_manager = _race.manager
	_manager.key_enabled = true
	_manager.elimination_enabled = true
	_manager.elimination_interval_ticks = Simulation.ticks(5.0)
	await wait_physics_frames(2)
	_manager.start_race(1)
	var recorder := ReplayRecorder.new()
	recorder.begin(_manager)
	assert_true(_race.run(22.0))
	var first_hash := RaceReplay.state_fingerprint(_manager)
	var replay := recorder.build_replay()
	recorder.stop()
	assert_true(replay.key_enabled)
	assert_true(replay.elimination_enabled)
	_dispose()

	var loaded := RaceReplay.from_dict(JSON.parse_string(replay.to_json()) as Dictionary)
	assert_true(loaded.ok, loaded.error)
	if not loaded.ok:
		return
	var back := loaded.replay
	assert_true(back.key_enabled)
	assert_true(back.elimination_enabled)
	_race = Lab.build(self, back.build_slots(), back.race_seed, back.build_item_rules())
	_manager = _race.manager
	_manager.key_enabled = back.key_enabled
	_manager.elimination_enabled = back.elimination_enabled
	_manager.elimination_interval_ticks = back.elimination_interval_ticks
	await wait_physics_frames(2)
	_manager.tick = back.start_tick
	_manager.start_race(back.laps, back.race_seed)
	while _manager.tick < back.end_tick:
		_manager.step()
	var check := back.verify(_manager)
	assert_true(bool(check["identical"]))
	assert_eq(RaceReplay.state_fingerprint(_manager), first_hash)


func _run_bots() -> RaceReplay:
	_race = Lab.build(self, Lab.bots(8, Lab.HARD), 2)
	_manager = _race.manager
	_manager.key_enabled = true
	await wait_physics_frames(2)
	var uses := [0]
	_manager.race_key.used.connect(func(_slot: int) -> void: uses[0] += 1)
	_manager.start_race(1)
	var recorder := ReplayRecorder.new()
	recorder.begin(_manager)
	assert_true(_race.run(100.0))
	assert_gt(uses[0], 0, "the full race exercised the portal")
	var replay := recorder.build_replay()
	recorder.stop()
	return replay
