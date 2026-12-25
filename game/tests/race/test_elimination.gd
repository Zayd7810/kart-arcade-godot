extends GutTest
## Simulation, rules, determinism and replay tests for Elimination mode:
## - eliminates last-placed kart every 30 s with 5 s warning;
## - eliminated kart has no contacts, items, boxes, ultis, or targeting;
## - race ends when 1 kart remains, ranked winner then reverse elimination order;
## - full 8-bot race finishes, matches same seed, and replays identically.

const Lab := preload("res://tests/support/race_lab.gd")
const CHARACTERS: Array[CharacterDef] = [
	preload("res://abilities/personnages/fonceur.tres"),
	preload("res://abilities/personnages/gardien.tres"),
	preload("res://abilities/personnages/semeur.tres"),
	preload("res://abilities/personnages/noctambule.tres"),
	preload("res://abilities/personnages/artificier.tres"),
	preload("res://abilities/personnages/rembobineur.tres"),
	preload("res://abilities/personnages/fetard.tres"),
	preload("res://abilities/personnages/comete.tres"),
]
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const TEST_DIR := "user://test_elimination_replay"

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	var da := DirAccess.open(TEST_DIR)
	if da != null:
		da.list_dir_begin()
		while true:
			var entry := da.get_next()
			if entry.is_empty():
				break
			if not da.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR.path_join(entry)))
		da.list_dir_end()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))


func test_eliminates_last_every_30s_with_5s_warning_and_reverse_order() -> void:
	var slots := Lab.bots(4, Lab.MEDIUM)
	_race = Lab.build(self, slots, 7, Lab.ITEMS, Lab.CIRCUIT)
	var manager := _race.manager
	manager.elimination_enabled = true
	await wait_physics_frames(2)

	var eliminated_events: Array[Vector2i] = []
	manager.kart_eliminated.connect(func(slot: int, place: int) -> void:
		eliminated_events.append(Vector2i(slot, place))
	)

	manager.start_race(1)
	var elim := manager.elimination
	assert_not_null(elim)
	assert_eq(elim.interval_ticks, Simulation.ticks(30.0))
	assert_eq(elim.warning_ticks, Simulation.ticks(5.0))
	assert_eq(elim.next_elimination_tick, manager.go_tick + Simulation.ticks(30.0))
	assert_eq(elim.alive_count(), 4)

	# Step until 1 tick before the 5 s warning window.
	var warn_start := manager.go_tick + Simulation.ticks(25.0)
	while manager.tick < warn_start - 1:
		manager.step()
	assert_false(elim.is_warning(manager.tick), "no warning before final 5 s")

	manager.step()
	assert_eq(manager.tick, warn_start)
	assert_true(elim.is_warning(manager.tick), "5 s warning active 25 s after go")

	# Step to 1 tick before first elimination at 30 s.
	var first_elim_tick := manager.go_tick + Simulation.ticks(30.0)
	while manager.tick < first_elim_tick - 1:
		manager.step()
	assert_eq(elim.alive_count(), 4)
	var expected_first_out := manager.progress.standings[3]
	assert_eq(elim.last_alive(manager.progress), expected_first_out)

	manager.step()
	assert_eq(manager.tick, first_elim_tick)
	assert_eq(elim.alive_count(), 3, "last kart eliminated at exact 30 s")
	assert_true(elim.is_eliminated(expected_first_out))
	assert_eq(eliminated_events, [Vector2i(expected_first_out, 4)])
	assert_eq(manager.progress.standings[3], expected_first_out)
	assert_almost_eq(elim.elimination_times[expected_first_out], 30.0, 0.001)
	assert_eq(elim.next_elimination_tick, first_elim_tick + Simulation.ticks(30.0))

	# Second elimination at 60 s, third at 90 s finishes the 4-kart race.
	var second_elim_tick := first_elim_tick + Simulation.ticks(30.0)
	while manager.tick < second_elim_tick:
		manager.step()
	assert_eq(elim.alive_count(), 2)
	var expected_second_out := elim.elimination_order[1]
	assert_almost_eq(elim.elimination_times[expected_second_out], 60.0, 0.001)

	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < second_elim_tick + Simulation.ticks(35.0):
		manager.step()
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "race ends when 1 kart remains")
	assert_eq(elim.alive_count(), 1)
	assert_eq(elim.elimination_order.size(), 3)
	assert_gt(elim.winner_index, -1)
	assert_false(elim.is_eliminated(elim.winner_index))

	var expected_standings := PackedInt32Array([
		elim.winner_index,
		elim.elimination_order[2],
		elim.elimination_order[1],
		elim.elimination_order[0],
	])
	assert_eq(manager.progress.standings, expected_standings,
			"final standings list winner then eliminated karts in reverse elimination order")


func test_eliminated_kart_loses_contacts_items_boxes_ultis_and_targeting() -> void:
	var slots: Array[PlayerSlot] = [
		PlayerSlot.new(0, PlayerSlot.Kind.LOCAL_HUMAN, InputSource.new(), 1, "Vivant"),
		PlayerSlot.new(1, PlayerSlot.Kind.LOCAL_HUMAN, InputSource.new(), 2, "Cible"),
		PlayerSlot.new(2, PlayerSlot.Kind.LOCAL_HUMAN, InputSource.new(), 3, "Éliminé"),
	]
	for slot: PlayerSlot in slots:
		slot.character = CHARACTERS[0]
	var rules := Lab.ITEMS.duplicate() as ItemRules
	rules.gauge = GaugeRules.new()
	rules.gauge.per_second = 0.25
	_race = Lab.build(self, slots, 11, rules, Lab.CIRCUIT)
	var manager := _race.manager
	manager.elimination_enabled = true
	manager.elimination_interval_ticks = Simulation.ticks(2.0)
	await wait_physics_frames(2)

	manager.start_race(1)
	# Drive slot 0 and 1 ahead of slot 2 during the first 2 s so slot 2 is eliminated first.
	var src0 := InputSource.new()
	var src1 := InputSource.new()
	slots[0].input_source = src0
	slots[1].input_source = src1
	var drive_ticks := Simulation.ticks(5.5)
	for _i: int in drive_ticks:
		if manager.tick >= manager.go_tick:
			# Give slot 2 a held item before elimination to ensure it is discarded.
			if manager.tick == manager.go_tick + 10:
				manager.items.held[2] = ROCKET
				manager.items.uses_left[2] = 1
				manager.items.ready_ticks[2] = manager.tick
		manager.step()
		# Keep slot 0 and 1 accelerating via direct slot replacement before poll.
		if manager.tick >= manager.go_tick and not manager.is_eliminated(2):
			manager.karts[0].add_boost(2)
			manager.karts[1].add_boost(2)
	assert_true(manager.is_eliminated(2), "slot 2 is eliminated")
	assert_null(manager.items.held[2], "eliminated kart's held item is discarded")
	assert_eq(manager.abilities.gauges[2], 0.0, "eliminated kart's ulti gauge is cleared")
	assert_false(manager.powers.can_fire(2, ROCKET), "eliminated kart cannot fire")

	# Eliminated kart is excluded from all RacePowers.targets() queries.
	var targets_others := manager.powers.targets(0, RacePowers.Target.OTHERS)
	assert_false(targets_others.has(2), "OTHERS excludes eliminated kart")
	assert_true(targets_others.has(1))
	assert_false(manager.powers.targets(1, RacePowers.Target.LEADER).has(2))

	# Place alive kart 0 overlapping eliminated kart 2 and right on top of an item box.
	var elim_xform := manager.karts[2].state.transform
	var frozen_origin := elim_xform.origin
	var state0 := manager.karts[0].capture_state()
	state0.transform = elim_xform
	state0.velocity = -elim_xform.basis.z * 12.0
	manager.karts[0].restore_state(state0)

	# Put an item box directly at eliminated kart 2's origin: alive kart has item,
	# eliminated kart has none, yet eliminated kart must NOT take the box!
	manager.items.held[0] = ROCKET
	manager.items.uses_left[0] = 1
	manager.items.box_positions = PackedVector3Array([frozen_origin])
	manager.items.box_colours = PackedInt32Array([-1])
	manager.items.box_back_ticks = PackedInt32Array([0])

	# Fire a seeker from slot 1 behind eliminated kart 2: must not lock or hit kart 2.
	var state1 := manager.karts[1].capture_state()
	state1.transform = Transform3D(elim_xform.basis, frozen_origin + elim_xform.basis.z * 8.0)
	manager.karts[1].restore_state(state1)
	manager.items.held[1] = SEEKER
	manager.items.uses_left[1] = 1
	manager.items.ready_ticks[1] = manager.tick
	manager.items.use_item(1, false)

	var gauge_before := manager.abilities.gauges[2]
	var progress_before := manager.progress.race_distances[2]
	for _i: int in 15:
		manager.step()

	assert_eq(manager.contacts, 0, "no kart-to-kart contact with eliminated kart")
	assert_null(manager.items.held[2], "eliminated kart never picks up item boxes")
	assert_true(manager.items.is_box_there(0), "item box untouched by eliminated kart")
	assert_eq(manager.abilities.gauges[2], gauge_before, "eliminated kart ulti gauge never refills")
	assert_eq(manager.karts[2].state.transform.origin, frozen_origin, "eliminated kart stays frozen")
	assert_eq(manager.progress.race_distances[2], progress_before, "eliminated kart progress stops updating")
	assert_false(manager.karts[2].is_spinning(), "eliminated kart is not hit by hazards")


func test_full_8_bot_elimination_race_determinism_and_replay() -> void:
	var rules := Lab.ITEMS.duplicate() as ItemRules
	var fast_gauge := GaugeRules.new()
	fast_gauge.per_second = 0.03
	rules.gauge = fast_gauge

	var slots_a := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots_a.size():
		slots_a[i].character = CHARACTERS[i % CHARACTERS.size()]
	_race = Lab.build(self, slots_a, 29, rules, Lab.CIRCUIT)
	var manager_a := _race.manager
	manager_a.elimination_enabled = true
	manager_a.slipstream_enabled = true
	await wait_physics_frames(2)

	manager_a.start_race(1)
	var recorder := ReplayRecorder.new()
	recorder.begin(manager_a, [], RaceReplay.ITEMS_PRESET_PATH)
	# 7 eliminations * 30 s + 3 s countdown = 213 s.
	var done := _race.run(220.0)
	assert_true(done, "8-bot elimination race finishes completely")
	assert_eq(manager_a.phase, RaceManager.Phase.FINISHED)
	assert_eq(manager_a.elimination.elimination_order.size(), 7)
	assert_eq(manager_a.elimination.alive_count(), 1)
	assert_eq(manager_a.progress.standings[0], manager_a.elimination.winner_index)
	for k: int in 7:
		assert_eq(manager_a.progress.standings[1 + k], manager_a.elimination.elimination_order[6 - k])

	var hash_a := RaceReplay.state_fingerprint(manager_a)
	var standings_a := manager_a.progress.standings.duplicate()
	var order_a := manager_a.elimination.elimination_order.duplicate()
	var times_a := manager_a.elimination.elimination_times.duplicate()

	var replay := recorder.build_replay()
	assert_true(replay.elimination_enabled)
	var path := TEST_DIR.path_join("elim_bots.json")
	assert_eq(replay.save_file(path), OK)

	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	# Same seed must produce the exact same race.
	var slots_b := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots_b.size():
		slots_b[i].character = CHARACTERS[i % CHARACTERS.size()]
	_race = Lab.build(self, slots_b, 29, rules, Lab.CIRCUIT)
	var manager_b := _race.manager
	manager_b.elimination_enabled = true
	manager_b.slipstream_enabled = true
	await wait_physics_frames(2)
	manager_b.start_race(1)
	assert_true(_race.run(220.0))
	assert_eq(RaceReplay.state_fingerprint(manager_b), hash_a, "same seed yields identical elimination hash")
	assert_eq(manager_b.progress.standings, standings_a)
	assert_eq(manager_b.elimination.elimination_order, order_a)
	assert_eq(manager_b.elimination.elimination_times, times_a)

	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	# Loaded replay must reproduce the race identically.
	var loaded := RaceReplay.load_file(path)
	assert_true(loaded.ok, loaded.error)
	var back := loaded.replay
	assert_true(back.elimination_enabled)
	var replay_slots := back.build_slots()
	_race = Lab.build(self, replay_slots, back.race_seed, back.build_item_rules(), back.track_def())
	await wait_physics_frames(2)
	var r_manager := _race.manager
	r_manager.slipstream_enabled = back.slipstream_enabled
	r_manager.elimination_enabled = back.elimination_enabled
	r_manager.elimination_interval_ticks = back.elimination_interval_ticks
	r_manager.tick = back.start_tick
	r_manager.start_race(back.laps, back.race_seed)
	while r_manager.tick < back.end_tick:
		r_manager.step()
	var check := back.verify(r_manager)
	assert_true(bool(check["standings_match"]), "replay standings match")
	assert_true(bool(check["hash_match"]), "replay fingerprint matches")
	assert_true(bool(check["identical"]), "elimination replay is identical")
