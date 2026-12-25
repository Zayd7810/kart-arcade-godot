extends GutTest
## Black Night ulti (Noctambule): gauge and trigger, split-screen per-view
## darkness (launcher lightly darkened, others near black), progressive return
## to light, kart headlights only while night lasts, bots slowed in reflexes and
## accuracy (except the launcher) while staying on the road, bots triggering it
## sensibly, selectable character, and bit-identical seed & replay.

const Lab := preload("res://tests/support/race_lab.gd")
const SESSION := preload("res://ui/race_session.tscn")
const NOCTAMBULE: CharacterDef = preload("res://abilities/personnages/noctambule.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")


class Driver extends InputSource:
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


func _start(characters: Array[CharacterDef], bot_slots: Array[int] = [],
		skill: BotSkill = Lab.MEDIUM) -> RaceManager:
	_drivers.clear()
	var slots: Array[PlayerSlot] = []
	for i: int in characters.size():
		var slot: PlayerSlot
		if bot_slots.has(i):
			slot = PlayerSlot.bot(i, skill)
			_drivers.append(null)
		elif i < PlayerSlot.MAX_LOCAL_PLAYERS:
			var driver := Driver.new()
			_drivers.append(driver)
			slot = PlayerSlot.local_human(i, i + 1, driver)
		else:
			var driver := Driver.new()
			_drivers.append(driver)
			slot = PlayerSlot.new(i, PlayerSlot.Kind.REMOTE, driver)
		slot.character = characters[i]
		slots.append(slot)
	_race = Lab.build(self, slots, 41, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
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


func _press_ulti(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false


func test_gauge_trigger_protections_and_duration() -> void:
	var manager: RaceManager = await _start([NOCTAMBULE, NOCTAMBULE, GARDIEN, FONCEUR])
	var powers := manager.powers
	var abilities := manager.abilities
	var ulti := NOCTAMBULE.ulti
	var effect := ulti.effects[0] as BlackNightEffect
	assert_not_null(effect)
	assert_eq(effect.counts_as_hit(), false)

	var reached: Array[int] = []
	powers.kart_reached.connect(func(victim: int, _by: int, _power: PowerDef) -> void: reached.append(victim))
	var hits: Array[int] = []
	powers.kart_hit.connect(func(victim: int, _by: int) -> void: hits.append(victim))

	# Shield on kart 2, untouchable on kart 3.
	powers.fire(2, SHIELD)
	powers.fire(3, STAR)

	abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(abilities.gauges[0], 0.0, "gauge emptied on trigger")
	assert_true(abilities.is_acting(0), "launcher is acting")
	assert_false(abilities.is_acting(1), "another Noctambule victim is not acting")
	assert_true(hits.is_empty(), "Black Night does not spin out or count as hit")
	assert_eq(reached, [1], "unshielded kart 1 reached; shielded 2 and untouchable 3 spared")
	assert_false(powers.is_protected(2), "shield consumed")

	var mark_launcher := BlackNightEffect.on_kart(_race.karts[0])
	var mark_victim := BlackNightEffect.on_kart(_race.karts[1])
	assert_not_null(mark_launcher)
	assert_not_null(mark_victim)
	assert_eq(mark_launcher.count, BlackNightEffect.ROLE_LAUNCHER)
	assert_eq(mark_victim.count, BlackNightEffect.ROLE_VICTIM)
	assert_eq(mark_victim.ticks_left, Simulation.ticks(effect.duration) - 1)

	# Victim Noctambule still fills its gauge with time while launcher does not.
	var victim_before := abilities.gauges[1]
	manager.step()
	assert_eq(abilities.gauges[0], 0.0, "launcher gauge paused from time while acting")
	assert_gt(abilities.gauges[1], victim_before, "victim Noctambule gauge still fills")


func test_split_screen_views_headlights_and_progressive_return_to_light() -> void:
	var manager: RaceManager = await _start([NOCTAMBULE, GARDIEN, SEMEUR])
	var visuals: Array[KartVisual] = []
	for kart: Kart in _race.karts:
		var visual := KartVisual.new()
		kart.add_child(visual)
		visuals.append(visual)
	var views: Array[PlayerView] = []
	for i: int in 2:
		var view := PlayerView.new()
		view.slot_index = i
		view.race_manager = manager
		view.kart = _race.karts[i]
		view.area = PlayerView.layout(2)[i]
		_race.world.add_child(view)
		views.append(view)
	await wait_physics_frames(2)

	for visual: KartVisual in visuals:
		assert_false(visual.are_headlights_on(), "headlights off by day")
	for view: PlayerView in views:
		view.screen_effects._process(0.0)
		assert_false(view.night_mask.visible)
		assert_eq(view.screen_effects.night_darkness, 0.0)

	# Shield kart 2 to prove headlights STILL turn on for every kart in the race.
	manager.powers.fire(2, SHIELD)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	for _tick: int in Simulation.ticks(BlackNightEffect.FADE_IN_TIME):
		manager.step()
	await wait_physics_frames(1)

	var effect := NOCTAMBULE.ulti.effects[0] as BlackNightEffect
	var total_ticks := Simulation.ticks(effect.duration)
	var hold_ticks := Simulation.ticks(effect.hold_time)
	var fade_ticks := total_ticks - hold_ticks

	for visual: KartVisual in visuals:
		assert_true(visual.are_headlights_on(), "all karts turn headlights on during night")
		assert_eq(visual._headlight.spot_range, 7.0)
	views[0].screen_effects._process(0.0)
	views[1].screen_effects._process(0.0)
	views[0]._process(0.0)
	views[1]._process(0.0)
	assert_false(views[0].night_mask.visible)
	assert_true(views[1].night_mask.visible)
	assert_eq(views[0].screen_effects.night_darkness, 0.0, "launcher keeps the entire road visible")
	assert_eq(views[1].screen_effects.night_darkness, 0.90, "victim view keeps some ambient light")
	var mask := views[1].night_mask.material_override as ShaderMaterial
	for visual: KartVisual in visuals:
		for bulb: MeshInstance3D in visual._headlight_bulbs + visual._taillight_bulbs:
			assert_true(bulb.visible)
			assert_gt(bulb.material_override.render_priority, mask.render_priority,
					"each lamp is drawn above the darkness, even far from the viewer")
	var victim_hud := views[1].race_hud
	assert_lt(views[1].screen_effects.layer, victim_hud.layer, "HUD stays above night layer")
	assert_true(victim_hud._place.is_visible_in_tree())
	assert_true(victim_hud._item.is_visible_in_tree())

	# Step through full hold + fade and verify monotonic progressive return to light.
	var last_victim := views[1].screen_effects.night_darkness
	var mid_fade_seen := false
	while BlackNightEffect.on_kart(_race.karts[1]) != null:
		views[1].screen_effects._process(0.0)
		var cur := views[1].screen_effects.night_darkness
		assert_lte(cur, last_victim + 1e-5, "darkness never jumps back up")
		var left := BlackNightEffect.on_kart(_race.karts[1]).ticks_left
		if left == fade_ticks / 2:
			assert_almost_eq(cur, 0.45, 0.03, "halfway through progressive return")
			mid_fade_seen = true
		last_victim = cur
		manager.step()
	assert_true(mid_fade_seen)

	await wait_physics_frames(1)
	for visual: KartVisual in visuals:
		assert_false(visual.are_headlights_on(), "headlights turn off once night ends")
	for view: PlayerView in views:
		view.screen_effects._process(0.0)
		view._process(0.0)
		assert_false(view.night_mask.visible)
		assert_eq(view.screen_effects.night_darkness, 0.0)


func _steer_reaction(launcher: int, bot_index: int) -> int:
	var skill := Lab.MEDIUM.duplicate() as BotSkill
	skill.line_wander = 0.0
	skill.turn_error = 0.0
	var manager: RaceManager = await _start([NOCTAMBULE, GARDIEN], [bot_index], skill)
	_put(0, 30.0, 0.0, 12.0)
	_put(1, 24.0, 1.5, 12.0)
	if launcher >= 0:
		manager.abilities.gauges[launcher] = 1.0
		manager.powers.fire(launcher, NOCTAMBULE.ulti)
	var first_steer := -1
	for tick: int in 24:
		manager.step()
		if first_steer == -1 and absf(manager.get_input(bot_index).steer) > 0.02:
			first_steer = tick
	_race.dispose()
	_race = null
	return first_steer


func test_bots_other_than_launcher_react_slower_and_stay_on_road_through_hairpin() -> void:
	var clear: int = await _steer_reaction(-1, 1)
	var affected: int = await _steer_reaction(0, 1)
	var as_launcher: int = await _steer_reaction(0, 0)
	var night := NOCTAMBULE.ulti.effects[0] as BlackNightEffect
	assert_eq(clear, Simulation.ticks(Lab.MEDIUM.reaction_time))
	assert_eq(affected - clear, night.steer_delay, "affected bot reacts slower during night")
	assert_eq(as_launcher, clear, "launcher bot keeps its normal reflexes")

	# Constructed case: Easy bot in Black Night still navigates the hairpin without leaving the road.
	var manager: RaceManager = await _start([NOCTAMBULE, GARDIEN], [1], Lab.EASY)
	var entry := _race.track.path.segment_range(11).x - 9.0
	_put(0, entry + 12.0, -3.5, 18.0)
	_put(1, entry, 0.0, 13.0)
	manager.powers.fire(0, NOCTAMBULE.ulti)
	assert_true(BlackNightEffect.is_affected(_race.karts[1]))
	var respawns: Array[int] = []
	manager.kart_respawned.connect(func(index: int) -> void: respawns.append(index))
	var widest := 0.0
	for tick: int in 240:
		manager.step()
		var frame := _race.track.path.frame_at(manager.track_distance(1))
		var across := (_race.karts[1].state.transform.origin - frame.origin).dot(frame.basis.x)
		widest = maxf(widest, absf(across))
	assert_gt(manager.track_distance(1) - entry, 35.0)
	assert_lt(widest, _race.track.definition.road_width * 0.5, "bot stays on the road during Black Night")
	assert_false(respawns.has(1), "no respawn in the hairpin")


func test_bot_triggers_black_night_at_a_sensible_moment() -> void:
	var manager: RaceManager = await _start([NOCTAMBULE, GARDIEN], [0], Lab.MEDIUM)
	var used: Array[PowerDef] = []
	manager.abilities.ulti_used.connect(func(_slot: int, ulti: PowerDef) -> void: used.append(ulti))
	# On a straight far from any rival and before curves: wait until close or curve.
	_put(0, 10.0, 0.0, 18.0)
	_put(1, 200.0, 0.0, 18.0)
	manager.abilities.gauges[0] = 1.0
	for tick: int in 90:
		manager.step()
		if not used.is_empty():
			break
	assert_false(used.is_empty(), "bot triggers Black Night once approaching the curve / within wait window")
	assert_same(used[0], NOCTAMBULE.ulti)


func _record(replay: Array = []) -> Dictionary:
	var slots: Array[PlayerSlot] = []
	var chars: Array[CharacterDef] = [
		NOCTAMBULE, FONCEUR, GARDIEN, SEMEUR,
		preload("res://abilities/personnages/colosse.tres"),
		preload("res://abilities/personnages/lilliput.tres"),
		preload("res://abilities/personnages/fantome.tres"),
		preload("res://abilities/personnages/artificier.tres"),
	]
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
		slot.character = chars[i % chars.size()]
		slots.append(slot)
	var race := Lab.build(self, slots, 31, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.start_race()
	var night_uses := [0]
	var catalogue_uses: Array[String] = []
	var night_ticks := 0
	manager.abilities.ulti_used.connect(func(slot: int, ulti: PowerDef) -> void:
		if ulti == NOCTAMBULE.ulti:
			night_uses[0] += 1
		if (slot == 0 or slot >= 4) and not catalogue_uses.has(ulti.display_name):
			catalogue_uses.append(ulti.display_name))
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var last := manager.go_tick + Simulation.ticks(60.0 * manager.progress.laps)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < last:
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
				manager.progress.race_distances, manager.abilities.gauges]
		for i: int in slots.size():
			inputs[i].append(manager.get_input(i).copy())
			data.append(race.karts[i].state.to_array())
			if BlackNightEffect.is_affected(race.karts[i]):
				night_ticks += 1
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	return {"hash": hashes.finish(), "inputs": inputs, "uses": night_uses[0],
			"night_ticks": night_ticks, "finished": finished, "catalogue_uses": catalogue_uses}


func test_bot_race_with_several_catalogue_ultis_is_identical_with_same_seed_and_in_replay() -> void:
	var first: Dictionary = await _record()
	gut.p("Nuit noire en course : %d déclenchements, %d ticks affectés" % [first["uses"], first["night_ticks"]])
	assert_true(first["finished"])
	assert_gt(int(first["uses"]), 0, "Black Night triggered in race")
	assert_gt(int(first["night_ticks"]), 0, "karts affected during race")
	assert_gte(first["catalogue_uses"].size(), 3, "several distinct catalogue ultis fired")
	var again: Dictionary = await _record()
	var replay: Dictionary = await _record(first["inputs"])
	for result: Dictionary in [again, replay]:
		assert_true(result["finished"])
		assert_eq(result["uses"], first["uses"])
		assert_eq(result["night_ticks"], first["night_ticks"])
		assert_eq(result["catalogue_uses"], first["catalogue_uses"])
		assert_eq(result["hash"], first["hash"])


func test_darkest_night_hides_vision_flash_until_the_fade() -> void:
	var manager := await _start([NOCTAMBULE, FONCEUR])
	var flash: ItemDef = preload("res://items/objets/flash.tres")
	manager.powers.fire(0, NOCTAMBULE.ulti)
	manager.powers.strike(1, RacePowers.Strike.new(0, flash, flash.effects[0]))
	BlackNightEffect.on_kart(_race.karts[1]).ticks_left -= Simulation.ticks(BlackNightEffect.FADE_IN_TIME)
	var view := ScreenEffects.new()
	view.kart = _race.karts[1]
	add_child_autofree(view)
	view._process(0.0)
	assert_eq(view.night_darkness, 0.90)
	assert_false(view._vision.visible, "flash cannot brighten the entire view during the hold")
	BlackNightEffect.on_kart(view.kart).ticks_left = 45
	view._process(0.0)
	assert_true(view._vision.visible)
	assert_gt((view._vision.get_parent() as CanvasLayer).layer, view.layer)
	manager.powers.end_effect(1, VisionEffect.on_kart(view.kart))
	view._process(0.0)
	assert_almost_eq(view.night_darkness, 0.45, 0.03)
	assert_false(view._vision.visible)


func test_night_filter_uses_a_private_forward_beam_without_edge_markers() -> void:
	var session: Node3D = SESSION.instantiate()
	var sources: Array[InputSource] = [Driver.new(), Driver.new(), Driver.new()]
	session.set("player_sources", sources)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", "user://absent_reglages_course.cfg")
	session.set("level", 1)
	session.set("laps", 1)
	add_child_autofree(session)
	await wait_physics_frames(2)

	var manager: RaceManager = session.get("race_manager")
	manager.stop()
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick

	var track: Track = session.get("track")
	var views: Array[PlayerView] = []
	views.assign(session.get("views"))
	var indices: Array[int] = []
	indices.assign(session.get("player_indices"))
	assert_eq(views.size(), 3)
	var sun: DirectionalLight3D = session.get("_sun")
	var day := CartoonStyle.day_palette(int(session.get("render_style")))
	assert_eq(sun.light_energy, float(day["sun_energy"]))

	for view: PlayerView in views:
		view._process(0.0)
		assert_eq(view.camera.cull_mask & PlayerView.NIGHT_LAYERS, view.night_mask.layers)
		assert_false(view.night_mask.visible)

	# Player 0 launches Black Night, player 1 is plunged into night, player 2 is shielded.
	manager.slots[indices[0]].character = NOCTAMBULE
	manager.powers.fire(indices[2], SHIELD)
	manager.powers.fire(indices[0], NOCTAMBULE.ulti)
	for _tick: int in Simulation.ticks(BlackNightEffect.FADE_IN_TIME):
		manager.step()
	session._process(0.0)
	for view: PlayerView in views:
		view._process(0.0)
	assert_lt(sun.light_energy, float(day["sun_energy"]), "shared sky and light darken")
	assert_false(views[0].night_mask.visible)
	assert_true(views[1].night_mask.visible)
	assert_false(views[2].night_mask.visible)
	assert_true(track.find_children("BordsRoute*", "MeshInstance3D", false, false).is_empty())

	var victim := manager.karts[indices[1]]
	var mark := BlackNightEffect.on_kart(victim)
	var mat := views[1].night_mask.material_override as ShaderMaterial
	var lamp := victim.get_global_transform_interpolated() * KartVisual.headlight_pose(victim)
	assert_eq(mat.get_shader_parameter(&"beam_origin"), lamp.origin)
	assert_eq(mat.get_shader_parameter(&"beam_direction"), -lamp.basis.z.normalized())
	assert_almost_eq(float(mat.get_shader_parameter(&"beam_edge_cos")), cos(deg_to_rad(44.0)), 0.001)
	assert_eq(float(mat.get_shader_parameter(&"beam_range")), 7.0)
	assert_almost_eq(float(mat.get_shader_parameter(&"darkness")), 0.90, 0.001)

	mark.ticks_left = 45
	views[1]._process(0.0)
	assert_almost_eq(float(mat.get_shader_parameter(&"darkness")), 0.45, 0.03)

	manager.powers.end_effect(indices[1], mark)
	views[1]._process(0.0)
	assert_false(views[1].night_mask.visible)
