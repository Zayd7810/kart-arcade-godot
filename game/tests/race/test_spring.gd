extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const SPRING: ItemDef = preload("res://items/objets/ressort.tres")
const DOUBLE: ItemDef = preload("res://items/objets/ressort_double.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/esquive.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const SHOT: ItemDef = preload("res://items/objets/projectile.tres")
const OIL: ItemDef = preload("res://items/objets/flaque_huile.tres")
const STRAIGHT: float = 34.0


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _driver := Driver.new()


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(skill: BotSkill = null, circuit: TrackDef = Lab.CIRCUIT) -> void:
	_driver.input = KartInput.new()
	var player := PlayerSlot.local_human(0, 1, _driver) if skill == null else PlayerSlot.bot(0, skill)
	var slots: Array[PlayerSlot] = [player, PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new())]
	_race = Lab.build(self, slots, 31, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	_place(0, STRAIGHT)
	_place(1, 10.0)
	manager.step()
	if skill != null:
		player.input_source.begin(manager, 0)


func _place(index: int, along: float, across: float = 0.0, speed: float = 0.0, yaw: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along)
	var kart := _race.karts[index]
	var centre := frame.origin + frame.basis.y * kart.rest_height() + frame.basis.x * across
	var basis := frame.basis.rotated(frame.basis.y, yaw)
	kart.place(Transform3D(basis, centre))
	var state := kart.capture_state()
	state.velocity = -basis.z * speed
	kart.restore_state(state)


func _hold(item: ItemDef) -> void:
	var items := _race.manager.items
	items.held[0] = item
	items.uses_left[0] = item.uses
	items.ready_ticks[0] = _race.manager.tick


func _press() -> void:
	_driver.input.use_item = true
	_race.manager.step()
	_driver.input.use_item = false


func _steps(ticks: int) -> void:
	for i: int in ticks:
		_race.manager.step()


func _hazard(item: ItemDef, along: float, across: float = 0.0, reverse: bool = false) -> RacePowers.Hazard:
	var frame := _race.track.path.frame_at(along)
	var direction := frame.basis.z if reverse else -frame.basis.z
	return _race.manager.powers.add_hazard(item.hazard(), item, 1,
			frame.origin + frame.basis.x * across, direction)


func test_the_two_versions_and_optional_deck() -> void:
	assert_true(DECK.is_valid())
	assert_same(DECK.free, SPRING)
	assert_eq(DECK.defence.display_name, "Dash")
	assert_eq(SPRING.family, ItemDef.Family.DEFENCE)
	assert_eq(SPRING.uses, 1)
	assert_eq(SPRING.bot_moment, PowerDef.BotMoment.JUMP_HAZARD)
	assert_same(SPRING.strong_version, DOUBLE)
	assert_eq(DOUBLE.uses, 2)
	assert_null(DOUBLE.strong_version)
	assert_false(Lab.ITEMS.items.has(SPRING))
	assert_false(Lab.COMPETITION.items.has(SPRING))
	assert_eq(RaceAudio.power_sound(SPRING), &"objet_effet")
	assert_gt(SPRING.effects[0].aura_color.a, 0.0)
	var rules := ItemRules.new()
	rules.items = DECK.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(SPRING.family, 0.99, 0.0, 1, 0.0, DECK), SPRING)
	assert_same(rules.draw(SPRING.family, 0.99, 0.0, 8, 10.0, DECK), DOUBLE)


func test_real_height_duration_air_steering_and_landing_with_no_forward_impulse() -> void:
	await _start()
	var kart := _race.karts[0]
	_place(0, STRAIGHT, 0.0, 18.0)
	_steps(1)
	var start := kart.state.transform.origin
	var velocity := kart.state.velocity
	var heading := kart.state.transform.basis.z
	_hold(SPRING)
	_press()
	assert_almost_eq(kart.state.velocity.z, velocity.z, 0.1)
	assert_almost_eq(kart.state.velocity.x, velocity.x, 0.001)
	assert_false(_race.manager.powers.is_protected(0))
	assert_false(kart.levers().untouchable)
	_driver.input.steer = 0.3
	var peak := kart.state.transform.origin.y
	var air_ticks := 0
	for i: int in 40:
		_steps(1)
		peak = maxf(peak, kart.state.transform.origin.y)
		if kart.is_grounded():
			break
		air_ticks += 1
	assert_almost_eq(peak - start.y, 1.10, 0.03)
	assert_between(air_ticks, 24, 29, "normal suspension takes over at touchdown")
	assert_true(kart.is_grounded())
	assert_true(kart.state.effects.is_empty())
	assert_gt(heading.angle_to(kart.state.transform.basis.z), 0.02, "normal steering while airborne")


func test_a_trap_a_shot_and_oil_hit_at_road_height_and_pass_below_the_spring() -> void:
	await _start()
	var manager := _race.manager
	for item: ItemDef in [TRAP, SHOT, OIL]:
		for hop: bool in [false, true]:
			manager.powers.hazards.clear()
			_place(0, STRAIGHT, 0.0, 18.0)
			_steps(1)
			var kart := _race.karts[0]
			var at := manager.track_distance(0)
			var hazard := _hazard(item, at + (13.0 if item == SHOT else 4.3), 0.0, item == SHOT)
			assert_not_null(hazard)
			if hop:
				_hold(SPRING)
				_press()
			else:
				_steps(1)
			_steps(25)
			if item == OIL:
				assert_almost_eq(kart.levers().grip_factor, 1.0 if hop else 0.25, 0.001, item.display_name)
				assert_almost_eq(kart.levers().steer_factor, 1.0 if hop else 0.5, 0.001, item.display_name)
			else:
				assert_eq(kart.is_spinning(), not hop, item.display_name)
				assert_eq(manager.powers.hazards.has(hazard), hop, "a missed hazard stays in play")


func test_a_shot_that_meets_the_chassis_before_clearance_still_hits() -> void:
	await _start()
	var manager := _race.manager
	_hold(SPRING)
	_hazard(SHOT, manager.track_distance(0) + 2.0, 0.0, true)
	_press()
	_steps(2)
	assert_true(_race.karts[0].is_spinning())
	assert_true(manager.powers.is_springing(0), "the hit came during the real hop")


func test_the_spring_lifts_a_kart_with_its_suspension_compressed() -> void:
	await _start()
	var kart := _race.karts[0]
	var state := kart.capture_state()
	state.transform.origin.y -= 0.23
	state.velocity.y = -2.0
	kart.restore_state(state)
	_hold(SPRING)
	_press()
	_steps(1)
	assert_true(_race.manager.powers.is_springing(0))
	assert_false(kart.is_grounded())
	assert_gt(SpringEffect.underside(kart, Vector3.UP), 0.75)


func test_spring_and_double_can_arm_in_air_and_jump_on_touchdown() -> void:
	await _start()
	var manager := _race.manager
	var kart := _race.karts[0]
	# Arming a single Spring while airborne never refuses and fires right at touchdown.
	var airborne := kart.capture_state()
	airborne.transform.origin.y += 1.6
	airborne.grounded = false
	kart.restore_state(airborne)
	_hold(SPRING)
	assert_true(manager.powers.can_fire(0, SPRING), "never refused in air")
	_press()
	assert_null(manager.items.held[0])
	assert_true(kart.state.effects.any(func(running: RunningEffect) -> bool:
		return running.effect is SpringEffect and running.count == 0), "armed mid-air waiting for ground")
	for i: int in 90:
		if kart.is_grounded():
			break
		_steps(1)
	assert_true(kart.is_grounded(), "touches down before the armed spring fires")
	_steps(2)
	assert_false(kart.is_grounded(), "launched upward automatically on touchdown")
	for i: int in 90:
		if kart.is_grounded() and not manager.powers.is_springing(0):
			break
		_steps(1)

	# Double Spring: pressing 2nd charge while still airborne from 1st arms re-jump on landing.
	_place(0, STRAIGHT)
	_steps(1)
	_hold(DOUBLE)
	_press()
	_steps(4)
	assert_false(kart.is_grounded(), "still airborne from 1st jump")
	_press()
	assert_eq(manager.items.uses_left[0], 0, "2nd charge consumed immediately in mid-air")
	assert_null(manager.items.usable_item(0))
	var re_jumped := false
	for i: int in 45:
		_steps(1)
		if i > 15 and kart.state.velocity.y > 4.0:
			re_jumped = true
			break
	assert_true(re_jumped, "armed 2nd spring jumps immediately upon landing")


func _oval() -> TrackDef:
	var circuit := TrackDef.new()
	circuit.road_width = 7.0
	circuit.shoulder_width = 0.0
	circuit.wall_height = 0.65
	for i: int in 2:
		var straight := TrackSegment.new()
		straight.length = 35.0
		var turn := TrackSegment.new()
		turn.angle = 180.0
		turn.radius = 8.0
		circuit.segments.append_array([straight, turn])
	return circuit


func test_the_hop_ends_before_the_inside_grass_and_cannot_clear_the_outside_wall() -> void:
	await _start(null, _oval())
	var manager := _race.manager
	var kart := _race.karts[0]
	var path := _race.track.path
	var half_width := _race.track.definition.road_width * 0.5
	for side: float in [-1.0, 1.0]:
		_place(0, 42.0, side * 0.5, 17.0, -side * 0.85)
		_steps(1)
		_hold(SPRING)
		_press()
		assert_true(manager.powers.is_springing(0))
		var peak := 0.0
		var last_in_air := 0
		for i: int in 35:
			_steps(1)
			var origin := kart.state.transform.origin
			var along := manager.track_distance(0)
			var across := path.lateral_offset(origin, along, manager.track_route(0))
			var bottom := SpringEffect.underside(kart, Vector3.UP)
			peak = maxf(peak, bottom)
			if manager.powers.is_springing(0):
				last_in_air = i + 1
				assert_lt(absf(across), half_width, "airborne chassis inside the paved curve")
			if side == -1.0:
				assert_gt(across, -half_width, "outside wall stays between the kart and the grass")
		assert_gt(peak, _race.track.definition.wall_height, "rise could otherwise clear this wall")
		assert_between(last_in_air, 3, 22, "the bend shortens the hop on side %s" % side)


func test_bot_keeps_the_spring_for_a_danger_it_cannot_dodge_sideways() -> void:
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	await _start(skill)
	var manager := _race.manager
	var used: Array[int] = []
	manager.items.item_used.connect(func(index: int, item: ItemDef) -> void:
		if index == 0 and item == SPRING:
			used.append(manager.tick))
	for item: ItemDef in [SHOT, TRAP]:
		_place(0, STRAIGHT, 0.0, 19.0)
		_hold(SPRING)
		_steps(1)
		var at := manager.track_distance(0)
		_hazard(item, at + 12.0, 4.0, item == SHOT)
		_steps(17)
		assert_same(manager.items.usable_item(0), SPRING, "an off-line danger leaves room")
		manager.powers.hazards.clear()
		_place(0, STRAIGHT, 0.0, 19.0)
		_steps(1)
		at = manager.track_distance(0)
		var hazard := _hazard(item, at + (22.0 if item == SHOT else 9.0), 0.0, item == SHOT)
		_steps(32)
		assert_null(manager.items.usable_item(0), "the bot used it for " + item.display_name)
		assert_false(_race.karts[0].is_spinning(), "it cleared " + item.display_name)
		assert_true(manager.powers.hazards.has(hazard))
		manager.powers.hazards.clear()
	assert_eq(used.size(), 2)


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
	# This seed provides an actual spring dodge with rear aiming enabled.
	var race := Lab.build(self, slots, 5, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(2)
	var inputs: Array = [[], [], [], [], [], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var airborne_ticks := 0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(125.0):
		manager.step()
		var tick_data: Array = [manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			(inputs[i] as Array).append(manager.get_input(i).copy())
			tick_data.append(race.karts[i].state.to_array())
			var item := manager.items.held[i]
			tick_data.append(item.display_name if item != null else "")
			airborne_ticks += int(manager.powers.is_springing(i))
		for hazard: RacePowers.Hazard in manager.powers.hazards:
			tick_data.append([hazard.id, hazard.position, hazard.end_tick])
		hashes.update(var_to_bytes(tick_data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "airborne_ticks": airborne_ticks, "finished": finished}


func test_a_race_with_the_spring_matches_the_same_seed_and_the_replay() -> void:
	var first: Dictionary = await _record()
	gut.p("Ticks en l’air avec le Ressort : %d" % first["airborne_ticks"])
	assert_true(first["finished"])
	assert_gt(int(first["airborne_ticks"]), 0)
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["hash"], first["hash"])
	assert_eq(replay["hash"], first["hash"])
