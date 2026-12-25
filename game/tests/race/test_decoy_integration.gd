extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const DECOY: ItemDef = preload("res://items/objets/leurre.tres")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const RICOCHET: ItemDef = preload("res://items/objets/ricochet.tres")
const BOOMERANG: ItemDef = preload("res://items/objets/boomerang.tres")
const STEAL: ItemDef = preload("res://items/objets/vol_objet.tres")
const FRAGILE: ItemDef = preload("res://items/objets/fragile.tres")

var _race: Lab.Race
var _hits: Array[Vector2i] = []


func before_each() -> void:
	_race = Lab.build(self, Lab.bots(2, Lab.MEDIUM), 31, ItemRules.new())
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	_hits.clear()
	manager.powers.kart_hit.connect(func(victim: int, source: int) -> void: _hits.append(Vector2i(victim, source)))
	_place(0, 20.0)
	_place(1, 45.0)
	manager.progress.places = PackedInt32Array([2, 1])


func after_each() -> void:
	_race.dispose()


func _place(index: int, along: float, across: float = 0.0) -> void:
	var manager := _race.manager
	var kart := _race.karts[index]
	var frame := _race.track.path.frame_at(along)
	var state := kart.capture_state()
	state.transform = frame.translated_local(Vector3(across, kart.rest_height(), 0.0))
	state.grounded = true
	kart.restore_state(state)
	manager._positions[index] = state.transform.origin
	manager._track_distances[index] = along
	manager.progress.race_distances[index] = along


func _advance(ticks: int) -> void:
	for i: int in ticks:
		_race.manager.tick += 1
		_race.manager.powers.update()


func test_seeker_locks_the_copy_and_guides_sideways_to_it() -> void:
	var powers := _race.manager.powers
	_place(1, 48.0, 2.0)
	powers.fire(1, DECOY)
	_place(1, 48.0)
	var effect := SEEKER.effects[0] as SeekerEffect
	assert_eq(effect.target_ahead(_race.manager, 0), 1)
	assert_true(powers.can_fire(0, SEEKER))
	powers.fire(0, SEEKER)
	var shot := powers.hazards[0]
	assert_eq(shot.target_decoy, powers.decoys[0])
	assert_eq(shot.target_index, -1)
	var view := HazardsView.new()
	view.race_manager = _race.manager
	_race.world.add_child(view)
	view._show_hazards(powers)
	assert_true(view._seeker_marks.has(-shot.target_decoy.id))
	assert_false(view._seeker_marks.has(1))
	_advance(20)
	assert_gt(shot.offset, 0.9)
	_advance(47)
	assert_true(powers.decoys.is_empty())
	assert_true(powers.hazards.is_empty())
	assert_true(_hits.is_empty())
	view._show_hazards(powers)
	assert_true(view._seeker_marks.is_empty())


func test_ricochet_and_boomerang_spend_or_pierce_a_copy_on_their_line() -> void:
	var powers := _race.manager.powers
	_place(1, 32.0)
	powers.fire(1, DECOY)
	assert_true(powers.can_fire(0, RICOCHET))
	powers.fire(0, RICOCHET)
	_advance(35)
	assert_true(powers.decoys.is_empty())
	assert_true(powers.hazards.is_empty())
	assert_true(_hits.is_empty())

	# Boomerang pierces decoys on contact and keeps flying back to its launcher.
	powers.fire(1, DECOY)
	_place(1, 55.0)
	assert_true(powers.can_fire(0, BOOMERANG))
	powers.fire(0, BOOMERANG)
	_advance(25)
	assert_true(powers.decoys.is_empty(), "boomerang destroys decoy in its path")
	assert_eq(powers.hazards.size(), 1, "boomerang continues past the decoy")
	_advance(95)
	assert_true(powers.hazards.is_empty(), "boomerang finishes back at launcher")
	assert_true(_hits.is_empty())


func test_steal_is_spent_on_a_fake_pursuer_and_transfers_nothing() -> void:
	var manager := _race.manager
	var powers := manager.powers
	_place(1, 31.0)
	powers.fire(1, DECOY)
	_place(0, 32.0)
	_place(1, 22.0)
	manager.progress.standings = PackedInt32Array([0, 1])
	manager.progress.places = PackedInt32Array([1, 2])
	for index: int in 2:
		var item := STEAL if index == 0 else SEEKER
		manager.items.held[index] = item
		manager.items.uses_left[index] = 1
		manager.items.ready_ticks[index] = manager.tick
	var effect := STEAL.effects[0] as StealEffect
	assert_eq(effect.target_in_reach(powers, 0), 1)
	var failures: Array[RaceItems.StealFailure] = []
	manager.items.steal_failed.connect(
			func(_thief: int, reason: RaceItems.StealFailure) -> void: failures.append(reason))
	var press := KartInput.new()
	press.use_item = true
	manager.items.use([press, KartInput.new()])
	assert_true(powers.decoys.is_empty())
	assert_eq(failures, [RaceItems.StealFailure.DECOY])
	assert_null(manager.items.held[0])
	assert_same(manager.items.held[1], SEEKER)
	assert_true(_hits.is_empty())


func test_rear_ricochet_spends_its_hit_on_a_decoy_before_the_fragile_follower() -> void:
	var manager := _race.manager
	var powers := manager.powers
	_place(0, 42.0)
	_place(1, 36.0)
	powers.fire(1, DECOY)
	_place(1, 23.0)
	manager.progress.places = PackedInt32Array([2, 1])
	assert_true(powers.can_fire(0, FRAGILE))
	powers.fire(0, FRAGILE)
	var mark := FragileEffect.on_kart(_race.karts[1])
	assert_not_null(mark, "Fragile reaches everyone ahead in the standings")
	assert_eq(powers.decoys.size(), 1)
	manager.progress.places = PackedInt32Array([1, 2])
	manager.items.held[0] = RICOCHET
	manager.items.uses_left[0] = 1
	manager.items.ready_ticks[0] = manager.tick
	manager.items.use([KartInput.create(0.0, 1.0, 0.0, false, true, false, true), KartInput.new()])
	assert_eq(powers.hazards.size(), 1)
	if not powers.hazards.is_empty():
		assert_true(powers.hazards[0].aimed_back)
		assert_eq(powers.hazards[0].direction, -1.0)
	_advance(25)
	assert_true(powers.hazards.is_empty())
	assert_true(powers.decoys.is_empty())
	assert_same(FragileEffect.on_kart(_race.karts[1]), mark)
	assert_false(_race.karts[1].is_spinning())
	assert_true(_hits.is_empty())
