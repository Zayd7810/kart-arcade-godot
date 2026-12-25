class_name RaceManager
extends Node
## The single referee of a race (docs §4.1, rule 3). Everything that is not
## pure driving goes through here: random draws, contacts between karts,
## laps, standings, start, finish, putting karts back on the road. All
## randomness comes from the race seed, so a race is fully determined by its
## seed and the inputs of every kart.
##
## Each tick it collects every slot's input, sets off the items and ultis
## asked for, lets effects that take over a kart's commands change them
## (RacePowers.take_over: an autopilot), steps the karts in slot order, pushes apart karts that touch
## (KartContacts), knocks aside karts that the track's moving obstacles hit
## (ObstacleContacts: they move with the tick alone), and those that run into walls put by items
## (RacePowers.bump_walls), books gates and laps (RaceProgress), runs the socket of
## items and ultis (RacePowers: effects under way, hazards, hits), then the
## items (RaceItems: boxes, items in hand) and the ulti gauges
## (RaceAbilities), and puts back on the road karts that fell, strayed too
## far or skipped part of the track.
## Without start_race() it runs free driving: no countdown, no laps, no
## items, no ultis.

signal tick_processed(tick: int)
## Emitted after the optional benchmark stopwatch has taken its last reading.
signal step_profiled
## A kart was put back on the road (cosmetic listeners: camera, effects).
signal kart_respawned(slot_index: int)
## The start signal: karts may go.
signal race_started
## Kart `slot_index` pressed the accelerator at the right moment.
signal start_boost_given(slot_index: int)
## Kart `slot_index` completed lap `lap` (from 1), finishing line included.
signal lap_completed(slot_index: int, lap: int)
signal kart_finished(slot_index: int)
signal kart_eliminated(slot_index: int, place: int)
## Kart `slot_index` got past a gate without crossing it, and was put back
## before that gate.
signal checkpoint_missed(slot_index: int)
## Kart `slot_index` was hit by obstacle `obstacle` of the track
## (TrackDef.obstacles, ObstacleContacts).
signal obstacle_hit(slot_index: int, obstacle: int)
## Every kart has finished.
signal race_finished

enum Phase { FREE, COUNTDOWN, RACING, FINISHED }

## Below this height a kart has fallen off the world.
const FALL_HEIGHT: float = -10.0
## On the open grass inside the loop, further than this from the road's edge
## for longer than OFF_COURSE_TIME, a kart is off course and gets put back.
## Closer, it is just cutting a corner (and the gates reach that far, see
## TrackCheckpoints). Beyond the outer wall (a kart thrown over it), any
## distance counts: there is no way back from there.
const OFF_COURSE_DISTANCE: float = 25.0
const OFF_COURSE_TIME: float = 2.0
## Off the road and this far under its plane: fallen from where the road
## stands above the ground, which counts as off course too.
const OFF_COURSE_DROP: float = 3.0
## Karts come back this far before the point where they left the road.
const RESPAWN_SETBACK: float = 3.0
## From the start of the race to the start signal: 3, 2, 1.
const COUNTDOWN_TIME: float = 3.0
## Pressing the accelerator within this time before the start signal, and
## holding it, gives a boost at the start. Earlier presses give nothing.
const START_BOOST_WINDOW: float = 0.5
const START_BOOST_TIME: float = 1.0
## Finished human players are driven home by a bot of this level.
const FINISH_DRIVER_SKILL: BotSkill = preload("res://input/bots/moyen.tres")
## Owner of the stream (seed_for) the bots' decks are dealt from: no slot.
const DECK_STREAM: int = -1
## Owner of the stream the bots' characters are dealt from: no slot either.
const CHARACTER_STREAM: int = -2
## Owner of the stream the bots' kart types are dealt from, when enabled.
const KART_STREAM: int = -3

var race_seed: int = 0
var slots: Array[PlayerSlot] = []
## Kart i is driven by slot i. Empty until set_karts() (unit tests without a
## track run the referee alone).
var karts: Array[Kart] = []
## Slot mask for network races. Empty when every kart is driven here.
var driven_elsewhere: PackedByteArray = []
## Briefly bypass only the exchanged pair while remote poses catch up.
var swapped_contacts_until: Dictionary[Vector2i, int] = {}
## Null until set_track(): no grid, and no putting karts back.
var track: Track
## Gates of the track; null until set_track().
var checkpoints: TrackCheckpoints
## Laps, times and standings; null in free driving.
var progress: RaceProgress
## Elimination mode toggle (set before start_race) and live state (null outside Elimination).
var elimination_enabled: bool = false
var elimination_interval_ticks: int = Simulation.ticks(EliminationState.INTERVAL_SECONDS)
var elimination: EliminationState = null
## Duo mode toggle (set before start_race) and live teams (null outside Duo).
var duo_enabled: bool = false
var teams: Teams = null
## What items and ultis do (effects under way, hazards on the track, hits),
## during races.
var powers := RacePowers.new()
## Boxes and items in hand, during races. Set items.rules to hand out items
## (none without).
var items := RaceItems.new()
## Local race rule, captured in replays. Tracks opt in through TrackDef.portal.
var key_enabled: bool = false
var race_key := RaceKey.new()
## Ulti gauges and buttons, during races, for karts with a character
## (PlayerSlot.character).
var abilities := RaceAbilities.new()
## Slipstream behind another kart (docs §5.2): disabled by default, toggled from
## the race menu (or --aspiration in tools/empreinte_courses.gd).
var slipstream_enabled: bool = false:
	set(enabled):
		if slipstream_enabled == enabled:
			return
		slipstream_enabled = enabled
		if not enabled:
			for kart: Kart in karts:
				kart.state.slipstream_ticks = 0
## Ready-made decks dealt to the bots at every start_race (ItemDeck.deal,
## on a stream of their own); empty: every slot keeps its own deck.
var bot_decks: Array[ItemDeck] = []
## Characters dealt to the bots at every start_race (CharacterDef.deal, on a
## stream of their own); empty: every slot keeps its own character.
var bot_characters: Array[CharacterDef] = []
## Kart types dealt to the bots at every start_race (KartStats.deal, on
## KART_STREAM); empty (default): bots keep their slot's kart_stats / Équilibré.
var bot_kart_types: Array[KartStats] = []
var phase := Phase.FREE
var waiting_for_start: bool = false
var wait_for_host_results: bool = false
var finish_deadline_tick: int = -1
## Tick of the start signal, the first tick karts may move in a race.
var go_tick: int = 0
## Number of ticks simulated since setup().
var tick: int = 0
var running: bool = false
## Replay playback multiplier (1, 2, 4) and optional tick limit (-1: none).
var playback_speed: int = 1
var stop_at_tick: int = -1
## Pairs of karts touching during the last tick.
var contacts: int = 0
## Cost of step() in microseconds, smoothed. For the performance overlay only:
## it never feeds back into the race.
var step_cost_usec: float = 0.0
## Unsmoothed duration of the last simulation step, for the benchmark.
var last_step_cost_usec: int = 0
var step_timing: RaceStepTiming
## Only populated while consecutive bots read the same live roster.
var polling_bot_effects: BotEffects

var _rng := RandomNumberGenerator.new()
var _bot_effects := BotEffects.new()
## Inputs of the last tick, indexed like `slots`, after any autopilot
## takeover but before Inversion so replay can apply the mark once.
var _current_inputs: Array[KartInput] = []
var _driving_inputs: Array[KartInput] = []
## Per kart: where it stood after the last tick, how far along the centre
## line that is, and on which route (TrackPath.locate: 0 the loop, k a
## fork's branch).
var _positions := PackedVector3Array()
var _track_distances := PackedFloat64Array()
var _track_routes := PackedInt32Array()
## Validated forward spans before driving, for this tick's gate accounting.
var _road_advances: Dictionary[int, PackedFloat64Array] = {}
var _contact_pairs: Array[Vector2i] = []
var _contact_speeds: Array[float] = []
## Per kart: distance along the centre line and route where it was last on
## the road, and how many ticks it has spent off course.
var _last_on_road := PackedFloat64Array()
var _last_routes := PackedInt32Array()
var _off_course_ticks := PackedInt32Array()
## Per kart, during the countdown: tick the accelerator went down, -1 while up.
var _throttle_since := PackedInt32Array()
## Per kart: the bot driving a finished human player home, else null.
var _finish_drivers: Array[InputSource] = []


func setup(p_race_seed: int, p_slots: Array[PlayerSlot]) -> void:
	powers.clear()
	race_key.clear()
	race_seed = p_race_seed
	slots = p_slots
	karts = []
	driven_elsewhere.clear()
	tick = 0
	phase = Phase.FREE
	waiting_for_start = false
	wait_for_host_results = false
	finish_deadline_tick = -1
	progress = null
	elimination = null
	teams = null
	playback_speed = 1
	stop_at_tick = -1
	items.clear()
	abilities.clear()
	_rng.seed = race_seed
	_current_inputs.clear()
	_driving_inputs.resize(slots.size())
	for i: int in slots.size():
		_current_inputs.append(KartInput.new())


## Attaches one kart per slot, in slot order. Call it after setup().
func set_karts(p_karts: Array[Kart]) -> void:
	assert(p_karts.size() == slots.size(), "RaceManager needs exactly one kart per slot")
	karts = p_karts
	var count := karts.size()
	_positions.resize(count)
	_track_distances.resize(count)
	_track_distances.fill(0.0)
	_track_routes.resize(count)
	_track_routes.fill(0)
	_last_on_road.resize(count)
	_last_on_road.fill(0.0)
	_last_routes.resize(count)
	_last_routes.fill(0)
	_off_course_ticks.resize(count)
	_off_course_ticks.fill(0)
	_throttle_since.resize(count)
	_throttle_since.fill(-1)
	_finish_drivers.resize(count)
	_finish_drivers.fill(null)
	for i: int in count:
		var slot_stats := slots[i].kart_stats
		if slot_stats != null and (karts[i].stats == null or karts[i].stats == Kart.DEFAULT_STATS):
			karts[i].stats = slot_stats
			if karts[i].is_node_ready():
				karts[i].apply_stats()
		_positions[i] = karts[i].state.transform.origin


func set_track(p_track: Track) -> void:
	if track != p_track:
		race_key.clear()
	track = p_track
	checkpoints = TrackCheckpoints.new(track, OFF_COURSE_DISTANCE)


## Starts a race: karts on the grid, the countdown running, `laps` laps (the
## track's own number when 0). Call it again to restart. A `new_seed` of 0 or
## more replaces the race seed, so that a restart is another race.
func start_race(laps: int = 0, new_seed: int = -1, wait_for_start: bool = false) -> void:
	if new_seed >= 0:
		race_seed = new_seed
		_rng.seed = race_seed
	phase = Phase.COUNTDOWN
	finish_deadline_tick = -1
	waiting_for_start = wait_for_start
	go_tick = -1 if waiting_for_start else tick + Simulation.ticks(COUNTDOWN_TIME)
	race_key.clear()
	var local_key := key_enabled and not wait_for_start and not wait_for_host_results
	var layout_changed := track.apply_portal_layout(local_key)
	race_key.begin(track, local_key)
	if layout_changed or race_key.enabled or not checkpoints.portal_gates.is_empty():
		checkpoints = TrackCheckpoints.new(track, OFF_COURSE_DISTANCE, race_key.enabled)
	progress = RaceProgress.new(checkpoints, laps if laps > 0 else track.definition.laps,
			karts.size(), go_tick)
	if elimination_enabled:
		elimination = EliminationState.new()
		elimination.begin(karts.size(), go_tick, elimination_interval_ticks)
		progress.endless = true
		progress.elimination = elimination
		teams = null
	else:
		elimination = null
		if duo_enabled:
			teams = Teams.new()
			teams.setup(slots)
		else:
			teams = null
	_throttle_since.fill(-1)
	_deal_bot_decks()
	_deal_bot_characters()
	_deal_bot_kart_types()
	place_on_grid()
	powers.begin(self)
	items.begin(self)
	abilities.begin(self)


func start_countdown() -> void:
	if not waiting_for_start:
		return
	waiting_for_start = false
	go_tick = tick + Simulation.ticks(COUNTDOWN_TIME)
	progress.start_tick = go_tick
	if elimination != null:
		elimination.reset_schedule(go_tick)


## Back to free driving: no countdown, no laps, no items, no ultis, no
## effect under way (a race given up for the level menu).
func end_race() -> void:
	phase = Phase.FREE
	finish_deadline_tick = -1
	waiting_for_start = false
	progress = null
	elimination = null
	teams = null
	playback_speed = 1
	stop_at_tick = -1
	powers.clear()
	race_key.clear()
	if track != null and track.apply_portal_layout(false):
		checkpoints = TrackCheckpoints.new(track, OFF_COURSE_DISTANCE)
	items.clear()
	abilities.clear()
	for kart: Kart in karts:
		kart.state.slipstream_ticks = 0
	_finish_drivers.fill(null)


## Puts every kart on its grid slot, motionless (start or restart), and
## readies the bots.
func place_on_grid() -> void:
	_road_advances.clear()
	_finish_drivers.fill(null)
	for i: int in karts.size():
		var slot := track.grid_transform(i)
		_place(i, Transform3D(slot.basis, slot.origin))
		_last_on_road[i] = _track_distances[i]
		_last_routes[i] = _track_routes[i]
		_off_course_ticks[i] = 0
	for i: int in slots.size():
		var bot := slots[i].input_source as BotInputSource
		if bot != null:
			bot.begin(self, i)


func start() -> void:
	running = true


func stop() -> void:
	running = false


func _physics_process(_delta: float) -> void:
	if not running:
		return
	for _i: int in maxi(1, playback_speed):
		if stop_at_tick >= 0 and tick >= stop_at_tick:
			running = false
			break
		step()
		if not running or (stop_at_tick >= 0 and tick >= stop_at_tick):
			if stop_at_tick >= 0 and tick >= stop_at_tick:
				running = false
			break


## Advances the simulation by one fixed tick. Tests call this directly to run
## races faster than real time.
func step() -> void:
	var started := Time.get_ticks_usec()
	var timing := step_timing
	if timing != null:
		timing.begin(started)
	if not waiting_for_start:
		for i: int in slots.size():
			_current_inputs[i] = _poll(i)
	polling_bot_effects = null
	if timing != null:
		timing.mark(RaceStepTiming.Part.INPUTS)
	if phase == Phase.COUNTDOWN and not waiting_for_start:
		_watch_start_throttles()
		if tick >= go_tick:
			_give_start_boosts()
			phase = Phase.RACING
			var signal_started := Time.get_ticks_usec() if timing != null else 0
			race_started.emit()
			if timing != null:
				timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)
	if track != null:
		track.show_obstacles(tick)
	if timing != null:
		timing.mark(RaceStepTiming.Part.OTHER)
	if phase != Phase.COUNTDOWN:
		if phase == Phase.RACING:
			abilities.remember_rewind_states()
		if is_racing() and (items.is_active() or powers.has_duelists()):
			items.use(_current_inputs)
		if abilities.is_active():
			abilities.use(_current_inputs)
		if race_key.enabled:
			race_key.prepare(self)
		var powers_active := powers.is_active()
		var driving := _current_inputs
		if powers_active:
			if powers.authoritative:
				SwapEffect.resolve_ready(powers)
			powers.prepare_driving(_current_inputs, _driving_inputs)
			driving = _driving_inputs
		if timing != null:
			timing.mark(RaceStepTiming.Part.POWERS)
		for i: int in karts.size():
			if not is_driven_elsewhere(i) and not is_eliminated(i):
				karts[i].simulate(driving[i], timing)
		if timing != null:
			timing.mark(RaceStepTiming.Part.KARTS)
		if powers_active:
			powers.move_karts(driving)
		if timing != null:
			timing.mark(RaceStepTiming.Part.POWERS)
		_contact_pairs.clear()
		_contact_speeds.clear()
		var excluded := elimination.eliminated if elimination != null else PackedByteArray()
		contacts = KartContacts.resolve(karts, _contact_pairs, _contact_speeds, driven_elsewhere, swapped_contacts_until, excluded) \
				if karts.size() > 1 else 0
		if timing != null:
			timing.mark(RaceStepTiming.Part.CONTACTS)
		if powers_active:
			powers.check_fragile_impacts(_contact_pairs, _contact_speeds)
		if timing != null:
			timing.mark(RaceStepTiming.Part.POWERS)
		if track != null and not track.definition.obstacles.is_empty():
			for hit: Vector2i in ObstacleContacts.resolve(karts, track, tick, driven_elsewhere, excluded):
				if race_key.carrier == hit.x and not powers.is_protected(hit.x):
					race_key.drop(self, hit.x)
				if powers_active:
					powers.track_impact(hit.x)
				var signal_started := Time.get_ticks_usec() if timing != null else 0
				obstacle_hit.emit(hit.x, hit.y)
				if timing != null:
					timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)
		if timing != null:
			timing.mark(RaceStepTiming.Part.OTHER)
		if powers.is_active():
			powers.bump_walls()
		if timing != null:
			timing.mark(RaceStepTiming.Part.POWERS)
		if track != null:
			_referee(timing)
		if slipstream_enabled:
			Slipstream.resolve(karts, progress, powers)
		if timing != null:
			timing.mark(RaceStepTiming.Part.SLIPSTREAM if slipstream_enabled else RaceStepTiming.Part.OTHER)
	tick += 1
	if elimination != null and phase == Phase.RACING and not wait_for_host_results:
		if elimination.alive_count() <= 1:
			elimination.winner_index = elimination.first_alive(progress)
			progress.refresh_standings()
			_finish_race()
		elif elimination.next_elimination_tick >= 0 and tick >= elimination.next_elimination_tick:
			_eliminate_last()
	if finish_deadline_tick >= 0 and tick >= finish_deadline_tick and phase == Phase.RACING \
			and not wait_for_host_results:
		_finish_race()
	last_step_cost_usec = Time.get_ticks_usec() - started
	step_cost_usec = lerpf(step_cost_usec, float(last_step_cost_usec), 0.05)
	var signal_started := Time.get_ticks_usec() if timing != null else 0
	tick_processed.emit(tick)
	if timing != null:
		timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)
		timing.finish()
		last_step_cost_usec = Time.get_ticks_usec() - started
		step_profiled.emit()


## Input to record for replay, before the mark changes steering.
func get_input(slot_index: int) -> KartInput:
	return _current_inputs[slot_index]


func kart_count() -> int:
	return slots.size()


func is_driven_elsewhere(index: int) -> bool:
	return index >= 0 and index < driven_elsewhere.size() and driven_elsewhere[index] != 0


func is_eliminated(index: int) -> bool:
	return elimination != null and elimination.is_eliminated(index)


func is_out(index: int) -> bool:
	return is_eliminated(index) or (progress != null and progress.has_finished(index))


func local_human_count() -> int:
	var count := 0
	for slot: PlayerSlot in slots:
		if slot.is_local_human():
			count += 1
	return count


func is_racing() -> bool:
	return phase == Phase.RACING or phase == Phase.FINISHED


## Seconds left before the start signal (0 outside an armed countdown).
func countdown_left() -> float:
	return maxf(0.0, (go_tick - tick) * Simulation.DT) \
			if phase == Phase.COUNTDOWN and not waiting_for_start else 0.0


## Network arrivals can be received in a different order from their times.
func result_winner_time() -> float:
	if progress.finish_order.is_empty():
		return 0.0
	var winner := progress.finish_order[0] if driven_elsewhere.is_empty() else progress.standings[0]
	return progress.finish_times[winner]


## Distance along the centre line of kart `index` after the last tick.
func track_distance(index: int) -> float:
	return _track_distances[index]


## Route kart `index` is on after the last tick: 0 the loop, k the k-th
## fork's branch (TrackPath.locate).
func track_route(index: int) -> int:
	return _track_routes[index]


func can_teleport_on_road(index: int, from: float) -> bool:
	return not _road_advances.has(index) and (progress == null or progress.can_advance_on_road(index, from))


## Move across a validated stretch of the current road.
## Restore the live state with a new pose and rotated velocity (place()
## is a reset). Ordinary crossing checks start at the landing position.
func teleport_on_road(index: int, where: Transform3D, velocity: Vector3,
		from: float, to: float, route: int = -1) -> void:
	var kart := karts[index]
	var state := kart.capture_state()
	state.transform = where
	state.velocity = velocity
	kart.restore_state(state)
	_positions[index] = where.origin
	_track_distances[index] = fposmod(to, track.path.total_length)
	if route >= 0:
		_track_routes[index] = route
	_last_on_road[index] = _track_distances[index]
	_last_routes[index] = _track_routes[index]
	_off_course_ticks[index] = 0
	if not is_driven_elsewhere(index):
		_road_advances[index] = PackedFloat64Array([from, to - from])


## Use the latest driven pose without advancing the displayed kart or its road history.
func with_remote_pose(index: int, pose: KartState, action: Callable) -> void:
	var kart := karts[index]
	var displayed := kart.capture_state()
	var effects := kart.state.effects
	var position := _positions[index]
	var distance := _track_distances[index]
	var route := _track_routes[index]
	var last_on_road := _last_on_road[index]
	var last_route := _last_routes[index]
	var off_course := _off_course_ticks[index]
	kart.restore_state(pose, true)
	kart.state.effects = effects
	_positions[index] = pose.transform.origin
	_locate(index)
	action.call()
	effects = kart.state.effects
	kart.restore_state(displayed, true)
	kart.state.effects = effects
	_positions[index] = position
	_track_distances[index] = distance
	_track_routes[index] = route
	_last_on_road[index] = last_on_road
	_last_routes[index] = last_route
	_off_course_ticks[index] = off_course


func present_remote_pose(index: int, pose: KartState, jumped: bool) -> void:
	karts[index].restore_state(pose, not jumped)
	if jumped:
		# A snapshot jump is never a driven crossing of a rift entrance.
		_positions[index] = pose.transform.origin
		_locate(index)


## Continue from the last driven pose and gates without booking a movement.
func take_over_remote_kart(index: int, skill: BotSkill) -> void:
	driven_elsewhere[index] = 0
	_last_on_road[index] = _track_distances[index]
	_last_routes[index] = _track_routes[index]
	_off_course_ticks[index] = 0
	var slot := slots[index]
	var bot := BotInputSource.new(skill)
	slot.input_source = bot
	bot.begin(self, index)
	if progress.has_finished(index):
		_begin_finish_driver(index)
	else:
		abilities.begin_rewind_history(index)
		progress.lap_start_times[index] = minf(progress.lap_start_times[index], maxf(0.0, progress.time_at(tick)))


func has_road_advance(index: int) -> bool:
	return _road_advances.has(index)


## The jump itself never crosses gates. Resume ordinary driving and course
## checks from the saved position, with the current effects still running.
func rewind_kart(index: int, point: RewindHistory.Point) -> void:
	var kart := karts[index]
	var state := point.state.copy()
	state.effects = kart.state.effects
	kart.restore_state(state)
	_positions[index] = state.transform.origin
	_track_distances[index] = point.distance
	_track_routes[index] = point.route
	_last_on_road[index] = point.distance
	_last_routes[index] = point.route
	_off_course_ticks[index] = 0
	if progress != null:
		progress.rewind_to_gates(index, point.gates)
	abilities.on_rewound(index)


## Integer in [from, to], drawn from the race RNG. The only allowed source of
## randomness for gameplay.
func roll_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


## Float in [0, 1), drawn from the race RNG.
func roll_unit() -> float:
	return _rng.randf()


## Seed of a random stream of its own for `owner` (a bot's choices), made
## from the race seed without drawing from the shared generator. Replays,
## which replace bots by their recorded inputs, thus keep the same shared
## draws as the race they replay.
func seed_for(owner: int) -> int:
	return hash([race_seed, owner])


func _bot_slots() -> Array[PlayerSlot]:
	var bots: Array[PlayerSlot] = []
	for slot: PlayerSlot in slots:
		if slot.kind == PlayerSlot.Kind.BOT:
			bots.append(slot)
	return bots


## Gives every bot one of bot_decks, dealt in slot order from the race
## seed, without drawing from the shared generator nor the bots' streams.
func _deal_bot_decks() -> void:
	if bot_decks.is_empty():
		return
	var bots := _bot_slots()
	var dealt := ItemDeck.deal(bot_decks, bots.size(), seed_for(DECK_STREAM))
	for i: int in bots.size():
		bots[i].deck = dealt[i]


## Gives every bot one of bot_characters, like the decks (_deal_bot_decks).
func _deal_bot_characters() -> void:
	if bot_characters.is_empty():
		return
	var bots := _bot_slots()
	var dealt := CharacterDef.deal(bot_characters, bots.size(), seed_for(CHARACTER_STREAM))
	for i: int in bots.size():
		bots[i].character = dealt[i]


## Gives every bot one of bot_kart_types when set, dealt on KART_STREAM without
## touching the shared race RNG or other streams.
func _deal_bot_kart_types() -> void:
	if bot_kart_types.is_empty():
		return
	var bots := _bot_slots()
	var dealt := KartStats.deal(bot_kart_types, bots.size(), seed_for(KART_STREAM))
	for i: int in bots.size():
		bots[i].kart_stats = dealt[i]
		if bots[i].index < karts.size():
			karts[bots[i].index].stats = dealt[i]
			if karts[bots[i].index].is_node_ready():
				karts[bots[i].index].apply_stats()


func _poll(index: int) -> KartInput:
	if is_driven_elsewhere(index) or is_eliminated(index):
		polling_bot_effects = null
		return KartInput.new()
	var source := slots[index].input_source
	if index < _finish_drivers.size() and _finish_drivers[index] != null:
		source = _finish_drivers[index]
	if source is BotInputSource and phase != Phase.COUNTDOWN:
		if polling_bot_effects == null:
			_bot_effects.refresh(karts)
			polling_bot_effects = _bot_effects
	else:
		polling_bot_effects = null
	return source.poll(tick) if source != null else KartInput.new()


# --- Start ---------------------------------------------------------------------

func _watch_start_throttles() -> void:
	for i: int in karts.size():
		var input := _current_inputs[i]
		if input.throttle <= 0.0 or input.brake >= input.throttle:
			_throttle_since[i] = -1
		elif _throttle_since[i] < 0:
			_throttle_since[i] = tick


## A boost for every kart whose accelerator went down within the window
## before the start signal and is still down.
func _give_start_boosts() -> void:
	var window_start := go_tick - Simulation.ticks(START_BOOST_WINDOW)
	for i: int in karts.size():
		if _throttle_since[i] >= window_start:
			karts[i].add_boost(Simulation.ticks(START_BOOST_TIME))
			var signal_started := Time.get_ticks_usec() if step_timing != null else 0
			start_boost_given.emit(i)
			if step_timing != null:
				step_timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)


# --- Refereeing ------------------------------------------------------------------

func receive_kart_progress(index: int, gates: int, highest: int, distance: float,
		last_lap: float, best_lap: float, lap_start: float) -> void:
	if phase == Phase.FINISHED:
		return
	var before := progress.laps_done(index)
	progress.receive_progress(index, gates, highest, distance, last_lap, best_lap, lap_start)
	# The final lap is announced alongside the reliable finish.
	var completed := mini(progress.laps_done(index), progress.laps - 1)
	if completed > before:
		_emit_lap_completed(index, completed)


func receive_kart_finish(index: int, time: float, best_lap: float) -> void:
	if phase == Phase.FINISHED or not is_driven_elsewhere(index) or progress.has_finished(index):
		return
	progress.record_finish(index, time, best_lap)
	_emit_lap_completed(index, progress.laps)
	_on_finish(index)
	_finish_if_ready()


func receive_race_results(times: PackedFloat64Array, best_laps: PackedFloat64Array,
		final_standings: PackedInt32Array, arrivals: PackedInt32Array) -> void:
	if wait_for_host_results and not waiting_for_start and (phase == Phase.RACING or phase == Phase.COUNTDOWN):
		progress.apply_results(times, best_laps, final_standings, arrivals)
		_finish_race()


func start_finish_countdown(ticks: int) -> bool:
	if finish_deadline_tick >= 0 or phase == Phase.FINISHED:
		return false
	finish_deadline_tick = tick + ticks
	return true


func finish_countdown_left() -> float:
	if phase != Phase.RACING or finish_deadline_tick < 0:
		return -1.0
	return maxi(0, finish_deadline_tick - tick) * Simulation.DT


func _can_book_progress() -> bool:
	return progress != null and is_racing() and (phase != Phase.FINISHED or progress.all_finished())


## After every kart moved: gates and laps, then karts put back where needed.
func _referee(timing: RaceStepTiming) -> void:
	var before := _positions.duplicate()
	for i: int in karts.size():
		if not is_eliminated(i):
			_positions[i] = karts[i].state.transform.origin
			_locate(i)
	var skipped := PackedInt32Array()
	if _can_book_progress():
		var laps_before := _laps_snapshot()
		if race_key.enabled:
			race_key.check_passages(self, before)
		if not _road_advances.is_empty():
			progress.book_road_advances(tick, _road_advances, _track_distances, false, driven_elsewhere)
		skipped = progress.update(tick, before, _positions, _track_distances, driven_elsewhere)
		_finish_gate_events(laps_before, skipped)
	if not _road_advances.is_empty():
		_road_advances.clear()
	if timing != null:
		timing.mark(RaceStepTiming.Part.PROGRESS)
	if race_key.enabled:
		race_key.update(self, before)
	if powers.is_active():
		if powers.cross_rifts(before, _positions, skipped):
			if timing != null:
				timing.mark(RaceStepTiming.Part.POWERS)
			if _can_book_progress():
				var laps_before := _laps_snapshot()
				# The driven movement was already booked for this tick.
				progress.book_road_advances(tick + 1, _road_advances, _track_distances, true, driven_elsewhere)
				_finish_gate_events(laps_before, PackedInt32Array())
			_road_advances.clear()
			if timing != null:
				timing.mark(RaceStepTiming.Part.PROGRESS)
		powers.update(_contact_pairs)
	if items.is_active() and is_racing():
		items.update()
	if abilities.is_active():
		abilities.update()
	if timing != null:
		timing.mark(RaceStepTiming.Part.POWERS)
	_keep_karts_on_course()
	if timing != null:
		timing.mark(RaceStepTiming.Part.PROGRESS)


func _laps_snapshot() -> PackedInt32Array:
	var laps := PackedInt32Array()
	for i: int in karts.size():
		laps.append(progress.laps_done(i))
	return laps


func _finish_gate_events(laps_before: PackedInt32Array, skipped: PackedInt32Array) -> void:
	for i: int in karts.size():
		if progress.laps_done(i) > laps_before[i]:
			_emit_lap_completed(i, progress.laps_done(i))
			if progress.has_finished(i):
				_on_finish(i)
	for i: int in skipped:
		if not is_driven_elsewhere(i):
			_respawn_at(i, checkpoints.distances[progress.next_gate(i)] - RESPAWN_SETBACK)
		var signal_started := Time.get_ticks_usec() if step_timing != null else 0
		checkpoint_missed.emit(i)
		if step_timing != null:
			step_timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)
	_finish_if_ready()


func _emit_lap_completed(index: int, lap: int) -> void:
	var signal_started := Time.get_ticks_usec() if step_timing != null else 0
	lap_completed.emit(index, lap)
	if step_timing != null:
		step_timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)


func _finish_if_ready() -> void:
	if phase == Phase.RACING and not wait_for_host_results and progress.all_finished():
		_finish_race()


func _finish_race() -> void:
	phase = Phase.FINISHED
	var signal_started := Time.get_ticks_usec() if step_timing != null else 0
	race_finished.emit()
	if step_timing != null:
		step_timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)


func _eliminate_last() -> void:
	if elimination == null or progress == null:
		return
	var last := elimination.last_alive(progress)
	if last < 0:
		return
	elimination.record_elimination(last, tick, maxf(0.0, progress.time_at(tick)))
	items.discard(last)
	if last < abilities.gauges.size():
		abilities.gauges[last] = 0.0
	powers.kart_eliminated(last)
	karts[last].state.slipstream_ticks = 0
	_finish_drivers[last] = null
	if race_key.enabled and race_key.carrier == last:
		race_key.consume(tick)
	progress.refresh_standings()
	var place := progress.places[last]
	var signal_started := Time.get_ticks_usec() if step_timing != null else 0
	kart_eliminated.emit(last, place)
	if step_timing != null:
		step_timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)
	if elimination.alive_count() <= 1:
		elimination.winner_index = elimination.first_alive(progress)
		progress.refresh_standings()
		_finish_race()


func _on_finish(index: int) -> void:
	items.discard(index)
	powers.kart_finished(index)
	# A visible replay already contains the finish driver's inputs.
	if slots[index].is_local_human() and stop_at_tick < 0:
		_begin_finish_driver(index)
	var signal_started := Time.get_ticks_usec() if step_timing != null else 0
	kart_finished.emit(index)
	if step_timing != null:
		step_timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)


func _begin_finish_driver(index: int) -> void:
	var driver := BotInputSource.new(FINISH_DRIVER_SKILL)
	driver.begin(self, index)
	_finish_drivers[index] = driver


## Remembers where each kart was last on the road, and puts back those that
## fell, got over a wall, fell from a raised stretch of road, or
## stayed too long too far out on the open grass. Cutting across that grass is fair game: only real escapes
## count.
func _keep_karts_on_course() -> void:
	var path := track.path
	var road_half := track.definition.road_width * 0.5
	var past_wall := absf(track.wall_offsets().y)
	for i: int in karts.size():
		if is_driven_elsewhere(i) or is_eliminated(i):
			continue
		var position := _positions[i]
		if position.y < FALL_HEIGHT:
			_respawn(i)
			abilities.on_put_back(i)
			continue
		var distance := _track_distances[i]
		var route := _track_routes[i]
		var frame := path.frame_at(distance, route)
		var offset := (position - frame.origin).dot(frame.basis.x)
		var beyond_edge := absf(offset) - road_half
		if beyond_edge <= 0.0:
			_last_on_road[i] = distance
			_last_routes[i] = route
			_off_course_ticks[i] = 0
		elif _beyond_wall(offset, path.inside_side_at(distance, route), past_wall) \
				or beyond_edge > OFF_COURSE_DISTANCE \
				or (frame.origin - position).dot(frame.basis.y) > OFF_COURSE_DROP:
			_off_course_ticks[i] += 1
			if _off_course_ticks[i] > Simulation.ticks(OFF_COURSE_TIME):
				_respawn(i)
				abilities.on_put_back(i)
		else:
			_off_course_ticks[i] = 0


## True when a kart `offset` metres right of the centre line is past a wall
## that stands `past_wall` out, the open grass being on side `inside`
## (TrackPath.inside_side_at).
static func _beyond_wall(offset: float, inside: float, past_wall: float) -> bool:
	if inside == 0.0:
		return absf(offset) > past_wall
	return offset * -inside > past_wall


## Back on the centre line a little before where the kart left the road, on
## the same route, but never beyond a gate it still has to cross.
func _respawn(index: int) -> void:
	var distance := _last_on_road[index] - RESPAWN_SETBACK
	if progress != null and is_racing() and not progress.has_finished(index):
		distance = progress.clamp_before_next_gate(index, distance, RESPAWN_SETBACK)
	_respawn_at(index, distance, _last_routes[index])


## On the centre line `distance` metres along, on route `route` where that
## fork runs, standing on whatever is there (road, or a ramp), motionless.
func _respawn_at(index: int, distance: float, route: int = 0) -> void:
	var carried: Array[RunningEffect] = []
	for running: RunningEffect in karts[index].state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect.survives_respawn():
			carried.append(running)
	_track_distances[index] = fposmod(distance, track.path.total_length)
	_place(index, track.path.frame_at(distance, route))
	for running: RunningEffect in carried:
		karts[index].add_effect(running)
	_last_on_road[index] = _track_distances[index]
	_last_routes[index] = _track_routes[index]
	_off_course_ticks[index] = 0
	var signal_started := Time.get_ticks_usec() if step_timing != null else 0
	kart_respawned.emit(index)
	if step_timing != null:
		step_timing.add_since(RaceStepTiming.Part.SIGNALS, signal_started)


## Rests kart `index` on the ground found under `where`, facing its way.
func _place(index: int, where: Transform3D) -> void:
	var kart := karts[index]
	var ground := where.origin
	var query := PhysicsRayQueryParameters3D.create(where.origin + Vector3.UP * 10.0,
			where.origin + Vector3.DOWN * 10.0, PhysicsLayers.WORLD)
	query.hit_back_faces = false
	var hit := kart.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		ground = hit["position"]
	kart.place(Transform3D(where.basis, ground + where.basis.y * kart.rest_height()))
	_positions[index] = kart.state.transform.origin
	_locate(index)


## Where kart `index` stands along the track, from its last position and,
## where two parts of the track share road, from where it stood before.
func _locate(index: int) -> void:
	var place := track.path.locate(_positions[index], _track_distances[index])
	_track_distances[index] = place[0]
	_track_routes[index] = int(place[1])
