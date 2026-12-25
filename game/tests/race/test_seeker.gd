extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const ITEM: ItemDef = preload("res://items/objets/chercheur.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/trajectoires.tres")
const DASH: ItemDef = preload("res://items/objets/dash.tres")
const SPRING: ItemDef = preload("res://items/objets/ressort.tres")
const GUARD: PowerDef = preload("res://abilities/ultis/gardien.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SOIN: ItemDef = preload("res://items/objets/soin.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _driver: Driver
var _hits: Array[Vector2i] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_hits.clear()


func _start(circuit: TrackDef = Lab.CIRCUIT, bot_index: int = -1, awareness: float = 1.0) -> void:
	_driver = Driver.new()
	var slots: Array[PlayerSlot] = []
	for i: int in 4:
		slots.append(PlayerSlot.local_human(i, i + 1, _driver if i == 1 else InputSource.new()))
	if bot_index >= 0:
		var skill := BotSkill.new()
		skill.line_wander = 0.0
		skill.trap_awareness = awareness
		slots[bot_index] = PlayerSlot.bot(bot_index, skill)
	_race = Lab.build(self, slots, 31, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	manager.progress = Lab.FixedStandings.new(manager.checkpoints, 1, slots.size(), 0)
	manager.progress.places = PackedInt32Array([2, 1, 3, 4])
	for i: int in slots.size():
		_put(i, 205.0 + 10.0 * i)
	if bot_index >= 0:
		slots[bot_index].input_source.begin(manager, bot_index)
	manager.step()
	manager.powers.kart_hit.connect(func(victim: int, owner: int) -> void: _hits.append(Vector2i(victim, owner)))


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0, route: int = 0,
		lift: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along, route)
	var kart := _race.karts[index]
	var origin := frame.origin + frame.basis.x * across + frame.basis.y * (kart.rest_height() + lift)
	kart.place(Transform3D(frame.basis, origin))
	var state := kart.capture_state()
	state.velocity = -frame.basis.z * speed
	kart.restore_state(state)
	_race.manager._track_distances[index] = along
	_race.manager._track_routes[index] = route


func _launch(item: ItemDef = ITEM) -> RacePowers.Hazard:
	var powers := _race.manager.powers
	assert_true(powers.can_fire(0, item))
	powers.fire(0, item)
	assert_eq(powers.hazards.size(), 1)
	return powers.hazards[0] if powers.hazards.size() == 1 else null


func _step(ticks: int) -> void:
	for i: int in ticks:
		_race.manager.step()


func _give(index: int, item: ItemDef) -> void:
	var items := _race.manager.items
	items.held[index] = item
	items.uses_left[index] = item.uses
	items.ready_ticks[index] = _race.manager.tick


func test_deck_versions_and_sound() -> void:
	assert_true(DECK.is_valid())
	assert_eq(DECK.items().size(), 4)
	assert_same(DECK.attack, ITEM)
	assert_null(ITEM.strong_version)
	assert_false(ITEM.has_strong_form)
	assert_eq(ITEM.slot_tier, 0)
	assert_eq(ITEM.family, ItemDef.Family.ATTACK)
	assert_eq(ITEM.bot_moment, PowerDef.BotMoment.SEEKER_TARGET)
	assert_eq(RaceAudio.power_sound(ITEM), &"objet_lance")
	for rules: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_false(rules.items.has(ITEM))
		assert_false(rules.decks.has(DECK))
	var rules := ItemRules.new()
	rules.items = [ITEM]
	rules.strong_chance = 1.0
	assert_same(rules.draw(ITEM.family, 0.0, 0.0, 1, 10.0, DECK), ITEM)
	assert_same(rules.draw(ITEM.family, 0.0, 0.0, 8, 10.0, DECK), ITEM)


func test_guides_toward_the_nearest_kart_ahead_at_any_distance_within_four_seconds() -> void:
	await _start()
	_put(0, 20.0)
	_put(1, 240.0, 2.0, 18.0)
	_put(2, 340.0)
	_race.manager.progress.places = PackedInt32Array([4, 3, 1, 2])
	_driver.input.throttle = 1.0
	_step(1)
	var shot := _launch()
	if shot == null:
		return
	assert_eq(shot.target_index, 1)
	_step(240)
	assert_eq(_hits, [Vector2i(1, 0)] as Array[Vector2i], "arrives within 4 s regardless of distance")
	assert_true(_race.manager.powers.hazards.is_empty())


func test_first_place_targets_closest_behind_within_four_seconds() -> void:
	await _start()
	_put(0, 260.0)
	_put(1, 100.0, 0.0, 14.0)
	_put(2, 30.0)
	_race.manager.progress.places = PackedInt32Array([1, 2, 3, 4])
	_step(1)
	assert_true(_race.manager.powers.can_fire(0, ITEM), "never refused in 1st place")
	var shot := _launch()
	if shot == null:
		return
	assert_eq(shot.target_index, 1)
	assert_eq(shot.direction, -1.0)
	_step(240)
	assert_eq(_hits, [Vector2i(1, 0)] as Array[Vector2i], "tracks behind when in 1st within 4 s")
	assert_true(_race.manager.powers.hazards.is_empty())


func test_crosses_forks_slopes_hairpins_and_ramps_without_refusal() -> void:
	await _start(LIMITS)
	var path := _race.track.path
	var powers := _race.manager.powers
	var join := path.branch_starts[0]
	# Main -> branch target across a fork join.
	_put(0, join - 15.0)
	_put(1, join + 20.0, 0.0, 0.0, 1)
	_race.manager.progress.places = PackedInt32Array([4, 3, 2, 1])
	_step(1)
	var shot := _launch()
	if shot != null:
		assert_eq(shot.target_index, 1)
	_step(90)
	assert_eq(_hits, [Vector2i(1, 0)] as Array[Vector2i], "follows target onto branch at fork")

	# Steep piece launch (never refused).
	_hits.clear()
	powers.hazards.clear()
	var steep := (path.segment_range(25).x + path.segment_range(25).y) * 0.5
	_put(0, steep - 4.0)
	_put(1, steep + 14.0)
	_race.manager.progress.places = PackedInt32Array([4, 3, 2, 1])
	_step(1)
	assert_not_null(_launch())
	_step(45)
	assert_eq(_hits, [Vector2i(1, 0)] as Array[Vector2i], "crosses steep slopes")

	# Hairpin & ramp on normal circuit.
	_race.dispose()
	_race = null
	_hits.clear()
	await _start()
	var hairpin := _race.track.path.segment_range(11).x
	_put(0, hairpin - 8.0)
	_put(1, hairpin + 10.0, 0.0, 15.0)
	_driver.input = KartInput.create(1.0, 0.0, 0.0)
	_step(1)
	assert_not_null(_launch())
	_step(50)
	assert_eq(_hits, [Vector2i(1, 0)] as Array[Vector2i], "navigates sharp hairpin")

	_hits.clear()
	_race.manager.powers.hazards.clear()
	_put(0, 163.0)
	_put(1, 178.0)
	_step(1)
	assert_not_null(_launch())
	_step(35)
	assert_eq(_hits, [Vector2i(1, 0)] as Array[Vector2i], "crosses jump ramp")


func test_keeps_the_right_level_and_ignores_oncoming_karts_on_the_shared_road() -> void:
	await _start(LIMITS)
	var path := _race.track.path
	var powers := _race.manager.powers
	var return_way := path.segment_range(32).x + 15.0
	var forward_way := path.segment_range(28).y - 15.0
	_put(0, return_way)
	_put(1, forward_way - 3.0)
	_put(2, return_way + 12.0)
	_race.manager.progress.places = PackedInt32Array([3, 4, 2, 1])
	_step(1)
	var shot := _launch()
	if shot != null:
		assert_eq(shot.target_index, 2)
		assert_false(ITEM.hazard().can_touch(_race.manager, shot, 1))
		_step(40)
		assert_eq(_hits, [Vector2i(2, 0)] as Array[Vector2i])


func test_timed_dash_and_spring_evade_the_seeker_while_star_and_soin_counter_it() -> void:
	await _start()
	# Untimed (staying still) gets hit.
	_put(0, 23.0)
	_put(1, 38.0)
	_step(1)
	assert_not_null(_launch())
	_step(30)
	assert_eq(_hits, [Vector2i(1, 0)] as Array[Vector2i])

	# Dash timed at close approach (coast phase <= 6 m) dodges cleanly.
	_hits.clear()
	_race.manager.powers.hazards.clear()
	_put(0, 23.0)
	_put(1, 38.0)
	_step(1)
	assert_not_null(_launch())
	_step(8)
	_give(1, DASH)
	_driver.input.use_item = true
	_step(1)
	_driver.input.use_item = false
	_step(30)
	assert_true(_hits.is_empty(), "timed Dash avoids Seeker")
	assert_false(_race.karts[1].is_spinning())

	# Spring timed on approach jumps over Seeker.
	_hits.clear()
	_race.manager.powers.hazards.clear()
	_put(0, 23.0)
	_put(1, 38.0)
	_step(1)
	assert_not_null(_launch())
	_step(3)
	_give(1, SPRING)
	_driver.input.use_item = true
	_step(1)
	_driver.input.use_item = false
	_step(35)
	assert_true(_hits.is_empty(), "timed Spring clears Seeker")
	assert_false(_race.karts[1].is_spinning())

	# Star & Soin grant immunity against Seeker.
	for defence: ItemDef in [STAR, SOIN]:
		_hits.clear()
		_race.manager.powers.hazards.clear()
		_put(0, 23.0)
		_put(1, 38.0)
		_step(1)
		_race.manager.powers.fire(1, defence)
		assert_not_null(_launch())
		_step(30)
		assert_true(_hits.is_empty(), "%s counters Seeker" % defence.display_name)
		assert_false(_race.karts[1].is_spinning())


func test_wall_and_guardian_each_stop_a_shot() -> void:
	await _start()
	var powers := _race.manager.powers
	_put(0, 22.0)
	_put(1, 37.0)
	_step(1)
	var wall := powers.add_wall(WALL.wall(), WALL, 1)
	assert_not_null(wall)
	assert_not_null(_launch())
	_step(35)
	assert_true(_hits.is_empty())
	assert_true(powers.hazards.is_empty())
	if wall != null:
		assert_eq(wall.hits_left, 2)
	powers.walls.clear()
	powers.fire(1, GUARD)
	assert_not_null(_launch())
	_step(35)
	assert_true(_hits.is_empty())
	assert_true(powers.is_protected(1))
	assert_true(powers.hazards.is_empty())
	assert_not_null(_launch())
	_step(35)
	assert_true(_hits.is_empty())
	assert_true(powers.is_protected(1))
	assert_true(powers.hazards.is_empty())


func test_target_marker_is_shown_and_removed_with_the_lock() -> void:
	await _start()
	_put(0, 22.0)
	_put(1, 37.0)
	_step(1)
	assert_not_null(_launch())
	var view := HazardsView.new()
	view.race_manager = _race.manager
	_race.world.add_child(view)
	view._show_hazards(_race.manager.powers)
	assert_eq(view._hazards.size(), 1)
	assert_eq(view._seeker_marks.size(), 1)
	var mark: MeshInstance3D = view._seeker_marks.get(1)
	assert_not_null(mark)
	if mark != null:
		assert_gt(mark.position.y, _race.karts[1].state.transform.origin.y + 1.0)
	_step(35)
	view._show_hazards(_race.manager.powers)
	assert_true(view._hazards.is_empty())
	assert_true(view._seeker_marks.is_empty())


func test_bot_waits_while_target_is_protected_then_fires() -> void:
	await _start(Lab.CIRCUIT, 0)
	var manager := _race.manager
	_put(0, 21.0, 0.0, 15.0)
	_put(1, 32.0, 0.0, 15.0)
	_give(0, ITEM)
	manager.powers.fire(1, GUARD)
	_step(20)
	assert_same(manager.items.held[0], ITEM, "bot waits while common target is protected")
	_race.karts[1].state.effects.clear()
	var used: Array[int] = []
	manager.items.item_used.connect(func(index: int, item: ItemDef) -> void:
		if item == ITEM:
			used.append(index))
	for i: int in 40:
		var along := manager.track_distance(0)
		_put(1, along + 12.0, 0.0, 15.0)
		manager.step()
	assert_eq(used, [0] as Array[int], "bot fires once target loses shield")


func test_normal_steering_cannot_dodge_the_revised_seeker() -> void:
	await _start(Lab.CIRCUIT, 1, 1.0)
	_put(0, 20.0, 0.0, 17.0)
	_put(1, 45.0, 0.0, 17.0)
	_step(1)
	assert_not_null(_launch())
	_step(74)
	assert_true(_hits.has(Vector2i(1, 0)), "ordinary steering alone no longer shakes off Seeker")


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
	var seekers: Dictionary[int, bool] = {}
	var guided_ticks := 0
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
			if shot.effect is SeekerEffect:
				seekers[shot.id] = true
				guided_ticks += int(absf(shot.offset - race.track.path.lateral_offset(
						shot.previous, shot.along, shot.route)) > 0.01)
			tick_data.append([shot.id, shot.position, shot.along, shot.offset, shot.route,
					shot.heading, shot.target_index, shot.seeker_coasting, shot.end_tick, shot.owner])
		for wall: RacePowers.Wall in manager.powers.walls:
			tick_data.append([wall.id, wall.hits_left, wall.along, wall.route])
		hashes.update(var_to_bytes(tick_data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "shots": seekers.size(),
			"guided_ticks": guided_ticks, "finished": finished}


func test_full_race_with_seeker_is_identical_with_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	assert_true(first["finished"])
	assert_gt(int(first["shots"]), 0, "the bots really throw seekers")
	assert_gt(int(first["guided_ticks"]), 0, "shots move sideways to follow")
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["hash"], first["hash"], "same seed")
	assert_eq(replay["hash"], first["hash"], "recorded inputs")
