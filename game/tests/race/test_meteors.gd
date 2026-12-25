extends GutTest
## Meteor Shower ulti ("Pluie de météores", docs §5.3): Comète's ulti places
## deterministic warning circles ahead on the road; after fall_time, a meteor
## strikes each circle and explodes through RacePowers.strike(), hitting karts
## inside at impact, stopped by shield/untouchable, filling the launcher's
## gauge. Bots fire when multiple karts are ahead and dodge incoming circles.

const Lab := preload("res://tests/support/race_lab.gd")
const COMETE: CharacterDef = preload("res://abilities/personnages/comete.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const METEORES: PowerDef = preload("res://abilities/ultis/meteores.tres")


class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


class Standings:
	extends RaceProgress
	var done: Array[int] = []

	func has_finished(index: int) -> bool:
		return done.has(index)

	func update(_tick: int, _from: PackedVector3Array, _to: PackedVector3Array,
			_along: PackedFloat64Array, _driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
		return PackedInt32Array()


var _race: Lab.Race
var _drivers: Array[Driver] = []
var _gauge: GaugeRules = RaceAbilities.DEFAULT_RULES


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


func _meteor_race(characters: Array[CharacterDef], slots: Array[PlayerSlot] = [],
		race_seed: int = 5) -> RaceManager:
	if slots.is_empty():
		for i: int in characters.size():
			var driver := Driver.new()
			_drivers.append(driver)
			var slot := PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver)
			slot.character = characters[i]
			slots.append(slot)
	_race = Lab.build(self, slots, race_seed, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	var standings := Standings.new(manager.checkpoints, 3, slots.size(), 0)
	for i: int in slots.size():
		standings.places[i] = i + 1
		standings.gates_passed[i] = 1
	manager.progress = standings
	manager.phase = RaceManager.Phase.RACING
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.abilities.begin(manager)
	return manager


func _put(index: int, distance: float, offset: float = 0.0, speed: float = 0.0,
		settle: bool = true) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height()))
	var state := kart.capture_state()
	state.velocity = -state.transform.basis.z * speed
	kart.restore_state(state)
	if settle:
		_race.manager.step()


func _steps(seconds: float) -> void:
	for i: int in Simulation.ticks(seconds):
		_race.manager.step()


func _press_ulti(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false


func _hits(manager: RaceManager) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void:
		found.append(Vector2i(slot, by)))
	return found


func _stopped(manager: RaceManager) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	manager.powers.strike_stopped.connect(func(slot: int, by: int) -> void:
		found.append(Vector2i(slot, by)))
	return found


# --- Gauge, firing and deterministic circle placement --------------------------

func test_gauge_and_trigger_spawn_five_meteors_without_using_rng() -> void:
	var manager: RaceManager = await _meteor_race([COMETE] as Array[CharacterDef], [], 42)
	_put(0, 40.0)
	var abilities := manager.abilities
	var meteor := METEORES.meteor()
	assert_not_null(meteor)
	assert_same(COMETE.ulti, METEORES)
	assert_eq(METEORES.bot_moment, PowerDef.BotMoment.METEOR_TARGETS)
	var used: Array[PowerDef] = []
	var launch_gauges: Array[float] = []
	abilities.ulti_used.connect(func(slot: int, ulti: PowerDef) -> void:
		used.append(ulti)
		launch_gauges.append(manager.abilities.gauges[slot]))
	abilities.gauges[0] = 0.6
	_press_ulti(0)
	assert_true(used.is_empty(), "not full: nothing fires")
	assert_true(manager.powers.hazards.is_empty())
	manager.step() # The referee must see the release before the next press.
	abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(used, [METEORES] as Array[PowerDef])
	assert_eq(launch_gauges, [0.0] as Array[float], "gauge emptied on launch")
	assert_eq(manager.powers.hazards.size(), meteor.count, "five meteor hazards spawned")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	assert_eq(manager.roll_unit(), rng.randf(), "shared RNG untouched by meteor placement")


func test_circles_are_placed_ahead_on_the_road_targeting_karts_ahead_then_filling_zone() -> void:
	var manager: RaceManager = await _meteor_race([COMETE, FONCEUR, GARDIEN] as Array[CharacterDef])
	var meteor := METEORES.meteor()
	var path := _race.track.path
	var road_half := Lab.CIRCUIT.road_width * 0.5
	var limit := road_half - meteor.blast_radius
	_put(0, 50.0, 0.0, 0.0, false)
	# Kart 1 parked 30 m ahead at offset +2.5; kart 2 moving 20 m/s from 50 m ahead at offset -2.0.
	_put(1, 80.0, 2.5, 0.0, false)
	_put(2, 100.0, -2.0, 20.0)
	var kart2_along := manager.track_distance(2)
	var kart2_speed := _race.karts[2].get_forward_speed()
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	var meteors: Array[RacePowers.Hazard] = []
	for hazard: RacePowers.Hazard in manager.powers.hazards:
		if hazard.effect is MeteorEffect:
			meteors.append(hazard)
	assert_eq(meteors.size(), meteor.count)
	assert_almost_eq(meteors[0].along, 80.0, 0.5, "first circle targets parked kart 1 ahead")
	assert_almost_eq(meteors[0].offset, 2.5, 0.1)
	var expected_kart2 := fposmod(kart2_along + kart2_speed * meteor.fall_time, path.total_length)
	assert_almost_eq(meteors[1].along, expected_kart2, 1.5, "second circle leads moving kart 2")
	assert_almost_eq(meteors[1].offset, -2.0, 0.2)
	for h: RacePowers.Hazard in meteors:
		var gap := fposmod(h.along - 50.0, path.total_length)
		assert_between(gap, meteor.target_min - 1.0, meteor.zone_end + meteor.max_lead + 1.0,
				"circle placed in the forward zone")
		assert_lte(absf(h.offset), limit + 0.01, "circle kept within road bounds")


# --- Impact, dodging, protections and launcher gauge ---------------------------

func test_kart_inside_at_impact_is_hit_while_kart_leaving_in_time_is_spared() -> void:
	var manager: RaceManager = await _meteor_race([COMETE, FONCEUR, GARDIEN] as Array[CharacterDef])
	var hits := _hits(manager)
	var exploded := [0]
	manager.powers.hazard_exploded.connect(func(_h: RacePowers.Hazard) -> void: exploded[0] += 1)
	var meteor := METEORES.meteor()
	_put(0, 40.0, 0.0, 0.0, false)
	# Kart 1 stays parked in circle 0; kart 2 drives straight through circle 1 and exits before impact.
	_put(1, 70.0, 2.0, 0.0, false)
	_put(2, 95.0, -2.0, 0.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	# Kart 2 drives full throttle out of its circle before fall_time expires.
	_drivers[2].input = KartInput.create(1.0, 0.0, 0.0)
	# Also ensure driving through a circle BEFORE impact triggers nothing.
	_steps(meteor.fall_time - 0.15)
	assert_eq(hits, [] as Array[Vector2i], "warning only before impact: nobody hit yet")
	assert_eq(exploded[0], 0)
	assert_false(_race.karts[1].is_spinning())
	assert_false(_race.karts[2].is_spinning())
	_steps(0.2)
	assert_eq(exploded[0], meteor.count, "all meteors explode at impact")
	assert_true(manager.powers.hazards.is_empty(), "meteors removed after exploding")
	assert_eq(hits, [Vector2i(1, 0)] as Array[Vector2i], "only kart 1 still inside is hit")
	assert_true(_race.karts[1].is_spinning(), "kart 1 spins out")
	assert_false(_race.karts[2].is_spinning(), "kart 2 left the circle in time and is spared")
	assert_false(_race.karts[0].is_spinning(), "launcher is safe")


func test_shield_and_untouchable_protect_against_meteor_impact_and_gauge_counts_hits() -> void:
	var manager: RaceManager = await _meteor_race([COMETE, GARDIEN, null, SEMEUR] as Array[CharacterDef])
	var hits := _hits(manager)
	var stopped := _stopped(manager)
	var meteor := METEORES.meteor()
	_put(0, 40.0, 0.0, 0.0, false)
	_put(1, 65.0, 0.0, 0.0, false) # Gardien: shield
	_put(2, 85.0, 0.0, 0.0, false) # Star: untouchable
	_put(3, 105.0, 0.0, 0.0) # Semeur: unprotected
	# Shield on kart 1, untouchable on kart 2.
	manager.abilities.gauges[1] = 1.0
	_press_ulti(1)
	manager.powers.fire(2, STAR)
	assert_true(manager.powers.is_protected(1))
	assert_true(_race.karts[2].levers().untouchable)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	var shield_circles := 0
	for hazard: RacePowers.Hazard in manager.powers.hazards:
		if manager.powers.touches(_race.karts[1], hazard.landing, hazard.landing, meteor.blast_radius):
			shield_circles += 1
	assert_gt(shield_circles, 1, "the shielded kart is inside overlapping circles")
	var launcher_before := manager.abilities.gauges[0]
	var victim_before := manager.abilities.gauges[3]
	_steps(meteor.fall_time + 0.1)
	assert_eq(stopped, [Vector2i(1, 0)] as Array[Vector2i], "shield stops the meteor blast")
	assert_true(manager.powers.is_protected(1), "Guardian shield lasts its full duration")
	assert_false(_race.karts[1].is_spinning())
	assert_false(_race.karts[2].is_spinning(), "untouchable passes through")
	assert_eq(hits, [Vector2i(3, 0)] as Array[Vector2i], "only unprotected kart 3 is hit")
	assert_true(_race.karts[3].is_spinning())
	# Launcher gauge gained gauge.landing for the one hit; victim gained gauge.hit.
	assert_gt(manager.abilities.gauges[0] - launcher_before, _gauge.landing - 0.0001,
			"landing a meteor hit fills the launcher's gauge")
	assert_lt(manager.abilities.gauges[0] - launcher_before, _gauge.landing * 2.0,
			"stopped or passed karts do not count as hits")
	assert_gt(manager.abilities.gauges[3] - victim_before, _gauge.hit - 0.0001,
			"hit kart fills its own gauge")


# --- Visuals in split screen ---------------------------------------------------

func test_hazards_view_draws_circles_and_meteors_and_clears_on_explosion() -> void:
	var manager: RaceManager = await _meteor_race([COMETE, FONCEUR] as Array[CharacterDef])
	var view := HazardsView.new()
	view.race_manager = manager
	add_child_autofree(view)
	_put(0, 40.0)
	_put(1, 80.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	await wait_physics_frames(2)
	assert_eq(view._hazards.size(), 5)
	assert_eq(view._discs.size(), 5)
	assert_eq(view._meteor_fills.size(), 5)
	_steps(METEORES.meteor().fall_time + 0.1)
	await wait_physics_frames(2)
	assert_eq(view._hazards.size(), 0)
	assert_eq(view._discs.size(), 0)
	assert_eq(view._meteor_fills.size(), 0)
	assert_eq(view._blasts.size(), 5, "impact explosions shown")


# --- Bots ----------------------------------------------------------------------

func test_bot_fires_meteor_shower_when_multiple_karts_are_ahead() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM)]
	slots[0].character = COMETE
	for i: int in range(1, 4):
		var driver := Driver.new()
		driver.input = KartInput.create(0.6, 0.0, 0.0)
		_drivers.append(driver)
		var slot := PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver)
		slots.append(slot)
	var manager: RaceManager = await _meteor_race([], slots)
	var bot := slots[0].input_source as BotInputSource
	_put(0, 30.0, 0.0, 15.0, false)
	# Only 1 kart ahead -> not enough yet.
	_put(1, 60.0, 0.0, 15.0, false)
	_put(2, 10.0, 0.0, 15.0, false)
	_put(3, 15.0, 0.0, 15.0)
	bot.begin(manager, 0)
	assert_false(bot._moment_has_come(METEORES), "one kart ahead is not enough")
	# Move kart 2 ahead too -> 2 unprotected karts in the zone.
	_put(2, 75.0, 0.0, 15.0)
	assert_true(bot._moment_has_come(METEORES), "two unprotected karts ahead triggers")
	# Full gauge: bot fires promptly before bot_wait_max.
	manager.abilities.gauges[0] = 1.0
	var used := [false]
	manager.abilities.ulti_used.connect(func(slot_idx: int, _ulti: PowerDef) -> void:
		if slot_idx == 0:
			used[0] = true)
	for t: int in Simulation.ticks(2.5):
		manager.step()
		if used[0]:
			break
	assert_true(used[0], "bot fired its meteor shower promptly")


func test_bots_dodge_incoming_meteor_circles() -> void:
	var meteor := METEORES.meteor()
	var seen_hits := 0
	var blind_hits := 0
	for blind: bool in [true, false]:
		for start: float in [10.0, 220.0, 315.0, 525.0]:
			var skill := Lab.HARD.duplicate() as BotSkill
			skill.trap_awareness = -1.0 if blind else 1.0
			skill.line_wander = 0.0
			var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, skill)]
			var dummy := Driver.new()
			slots.append(PlayerSlot.new(1, PlayerSlot.Kind.BOT, dummy))
			var manager: RaceManager = await _meteor_race([], slots)
			var hits := _hits(manager)
			_put(1, fposmod(start - 200.0, _race.track.path.total_length), 0.0, 0.0, false)
			_put(0, start, 0.0, 22.0)
			var bot := slots[0].input_source as BotInputSource
			bot.begin(manager, 0)
			_steps(0.3)
			var path := _race.track.path
			var impact_along := fposmod(manager.track_distance(0) + 32.0, path.total_length)
			var line := bot.current_line()
			var at := line.closest_index(path.frame_at(impact_along).origin)
			var line_offset := path.lateral_offset(line.points[at], impact_along)
			manager.powers.add_meteor(meteor, METEORES, 1, impact_along, 0, line_offset)
			_steps(meteor.fall_time + 0.15)
			if not hits.is_empty():
				if blind:
					blind_hits += 1
				else:
					seen_hits += 1
			_race.dispose()
			_race = null
			await wait_physics_frames(2)
	gut.p("Cercles sur la ligne : %d touchés sans esquive, %d avec esquive" % [blind_hits, seen_hits])
	assert_gt(blind_hits, 2, "without dodging, the bot drives straight into the impact")
	assert_lt(seen_hits, blind_hits, "dodging bot avoids the meteor circles")


# --- Full race determinism & replay --------------------------------------------

func _record(race_seed: int, replay: Dictionary = {}) -> Dictionary:
	var characters: Array[CharacterDef] = [COMETE, GARDIEN, COMETE, FONCEUR]
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		var slot: PlayerSlot
		if replay.is_empty():
			slot = PlayerSlot.bot(i, Lab.MEDIUM)
		else:
			var frames: Array[KartInput] = []
			frames.assign(replay["inputs"][i])
			slot = PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames))
		slot.character = characters[i % characters.size()]
		slots.append(slot)
	_race = Lab.build(self, slots, race_seed, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.start_race()
	var meteor_uses := [0]
	var meteor_hits := [0]
	manager.abilities.ulti_used.connect(func(_slot: int, ulti: PowerDef) -> void:
		if ulti == METEORES:
			meteor_uses[0] += 1)
	manager.powers.kart_hit.connect(func(_victim: int, _by: int) -> void:
		meteor_hits[0] += 1)
	var states: Array = []
	var inputs: Array = []
	for i: int in 8:
		inputs.append([])
	var last := manager.go_tick + Simulation.ticks(60.0 * manager.progress.laps)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < last:
		manager.step()
		var tick_states: Array = []
		for i: int in 8:
			tick_states.append(_race.karts[i].capture_state().to_array())
			(inputs[i] as Array).append(manager.get_input(i).copy())
		tick_states.append(manager.abilities.gauges.duplicate())
		states.append(tick_states)
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {
		"states": states,
		"inputs": inputs,
		"finished": finished,
		"meteor_uses": meteor_uses[0],
		"hits": meteor_hits[0],
	}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_race_with_meteor_shower_is_identical_by_seed_and_when_replayed() -> void:
	var original: Dictionary = await _record(19)
	gut.p("Course météores : %d lancers, %d touchés" % [original["meteor_uses"], original["hits"]])
	assert_true(original["finished"], "every kart finished")
	assert_gt(int(original["meteor_uses"]), 0, "meteor shower ultis were used")
	var again: Dictionary = await _record(19)
	assert_eq(_first_difference(original["states"], again["states"]), -1,
			"same seed produces identical states")
	assert_eq(again["meteor_uses"], original["meteor_uses"])
	var replayed: Dictionary = await _record(19, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"replaying recorded inputs produces identical states")
	assert_eq(replayed["meteor_uses"], original["meteor_uses"])
