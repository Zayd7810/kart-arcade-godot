extends GutTest
## Ultis and characters on the grey circuit (docs §5.3, "Ulti"): a character
## is a file (name, ulti); its gauge fills with the race time (about 60 %
## over a race of 80 s), the mini-turbos, the karts passed (once a lap per
## pair), the karts hit, the hits taken, being put back on the road and
## being passed; while its ulti is under way, only by what the ulti earns
## (karts hit, karts passed); full, a fresh press of the ulti button sets
## the ulti off and empties it. The Fonceur's and the Semeur's ultis are
## files of existing bricks. Bots use their ulti, about once a race, and a
## race of bots with ultis stays the same with the same seed, and when
## replayed.
## Karts are put by hand and the race runs without laps, as in test_powers.

const Lab := preload("res://tests/support/race_lab.gd")
const SessionScript := preload("res://ui/race_session.gd")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const PIEGE: ItemDef = preload("res://items/objets/piege.tres")
const OIL: ItemDef = preload("res://items/objets/flaque_huile.tres")
const INK: ItemDef = preload("res://items/objets/encre.tres")
const FLASH: ItemDef = preload("res://items/objets/flash.tres")
const GHOST: PowerDef = preload("res://abilities/ultis/invisibilite.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")


## Drives with whatever input the test sets.
class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


## Standings set by the test, and the karts that have finished. It books
## nothing.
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
## The gauge rules of every race here. A variable: a property read straight
## off a constant would be read once, when the script is compiled.
var _gauge: GaugeRules = RaceAbilities.DEFAULT_RULES


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


## Karts driven by hand on the grey circuit, one per character of
## `characters` (null: none), racing with no laps to count, with standings
## set by the test (in slot order at first).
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
	for i: int in characters.size():
		_put(i, 20.0 + 15.0 * i)
	return manager


## Puts kart `index` on the centre line `distance` metres along, `offset`
## to its right, facing the way round, motionless.
func _put(index: int, distance: float, offset: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height()))


func _ticks(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func _steps(seconds: float) -> void:
	_ticks(Simulation.ticks(seconds))


## One press of the ulti button, released at the next tick.
func _press(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false


func _per_tick() -> float:
	return _gauge.per_second * Simulation.DT


# --- Characters and cards --------------------------------------------------------

func test_a_character_is_a_file_with_a_name_and_an_ulti() -> void:
	for character: CharacterDef in [FONCEUR, GARDIEN, SEMEUR]:
		assert_ne(character.display_name, "")
		assert_not_null(character.ulti, "%s has an ulti" % character.display_name)
		assert_ne(character.ulti.display_name, "")
		assert_ne(character.ulti.description, "")
	assert_eq([FONCEUR.display_name, GARDIEN.display_name, SEMEUR.display_name], ["Fonceur", "Gardien", "Semeur"])
	assert_same(GARDIEN.ulti, preload("res://abilities/ultis/gardien.tres"), "the Guardian's shield of part 1")


func test_the_fonceur_and_semeur_cards_are_made_of_existing_bricks() -> void:
	var dash := FONCEUR.ulti
	assert_almost_eq(dash.boost_time(), 5.0, 0.001, "a 5 s boost")
	var lever: LeverEffect = null
	for effect: PowerEffect in dash.effects:
		if effect is LeverEffect:
			lever = effect
	assert_not_null(lever, "and a lever brick")
	assert_almost_eq(lever.duration, 5.0, 0.001, "lasting as long")
	assert_false(lever.levers.untouchable, "vulnerable during Super-turbo")
	assert_almost_eq(lever.levers.speed_factor, 1.2, 0.001, "20% speed boost")
	assert_eq(dash.bot_moment, PowerDef.BotMoment.SUPER_BOOST)
	var trail := SEMEUR.ulti.hazard()
	assert_not_null(trail)
	assert_eq(trail.launch, HazardEffect.Launch.BEHIND)
	assert_almost_eq(trail.repeat_for, 3.0, 0.001)
	assert_almost_eq(trail.repeat_every, 0.4, 0.001)
	assert_lt(trail.lifetime, PIEGE.hazard().lifetime, "shorter-lived than a trap")
	assert_eq(SEMEUR.ulti.bot_moment, PowerDef.BotMoment.KART_BEHIND)


func test_the_bots_get_the_characters_dealt_and_the_players_keep_their_own() -> void:
	var characters: Array[CharacterDef] = [FONCEUR, GARDIEN, SEMEUR]
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		var human := i >= 6
		slots.append(PlayerSlot.new(i, PlayerSlot.Kind.LOCAL_HUMAN if human else PlayerSlot.Kind.BOT,
				Driver.new(), i - 5 if human else 0))
	slots[6].character = SEMEUR
	_race = Lab.build(self, slots, 17, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.bot_characters = characters
	manager.start_race(1, 23)
	var expected := CharacterDef.deal(characters, 6, manager.seed_for(RaceManager.CHARACTER_STREAM))
	var bots: Array[CharacterDef] = []
	for i: int in 6:
		assert_same(manager.slots[i].character, expected[i], "bot %d: dealt from the race seed" % i)
		bots.append(manager.slots[i].character)
	for character: CharacterDef in characters:
		assert_eq(bots.count(character), 2, "%s: dealt evenly" % character.display_name)
	assert_same(manager.slots[6].character, SEMEUR, "player 1 keeps the character chosen")
	assert_null(manager.slots[7].character, "player 2 too, none here")
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	assert_eq(manager.roll_unit(), rng.randf(), "the shared generator untouched by the deal")
	assert_ne(manager.seed_for(RaceManager.CHARACTER_STREAM), manager.seed_for(RaceManager.DECK_STREAM),
			"a stream of its own, apart from the decks'")
	manager.start_race(1, 23)
	for i: int in 6:
		assert_same(manager.slots[i].character, bots[i], "the same seed, the same deal")
	manager.start_race(1, 24)
	var again: Array[CharacterDef] = []
	for i: int in 6:
		again.append(manager.slots[i].character)
	assert_eq(again, CharacterDef.deal(characters, 6, manager.seed_for(RaceManager.CHARACTER_STREAM)),
			"a restart deals again, from its own seed")


# --- The gauge ---------------------------------------------------------------------

func test_time_alone_fills_about_60_percent_over_a_race_and_a_kart_without_a_character_has_no_gauge() -> void:
	assert_almost_eq(_gauge.per_second * 80.0, 0.6, 0.001, "60 % over a race of 80 s")
	var manager: RaceManager = await _ulti_race([FONCEUR, null] as Array[CharacterDef])
	var abilities := manager.abilities
	assert_eq(abilities.gauges[0], 0.0, "empty at the start")
	_steps(10.0)
	assert_almost_eq(abilities.gauges[0], _gauge.per_second * 10.0, 0.0001, "0.75 % a second")
	assert_eq(abilities.gauges[1], 0.0, "no character, no gauge")
	assert_null(abilities.ulti(1))
	_drivers[1].input.use_ability = true
	_ticks(2)
	assert_true(_race.karts[1].state.effects.is_empty(), "and its button does nothing")


func test_mini_turbos_fill_by_their_level() -> void:
	var manager: RaceManager = await _ulti_race([FONCEUR] as Array[CharacterDef])
	var abilities := manager.abilities
	for level: int in [1, 2, 3]:
		var before := abilities.gauges[0]
		_race.karts[0].mini_turbo_level = level
		abilities.update()
		assert_almost_eq(abilities.gauges[0] - before, _per_tick() + _gauge.mini_turbo(level), 0.00001,
				"level %d" % level)
	assert_lt(_gauge.mini_turbo_1, _gauge.mini_turbo_2, "more for a longer drift")
	assert_lt(_gauge.mini_turbo_2, _gauge.mini_turbo_3)


func test_hits_and_being_put_back_on_the_road_fill_it() -> void:
	var manager: RaceManager = await _ulti_race([FONCEUR, null] as Array[CharacterDef])
	var abilities := manager.abilities
	# Kart 1 makes the road slippery for every other kart: through the gate,
	# a hit like any other.
	var slippery := LeverEffect.new()
	slippery.target = RacePowers.Target.OTHERS
	slippery.levers = KartLevers.new()
	slippery.levers.grip_factor = 0.3
	var rain := PowerDef.new()
	rain.effects = [slippery] as Array[PowerEffect]
	var before := abilities.gauges[0]
	manager.powers.fire(1, rain)
	assert_almost_eq(abilities.gauges[0] - before, _gauge.hit, 0.00001, "a hit")
	before = abilities.gauges[0]
	var kart := _race.karts[0]
	kart.place(Transform3D(kart.state.transform.basis, Vector3(0.0, RaceManager.FALL_HEIGHT - 5.0, 0.0)))
	_ticks(1)
	assert_almost_eq(abilities.gauges[0] - before, _gauge.put_back + _per_tick(), 0.00001,
			"being put back on the road after a fall")


func test_passing_and_being_passed_fill_it_once_a_lap_for_the_same_pair() -> void:
	var manager: RaceManager = await _ulti_race([FONCEUR, SEMEUR, GARDIEN] as Array[CharacterDef])
	var abilities := manager.abilities
	var standings := manager.progress as Standings
	# What each gauge gained besides the time, in thousandths, once the
	# places become `places`.
	var gains := func(places: Array[int]) -> Array[int]:
		var before := abilities.gauges.duplicate()
		standings.places = PackedInt32Array(places)
		manager.step()
		var found: Array[int] = []
		for i: int in 3:
			found.append(roundi((abilities.gauges[i] - before[i] - _per_tick()) * 1000.0))
		return found
	var ahead := roundi(_gauge.passing * 1000.0)
	var behind := roundi(_gauge.passed * 1000.0)
	assert_gt(ahead, behind, "passing gives more than being passed")
	assert_eq(gains.call([2, 1, 3] as Array[int]), [behind, ahead, 0] as Array[int],
			"kart 1 passes kart 0: both gauges fill")
	assert_eq(gains.call([1, 2, 3] as Array[int]), [ahead, behind, 0] as Array[int], "kart 0 passes it back")
	assert_eq(gains.call([2, 1, 3] as Array[int]), [0, 0, 0] as Array[int],
			"again in the same lap: nothing more")
	assert_eq(gains.call([3, 2, 1] as Array[int]), [behind, behind, 2 * ahead] as Array[int],
			"kart 2 passes both at once")
	assert_eq(gains.call([2, 3, 1] as Array[int]), [0, 0, 0] as Array[int],
			"kart 0 passes kart 1 again in the same lap: nothing")
	for i: int in [0, 1]:
		standings.gates_passed[i] = manager.checkpoints.count() + 1
	assert_eq(standings.current_lap(1), 2)
	assert_eq(gains.call([3, 2, 1] as Array[int]), [behind, ahead, 0] as Array[int],
			"in their next lap, the same pair counts again")


func test_hitting_a_kart_fills_a_little_even_with_the_ulti_under_way() -> void:
	# The Semeur sows behind it, standing; the Fonceur drives into the traps.
	var manager: RaceManager = await _ulti_race([SEMEUR, FONCEUR] as Array[CharacterDef])
	var abilities := manager.abilities
	_put(0, 45.0)
	_put(1, 25.0)
	assert_lt(_gauge.landing, _gauge.hit, "the kart hit gets more: it still catches up")
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))
	abilities.gauges[0] = 1.0
	_press(0)
	assert_true(abilities.is_acting(0), "sowing")
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.0)
	_steps(2.5)
	assert_true(abilities.is_acting(0), "still sowing")
	assert_false(hits.is_empty(), "the Fonceur drove into a trap")
	for hit: Array in hits:
		assert_eq(hit, [1, 0], "kart 0's traps")
	assert_almost_eq(abilities.gauges[0], _gauge.landing * hits.size(), 0.00001,
			"each kart hit fills the Semeur's gauge, its ulti under way; nothing else does then")


func test_passing_during_the_super_boost_fills_but_the_time_does_not() -> void:
	var manager: RaceManager = await _ulti_race([FONCEUR, SEMEUR] as Array[CharacterDef])
	var abilities := manager.abilities
	var standings := manager.progress as Standings
	# The Fonceur behind.
	standings.places = PackedInt32Array([2, 1])
	manager.step()
	abilities.gauges[0] = 1.0
	_press(0)
	assert_true(abilities.is_acting(0))
	_steps(0.5)
	assert_eq(abilities.gauges[0], 0.0, "no time while the ulti is under way")
	standings.places = PackedInt32Array([1, 2])
	var before := abilities.gauges[1]
	manager.step()
	assert_almost_eq(abilities.gauges[0], _gauge.passing, 0.00001, "but passing a kart, yes")
	assert_almost_eq(abilities.gauges[1] - before, _gauge.passed + _per_tick(), 0.00001, "and the kart passed")


func test_the_gauge_stops_full_and_once_the_kart_has_finished() -> void:
	var manager: RaceManager = await _ulti_race([FONCEUR, SEMEUR] as Array[CharacterDef])
	var abilities := manager.abilities
	var filled: Array[int] = []
	abilities.gauge_filled.connect(func(slot: int) -> void: filled.append(slot))
	abilities.gauges[0] = 0.999
	_steps(1.0)
	assert_eq(abilities.gauges[0], 1.0, "full at 1")
	assert_eq(filled, [0] as Array[int], "told once")
	(manager.progress as Standings).done.append(1)
	var before := abilities.gauges[1]
	_steps(1.0)
	assert_eq(abilities.gauges[1], before, "nothing once home")


# --- The button --------------------------------------------------------------------

func test_a_full_gauge_and_a_fresh_press_set_the_ulti_off_and_empty_it() -> void:
	var manager: RaceManager = await _ulti_race([FONCEUR] as Array[CharacterDef])
	var abilities := manager.abilities
	var used: Array[PowerDef] = []
	abilities.ulti_used.connect(func(_slot: int, ulti: PowerDef) -> void: used.append(ulti))
	abilities.gauges[0] = 0.5
	_press(0)
	assert_true(used.is_empty(), "not full: nothing")
	var kart := _race.karts[0]
	_drivers[0].input.use_ability = true
	_ticks(1)
	abilities.gauges[0] = 1.0
	_ticks(5)
	assert_true(used.is_empty(), "the button held down since before: no fresh press")
	_drivers[0].input.use_ability = false
	_ticks(1)
	_press(0)
	assert_eq(used, [FONCEUR.ulti] as Array[PowerDef], "one press, one ulti")
	assert_eq(abilities.gauges[0], 0.0, "the gauge is empty")
	assert_true(kart.is_boosting(), "the boost")
	assert_false(kart.levers().untouchable, "vulnerable during Super-turbo")
	assert_almost_eq(kart.levers().speed_factor, 1.2, 0.001, "faster")
	assert_true(abilities.is_acting(0))
	_steps(4.5)
	assert_eq(abilities.gauges[0], 0.0, "nothing fills it while the ulti is under way")
	_steps(1.0)
	assert_false(abilities.is_acting(0), "over after 5 s")
	assert_gt(abilities.gauges[0], 0.0, "then it fills again")


func test_the_semeur_sows_a_trail_of_traps_and_the_gardien_raises_its_shield() -> void:
	var manager: RaceManager = await _ulti_race([SEMEUR, GARDIEN] as Array[CharacterDef])
	var abilities := manager.abilities
	# The Guardian stands behind, out of the Semeur's way.
	_put(1, 5.0)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	abilities.gauges[0] = 1.0
	abilities.gauges[1] = 1.0
	_drivers[0].input.use_ability = true
	_press(1)
	_drivers[0].input.use_ability = false
	assert_true(manager.powers.is_protected(1), "the Guardian's shield is up")
	_steps(3.5)
	var trail := SEMEUR.ulti.hazard() as TrapTrailEffect
	var effects: Array[HazardEffect] = []
	var born: Array[int] = []
	for hazard: RacePowers.Hazard in manager.powers.hazards:
		if hazard.owner == 0:
			effects.append(hazard.effect)
			born.append(hazard.born_tick)
			assert_eq(hazard.end_tick - hazard.born_tick, 600, "10 s on the ground")
			assert_false(hazard.effect.moves())
			assert_false(manager.powers.is_flying(hazard))
	assert_eq(effects, [trail, trail.ink, OIL.hazard(), trail.flash,
			trail, trail.ink, OIL.hazard(), trail.flash], "fixed sequence of eight drops")
	# Immediate drop before driving, repeats after each 24th driving step.
	for i: int in range(1, born.size()):
		assert_eq(born[i] - born[0] + 1, i * 24)
	assert_almost_eq(abilities.gauges[0], _gauge.per_second * 0.5, _per_tick() * 3.0,
			"filling again only once the sowing is over")


func test_each_semeur_trap_applies_its_effect_through_the_shared_protections() -> void:
	var manager := await _ulti_race([SEMEUR, GARDIEN] as Array[CharacterDef])
	var powers := manager.powers
	var trail := SEMEUR.ulti.hazard() as TrapTrailEffect
	var target := _race.karts[1]
	var traps: Array[HazardEffect] = [trail, trail.ink, OIL.hazard(), trail.flash]
	for effect: HazardEffect in traps:
		for protection: PowerDef in [GARDIEN.ulti, GHOST, null]:
			powers.hazards.clear()
			_put(1, 55.0)
			target.state.grounded = true
			if protection != null:
				powers.fire(1, protection)
			var power := OIL if effect is SlipHazardEffect else SEMEUR.ulti
			var hazard := powers.add_hazard(effect, power, 0, target.position, -target.basis.z)
			assert_not_null(hazard)
			powers._hit_karts(manager.tick)
			var hits := protection == null
			assert_eq(target.is_spinning(), hits and effect == trail)
			assert_eq(target.levers().grip_factor < 1.0, hits and effect is SlipHazardEffect)
			var vision := VisionEffect.on_kart(target)
			if hits and effect.contact_power != null:
				assert_not_null(vision)
				assert_same(vision.effect, INK.effects[0] if effect == trail.ink else FLASH.effects[0])
			else:
				assert_null(vision)


func test_bots_steer_around_each_semeur_trap() -> void:
	var manager := await _ulti_race([SEMEUR, GARDIEN] as Array[CharacterDef])
	var trail := SEMEUR.ulti.hazard() as TrapTrailEffect
	var skill := BotSkill.new()
	skill.trap_awareness = 1.0
	var bot := BotInputSource.new(skill)
	var effects: Array[HazardEffect] = [trail, trail.ink, OIL.hazard(), trail.flash]
	for effect: HazardEffect in effects:
		manager.powers.hazards.clear()
		_put(1, 30.0)
		manager._track_distances[1] = 30.0
		var kart := _race.karts[1]
		kart.state.velocity = -kart.basis.z * 18.0
		var spot := _race.track.path.frame_at(44.0).origin
		var power := OIL if effect is SlipHazardEffect else SEMEUR.ulti
		manager.powers.add_hazard(effect, power, 0, spot, -kart.basis.z)
		bot.begin(manager, 1)
		bot.poll(manager.tick)
		assert_true(bot._passing_hazard, "bot avoids the danger on its line")


# --- Bots and replays ------------------------------------------------------------------

## A race of 8 bots, each with one of the three characters in turn, with
## items: every kart's state after every tick, the inputs they got, the
## laps in which each kart used its ulti; with `replay` (the recording of
## such a race), the recorded inputs drive the karts.
func _record(race_seed: int, replay: Dictionary = {}) -> Dictionary:
	var characters: Array[CharacterDef] = [FONCEUR, GARDIEN, SEMEUR]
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
	var used: Array = []
	for i: int in 8:
		used.append([])
	manager.abilities.ulti_used.connect(func(slot: int, _ulti: PowerDef) -> void:
		(used[slot] as Array).append(manager.progress.current_lap(slot)))
	var filled: Array = []
	for i: int in 8:
		filled.append([])
	manager.abilities.gauge_filled.connect(func(slot: int) -> void:
		(filled[slot] as Array).append(snappedf(manager.progress.time_at(manager.tick), 0.1)))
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
	var race_time := manager.progress.time_at(manager.tick)
	gut.p("Jauges pleines à (s) : %s ; jauges finales : %s" % [filled, manager.abilities.gauges])
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"states": states, "inputs": inputs, "used": used, "finished": finished, "time": race_time}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_bots_use_their_ulti_about_once_a_race_and_the_race_is_the_same_again_and_when_replayed() -> void:
	var original: Dictionary = await _record(3)
	var used: Array = original["used"]
	gut.p("Course de %.1f s ; tours où chaque kart a lancé son ulti : %s" % [original["time"], used])
	assert_true(original["finished"], "every kart home")
	var with_ulti := 0
	for i: int in 8:
		var laps: Array = used[i]
		assert_lte(laps.size(), 2, "kart %d: twice at most" % i)
		if not laps.is_empty():
			with_ulti += 1
	assert_gte(with_ulti, 6, "nearly every kart used its ulti")
	var again: Dictionary = await _record(3)
	assert_eq(_first_difference(original["states"], again["states"]), -1, "first tick that differs (-1: none)")
	var replayed: Dictionary = await _record(3, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"first tick that differs once the bots are replaced by their inputs (-1: none)")
	assert_eq(replayed["used"], original["used"], "the same ultis in the same laps")


func test_fonceur_bot_waits_for_nearby_item_holder_then_fires_when_safe_or_timed_out() -> void:
	var slots := Lab.bots(2, Lab.MEDIUM)
	slots[0].character = FONCEUR
	slots[1].input_source = Driver.new()
	_race = Lab.build(self, slots, 5, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1, 5)
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()
	_put(0, 0.0)
	_put(1, 12.0, 4.0)
	manager.items.held[1] = PROJECTILE
	manager.items.uses_left[1] = 1
	manager.abilities.gauges[0] = 1.0
	var used := [0]
	manager.abilities.ulti_used.connect(func(slot: int, _ulti: PowerDef) -> void:
		if slot == 0:
			used[0] += 1)
	_steps(1.3)
	assert_eq(used[0], 0, "waits while a nearby rival holds an item")
	manager.items.held[1] = null
	manager.items.uses_left[1] = 0
	_steps(0.5)
	assert_eq(used[0], 1, "fires once nearby rival has no item in hand")


func test_bots_use_every_character_ulti_in_a_race_series() -> void:
	var catalogue: Array[CharacterDef] = SessionScript.CHARACTERS
	assert_eq(catalogue.size(), 16, "16 characters in the catalogue")
	var fired: Dictionary[CharacterDef, int] = {}
	var rules := Lab.ITEMS.duplicate() as ItemRules
	var fast := GaugeRules.new()
	fast.per_second = 0.04
	rules.gauge = fast
	for batch: int in 2:
		var slots := Lab.bots(8, Lab.MEDIUM)
		for i: int in 8:
			slots[i].character = catalogue[batch * 8 + i]
		_race = Lab.build(self, slots, 13 + batch, rules)
		await wait_physics_frames(2)
		var manager := _race.manager
		manager.bot_decks = Lab.ITEMS.decks
		manager.start_race(2)
		manager.abilities.ulti_used.connect(func(slot: int, _ulti: PowerDef) -> void:
			var ch := slots[slot].character
			fired[ch] = fired.get(ch, 0) + 1)
		var limit := manager.go_tick + Simulation.ticks(90.0)
		while manager.phase != RaceManager.Phase.FINISHED and manager.tick < limit:
			manager.step()
		_race.dispose()
		_race = null
		await wait_physics_frames(2)
	for ch: CharacterDef in catalogue:
		assert_gt(fired.get(ch, 0), 0, "%s: bot triggered its ulti in the series" % ch.display_name)


func _record_dealt(race_seed: int) -> Dictionary:
	var slots := Lab.bots(8, Lab.MEDIUM)
	_race = Lab.build(self, slots, race_seed, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.bot_characters = SessionScript.CHARACTERS.duplicate()
	manager.start_race(1)
	var dealt: Array[CharacterDef] = []
	for slot: PlayerSlot in slots:
		dealt.append(slot.character)
	var ultis: Array = []
	manager.abilities.ulti_used.connect(func(slot: int, ulti: PowerDef) -> void:
		ultis.append([manager.tick, slot, ulti.display_name]))
	var states: Array = []
	var limit := manager.go_tick + Simulation.ticks(60.0)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < limit:
		manager.step()
		var tick_states: Array = []
		for i: int in 8:
			tick_states.append(_race.karts[i].capture_state().to_array())
		states.append(tick_states)
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"dealt": dealt, "ultis": ultis, "states": states, "finished": finished}


func test_same_seed_same_race_with_all_characters_dealt_to_bots() -> void:
	var first := await _record_dealt(19)
	var again := await _record_dealt(19)
	var other := await _record_dealt(20)
	assert_true(first["finished"])
	assert_true(again["finished"])
	assert_eq(first["dealt"], again["dealt"], "same seed deals identical characters from CHARACTER_STREAM")
	assert_ne(first["dealt"], other["dealt"], "different seed deals a varied cast")
	assert_eq(first["ultis"], again["ultis"], "same ultis at the same ticks")
	assert_eq(_first_difference(first["states"], again["states"]), -1, "bit-identical states with all 16 characters")
