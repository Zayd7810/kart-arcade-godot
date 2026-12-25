class_name BotInputSource
extends InputSource
## A bot driver (docs §5.2). It drives the way a player does: it looks at its
## kart and at the others, follows one of the track's racing lines
## (RacingLine) with small variations of its own, brakes before the turns
## too tight to take flat out, drifts through the long ones, uses its items
## simply, each at the moment its card asks for (PowerDef.bot_moment), and
## never at a kart shielded from them, steers round the traps it sees and
## the rain clouds (or slows down for a slippery road), picks a box in each row (of
## the family it wants, where boxes have colours, and not the one a kart
## just ahead will take first), passes under the track's pendulums where
## the ball will not be (or lifts off to meet it later), and turns all that
## into a KartInput, as a keyboard would. It never touches a kart. It reads
## standings where a race rule calls for it, such as eligibility for the key.
## How well it does it comes from its BotSkill: reflexes (its inputs reach
## the kart reaction_time late, so it acts on where its kart will be by
## then) and precision (line, turns, braking, drifts).
## Its random choices come from streams of its own, seeded by the
## RaceManager: the same race seed gives the same bot. Item choices have a
## stream apart, so that items leave the driving draws as they were, and
## so do ulti choices. Its ulti (its character's, RaceAbilities) goes like
## an item: once the gauge is full, at the moment its card asks for.

const DEFAULT_SKILL: BotSkill = preload("res://input/bots/moyen.tres")
## Turns tighter than this overall angle are worth drifting (radians).
const DRIFT_MIN_ANGLE: float = deg_to_rad(50.0)
## Turns whose road leans more than this are taken with grip, never in a
## drift: the lean does the work, and a drift there turns too tight and
## falls off the inside.
const DRIFT_MAX_LEAN: float = deg_to_rad(20.0)
## Off the lower edge of a road leaning more than this (the inside of a
## banked turn), a kart cannot drive back up onto it: the bot follows the
## foot of the slope, this far out from the edge, until the road levels.
const STEEP_LEAN: float = deg_to_rad(35.0)
const FOOT_GAP: float = 1.5
## A drift starts this long before its turn, at the current speed.
const DRIFT_LEAD_TIME: float = 0.2
## Pressing drift without a drift starting for this long: let go, try again.
const DRIFT_PRESS_TIMEOUT: float = 0.15
## Ticks a drift may ask for a turn it cannot give before the bot gives up.
const DRIFT_STRAIN_TIME: float = 0.25
## Lookahead along the line: this much, plus this many seconds of speed.
const LOOKAHEAD_BASE: float = 4.0
const LOOKAHEAD_TIME: float = 0.4
## Room to settle on a straight heading before the wheel is held straight.
const LOOP_RUN_UP: float = 30.0
## Form a queue before committing. In the loop, neither steering around a
## slower kart nor braking behind it is a good option.
const LOOP_QUEUE_RANGE: float = 130.0
const LOOP_HEADWAY: float = 12.0
## Through a steep bank and its twists, allow time for the kart to settle
## onto the changing surface even when the turn in that plane is shallow.
const HOLDING_BANK_SPEED: float = 23.0
## Wander along the line: two slow waves, their lengths in metres.
const WANDER_WAVELENGTHS := Vector2(170.0, 75.0)
## Seen this far from its line, a bot looks for it all round the track.
const LOST_DISTANCE: float = 15.0
## Room asked beside a kart to pass it, centre to centre.
const PASSING_GAP: float = 2.4
## How fast the passing offset moves, in metres per second.
const PASSING_RATE: float = 5.0
## A kart coming the other way on road driven both ways (RacingLine.both_ways;
## far along the circuit, close on the road): more room asked beside it, a quicker move
## aside, and the whole road to do it, its other half included; passed on
## the right, as it passes the bot on its own right.
const ONCOMING_MARGIN: float = 0.8
const ONCOMING_RATE: float = 12.0
## Seconds the whole road stays open after going round such a kart.
const ONCOMING_HOLD: float = 1.0
## Below this speed with the accelerator down for STUCK_TIME, the bot backs
## away for REVERSE_TIME.
const STUCK_SPEED: float = 1.0
const STUCK_TIME: float = 0.8
const REVERSE_TIME: float = 0.9
## Where the bot decides between the road and the shortcut, or a fork's
## branch: this far before the fork, in metres of centre line.
const ROUTE_CHOICE_RANGE := Vector2(60.0, 140.0)
## Most speed plans kept at once.
const PLAN_CACHE_SIZE: int = 64
## A fresh item waits this long (at random, in seconds) before it may go;
## after its PowerDef.bot_wait_max it goes whatever happens. One kept for
## rough ground that the bot's line does not have, or that will not come
## again before the finish, goes after ITEM_HOLD_MAX at most.
const ITEM_WAIT := Vector2(0.3, 1.2)
const ITEM_HOLD_MAX: float = 8.0
## While Fragile: target a slower pace and leave more room to pass.
const FRAGILE_SPEED_SHARE: float = 0.78
const FRAGILE_EDGE_ROOM: float = 1.25
const FRAGILE_PASSING_ROOM: float = 0.9
## Giant and Shrink ultis: bots trigger on packs and dodge threats.
const GIANT_PACK_RANGE := Vector2(2.0, 45.0)
const GIANT_CLOSE_RANGE: float = 18.0
const GIANT_DODGE_MARGIN: float = 1.1
const GIANT_DODGE_RATE: float = 10.5
const GIANT_BEHIND_RANGE: float = 16.0
const SHRINK_PACK_RANGE := Vector2(2.0, 50.0)
const SHRINK_DODGE_MARGIN: float = 1.0
## Isolation ulti: engage a close unprotected rival ahead and commit to passing.
const ISOLATION_TRIGGER_RANGE: float = 32.0
const ISOLATION_PASSING_RATE: float = 9.2
const DUEL_SHOT_REACH: float = 95.0
const DUEL_SHOT_COOLDOWN: int = 18
## An all-terrain boost goes when the longest stretch of rough ground on the
## line starts this close ahead (metres).
const ROUGH_GROUND_LEAD: float = 8.0
## A hazard sent along the road goes at karts this far away along it at
## most (and no closer than the first value), within half its reach.
const AIM_RANGE := Vector2(4.0, 45.0)
## A trap is dropped for karts following closer than this along the road.
const FOLLOWER_RANGE: float = 15.0
## The bot picks its box from a row this far before it (metres of centre
## line), and moves over to it this fast (metres per second).
const BOX_CHOICE_RANGE: float = 60.0
const BOX_SHIFT_RATE: float = 9.5
## Chance to want any family at whim, rather than the one the karts about
## call for.
const BOX_WHIM: float = 0.25
## A kart this much further ahead than a box takes to come back (metres)
## still takes it from under the bot's nose.
const BOX_CLAIM_MARGIN: float = 5.0
## Room kept between the kart's side and a hazard it goes round, at least.
const HAZARD_MARGIN: float = 0.6
const RICOCHET_WALL_REACH: float = 9.5
## Extra room around a patch: its whole surface has to be cleared as the
## bot starts to return to its line.
const SLIPPERY_MARGIN: float = 0.6
## A hazard running at the kart that will be on it within this many seconds
## is coming (PowerDef.BotMoment.HAZARD_COMING).
const HAZARD_WARNING: float = 1.0
## From this far before a jump's ramp (metres) to the landing, the bot keeps
## its place across the road (unless it goes round a kart or a trap), so it
## takes off straight.
const JUMP_RUN_UP: float = 30.0
## How much further than usual it aims meanwhile.
const JUMP_AIM_FACTOR: float = 2.0
## In the air, the bot steers only if it would come down further than this
## outside its room on the road (metres; the room keeps
## RacingLine.EDGE_MARGIN from the edge).
const AIR_TOLERANCE: float = 0.5
## A moving obstacle of the track (TrackObstacle) is watched from this long
## before the bot meets it, at its speed.
const OBSTACLE_RANGE_TIME: float = 2.5
## Room kept between the ball and the kart, beyond touching.
const OBSTACLE_MARGIN: float = 0.4
## Doubt about when the bot meets the ball, either way: this much, in
## seconds, plus this share of the time until then (its speed may change).
const OBSTACLE_TIME_MARGIN: float = 0.05
const OBSTACLE_TIME_SPREAD: float = 0.06
## Rate at which the bot moves its aim across the road for an obstacle, in m/s ...
const OBSTACLE_SHIFT_RATE: float = 10.5
## ... and how fast it counts on getting its kart across, in m/s, from
## OBSTACLE_SETTLE_TIME on: a place further than that is out of reach.
const OBSTACLE_SIDE_SPEED: float = 5.2
const OBSTACLE_SETTLE_TIME: float = 0.15
## A clear place on the other side of the ball from the one it chose costs
## the bot this many metres more: it does not dither.
const OBSTACLE_SWITCH_COST: float = 2.0
## With no clear place within reach at its speed, the bot tries arriving
## later, at these shares of it, and lifts off or brakes for the first that
## works.
const OBSTACLE_SLOWER: Array[float] = [0.85, 0.7, 0.55, 0.4]
## A rain cloud over the road (RacePowers.Cloud) is watched from this long
## before the bot gets under it, at its speed; it keeps this much room
## between its kart's side and the cloud's edge going round it.
const CLOUD_RANGE_TIME: float = 3.0
const CLOUD_MARGIN: float = 1.0
## How fast its aim moves across the road to go round a cloud, in m/s.
const CLOUD_SHIFT_RATE: float = 14.0
## Clouds are big: a bot notices one more often than a trap, this share of
## the way from its skill.trap_awareness to always.
const CLOUD_NOTICE: float = 0.5
## A cloud is worth sending where the road under it turns tighter than this
## (metres of radius): sliding costs most there.
const CLOUD_TURN_RADIUS: float = 80.0
## Slowing for a slippery road, the bot looks at most this far ahead.
const SLIPPERY_REACH: float = 120.0
## Walls put by items (RacePowers.Wall): gone round from this long before
## them, with this much room past their ends (beyond half the kart), the
## aim moving across the road at WALL_SHIFT_RATE.
const WALL_RANGE_TIME: float = 2.5
const WALL_MARGIN: float = 1.0
const WALL_SHIFT_RATE: float = 14.0
## Rembobinage (LEADER_FAR): minimum current race distance to the target.
const REWIND_LEADER_DISTANCE: float = 50.0
## Super-turbo (SUPER_BOOST): rival items within this range make the bot wait.
const SUPER_BOOST_THREAT_RANGE: float = 25.0
## A wall put behind the bot (WALL_BEHIND) is for a kart following from
## this far behind (beyond where the wall stands) to FOLLOWER_RANGE, or a
## hazard running at it from behind.
const WALL_FOLLOWER_MIN: float = 2.0
## Late for the end of a wall, it slows down, to this share of its speed
## at most.
const WALL_SLOWEST: float = 0.5
## Against a wall, nose in, moving slower than this (m/s): it backs off at once,
## for this long, turning toward a point this far past the wall's end.
const WALL_STUCK_SPEED: float = 2.0
## Closer than this to a wall (its front to the wall's face) and slower
## than WALL_CLOSE_SPEED (after a choc, or backing off), too close to cross
## to its far end: it goes round by the end nearer the kart, the one a
## choc slides it to, on the shoulder if need be.
const WALL_CLOSE: float = 4.0
const WALL_CLOSE_SPEED: float = 9.2
const WALL_REVERSE_TIME: float = 0.25
const WALL_SPOT_PAST: float = 3.0
## Black Night (BotMoment.NIGHT_AHEAD): triggered when an unprotected rival is
## nearby or a turn tight enough to punish slow reflexes lies soon ahead.
const NIGHT_TURN_RADIUS: float = 60.0
const NIGHT_TURN_REACH: float = 60.0
const NIGHT_RIVAL_RANGE: float = 35.0
## Explosion around oneself: used when at least this many unprotected karts
## are within blast reach; others within this extra margin steer away.
const BLAST_MIN_TARGETS: int = 2
const BLAST_DODGE_EXTRA: float = 4.0
const BLAST_DODGE_MARGIN: float = 0.6
## Puppeteer: triggers when the kart ahead is within this far of a road edge,
## in a curve tighter than PUPPET_TURN_RADIUS, or approaching a hazard/wall.
const PUPPET_WALL_EDGE: float = 3.5
const PUPPET_TURN_RADIUS: float = 65.0
const PUPPET_LOOK_AHEAD: float = 35.0
## Open rift portals (RiftEffect): bots follow from this far along the road.
const RIFT_AIM_RANGE: float = 45.0
const RIFT_SHIFT_RATE: float = 11.5
## Meteor circles (MeteorEffect): watched from METEOR_RANGE_TIME ahead,
## dodged with this much extra room beyond the blast radius and half the kart.
const METEOR_RANGE_TIME: float = 2.5
const METEOR_MARGIN: float = 0.6
const METEOR_SHIFT_RATE: float = 14.0
const METEOR_NOTICE: float = 0.5
const METEOR_SLOWEST: float = 0.45

## Speed plans by line, kart and level, shared by all bots.
static var _plan_cache: Dictionary = {}

var skill: BotSkill

var _race: RaceManager
var _slot: int = -1
var _kart: Kart
var _rng := RandomNumberGenerator.new()
var _lines: Array[RacingLine] = []
## Per line: first point and length (in points) of its longest stretch of
## rough ground (grass, sand), where an all-terrain boost pays most; -1 and
## 0 for none; and where it starts along the centre line.
var _rough_starts := PackedInt32Array()
var _rough_lengths := PackedInt32Array()
var _rough_alongs := PackedFloat64Array()
## Per line: target speeds when driving with grip, and through drifts.
var _grip_speeds: Array[PackedFloat64Array] = []
var _drift_speeds: Array[PackedFloat64Array] = []
## Kart.stats_revision the plans were made for.
var _planned_revision: int = 0
var _line: int = 0
var _index: int = -1
## Last box-row projection and last set of corner speeds on slippery road.
var _box_projection_line: RacingLine
var _box_projection_index: int
var _box_projection_distance: float
var _box_projection_side: float
var _wet_speed_key: Array = []
var _wet_corners := PackedFloat64Array()
## Inputs on their way to the kart: the bot's reaction time.
var _queue: Array[KartInput] = []
var _inversion_seen_tick: int = -1
var _obscured_steers: Array[float] = []
var _last_road_steer: float = 0.0
var _press_tick: int = 0
var _wander_phases := Vector2.ZERO
## Per fork (the shortcut, then each TrackBranch): where it leaves the
## loop, and the line that takes it.
var _fork_starts := PackedFloat64Array()
var _fork_lines := PackedInt32Array()
## The fork coming up that the bot has made up its mind about; -1.
var _fork_chosen: int = -1
var _key_rng: RandomNumberGenerator
var _key_choice_lap: int = -1
var _seek_key: bool = false
## The turn the bot has made up its mind about (error, drift), on its line.
var _planned_turn: int = -1
var _turn_error: float = 0.0
var _drift_wanted: bool = false
var _release_bias: float = 0.0
## Speed the bot judged right for that turn, and whether it is a turn worth
## braking for at all.
var _turn_speed: float = INF
var _turn_needs_brakes: bool = false
## The turn being drifted through (or about to be), and its side.
var _drift_turn: int = -1
var _drift_side: int = 0
var _drift_press_ticks: int = 0
var _drift_strain_ticks: int = 0
var _passing: float = 0.0
## Whether what the bot last went round (_avoid_traffic) was a hazard.
var _passing_hazard: bool = false
var _ricochet_target := Vector3.INF
## Ticks the whole road may still be used, after going round a kart coming
## the other way (ONCOMING_HOLD).
var _dodge_ticks: int = 0
var _stuck_ticks: int = 0
var _reverse_ticks: int = 0
var _last_heading: float = 0.0
var _loop_lane: float = NAN
var _in_loop: bool = false
var _item_rng := RandomNumberGenerator.new()
## The item in hand, known by the tick its roulette ended; from when it is
## counted as held (its hold time runs from then), and from when it may go.
var _item_ready_tick: int = -1
var _item_armed_tick: int = 0
var _item_go_tick: int = 0
## Pressed during the last decision: the next one lets go, so presses count.
var _item_pressed: bool = false
var _duel_shot_cooldown_tick: int = 0
var _ulti_rng := RandomNumberGenerator.new()
## The ulti, once the gauge is full: counted as held from a tick, may go
## from another; and pressed during the last decision.
var _ulti_armed: bool = false
var _ulti_armed_tick: int = 0
var _ulti_go_tick: int = 0
var _ulti_pressed: bool = false
## Where boxes have colours: the row the bot chose a box from (-1: none),
## where that box stands across the road (NAN: no box of the family it
## wanted), and how far over the bot has moved for it.
var _box_row: int = -1
var _box_family: int = -1
var _box_index: int = -1
var _box_offset: float = NAN
var _box_shift: float = 0.0
## The jump coming up on the bot's line (-1: none), the shift from the line
## it keeps through it, where it will land, and whether it has taken off.
var _jump: int = -1
var _jump_offset: float = 0.0
var _jump_landing: int = -1
var _jump_flown: bool = false
# Per racing line, per obstacle of the track: the line's point where it
# passes under it, and that point's place across the road there.
var _obstacle_points: Array[PackedInt32Array] = []
var _obstacle_sides: Array[PackedFloat64Array] = []
## One period of each pendulum, as alternating lateral position and height.
var _obstacle_motion: Array[PackedFloat64Array] = []
# The obstacle coming up (-1: none), the place across the road where the bot
# chose to pass it (NAN: none yet), its misjudgment of the timing, in
# seconds, and how many it met (to draw that once per pass).
var _obstacle: int = -1
var _obstacle_target: float = NAN
var _obstacle_error: float = 0.0
var _obstacle_passes: int = 0
var _obstacle_shift: float = 0.0
# Speed it wants at most, to meet the obstacle later (INF: any).
var _obstacle_speed: float = INF
# Rain clouds: the shift that takes the bot round the one coming up, the
# side it chose (-1 left, 1 right, 0 none) and the cloud it chose it for,
# and the speed it wants at most for a slippery road (INF: any).
var _cloud_shift: float = 0.0
# While going round one: where it aims across the road (NAN: not going
# round any), and where it would aim without the cloud.
var _cloud_aim: float = NAN
var _cloud_base: float = 0.0
var _cloud_side: float = 0.0
var _cloud_id: int = -1
var _cloud_speed: float = INF
# For that cloud and line: the line's point nearest each of the cloud's
# frames, and that point's place across the road from the frame.
var _cloud_line: int = -1
var _cloud_points := PackedInt32Array()
var _cloud_sides := PackedFloat64Array()
## Going round a wall: the wall, the side chosen (-1 left, 1 right, 0 none
## yet), the aim across the road (absolute, NAN when none), what it is
## measured from, the shift it gives, the most it may go meanwhile, and
## the point of the line nearest the wall, per wall and line.
var _wall_id: int = -1
var _wall_side: float = 0.0
var _wall_aim: float = NAN
var _wall_base: float = 0.0
var _wall_shift: float = 0.0
var _wall_speed: float = INF
var _wall_line: int = -1
var _wall_point: int = 0
## Where to steer for, beside the wall, when it is nearer than where the bot
## aims (INF: where it aims).
var _wall_target := Vector3.INF
## Past the end of the wall it goes round, on its side (INF: none): where
## its nose turns when it backs off the wall.
var _wall_spot := Vector3.INF
var _rift_shift: float = 0.0
var _rift_target := Vector3.INF
## Going round a meteor circle: the hazard, the side chosen, the aim across
## the road (absolute, NAN when none), its reference, shift and speed cap.
var _meteor_id: int = -1
var _meteor_side: float = 0.0
var _meteor_aim: float = NAN
var _meteor_base: float = 0.0
var _meteor_shift: float = 0.0
var _meteor_speed: float = INF


func _init(p_skill: BotSkill = null) -> void:
	skill = p_skill if p_skill != null else DEFAULT_SKILL


## Readies the bot to drive kart `slot_index` of `race`: at the start of
## every race or restart, after the karts are on the grid.
func begin(race: RaceManager, slot_index: int) -> void:
	_race = race
	_slot = slot_index
	_kart = race.karts[slot_index] if slot_index < race.karts.size() else null
	_rng.seed = race.seed_for(slot_index)
	_item_rng.seed = hash([race.seed_for(slot_index), 1])
	_ulti_rng.seed = hash([race.seed_for(slot_index), 2])
	if race.race_key.enabled:
		_key_rng = RandomNumberGenerator.new()
		_key_rng.seed = hash([race.seed_for(slot_index), 3])
	_key_choice_lap = -1
	_seek_key = false
	_lines = []
	if race.track != null and _kart != null:
		_lines = RacingLine.lines_of(race.track)
	_rough_starts.resize(_lines.size())
	_rough_lengths.resize(_lines.size())
	_rough_alongs.resize(_lines.size())
	for k: int in _lines.size():
		var stretch := _longest_rough_stretch(_lines[k])
		_rough_starts[k] = stretch.x
		_rough_lengths[k] = stretch.y
		_rough_alongs[k] = race.track.path.closest_distance(_lines[k].points[stretch.x]) if stretch.x >= 0 else 0.0
	_fork_starts = PackedFloat64Array()
	_fork_lines = PackedInt32Array()
	for k: int in _lines.size():
		if _lines[k].through_shortcut:
			_fork_starts.append(race.track.definition.shortcut_from)
			_fork_lines.append(k)
		elif _lines[k].route > 0:
			_fork_starts.append(race.track.path.branch_starts[_lines[k].route - 1])
			_fork_lines.append(k)
	_obstacle_points = []
	_obstacle_sides = []
	_obstacle_motion = []
	if race.track != null and _kart != null:
		for obstacle: TrackObstacle in race.track.definition.obstacles:
			_obstacle_motion.append(_sample_pendulum(obstacle))
		for line: RacingLine in _lines:
			var points := PackedInt32Array()
			var sides := PackedFloat64Array()
			for o: int in race.track.definition.obstacles.size():
				var pivot := race.track.obstacle_pivots[o]
				var distance := race.track.definition.obstacles[o].distance
				var ground := race.track.path.frame_at(distance).origin
				var at := line.closest_index(ground, -1, 6, 24, distance)
				points.append(at)
				sides.append((line.points[at] - pivot.origin).dot(pivot.basis.x))
			_obstacle_points.append(points)
			_obstacle_sides.append(sides)
	_obstacle = -1
	_obstacle_target = NAN
	_obstacle_passes = 0
	_obstacle_shift = 0.0
	_obstacle_speed = INF
	_cloud_shift = 0.0
	_cloud_aim = NAN
	_cloud_base = 0.0
	_cloud_side = 0.0
	_cloud_id = -1
	_cloud_line = -1
	_cloud_speed = INF
	_meteor_id = -1
	_meteor_side = 0.0
	_meteor_aim = NAN
	_meteor_base = 0.0
	_meteor_shift = 0.0
	_meteor_speed = INF
	_plan_speeds()
	_line = 0
	_index = -1
	_queue = []
	_inversion_seen_tick = -1
	_obscured_steers.clear()
	_last_road_steer = 0.0
	for i: int in Simulation.ticks(skill.reaction_time):
		_queue.append(KartInput.new())
	var aim := race.go_tick - Simulation.ticks(RaceManager.START_BOOST_WINDOW * 0.5)
	_press_tick = aim + roundi(_rng.randfn(0.0, skill.start_spread) / Simulation.DT) - _queue.size()
	_wander_phases = Vector2(_rng.randf() * TAU, _rng.randf() * TAU)
	_fork_chosen = -1
	_planned_turn = -1
	_drift_wanted = false
	_turn_speed = INF
	_drift_turn = -1
	_drift_press_ticks = 0
	_drift_strain_ticks = 0
	_passing = 0.0
	_passing_hazard = false
	_ricochet_target = Vector3.INF
	_stuck_ticks = 0
	_reverse_ticks = 0
	_last_heading = _heading_of(_forward())
	_loop_lane = NAN
	_in_loop = false
	_item_ready_tick = -1
	_item_pressed = false
	_duel_shot_cooldown_tick = 0
	_ulti_armed = false
	_ulti_pressed = false
	_box_row = -1
	_box_family = -1
	_box_index = -1
	_box_offset = NAN
	_box_shift = 0.0
	_box_projection_line = null
	_wet_speed_key.clear()
	_jump = -1
	_rift_shift = 0.0
	_rift_target = Vector3.INF


func poll(tick: int) -> KartInput:
	if _race == null or _kart == null or _lines.is_empty():
		return KartInput.new()
	var mark := VisionEffect.on_kart(_kart)
	var extra_delay := 0
	var aim_error := 0.0
	if mark != null:
		var vision := mark.effect as VisionEffect
		var scale := vision.tier_peak_alpha(mark.count) if vision.flash else 1.0
		extra_delay = roundi(float(vision.steer_delay) * scale)
		aim_error = vision.aim_error * scale * sin(tick * Simulation.DT * TAU * 0.6 + _wander_phases.x)
	var drunk_mark := DrunkEffect.on_kart(_kart)
	if drunk_mark != null:
		var drunk := drunk_mark.effect as DrunkEffect
		extra_delay = maxi(extra_delay, drunk.bot_steer_delay)
		aim_error += drunk.bot_aim_error * sin(tick * Simulation.DT * TAU * 0.48 + _wander_phases.y)
	var night := BlackNightEffect.on_kart(_kart)
	if night != null and night.count != BlackNightEffect.ROLE_LAUNCHER:
		var night_effect := night.effect as BlackNightEffect
		extra_delay += night_effect.steer_delay
		aim_error += night_effect.aim_error * sin(tick * Simulation.DT * TAU * 0.45 + _wander_phases.y)
	_queue.append(_decide(tick, aim_error))
	var input: KartInput = _queue.pop_front()
	# A vision mark delays the wheel only. Keep pedals and button presses on
	# their ordinary schedule, even when the mark starts or expires.
	if extra_delay > 0:
		while _obscured_steers.size() < extra_delay:
			_obscured_steers.push_front(_last_road_steer)
		_obscured_steers.append(input.steer)
		input.steer = _obscured_steers.pop_front()
	elif not _obscured_steers.is_empty():
		_obscured_steers.clear()
	_last_road_steer = input.steer
	# Keep the plans in the queue in road coordinates. The mark can arrive
	# or expire while a command waits there, so compensate on delivery.
	if InversionEffect.on_kart(_kart) == null:
		_inversion_seen_tick = -1
	else:
		if _inversion_seen_tick < 0:
			_inversion_seen_tick = tick
		if tick - _inversion_seen_tick >= Simulation.ticks(skill.reaction_time * 0.5):
			input.steer = -input.steer
	# Delayed steering and button presses cannot carry into the helix.
	return KartInput.create(1.0, 0.0, 0.0) if _in_loop else input


## Racing line the bot follows now (tests, tools).
func current_line() -> RacingLine:
	return _lines[_line] if not _lines.is_empty() else null


func _decide(tick: int, aim_error: float) -> KartInput:
	if _race.phase == RaceManager.Phase.COUNTDOWN:
		return KartInput.create(1.0 if tick >= _press_tick else 0.0, 0.0, 0.0)
	var observations := _race.polling_bot_effects
	var puppet_victim := -1
	if _race.powers.is_active():
		puppet_victim = observations.puppet_victims[_slot] if observations != null \
				else PuppetEffect.controlled_by(_race.powers, _slot)
	if puppet_victim < 0 and _kart.stats_revision != _planned_revision:
		# Tuned in the settings menu: braking and turn speeds change with it.
		_plan_speeds()
		_planned_turn = -1
	if _lines[_line].holds_road:
		var holding := _holding_input(_lines[_line], tick, puppet_victim >= 0)
		if holding != null:
			return holding
	if puppet_victim >= 0:
		var puppet_input := _puppet_drive(puppet_victim)
		_choose_actions(tick, puppet_input, false)
		return puppet_input
	var state := _kart.state
	var stats := _kart.stats
	var delay := _queue.size() * Simulation.DT
	var flat_velocity := Vector3(state.velocity.x, 0.0, state.velocity.z)
	var speed := _kart.get_forward_speed()
	var heading := _heading_of(flat_velocity if speed > 3.0 else _forward())
	var turning := wrapf(heading - _last_heading, -PI, PI) / Simulation.DT
	_last_heading = heading
	# Where the kart will be, and which way it will go, when this input lands.
	var position := state.transform.origin + flat_velocity * delay
	heading += turning * delay

	var timing := _race.step_timing
	var locate_started := Time.get_ticks_usec() if timing != null else 0
	_choose_route()
	_keep_to_own_way(position)
	var line := _lines[_line]
	_locate(line, position)
	var share := _share_along(line, _index, position)
	if timing != null:
		timing.add_since(RaceStepTiming.Part.BOT_LOCATE, locate_started)
	_plan_turn(line)

	if _reverse_ticks > 0:
		_reverse_ticks -= 1
		var back := line.point_at(_index, share) + line.tangents[_index] * LOOKAHEAD_BASE
		var reverse_steer := 0.0
		if _wall_spot != Vector3.INF:
			# Backing off a wall: turn the nose toward its end, without turning
			# back into the wall if already angled wider than _wall_spot.
			back = _wall_spot
			var turn := _angle_to(_heading_of(_forward()), back - position)
			if _wall_side == 0.0 or turn * _wall_side >= 0.0:
				reverse_steer = -signf(turn)
		else:
			reverse_steer = -signf(_angle_to(_heading_of(_forward()), back - position))
		return KartInput.create(0.0, 1.0, reverse_steer)

	# Steering: aim at a point ahead on the line, shifted by the bot's own
	# variations, and ask for the turn rate that curves the path onto it.
	var lookahead := LOOKAHEAD_BASE + LOOKAHEAD_TIME * maxf(speed, 0.0)
	var ahead := line.advance(_index, share, lookahead)
	var target_index := int(ahead.x)
	var fragile := FragileEffect.on_kart(_kart) != null
	var own := _offset_at(line, share) + aim_error
	if not fragile:
		own += _aim_at_box(line, own, speed, target_index)
	own += _aim_at_rift(line, speed, own)
	own += _dodge_obstacle(line, position, speed, own, tick)
	own += _dodge_clouds(line, speed, own, target_index)
	own += _dodge_walls(line, speed, own, target_index)
	own += _dodge_meteors(line, speed, own, target_index)
	var left := line.road_left[target_index] if _dodge_ticks > 0 else line.room_left[target_index]
	var offset := clampf(own + _passing, -left, line.room_right[target_index])
	if fragile:
		var low := -minf(line.road_left[target_index], line.room_left[target_index])
		var high := line.room_right[target_index]
		var room := minf(FRAGILE_EDGE_ROOM, (high - low) * 0.25)
		offset = clampf(offset, low + room, high - room)
	var potato := HotPotatoEffect.on_kart(_kart)
	var potato_neighbor := -1
	if not fragile and (observations == null or observations.has_potato) \
			and _race.powers.is_active() and _race.progress != null and not _race.progress.is_out(_slot) \
			and _kart.is_grounded() and _jump < 0:
		potato_neighbor = _potato_neighbor(line, potato, position, delay, tick)
	var blast_threat := -1
	if not fragile and potato_neighbor < 0 and (observations == null or observations.has_charge) \
			and _kart.is_grounded() and _jump < 0:
		blast_threat = _blast_threat(position, delay)
	var target := line.point_at(target_index, ahead.y) + line.rights[target_index] * offset
	if potato_neighbor >= 0:
		var approach := ahead if potato != null else line.advance(_index, share, minf(lookahead, 6.0))
		var at := int(approach.x)
		var potato_offset := _potato_offset(line, at, position, potato_neighbor, potato != null)
		target = line.point_at(at, approach.y) + line.rights[at] * potato_offset
	elif blast_threat >= 0:
		var escape := line.advance(_index, share, minf(lookahead, 8.0))
		var at := int(escape.x)
		var escape_offset := _blast_escape_offset(line, at, position, blast_threat, _blast_safe_radius(blast_threat))
		target = line.point_at(at, escape.y) + line.rights[at] * escape_offset
	_follow_jump(line, share, own, Vector2(flat_velocity.x, flat_velocity.z).length())
	if _jump >= 0:
		# The same shift all along, aiming further ahead, for a steadier
		# line, going round a kart if need be; round a trap as usual (in
		# the air: _steer_in_the_air()).
		var far := line.advance(_index, share, lookahead * (1.0 if _passing_hazard else JUMP_AIM_FACTOR))
		var at := int(far.x)
		var room := line.road_left[at] if _dodge_ticks > 0 else line.room_left[at]
		target = line.point_at(at, far.y) + line.rights[at] \
				* clampf(_jump_offset + _passing, -room, line.room_right[at])
	if _wall_target != Vector3.INF and _jump < 0:
		target = _wall_target
	elif _ricochet_target != Vector3.INF and _jump < 0:
		target = _ricochet_target
	elif _rift_target != Vector3.INF and _jump < 0 and _obstacle < 0 and is_zero_approx(_cloud_shift):
		target = _rift_target
	var foot := _foot_of_slope(lookahead)
	if foot != Vector3.INF:
		target = foot
	var key_target := _key_target(position) if _race.race_key.enabled else Vector3.INF
	if key_target != Vector3.INF:
		target = key_target
	var to_target := Vector3(target.x - position.x, 0.0, target.z - position.z)
	var alpha := _angle_to(heading, to_target)
	var wanted_rate := 2.0 * sin(alpha) / maxf(to_target.length(), 1.0) * maxf(absf(speed), 4.0)

	var drifting := state.drift_direction != 0
	var input := KartInput.new()
	# Pedals act on the speed the kart will have once the inputs already on
	# their way have landed, as a driver allows for what they just did.
	var coming_speed := _speed_after_queue(speed, stats)
	var speeds := _drift_speeds[_line] if _drift_wanted or drifting else _grip_speeds[_line]
	var target_speed := speeds[_index]
	var may_brake := true
	var cautious := _cautious_speed(line, share, stats)
	if cautious < target_speed:
		target_speed = cautious
		may_brake = _turn_needs_brakes
	if _obstacle_speed < target_speed:
		target_speed = _obstacle_speed
		may_brake = true
	if _cloud_speed < target_speed:
		target_speed = _cloud_speed
		may_brake = true
	if _wall_speed < target_speed:
		target_speed = _wall_speed
		may_brake = true
	if _meteor_speed < target_speed:
		target_speed = _meteor_speed
		may_brake = true
	if key_target != Vector3.INF:
		target_speed = minf(target_speed, 16.0)
		may_brake = true
	if fragile:
		target_speed *= FRAGILE_SPEED_SHARE
		may_brake = true
	var pursuing := potato != null and potato_neighbor >= 0 and foot == Vector3.INF \
			and _wall_target == Vector3.INF and _jump < 0
	var dodging_blast := blast_threat >= 0 and foot == Vector3.INF and _wall_target == Vector3.INF and _jump < 0
	if pursuing:
		var other := _race.karts[potato_neighbor]
		var tangent := line.tangents[_index]
		if (other.state.transform.origin - position).dot(tangent) < 0.0:
			target_speed = minf(target_speed, maxf(2.0, other.state.velocity.dot(tangent) - 5.0))
			may_brake = true
	elif dodging_blast:
		var other := _race.karts[blast_threat]
		var tangent := line.tangents[_index]
		if (other.state.transform.origin - position).dot(tangent) >= -1.0:
			target_speed = minf(target_speed, maxf(0.0, other.state.velocity.dot(tangent) - 12.0))
			may_brake = true
	if drifting:
		input.steer = _drift_steer(wanted_rate, state.drift_direction, stats)
		if fragile or dodging_blast:
			_speed_control(input, coming_speed, target_speed, may_brake)
		elif _wall_target != Vector3.INF and _wall_side * state.drift_direction <= 0.0:
			_end_drift()
			_speed_control(input, coming_speed, target_speed, may_brake)
		else:
			input.drift = _keep_drifting(line, heading, turning, delay, wanted_rate, stats)
			input.throttle = 1.0 if coming_speed < target_speed + 3.0 else 0.0
	else:
		input.steer = wanted_rate / maxf(_turn_rate_at(speed, stats, 1.0), 0.1)
		if coming_speed < 0.0:
			input.steer = -input.steer
		_speed_control(input, coming_speed, target_speed, may_brake)
		if _wall_target != Vector3.INF:
			_drift_press_ticks = 0
			_drift_turn = -1
		elif _jump < 0 and key_target == Vector3.INF and not pursuing and not fragile and not dodging_blast:
			_maybe_start_drift(input, line, speed, wanted_rate, stats)
	if not _kart.is_grounded():
		input.steer = _steer_in_the_air(line, share, position, flat_velocity, stats)
	var avoid_ignore := potato_neighbor if pursuing else (blast_threat if dodging_blast else -1)
	_avoid_traffic(input, line, position, speed, own, target_index, avoid_ignore, fragile)
	_watch_for_stuck(input, speed, alpha)
	_choose_actions(tick, input)
	return input


## The helix follows a straight wheel. Its approach aims down the entry
## lane, and the other holding pieces are steered in the kart's own plane.
## Null lets the ordinary driver handle the rest of the lap.
func _holding_input(line: RacingLine, tick: int, controlling_puppet: bool) -> KartInput:
	var timing := _race.step_timing
	var locate_started := Time.get_ticks_usec() if timing != null else 0
	var path := _race.track.path
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var local := along
	var stretch := path.stretch_at(along, route)
	if route > 0 and path.on_branch(along, route):
		local = (along - path.branch_starts[route - 1]) * stretch
		path = path.branches[route - 1]
	var piece := path.segment_at(local)
	if timing != null:
		timing.add_since(RaceStepTiming.Part.BOT_LOCATE, locate_started)
	_in_loop = path.is_loop(piece)
	if _in_loop:
		_item_pressed = false
		_ulti_pressed = false
		return KartInput.create(1.0, 0.0, 0.0)
	if controlling_puppet:
		return null

	var next := piece + 1
	if next == path.segment_count() and path == _race.track.path:
		next = 0
	var to_loop := path.segment_range(piece).y - local if next < path.segment_count() and path.is_loop(next) else INF
	var approaching := to_loop <= LOOP_QUEUE_RANGE
	if not approaching and not path.holds(piece):
		_loop_lane = NAN
		return null

	var state := _kart.state
	var stats := _kart.stats
	var speed := _kart.get_forward_speed()
	var delay := _queue.size() * Simulation.DT
	var travel := maxf(speed, 0.0) * delay
	var lookahead := 6.0 + 0.45 * maxf(speed, 0.0)
	var position := state.transform.origin
	var target := Vector3.ZERO
	var input := KartInput.new()
	var turn := 0.0
	if approaching:
		var entry := path.frame_at(path.segment_range(next).x)
		if is_nan(_loop_lane):
			var room := _race.track.definition.road_width * 0.5 - RacingLine.EDGE_MARGIN
			_loop_lane = clampf((state.transform.origin - entry.origin).dot(entry.basis.x), -room, room)
		var lane := _loop_lane * smoothstep(LOOP_RUN_UP, LOOP_QUEUE_RANGE * 0.75, to_loop - travel)
		target = entry.origin + entry.basis.x * lane - entry.basis.z * (lookahead + travel - to_loop)
		position += state.velocity * delay
		# On the straight, allow for the turns already in the queue.
		for queued: KartInput in _queue:
			turn += queued.steer
		turn *= _turn_rate_at(speed, stats, 1.0) * Simulation.DT
		var cap := _loop_queue_speed(along, route) if to_loop > LOOP_RUN_UP else INF
		_speed_control(input, _speed_after_queue(speed, stats), cap, true)
	else:
		var at := line.index_at_track_distance(along + travel / stretch)
		target = _race.track.path.frame_at(along + lookahead / stretch, route).origin
		var coming := _speed_after_queue(speed, stats)
		var planned := _grip_speeds[_line][at]
		if coming > planned:
			input.brake = clampf((coming - planned) / 4.0, 0.3, 1.0)
		else:
			input.throttle = 1.0

	var basis := state.transform.basis
	var aim := target - position
	var angle := atan2(aim.dot(basis.x), -aim.dot(basis.z))
	input.steer = (angle - turn) * 2.5
	_index = line.index_at_track_distance(along)
	_last_heading = _heading_of(_forward())
	_passing = 0.0
	_choose_actions(tick, input)
	return input


func _choose_actions(tick: int, input: KartInput, with_ulti: bool = true) -> void:
	var timing := _race.step_timing
	var started := Time.get_ticks_usec() if timing != null else 0
	input.use_item = _use_item(tick, input)
	input.use_ability = with_ulti and _use_ulti(tick)
	if timing != null:
		timing.add_since(RaceStepTiming.Part.BOT_ITEMS, started)


## Match the next kart while there is still room to make a gap, counting
## distance along the route so a kart on the far side of the loop is clear.
func _loop_queue_speed(along: float, route: int) -> float:
	var length := _race.track.path.total_length
	var nearest := LOOP_HEADWAY * 1.5
	var cap := INF
	for other: int in _race.karts.size():
		if other == _slot or _race.is_eliminated(other) or _race.track_route(other) != route:
			continue
		var gap := fposmod(_race.track_distance(other) - along, length)
		if gap >= nearest:
			continue
		nearest = gap
		cap = maxf(12.0, _race.karts[other].get_forward_speed() + (gap - LOOP_HEADWAY) * 1.5)
	return cap


# --- Line --------------------------------------------------------------------

## Keeps track of the jump coming up on `line`: from JUMP_RUN_UP before its
## ramp, the bot keeps the shift from the line it aimed for then (`offset`,
## its own, going round others aside), so it goes straight along the road
## (jumps are on straights), unless it goes round a wall (_dodge_walls()):
## then the shift it wants for the wall, until it takes off. It works
## out where it will land at `speed` until it takes off; once it has come
## down again, the jump is over.
func _follow_jump(line: RacingLine, share: float, offset: float, speed: float) -> void:
	var next := (_index + 1) % line.points.size()
	var along := line.distances[_index] + share * fposmod(line.distances[next] - line.distances[_index], line.length)
	if _jump < 0:
		_jump = line.jump_ahead(along, JUMP_RUN_UP)
		if _jump < 0:
			return
		_jump_offset = offset
		_jump_flown = false
		_jump_landing = line.flight_end(_jump, speed, _kart.stats.gravity)
	var grounded := _kart.is_grounded()
	var on_ramp := fposmod(along - line.distances[line.jump_starts[_jump]], line.length) < line.length * 0.5
	if not grounded and on_ramp:
		_jump_flown = true
	elif _jump_flown:
		_jump = -1
		return
	elif grounded and _wall_side != 0.0:
		# A wall to go round past the jump: its place across the road
		# before taking off.
		_jump_offset = offset
	if grounded:
		_jump_landing = line.flight_end(_jump, speed, _kart.stats.gravity)
	var past_lip := fposmod(along - line.jump_lips[_jump], line.length)
	if grounded and past_lip < line.length * 0.5 \
			and past_lip > line.flight_length(_jump, maxf(speed, 1.0), _kart.stats.gravity):
		# Never took off (too slow), or put back on the track.
		_jump = -1


## In the air, the bot leaves the stick alone unless it would come down
## AIR_TOLERANCE outside its room on the road (by the wall, off the edge):
## where it lands on a jump, LOOKAHEAD_TIME ahead on any other flight, going
## on as it goes (`velocity`, from `position`, `share` of the way past its
## point of the line). Then it bends its path back in. Measured seen from
## above: high in the air, the kart is far above the road.
func _steer_in_the_air(line: RacingLine, share: float, position: Vector3, velocity: Vector3,
		stats: KartStats) -> float:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	if speed < 1.0:
		return 0.0
	var direction := flat / speed
	var reach := speed * LOOKAHEAD_TIME
	var at := int(line.advance(_index, share, reach).x)
	if _jump >= 0 and line.points_between(_index, _jump_landing) < line.points.size() / 2:
		at = _jump_landing
		reach = maxf(Vector3(line.points[at].x - position.x, 0.0, line.points[at].z - position.z).dot(direction), 1.0)
	var spot := position + direction * reach
	var right := Vector3(line.rights[at].x, 0.0, line.rights[at].z).normalized()
	var across := Vector3(spot.x - line.points[at].x, 0.0, spot.z - line.points[at].z).dot(right)
	var miss := across - clampf(across, -line.room_left[at] - AIR_TOLERANCE, line.room_right[at] + AIR_TOLERANCE)
	return _air_steer(-2.0 * miss * speed / (reach * reach), miss, speed, stats)


## Stick position in the air: none when `miss` is 0 (the bot would land
## where it may), else what bends the path at `wanted_rate` (KartStats.air_carve).
static func _air_steer(wanted_rate: float, miss: float, speed: float, stats: KartStats) -> float:
	var bend := _turn_rate_at(speed, stats, INF) * stats.air_steer_factor * stats.air_carve
	if miss == 0.0 or bend <= 0.0:
		return 0.0
	return clampf(wanted_rate / bend, -1.0, 1.0)


## Once per fork, as it comes up (ROUTE_CHOICE_RANGE): its way.
func _choose_route() -> void:
	var length := _race.track.path.total_length
	var along := _race.track_distance(_slot)
	for fork: int in _fork_starts.size():
		if _race.race_key.enabled and _lines[_fork_lines[fork]].through_shortcut:
			_choose_portal(_fork_lines[fork], along, length)
			continue
		var before_fork := fposmod(_fork_starts[fork] - along, length)
		if before_fork < ROUTE_CHOICE_RANGE.x or before_fork > ROUTE_CHOICE_RANGE.y:
			continue
		if fork != _fork_chosen:
			_fork_chosen = fork
			_choose_way(fork)
		return
	_fork_chosen = -1


## A decision is made once on the way to the hidden detour, using the
## bot's own stream. Approaches to a dropped key use the same lap budget.
func _key_target(where: Vector3) -> Vector3:
	var key := _race.race_key
	if not _race.is_racing() or not key.can_take(_race, _slot) or not _kart.is_grounded():
		return Vector3.INF
	var path := _race.track.path
	var along := _race.track_distance(_slot)
	var pickup := _race.track.definition.portal.key_distance if key.ground_until < 0 \
			else path.closest_distance(key.position)
	var ahead := wrapf(pickup - along, -path.total_length * 0.5, path.total_length * 0.5)
	if ahead < -3.0 or ahead > 36.0:
		return Vector3.INF
	var lap := _race.progress.current_lap(_slot)
	if _key_choice_lap != lap:
		_key_choice_lap = lap
		_seek_key = _key_rng.randf() < skill.key_chance
	if not _seek_key:
		return Vector3.INF
	var forward := -path.frame_at(pickup).basis.z
	var remaining := (key.position - where).dot(forward)
	if remaining < -2.0:
		return Vector3.INF
	var target := key.position
	# Aim past the key when close so the steering stays stable through it.
	target += forward * maxf(0.0, 7.0 - remaining)
	return target


func _choose_portal(shortcut: int, along: float, length: float) -> void:
	var key := _race.race_key
	var definition := _race.track.definition
	var until_fork := wrapf(definition.shortcut_from - along, -length * 0.5, length * 0.5)
	var where := _kart.state.transform.origin
	var remaining := key.distance_to_gate(where)
	if until_fork > 65.0 or until_fork < -75.0 or remaining < -0.5:
		return
	var eligible := _race.is_racing() and not _race.progress.is_out(_slot)
	var wanted := eligible and key.carrier == _slot
	if eligible and not wanted:
		var speed := maxf(_kart.get_forward_speed(), 5.0)
		var arrival_tick := _race.tick + Simulation.ticks(maxf(0.0, remaining) / speed + skill.reaction_time)
		var close_to_open_gate := remaining < minf(16.0, speed * 0.75) \
				and absf(key.across_gate(where)) < key.gate_width * 0.75
		var already_following := _line == shortcut
		wanted = arrival_tick < key.opened_until and (close_to_open_gate or already_following)
		if not wanted and key.carrier >= 0:
			var holder := _race.karts[key.carrier].state.transform
			var holder_remaining := key.distance_to_gate(holder.origin)
			var gap := remaining - holder_remaining
			wanted = gap > 0.0 and gap < minf(16.0, speed * 0.75) \
					and holder_remaining >= 0.0 and holder_remaining < RaceKey.APPROACH \
					and absf(key.across_gate(holder.origin)) < key.gate_width * 0.55 \
					and (-holder.basis.z).dot(-key.gate_frame.basis.z) > 0.8
	var target_line := shortcut if wanted else 0
	if _line != target_line:
		_switch_line(target_line)


## At fork `fork`: the faster way as often as skill.shortcut_chance says,
## else the other. The shortcut is the faster; at a branch, the faster is
## the one the bot's speed plans drive in less time (_faster_down()). An
## all-terrain boost in hand is kept for the shortcut: the bot takes it.
func _choose_way(fork: int) -> void:
	var other := _fork_lines[fork]
	var faster := other if _lines[other].through_shortcut or _faster_down(other) else 0
	var wanted := faster if _rng.randf() < skill.shortcut_chance else other - faster
	var held := _race.items.usable_item(_slot)
	if _lines[other].through_shortcut and held != null and held.bot_moment == PowerDef.BotMoment.ROUGH_AHEAD:
		wanted = other
	if wanted != _line:
		_switch_line(wanted)


## Whether line `line`, down a fork's branch, drives from where the fork
## leaves the loop to where it joins it again in less time than the line
## that keeps to the loop (_time_between()).
func _faster_down(line: int) -> bool:
	var path := _race.track.path
	var route := _lines[line].route
	var leave := path.frame_at(path.branch_starts[route - 1]).origin
	var join := path.frame_at(path.branch_ends[route - 1]).origin
	return _time_between(line, leave, join) < _time_between(0, leave, join)


## Seconds line `line` takes from its point nearest `from` to the one
## nearest `to`, within the bot's speed plan with grip, as fast as its kart
## speeds up, booster pads and slow ground on the line counted
## (RacingLine.drive_time()).
func _time_between(line: int, from: Vector3, to: Vector3) -> float:
	var racing := _lines[line]
	return racing.drive_time(racing.closest_index(from), racing.closest_index(to), _grip_speeds[line], _kart.stats)


## A bot far from its line on the other way of a fork than the one its line
## takes (pushed there, or put back there) takes the line of the way it is on.
func _keep_to_own_way(position: Vector3) -> void:
	var way := _way(_race.track_distance(_slot), _race.track_route(_slot))
	var line := _lines[_line]
	if way == line.route or _index < 0 or line.gap_to(_index, position) <= LOST_DISTANCE:
		return
	for k: int in _lines.size():
		if _lines[k].route == way and not _lines[k].through_shortcut:
			_switch_line(k)
			return


## The way a place `along` the loop on route `route` (TrackPath.locate) is
## on: that route where its fork's branch runs, else 0, the loop.
func _way(along: float, route: int) -> int:
	return route if _race.track.path.on_branch(along, route) else 0


## Whether two places along the loop, each on its route, are on the two
## ways of a fork: one down a branch, the other on the stretch of loop that
## branch doubles, or down another branch.
func _apart(along: float, route: int, other_along: float, other_route: int) -> bool:
	var path := _race.track.path
	var way := _way(along, route)
	var other_way := _way(other_along, other_route)
	if way == other_way:
		return false
	if way == 0:
		return path.on_branch(along, other_way)
	if other_way == 0:
		return path.on_branch(other_along, way)
	return true


## Follows line `line` from now on. Turns are numbered per line, so all that
## points at a turn of the old line goes, a drift under way included: the
## bot lets it go.
func _switch_line(line: int) -> void:
	_line = line
	_index = -1
	_jump = -1
	_planned_turn = -1
	_drift_wanted = false
	_drift_turn = -1
	_drift_press_ticks = 0
	_drift_strain_ticks = 0


func _locate(line: RacingLine, position: Vector3) -> void:
	if _index >= 0:
		_index = line.closest_index(position, _index)
	if _index < 0 or line.gap_to(_index, position) > LOST_DISTANCE:
		_index = line.closest_index(position, -1, 6, 24, _race.track_distance(_slot))


## How far between point `index` and the next one `position` stands.
static func _share_along(line: RacingLine, index: int, position: Vector3) -> float:
	return line.share_at(index, position)


## Sideways shift from the line the bot aims for, passing aside: its slow
## wander and its miss of the current turn.
func _offset_at(line: RacingLine, share: float) -> float:
	var along := line.distances[_index] + share * (line.distances[(_index + 1) % line.points.size()]
			- line.distances[_index])
	var wander := skill.line_wander * (0.6 * sin(TAU * along / WANDER_WAVELENGTHS.x + _wander_phases.x)
			+ 0.4 * sin(TAU * along / WANDER_WAVELENGTHS.y + _wander_phases.y))
	var miss := 0.0
	var turn := line.turn_at(_index)
	if turn >= 0 and turn == _planned_turn:
		var through := float(line.points_between(line.turn_starts[turn], _index)) / line.turn_lengths[turn]
		miss = _turn_error * sin(PI * through)
	return wander + miss


## When a turn comes up, the bot makes up its mind about it once: how much
## it will miss its line, and whether it will drift through it.
func _plan_turn(line: RacingLine) -> void:
	var turn := line.turn_at(_index)
	var upcoming := turn if turn >= 0 else line.next_turn(_index)
	if upcoming < 0 or upcoming == _planned_turn:
		return
	_planned_turn = upcoming
	# Mostly wide of the line (toward the outside of the turn), at times tight.
	var outside := -float(line.turn_sides[upcoming])
	var miss := absf(_rng.randfn(0.0, skill.turn_error))
	_turn_error = miss * (outside if _rng.randf() < 0.8 else -outside)
	_drift_wanted = line.turn_angles[upcoming] >= DRIFT_MIN_ANGLE and _rng.randf() < skill.drift_chance \
			and line.turn_leans[upcoming] <= DRIFT_MAX_LEAN
	_release_bias = deg_to_rad(_rng.randfn(0.0, skill.drift_release_error))
	var speeds := _drift_speeds[_line] if _drift_wanted else _grip_speeds[_line]
	var slowest := INF
	for k: int in line.turn_lengths[upcoming]:
		slowest = minf(slowest, speeds[(line.turn_starts[upcoming] + k) % line.points.size()])
	# A turn that can be taken flat out only gets a lift off, never brakes.
	var top := _kart.stats.max_speed
	_turn_needs_brakes = slowest < top
	_turn_speed = minf(slowest, top) * clampf(1.0 - absf(_rng.randfn(0.0, skill.turn_speed_error)), 0.5, 1.0)


# --- Speed -------------------------------------------------------------------

## Speed plans for every line, with grip and through drifts, for the
## kart's stats as they are now.
func _plan_speeds() -> void:
	_grip_speeds = []
	_drift_speeds = []
	for line: RacingLine in _lines:
		_grip_speeds.append(_speed_plan(line, false))
		_drift_speeds.append(_speed_plan(line, true))
	_planned_revision = _kart.stats_revision if _kart != null else 0


## Target speed at every point of `line`: as fast as the turn ahead allows
## with the grip (or the drift) the bot dares use, braking in time for it.
## Sand and grass slow the kart by themselves: the bot need not brake for them.
## Bots of the same level in the same kart get the very same plan: it is
## computed once and shared.
func _speed_plan(line: RacingLine, drifting: bool) -> PackedFloat64Array:
	var stats := _kart.stats
	var key := [line.get_instance_id(), drifting, skill.grip_share, skill.brake_share, stats.max_speed,
			stats.boost_speed_bonus, stats.brake_deceleration, stats.turn_rate, stats.turn_full_speed,
			stats.high_speed_turn_factor, stats.max_grip, stats.drift_turn_rate, stats.drift_steer_range,
			stats.gravity]
	if _plan_cache.has(key):
		return _plan_cache[key]
	var count := line.points.size()
	var top := stats.max_speed + stats.boost_speed_bonus
	var speeds := PackedFloat64Array()
	speeds.resize(count)
	for i: int in count:
		speeds[i] = _corner_speed(absf(line.curvatures[i]), line.grip_factors[i], stats, top, drifting)
		if line.holding_points[i] and not line.loop_points[i] and line.leans[i] > DRIFT_MAX_LEAN:
			speeds[i] = minf(speeds[i], HOLDING_BANK_SPEED)
	# No braking in the air: over a jump (as long as it is at top speed) the
	# bot must already be as slow as it has to be where it lands.
	var flying := PackedByteArray()
	flying.resize(count)
	for jump: int in line.jump_starts.size():
		var lip := line.lip_jumps.find(jump)
		for k: int in line.points_between(lip, line.flight_end(jump, top, stats.gravity)):
			flying[(lip + k) % count] = 1
	var braking := stats.brake_deceleration * skill.brake_share
	for lap: int in 2:
		for k: int in range(count - 1, -1, -1):
			if line.loop_points[k]:
				continue
			var next := (k + 1) % count
			var gap := (line.distances[next] if next > 0 else line.length) - line.distances[k]
			if flying[k] == 1:
				gap = 0.0
			speeds[k] = minf(speeds[k], sqrt(speeds[next] * speeds[next] + 2.0 * braking * gap))
	if _plan_cache.size() >= PLAN_CACHE_SIZE:
		# Only tuning makes new plans: forgetting old ones costs a recompute.
		_plan_cache.clear()
	_plan_cache[key] = speeds
	return speeds


## Fastest speed at which a bend of `curvature` can be held.
func _corner_speed(curvature: float, grip: float, stats: KartStats, top: float, drifting: bool) -> float:
	if curvature < 1e-4:
		return top
	if drifting:
		# A drift turns as fast at any speed.
		return minf(top, (stats.drift_turn_rate + stats.drift_steer_range) * skill.grip_share / curvature)
	var low := 0.0
	var high := top
	for i: int in 24:
		var middle := (low + high) * 0.5
		var limit := (stats.drift_turn_rate + stats.drift_steer_range) if drifting \
				else _turn_rate_at(middle, stats, grip)
		if middle * curvature <= limit * skill.grip_share:
			low = middle
		else:
			high = middle
	return low


## Fastest the kart can turn with grip at `speed`, in radians per second
## (the kart's own steering model, Kart._yaw_rate()).
static func _turn_rate_at(speed: float, stats: KartStats, grip: float) -> float:
	var size := absf(speed)
	var low := clampf(size / stats.turn_full_speed, 0.0, 1.0)
	var high := lerpf(1.0, stats.high_speed_turn_factor, clampf(size / stats.max_speed, 0.0, 1.0))
	var rate := stats.turn_rate * low * high
	if size > 0.0:
		rate = minf(rate, stats.max_grip * grip / size)
	return rate


## The speed the bot judged right for the turn coming up (or the one it is
## in), with braking in time to get there.
func _cautious_speed(line: RacingLine, share: float, stats: KartStats) -> float:
	if _planned_turn < 0:
		return INF
	var to_turn := 0.0
	if line.turn_at(_index) != _planned_turn:
		to_turn = fposmod(line.distances[line.turn_starts[_planned_turn]] - line.distances[_index]
				- share * (line.distances[(_index + 1) % line.points.size()] - line.distances[_index]),
				line.length)
	# No braking in the air.
	var here := line.distances[_index]
	for jump: int in line.jump_starts.size():
		if fposmod(line.jump_lips[jump] - here, line.length) < to_turn:
			to_turn = maxf(0.0, to_turn - line.flight_length(jump, _kart.get_forward_speed(), stats.gravity))
	var braking := stats.brake_deceleration * skill.brake_share
	return sqrt(_turn_speed * _turn_speed + 2.0 * braking * to_turn)


## Rough forward speed once the queued inputs have acted (no boost, flat
## road): enough for the pedals not to overshoot.
func _speed_after_queue(speed: float, stats: KartStats) -> float:
	var coming := speed
	for queued: KartInput in _queue:
		if queued.brake > 0.0 and queued.brake >= queued.throttle:
			if coming > Kart.STOP_SPEED:
				coming = maxf(0.0, coming - stats.brake_deceleration * queued.brake * Simulation.DT)
			else:
				coming = maxf(-stats.reverse_max_speed,
						coming - stats.reverse_acceleration * queued.brake * Simulation.DT)
		elif queued.throttle > 0.0:
			if coming < -Kart.STOP_SPEED:
				coming = minf(0.0, coming + stats.brake_deceleration * queued.throttle * Simulation.DT)
			else:
				var ratio := clampf(coming / stats.max_speed, 0.0, 1.0)
				coming += stats.acceleration * (1.0 - pow(ratio, stats.acceleration_curve)) \
						* queued.throttle * Simulation.DT
		else:
			coming = move_toward(coming, 0.0, stats.coast_deceleration * Simulation.DT)
	return coming


## Accelerator below the target speed, nothing just above it, brakes well
## above it (when `may_brake`).
func _speed_control(input: KartInput, speed: float, target_speed: float, may_brake: bool) -> void:
	if speed > target_speed + 1.5 and may_brake:
		input.brake = clampf((speed - target_speed) / 4.0, 0.3, 1.0)
	elif speed <= target_speed + 0.3:
		input.throttle = 1.0


# --- Drift -------------------------------------------------------------------

func _maybe_start_drift(input: KartInput, line: RacingLine, speed: float, wanted_rate: float,
		stats: KartStats) -> void:
	if _drift_press_ticks > 0:
		# Pressed, and no drift yet. The press may still be on its way to
		# the kart (reaction time); past that, let go, so that a later press
		# counts again.
		_drift_press_ticks += 1
		if _drift_press_ticks <= Simulation.ticks(DRIFT_PRESS_TIMEOUT) + _queue.size():
			input.drift = true
			if _drift_press_ticks <= _queue.size() + 1:
				# This command follows the entry press, even if the kart has
				# not received it yet. Steer for the slide, so a queue of
				# inward commands does not pull the new entry off its line.
				input.steer = _drift_steer(wanted_rate, _drift_side, stats)
			else:
				input.steer = _drift_side * Kart.DRIFT_STEER_THRESHOLD
		else:
			_drift_press_ticks = 0
			_drift_turn = -1
		return
	if not _drift_wanted or _planned_turn < 0 or not _kart.is_grounded():
		return
	if speed < stats.drift_min_speed + 1.0:
		return
	var lead := maxi(1, ceili(speed * DRIFT_LEAD_TIME / RacingLine.SPACING))
	var to_turn := line.points_between(_index, line.turn_starts[_planned_turn])
	var in_turn := line.turn_at(_index) == _planned_turn
	if not in_turn and to_turn > lead:
		return
	if in_turn and line.points_between(line.turn_starts[_planned_turn], _index) \
			> line.turn_lengths[_planned_turn] / 3:
		# Too far into the turn for a drift to pay.
		return
	_drift_turn = _planned_turn
	_drift_side = line.turn_sides[_drift_turn]
	input.drift = true
	input.steer = _drift_side * Kart.DRIFT_STEER_THRESHOLD
	_drift_press_ticks = 1
	_drift_strain_ticks = 0


## Stick position that gives turn rate `rate` in a drift to side `side`
## (the kart's own drift model, Kart._yaw_rate()).
static func _drift_steer(rate: float, side: int, stats: KartStats) -> float:
	return clampf((rate - side * stats.drift_turn_rate) / maxf(stats.drift_steer_range, 0.01), -1.0, 1.0)


## Holds the drift until the turn is nearly done: letting go swings the
## motion onto the nose, drift_slip_angle further into the turn, so the bot
## lets go that much early (plus its own error). It also lets go when the
## drift cannot follow the line.
func _keep_drifting(line: RacingLine, heading: float, turning: float, delay: float,
		wanted_rate: float, stats: KartStats) -> bool:
	_drift_press_ticks = 0
	var side := _kart.state.drift_direction
	var turn := _drift_turn
	if turn < 0 or turn >= line.turn_starts.size() or line.turn_sides[turn] != side:
		return false
	var exit_heading := _heading_of(line.tangents[line.turn_end(turn)])
	var remaining := side * wrapf(exit_heading - heading, -PI, PI) - side * turning * delay
	if line.turn_at(_index) != turn and line.points_between(line.turn_end(turn), _index) < line.points.size() / 2:
		remaining = minf(remaining, 0.0)
	if remaining <= deg_to_rad(stats.drift_slip_angle) + _release_bias:
		_end_drift()
		return false
	var lowest := side * stats.drift_turn_rate - stats.drift_steer_range
	var highest := side * stats.drift_turn_rate + stats.drift_steer_range
	if wanted_rate < lowest - 0.3 or wanted_rate > highest + 0.3:
		_drift_strain_ticks += 1
	else:
		_drift_strain_ticks = 0
	if _drift_strain_ticks > Simulation.ticks(DRIFT_STRAIN_TIME):
		_end_drift()
		return false
	return true


## No more drifting through this turn.
func _end_drift() -> void:
	if _planned_turn == _drift_turn:
		_drift_wanted = false
	_drift_turn = -1


# --- Other karts, getting unstuck ---------------------------------------------

## Moves over to pass a slower kart ahead on the line, or a trap it saw
## lying there, on the side with room; lifts off when there is none. A kart
## coming the other way is gone round sooner (ONCOMING_MARGIN...). `own`
## is the shift from the line the bot would aim for without passing anyone,
## at point `target` of the line, where it aims.
func _avoid_traffic(input: KartInput, line: RacingLine, position: Vector3, speed: float,
		own: float, target: int, contact_target: int = -1, fragile: bool = false) -> void:
	var tangent := line.tangents[_index]
	var right := line.rights[_index]
	var base := line.points[_index]
	var mine := (position - base).dot(right)
	var wanted := 0.0
	var nearest := INF
	var length := _race.track.path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var both_ways := line.both_ways[_index] > 0.0
	var kart_half := _kart.stats.chassis_size.x * 0.5
	var powers := _race.powers
	var observations := _race.polling_bot_effects if powers.race != null else null
	var check_effects := observations == null or observations.has_traffic_effects
	var own_giant := check_effects and GiantEffect.on_kart(_kart) != null
	var own_shrunk := check_effects and ShrinkEffect.on_kart(_kart) != null
	var can_be_spun := own_shrunk and not powers.passes(_slot, null) and not powers.is_protected(_slot)
	var isolated_partner := -1
	if check_effects:
		isolated_partner = observations.isolation_partners[_slot] if observations != null \
				else powers.isolated_partner(_slot)
	var elimination := _race.elimination
	var real_karts := _race.karts
	var kart_count := real_karts.size()
	var decoy_end := kart_count + powers.decoys.size()
	var fragile_room := FRAGILE_PASSING_ROOM if fragile else 0.0
	var rate := PASSING_RATE
	_passing_hazard = false
	_ricochet_target = Vector3.INF
	_dodge_ticks = maxi(_dodge_ticks - 1, 0)
	# Visit the same candidates in the same order: real karts, copies, hazards.
	# Assess each one immediately, keeping the first candidate on a tie.
	for k: int in decoy_end + powers.hazards.size():
		var spot: Vector3
		var pace := 0.0
		var room: float
		var oncoming := false
		var patch := false
		var rolling_shot: RacePowers.Hazard = null
		var is_threat_spot := false
		if k < kart_count:
			if k == _slot or k == contact_target or (elimination != null and elimination.is_eliminated(k)):
				continue
			var other := real_karts[k]
			var is_giant := false
			if check_effects:
				if observations != null:
					var flags := observations.traffic[k]
					var partner := observations.isolation_partners[k]
					if (flags & BotEffects.Traffic.HIDDEN) != 0 or ((isolated_partner >= 0 or partner >= 0) \
							and (isolated_partner != k or partner != _slot)):
						continue
					is_giant = (flags & BotEffects.Traffic.GIANT) != 0
				elif not other.state.effects.is_empty():
					if powers.is_invisible(k) or powers.isolated_apart(_slot, k) \
							or ShrinkEffect.on_kart(other) != null:
						continue
					is_giant = GiantEffect.on_kart(other) != null
				elif isolated_partner >= 0:
					continue
			if own_giant and not is_giant:
				continue
			var state := other.state
			pace = state.velocity.dot(tangent)
			if not fragile and not is_giant and not can_be_spun and speed - pace < 0.5:
				continue
			spot = state.transform.origin
			oncoming = both_ways and pace < 0.0 and absf(wrapf(_race.track_distance(k) - along,
					-length * 0.5, length * 0.5)) > TrackPath.SAME_PLACE
			room = PASSING_GAP + (ONCOMING_MARGIN if oncoming else 0.0) + fragile_room
			if is_giant and not own_giant and not powers.passes(_slot, null) \
					and not _apart(along, route, _race.track_distance(k), _race.track_route(k)):
				is_threat_spot = true
				room = maxf(room, maxf(PASSING_GAP, kart_half + kart_half * GiantEffect.scale_of(other)
						+ GIANT_DODGE_MARGIN))
			elif can_be_spun and not other.levers().ghost \
					and not _apart(along, route, _race.track_distance(k), _race.track_route(k)):
				is_threat_spot = true
				room = maxf(room, maxf(PASSING_GAP, kart_half * ShrinkEffect.scale_of(_kart)
						+ kart_half * GiantEffect.scale_of(other) + SHRINK_DODGE_MARGIN))
		elif k < decoy_end:
			var copy := powers.decoys[k - kart_count]
			if _apart(along, route, copy.along, copy.route) or not _believes_decoy(copy):
				continue
			spot = copy.frame.origin
			pace = (-copy.frame.basis.z * copy.speed).dot(tangent)
			room = PASSING_GAP + fragile_room
		else:
			var hazard := powers.hazards[k - decoy_end]
			if (hazard.effect is RicochetEffect or hazard.effect is DuelShotEffect) and _sees(hazard):
				spot = _ricochet_intercept(hazard, line, own, target, speed)
				if not spot.is_finite():
					continue
				rolling_shot = hazard
				oncoming = true
				room = maxf(PASSING_GAP, hazard.effect.radius + kart_half + HAZARD_MARGIN)
			elif not hazard.effect.moves() and not powers.is_flying(hazard) and _sees(hazard):
				patch = hazard.effect is SlipHazardEffect
				var margin := HAZARD_MARGIN + (SLIPPERY_MARGIN if patch else 0.0)
				spot = hazard.position
				# Clear of a blast too: another kart may set it off.
				room = maxf(PASSING_GAP, hazard.effect.reach() + kart_half + margin)
			else:
				continue
		var gap := spot - position
		var ahead := Vector3(gap.x, 0.0, gap.z).dot(tangent)
		var closing := speed - pace
		var cautious_kart := fragile and k < decoy_end
		var keep_clear := patch or cautious_kart or is_threat_spot
		var until := -room if keep_clear else 0.0
		var warning := 2.0 if keep_clear else 1.5
		var reach := 4.0 + maxf(closing, 0.0) * warning
		if cautious_kart or is_threat_spot:
			reach = maxf(reach, 12.0 if is_threat_spot else 8.0)
		var from_behind := is_threat_spot and ahead >= -GIANT_BEHIND_RANGE and ahead <= 0.0 and pace - speed > 0.5
		var dist := absf(ahead)
		if dist >= nearest:
			continue
		if not from_behind and (ahead <= until or ahead > reach or (closing < 0.5 and not keep_clear and rolling_shot == null)):
			continue
		# In the way when it is as far off the line, where it is, as the bot
		# is here. Where to go round it is measured from the line where the
		# bot aims: the line may cross the road in between. When keeping
		# clear, account for the intended lane too.
		var at := line.closest_index(spot, _index, 12 if from_behind else 0, 32)
		var there := (spot - line.points[at]).dot(line.rights[at])
		var crossing := rolling_shot != null and (there - mine) * (there - own) <= 0.0
		if not crossing and absf(there - mine) > room \
				and (not (keep_clear or rolling_shot != null) or absf(there - own) > room):
			continue
		nearest = dist
		_ricochet_target = Vector3.INF
		_passing_hazard = k >= decoy_end
		var normal_pass_rate := ISOLATION_PASSING_RATE if isolated_partner >= 0 and k < decoy_end else PASSING_RATE
		rate = ONCOMING_RATE if oncoming else (GIANT_DODGE_RATE if is_threat_spot else normal_pass_rate)
		if oncoming:
			_dodge_ticks = Simulation.ticks(ONCOMING_HOLD)
		var theirs := there if from_behind else (spot - line.points[target]).dot(line.rights[target])
		var go_left := theirs - room
		var go_right := theirs + room
		var left_ok := go_left >= -(line.road_left[target] if oncoming else line.room_left[target])
		var right_ok := go_right <= line.room_right[target]
		if cautious_kart:
			left_ok = go_left >= -minf(line.road_left[target], line.room_left[target]) + FRAGILE_EDGE_ROOM
			right_ok = go_right <= line.room_right[target] - FRAGILE_EDGE_ROOM
		# A kart coming the other way is passed on the right, as it passes
		# the bot on its own right, unless the bot is already clear on its left.
		var go_left_first := there > mine + (kart_half * 2.0 if oncoming else 0.0)
		if rolling_shot != null:
			# Avoid crossing in front of an oncoming shot when already beside its line.
			go_left_first = there > mine if crossing else theirs > own
			if rolling_shot.effect is BoomerangEffect:
				# The boomerang stays on this line. Avoid crossing it to dodge.
				go_left_first = (spot - position).dot(line.rights[at]) > 0.0
			elif rolling_shot.effect is SeekerEffect:
				go_left_first = (rolling_shot.position - position).dot(right) > 0.0
		if left_ok and (go_left_first or not right_ok):
			wanted = go_left - own
			if rolling_shot != null:
				_ricochet_target = _aim_around_shot(line, position, spot, ahead, -room)
		elif right_ok:
			wanted = go_right - own
			if rolling_shot != null:
				_ricochet_target = _aim_around_shot(line, position, spot, ahead, room)
		else:
			wanted = _passing
			if cautious_kart and ahead > 0.0 and closing > 0.5 and ahead < 4.0 + closing * 0.8:
				input.throttle = 0.0
				input.brake = maxf(input.brake, clampf(closing / 8.0, 0.3, 1.0))
			elif ahead > 0.0 and ahead < 3.5:
				input.throttle = 0.0
	_passing = move_toward(_passing, wanted if nearest < INF else 0.0, rate * Simulation.DT)

## A moving shot calls for an aim nearer than the normal racing line.
func _aim_around_shot(line: RacingLine, position: Vector3, spot: Vector3, ahead: float, room: float) -> Vector3:
	var near := line.advance(_index, _share_along(line, _index, position), clampf(ahead, 5.0, 9.0))
	var index := int(near.x)
	var point := line.point_at(index, near.y)
	var across := (spot - point).dot(line.rights[index]) + room
	return point + line.rights[index] * clampf(across, -line.road_left[index], line.room_right[index])



## Give the traffic avoidance a point on the road where the shot could
## meet the kart. Recomputed each tick, including just after a rebound.
func _ricochet_intercept(hazard: RacePowers.Hazard, line: RacingLine, own: float, target: int,
		speed: float) -> Vector3:
	var path := _race.track.path
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	if speed < 0.5 or _race.powers.passes(_slot, hazard) or _apart(along, route, hazard.along, hazard.route):
		return Vector3.INF
	var gap := wrapf(hazard.along - along, -path.total_length * 0.5, path.total_length * 0.5)
	var shot_frame := path.frame_at(hazard.along, hazard.route)
	var shot_speed := hazard.effect.speed
	var boomerang := hazard.effect as BoomerangEffect
	var seeker := hazard.effect as SeekerEffect
	var duel_shot := hazard.effect is DuelShotEffect
	if seeker != null:
		return Vector3.INF
	if boomerang != null:
		if hazard.pass_hits.has(_slot):
			return Vector3.INF
		shot_speed = boomerang.speed_at(hazard, _race.tick)
	var velocity := hazard.heading * shot_speed
	var closing := speed - velocity.dot(-shot_frame.basis.z)
	if absf(closing) < 0.5:
		return Vector3.INF
	var time := gap / closing
	if time <= 0.0 or time > (1.2 if duel_shot else 1.0) or _race.tick + Simulation.ticks(time) >= hazard.end_tick:
		return Vector3.INF
	var at := fposmod(along + speed * time / path.stretch_at(along, route), path.total_length)
	var frame := path.frame_at(at, route)
	var across := hazard.offset
	if seeker != null:
		if not hazard.seeker_coasting:
			var pursued := hazard.target_index
			var copy := hazard.target_decoy
			var wanted := copy.offset if copy != null else path.lateral_offset(
					_race.karts[pursued].state.transform.origin, _race.track_distance(pursued), route)
			var guiding := maxf(time - SeekerEffect.COAST_DISTANCE / absf(closing), 0.0)
			across = move_toward(across, wanted, seeker.lateral_speed * guiding)
	elif boomerang == null:
		across += velocity.dot(shot_frame.basis.x) * time
	var spot := frame.origin + frame.basis.x * across
	var clearance := hazard.effect.radius + _kart.stats.chassis_size.x * 0.5 + HAZARD_MARGIN
	var aim := line.points[target] + line.rights[target] * own
	var aimed_gap := (aim - spot).dot(frame.basis.x)
	var current_gap := (_kart.state.transform.origin - spot).dot(frame.basis.x)
	if aimed_gap * current_gap > 0.0 and minf(absf(aimed_gap), absf(current_gap)) > clearance:
		return Vector3.INF
	return spot


## A carrier lines up with a nearby kart, even one coming from behind.
## Other bots put space between themselves and a carrier on the same road.
func _potato_neighbor(line: RacingLine, potato: RunningEffect, position: Vector3,
		delay: float, tick: int) -> int:
	if potato == null and _race.powers.is_protected(_slot):
		return -1
	var nearest_slot := -1
	var nearest := 15.0 * 15.0
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	for i: int in _race.karts.size():
		if i == _slot:
			continue
		var kart := _race.karts[i]
		if potato == null and kart.state.effects.is_empty():
			continue
		var other_potato := HotPotatoEffect.on_kart(kart)
		if (potato == null and other_potato == null) or _race.progress.is_out(i) \
				or _race.powers.is_invisible(i) or _race.powers.isolated_apart(_slot, i):
			continue
		if potato != null:
			if other_potato != null or HotPotatoEffect.return_locked(potato, i, tick + _queue.size()) \
					or _race.powers.is_protected(i, _slot) or kart.levers().ghost:
				continue
		elif HotPotatoEffect.return_locked(other_potato, _slot, tick + _queue.size()) \
				or _race.powers.same_team(_slot, i):
			continue
		var gap := kart.state.transform.origin + kart.state.velocity * delay - position
		if gap.length_squared() >= nearest or absf(gap.y) > KartContacts.HEIGHT_CLEARANCE \
				or gap.dot(line.tangents[_index]) < -9.0 \
				or _apart(along, route, _race.track_distance(i), _race.track_route(i)):
			continue
		nearest = gap.length_squared()
		nearest_slot = i
	return nearest_slot


func _potato_offset(line: RacingLine, target: int, position: Vector3, other: int, pursuing: bool) -> float:
	var path := _race.track.path
	var where := _race.karts[other].state.transform.origin
	var other_road := path.frame_at(_race.track_distance(other), _race.track_route(other))
	var target_road := path.frame_at(line.alongs[target], line.route)
	var their_side := (where - other_road.origin).dot(other_road.basis.x)
	var line_side := (line.points[target] - target_road.origin).dot(target_road.basis.x)
	var aligned := their_side - line_side
	var low := -line.room_left[target]
	var high := line.room_right[target]
	if pursuing:
		return clampf(aligned, low, high)
	var left := clampf(aligned - 3.4, low, high)
	var right := clampf(aligned + 3.4, low, high)
	var own_road := path.frame_at(_race.track_distance(_slot), _race.track_route(_slot))
	var separation := (position - own_road.origin).dot(own_road.basis.x) - their_side
	if absf(separation) < 0.08:
		return right if right - aligned >= aligned - left else left
	return right if separation > 0.0 else left


## Whether the bot noticed `hazard` (skill.trap_awareness), decided once
## per hazard without drawing from any stream.
func _sees(hazard: RacePowers.Hazard) -> bool:
	if _race.powers.isolated_apart(_slot, hazard.owner):
		return false
	return posmod(hash([_race.race_seed, _slot, hazard.id]), 1000) < roundi(skill.trap_awareness * 1000.0)


func _believes_decoy(decoy: RacePowers.Decoy) -> bool:
	return decoy.owner != _slot and not _race.powers.isolated_apart(_slot, decoy.owner) \
			and not _race.powers.same_team(_slot, decoy.owner) \
			and decoy.end_tick > _race.tick \
			and posmod(hash([_race.seed_for(_slot), 4, decoy.id]), 1000) < roundi(skill.decoy_belief * 1000.0)


## A kart that will not move with the accelerator down (against a wall, or
## facing the wrong way at a standstill) backs off for a moment. Spinning
## out after a hit is no reason to.
func _watch_for_stuck(input: KartInput, speed: float, alpha: float) -> void:
	if _kart.is_spinning():
		_stuck_ticks = 0
		return
	var trying := input.throttle > 0.0 and input.brake == 0.0
	if trying and (absf(speed) < STUCK_SPEED or (absf(alpha) > deg_to_rad(110.0) and speed < 4.0)):
		_stuck_ticks += 1
	else:
		_stuck_ticks = 0
	if _stuck_ticks > Simulation.ticks(STUCK_TIME):
		_stuck_ticks = 0
		_reverse_ticks = Simulation.ticks(REVERSE_TIME)


# --- Items -----------------------------------------------------------------------

## Items, simply (docs §5.2): a fresh item waits a moment, then goes when
## its moment comes (PowerDef.bot_moment, _moment_has_come()). Held too
## long (_hold_time()), it goes anyway. A press lasts one decision, so each
## one counts.
func _use_item(tick: int, input: KartInput) -> bool:
	if _item_pressed:
		_item_pressed = false
		return false
	var partner := _race.powers.isolated_partner(_slot)
	if partner >= 0:
		return _use_duel_shot(tick, partner)
	var item := _race.items.usable_item(_slot)
	if item == null:
		return false
	if item.bot_moment == PowerDef.BotMoment.DODGE_HAZARD:
		var steer := _dash_steer(item)
		if is_zero_approx(steer):
			return false
		input.steer = steer
		_item_pressed = true
		return true
	if item.bot_moment == PowerDef.BotMoment.JUMP_HAZARD:
		_item_pressed = _spring_pays(item)
		return _item_pressed
	if item.bot_moment == PowerDef.BotMoment.TELEPORT_AHEAD:
		_item_pressed = _teleport_pays(item)
		return _item_pressed
	if item.bot_moment == PowerDef.BotMoment.GRAPPLE_AHEAD:
		_item_pressed = _grapple_pays(item)
		return _item_pressed
	if item.bot_moment == PowerDef.BotMoment.MARK_AHEAD or item.bot_moment == PowerDef.BotMoment.VISION_BEHIND \
			or item.bot_moment == PowerDef.BotMoment.FRAGILE_AHEAD:
		_item_pressed = _has_mark_shot(item)
		return _item_pressed
	if item.bot_moment == PowerDef.BotMoment.STEAL_BEHIND:
		for effect: PowerEffect in item.effects:
			if effect is StealEffect and effect.good_shot(_race.powers, _slot, _believes_decoy):
				_item_pressed = true
				return true
		return false
	var ready := _race.items.ready_ticks[_slot]
	if ready != _item_ready_tick:
		_item_ready_tick = ready
		_arm_item(tick)
	if tick < _item_go_tick or _kart.is_spinning():
		return false
	var timeout := item.bot_moment != PowerDef.BotMoment.RICOCHET_TARGET \
			and item.bot_moment != PowerDef.BotMoment.BOOMERANG_TARGET \
			and item.bot_moment != PowerDef.BotMoment.SEEKER_TARGET \
			and tick >= _item_armed_tick + Simulation.ticks(_hold_time(item))
	var ahead := not timeout and _moment_has_come(item)
	input.aim_item_back = item.can_aim_back and not ahead and _rear_shot_pays(item)
	var go := timeout or ahead or input.aim_item_back
	_item_pressed = go
	if go and _race.items.uses_left[_slot] > 1:
		# More uses to come (a triple item): the next one waits for this press
		# to reach the kart, and a moment more.
		_arm_item(tick + _queue.size() + 1)
	return go


func _use_duel_shot(tick: int, partner: int) -> bool:
	if tick < _duel_shot_cooldown_tick or _kart.is_spinning() \
			or IsolationEffect.ammo_of(_kart) <= 0 \
			or _race.powers.is_protected(partner, _slot) \
			or _race.powers.passes(partner, null):
		return false
	var side := -1.0 if IsolationEffect.shoots_back(_race.powers, _slot, partner) else 1.0
	if not _duel_partner_in_line(partner, side):
		return false
	_item_pressed = true
	_duel_shot_cooldown_tick = tick + DUEL_SHOT_COOLDOWN
	return true


func _duel_partner_in_line(partner: int, side: float) -> bool:
	if partner < 0 or partner >= _race.karts.size() or _race.is_eliminated(partner) \
			or _race.powers.is_invisible(partner):
		return false
	var path := _race.track.path
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var theirs_along := _race.track_distance(partner)
	var theirs_route := _race.track_route(partner)
	if _apart(along, route, theirs_along, theirs_route):
		return false
	var gap := side * wrapf(theirs_along - along, -path.total_length * 0.5, path.total_length * 0.5)
	var reach := DUEL_SHOT_REACH if side > 0.0 else FOLLOWER_RANGE
	if gap < AIM_RANGE.x or gap > reach:
		return false
	var from := _kart.state.transform.origin
	var target := _race.karts[partner].state.transform.origin
	var delta := target - from
	if absf(delta.y) > RacePowers.HEIGHT_CLEARANCE:
		return false
	delta.y = 0.0
	var heading := _race.powers._flat_forward(_kart.state.transform)
	if absf(delta.cross(heading).y) > skill.item_aim:
		return false
	return not _race.powers.shot_blocked(from, target, 0.0, _slot)


func _rear_shot_pays(item: ItemDef) -> bool:
	var shot := item.hazard()
	if shot == null or not _kart.is_grounded() or not _race.powers.can_fire(_slot, item, true):
		return false
	var reach := minf(AIM_RANGE.y, shot.speed * shot.lifetime * 0.5)
	var ricochet := shot is RicochetEffect
	if _kart_near(1.0, AIM_RANGE.x, reach, INF if ricochet else skill.item_aim, true):
		return false
	var path := _race.track.path
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var frame := path.frame_at(along, route)
	if not RicochetEffect.ribbon_is_safe(path, along, route) or _forward().dot(-frame.basis.z) < 0.5:
		return false
	var delay := _queue.size() * Simulation.DT
	var from := _kart.state.transform.origin + _kart.state.velocity * delay
	var aim := _forward().normalized() if ricochet else -frame.basis.z
	var offset := (from - frame.origin).dot(frame.basis.x)
	for other: int in _race.karts.size():
		if not _sees_racer(other):
			continue
		var there := _race.track_distance(other)
		var other_route := _race.track_route(other)
		var gap := fposmod(along - there, path.total_length) * path.stretch_at(along, route)
		if gap < AIM_RANGE.x or gap > FOLLOWER_RANGE or _apart(along, route, there, other_route) \
				or not RicochetEffect.ribbon_is_safe(path, there, other_route):
			continue
		var kart := _race.karts[other]
		var target := kart.state.transform.origin + kart.state.velocity * delay
		var delta := from - target
		var forward := delta.dot(aim)
		var across := delta.cross(aim).y if ricochet else path.lateral_offset(target, there, other_route) - offset
		if forward >= AIM_RANGE.x and forward <= FOLLOWER_RANGE and absf(delta.y) <= RacePowers.HEIGHT_CLEARANCE \
				and absf(across) <= skill.item_aim and -kart.state.transform.basis.z.dot(aim) > 0.5 \
				and not _race.powers.is_protected(other, _slot):
			return true
	return false


## The ulti, as an item (_use_item()): once the gauge is full, it waits a
## moment, then goes when its moment comes, or once held too long.
func _use_ulti(tick: int) -> bool:
	if _ulti_pressed:
		_ulti_pressed = false
		return false
	var ulti := _race.abilities.usable_ulti(_slot)
	if ulti == null:
		_ulti_armed = false
		return false
	if ulti.bot_moment == PowerDef.BotMoment.REWIND_RECOVERY:
		_ulti_pressed = _race.abilities.recent_rewind_mishap(_slot) \
				and _race.powers.can_fire(_slot, ulti)
		return _ulti_pressed
	if ulti.bot_moment == PowerDef.BotMoment.INVISIBILITY \
			and SwapEffect.warn_ticks(_race.powers, _slot) > _queue.size() \
			and _race.powers.can_fire(_slot, ulti):
		_ulti_pressed = true
		return true
	if not _ulti_armed:
		_ulti_armed = true
		_ulti_armed_tick = tick
		_ulti_go_tick = tick + Simulation.ticks(_ulti_rng.randf_range(ITEM_WAIT.x, ITEM_WAIT.y))
	if ulti.bot_moment == PowerDef.BotMoment.LEADER_FAR:
		var waited := tick >= _ulti_armed_tick + Simulation.ticks(_hold_time(ulti))
		_ulti_pressed = _leader_far_pays(ulti) or (waited and _leader_unprotected(ulti))
		return _ulti_pressed
	if tick < _ulti_go_tick or _kart.is_spinning() or not _race.powers.can_fire(_slot, ulti):
		return false
	var waited := tick >= _ulti_armed_tick + Simulation.ticks(_hold_time(ulti))
	if ulti.bot_moment == PowerDef.BotMoment.SWAP_AHEAD:
		_ulti_pressed = _swap_pays(ulti, waited)
		return _ulti_pressed
	var can_fire_without_target := ulti.bot_moment != PowerDef.BotMoment.RIFT_AHEAD \
			and ulti.bot_moment != PowerDef.BotMoment.ISOLATION_AHEAD
	_ulti_pressed = _moment_has_come(ulti) or (waited and can_fire_without_target)
	return _ulti_pressed


func _leader_unprotected(ulti: PowerDef) -> bool:
	if _kart.is_spinning() or _race.progress == null:
		return false
	var targets := _race.powers.targets(_slot, RacePowers.Target.LEADER)
	if targets.is_empty():
		return false
	var leader := targets[0]
	if _race.powers.is_protected(leader, _slot) or _race.powers.passes(leader, null):
		return false
	return _race.powers.can_fire(_slot, ulti)


func _leader_far_pays(ulti: PowerDef) -> bool:
	if not _leader_unprotected(ulti):
		return false
	var leader := _race.powers.targets(_slot, RacePowers.Target.LEADER)[0]
	var progress := _race.progress
	return progress.race_distances[leader] - progress.race_distances[_slot] >= REWIND_LEADER_DISTANCE


## The item in hand may go a moment after tick `from`, and goes anyway
## its hold time after it.
func _arm_item(from: int) -> void:
	_item_armed_tick = from
	_item_go_tick = from + Simulation.ticks(_item_rng.randf_range(ITEM_WAIT.x, ITEM_WAIT.y))


## How long `power` waits for its moment: its bot_wait_max, but no more
## than ITEM_HOLD_MAX when it is kept for rough ground that the line does
## not have, or that will not come again before the finish (it goes like a
## turbo).
func _hold_time(power: PowerDef) -> float:
	var rough_ahead := _rough_starts[_line] >= 0 and _comes_before_finish(_rough_alongs[_line])
	if power.bot_moment == PowerDef.BotMoment.ROUGH_AHEAD and not rough_ahead:
		return minf(power.bot_wait_max, ITEM_HOLD_MAX)
	return power.bot_wait_max


## Whether the moment `power` waits for has come (PowerDef.BotMoment): a
## boost on a road clear of turns, an all-terrain one where the line leaves
## the road, a hazard sent ahead at a kart in line with the bot, a bomb
## thrown over karts ahead that will drive into where it lands, one dropped
## behind for a kart following close, a defence when a hazard comes.
func _moment_has_come(power: PowerDef) -> bool:
	match power.bot_moment:
		PowerDef.BotMoment.CLEAR_ROAD:
			return _road_clear(power)
		PowerDef.BotMoment.ROUGH_AHEAD:
			return _all_terrain_pays(power)
		PowerDef.BotMoment.KART_AHEAD:
			return _kart_in_line(power, 1.0)
		PowerDef.BotMoment.KART_BEHIND:
			return _kart_in_line(power, -1.0)
		PowerDef.BotMoment.HAZARD_COMING:
			return _hazard_coming()
		PowerDef.BotMoment.INVISIBILITY:
			return _hazard_coming() or _kart_near(1.0, 0.0, 6.0, 1.8) or _kart_near(-1.0, 0.0, 6.0, 1.8)
		PowerDef.BotMoment.ROAD_AHEAD:
			return _road_ahead(power)
		PowerDef.BotMoment.CLOUD_TARGETS:
			return _cloud_pays(power)
		PowerDef.BotMoment.WALL_BEHIND:
			return _wall_pays(power)
		PowerDef.BotMoment.RICOCHET_TARGET:
			return _ricochet_pays(power)
		PowerDef.BotMoment.BOOMERANG_TARGET:
			return _boomerang_pays(power)
		PowerDef.BotMoment.SEEKER_TARGET:
			return _seeker_pays(power)
		PowerDef.BotMoment.DECOY_BEHIND:
			return _decoy_pays(power)
		PowerDef.BotMoment.NIGHT_AHEAD:
			return _night_pays()
		PowerDef.BotMoment.SWAP_AHEAD:
			return _swap_pays(power)
		PowerDef.BotMoment.AROUND_CLOSE:
			return _around_close(power)
		PowerDef.BotMoment.PUPPET_AHEAD:
			return _puppet_pays(power)
		PowerDef.BotMoment.GIANT_PACK:
			return _giant_pays(power)
		PowerDef.BotMoment.SHRINK_PACK:
			return _shrink_pays(power)
		PowerDef.BotMoment.RIFT_AHEAD:
			return _rift_pays(power)
		PowerDef.BotMoment.CLONE:
			return _clone_pays(power)
		PowerDef.BotMoment.PACK_TARGETS:
			return _pack_pays(power)
		PowerDef.BotMoment.METEOR_TARGETS:
			return _meteor_pays(power)
		PowerDef.BotMoment.ISOLATION_AHEAD:
			return _isolation_pays(power)
		PowerDef.BotMoment.SUPER_BOOST:
			return _super_boost_pays(power)
		PowerDef.BotMoment.HEAL_SELF:
			return _heal_pays(power)
	return false


func _super_boost_pays(_power: PowerDef) -> bool:
	if _kart.is_boosting() or _kart.state.drift_direction != 0 or not _kart.is_grounded() \
			or _hazard_coming():
		return false
	var length := _race.track.path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	for other: int in _race.karts.size():
		if not _sees_racer(other) or _race.powers.same_team(_slot, other):
			continue
		var other_along := _race.track_distance(other)
		var other_route := _race.track_route(other)
		if _apart(along, route, other_along, other_route):
			continue
		var gap := absf(wrapf(other_along - along, -length * 0.5, length * 0.5))
		if gap <= SUPER_BOOST_THREAT_RANGE and other < _race.items.held.size() \
				and _race.items.held[other] != null:
			return false
	return true


func _heal_pays(power: PowerDef) -> bool:
	if not _race.powers.can_fire(_slot, power):
		return false
	for running: RunningEffect in _kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and SoinEffect.is_negative(running.effect):
			return true
	return _hazard_coming()


func _isolation_pays(power: PowerDef) -> bool:
	if not _race.powers.can_fire(_slot, power) or _kart.is_spinning():
		return false
	for effect: PowerEffect in power.effects:
		var iso := effect as IsolationEffect
		if iso == null:
			continue
		var target := iso.target_ahead(_race.powers, _slot)
		if target < 0 or _race.powers.is_protected(target, _slot) or _race.powers.passes(target, null):
			continue
		if _race.karts[target].state.transform.origin.distance_to(_kart.state.transform.origin) \
				<= ISOLATION_TRIGGER_RANGE:
			return true
	return false


func _clone_pays(power: PowerDef) -> bool:
	var powers := _race.powers
	return powers.can_fire(_slot, power) and powers.active_clone(_slot) == null \
			and (_hazard_coming(true) or _kart_near(1.0, 2.0, 28.0, 4.5, false, true)
			or _kart_near(-1.0, 2.0, 28.0, 4.5, false, true))


func _rift_pays(power: PowerDef) -> bool:
	if not _race.powers.can_fire(_slot):
		return false
	for effect: PowerEffect in power.effects:
		var rift := effect as RiftEffect
		if rift != null and rift.straight_ahead(_race.powers, _slot):
			return true
	return false


func _shrink_pays(_power: PowerDef) -> bool:
	if not _kart.is_grounded():
		return false
	var length := _race.track.path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var ahead_count := 0
	for other: int in _race.karts.size():
		if other == _slot or (_race.progress != null and _race.progress.is_out(other)) \
				or _race.powers.isolated_apart(_slot, other):
			continue
		if _race.powers.passes(other, null) or _race.powers.is_protected(other, _slot):
			continue
		var other_along := _race.track_distance(other)
		var other_route := _race.track_route(other)
		if _apart(along, route, other_along, other_route):
			continue
		var gap := wrapf(other_along - along, -length * 0.5, length * 0.5)
		if gap >= SHRINK_PACK_RANGE.x and gap <= SHRINK_PACK_RANGE.y:
			ahead_count += 1
			if ahead_count >= 2:
				return true
	return false


func _around_close(power: PowerDef) -> bool:
	if not _race.powers.can_fire(_slot, power):
		return false
	var hazard := power.hazard()
	var reach := hazard.blast_radius if hazard != null and hazard.explodes() else 9.0
	var count := 0
	for other: int in _race.powers.targets(_slot, RacePowers.Target.AROUND, reach):
		if not _race.powers.is_protected(other, _slot) and not _race.powers.passes(other, null):
			count += 1
			if count >= BLAST_MIN_TARGETS:
				return true
	return false


## For Black Night (BotMoment.NIGHT_AHEAD): an unprotected rival not yet in the
## dark is racing, and either a curve lies soon ahead or a rival is nearby.
func _night_pays() -> bool:
	if _race.progress == null or _race.progress.is_out(_slot):
		return false
	var powers := _race.powers
	var path := _race.track.path
	var length := path.total_length
	var along := _race.track_distance(_slot)
	var has_target := false
	var close_rival := false
	for other: int in powers.targets(_slot, RacePowers.Target.OTHERS):
		if powers.is_protected(other, _slot) or powers.passes(other, null):
			continue
		if BlackNightEffect.is_affected(_race.karts[other]):
			continue
		has_target = true
		var gap := absf(wrapf(_race.track_distance(other) - along, -length * 0.5, length * 0.5))
		if gap <= NIGHT_RIVAL_RANGE:
			close_rival = true
			break
	if not has_target:
		return false
	if close_rival:
		return true
	return path.tightest_radius_between(along, along + NIGHT_TURN_REACH) < NIGHT_TURN_RADIUS


func _blast_safe_radius(other: int) -> float:
	var charge := _race.powers.charging(other)
	var hazard := charge.power.hazard() if charge != null and charge.power != null else null
	if hazard == null or not hazard.explodes():
		return 0.0
	return hazard.blast_radius + _kart.stats.chassis_size.z * 0.5 + BLAST_DODGE_MARGIN


func _blast_threat(position: Vector3, delay: float) -> int:
	if not _race.powers.is_active() or (_race.progress != null and _race.progress.is_out(_slot)):
		return -1
	if _race.powers.is_protected(_slot) or _kart.levers().untouchable:
		return -1
	var best_kart := -1
	var best_dist := INF
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var flat_vel := Vector3(_kart.state.velocity.x, 0.0, _kart.state.velocity.z)
	for other: int in _race.karts.size():
		var other_kart := _race.karts[other]
		if other == _slot or _race.is_eliminated(other) or other_kart.state.effects.is_empty():
			continue
		var charge := _race.powers.charging(other)
		if charge == null or _race.powers.isolated_apart(_slot, other) or _race.powers.same_team(_slot, other):
			continue
		var safe := _blast_safe_radius(other)
		if safe <= 0.0:
			continue
		if _apart(along, route, _race.track_distance(other), _race.track_route(other)):
			continue
		var time_left := charge.ticks_left * Simulation.DT
		var predict := maxf(time_left - delay, 0.0)
		var other_pos := other_kart.state.transform.origin + other_kart.state.velocity * time_left
		var my_pos := position + flat_vel * predict
		if absf(other_pos.y - my_pos.y) > RacePowers.HEIGHT_CLEARANCE + 1.0:
			continue
		var dist := Vector2(my_pos.x - other_pos.x, my_pos.z - other_pos.z).length()
		if dist < safe + BLAST_DODGE_EXTRA and dist < best_dist:
			best_dist = dist
			best_kart = other
	return best_kart


func _blast_escape_offset(line: RacingLine, at: int, position: Vector3, other: int, safe_radius: float) -> float:
	var path := _race.track.path
	var other_kart := _race.karts[other]
	var charge := _race.powers.charging(other)
	var time_left := charge.ticks_left * Simulation.DT if charge != null else 0.0
	var where := other_kart.state.transform.origin + other_kart.state.velocity * time_left
	var other_road := path.frame_at(_race.track_distance(other), _race.track_route(other))
	var target_road := path.frame_at(line.alongs[at], line.route)
	var their_side := (where - other_road.origin).dot(other_road.basis.x)
	var line_side := (line.points[at] - target_road.origin).dot(target_road.basis.x)
	var aligned := their_side - line_side
	var low := -line.room_left[at]
	var high := line.room_right[at]
	var left := clampf(aligned - safe_radius, low, high)
	var right := clampf(aligned + safe_radius, low, high)
	var own_road := path.frame_at(_race.track_distance(_slot), _race.track_route(_slot))
	var separation := (position - own_road.origin).dot(own_road.basis.x) - their_side
	var left_clear := absf(left - aligned)
	var right_clear := absf(right - aligned)
	if left_clear >= safe_radius and right_clear >= safe_radius:
		return right if separation >= 0.0 else left
	return right if right_clear >= left_clear else left


func _giant_pays(_power: PowerDef) -> bool:
	if not _kart.is_grounded():
		return false
	if _hazard_coming():
		return true
	var path := _race.track.path
	var length := path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var ahead_count := 0
	var close_ahead := 0
	for other: int in _race.karts.size():
		if other == _slot or (_race.progress != null and _race.progress.is_out(other)) \
				or _race.powers.isolated_apart(_slot, other):
			continue
		if _race.powers.passes(other, null) or _race.powers.same_team(_slot, other):
			continue
		var other_along := _race.track_distance(other)
		var other_route := _race.track_route(other)
		if _apart(along, route, other_along, other_route):
			continue
		var gap := wrapf(other_along - along, -length * 0.5, length * 0.5)
		if gap >= GIANT_PACK_RANGE.x and gap <= GIANT_PACK_RANGE.y:
			ahead_count += 1
			if gap <= GIANT_CLOSE_RANGE:
				close_ahead += 1
	return ahead_count >= 2 or close_ahead >= 1


func _meteor_pays(power: PowerDef) -> bool:
	var meteor := power.meteor()
	if meteor == null:
		return false
	return meteor.good_shot(_race.powers, _slot) and _race.powers.can_fire(_slot, power)


func _ricochet_pays(power: PowerDef) -> bool:
	var shot := power.hazard() as RicochetEffect
	if shot == null or (not shot.allow_air_launch and not _kart.is_grounded()):
		return false
	var track := _race.track
	var path := track.path
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var offset := path.lateral_offset(_kart.state.transform.origin, along, route)
	var nearby := false
	for ahead: float in [0.0, 10.0, 20.0]:
		for side: float in [-1.0, 1.0]:
			if RicochetEffect.has_border(path, along + ahead, route, side) \
					and shot.edge_limit(track, along + ahead, route, side) - side * offset <= RICOCHET_WALL_REACH:
				nearby = true
	if not nearby:
		for wall: RacePowers.Wall in _race.powers.walls:
			var gap := fposmod(wall.along - along, path.total_length)
			if wall.hits_left > 0 and gap <= 20.0 and not _apart(along, route, wall.along, wall.route) \
					and not _race.powers.isolated_apart(_slot, wall.owner):
				nearby = true
	return nearby and _kart_near(1.0, AIM_RANGE.x, AIM_RANGE.y, INF, true) \
			and _race.powers.can_fire(_slot, power) and shot.has_clear_muzzle(_race.powers, _slot)


func _boomerang_pays(power: PowerDef) -> bool:
	var shot := power.hazard() as BoomerangEffect
	if shot == null or shot.speed <= 0.0 or (not shot.allow_air_launch and not _kart.is_grounded()):
		return false
	var speed := maxf(0.0, _kart.get_forward_speed())
	var closing := maxf(0.0, shot.speed - speed)
	# Assume the target is moving as fast as the bot. Count only the part
	# of the outbound flight in which the shot gains distance on it.
	var reach := 2.0 + shot.outbound_time * closing * closing / (2.0 * shot.speed)
	var across := shot.radius + _kart.stats.chassis_size.x * 0.5
	var target := _kart_near(1.0, AIM_RANGE.x, reach, across, true) \
			or _kart_near(-1.0, 2.5, 25.0, across, true)
	return target and _race.powers.can_fire(_slot, power)


func _seeker_pays(power: PowerDef) -> bool:
	var shot := power.hazard() as SeekerEffect
	if shot == null or not _race.powers.can_fire(_slot, power):
		return false
	var aimed := _race.powers.targets(_slot, RacePowers.Target.AHEAD_OR_BEHIND)
	if aimed.is_empty():
		return false
	var target := aimed[0]
	var target_ahead := _race.progress == null or _race.progress.places[target] < _race.progress.places[_slot]
	if target_ahead and shot.decoy_ahead(_race.powers, _slot, target, _believes_decoy) != null:
		return true
	return not _race.powers.is_protected(target, _slot) and not _race.powers.passes(target, null)


func _decoy_pays(power: PowerDef) -> bool:
	var powers := _race.powers
	return powers.can_fire(_slot, power) and not powers.is_protected(_slot) \
			and (_hazard_coming(true) or _kart_near(-1.0, 4.0, FOLLOWER_RANGE, skill.item_aim, false, true))


func _puppet_pays(power: PowerDef) -> bool:
	var puppet := power.puppet()
	if puppet == null or not _race.powers.can_fire(_slot, power):
		return false
	var victim := puppet.target_ahead(_race.powers, _slot)
	if victim < 0 or _race.powers.is_protected(victim, _slot) or _race.powers.passes(victim, null):
		return false
	var path := _race.track.path
	var length := path.total_length
	var v_along := _race.track_distance(victim)
	var v_route := _race.track_route(victim)
	var v_offset := path.lateral_offset(_race.karts[victim].state.transform.origin, v_along, v_route)
	if absf(v_offset) >= _race.track.definition.road_width * 0.5 - PUPPET_WALL_EDGE:
		return true
	var stretch := path.stretch_at(v_along, v_route)
	for step: float in [0.0, 15.0, 30.0]:
		var at := fposmod(v_along + step / stretch, length)
		if absf(path.curvature_at(at, v_route)) > 1.0 / PUPPET_TURN_RADIUS:
			return true
	for wall: RacePowers.Wall in _race.powers.walls:
		if not _apart(v_along, v_route, wall.along, wall.route) \
				and fposmod(wall.along - v_along, length) * stretch <= PUPPET_LOOK_AHEAD:
			return true
	for hazard: RacePowers.Hazard in _race.powers.hazards:
		if not _apart(v_along, v_route, hazard.along, hazard.route) and not _race.powers.is_flying(hazard) \
				and fposmod(hazard.along - v_along, length) * stretch <= PUPPET_LOOK_AHEAD:
			return true
	for cloud: RacePowers.Cloud in _race.powers.clouds:
		if cloud.over < 0 and not _apart(v_along, v_route, cloud.along, cloud.route) \
				and fposmod(cloud.along - v_along, length) * stretch <= PUPPET_LOOK_AHEAD:
			return true
	for obstacle: TrackObstacle in _race.track.definition.obstacles:
		if fposmod(obstacle.distance - v_along, length) <= PUPPET_LOOK_AHEAD:
			return true
	return false


func _puppet_drive(victim: int) -> KartInput:
	var v_kart := _race.karts[victim]
	var v_pos := v_kart.state.transform.origin
	var v_along := _race.track_distance(victim)
	var v_route := _race.track_route(victim)
	var path := _race.track.path
	var length := path.total_length
	var stretch := path.stretch_at(v_along, v_route)
	var aim_pos := Vector3.INF
	var best_gap := PUPPET_LOOK_AHEAD
	for hazard: RacePowers.Hazard in _race.powers.hazards:
		if _apart(v_along, v_route, hazard.along, hazard.route) or _race.powers.is_flying(hazard):
			continue
		var gap := fposmod(hazard.along - v_along, length) * stretch
		if gap >= 2.0 and gap < best_gap:
			best_gap = gap
			aim_pos = hazard.position
	for wall: RacePowers.Wall in _race.powers.walls:
		if _apart(v_along, v_route, wall.along, wall.route):
			continue
		var gap := fposmod(wall.along - v_along, length) * stretch
		if gap >= 2.0 and gap < best_gap:
			best_gap = gap
			aim_pos = wall.frame.origin
	for o: int in _race.track.definition.obstacles.size():
		var obstacle := _race.track.definition.obstacles[o]
		var gap := fposmod(obstacle.distance - v_along, length)
		if gap >= 2.0 and gap < best_gap:
			best_gap = gap
			aim_pos = obstacle.ball_at(_race.track.obstacle_pivots[o], _race.tick)
	if aim_pos == Vector3.INF:
		var v_offset := path.lateral_offset(v_pos, v_along, v_route)
		var side := 1.0 if v_offset >= 0.0 else -1.0
		var ahead := path.frame_at(fposmod(v_along + 20.0 / stretch, length), v_route)
		aim_pos = ahead.origin + ahead.basis.x * (side * (_race.track.definition.road_width * 0.5 + 2.0))
	var v_forward := -v_kart.state.transform.basis.z
	var heading := _heading_of(Vector3(v_forward.x, 0.0, v_forward.z))
	var steer := clampf(_angle_to(heading, aim_pos - v_pos) * 2.5, -1.0, 1.0)
	return KartInput.create(1.0, 0.0, steer, false)


func _pack_pays(power: PowerDef) -> bool:
	var powers := _race.powers
	if not powers.can_fire(_slot, power):
		return false
	for effect: PowerEffect in power.effects:
		var drunk := effect as DrunkEffect
		if drunk != null and drunk.good_shot(powers, _slot):
			return true
	return false


## For a rain cloud (CloudEffect): a kart it is aimed at, neither shielded
## nor untouchable. For clouds over the karts, any of them will do; for a
## cloud over the road ahead of the kart just ahead, the road there must
## turn (CLOUD_TURN_RADIUS), where sliding costs.
func _cloud_pays(power: PowerDef) -> bool:
	var cloud := power.cloud()
	if cloud == null:
		return false
	var powers := _race.powers
	var path := _race.track.path
	for aimed: int in powers.targets(_slot, cloud.target):
		if powers.is_invisible(aimed) or powers.is_protected(aimed, _slot) or powers.passes(aimed, null):
			continue
		if cloud.whole_track or cloud.over_kart:
			return true
		var start := powers.cloud_place(cloud, aimed)[0]
		if path.tightest_radius_between(start, start + cloud.length) < CLOUD_TURN_RADIUS:
			return true
	return false


## For a wall put behind the bot (WallEffect, RacePowers.wall_place()):
## a kart still racing that follows WALL_FOLLOWER_MIN beyond where the wall
## will stand to FOLLOWER_RANGE behind the bot, on its way (its place
## across the road within the wall's width, with half a kart's room); or a
## hazard running along the road at the bot from behind, on its way, that
## would be on it within HAZARD_WARNING.
func _wall_pays(power: PowerDef) -> bool:
	var wall := power.wall()
	if wall == null:
		return false
	var powers := _race.powers
	var path := _race.track.path
	var length := path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var place := powers.wall_place(wall, _slot)
	var kart_half := _kart.stats.chassis_size.x * 0.5
	var behind := wrapf(along - place[0], -length * 0.5, length * 0.5) + wall.thickness * 0.5
	for other: int in _race.karts.size():
		if not _sees_racer(other) or powers.same_team(_slot, other):
			continue
		var theirs_along := _race.track_distance(other)
		var theirs_route := _race.track_route(other)
		var gap := wrapf(along - theirs_along, -length * 0.5, length * 0.5)
		if gap < behind + WALL_FOLLOWER_MIN or gap > FOLLOWER_RANGE or _apart(along, route, theirs_along, theirs_route):
			continue
		var theirs := path.lateral_offset(_race.karts[other].state.transform.origin, theirs_along, theirs_route)
		if theirs > place[2] - kart_half and theirs < place[3] + kart_half:
			return true
	var speed := maxf(_kart.get_forward_speed(), 0.0)
	for hazard: RacePowers.Hazard in powers.hazards:
		if hazard.owner == _slot or powers.same_team(_slot, hazard.owner) or not hazard.effect.moves() or powers.is_flying(hazard) \
				or _apart(along, route, hazard.along, hazard.route):
			continue
		var gap := wrapf(along - hazard.along, -length * 0.5, length * 0.5)
		var closing := hazard.direction * hazard.effect.speed - speed
		if gap > 0.0 and closing > 0.0 and gap < closing * HAZARD_WARNING \
				and hazard.offset > place[2] - hazard.effect.radius and hazard.offset < place[3] + hazard.effect.radius:
			return true
	return false


## For an autopilot (AutopilotEffect: it follows the road at the kart's
## place across it, round nothing): no boost or drift under way, wheels
## down, and, as far as the boosts of `power` take the kart, the bot's line
## on plain road all along (no shortcut, no slippery or slow ground), no
## moving obstacle of the track, and no hazard but its own near its place
## across the road.
func _road_ahead(power: PowerDef) -> bool:
	if _kart.is_boosting() or _kart.state.drift_direction != 0 or not _kart.is_grounded():
		return false
	var reach := (_kart.stats.max_speed + _kart.stats.boost_speed_bonus) * power.boost_time()
	var grips := _lines[_line].grip_factors
	for k: int in ceili(reach / RacingLine.SPACING) + 1:
		if grips[(_index + k) % grips.size()] < 1.0:
			return false
	var path := _race.track.path
	var length := path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	for obstacle: TrackObstacle in _race.track.definition.obstacles:
		if fposmod(obstacle.distance - along, length) < reach + obstacle.ball_radius + OBSTACLE_MARGIN:
			return false
	var mine := path.lateral_offset(_kart.state.transform.origin, along, route)
	var kart_half := _kart.stats.chassis_size.x * 0.5
	for hazard: RacePowers.Hazard in _race.powers.hazards:
		if hazard.owner == _slot or _race.powers.same_team(_slot, hazard.owner) \
				or _race.powers.isolated_apart(_slot, hazard.owner) \
				or _apart(along, route, hazard.along, hazard.route):
			continue
		if fposmod(hazard.along - along, length) < reach \
				and absf(hazard.offset - mine) < hazard.effect.reach() + kart_half + HAZARD_MARGIN:
			return false
	for wall: RacePowers.Wall in _race.powers.walls:
		if not _apart(along, route, wall.along, wall.route) and fposmod(wall.along - along, length) < reach \
				and mine > wall.low - kart_half - WALL_MARGIN and mine < wall.high + kart_half + WALL_MARGIN:
			return false
	return true


## An all-terrain boost goes for the longest stretch of rough ground on the
## line: when it starts within ROUGH_GROUND_LEAD ahead, or the bot is in it
## already. On a line all on the road, or once that stretch will not come
## again before the finish, it goes like a turbo.
func _all_terrain_pays(power: PowerDef) -> bool:
	if _kart.is_all_terrain():
		return false
	var start := _rough_starts[_line]
	if start < 0:
		return _road_clear(power)
	var line := _lines[_line]
	if line.points_between(start, _index) < _rough_lengths[_line]:
		return true
	if not _comes_before_finish(_rough_alongs[_line]):
		return _road_clear(power)
	return line.points_between(_index, start) <= ceili(ROUGH_GROUND_LEAD / RacingLine.SPACING)


## Whether the bot gets to `along` (metres of centre line) again before it
## finishes the race; always, out of a race.
func _comes_before_finish(along: float) -> bool:
	var progress := _race.progress
	if progress == null:
		return true
	var ahead := fposmod(along - _race.track_distance(_slot), _race.track.path.total_length)
	return ahead < progress.laps * progress.checkpoints.track_length - progress.race_distances[_slot]


## First point and length (in points) of the longest stretch of rough
## ground on `line`: (-1, 0) for none.
static func _longest_rough_stretch(line: RacingLine) -> Vector2i:
	var count := line.points.size()
	# Counted from a point on the road, so that no stretch is cut in two.
	var origin := -1
	for i: int in count:
		if line.grip_factors[i] >= 1.0:
			origin = i
			break
	if origin < 0:
		return Vector2i(0, count)
	var best := Vector2i(-1, 0)
	var run := Vector2i(-1, 0)
	for k: int in count + 1:
		var i := (origin + k) % count
		if k < count and line.grip_factors[i] < 1.0:
			if run.y == 0:
				run.x = i
			run.y += 1
		else:
			if run.y > best.y:
				best = run
			run = Vector2i(-1, 0)
	return best


## No boost or drift under way, wheels down, and no turn to slow down for
## (even boosted) while the boosts of `power` last.
func _road_clear(power: PowerDef) -> bool:
	return _road_clear_for(power.boost_time())


func _road_clear_for(duration: float) -> bool:
	if _kart.is_boosting() or _kart.state.drift_direction != 0 or not _kart.is_grounded():
		return false
	var top := _kart.stats.max_speed + _kart.stats.boost_speed_bonus
	var speeds := _grip_speeds[_line]
	for k: int in ceili(top * duration / RacingLine.SPACING):
		if speeds[(_index + k) % speeds.size()] < top:
			return false
	return true


## A kart still racing ahead (`side` 1) or behind (-1) along the road, in
## reach of the hazard of `power`, and at most skill.item_aim to one side of
## the bot's own place across the road: where the hazard will run, or lie.
## A thrown one lands throw_distance away, flight_time later, and is armed
## ARM_TIME after that: it is for karts that will reach it only then, about
## as fast as the bot, and its blast widens the aim. Without a hazard, any
## kart in line within AIM_RANGE. Never a kart shielded from attacks.
func _kart_in_line(power: PowerDef, side: float) -> bool:
	var hazard := power.hazard()
	if hazard == null:
		return _kart_near(side, AIM_RANGE.x, AIM_RANGE.y, skill.item_aim, true)
	if hazard.is_thrown():
		var speed := maxf(_kart.get_forward_speed(), 0.0)
		var landing := hazard.throw_distance - speed * (hazard.flight_time + RacePowers.ARM_TIME) - 2.0
		return _kart_near(side, AIM_RANGE.x, landing, skill.item_aim + hazard.blast_radius, true)
	if hazard is SlipHazardEffect:
		var half := _kart.stats.chassis_size * 0.5
		var drop := half.z + hazard.radius + RacePowers.LAUNCH_GAP
		return _kart_near(side, drop, FOLLOWER_RANGE, hazard.radius + half.x, true)
	var reach := minf(AIM_RANGE.y, hazard.speed * hazard.lifetime * 0.5) if hazard.moves() else FOLLOWER_RANGE
	var closest := AIM_RANGE.x if hazard.moves() else 1.0
	return _kart_near(side, closest, reach, skill.item_aim, true)


## A hazard set to strike the kart: one running along the road toward it,
## near its place across the road, that will be on it within
## HAZARD_WARNING; or one in the air, landing about where the kart will be
## by then. The bot's own hazards do not count.
func _hazard_coming(from_behind: bool = false) -> bool:
	var powers := _race.powers
	if powers.hazards.is_empty():
		return false
	var path := _race.track.path
	var length := path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var mine := path.lateral_offset(_kart.state.transform.origin, along, route)
	var speed := maxf(_kart.get_forward_speed(), 0.0)
	var kart_half := _kart.stats.chassis_size.x * 0.5
	for hazard: RacePowers.Hazard in powers.hazards:
		if hazard.owner == _slot or powers.same_team(_slot, hazard.owner) \
				or powers.isolated_apart(_slot, hazard.owner) \
				or _apart(along, route, hazard.along, hazard.route):
			continue
		var effect := hazard.effect
		var aside := effect.reach() + kart_half + HAZARD_MARGIN
		if absf(hazard.offset - mine) > aside:
			continue
		var gap := wrapf(hazard.along - along, -length * 0.5, length * 0.5)
		if from_behind and (gap >= 0.0 or not effect.moves()):
			continue
		if powers.is_flying(hazard):
			var flight := (hazard.land_tick - _race.tick) * Simulation.DT
			if absf(gap - speed * flight) < aside + 2.0:
				return true
		elif effect.moves():
			var closing := -signf(gap) * (hazard.direction * effect.speed - speed)
			if closing > 0.0 and absf(gap) < closing * HAZARD_WARNING:
				return true
	return false


func _teleport_pays(power: PowerDef) -> bool:
	var powers := _race.powers
	if not powers.can_fire(_slot) or not _kart.is_grounded():
		return false
	for queued: KartInput in _queue:
		if queued.use_item:
			return false
	for effect: PowerEffect in power.effects:
		var teleport := effect as TeleportEffect
		if teleport != null and (teleport.straight_ahead(_race, _slot) \
				or (not powers.is_protected(_slot) and _hazard_coming(true))):
			return powers.can_fire(_slot, power)
	return false


func _swap_pays(power: PowerDef, waited: bool = false) -> bool:
	var powers := _race.powers
	if not powers.can_fire(_slot, power):
		return false
	for effect: PowerEffect in power.effects:
		var swap := effect as SwapEffect
		if swap == null:
			continue
		var target := swap.find_target(powers, _slot)
		if target < 0:
			return waited
		return not powers.is_protected(target, _slot) and not powers.passes(target, null)
	return false


func _grapple_pays(power: PowerDef) -> bool:
	var powers := _race.powers
	if not powers.can_fire(_slot):
		return false
	for queued: KartInput in _queue:
		if queued.use_item:
			return false
	for effect: PowerEffect in power.effects:
		if effect is GrappleEffect and effect.good_shot(powers, _slot, _believes_decoy):
			return true
	return false


func _has_mark_shot(power: PowerDef) -> bool:
	var powers := _race.powers
	if not powers.can_fire(_slot):
		return false
	for queued: KartInput in _queue:
		if queued.use_item:
			return false
	for effect: PowerEffect in power.effects:
		var shot := effect as MarkedShotEffect
		if shot != null and shot.good_shot(powers, _slot, _believes_decoy):
			return true
		var vision := effect as VisionEffect
		if vision != null and vision.good_shot(powers, _slot):
			return true
		var fragile := effect as FragileEffect
		if fragile != null and fragile.good_shot(powers, _slot):
			return true
	return false


## The Dash keeps its charge until there is a danger in the kart's path
## and enough time and road for an actual lateral escape.
func _dash_steer(power: PowerDef) -> float:
	var powers := _race.powers
	if powers.hazards.is_empty() or not _kart.is_grounded() or not powers.can_fire(_slot) \
			or powers.is_protected(_slot) or powers.is_taken_over(_slot):
		return 0.0
	for queued: KartInput in _queue:
		if queued.use_item:
			return 0.0
	for effect: PowerEffect in power.effects:
		if effect is DashEffect:
			return _dash_away_from_hazard(effect as DashEffect)
	return 0.0


func _dash_away_from_hazard(dash: DashEffect) -> float:
	var path := _race.track.path
	var width := _race.track.definition.road_width
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var frame := path.frame_at(along, route)
	var across := (_kart.state.transform.origin - frame.origin).dot(frame.basis.x)
	var lateral_speed := _kart.state.velocity.dot(frame.basis.x)
	var progress_speed := -_kart.state.velocity.dot(frame.basis.z)
	var half := _kart.stats.chassis_size * 0.5
	var delay := _queue.size() * Simulation.DT
	var soonest := delay + dash.duration + 0.05
	var steer := 0.0
	for hazard: RacePowers.Hazard in _race.powers.hazards:
		if hazard.owner == _slot or _race.powers.same_team(_slot, hazard.owner) \
				or _race.powers.isolated_apart(_slot, hazard.owner) \
				or _apart(along, route, hazard.along, hazard.route):
			continue
		var gap := wrapf(hazard.along - along, -path.total_length * 0.5, path.total_length * 0.5)
		var closing := signf(gap) * (progress_speed - hazard.direction * hazard.effect.speed)
		if closing <= 0.0:
			continue
		var reach := hazard.effect.reach()
		var meet := (absf(gap) - half.z - reach) / closing
		if meet <= delay or meet > soonest:
			continue
		var meet_tick := _race.tick + Simulation.ticks(meet)
		if meet_tick >= hazard.end_tick or (hazard.effect.is_thrown() \
				and meet_tick < hazard.land_tick + Simulation.ticks(RacePowers.ARM_TIME)):
			continue
		var miss := across + lateral_speed * meet - hazard.offset
		var clearance := half.x + reach + 0.1
		if absf(miss) >= clearance:
			continue
		var share := smoothstep(0.0, 1.0, (meet - delay) / dash.duration)
		var away := 1 if miss >= 0.0 else -1
		for side: int in [away, -away]:
			var shift := minf(dash.distance * share, DashEffect.road_room(_kart, frame, width, side))
			if absf(miss + shift * side) >= clearance:
				steer = float(side * DashEffect.facing(_kart, frame))
				soonest = meet
				break
	return steer


## Wait until the whole crossing fits above the danger. If a normal turn
## can clear it before contact, keep the charge.
func _spring_pays(power: PowerDef) -> bool:
	var powers := _race.powers
	if powers.hazards.is_empty() or not powers.can_fire(_slot, power) or powers.is_protected(_slot):
		return false
	for queued: KartInput in _queue:
		if queued.use_item:
			return false
	for effect: PowerEffect in power.effects:
		if effect is SpringEffect:
			return _spring_over_hazard(effect as SpringEffect)
	return false


func _spring_over_hazard(spring: SpringEffect) -> bool:
	var path := _race.track.path
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var frame := path.frame_at(along, route)
	var across := (_kart.state.transform.origin - frame.origin).dot(frame.basis.x)
	var velocity := _kart.state.velocity
	var progress_speed := -velocity.dot(frame.basis.z)
	var lateral_speed := velocity.dot(frame.basis.x)
	var half := _kart.stats.chassis_size * 0.5
	var road_limit := _race.track.definition.road_width * 0.5 - half.x - SpringEffect.EDGE_MARGIN
	var delay := _queue.size() * Simulation.DT
	for hazard: RacePowers.Hazard in _race.powers.hazards:
		if _race.powers.passes(_slot, hazard) or hazard.effect.explodes() \
				or _apart(along, route, hazard.along, hazard.route):
			continue
		var gap := wrapf(hazard.along - along, -path.total_length * 0.5, path.total_length * 0.5)
		var closing := signf(gap) * (progress_speed - hazard.direction * hazard.effect.speed)
		if closing <= 0.0:
			continue
		var reach := hazard.effect.radius
		var enter := (absf(gap) - half.z - reach) / closing
		var leave := (absf(gap) + half.z + reach) / closing
		var window := spring.clearance_window(_kart, SpringEffect.hazard_height(hazard.effect))
		if window == Vector2.ZERO or enter < delay + window.x + Simulation.DT \
				or enter > delay + window.x + 4.0 * Simulation.DT \
				or leave > delay + window.y - Simulation.DT:
			continue
		var meet_tick := _race.tick + Simulation.ticks(enter)
		if meet_tick >= hazard.end_tick or (hazard.effect.is_thrown() \
				and meet_tick < hazard.land_tick + Simulation.ticks(RacePowers.ARM_TIME)):
			continue
		var clearance := half.x + reach + 0.10
		var predicted := across + lateral_speed * enter
		if absf(predicted - hazard.offset) >= clearance:
			continue
		var time_to_turn := enter - delay
		var room_to_turn := 0.5 * _kart.stats.max_grip * time_to_turn * time_to_turn
		var left := hazard.offset - clearance
		var right := hazard.offset + clearance
		if left >= -road_limit and predicted - room_to_turn <= left:
			continue
		if right <= road_limit and predicted + room_to_turn >= right:
			continue
		return true
	return false


## A kart still racing ahead (`side` 1) or behind (-1) along the road,
## `closest` to `reach` metres away, and at most `aside` to one side of the
## bot's own place across the road; when `aiming`, not one shielded from
## attacks (RacePowers.is_protected).
func _kart_near(side: float, closest: float, reach: float, aside: float, aiming: bool = false,
		traffic: bool = false) -> bool:
	var path := _race.track.path
	var length := path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var mine := NAN
	for other: int in _race.karts.size():
		var theirs_along := _race.track_distance(other)
		var gap := side * wrapf(theirs_along - along, -length * 0.5, length * 0.5)
		if gap < closest or gap > reach or not _sees_racer(other):
			continue
		var theirs_route := _race.track_route(other)
		if _apart(along, route, theirs_along, theirs_route) or (aiming and _race.powers.is_protected(other, _slot)):
			continue
		if aside == INF:
			return true
		if is_nan(mine):
			mine = path.lateral_offset(_kart.state.transform.origin, along, route)
		var theirs := path.lateral_offset(_race.karts[other].state.transform.origin, theirs_along, theirs_route)
		if absf(theirs - mine) <= aside:
			return true
	if aiming or traffic:
		for decoy: RacePowers.Decoy in _race.powers.decoys:
			var gap := side * wrapf(decoy.along - along, -length * 0.5, length * 0.5)
			if gap < closest or gap > reach or _apart(along, route, decoy.along, decoy.route) \
					or absf(decoy.frame.origin.y - _kart.state.transform.origin.y) > RacePowers.HEIGHT_CLEARANCE \
					or not _believes_decoy(decoy):
				continue
			if aside == INF:
				return true
			if is_nan(mine):
				mine = path.lateral_offset(_kart.state.transform.origin, along, route)
			if absf(decoy.offset - mine) <= aside:
				return true
	return false


# --- Boxes ---------------------------------------------------------------------

## The shift from the line that takes the bot through the box it chose in
## the row ahead, on top of its own shift `own`. None with an item in hand,
## or once past the row: it eases back.
func _aim_at_box(line: RacingLine, own: float, speed: float, target: int) -> float:
	var wanted := 0.0
	var row := _row_ahead()
	if row < 0:
		_box_row = -1
		_box_family = -1
		_box_index = -1
		_box_offset = NAN
	elif _race.items.held[_slot] == null:
		var definition := _race.track.definition
		var path := _race.track.path
		var distance: float = definition.item_rows[row]
		var gap := fposmod(distance - _race.track_distance(_slot), path.total_length)
		var lookahead := LOOKAHEAD_BASE + LOOKAHEAD_TIME * maxf(speed, 0.0)
		var switched := false
		if row != _box_row:
			_choose_box(row, true)
		elif _box_index >= 0:
			var arrive := _race.tick + Simulation.ticks(gap / maxf(speed, 10.0))
			var box := row * definition.item_row_boxes + _box_index
			if _race.items.box_back_ticks[box] > arrive:
				_choose_box(row, false)
				switched = true
		if not is_nan(_box_offset):
			var ref_offset := 0.0
			if gap > 0.0 and gap < lookahead:
				var way := line.route if path.on_branch(line.alongs[target], line.route) else 0
				ref_offset = path.lateral_offset(line.points[target], line.alongs[target], way)
			else:
				var at := line.closest_index(path.frame_at(distance).origin, _index, 0, 32)
				ref_offset = path.lateral_offset(line.points[at], distance)
			wanted = _box_offset - ref_offset - own
			if switched:
				_box_shift = wanted
	_box_shift = move_toward(_box_shift, wanted, BOX_SHIFT_RATE * Simulation.DT)
	return _box_shift


func _aim_at_rift(line: RacingLine, speed: float, own: float) -> float:
	_rift_target = Vector3.INF
	if not _race.powers.is_active() or _race.powers.rifts.is_empty() or not _kart.is_grounded():
		_rift_shift = move_toward(_rift_shift, 0.0, RIFT_SHIFT_RATE * Simulation.DT)
		return _rift_shift
	var path := _race.track.path
	var length := path.total_length
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	var best: RacePowers.Rift = null
	var best_gap := INF
	var pace := maxf(speed, 10.0)
	for rift: RacePowers.Rift in _race.powers.rifts:
		if rift.crossed[_slot] != 0 or _race.tick + _queue.size() >= rift.end_tick or rift.route != route \
				or _race.powers.isolated_apart(_slot, rift.owner):
			continue
		var gap := wrapf(rift.along - along, -length * 0.5, length * 0.5)
		var travel := gap * path.stretch_at(along, route)
		if gap <= 0.0 or travel > RIFT_AIM_RANGE or gap >= best_gap:
			continue
		if travel / pace + _queue.size() * Simulation.DT > (rift.end_tick - _race.tick) * Simulation.DT:
			continue
		best = rift
		best_gap = gap
	var wanted := 0.0
	if best != null:
		var portal_centre := (best.low + best.high) * 0.5
		var at := line.closest_index(best.frame.origin, _index, 0, 32, best.along)
		wanted = portal_centre - path.lateral_offset(line.points[at], best.along, best.route) - own
		var travel := best_gap * path.stretch_at(along, route)
		if travel > 0.5 and travel < LOOKAHEAD_BASE + LOOKAHEAD_TIME * maxf(speed, 0.0):
			_rift_target = best.frame.origin
	_rift_shift = move_toward(_rift_shift, wanted, RIFT_SHIFT_RATE * Simulation.DT)
	return _rift_shift


# --- Moving obstacles -----------------------------------------------------------

## Shift from where the bot would aim (`own` off its line) that takes it
## under the track's moving obstacle coming up (TrackObstacle) where the
## ball will not be. The ball's place depends on the race tick alone, so the
## bot works out where it will be over the moments its kart passes under it
## (speeding up to its planned speed, give or take OBSTACLE_TIME_MARGIN...,
## and its own misjudgment, skill.obstacle_timing), and which places across
## the road it leaves clear. It goes to the clear place nearest its own aim
## that it can reach in time, keeping to the side it chose; with none, it
## lifts off or brakes to meet the ball later (_obstacle_speed). Nothing at
## all on a track without obstacles.
func _dodge_obstacle(line: RacingLine, position: Vector3, speed: float, own: float, tick: int) -> float:
	_obstacle_speed = INF
	var obstacles := _race.track.definition.obstacles
	if obstacles.is_empty():
		return 0.0
	var stats := _kart.stats
	var length := _race.track.path.total_length
	var along := _race.track_distance(_slot) + maxf(speed, 0.0) * _queue.size() * Simulation.DT
	var half := maxf(0.0, (stats.chassis_size.z - stats.chassis_size.x) * 0.5)
	var coming := -1
	var ahead := 0.0
	for o: int in obstacles.size():
		var reach := obstacles[o].ball_radius + stats.chassis_size.x * 0.5 + OBSTACLE_MARGIN
		var gap := wrapf(obstacles[o].distance - along, -length * 0.5, length * 0.5)
		if gap > -(reach + half) and gap < maxf(speed, 5.0) * OBSTACLE_RANGE_TIME:
			coming = o
			ahead = gap
	if coming != _obstacle:
		_obstacle = coming
		_obstacle_target = NAN
		if coming >= 0:
			_obstacle_passes += 1
			var draw := RandomNumberGenerator.new()
			draw.seed = hash([_race.seed_for(_slot), 3, _obstacle_passes])
			_obstacle_error = clampf(draw.randfn(0.0, skill.obstacle_timing),
					-2.5 * skill.obstacle_timing, 2.5 * skill.obstacle_timing)
	var wanted := 0.0
	if coming >= 0:
		var obstacle := obstacles[coming]
		var pivot := _race.track.obstacle_pivots[coming]
		var at := _obstacle_points[_line][coming]
		var side := _obstacle_sides[_line][coming]
		var lowest := side - line.room_left[at]
		var highest := side + line.room_right[at]
		var aim := clampf(side + own, lowest, highest)
		var now := (position - pivot.origin).dot(pivot.basis.x)
		var start_speed := maxf(_speed_after_queue(speed, stats), 0.0)
		var top := _grip_speeds[_line][at]
		var from := tick + _queue.size()
		var motion := _obstacle_motion[coming]
		var place := _clear_place(obstacle, motion, from, ahead, start_speed, top, INF, half, aim, now, lowest, highest)
		var before := ahead > obstacle.ball_radius + stats.chassis_size.x * 0.5 + half
		if is_nan(place) and before:
			for share: float in OBSTACLE_SLOWER:
				var cap := start_speed * share
				place = _clear_place(obstacle, motion, from, ahead, start_speed, top, cap, half, aim, now, lowest, highest)
				if not is_nan(place):
					_obstacle_speed = cap
					break
		if is_nan(place):
			# Nowhere clear, even later: as slow as it tried (unless already
			# under the ball), where it was going.
			if before:
				_obstacle_speed = start_speed * OBSTACLE_SLOWER[-1]
			place = _obstacle_target if not is_nan(_obstacle_target) else aim
		_obstacle_target = place
		wanted = place - aim
	_obstacle_shift = move_toward(_obstacle_shift, wanted, OBSTACLE_SHIFT_RATE * Simulation.DT)
	return _obstacle_shift


# --- Walls ----------------------------------------------------------------------

## Shift from where the bot would aim (`own` off its line, at its point
## `target`) that takes it round the wall put by an item coming up
## (RacePowers.Wall): the nearest on its way (on the other way of a fork
## too, where its line passes by it: _near_line()), within
## WALL_RANGE_TIME, still standing when the bot gets there, its own
## included. All of them
## are seen. Its line is compared with the wall where it crosses the
## wall's place along the road (the point of the line nearest the wall,
## kept per wall and line), not where the bot aims: a line may sweep
## across the road in between. It aims past the end of the wall that its
## line's room leaves and that it can reach in time (OBSTACLE_SIDE_SPEED),
## by WALL_MARGIN beyond half its kart, keeping to the side it chose; else the one its line strays less into, slowing down as much as
## it takes to get there (_wall_speed). The aim is a place across the road
## (absolute, as the wall's edges), moving at WALL_SHIFT_RATE, wherever
## the line goes meanwhile: the point it aims at is kept on that side of
## the wall, never just the line shifted as at the wall. Nothing at all
## without walls.
func _dodge_walls(line: RacingLine, speed: float, own: float, target: int) -> float:
	_wall_speed = INF
	_wall_target = Vector3.INF
	_wall_spot = Vector3.INF
	var powers := _race.powers
	var wanted := NAN
	var wall: RacePowers.Wall = null
	var gap := INF
	var wall_here := INF
	if not powers.walls.is_empty() and powers.race != null:
		var path := _race.track.path
		var length := path.total_length
		var pace := maxf(speed, 5.0)
		var here := _race.track_distance(_slot)
		var along := here + maxf(speed, 0.0) * _queue.size() * Simulation.DT
		var route := _race.track_route(_slot)
		var kart_reach := _kart.stats.chassis_size.z * 0.5
		var now := _race.tick + _queue.size()
		for other: RacePowers.Wall in powers.walls:
			# Where it will be when its inputs land, for the time it has;
			# where it is, to tell whether it is past the wall.
			var to := wrapf(other.along - along, -length * 0.5, length * 0.5)
			var from_here := wrapf(other.along - here, -length * 0.5, length * 0.5)
			var behind := other.effect.thickness * 0.5 + kart_reach
			if from_here < -behind or to > pace * WALL_RANGE_TIME or to >= gap:
				continue
			if now + Simulation.ticks(maxf(to - behind, 0.0) / pace) >= other.end_tick:
				continue
			if powers.isolated_apart(_slot, other.owner) \
					or (_apart(along, route, other.along, other.route) and not _near_line(line, other)):
				continue
			gap = to
			wall = other
			wall_here = from_here
	if wall != null:
		wanted = _round_wall(line, wall, gap, wall_here, speed, own, target)
		var moving := Vector2(_kart.state.velocity.x, _kart.state.velocity.z).length()
		if not is_nan(wanted) and wall.touching[_slot] == 1 and moving < WALL_STUCK_SPEED:
			# Against it, nose in, all but stopped: it backs off at once,
			# turning toward the end it goes round by.
			_reverse_ticks = Simulation.ticks(WALL_REVERSE_TIME)
	else:
		_wall_id = -1
		_wall_side = 0.0
	if is_nan(wanted):
		_wall_aim = NAN
		_wall_shift = move_toward(_wall_shift, 0.0, OBSTACLE_SHIFT_RATE * Simulation.DT)
	else:
		if is_nan(_wall_aim):
			_wall_aim = _wall_base + _wall_shift
		_wall_aim = move_toward(_wall_aim, wanted, WALL_SHIFT_RATE * Simulation.DT)
		_wall_shift = _wall_aim - _wall_base
	return _wall_shift


## Whether `line` passes by `wall`, within a road's width of it, in the 64
## points ahead of the bot: a wall on the other way of a fork, where the
## two ways meet.
func _near_line(line: RacingLine, wall: RacePowers.Wall) -> bool:
	var at := line.closest_index(wall.frame.origin, _index, 0, 64)
	return line.points[at].distance_to(wall.frame.origin) < _race.track.definition.road_width


## Place across the road (TrackPath.lateral_offset at the wall) where the
## bot should aim to keep clear of `wall`, `gap` metres ahead when its
## inputs land (`here` metres ahead now), from its aim
## (`own` off its line at its point `target`; kept in _wall_base); NAN when
## its line keeps clear by itself (see _dodge_walls()).
func _round_wall(line: RacingLine, wall: RacePowers.Wall, gap: float, here: float, speed: float, own: float,
		target: int) -> float:
	if wall.id != _wall_id or _wall_line != _line:
		_wall_id = wall.id
		_wall_line = _line
		_wall_side = 0.0
		_wall_point = line.closest_index(wall.frame.origin, _index, 0, 64)
	var origin := wall.frame.origin
	var across := wall.frame.basis.x
	var foot := origin - across * (wall.low + wall.high) * 0.5
	var at := _wall_point
	var side_at := (line.points[at] - foot).dot(across)
	var clear := _kart.stats.chassis_size.x * 0.5 + WALL_MARGIN
	var left := wall.low - clear
	var right := wall.high + clear
	var pass_at := side_at + own
	# Where its aim is across the road, at the point of the line it aims at
	# (the shift is added there).
	var path := _race.track.path
	var way := line.route if path.on_branch(line.alongs[target], line.route) else 0
	var aim := path.lateral_offset(line.points[target], line.alongs[target], way) + own
	_wall_base = aim
	if pass_at <= left or pass_at >= right:
		_wall_side = 0.0
		return NAN
	var lowest := side_at - line.room_left[at]
	var highest := side_at + line.room_right[at]
	var mine := path.lateral_offset(_kart.state.transform.origin, _race.track_distance(_slot),
			_race.track_route(_slot))
	var front := wall.effect.thickness * 0.5 + _kart.stats.chassis_size.z * 0.5
	var near := -1.0 if mine < (wall.low + wall.high) * 0.5 else 1.0
	if here - front > WALL_CLOSE or speed > WALL_CLOSE_SPEED:
		near = 0.0
	if speed < 0.0 and _wall_side != 0.0:
		# Finishing a reverse shifts the kart away from the end it is
		# pointing at. Keep that end while the kart starts forward again.
		near = _wall_side
	var room := _steerable(line, gap, speed)
	var time_left := room / maxf(speed, 1.0) - OBSTACLE_SETTLE_TIME
	var reach := OBSTACLE_SIDE_SPEED * maxf(time_left, 0.0)
	var best_side := 0.0
	var best_cost := INF
	var fallback_side := 0.0
	var fallback_cost := INF
	for side: float in [-1.0, 1.0]:
		var place := left if side < 0.0 else right
		if near != 0.0 and side != near:
			continue
		if near == 0.0 and (place < lowest or place > highest):
			continue
		var cost := maxf(pass_at - left, 0.0) if side < 0.0 else maxf(right - pass_at, 0.0)
		if cost < fallback_cost:
			fallback_cost = cost
			fallback_side = side
		if side == _wall_side:
			best_side = side
			best_cost = -1.0
			continue
		if best_cost < 0.0:
			continue
		var move := mine - place if side < 0.0 else place - mine
		if move > reach:
			continue
		if cost < best_cost:
			best_cost = cost
			best_side = side
	if best_side == 0.0:
		best_side = fallback_side
		if best_side == 0.0:
			return NAN
	_wall_side = best_side
	var wanted := minf(left, aim) if best_side < 0.0 else maxf(right, aim)
	# Nearer than where it aims (on a tight turn, aiming further would cut
	# the corner into it): it steers for its place beside the wall.
	var lookahead := LOOKAHEAD_BASE + LOOKAHEAD_TIME * maxf(speed, 0.0)
	var spot := foot + across * wanted
	if here > 0.0 and here - front < lookahead:
		# Beside the wall where its own front meets the wall's near face,
		# but never nearer than LOOKAHEAD_BASE ahead of it.
		var ahead_of_kart := clampf(here - front, LOOKAHEAD_BASE, lookahead)
		var aim_at := spot - wall.frame.basis.z * (ahead_of_kart - here)
		_wall_target = Vector3(aim_at.x, _kart.state.transform.origin.y, aim_at.z)
	spot -= wall.frame.basis.z * (wall.effect.thickness + WALL_SPOT_PAST)
	_wall_spot = Vector3(spot.x, _kart.state.transform.origin.y, spot.z)
	# Not there yet, and too late to get there at this speed (it chose too
	# late, or the road turns too tight for it): slower, so that it can;
	# unless that is less than WALL_SLOWEST of its speed: then better run
	# into it than come to it all but stopped (a choc slides it past the
	# wall's end).
	var place := left if best_side < 0.0 else right
	var away := mine - place if best_side < 0.0 else place - mine
	if gap > 0.0 and away > 0.0:
		var needed := away / OBSTACLE_SIDE_SPEED + OBSTACLE_SETTLE_TIME
		if needed * speed > room and room / needed >= speed * WALL_SLOWEST:
			_wall_speed = room / needed
	return wanted


# --- Meteor circles ---------------------------------------------------------------

func _dodge_meteors(line: RacingLine, speed: float, own: float, target: int) -> float:
	_meteor_speed = INF
	var powers := _race.powers
	var wanted := NAN
	var meteor: RacePowers.Hazard = null
	var gap := INF
	if not powers.hazards.is_empty() and powers.race != null:
		var path := _race.track.path
		var length := path.total_length
		var pace := maxf(speed, 5.0)
		var here := _race.track_distance(_slot)
		var along := here + maxf(speed, 0.0) * _queue.size() * Simulation.DT
		var route := _race.track_route(_slot)
		var now := _race.tick + _queue.size()
		var kart_half := _kart.stats.chassis_size.x * 0.5
		var kart_half_len := _kart.stats.chassis_size.z * 0.5
		var mine := NAN
		for other: RacePowers.Hazard in powers.hazards:
			if not other.effect is MeteorEffect or powers.passes(_slot, other) or not _notices_meteor(other):
				continue
			if _apart(along, route, other.along, other.route):
				continue
			var long_reach := other.effect.blast_radius + kart_half_len + METEOR_MARGIN
			var to := wrapf(other.along - along, -length * 0.5, length * 0.5)
			var from_here := wrapf(other.along - here, -length * 0.5, length * 0.5)
			if from_here < -long_reach or to > pace * METEOR_RANGE_TIME:
				continue
			var left_ticks := other.land_tick - now
			if left_ticks < 0:
				continue
			var time_left := left_ticks * Simulation.DT
			var at_impact := to - maxf(speed, 0.0) * time_left
			if absf(at_impact) > long_reach + 3.0 and absf(from_here) > long_reach:
				continue
			var clear := kart_half + other.effect.blast_radius + METEOR_MARGIN
			var left := other.offset - clear
			var right := other.offset + clear
			var at := line.closest_index(other.landing, _index, 0, 64)
			var line_way := line.route if path.on_branch(line.alongs[at], line.route) else 0
			var line_side := path.lateral_offset(line.points[at], line.alongs[at], line_way)
			var pass_at := line_side + own
			if is_nan(mine):
				mine = path.lateral_offset(_kart.state.transform.origin, here, route)
			if (pass_at <= left or pass_at >= right) and (mine <= left or mine >= right):
				continue
			if to < gap:
				gap = to
				meteor = other
		if meteor != null:
			var target_way := line.route if path.on_branch(line.alongs[target], line.route) else 0
			var aim := path.lateral_offset(line.points[target], line.alongs[target], target_way) + own
			wanted = _round_meteor(line, meteor, gap, speed, aim, mine)
		else:
			_meteor_id = -1
			_meteor_side = 0.0
	else:
		_meteor_id = -1
		_meteor_side = 0.0
	if is_nan(wanted):
		_meteor_aim = NAN
		_meteor_shift = move_toward(_meteor_shift, 0.0, OBSTACLE_SHIFT_RATE * Simulation.DT)
	else:
		if is_nan(_meteor_aim):
			_meteor_aim = _meteor_base + _meteor_shift
		_meteor_aim = move_toward(_meteor_aim, wanted, METEOR_SHIFT_RATE * Simulation.DT)
		_meteor_shift = _meteor_aim - _meteor_base
	return _meteor_shift


func _round_meteor(line: RacingLine, meteor: RacePowers.Hazard, gap: float, speed: float,
		aim: float, mine: float) -> float:
	if meteor.id != _meteor_id:
		_meteor_id = meteor.id
		_meteor_side = 0.0
	var path := _race.track.path
	var at := line.closest_index(meteor.landing, _index, 0, 64)
	var line_way := line.route if path.on_branch(line.alongs[at], line.route) else 0
	var line_side := path.lateral_offset(line.points[at], line.alongs[at], line_way)
	var clear := _kart.stats.chassis_size.x * 0.5 + meteor.effect.blast_radius + METEOR_MARGIN
	var left := meteor.offset - clear
	var right := meteor.offset + clear
	_meteor_base = aim
	var lowest := line_side - line.room_left[at]
	var highest := line_side + line.room_right[at]
	var time_left := maxf((meteor.land_tick - (_race.tick + _queue.size())) * Simulation.DT, 0.0)
	var reach := OBSTACLE_SIDE_SPEED * maxf(time_left - OBSTACLE_SETTLE_TIME, 0.0)
	var best_side := 0.0
	var best_cost := INF
	var fallback_side := 0.0
	var fallback_cost := INF
	for side: float in [-1.0, 1.0]:
		var place := left if side < 0.0 else right
		if place < lowest or place > highest:
			continue
		var cost := absf(mine - place)
		if cost < fallback_cost:
			fallback_cost = cost
			fallback_side = side
		if side == _meteor_side:
			best_side = side
			break
		if cost <= reach and cost < best_cost:
			best_cost = cost
			best_side = side
	if best_side == 0.0:
		best_side = fallback_side
		if best_side == 0.0:
			var safe_gap := gap - (meteor.effect.blast_radius + _kart.stats.chassis_size.z * 0.5 + METEOR_MARGIN)
			if safe_gap > 0.0 and time_left > 0.0:
				_meteor_speed = clampf(safe_gap / (time_left + 0.15), maxf(speed * METEOR_SLOWEST, 4.0), speed)
			return NAN
	_meteor_side = best_side
	return minf(left, aim) if best_side < 0.0 else maxf(right, aim)


func _notices_meteor(hazard: RacePowers.Hazard) -> bool:
	var chance := lerpf(skill.trap_awareness, 1.0, METEOR_NOTICE)
	return posmod(hash([_race.race_seed, _slot, "meteore", hazard.id]), 1000) < roundi(chance * 1000.0)


# --- Rain clouds ------------------------------------------------------------------

## Shift from where the bot would aim (`own` off its line, at its point
## `target`) that takes it round the rain cloud over the road coming up (RacePowers.Cloud), as it
## goes round the mud: within CLOUD_RANGE_TIME, wet by the time it is under
## it, not its own, and noticed (_notices()). It goes to the nearer side
## of the cloud that its line's room leaves and that it can reach in time,
## keeping to the side it chose. With no way round, it slows down for the
## slippery road, as for ice (_slippery_speed()); and so it does while its
## kart is wet (any lever that takes grip away). Nothing at all without
## clouds and dry.
func _dodge_clouds(line: RacingLine, speed: float, own: float, target: int) -> float:
	_cloud_speed = INF
	var powers := _race.powers
	var wanted := NAN
	var wet_reach := 0.0
	var wet_grip := _kart.levers().grip_factor
	if wet_grip < 1.0:
		var ticks_left := 0
		for running: RunningEffect in _kart.state.effects:
			var levers := running.levers()
			if levers != null and levers.grip_factor < 1.0:
				ticks_left = maxi(ticks_left, running.ticks_left)
		wet_reach = maxf(speed, 0.0) * ticks_left * Simulation.DT
	if not powers.clouds.is_empty() and powers.race != null:
		var path := _race.track.path
		var length := path.total_length
		var along := _race.track_distance(_slot) + maxf(speed, 0.0) * _queue.size() * Simulation.DT
		var route := _race.track_route(_slot)
		var cloud: RacePowers.Cloud = null
		var gap := INF
		for other: RacePowers.Cloud in powers.clouds:
			var to := _cloud_gap(other, along, route, speed, length)
			if to < gap:
				gap = to
				cloud = other
		if cloud != null:
			if gap <= 0.0 and powers.is_wet(cloud) and cloud.reached[_slot] == 1:
				# Under it, wet: slippery to its end, and a moment more.
				wet_reach = maxf(wet_reach, gap + cloud.span + maxf(speed, 0.0) * cloud.effect.wet_after)
				wet_grip = minf(wet_grip, cloud.effect.levers.grip_factor if cloud.effect.levers != null else 1.0)
			wanted = _round_cloud(line, cloud, gap, speed, own, target)
		else:
			_cloud_id = -1
			_cloud_side = 0.0
	if wet_reach > 0.0 and wet_grip < 1.0:
		_cloud_speed = minf(_cloud_speed, _slippery_speed(line, 0.0, wet_reach, wet_grip))
	if is_nan(wanted):
		_cloud_aim = NAN
		_cloud_shift = move_toward(_cloud_shift, 0.0, OBSTACLE_SHIFT_RATE * Simulation.DT)
	else:
		# The aim itself moves across the road, from where it was, whatever
		# the line does meanwhile.
		if is_nan(_cloud_aim):
			_cloud_aim = _cloud_base + _cloud_shift
		_cloud_aim = move_toward(_cloud_aim, wanted, CLOUD_SHIFT_RATE * Simulation.DT)
		_cloud_shift = _cloud_aim - _cloud_base
	return _cloud_shift


## How far ahead of the bot (at `along` on `route`, going at `speed`)
## `cloud` starts, if it is one to go round: over the road, not the bot's,
## not one a shield already kept it dry under, noticed, on its way, at most
## CLOUD_RANGE_TIME ahead (negative under it), and wet while the bot would
## be under it. INF otherwise.
func _cloud_gap(cloud: RacePowers.Cloud, along: float, route: int, speed: float, length: float) -> float:
	if cloud.over >= 0 or (cloud.effect != null and cloud.effect.whole_track) \
			or cloud.owner == _slot or cloud.reached[_slot] == 2:
		return INF
	var pace := maxf(speed, 5.0)
	var gap := wrapf(cloud.along - along, -length * 0.5, length * 0.5)
	if gap < -cloud.span or gap > pace * CLOUD_RANGE_TIME:
		return INF
	var now := _race.tick + _queue.size()
	if now + Simulation.ticks((gap + cloud.span) / pace) < cloud.wet_tick:
		return INF
	if now + Simulation.ticks(maxf(gap, 0.0) / pace) >= cloud.end_tick:
		return INF
	if _race.powers.isolated_apart(_slot, cloud.owner) or not _notices(cloud) \
			or _apart(along, route, cloud.along, cloud.route):
		return INF
	return gap


## Place across the road (TrackPath.lateral_offset) where the bot should
## aim, from its aim (`own` off its line, at its point `target`; kept in
## _cloud_base), to keep clear of `cloud`, `gap` metres ahead (see
## _dodge_clouds()); NAN when its line keeps clear by itself.
## Measured across the road at the cloud's frames: the bot picks the side
## of the cloud where it can stay, past its edge by CLOUD_MARGIN, all along
## what is still ahead of it, within its line's room, and that it can reach
## in time: the one it chose while it still can, else the one its line
## strays less into. Then it shifts its aim just enough where its line
## would take it under the cloud (the line may cross the road there). Sets
## _cloud_speed when there is no way round (NAN then).
func _round_cloud(line: RacingLine, cloud: RacePowers.Cloud, gap: float, speed: float, own: float,
		target: int) -> float:
	if cloud.id != _cloud_id or _cloud_line != _line:
		_cloud_id = cloud.id
		_cloud_line = _line
		_cloud_side = 0.0
		_cloud_points = PackedInt32Array()
		_cloud_sides = PackedFloat64Array()
		var hint := _index
		for frame: Transform3D in cloud.frames:
			hint = line.closest_index(frame.origin, hint, 0, 64)
			_cloud_points.append(hint)
			_cloud_sides.append((line.points[hint] - frame.origin).dot(frame.basis.x))
	var clear := _kart.stats.chassis_size.x * 0.5 + CLOUD_MARGIN
	var left := cloud.low - clear
	var right := cloud.high + clear
	# Frames still ahead of the kart, and the one its aim is at.
	var first := _frame_reached(line, _index)
	var aimed := _frame_reached(line, target)
	var lowest := INF
	var highest := -INF
	var left_floor := -INF
	var right_ceiling := INF
	for k: int in range(first, cloud.frames.size()):
		var at := _cloud_points[k]
		lowest = minf(lowest, _cloud_sides[k] + own)
		highest = maxf(highest, _cloud_sides[k] + own)
		left_floor = maxf(left_floor, _cloud_sides[k] - line.room_left[at])
		right_ceiling = minf(right_ceiling, _cloud_sides[k] + line.room_right[at])
	if highest <= left or lowest >= right:
		return NAN
	var now := _race.track.path.lateral_offset(_kart.state.transform.origin, _race.track_distance(_slot),
			_race.track_route(_slot))
	var reach := INF
	if gap > 0.0:
		reach = OBSTACLE_SIDE_SPEED * maxf(gap / maxf(speed, 1.0) - OBSTACLE_SETTLE_TIME, 0.0)
	# Where its aim is across the road now: at its point of the line (past
	# the cloud, as at the cloud's end, until the kart is out from under it).
	var last := _cloud_points.size() - 1
	var side_now := _cloud_sides[last]
	if aimed < last or line.points_between(_cloud_points[last], target) > line.points.size() / 2:
		var path := _race.track.path
		var way := line.route if path.on_branch(line.alongs[target], line.route) else 0
		side_now = path.lateral_offset(line.points[target], line.alongs[target], way)
	var aim := side_now + own
	_cloud_base = aim
	var best_side := 0.0
	var best_cost := INF
	for side: float in [-1.0, 1.0]:
		var place := left if side < 0.0 else right
		if place < left_floor or place > right_ceiling:
			continue
		# The side chosen is kept: it is on its way there.
		if side == _cloud_side:
			best_side = side
			break
		if (now - place if side < 0.0 else place - now) > reach:
			continue
		# The most it must move its line aside, on that side, all along.
		var cost := maxf(highest - left, 0.0) if side < 0.0 else maxf(right - lowest, 0.0)
		if cost < best_cost:
			best_cost = cost
			best_side = side
	if best_side == 0.0:
		var grip := cloud.effect.levers.grip_factor if cloud.effect.levers != null else 1.0
		_cloud_speed = minf(_cloud_speed, _slippery_speed(line, maxf(gap, 0.0), gap + cloud.span, grip))
		return NAN
	_cloud_side = best_side
	return minf(left, aim) if best_side < 0.0 else maxf(right, aim)


## Of the `gap` metres to a wall ahead, those where the bot can still steer
## at `speed`: not those it will fly over on a jump coming before the wall,
## nor those left in the air.
func _steerable(line: RacingLine, gap: float, speed: float) -> float:
	var room := maxf(gap, 0.0)
	if _jump < 0 or room <= 0.0:
		return room
	var along := line.distances[_index]
	var to_lip := fposmod(line.jump_lips[_jump] - along, line.length)
	if _kart.is_grounded() and to_lip < room:
		return maxf(room - line.flight_length(_jump, maxf(speed, 1.0), _kart.stats.gravity), 0.0)
	if not _kart.is_grounded() and _jump_landing >= 0:
		var to_landing := fposmod(line.distances[_jump_landing] - along, line.length)
		if to_landing < line.length * 0.5:
			return maxf(room - to_landing, 0.0)
	return room


## The last of the current cloud's frames that point `index` of the line
## has reached (0 before the cloud).
func _frame_reached(line: RacingLine, index: int) -> int:
	var half := line.points.size() / 2
	var reached := 0
	for k: int in _cloud_points.size():
		if line.points_between(_cloud_points[k], index) < half:
			reached = k
	return reached


## Whether the bot noticed `cloud`, decided once per cloud without drawing
## from any stream: more often than a trap (CLOUD_NOTICE).
func _notices(cloud: RacePowers.Cloud) -> bool:
	var chance := lerpf(skill.trap_awareness, 1.0, CLOUD_NOTICE)
	return posmod(hash([_race.race_seed, _slot, "nuage", cloud.id]), 1000) < roundi(chance * 1000.0)


## Fastest the bot may go now for the road from `from` to `to` metres
## ahead on `line` to be slippery, its grip times `grip` (a wet road):
## each turn there held as the speed plans do with that grip, braking in
## time. Looks no further than SLIPPERY_REACH.
func _slippery_speed(line: RacingLine, from: float, to: float, grip: float) -> float:
	var stats := _kart.stats
	var top := stats.max_speed + stats.boost_speed_bonus
	var braking := stats.brake_deceleration * skill.brake_share
	var count := line.points.size()
	# Only the braking distance changes as the kart approaches a corner.
	# Keep the exact corner speeds for the last line, grip and tuning.
	var key := [line, grip, top, stats.max_speed, stats.turn_rate, stats.turn_full_speed,
			stats.high_speed_turn_factor, stats.max_grip, skill.grip_share]
	if key != _wet_speed_key:
		_wet_speed_key = key
		_wet_corners.resize(count)
		_wet_corners.fill(NAN)
	var slowest := INF
	var first := maxi(0, floori(from / RacingLine.SPACING))
	var last := ceili(minf(to, SLIPPERY_REACH) / RacingLine.SPACING)
	for k: int in range(first, last + 1):
		var i := (_index + k) % count
		var corner := _wet_corners[i]
		if is_nan(corner):
			corner = _corner_speed(absf(line.curvatures[i]), line.grip_factors[i] * grip, stats, top, false)
			_wet_corners[i] = corner
		slowest = minf(slowest, sqrt(corner * corner + 2.0 * braking * k * RacingLine.SPACING))
	return slowest


static func _sample_pendulum(obstacle: TrackObstacle) -> PackedFloat64Array:
	var period := obstacle.period_ticks()
	var motion := PackedFloat64Array()
	motion.resize(period * 2)
	for tick: int in period:
		var angle := obstacle.angle_at(tick)
		motion[tick * 2] = obstacle.chain_length * sin(angle)
		motion[tick * 2 + 1] = obstacle.pivot_height - obstacle.chain_length * cos(angle)
	return motion


## Place across the road (from the centre line, as the pivot measures it)
## where the kart, `ahead` metres before `obstacle` when its inputs land at
## race tick `from`, passes clear of the ball: going at `speed` then, it
## speeds up to `top`, or brakes down to `cap` and keeps to it. The nearest
## place to `aim` within reach of `now` (where the kart is), between
## `lowest` and `highest` (or where the kart is, if it is outside), on the
## side already chosen if it can; NAN for none. `half`: from the kart's
## centre to the centre of each end of its capsule (ObstacleContacts).
func _clear_place(obstacle: TrackObstacle, motion: PackedFloat64Array, from: int, ahead: float,
		speed: float, top: float, cap: float, half: float, aim: float, now: float,
		lowest: float, highest: float) -> float:
	var stats := _kart.stats
	var reach := obstacle.ball_radius + stats.chassis_size.x * 0.5 + OBSTACLE_MARGIN
	var shift := roundi(_obstacle_error / Simulation.DT)
	var period := motion.size() / 2
	var centre := _kart.rest_height()
	var braking := stats.brake_deceleration * skill.brake_share
	# Places the ball may reach while the kart is under it, as [from, to]
	# across the road; when the kart first comes within its reach.
	var blocked: Array[Vector2] = []
	var arrival := -1.0
	var travelled := 0.0
	var pace := speed
	var longest := Simulation.ticks(2.0 * OBSTACLE_RANGE_TIME)
	for k: int in longest:
		var time := k * Simulation.DT
		var doubt := maxf(pace, 1.0) * (OBSTACLE_TIME_MARGIN + OBSTACLE_TIME_SPREAD * time)
		var gap := absf(ahead - travelled) - half - doubt
		if gap < reach:
			if arrival < 0.0:
				arrival = time
			var sample := posmod(from + k + shift, period) * 2
			var across := motion[sample]
			var height := motion[sample + 1] - centre
			var room := reach * reach - maxf(gap, 0.0) * maxf(gap, 0.0) - height * height
			if room > 0.0:
				var wide := sqrt(room)
				blocked.append(Vector2(across - wide, across + wide))
		elif travelled > ahead:
			break
		if pace > cap:
			pace = maxf(cap, pace - braking * Simulation.DT)
		elif pace < top:
			var ratio := clampf(pace / stats.max_speed, 0.0, 1.0)
			pace = minf(top, pace + stats.acceleration * (1.0 - pow(ratio, stats.acceleration_curve)) * Simulation.DT)
		travelled += pace * Simulation.DT
	blocked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var within := OBSTACLE_SIDE_SPEED * maxf(0.0, maxf(arrival, 0.0) - OBSTACLE_SETTLE_TIME)
	lowest = minf(lowest, now)
	highest = maxf(highest, now)
	var best := NAN
	var best_cost := INF
	var start := lowest
	for k: int in blocked.size() + 1:
		var end := highest if k == blocked.size() else minf(blocked[k].x, highest)
		var low := maxf(start, now - within)
		var high := minf(end, now + within)
		if low <= high:
			var place := clampf(aim, low, high)
			var cost := absf(place - aim)
			if not is_nan(_obstacle_target) and (_obstacle_target < start or _obstacle_target > end):
				cost += OBSTACLE_SWITCH_COST
			if cost < best_cost:
				best_cost = cost
				best = place
		if k < blocked.size():
			start = maxf(start, blocked[k].y)
		if start >= highest:
			break
	return best


## The row of boxes the bot comes to within BOX_CHOICE_RANGE; -1 for none,
## or when boxes give nothing.
func _row_ahead() -> int:
	var items := _race.items
	if not items.is_active() or items.rules.items.is_empty() or _race.powers.is_invisible(_slot):
		return -1
	var rows := _race.track.definition.item_rows
	var length := _race.track.path.total_length
	var along := _race.track_distance(_slot)
	for row: int in rows.size():
		var before := fposmod(rows[row] - along, length)
		if before > 0.0 and before < BOX_CHOICE_RANGE:
			return row
	return -1


## Makes up the bot's mind about row `row`: where boxes have colours, the
## family it wants; then, of the boxes that give it (all of them, for
## mystery boxes), the one nearest to where it is across the road, unless
## a kart just ahead will take it first.
func _choose_box(row: int, redraw_family: bool = true) -> void:
	_box_row = row
	_box_index = -1
	_box_offset = NAN
	var items := _race.items
	if redraw_family:
		_box_family = _wanted_family() if items.family_choice == RaceItems.FamilyChoice.BY_COLOUR else -1
	var family := _box_family
	var definition := _race.track.definition
	var path := _race.track.path
	var distance: float = definition.item_rows[row]
	var count := definition.item_row_boxes
	var mine := path.lateral_offset(_kart.state.transform.origin, _race.track_distance(_slot),
			_race.track_route(_slot))
	var claimed := _boxes_claimed(row)
	var to_row := fposmod(distance - _race.track_distance(_slot), path.total_length)
	var arrive := _race.tick + Simulation.ticks(to_row / maxf(_kart.get_forward_speed(), 10.0))
	for wanted_family: int in ([family, -1] if family >= 0 else [-1]):
		var best := INF
		for k: int in count:
			var box := row * count + k
			if items.box_back_ticks[box] > arrive:
				continue
			if wanted_family >= 0 and items.box_family(box) != wanted_family:
				continue
			var offset := path.lateral_offset(items.box_positions[box], distance)
			var cost := absf(offset - mine) + (definition.road_width if claimed.has(k) else 0.0)
			if cost < best:
				best = cost
				_box_index = k
				_box_offset = offset
		if _box_index >= 0:
			break


## Boxes of row `row` (by place across it) that karts just ahead of the bot
## will take before it gets there, too close ahead for the box to be back:
## the one nearest to where each is across the road.
func _boxes_claimed(row: int) -> Dictionary[int, bool]:
	var claimed: Dictionary[int, bool] = {}
	var definition := _race.track.definition
	var path := _race.track.path
	var length := path.total_length
	var along := _race.track_distance(_slot)
	var to_row := fposmod(definition.item_rows[row] - along, length)
	var speed := maxf(_kart.get_forward_speed(), 10.0)
	var reach := _race.items.rules.box_respawn_time * speed + BOX_CLAIM_MARGIN
	var count := definition.item_row_boxes
	var items := _race.items
	var row_distance: float = definition.item_rows[row]
	for k: int in count:
		var box := row * count + k
		if items.box_back_ticks[box] > _race.tick + Simulation.ticks(to_row / speed):
			claimed[k] = true
	for other: int in _race.karts.size():
		if not _sees_racer(other, true):
			continue
		var theirs_along := _race.track_distance(other)
		var gap := fposmod(theirs_along - along, length)
		if gap <= 0.0 or gap >= to_row or gap > reach:
			continue
		var other_kart := _race.karts[other]
		var theirs := path.lateral_offset(other_kart.state.transform.origin, theirs_along, _race.track_route(other))
		var best_k := 0
		var best_dist := INF
		for k: int in count:
			var d := absf(path.lateral_offset(items.box_positions[row * count + k], row_distance) - theirs)
			if d < best_dist:
				best_dist = d
				best_k = k
		claimed[best_k] = true
	return claimed


## The family the bot wants from a box (ItemDef.Family): defence with a kart
## close behind, attack with one ahead in reach, a boost with nobody about;
## now and then any, at whim.
func _wanted_family() -> int:
	if _item_rng.randf() < BOX_WHIM:
		return _item_rng.randi_range(0, 2)
	if _kart_near(-1.0, 1.0, FOLLOWER_RANGE, INF):
		return ItemDef.Family.DEFENCE
	if _kart_near(1.0, AIM_RANGE.x, AIM_RANGE.y, INF):
		return ItemDef.Family.ATTACK
	return ItemDef.Family.BOOST


# --- Geometry ------------------------------------------------------------------

func _sees_racer(other: int, include_isolated: bool = false) -> bool:
	return other != _slot and not _race.powers.is_invisible(other) \
			and (include_isolated or not _race.powers.isolated_apart(_slot, other)) \
			and (_race.progress == null or not _race.progress.is_out(other))


## Where to aim when the kart fell off the lower edge of a steeply leaning
## road (STEEP_LEAN): `lookahead` metres on, along the foot of the slope.
## Vector3.INF when on the road, or where it leans less.
func _foot_of_slope(lookahead: float) -> Vector3:
	var path := _race.track.path
	var along := _race.track_distance(_slot)
	var route := _race.track_route(_slot)
	if not path.can_lean_at(along, route):
		return Vector3.INF
	var frame := path.frame_at(along, route)
	var lean := frame.basis.x.y
	if absf(lean) < sin(STEEP_LEAN) or _kart.state.transform.basis.y.dot(frame.basis.y) > cos(STEEP_LEAN * 0.5):
		return Vector3.INF
	var low := -signf(lean)
	var half := _race.track.definition.road_width * 0.5
	if (_kart.state.transform.origin - frame.origin).dot(frame.basis.x) * low < half - FOOT_GAP:
		return Vector3.INF
	var ahead := path.frame_at(along + lookahead, route)
	var across := Vector3(ahead.basis.x.x, 0.0, ahead.basis.x.z).normalized()
	return ahead.origin + ahead.basis.x * low * half + across * low * FOOT_GAP


func _forward() -> Vector3:
	var forward := -_kart.state.transform.basis.z
	return Vector3(forward.x, 0.0, forward.z)


## Heading of a flat direction: 0 toward -Z, positive turned right.
static func _heading_of(direction: Vector3) -> float:
	return atan2(direction.x, -direction.z)


## Signed angle from heading `heading` to direction `toward`, positive right.
static func _angle_to(heading: float, toward: Vector3) -> float:
	return wrapf(_heading_of(toward) - heading, -PI, PI)
