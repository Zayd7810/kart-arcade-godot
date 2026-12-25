extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const BASE: ItemDef = preload("res://items/objets/teleportation.tres")
const STRONG: ItemDef = preload("res://items/objets/teleportation_longue.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/impulsion.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const SHOT: ItemDef = preload("res://items/objets/projectile.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _driver := Driver.new()
var _jumps: Array[Transform3D] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(circuit: TrackDef = Lab.CIRCUIT, skill: BotSkill = null) -> void:
	_driver.input = KartInput.new()
	_jumps.clear()
	var player := PlayerSlot.local_human(0, 1, _driver) if skill == null else PlayerSlot.bot(0, skill)
	var slots: Array[PlayerSlot] = [player, PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new())]
	_race = Lab.build(self, slots, 31, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(2)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	manager.powers.kart_teleported.connect(_on_jump)
	_put(1, 10.0)


func _on_jump(index: int, _from: Transform3D, to: Transform3D, _color: Color) -> void:
	if index == 0:
		_jumps.append(to)


func _put(index: int, along: float, across: float = 0.0, route: int = 0,
		speed: float = 0.0, yaw: float = 0.0, lift: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along, route)
	var kart := _race.karts[index]
	var state := KartState.new()
	state.transform = Transform3D(frame.basis * Basis(Vector3.UP, yaw), frame.origin
			+ frame.basis.x * across + frame.basis.y * (kart.rest_height() + lift))
	state.velocity = -state.transform.basis.z * speed
	state.grounded = is_zero_approx(lift)
	kart.restore_state(state)
	var manager := _race.manager
	manager._positions[index] = state.transform.origin
	manager._track_distances[index] = fposmod(along, _race.track.path.total_length)
	manager._track_routes[index] = route


func _give(item: ItemDef = BASE) -> void:
	var manager := _race.manager
	manager.items.held[0] = item
	manager.items.uses_left[0] = 1
	manager.items.ready_ticks[0] = manager.tick


func _along() -> float:
	return _race.manager.track_distance(0)


func test_deck_and_versions_follow_the_normal_draw_and_sound() -> void:
	assert_true(DECK.is_valid())
	assert_same(DECK.boost, BASE)
	assert_same(BASE.strong_version, STRONG)
	assert_eq(BASE.family, ItemDef.Family.BOOST)
	assert_eq(STRONG.family, BASE.family)
	assert_eq(BASE.bot_moment, PowerDef.BotMoment.TELEPORT_AHEAD)
	assert_eq(STRONG.bot_moment, BASE.bot_moment)
	assert_false(Lab.ITEMS.items.has(BASE))
	assert_false(Lab.COMPETITION.decks.has(DECK))
	assert_eq(RaceAudio.power_sound(BASE), &"teleportation")
	assert_eq(RaceAudio.power_sound(STRONG), &"teleportation")
	var rules := ItemRules.new()
	rules.items = DECK.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(BASE.family, 0.0, 0.0, 1, 0.0, DECK), BASE)
	assert_same(rules.draw(BASE.family, 0.0, 0.0, 8, 10.0, DECK), STRONG)


func test_both_distances_on_the_straight() -> void:
	await _start()
	var manager := _race.manager
	for item: ItemDef in [BASE, STRONG]:
		_put(0, 26.0, -1.0, 0, 18.0, 0.1)
		var kart := _race.karts[0]
		var before := kart.capture_state()
		assert_true(manager.powers.can_fire(0, item))
		manager.powers.fire(0, item)
		var expected := 54.0 if item == BASE else 64.0
		assert_almost_eq(_along(), expected, 0.02)
		assert_almost_eq(kart.state.velocity, before.velocity, Vector3.ONE * 0.001)
		assert_almost_eq(kart.state.transform.basis.z, before.transform.basis.z, Vector3.ONE * 0.001)
		assert_almost_eq(kart.state.transform.origin.x, -1.0, 0.01)
		manager.step()
		manager.progress.gates_passed[0] = 0


func test_in_a_bend_distance_follows_the_road_and_rotates_heading_and_velocity() -> void:
	await _start()
	var manager := _race.manager
	var path := _race.track.path
	_put(0, 73.0, -2.0, 0, 18.0, 0.16)
	manager.progress.gates_passed[0] = 1
	var kart := _race.karts[0]
	var before := kart.capture_state()
	assert_true(manager.powers.can_fire(0, BASE))
	manager.powers.fire(0, BASE)
	assert_almost_eq(_along(), 101.0, 0.02)
	var old_frame := path.frame_at(73.0)
	var new_frame := path.frame_at(101.0)
	assert_almost_eq(new_frame.basis.transposed() * kart.state.velocity,
			old_frame.basis.transposed() * before.velocity, Vector3.ONE * 0.001)
	assert_almost_eq(new_frame.basis.transposed() * kart.state.transform.basis.z,
			old_frame.basis.transposed() * before.transform.basis.z, Vector3.ONE * 0.001)
	assert_almost_eq(path.lateral_offset(kart.state.transform.origin, _along()), -2.0, 0.02)
	assert_gt(kart.state.transform.basis.z.distance_to(before.transform.basis.z), 0.5)


func test_a_kart_at_the_landing_forces_a_safe_lateral_step() -> void:
	await _start()
	_put(0, 27.0)
	_put(1, 55.0)
	var manager := _race.manager
	manager.powers.fire(0, BASE)
	assert_almost_eq(_along(), 55.0, 0.02)
	var offset := _race.track.path.lateral_offset(_race.karts[0].state.transform.origin, _along())
	assert_almost_eq(absf(offset), 3.0, 0.02)
	var rival := _race.karts[1].state.transform.origin
	assert_gt(rival.distance_to(_race.karts[0].state.transform.origin), 2.5)


func test_the_chassis_is_brought_inside_the_edge() -> void:
	await _start()
	var half_road := _race.track.definition.road_width * 0.5
	_put(0, 26.0, half_road - 0.1)
	_race.manager.powers.fire(0, BASE)
	assert_almost_eq(_along(), 54.0, 0.02)
	var kart := _race.karts[0]
	assert_almost_eq(kart.state.transform.origin.x, half_road - kart.stats.chassis_size.x * 0.5
			- TeleportEffect.CLEARANCE, 0.02)


func test_a_placed_wall_or_obstacle_pushes_landing_just_after_first() -> void:
	await _start()
	var manager := _race.manager
	_put(0, 26.0)
	_put(1, 56.0)
	var brick := WALL.wall().duplicate() as WallEffect
	brick.width_share = 0.8
	var wall := manager.powers.add_wall(brick, WALL, 1)
	_put(1, 10.0)
	assert_almost_eq(wall.along, 54.0, 0.35)
	manager.powers.fire(0, BASE)
	assert_gt(_along(), 54.0, "finds safe spot just after the wall first")
	var hits := wall.hits_left
	manager.step()
	assert_eq(wall.hits_left, hits)


func test_the_ball_at_the_arrival_is_avoided() -> void:
	var circuit := Lab.CIRCUIT.duplicate() as TrackDef
	var obstacle := TrackObstacle.new()
	obstacle.distance = 54.0
	obstacle.ball_radius = 2.0
	circuit.obstacles = [obstacle]
	await _start(circuit)
	var manager := _race.manager
	manager.tick = obstacle.period_ticks()
	_put(0, 26.0)
	var ball := _race.track.ball_centre(0)
	assert_lt(ball.distance_to(_race.track.path.frame_at(54.0).origin), 1.5)
	manager.powers.fire(0, BASE)
	assert_gt(_along(), 26.0)
	assert_gt(_race.karts[0].state.transform.origin.distance_to(ball), 3.2)


func test_obstacle_overlapping_nominal_probes_after_then_falls_back_before() -> void:
	await _start()
	_put(0, 22.0)
	var block := StaticBody3D.new()
	block.collision_layer = PhysicsLayers.WORLD
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(14.0, 2.0, 21.0)
	collision.shape = shape
	block.add_child(collision)
	_race.world.add_child(block)
	block.global_position = _race.track.path.frame_at(45.0).origin + Vector3.UP
	await wait_physics_frames(2)
	_give()
	_driver.input.use_item = true
	_race.manager.step()
	assert_gt(_along(), 55.0, "skips past blocking obstacle to first safe spot just after")
	assert_null(_race.manager.items.held[0], "never refused")
	assert_eq(_jumps.size(), 1)

	# Block ALL spots from nominal (50m) through +120m -> falls back just before nominal (< 50m).
	_jumps.clear()
	_driver.input.use_item = false
	_race.manager.step()
	block.free()
	_put(0, 22.0)
	for along: int in range(55, 176, 10):
		var long_block := StaticBody3D.new()
		long_block.collision_layer = PhysicsLayers.WORLD
		var col2 := CollisionShape3D.new()
		var shape2 := BoxShape3D.new()
		shape2.size = Vector3(14.0, 2.0, 11.0)
		col2.shape = shape2
		long_block.add_child(col2)
		_race.world.add_child(long_block)
		long_block.global_transform = _race.track.path.frame_at(along).translated(Vector3.UP)
	await wait_physics_frames(2)
	_give()
	_driver.input.use_item = true
	_race.manager.step()
	assert_between(_along(), 24.0, 49.0, "falls back just before nominal when nothing is safe after")
	assert_null(_race.manager.items.held[0])
	assert_eq(_jumps.size(), 1)


func test_gates_are_booked_in_order_and_the_finish_line_counts_once() -> void:
	var circuit := Lab.CIRCUIT.duplicate() as TrackDef
	circuit.checkpoint_spacing = 12.0
	await _start(circuit)
	var manager := _race.manager
	var progress := manager.progress
	var gates := manager.checkpoints
	var line := gates.distances[0]
	_put(0, line - 5.0)
	_give()
	_driver.input.use_item = true
	watch_signals(manager)
	manager.step()
	assert_eq(progress.gates_passed[0], 2, "start and next gate")
	assert_eq(progress.laps_done(0), 0)
	assert_almost_eq(progress.race_distances[0], 23.0, 0.05)
	assert_signal_not_emitted(manager, "checkpoint_missed")
	assert_signal_not_emitted(manager, "kart_respawned")
	_driver.input.use_item = false
	manager.step()
	var count := gates.count()
	progress.gates_passed[0] = count - 1
	_put(0, gates.distances[count - 1] - 2.0)
	_give(STRONG)
	_driver.input.use_item = true
	manager.step()
	var passed := progress.gates_passed[0]
	assert_gt(passed, count + 1, "last gate, finish line and gates on the new lap")
	assert_eq(progress.laps_done(0), 1)
	assert_eq(progress.places[0], 1)
	assert_signal_emit_count(manager, "lap_completed", 1)
	manager.step()
	assert_eq(progress.gates_passed[0], passed)
	assert_signal_not_emitted(manager, "kart_respawned")
	assert_signal_emit_count(manager, "lap_completed", 1)


func test_the_final_crossing_finishes_the_kart_only_once() -> void:
	await _start()
	var manager := _race.manager
	var progress := manager.progress
	var count := manager.checkpoints.count()
	_put(0, manager.checkpoints.distances[0] - 3.0)
	progress.gates_passed[0] = count * 2
	_give()
	_driver.input.use_item = true
	watch_signals(manager)
	manager.step()
	assert_true(progress.has_finished(0))
	assert_eq(progress.laps_done(0), 2)
	assert_eq(progress.finish_order, PackedInt32Array([0]))
	assert_signal_emit_count(manager, "kart_finished", 1)
	manager.step()
	assert_signal_emit_count(manager, "kart_finished", 1)
	assert_eq(progress.gates_passed[0], count * 2 + 1)


func test_a_jump_finishes_before_a_driven_crossing_in_the_same_tick() -> void:
	await _start()
	var manager := _race.manager
	var progress := manager.progress
	var line := manager.checkpoints.distances[0]
	var before_finish := manager.checkpoints.count() * 2
	_put(0, line - 0.1, -3.0, 0, 16.0)
	_put(1, line - 12.0, 3.0)
	progress.gates_passed[0] = before_finish
	progress.gates_passed[1] = before_finish
	manager.powers.fire(1, BASE)
	manager.step()
	assert_true(progress.all_finished())
	assert_eq(progress.finish_order, PackedInt32Array([1, 0]))
	assert_eq(progress.standings, progress.finish_order)
	assert_lt(progress.finish_times[1], progress.finish_times[0])


func test_a_missed_gate_does_not_get_credited() -> void:
	await _start()
	var manager := _race.manager
	var missed := manager.checkpoints.distances[0]
	_put(0, missed + 1.0)
	_give()
	_driver.input.use_item = true
	manager.step()
	assert_eq(manager.progress.gates_passed[0], 0)
	assert_null(manager.items.held[0])
	assert_eq(_jumps.size(), 1)


func test_a_fork_is_followed_and_joins_land_safely_after() -> void:
	await _start(LIMITS)
	var manager := _race.manager
	manager.progress = null
	var path := _race.track.path
	var fork := LIMITS.branches[0]
	for route: int in [0, 1]:
		var from := fork.from + 55.0
		_put(0, from, 0.0, route)
		manager.powers.fire(0, BASE)
		assert_almost_eq(_along(), from + 28.0 / path.stretch_at(from, route), 0.05)
		manager.step()
		assert_eq(manager.track_route(0), route)
	# Landing right near a fork join never refuses and advances just after the join.
	_put(0, fork.from - 28.0)
	assert_true(manager.powers.can_fire(0, BASE), "never refused before fork join")
	manager.powers.fire(0, BASE)
	assert_gt(_along(), fork.from + TeleportEffect.JOIN_MARGIN - 0.5)


func test_airborne_kart_and_ramp_or_shortcut_never_refuse_and_land_safely() -> void:
	await _start()
	var manager := _race.manager
	var path := _race.track.path
	manager.progress = null
	var ramp := path.segment_range(2)
	var before_ramp := (ramp.x + ramp.y) * 0.5 - 28.0
	_put(0, before_ramp)
	assert_true(manager.powers.can_fire(0, BASE), "never refused before ramp")
	manager.powers.fire(0, BASE)
	assert_gt(_along(), (ramp.x + ramp.y) * 0.5 + TeleportEffect.RAMP_MARGIN * 0.5)

	# Mid-air with downward velocity -> lands safely on track without downward carry-over.
	_put(0, 26.0, 0.0, 0, 12.0, 0.0, 3.0)
	var kart := _race.karts[0]
	var state := kart.capture_state()
	state.velocity.y = -8.0
	kart.restore_state(state)
	assert_true(manager.powers.can_fire(0, BASE), "usable mid-air")
	manager.powers.fire(0, BASE)
	assert_almost_eq(_along(), 54.0, 0.05)
	assert_gte(kart.state.velocity.y, -0.01)

	# Near shortcut entrance -> lands safely after entrance.
	_put(0, Lab.CIRCUIT.shortcut_from - 28.0)
	assert_true(manager.powers.can_fire(0, BASE))
	manager.powers.fire(0, BASE)
	assert_gt(_along(), Lab.CIRCUIT.shortcut_from + TeleportEffect.JOIN_MARGIN - 0.5)


func test_bots_jump_on_a_straight_or_to_escape_a_shot_on_a_bend() -> void:
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	await _start(Lab.CIRCUIT, skill)
	var manager := _race.manager
	var bot := manager.slots[0].input_source as BotInputSource
	_put(0, 26.0, 0.0, 0, 16.0)
	bot.begin(manager, 0)
	_give()
	for i: int in 12:
		manager.step()
	assert_eq(_jumps.size(), 1, "used on the straight")
	_put(0, 77.0, 0.0, 0, 16.0)
	_put(1, 65.0, 0.0, 0, 12.0)
	manager.progress.gates_passed[0] = 1
	bot.begin(manager, 0)
	_give()
	manager.step()
	assert_eq(_jumps.size(), 1, "holds it on a bend")
	manager.powers.fire(1, SHOT)
	for i: int in 16:
		manager.step()
	assert_eq(_jumps.size(), 2, "uses it when a shot approaches from behind")
	assert_false(_race.karts[0].is_spinning())


func test_the_view_shows_distinct_departure_and_arrival_pulses() -> void:
	await _start()
	var view := TeleportView.new()
	_race.world.add_child(view)
	_race.manager.powers.kart_teleported.connect(view.show_jump)
	_put(0, 26.0)
	_race.manager.powers.fire(0, BASE)
	assert_eq(view.get_child_count(), 2)
	if view.get_child_count() == 2:
		var start := view.get_child(0) as MeshInstance3D
		var arrival := view.get_child(1) as MeshInstance3D
		assert_almost_eq(start.global_position.distance_to(arrival.global_position), 28.0, 0.02)
		assert_gt(start.scale.x, arrival.scale.x)


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = DECK.items()
	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots.size():
		slots[i].deck = DECK
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	# This seed gives actual teleports with the new drift entry.
	var race := Lab.build(self, slots, 32, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(2)
	var jumps: Array[Transform3D] = []
	manager.powers.kart_teleported.connect(
			func(_i: int, _from: Transform3D, to: Transform3D, _color: Color) -> void: jumps.append(to))
	var inputs: Array = [[], [], [], [], [], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(125.0):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
			manager.progress.race_distances, manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			(inputs[i] as Array).append(manager.get_input(i).copy())
			data.append(race.karts[i].state.to_array())
		for hazard: RacePowers.Hazard in manager.powers.hazards:
			data.append([hazard.id, hazard.position, hazard.end_tick])
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "jumps": jumps, "finished": finished}


func test_a_full_race_with_teleportation_is_identical_with_the_same_seed_and_replayed() -> void:
	var first: Dictionary = await _record()
	var jumps: Array = first["jumps"]
	gut.p("Téléportations en course : %d" % jumps.size())
	assert_gt(jumps.size(), 0)
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["jumps"], jumps, "same jumps with the same seed")
	assert_eq(replay["jumps"], jumps, "same jumps with recorded inputs")
	assert_eq(again["hash"], first["hash"], "same race with the same seed")
	assert_eq(replay["hash"], first["hash"], "same race with recorded inputs")
