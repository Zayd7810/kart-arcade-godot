extends GutTest

const SESSION := preload("res://ui/race_session.tscn")
const Autopilot := preload("res://tests/support/autopilot_source.gd")
const NOCTAMBULE := preload("res://abilities/personnages/noctambule.tres")
const SOSIE := preload("res://abilities/personnages/sosie.tres")
const DUELLISTE := preload("res://abilities/personnages/duelliste.tres")
const PROJECTILE := preload("res://items/objets/projectile.tres")


class Driver extends Autopilot:
	var keyboard := KeyboardInputSource.new()

	func poll(tick: int) -> KartInput:
		var input := super.poll(tick)
		var buttons := keyboard.poll(tick)
		input.use_ability = buttons.use_ability
		input.use_item = buttons.use_item
		input.aim_item_back = buttons.aim_item_back
		return input


func _start(character: CharacterDef, split: bool = false) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	var driver := Driver.new()
	var sources: Array[InputSource] = [driver]
	if split:
		sources.append(Autopilot.new())
	session.set("player_sources", sources)
	var chosen: Array[CharacterDef] = [character]
	session.set("characters", chosen)
	for setting: String in ["kart", "camera", "gauge", "sound", "quality", "race"]:
		session.set(setting + "_settings_path", "user://live_ultis_absent_" + setting)
	session.set("level", 1)
	session.set("laps", 5)
	add_child_autofree(session)
	var manager: RaceManager = session.get("race_manager")
	driver.kart = session.get("kart")
	driver.path = manager.track.path
	if split:
		var players: Array[int] = session.get("player_indices")
		var second := sources[1] as Autopilot
		second.kart = manager.karts[players[1]]
		second.path = manager.track.path
	manager.set_physics_process(false)
	await wait_physics_frames(2)
	_steps(manager, manager.go_tick + 75)
	return session


func _steps(manager: RaceManager, count: int) -> void:
	for _i: int in count:
		manager.step()


func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ulti(manager: RaceManager, player: int) -> void:
	manager.abilities.gauges[player] = 1.0
	_key(KEY_R, true)
	manager.step()
	_key(KEY_R, false)
	assert_true(manager.get_input(player).use_ability, "le bouton R est lu par KartInput")


func _place(manager: RaceManager, index: int, along: float, across: float) -> void:
	var frame := manager.track.path.frame_at(along)
	frame.origin += frame.basis.x * across + frame.basis.y * manager.karts[index].rest_height()
	var state := manager.karts[index].capture_state()
	state.transform = frame
	state.velocity = -frame.basis.z * 24.0
	state.grounded = true
	manager.karts[index].restore_state(state)
	manager._positions[index] = frame.origin
	manager._track_distances[index] = along
	var gates := manager.checkpoints
	var distance := fposmod(along - gates.distances[0], gates.track_length)
	var passed := 0
	for gate: float in gates.lap_distances:
		if gate >= distance:
			break
		passed += 1
	manager.progress.gates_passed[index] = passed


func test_night_darkens_the_victim_view_and_the_launcher_sky() -> void:
	var session := await _start(NOCTAMBULE, true)
	var manager: RaceManager = session.get("race_manager")
	var player: int = session.get("player_index")
	var sun: DirectionalLight3D = session.get("_sun")
	var environment: Environment = session.get("_environment")
	var sky: ProceduralSkyMaterial = session.get("_sky_material")
	var day := sun.light_energy
	var day_ambient := environment.ambient_light_energy
	var day_sky := sky.sky_top_color
	_ulti(manager, player)
	await wait_process_frames(2)
	assert_gt(sun.light_energy, day * 0.9, "le fondu commence sans couper la lumière")
	_steps(manager, 60)
	await wait_process_frames(2)
	var views: Array[PlayerView] = session.get("views")
	assert_eq(views[1].screen_effects.night_darkness, 0.90)
	assert_true(views[1].night_mask.visible)
	assert_false(views[0].night_mask.visible)
	assert_lt(sun.light_energy, day * 0.5, "la lumière du soleil baisse chez le lanceur")
	assert_lt(environment.ambient_light_energy, day_ambient)
	assert_lt(sky.sky_top_color.v, day_sky.v)
	_steps(manager, Simulation.ticks(5.5))
	await wait_process_frames(2)
	assert_eq(views[1].screen_effects.night_darkness, 0.0)
	assert_eq(sun.light_energy, day)
	assert_eq(environment.ambient_light_energy, day_ambient)
	assert_eq(sky.sky_top_color, day_sky)


func test_clone_lasts_30_seconds_without_an_attack_in_a_race_with_bots() -> void:
	var session := await _start(SOSIE)
	var manager: RaceManager = session.get("race_manager")
	var player: int = session.get("player_index")
	manager.items.rules = null
	manager.items.box_positions.clear()
	manager.slots[0].character = NOCTAMBULE
	var destroyed: Array[Vector2i] = []
	var nights: Array[int] = []
	manager.abilities.ulti_used.connect(func(index: int, power: PowerDef) -> void:
		if power == NOCTAMBULE.ulti:
			nights.append(index))
	manager.powers.clone_destroyed.connect(func(owner: int, by: int) -> void:
		destroyed.append(Vector2i(owner, by)))
	_ulti(manager, player)
	var clone := manager.powers.active_clone(player)
	assert_not_null(clone)
	var origin := clone.frame.origin
	_steps(manager, 30)
	manager.abilities.gauges[0] = 1.0
	_steps(manager, Simulation.ticks(30.0) - 30)
	assert_true(destroyed.is_empty(), "la Nuit noire d'un bot ne constitue pas un coup : %s" % str(destroyed))
	assert_has(nights, 0, "le bot a lancé Nuit noire")
	assert_same(manager.powers.active_clone(player), clone)
	assert_gt(clone.frame.origin.distance_to(origin), 15.0)
	await wait_physics_frames(2)
	var view := session.get_node("Clones") as ClonesView
	assert_true(view._models.has(clone), "le double est toujours visible")

	var forward := -clone.frame.basis.z
	var projectile := manager.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 0,
			clone.frame.origin + forward * 3.0, -forward)
	assert_not_null(projectile)
	_steps(manager, 12)
	assert_null(manager.powers.active_clone(player), "un projectile peut encore détruire le double")
	assert_eq(destroyed, [Vector2i(player, 0)] as Array[Vector2i])
	await wait_physics_frames(2)
	assert_false(view._models.has(clone))


func test_duel_does_not_put_a_player_in_range_of_an_immediate_bot_shot() -> void:
	var session := await _start(DUELLISTE)
	var manager: RaceManager = session.get("race_manager")
	var player: int = session.get("player_index")
	var rival := player - 1
	manager.items.rules = null
	for i: int in manager.karts.size():
		_place(manager, i, 158.0 - 8.0 * i, 2.8)
	_place(manager, player, 185.0, 0.0)
	_place(manager, rival, 235.0, 0.0)
	manager.step()
	var position_before := manager.karts[player].global_position
	var rival_before := manager.karts[rival].global_position
	var ended: Array[Vector2i] = []
	manager.powers.isolation_ended.connect(func(winner: int, loser: int, _power: PowerDef) -> void:
		ended.append(Vector2i(winner, loser)))
	_ulti(manager, player)
	assert_eq(manager.powers.isolated_partner(player), rival)
	assert_lt(manager.karts[player].global_position.distance_to(position_before), 2.0)
	assert_lt(manager.karts[rival].global_position.distance_to(rival_before), 2.0)
	_steps(manager, 30)
	assert_true(ended.is_empty(), "le bot n'a pas déjà gagné : %s" % str(ended))
	assert_true(manager.powers.is_isolated(player))
	_steps(manager, Simulation.ticks(10.0) - 32)
	assert_true(manager.powers.is_isolated(player), "le duel continue jusqu'au dernier tick")
	manager.step()
	assert_eq(ended, [Vector2i(-1, -1)] as Array[Vector2i])
	assert_gt(manager.karts[player].global_position.distance_to(position_before), 60.0)
	assert_gt(manager.karts[rival].global_position.distance_to(rival_before), 60.0)


func _duel_shots(replay: Array = []) -> Dictionary:
	var session := await _start(DUELLISTE, true)
	var manager: RaceManager = session.get("race_manager")
	var humans: Array[int] = session.get("player_indices")
	var shooter := humans[0]
	var rival := humans[1]
	manager.items.rules = null
	for i: int in manager.karts.size():
		_place(manager, i, 105.0 - 8.0 * i, 2.8)
	_place(manager, shooter, 140.0, 0.0)
	_place(manager, rival, 163.0, 0.0)
	manager.step()
	manager.items.held[shooter] = PROJECTILE
	manager.items.uses_left[shooter] = 1
	manager.abilities.gauges[shooter] = 1.0
	var frames: Array = []
	for i: int in manager.karts.size():
		var inputs: Array[KartInput] = []
		frames.append(inputs)
		if not replay.is_empty():
			inputs.assign(replay[i])
			manager.slots[i].input_source = ReplayInputSource.new(inputs, manager.tick)
	var outcome: Array[Vector2i] = []
	manager.powers.isolation_ended.connect(func(winner: int, loser: int, _power: PowerDef) -> void:
		outcome.append(Vector2i(winner, loser)))
	var headings: Array[float] = []
	var start_heading := -manager.karts[shooter].global_basis.z
	var hud: RaceHud = session.get("race_hud")
	var start_tick := manager.tick
	for offset: int in 70:
		if replay.is_empty():
			match offset:
				0: _key(KEY_R, true)
				1: _key(KEY_R, false)
				3:
					_key(KEY_S, true)
					_key(KEY_E, true)
				4:
					_key(KEY_S, false)
					_key(KEY_E, false)
				6: _key(KEY_E, true)
				7: _key(KEY_E, false)
		manager.step()
		if replay.is_empty():
			for i: int in manager.karts.size():
				(frames[i] as Array[KartInput]).append(manager.get_input(i).copy())
		if offset == 0:
			hud._update_isolation_banner(manager.karts[shooter])
			assert_true(hud._isolation.text.ends_with("10,0 s"))
		if offset == 3 or offset == 6:
			for hazard: RacePowers.Hazard in manager.powers.hazards:
				if hazard.effect is DuelShotEffect and hazard.born_tick == start_tick + offset:
					headings.append(hazard.heading.dot(start_heading))
					assert_eq(hazard.target_index, rival)
			hud._update_isolation_banner(manager.karts[shooter])
			assert_true(hud._isolation.visible)
			assert_true(hud._isolation.text.contains("Tirs : 2" if offset == 3 else "Tirs : 1"))
		if not outcome.is_empty():
			break
	assert_eq(outcome, [Vector2i(shooter, rival)] as Array[Vector2i])
	assert_eq(headings.size(), 2)
	if headings.size() == 2:
		assert_gt(headings[0], 0.95, "même avec la visée arrière, le tir part vers le rival")
		assert_gt(headings[1], 0.95, "appui simple : tir vers le rival")
	assert_same(manager.items.held[shooter], PROJECTILE)
	assert_eq(manager.items.uses_left[shooter], 1)
	var winner := manager.karts[shooter]
	var loser := manager.karts[rival]
	assert_eq(winner.state.boost_ticks, Simulation.ticks(3.0))
	assert_lt(loser.levers().speed_factor, 1.0)
	var result := {"frames": frames, "outcome": outcome, "tick": manager.tick,
			"winner": winner.capture_state().to_array(), "loser": loser.capture_state().to_array()}
	session.free()
	return result


func test_player_duel_shots_hit_the_rival_and_replay_identically() -> void:
	var original := await _duel_shots()
	var replayed := await _duel_shots(original["frames"])
	for key: String in ["outcome", "tick", "winner", "loser"]:
		assert_eq(replayed[key], original[key], "replay du duel : " + key)
