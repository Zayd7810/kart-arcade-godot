extends GutTest
## The Rocket (lot 1 of items, docs §5.3): a turbo whose autopilot brick
## (AutopilotEffect) takes over the kart's commands while it lasts and drives
## it along the road, bends, banked turns, jumps, ice and fork included,
## whatever its player does; the item and ulti buttons stay the player's,
## the player gets the kart back at its end, and a hit ends it. Its strong
## version lasts longer and, four times heavier, pushes the karts on its way
## aside. Both are files. The bots fire it where the road suits an
## autopilot (not before the pendulum), and a race with rockets stays the
## same with the same seed, and when replayed.
## Karts are put by hand and the race runs without laps, as in test_powers.

const Lab := preload("res://tests/support/race_lab.gd")
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
const SUPER_ROCKET: ItemDef = preload("res://items/objets/fusee_super.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")


## Drives with whatever input the test sets.
class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _drivers: Array[Driver] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


## `count` karts driven by hand on `circuit`, racing with no laps to count.
func _rocket_race(count: int, circuit: TrackDef = Lab.CIRCUIT) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		var driver := Driver.new()
		_drivers.append(driver)
		slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver))
	_race = Lab.build(self, slots, 1, Lab.ITEMS, circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	return manager


## Puts kart `index` on the centre line `distance` metres along, `offset`
## to its right, facing the way round at `speed`, and lets the referee see
## it there (one tick).
func _put(index: int, distance: float, offset: float = 0.0, speed: float = 0.0, settle: bool = true) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height()))
	var state := kart.capture_state()
	state.velocity = -state.transform.basis.z * speed
	kart.restore_state(state)
	if settle:
		_race.manager.step()


func _offset(index: int) -> float:
	var manager := _race.manager
	return _race.track.path.lateral_offset(_race.karts[index].state.transform.origin,
			manager.track_distance(index), manager.track_route(index))


func _steps(seconds: float) -> void:
	for i: int in Simulation.ticks(seconds):
		_race.manager.step()


func test_the_rocket_and_its_strong_version_are_files_of_bricks() -> void:
	assert_eq(ROCKET.family, ItemDef.Family.BOOST)
	assert_same(ROCKET.strong_version, SUPER_ROCKET)
	assert_null(SUPER_ROCKET.strong_version, "a strong version has none of its own")
	for rocket: ItemDef in [ROCKET, SUPER_ROCKET]:
		var autopilot: AutopilotEffect = null
		for effect: PowerEffect in rocket.effects:
			if effect is AutopilotEffect:
				autopilot = effect
		assert_not_null(autopilot, "%s: an autopilot" % rocket.display_name)
		assert_almost_eq(autopilot.duration, rocket.boost_time(), 0.001, "as long as its boost")
		assert_true(autopilot.ends_on_hit, "a hit ends it")
		assert_gt(autopilot.aura_color.a, 0.0, "seen round the kart")
		assert_eq(rocket.bot_moment, PowerDef.BotMoment.ROAD_AHEAD)
	assert_almost_eq(ROCKET.boost_time(), 1.5, 0.001, "the base version, short: fit for the leader")
	assert_gt(SUPER_ROCKET.boost_time(), ROCKET.boost_time())
	var heavier := false
	for effect: PowerEffect in SUPER_ROCKET.effects:
		if effect is LeverEffect and (effect as LeverEffect).levers.weight_factor > 1.0:
			heavier = true
	assert_true(heavier, "the strong one pushes the karts aside")
	for rules: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_true(rules.items.has(ROCKET), "%s hands it out" % rules.display_name)
		assert_false(rules.items.has(SUPER_ROCKET), "strong versions come through the normal one")


## From every 50 m of both circuits, at a third of the road's width to one
## side, the middle or the other side in turn, launched at 20 m/s, its
## player steering hard left, braking and drifting all along: the strong
## rocket (4 s) keeps the kart on the road (no more than a kart's width
## over its edge), never puts it back on the road, and goes a good way
## (it slows down for the ice).
func test_the_autopilot_drives_along_the_road_whatever_the_player_does() -> void:
	for circuit: TrackDef in [Lab.CIRCUIT, LIMITS]:
		# Test road following independently of being struck by the pendulum.
		var road := circuit.duplicate() as TrackDef
		road.obstacles = []
		var manager: RaceManager = await _rocket_race(1, road)
		_drivers[0].input = KartInput.create(0.0, 1.0, -1.0, true)
		var respawns := [0]
		manager.kart_respawned.connect(func(_slot: int) -> void: respawns[0] += 1)
		var path := _race.track.path
		var edge := circuit.road_width * 0.5 + _race.karts[0].stats.chassis_size.x
		var worst := 0.0
		var shortest := INF
		var start := 0.0
		var k := 0
		while start < path.total_length:
			_put(0, start, (k % 3 - 1) * circuit.road_width / 6.0, 20.0)
			var from := manager.track_distance(0)
			manager.powers.fire(0, SUPER_ROCKET)
			for t: int in Simulation.ticks(4.0) - 1:
				manager.step()
				worst = maxf(worst, absf(_offset(0)))
			shortest = minf(shortest, fposmod(manager.track_distance(0) - from, path.total_length))
			start += 50.0
			k += 1
		gut.p("%s : plus loin du milieu %.1f m, trajet le plus court %.0f m en 4 s" % [circuit.display_name, worst, shortest])
		assert_lt(worst, edge, "%s: on the road all along" % circuit.display_name)
		assert_eq(respawns[0], 0, "%s: never put back on the road" % circuit.display_name)
		# The slowest: into the icy Virage 3 of the limits circuit, which it
		# slows down for (about 18 m/s).
		assert_gt(shortest, 70.0, "%s: always a good way along" % circuit.display_name)
		_race.dispose()
		_race = null
		_drivers.clear()
		await wait_physics_frames(2)


func test_the_player_keeps_the_buttons_and_gets_the_kart_back_at_its_end() -> void:
	var manager: RaceManager = await _rocket_race(1)
	_put(0, 10.0, 0.0, 15.0)
	_drivers[0].input = KartInput.create(0.0, 0.0, -1.0, false, false, true)
	manager.powers.fire(0, ROCKET)
	manager.step()
	assert_true(manager.powers.is_taken_over(0))
	var taken := manager.get_input(0)
	assert_ne(taken.steer, -1.0, "the autopilot steers")
	assert_eq(taken.throttle, 1.0, "accelerator down on the straight")
	assert_true(taken.use_ability, "the ulti button stays the player's")
	_steps(ROCKET.boost_time())
	assert_false(manager.powers.is_taken_over(0), "over after its time")
	manager.step()
	assert_true(manager.get_input(0).equals(_drivers[0].input), "the player drives again")


func test_a_hit_ends_the_rocket() -> void:
	var manager: RaceManager = await _rocket_race(1)
	_put(0, 10.0, 0.0, 15.0)
	manager.powers.fire(0, SUPER_ROCKET)
	_steps(0.5)
	assert_true(manager.powers.is_taken_over(0))
	_race.karts[0].spin_out(Simulation.ticks(1.0))
	manager.step()
	assert_false(manager.powers.is_taken_over(0), "the autopilot is gone")
	assert_false(_race.karts[0].is_boosting(), "and the boost with it")


## Kart 1 waits on the start straight, kart 0 comes from behind in its
## place under `rocket`: kart 1's push aside, and the speed kart 0 keeps.
func _push(rocket: ItemDef) -> Vector2:
	var manager: RaceManager = await _rocket_race(2)
	_put(1, 40.0, 1.0)
	_put(0, 0.0, 1.0, 25.0)
	var waiting := _race.karts[1].state.transform.origin
	manager.powers.fire(0, rocket)
	var fastest := 0.0
	var slowest_after := INF
	for t: int in Simulation.ticks(1.4):
		manager.step()
		fastest = maxf(fastest, _race.karts[0].get_forward_speed())
		if manager.track_distance(0) > 40.0:
			slowest_after = minf(slowest_after, _race.karts[0].get_forward_speed())
	var pushed := _race.karts[1].state.transform.origin.distance_to(waiting)
	_race.dispose()
	_race = null
	_drivers.clear()
	await wait_physics_frames(2)
	return Vector2(pushed, slowest_after / fastest)


func test_the_super_rocket_pushes_the_karts_on_its_way_aside() -> void:
	var plain: Vector2 = await _push(ROCKET)
	var strong: Vector2 = await _push(SUPER_ROCKET)
	gut.p("Fusée : kart poussé de %.1f m, vitesse gardée %.0f %% ; Super fusée : %.1f m, %.0f %%"
			% [plain.x, plain.y * 100.0, strong.x, strong.y * 100.0])
	assert_gt(strong.x, plain.x * 1.25, "the heavier rocket pushes the kart further")
	assert_gt(strong.y, plain.y, "and keeps more of its speed")
	assert_gt(strong.y, 0.8, "barely slowed down")


## A Medium bot alone gets `item` `before` metres before the pendulum of the
## limits circuit, up to speed: where it used it, in metres before the
## pendulum (negative: past it), INF if it did not within 12 s.
func _used_before_pendulum(item: ItemDef, before: float) -> float:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, skill)]
	_race = Lab.build(self, slots, 5, ItemRules.new(), LIMITS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	var pendulum := LIMITS.obstacles[0].distance
	_put(0, pendulum - before - 60.0, 0.0, 20.0, false)
	(slots[0].input_source as BotInputSource).begin(manager, 0)
	while manager.track_distance(0) < pendulum - before:
		manager.step()
	var items := manager.items
	items.held[0] = item
	items.uses_left[0] = item.uses
	items.ready_ticks[0] = manager.tick
	var used := [INF]
	items.item_used.connect(func(_slot: int, _item: ItemDef) -> void:
		if used[0] == INF:
			used[0] = pendulum - manager.track_distance(0))
	var last := manager.tick + Simulation.ticks(12.0)
	while used[0] == INF and manager.tick < last:
		manager.step()
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return used[0]


func test_a_bot_fires_its_rocket_where_the_autopilot_will_not_meet_the_pendulum() -> void:
	var reach := (KartStats.new().max_speed + KartStats.new().boost_speed_bonus) * ROCKET.boost_time()
	var near: float = await _used_before_pendulum(ROCKET, 30.0)
	var far: float = await _used_before_pendulum(ROCKET, reach + 60.0)
	gut.p("Fusée reçue 30 m avant le pendule : lancée à %.0f m de lui ; reçue %.0f m avant : lancée à %.0f m"
			% [near, reach + 60.0, far])
	assert_lt(near, 0.0, "not before the pendulum: past it")
	assert_gt(far, reach, "far enough before it: fired at once, the autopilot past nothing")


## Items for the race of 8 bots: the rocket alone in the boost family, so
## that every boost box gives it (or its strong version), a projectile and
## a trap beside it; no decks.
func _rocket_rules() -> ItemRules:
	var rules := ItemRules.new()
	rules.items.assign([ROCKET, PROJECTILE, TRAP])
	return rules


## Every kart's state after every tick of a one-lap race of 8 bots with
## `rules`, the inputs they got, and the uses of each item; with `replay`
## (the recording of such a race), the recorded inputs drive the karts.
func _record(race_seed: int, rules: ItemRules, replay: Dictionary = {}) -> Dictionary:
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		if replay.is_empty():
			slots.append(PlayerSlot.bot(i, Lab.MEDIUM))
		else:
			var frames: Array[KartInput] = []
			frames.assign(replay["inputs"][i])
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames)))
	_race = Lab.build(self, slots, race_seed, rules)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	var uses: Dictionary[String, int] = {}
	manager.items.item_used.connect(func(_slot: int, item: ItemDef) -> void:
		uses[item.display_name] = uses.get(item.display_name, 0) + 1)
	var taken_over := [0]
	var states: Array = []
	var inputs: Array = []
	for i: int in 8:
		inputs.append([])
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(70.0):
		manager.step()
		var tick_states: Array = []
		for i: int in 8:
			tick_states.append(_race.karts[i].capture_state().to_array())
			(inputs[i] as Array).append(manager.get_input(i).copy())
			if manager.powers.is_active() and manager.powers.is_taken_over(i):
				taken_over[0] += 1
		states.append(tick_states)
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"states": states, "inputs": inputs, "uses": uses, "finished": finished, "taken_over": taken_over[0]}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_a_race_with_rockets_is_the_same_again_and_when_replayed() -> void:
	var rules := _rocket_rules()
	var original: Dictionary = await _record(31, rules)
	gut.p("Utilisations : %s ; %.1f s de pilote automatique en tout" % [original["uses"], original["taken_over"] * Simulation.DT])
	assert_true(original["finished"], "every kart home")
	assert_gt(int((original["uses"] as Dictionary).get(ROCKET.display_name, 0)), 0, "the bots fired rockets")
	assert_gt(int(original["taken_over"]), 0, "karts were driven by the autopilot")
	var again: Dictionary = await _record(31, rules)
	assert_eq(_first_difference(original["states"], again["states"]), -1, "first tick that differs (-1: none)")
	var replayed: Dictionary = await _record(31, rules, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"first tick that differs once the bots are replaced by their inputs (-1: none)")
