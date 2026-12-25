extends GutTest

const Lab := preload("res://tests/support/race_lab.gd")
const INK: ItemDef = preload("res://items/objets/encre.tres")
const FLASH: ItemDef = preload("res://items/objets/flash.tres")
const DECK: ItemDeck = preload("res://items/decks/optionnels/ruses.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SOIN: ItemDef = preload("res://items/objets/soin.tres")


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input


var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _start(count: int, bot: int = -1, skill: BotSkill = Lab.MEDIUM) -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		if i == bot:
			slots.append(PlayerSlot.bot(i, skill))
		elif i < PlayerSlot.MAX_LOCAL_PLAYERS:
			slots.append(PlayerSlot.local_human(i, i + 1, Driver.new()))
		else:
			slots.append(PlayerSlot.new(i, PlayerSlot.Kind.REMOTE, Driver.new()))
	_race = Lab.build(self, slots, 31, ItemRules.new())
	await wait_physics_frames(2)
	_race.manager.start_race(1)
	_race.manager.phase = RaceManager.Phase.RACING
	_race.manager.tick = _race.manager.go_tick


func _put(index: int, along: float, across: float = 0.0, speed: float = 0.0) -> void:
	var kart := _race.karts[index]
	var frame := _race.track.path.frame_at(along)
	var state := kart.capture_state()
	state.transform = frame.translated_local(Vector3(across, kart.rest_height(), 0.0))
	state.velocity = -frame.basis.z * speed
	state.grounded = true
	kart.restore_state(state)
	_race.manager._positions[index] = state.transform.origin
	_race.manager._track_distances[index] = fposmod(along, _race.track.path.total_length)


func _mark(index: int) -> RunningEffect:
	return VisionEffect.on_kart(_race.karts[index])


func _give(index: int, item: ItemDef) -> void:
	var items := _race.manager.items
	items.held[index] = item
	items.uses_left[index] = 1
	items.ready_ticks[index] = _race.manager.tick


func test_ink_marks_closest_ahead_at_any_distance_or_behind_when_first() -> void:
	await _start(5)
	var manager := _race.manager
	manager.progress.places = PackedInt32Array([4, 2, 1, 5, 3])
	_put(0, 20.0)
	_put(1, 280.0, -1.5) # 2nd, 260 m ahead
	_put(2, 360.0, 1.5)  # 1st
	_put(3, 5.0)         # 5th, behind
	_put(4, 290.0)       # 3rd, right ahead of 4th in standings
	_give(0, INK)
	var driver := manager.slots[0].input_source as Driver
	driver.input.use_item = true
	manager.step()
	assert_null(manager.items.held[0])
	assert_null(_mark(0))
	assert_null(_mark(1), "kart 4 is 3rd in standings right ahead of 4th")
	assert_not_null(_mark(4), "closest unfinished ahead in standings, even 270 m away")
	assert_null(_mark(2))
	assert_null(_mark(3))
	assert_false(_race.karts[4].is_spinning())

	_race.dispose()
	_race = null
	await _start(3)
	manager = _race.manager
	manager.progress.places = PackedInt32Array([1, 2, 3])
	_put(0, 320.0)
	_put(1, 110.0)
	_put(2, 20.0)
	assert_true(manager.powers.can_fire(0, INK), "usable in 1st")
	manager.powers.fire(0, INK)
	assert_not_null(_mark(1), "closest behind hit when launcher is 1st")
	assert_null(_mark(2))


func test_flash_rises_for_half_second_then_dazzles_camera_fov_within_forty_metres() -> void:
	await _start(7)
	var manager := _race.manager
	var powers := manager.powers
	var explosions: Array[int] = []
	powers.flash_exploded.connect(func(_where: Vector3, _color: Color) -> void: explosions.append(manager.tick))
	_put(0, 100.0)
	_put(1, 93.0)   # 7 m behind facing forward -> TIER_CLOSE (<10m)
	_put(2, 82.0)   # 18 m behind facing forward -> TIER_MEDIUM (10..25m)
	_put(3, 66.0)   # 34 m behind facing forward -> TIER_FAR (25..40m)
	_put(4, 55.0)   # 45 m behind -> out of 40 m reach
	_put(5, 107.0)  # 7 m ahead facing forward -> outside camera FOV unless looking back
	_put(6, 106.5)  # 6.5 m ahead holding look_back -> inside rear-view camera FOV!
	(manager.slots[6].input_source as Driver).input.look_back = true

	assert_true(powers.can_fire(0, FLASH))
	powers.fire(0, FLASH)
	assert_eq(powers.flashes.size(), 1, "rises as a FlashBall before exploding")
	for i: int in 29:
		manager.step()
	assert_true(explosions.is_empty(), "has not burst before 0.5 s")
	assert_null(_mark(1))
	manager.step()
	assert_eq(explosions.size(), 1, "bursts at ~0.5 s")
	assert_true(powers.flashes.is_empty())

	assert_not_null(_mark(1), "<10m blinded")
	assert_eq(_mark(1).count, VisionEffect.FLASH_TIER_CLOSE)
	assert_eq(_mark(1).ticks_left, Simulation.ticks(2.8))
	assert_not_null(_mark(2), "10..25m blinded")
	assert_eq(_mark(2).count, VisionEffect.FLASH_TIER_MEDIUM)
	assert_eq(_mark(2).ticks_left, Simulation.ticks(1.25))
	assert_not_null(_mark(3), "25..40m blinded")
	assert_eq(_mark(3).count, VisionEffect.FLASH_TIER_FAR)
	assert_eq(_mark(3).ticks_left, Simulation.ticks(0.45))
	assert_null(_mark(4), ">40m unaffected")
	assert_null(_mark(5), "ahead without looking back: out of FOV")
	assert_not_null(_mark(6), "ahead holding look_back sees Flash")
	assert_eq(_mark(6).count, VisionEffect.FLASH_TIER_CLOSE)


func test_flash_is_blocked_by_an_obstacle_at_eye_level() -> void:
	await _start(2)
	var manager := _race.manager
	_put(0, 50.0)
	_put(1, 40.0)
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 5.0, 0.4)
	collision.shape = box
	wall.add_child(collision)
	_race.world.add_child(wall)
	wall.global_transform = _race.track.path.frame_at(45.0).translated(Vector3.UP * 2.5)
	await wait_physics_frames(2)
	manager.powers.fire(0, FLASH)
	for i: int in 31:
		manager.step()
	assert_null(_mark(1), "occlusion blocks Flash")


func test_flash_reads_rear_view_from_the_hosts_remote_input() -> void:
	await _start(2)
	var manager := _race.manager
	manager.driven_elsewhere = PackedByteArray([0, 1])
	manager.powers.remote_input = func(_slot: int) -> KartInput:
		var input := KartInput.new()
		input.look_back = true
		return input
	_put(0, 40.0)
	_put(1, 48.0)
	manager.powers.fire(0, FLASH)
	for i: int in Simulation.ticks(VisionEffect.FLASH_WAIT_TIME):
		manager.step()
	assert_false(manager.get_input(1).look_back)
	assert_not_null(_mark(1), "host sees the guest looking back")


func test_shield_and_untouchability_stop_the_flash() -> void:
	await _start(5)
	var powers := _race.manager.powers
	_put(0, 30.0)
	_put(1, 24.0, -2.0)
	_put(2, 24.0)
	_put(3, 24.0, 2.0)
	_put(4, 24.0, 4.0)
	var stopped: Array[int] = []
	powers.strike_stopped.connect(func(victim: int, _by: int) -> void: stopped.append(victim))
	powers.fire(1, SHIELD)
	powers.fire(2, STAR)
	powers.fire(4, SOIN)
	powers.fire(0, FLASH)
	for i: int in 30:
		_race.manager.step()
	assert_eq(stopped, [1])
	assert_false(powers.is_protected(1))
	assert_true(powers.is_protected(2))
	assert_null(_mark(1))
	assert_null(_mark(2))
	assert_null(_mark(4), "Soin blocks Flash")
	assert_not_null(_mark(3))


func test_flash_reaches_farther_and_replaces_ink_without_downgrading_close_flash() -> void:
	await _start(3)
	var powers := _race.manager.powers
	_put(0, 32.0)
	_put(1, 24.0)
	_put(2, 2.0)
	powers.fire(0, INK)
	assert_not_null(_mark(1))
	assert_true(powers.can_fire(0, FLASH))
	assert_true(powers.can_fire(0, INK))
	powers.fire(0, FLASH)
	for i: int in 30:
		_race.manager.step()
	assert_same(_mark(1).power, FLASH)
	assert_eq(_mark(1).count, VisionEffect.FLASH_TIER_CLOSE)
	assert_same(_mark(2).power, FLASH)
	assert_eq(_mark(2).count, VisionEffect.FLASH_TIER_FAR)
	_put(2, 60.0)
	powers.fire(2, FLASH)
	for i: int in 30:
		_race.manager.step()
	assert_eq(_mark(1).count, VisionEffect.FLASH_TIER_CLOSE, "weaker flash does not downgrade stronger flash")


func test_two_local_views_show_their_own_ink_and_flash_until_the_marks_end() -> void:
	await _start(2)
	_put(0, 30.0)
	_put(1, 22.5) # ~7.7 m behind -> TIER_CLOSE (168 ticks, hold 120)
	var manager := _race.manager
	var effects: Array[ScreenEffects] = []
	for i: int in 2:
		var view := PlayerView.new()
		view.slot_index = i
		view.race_manager = manager
		view.kart = _race.karts[i]
		view.area = PlayerView.layout(2)[i]
		_race.world.add_child(view)
		effects.append(view.screen_effects)
		assert_same(view.screen_effects._vision.get_viewport(), view.viewport)
		assert_eq(view.screen_effects._vision.anchor_right, 1.0)
		assert_eq(view.screen_effects._vision.anchor_bottom, 1.0)
	for item: ItemDef in [INK, FLASH]:
		var ticks := 168 if item == FLASH else 144
		var hold := 120 if item == FLASH else 39
		manager.powers.fire(0, item)
		if item == FLASH:
			for step_i: int in 30:
				manager.step()
		assert_not_null(_mark(1))
		assert_eq(_mark(1).ticks_left, ticks)
		var last_alpha := 1.0
		for tick: int in ticks:
			for effect: ScreenEffects in effects:
				effect._process(0.0)
			assert_false(effects[0]._vision.visible)
			assert_true(effects[1]._vision.visible)
			var alpha := effects[1]._vision.color.a
			assert_lte(alpha, last_alpha, "opacity never goes back up")
			if tick == hold:
				assert_eq(effects[1]._vision.color, Color.WHITE)
				assert_eq(effects[1]._vision.material != null, item == INK)
			elif tick == hold + (ticks - hold) / 2:
				assert_almost_eq(alpha, 0.5, 0.015)
			last_alpha = alpha
			manager.step()
		assert_null(_mark(1))
		effects[1]._process(0.0)
		assert_false(effects[1]._vision.visible)


func test_mark_survives_respawn_and_leaves_human_controls_alone() -> void:
	await _start(2)
	_put(0, 30.0)
	_put(1, 20.0)
	var manager := _race.manager
	manager.powers.fire(0, INK)
	manager._respawn_at(1, 20.0)
	assert_eq(_mark(1).ticks_left, 144)
	var driver := manager.slots[1].input_source as Driver
	driver.input = KartInput.create(0.6, 0.1, -0.5, true)
	manager.step()
	assert_true(manager._driving_inputs[1].equals(driver.input))
	manager.powers.kart_finished(1)
	assert_null(_mark(1))


func test_bot_waits_for_an_unprotected_target_then_uses_ink() -> void:
	await _start(2, 0)
	var manager := _race.manager
	_give(0, INK)
	_put(0, 20.0)
	_put(1, 80.0)
	manager.powers.fire(1, SHIELD)
	for i: int in 12:
		manager.step()
	assert_same(manager.items.held[0], INK)
	manager.powers.end_effect(1, _race.karts[1].state.effects[0])
	for i: int in 16:
		manager.step()
	assert_null(manager.items.held[0])
	assert_not_null(_mark(1))


func _steer_reaction(item: ItemDef) -> int:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	skill.turn_error = 0.0
	await _start(2, 1, skill)
	var manager := _race.manager
	if item == FLASH:
		_put(0, 31.0, 0.0)
		_put(1, 24.0, 0.0, 0.0)
		manager.powers.fire(0, FLASH)
		for step_i: int in 30:
			manager.step()
		assert_not_null(_mark(1))
		var kart := _race.karts[1]
		var frame := _race.track.path.frame_at(24.0)
		var state := kart.capture_state()
		state.transform = frame.translated_local(Vector3(1.5, kart.rest_height(), 0.0))
		state.velocity = -frame.basis.z * 12.0
		state.grounded = true
		kart.restore_state(state)
		manager._positions[1] = state.transform.origin
		manager._track_distances[1] = 24.0
		_put(0, 34.0, -4.0)
		manager.slots[1].input_source.begin(manager, 1)
	else:
		_put(0, 34.0, -4.0)
		_put(1, 24.0, 1.5, 12.0)
		if item != null:
			manager.powers.fire(0, item)
			assert_not_null(_mark(1))
	var first_steer := -1
	for tick: int in 24:
		manager.step()
		if first_steer == -1 and absf(manager.get_input(1).steer) > 0.02:
			first_steer = tick
	_race.dispose()
	_race = null
	return first_steer


func test_bots_react_to_a_lateral_error_later_with_ink_and_later_still_with_flash() -> void:
	var clear: int = await _steer_reaction(null)
	var ink: int = await _steer_reaction(INK)
	var flash: int = await _steer_reaction(FLASH)
	assert_eq(clear, Simulation.ticks(Lab.MEDIUM.reaction_time))
	assert_eq(ink - clear, 4)
	assert_eq(flash - clear, 8)
	assert_gt((FLASH.effects[0] as VisionEffect).aim_error, (INK.effects[0] as VisionEffect).aim_error)


func test_a_marked_bot_still_drives_through_the_hairpin() -> void:
	for item: ItemDef in [INK, FLASH]:
		await _start(2, 1, Lab.EASY)
		var manager := _race.manager
		var entry := _race.track.path.segment_range(11).x - 9.0
		if item == FLASH:
			_put(0, entry + 7.5, 0.0, 0.0)
			_put(1, entry, 0.0, 0.0)
			manager.powers.fire(0, FLASH)
			for step_i: int in 30:
				manager.step()
			assert_not_null(_mark(1))
			var kart := _race.karts[1]
			var frame := _race.track.path.frame_at(entry)
			var state := kart.capture_state()
			state.transform = frame.translated_local(Vector3(0.0, kart.rest_height(), 0.0))
			state.velocity = -frame.basis.z * 13.0
			state.grounded = true
			kart.restore_state(state)
			manager._positions[1] = state.transform.origin
			manager._track_distances[1] = entry
			_put(0, entry + 12.0, -3.8, 18.0)
		else:
			_put(0, entry + 10.0, -3.8, 18.0)
			_put(1, entry, 0.0, 13.0)
			manager.powers.fire(0, item)
		assert_not_null(_mark(1))
		var respawns: Array[int] = []
		manager.kart_respawned.connect(func(index: int) -> void: respawns.append(index))
		var widest := 0.0
		for tick: int in 180:
			manager.step()
			var frame := _race.track.path.frame_at(manager.track_distance(1))
			var across := (_race.karts[1].state.transform.origin - frame.origin).dot(frame.basis.x)
			widest = maxf(widest, absf(across))
		assert_gt(manager.track_distance(1) - entry, 28.0, item.display_name)
		assert_lt(widest, _race.track.definition.road_width * 0.5, item.display_name)
		assert_false(respawns.has(1))
		_race.dispose()
		_race = null


func test_ruses_draws_ink_for_the_leader_and_flash_with_enough_gap() -> void:
	assert_true(DECK.is_valid())
	assert_same(DECK.defence, INK)
	assert_same(INK.strong_version, FLASH)
	assert_eq(INK.family, ItemDef.Family.DEFENCE)
	assert_eq(FLASH.family, INK.family)
	assert_ne(RaceAudio.power_sound(INK), &"")
	assert_eq(RaceAudio.power_sound(FLASH), RaceAudio.power_sound(INK))
	for preset: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		assert_false(preset.items.has(INK))
		assert_false(preset.decks.has(DECK))
	var rules := ItemRules.new()
	rules.items = DECK.items()
	rules.strong_chance = 1.0
	assert_same(rules.draw(INK.family, 0.1, 0.0, 1, 8.0, DECK), INK)
	assert_same(rules.draw(INK.family, 0.1, 0.0, 8, 8.0, DECK), FLASH)


func _record(replay: Array = []) -> Dictionary:
	var rules := ItemRules.new()
	rules.items = [INK]
	rules.strong_chance = 1.0
	var slots := Lab.bots(8, Lab.MEDIUM)
	var inputs: Array[Array] = []
	for i: int in slots.size():
		inputs.append([])
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race(1)
	var hits: Array[Vector3i] = []
	manager.powers.kart_hit.connect(
			func(victim: int, by: int) -> void: hits.append(Vector3i(manager.tick, victim, by)))
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var ink_ticks := 0
	var flash_ticks := 0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(80.0):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.items.uses_left, manager.items.box_back_ticks]
		for i: int in slots.size():
			inputs[i].append(manager.get_input(i).copy())
			data.append(race.karts[i].state.to_array())
			var held := manager.items.held[i]
			data.append(held.resource_path if held != null else "")
			var mark := VisionEffect.on_kart(race.karts[i])
			if mark != null:
				ink_ticks += int(mark.power == INK)
				flash_ticks += int(mark.power == FLASH)
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "hits": hits, "ink": ink_ticks,
			"flash": flash_ticks, "finished": finished}


func test_a_race_with_vision_marks_is_identical_with_the_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	var hits: Array = first["hits"]
	gut.p("Touches = %d, Encre = %d ticks, Flash = %d ticks" % [hits.size(), first["ink"], first["flash"]])
	assert_gt(hits.size(), 0)
	assert_gt(first["ink"] as int, 0)
	assert_gt(first["flash"] as int, 0)
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	for result: Dictionary in [again, replay]:
		assert_true(result["finished"])
		assert_eq(result["hits"], hits)
		assert_eq(result["ink"], first["ink"])
		assert_eq(result["flash"], first["flash"])
		assert_eq(result["hash"], first["hash"])
