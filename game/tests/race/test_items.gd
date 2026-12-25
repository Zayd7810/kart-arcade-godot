extends GutTest
## Items on the grey circuit (docs §5.3): boxes, the draw (family by place
## or by the box's colour, the item from the kart's deck, strong versions
## behind the leader), the decks dealt to the bots, the turbo,
## the projectile that runs along the road, the trap left behind, the back
## ball, the bomb thrown ahead, the all-terrain turbo, their strong
## versions, hits, and a new item made of data only. Karts are driven by
## hand-set inputs and put where each test needs them; the race runs
## without laps (no gates), so that only the items are at play, and
## standings, when a test needs them, are set by hand.

const Lab := preload("res://tests/support/race_lab.gd")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const BALL: ItemDef = preload("res://items/objets/boule_arriere.tres")
const BOMB: ItemDef = preload("res://items/objets/bombe.tres")
const ALL_TERRAIN: ItemDef = preload("res://items/objets/turbo_tout_terrain.tres")
const CLASSIC: ItemDeck = preload("res://items/decks/classique.tres")
const HEDGEHOG: ItemDeck = preload("res://items/decks/herisson.tres")


## Drives with whatever input the test sets.
class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


## Standings set by the test: places and gaps to the leader. It books
## nothing, so karts put by hand cross no gate.
class Standings:
	extends RaceProgress
	var gaps := PackedFloat64Array()

	func update(_tick: int, _from: PackedVector3Array, _to: PackedVector3Array,
			_along: PackedFloat64Array, _driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
		return PackedInt32Array()

	func gap_to_leader(index: int) -> float:
		return gaps[index]


var _race: Lab.Race
var _drivers: Array[Driver] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


## `count` karts driven by hand on the grey circuit, items on, racing with
## no laps to count.
func _items_race(count: int, race_seed: int = 1, kind: PlayerSlot.Kind = PlayerSlot.Kind.BOT) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		var driver := Driver.new()
		_drivers.append(driver)
		slots.append(PlayerSlot.new(i, kind, driver, i + 1 if kind == PlayerSlot.Kind.LOCAL_HUMAN else 0))
	_race = Lab.build(self, slots, race_seed, Lab.ITEMS)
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


## Kart `index` already going `speed` the way it points.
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


func _steps(seconds: float) -> void:
	for i: int in Simulation.ticks(seconds):
		_race.manager.step()


## One press of the item button, released at the next tick.
func _press(index: int) -> void:
	_drivers[index].input.use_item = true
	_race.manager.step()
	_drivers[index].input.use_item = false


## Places (by kart) and gaps to the leader in seconds, from now on.
func _standings(manager: RaceManager, places: Array[int], gaps: Array[float]) -> void:
	var standings := Standings.new(manager.checkpoints, 1, places.size(), 0)
	standings.places = PackedInt32Array(places)
	standings.gaps = PackedFloat64Array(gaps)
	manager.progress = standings


## Puts kart k in front of box k of the first row, `before` metres short
## of it, full throttle ahead.
func _line_up_on_boxes(count: int, before: float = 12.0) -> void:
	var definition := _race.track.definition
	var row: float = definition.item_rows[0]
	for k: int in count:
		_put(k, row - before, (k - (definition.item_row_boxes - 1) * 0.5) * definition.item_box_spacing)
		_drivers[k].input = KartInput.create(1.0, 0.0, 0.0)


func _hits(manager: RaceManager) -> Array:
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))
	return hits


# --- Boxes and the draw ----------------------------------------------------------

func test_rows_of_boxes_stand_over_the_road() -> void:
	var manager: RaceManager = await _items_race(1)
	var items := manager.items
	var definition := _race.track.definition
	assert_eq(items.box_positions.size(), definition.item_rows.size() * definition.item_row_boxes)
	var path := _race.track.path
	for position: Vector3 in items.box_positions:
		var along := path.closest_distance(position)
		assert_lt(absf(path.lateral_offset(position, along)), definition.road_width * 0.5, "on the road")
		var hit := _race.track.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(position, position + Vector3.DOWN * 3.0, PhysicsLayers.WORLD))
		assert_false(hit.is_empty(), "ground under it")
		assert_almost_eq((hit["position"] as Vector3).y, 0.0, 0.05, "the road itself, not a ramp")


func test_driving_through_a_box_draws_an_item_usable_after_the_roulette() -> void:
	var manager: RaceManager = await _items_race(1)
	var items := manager.items
	var row: float = _race.track.definition.item_rows[0]
	var lane := _race.track.definition.item_box_spacing * 0.5
	_put(0, row - 12.0, lane)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	var drawn := [-1]
	items.box_taken.connect(func(_slot: int, _box: int) -> void: drawn[0] = manager.tick)
	while drawn[0] < 0 and manager.tick < Simulation.ticks(5.0):
		manager.step()
	assert_gte(drawn[0], 0, "the box was taken")
	assert_true(items.is_drawing(0), "the roulette runs")
	assert_null(items.usable_item(0), "nothing to use yet")
	var taken := 0
	for box: int in items.box_positions.size():
		if not items.is_box_there(box):
			taken += 1
	assert_eq(taken, 1, "one box went")
	_steps(Lab.ITEMS.roulette_time)
	assert_not_null(items.usable_item(0), "the item is in hand once the roulette is over")
	assert_true(Lab.ITEMS.items.has(items.usable_item(0)))
	_steps(Lab.ITEMS.box_respawn_time)
	for box: int in items.box_positions.size():
		assert_true(items.is_box_there(box), "the box is back")


func test_box_index_preserves_slot_priority_and_live_changes_after_a_pickup() -> void:
	var manager := await _items_race(2)
	var items := manager.items
	var start := Vector3(23.99, 1.0, 0.0)
	var next := Vector3(-100.0, 1.0, 0.0)
	items.box_positions = PackedVector3Array([start + Vector3.RIGHT, next])
	items.box_back_ticks = PackedInt32Array([0, 0])
	for kart: Kart in _race.karts:
		kart.place(Transform3D(Basis.IDENTITY, start))
	var pickups: Array[Vector2i] = []
	var second := _race.karts[1]
	items.box_taken.connect(func(slot: int, box: int) -> void:
		pickups.append(Vector2i(slot, box))
		if box == 0:
			second.place(Transform3D(Basis.IDENTITY, next))
	)
	items.update()
	assert_eq(pickups, [Vector2i(0, 0), Vector2i(1, 1)])


func test_oversized_chassis_still_reaches_a_box_outside_the_indexed_radius() -> void:
	var manager := await _items_race(1)
	var kart := _race.karts[0]
	kart.stats.chassis_size = Vector3(1.2, 0.5, 16.0)
	kart.place(Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, -4.1)))
	var items := manager.items
	items.box_positions = PackedVector3Array([Vector3(0.0, 1.0, 2.0)])
	items.box_back_ticks = PackedInt32Array([0])
	items.update()
	assert_false(items.is_box_there(0))


func test_a_box_draws_the_race_seeds_first_three_numbers_and_no_more() -> void:
	for colours: bool in [false, true]:
		for race_seed: int in [3, 8, 21]:
			var manager: RaceManager = await _items_race(1, race_seed)
			# With a deck on some seeds: it changes where the item is drawn
			# from, never how many numbers.
			var deck: ItemDeck = CLASSIC if race_seed != 8 else null
			manager.slots[0].deck = deck
			if colours:
				manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR
			var row: float = _race.track.definition.item_rows[0]
			_put(0, row - 12.0, _race.track.definition.item_box_spacing * 0.5)
			_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
			var boxes: Array[int] = []
			manager.items.box_taken.connect(func(_slot: int, box: int) -> void: boxes.append(box))
			_steps(3.0)
			var rng := RandomNumberGenerator.new()
			rng.seed = race_seed
			var family_roll := rng.randf()
			var item_roll := rng.randf()
			var strong_roll := rng.randf()
			var family := manager.items.box_family(boxes[0]) if colours \
					else ItemRules.pick_family(Lab.ITEMS.family_weights(1, 1), family_roll)
			var label := "seed %d, %s" % [race_seed, "colours" if colours else "place"]
			assert_same(manager.items.held[0], Lab.ITEMS.draw(family, item_roll, strong_roll, 1, 0.0, deck), label)
			assert_eq(manager.roll_unit(), rng.randf(), label + ": three numbers drawn, no more")
			after_each()
			await wait_physics_frames(2)


func test_with_colours_each_box_gives_its_own_family_whatever_the_place() -> void:
	var manager: RaceManager = await _items_race(4)
	var items := manager.items
	var definition := _race.track.definition
	for box: int in items.box_positions.size():
		assert_eq(items.box_family(box), -1, "mystery boxes by default")
	items.family_choice = RaceItems.FamilyChoice.BY_COLOUR
	# Kart 0 leads; the others are far behind, last of all on the right.
	_standings(manager, [1, 2, 3, 4], [0.0, 3.0, 8.0, 20.0])
	_line_up_on_boxes(4)
	_steps(3.0)
	for k: int in 4:
		assert_eq(items.box_family(k), definition.box_family(0, k))
		assert_not_null(items.held[k], "kart %d took its box" % k)
		assert_eq(items.held[k].family, definition.box_family(0, k), "box %d gives its colour's family" % k)


func test_each_kart_gets_items_of_its_own_deck_from_the_box_of_each_colour() -> void:
	# The first row is, from left to right, defence, boost, boost, attack.
	var given: Dictionary[String, Array] = {}
	for deck: ItemDeck in [CLASSIC, HEDGEHOG]:
		var names: Array[String] = []
		for race_seed: int in [2, 5, 9]:
			var manager: RaceManager = await _items_race(4, race_seed)
			manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR
			for slot: PlayerSlot in manager.slots:
				slot.deck = deck
			# Nobody behind the leader: normal versions only.
			_standings(manager, [1, 2, 3, 4], [0.0, 0.0, 0.0, 0.0])
			_line_up_on_boxes(4)
			_steps(3.0)
			for k: int in 4:
				var item := manager.items.held[k]
				assert_not_null(item, "%s: kart %d took its box" % [deck.display_name, k])
				assert_has(deck.items_of(manager.items.box_family(k) as ItemDef.Family), item,
						"%s: an item of the deck, of the box's family" % deck.display_name)
				names.append(item.display_name)
			after_each()
			await wait_physics_frames(2)
		given[deck.display_name] = names
	assert_eq(given["Classique"].count("Turbo"), 6, "classic: the turbo from every boost box")
	assert_eq(given["Classique"].count("Piège"), 3, "and the trap from every defence box")
	assert_eq(given["Hérisson"].count("Turbo tout-terrain"), 6, "hedgehog: the all-terrain turbo instead")
	assert_eq(given["Hérisson"].count("Nuage"), 3, "and Nuage from every attack box")
	assert_false(given["Hérisson"].has("Projectile"), "never an item out of the deck")


func test_the_roulette_rolls_through_the_deck_only() -> void:
	var manager: RaceManager = await _items_race(1)
	manager.slots[0].deck = HEDGEHOG
	_give(0, BOMB)
	assert_eq(manager.items.roulette_items(0), HEDGEHOG.items(), "mystery boxes: the deck's four items")
	manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR
	_give(0, TRAP)
	assert_eq(manager.items.roulette_items(0), [BALL, BALL.strong_version, TRAP, TRAP.strong_version] as Array[ItemDef],
			"a defence box: both defence items of the deck, both versions")


func test_the_bots_get_the_ready_made_decks_dealt_and_the_players_keep_their_own() -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		var human := i >= 6
		slots.append(PlayerSlot.new(i, PlayerSlot.Kind.LOCAL_HUMAN if human else PlayerSlot.Kind.BOT,
				Driver.new(), i - 5 if human else 0))
	slots[6].deck = HEDGEHOG
	_race = Lab.build(self, slots, 17, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.start_race(1, 23)
	var expected := ItemDeck.deal(Lab.ITEMS.decks, 6, manager.seed_for(RaceManager.DECK_STREAM))
	for i: int in 6:
		assert_same(manager.slots[i].deck, expected[i], "bot %d: dealt from the race seed" % i)
	assert_same(manager.slots[6].deck, HEDGEHOG, "player 1 keeps the deck chosen")
	assert_null(manager.slots[7].deck, "player 2 too, none here")
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	assert_eq(manager.roll_unit(), rng.randf(), "the shared generator untouched by the deal")
	var first := manager.slots.map(func(slot: PlayerSlot) -> ItemDeck: return slot.deck)
	manager.start_race(1, 23)
	assert_eq(manager.slots.map(func(slot: PlayerSlot) -> ItemDeck: return slot.deck), first, "the same seed, the same deal")
	manager.start_race(1, 24)
	var again: Array[ItemDeck] = []
	for i: int in 6:
		again.append(manager.slots[i].deck)
	assert_eq(again, ItemDeck.deal(Lab.ITEMS.decks, 6, manager.seed_for(RaceManager.DECK_STREAM)),
			"a restart deals again, from its own seed")


func test_far_behind_a_box_may_give_the_strong_version_but_never_to_the_leader() -> void:
	var manager: RaceManager = await _items_race(4)
	var always := Lab.ITEMS.duplicate() as ItemRules
	always.strong_chance = 1.0
	always.items = always.items.filter(func(item: ItemDef) -> bool: return item.strong_version != null)
	manager.items.rules = always
	manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR
	# Kart 0 leads although it is as far behind as can be: the leader never
	# gets one. Kart 1 is right behind the leader, kart 2 half the full gap.
	_standings(manager, [1, 2, 3, 4], [30.0, 0.0, always.strong_full_gap * 0.5, 30.0])
	_line_up_on_boxes(4)
	_steps(3.0)
	var strong: Array[bool] = []
	for k: int in 4:
		strong.append(always.is_strong(manager.items.held[k]))
	assert_false(strong[0], "the leader: the normal version")
	assert_false(strong[1], "no gap: the normal version")
	assert_true(strong[3], "far behind, with a chance of one: the strong version")
	var strong_ones: Array[ItemDef] = []
	for item: ItemDef in always.items_of(manager.items.held[3].family):
		strong_ones.append(item.strong_version)
	assert_has(strong_ones, manager.items.held[3], "of an item of its box's family")


func test_who_drives_plays_no_part_in_what_a_box_gives() -> void:
	var given: Array[ItemDef] = []
	for kind: PlayerSlot.Kind in [PlayerSlot.Kind.BOT, PlayerSlot.Kind.LOCAL_HUMAN]:
		var manager: RaceManager = await _items_race(4, 6, kind)
		_standings(manager, [1, 2, 3, 4], [0.0, 2.0, 5.0, 12.0])
		_line_up_on_boxes(4)
		_steps(3.0)
		given.append_array(manager.items.held)
		after_each()
		await wait_physics_frames(2)
	assert_eq(given.slice(0, 4), given.slice(4, 8), "the same items for bots and players in the same spots")


func test_a_kart_with_an_item_in_hand_leaves_the_boxes_to_the_others() -> void:
	var manager: RaceManager = await _items_race(1)
	var row: float = _race.track.definition.item_rows[0]
	_put(0, row - 12.0, _race.track.definition.item_box_spacing * 0.5)
	_give(0, TRAP)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	var taken := [0]
	manager.items.box_taken.connect(func(_slot: int, _box: int) -> void: taken[0] += 1)
	_steps(3.0)
	assert_eq(taken[0], 0, "it went through without taking the box")
	assert_same(manager.items.held[0], TRAP, "the trap is still in hand")
	for box: int in manager.items.box_positions.size():
		assert_true(manager.items.is_box_there(box))


func test_no_items_in_free_driving() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.new(0, PlayerSlot.Kind.BOT, Driver.new())]
	_race = Lab.build(self, slots, 1, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	assert_false(manager.items.is_active(), "no race, no items")
	manager.start_race(1)
	assert_true(manager.items.is_active())
	assert_eq(manager.items.box_positions.size(), 12, "boxes on the track for the race")
	manager.end_race()
	assert_false(manager.items.is_active(), "given up: gone again")
	assert_eq(manager.items.box_positions.size(), 0)


# --- Using items -----------------------------------------------------------------

func test_the_turbo_boosts_at_once_and_is_gone() -> void:
	var manager: RaceManager = await _items_race(1)
	_put(0, 10.0)
	_give(0, TURBO)
	_press(0)
	assert_true(_race.karts[0].is_boosting())
	assert_almost_eq(_race.karts[0].state.boost_ticks, Simulation.ticks(TURBO.boost_time()), 1)
	assert_null(manager.items.held[0], "used up")


func test_holding_the_button_uses_one_item_per_press() -> void:
	var manager: RaceManager = await _items_race(1)
	_put(0, 10.0)
	var triple := TURBO.duplicate() as ItemDef
	triple.uses = 3
	_give(0, triple)
	var uses := [0]
	manager.items.item_used.connect(func(_slot: int, _item: ItemDef) -> void: uses[0] += 1)
	_drivers[0].input.use_item = true
	_steps(2.0)
	assert_eq(uses[0], 1, "held down: one use")
	assert_eq(manager.items.uses_left[0], 2)
	_drivers[0].input.use_item = false
	manager.step()
	_press(0)
	assert_eq(uses[0], 2, "pressed again: another")


func test_a_kart_spinning_out_cannot_use_its_item() -> void:
	var manager: RaceManager = await _items_race(1)
	_put(0, 10.0)
	_give(0, TURBO)
	_race.karts[0].spin_out(Simulation.ticks(1.0))
	_press(0)
	assert_same(manager.items.held[0], TURBO, "still in hand")


func test_the_projectile_hits_the_kart_ahead_in_line() -> void:
	var manager: RaceManager = await _items_race(2)
	var hits := _hits(manager)
	_put(0, 5.0, 2.0)
	_put(1, 40.0, 2.5)
	_give(0, PROJECTILE)
	_press(0)
	assert_eq(manager.powers.hazards.size(), 1, "it is on its way")
	assert_null(manager.items.held[0])
	_steps(1.5)
	assert_eq(hits, [[1, 0]], "kart 1 hit by kart 0")
	assert_true(_race.karts[1].is_spinning())
	assert_eq(manager.powers.hazards.size(), 0, "gone with the hit")


func test_a_kart_off_the_projectile_line_is_missed() -> void:
	var manager: RaceManager = await _items_race(2)
	var hits := _hits(manager)
	_put(0, 5.0, -4.0)
	_put(1, 40.0, 4.0)
	_give(0, PROJECTILE)
	_press(0)
	_steps(PROJECTILE.hazard().lifetime + 0.1)
	assert_eq(hits, [], "it runs along its own line")
	assert_eq(manager.powers.hazards.size(), 0, "and is gone after its time")


func test_the_projectile_runs_along_the_road_through_a_turn_at_its_speed() -> void:
	var manager: RaceManager = await _items_race(1)
	var path := _race.track.path
	var road_half := _race.track.definition.road_width * 0.5
	# Turn 1 (right, 35 m of radius) runs from 70 to 125 m: sent from just
	# before it, on the inside of the turn.
	_put(0, 55.0, 4.0)
	_give(0, PROJECTILE)
	_press(0)
	var hazard: RacePowers.Hazard = manager.powers.hazards[0]
	var steps := PackedFloat64Array()
	var widest := 0.0
	for i: int in Simulation.ticks(2.0):
		manager.step()
		if manager.powers.hazards.is_empty():
			break
		steps.append(Vector2(hazard.position.x - hazard.previous.x, hazard.position.z - hazard.previous.z).length())
		widest = maxf(widest, absf(path.lateral_offset(hazard.position, hazard.along)))
	assert_gt(hazard.along, 125.0, "out of the turn")
	assert_lt(widest, road_half, "on the road all the way")
	var expected := PROJECTILE.hazard().speed * Simulation.DT
	var total := 0.0
	for step: float in steps:
		# A step across the start or the end of the turn is a little off.
		assert_almost_eq(step, expected, expected * 0.15, "steady speed, inside the turn as well")
		total += step
	assert_almost_eq(total / steps.size(), expected, expected * 0.02, "on average, its very speed")


func test_the_trap_lies_behind_and_spins_the_kart_that_drives_into_it() -> void:
	var manager: RaceManager = await _items_race(2)
	var hits := _hits(manager)
	_put(0, 40.0, 1.0)
	_put(1, 15.0, 1.0)
	_give(0, TRAP)
	_press(0)
	assert_eq(manager.powers.hazards.size(), 1)
	var trap: RacePowers.Hazard = manager.powers.hazards[0]
	var kart_position := _race.karts[0].state.transform.origin
	assert_lt(_race.track.path.closest_distance(trap.position), _race.track.path.closest_distance(kart_position),
			"behind the kart")
	_steps(1.0)
	assert_eq(manager.powers.hazards.size(), 1, "it stays where it lies")
	assert_almost_eq(trap.position.distance_to(trap.previous), 0.0, 0.001)
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.0)
	_steps(3.0)
	assert_eq(hits, [[1, 0]])
	assert_eq(manager.powers.hazards.size(), 0)


func test_the_owner_is_safe_from_its_trap_only_for_a_moment() -> void:
	var manager: RaceManager = await _items_race(1)
	var hits := _hits(manager)
	_put(0, 40.0)
	_give(0, TRAP)
	_press(0)
	# Back onto it at once, and stay there.
	_drivers[0].input = KartInput.create(0.0, 1.0, 0.0)
	_steps(0.25)
	_drivers[0].input = KartInput.new()
	_steps(TRAP.hazard().owner_safe_time - 0.35)
	assert_eq(hits, [], "safe right after dropping it")
	_steps(0.3)
	assert_eq(hits, [[0, 0]], "then it is a trap like any other")


func test_the_triple_projectile_fires_three_times_one_per_press() -> void:
	var manager: RaceManager = await _items_race(1)
	_put(0, 10.0)
	_give(0, PROJECTILE.strong_version)
	for shot: int in 3:
		_press(0)
		assert_eq(manager.powers.hazards.size(), shot + 1, "shot %d on its way" % (shot + 1))
		manager.step()
	assert_null(manager.items.held[0], "used up after three")
	_press(0)
	assert_eq(manager.powers.hazards.size(), 3, "nothing more")


func test_the_triple_turbo_boosts_three_times() -> void:
	var manager: RaceManager = await _items_race(1)
	_put(0, 10.0)
	_give(0, TURBO.strong_version)
	var uses := [0]
	manager.items.item_used.connect(func(_slot: int, _item: ItemDef) -> void: uses[0] += 1)
	for boost: int in 3:
		_press(0)
		assert_true(_race.karts[0].is_boosting())
		_steps(TURBO.boost_time() + 0.1)
	assert_eq(uses[0], 3)
	assert_null(manager.items.held[0])


func test_the_big_trap_reaches_a_kart_that_the_trap_misses() -> void:
	var hit_by: Array[bool] = []
	for item: ItemDef in [TRAP, TRAP.strong_version]:
		var manager: RaceManager = await _items_race(1)
		var hits := _hits(manager)
		_put(0, 20.0)
		var frame := _race.track.path.frame_at(40.0)
		manager.powers.add_hazard(item.hazard(), item, -1, frame.origin + frame.basis.x * 1.5, -frame.basis.z)
		_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
		_steps(2.5)
		assert_gt(_race.track.path.closest_distance(_race.karts[0].state.transform.origin), 45.0, "drove past it")
		hit_by.append(not hits.is_empty())
		after_each()
		await wait_physics_frames(2)
	assert_eq(hit_by, [false, true] as Array[bool], "passing 1.5 m to the side: missed by the trap, hit by the big one")


func test_a_projectile_and_a_trap_destroy_each_other() -> void:
	var manager: RaceManager = await _items_race(2)
	var hits := _hits(manager)
	_put(0, 5.0)
	_put(1, 50.0)
	var frame := _race.track.path.frame_at(28.0)
	manager.powers.add_hazard(TRAP.hazard(), TRAP, -1, frame.origin, -frame.basis.z)
	_give(0, PROJECTILE)
	_press(0)
	_steps(2.0)
	assert_eq(hits, [], "the trap stopped it")
	assert_eq(manager.powers.hazards.size(), 0, "both gone")


# --- Back ball, bomb, all-terrain turbo --------------------------------------------

func test_the_back_ball_runs_back_along_the_road_at_the_kart_following_in_line() -> void:
	var manager: RaceManager = await _items_race(3)
	var hits := _hits(manager)
	_put(0, 60.0, 1.0)
	_put(1, 35.0, 1.5)
	_put(2, 45.0, -4.5)
	_give(0, BALL)
	_press(0)
	var ball: RacePowers.Hazard = manager.powers.hazards[0]
	var start := ball.along
	_steps(1.0)
	assert_almost_eq(start - ball.along, BALL.hazard().speed * 1.0, 0.5, "backward, at its speed")
	_steps(2.0)
	assert_eq(hits, [[1, 0]], "the kart in its line is hit, the one off it missed")
	assert_eq(manager.powers.hazards.size(), 0)


func test_a_projectile_and_a_back_ball_meeting_head_on_destroy_each_other() -> void:
	var manager: RaceManager = await _items_race(2)
	var hits := _hits(manager)
	_put(0, 60.0)
	_put(1, 10.0)
	_give(0, BALL)
	_give(1, PROJECTILE)
	_press(0)
	_press(1)
	_steps(2.0)
	assert_eq(hits, [], "neither reached its kart")
	assert_eq(manager.powers.hazards.size(), 0, "both gone")


func test_the_triple_back_ball_rolls_three_times() -> void:
	var manager: RaceManager = await _items_race(1)
	var hits := _hits(manager)
	_put(0, 40.0)
	_give(0, BALL.strong_version)
	for shot: int in 3:
		_press(0)
		assert_eq(manager.powers.hazards.size(), shot + 1, "ball %d on its way" % (shot + 1))
		manager.step()
	assert_null(manager.items.held[0], "used up after three")
	_steps(1.0)
	assert_eq(manager.powers.hazards.size(), 3, "the same kart's balls leave each other alone")
	assert_eq(hits, [], "and its own kart")


func test_the_bomb_flies_over_karts_and_lands_its_throw_distance_along_the_road() -> void:
	var manager: RaceManager = await _items_race(2)
	var hits := _hits(manager)
	var path := _race.track.path
	_put(0, 5.0, 2.0)
	_put(1, 25.0, 2.0)
	_give(0, BOMB)
	_press(0)
	var bomb: RacePowers.Hazard = manager.powers.hazards[0]
	assert_true(manager.powers.is_flying(bomb), "off it goes")
	assert_almost_eq(bomb.along - path.closest_distance(bomb.launch), BOMB.hazard().throw_distance, 0.5,
			"to land its throw distance along the road")
	assert_almost_eq(path.lateral_offset(bomb.landing, bomb.along), 2.0, 0.3, "as far across it as it left")
	var highest := 0.0
	while manager.tick <= bomb.land_tick:
		manager.step()
		highest = maxf(highest, bomb.position.y)
	assert_gt(highest, 3.0, "in an arc, high over the karts")
	assert_eq(hits, [], "touching nothing on the way, the kart it flew over included")
	assert_false(manager.powers.is_flying(bomb))
	assert_eq(bomb.position, bomb.landing, "where it was to land")
	_steps(0.5)
	assert_almost_eq(bomb.position.distance_to(bomb.previous), 0.0, 0.001, "and it lies there")


func test_a_bomb_lies_harmless_a_moment_then_goes_off_under_the_kart_it_landed_on() -> void:
	var manager: RaceManager = await _items_race(2)
	var hits := _hits(manager)
	var exploded := [0]
	manager.powers.hazard_exploded.connect(func(_hazard: RacePowers.Hazard) -> void: exploded[0] += 1)
	_put(0, 5.0)
	_give(0, BOMB)
	_press(0)
	var bomb: RacePowers.Hazard = manager.powers.hazards[0]
	_put(1, bomb.along)
	while manager.tick <= bomb.land_tick + Simulation.ticks(RacePowers.ARM_TIME) - 2:
		manager.step()
	assert_eq(hits, [], "landed on a kart, harmless for a moment: time to drive off it")
	_steps(0.1)
	assert_eq(hits, [[1, 0]], "then it goes off under the kart that stayed")
	assert_eq(exploded[0], 1)
	assert_eq(manager.powers.hazards.size(), 0)


func test_a_kart_driving_into_a_bomb_sets_it_off_and_the_blast_catches_every_kart_near() -> void:
	var manager: RaceManager = await _items_race(4)
	var hits := _hits(manager)
	_put(0, 5.0)
	_give(0, BOMB)
	_press(0)
	var bomb: RacePowers.Hazard = manager.powers.hazards[0]
	_put(1, bomb.along - 15.0)
	_put(2, bomb.along, 2.0)
	_put(3, bomb.along + 1.0, -5.0)
	_steps(BOMB.hazard().flight_time + RacePowers.ARM_TIME)
	assert_eq(hits, [], "nobody touched it yet: the kart beside it is clear of it")
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.0)
	_steps(2.0)
	assert_eq(hits, [[1, 0], [2, 0]], "the kart that drove into it and the one beside it, not the one further off")
	assert_eq(manager.powers.hazards.size(), 0)


func test_a_bomb_nobody_touches_goes_off_at_the_end_of_its_time_and_the_big_one_reaches_further() -> void:
	var caught: Array[bool] = []
	for item: ItemDef in [BOMB, BOMB.strong_version]:
		var manager: RaceManager = await _items_race(3)
		var hits := _hits(manager)
		_put(0, 5.0)
		_give(0, item)
		_press(0)
		var bomb: RacePowers.Hazard = manager.powers.hazards[0]
		_put(1, bomb.along, 2.5)
		_put(2, bomb.along, -4.0)
		_steps(item.hazard().lifetime - 0.1)
		assert_eq(hits, [], "%s: untouched, it waits" % item.display_name)
		_steps(0.2)
		assert_eq(manager.powers.hazards.size(), 0, "%s: then goes off" % item.display_name)
		assert_has(hits, [1, 0], "%s: catching the kart close to it" % item.display_name)
		caught.append(hits.has([2, 0]))
		after_each()
		await wait_physics_frames(2)
	assert_eq(caught, [false, true] as Array[bool], "4 m off: out of the bomb's reach, in the big bomb's")


func test_at_full_speed_the_thrower_drives_past_its_own_bomb_unharmed() -> void:
	var manager: RaceManager = await _items_race(1)
	var hits := _hits(manager)
	var path := _race.track.path
	_put(0, 2.0)
	_set_speed(0, _race.karts[0].stats.max_speed)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	_give(0, BOMB)
	_press(0)
	var bomb: RacePowers.Hazard = manager.powers.hazards[0]
	var last := manager.tick + Simulation.ticks(4.0)
	while path.closest_distance(_race.karts[0].state.transform.origin) < bomb.along + 5.0 and manager.tick < last:
		manager.step()
	assert_gt(path.closest_distance(_race.karts[0].state.transform.origin), bomb.along, "drove over where it lies")
	assert_eq(hits, [], "safe from its own bomb")
	assert_eq(manager.powers.hazards.size(), 1, "which it did not set off")


func test_a_landed_bomb_stops_a_projectile_and_both_are_gone_without_a_blast() -> void:
	var manager: RaceManager = await _items_race(3)
	var hits := _hits(manager)
	var exploded := [0]
	manager.powers.hazard_exploded.connect(func(_hazard: RacePowers.Hazard) -> void: exploded[0] += 1)
	_put(0, 5.0)
	_give(0, BOMB)
	_press(0)
	var bomb: RacePowers.Hazard = manager.powers.hazards[0]
	_put(2, bomb.along + 20.0)
	_steps(BOMB.hazard().flight_time + 0.1)
	_put(1, bomb.along - 30.0)
	_give(1, PROJECTILE)
	_press(1)
	_steps(1.5)
	assert_eq(hits, [], "the bomb stopped it short of kart 2")
	assert_eq(exploded[0], 0, "without going off")
	assert_eq(manager.powers.hazards.size(), 0, "both gone")


func test_the_all_terrain_turbo_makes_the_sand_shortcut_as_fast_as_the_road() -> void:
	var speeds: Array[float] = []
	for item: ItemDef in [TURBO, ALL_TERRAIN]:
		var _manager: RaceManager = await _items_race(1)
		var definition := _race.track.definition
		var path := _race.track.path
		var from := path.frame_at(definition.shortcut_from).origin
		var to := path.frame_at(definition.shortcut_to).origin
		var heading := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
		var kart := _race.karts[0]
		kart.place(Transform3D(Basis.looking_at(heading), from.lerp(to, 0.3) + Vector3.UP * kart.rest_height()))
		_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
		_steps(0.5)
		_give(0, item)
		_press(0)
		assert_eq(kart.is_all_terrain(), item == ALL_TERRAIN, item.display_name)
		_steps(1.0)
		speeds.append(kart.get_forward_speed())
		after_each()
		await wait_physics_frames(2)
	var stats := KartStats.new()
	var top := stats.max_speed + stats.boost_speed_bonus
	gut.p("Dans le raccourci en sable : %.1f m/s avec le turbo, %.1f m/s avec le turbo tout-terrain" % speeds)
	assert_lt(speeds[0], top - 5.0, "a turbo on sand: held back by the sand")
	assert_almost_eq(speeds[1], top, 1.0, "all-terrain: as fast as on the road")


func test_a_new_item_needs_data_only() -> void:
	# A projectile sent backward, three times: nothing of it is in the code.
	var shot := HazardEffect.new()
	shot.launch = HazardEffect.Launch.BEHIND
	shot.speed = 30.0
	shot.lifetime = 2.0
	var backward := ItemDef.new()
	backward.display_name = "Projectile arrière"
	backward.effects = [shot]
	backward.uses = 3
	var manager: RaceManager = await _items_race(2)
	var hits := _hits(manager)
	_put(0, 45.0)
	_put(1, 20.0)
	_give(0, backward)
	_press(0)
	var hazard: RacePowers.Hazard = manager.powers.hazards[0]
	var start := hazard.along
	manager.step()
	assert_lt(hazard.along, start, "it runs backward along the road")
	_steps(1.5)
	assert_eq(hits, [[1, 0]], "and hits the kart behind")
	assert_eq(manager.items.uses_left[0], 2, "two shots left")


func test_revised_projectile_and_flaque_tuning_and_no_item_refused() -> void:
	var manager: RaceManager = await _items_race(2)
	_put(0, 10.0)
	_put(1, 200.0)
	assert_almost_eq(PROJECTILE.hazard().speed * PROJECTILE.hazard().lifetime, 210.0, 0.5,
			"Projectile travels ~210 m")
	var flaque: ItemDef = preload("res://items/objets/flaque_huile.tres")
	assert_null(flaque.strong_version, "Flaque d'huile has a single form")
	assert_false(flaque.has_strong_form)
	var slip := flaque.hazard() as SlipHazardEffect
	assert_almost_eq(slip.slide_after, 2.0, 0.001, "slips ~2 s")
	assert_almost_eq(slip.levers.grip_factor, 0.25, 0.001)
	assert_almost_eq(slip.levers.steer_factor, 0.5, 0.001)
	_give(0, flaque)
	_press(0)
	assert_eq(manager.powers.hazards.size(), 1)
	_put(1, manager.powers.hazards[0].along)
	manager.step()
	assert_almost_eq(_race.karts[1].levers().grip_factor, 0.25, 0.001)
	assert_almost_eq(_race.karts[1].levers().steer_factor, 0.5, 0.001)

	# All revised items are never refused by can_fire even when leading or airborne.
	var airborne := _race.karts[0].capture_state()
	airborne.transform.origin.y += 2.5
	airborne.grounded = false
	_race.karts[0].restore_state(airborne)
	var revised: Array[String] = [
		"projectile", "projectile_triple", "ricochet", "ricochet_triple", "boomerang",
		"boomerang_long", "chercheur", "nuage", "averse", "patate_chaude",
		"patate_chaude_forte", "inversion", "fragile", "fragile_forte", "encre", "flash",
		"dash", "ressort", "ressort_double", "teleportation", "teleportation_longue",
		"grappin", "grappin_long", "leurre", "leurre_double", "flaque_huile", "soin",
	]
	for item_name: String in revised:
		var def: ItemDef = load("res://items/objets/%s.tres" % item_name)
		assert_not_null(def, item_name)
		assert_true(manager.powers.can_fire(0, def), "%s must never be refused" % item_name)
