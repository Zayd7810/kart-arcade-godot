extends GutTest
## Bots at the fork of the circuit des limites (docs/conception/circuits.md,
## §5.1, part 2, piece 3b): a racing line down the branch, the way chosen
## before the fork (the faster one as often as their shortcut_chance says),
## the line of the way they are on when pushed onto the other, and karts
## and hazards seen on their own way only.

const Lab := preload("res://tests/support/race_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_limites.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _fork() -> TrackBranch:
	return DEFINITION.branches[0]


## A race of one bot per skill in `skills` on the limits circuit.
func _bot_race(skills: Array[BotSkill]) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in skills.size():
		slots.append(PlayerSlot.bot(i, skills[i]))
	_race = Lab.build(self, slots, 5, null, DEFINITION)
	await wait_physics_frames(2)
	return _race.manager


## A copy of the medium level that takes the faster way at a fork always
## (1) or never (0).
func _medium(chance: float) -> BotSkill:
	var copy := Lab.MEDIUM.duplicate() as BotSkill
	copy.shortcut_chance = chance
	return copy


func _bot(slot: int) -> BotInputSource:
	return _race.manager.slots[slot].input_source as BotInputSource


## Puts kart `slot` on `frame` (a frame of the centre line), at `speed`.
func _put(slot: int, frame: Transform3D, speed: float = 0.0) -> void:
	var kart := _race.karts[slot]
	var moved := kart.capture_state()
	moved.transform = Transform3D(frame.basis, frame.origin + frame.basis.y * kart.rest_height())
	moved.velocity = -frame.basis.z * speed
	kart.restore_state(moved)


## Runs the race until kart 0 is `distance` metres along the centre line
## (within a few metres past it), 90 s at most.
func _run_to(distance: float) -> void:
	var manager := _race.manager
	while (manager.track_distance(0) < distance or manager.track_distance(0) > distance + 10.0) \
			and manager.tick < Simulation.ticks(90.0):
		manager.step()
	assert_lt(manager.tick, Simulation.ticks(90.0), "kart 0 got %.0f m along" % distance)


func test_the_fork_has_a_racing_line_down_its_branch() -> void:
	await _bot_race([Lab.MEDIUM] as Array[BotSkill])
	var path := _race.track.path
	var lines := RacingLine.lines_of(_race.track)
	assert_eq(lines.size(), 2, "the loop's line, and one down the branch")
	assert_eq(lines[0].route, 0)
	assert_eq(lines[1].route, 1)
	assert_false(lines[1].through_shortcut)
	var room := DEFINITION.road_width * 0.5 - RacingLine.EDGE_MARGIN + 0.05
	var down_branch := 0
	var apart := 0.0
	for point: Vector3 in lines[1].points:
		var place := path.locate(point)
		if place[0] > _fork().from + 10.0 and place[0] < _fork().to - 10.0:
			down_branch += 1
			assert_eq(int(place[1]), 1, "between the ends, the line runs down the branch")
			assert_lte(absf(path.lateral_offset(point, place[0], 1)), room, "within the branch's road")
		elif place[0] < _fork().from - 150.0 or place[0] > _fork().to + 150.0:
			apart = maxf(apart, lines[0].gap_to(lines[0].closest_index(point), point))
	gut.p("Lignes des bots : %.1f m par la boucle, %.1f m par le chemin, %d points sur le chemin, %.2f m d'écart au plus loin de la bifurcation"
			% [lines[0].length, lines[1].length, down_branch, apart])
	assert_gt(down_branch, 50, "most of the branch")
	assert_gt(lines[1].length, lines[0].length + 3.0, "the branch is the longer way")
	assert_lt(apart, 1.0, "away from the fork, the two lines are one")


func test_the_branch_with_its_booster_pads_is_the_faster_way() -> void:
	var manager: RaceManager = await _bot_race([Lab.MEDIUM] as Array[BotSkill])
	manager.start_race(1)
	var bot := _bot(0)
	var path := _race.track.path
	var leave := path.frame_at(_fork().from).origin
	var join := path.frame_at(_fork().to).origin
	gut.p("Bot Moyen : %.2f s tout droit, %.2f s par le chemin"
			% [bot._time_between(0, leave, join), bot._time_between(1, leave, join)])
	# Its two booster pads (piece 4a) more than make up for its 16 m more
	# (test_bots_patches.gd: the times driven each way agree).
	assert_true(bot._faster_down(1), "the branch is longer, but its pads make it the faster way")


func test_bots_choose_their_way_before_the_fork() -> void:
	var middle := (_fork().from + _fork().to) * 0.5
	for chance: float in [1.0, 0.0]:
		var manager: RaceManager = await _bot_race([_medium(chance)] as Array[BotSkill])
		manager.start_race(1)
		_run_to(middle)
		var expected := 1 if chance > 0.5 else 0
		assert_eq(manager.track_route(0), expected,
				"faster way taken %.0f %% of the time: on route %d" % [chance * 100.0, expected])
		assert_eq(_bot(0).current_line().route, expected)
		_race.dispose()
		_race = null
		await wait_physics_frames(2)


func test_a_bot_pushed_onto_the_other_way_takes_its_line() -> void:
	# Never the faster way: the straight, since the branch's pads (piece 4b).
	var manager: RaceManager = await _bot_race([_medium(0.0)] as Array[BotSkill])
	var put_back := [0]
	var missed := [0]
	manager.kart_respawned.connect(func(_index: int) -> void: put_back[0] += 1)
	manager.checkpoint_missed.connect(func(_index: int) -> void: missed[0] += 1)
	manager.start_race(1)
	_run_to(_fork().from + 20.0)
	assert_eq(_bot(0).current_line().route, 0, "it chose the straight")
	var branch := _race.track.path.branches[0]
	_put(0, branch.frame_at(branch.total_length * 0.4), 20.0)
	_race.run(1.0)
	assert_eq(manager.track_route(0), 1, "on the branch")
	assert_eq(_bot(0).current_line().route, 1, "on the branch's line")
	_run_to(_fork().to + 40.0)
	assert_eq(put_back[0], 0, "drove down the branch, never put back")
	assert_eq(missed[0], 0)


func test_a_bot_sees_karts_and_hazards_on_its_own_way_only() -> void:
	var manager: RaceManager = await _bot_race([_medium(1.0), _medium(1.0)] as Array[BotSkill])
	manager.place_on_grid()
	# Free driving, hazards allowed.
	manager.powers.begin(manager)
	var bot := _bot(0)
	var path := _race.track.path
	var branch := path.branches[0]
	var into := branch.total_length * 0.5
	var span := _fork().to - _fork().from
	var along := _fork().from + into * span / branch.total_length
	_put(0, branch.frame_at(into))
	_put(1, path.frame_at(along + 10.0))
	manager.step()
	assert_eq(manager.track_route(0), 1)
	assert_eq(manager.track_route(1), 0)
	assert_false(bot._kart_near(1.0, 1.0, 45.0, INF), "the kart on the straight is on another road")
	_put(1, path.frame_at(along + 10.0, 1))
	manager.step()
	assert_eq(manager.track_route(1), 1)
	assert_true(bot._kart_near(1.0, 1.0, 45.0, INF), "the kart ahead down the branch is in its way")

	_put(1, path.frame_at(along + 80.0))
	var behind := path.frame_at(along - 10.0)
	manager.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 1, behind.origin, -behind.basis.z)
	manager.step()
	assert_false(bot._hazard_coming(), "a projectile down the straight runs on another road")
	manager.powers.hazards.clear()
	behind = path.frame_at(along - 10.0, 1)
	manager.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 1, behind.origin, -behind.basis.z)
	manager.step()
	assert_true(bot._hazard_coming(), "one down the branch comes at it")
