extends GutTest
## Common rewind mechanics (RewindHistory, RaceManager.rewind_kart,
## RaceProgress.rewind_to_gates, RewindEffect) exercised through Rembobineur.

const Lab := preload("res://tests/support/race_lab.gd")
const REMBOBINEUR: CharacterDef = preload("res://abilities/personnages/rembobineur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const SHOT: ItemDef = preload("res://items/objets/projectile.tres")
const MARKS: Array[ItemDef] = [
	preload("res://items/objets/patate_chaude.tres"),
	preload("res://items/objets/fragile.tres"),
	preload("res://items/objets/inversion.tres"),
	preload("res://items/objets/encre.tres"),
]


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _drivers: Array[Driver] = []
var _landings: Array[KartState] = []
var _spent: Array[float] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()
	_landings.clear()
	_spent.clear()


func _start(caster_bot: bool = false) -> void:
	_drivers.clear()
	var leader_driver := Driver.new()
	var caster_driver := Driver.new()
	_drivers.append(leader_driver)
	_drivers.append(caster_driver)
	var leader := PlayerSlot.local_human(0, 1, leader_driver)
	leader.character = GARDIEN
	var caster := PlayerSlot.bot(1, Lab.MEDIUM) if caster_bot \
			else PlayerSlot.local_human(1, 2, caster_driver)
	caster.character = REMBOBINEUR
	_race = Lab.build(self, [leader, caster], 31, ItemRules.new())
	await wait_physics_frames(2)
	var race := _race.manager
	race.start_race(2)
	race.tick = race.go_tick
	race.phase = RaceManager.Phase.RACING
	race.abilities.ulti_used.connect(_on_ulti)
	_put(0, 26.0)
	_put(1, 14.0)
	race.progress.gates_passed[0] = 1
	race.progress.gates_passed[1] = 1


func _on_ulti(index: int, power: PowerDef) -> void:
	var race := _race.manager
	if index == 1 and power == REMBOBINEUR.ulti:
		_landings.append(_race.karts[0].capture_state())
		_spent.append(race.abilities.gauges[1])


func _put(index: int, along: float, speed: float = 0.0, across: float = 0.0,
		lift: float = 0.0) -> void:
	var race := _race.manager
	var frame := _race.track.path.frame_at(along)
	var kart := _race.karts[index]
	var state := KartState.new()
	state.transform = Transform3D(frame.basis, frame.origin + frame.basis.x * across
			+ frame.basis.y * (kart.rest_height() + lift))
	state.grounded = is_zero_approx(lift)
	state.air_ticks = 0 if state.grounded else 1
	state.velocity = -frame.basis.z * speed
	kart.restore_state(state)
	race._positions[index] = state.transform.origin
	race._track_distances[index] = fposmod(along, _race.track.path.total_length)
	race._track_routes[index] = 0
	if race.progress != null:
		race.progress.race_distances[index] = race.progress._race_distance(index, race._track_distances[index])
		race.progress._rank()


func _ticks(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func _press() -> void:
	_race.manager.abilities.gauges[1] = 1.0
	_drivers[1].input.use_ability = true
	_race.manager.step()
	_drivers[1].input.use_ability = false


func test_exact_state_at_three_seconds_and_only_the_current_inventory_and_marks() -> void:
	await _start()
	var race := _race.manager
	var kart := _race.karts[0]
	race.abilities.fill(0, 0.3)
	race.abilities.fill(1, 0.3)
	assert_eq(race.abilities.gauges, PackedFloat64Array([0.3, 0.3]))
	_put(0, 26.0, 17.0, -1.5)
	kart.state.steer = -0.25
	kart.state.drift_direction = -1
	kart.state.drift_charge = 0.7
	kart.state.drift_button_ticks = 4
	kart.state.boost_ticks = 38
	race.powers.add_lasting(0, GARDIEN.ulti, GARDIEN.ulti.effects[0], 4, 0)
	var saved := kart.capture_state()
	race.items.held[0] = SHOT
	race.items.uses_left[0] = 2
	_ticks(RewindHistory.DELAY)
	_put(0, 54.0, 7.0, 1.5)
	race.items.held[0] = TURBO
	race.items.uses_left[0] = 1
	for mark: ItemDef in MARKS:
		race.powers.add_lasting(0, mark, mark.effects[0], 40, 1)
	saved.effects = kart.capture_state().effects
	var view := TeleportView.new()
	_race.world.add_child(view)
	race.powers.kart_teleported.connect(view.show_jump)
	_press()
	assert_eq(_landings.size(), 1)
	if _landings.is_empty():
		return
	assert_eq(_landings[0].transform, saved.transform)
	assert_eq(_landings[0].velocity, saved.velocity)
	assert_eq(_landings[0].to_array(), saved.to_array(), "drift, boost and the live marks")
	assert_same(race.items.held[0], TURBO)
	assert_eq(race.items.uses_left[0], 1)
	assert_eq(_spent, [race.abilities.rules().landing] as Array[float])
	assert_eq(RaceAudio.power_sound(REMBOBINEUR.ulti), &"ulti_rembobinage")
	assert_eq(view.get_child_count(), 2)
	if view.get_child_count() == 2:
		var arrival := view.get_child(1) as MeshInstance3D
		assert_eq(arrival.global_position, saved.transform.origin)


func test_a_press_before_three_seconds_keeps_the_charge_and_needs_a_new_press() -> void:
	await _start()
	var race := _race.manager
	_ticks(RewindHistory.DELAY - 1)
	race.abilities.gauges[1] = 1.0
	_drivers[1].input.use_ability = true
	_ticks(2)
	assert_eq(race.abilities.gauges[1], 1.0)
	assert_true(_landings.is_empty())
	_drivers[1].input.use_ability = false
	_ticks(1)
	_press()
	assert_eq(_landings.size(), 1)


func test_an_airborne_void_grass_or_occupied_destination_picks_nearest_safe_spot() -> void:
	await _start()
	var race := _race.manager
	# Leader was airborne 3 s ago above the road -> lands safely on the road underneath.
	_put(0, 26.0, 0.0, 0.0, 3.0)
	_ticks(2)
	_put(0, 84.0)
	_ticks(RewindHistory.DELAY - 2)
	_press()
	assert_eq(_landings.size(), 1, "does not refuse airborne 3 s history")
	assert_almost_eq(race.track_distance(0), 26.0, 2.5, "lands at the nearest safe road spot")

	# Reset: leader was on grass and spot is occupied by another kart -> shifts to nearest clear road.
	_landings.clear()
	var frame := _race.track.path.frame_at(40.0)
	var inside := _race.track.path.inside_side_at(40.0)
	var kart := _race.karts[0]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * inside * 15.0
			+ Vector3.UP * (Track.GROUND_Y + kart.rest_height())))
	race._positions[0] = kart.state.transform.origin
	race._track_distances[0] = 40.0
	_ticks(1)
	_put(0, 90.0)
	_put(1, 40.0)
	_ticks(RewindHistory.DELAY - 1)
	_press()
	assert_eq(_landings.size(), 1, "does not refuse grass or occupied spot")
	assert_gt(_race.karts[0].state.transform.origin.distance_to(_race.karts[1].state.transform.origin),
			2.0, "clear of the occupying kart")


func _cross(along: float) -> void:
	_put(0, along - 0.12, 19.0)
	_ticks(1)


func _cross_then_rewind(after_one_lap: bool) -> void:
	await _start()
	var race := _race.manager
	var progress := race.progress
	var count := race.checkpoints.count()
	var gate_number := count if after_one_lap else 1
	var line := race.checkpoints.distances[gate_number % count]
	progress.gates_passed.fill(gate_number)
	_put(0, line - 9.0)
	_put(1, line - 4.0, 0.0, 1.0)
	_ticks(1)
	watch_signals(race)
	_cross(line)
	assert_eq(progress.gates_passed[0], gate_number + 1)
	_put(0, line + 8.0)
	_ticks(RewindHistory.DELAY - 2)
	assert_eq(progress.places[0], 1)
	var laps := progress.laps_done(0)
	var last_lap := progress.last_lap_times[0]
	var lap_start := progress.lap_start_times[0]
	_press()
	assert_eq(_landings.size(), 1)
	assert_eq(progress.places[0], 2, "the rival is ahead within the same stretch")
	assert_eq(progress.gates_passed[0], gate_number + 1)
	assert_eq(progress.driven_gates(0), gate_number)
	assert_eq(progress.laps_done(0), laps)
	_cross(line)
	assert_eq(progress.places[0], 1)
	assert_eq(progress.gates_passed[0], gate_number + 1, "re-crossing only catches up")
	assert_eq(progress.driven_gates(0), gate_number + 1)
	assert_eq(progress.last_lap_times[0], last_lap)
	assert_eq(progress.lap_start_times[0], lap_start)
	assert_eq(progress.laps_done(0), laps)
	assert_false(progress.has_finished(0))
	assert_signal_emit_count(race, "lap_completed", 1 if gate_number == count else 0)
	assert_signal_not_emitted(race, "checkpoint_missed")
	_cross(race.checkpoints.distances[(gate_number + 1) % count])
	assert_eq(progress.gates_passed[0], gate_number + 2, "the next new gate still counts")


func test_recrossing_a_gate_keeps_the_credit_and_ranks_from_the_older_position() -> void:
	await _cross_then_rewind(false)


func test_recrossing_the_finish_line_keeps_the_lap_and_does_not_finish_the_race() -> void:
	await _cross_then_rewind(true)


func test_the_history_has_bounded_rings_and_no_cells_for_other_characters() -> void:
	await _start()
	var abilities := _race.manager.abilities
	assert_eq(abilities._rewinds.size(), 2)
	_ticks(RewindHistory.CAPACITY)
	assert_not_null(abilities.rewind_point(0))
	assert_not_null(abilities.rewind_point(1))
	var history: RewindHistory = abilities._rewinds[0]
	var old := history.at(_race.manager.go_tick)
	_ticks(1)
	assert_eq(history._points.size(), RewindHistory.CAPACITY)
	assert_null(history.at(_race.manager.go_tick))
	assert_same(history.at(_race.manager.tick - 1), old, "preallocated cells are reused")
	_race.manager.slots[1].character = GARDIEN
	_race.manager.start_race()
	assert_true(abilities._rewinds.is_empty())


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.gauge = GaugeRules.new()
	rules.gauge.per_second = 0.25
	var slots := Lab.bots(4, Lab.MEDIUM)
	slots[0].character = preload("res://abilities/personnages/fonceur.tres")
	slots[1].character = preload("res://abilities/personnages/semeur.tres")
	slots[2].character = preload("res://abilities/personnages/fonceur.tres")
	slots[3].character = REMBOBINEUR
	for i: int in replay.size():
		var frames: Array[KartInput] = []
		frames.assign(replay[i])
		slots[i].input_source = ReplayInputSource.new(frames)
	var context := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var race := context.manager
	race.start_race(1)
	var jumps: Array[Transform3D] = []
	race.powers.kart_teleported.connect(
			func(_i: int, _from: Transform3D, to: Transform3D, _color: Color) -> void: jumps.append(to))
	var inputs: Array[Array] = [[], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	while race.phase != RaceManager.Phase.FINISHED and race.tick < Simulation.ticks(110.0):
		race.step()
		var data: Array = [race.progress.gates_passed, race.progress.driven_gates(0),
				race.progress.standings, race.progress.finish_times, race.progress.race_distances,
				race.abilities.gauges]
		for i: int in slots.size():
			inputs[i].append(race.get_input(i).copy())
			data.append(context.karts[i].state.to_array())
		hashes.update(var_to_bytes(data))
	var finished := race.progress.all_finished()
	context.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "jumps": jumps, "finished": finished}


func test_a_full_race_with_rewind_is_identical_with_the_same_seed_and_replayed() -> void:
	var first: Dictionary = await _record()
	var jumps: Array = first["jumps"]
	assert_gt(jumps.size(), 0, "the Rembobineur bot really fired")
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["jumps"], jumps)
	assert_eq(replay["jumps"], jumps)
	assert_eq(again["hash"], first["hash"], "same seed")
	assert_eq(replay["hash"], first["hash"], "same recorded inputs")
