extends GutTest
## The Wall (lot 1 of items, docs §5.3): a solid obstacle brick (WallEffect),
## a carrier of the socket of its own (RacePowers.Wall). The base version
## stands across a third of the road, 1 m thick, just behind the kart that
## put it, on its side; it lasts 10 s or 3 chocs. A kart that runs into it
## goes through the gate and keeps 40 % of its speed, with no spin-out; it
## never goes through. Hazards running along the road stop there. The
## strong version, the Big wall, stands across half the road, 15 s or 5
## chocs. The bots put it when a kart follows them or a hazard comes from
## behind, and go round every wall; a race with walls stays the same with
## the same seed, and when replayed.
## Karts are put by hand and the race runs without laps, as in test_powers.

const Lab := preload("res://tests/support/race_lab.gd")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const BIG_WALL: ItemDef = preload("res://items/objets/mur_grand.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")


## Drives with whatever input the test sets.
class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


## Places set by the test, kept as they are.
class Standings:
	extends RaceProgress

	func has_finished(_index: int) -> bool:
		return false

	func update(_tick: int, _from: PackedVector3Array, _to: PackedVector3Array,
			_along: PackedFloat64Array, _driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
		return PackedInt32Array()


var _race: Lab.Race
var _drivers: Array[Driver] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


## Karts driven by hand (or `slots`) on the grey circuit (or `circuit`),
## racing with no laps to count, in the places `places` (1 the leader).
func _wall_race(places: Array[int], slots: Array[PlayerSlot] = [], circuit: TrackDef = Lab.CIRCUIT) -> RaceManager:
	if slots.is_empty():
		for i: int in places.size():
			var driver := Driver.new()
			_drivers.append(driver)
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver))
	_race = Lab.build(self, slots, 3, Lab.ITEMS, circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	var standings := Standings.new(manager.checkpoints, 1, places.size(), 0)
	standings.places = PackedInt32Array(places)
	manager.progress = standings
	return manager


## Puts kart `index` on the centre line `distance` metres along, `offset`
## to its right, facing the way round at `speed`, and lets the referee see
## it there (one tick) when `settle`.
func _put(index: int, distance: float, offset: float = 0.0, speed: float = 0.0, settle: bool = true) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height()))
	var state := kart.capture_state()
	state.velocity = -state.transform.basis.z * speed
	kart.restore_state(state)
	if settle:
		_race.manager.step()


## Moves kart `index` there at `speed`, keeping what lasts on it (place()
## would not).
func _move(index: int, distance: float, offset: float = 0.0, speed: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	var state := kart.capture_state()
	state.transform = Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height())
	state.velocity = -frame.basis.z * speed
	state.spin_ticks = 0
	kart.restore_state(state)


func _steps(seconds: float) -> void:
	for i: int in Simulation.ticks(seconds):
		_race.manager.step()


## Kart 1 puts a wall of `power` at `distance` along, `offset` across, then
## goes far away (the wall stays).
func _wall_at(power: ItemDef, distance: float, offset: float = 0.0) -> RacePowers.Wall:
	var length := _race.track.path.total_length
	_put(1, distance, offset)
	_race.manager.powers.fire(1, power)
	var wall: RacePowers.Wall = _race.manager.powers.walls[-1]
	_put(1, fposmod(distance + length * 0.5, length), 0.0, 0.0, false)
	return wall


## Speed of kart `index` over the road.
func _speed(index: int) -> float:
	var velocity := _race.karts[index].state.velocity
	return Vector2(velocity.x, velocity.z).length()


## Kart `index`'s middle in `wall`'s frame: x across the road, y along it
## (backward), seen from above.
func _in_frame(wall: RacePowers.Wall, index: int) -> Vector2:
	var rel := _race.karts[index].state.transform.origin - wall.frame.origin
	return Vector2(rel.dot(wall.frame.basis.x), rel.dot(wall.frame.basis.z))


## Kart `index`'s middle is in `wall` (it went through).
func _inside(wall: RacePowers.Wall, index: int) -> bool:
	var at := _in_frame(wall, index)
	return absf(at.x) < wall.half_width() and absf(at.y) < wall.effect.thickness * 0.5


## Every kart_hit and strike_stopped of the race, as [victim, sender].
func _told(manager: RaceManager) -> Dictionary:
	var told := {"hits": [], "stopped": []}
	manager.powers.kart_hit.connect(func(victim: int, by: int) -> void: (told["hits"] as Array).append([victim, by]))
	manager.powers.strike_stopped.connect(func(victim: int, by: int) -> void:
		(told["stopped"] as Array).append([victim, by]))
	return told


## Kart 0 driven at full throttle, straight, from 15 m before `wall` at 25
## m/s, at `offset`, for `seconds`: its speed over the road just before and
## just after its first choc (NAN if none), whether it ever went through,
## whether it ever spun out, and how far along it got (from the wall).
func _run_into(wall: RacePowers.Wall, offset: float, seconds: float = 2.0) -> Dictionary:
	var manager := _race.manager
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	_move(0, wall.along - 15.0, offset, 25.0)
	var hits_before := wall.hits_left
	var before := NAN
	var after := NAN
	var through := false
	var spun := false
	for t: int in Simulation.ticks(seconds):
		var speed := _speed(0)
		manager.step()
		if is_nan(after) and wall.hits_left < hits_before:
			before = speed
			after = _speed(0)
		through = through or _inside(wall, 0)
		spun = spun or _race.karts[0].is_spinning()
	var length := _race.track.path.total_length
	return {"before": before, "after": after, "through": through, "spun": spun,
			"past": wrapf(manager.track_distance(0) - wall.along, -length * 0.5, length * 0.5)}


func test_the_wall_and_the_big_wall_are_files_of_a_wall_brick() -> void:
	assert_eq(WALL.family, ItemDef.Family.DEFENCE)
	assert_same(WALL.strong_version, BIG_WALL)
	assert_null(BIG_WALL.strong_version)
	var road := Lab.CIRCUIT.road_width
	var wall := WALL.wall()
	assert_not_null(wall)
	assert_between(wall.width_share * road, 4.3, 4.8, "a third of the road, about 4.5 m")
	assert_almost_eq(wall.thickness, 1.0, 0.001)
	assert_almost_eq(wall.duration, 10.0, 0.001)
	assert_eq(wall.hits, 3)
	assert_almost_eq(wall.speed_kept, 0.4, 0.001)
	var big := BIG_WALL.wall()
	assert_almost_eq(big.width_share, 0.5, 0.001, "half the road")
	assert_almost_eq(big.duration, 15.0, 0.001)
	assert_eq(big.hits, 5)
	assert_almost_eq(big.speed_kept, 0.4, 0.001)
	for power: ItemDef in [WALL, BIG_WALL]:
		assert_lt(power.wall().width_share, 1.0, "never the whole road")
		assert_false(power.unparried)
		assert_eq(power.bot_moment, PowerDef.BotMoment.WALL_BEHIND)
		assert_true(power.wall().counts_as_hit(), "running into it is a hit")
	for rules: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_true(rules.items.has(WALL), "%s hands it out" % rules.display_name)
		assert_true(rules.gives_strong(WALL), "and its strong version")


func test_it_stands_just_behind_the_kart_on_its_side_and_never_across_the_whole_road() -> void:
	var manager: RaceManager = await _wall_race([1, 2])
	var path := _race.track.path
	var kart := _race.karts[0]
	var behind := kart.stats.chassis_size.z * 0.5 + RacePowers.LAUNCH_GAP + 0.5
	var road_half := Lab.CIRCUIT.road_width * 0.5
	for offset: float in [-3.0, 0.0, 4.0, 6.5]:
		_put(0, 200.0, offset)
		var along := manager.track_distance(0)
		manager.powers.fire(0, WALL)
		var wall: RacePowers.Wall = manager.powers.walls[-1]
		assert_almost_eq(wall.along, along - behind / path.stretch_at(along), 0.05, "just behind it")
		assert_almost_eq(wall.high - wall.low, Lab.CIRCUIT.road_width * WALL.wall().width_share, 0.01)
		var bound := road_half - 2.31 - RacePowers.WALL_EDGE_ROOM
		assert_almost_eq((wall.low + wall.high) * 0.5, clampf(offset, -bound, bound), 0.05,
				"on its side, a way round left at each end")
		assert_gte(wall.low, -road_half + RacePowers.WALL_EDGE_ROOM - 0.001)
		assert_lte(wall.high, road_half - RacePowers.WALL_EDGE_ROOM + 0.001)
		assert_eq(wall.owner, 0)
		assert_eq(wall.hits_left, 3)
		assert_eq(wall.end_tick - wall.born_tick, Simulation.ticks(10.0))
	manager.powers.fire(0, BIG_WALL)
	var big: RacePowers.Wall = manager.powers.walls[-1]
	assert_almost_eq(big.high - big.low, road_half, 0.01, "half the road")
	assert_almost_eq((big.low + big.high) * 0.5, clampf(6.5, -maxf(road_half * 0.5 - RacePowers.WALL_EDGE_ROOM, 0.0),
			maxf(road_half * 0.5 - RacePowers.WALL_EDGE_ROOM, 0.0)), 0.05, "the big one, nearer the middle")
	assert_eq(big.hits_left, 5)
	assert_eq(big.end_tick - big.born_tick, Simulation.ticks(15.0))


func test_a_kart_that_runs_into_it_keeps_40_percent_of_its_speed_without_spinning_and_never_goes_through() -> void:
	var manager: RaceManager = await _wall_race([1, 2])
	var told := _told(manager)
	# On straights. Near its end: 40 % of its speed is enough to slide past it.
	var wall := _wall_at(WALL, 365.0)
	var run := _run_into(wall, 2.4)
	# Right in its middle: it slides past its end faster.
	var middle_wall := _wall_at(WALL, 615.0)
	var middle := _run_into(middle_wall, 0.0)
	gut.p("Choc près du bout à %.1f m/s : %.1f m/s après (%.0f %%) ; au milieu : %.1f m/s après (%.0f %%), %.1f m après le mur au bout de 2 s"
			% [run["before"], run["after"], 100.0 * run["after"] / run["before"], middle["after"],
			100.0 * middle["after"] / middle["before"], middle["past"]])
	for done: Dictionary in [run, middle]:
		assert_false(is_nan(float(done["after"])), "it ran into it")
		assert_between(float(done["after"]) / float(done["before"]), 0.38, 0.85,
				"40 % of its speed kept, more to slide past the end, never as fast as it came")
		assert_gt(float(done["past"]), 5.0, "and on its way")
		assert_false(done["spun"], "no spin-out")
		assert_false(done["through"], "never through the wall")
	assert_eq(told["hits"], [[0, 1], [0, 1]], "a hit each, from the kart that put the wall")
	assert_eq(wall.hits_left, 2, "pressed against it, one choc only")
	# The rule itself, for a kart going straight at its face at 35 m/s.
	var powers := manager.powers
	var kart := _race.karts[0]
	var basis := wall.frame.basis
	var kept := WALL.wall().speed_kept
	var near := powers._deflect(kart, wall, -basis.z * 35.0, basis.z, wall.half_width(), kept)
	assert_almost_eq(near.dot(basis.x), 35.0 * kept, 0.01, "near its end: 40 %, toward that end")
	assert_almost_eq(near.dot(basis.z), RacePowers.WALL_REBOUND, 0.01, "and a little away from it")
	var needed := sqrt(2.0 * kart.stats.max_grip * (wall.half_width() + kart.stats.chassis_size.x * 0.5
			+ RacePowers.WALL_CLEARANCE - 0.1))
	var mid := powers._deflect(kart, wall, -basis.z * 30.0, basis.z, -0.1, kept)
	assert_almost_eq(mid.dot(basis.x), -needed, 0.01, "in its middle: toward the nearer end, enough to get past it")
	var slow := powers._deflect(kart, wall, -basis.z * 8.0, basis.z, 0.0, kept)
	assert_almost_eq(slow.dot(basis.x), 8.0, 0.01, "never faster than it came")
	var glancing := powers._deflect(kart, wall, (-basis.z + basis.x * 1.5).normalized() * 30.0, basis.z, -1.0, kept)
	assert_gt(glancing.dot(basis.x), 0.0, "coming along the face toward the far end: that way")
	# Beside the wall, on the other half of the road: nothing.
	var wall_2 := _wall_at(WALL, 600.0, -4.0)
	var beside := _run_into(wall_2, 4.0)
	assert_true(is_nan(float(beside["after"])), "beside it, no choc")
	assert_gt(float(beside["past"]), 20.0, "and on its way")
	assert_eq(wall_2.hits_left, 3)


## Kart 0 shoved into `wall` at 6 m/s from just before it, for one tick.
func _shove(wall: RacePowers.Wall, from: float) -> void:
	var kart := _race.karts[0]
	_move(0, wall.along - from, (wall.low + wall.high) * 0.5)
	var state := kart.capture_state()
	state.velocity = -wall.frame.basis.z * 6.0
	kart.restore_state(state)
	_race.manager.step()


func test_a_kart_kept_against_it_makes_one_choc_until_it_leaves_it() -> void:
	var manager: RaceManager = await _wall_race([1, 2])
	var wall := _wall_at(BIG_WALL, 300.0)
	var touching := wall.effect.thickness * 0.5 + _race.karts[0].stats.chassis_size.z * 0.5 - 0.05
	_shove(wall, touching)
	assert_eq(wall.hits_left, 4, "a choc")
	for k: int in 5:
		_shove(wall, touching)
	assert_eq(wall.hits_left, 4, "still against it: no new choc")
	_shove(wall, touching + 3.0)
	_shove(wall, touching)
	assert_eq(wall.hits_left, 3, "away from it, then into it again: a new choc")
	assert_true(manager.powers.walls.has(wall))


func test_it_goes_after_its_chocs_or_its_time() -> void:
	var manager: RaceManager = await _wall_race([1, 2])
	var wall := _wall_at(WALL, 300.0)
	for k: int in 3:
		assert_true(manager.powers.walls.has(wall), "still there after %d chocs" % k)
		_run_into(wall, 0.0, 0.6)
	assert_eq(wall.hits_left, 0)
	assert_false(manager.powers.walls.has(wall), "gone after its third choc")
	var other := _wall_at(WALL, 600.0)
	_put(0, 100.0)
	_steps(9.8)
	assert_true(manager.powers.walls.has(other), "there for 10 s")
	_steps(0.3)
	assert_false(manager.powers.walls.has(other), "and no more")


func test_a_shield_or_an_untouchable_kart_keeps_its_speed_but_does_not_go_through_and_a_ghost_does() -> void:
	var manager: RaceManager = await _wall_race([1, 2])
	var told := _told(manager)
	var plain: Dictionary = {}
	var wall := _wall_at(BIG_WALL, 300.0)
	plain = _run_into(wall, 1.0, 0.8)
	var shield := ShieldEffect.new()
	var guard := PowerDef.new()
	guard.effects = [shield]
	manager.powers.fire(0, guard)
	var shielded := _run_into(wall, 1.0, 0.8)
	assert_eq(told["stopped"], [[0, 1]], "the shield stopped the choc")
	assert_false(manager.powers.is_protected(0), "and is spent")
	var untouchable := LeverEffect.new()
	untouchable.levers = KartLevers.new()
	untouchable.levers.untouchable = true
	untouchable.duration = 5.0
	var star := PowerDef.new()
	star.effects = [untouchable]
	manager.powers.fire(0, star)
	var passing := _run_into(wall, 1.0, 0.8)
	gut.p("Juste après le choc : %.1f m/s sans rien, %.1f avec bouclier, %.1f intouchable (avant : %.1f)"
			% [plain["after"], shielded["after"], passing["after"], plain["before"]])
	assert_eq(told["hits"], [[0, 1]], "only the first choc landed")
	for run: Dictionary in [shielded, passing]:
		assert_gt(float(run["after"]), float(run["before"]) * 0.9, "its speed kept, turned along the wall")
		assert_false(run["through"], "but not through")
		assert_false(run["spun"])
	assert_eq(wall.hits_left, 2, "three chocs on a big wall")
	manager.powers.end_effect(0, _race.karts[0].state.effects[0])
	var ghost := LeverEffect.new()
	ghost.levers = KartLevers.new()
	ghost.levers.ghost = true
	ghost.duration = 5.0
	var phantom := PowerDef.new()
	phantom.effects = [ghost]
	manager.powers.fire(0, phantom)
	var through := _run_into(wall, 1.0, 1.5)
	assert_true(is_nan(float(through["after"])), "a ghost meets nothing")
	assert_gt(float(through["past"]), 10.0, "it went through")


func test_its_own_wall_slows_the_kart_that_put_it_without_a_hit() -> void:
	var manager: RaceManager = await _wall_race([1, 2])
	var told := _told(manager)
	_put(1, 900.0)
	_put(0, 365.0)
	manager.powers.fire(0, WALL)
	var wall: RacePowers.Wall = manager.powers.walls[-1]
	var run := _run_into(wall, 2.4)
	assert_between(float(run["after"]) / float(run["before"]), 0.38, 0.85, "solid for its owner too")
	assert_false(run["through"])
	assert_eq(told["hits"], [], "no hit on oneself")


func test_hazards_running_along_the_road_stop_at_it_and_wear_it_down() -> void:
	var manager: RaceManager = await _wall_race([1, 2])
	var wall := _wall_at(WALL, 300.0)
	_put(0, 260.0)
	manager.powers.fire(0, PROJECTILE)
	var shot: RacePowers.Hazard = manager.powers.hazards[-1]
	_steps(2.0)
	assert_false(manager.powers.hazards.has(shot), "stopped by the wall")
	assert_eq(wall.hits_left, 2, "a choc")
	var length := _race.track.path.total_length
	assert_lt(wrapf(shot.along - wall.along, -length * 0.5, length * 0.5), 0.5, "before the wall")
	# One running beside the wall goes on; a trap lying by it is left alone.
	_put(0, 260.0, 5.0)
	manager.powers.fire(0, PROJECTILE)
	var beside: RacePowers.Hazard = manager.powers.hazards[-1]
	_steps(1.2)
	assert_true(manager.powers.hazards.has(beside), "beside it, on its way")
	assert_gt(wrapf(beside.along - wall.along, -length * 0.5, length * 0.5), 5.0, "past the wall")
	assert_eq(wall.hits_left, 2)


## Seconds before a Medium bot (kart 0), at 15 m/s on the centre line, with
## a kart (1) `gap` metres ahead at `offset` driven at 0.6 throttle (or a
## projectile sent at it from behind, `shot`) uses `item`: -1 if not
## within `seconds`.
func _used_by_bot(item: ItemDef, gap: float, offset: float, places: Array[int], seconds: float,
		shot: bool = false) -> float:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM)]
	var driver := Driver.new()
	driver.input = KartInput.create(0.6, 0.0, 0.0)
	slots.append(PlayerSlot.new(1, PlayerSlot.Kind.BOT, driver))
	var manager: RaceManager = await _wall_race(places, slots)
	_put(0, 120.0, 0.0, 15.0, false)
	_put(1, 120.0 + gap, offset, 15.0)
	(slots[0].input_source as BotInputSource).begin(manager, 0)
	var items := manager.items
	items.held[0] = item
	items.uses_left[0] = item.uses
	items.ready_ticks[0] = manager.tick
	var start := manager.tick
	var used := [-1.0]
	items.item_used.connect(func(_slot: int, _item: ItemDef) -> void:
		if used[0] < 0.0:
			used[0] = (manager.tick - start) * Simulation.DT)
	if shot:
		manager.step()
		manager.powers.fire(1, PROJECTILE)
	while used[0] < 0.0 and manager.tick < start + Simulation.ticks(seconds):
		manager.step()
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return used[0]


func test_a_bot_puts_its_wall_for_a_kart_following_or_a_hazard_coming_from_behind() -> void:
	var following: float = await _used_by_bot(WALL, -8.0, 0.0, [1, 2], 12.0)
	var alone: float = await _used_by_bot(WALL, 60.0, 0.0, [2, 1], 12.0)
	var shot: float = await _used_by_bot(WALL, -40.0, 0.0, [1, 2], 12.0, true)
	gut.p("Mur posé au bout de %.1f s avec un kart derrière, %.1f s seul, %.1f s pour un projectile"
			% [following, alone, shot])
	assert_between(following, 0.0, 2.0, "a kart following in its way: at once")
	assert_true(alone < 0.0 or alone >= WALL.bot_wait_max - 0.05, "nobody behind: held as long as it may be")
	assert_between(shot, 0.0, 1.5, "a projectile coming from behind: at once")
	# Where the wall would stand matters, kart by kart.
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM)]
	slots.append(PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()))
	var manager: RaceManager = await _wall_race([1, 2], slots)
	var bot := slots[0].input_source as BotInputSource
	_put(0, 300.0, -3.0, 0.0, false)
	bot.begin(manager, 0)
	var cases := {[-8.0, -3.0]: true, [-8.0, -0.5]: true, [-8.0, 4.0]: false, [-1.5, -3.0]: false,
			[-25.0, -3.0]: false, [8.0, -3.0]: false}
	for case: Array in cases:
		_put(1, 300.0 + float(case[0]), float(case[1]))
		_put(0, 300.0, -3.0)
		assert_eq(bot._wall_pays(WALL), cases[case], "kart %.1f m along, %.1f m across" % [case[0], case[1]])


## A bot (kart 0, `skill`) driving at 20 m/s from every 100 m of the grey
## circuit meets a wall over its own place `ahead` metres ahead. Per start:
## the chocs on the wall; with `blind`, the wall is taken off the track at
## once, and the ticks the bot's middle went where it stood are counted
## instead. And how far aside it moved most for it.
func _drive_at_walls(skill: BotSkill, ahead: float, blind: bool, circuit: TrackDef = Lab.CIRCUIT,
		step: float = 100.0) -> Dictionary:
	var met := PackedInt32Array()
	var widest := 0.0
	var start := 50.0
	var length := TrackPath.of(circuit).total_length
	while start < length - 60.0:
		var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, skill)]
		slots.append(PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()))
		var manager: RaceManager = await _wall_race([1, 2], slots, circuit)
		_put(0, start, 0.0, 20.0, false)
		var bot := slots[0].input_source as BotInputSource
		bot.begin(manager, 0)
		_steps(0.5)
		# The wall on the bot's place along its line, `ahead` further on.
		var at := manager.track_distance(0) + ahead
		var line := bot.current_line()
		var line_place := _race.track.path.lateral_offset(line.points[line.closest_index(_race.track.path.frame_at(at).origin)], at)
		var wall := _wall_at(WALL, at + 2.4, line_place)
		var hits_before := wall.hits_left
		if blind:
			manager.powers.walls.clear()
		var count := 0
		for t: int in Simulation.ticks(4.0):
			manager.step()
			if blind and _inside(wall, 0):
				count += 1
			widest = maxf(widest, absf(bot._wall_shift))
		if not blind:
			count = hits_before - wall.hits_left
		met.append(count)
		_race.dispose()
		_race = null
		await wait_physics_frames(2)
		start += step
	return {"met": met, "widest": widest}


func test_a_bot_goes_round_a_wall_in_its_way() -> void:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	var blind: Dictionary = await _drive_at_walls(skill, 45.0, true)
	var seen: Dictionary = await _drive_at_walls(skill, 45.0, false)
	var crossed: PackedInt32Array = blind["met"]
	var chocs: PackedInt32Array = seen["met"]
	var blocked := 0
	var total := 0
	for k: int in crossed.size():
		if crossed[k] > 0:
			blocked += 1
		total += chocs[k]
	gut.p("Mur sur sa ligne 45 m devant, %d départs : ticks dans le mur sans le voir %s ; chocs en le voyant %s, écart le plus grand %.1f m"
			% [crossed.size(), crossed, chocs, seen["widest"]])
	assert_gt(blocked, crossed.size() / 2, "blind, its line goes through the walls")
	assert_gt(float(seen["widest"]), 2.0, "it moved aside for the walls")
	assert_eq(total, 0, "never into a wall")


## Every 150 m of the limits circuit: banked turns, a fork whose ways meet
## again, the road driven both ways, jumps.
func test_a_bot_goes_round_walls_on_the_limits_circuit() -> void:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	var seen: Dictionary = await _drive_at_walls(skill, 45.0, false, LIMITS, 150.0)
	var chocs: PackedInt32Array = seen["met"]
	var total := 0
	for count: int in chocs:
		total += count
	gut.p("Circuit des limites, mur sur sa ligne 45 m devant, %d départs : chocs %s" % [chocs.size(), chocs])
	assert_eq(total, 0, "never into a wall")


## A Medium bot at 22 m/s from every 100 m of the grey circuit, a wall
## put right in its way 8 m ahead (it cannot go round it): it runs into it
## or comes to it, then goes on. Seconds until it is 5 m past the wall.
func test_a_bot_that_cannot_go_round_a_wall_loses_little_time() -> void:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	var times: Array[float] = []
	var start := 50.0
	while start < 1000.0:
		var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, skill)]
		slots.append(PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()))
		var manager: RaceManager = await _wall_race([1, 2], slots)
		_put(0, start, 0.0, 22.0, false)
		(slots[0].input_source as BotInputSource).begin(manager, 0)
		_steps(0.5)
		var mine := _race.track.path.lateral_offset(_race.karts[0].state.transform.origin, manager.track_distance(0))
		var wall := _wall_at(WALL, manager.track_distance(0) + 10.4, mine)
		var length := _race.track.path.total_length
		var first := manager.tick
		while manager.tick < first + Simulation.ticks(8.0) \
				and wrapf(manager.track_distance(0) - wall.along, -length * 0.5, length * 0.5) < 5.0:
			manager.step()
		times.append((manager.tick - first) * Simulation.DT)
		_race.dispose()
		_race = null
		await wait_physics_frames(2)
		start += 100.0
	gut.p("Mur inévitable 8 m devant, %d départs : %s s pour le passer (0,6 s sans mur)" % [times.size(), times])
	for seconds: float in times:
		assert_lt(seconds, 2.5, "never stuck against it")


func test_a_bot_does_not_fire_its_rocket_at_a_wall_on_its_place() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM)]
	slots.append(PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()))
	var manager: RaceManager = await _wall_race([1, 2], slots)
	var bot := slots[0].input_source as BotInputSource
	# A stretch where the autopilot may go.
	var free := false
	var start := 100.0
	while not free and start < 1000.0:
		_put(0, start, 0.0, 20.0, false)
		bot.begin(manager, 0)
		_steps(0.3)
		free = bot._road_ahead(ROCKET)
		start += 100.0
	assert_true(free, "a road for the autopilot somewhere")
	var mine := _race.track.path.lateral_offset(_race.karts[0].state.transform.origin, manager.track_distance(0))
	_wall_at(WALL, manager.track_distance(0) + 30.0, mine)
	assert_false(bot._road_ahead(ROCKET), "a wall ahead on its place: not for the autopilot")


func test_the_view_draws_the_walls_and_their_wear() -> void:
	var manager: RaceManager = await _wall_race([1, 2])
	var view := WallsView.new()
	view.race_manager = manager
	add_child_autofree(view)
	var wall := _wall_at(WALL, 300.0)
	await wait_physics_frames(2)
	assert_eq(view._shows.size(), 1, "drawn")
	var show: WallsView.WallShow = view._shows[wall]
	var fresh := show.material.albedo_color
	wall.hits_left -= 1
	await wait_physics_frames(2)
	assert_ne(show.material.albedo_color, fresh, "worn by a choc")
	assert_eq(show.cracks.filter(func(crack: MeshInstance3D) -> bool: return crack.visible).size(), 1, "one crack")
	manager.powers.walls.clear()
	await wait_physics_frames(2)
	assert_eq(view._shows.size(), 0, "gone with it")


# --- A race -------------------------------------------------------------------------

## Items for the race of 8 bots: the wall alone in the defence family, so
## that every defence box gives it (or the big wall), projectiles and turbos
## beside it; no decks.
func _wall_rules() -> ItemRules:
	var rules := ItemRules.new()
	rules.items.assign([WALL, PROJECTILE, TURBO])
	return rules


## Every kart's state after every tick of a one-lap race of 8 bots with
## `rules`, the inputs they got, the uses of each item and the chocs on
## walls; with `replay` (the recording of such a race), the recorded inputs
## drive the karts.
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
	var chocs := [0]
	var seen: Dictionary[RacePowers.Wall, int] = {}
	var states: Array = []
	var inputs: Array = []
	for i: int in 8:
		inputs.append([])
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(80.0):
		manager.step()
		var tick_states: Array = []
		for i: int in 8:
			tick_states.append(_race.karts[i].capture_state().to_array())
			(inputs[i] as Array).append(manager.get_input(i).copy())
		for wall: RacePowers.Wall in seen.keys():
			if not manager.powers.walls.has(wall):
				chocs[0] += seen[wall]
				seen.erase(wall)
		for wall: RacePowers.Wall in manager.powers.walls:
			seen[wall] = wall.effect.hits - wall.hits_left
		states.append(tick_states)
	for wall: RacePowers.Wall in seen.keys():
		chocs[0] += seen[wall]
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"states": states, "inputs": inputs, "uses": uses, "finished": finished, "chocs": chocs[0]}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_a_race_with_walls_is_the_same_again_and_when_replayed() -> void:
	var rules := _wall_rules()
	var original: Dictionary = await _record(41, rules)
	gut.p("Utilisations : %s ; %d chocs sur des murs" % [original["uses"], original["chocs"]])
	assert_true(original["finished"], "every kart home")
	var uses: Dictionary = original["uses"]
	assert_gt(int(uses.get(WALL.display_name, 0)) + int(uses.get(BIG_WALL.display_name, 0)), 0, "the bots put walls")
	var again: Dictionary = await _record(41, rules)
	assert_eq(_first_difference(original["states"], again["states"]), -1, "first tick that differs (-1: none)")
	var replayed: Dictionary = await _record(41, rules, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"first tick that differs once the bots are replaced by their inputs (-1: none)")
