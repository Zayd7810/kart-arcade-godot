extends SceneTree
## godot --headless --path game --script res://tools/mesure_cle.gd -- [moyen] [objets] [volcan] [graines…]

var key_sector := Vector2(122.0, 205.0)
const PORTAL_APPROACH: float = 16.5
const PORTAL_EXIT: float = 26.0

class Attempt:
	var slot: int
	var lap: int
	var place: int
	var used: bool = false


class Tally:
	var pickups: int = 0
	var pickup_gain: int = 0
	var uses: int = 0
	var use_gain: int = 0
	var passes: int = 0
	var leading_at_line: int = 0
	var users_leading_at_line: int = 0

	func record(attempt: Attempt, place: int) -> void:
		pickups += 1
		pickup_gain += attempt.place - place
		leading_at_line += int(place == 1)
		if attempt.used:
			uses += 1
			use_gain += attempt.place - place
			users_leading_at_line += int(place == 1)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seeds: Array[int] = []
	var skill := RaceFingerprint.HARD
	var rules: ItemRules
	var circuit: TrackDef = RaceFingerprint.CIRCUIT
	var args := OS.get_cmdline_user_args()
	for arg: String in args:
		if arg == "moyen":
			skill = RaceFingerprint.MEDIUM
		elif arg == "objets":
			rules = RaceFingerprint.ITEMS
		elif arg == "volcan":
			circuit = load("res://tracks/circuit_volcan.tres") as TrackDef
			# The key stands on the longer way of a fork: time the whole fork.
			key_sector = Vector2(circuit.branches[0].from - 10.0, circuit.branches[0].to + 10.0)
		elif arg.is_valid_int():
			seeds.append(int(arg))
		else:
			push_error("Option inconnue : %s" % arg)
			quit(1)
			return
	if seeds.is_empty():
		seeds.assign([1, 2, 3, 4, 5, 6])
	var shortcut_times: Array[float] = []
	var road_times: Array[float] = []
	var detours: Array[float] = []
	var straight: Array[float] = []
	var tally := Tally.new()
	var winners_who_took_key := 0
	var winners_who_used_portal := 0
	for seed_value: int in seeds:
		var slots := RaceFingerprint.bot_slots(8, skill)
		var race := RaceFingerprint.build_race(root, slots, seed_value, rules, circuit)
		var manager := race.manager
		manager.key_enabled = true
		if rules != null:
			manager.bot_decks = rules.decks
		var attempts: Array[Attempt] = []
		var used_slots: Array[int] = []
		var carrying := [-1]
		var passes_on_lap: Dictionary[Vector2i, bool] = {}
		var pickups_on_lap: Dictionary[Vector2i, bool] = {}
		var starts: Dictionary[Vector3i, int] = {}
		var prior_passes := tally.passes
		manager.race_key.taken.connect(func(slot: int) -> void:
			var attempt := Attempt.new()
			attempt.slot = slot
			attempt.lap = manager.progress.current_lap(slot)
			attempt.place = manager.progress.places[slot]
			carrying[0] = attempts.size()
			attempts.append(attempt)
			pickups_on_lap[Vector2i(slot, attempt.lap)] = true
		)
		manager.race_key.used.connect(func(slot: int) -> void:
			attempts[carrying[0]].used = true
			used_slots.append(slot)
		)
		manager.race_key.passed.connect(func(slot: int) -> void:
			tally.passes += 1
			passes_on_lap[Vector2i(slot, manager.progress.current_lap(slot))] = true
		)
		manager.lap_completed.connect(func(slot: int, lap: int) -> void:
			for attempt: Attempt in attempts:
				if attempt.slot == slot and attempt.lap == lap:
					var place := manager.progress.places[slot]
					tally.record(attempt, place)
					print("  Tour %d, bot %d : %d → %d (%s)" % [lap, slot + 1,
							attempt.place, place, "portail" if attempt.used else "sans portail"])
		)
		await physics_frame
		await physics_frame
		manager.start_race()
		var layout := race.track.definition
		var length := race.track.path.total_length
		var start_line := layout.start_distance
		var portal_start := layout.shortcut_from - PORTAL_APPROACH
		var portal_end := layout.shortcut_to + PORTAL_EXIT
		var limit := manager.go_tick + Simulation.ticks(150.0)
		while manager.phase != RaceManager.Phase.FINISHED and manager.tick < limit:
			var before := manager.progress.race_distances.duplicate()
			manager.step()
			for i: int in slots.size():
				var lap := manager.progress.current_lap(i)
				if lap <= 0 or manager.progress.has_finished(i):
					continue
				var previous := before[i] - (lap - 1) * length + start_line
				var current := manager.progress.race_distances[i] - (lap - 1) * length + start_line
				var key := Vector2i(i, lap)
				_sample(previous, current, key_sector.x, key_sector.y, manager.tick,
						Vector3i(i, lap, 0), starts, detours if pickups_on_lap.has(key) else straight)
				_sample(previous, current, portal_start, portal_end, manager.tick,
						Vector3i(i, lap, 1), starts, shortcut_times if passes_on_lap.has(key) else road_times)
		if not manager.progress.all_finished():
			push_error("Graine %d : course incomplète." % seed_value)
			race.dispose()
			quit(1)
			return
		var winner := manager.progress.finish_order[0]
		var winner_took := attempts.any(func(attempt: Attempt) -> bool: return attempt.slot == winner)
		var winner_used := used_slots.has(winner)
		winners_who_took_key += int(winner_took)
		winners_who_used_portal += int(winner_used)
		print("Graine %d : %d prises, %d usages, %d passages, vainqueur avec clé : %s (%s)" % [
				seed_value, attempts.size(), used_slots.size(), tally.passes - prior_passes,
				"oui" if winner_took else "non", "portail utilisé" if winner_used else "portail non utilisé"])
		race.dispose()
		await physics_frame
	print("Total : %d prises, %.2f places gagnées en moyenne, %d en tête à la ligne." % [
			tally.pickups, float(tally.pickup_gain) / maxi(1, tally.pickups), tally.leading_at_line])
	print("Avec portail : %d usages, %.2f places gagnées, %d en tête à la ligne, %d suiveurs." % [
			tally.uses, float(tally.use_gain) / maxi(1, tally.uses), tally.users_leading_at_line,
			tally.passes - tally.uses])
	print("Sur %d courses, %d vainqueurs ont porté la clé et %d ont ouvert le portail." % [
			seeds.size(), winners_who_took_key, winners_who_used_portal])
	print("Temps du secteur du portail : %.2f s par le portail (%d), %.2f s par la route (%d)." % [
			_mean(shortcut_times), shortcut_times.size(), _mean(road_times), road_times.size()])
	print("Temps du secteur de la clé : %.2f s avec prise (%d), %.2f s sans prise (%d)." % [
			_mean(detours), detours.size(), _mean(straight), straight.size()])
	quit(0)


static func _sample(before: float, after: float, from: float, to: float, tick: int,
		key: Vector3i, starts: Dictionary[Vector3i, int], times: Array[float]) -> void:
	if before < from and after >= from:
		starts[key] = tick
	if before < to and after >= to and starts.has(key):
		times.append((tick - starts[key]) * Simulation.DT)
		starts.erase(key)


static func _mean(times: Array[float]) -> float:
	var sum := 0.0
	for time: float in times:
		sum += time
	return sum / maxi(1, times.size())
