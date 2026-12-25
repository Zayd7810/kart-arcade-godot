extends GutTest
## Explosion around oneself ulti (docs §5.3, "Catalogue des ultis",
## "Artificier"): 0.5 s visible charge, then a 7 m blast at the launcher's
## position at detonation that spins out and stops every kart in reach for
## 1.5 s through RacePowers.strike(), leaving the launcher protected,
## triggering for bots when 2+ karts are near, dodging by other bots,
## selectable in DeckScreen without entering the automatic bot deal, and
## deterministic across seeds and replays.

const Lab := preload("res://tests/support/race_lab.gd")
const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const ARTIFICIER: CharacterDef = preload("res://abilities/personnages/artificier.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const TEST_RACE_SETTINGS := "user://test_explosion_reglages_course.cfg"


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
	if FileAccess.file_exists(TEST_RACE_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RACE_SETTINGS))


func _ulti_race(characters: Array[CharacterDef]) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in characters.size():
		var driver := Driver.new()
		_drivers.append(driver)
		var slot := PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver)
		slot.character = characters[i]
		slots.append(slot)
	_race = Lab.build(self, slots, 1, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	var standings := Standings.new(manager.checkpoints, 3, characters.size(), 0)
	for i: int in characters.size():
		standings.places[i] = i + 1
		standings.gates_passed[i] = 1
	manager.progress = standings
	manager.phase = RaceManager.Phase.RACING
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.abilities.begin(manager)
	return manager


func _put(index: int, distance: float, offset: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height()))


func _set_speed(index: int, speed: float) -> void:
	var kart := _race.karts[index]
	var state := kart.capture_state()
	state.velocity = -state.transform.basis.z * speed
	kart.restore_state(state)


func _press_ulti(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false


func _ticks(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func _steps(seconds: float) -> void:
	_ticks(Simulation.ticks(seconds))


func test_charge_0_5s_then_blast_hits_inside_spares_outside_stops_kart_and_protects_launcher() -> void:
	var manager: RaceManager = await _ulti_race([ARTIFICIER, FONCEUR, GARDIEN] as Array[CharacterDef])
	_put(0, 15.0, -2.0)
	_put(1, 18.0, 2.0)
	_put(2, 40.0)
	for i: int in 3:
		_drivers[i].input = KartInput.create(1.0, 0.0, 0.0)
		_set_speed(i, 26.0)
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))
	var exploded := [0]
	manager.powers.hazard_exploded.connect(func(_hazard: RacePowers.Hazard) -> void: exploded[0] += 1)
	var visual := KartVisual.new()
	_race.karts[0].add_child(visual)
	await wait_physics_frames(2)

	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_not_null(manager.powers.charging(0), "0.5 s charge started")
	assert_eq(exploded[0], 0, "no explosion yet")
	await wait_physics_frames(1)
	assert_true(visual._charge.visible, "charge ring visible")
	assert_true(visual._charge_zone.visible, "blast danger circle visible during charge")
	assert_almost_eq(visual._charge_zone.scale.x, 9.0, 0.01, "danger circle matches 9 m blast radius")

	_ticks(Simulation.ticks(0.5) - 2)
	assert_eq(exploded[0], 0, "still charging just before 0.5 s")
	_ticks(1)
	assert_eq(exploded[0], 1, "explodes after 0.5 s")
	assert_null(manager.powers.charging(0))
	assert_eq(hits, [[1, 0]], "inside kart hit, outside kart spared, launcher protected")
	assert_true(_race.karts[1].is_spinning())
	assert_eq(_race.karts[1].state.spin_ticks, Simulation.ticks(1.5), "1.5 s spin-out")
	assert_false(_race.karts[2].is_spinning(), "outside kart spared")
	assert_false(_race.karts[0].is_spinning(), "launcher protected from own blast")

	_steps(1.5)
	assert_false(_race.karts[1].is_spinning(), "back in control after 1.5 s")
	assert_almost_eq(_race.karts[1].get_forward_speed(), 0.0, 1.0, "kart stopped by the big hit")


func test_invisibility_lets_the_blast_pass_while_it_hits_a_visible_kart() -> void:
	var fantome: CharacterDef = preload("res://abilities/personnages/fantome.tres")
	var manager := await _ulti_race([ARTIFICIER, fantome, GARDIEN])
	_put(0, 18.0, -3.0)
	_put(1, 18.0, 0.0)
	_put(2, 18.0, 3.0)
	manager.powers.fire(1, fantome.ulti)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	_ticks(Simulation.ticks(0.5))
	assert_true(manager.powers.is_invisible(1))
	assert_false(_race.karts[1].is_spinning())
	assert_true(_race.karts[2].is_spinning(), "the nearby visible kart takes the blast")


func test_kart_leaving_circle_during_charge_is_spared_and_detonation_uses_current_position() -> void:
	var manager: RaceManager = await _ulti_race([ARTIFICIER, FONCEUR, GARDIEN] as Array[CharacterDef])
	_put(0, 30.0)
	_put(1, 33.0, 3.0)
	_put(2, 43.0, 3.0)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	_set_speed(0, 26.0)
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))

	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	# Kart 0 moves ~13 m forward in 0.5 s: leaves kart 1 behind (> 7 m away) and reaches kart 2.
	_ticks(Simulation.ticks(0.5) - 1)
	assert_eq(hits, [[2, 0]], "kart 1 left behind is spared; kart 2 at detonation spot is hit")
	assert_false(_race.karts[1].is_spinning())
	assert_true(_race.karts[2].is_spinning())


func test_shield_and_untouchable_protect_and_shooter_gauge_fills_per_hit() -> void:
	var manager: RaceManager = await _ulti_race([ARTIFICIER, GARDIEN, null, SEMEUR, SEMEUR] as Array[CharacterDef])
	_put(0, 40.0)
	_put(1, 42.0, -2.0)
	_put(2, 42.0, 2.0)
	_put(3, 43.0, -2.0)
	_put(4, 43.0, 2.0)
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))
	var stopped: Array = []
	manager.powers.strike_stopped.connect(func(slot: int, by: int) -> void: stopped.append([slot, by]))

	# Activate Gardien's shield on kart 1 and Star untouchable on kart 2.
	manager.abilities.gauges[1] = 1.0
	_drivers[1].input.use_ability = true
	manager.step()
	_drivers[1].input.use_ability = false
	manager.powers.fire(2, STAR)
	assert_true(manager.powers.is_protected(1))
	assert_true(_race.karts[2].levers().untouchable)

	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	_ticks(Simulation.ticks(0.5) - 1)
	assert_eq(stopped, [[1, 0]], "shield stopped the blast")
	assert_true(manager.powers.is_protected(1), "Gardien shield stays active for its duration")
	assert_false(_race.karts[1].is_spinning(), "shielded kart spared")
	assert_false(_race.karts[2].is_spinning(), "untouchable kart spared")
	assert_eq(hits, [[3, 0], [4, 0]], "unprotected karts hit")
	assert_almost_eq(manager.abilities.gauges[0], _gauge.landing * 2.0, 0.001,
			"shooter gauge fills for each kart hit")


func test_finished_kart_is_spared_and_airborne_explosion_still_fires() -> void:
	var manager: RaceManager = await _ulti_race([ARTIFICIER, FONCEUR] as Array[CharacterDef])
	_put(0, 40.0)
	_put(1, 42.0)
	# Lift both karts 3 m above the road (airborne) and mark kart 1 finished.
	for i: int in 2:
		var xform := _race.karts[i].state.transform
		xform.origin.y += 3.0
		_race.karts[i].place(xform)
	(manager.progress as Standings).done.append(1)
	var exploded := [0]
	manager.powers.hazard_exploded.connect(func(_hazard: RacePowers.Hazard) -> void: exploded[0] += 1)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	_ticks(Simulation.ticks(0.5))
	assert_eq(exploded[0], 1, "still explodes while airborne")
	assert_false(_race.karts[1].is_spinning(), "finished kart is spared")

	# Now kart 1 still racing, airborne alongside kart 0: it IS hit.
	(manager.progress as Standings).done.clear()
	for i: int in 2:
		var xform := _race.karts[i].state.transform
		xform.origin.y += 3.0
		_race.karts[i].place(xform)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	_ticks(Simulation.ticks(0.5))
	assert_true(_race.karts[1].is_spinning(), "racing kart airborne near launcher is hit")


func test_bot_triggers_explosion_only_when_at_least_two_karts_are_near() -> void:
	var bot := BotInputSource.new(Lab.MEDIUM)
	var slots: Array[PlayerSlot] = [
		PlayerSlot.new(0, PlayerSlot.Kind.BOT, bot),
		PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()),
		PlayerSlot.new(2, PlayerSlot.Kind.BOT, Driver.new()),
	]
	slots[0].character = ARTIFICIER
	_race = Lab.build(self, slots, 5, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1, 5)
	for i: int in Simulation.ticks(RaceManager.COUNTDOWN_TIME) + 1:
		manager.step()
	_put(0, 40.0)
	_put(1, 43.0)
	_put(2, 90.0)
	manager.abilities.gauges[0] = 1.0
	var used := [0]
	manager.abilities.ulti_used.connect(func(slot: int, _ulti: PowerDef) -> void:
		if slot == 0:
			used[0] += 1)
	# With only 1 kart close, bot holds back before bot_wait_max.
	_steps(2.0)
	assert_eq(used[0], 0, "does not fire with only one kart nearby")
	# Move kart 1 and kart 2 inside the 9 m circle around kart 0's current spot.
	var ahead := manager.track_distance(0)
	_put(1, ahead + 2.5)
	_put(2, ahead - 2.5)
	_steps(0.5)
	assert_eq(used[0], 1, "fires once at least two karts are close")


func test_other_bot_steers_away_from_charging_kart_and_escapes_explosion() -> void:
	var charger := Driver.new()
	var dodger := BotInputSource.new(Lab.HARD)
	var slots: Array[PlayerSlot] = [
		PlayerSlot.new(0, PlayerSlot.Kind.BOT, charger),
		PlayerSlot.new(1, PlayerSlot.Kind.BOT, dodger),
	]
	slots[0].character = ARTIFICIER
	_race = Lab.build(self, slots, 7, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1, 7)
	for i: int in Simulation.ticks(RaceManager.COUNTDOWN_TIME) + 1:
		manager.step()
	_put(0, 40.0, -3.5)
	_put(1, 37.0, 3.5)
	charger.input = KartInput.create(1.0, 0.0, 0.0)
	_set_speed(0, 24.0)
	_set_speed(1, 24.0)
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, _by: int) -> void: hits.append(slot))

	manager.abilities.gauges[0] = 1.0
	charger.input.use_ability = true
	manager.step()
	charger.input.use_ability = false
	_ticks(Simulation.ticks(0.5))
	var gap := _race.karts[0].state.transform.origin.distance_to(_race.karts[1].state.transform.origin)
	assert_gt(gap, 9.0, "dodging bot pulled outside 9 m blast circle (gap = %.2f m)" % gap)
	assert_false(hits.has(1), "dodging bot escaped the explosion")


func test_artificier_is_selectable_in_deck_screen_and_in_bot_deal() -> void:
	var session: Node3D = SESSION.instantiate()
	session.set("player_source", AutopilotSource.new())
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("level", -1)
	add_child_autofree(session)
	var manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	assert_has(manager.bot_characters, ARTIFICIER, "included in automatic bot deal")
	assert_has(SessionScript.CHARACTERS, ARTIFICIER, "in the character list")

	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_has(screen.character_pool, ARTIFICIER, "selectable on the deck screen")
	while screen.characters[0] != ARTIFICIER:
		screen.change(0, 1)
	screen.confirm()
	assert_same(manager.slots[player].character, ARTIFICIER, "player got Artificier")
	var menu: RaceMenu = session.get("menu")
	menu.level_chosen.emit(1)
	for slot: PlayerSlot in manager.slots:
		if slot.kind == PlayerSlot.Kind.BOT:
			assert_has(SessionScript.CHARACTERS, slot.character, "bots draw from the full catalogue")

	var reloaded := TuningStore.load_characters(SessionScript.CHARACTERS, TEST_RACE_SETTINGS)
	assert_same(reloaded[0], ARTIFICIER, "saved and reloaded for player 1")


func _record_explosion_race(race_seed: int, replay: Dictionary = {}) -> Dictionary:
	var characters: Array[CharacterDef] = [ARTIFICIER, FONCEUR, GARDIEN, SEMEUR]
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
	var explosions := [0]
	var blast_hits := [0]
	manager.abilities.ulti_used.connect(func(_slot: int, ulti: PowerDef) -> void:
		if ulti == ARTIFICIER.ulti:
			explosions[0] += 1)
	manager.powers.kart_hit.connect(func(_slot: int, by: int) -> void:
		if by >= 0 and slots[by].character == ARTIFICIER:
			blast_hits[0] += 1)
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
	return {"states": states, "inputs": inputs, "explosions": explosions[0], "hits": blast_hits[0], "finished": finished}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_race_with_explosion_is_deterministic_and_replays_identically() -> void:
	var original: Dictionary = await _record_explosion_race(11)
	gut.p("Explosion en course : %d lancers, %d touches" % [original["explosions"], original["hits"]])
	assert_true(original["finished"], "every kart finished")
	assert_gt(int(original["explosions"]), 0, "bots fired Explosion")
	var again: Dictionary = await _record_explosion_race(11)
	assert_eq(_first_difference(original["states"], again["states"]), -1, "same seed, same race")
	var replayed: Dictionary = await _record_explosion_race(11, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1, "replay matches bit for bit")
	assert_eq(replayed["explosions"], original["explosions"])
	assert_eq(replayed["hits"], original["hits"])
