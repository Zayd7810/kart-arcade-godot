extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const ESCAMOTEUR: CharacterDef = preload("res://abilities/personnages/escamoteur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const SOSIE: CharacterDef = preload("res://abilities/personnages/sosie.tres")
const FANTOME: CharacterDef = preload("res://abilities/personnages/fantome.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")


class Driver extends InputSource:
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


func _start(count: int = 3, circuit: TrackDef = Lab.CIRCUIT, skill: BotSkill = null) -> RaceManager:
	_drivers.clear()
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		var driver := Driver.new()
		_drivers.append(driver)
		var slot := PlayerSlot.bot(i, skill) if i == 0 and skill != null \
				else PlayerSlot.local_human(i, i + 1, driver)
		slot.display_name = "K%d" % i
		slot.character = ESCAMOTEUR if i == 0 else null
		slots.append(slot)
	_race = Lab.build(self, slots, 41, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(2)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	for i: int in count:
		manager.progress.gates_passed[i] = 1
		manager.progress.highest_gates_passed[i] = 1
		_put(i, 12.0 + 4.0 * i)
	return manager


func _put(index: int, along: float, across: float = 0.0, route: int = 0,
		speed: float = 0.0, yaw: float = 0.0, lift: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along, route)
	var kart := _race.karts[index]
	var state := KartState.new()
	state.transform = Transform3D(frame.basis * Basis(Vector3.UP, yaw), frame.origin
			+ frame.basis.x * across + frame.basis.y * (kart.rest_height() + lift))
	state.velocity = -state.transform.basis.z * speed
	state.grounded = is_zero_approx(lift)
	kart.restore_state(state)
	var manager := _race.manager
	manager._positions[index] = state.transform.origin
	manager._track_distances[index] = fposmod(along, _race.track.path.total_length)
	manager._track_routes[index] = route
	if manager.progress != null:
		manager.progress.race_distances[index] = manager.progress._race_distance(index, manager._track_distances[index])
		manager.progress._rank()


func _press_ulti(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false
	_race.manager.step()


func _finish_warning() -> void:
	var pending := SwapEffect.pending_on(_race.karts[0])
	assert_not_null(pending, "swap is pending on the caster")
	if pending != null:
		for i: int in pending.ticks_left:
			_race.manager.step()


func _sync_gates(index: int) -> void:
	var progress := _race.manager.progress
	var gates := _race.manager.checkpoints
	var along := _race.manager.track_distance(index)
	var from_line := fposmod(along - gates.distances[0], gates.track_length)
	var passed := 1
	for g: int in range(1, gates.count()):
		if from_line >= gates.lap_distances[g]:
			passed = g + 1
	progress.gates_passed[index] = passed
	progress.highest_gates_passed[index] = passed
	progress.race_distances[index] = progress._race_distance(index, along)
	progress._rank()


func test_swaps_with_the_farthest_kart_in_reach_not_closer_or_out_of_reach() -> void:
	var manager: RaceManager = await _start(4)
	# K0 at 50m; K1 closer (66m = +16m), K2 farthest in reach (104m = +54m), K3 out of reach (122m = +72m).
	_put(0, 50.0, -1.5)
	_put(1, 66.0)
	_put(2, 104.0, 2.0)
	_put(3, 122.0)
	for i: int in 4:
		_sync_gates(i)
	manager.abilities.gauges[0] = 1.0
	var swaps: Array = []
	manager.powers.kart_swapped.connect(func(c: int, t: int, _cf: Transform3D, _tf: Transform3D, _col: Color) -> void:
		swaps.append([c, t]))
	var fired := manager.tick
	_press_ulti(0)
	assert_true(swaps.is_empty(), "launch only warns the locked target")
	assert_almost_eq(manager.track_distance(0), 50.0, 0.8)
	_put(3, 108.0)
	_sync_gates(3)
	while manager.tick < fired + 90:
		manager.step()
	assert_true(swaps.is_empty(), "no swap through tick 89")
	assert_almost_eq(manager.track_distance(2), 104.0, 0.8)
	manager.step()
	assert_eq(swaps, [[0, 2]], "swaps with K2 (54m ahead), not K1 (16m) or K3 (72m)")
	assert_almost_eq(manager.track_distance(0), 104.0, 0.8)
	assert_almost_eq(manager.track_distance(2), 50.0, 0.8)
	assert_almost_eq(manager.track_distance(1), 66.0, 0.8, "K1 untouched")
	assert_almost_eq(manager.track_distance(3), 108.0, 0.8, "K3 was never selected")


func test_nobody_in_reach_teleports_forward_along_the_road() -> void:
	var manager: RaceManager = await _start(2)
	manager.progress = null
	_put(0, 26.0, -1.0, 0, 18.0)
	_put(1, 110.0, 0.0, 0, 0.0) # 84 m ahead -> out of 60 m reach
	var jumps: Array[Transform3D] = []
	manager.powers.kart_teleported.connect(func(idx: int, _f: Transform3D, to: Transform3D, _c: Color) -> void:
		if idx == 0:
			jumps.append(to))
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(jumps.size(), 1, "fallback teleport fired")
	assert_between(manager.track_distance(0), 57.0, 60.0, "teleported ~32m forward")
	assert_almost_eq(manager.track_distance(1), 110.0, 0.5, "distant kart untouched")


func test_swap_targets_the_real_kart_and_the_clone_blocks_once() -> void:
	var manager := await _start(2)
	var caster_along := 50.0
	var target_along := 85.0
	# Both karts have crossed the start line; book the gates for their new positions.
	_put(0, caster_along)
	_put(1, target_along)
	_sync_gates(0)
	_sync_gates(1)
	manager.powers.fire(1, SOSIE.ulti)
	var clone := manager.powers.active_clone(1)
	assert_not_null(clone)
	assert_gt(clone.along, manager.track_distance(1))
	watch_signals(manager.powers)
	manager.powers.fire(0, ESCAMOTEUR.ulti)
	assert_signal_emitted_with_parameters(manager.powers, "swap_blocked", [0, 1, true])
	assert_signal_not_emitted(manager.powers, "kart_swapped")
	assert_null(manager.powers.active_clone(1))
	assert_almost_eq(manager.track_distance(0), caster_along, 0.001)
	assert_almost_eq(manager.track_distance(1), target_along, 0.001)
	manager.powers.fire(0, ESCAMOTEUR.ulti)
	_finish_warning()
	assert_signal_emit_count(manager.powers, "swap_blocked", 1)
	assert_signal_emit_count(manager.powers, "kart_swapped", 1)
	assert_almost_eq(manager.track_distance(0), target_along, 0.1)
	assert_almost_eq(manager.track_distance(1), caster_along, 0.1)


func test_each_kart_keeps_its_speed_oriented_along_the_new_road() -> void:
	var manager: RaceManager = await _start(2)
	manager.progress = null
	var path := _race.track.path
	# Put K0 on the straight (25m) at 14 m/s and K1 inside the first bend (80m) at 26 m/s.
	_put(0, 25.0, -1.0, 0, 14.0, 0.1)
	_put(1, 80.0, 1.5, 0, 26.0, -0.12)
	var before0 := _race.karts[0].capture_state()
	var before1 := _race.karts[1].capture_state()
	var old_frame0 := path.frame_at(25.0)
	var old_frame1 := path.frame_at(80.0)
	manager.abilities.gauges[0] = 1.0
	manager.powers.fire(0, ESCAMOTEUR.ulti)
	SwapEffect.pending_on(_race.karts[0]).ticks_left = 1
	SwapEffect.resolve_ready(manager.powers)
	var new_frame0 := path.frame_at(manager.track_distance(0))
	var new_frame1 := path.frame_at(manager.track_distance(1))
	assert_almost_eq(_race.karts[0].state.velocity.length(), before0.velocity.length(), 0.01, "K0 keeps its speed")
	assert_almost_eq(_race.karts[1].state.velocity.length(), before1.velocity.length(), 0.01, "K1 keeps its speed")
	assert_almost_eq(new_frame0.basis.transposed() * _race.karts[0].state.velocity,
			old_frame0.basis.transposed() * before0.velocity, Vector3.ONE * 0.05, "K0 velocity rotated to K1's road")
	assert_almost_eq(new_frame1.basis.transposed() * _race.karts[1].state.velocity,
			old_frame1.basis.transposed() * before1.velocity, Vector3.ONE * 0.05, "K1 velocity rotated to K0's road")


func test_shield_and_untouchable_parry_the_swap_through_strike() -> void:
	var manager: RaceManager = await _start(2)
	manager.progress = null
	_put(0, 20.0)
	_put(1, 55.0)
	manager.slots[1].character = GARDIEN
	manager.powers.fire(1, GARDIEN.ulti)
	assert_true(manager.powers.is_protected(1))
	var stopped: Array = []
	var blocked: Array = []
	manager.powers.strike_stopped.connect(func(v: int, s: int) -> void: stopped.append([v, s]))
	manager.powers.swap_blocked.connect(func(c: int, t: int, sh: bool) -> void: blocked.append([c, t, sh]))
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(stopped, [[1, 0]], "passed through strike() and stopped by shield")
	assert_eq(blocked, [[0, 1, true]])
	assert_true(manager.powers.is_protected(1), "Guardian shield lasts its full duration")
	assert_almost_eq(manager.track_distance(0), 20.0, 0.5, "caster stays in place when parried")
	assert_almost_eq(manager.track_distance(1), 55.0, 0.5, "shielded target stays in place")
	# Untouchable (Star) also lets the swap pass without exchanging.
	_put(0, 20.0)
	_put(1, 55.0)
	manager.powers.fire(1, STAR)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(blocked.back(), [0, 1, false])
	assert_almost_eq(manager.track_distance(0), 20.0, 0.5)
	assert_almost_eq(manager.track_distance(1), 55.0, 0.5)


func test_shield_raised_during_warning_does_not_stop_swap() -> void:
	var manager := await _start(2)
	_put(0, 52.0)
	_put(1, 79.0)
	_sync_gates(0)
	_sync_gates(1)
	watch_signals(manager.powers)
	manager.powers.fire(0, ESCAMOTEUR.ulti)
	manager.step()
	manager.powers.fire(1, GARDIEN.ulti)
	_finish_warning()
	assert_signal_emitted(manager.powers, "kart_swapped")
	assert_signal_not_emitted(manager.powers, "strike_stopped")
	assert_true(manager.powers.is_protected(1))


func test_either_kart_can_cancel_with_ghost_on_the_last_tick() -> void:
	for index: int in [0, 1]:
		var manager := await _start(2)
		_put(0, 52.0)
		_put(1, 79.0)
		_sync_gates(0)
		_sync_gates(1)
		watch_signals(manager.powers)
		manager.abilities.gauges[0] = 1.0
		_press_ulti(0)
		var pending := SwapEffect.pending_on(_race.karts[0])
		for i: int in pending.ticks_left - 1:
			manager.step()
		assert_eq(pending.ticks_left, 1)
		assert_eq(manager.abilities.gauges[0], 0.0)
		manager.slots[index].character = FANTOME
		manager.abilities.gauges[index] = 1.0
		_press_ulti(index)
		assert_signal_emitted_with_parameters(manager.powers, "swap_cancelled", [0, 1, true])
		assert_signal_not_emitted(manager.powers, "kart_swapped")
		assert_null(SwapEffect.pending_on(_race.karts[0]))
		assert_almost_eq(manager.track_distance(0), 52.0, 0.1)
		assert_almost_eq(manager.track_distance(1), 79.0, 0.1)
		after_each()


func test_swap_cancels_when_locked_target_is_airborne_at_resolution() -> void:
	var manager := await _start(3)
	_put(0, 52.0)
	_put(1, 79.0)
	_put(2, 67.0)
	for slot: int in 3:
		_sync_gates(slot)
	manager.abilities.gauges[0] = 1.0
	watch_signals(manager.powers)
	_press_ulti(0)
	var pending := SwapEffect.pending_on(_race.karts[0])
	manager.powers.clear_effects_on_remote_respawn(0)
	assert_same(SwapEffect.pending_on(_race.karts[0]), pending, "warning survives an earlier respawn")
	for i: int in pending.ticks_left - 1:
		manager.step()
	_put(1, 79.0, 0.0, 0, 0.0, 0.0, 4.0)
	manager.step()
	assert_signal_emitted_with_parameters(manager.powers, "swap_cancelled", [0, 1, false])
	assert_signal_not_emitted(manager.powers, "kart_swapped")
	assert_almost_eq(manager.track_distance(0), 52.0, 0.1)
	assert_between(manager.abilities.gauges[0], 0.0, 0.01, "no refund")


func test_laps_gates_and_standings_stay_accurate_around_gates_and_finish_line() -> void:
	var circuit := Lab.CIRCUIT.duplicate() as TrackDef
	circuit.checkpoint_spacing = 14.0
	var manager: RaceManager = await _start(3, circuit)
	var progress := manager.progress
	var gates := manager.checkpoints
	var count := gates.count()
	var line := gates.distances[0]
	# K0 before finish line (end of lap 1), K2 right before line (between K0 and K1), K1 just past line (lap 2 started).
	for i: int in 3:
		progress.gates_passed[i] = count
		progress.highest_gates_passed[i] = count
	progress.gates_passed[1] = count + 1
	progress.highest_gates_passed[1] = count + 1
	_put(0, line - 12.0, -2.5)
	_put(2, line - 4.0, 3.5)
	_put(1, line + 8.0, -2.5)
	assert_eq(progress.laps_done(1), 1)
	assert_eq(progress.laps_done(0), 0)
	assert_eq(progress.places, PackedInt32Array([3, 1, 2]))
	watch_signals(manager)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	_finish_warning()
	# K0 moved ahead across line -> finishes lap 1 cleanly; K1 moved back before line -> keeps lap 1 done,
	# but its gates_passed rolled back so standings place K0 (1st), K2 (2nd), K1 (3rd).
	assert_eq(progress.laps_done(0), 1, "K0 completed lap 1 legitimately")
	assert_eq(progress.laps_done(1), 1, "K1 did not lose its completed lap")
	assert_eq(progress.places[0], 1, "K0 is now 1st")
	assert_eq(progress.places[2], 2, "K2 (between K1 and line) is 2nd")
	assert_eq(progress.places[1], 3, "K1 (moved behind K2) is 3rd")
	assert_signal_emit_count(manager, "lap_completed", 1, "only K0 emitted lap_completed")
	assert_signal_not_emitted(manager, "checkpoint_missed")
	# Now drive K1 forward past the line again: must NOT complete lap 1 a second time or finish early.
	_drivers[1].input.throttle = 1.0
	for _t: int in Simulation.ticks(1.5):
		manager.step()
	assert_eq(progress.laps_done(1), 1, "re-crossing the line does not count an extra lap")
	assert_false(progress.has_finished(1), "not finished on a 2-lap race after 1 lap")
	assert_signal_emit_count(manager, "lap_completed", 1, "still only K0's lap_completed")
	assert_signal_not_emitted(manager, "checkpoint_missed")


func _swap_and_rewind_across_the_line(rewind_first: bool) -> void:
	var circuit := Lab.CIRCUIT.duplicate() as TrackDef
	circuit.checkpoint_spacing = 14.0
	var manager := await _start(3, circuit)
	manager.slots[2].character = preload("res://abilities/personnages/rembobineur.tres")
	manager.abilities.begin(manager)
	var progress := manager.progress
	var gates := manager.checkpoints
	var count := gates.count()
	var line := gates.distances[0]
	var last_gate := gates.distances[count - 1]
	var before_last := line - fposmod(line - last_gate, gates.track_length) - 2.0
	_put(2, 10.0)
	progress.gates_passed[2] = count - 2
	_put(0, before_last - 4.0)
	_put(1, line - 4.0 if rewind_first else before_last)
	progress.gates_passed[0] = count - 1
	progress.gates_passed[1] = count if rewind_first else count - 1
	for _s: int in 10:
		manager.abilities.remember_rewind_states()
		manager.tick += 1
	progress.gates_passed[0] = count - 1 if rewind_first else count
	progress.gates_passed[1] = count + 1
	progress.highest_gates_passed[1] = count + 1
	progress.lap_start_times[1] = 40.0
	progress.last_lap_times[1] = 40.0
	progress.best_lap_times[1] = 40.0
	_put(0, before_last if rewind_first else line - 8.0, -2.5)
	_put(1, line + 8.0, 2.5)
	for i: int in 3:
		progress.race_distances[i] = progress._race_distance(i, manager.track_distance(i))
	progress._rank()
	manager.tick += RewindHistory.DELAY - 9
	watch_signals(manager.powers)
	if rewind_first:
		manager.abilities.gauges[2] = 1.0
		_press_ulti(2)
		assert_eq(progress.driven_gates(1), count)
	manager.abilities.gauges[0] = 1.0
	# Resolve on the next step so these two effects still use the same fixed
	# history samples. The full warning is tested around the line separately.
	manager.powers.fire(0, ESCAMOTEUR.ulti)
	SwapEffect.pending_on(_race.karts[0]).ticks_left = 1
	manager.abilities.gauges[0] = 0.0
	_press_ulti(0)
	assert_signal_emit_count(manager.powers, "kart_swapped", 1)
	if not rewind_first:
		assert_eq(progress.driven_gates(1), count)
		# Rewind kart 0 (now 1st after swapping) back behind kart 1, then rewind kart 1 too.
		manager.abilities.gauges[2] = 1.0
		_press_ulti(2)
		assert_eq(progress.places[1], 1, "kart 1 is 1st again so Rembobinage targets it")
		manager.abilities.gauges[2] = 1.0
		_press_ulti(2)
	assert_signal_emit_count(manager.powers, "kart_teleported", 1 if rewind_first else 2)
	assert_eq(progress.driven_gates(1), count - 1, "both backward moves set the next physical gate")
	assert_eq(progress.next_gate(1), count - 1)
	assert_eq(progress.laps_done(1), 1, "the booked lap survived both jumps")
	# Keep the other kart out of the way as the victim crosses both gates again.
	_put(0, line + 20.0, 3.5)
	watch_signals(manager)
	_drivers[1].input.throttle = 1.0
	for _t: int in Simulation.ticks(3.0):
		manager.step()
	assert_gte(progress.driven_gates(1), count + 1, "drove over the line again")
	assert_eq(progress.laps_done(1), 1)
	assert_eq(progress.lap_start_times[1], 40.0)
	assert_eq(progress.last_lap_times[1], 40.0)
	assert_eq(progress.best_lap_times[1], 40.0)
	assert_false(progress.has_finished(1))
	assert_signal_not_emitted(manager, "lap_completed")
	assert_signal_not_emitted(manager, "checkpoint_missed")


func test_backward_swap_then_rewind_preserves_the_booked_lap() -> void:
	await _swap_and_rewind_across_the_line(false)


func test_rewind_then_backward_swap_preserves_the_booked_lap() -> void:
	await _swap_and_rewind_across_the_line(true)


func test_fork_swap_and_prudent_exclusions() -> void:
	var manager: RaceManager = await _start(3, LIMITS)
	manager.progress = null
	var fork := LIMITS.branches[0]
	# Caster on loop (route 0), K1 on western branch (route 1) ahead of caster, well away from joins.
	_put(0, fork.from + 40.0, 0.0, 0)
	_put(1, fork.from + 80.0, 0.0, 1)
	_put(2, fork.from + 20.0, 0.0, 0)
	manager.abilities.gauges[0] = 1.0
	manager.powers.fire(0, ESCAMOTEUR.ulti)
	_finish_warning()
	assert_eq(manager.track_route(0), 1, "caster moved onto branch 1")
	assert_eq(manager.track_route(1), 0, "target moved onto main loop")
	assert_almost_eq(manager.track_distance(0), fork.from + 80.0, 0.5)
	assert_almost_eq(manager.track_distance(1), fork.from + 40.0, 0.5)
	# Prudent exclusion: if K1 is near a fork join, skip K1 and pick K2 or fallback.
	_put(0, fork.from + 25.0, 0.0, 0)
	_put(1, fork.to - 2.0, 0.0, 1) # within JOIN_MARGIN of fork.to
	_put(2, fork.from + 55.0, 0.0, 0)
	manager.abilities.gauges[0] = 1.0
	manager.powers.fire(0, ESCAMOTEUR.ulti)
	_finish_warning()
	assert_almost_eq(manager.track_distance(1), fork.to - 2.0, 0.5, "kart near join skipped")
	assert_almost_eq(manager.track_distance(0), fork.from + 55.0, 0.5, "swapped with safe K2 instead")
	# Prudent exclusion: airborne caster cannot trigger SwapEffect (gauge preserved).
	_put(0, 26.0, 0.0, 0, 0.0, 0.0, 3.0)
	assert_false(manager.powers.can_fire(0, ESCAMOTEUR.ulti), "airborne caster cannot start")
	# Prudent exclusion: two-way (retrace) segment on limits circuit excludes target.
	var retrace_start := 0.0
	for i: int in LIMITS.segments.size():
		if LIMITS.segments[i].is_retrace():
			retrace_start = _race.track.path.segment_range(i).x + 15.0
			break
	_put(0, retrace_start, 2.0, 0)
	assert_false(manager.powers.can_fire(0, ESCAMOTEUR.ulti), "two-way stretch excluded")


func test_visual_and_hud_messages_for_caster_and_target() -> void:
	var manager: RaceManager = await _start(2)
	manager.progress = null
	var view := TeleportView.new()
	view.race_manager = manager
	_race.world.add_child(view)
	manager.powers.kart_swapped.connect(view.show_swap)
	var hud0 := RaceHud.new()
	hud0.race_manager = manager
	hud0.player_index = 0
	var hud1 := RaceHud.new()
	hud1.race_manager = manager
	hud1.player_index = 1
	add_child_autofree(hud0)
	add_child_autofree(hud1)
	_put(0, 20.0)
	_put(1, 55.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	view._process(0.0)
	assert_eq(view._warnings.size(), 2, "one warning ring on each kart")
	_finish_warning()
	view._process(0.0)
	assert_true(view._warnings.is_empty())
	assert_eq(view.get_child_count(), 7, "arrival pulses plus the hidden warning rings awaiting deletion")
	assert_string_contains(hud0._message.text, "Échange avec K1")
	assert_string_contains(hud1._message.text, "Échangé par K0")

	manager.powers.fire(1, ESCAMOTEUR.ulti)
	manager.powers.fire(0, FANTOME.ulti)
	assert_string_contains(hud0._message.text, "Échange annulé par le Fantôme")
	assert_string_contains(hud1._message.text, "Échange annulé par le Fantôme")


func test_bots_use_swap_when_a_kart_is_in_reach_ahead() -> void:
	var manager: RaceManager = await _start(2, Lab.CIRCUIT, Lab.MEDIUM)
	var bot := manager.slots[0].input_source as BotInputSource
	_put(0, 46.0, 0.0, 0, 0.0)
	_put(1, 95.0, 0.0, 0, 0.0)
	_sync_gates(0)
	_sync_gates(1)
	bot.begin(manager, 0)
	manager.abilities.gauges[0] = 1.0
	var swaps: Array = []
	manager.powers.kart_swapped.connect(func(c: int, t: int, _cf: Transform3D, _tf: Transform3D, _col: Color) -> void:
		swaps.append([c, t]))
	for _t: int in Simulation.ticks(3.2):
		manager.step()
	assert_eq(swaps, [[0, 1]], "bot triggered swap when target in reach ahead")


func test_swap_bot_waits_even_at_timeout_if_target_ghost_is_ready() -> void:
	var manager := await _start(2, Lab.CIRCUIT, Lab.MEDIUM)
	_put(0, 52.0)
	_put(1, 79.0)
	_sync_gates(0)
	_sync_gates(1)
	var bot := manager.slots[0].input_source as BotInputSource
	bot.begin(manager, 0)
	manager.slots[1].character = FANTOME
	manager.abilities.gauges.fill(1.0)
	assert_false(manager.powers.can_fire(0, ESCAMOTEUR.ulti), "also checked when a queued press arrives")
	var tick := manager.tick + Simulation.ticks(20.0)
	bot._ulti_armed = true
	bot._ulti_armed_tick = manager.tick
	bot._ulti_go_tick = manager.tick
	assert_false(bot._use_ulti(tick))
	manager.abilities.gauges[1] = 0.99
	assert_true(bot._use_ulti(tick))


func test_ghost_bot_counters_after_its_reaction_delay() -> void:
	var manager := await _start(2)
	_put(0, 52.0)
	_put(1, 79.0)
	_sync_gates(0)
	_sync_gates(1)
	var bot := BotInputSource.new(Lab.MEDIUM)
	manager.slots[1].input_source = bot
	manager.slots[1].kind = PlayerSlot.Kind.BOT
	manager.slots[1].character = FANTOME
	bot.begin(manager, 1)
	manager.abilities.gauges[1] = 1.0
	watch_signals(manager.powers)
	manager.powers.fire(0, ESCAMOTEUR.ulti)
	for i: int in Simulation.ticks(Lab.MEDIUM.reaction_time):
		manager.step()
	assert_signal_not_emitted(manager.powers, "swap_cancelled")
	manager.step()
	assert_signal_emitted_with_parameters(manager.powers, "swap_cancelled", [0, 1, true])
	assert_not_null(InvisibilityEffect.on_kart(_race.karts[1]))
	assert_signal_not_emitted(manager.powers, "kart_swapped")


func _record_race(replay_inputs: Array = []) -> Dictionary:
	var characters: Array[CharacterDef] = [FONCEUR, GARDIEN, SEMEUR, ESCAMOTEUR]
	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in 8:
		if not replay_inputs.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay_inputs[i])
			slots[i] = PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames))
		slots[i].character = characters[i % characters.size()]
	var race := Lab.build(self, slots, 19, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.start_race(2)
	var swaps: Array = []
	manager.powers.kart_swapped.connect(func(c: int, t: int, _cf: Transform3D, _tf: Transform3D, _col: Color) -> void:
		swaps.append([manager.tick, c, t]))
	var inputs: Array = [[], [], [], [], [], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var limit := manager.go_tick + Simulation.ticks(120.0)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < limit:
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.highest_gates_passed,
			manager.progress.race_distances, manager.abilities.gauges]
		for i: int in 8:
			(inputs[i] as Array).append(manager.get_input(i).copy())
			data.append(race.karts[i].state.to_array())
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "swaps": swaps, "finished": finished}


func test_full_race_with_swap_is_deterministic_and_replays_identically() -> void:
	var first: Dictionary = await _record_race()
	var swaps: Array = first["swaps"]
	gut.p("Échanges en course : %s" % [swaps])
	assert_true(first["finished"])
	assert_gt(swaps.size(), 0, "at least one swap happened in race")
	var again: Dictionary = await _record_race()
	var replay: Dictionary = await _record_race(first["inputs"])
	assert_true(again["finished"])
	assert_true(replay["finished"])
	assert_eq(again["swaps"], swaps, "same swaps with same seed")
	assert_eq(replay["swaps"], swaps, "same swaps on replay")
	assert_eq(again["hash"], first["hash"], "identical race with same seed")
	assert_eq(replay["hash"], first["hash"], "identical race when replayed")
