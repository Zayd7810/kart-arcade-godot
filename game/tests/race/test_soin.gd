extends GutTest
## Soin (révision des objets) : retire tous les effets négatifs en cours (y compris
## Patate chaude sans explosion et les nuages) sans interrompre un tête-à-queue,
## puis confère 2 s d'immunité aux nouvelles attaques et effets.

const Lab := preload("res://tests/support/race_lab.gd")
const SOIN: ItemDef = preload("res://items/objets/soin.tres")
const REMPART: ItemDeck = preload("res://items/decks/rempart.tres")
const BAROUDEUR: ItemDeck = preload("res://items/decks/baroudeur.tres")
const SECOURS: ItemDeck = preload("res://items/decks/optionnels/secours.tres")
const INVERSION: ItemDef = preload("res://items/objets/inversion.tres")
const INK: ItemDef = preload("res://items/objets/encre.tres")
const FLASH: ItemDef = preload("res://items/objets/flash.tres")
const NUAGE: ItemDef = preload("res://items/objets/nuage.tres")
const AVERSE: ItemDef = preload("res://items/objets/averse.tres")
const FLAQUE: ItemDef = preload("res://items/objets/flaque_huile.tres")
const FRAGILE: ItemDef = preload("res://items/objets/fragile.tres")
const POTATO: ItemDef = preload("res://items/objets/patate_chaude.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const GRAPPLE: ItemDef = preload("res://items/objets/grappin.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const DRUNK_ULTI: PowerDef = preload("res://abilities/ultis/ivresse.tres")
const SHRINK_ULTI: PowerDef = preload("res://abilities/ultis/retrecissement.tres")
const GIANT_ULTI: PowerDef = preload("res://abilities/ultis/geant.tres")
const PUPPET_ULTI: PowerDef = preload("res://abilities/ultis/marionnettiste.tres")


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


class Standings extends RaceProgress:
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


func _soin_race(places: Array[int], bot_slot: int = -1) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in places.size():
		var driver := Driver.new()
		_drivers.append(driver)
		if i == bot_slot:
			slots.append(PlayerSlot.bot(i, Lab.MEDIUM))
		else:
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver))
	_race = Lab.build(self, slots, 31, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	var standings := Standings.new(manager.checkpoints, 1, places.size(), manager.go_tick)
	standings.places = PackedInt32Array(places)
	manager.progress = standings
	if bot_slot >= 0:
		(slots[bot_slot].input_source as BotInputSource).begin(manager, bot_slot)
	return manager


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along)
	var kart := _race.karts[index]
	var pose := frame.translated_local(Vector3(across, kart.rest_height(), 0.0))
	kart.place(pose)
	var state := kart.capture_state()
	state.velocity = -frame.basis.z * speed
	state.grounded = true
	kart.restore_state(state)
	_race.manager._positions[index] = pose.origin
	_race.manager._track_distances[index] = fposmod(along, _race.track.path.total_length)


func _steps(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func test_soin_resource_presets_decks_and_sound() -> void:
	assert_eq(SOIN.family, ItemDef.Family.DEFENCE)
	assert_null(SOIN.strong_version)
	assert_false(SOIN.has_strong_form)
	assert_eq(SOIN.slot_tier, 0)
	assert_eq(SOIN.bot_moment, PowerDef.BotMoment.HEAL_SELF)
	assert_eq(SOIN.effects.size(), 1)
	var soin := SOIN.effects[0] as SoinEffect
	assert_not_null(soin)
	assert_almost_eq(soin.duration, 2.0, 0.001)
	assert_eq(RaceAudio.power_sound(SOIN), &"soin")
	assert_true(SoundBank.SOUNDS.has(&"soin"))
	for rules: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_true(rules.items.has(SOIN), "%s distributes Soin" % rules.display_name)
	assert_true(REMPART.is_valid())
	assert_same(REMPART.free, SOIN)
	assert_true(BAROUDEUR.is_valid())
	assert_same(BAROUDEUR.defence, SOIN)
	assert_true(SECOURS.is_valid())
	assert_same(SECOURS.defence, SOIN)


func test_soin_clears_all_negative_effects_and_clouds_without_stopping_spin() -> void:
	var manager: RaceManager = await _soin_race([2, 1])
	var powers := manager.powers
	var explosions: Array[int] = []
	var hits: Array[Vector2i] = []
	powers.potato_exploded.connect(func(_where: Vector3) -> void: explosions.append(manager.tick))
	powers.kart_hit.connect(func(victim: int, by: int) -> void: hits.append(Vector2i(victim, by)))

	_put(0, 20.0)
	_put(1, 32.0)

	# Stack every negative effect onto kart 1.
	powers.fire(0, INVERSION)
	powers.fire(0, INK)
	powers.fire(0, FRAGILE)
	powers.fire(0, POTATO)
	powers.fire(0, NUAGE)
	powers.fire(0, AVERSE)
	powers.fire(0, DRUNK_ULTI)
	powers.fire(0, SHRINK_ULTI)
	var squash := (GIANT_ULTI.effects[0] as GiantEffect).squash
	powers.add_lasting(1, GIANT_ULTI, squash, Simulation.ticks(3.0), 0)
	powers.fire(0, PUPPET_ULTI)
	_steps(35) # wet clouds become active too

	var kart1 := _race.karts[1]
	assert_not_null(InversionEffect.on_kart(kart1))
	assert_not_null(VisionEffect.on_kart(kart1))
	assert_not_null(FragileEffect.on_kart(kart1))
	assert_not_null(HotPotatoEffect.on_kart(kart1))
	assert_not_null(DrunkEffect.on_kart(kart1))
	assert_not_null(ShrinkEffect.on_kart(kart1))
	assert_not_null(PuppetEffect.on_kart(kart1))
	assert_true(powers.is_wet_kart(1))

	# Protect with a positive shield effect + an active spin-out to verify neither boost/shield nor spin is stripped.
	var shield := PowerDef.new()
	shield.effects = [ShieldEffect.new()]
	powers.fire(1, shield)
	kart1.spin_out(40)
	hits.clear()
	explosions.clear()

	powers.fire(1, SOIN)
	assert_not_null(SoinEffect.on_kart(kart1))
	assert_true(powers.is_protected(1), "positive Shield effect is kept")
	assert_null(InversionEffect.on_kart(kart1))
	assert_null(VisionEffect.on_kart(kart1))
	assert_null(FragileEffect.on_kart(kart1))
	assert_null(HotPotatoEffect.on_kart(kart1))
	assert_null(DrunkEffect.on_kart(kart1))
	assert_null(ShrinkEffect.on_kart(kart1))
	assert_null(PuppetEffect.on_kart(kart1))
	assert_false(powers.is_wet_kart(1))
	assert_almost_eq(kart1.levers().grip_factor, 1.0, 0.001)
	assert_almost_eq(kart1.levers().speed_factor, 1.0, 0.001)
	assert_true(kart1.is_spinning(), "spin-out is NOT cancelled by Soin")
	assert_eq(kart1.state.spin_ticks, 40)
	assert_true(explosions.is_empty(), "Hot Potato removed without explosion")
	assert_true(hits.is_empty())

	# Remaining ticks of active Averse must NOT re-wet kart 1; HotPotato timer never blows up.
	_steps(20)
	assert_false(powers.is_wet_kart(1))
	assert_true(explosions.is_empty())

	# Oil and weather share the slippery effect, so check an oily kart separately.
	powers.end_effect(1, SoinEffect.on_kart(kart1))
	powers.add_slipping(1, FLAQUE, FLAQUE.hazard(), 2.0, 0)
	assert_almost_eq(kart1.levers().steer_factor, 0.5, 0.001)
	powers.fire(1, SOIN)
	assert_almost_eq(kart1.levers().steer_factor, 1.0, 0.001)


func test_soin_grants_two_seconds_of_immunity_then_expires() -> void:
	var manager: RaceManager = await _soin_race([2, 1])
	var powers := manager.powers
	var hits: Array[Vector2i] = []
	powers.kart_hit.connect(func(victim: int, by: int) -> void: hits.append(Vector2i(victim, by)))

	_put(0, 20.0)
	_put(1, 32.0)
	powers.fire(1, SOIN)
	assert_eq(SoinEffect.on_kart(_race.karts[1]).ticks_left, Simulation.ticks(2.0))

	# Attacks launched against kart 1 while immunity lasts fail to land or hurt it.
	powers.fire(0, INVERSION)
	powers.fire(0, FRAGILE)
	powers.fire(0, POTATO)
	powers.fire(0, INK)
	powers.fire(0, FLASH)
	powers.fire(0, NUAGE)
	powers.fire(0, PROJECTILE)
	powers.fire(0, SEEKER)
	powers.fire(0, GRAPPLE)
	var frame := _race.track.path.frame_at(32.0)
	powers.add_hazard(FLAQUE.hazard(), FLAQUE, 0, frame.origin, -frame.basis.z)
	_steps(40)

	var kart1 := _race.karts[1]
	assert_not_null(SoinEffect.on_kart(kart1))
	assert_null(InversionEffect.on_kart(kart1))
	assert_null(FragileEffect.on_kart(kart1))
	assert_null(HotPotatoEffect.on_kart(kart1))
	assert_null(VisionEffect.on_kart(kart1))
	assert_false(powers.is_wet_kart(1))
	assert_false(kart1.is_spinning())
	assert_true(hits.is_empty())

	# Advance past the 2.0 s immunity window (40 ticks already stepped -> 85 more = 125 total).
	powers.clouds.clear()
	_steps(85)
	assert_null(SoinEffect.on_kart(kart1), "immunity ended after 2.0 s")
	_put(0, 20.0)
	_put(1, 32.0)
	powers.fire(0, INVERSION)
	assert_not_null(InversionEffect.on_kart(kart1), "vulnerable again after 2 s")


func test_bot_holds_soin_when_safe_and_triggers_when_afflicted_or_threatened() -> void:
	var manager: RaceManager = await _soin_race([1, 2], 0)
	var items := manager.items
	_put(0, 100.0, 0.0, 15.0)
	_put(1, 50.0, 0.0, 15.0)
	items.held[0] = SOIN
	items.uses_left[0] = 1
	items.ready_ticks[0] = manager.tick

	_steps(30)
	assert_same(items.held[0], SOIN, "healthy unthreatened bot saves Soin")

	# Apply Inversion -> bot promptly purifies itself.
	manager.powers.fire(1, INVERSION)
	_steps(20)
	assert_null(items.held[0], "bot fires Soin immediately upon negative effect")
	assert_null(InversionEffect.on_kart(_race.karts[0]))
	assert_not_null(SoinEffect.on_kart(_race.karts[0]))


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = [PROJECTILE, NUAGE, SOIN, TURBO]
	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots.size():
		slots[i].deck = REMPART
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(1)
	var uses := [0]
	manager.items.item_used.connect(func(_index: int, item: ItemDef) -> void:
		if item == SOIN:
			uses[0] += 1)
	var inputs: Array = [[], [], [], [], [], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(90.0):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.items.uses_left]
		for i: int in slots.size():
			(inputs[i] as Array).append(manager.get_input(i).copy())
			data.append(race.karts[i].state.to_array())
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "uses": uses[0], "finished": finished}


func test_full_race_with_soin_is_identical_with_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	assert_true(bool(first["finished"]))
	assert_gt(int(first["uses"]), 0, "bots use Soin during the race")
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	assert_true(bool(again["finished"]))
	assert_true(bool(replay["finished"]))
	assert_eq(again["hash"], first["hash"])
	assert_eq(replay["hash"], first["hash"])
