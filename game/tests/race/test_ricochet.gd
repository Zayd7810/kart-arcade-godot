extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const ITEM: ItemDef = preload("res://items/objets/ricochet.tres")
const TRIPLE: ItemDef = preload("res://items/objets/ricochet_triple.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/trajectoires.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(circuit: TrackDef = Lab.CIRCUIT, skill: BotSkill = null) -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, InputSource.new()),
			PlayerSlot.local_human(1, 2, InputSource.new())]
	if skill != null:
		slots[0] = PlayerSlot.bot(0, skill)
	_race = Lab.build(self, slots, 31, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	_put(0, 200.0)
	_put(1, 300.0)
	if skill != null:
		slots[0].input_source.begin(manager, 0)
	manager.step()


func _put(index: int, along: float, offset: float = 0.0, speed: float = 0.0, route: int = 0) -> void:
	var frame := _race.track.path.frame_at(along, route)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + frame.basis.y * kart.rest_height()))
	var state := kart.capture_state()
	state.velocity = -frame.basis.z * speed
	kart.restore_state(state)
	_race.manager._track_distances[index] = along
	_race.manager._track_routes[index] = route


func _shot(along: float, offset: float, angle: float = 0.0, owner: int = -1, route: int = 0) -> RacePowers.Hazard:
	var frame := _race.track.path.frame_at(along, route)
	var spot := frame.origin + frame.basis.x * offset
	var heading := (-frame.basis.z).rotated(frame.basis.y, deg_to_rad(angle))
	return _race.manager.powers.add_hazard(ITEM.hazard(), ITEM, owner, spot, heading)


func _steps(count: int) -> void:
	for step: int in count:
		_race.manager.step()


func test_both_versions_are_attack_items_and_the_leader_gets_the_base() -> void:
	var deck := _ricochet_deck()
	assert_true(deck.is_valid())
	assert_same(ITEM.strong_version, TRIPLE)
	assert_eq(ITEM.family, ItemDef.Family.ATTACK)
	assert_eq(ITEM.bot_moment, PowerDef.BotMoment.RICOCHET_TARGET)
	assert_false(Lab.ITEMS.items.has(ITEM))
	assert_false(Lab.COMPETITION.items.has(ITEM))
	assert_false(Lab.ITEMS.decks.has(DECK))
	assert_false(Lab.COMPETITION.decks.has(DECK))
	var rules := ItemRules.new()
	rules.items = deck.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(ITEM.family, 0.0, 0.0, 1, 10.0, deck), ITEM)
	assert_same(rules.draw(ITEM.family, 0.0, 0.0, 8, 10.0, deck), TRIPLE)


func _ricochet_deck() -> ItemDeck:
	var deck := DECK.duplicate() as ItemDeck
	deck.attack = ITEM
	return deck


func test_reflection_angle_is_preserved_on_a_straight_and_in_a_turn() -> void:
	await _start()
	for along: float in [25.0, 88.0]:
		var powers := _race.manager.powers
		var shot := _shot(along, -10.9, 40.0)
		assert_not_null(shot)
		if shot == null:
			continue
		var before := shot.heading
		var budget := shot.bounces_left
		for step: int in 8:
			_steps(1)
			if shot.bounces_left < budget:
				break
		assert_eq(shot.bounces_left, budget - 1, "one bounce at %.0f m" % along)
		var frame := _race.track.path.frame_at(shot.along, shot.route)
		assert_almost_eq(shot.heading.dot(frame.basis.x), -before.dot(frame.basis.x), 0.002)
		assert_almost_eq(shot.heading.dot(-frame.basis.z), before.dot(-frame.basis.z), 0.002)
		assert_gt(shot.heading.dot(frame.basis.x), 0.0)
		assert_true(powers.hazards.has(shot))
		powers.hazards.clear()


func test_straight_borders_use_exactly_two_bounces_and_lifetime_is_limited() -> void:
	var track := Lab.CIRCUIT.duplicate_deep() as TrackDef
	track.segments[0].grass_side = TrackSegment.GrassSide.NONE
	track.shoulder_width = 0.0
	await _start(track)
	var powers := _race.manager.powers
	var bounces: Array[float] = []
	powers.hazard_bounced.connect(func(shot: RacePowers.Hazard) -> void: bounces.append(shot.offset))
	var shot := _shot(22.0, -4.0, 80.0)
	assert_not_null(shot)
	_steps(110)
	assert_eq(bounces.size(), 2)
	if bounces.size() == 2:
		assert_lt(bounces[0], -6.0)
		assert_gt(bounces[1], 6.0)
	assert_false(powers.hazards.has(shot), "third contact ends it")
	shot = _shot(11.0, 0.0)
	assert_not_null(shot)
	if shot == null:
		return
	shot.end_tick = _race.manager.tick + 20
	_steps(19)
	assert_true(powers.hazards.has(shot))
	_steps(2)
	assert_false(powers.hazards.has(shot), "lifetime ends a shot on its way")


func test_a_placed_wall_reflects_the_shot_and_the_reflected_shot_hits_a_kart() -> void:
	await _start()
	var powers := _race.manager.powers
	_put(1, 53.0)
	var wall := powers.add_wall(WALL.wall(), WALL, 1)
	assert_not_null(wall)
	if wall == null:
		return
	_put(1, 20.0)
	var shot := _shot(31.0, 0.0)
	assert_not_null(shot)
	if shot == null:
		return
	var hits: Array[int] = []
	powers.kart_hit.connect(func(victim: int, _owner: int) -> void: hits.append(victim))
	_steps(35)
	assert_eq(wall.hits_left, 2)
	assert_eq(shot.direction, -1.0)
	assert_lt(shot.along, wall.along)
	assert_eq(shot.bounces_left, 1)
	assert_true(hits.is_empty())
	_steps(48)
	assert_eq(hits, [1] as Array[int])
	assert_true(_race.karts[1].is_spinning())
	assert_false(powers.hazards.has(shot))


func test_a_rolling_ricochet_and_a_trap_annihilate_each_other() -> void:
	await _start()
	var powers := _race.manager.powers
	var frame := _race.track.path.frame_at(35.0)
	assert_not_null(powers.add_hazard(TRAP.hazard(), TRAP, 1, frame.origin, -frame.basis.z))
	assert_not_null(_shot(20.0, 0.0))
	_steps(30)
	assert_true(powers.hazards.is_empty())


func test_open_edge_and_ramp_end_the_shot_without_a_fake_bounce() -> void:
	await _start()
	var powers := _race.manager.powers
	var edge := _shot(22.0, 5.5, -40.0)
	var ramp := _shot(165.0, 0.0)
	assert_not_null(edge)
	assert_not_null(ramp)
	_steps(44)
	assert_true(powers.hazards.is_empty())
	if edge != null and ramp != null:
		assert_eq(edge.bounces_left, 2)
		assert_eq(ramp.bounces_left, 2)
		assert_lt(edge.offset, 7.0)
		assert_lt(ramp.along, 169.0, "shot does not cross the ramp")


func test_bridge_and_retrace_keep_their_own_level_and_direction() -> void:
	await _start(LIMITS)
	var path := _race.track.path
	var bridge := (path.segment_range(15).x + path.segment_range(15).y) * 0.5
	var retrace := path.segment_range(32).x + 18.0
	assert_true(path.is_bridge(path.segment_at(bridge)))
	assert_true(path.is_retrace(path.segment_at(retrace)))
	var powers := _race.manager.powers
	_put(0, retrace)
	var upper := _shot(bridge, -10.9, 40.0)
	var lower := _shot(path.segment_range(1).x + 6.0, 0.0)
	var reverse := _shot(retrace, 0.0, 0.0, 0)
	assert_not_null(upper)
	assert_not_null(lower)
	assert_not_null(reverse)
	if upper == null or lower == null or reverse == null:
		return
	var upper_y := upper.position.y
	var lower_y := lower.position.y
	_steps(8)
	assert_true(powers.hazards.has(upper))
	assert_true(powers.hazards.has(lower))
	assert_true(powers.hazards.has(reverse))
	assert_almost_eq(upper.position.y, upper_y, 0.2)
	assert_almost_eq(lower.position.y, lower_y, 0.2)
	assert_eq(upper.bounces_left, 1)
	assert_gt(reverse.along, retrace + 3.0)
	assert_eq(reverse.direction, 1.0, "forward on the return ribbon")


func test_branch_shot_stays_on_its_lane_and_guarded_sections_stop_it() -> void:
	await _start(LIMITS)
	var path := _race.track.path
	var powers := _race.manager.powers
	var start := path.branch_starts[0]
	var along := lerpf(start, path.branch_ends[0], 0.5)
	_put(0, along, 0.0, 0.0, 1)
	var shot := _shot(along, 0.0, 0.0, 0, 1)
	assert_not_null(shot)
	if shot != null:
		_steps(5)
		assert_true(powers.hazards.has(shot))
		assert_eq(shot.route, 1)
		assert_gt(shot.along, along)
		assert_lt(shot.position.distance_to(path.frame_at(shot.along, 1).origin), 0.8)
	var approaching := _shot(start - 14.0, 0.0)
	assert_not_null(approaching)
	if approaching != null:
		_steps(10)
		assert_false(powers.hazards.has(approaching), "an active shot ends before the two lanes overlap")
		assert_eq(approaching.route, 0)
		assert_eq(approaching.bounces_left, 2)
	assert_null(_shot(start + 5.0, 0.0), "the two lanes overlap at the fork")
	var steep := (path.segment_range(25).x + path.segment_range(25).y) * 0.5
	assert_lt(path.frame_at(steep).basis.y.y, RicochetEffect.MIN_UP)
	assert_null(_shot(steep, 0.0), "the shot cannot settle on a very steep road")


func test_air_launch_drops_onto_road_below_and_reaches_around_150_metres() -> void:
	await _start()
	var powers := _race.manager.powers
	_put(0, 20.0, 0.0, 15.0)
	var kart := _race.karts[0]
	var air := kart.capture_state()
	air.transform.origin.y += 2.2
	air.grounded = false
	kart.restore_state(air)
	assert_true(powers.can_fire(0, ITEM), "never refused in mid-air")
	powers.fire(0, ITEM)
	assert_eq(powers.hazards.size(), 1, "launches from mid-air onto track below")
	if powers.hazards.is_empty():
		return
	var shot := powers.hazards[0]
	assert_almost_eq(shot.effect.speed * shot.effect.lifetime, 152.0, 0.5)
	_steps(206)
	assert_true(powers.hazards.has(shot), "lives ~3.5 s / ~152 m")
	_steps(5)
	assert_false(powers.hazards.has(shot))


func test_triple_fires_three_visible_balls_at_once_and_keeps_them_separate() -> void:
	await _start()
	_put(0, 31.0)
	_steps(1)
	var powers := _race.manager.powers
	powers.fire(0, TRIPLE)
	assert_eq(powers.hazards.size(), 3)
	if powers.hazards.size() != 3:
		return
	var aim := -_race.karts[0].state.transform.basis.z
	for i: int in 3:
		assert_almost_eq(aim.angle_to(powers.hazards[i].heading), deg_to_rad(20.0) if i != 1 else 0.0, 0.005)
	var view := HazardsView.new()
	view.race_manager = _race.manager
	_race.world.add_child(view)
	view._show_hazards(powers)
	assert_eq(view.get_child_count(), 3)
	for child: Node in view.get_children():
		assert_true((child as MeshInstance3D).mesh is SphereMesh)
	_steps(10)
	assert_eq(powers.hazards.size(), 3, "the three shots belong to the same kart")
	assert_gt(absf(powers.hazards[0].offset - powers.hazards[2].offset), 3.0)


func test_bot_targets_an_unaligned_kart_only_when_a_wall_is_near() -> void:
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	await _start(Lab.CIRCUIT, skill)
	var manager := _race.manager
	var bot := manager.slots[0].input_source as BotInputSource
	_put(0, 30.0, 4.0)
	_put(1, 48.0, 2.0)
	_steps(1)
	assert_false(bot._moment_has_come(ITEM), "the only wall is across the road")
	_put(0, 30.0, -4.0)
	_put(1, 48.0, 3.0)
	_steps(1)
	assert_true(bot._moment_has_come(ITEM), "seven metres across from the target")
	manager.items.held[0] = ITEM
	manager.items.uses_left[0] = 1
	manager.items.ready_ticks[0] = manager.tick
	var uses: Array[int] = []
	manager.items.item_used.connect(func(index: int, item: ItemDef) -> void:
		if item == ITEM:
			uses.append(index))
	_steps(75)
	assert_eq(uses, [0] as Array[int])


func _under_fire(aware: float) -> bool:
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	skill.trap_awareness = aware
	await _start(Lab.CIRCUIT, skill)
	_put(0, 22.0, 0.0, 16.0)
	_put(1, 280.0)
	var shot := _shot(60.0, -1.7, 180.0)
	assert_not_null(shot)
	_steps(55)
	var hit := _race.karts[0].is_spinning()
	_race.dispose()
	_race = null
	return hit


func test_bot_steers_around_a_rolling_ricochet_it_noticed() -> void:
	assert_true(await _under_fire(0.0), "a bot which did not see it is hit")
	assert_false(await _under_fire(1.0), "same shot, avoided by steering")


func _record(replay: Array = []) -> Dictionary:
	var slots := Lab.bots(8, Lab.MEDIUM)
	var deck := _ricochet_deck()
	var inputs: Array = []
	for i: int in slots.size():
		slots[i].deck = deck
		inputs.append([])
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var rules := ItemRules.new()
	rules.items = deck.items()
	# A short gap still brings out the three-shot version, exercising rebounds in the replay.
	rules.strong_chance = 1.0
	rules.strong_full_gap = 0.5
	var race := Lab.build(self, slots, 4, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(2)
	var counts := [0, 0]
	manager.items.item_used.connect(func(_index: int, item: ItemDef) -> void:
		if item == ITEM or item == TRIPLE:
			counts[0] += 1)
	manager.powers.hazard_bounced.connect(func(_hazard: RacePowers.Hazard) -> void: counts[1] += 1)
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
		for hazard: RacePowers.Hazard in manager.powers.hazards:
			tick_data.append([hazard.id, hazard.position, hazard.along, hazard.offset, hazard.route,
					hazard.heading, hazard.bounces_left, hazard.end_tick, hazard.owner])
		for wall: RacePowers.Wall in manager.powers.walls:
			tick_data.append([wall.id, wall.hits_left, wall.along, wall.route])
		hashes.update(var_to_bytes(tick_data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "counts": counts, "finished": finished}


func test_full_race_with_ricochet_is_identical_with_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	gut.p("Appuis Ricochet et rebonds : %s" % str(first["counts"]))
	assert_true(first["finished"])
	assert_gt(int(first["counts"][0]), 0, "Ricochet actually used")
	assert_gt(int(first["counts"][1]), 0, "actual ricochets in the race")
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["hash"], first["hash"], "same seed")
	assert_eq(replay["hash"], first["hash"], "recorded inputs")
