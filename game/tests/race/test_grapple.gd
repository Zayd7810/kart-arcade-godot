extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const BASE: ItemDef = preload("res://items/objets/grappin.tres")
const STRONG: ItemDef = preload("res://items/objets/grappin_long.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/impulsion.tres")
const DASH: ItemDef = preload("res://items/objets/dash.tres")
const SPRING: ItemDef = preload("res://items/objets/ressort.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _driver := Driver.new()
var _target_driver := Driver.new()
var _hits: Array[Vector2i] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(circuit: TrackDef = Lab.CIRCUIT, skill: BotSkill = null, third: bool = false) -> void:
	_driver.input = KartInput.new()
	_target_driver.input = KartInput.new()
	_hits.clear()
	var player := PlayerSlot.local_human(0, 1, _driver) if skill == null else PlayerSlot.bot(0, skill)
	var slots: Array[PlayerSlot] = [player, PlayerSlot.new(1, PlayerSlot.Kind.BOT, _target_driver)]
	if third:
		slots.append(PlayerSlot.new(2, PlayerSlot.Kind.BOT, Driver.new()))
	_race = Lab.build(self, slots, 31, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(2)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	manager.progress.gates_passed.fill(1)
	manager.progress.places[0] = 2
	manager.progress.places[1] = 1
	if third:
		manager.progress.places[2] = 3
		_put(2, 8.0, -4.0)
	manager.powers.kart_hit.connect(func(victim: int, by: int) -> void: _hits.append(Vector2i(victim, by)))
	_put(0, 24.0)
	_put(1, 48.0)


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0, route: int = 0,
		yaw: float = 0.0, lift: float = 0.0) -> void:
	var path := _race.track.path
	var frame := path.frame_at(along, route)
	var kart := _race.karts[index]
	var pose := Transform3D(frame.basis * Basis(Vector3.UP, yaw), frame.origin
			+ frame.basis.x * across + frame.basis.y * (kart.rest_height() + lift))
	kart.place(pose)
	var state := kart.capture_state()
	state.velocity = -pose.basis.z * speed
	state.grounded = is_zero_approx(lift)
	kart.restore_state(state)
	var manager := _race.manager
	manager._positions[index] = pose.origin
	manager._track_distances[index] = fposmod(along, path.total_length)
	manager._track_routes[index] = route


func _give(item: ItemDef = BASE) -> void:
	var manager := _race.manager
	manager.items.held[0] = item
	manager.items.uses_left[0] = 1
	manager.items.ready_ticks[0] = manager.tick


func _steps(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func _attach(item: ItemDef = BASE) -> bool:
	var manager := _race.manager
	manager.powers.fire(0, item)
	for i: int in 50:
		if manager.powers.hooks.is_empty():
			return false
		if manager.powers.hooks[0].attached:
			return true
		manager.step()
	return false


func test_the_deck_and_strong_draw_use_the_normal_item_rules() -> void:
	assert_true(DECK.is_valid())
	assert_eq(DECK.items().size(), 4)
	assert_same(DECK.free, BASE)
	assert_same(BASE.strong_version, STRONG)
	assert_eq(BASE.family, ItemDef.Family.BOOST)
	assert_eq(STRONG.family, BASE.family)
	assert_eq(BASE.bot_moment, PowerDef.BotMoment.GRAPPLE_AHEAD)
	assert_eq(STRONG.bot_moment, BASE.bot_moment)
	assert_eq(RaceAudio.power_sound(BASE), &"grappin")
	assert_eq(RaceAudio.power_sound(STRONG), &"grappin")
	assert_false(Lab.ITEMS.items.has(BASE))
	assert_false(Lab.COMPETITION.decks.has(DECK))
	var rules := ItemRules.new()
	rules.items = DECK.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(BASE.family, 0.9, 0.0, 1, 8.0, DECK), BASE)
	assert_same(rules.draw(BASE.family, 0.9, 0.0, 8, 8.0, DECK), STRONG)


func test_the_hook_hits_after_flight_pulls_for_120_ticks_and_brakes_the_target() -> void:
	await _start()
	_put(0, 10.0, 0.0, 12.0)
	_put(1, 46.0, 0.0, 18.0)
	var manager := _race.manager
	var start := manager.tick
	assert_true(_attach())
	assert_gt(manager.tick - start, 10, "a shot has time to travel")
	assert_eq(_hits, [Vector2i(1, 0)])
	var landed := manager.tick
	while not manager.powers.hooks.is_empty() and manager.tick < landed + 135:
		manager.step()
	var distance := manager.track_distance(0)
	var target_speed := _race.karts[1].get_forward_speed()
	assert_eq(manager.tick - landed, 120)
	assert_false(_race.karts[1].is_spinning())
	_race.dispose()
	_race = null
	await _start()
	_put(0, 10.0, 0.0, 12.0)
	_put(1, 46.0, 0.0, 18.0)
	_steps(landed - start + 120)
	assert_gt(distance - _race.manager.track_distance(0), 18.0, "2 s stronger pull covers much more ground")
	assert_gt(_race.karts[1].get_forward_speed() - target_speed, 3.0)


func test_hook_fires_straight_without_auto_aim_and_hits_closest_kart_in_front() -> void:
	await _start(Lab.CIRCUIT, null, true)
	var powers := _race.manager.powers
	_put(0, 24.0)
	_put(2, 35.0)
	_put(1, 48.0)
	assert_true(powers.can_fire(0, BASE))
	powers.fire(0, BASE)
	assert_eq(powers.hooks[0].target, -1, "manual straight shot does not pre-lock any kart")
	_steps(12)
	assert_eq(_hits, [Vector2i(2, 0)], "hits the front kart box along its straight line")
	assert_eq(powers.hooks[0].target, 2)


func test_a_target_off_the_shot_line_is_missed_and_hook_reels_back_empty() -> void:
	await _start()
	_put(1, 48.0, 3.0)
	var powers := _race.manager.powers
	assert_true(powers.can_fire(0, BASE))
	powers.fire(0, BASE)
	_steps(28)
	assert_eq(powers.hooks.size(), 1, "still reeling back empty")
	assert_true(powers.hooks[0].returning, "missed hook reels back empty")
	assert_false(powers.hooks[0].attached)
	_steps(25)
	assert_true(powers.hooks.is_empty(), "empty reel finishes back at launcher")
	assert_true(_hits.is_empty())


func test_hook_hits_at_the_edge_of_the_chassis() -> void:
	await _start()
	_put(1, 42.0, _race.karts[1].stats.chassis_size.x * 0.5 - 0.02)
	assert_true(_attach())
	assert_eq(_hits, [Vector2i(1, 0)])


func test_dash_and_spring_evade_the_hook_during_flight() -> void:
	for dodge: ItemDef in [DASH, SPRING]:
		await _start()
		_put(0, 15.0)
		_put(1, 51.0)
		var powers := _race.manager.powers
		powers.fire(0, BASE)
		_steps(3)
		assert_eq(powers.hooks.size(), 1)
		assert_true(powers.can_fire(1, dodge))
		powers.fire(1, dodge)
		_steps(45)
		assert_true(powers.hooks.is_empty(), dodge.display_name)
		assert_true(_hits.is_empty(), dodge.display_name)
		_race.dispose()
		_race = null


func test_the_gate_stops_the_hook_at_a_shield_and_untouchable_passes_through() -> void:
	for defence: ItemDef in [SHIELD, STAR]:
		await _start()
		var powers := _race.manager.powers
		watch_signals(powers)
		powers.fire(1, defence)
		powers.fire(0, BASE)
		_steps(18)
		if defence == SHIELD:
			assert_eq(powers.hooks.size(), 1)
			assert_true(powers.hooks[0].returning, "shield breaks hook and reels back empty")
		_steps(30)
		assert_true(powers.hooks.is_empty())
		assert_true(_hits.is_empty())
		assert_signal_emit_count(powers, "strike_stopped", 1 if defence == SHIELD else 0)
		assert_eq(powers.is_protected(1), defence == STAR)
		_race.dispose()
		_race = null


func test_the_leader_is_never_refused_and_reels_back_empty_on_miss() -> void:
	await _start()
	var manager := _race.manager
	manager.progress.places[0] = 1
	manager.progress.places[1] = 2
	_put(0, 48.0)
	_put(1, 24.0)
	_give()
	_driver.input.use_item = true
	manager.step()
	assert_null(manager.items.held[0], "never refused even when in 1st place")
	assert_eq(manager.powers.hooks.size(), 1)
	_steps(50)
	assert_true(manager.powers.hooks.is_empty())


func test_the_long_hook_reaches_60m_and_pulls_for_120_ticks() -> void:
	await _start()
	_put(0, 12.0)
	_put(1, 67.0) # 53.7 m from muzzle: out of 50m BASE reach, within 60m STRONG reach.
	var manager := _race.manager
	assert_true(manager.powers.can_fire(0, BASE))
	assert_true(manager.powers.can_fire(0, STRONG))
	assert_false(_attach(BASE), "50 m hook misses at 53.7 m")
	_steps(30)
	assert_true(manager.powers.hooks.is_empty())
	assert_true(_attach(STRONG), "60 m hook catches at 53.7 m")
	var landed := manager.tick
	_steps(119)
	assert_eq(manager.powers.hooks.size(), 1)
	_steps(1)
	assert_true(manager.powers.hooks.is_empty())
	assert_eq(manager.tick - landed, 120)
	assert_gt(manager.track_distance(0) - 12.0, 28.0)


func test_the_rope_releases_before_the_two_karts_touch() -> void:
	await _start()
	_put(1, 30.0)
	assert_true(_attach())
	_steps(120)
	assert_true(_race.manager.powers.hooks.is_empty())
	assert_between(_race.manager.track_distance(1) - _race.manager.track_distance(0), 2.8, 3.3)
	assert_eq(_race.manager.contacts, 0)


func test_a_placed_wall_and_a_kart_in_the_swept_chassis_break_the_pull() -> void:
	await _start(Lab.CIRCUIT, null, true)
	assert_true(_attach())
	var manager := _race.manager
	var wall := manager.powers.add_wall(WALL.wall(), WALL, 1)
	assert_gt(wall.along, manager.track_distance(0))
	var at := manager.track_distance(0)
	_steps(1)
	assert_true(manager.powers.hooks.is_empty())
	assert_almost_eq(manager.track_distance(0), at, 0.02)
	manager.powers.walls.clear()
	assert_true(_attach())
	_put(2, at + 1.9, 1.24)
	_steps(1)
	assert_true(manager.powers.hooks.is_empty())
	assert_almost_eq(manager.track_distance(0), at, 0.02)


func test_a_fixed_wall_blocks_flight() -> void:
	await _start()
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 2.0, 0.2)
	collision.shape = box
	wall.add_child(collision)
	_race.world.add_child(wall)
	wall.global_position = _race.track.path.frame_at(34.0).origin + Vector3.UP
	await wait_physics_frames(2)
	assert_false(_attach())
	assert_true(_hits.is_empty())


func test_the_chassis_sweep_stops_at_fixed_scenery_beside_the_cable() -> void:
	await _start()
	assert_true(_attach())
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.20, 2.0, 0.5)
	collision.shape = box
	wall.add_child(collision)
	_race.world.add_child(wall)
	var frame := _race.track.path.frame_at(25.27)
	wall.global_position = frame.origin + frame.basis.x * 0.55 + Vector3.UP
	await wait_physics_frames(2)
	_steps(1)
	assert_true(_race.manager.powers.hooks.is_empty())
	assert_between(_race.manager.track_distance(0), 23.99, 24.13)


func test_cable_pulls_across_forks_or_steep_sections_and_breaks_on_spin_or_off_road() -> void:
	await _start()
	assert_true(_attach(), "attaches straight ahead")
	var manager := _race.manager
	# Spinning target breaks the pull cleanly before moving owner.
	var target := _race.karts[1]
	var t_state := target.capture_state()
	t_state.spin_ticks = 10
	target.restore_state(t_state)
	var before := _race.karts[0].state.transform.origin
	manager.powers.move_karts([KartInput.new(), KartInput.new()])
	assert_true(manager.powers.hooks[0].broken, "spin ends pull")
	assert_eq(_race.karts[0].state.transform.origin, before)
	manager.powers.update()
	assert_true(manager.powers.hooks.is_empty())
	_race.dispose()
	_race = null

	# Owner pulled off the drivable road breaks the pull cleanly.
	await _start()
	assert_true(_attach())
	manager = _race.manager
	var owner := _race.karts[0]
	var off := owner.capture_state()
	off.transform.origin += off.transform.basis.x * (_race.track.definition.road_width * 0.5 + 3.0)
	owner.restore_state(off)
	manager.powers.hooks[0].last_owner = off.transform.origin
	manager.powers.move_karts([KartInput.new(), KartInput.new()])
	assert_true(manager.powers.hooks[0].broken, "leaving road breaks pull")


func test_forks_shared_roads_and_steep_slopes_never_refuse_firing() -> void:
	await _start(LIMITS)
	var path := _race.track.path
	var powers := _race.manager.powers
	var join := path.branch_starts[0]
	_put(0, join - 6.0)
	_put(1, join + 6.0, 0.0, 0.0, 1)
	assert_true(powers.can_fire(0, BASE), "never refused at fork")
	_put(1, join + 6.0)
	assert_true(powers.can_fire(0, BASE))
	for i: int in LIMITS.segments.size():
		if not LIMITS.segments[i].is_retrace():
			continue
		var bounds := path.segment_range(i)
		_put(0, bounds.x + 5.0)
		_put(1, bounds.x + 15.0)
		assert_true(powers.can_fire(0, BASE), "never refused on shared road")
		break

	_race.dispose()
	_race = null
	var circuit := Lab.CIRCUIT.duplicate() as TrackDef
	var straight := circuit.segments[0].duplicate() as TrackSegment
	straight.bank = 75.0
	circuit.segments = circuit.segments.duplicate()
	circuit.segments[0] = straight
	await _start(circuit)
	assert_lt(_race.track.path.frame_at(24.0).basis.y.y, GrappleEffect.MIN_UP)
	assert_true(_race.manager.powers.can_fire(0, BASE), "never refused on steep section")


func test_the_bot_waits_for_an_aligned_unprotected_target() -> void:
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	await _start(Lab.CIRCUIT, skill)
	var manager := _race.manager
	var bot := manager.slots[0].input_source as BotInputSource
	_put(1, 48.0, 4.0)
	bot.begin(manager, 0)
	_give()
	_steps(8)
	assert_same(manager.items.held[0], BASE)
	_put(1, 48.0)
	manager.powers.fire(1, SHIELD)
	_steps(8)
	assert_same(manager.items.held[0], BASE)
	_put(0, 24.0)
	_put(1, 48.0)
	bot.begin(manager, 0)
	_steps(28)
	assert_null(manager.items.held[0])
	assert_eq(_hits, [Vector2i(1, 0)])


func test_the_view_tracks_the_projectile_then_draws_the_attached_cable() -> void:
	await _start()
	var view := GrapplesView.new()
	view.race_manager = _race.manager
	_race.world.add_child(view)
	var powers := _race.manager.powers
	powers.fire(0, BASE)
	_steps(3)
	view._process(0.0)
	assert_eq(view.get_child_count(), 1)
	if view.get_child_count() != 1:
		return
	var visual := view.get_child(0)
	var cable := visual.get_child(0) as MeshInstance3D
	var head := visual.get_child(1) as Node3D
	assert_true(cable.visible)
	assert_almost_eq(head.global_position, powers.hooks[0].position, Vector3.ONE * 0.01)
	_steps(13)
	view._process(0.0)
	assert_true(powers.hooks[0].attached)
	assert_between(head.global_position.distance_to(_race.karts[1].state.transform.origin), 0.85, 0.95)
	assert_gt(cable.global_transform.basis.y.length(), 15.0)
	_steps(120)
	view._process(0.0)
	assert_true(visual.is_queued_for_deletion())


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = [BASE]
	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots.size():
		slots[i].deck = DECK
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(1)
	var hits: Array[Vector3i] = []
	manager.powers.kart_hit.connect(
			func(victim: int, by: int) -> void: hits.append(Vector3i(manager.tick, victim, by)))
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
		for hook: GrappleEffect.Hook in manager.powers.hooks:
			data.append([hook.owner, hook.target, hook.position, hook.attached, hook.power.resource_path])
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "hits": hits, "finished": finished}


func test_a_race_with_grapples_matches_with_the_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	var hits: Array = first["hits"]
	gut.p("Grappins accrochés en course = %d" % hits.size())
	assert_gt(hits.size(), 0)
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["hits"], hits)
	assert_eq(replay["hits"], hits)
	assert_eq(again["hash"], first["hash"])
	assert_eq(replay["hash"], first["hash"])
