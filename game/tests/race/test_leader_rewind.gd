extends GutTest
## Rembobinage ulti (Rembobineur): sends the race leader 3 s back via
## strike(), reusing RewindHistory, RaceManager.rewind_kart and
## RaceProgress.rewind_to_gates.

const Lab := preload("res://tests/support/race_lab.gd")
const REMBOBINEUR: CharacterDef = preload("res://abilities/personnages/rembobineur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const COLOSSE: CharacterDef = preload("res://abilities/personnages/colosse.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const SOSIE: CharacterDef = preload("res://abilities/personnages/sosie.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const SHOT: ItemDef = preload("res://items/objets/projectile.tres")
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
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
var _rewound_events: Array[Dictionary] = []
var _spent: Array[float] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()
	_rewound_events.clear()
	_spent.clear()


func _start(caster_bot: bool = false, leader_character: CharacterDef = GARDIEN, extra_bots: int = 0) -> void:
	_drivers.clear()
	var slots: Array[PlayerSlot] = []
	var leader_driver := Driver.new()
	_drivers.append(leader_driver)
	var leader := PlayerSlot.local_human(0, 1, leader_driver)
	leader.character = leader_character
	slots.append(leader)
	var caster_driver := Driver.new()
	_drivers.append(caster_driver)
	var caster := PlayerSlot.bot(1, Lab.MEDIUM) if caster_bot \
			else PlayerSlot.local_human(1, 2, caster_driver)
	caster.character = REMBOBINEUR
	slots.append(caster)
	for i: int in extra_bots:
		var bot := PlayerSlot.bot(slots.size(), Lab.MEDIUM)
		bot.character = GARDIEN
		slots.append(bot)
	_race = Lab.build(self, slots, 31, ItemRules.new())
	await wait_physics_frames(2)
	var race := _race.manager
	race.start_race(2)
	race.tick = race.go_tick
	race.phase = RaceManager.Phase.RACING
	race.powers.kart_rewound.connect(_on_rewound)
	race.abilities.ulti_used.connect(_on_ulti)
	_put(0, 40.0)
	_put(1, 14.0)
	for i: int in range(2, slots.size()):
		_put(i, 10.0 - 3.0 * (i - 2))
	race.progress.gates_passed.fill(1)


func _on_rewound(victim: int, source: int, from: Transform3D, to: Transform3D, power: PowerDef) -> void:
	_rewound_events.append({
		"victim": victim,
		"source": source,
		"from": from,
		"to": to,
		"power": power,
		"state": _race.karts[victim].capture_state(),
	})


func _on_ulti(index: int, power: PowerDef) -> void:
	if power == REMBOBINEUR.ulti:
		_spent.append(_race.manager.abilities.gauges[index])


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


func _press(slot_index: int = 1) -> void:
	_race.manager.abilities.gauges[slot_index] = 1.0
	_drivers[slot_index].input.use_ability = true
	_race.manager.step()
	_drivers[slot_index].input.use_ability = false


func test_leader_rewind_targets_the_real_leader_and_the_clone_blocks_once() -> void:
	await _start(false, SOSIE)
	var manager := _race.manager
	_ticks(RewindHistory.DELAY + 1)
	_put(0, 88.0)
	manager.powers.fire(0, SOSIE.ulti)
	assert_not_null(manager.powers.active_clone(0))
	assert_true(manager.powers.can_fire(1, REMBOBINEUR.ulti))
	var stopped: Array[Vector2i] = []
	manager.powers.strike_stopped.connect(func(victim: int, caster: int) -> void:
		stopped.append(Vector2i(victim, caster)))
	manager.powers.fire(1, REMBOBINEUR.ulti)
	assert_eq(stopped, [Vector2i(0, 1)])
	assert_null(manager.powers.active_clone(0))
	assert_true(_rewound_events.is_empty())
	assert_almost_eq(manager.track_distance(0), 88.0, 0.001)
	manager.powers.fire(1, REMBOBINEUR.ulti)
	assert_eq(_rewound_events.size(), 1)
	assert_eq(_rewound_events[0]["victim"], 0)


func test_leader_exact_state_at_three_seconds_and_hud_and_visuals() -> void:
	await _start()
	var race := _race.manager
	var leader := _race.karts[0]
	_put(0, 42.0, 18.0, -1.5)
	leader.state.steer = -0.3
	leader.state.drift_direction = -1
	leader.state.drift_charge = 0.75
	leader.state.drift_button_ticks = 6
	leader.state.boost_ticks = 35
	var saved := leader.capture_state()
	race.items.held[0] = SHOT
	race.items.uses_left[0] = 2
	_ticks(RewindHistory.DELAY)
	_put(0, 88.0, 9.0, 1.5)
	_put(1, 56.0, 14.0, 0.0)
	race.items.held[0] = TURBO
	race.items.uses_left[0] = 1
	for mark: ItemDef in MARKS:
		race.powers.add_lasting(0, mark, mark.effects[0], 40, 1)
	saved.effects = leader.capture_state().effects
	var view := TeleportView.new()
	_race.world.add_child(view)
	race.powers.kart_teleported.connect(view.show_jump)
	race.powers.kart_rewound.connect(view.show_rewind)
	var victim_hud := RaceHud.new()
	victim_hud.race_manager = race
	victim_hud.player_index = 0
	_race.world.add_child(victim_hud)
	var caster_hud := RaceHud.new()
	caster_hud.race_manager = race
	caster_hud.player_index = 1
	_race.world.add_child(caster_hud)
	var screen_effects := ScreenEffects.new()
	screen_effects.race_manager = race
	screen_effects.player_index = 0
	screen_effects.kart = leader
	_race.world.add_child(screen_effects)
	_press(1)
	assert_eq(_rewound_events.size(), 1)
	if _rewound_events.is_empty():
		return
	var landed := _rewound_events[0]["state"] as KartState
	assert_eq(landed.transform, saved.transform)
	assert_eq(landed.velocity, saved.velocity)
	assert_eq(landed.to_array(), saved.to_array(), "leader driving restored, live marks kept")
	assert_same(race.items.held[0], TURBO)
	assert_eq(race.items.uses_left[0], 1)
	assert_eq(_spent, [race.abilities.rules().landing] as Array[float],
			"the gauge is spent and immediately credited for the hit")
	assert_eq(RaceAudio.power_sound(REMBOBINEUR.ulti), &"ulti_rembobinage")
	assert_gt(view.get_child_count(), 2, "more pronounced rings and trail than Retour en arrière")
	assert_string_contains(victim_hud._message.text, "Rembobiné")
	assert_string_contains(victim_hud._message.text, race.slots[1].display_name)
	assert_string_contains(caster_hud._message.text, "rembobiné")
	assert_gt(screen_effects.tint().a, 0.0, "victim view gets a rewind flash")


func test_caster_in_the_lead_keeps_charge_and_needs_a_new_press() -> void:
	await _start()
	var race := _race.manager
	_ticks(RewindHistory.DELAY)
	_put(1, 95.0)
	_put(0, 50.0)
	assert_eq(race.progress.places[1], 1)
	race.abilities.gauges[1] = 1.0
	_drivers[1].input.use_ability = true
	_ticks(2)
	assert_eq(race.abilities.gauges[1], 1.0, "leading caster is refused and keeps full gauge")
	assert_true(_rewound_events.is_empty())
	_drivers[1].input.use_ability = false
	_ticks(1)
	_put(0, 120.0)
	_press(1)
	assert_eq(_rewound_events.size(), 1, "fires on a fresh press once no longer in 1st place")


func test_shield_and_untouchable_protect_the_leader() -> void:
	await _start()
	var race := _race.manager
	_ticks(RewindHistory.DELAY)
	_put(0, 80.0)
	_put(1, 55.0)
	assert_true(race.powers.can_fire(1, REMBOBINEUR.ulti), "the saved landing is clear")
	watch_signals(race.powers)
	race.powers.add_lasting(0, GARDIEN.ulti, GARDIEN.ulti.effects[0], 120, 0)
	var before := _race.karts[0].state.transform
	_press(1)
	assert_true(_rewound_events.is_empty(), "shield stops Rembobinage")
	assert_eq(_spent, [0.0] as Array[float], "ulti was spent against the shield")
	assert_signal_emitted(race.powers, "strike_stopped")
	assert_false(_race.karts[0].state.effects.is_empty(), "Gardien shield lasts its full duration")
	assert_lt(_race.karts[0].state.transform.origin.distance_to(before.origin), 2.0)

	_ticks(2)
	_put(0, 85.0)
	race.powers.add_lasting(0, COLOSSE.ulti, COLOSSE.ulti.effects[0], 120, 0)
	_press(1)
	assert_true(_rewound_events.is_empty(), "untouchable leader lets Rembobinage pass through")
	assert_eq(_spent, [0.0, 0.0] as Array[float], "ulti was spent against the untouchable leader")


func test_prudent_cases_keep_the_charge_and_dangerous_landings_pick_nearest_safe_spot() -> void:
	await _start()
	var race := _race.manager
	# Before 3 seconds of race -> refused, keeps full gauge.
	_ticks(RewindHistory.DELAY - 1)
	_press(1)
	assert_eq(race.abilities.gauges[1], 1.0)
	assert_true(_rewound_events.is_empty())

	# Leader currently taken over by autopilot or spring -> refused, keeps full gauge.
	_put(1, 15.0)
	_ticks(RewindHistory.DELAY)
	_put(0, 100.0)
	race.powers.add_lasting(0, ROCKET, ROCKET.effects[1], 30, 0)
	_press(1)
	assert_eq(race.abilities.gauges[1], 1.0)
	assert_true(_rewound_events.is_empty())
	race.karts[0].state.effects.clear()

	# Void / deep drop 3 s ago -> finds nearest safe road spot instead of refusing.
	_put(0, 40.0, 0.0, 0.0, -30.0)
	_race.karts[0].state.grounded = true
	_ticks(2)
	_put(0, 85.0)
	_ticks(RewindHistory.DELAY - 2)
	_press(1)
	assert_eq(_rewound_events.size(), 1, "void 3 s ago still rewinds to safe road")
	assert_gt(_race.karts[0].state.transform.origin.y, RaceManager.FALL_HEIGHT)
	assert_almost_eq(race.track_distance(0), 40.0, 4.0)

	# Grass 3 s ago -> moves back onto the nearest road instead of refusing.
	_rewound_events.clear()
	var frame := _race.track.path.frame_at(45.0)
	var inside := _race.track.path.inside_side_at(45.0)
	var leader := _race.karts[0]
	leader.place(Transform3D(frame.basis, frame.origin + frame.basis.x * inside * 15.0
			+ Vector3.UP * (Track.GROUND_Y + leader.rest_height())))
	race._positions[0] = leader.state.transform.origin
	race._track_distances[0] = 45.0
	_ticks(1)
	_put(0, 95.0)
	_ticks(RewindHistory.DELAY - 1)
	_press(1)
	assert_eq(_rewound_events.size(), 1, "grass 3 s ago still rewinds to nearest road")
	assert_almost_eq(race.track_distance(0), 45.0, 4.0)

	# Destination occupied by a rival kart or blocked by a scenery obstacle -> chooses nearest clear spot before or after.
	_rewound_events.clear()
	_put(0, 50.0)
	_ticks(1)
	var old_50m := _race.karts[0].state.transform.origin
	_put(0, 110.0)
	_ticks(RewindHistory.DELAY - 1)
	_put(1, 50.0)
	_press(1)
	assert_eq(_rewound_events.size(), 1, "occupied 3 s spot shifts to nearest clear spot")
	assert_gt(_race.karts[0].state.transform.origin.distance_to(_race.karts[1].state.transform.origin), 2.0)
	assert_lte(_race.karts[0].state.transform.origin.distance_to(old_50m), 6.0)


func _cross(index: int, along: float) -> void:
	_put(index, along - 0.12, 19.0)
	_ticks(1)


func _cross_then_rewound(after_one_lap: bool) -> void:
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
	_cross(0, line)
	assert_eq(progress.gates_passed[0], gate_number + 1)
	_put(0, line + 8.0)
	_ticks(RewindHistory.DELAY - 2)
	assert_eq(progress.places[0], 1)
	var laps := progress.laps_done(0)
	var last_lap := progress.last_lap_times[0]
	var lap_start := progress.lap_start_times[0]
	_press(1)
	assert_eq(_rewound_events.size(), 1)
	assert_eq(progress.places[0], 2, "rewound leader falls behind rival within same stretch")
	assert_eq(progress.gates_passed[0], gate_number + 1)
	assert_eq(progress.driven_gates(0), gate_number)
	assert_eq(progress.laps_done(0), laps)
	_cross(0, line)
	assert_eq(progress.places[0], 1)
	assert_eq(progress.gates_passed[0], gate_number + 1, "re-crossing only catches up")
	assert_eq(progress.driven_gates(0), gate_number + 1)
	assert_eq(progress.last_lap_times[0], last_lap)
	assert_eq(progress.lap_start_times[0], lap_start)
	assert_eq(progress.laps_done(0), laps)
	assert_false(progress.has_finished(0))
	assert_signal_emit_count(race, "lap_completed", 1 if gate_number == count else 0)
	assert_signal_not_emitted(race, "checkpoint_missed")
	_cross(0, race.checkpoints.distances[(gate_number + 1) % count])
	assert_eq(progress.gates_passed[0], gate_number + 2, "next new gate counts")


func test_recrossing_gates_and_finish_line_keeps_laps_and_standings() -> void:
	await _cross_then_rewound(false)
	_race.dispose()
	_race = null
	_rewound_events.clear()
	_spent.clear()
	await _cross_then_rewound(true)


func test_history_only_exists_when_rembobinage_is_in_play_and_12_kart_cost() -> void:
	await _start(false, GARDIEN, 10)
	var abilities := _race.manager.abilities
	assert_eq(abilities._rewinds.size(), 12, "all 12 karts keep history when Rembobinage is present")
	_ticks(RewindHistory.CAPACITY)
	for i: int in 12:
		assert_not_null(abilities.rewind_point(i))

	# Remove Rembobineur: zero histories when nobody carries Rembobinage.
	for slot: PlayerSlot in _race.manager.slots:
		slot.character = GARDIEN
	_race.manager.start_race(2)
	_race.manager.tick = _race.manager.go_tick
	_race.manager.phase = RaceManager.Phase.RACING
	assert_true(abilities._rewinds.is_empty(), "no history recorded without Rembobinage")

	# Measure 12-kart cost per tick with Rembobinage vs without.
	_race.dispose()
	_race = null
	var cost_without: float = await _measure_twelve(false)
	var cost_with: float = await _measure_twelve(true)
	gut.p("12 karts par tick : %.3f ms sans Rembobinage, %.3f ms avec Rembobinage (différence %.3f ms)"
			% [cost_without, cost_with, cost_with - cost_without])
	assert_lt(cost_with, 6.0)


func _measure_twelve(with_rembobinage: bool) -> float:
	var slots := Lab.bots(12, Lab.MEDIUM)
	for slot: PlayerSlot in slots:
		slot.character = GARDIEN
	if with_rembobinage:
		slots[11].character = REMBOBINEUR
	var race_ctx := Lab.build(self, slots, 4, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := race_ctx.manager
	manager.start_race()
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()
	var started := Time.get_ticks_usec()
	for t: int in 600:
		manager.step()
	var cost := (Time.get_ticks_usec() - started) / 1000.0 / 600.0
	race_ctx.dispose()
	await wait_physics_frames(2)
	return cost


func test_a_bot_waits_for_a_far_unprotected_leader() -> void:
	await _start(true)
	var race := _race.manager
	_ticks(RewindHistory.DELAY + 10)
	# Leader is close (within 50 m) -> bot holds its charge.
	_put(0, 60.0)
	_put(1, 45.0)
	race.abilities.gauges[1] = 1.0
	_ticks(30)
	assert_true(_rewound_events.is_empty(), "bot waits while leader is close")
	# Leader pulls far ahead, but shielded -> bot still holds.
	for gate: int in race.checkpoints.distances.size():
		if race.checkpoints.distances[gate] < 140.0:
			race.progress.gates_passed[0] = gate + 1
	_put(0, 140.0)
	_put(1, 50.0)
	assert_gt(race.progress.race_distances[0] - race.progress.race_distances[1],
			BotInputSource.REWIND_LEADER_DISTANCE)
	assert_true(race.powers.can_fire(1, REMBOBINEUR.ulti), "the saved landing is clear")
	race.powers.add_lasting(0, GARDIEN.ulti, GARDIEN.ulti.effects[0], 60, 0)
	_ticks(20)
	assert_true(_rewound_events.is_empty(), "bot does not waste Rembobinage on a shielded leader")
	# Shield expires -> bot fires.
	_ticks(80)
	assert_eq(_rewound_events.size(), 1, "bot fires once leader is far ahead and unprotected")


func test_a_bot_falls_back_to_firing_after_bot_wait_max_even_if_leader_is_close() -> void:
	await _start(true)
	var race := _race.manager
	_ticks(RewindHistory.DELAY + 10)
	_put(0, 60.0)
	_put(1, 45.0)
	race.abilities.gauges[1] = 1.0
	_ticks(30)
	assert_true(_rewound_events.is_empty(), "bot waits at first while leader is close")
	# Keep leader ahead (< 50 m) across bot_wait_max: fallback fires anyway.
	for _k: int in 12:
		_put(0, 60.0)
		_put(1, 45.0)
		_ticks(Simulation.ticks(1.0))
	assert_eq(_rewound_events.size(), 1, "bot fires after bot_wait_max when leader is unprotected")


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.gauge = GaugeRules.new()
	rules.gauge.per_second = 0.25
	var slots := Lab.bots(4, Lab.MEDIUM)
	slots[0].character = GARDIEN
	slots[1].character = FONCEUR
	slots[2].character = SEMEUR
	slots[3].character = REMBOBINEUR
	for i: int in replay.size():
		var frames: Array[KartInput] = []
		frames.assign(replay[i])
		slots[i].input_source = ReplayInputSource.new(frames)
	var context := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var race := context.manager
	race.start_race(1)
	var rewinds: Array[Transform3D] = []
	race.powers.kart_rewound.connect(
			func(_v: int, _s: int, _from: Transform3D, to: Transform3D, _p: PowerDef) -> void: rewinds.append(to))
	var inputs: Array[Array] = [[], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	while race.phase != RaceManager.Phase.FINISHED and race.tick < Simulation.ticks(110.0):
		race.step()
		var data: Array = [race.progress.gates_passed, race.progress.standings,
				race.progress.finish_times, race.progress.race_distances, race.abilities.gauges]
		for i: int in slots.size():
			inputs[i].append(race.get_input(i).copy())
			data.append(context.karts[i].state.to_array())
		hashes.update(var_to_bytes(data))
	var finished := race.progress.all_finished()
	context.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "rewinds": rewinds, "finished": finished}


func test_a_full_race_with_rembobinage_is_identical_with_the_same_seed_and_replayed() -> void:
	var first: Dictionary = await _record()
	var rewinds: Array = first["rewinds"]
	assert_gt(rewinds.size(), 0, "Rembobinage fired in the race")
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["rewinds"], rewinds)
	assert_eq(replay["rewinds"], rewinds)
	assert_eq(again["hash"], first["hash"], "same seed")
	assert_eq(replay["hash"], first["hash"], "same recorded inputs")
