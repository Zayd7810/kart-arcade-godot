extends SceneTree
## Run from the project with --headless --script res://tools/mesure_bots.gd
## Use -- chrono for three fixed-length measurements per circuit.

const SEEDS: Array[int] = [1, 4, 5]
const SKILLS: Array[BotSkill] = [RaceFingerprint.EASY, RaceFingerprint.MEDIUM, RaceFingerprint.HARD]
const CIRCUITS: Array[TrackDef] = [RaceFingerprint.CIRCUIT, RaceFingerprint.LIMITS]
const KARTS: int = 8
const STUCK_WINDOW: int = 240
const EDGE_SAMPLE: int = 6


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var chrono := "chrono" in OS.get_cmdline_user_args()
	if chrono:
		print("circuit,essai,simulation_ms_tick," + RaceStepTiming.COLUMNS)
		for circuit: TrackDef in CIRCUITS:
			for attempt: int in 3:
				await _measure(circuit, attempt + 1)
	else:
		print("circuit,niveau,graine,tours,moyenne_s,arrives,sorties,blocages,remises,portes_manquees,place_joueur")
		for circuit: TrackDef in CIRCUITS:
			for skill: BotSkill in SKILLS:
				for race_seed: int in SEEDS:
					await _evaluate(circuit, skill, race_seed)
			for race_seed: int in SEEDS:
				await _evaluate(circuit, RaceFingerprint.MEDIUM, race_seed, true)
	quit()


func _build(circuit: TrackDef, slots: Array[PlayerSlot], race_seed: int) -> RaceFingerprint.RaceInstance:
	var rules := RaceFingerprint.ITEMS
	var race := RaceFingerprint.build_race(root, slots, race_seed, rules, circuit)
	race.manager.bot_decks = rules.decks
	race.manager.key_enabled = false
	await physics_frame
	await physics_frame
	race.manager.start_race()
	return race


func _measure(circuit: TrackDef, attempt: int) -> void:
	var race := await _build(circuit, RaceFingerprint.bot_slots(KARTS, RaceFingerprint.MEDIUM), 4)
	var manager := race.manager
	while manager.tick < manager.go_tick + 180:
		manager.step()
	manager.step_timing = RaceStepTiming.new()
	var parts := PackedInt64Array()
	parts.resize(RaceStepTiming.Part.COUNT)
	var elapsed := 0
	const TICKS: int = 4800
	for tick: int in TICKS:
		manager.step()
		elapsed += manager.last_step_cost_usec
		for part: int in parts.size():
			parts[part] += manager.step_timing.usec[part]
	var row := PackedStringArray([circuit.display_name, str(attempt), "%.4f" % (elapsed / (1000.0 * TICKS))])
	for part: int in parts.size():
		row.append("%.4f" % (parts[part] / (1000.0 * TICKS)))
	print(",".join(row))
	race.dispose()
	await physics_frame


func _evaluate(circuit: TrackDef, skill: BotSkill, race_seed: int, mixed: bool = false) -> void:
	var slots := RaceFingerprint.bot_slots(KARTS, skill)
	if mixed:
		slots[0] = PlayerSlot.local_human(0, 1, BotInputSource.new(skill))
		for slot: int in range(1, KARTS):
			slots[slot] = PlayerSlot.bot(slot, SKILLS[(slot + race_seed) % SKILLS.size()])
	var race := await _build(circuit, slots, race_seed)
	var manager := race.manager
	var progress := manager.progress
	var laps: Array[float] = []
	var resets: Array[int] = [0]
	var missed: Array[int] = [0]
	manager.lap_completed.connect(func(slot: int, _lap: int) -> void: laps.append(progress.last_lap_times[slot]))
	manager.kart_respawned.connect(func(_slot: int) -> void: resets[0] += 1)
	manager.checkpoint_missed.connect(func(_slot: int) -> void: missed[0] += 1)
	var marks := progress.race_distances.duplicate()
	var outside := PackedByteArray()
	outside.resize(KARTS)
	var stalls := 0
	var exits := 0
	var limit := manager.go_tick + Simulation.ticks(150.0 * progress.laps)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < limit:
		manager.step()
		var since_start := manager.tick - manager.go_tick
		if since_start <= 0 or since_start % EDGE_SAMPLE != 0:
			continue
		for slot: int in KARTS:
			if progress.has_finished(slot):
				continue
			if since_start % STUCK_WINDOW == 0:
				stalls += int(progress.race_distances[slot] - marks[slot] < 20.0)
				marks[slot] = progress.race_distances[slot]
			var frame := race.track.path.frame_at(manager.track_distance(slot), manager.track_route(slot))
			var lateral := (race.karts[slot].state.transform.origin - frame.origin).dot(frame.basis.x)
			var off_road := absf(lateral) > circuit.road_width * 0.5 + 1.0
			exits += int(off_road and outside[slot] == 0)
			outside[slot] = int(off_road)
	var sum := 0.0
	for lap: float in laps:
		sum += lap
	print("%s,%s,%d,%d,%.4f,%d,%d,%d,%d,%d,%s" % [circuit.display_name,
		"Mixte" if mixed else skill.display_name, race_seed, laps.size(), sum / maxf(laps.size(), 1),
		progress.finish_order.size(), exits, stalls, resets[0], missed[0], str(progress.places[0]) if mixed else ""])
	race.dispose()
	await physics_frame
