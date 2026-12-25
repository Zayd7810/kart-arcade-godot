extends GutTest
## The shield brick (ShieldEffect) and the Guardian's ulti card on the grey
## circuit (docs §5.3): for 8 s it stops the first hazard or blast that
## strikes its kart, then it is gone; a hazard running along the road runs
## back the way it came, the kart's own now, and never touches it. A race of
## bots with the shield (as an item, the ulti button comes later) stays the
## same with the same seed, and when replayed.
## Karts are put by hand and the race runs without laps, as in test_powers.

const Lab := preload("res://tests/support/race_lab.gd")
const GARDIEN: PowerDef = preload("res://abilities/ultis/gardien.tres")
const BOUCLIER: ItemDef = preload("res://items/objets/bouclier.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const BOULE_ARRIERE: ItemDef = preload("res://items/objets/boule_arriere.tres")


## Drives with whatever input the test sets.
class Driver:
	extends InputSource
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


## `count` karts driven by hand on the grey circuit, racing with no laps to
## count.
func _powers_race(count: int) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		var driver := Driver.new()
		_drivers.append(driver)
		slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver))
	_race = Lab.build(self, slots, 1, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	return manager


## Puts kart `index` on the centre line `distance` metres along, `offset`
## to its right, facing the way round, motionless.
func _put(index: int, distance: float, offset: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height()))


func _set_speed(index: int, speed: float) -> void:
	var kart := _race.karts[index]
	var state := kart.capture_state()
	state.velocity = -state.transform.basis.z * speed
	kart.restore_state(state)


func _give(index: int, item: ItemDef) -> void:
	var items := _race.manager.items
	items.held[index] = item
	items.uses_left[index] = item.uses
	items.ready_ticks[index] = 0


func _ticks(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func _steps(seconds: float) -> void:
	_ticks(Simulation.ticks(seconds))


## One press of the item button, released at the next tick.
func _press(index: int) -> void:
	_drivers[index].input.use_item = true
	_race.manager.step()
	_drivers[index].input.use_item = false


func _hits(manager: RaceManager) -> Array:
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))
	return hits


func _stops(manager: RaceManager) -> Array:
	var stopped: Array = []
	manager.powers.strike_stopped.connect(func(slot: int, by: int) -> void: stopped.append([slot, by]))
	return stopped


## The shield lasting on kart `index`; null for none.
func _shield(index: int) -> RunningEffect:
	for running: RunningEffect in _race.karts[index].state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is ShieldEffect:
			return running
	return null


func _power(effects: Array[PowerEffect]) -> ItemDef:
	var power := ItemDef.new()
	power.display_name = "Essai"
	power.effects = effects
	return power


## A trap lying where it is put.
func _trap() -> HazardEffect:
	var trap := HazardEffect.new()
	trap.launch = HazardEffect.Launch.HERE
	return trap


## Puts the hazard of brick `effect`, kart `owner`'s, on the track where
## kart `index` is, heading the way round.
func _hazard_on(index: int, effect: HazardEffect, owner: int) -> RacePowers.Hazard:
	var xform := _race.karts[index].state.transform
	return _race.manager.powers.add_hazard(effect, _power([effect]), owner, xform.origin, -xform.basis.z)


# --- The card ---------------------------------------------------------------------

func test_the_guardian_card_is_a_10s_unlimited_shield_without_send_back() -> void:
	assert_eq(GARDIEN.get_script(), PowerDef, "an ulti, not an item out of the boxes")
	assert_eq(GARDIEN.display_name, "Bouclier")
	assert_ne(GARDIEN.description, "", "a sentence for the screens that list it")
	assert_eq(GARDIEN.effects.size(), 1)
	var shield := GARDIEN.effects[0] as ShieldEffect
	assert_not_null(shield, "made of the shield brick")
	assert_eq(shield.duration, 10.0)
	assert_true(shield.unlimited)
	assert_false(shield.sends_back)
	assert_gt(shield.aura_color.a, 0.0, "a bubble round the kart while it lasts")
	assert_eq(GARDIEN.bot_moment, PowerDef.BotMoment.HAZARD_COMING, "the bots wait for a hazard coming")
	assert_eq(GARDIEN.charge_time, 0.0, "at once")
	var item_shield := BOUCLIER.effects[0] as ShieldEffect
	assert_eq(item_shield.duration, 4.0, "Bouclier item stays unchanged")
	assert_eq(item_shield.stops, 1)
	assert_false(item_shield.unlimited)
	assert_false(item_shield.sends_back)


func test_the_shield_lasts_10_s_shields_the_kart_from_the_bots_and_a_spin_out_does_not_end_it() -> void:
	var manager: RaceManager = await _powers_race(1)
	var powers := manager.powers
	_put(0, 10.0)
	powers.fire(0, GARDIEN)
	assert_not_null(_shield(0))
	assert_eq(_shield(0).ticks_left, Simulation.ticks(10.0))
	assert_true(powers.is_protected(0), "the bots do not waste a shot on it")
	_race.karts[0].spin_out(Simulation.ticks(1.0))
	_ticks(Simulation.ticks(10.0) - 1)
	assert_not_null(_shield(0), "still there a tick before its end, spin-out or not")
	_ticks(1)
	assert_null(_shield(0), "gone after exactly 10 s")
	assert_false(powers.is_protected(0))


func test_guardian_blocks_multiple_strikes_for_10s_without_sending_back() -> void:
	var manager: RaceManager = await _powers_race(2)
	var powers := manager.powers
	var hits := _hits(manager)
	var stopped := _stops(manager)
	_put(0, 5.0, 2.0)
	_put(1, 30.0, 2.0)
	powers.fire(1, GARDIEN)
	_give(0, PROJECTILE)
	_press(0)
	_steps(1.2)
	assert_eq(stopped, [[1, 0]], "blocked the projectile")
	assert_eq(powers.hazards.size(), 0, "projectile destroyed, not sent back")
	assert_true(hits.is_empty(), "sender is not hit back")
	assert_not_null(_shield(1), "shield still up after first hit")
	_hazard_on(1, _trap(), 0)
	_ticks(1)
	var blast := HazardEffect.new()
	blast.launch = HazardEffect.Launch.HERE
	blast.lifetime = 0.0
	blast.blast_radius = 5.0
	_put(0, 31.0, 2.0)
	powers.fire(0, _power([blast]))
	_ticks(1)
	assert_eq(stopped.size(), 3, "blocked projectile, trap and blast")
	assert_not_null(_shield(1), "still up until 10 s expire")
	assert_true(hits.is_empty())
	_ticks(_shield(1).ticks_left)
	assert_null(_shield(1), "disappears at end of 10 s")


# --- What it stops ----------------------------------------------------------------

func test_a_projectile_stopped_by_the_shield_runs_back_and_strikes_its_sender() -> void:
	var manager: RaceManager = await _powers_race(2)
	var powers := manager.powers
	var hits := _hits(manager)
	var stopped := _stops(manager)
	_put(0, 5.0, 2.0)
	_put(1, 30.0, 2.0)
	powers.fire(1, _power([ShieldEffect.new()]))
	_give(0, PROJECTILE)
	_press(0)
	var shot: RacePowers.Hazard = powers.hazards[0]
	var ticks := 0
	while stopped.is_empty() and ticks < Simulation.ticks(1.5):
		_ticks(1)
		ticks += 1
	assert_eq(stopped, [[1, 0]], "the shield stopped the projectile")
	assert_false(_race.karts[1].is_spinning(), "kart 1 was not touched")
	assert_null(_shield(1), "and the shield is gone")
	assert_eq(powers.hazards.size(), 1, "the projectile is still on the track")
	assert_same(powers.hazards[0], shot)
	assert_eq(shot.direction, -1.0, "running back the way it came")
	assert_eq(shot.owner, 1, "kart 1's now")
	_steps(0.8)
	assert_eq(hits, [[0, 1]], "it struck the kart that sent it, for kart 1")
	assert_true(_race.karts[0].is_spinning())
	assert_eq(powers.hazards.size(), 0, "and is gone")


func test_a_hazard_sent_back_never_touches_the_kart_that_sent_it_back_even_catching_up_with_it() -> void:
	var manager: RaceManager = await _powers_race(2)
	var powers := manager.powers
	var hits := _hits(manager)
	var stopped := _stops(manager)
	_put(0, 300.0)
	_put(1, 40.0)
	var ball := BOULE_ARRIERE.hazard()
	_hazard_on(1, ball, 0)
	var sent: RacePowers.Hazard = powers.hazards[0]
	sent.direction = -1.0
	_put(1, 20.0)
	_set_speed(1, 20.0)
	_drivers[1].input.throttle = 1.0
	powers.fire(1, _power([ShieldEffect.new()]))
	_steps(2.0)
	assert_eq(stopped, [[1, 0]], "the shield stopped the ball rolling back at the kart")
	assert_eq(sent.direction, 1.0, "the ball now runs forward, slower than the kart")
	assert_gt(manager.track_distance(1), sent.along + 2.0, "the kart caught up with it and is past it")
	assert_eq(hits, [], "it went through the kart that sent it back")
	assert_false(_race.karts[1].is_spinning())
	_drivers[1].input.throttle = 0.0


func test_the_shield_stops_a_trap_lying_on_the_road_and_the_next_one_lands() -> void:
	var manager: RaceManager = await _powers_race(2)
	var powers := manager.powers
	var hits := _hits(manager)
	var stopped := _stops(manager)
	_put(0, 5.0)
	_put(1, 30.0)
	powers.fire(1, _power([ShieldEffect.new()]))
	_hazard_on(1, _trap(), 0)
	_ticks(1)
	assert_eq(stopped, [[1, 0]], "the shield stopped the trap")
	assert_eq(powers.hazards.size(), 0, "a trap lying still is gone, not sent back")
	assert_null(_shield(1), "the shield is spent")
	_hazard_on(1, _trap(), 0)
	_ticks(1)
	assert_eq(hits, [[1, 0]], "with the shield spent, the next one lands")


func test_the_shield_stops_a_blast_that_still_strikes_the_karts_beside() -> void:
	var manager: RaceManager = await _powers_race(3)
	var powers := manager.powers
	var hits := _hits(manager)
	var stopped := _stops(manager)
	_put(0, 20.0, -2.0)
	_put(1, 22.0, 2.0)
	_put(2, 18.0, 2.0)
	powers.fire(1, _power([ShieldEffect.new()]))
	var blast := HazardEffect.new()
	blast.launch = HazardEffect.Launch.HERE
	blast.lifetime = 0.0
	blast.blast_radius = 5.0
	powers.fire(0, _power([blast]))
	_ticks(1)
	assert_eq(stopped, [[1, 0]], "the shield stopped the blast")
	assert_eq(hits, [[2, 0]], "kart 2, beside, spins out")
	assert_false(_race.karts[1].is_spinning())
	assert_null(_shield(1))


func test_a_stronger_shield_is_a_file_stopping_two_strikes_and_one_may_not_send_back() -> void:
	var manager: RaceManager = await _powers_race(2)
	var powers := manager.powers
	var hits := _hits(manager)
	var stopped := _stops(manager)
	_put(0, 5.0, 2.0)
	_put(1, 30.0, 2.0)
	var shield := ShieldEffect.new()
	shield.stops = 2
	shield.sends_back = false
	powers.fire(1, _power([shield]))
	_give(0, PROJECTILE)
	_press(0)
	_steps(1.0)
	assert_eq(stopped.size(), 1)
	assert_eq(powers.hazards.size(), 0, "not sent back: the projectile is gone")
	assert_not_null(_shield(1), "one strike left")
	_hazard_on(1, _trap(), 0)
	_ticks(1)
	assert_eq(stopped.size(), 2)
	assert_null(_shield(1), "spent after two")
	_hazard_on(1, _trap(), 0)
	_ticks(1)
	assert_eq(hits, [[1, 0]])


# --- Bots and replays ---------------------------------------------------------------

## Items for a race of bots: the projectile, and the Guardian's shield as a
## defence item (the ulti button comes later).
func _shield_rules() -> ItemRules:
	var shield := ItemDef.new()
	shield.display_name = GARDIEN.display_name
	shield.effects = GARDIEN.effects
	shield.bot_moment = GARDIEN.bot_moment
	shield.bot_wait_max = GARDIEN.bot_wait_max
	shield.family = ItemDef.Family.DEFENCE
	var rules := ItemRules.new()
	rules.items.assign([PROJECTILE, shield])
	return rules


## Every kart's state after every tick of a one-lap race of 8 bots with
## `rules`, the inputs they got, the uses of each item and the strikes
## stopped; with `replay` (the recording of such a race), the recorded
## inputs drive the karts.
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
	var stopped := _stops(manager)
	var states: Array = []
	var inputs: Array = []
	for i: int in 8:
		inputs.append([])
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(70.0):
		manager.step()
		var tick_states: Array = []
		for i: int in 8:
			tick_states.append(_race.karts[i].capture_state().to_array())
			(inputs[i] as Array).append(manager.get_input(i).copy())
		states.append(tick_states)
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"states": states, "inputs": inputs, "uses": uses, "stopped": stopped.size(), "finished": finished}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_a_race_of_bots_with_the_shield_is_the_same_again_and_when_replayed() -> void:
	var rules := _shield_rules()
	# The Guardian stops a shot in this race with rear aiming enabled.
	var race_seed := 3
	var original: Dictionary = await _record(race_seed, rules)
	gut.p("Utilisations : %s, coups arrêtés : %d" % [original["uses"], original["stopped"]])
	assert_true(original["finished"], "every kart home")
	assert_gt(int(original["stopped"]), 0, "shields stopped strikes")
	for item: ItemDef in rules.items:
		assert_gt(int((original["uses"] as Dictionary).get(item.display_name, 0)), 0, "%s: the bots used it" % item.display_name)
	var again: Dictionary = await _record(race_seed, rules)
	assert_eq(_first_difference(original["states"], again["states"]), -1, "first tick that differs (-1: none)")
	var replayed: Dictionary = await _record(race_seed, rules, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"first tick that differs once the bots are replaced by their inputs (-1: none)")
	assert_eq(replayed["stopped"], original["stopped"], "the same strikes stopped")
