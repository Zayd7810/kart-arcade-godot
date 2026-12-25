extends GutTest
## Bot kart types (default Équilibré + optional deterministic deal on KART_STREAM):
## untouched reference races, clean completion with mixed types, and bit-for-bit
## determinism and replay fidelity.

const Lab := preload("res://tests/support/race_lab.gd")
const EQUILIBRE: KartStats = preload("res://kart/stats/equilibre.tres")
const VITESSE: KartStats = preload("res://kart/stats/vitesse.tres")
const ACCELERATION: KartStats = preload("res://kart/stats/acceleration.tres")
const MANIABILITE: KartStats = preload("res://kart/stats/maniabilite.tres")
const ALL_TYPES: Array[KartStats] = [EQUILIBRE, VITESSE, ACCELERATION, MANIABILITE]

const KARTS: int = 8

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _build_race(race_seed: int, types: Array[KartStats] = [],
		replay: Dictionary = {}, rules: ItemRules = Lab.ITEMS) -> RaceManager:
	_race = Lab.Race.new()
	_race.world = Node3D.new()
	add_child(_race.world)
	_race.track = Track.new()
	_race.track.definition = Lab.CIRCUIT
	_race.world.add_child(_race.track)
	if _race.track.path == null:
		_race.track.build()

	var slots: Array[PlayerSlot] = []
	var recorded_inputs: Array = replay.get("inputs", [])
	var recorded_decks: Array = replay.get("decks", [])
	var recorded_karts: Array = replay.get("karts", [])
	for i: int in KARTS:
		var slot: PlayerSlot
		if recorded_inputs.is_empty():
			slot = PlayerSlot.bot(i, Lab.MEDIUM)
		else:
			var frames: Array[KartInput] = []
			frames.assign(recorded_inputs[i])
			slot = PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames), 0, "Bot %d" % (i + 1))
			slot.deck = recorded_decks[i]
			slot.kart_stats = recorded_karts[i]
		slots.append(slot)

	for i: int in KARTS:
		var kart := Kart.new()
		kart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_race.world.add_child(kart)
		_race.karts.append(kart)

	_race.manager = RaceManager.new()
	_race.manager.items.rules = rules
	if rules != null and recorded_inputs.is_empty():
		_race.manager.bot_decks = rules.decks
	if recorded_inputs.is_empty():
		_race.manager.bot_kart_types = types
	_race.world.add_child(_race.manager)
	_race.manager.setup(race_seed, slots)
	_race.manager.set_karts(_race.karts)
	_race.manager.set_track(_race.track)
	await wait_physics_frames(2)
	return _race.manager


func _record(race_seed: int, types: Array[KartStats], replay: Dictionary = {}) -> Dictionary:
	var manager: RaceManager = await _build_race(race_seed, types, replay)
	manager.start_race(1)
	var decks: Array = []
	var dealt_karts: Array = []
	for slot: PlayerSlot in manager.slots:
		decks.append(slot.deck)
		dealt_karts.append(slot.kart_stats)
	var states: Array = []
	var inputs: Array = []
	for i: int in KARTS:
		inputs.append([])
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(90.0):
		manager.step()
		var tick_states: Array = []
		for i: int in KARTS:
			tick_states.append(_race.karts[i].capture_state().to_array())
			(inputs[i] as Array).append(manager.get_input(i).copy())
		states.append(tick_states)
	var times := manager.progress.finish_times.duplicate()
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"states": states, "inputs": inputs, "times": times, "decks": decks,
			"karts": dealt_karts, "finished": finished}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_bots_default_to_equilibre_and_dealing_uses_its_own_stream() -> void:
	var plain: RaceManager = await _build_race(21)
	plain.start_race(1)
	var plain_decks: Array[ItemDeck] = []
	for i: int in KARTS:
		assert_null(plain.slots[i].kart_stats, "no bot deal active by default")
		assert_same(_race.karts[i].stats, Kart.DEFAULT_STATS, "bots default to Équilibré")
		plain_decks.append(plain.slots[i].deck)
	var plain_unit := plain.roll_unit()
	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	var dealt_manager: RaceManager = await _build_race(21, ALL_TYPES)
	dealt_manager.start_race(1)
	var dealt_unit := dealt_manager.roll_unit()
	assert_eq(dealt_unit, plain_unit, "kart deal does not advance shared race RNG")
	var counts: Dictionary[String, int] = {}
	for i: int in KARTS:
		assert_same(dealt_manager.slots[i].deck, plain_decks[i], "kart deal leaves DECK_STREAM untouched")
		var stats := dealt_manager.slots[i].kart_stats
		assert_has(ALL_TYPES, stats)
		assert_same(_race.karts[i].stats, stats)
		counts[stats.display_name] = counts.get(stats.display_name, 0) + 1
	for stats: KartStats in ALL_TYPES:
		assert_eq(counts.get(stats.display_name, 0), 2, "%s dealt twice among 8 bots" % stats.display_name)


func test_mixed_kart_types_bot_race_finishes_deterministically_and_replays_identically() -> void:
	var first: Dictionary = await _record(23, ALL_TYPES)
	assert_true(bool(first["finished"]), "all 8 bots of all 4 kart types finished")
	var times: Array = first["times"]
	for i: int in KARTS:
		assert_gt(float(times[i]), 10.0, "bot %d posted a finish time" % i)
	var second: Dictionary = await _record(23, ALL_TYPES)
	assert_eq(_first_difference(first["states"], second["states"]), -1,
			"same seed gives identical states tick for tick")
	assert_eq(second["karts"], first["karts"], "same kart deal")
	assert_eq(second["times"], first["times"])

	var replay: Dictionary = await _record(23, ALL_TYPES, first)
	assert_eq(_first_difference(first["states"], replay["states"]), -1,
			"replay with per-slot kart_stats gives identical states")
	assert_eq(replay["times"], first["times"])
