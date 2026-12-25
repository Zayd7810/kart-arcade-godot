extends GutTest
## Cost of a whole race tick (docs §7): driving, bots, contacts, gates,
## standings and items, with 8 and 12 karts, on the grey circuit and on the
## limits circuit (branch, two-way road, patches, jumps, pendulum). The
## figures are printed for the record; the bounds only catch a blow-up, since
## the real budget is measured on the phone.

const Lab := preload("res://tests/support/race_lab.gd")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")
const LOOPING: TrackDef = preload("res://tracks/essai_looping.tres")

const MEASURED_TICKS: int = 900
## Ticks measured on the limits circuit: 80 s, long enough for the last
## Medium bot to go past the pendulum (973 m) once.
const RACE_TICKS: int = 4800
## Around the pendulum, from where bots start watching it to just past it:
## the stretch where they work out where the ball will be.
const PENDULUM_BEFORE: float = 70.0
const PENDULUM_AFTER: float = 10.0


func _milliseconds_per_tick(kart_count: int) -> float:
	var race := Lab.build(self, Lab.bots(kart_count, Lab.MEDIUM), 4, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race()
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()
	# The pack at its thickest: the first seconds after the start.
	var started := Time.get_ticks_usec()
	for tick: int in MEASURED_TICKS:
		manager.step()
	var cost := (Time.get_ticks_usec() - started) / 1000.0 / MEASURED_TICKS
	race.dispose()
	await wait_physics_frames(2)
	return cost


## The first RACE_TICKS of a race of `kart_count` Medium bots on `circuit`,
## with items: [ms per tick over the first MEASURED_TICKS (the pack), ms per
## tick over all of them, ms per tick over the ticks when at least one kart
## is near the pendulum (NAN without any), the number of ticks near the
## pendulum]. `pendulum_at`: where to count "near" from, even when `circuit`
## has no pendulum. (The slowest tick is not kept: on a shared machine it
## mostly measures the machine.)
func _whole_race(kart_count: int, circuit: TrackDef, pendulum_at: float) -> Array[float]:
	var race := Lab.build(self, Lab.bots(kart_count, Lab.MEDIUM), 4, Lab.ITEMS, circuit)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race()
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()
	var length := race.track.path.total_length
	var pack := 0
	var total := 0
	var near := 0
	var near_ticks := 0
	var ticks := 0
	while manager.phase == RaceManager.Phase.RACING and ticks < RACE_TICKS:
		var close := false
		for i: int in kart_count:
			var gap := wrapf(pendulum_at - manager.track_distance(i), -length * 0.5, length * 0.5)
			if gap > -PENDULUM_AFTER and gap < PENDULUM_BEFORE:
				close = true
				break
		var started := Time.get_ticks_usec()
		manager.step()
		var spent := Time.get_ticks_usec() - started
		total += spent
		if ticks < MEASURED_TICKS:
			pack += spent
		if close:
			near += spent
			near_ticks += 1
		ticks += 1
	race.dispose()
	await wait_physics_frames(2)
	var near_cost: float = near / 1000.0 / near_ticks if near_ticks > 0 else NAN
	return [pack / 1000.0 / mini(ticks, MEASURED_TICKS), total / 1000.0 / ticks, near_cost,
			float(near_ticks)]


func test_a_race_of_twelve_costs_far_less_than_a_tick() -> void:
	var eight: float = await _milliseconds_per_tick(8)
	var twelve: float = await _milliseconds_per_tick(12)
	gut.p("Course complète sur PC : %.3f ms par tick pour 8 karts, %.3f ms pour 12 (un tick dure 16,7 ms)"
			% [eight, twelve])
	assert_lt(twelve, 6.0, "12 karts must cost far less than a 16.7 ms tick on PC")


## The limits circuit with its pendulum, and the same circuit without it:
## what the bots' reckoning of the ball and the ball's contacts cost,
## measured where it happens.
func test_the_limits_circuit_costs_far_less_than_a_tick() -> void:
	assert_eq(LIMITS.obstacles.size(), 1, "the limits circuit has its pendulum")
	var at := LIMITS.obstacles[0].distance
	var bare := LIMITS.duplicate() as TrackDef
	bare.obstacles = []
	for count: int in [8, 12]:
		var full: Array[float] = await _whole_race(count, LIMITS, at)
		var without: Array[float] = await _whole_race(count, bare, at)
		gut.p(("Circuit des limites, %d karts : départ %.3f ms par tick, 80 premières secondes %.3f ms, "
				+ "près du pendule %.3f ms (sans pendule %.3f ms, %d ticks)")
				% [count, full[0], full[1], full[2], without[2], int(full[3])])
		assert_lt(full[1], 6.0, "the limits circuit must cost far less than a 16.7 ms tick on PC")
		assert_lt(full[2], 6.0, "near the pendulum too")
		assert_gt(full[3], 0.0, "the karts went past the pendulum")


func test_the_looping_circuit_costs_far_less_than_a_tick() -> void:
	for count: int in [8, 12]:
		var race := Lab.build(self, Lab.bots(count, Lab.MEDIUM), 4, null, LOOPING)
		await wait_physics_frames(2)
		var manager := race.manager
		var path := race.track.path
		manager.start_race()
		while manager.phase == RaceManager.Phase.COUNTDOWN:
			manager.step()
		var total := 0
		var ticks := 0
		var holding := PackedInt32Array()
		while manager.is_racing() and ticks < RACE_TICKS:
			var on_holding_road := false
			for i: int in count:
				if path.holds(path.segment_at(manager.track_distance(i))):
					on_holding_road = true
					break
			var started := Time.get_ticks_usec()
			manager.step()
			var spent := Time.get_ticks_usec() - started
			total += spent
			ticks += 1
			if on_holding_road:
				holding.append(spent)
		race.dispose()
		await wait_physics_frames(2)
		assert_false(holding.is_empty(), "the karts reached the holding road")
		if holding.is_empty():
			continue
		holding.sort()
		var mean := total / 1000.0 / ticks
		# Ignore isolated scheduler interruptions, as in the pendulum test.
		var p99 := holding[ceili(holding.size() * 0.99) - 1] / 1000.0
		gut.p("Essai du looping, %d karts : %.3f ms par tick, 99e centile sur la route qui retient %.3f ms (%d ticks)" % [
			count, mean, p99, holding.size()])
		assert_lt(mean, 6.0, "mean cost on PC")
		assert_lt(p99, 6.0, "99% of the ticks on the holding road cost far less than 16.7 ms")
