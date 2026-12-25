extends GutTest
## The socket common to items and ultis ("la prise", docs §5.3) on the grey
## circuit: a power goes off brick after brick; at once, after a charge
## that a hit wastes, or again every so often; its bricks reach the kart
## itself, the karts around it, all the others or those ahead; every effect
## on another kart goes through one gate, where its defences answer
## (untouchable, a guard: here a test brick, as the shield of a later
## character will be); effects under way are counted down in the karts'
## state. Ideas of the user's list that the socket makes plain files are
## built here from data only (a trail of traps, an explosion round oneself,
## a slippery road for the others). And a race of bots with powers of every
## timing stays the same with the same seed, and when replayed.
## Karts are put by hand and the race runs without laps, as in test_items.

const Lab := preload("res://tests/support/race_lab.gd")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")


func test_point_contacts_match_the_capsule_at_its_sides_ends_and_height_limit() -> void:
	var powers := RacePowers.new()
	var kart: Kart = autofree(Kart.new())
	kart.stats = KartStats.new()
	kart.state.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(23.0, 1.0, -30.0))
	var xform := kart.state.transform
	var centre := Vector2(xform.origin.x, xform.origin.z)
	var axis := Vector2(-xform.basis.z.x, -xform.basis.z.z).normalized()
	var radius := RaceItems.BOX_RADIUS
	for size: Vector3 in [Vector3(1.4, 1.0, 2.8), Vector3(1.4, 1.0, 1.4)]:
		kart.stats.chassis_size = size
		var half := (size.z - size.x) * 0.5
		var reach := radius + size.x * 0.5
		for offset: Vector2 in [Vector2.ZERO, axis * (half + reach - 0.001), axis * (half + reach + 0.001),
				axis.orthogonal() * (reach - 0.001), axis.orthogonal() * (reach + 0.001)]:
			var point := centre + offset
			var closest := KartContacts.closest_points(point, point, centre - axis * half, centre + axis * half)
			var expected := closest[0].distance_to(closest[1]) < reach
			var on_level := Vector3(point.x, xform.origin.y, point.y)
			assert_eq(powers.touches(kart, on_level, on_level, radius), expected)
			var above := on_level + Vector3.UP * (RacePowers.HEIGHT_CLEARANCE + 0.01)
			assert_false(powers.touches(kart, above, above, radius))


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


## A guard for the tests, as the shield of a later character will be: while
## it lasts on the kart that used it, it stops the first strike, then ends.
class Guard:
	extends PowerEffect

	func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
		powers.add_lasting(index, power, self, Simulation.ticks(10.0), index)

	func guard(powers: RacePowers, victim: int, running: RunningEffect, _strike: RacePowers.Strike) -> bool:
		running.count += 1
		powers.end_effect(victim, running)
		return true

	func protects() -> bool:
		return true


var _race: Lab.Race
var _drivers: Array[Driver] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


## `count` karts driven by hand on the grey circuit, racing with no laps to
## count, with `rules` for the items (none by default).
func _powers_race(count: int, rules: ItemRules = Lab.ITEMS) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		var driver := Driver.new()
		_drivers.append(driver)
		slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver))
	_race = Lab.build(self, slots, 1, rules)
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


func _power(effects: Array[PowerEffect], charge: float = 0.0, name: String = "Essai") -> ItemDef:
	var power := ItemDef.new()
	power.display_name = name
	power.effects = effects
	power.charge_time = charge
	return power


func _lever(target: RacePowers.Target, levers: KartLevers, duration: float = 2.0, radius: float = 10.0) -> LeverEffect:
	var lever := LeverEffect.new()
	lever.target = target
	lever.levers = levers
	lever.duration = duration
	lever.radius = radius
	return lever


func _boost(seconds: float) -> BoostEffect:
	var boost := BoostEffect.new()
	boost.duration = seconds
	return boost


func _untouchable() -> KartLevers:
	var levers := KartLevers.new()
	levers.untouchable = true
	return levers


func _slippery() -> KartLevers:
	var levers := KartLevers.new()
	levers.grip_factor = 0.3
	return levers


## The lasting effects of brick `effect` on kart `index`.
func _lasting(index: int, effect: PowerEffect) -> Array[RunningEffect]:
	var found: Array[RunningEffect] = []
	for running: RunningEffect in _race.karts[index].state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect == effect:
			found.append(running)
	return found


# --- Going off -----------------------------------------------------------------

func test_a_power_goes_off_brick_after_brick_at_a_fresh_press() -> void:
	var manager: RaceManager = await _powers_race(1)
	_put(0, 10.0)
	# The Fonceur's ulti as a file: a boost and, as long, faster and untouchable.
	var levers := _untouchable()
	levers.speed_factor = 1.1
	var lever := _lever(RacePowers.Target.SELF, levers, 3.0)
	lever.aura_color = Color(1.0, 0.9, 0.2, 0.4)
	var dash := _power([_boost(3.0), lever])
	_give(0, dash)
	var used: Array[PowerDef] = []
	manager.items.item_used.connect(func(_slot: int, item: ItemDef) -> void: used.append(item))
	_drivers[0].input.use_item = true
	_ticks(2)
	var kart := _race.karts[0]
	assert_eq(used, [dash] as Array[PowerDef], "one press, one use")
	assert_true(kart.is_boosting(), "the boost brick")
	assert_true(kart.levers().untouchable and kart.levers().speed_factor == 1.1, "and the lever brick")
	assert_true(manager.powers.is_protected(0))
	assert_eq(_lasting(0, lever).size(), 1)
	assert_eq(_lasting(0, lever)[0].source, 0, "from itself")


func test_a_charge_shows_then_sets_the_power_off_at_its_end() -> void:
	var manager: RaceManager = await _powers_race(1)
	_put(0, 10.0)
	var powers := manager.powers
	var charged := _power([_boost(1.0)], 0.5)
	_give(0, charged)
	_press(0)
	var kart := _race.karts[0]
	assert_not_null(powers.charging(0), "charging, for all to see (it is in the kart's state)")
	assert_same(powers.charging(0).power, charged)
	assert_false(kart.is_boosting(), "nothing yet")
	assert_false(powers.can_fire(0), "no other power while charging")
	_ticks(Simulation.ticks(0.5) - 2)
	assert_false(kart.is_boosting(), "still charging")
	_ticks(1)
	assert_true(kart.is_boosting(), "it went off 0.5 s after the press")
	assert_null(powers.charging(0))
	assert_true(powers.can_fire(0))


func test_a_hit_during_the_charge_wastes_the_power() -> void:
	var manager: RaceManager = await _powers_race(1)
	_put(0, 10.0)
	_give(0, _power([_boost(1.0)], 0.5))
	_press(0)
	_ticks(10)
	_race.karts[0].spin_out(Simulation.ticks(0.5))
	assert_null(manager.powers.charging(0), "the hit broke the charge")
	_steps(1.0)
	assert_false(_race.karts[0].is_boosting(), "and nothing went off")
	assert_null(manager.items.held[0], "the item is gone all the same")


func test_the_trail_of_traps_is_a_file_a_brick_fired_again_every_so_often() -> void:
	# The Semeur's ulti: a trap behind every 0.4 s for 3 s, each one short-lived.
	var manager: RaceManager = await _powers_race(1)
	var trap := HazardEffect.new()
	trap.launch = HazardEffect.Launch.BEHIND
	trap.lifetime = 10.0
	trap.repeat_for = 3.0
	trap.repeat_every = 0.4
	# Held at half its top speed (a lever), so that it goes at a steady
	# speed down the start straight.
	var slow := KartLevers.new()
	slow.speed_factor = 0.5
	_put(0, 5.0)
	manager.powers.fire(0, _power([_lever(RacePowers.Target.SELF, slow, 10.0)]))
	var speed := KartStats.new().max_speed * 0.5
	_set_speed(0, speed)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	_give(0, _power([trap], 0.0, "Semeur"))
	_press(0)
	_steps(3.5)
	var hazards := manager.powers.hazards
	assert_eq(hazards.size(), 8, "at once, then every 0.4 s while 3 s last")
	var path := _race.track.path
	for k: int in range(1, hazards.size()):
		var gap := path.closest_distance(hazards[k].position) - path.closest_distance(hazards[k - 1].position)
		assert_almost_eq(gap, speed * 0.4, 0.2, "trap %d: 0.4 s of driving after the one before" % k)
	_steps(1.0)
	assert_eq(manager.powers.hazards.size(), 8, "no more once the 3 s are over")


func test_a_brick_that_repeats_stops_at_a_hit_when_a_hit_ends_it() -> void:
	var manager: RaceManager = await _powers_race(1)
	var trap := HazardEffect.new()
	trap.launch = HazardEffect.Launch.BEHIND
	trap.repeat_for = 3.0
	trap.repeat_every = 0.4
	trap.ends_on_hit = true
	_put(0, 10.0)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	_give(0, _power([trap]))
	_press(0)
	_drivers[0].input.use_item = false
	_steps(1.0)
	var dropped := manager.powers.hazards.size()
	_race.karts[0].spin_out(Simulation.ticks(0.5))
	_steps(2.5)
	assert_eq(manager.powers.hazards.size(), dropped, "the hit stopped it")


func test_an_explosion_round_oneself_is_a_file_a_charge_then_a_blast_where_the_kart_is() -> void:
	var manager: RaceManager = await _powers_race(3)
	var hits := _hits(manager)
	var exploded := [0]
	manager.powers.hazard_exploded.connect(func(_hazard: RacePowers.Hazard) -> void: exploded[0] += 1)
	var blast := HazardEffect.new()
	blast.launch = HazardEffect.Launch.HERE
	blast.lifetime = 0.0
	blast.blast_radius = 4.0
	blast.owner_safe_time = 1.0
	_put(0, 40.0)
	_put(1, 40.0, 3.0)
	_put(2, 50.0)
	_give(0, _power([blast], 0.5, "Explosion"))
	_press(0)
	_ticks(Simulation.ticks(0.5) - 2)
	assert_eq(exploded[0], 0, "the charge first: time to get away")
	_ticks(2)
	assert_eq(exploded[0], 1, "then it goes off")
	assert_eq(hits, [[1, 0]], "the kart beside it, not the one 10 m away, nor the thrower")
	assert_true(_race.karts[1].is_spinning())
	assert_false(_race.karts[0].is_spinning())


# --- Targets and the gate ------------------------------------------------------

func test_bricks_reach_the_kart_itself_those_around_all_the_others_or_those_ahead() -> void:
	var manager: RaceManager = await _powers_race(4)
	var powers := manager.powers
	_put(0, 30.0)
	_put(1, 35.0, 2.0)
	_put(2, 90.0)
	_put(3, 140.0)
	var standings := Standings.new(manager.checkpoints, 1, 4, 0)
	standings.places = PackedInt32Array([3, 2, 4, 1])
	manager.progress = standings
	var targets := func(target: RacePowers.Target) -> Array[int]:
		var found: Array[int] = []
		found.assign(powers.targets(0, target, 8.0))
		return found
	assert_eq(targets.call(RacePowers.Target.SELF), [0] as Array[int])
	assert_eq(targets.call(RacePowers.Target.AROUND), [1] as Array[int], "within 8 m")
	assert_eq(targets.call(RacePowers.Target.OTHERS), [1, 2, 3] as Array[int])
	assert_eq(targets.call(RacePowers.Target.AHEAD), [1, 3] as Array[int], "2nd and 1st, kart 0 being 3rd")
	var hits := _hits(manager)
	var rain := _lever(RacePowers.Target.AHEAD, _slippery())
	powers.fire(0, _power([rain]))
	assert_eq(hits, [[1, 0], [3, 0]], "an effect on others goes through the gate, told like a hit")
	for i: int in 4:
		assert_eq(_lasting(i, rain).size(), 1 if i in [1, 3] else 0, "kart %d" % i)
	assert_eq(_race.karts[1].levers().grip_factor, 0.3, "a slippery road for those ahead")
	assert_eq(_lasting(1, rain)[0].source, 0, "sent by kart 0")
	standings.done = [3]
	assert_eq(targets.call(RacePowers.Target.OTHERS), [1, 2] as Array[int], "never a kart that has finished")


func test_an_untouchable_kart_lets_hazards_and_attacks_through() -> void:
	var manager: RaceManager = await _powers_race(3)
	var hits := _hits(manager)
	_put(0, 5.0, 2.0)
	_put(1, 25.0, 2.0)
	_put(2, 45.0, 2.5)
	manager.powers.fire(1, _power([_lever(RacePowers.Target.SELF, _untouchable(), 5.0)]))
	_give(0, PROJECTILE)
	_press(0)
	_steps(1.5)
	assert_eq(hits, [[2, 0]], "the projectile went through kart 1 and hit kart 2")
	assert_false(_race.karts[1].is_spinning())
	var rain := _lever(RacePowers.Target.OTHERS, _slippery())
	manager.powers.fire(0, _power([rain]))
	assert_eq(_lasting(1, rain).size(), 0, "nothing lands on it")
	assert_eq(_lasting(2, rain).size(), 1, "on the others it does")


func test_a_guard_stops_the_first_strike_then_ends_whatever_the_attack() -> void:
	var manager: RaceManager = await _powers_race(2)
	var powers := manager.powers
	var hits := _hits(manager)
	var stopped: Array = []
	powers.strike_stopped.connect(func(slot: int, by: int) -> void: stopped.append([slot, by]))
	_put(0, 5.0, 2.0)
	_put(1, 30.0, 2.0)
	var guard := Guard.new()
	powers.fire(1, _power([guard]))
	assert_true(powers.is_protected(1), "the bots see it is shielded")
	_give(0, PROJECTILE)
	_press(0)
	_steps(1.5)
	assert_eq(stopped, [[1, 0]], "the guard stopped the projectile")
	assert_eq(hits, [], "nothing landed")
	assert_eq(powers.hazards.size(), 0, "and the projectile is gone")
	assert_eq(_lasting(1, guard).size(), 0, "the guard is spent")
	assert_false(powers.is_protected(1))
	powers.fire(1, _power([guard]))
	var rain := _lever(RacePowers.Target.OTHERS, _slippery())
	powers.fire(0, _power([rain]))
	assert_eq(stopped.size(), 2, "an attack of another kind is stopped the same way, at the same gate")
	assert_eq(_lasting(1, rain).size(), 0)
	powers.fire(0, _power([rain]))
	assert_eq(hits, [[1, 0]], "with the guard spent, the next one lands")


# --- Memory ----------------------------------------------------------------------

func test_a_lasting_effect_counts_down_in_the_kart_state_and_is_renewed_by_the_longer() -> void:
	var manager: RaceManager = await _powers_race(1)
	_put(0, 10.0)
	var lever := _lever(RacePowers.Target.SELF, _slippery(), 1.0)
	var power := _power([lever])
	manager.powers.fire(0, power)
	var running := _lasting(0, lever)[0]
	assert_eq(running.ticks_left, Simulation.ticks(1.0))
	_ticks(Simulation.ticks(1.0) - 1)
	assert_eq(_lasting(0, lever).size(), 1, "still there a tick before its end")
	assert_eq(_race.karts[0].levers().grip_factor, 0.3)
	_ticks(1)
	assert_eq(_lasting(0, lever).size(), 0, "gone after exactly its time")
	assert_eq(_race.karts[0].levers().grip_factor, 1.0, "the levers back to neutral")
	manager.powers.fire(0, power)
	_steps(0.5)
	manager.powers.fire(0, power)
	assert_eq(_lasting(0, lever).size(), 1, "given again: one effect")
	assert_eq(_lasting(0, lever)[0].ticks_left, Simulation.ticks(1.0), "lasting the longer of the two")


func test_free_driving_again_ends_every_effect_under_way() -> void:
	var manager: RaceManager = await _powers_race(1)
	_put(0, 10.0)
	manager.powers.fire(0, _power([_lever(RacePowers.Target.SELF, _slippery(), 30.0)]))
	assert_eq(_race.karts[0].state.effects.size(), 1)
	manager.end_race()
	assert_eq(_race.karts[0].state.effects.size(), 0, "nothing left to count them down")
	assert_false(manager.powers.is_active())


## Items for a race of bots, one per family and one per timing of the
## socket: a trail of traps (repeat), an explosion round oneself (charge),
## a dash, faster and untouchable for a while (lasting levers).
func _timing_rules() -> ItemRules:
	var trap := HazardEffect.new()
	trap.launch = HazardEffect.Launch.BEHIND
	trap.lifetime = 6.0
	trap.repeat_for = 2.0
	trap.repeat_every = 0.4
	var sower := _power([trap], 0.0, "Semeur")
	sower.family = ItemDef.Family.DEFENCE
	sower.bot_moment = PowerDef.BotMoment.KART_BEHIND
	var blast := HazardEffect.new()
	blast.launch = HazardEffect.Launch.HERE
	blast.lifetime = 0.0
	blast.blast_radius = 5.0
	var explosion := _power([blast], 0.5, "Explosion")
	explosion.family = ItemDef.Family.ATTACK
	explosion.bot_moment = PowerDef.BotMoment.KART_AHEAD
	var levers := _untouchable()
	levers.speed_factor = 1.1
	var dash := _power([_boost(2.0), _lever(RacePowers.Target.SELF, levers, 2.0)], 0.0, "Fonceur")
	var rules := ItemRules.new()
	rules.items.assign([sower, explosion, dash])
	return rules


## Every kart's state after every tick of a one-lap race of 8 bots with
## `rules`, the inputs they got, and the uses of each item; with `replay`
## (the recording of such a race), the recorded inputs drive the karts.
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
	return {"states": states, "inputs": inputs, "uses": uses, "finished": finished}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_a_race_with_powers_of_every_timing_is_the_same_again_and_when_replayed() -> void:
	var rules := _timing_rules()
	var original: Dictionary = await _record(21, rules)
	gut.p("Utilisations : %s" % [original["uses"]])
	assert_true(original["finished"], "every kart home")
	for item: ItemDef in rules.items:
		assert_gt(int((original["uses"] as Dictionary).get(item.display_name, 0)), 0, "%s: the bots used it" % item.display_name)
	var again: Dictionary = await _record(21, rules)
	assert_eq(_first_difference(original["states"], again["states"]), -1, "first tick that differs (-1: none)")
	var replayed: Dictionary = await _record(21, rules, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"first tick that differs once the bots are replaced by their inputs (-1: none)")
