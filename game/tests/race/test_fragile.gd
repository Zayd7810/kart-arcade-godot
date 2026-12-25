extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const TrackBuilder := preload("res://tests/support/track_builder.gd")
const BASE: ItemDef = preload("res://items/objets/fragile.tres")
const STRONG: ItemDef = preload("res://items/objets/fragile_forte.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/marques.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SHOT: ItemDef = preload("res://items/objets/projectile.tres")
const OIL: ItemDef = preload("res://items/objets/flaque_huile.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const MARK_TICKS: int = 300

class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input


class Standings extends RaceProgress:
	func update(_tick: int, _from: PackedVector3Array, _to: PackedVector3Array,
			_along: PackedFloat64Array, _driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
		return PackedInt32Array()


var _race: Lab.Race
var _drivers: Array[Driver] = []
var _marks: Array[Vector2i] = []
var _hits: Array[Vector2i] = []
var _stopped: Array[Vector2i] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(bot_slot: int = -1) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	_drivers.clear()
	_marks.clear()
	_hits.clear()
	_stopped.clear()
	for i: int in 4:
		var driver := Driver.new()
		_drivers.append(driver)
		slots.append(PlayerSlot.bot(i, Lab.MEDIUM) if i == bot_slot else PlayerSlot.local_human(i, i + 1, driver))
	_race = Lab.build(self, slots, 31, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	manager.progress = Standings.new(manager.checkpoints, 1, 4, manager.go_tick)
	manager.progress.places = PackedInt32Array([3, 2, 1, 4])
	manager.powers.kart_reached.connect(func(victim: int, by: int, power: PowerDef) -> void:
		if power == BASE or power == STRONG:
			_marks.append(Vector2i(victim, by)))
	manager.powers.kart_hit.connect(func(victim: int, by: int) -> void: _hits.append(Vector2i(victim, by)))
	manager.powers.strike_stopped.connect(func(victim: int, by: int) -> void: _stopped.append(Vector2i(victim, by)))
	for i: int in 4:
		_put(i, 20.0 + 12.0 * i)
	return manager


func _put(index: int, along: float, across: float = 0.0,
		forward_speed: float = 0.0, across_speed: float = 0.0) -> void:
	var kart := _race.karts[index]
	var frame := _race.track.path.frame_at(along)
	var state := kart.capture_state()
	state.transform = frame.translated_local(Vector3(across, kart.rest_height(), 0.0))
	state.velocity = -frame.basis.z * forward_speed + frame.basis.x * across_speed
	state.grounded = true
	kart.restore_state(state)
	_race.manager._positions[index] = state.transform.origin
	_race.manager._track_distances[index] = along


func _give(index: int) -> void:
	var manager := _race.manager
	manager.items.held[index] = BASE
	manager.items.uses_left[index] = 1
	manager.items.ready_ticks[index] = manager.tick


func _mark(index: int) -> RunningEffect:
	return FragileEffect.on_kart(_race.karts[index])


func _steps(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func test_the_item_marks_all_ahead_or_only_closest_behind_when_first() -> void:
	var manager := await _start()
	_put(2, 151.0, 5.0)
	_give(0)
	_drivers[0].input.use_item = true
	manager.step()
	assert_null(manager.items.held[0])
	assert_eq(_marks, [Vector2i(1, 0), Vector2i(2, 0)])
	assert_null(_mark(0))
	assert_null(_mark(3), "physically further along the track, but behind in the standings")
	assert_eq(_mark(1).ticks_left, MARK_TICKS - 1)
	assert_eq(_mark(2).ticks_left, MARK_TICKS - 1)
	assert_true(_hits.is_empty())

	# In 1st place (kart 2): never refused and marks ONLY the kart just behind (kart 1, place 2).
	_marks.clear()
	manager.powers.end_effect(1, _mark(1))
	manager.powers.end_effect(2, _mark(2))
	assert_true(manager.powers.can_fire(2, BASE), "never refused in 1st")
	manager.powers.fire(2, BASE)
	assert_eq(_marks, [Vector2i(1, 2)], "1st marks only kart just behind (2nd)")
	assert_not_null(_mark(1))
	assert_null(_mark(0))
	assert_null(_mark(3))
	assert_null(_mark(2))


func test_shield_and_untouchability_stop_the_mark() -> void:
	var manager := await _start()
	manager.powers.fire(1, SHIELD)
	manager.powers.fire(2, STAR)
	manager.powers.fire(0, BASE)
	assert_eq(_stopped, [Vector2i(1, 0)])
	assert_false(manager.powers.is_protected(1), "the shield stops one mark and is spent")
	assert_null(_mark(1))
	assert_null(_mark(2))
	assert_true(_marks.is_empty())


func test_a_kart_impact_breaks_the_marks_once_for_each_carrier() -> void:
	var manager := await _start()
	manager.powers.fire(0, BASE)
	_put(1, 32.0, 0.0, 11.0)
	_put(2, 33.85)
	manager.step()
	assert_eq(manager.contacts, 1)
	assert_eq(_hits, [Vector2i(1, 0), Vector2i(2, 0)])
	assert_eq(_race.karts[1].state.spin_ticks, Simulation.ticks(0.75))
	assert_eq(_race.karts[2].state.spin_ticks, Simulation.ticks(0.75))
	assert_null(_mark(1))
	assert_null(_mark(2))
	_steps(20)
	assert_eq(_hits.size(), 2)


func test_a_slow_contact_with_another_kart_keeps_the_mark() -> void:
	var manager := await _start()
	manager.powers.fire(0, BASE)
	_put(1, 32.0, 0.0, 2.0)
	_put(2, 33.75)
	manager.step()
	assert_eq(manager.contacts, 1)
	assert_false(_race.karts[1].is_spinning())
	assert_not_null(_mark(1))


func _fixed_wall() -> void:
	var frame := _race.track.path.frame_at(32.0)
	TrackBuilder.box(_race.world, Vector3(0.4, 2.0, 8.0),
			frame * Vector3(2.2, 1.0, 0.0), null, frame.basis)
	await wait_physics_frames(2)


func test_a_fixed_wall_breaks_the_mark_and_reports_only_this_ticks_hit() -> void:
	var manager := await _start()
	await _fixed_wall()
	var kart := _race.karts[1]
	manager.step()
	assert_eq(kart.wall_impact_speed(), 0.0)
	manager.powers.fire(0, BASE)
	_put(1, 32.0, 1.35, 0.0, 12.0)
	manager.step()
	assert_gt(kart.wall_impact_speed(), 4.0)
	assert_eq(kart.state.spin_ticks, Simulation.ticks(0.75))
	assert_eq(_hits, [Vector2i(1, 0)])
	assert_null(_mark(1))
	manager.step()
	assert_eq(kart.wall_impact_speed(), 0.0)


func test_grazing_the_wall_at_speed_keeps_the_mark() -> void:
	var manager := await _start()
	await _fixed_wall()
	manager.powers.fire(0, BASE)
	_put(1, 32.0, 1.39, 15.0, 2.0)
	manager.step()
	var kart := _race.karts[1]
	assert_gt(kart.wall_impact_speed(), 0.0, "the wall really was touched")
	assert_lt(kart.wall_impact_speed(), FragileEffect.IMPACT_SPEED)
	assert_gt(kart.state.velocity.length(), 10.0, "most of the speed is along the wall")
	assert_false(kart.is_spinning())
	assert_not_null(_mark(1))


func _hazard_at_victim(item: ItemDef) -> void:
	var frame := _race.track.path.frame_at(32.0)
	_race.manager.powers.add_hazard(item.hazard(), item, 3, frame.origin, -frame.basis.z)


func test_a_projectile_breaks_the_strong_mark_and_only_counts_as_one_hit() -> void:
	var manager := await _start()
	manager.powers.fire(0, STRONG)
	assert_same(_mark(1).power, STRONG)
	assert_eq(_mark(1).ticks_left, MARK_TICKS)
	_hazard_at_victim(SHOT)
	manager.step()
	assert_eq(_hits, [Vector2i(1, 3)])
	assert_eq(_race.karts[1].state.spin_ticks, Simulation.ticks(1.15))
	assert_null(_mark(1))


func test_an_oil_patch_breaks_the_mark_but_a_shielded_projectile_does_not() -> void:
	var manager := await _start()
	manager.powers.fire(0, BASE)
	manager.powers.fire(1, SHIELD)
	_hazard_at_victim(SHOT)
	manager.step()
	assert_eq(_stopped, [Vector2i(1, 3)])
	assert_not_null(_mark(1))
	assert_false(_race.karts[1].is_spinning())
	manager.powers.hazards.clear()
	_hazard_at_victim(OIL)
	manager.step()
	assert_eq(_hits, [Vector2i(1, 0)])
	assert_true(_race.karts[1].is_spinning())
	assert_null(_mark(1))


func test_an_item_wall_breaks_the_mark_after_deflecting_the_kart() -> void:
	var manager := await _start()
	_put(3, 42.0)
	manager.powers.fire(3, WALL)
	_put(3, 56.0)
	var wall := manager.powers.walls[0]
	manager.powers.fire(0, BASE)
	_put(1, wall.along - 1.6, 0.0, 15.0)
	_steps(8)
	assert_eq(wall.hits_left, 2)
	assert_eq(_hits, [Vector2i(1, 3)])
	assert_true(_race.karts[1].is_spinning())
	assert_null(_mark(1))


func test_a_new_mark_refreshes_the_timer_and_expiry_leaves_no_spin() -> void:
	var manager := await _start()
	manager.powers.fire(0, BASE)
	_steps(20)
	manager.powers.fire(0, STRONG)
	assert_same(_mark(1).power, STRONG)
	assert_eq(_race.karts[1].state.effects.size(), 1)
	_steps(MARK_TICKS - 1)
	assert_eq(_mark(1).ticks_left, 1)
	manager.step()
	assert_null(_mark(1))
	assert_false(_race.karts[1].is_spinning())
	assert_true(_hits.is_empty())


func test_marques_and_the_strong_draw_use_the_two_cards() -> void:
	assert_true(DECK.is_valid())
	assert_eq(DECK.attack.display_name, "Patate chaude")
	assert_same(DECK.free, BASE)
	assert_same(BASE.strong_version, STRONG)
	assert_eq(BASE.family, ItemDef.Family.ATTACK)
	assert_eq(STRONG.family, BASE.family)
	assert_eq(RaceAudio.power_sound(BASE), &"objet_effet")
	assert_eq(RaceAudio.power_sound(STRONG), &"objet_effet")
	var rules := ItemRules.new()
	rules.items = DECK.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(BASE.family, 0.99, 0.0, 1, 8.0, DECK), BASE)
	assert_same(rules.draw(BASE.family, 0.99, 0.0, 8, 8.0, DECK), STRONG)
	for preset: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_false(preset.items.has(BASE))
		assert_false(preset.decks.has(DECK))


func test_a_bot_waits_until_two_karts_ahead_can_be_marked() -> void:
	var manager := await _start(0)
	_give(0)
	manager.powers.fire(2, SHIELD)
	_steps(30)
	assert_same(manager.items.held[0], BASE)
	assert_true(_marks.is_empty())
	_race.karts[2].state.effects.clear()
	_steps(30)
	assert_null(manager.items.held[0])
	assert_eq(_marks, [Vector2i(1, 0), Vector2i(2, 0)])


func _bot_approach(marked: bool, across_start: float) -> Vector3:
	var manager := await _start(1)
	_put(1, 32.0, across_start, 19.0)
	_put(2, 57.0, across_start)
	if marked:
		manager.powers.fire(0, BASE)
	var kart := _race.karts[1]
	var clearance := INF
	for i: int in 90:
		manager.step()
		clearance = minf(clearance, kart.state.transform.origin.distance_to(_race.karts[2].state.transform.origin))
	var road := _race.track.path.frame_at(manager.track_distance(1))
	var across := absf((kart.state.transform.origin - road.origin).dot(road.basis.x))
	var result := Vector3(kart.state.velocity.length(), across, clearance)
	_race.dispose()
	_race = null
	return result


func test_a_marked_bot_lifts_off_moves_in_from_the_edge_and_leaves_more_room() -> void:
	var right := await _bot_approach(true, 5.5)
	assert_lt(right.y, 3.0, "moves inward from the road edge")
	var normal := await _bot_approach(false, -5.5)
	var fragile := await _bot_approach(true, -5.5)
	assert_lt(fragile.x, normal.x - 2.0, "slows down on approach")
	assert_gt(fragile.z, normal.z, "passes the stopped kart with more clearance")


func test_the_world_marks_and_each_players_own_countdown() -> void:
	var manager := await _start()
	var views: Array[PlayerView] = []
	for i: int in 2:
		var view := PlayerView.new()
		view.slot_index = i
		view.race_manager = manager
		view.kart = _race.karts[i]
		view.area = PlayerView.layout(2)[i]
		_race.world.add_child(view)
		views.append(view)
	var signs := FragileMarksView.new()
	signs.race_manager = manager
	_race.world.add_child(signs)
	manager.powers.fire(0, BASE)
	for view: PlayerView in views:
		view.race_hud._process(0.0)
	signs._process(0.0)
	assert_false(views[0].race_hud._fragile.visible)
	assert_true(views[1].race_hud._fragile.visible)
	assert_eq(views[1].race_hud._fragile.text, "Fragile  ·  5,0 s")
	assert_same(views[1].race_hud.get_viewport(), views[1].viewport)
	assert_eq(signs._signs.size(), 2)
	assert_eq(signs._signs[_race.karts[1]].billboard, BaseMaterial3D.BILLBOARD_ENABLED)
	_steps(42)
	views[1].race_hud._process(0.0)
	assert_eq(views[1].race_hud._fragile.text, "Fragile  ·  4,3 s")
	_hazard_at_victim(SHOT)
	manager.step()
	views[1].race_hud._process(0.0)
	signs._process(0.0)
	assert_false(views[1].race_hud._fragile.visible)
	assert_eq(signs._signs.size(), 1)


func _wall_at_the_start(race: Lab.Race) -> void:
	# A test panel just outside the rear grid slot. Give the kart the same
	# initial lateral speed in both runs so even an otherwise clean lap hits it.
	var kart := race.karts[-1]
	var pose := kart.state.transform
	var offset := kart.stats.chassis_size.x * 0.5 + 0.23
	TrackBuilder.box(race.world, Vector3(0.4, 2.0, 3.0),
			pose * Vector3(offset, 1.0 - kart.rest_height(), 0.0), null, pose.basis)
	race.manager.race_started.connect(func() -> void: kart.state.velocity = pose.basis.x * 10.0)


func _record(with_fragile: bool, observe_walls: bool = false, replay: Array = []) -> Dictionary:
	var rules: ItemRules = null
	if with_fragile:
		rules = ItemRules.new()
		rules.items = [BASE]
		rules.strong_chance = 1.0
	var slots := Lab.bots(8, Lab.MEDIUM)
	var inputs: Array[Array] = []
	for i: int in slots.size():
		slots[i].deck = DECK if with_fragile else null
		inputs.append([])
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(1)
	if not with_fragile:
		_wall_at_the_start(race)
		await wait_physics_frames(2)
	var marks: Array[Vector3i] = []
	var impacts: Array[Vector3i] = []
	manager.powers.kart_reached.connect(func(victim: int, by: int, power: PowerDef) -> void:
		if power == BASE or power == STRONG:
			marks.append(Vector3i(manager.tick, victim, by)))
	manager.powers.kart_hit.connect(func(victim: int, by: int) -> void:
		impacts.append(Vector3i(manager.tick, victim, by)))
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var wall_peak := 0.0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(100.0):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			var kart := race.karts[i]
			if observe_walls:
				wall_peak = maxf(wall_peak, kart.wall_impact_speed())
			if with_fragile:
				inputs[i].append(manager.get_input(i).copy())
				var held := manager.items.held[i]
				data.append(held.resource_path if held != null else "")
			data.append(kart.state.to_array())
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "marks": marks, "impacts": impacts,
			"finished": finished, "wall_peak": wall_peak}


func test_a_course_is_identical_whether_the_wall_speed_is_read_or_not() -> void:
	var read: Dictionary = await _record(false, true)
	var unread: Dictionary = await _record(false)
	assert_true(read["finished"])
	assert_true(unread["finished"])
	assert_gt(read["wall_peak"] as float, 0.0, "this race includes a fixed wall impact")
	assert_eq(read["hash"], unread["hash"])


func test_a_course_with_fragile_is_identical_by_seed_and_in_replay() -> void:
	var first: Dictionary = await _record(true)
	var marks: Array = first["marks"]
	var impacts: Array = first["impacts"]
	gut.p("Marques Fragile = %d, chocs déclenchés = %d" % [marks.size(), impacts.size()])
	assert_gt(marks.size(), 0)
	assert_gt(impacts.size(), 0)
	assert_true(first["finished"])
	var again: Dictionary = await _record(true)
	var replay: Dictionary = await _record(true, false, first["inputs"])
	for result: Dictionary in [again, replay]:
		assert_true(result["finished"])
		assert_eq(result["marks"], marks)
		assert_eq(result["impacts"], impacts)
		assert_eq(result["hash"], first["hash"])
