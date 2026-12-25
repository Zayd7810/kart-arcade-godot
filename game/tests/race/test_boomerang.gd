extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const ITEM: ItemDef = preload("res://items/objets/boomerang.tres")
const LONG: ItemDef = preload("res://items/objets/boomerang_long.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/trajectoires.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const GUARD: PowerDef = preload("res://items/objets/bouclier.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")

var _race: Lab.Race
var _hits: Array[Vector2i] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_hits.clear()


func _start(circuit: TrackDef = Lab.CIRCUIT, skill: BotSkill = null) -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 4:
		slots.append(PlayerSlot.local_human(i, i + 1, InputSource.new()))
	if skill != null:
		slots[0] = PlayerSlot.bot(0, skill)
	_race = Lab.build(self, slots, 31, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	if skill != null:
		slots[0].input_source.begin(manager, 0)
	for i: int in 4:
		_put(i, 205.0 + 10.0 * i)
	manager.step()
	manager.powers.kart_hit.connect(func(victim: int, owner: int) -> void: _hits.append(Vector2i(victim, owner)))


func _put(index: int, along: float, offset: float = 0.0, speed: float = 0.0, route: int = 0) -> void:
	var frame := _race.track.path.frame_at(along, route)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + frame.basis.y * kart.rest_height()))
	var state := kart.capture_state()
	state.velocity = -frame.basis.z * speed
	kart.restore_state(state)
	_race.manager._track_distances[index] = along
	_race.manager._track_routes[index] = route


func _shot(along: float, offset: float = 0.0, item: ItemDef = ITEM, route: int = 0,
		owner: int = -1) -> RacePowers.Hazard:
	var frame := _race.track.path.frame_at(along, route)
	var spot := frame.origin + frame.basis.x * offset
	return _race.manager.powers.add_hazard(item.hazard(), item, owner, spot, -frame.basis.z)


## Only the referee's effects move in the geometry checks. The bot and replay
## tests below run the normal course ticks.
func _advance(ticks: int) -> void:
	var manager := _race.manager
	for i: int in ticks:
		manager.powers.update()
		manager.tick += 1


func test_versions_are_attack_cards_in_the_optional_deck_and_sound_comes_from_the_brick() -> void:
	assert_true(DECK.is_valid())
	assert_eq(DECK.items().size(), 4)
	assert_same(DECK.free, ITEM)
	assert_same(ITEM.strong_version, LONG)
	assert_eq(ITEM.family, ItemDef.Family.ATTACK)
	assert_eq(LONG.family, ItemDef.Family.ATTACK)
	assert_eq(ITEM.bot_moment, PowerDef.BotMoment.BOOMERANG_TARGET)
	assert_eq(LONG.bot_moment, ITEM.bot_moment)
	assert_eq(RaceAudio.power_sound(ITEM), &"objet_lance")
	assert_eq(RaceAudio.power_sound(LONG), &"objet_lance")
	for rules: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_false(rules.items.has(ITEM))
		assert_false(rules.items.has(LONG))
		assert_false(rules.decks.has(DECK))
	var rules := ItemRules.new()
	rules.items = [ITEM]
	rules.strong_chance = 1.0
	assert_same(rules.draw(ITEM.family, 0.0, 0.0, 1, 10.0), ITEM)
	assert_same(rules.draw(ITEM.family, 0.0, 0.0, 8, 10.0), LONG)


func test_both_versions_slow_down_turn_and_home_back_to_the_moving_launcher() -> void:
	await _start()
	var powers := _race.manager.powers
	for item: ItemDef in [ITEM, LONG]:
		_put(0, 21.0, 0.0)
		var shot := _shot(21.0, -2.0, item, 0, 0)
		assert_not_null(shot)
		if shot == null:
			continue
		var long_range := item == LONG
		var outbound_ticks := 84 if long_range else 60
		_advance(1)
		assert_gt(shot.along - 21.0, 1.0)
		_advance(outbound_ticks - 2)
		var before := shot.along
		_advance(1)
		var turn_at := shot.along
		assert_almost_eq(turn_at - 21.0, 44.8 if long_range else 32.0, 0.15)
		assert_lt(turn_at - before, 0.02)
		assert_false(shot.returning)
		# Move the launcher ahead and laterally so return homing has to follow current pos.
		_put(0, 36.0, 2.5)
		_advance(1)
		assert_true(shot.returning)
		assert_eq(shot.direction, -1.0)
		while powers.hazards.has(shot) and _race.manager.tick <= shot.end_tick + 1:
			_advance(1)
		assert_false(powers.hazards.has(shot), "disappears when joining the launcher")
		var owner_pos := _race.karts[0].state.transform.origin
		assert_lt(shot.position.distance_to(owner_pos), 3.0)
		assert_false(_race.karts[0].is_spinning())


func test_a_shorter_lifetime_ends_it_even_on_open_road() -> void:
	await _start()
	var shot := _shot(24.0)
	assert_not_null(shot)
	if shot == null:
		return
	shot.end_tick = shot.born_tick + 15
	_advance(15)
	assert_true(_race.manager.powers.hazards.has(shot))
	_advance(1)
	assert_false(_race.manager.powers.hazards.has(shot))
	assert_false(shot.returning)


func test_pierces_multiple_karts_once_per_pass_and_stops_at_launcher() -> void:
	await _start()
	var manager := _race.manager
	var powers := manager.powers
	_put(0, 23.0)
	_put(1, 35.0)
	_put(2, 47.0)
	_put(3, 17.0)
	manager.step() # Settle the launcher's wheels.
	assert_true(powers.can_fire(0, ITEM))
	powers.fire(0, ITEM)
	assert_eq(powers.hazards.size(), 1)
	_advance(60)
	assert_eq(_hits, [Vector2i(1, 0), Vector2i(2, 0)] as Array[Vector2i],
			"outbound pierces all karts ahead (max once each)")
	_advance(60)
	assert_eq(_hits, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 0), Vector2i(1, 0)] as Array[Vector2i],
			"return hits each kart once more and stops at launcher without hitting behind")
	assert_false(_race.karts[0].is_spinning())
	assert_false(_race.karts[3].is_spinning())
	assert_true(powers.hazards.is_empty())


func test_guardian_stops_one_pass_without_redirecting_it_or_preventing_the_return_hit() -> void:
	await _start()
	var manager := _race.manager
	var powers := manager.powers
	_put(0, 23.0)
	_put(1, 35.0)
	_put(2, 31.0, 3.0)
	manager.step()
	powers.fire(1, GUARD)
	powers.fire(0, ITEM)
	_advance(60)
	assert_true(_hits.is_empty())
	assert_false(powers.is_protected(1))
	_put(1, 35.0, 4.0)
	_put(2, 31.0)
	_advance(55)
	assert_eq(_hits, [Vector2i(2, 0)] as Array[Vector2i])


func test_ramp_and_placed_wall_stop_the_shot_without_a_bounce_on_either_pass() -> void:
	await _start()
	var powers := _race.manager.powers
	var ramp := _shot(165.0)
	assert_not_null(ramp)
	_advance(20)
	assert_false(powers.hazards.has(ramp))
	if ramp != null:
		assert_lt(ramp.along, 169.0)
	var back := _shot(25.0)
	assert_not_null(back)
	_advance(62)
	_put(3, 39.0)
	var wall := powers.add_wall(WALL.wall(), WALL, 3)
	assert_not_null(wall)
	_put(3, 205.0)
	_advance(30)
	assert_false(powers.hazards.has(back))
	if wall != null and back != null:
		assert_eq(wall.hits_left, 2)
		assert_gt(back.along, wall.along)


func test_fork_clearance_and_steep_pieces_use_the_same_safety_checks_as_ricochet() -> void:
	await _start(LIMITS)
	var path := _race.track.path
	var powers := _race.manager.powers
	var start := path.branch_starts[0]
	assert_null(_shot(start + 5.0))
	var approaching := _shot(start - 14.0)
	assert_not_null(approaching)
	var branch := lerpf(start, path.branch_ends[0], 0.5)
	var on_branch := _shot(branch, 0.0, ITEM, 1)
	assert_not_null(on_branch)
	_advance(8)
	assert_false(powers.hazards.has(approaching))
	assert_true(powers.hazards.has(on_branch))
	if on_branch != null:
		assert_eq(on_branch.route, 1)
		assert_lt(on_branch.position.distance_to(path.frame_at(on_branch.along, 1).origin), 0.8)
	var steep := (path.segment_range(25).x + path.segment_range(25).y) * 0.5
	assert_null(_shot(steep))


func test_bridge_and_two_way_road_keep_their_level_and_lane() -> void:
	await _start(LIMITS)
	var path := _race.track.path
	var bridge := (path.segment_range(15).x + path.segment_range(15).y) * 0.5
	var retrace := path.segment_range(32).x + 18.0
	assert_true(path.is_bridge(path.segment_at(bridge)))
	assert_true(path.is_retrace(path.segment_at(retrace)))
	var upper := _shot(bridge, 2.0)
	var lower := _shot(path.segment_range(1).x + 6.0)
	_put(3, retrace, 0.8)
	var retraced := _shot(retrace, 0.8, ITEM, 0, 3)
	assert_not_null(upper)
	assert_not_null(lower)
	assert_not_null(retraced)
	if upper == null or lower == null or retraced == null:
		return
	_advance(8)
	for shot: RacePowers.Hazard in [upper, lower, retraced]:
		assert_true(_race.manager.powers.hazards.has(shot))
		var frame := path.frame_at(shot.along, shot.route)
		assert_almost_eq((shot.position - frame.origin).dot(frame.basis.y), shot.effect.radius, 0.01)
	assert_gt(upper.position.y, lower.position.y + 2.0)
	assert_almost_eq(retraced.offset, 0.8, 0.01)
	assert_gt(retraced.along, retrace)


func test_boomerang_has_turning_wings() -> void:
	await _start()
	var shot := _shot(25.0)
	assert_not_null(shot)
	var view := HazardsView.new()
	view.race_manager = _race.manager
	_race.world.add_child(view)
	view._show_hazards(_race.manager.powers)
	assert_eq(view.get_child_count(), 1)
	if view.get_child_count() != 1:
		return
	var mesh := view.get_child(0) as MeshInstance3D
	assert_eq(mesh.get_child_count(), 2)
	var before := mesh.basis
	_advance(5)
	view._show_hazards(_race.manager.powers)
	assert_false(mesh.basis.is_equal_approx(before))


func test_bot_spends_the_item_for_a_kart_ahead_or_just_behind() -> void:
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	for gap: float in [10.0, -5.0]:
		await _start(Lab.CIRCUIT, skill)
		var manager := _race.manager
		var bot := manager.slots[0].input_source as BotInputSource
		_put(0, 31.0, 0.0, 12.0)
		_put(1, 31.0 + gap, 5.0, 12.0)
		manager.step()
		assert_false(bot._moment_has_come(ITEM), "target outside the lane")
		manager.items.held[0] = ITEM
		manager.items.uses_left[0] = 1
		manager.items.ready_ticks[0] = manager.tick
		var uses: Array[int] = []
		manager.items.item_used.connect(func(index: int, item: ItemDef) -> void:
			if item == ITEM:
				uses.append(index))
		for i: int in 75:
			var along := manager.track_distance(0)
			var offset := _race.track.path.lateral_offset(_race.karts[0].state.transform.origin, along, 0)
			_put(1, along + gap, offset, _race.karts[0].get_forward_speed())
			manager.step()
		assert_eq(uses, [0] as Array[int], "gap %.1f m" % gap)
		_race.dispose()
		_race = null


func _under_fire(awareness: float) -> bool:
	_hits.clear()
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	skill.trap_awareness = awareness
	await _start(Lab.CIRCUIT, skill)
	_put(0, 205.0)
	var shot := _shot(29.0, -1.7)
	assert_not_null(shot)
	_advance(63)
	assert_true(shot != null and shot.returning)
	assert_true(_hits.is_empty())
	_put(0, 22.0, 0.0, 16.0)
	for i: int in 47:
		_race.manager.step()
	var hit := _hits.has(Vector2i(0, -1))
	_race.dispose()
	_race = null
	return hit


func test_bot_steers_around_the_return_it_noticed() -> void:
	assert_true(await _under_fire(0.0), "unaware bot is hit")
	assert_false(await _under_fire(1.0), "aware bot takes a different line")


func _record(replay: Array = []) -> Dictionary:
	var slots := Lab.bots(8, Lab.MEDIUM)
	var inputs: Array = []
	for i: int in slots.size():
		slots[i].deck = DECK
		inputs.append([])
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var rules := ItemRules.new()
	rules.items = [ITEM, DECK.defence, DECK.boost]
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(2)
	var uses: Array[int] = []
	manager.items.item_used.connect(func(index: int, item: ItemDef) -> void:
		if item == ITEM or item == LONG:
			uses.append(index))
	var returns := 0
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(125.0):
		manager.step()
		var tick_data: Array = [manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			(inputs[i] as Array).append(manager.get_input(i).copy())
			tick_data.append(race.karts[i].state.to_array())
			var held := manager.items.held[i]
			tick_data.append(held.display_name if held != null else "")
		for shot: RacePowers.Hazard in manager.powers.hazards:
			if shot.returning and shot.previous != shot.position:
				returns += 1
			tick_data.append([shot.id, shot.position, shot.along, shot.offset, shot.route, shot.heading,
					shot.returning, Array(shot.pass_hits), shot.end_tick, shot.owner])
		for wall: RacePowers.Wall in manager.powers.walls:
			tick_data.append([wall.id, wall.hits_left, wall.along, wall.route])
		hashes.update(var_to_bytes(tick_data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "uses": uses.size(), "returns": returns, "finished": finished}


func test_full_race_with_boomerang_is_identical_with_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	assert_true(first["finished"])
	assert_gt(int(first["uses"]), 0, "the bots really throw boomerangs")
	assert_gt(int(first["returns"]), 0, "boomerangs really come back")
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["hash"], first["hash"], "same seed")
	assert_eq(replay["hash"], first["hash"], "recorded inputs")
