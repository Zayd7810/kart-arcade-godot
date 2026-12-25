extends GutTest
## Bots and the pendulum (docs/conception/circuits.md, §5.1, part 2, piece
## 6b): they work out where the ball will be when they pass under it (its
## place depends on the race tick alone), go to a clear place across the
## road or lift off to meet it later, and misjudge the timing more or less
## by level (BotSkill.obstacle_timing).

const Lab := preload("res://tests/support/race_lab.gd")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")

## Along the oval's first straight, 130 m after the grid.
const PIVOT_DISTANCE: float = 150.0
## Swings of the pendulum tried: as many moments in its period.
const PHASES: int = 12

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


## An oval: a 200 m straight, a half turn, another straight, another half
## turn; the pendulum of the circuit des limites on the first straight.
static func _oval() -> TrackDef:
	var definition := TrackDef.new()
	definition.start_distance = 20.0
	for k: int in 2:
		var straight := TrackSegment.new()
		straight.length = 200.0
		var turn := TrackSegment.new()
		turn.radius = 40.0
		turn.angle = 180.0
		definition.segments.append(straight)
		definition.segments.append(turn)
	var obstacle: TrackObstacle = LIMITS.obstacles[0].duplicate()
	obstacle.distance = PIVOT_DISTANCE
	definition.obstacles = [obstacle]
	return definition


## `skill` with a misjudgment of the pendulum's timing of `timing` seconds.
static func _judging(skill: BotSkill, timing: float) -> BotSkill:
	var judged: BotSkill = skill.duplicate()
	judged.obstacle_timing = timing
	return judged


## One bot of `skill` from the grid to past the pendulum, once for each of
## PHASES swings of it, on as many seeds: for each pass, [hit, the most it
## moved over for it (m), whether it lifted off for it].
func _passes(skill: BotSkill, seeds: int = 1) -> Array[Array]:
	var definition := _oval()
	var found: Array[Array] = []
	for s: int in seeds:
		_race = Lab.build(self, [PlayerSlot.bot(0, skill)], 30 + s, null, definition)
		await wait_physics_frames(2)
		var manager := _race.manager
		var bot := manager.slots[0].input_source as BotInputSource
		var hits := [0]
		manager.obstacle_hit.connect(func(_slot: int, _obstacle: int) -> void: hits[0] += 1)
		for p: int in PHASES:
			definition.obstacles[0].phase = float(p) / PHASES
			hits[0] = 0
			manager.start_race()
			var moved := 0.0
			var lifted := false
			var last := manager.go_tick + Simulation.ticks(30.0)
			while manager.tick < last and manager.track_distance(0) < PIVOT_DISTANCE + 10.0:
				manager.step()
				moved = maxf(moved, absf(bot._obstacle_shift))
				lifted = lifted or bot._obstacle_speed < INF
			assert_gt(manager.track_distance(0), PIVOT_DISTANCE, "the bot got past the pendulum")
			found.append([hits[0] > 0, moved, lifted])
		_race.dispose()
		_race = null
	return found


static func _count(passes: Array[Array], column: int, at_least: float = 0.5) -> int:
	var count := 0
	for one: Array in passes:
		if float(one[column]) >= at_least:
			count += 1
	return count


func test_sampled_pendulum_matches_its_motion_across_periods() -> void:
	var obstacle := LIMITS.obstacles[0].duplicate() as TrackObstacle
	obstacle.phase = 0.31
	var period := obstacle.period_ticks()
	var motion := BotInputSource._sample_pendulum(obstacle)
	assert_eq(motion.size(), period * 2)
	var mismatches := 0
	for tick: int in range(-period, period * 2):
		var sample := posmod(tick, period) * 2
		var angle := obstacle.angle_at(tick)
		if motion[sample] != obstacle.chain_length * sin(angle) \
				or motion[sample + 1] != obstacle.pivot_height - obstacle.chain_length * cos(angle):
			mismatches += 1
	assert_eq(mismatches, 0)


func test_a_bot_that_judges_the_timing_right_never_meets_the_ball_whatever_its_swing() -> void:
	var passes := await _passes(_judging(Lab.MEDIUM, 0.0), 2)
	gut.p("Moyen sans erreur : %d touchés sur %d, %d écartés d'au moins 1 m, %d qui lèvent le pied"
			% [_count(passes, 0), passes.size(), _count(passes, 1, 1.0), _count(passes, 2)])
	assert_eq(_count(passes, 0), 0, "never hit")
	assert_gt(_count(passes, 1, 1.0), 0, "it moved over for the ball at times")
	assert_gt(_count(passes, 2), 0, "and lifted off at others")
	assert_lt(_count(passes, 2), passes.size() / 2, "but most of the time it kept going")


func test_hard_bots_never_meet_the_ball_and_seldom_need_to_lift_off() -> void:
	var passes := await _passes(Lab.HARD, 2)
	gut.p("Difficile : %d touchés sur %d, %d qui lèvent le pied" % [_count(passes, 0), passes.size(), _count(passes, 2)])
	assert_eq(_count(passes, 0), 0, "never hit")
	assert_lte(_count(passes, 2), 4, "a quick bot gets clear by moving over")


func test_a_bot_that_misjudges_the_timing_meets_the_ball_more_often() -> void:
	var sure := await _passes(_judging(Lab.MEDIUM, 0.0), 2)
	var unsure := await _passes(_judging(Lab.MEDIUM, 0.4), 2)
	gut.p("Moyen : %d touchés sans erreur, %d avec 0,4 s d'erreur, sur %d" % [_count(sure, 0), _count(unsure, 0), sure.size()])
	assert_gt(_count(unsure, 0), _count(sure, 0) + 1)


func test_each_bot_misjudges_each_pass_its_own_way_the_same_with_the_same_seed() -> void:
	var definition := _oval()
	var errors: Array = []
	for attempt: int in 2:
		_race = Lab.build(self, Lab.bots(3, Lab.EASY), 8, null, definition)
		await wait_physics_frames(2)
		var manager := _race.manager
		manager.start_race()
		var seen: Array = [[], [], []]
		var last := manager.go_tick + Simulation.ticks(30.0)
		while manager.tick < last:
			manager.step()
			for k: int in 3:
				var bot := manager.slots[k].input_source as BotInputSource
				if bot._obstacle >= 0 and (seen[k] as Array).size() < bot._obstacle_passes:
					(seen[k] as Array).append(bot._obstacle_error)
			if (seen[0] as Array).size() >= 1 and (seen[1] as Array).size() >= 1 and (seen[2] as Array).size() >= 1:
				break
		errors.append(seen)
		_race.dispose()
		_race = null
	assert_eq(errors[0], errors[1], "the same seed, the same misjudgments")
	var first: Array = errors[0]
	assert_ne(first[0][0], first[1][0], "each bot its own")
	assert_ne(first[1][0], first[2][0])
	for k: int in 3:
		assert_lte(absf(first[k][0]), 2.5 * Lab.EASY.obstacle_timing + 1e-6, "within reason")


func test_levels_misjudge_the_pendulum_less_as_they_get_better() -> void:
	assert_gt(Lab.EASY.obstacle_timing, Lab.MEDIUM.obstacle_timing)
	assert_gt(Lab.MEDIUM.obstacle_timing, Lab.HARD.obstacle_timing)
	assert_gt(Lab.HARD.obstacle_timing, 0.0, "even the best bots are not perfect")
