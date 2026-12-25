extends GutTest
## Bots and the jumps (docs/conception/circuits.md, §5.1, part 2, piece 5b):
## their racing line knows each ramp and where a kart lands; they take off
## straight, do not steer in the air unless they would land off their line,
## brake before a jump rather than in the air, and count the flight in the
## time of a stretch.

const Lab := preload("res://tests/support/race_lab.gd")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _build(slots: Array[PlayerSlot], definition: TrackDef = LIMITS, race_seed: int = 5) -> RaceManager:
	_race = Lab.build(self, slots, race_seed, null, definition)
	await wait_physics_frames(2)
	return _race.manager


## Distance along the centre line where piece `label` of `definition` starts.
func _piece_start(label: String) -> float:
	var segments := _race.track.definition.segments
	for i: int in segments.size():
		if segments[i].label == label:
			return _race.track.path.segment_range(i).x
	assert_true(false, "no piece named %s" % label)
	return 0.0


## A small loop: a straight with a ramp, then at once a tight half-turn.
static func _jump_then_hairpin() -> TrackDef:
	var definition := TrackDef.new()
	definition.display_name = "Saut et épingle"
	definition.laps = 1
	var segments: Array[TrackSegment] = []
	for side: int in 2:
		var straight := TrackSegment.new()
		straight.length = 50.0
		if side == 0:
			straight.ramp_height = 1.5
			straight.ramp_length = 8.0
		var turn := TrackSegment.new()
		turn.radius = 14.0
		turn.angle = 180.0
		segments.append_array([straight, turn])
	definition.segments.assign(segments)
	return definition


func test_the_racing_lines_know_the_jumps() -> void:
	await _build([PlayerSlot.bot(0, Lab.MEDIUM)])
	var lip_one := _piece_start("Tremplin du bord") + 3.0 + 2.5
	var lip_two := _piece_start("Grande rampe") + 22.5 + 7.0
	var gravity := _race.karts[0].stats.gravity
	for line: RacingLine in RacingLine.lines_of(_race.track):
		assert_eq(line.jump_starts.size(), 2, "two jumps on line %d" % line.route)
		var path := _race.track.path
		assert_almost_eq(path.closest_distance(line.point_at(line._index_at(line.jump_lips[0]), 0.0)),
				lip_one, 2.5, "the edge of the lip")
		assert_almost_eq(path.closest_distance(line.point_at(line._index_at(line.jump_lips[1]), 0.0)),
				lip_two, 2.5, "the edge of the big ramp")
		# Flights rolled by the autopilot (5a): 22 m at 25.6 m/s, 17 m at 23.6.
		assert_almost_eq(line.flight_length(0, 25.6, gravity), 22.0, 3.0, "over the lip")
		assert_almost_eq(line.flight_length(1, 23.6, gravity), 17.0, 3.0, "over the big ramp")
		assert_lt(line.flight_length(1, 18.0, gravity), line.flight_length(1, 24.0, gravity), "faster flies further")
		assert_eq(line.lip_jumps.count(0), 1)
		assert_eq(line.lip_jumps.count(1), 1)
		assert_eq(line.jump_ahead(line.distances[line.jump_starts[1]] - 10.0, 15.0), 1, "coming up")
		assert_eq(line.jump_ahead(line.distances[line.jump_starts[1]] - 20.0, 15.0), -1, "not yet")
		assert_eq(line.jump_ahead(line.jump_lips[1] - 1.0, 15.0), 1, "on the ramp")
		assert_eq(line.jump_ahead(line.jump_lips[1] + 1.0, 15.0), -1, "past its edge")


func test_the_grey_circuit_has_its_one_jump() -> void:
	await _build([PlayerSlot.bot(0, Lab.MEDIUM)], Lab.CIRCUIT)
	for line: RacingLine in RacingLine.lines_of(_race.track):
		assert_eq(line.jump_starts.size(), 1)


func test_in_the_air_a_bot_steers_only_to_mend_a_miss() -> void:
	var stats := KartStats.new()
	assert_eq(BotInputSource._air_steer(0.3, 0.0, 25.0, stats), 0.0, "lands where it may: no steering")
	var steer := BotInputSource._air_steer(-0.1, 1.0, 25.0, stats)
	assert_lt(steer, 0.0, "would land too far right: steers left")
	assert_gt(steer, -1.0, "as much as the bend asks")
	assert_eq(BotInputSource._air_steer(5.0, -3.0, 25.0, stats), 1.0, "full lock at most")
	stats.air_carve = 0.0
	assert_eq(BotInputSource._air_steer(0.3, -3.0, 25.0, stats), 0.0, "pointless when the path cannot bend")


## Racing bots of every level, both laps: at each long flight, how straight
## they took off and how much they steered and turned in the air. Easy bots
## weave (slow reflexes, BotSkill.reaction_time): they may take off off their
## line, and then mend it in the air when they would land by the edge.
func test_bots_take_off_straight_and_keep_still_in_the_air() -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		slots.append(PlayerSlot.bot(i, [Lab.HARD, Lab.EASY, Lab.MEDIUM][i % 3]))
	var manager: RaceManager = await _build(slots, LIMITS, 8)
	manager.start_race()
	var count := slots.size()
	var flying: Array[int] = []
	flying.resize(count)
	var takeoff_yaw := PackedFloat64Array()
	takeoff_yaw.resize(count)
	var steering := PackedFloat64Array()
	steering.resize(count)
	# Per level (0 hard, 1 easy, 2 medium): flights, worst angle to the road
	# at take-off, worst turn and steering in the air, flights mended.
	var flights: Array[int] = [0, 0, 0]
	var worst_angle := PackedFloat64Array([0.0, 0.0, 0.0])
	var worst_turn := PackedFloat64Array([0.0, 0.0, 0.0])
	var worst_steer := PackedFloat64Array([0.0, 0.0, 0.0])
	var mended: Array[int] = [0, 0, 0]
	var worst_slip := 0.0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(300.0):
		manager.step()
		if manager.tick < manager.go_tick + 10:
			continue
		for k: int in count:
			var state := _race.karts[k].state
			var nose := -state.transform.basis.z
			var yaw := atan2(nose.x, -nose.z)
			var level := k % 3
			if not state.grounded:
				if flying[k] == 0:
					takeoff_yaw[k] = yaw
					steering[k] = 0.0
					var path := atan2(state.velocity.x, -state.velocity.z)
					if Vector2(state.velocity.x, state.velocity.z).length() > 10.0:
						worst_slip = maxf(worst_slip, absf(wrapf(yaw - path, -PI, PI)))
					var line := (manager.slots[k].input_source as BotInputSource).current_line()
					var at := line.closest_index(state.transform.origin)
					var road := atan2(line.tangents[at].x, -line.tangents[at].z)
					worst_angle[level] = maxf(worst_angle[level], absf(wrapf(yaw - road, -PI, PI)))
				flying[k] += 1
				steering[k] += absf(state.steer)
			elif flying[k] > 0:
				if flying[k] >= 20:
					flights[level] += 1
					var turn := absf(wrapf(yaw - takeoff_yaw[k], -PI, PI))
					if turn > deg_to_rad(2.0):
						mended[level] += 1
					worst_turn[level] = maxf(worst_turn[level], turn)
					worst_steer[level] = maxf(worst_steer[level], steering[k] / flying[k])
				flying[k] = 0
	for level: int in 3:
		gut.p("%s : %d sauts, pire angle au décollage %.1f°, pire virage en l'air %.1f°, pire braquage moyen %.2f, %d corrigés"
				% [["Difficile", "Facile", "Moyen"][level], flights[level], rad_to_deg(worst_angle[level]),
				rad_to_deg(worst_turn[level]), worst_steer[level], mended[level]])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "every bot finished")
	assert_eq(flights[0] + flights[1] + flights[2], count * 2 * LIMITS.laps,
			"every bot flew both jumps on every lap")
	assert_lt(worst_slip, deg_to_rad(1.0), "took off going where it pointed")
	for level: int in [0, 2]:
		assert_lt(worst_angle[level], deg_to_rad(4.0), "took off along the road")
		assert_lt(worst_turn[level], deg_to_rad(2.0), "hardly turned in the air (up to 12° before)")
		assert_lt(worst_steer[level], 0.05, "hardly steered in the air")
		assert_eq(mended[level], 0)
	assert_lt(worst_angle[1], deg_to_rad(10.0), "easy bots: roughly along the road")
	assert_lte(mended[1], 2, "easy bots: few flights mended")


## A tight turn right after a jump: the plan has the bot slow enough before
## it takes off, since it cannot brake in the air.
func test_the_speed_plan_brakes_before_the_jump() -> void:
	await _build([PlayerSlot.bot(0, Lab.MEDIUM)], _jump_then_hairpin())
	_race.manager.start_race()
	var bot := _race.manager.slots[0].input_source as BotInputSource
	var line := bot.current_line()
	var stats := _race.karts[0].stats
	var speeds: PackedFloat64Array = bot._grip_speeds[0]
	var lip := line.lip_jumps.find(0)
	var top := stats.max_speed + stats.boost_speed_bonus
	var landing := line.flight_end(0, top, stats.gravity)
	assert_gt(line.points_between(lip, landing), 3, "a flight of several points")
	assert_lt(speeds[landing], top - 3.0, "the half-turn is close after the landing")
	for k: int in line.points_between(lip, landing):
		assert_almost_eq(speeds[(lip + k) % speeds.size()], speeds[landing], 1e-6, "no braking in the air")


## One bot alone over both jumps: the time the line works out for the
## stretch is the time driven.
func test_the_time_planned_over_the_jumps_is_the_time_driven() -> void:
	var manager: RaceManager = await _build([PlayerSlot.bot(0, Lab.MEDIUM)])
	manager.start_race(1)
	var bot := manager.slots[0].input_source as BotInputSource
	var from := _piece_start("Tremplin du bord") - 30.0
	var to := _piece_start("Avant le virage 4") + 20.0
	var from_tick := -1
	while manager.tick < Simulation.ticks(200.0) and (from_tick < 0 or manager.track_distance(0) < to):
		manager.step()
		if from_tick < 0 and manager.track_distance(0) >= from and manager.track_distance(0) < from + 10.0:
			from_tick = manager.tick
	var driven := (manager.tick - from_tick) * Simulation.DT
	var path := _race.track.path
	var planned := bot._time_between(bot._line, path.frame_at(from).origin, path.frame_at(to).origin)
	gut.p("%.2f s roulées, %.2f s prévues" % [driven, planned])
	assert_gt(from_tick, 0, "got there")
	assert_almost_eq(planned, driven, 0.2)
