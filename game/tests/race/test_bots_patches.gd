extends GutTest
## Bots and the patches of other ground on the circuit des limites
## (docs/conception/circuits.md, §5.1, part 2, piece 4b): their racing line
## keeps off the mud where the road leaves room beside it and runs over the
## booster pads, their speed plan knows the ice under it, and the pads count
## when they choose their way at the fork.

const Lab := preload("res://tests/support/race_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_limites.tres")

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _build(slots: Array[PlayerSlot], race_seed: int = 5, rules: ItemRules = null) -> RaceManager:
	_race = Lab.build(self, slots, race_seed, rules, DEFINITION)
	await wait_physics_frames(2)
	return _race.manager


## The patches of the circuit on ground `ground_name`, each as [route, piece,
## patch]: route 0 for the loop, k for the k-th fork's branch.
func _patches(ground_name: String) -> Array[Array]:
	var found: Array[Array] = []
	var routes: Array = [DEFINITION.segments]
	for branch: TrackBranch in DEFINITION.branches:
		routes.append(branch.segments)
	for route: int in routes.size():
		var segments: Array[TrackSegment] = routes[route]
		for i: int in segments.size():
			for patch: TrackPatch in segments[i].patches:
				if patch.surface != null and patch.surface.display_name == ground_name:
					found.append([route, i, patch])
	return found


func _route_path(route: int) -> TrackPath:
	return _race.track.path if route == 0 else _race.track.path.branches[route - 1]


## Where `point` stands against patch `found` (from _patches()): metres past
## its start along the road (negative before it), and across, right of the
## middle; INF when on another route.
func _against(found: Array, point: Vector3) -> Vector2:
	var route: int = found[0]
	var patch: TrackPatch = found[2]
	var path := _race.track.path
	var distance := 0.0
	if route == 0:
		var place := path.locate(point)
		if int(place[1]) != 0 and path.on_branch(place[0], int(place[1])):
			return Vector2.INF
		distance = place[0]
	else:
		var place := path.locate(point)
		if int(place[1]) != route or not path.on_branch(place[0], route):
			return Vector2.INF
		distance = _route_path(route).closest_distance(point)
	var own := _route_path(route)
	var frame := own.frame_at(distance)
	return Vector2(distance - own.segment_range(found[1]).x - patch.start, (point - frame.origin).dot(frame.basis.x))


## The lines of the circuit that run over the route of patch `found`.
func _lines_over(found: Array) -> Array[RacingLine]:
	var lines: Array[RacingLine] = []
	for line: RacingLine in RacingLine.lines_of(_race.track):
		if found[0] == 0 or line.route == found[0]:
			lines.append(line)
	return lines


func test_the_racing_line_and_the_room_beside_it_keep_off_the_mud() -> void:
	await _build([PlayerSlot.bot(0, Lab.MEDIUM)])
	var muds := _patches("Boue")
	assert_eq(muds.size(), 1, "one mud patch, on the left of the east straight")
	var patch: TrackPatch = muds[0][2]
	var keep := patch.right + RacingLine.SLOW_PATCH_MARGIN - 0.01
	for line: RacingLine in _lines_over(muds[0]):
		var checked := 0
		var least := INF
		var least_room := INF
		for i: int in line.points.size():
			var at := _against(muds[0], line.points[i])
			if at.x < -RacingLine.SLOW_PATCH_LEAD or at.x > patch.length + RacingLine.SLOW_PATCH_LEAD:
				continue
			checked += 1
			least = minf(least, at.y)
			least_room = minf(least_room, at.y - maxf(line.room_left[i], line.road_left[i]))
			assert_eq(line.grip_factors[i], 1.0, "the line is on plain road")
		gut.p("Ligne %d le long de la boue : %d points, au moins %.2f m à droite du milieu, place jusqu'à %.2f m"
				% [line.route, checked, least, least_room])
		assert_gt(checked, 10)
		assert_gte(least, keep, "the line keeps off the mud")
		assert_gte(least_room, keep, "and so does the room bots move in beside it")


func test_the_racing_line_runs_over_every_booster_pad() -> void:
	await _build([PlayerSlot.bot(0, Lab.MEDIUM)])
	var pads := _patches("Plaque de turbo")
	assert_eq(pads.size(), 3, "one before the climb, two down the branch")
	for found: Array in pads:
		var patch: TrackPatch = found[2]
		for line: RacingLine in _lines_over(found):
			var over := 0
			for i: int in line.points.size():
				var at := _against(found, line.points[i])
				if at.x < 0.0 or at.x > patch.length:
					continue
				assert_between(at.y, patch.left + RacingLine.PAD_MARGIN - 0.01, patch.right - RacingLine.PAD_MARGIN + 0.01,
						"line %d over the pad of piece %d" % [line.route, found[1]])
				if line.boost_times[i] > 0.0:
					over += 1
			assert_gt(over, 0, "line %d knows the pad of piece %d under it" % [line.route, found[1]])


func test_the_speed_plan_knows_the_ice_under_the_line() -> void:
	var manager: RaceManager = await _build([PlayerSlot.bot(0, Lab.MEDIUM)])
	manager.start_race(1)
	var ices := _patches("Glace")
	assert_eq(ices.size(), 1, "ice all across turn 3")
	var bot := _race.manager.slots[0].input_source as BotInputSource
	var line := RacingLine.lines_of(_race.track)[0]
	var plan: PackedFloat64Array = bot._grip_speeds[0]
	var stats := _race.karts[0].stats
	var slowest := INF
	var slowest_on_road := INF
	for i: int in line.points.size():
		var at := _against(ices[0], line.points[i])
		if at.x < 1.0 or at.x > (ices[0][2] as TrackPatch).length - 1.0:
			continue
		assert_eq(line.grip_factors[i], 0.25, "no way round ice all across the road: the line is on it")
		slowest = minf(slowest, plan[i])
		slowest_on_road = minf(slowest_on_road, bot._corner_speed(absf(line.curvatures[i]), 1.0, stats,
				stats.max_speed + stats.boost_speed_bonus, false))
	gut.p("Virage 3 : %.1f m/s au plus sur la glace, %.1f m/s s'il était sur la route" % [slowest, slowest_on_road])
	assert_lt(slowest, slowest_on_road * 0.7, "the bot plans to take the icy turn much slower")


func test_booster_pads_count_when_bots_choose_their_way() -> void:
	var manager: RaceManager = await _build([PlayerSlot.bot(0, Lab.MEDIUM)])
	manager.start_race(1)
	var bot := manager.slots[0].input_source as BotInputSource
	var path := _race.track.path
	var fork := DEFINITION.branches[0]
	var leave := path.frame_at(fork.from).origin
	var join := path.frame_at(fork.to).origin
	var branch := RacingLine.lines_of(_race.track)[1]
	var straight_on := bot._time_between(0, leave, join)
	var with_pads := bot._time_between(1, leave, join)
	var kept := branch.boost_times
	var none := PackedFloat64Array()
	none.resize(kept.size())
	branch.boost_times = none
	var without_pads := bot._time_between(1, leave, join)
	branch.boost_times = kept
	gut.p("Bot Moyen : %.2f s tout droit, %.2f s par le chemin (%.2f s sans ses plaques de turbo)"
			% [straight_on, with_pads, without_pads])
	assert_lt(with_pads, without_pads - 0.3, "the pads down the branch save time")
	assert_lt(without_pads, straight_on + 1.5, "the branch is not much longer to drive")


## Seconds bot 0 drives from where the fork leaves the loop to where it
## joins it, taking the faster way always (`chance` 1) or never (0), with
## the time it planned for that way.
func _drive_the_fork(chance: float) -> Vector2:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.shortcut_chance = chance
	var manager: RaceManager = await _build([PlayerSlot.bot(0, skill)])
	manager.start_race(1)
	var bot := manager.slots[0].input_source as BotInputSource
	var path := _race.track.path
	var fork := DEFINITION.branches[0]
	var left_at := -1
	while manager.tick < Simulation.ticks(120.0) and manager.track_distance(0) < fork.to:
		manager.step()
		if left_at < 0 and manager.track_distance(0) >= fork.from:
			left_at = manager.tick
	var planned := bot._time_between(bot._line, path.frame_at(fork.from).origin, path.frame_at(fork.to).origin)
	var driven := (manager.tick - left_at) * Simulation.DT
	gut.p("Voie %d : %.2f s roulées, %.2f s prévues" % [bot.current_line().route, driven, planned])
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return Vector2(driven, planned)


func test_the_time_planned_for_each_way_is_the_time_driven() -> void:
	var faster: Vector2 = await _drive_the_fork(1.0)
	var slower: Vector2 = await _drive_the_fork(0.0)
	assert_lt(faster.x, slower.x, "the way judged faster is")
	assert_almost_eq(faster.x, faster.y, 0.3)
	assert_almost_eq(slower.x, slower.y, 0.3)


## Racing bots: how often they touch the mud as they go by, and run over
## the pad before the climb.
func test_racing_bots_keep_off_the_mud_and_take_the_pad() -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		slots.append(PlayerSlot.bot(i, [Lab.HARD, Lab.EASY, Lab.MEDIUM][i % 3]))
	var manager: RaceManager = await _build(slots, 8)
	manager.start_race()
	var mud: Array = _patches("Boue")[0]
	var pad: Array = []
	for found: Array in _patches("Plaque de turbo"):
		if found[0] == 0:
			pad = found
	var half := _race.karts[0].stats.chassis_size.x * 0.5
	# Per kart: in the stretch of the patch, touched it there; then counts.
	var stretches := {"mud": [mud, {}, {}, 0, 0], "pad": [pad, {}, {}, 0, 0]}
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(300.0):
		manager.step()
		for key: String in stretches:
			var entry: Array = stretches[key]
			var patch: TrackPatch = entry[0][2]
			for k: int in slots.size():
				if manager.progress.has_finished(k):
					continue
				var at := _against(entry[0], _race.karts[k].state.transform.origin)
				var inside := at.x >= 0.0 and at.x <= patch.length
				var touching := inside and at.y >= patch.left - half and at.y <= patch.right + half
				if inside:
					entry[1][k] = true
					if touching:
						entry[2][k] = true
				elif entry[1].has(k):
					entry[1].erase(k)
					entry[3] += 1
					if entry[2].has(k):
						entry[2].erase(k)
						entry[4] += 1
	var muds: Array = stretches["mud"]
	var pads: Array = stretches["pad"]
	gut.p("Course de 8 bots : boue touchée %d fois sur %d passages, plaque de turbo prise %d fois sur %d"
			% [muds[4], muds[3], pads[4], pads[3]])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "every bot finished")
	assert_eq(muds[3], 16, "each bot went by the mud twice")
	assert_lte(muds[4] * 8, muds[3], "seldom touching it")
	assert_gte(pads[4] * 4, pads[3] * 3, "and took the pad three times out of four at least")
