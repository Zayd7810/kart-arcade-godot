extends GutTest
## Nuage & Averse (révision des objets) : briques CloudEffect portées par RacePowers.Cloud.
## Nuage suit la cible (devant à toute distance, ou juste derrière en 1er) sans pouvoir
## en sortir (~4 s). Averse pleut sur toute la piste pour tous les autres (~5 s),
## dans Entre amis comme en Compétition. Le bouclier protège des deux.

const Lab := preload("res://tests/support/race_lab.gd")
const NUAGE: ItemDef = preload("res://items/objets/nuage.tres")
const AVERSE: ItemDef = preload("res://items/objets/averse.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")


## Drives with whatever input the test sets.
class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


## Places set by the test, kept as they are.
class Standings:
	extends RaceProgress

	func has_finished(_index: int) -> bool:
		return false

	func update(_tick: int, _from: PackedVector3Array, _to: PackedVector3Array,
			_along: PackedFloat64Array, _driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
		return PackedInt32Array()


var _race: Lab.Race
var _drivers: Array[Driver] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


## `count` karts driven by hand (or `slots`) on the grey circuit, racing
## with no laps to count, in the places `places` (1 the leader).
func _rain_race(places: Array[int], slots: Array[PlayerSlot] = []) -> RaceManager:
	if slots.is_empty():
		for i: int in places.size():
			var driver := Driver.new()
			_drivers.append(driver)
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver))
	_race = Lab.build(self, slots, 3, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	var standings := Standings.new(manager.checkpoints, 1, places.size(), 0)
	standings.places = PackedInt32Array(places)
	manager.progress = standings
	return manager


## Puts kart `index` on the centre line `distance` metres along, `offset`
## to its right, facing the way round at `speed`, and lets the referee see
## it there (one tick) when `settle`.
func _put(index: int, distance: float, offset: float = 0.0, speed: float = 0.0, settle: bool = true) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height()))
	var state := kart.capture_state()
	state.velocity = -state.transform.basis.z * speed
	kart.restore_state(state)
	if settle:
		_race.manager.step()


## Moves kart `index` there, keeping what lasts on it (place() would not).
func _move(index: int, distance: float, offset: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	var state := kart.capture_state()
	state.transform = Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height())
	state.velocity = Vector3.ZERO
	kart.restore_state(state)


func _steps(seconds: float) -> void:
	for i: int in Simulation.ticks(seconds):
		_race.manager.step()


func _grip(index: int) -> float:
	return _race.karts[index].levers().grip_factor


## Every kart_hit and kart_reached of the race, as [victim, sender].
func _reached(manager: RaceManager) -> Dictionary:
	var told := {"hits": [], "reached": [], "stopped": []}
	manager.powers.kart_hit.connect(func(victim: int, by: int) -> void: (told["hits"] as Array).append([victim, by]))
	manager.powers.kart_reached.connect(func(victim: int, by: int, _power: PowerDef) -> void:
		(told["reached"] as Array).append([victim, by]))
	manager.powers.strike_stopped.connect(func(victim: int, by: int) -> void:
		(told["stopped"] as Array).append([victim, by]))
	return told


func test_nuage_and_averse_are_cloud_items_for_both_presets() -> void:
	assert_eq(NUAGE.family, ItemDef.Family.ATTACK)
	assert_eq(AVERSE.family, ItemDef.Family.ATTACK)
	assert_null(NUAGE.strong_version)
	assert_null(AVERSE.strong_version)
	assert_false(NUAGE.has_strong_form)
	assert_false(AVERSE.has_strong_form)
	assert_eq(NUAGE.slot_tier, 1)
	assert_eq(AVERSE.slot_tier, 2)
	var cloud := NUAGE.cloud()
	assert_not_null(cloud)
	assert_eq(cloud.target, RacePowers.Target.AHEAD_OR_BEHIND)
	assert_true(cloud.over_kart, "Nuage follows its target")
	assert_false(cloud.whole_track)
	assert_almost_eq(cloud.duration, 4.0, 0.001)
	assert_almost_eq(cloud.form_time, 0.3, 0.001)
	assert_almost_eq(cloud.wet_after, 0.2, 0.001)
	assert_almost_eq(cloud.levers.grip_factor, 0.35, 0.001)
	assert_almost_eq(cloud.levers.speed_factor, 0.82, 0.001)
	assert_false(cloud.counts_as_hit(), "sliding is no hit")
	var storm := AVERSE.cloud()
	assert_not_null(storm)
	assert_eq(storm.target, RacePowers.Target.OTHERS)
	assert_false(storm.over_kart)
	assert_true(storm.whole_track, "Averse rains on whole track")
	assert_almost_eq(storm.duration, 5.0, 0.001)
	assert_almost_eq(storm.levers.grip_factor, 0.35, 0.001)
	assert_almost_eq(storm.levers.speed_factor, 0.8, 0.001)
	for power: ItemDef in [NUAGE, AVERSE]:
		assert_eq(power.bot_moment, PowerDef.BotMoment.CLOUD_TARGETS)
		assert_ne(power.description, "")
	for rules: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_true(rules.items.has(NUAGE), "%s hands out Nuage" % rules.display_name)
		assert_true(rules.items.has(AVERSE), "%s hands out Averse" % rules.display_name)


func test_averse_can_be_drawn_in_both_entre_amis_and_competition() -> void:
	for preset: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_same(preset.draw(ItemDef.Family.ATTACK, 0.99, 0.99, 8, 30.0, preset.decks[1]), AVERSE)
		assert_same(preset.draw_a(ItemDef.Family.ATTACK, 0.99, 0.99, 8, 30.0, preset.decks_a[2]), AVERSE)
		assert_same(preset.draw_b(ItemDef.Family.ATTACK, 0.99, 0.0, 8, 30.0, preset.decks_b[2]), AVERSE)


func test_nuage_follows_target_ahead_or_behind_when_first_with_no_exit() -> void:
	var manager: RaceManager = await _rain_race([3, 2, 1])
	var told := _reached(manager)
	_put(0, 30.0, 0.0, 0.0, false)
	_put(1, 310.0, -2.5, 0.0, false) # closest ahead, far away (280 m)
	_put(2, 420.0, 0.0, 0.0)
	assert_true(manager.powers.can_fire(0, NUAGE))
	manager.powers.fire(0, NUAGE)
	assert_eq(manager.powers.clouds.size(), 1)
	var cloud := manager.powers.clouds[0]
	assert_eq(cloud.owner, 0)
	assert_eq(cloud.over, 1, "targets closest kart ahead at any distance")
	assert_almost_eq(_grip(1), 1.0, 0.0001, "still dry while forming")
	_steps(0.45)
	assert_almost_eq(_grip(1), 0.35, 0.0001, "wets target after form_time")
	assert_almost_eq(_grip(0), 1.0, 0.0001, "sender stays dry")
	assert_almost_eq(_grip(2), 1.0, 0.0001, "other karts stay dry")
	assert_eq(told["hits"], [])
	assert_eq(told["reached"], [[1, 0]])
	# Moving across road or far forward cannot shake off Nuage.
	_move(1, 390.0, 4.0)
	_steps(2.0)
	assert_almost_eq(_grip(1), 0.35, 0.0001, "follows target everywhere")
	_steps(2.3)
	assert_almost_eq(_grip(1), 1.0, 0.0001, "dry again once expired")
	assert_true(manager.powers.clouds.is_empty())

	# In 1st place: targets closest kart behind at any distance.
	_race.dispose()
	_race = null
	manager = await _rain_race([1, 2, 3])
	_put(0, 350.0, 0.0, 0.0, false)
	_put(1, 120.0, 0.0, 0.0, false)
	_put(2, 30.0)
	assert_true(manager.powers.can_fire(0, NUAGE), "usable in 1st")
	manager.powers.fire(0, NUAGE)
	assert_eq(manager.powers.clouds.size(), 1)
	assert_eq(manager.powers.clouds[0].over, 1, "targets 2nd behind 1st")
	_steps(0.5)
	assert_almost_eq(_grip(1), 0.35, 0.0001)
	assert_almost_eq(_grip(0), 1.0, 0.0001)
	assert_almost_eq(_grip(2), 1.0, 0.0001)


func test_averse_rains_on_whole_track_for_all_other_karts_around_five_seconds() -> void:
	var manager: RaceManager = await _rain_race([3, 2, 4, 1])
	var told := _reached(manager)
	_put(0, 30.0, 0.0, 0.0, false)
	_put(1, 120.0, -3.0, 0.0, false)
	_put(2, 10.0, 3.0, 0.0, false) # behind launcher!
	_put(3, 380.0, 0.0, 0.0)
	manager.powers.fire(0, AVERSE)
	assert_eq(manager.powers.clouds.size(), 1, "one whole-track storm")
	var cloud := manager.powers.clouds[0]
	assert_true(cloud.effect.whole_track)
	assert_eq(cloud.over, -1)
	_steps(0.2)
	assert_almost_eq(_grip(1), 1.0, 0.0001, "forming")
	_steps(0.4)
	assert_almost_eq(_grip(0), 1.0, 0.0001, "launcher stays dry")
	for i: int in [1, 2, 3]:
		assert_almost_eq(_grip(i), 0.35, 0.0001, "kart %d slips anywhere on track" % i)
		assert_almost_eq(_race.karts[i].levers().speed_factor, 0.8, 0.0001)
	assert_eq(told["hits"], [])
	# Even combining Nuage + Averse does not stack below 0.35.
	manager.powers.fire(0, NUAGE)
	_steps(1.0)
	assert_almost_eq(_grip(1), 0.35, 0.0001, "clouds do not stack")
	while manager.tick <= cloud.end_tick + Simulation.ticks(0.35):
		manager.step()
	for i: int in 4:
		assert_almost_eq(_grip(i), 1.0, 0.0001, "dry after Averse + Nuage finish")


func test_shield_and_untouchable_protect_against_nuage_and_averse() -> void:
	var manager: RaceManager = await _rain_race([3, 2, 1])
	var told := _reached(manager)
	var shield := PowerDef.new()
	var brick := ShieldEffect.new()
	brick.duration = 2.0
	shield.effects = [brick]
	_put(0, 30.0, 0.0, 0.0, false)
	_put(1, 100.0, 0.0, 0.0, false)
	_put(2, 200.0)
	manager.powers.fire(1, shield)
	manager.powers.fire(0, NUAGE)
	_steps(0.6)
	assert_eq(told["stopped"], [[1, 0]], "shield blocks Nuage")
	assert_false(manager.powers.is_protected(1))
	assert_almost_eq(_grip(1), 1.0, 0.0001, "shielded kart stays dry")
	assert_eq(told["reached"], [])

	# Against Averse, only shielded kart is protected while unshielded kart gets wet.
	manager.powers.fire(1, shield)
	manager.powers.fire(0, AVERSE)
	_steps(0.6)
	assert_almost_eq(_grip(1), 1.0, 0.0001, "shield keeps kart 1 dry in Averse")
	assert_almost_eq(_grip(2), 0.35, 0.0001, "unshielded kart 2 gets wet in Averse")


func test_an_untouchable_kart_stays_dry_until_it_is_no_more() -> void:
	var manager: RaceManager = await _rain_race([2, 1])
	var ghost := PowerDef.new()
	var brick := LeverEffect.new()
	brick.duration = 1.5
	brick.levers = KartLevers.new()
	brick.levers.untouchable = true
	ghost.effects = [brick]
	_put(0, 30.0, 0.0, 0.0, false)
	_put(1, 100.0)
	manager.powers.fire(1, ghost)
	manager.powers.fire(0, NUAGE)
	_steps(0.8)
	assert_almost_eq(_grip(1), 1.0, 0.0001, "untouchable: dry")
	_steps(1.2)
	assert_almost_eq(_grip(1), 0.35, 0.0001, "no more: wet")


# --- Bots ------------------------------------------------------------------------

func _used_by_bot(item: ItemDef, gap: float, places: Array[int], seconds: float) -> float:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM)]
	var driver := Driver.new()
	driver.input = KartInput.create(0.6, 0.0, 0.0)
	slots.append(PlayerSlot.new(1, PlayerSlot.Kind.BOT, driver))
	var manager: RaceManager = await _rain_race(places, slots)
	_put(0, 200.0, 0.0, 15.0, false)
	_put(1, 200.0 + gap, 0.0, 15.0)
	(slots[0].input_source as BotInputSource).begin(manager, 0)
	var items := manager.items
	items.held[0] = item
	items.uses_left[0] = item.uses
	items.ready_ticks[0] = manager.tick
	var start := manager.tick
	var used := [-1.0]
	items.item_used.connect(func(_slot: int, _item: ItemDef) -> void:
		if used[0] < 0.0:
			used[0] = (manager.tick - start) * Simulation.DT)
	while used[0] < 0.0 and manager.tick < start + Simulation.ticks(seconds):
		manager.step()
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return used[0]


func test_a_bot_uses_nuage_and_averse_whether_chasing_or_in_first() -> void:
	var chasing: float = await _used_by_bot(NUAGE, 80.0, [2, 1], 12.0)
	var leading: float = await _used_by_bot(NUAGE, -80.0, [1, 2], 12.0)
	var storm: float = await _used_by_bot(AVERSE, 80.0, [2, 1], 12.0)
	gut.p("Nuage lancé après %.1f s derrière, %.1f s en 1er ; Averse %.1f s" % [chasing, leading, storm])
	assert_between(chasing, 0.0, NUAGE.bot_wait_max, "uses Nuage against kart ahead")
	assert_between(leading, 0.0, NUAGE.bot_wait_max, "uses Nuage against kart behind in 1st")
	assert_between(storm, 0.0, 2.0, "uses Averse promptly")


# --- A race -------------------------------------------------------------------------

func _rain_rules() -> ItemRules:
	var rules := ItemRules.new()
	rules.items.assign([NUAGE, TURBO, TRAP, AVERSE])
	return rules


func _record(race_seed: int, rules: ItemRules, replay: Dictionary = {}) -> Dictionary:
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		if replay.is_empty():
			slots.append(PlayerSlot.bot(i, Lab.MEDIUM))
		else:
			var frames: Array[KartInput] = []
			frames.assign(replay["inputs"][i])
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames)))
	_race = Lab.build(self, slots, race_seed, rules)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	var uses: Dictionary[String, int] = {}
	manager.items.item_used.connect(func(_slot: int, item: ItemDef) -> void:
		uses[item.display_name] = uses.get(item.display_name, 0) + 1)
	var wet := [0]
	var states: Array = []
	var inputs: Array = []
	for i: int in 8:
		inputs.append([])
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(80.0):
		manager.step()
		var tick_states: Array = []
		for i: int in 8:
			tick_states.append(_race.karts[i].capture_state().to_array())
			(inputs[i] as Array).append(manager.get_input(i).copy())
			if manager.powers.is_active() and manager.powers.is_wet_kart(i):
				wet[0] += 1
		states.append(tick_states)
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"states": states, "inputs": inputs, "uses": uses, "finished": finished, "wet": wet[0]}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_a_race_with_nuage_and_averse_is_the_same_again_and_when_replayed() -> void:
	var rules := _rain_rules()
	var original: Dictionary = await _record(37, rules)
	gut.p("Utilisations : %s ; %.1f s de kart mouillé en tout" % [original["uses"], original["wet"] * Simulation.DT])
	assert_true(original["finished"], "every kart home")
	var uses: Dictionary = original["uses"]
	assert_gt(int(uses.get(NUAGE.display_name, 0)) + int(uses.get(AVERSE.display_name, 0)), 0,
			"the bots sent clouds")
	assert_gt(int(original["wet"]), 0, "karts got wet")
	var again: Dictionary = await _record(37, rules)
	assert_eq(_first_difference(original["states"], again["states"]), -1, "first tick that differs (-1: none)")
	var replayed: Dictionary = await _record(37, rules, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"first tick that differs once the bots are replaced by their inputs (-1: none)")
