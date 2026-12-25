extends GutTest
## Tests for the "Ivresse" ulti (DrunkEffect, Fêtard character):
## gauge & trigger, hits all other racing karts (never caster), shield and
## untouchability protection, split-screen shader overlay only on touched views,
## soft steering (lag + deterministic drift) in "Entre amis" vs intact in
## "Compétition", recovery on expiry, bot penalties and pack trigger, and
## full-race determinism & replay.

const Lab := preload("res://tests/support/race_lab.gd")
const SessionScript := preload("res://ui/race_session.gd")
const FETARD: CharacterDef = preload("res://abilities/personnages/fetard.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const IVRESSE: PowerDef = preload("res://abilities/ultis/ivresse.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
const TICKS: int = 360


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


class Standings extends RaceProgress:
	var done: Array[int] = []

	func has_finished(index: int) -> bool:
		return done.has(index)

	func update(_tick: int, _from: PackedVector3Array, _to: PackedVector3Array,
			_along: PackedFloat64Array, _driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
		return PackedInt32Array()


var _race: Lab.Race
var _drivers: Array[Driver] = []
var _hits: Array[Vector2i] = []
var _stopped: Array[Vector2i] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


func _start(count: int, bot_slot: int = -1, skill: BotSkill = Lab.MEDIUM,
		rules: ItemRules = Lab.ITEMS, with_standings: bool = false) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	_drivers.clear()
	_hits.clear()
	_stopped.clear()
	for i: int in count:
		var driver := Driver.new()
		_drivers.append(driver)
		var slot := PlayerSlot.bot(i, skill) if i == bot_slot else PlayerSlot.local_human(i, i + 1, driver)
		slot.character = FETARD if i == 0 else FONCEUR
		slots.append(slot)
	_race = Lab.build(self, slots, 31, rules)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	if with_standings:
		var standings := Standings.new(manager.checkpoints, 1, count, manager.go_tick)
		for i: int in count:
			standings.places[i] = i + 1
			standings.gates_passed[i] = 1
		manager.progress = standings
	manager.powers.kart_hit.connect(func(victim: int, by: int) -> void: _hits.append(Vector2i(victim, by)))
	manager.powers.strike_stopped.connect(func(victim: int, by: int) -> void: _stopped.append(Vector2i(victim, by)))
	return manager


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
	return DrunkEffect.on_kart(_race.karts[index])


func _press_ulti(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false


func _steps(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func test_character_and_ulti_are_configured_in_catalogue() -> void:
	assert_eq(FETARD.display_name, "Fêtard")
	assert_same(FETARD.ulti, IVRESSE)
	assert_eq(IVRESSE.display_name, "Ivresse")
	assert_ne(IVRESSE.description, "")
	assert_eq(IVRESSE.sound, &"", "sound comes from its brick")
	assert_eq(RaceAudio.power_sound(IVRESSE), &"ivresse")
	assert_true(SessionScript.CHARACTERS.has(FETARD))
	var drunk := IVRESSE.effects[0] as DrunkEffect
	assert_almost_eq(drunk.duration, 6.0, 0.001)
	assert_eq(drunk.steer_lag, 9)
	assert_almost_eq(drunk.steer_drift, 0.20, 0.001)


func test_gauge_fills_triggers_on_fresh_press_and_strikes_others_only() -> void:
	var manager := await _start(4, -1, Lab.MEDIUM, Lab.ITEMS, true)
	(manager.progress as Standings).done.append(3)
	for i: int in 4:
		_put(i, 20.0 + 10.0 * i)
	assert_eq(manager.abilities.gauges[0], 0.0)
	_steps(Simulation.ticks(2.0))
	assert_gt(manager.abilities.gauges[0], 0.0, "gauge fills with time")
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_lt(manager.abilities.gauges[0], 1.0, "ulti emptied the gauge")
	assert_null(_mark(0), "caster is never hit")
	assert_not_null(_mark(1))
	assert_not_null(_mark(2))
	assert_eq(_mark(1).ticks_left, TICKS - 1)
	assert_eq(_mark(2).ticks_left, TICKS - 1)
	assert_null(_mark(3), "finished kart is not hit")
	assert_eq(_hits, [Vector2i(1, 0), Vector2i(2, 0)])
	assert_false(_race.karts[1].is_spinning())


func test_shield_and_untouchability_protect_against_ivresse() -> void:
	var manager := await _start(4)
	for i: int in 4:
		_put(i, 20.0 + 10.0 * i)
	manager.powers.fire(1, SHIELD)
	manager.powers.fire(2, STAR)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(_stopped, [Vector2i(1, 0)])
	assert_false(manager.powers.is_protected(1), "shield stopped the ulti and was spent")
	assert_true(manager.powers.is_protected(2))
	assert_null(_mark(1), "shielded kart stayed clear")
	assert_null(_mark(2), "untouchable kart stayed clear")
	assert_not_null(_mark(3), "unprotected kart was hit")
	assert_eq(_hits, [Vector2i(3, 0)])


func test_split_screen_two_players_shows_overlay_only_in_touched_view_until_expiry() -> void:
	var manager := await _start(2)
	_put(0, 20.0)
	_put(1, 35.0)
	var views: Array[PlayerView] = []
	for i: int in 2:
		var view := PlayerView.new()
		view.slot_index = i
		view.race_manager = manager
		view.kart = _race.karts[i]
		view.area = PlayerView.layout(2)[i]
		_race.world.add_child(view)
		views.append(view)
		assert_same(view.screen_effects._drunk.get_viewport(), view.viewport)
		assert_eq(view.screen_effects._drunk.anchor_right, 1.0)
		assert_eq(view.screen_effects._drunk.anchor_bottom, 1.0)
		view.screen_effects._process(0.0)
		assert_false(view.screen_effects._drunk.visible)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(_mark(1).ticks_left, TICKS - 1)
	var peak := 0.0
	var faded := false
	for tick: int in TICKS - 1:
		for view: PlayerView in views:
			view.screen_effects._process(0.0)
		assert_false(views[0].screen_effects._drunk.visible, "caster's view stays clear")
		assert_true(views[1].screen_effects._drunk.visible, "victim's view wobbles")
		var level := float(views[1].screen_effects._drunk_material.get_shader_parameter(&"intensity"))
		peak = maxf(peak, level)
		if tick == 30:
			assert_almost_eq(level, 1.0, 0.01, "reaches full intensity smoothly")
		if tick == TICKS - 20:
			assert_lt(level, 0.9, "fades out smoothly near the end")
			faded = true
		manager.step()
	assert_almost_eq(peak, 1.0, 0.01)
	assert_true(faded)
	assert_null(_mark(1))
	views[1].screen_effects._process(0.0)
	assert_false(views[1].screen_effects._drunk.visible, "overlay hides when effect expires")


func test_soft_steering_lags_and_drifts_in_friends_and_returns_to_normal() -> void:
	var manager := await _start(2, -1, Lab.MEDIUM, Lab.ITEMS)
	assert_true(manager.powers.soft_driving_enabled(), "Entre amis enables soft steering")
	_put(0, 20.0)
	_put(1, 40.0, 0.0, 18.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_not_null(_mark(1))
	var effect := _mark(1).effect as DrunkEffect
	_drivers[1].input = KartInput.create(1.0, 0.0, 1.0, false)
	manager.step()
	assert_eq(manager.get_input(1).steer, 1.0, "raw input is recorded unmodified")
	assert_lt(absf(manager._driving_inputs[1].steer), 0.25, "steering arrives late on the first tick")
	_steps(effect.steer_lag)
	assert_gt(manager._driving_inputs[1].steer, 0.8, "requested steering arrives after steer_lag ticks")
	# Neutral steering still drifts deterministically.
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.0, false)
	_steps(effect.steer_lag + 2)
	var max_drift := 0.0
	for i: int in 40:
		manager.step()
		assert_eq(manager.get_input(1).steer, 0.0)
		max_drift = maxf(max_drift, absf(manager._driving_inputs[1].steer))
	assert_gt(max_drift, 0.05, "steering drifts deterministically")
	assert_lte(max_drift, effect.steer_drift + 0.001)
	# Survives respawn and returns to normal once expired.
	manager._respawn_at(1, 40.0)
	assert_not_null(_mark(1), "survives respawn")
	_drivers[1].input = KartInput.create(0.0, 0.0, 0.0, false)
	_steps(_mark(1).ticks_left)
	assert_null(_mark(1))
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.75, false)
	manager.step()
	assert_true(manager._driving_inputs[1].equals(_drivers[1].input), "steering back to normal after expiry")


func test_competition_applies_the_same_drunk_steering_as_entre_amis() -> void:
	var manager := await _start(2, -1, Lab.MEDIUM, Lab.COMPETITION)
	_put(0, 20.0)
	_put(1, 40.0, 0.0, 18.0)
	var view := PlayerView.new()
	view.slot_index = 1
	view.race_manager = manager
	view.kart = _race.karts[1]
	view.area = PlayerView.layout(2)[1]
	_race.world.add_child(view)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_not_null(_mark(1))
	view.screen_effects._process(0.0)
	assert_true(view.screen_effects._drunk.visible, "visual overlay runs in Compétition")
	var effect := _mark(1).effect as DrunkEffect
	_drivers[1].input = KartInput.create(1.0, 0.0, 1.0, false)
	manager.step()
	assert_lt(absf(manager._driving_inputs[1].steer), 0.25, "Compétition applies steering lag too")
	_steps(effect.steer_lag)
	assert_gt(manager._driving_inputs[1].steer, 0.75, "requested steering arrives after steer_lag ticks")
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.0, false)
	_steps(effect.steer_lag + 2)
	var max_drift := 0.0
	for i: int in 40:
		manager.step()
		max_drift = maxf(max_drift, absf(manager._driving_inputs[1].steer))
	assert_gt(max_drift, 0.08, "Compétition applies deterministic drift too")
	assert_lte(max_drift, effect.steer_drift + 0.001)


func test_autopilot_ignores_soft_steering_in_friends() -> void:
	var manager := await _start(2)
	_put(0, 20.0)
	_put(1, 40.0, 0.0, 18.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	manager.powers.fire(1, ROCKET)
	manager.step()
	assert_not_null(_mark(1), "Ivresse is still active under the autopilot")
	assert_true(manager.powers.is_taken_over(1))
	assert_true(manager._driving_inputs[1].equals(manager.get_input(1)))


func _steer_reaction(drunk: bool) -> int:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	skill.turn_error = 0.0
	var manager := await _start(2, 1, skill, Lab.COMPETITION)
	_put(0, 20.0, -4.0)
	_put(1, 24.0, 1.5, 12.0)
	if drunk:
		manager.abilities.gauges[0] = 1.0
		_press_ulti(0)
		assert_not_null(_mark(1))
	else:
		manager.step()
	var first_steer := -1
	for tick: int in 24:
		manager.step()
		if first_steer == -1 and absf(manager.get_input(1).steer) > 0.02:
			first_steer = tick
	_race.dispose()
	_race = null
	return first_steer


func test_affected_bot_reacts_later_and_stays_on_road_in_hairpin() -> void:
	var clear: int = await _steer_reaction(false)
	var drunk: int = await _steer_reaction(true)
	assert_eq(clear + 1, Simulation.ticks(Lab.MEDIUM.reaction_time))
	assert_eq(drunk - clear, (IVRESSE.effects[0] as DrunkEffect).bot_steer_delay)
	for rules: ItemRules in [Lab.ITEMS, Lab.COMPETITION]:
		var manager := await _start(2, 1, Lab.MEDIUM, rules)
		var entry := _race.track.path.segment_range(11).x - 9.0
		_put(0, entry - 15.0, -3.8, 12.0)
		_put(1, entry, 0.0, 13.0)
		manager.abilities.gauges[0] = 1.0
		_press_ulti(0)
		assert_not_null(_mark(1))
		var respawns: Array[int] = []
		manager.kart_respawned.connect(func(index: int) -> void: respawns.append(index))
		var widest := 0.0
		for tick: int in TICKS:
			manager.step()
			var frame := _race.track.path.frame_at(manager.track_distance(1))
			var across := (_race.karts[1].state.transform.origin - frame.origin).dot(frame.basis.x)
			widest = maxf(widest, absf(across))
		assert_gt(manager.track_distance(1) - entry, 28.0, rules.display_name)
		assert_lt(widest, _race.track.definition.road_width * 0.5, rules.display_name)
		assert_false(respawns.has(1), rules.display_name)
		assert_null(_mark(1))
		_race.dispose()
		_race = null


func test_bot_triggers_ivresse_in_a_pack_and_waits_when_spread_out() -> void:
	var manager := await _start(4, 0)
	_put(0, 30.0)
	_put(1, 250.0)
	_put(2, 260.0)
	_put(3, 270.0)
	manager.abilities.gauges[0] = 1.0
	watch_signals(manager.abilities)
	_steps(Simulation.ticks(1.5))
	assert_eq(manager.abilities.gauges[0], 1.0, "bot holds ulti when no pack is nearby")
	assert_signal_not_emitted(manager.abilities, "ulti_used")
	var here := manager.track_distance(0)
	_put(1, here + 10.0, -2.0)
	_put(2, here + 18.0, 2.0)
	_steps(15)
	assert_signal_emitted_with_parameters(manager.abilities, "ulti_used", [0, IVRESSE])
	assert_lt(manager.abilities.gauges[0], 1.0, "gauge is spent and starts filling again")
	assert_not_null(_mark(1))
	assert_not_null(_mark(2))


func _record(replay: Array = []) -> Dictionary:
	var characters: Array[CharacterDef] = [FETARD, GARDIEN, FETARD, SEMEUR, FETARD, FONCEUR, FETARD, GARDIEN]
	var slots: Array[PlayerSlot] = []
	var inputs: Array[Array] = []
	for i: int in 8:
		inputs.append([])
		var slot: PlayerSlot
		if replay.is_empty():
			slot = PlayerSlot.bot(i, Lab.MEDIUM)
		else:
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slot = PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames))
		slot.character = characters[i]
		slots.append(slot)
	var race := Lab.build(self, slots, 31, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.start_race(2)
	var ivresse_users: Array[int] = []
	manager.abilities.ulti_used.connect(func(slot: int, ulti: PowerDef) -> void:
		if ulti == IVRESSE:
			ivresse_users.append(slot))
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var drunk_ticks := 0
	var soft_ticks := 0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(120.0):
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.items.uses_left, manager.items.box_back_ticks,
				manager.abilities.gauges.duplicate()]
		for i: int in slots.size():
			var raw := manager.get_input(i)
			inputs[i].append(raw.copy())
			if DrunkEffect.on_kart(race.karts[i]) != null:
				drunk_ticks += 1
				if manager.phase == RaceManager.Phase.RACING and manager._driving_inputs[i].steer != raw.steer:
					soft_ticks += 1
			data.append(race.karts[i].state.to_array())
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "uses": ivresse_users.size(),
			"drunk": drunk_ticks, "soft": soft_ticks, "finished": finished}


func test_a_race_with_ivresse_is_identical_with_the_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	gut.p("Ivresse : %d déclenchements, %d ticks d'effet, %d ticks de conduite molle"
			% [first["uses"], first["drunk"], first["soft"]])
	assert_gt(first["uses"] as int, 0)
	assert_gt(first["drunk"] as int, 0)
	assert_gt(first["soft"] as int, 0)
	assert_true(first["finished"])
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	for result: Dictionary in [again, replay]:
		assert_true(result["finished"])
		assert_eq(result["uses"], first["uses"])
		assert_eq(result["drunk"], first["drunk"])
		assert_eq(result["soft"], first["soft"])
		assert_eq(result["hash"], first["hash"])
