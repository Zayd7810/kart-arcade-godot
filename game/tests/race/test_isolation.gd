extends GutTest
## Tests for the "Isolement" ulti (IsolationEffect, Duelliste): gauge & reach,
## shield & untouchable defences, two-way isolation
## from outsiders and external items/ultis/walls/clouds/contacts while keeping
## duelists interacting with each other, end-of-duel boost & slowdown (plus early
## end on finish), accurate laps/gates/standings, 3D bubble & split-screen
## attenuation, HUD, audio, bots, DeckScreen selection, and deterministic replay.

const Lab := preload("res://tests/support/race_lab.gd")
const SESSION := preload("res://ui/race_session.tscn")
const DUELLISTE: CharacterDef = preload("res://abilities/personnages/duelliste.tres")
const ULTI: PowerDef = preload("res://abilities/ultis/isolement.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const COLOSSE: CharacterDef = preload("res://abilities/personnages/colosse.tres")
const ESCAMOTEUR: CharacterDef = preload("res://abilities/personnages/escamoteur.tres")
const GEANT_ULTI: PowerDef = preload("res://abilities/ultis/geant.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const RAIN: ItemDef = preload("res://tests/fixtures/pluie_route.tres")
const TEST_RACE_SETTINGS := "user://test_isolation_reglages_course.cfg"
const DURATION_TICKS: int = 600


class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _drivers: Array[Driver] = []
var _started: Array[Array] = []
var _ended: Array[Array] = []
var _teleports: Array[Array] = []
var _hits: Array[Vector2i] = []
var _stopped: Array[Vector2i] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()
	_started.clear()
	_ended.clear()
	_teleports.clear()
	_hits.clear()
	_stopped.clear()
	if FileAccess.file_exists(TEST_RACE_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RACE_SETTINGS))


func _start(characters: Array[CharacterDef], circuit: TrackDef = Lab.CIRCUIT,
		bot_slots: PackedInt32Array = PackedInt32Array(), skill: BotSkill = Lab.MEDIUM) -> RaceManager:
	_drivers.clear()
	_started.clear()
	_ended.clear()
	_teleports.clear()
	_hits.clear()
	_stopped.clear()
	var slots: Array[PlayerSlot] = []
	for i: int in characters.size():
		var slot: PlayerSlot
		if i in bot_slots:
			slot = PlayerSlot.bot(i, skill)
			_drivers.append(null)
		else:
			var driver := Driver.new()
			_drivers.append(driver)
			slot = PlayerSlot.local_human(i, i + 1, driver)
		slot.character = characters[i]
		slots.append(slot)
	_race = Lab.build(self, slots, 41, Lab.ITEMS, circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(2)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	manager.powers.isolation_started.connect(
			func(c: int, t: int, p: PowerDef) -> void: _started.append([c, t, p]))
	manager.powers.isolation_ended.connect(
			func(w: int, l: int, p: PowerDef) -> void: _ended.append([w, l, p]))
	manager.powers.kart_teleported.connect(
			func(i: int, from: Transform3D, to: Transform3D, color: Color) -> void:
				_teleports.append([i, from, to, color]))
	manager.powers.kart_hit.connect(func(v: int, by: int) -> void: _hits.append(Vector2i(v, by)))
	manager.powers.strike_stopped.connect(func(v: int, by: int) -> void: _stopped.append(Vector2i(v, by)))
	return manager


func _put(index: int, along: float, across: float = 0.0, route: int = 0, speed: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along, route)
	var kart := _race.karts[index]
	var state := kart.capture_state()
	state.transform = frame.translated_local(Vector3(across, kart.rest_height(), 0.0))
	state.velocity = -frame.basis.z * speed
	state.grounded = true
	kart.restore_state(state)
	_race.manager._positions[index] = state.transform.origin
	_race.manager._track_distances[index] = fposmod(along, _race.track.path.total_length)
	_race.manager._track_routes[index] = route


func _book_gates_before(index: int, along: float, lap: int = 1) -> void:
	var manager := _race.manager
	var gates := manager.checkpoints
	var lap_distance := fposmod(along - gates.distances[0], gates.track_length)
	var passed := 0
	for gate_distance: float in gates.lap_distances:
		if gate_distance >= lap_distance:
			break
		passed += 1
	manager.progress.gates_passed[index] = maxi(0, (lap - 1) * gates.count() + passed)


func _place_ahead(index: int, along: float, speed: float = 0.0, lap: int = 1) -> void:
	_put(index, along, 0.0, 0, speed)
	_book_gates_before(index, along, lap)


func _press_ulti(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false


func _press_item(index: int, aim_back: bool = false) -> void:
	_drivers[index].input.use_item = true
	_drivers[index].input.aim_item_back = aim_back
	_race.manager.step()
	_drivers[index].input.use_item = false
	_drivers[index].input.aim_item_back = false


func _iso_effect() -> IsolationEffect:
	for effect: PowerEffect in ULTI.effects:
		if effect is IsolationEffect:
			return effect as IsolationEffect
	return null


func _has_effect(kart: Kart, effect: PowerEffect) -> bool:
	for running: RunningEffect in kart.state.effects:
		if running.effect == effect:
			return true
	return false


func test_gauge_reach_and_preconditions_preserve_gauge_when_no_duel_possible() -> void:
	var manager := await _start([DUELLISTE, DUELLISTE, DUELLISTE, DUELLISTE] as Array[CharacterDef])
	var iso := _iso_effect()
	assert_not_null(iso)
	assert_almost_eq(iso.duration, 10.0, 0.001)
	assert_almost_eq(iso.reach, 100.0, 0.001)
	assert_almost_eq(iso.reward_boost, 3.0, 0.001)
	assert_not_null(iso.reward_effect)
	assert_almost_eq(iso.penalty_duration, 2.5, 0.001)
	assert_not_null(iso.penalty_effect)
	assert_not_null(iso.shot_effect)

	var line := manager.checkpoints.distances[0]
	_put(0, line - 42.0, 0.0, 0, 18.0)
	_place_ahead(1, line + 68.0, 18.0) # 110 m ahead (> 100 m reach)
	_place_ahead(2, line + 72.0, 18.0)
	_place_ahead(3, line + 76.0, 18.0)
	manager.step()

	# 1st place (kart 3) has nobody ahead -> gauge preserved.
	manager.abilities.gauges[3] = 1.0
	_drivers[3].input.use_ability = true
	manager.step()
	_drivers[3].input.use_ability = false
	assert_eq(manager.abilities.gauges[3], 1.0, "1st place cannot fire")

	# Victim beyond 100 m reach -> gauge preserved.
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(manager.abilities.gauges[0], 1.0, "target beyond 100 m keeps gauge")
	assert_false(manager.powers.is_isolated(0))
	assert_false(manager.powers.is_isolated(1))

	# A kart on the same route can be challenged from the verge.
	_put(0, line - 20.0, 0.0, 0, 18.0)
	_put(1, line + 5.0, manager.track.definition.road_width * 0.5 + 4.0, 0, 18.0)
	_book_gates_before(1, line + 5.0)
	manager.step()
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(manager.abilities.gauges[0], 0.0, "duel starts at distance")
	assert_true(manager.powers.is_isolated(0))
	assert_true(manager.powers.is_isolated(1))
	assert_true(_teleports.is_empty(), "neither kart is moved")

	# Kart 2 cannot isolate already-isolated kart 1 (next ahead).
	_place_ahead(2, line + 10.0, 18.0)
	_place_ahead(3, line + 2.0, 18.0)
	manager.step()
	manager.abilities.gauges[2] = 1.0
	_press_ulti(2)
	assert_eq(manager.abilities.gauges[2], 1.0, "already-isolated target keeps gauge")

	# A fresh pair within reach can start another duel.
	for running: RunningEffect in _race.karts[0].state.effects.duplicate():
		if running.effect is IsolationEffect:
			manager.powers.end_effect(0, running)
	for running: RunningEffect in _race.karts[1].state.effects.duplicate():
		if running.effect is IsolationEffect:
			manager.powers.end_effect(1, running)
	_place_ahead(2, line + 10.0, 18.0)
	_place_ahead(3, line + 18.0, 18.0)
	manager.step()
	manager.abilities.gauges[2] = 1.0
	_press_ulti(2)
	assert_true(manager.powers.is_isolated(2))
	assert_true(manager.powers.is_isolated(3))
	assert_true(_teleports.is_empty(), "no teleport when the two karts are close")

	_place_ahead(1, line + 2.0, 18.0)
	manager.step()
	manager.abilities.gauges[1] = 1.0
	_press_ulti(1)
	assert_eq(manager.abilities.gauges[1], 1.0, "target already in a duel cannot be isolated again")


func test_shield_and_untouchable_block_isolation_without_teleport_or_duel() -> void:
	var manager := await _start([DUELLISTE, GARDIEN] as Array[CharacterDef])
	var line := manager.checkpoints.distances[0]
	_place_ahead(0, line + 20.0, 18.0)
	_place_ahead(1, line + 48.0, 18.0)
	manager.step()
	manager.powers.fire(1, SHIELD)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(_stopped, [Vector2i(1, 0)], "shield stops isolation strike")
	assert_false(manager.powers.is_protected(1), "shield was consumed")
	assert_false(manager.powers.is_isolated(0))
	assert_false(manager.powers.is_isolated(1))
	assert_true(_teleports.is_empty(), "blocked isolation does not teleport caster")

	manager.powers.fire(1, STAR)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_false(manager.powers.is_isolated(0), "untouchable lets strike pass")
	assert_false(manager.powers.is_isolated(1))
	assert_true(_teleports.is_empty(), "untouchable block does not teleport caster")


func test_isolation_blocks_all_outsider_interactions_while_duelists_interact() -> void:
	var manager := await _start([DUELLISTE, FONCEUR, SEMEUR, COLOSSE] as Array[CharacterDef])
	var line := manager.checkpoints.distances[0]
	_place_ahead(0, line + 30.0, 12.0)
	_place_ahead(1, line + 38.0, 12.0)
	_place_ahead(2, line + 24.0, 12.0)
	_place_ahead(3, line + 50.0, 12.0)
	manager.step()
	manager.powers.fire(0, WALL)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_true(manager.powers.isolated_apart(0, 2))
	assert_true(manager.powers.isolated_apart(1, 3))
	assert_false(manager.powers.isolated_apart(0, 1))
	assert_false(manager.powers.can_fire(0, PROJECTILE), "caster cannot fire an item during the duel")
	assert_false(manager.powers.can_fire(1, FONCEUR.ulti), "target cannot fire an ulti during the duel")
	var outside_strike := RacePowers.Strike.new(0, PROJECTILE, PROJECTILE.effects[0])
	assert_eq(manager.powers.strike(2, outside_strike), RacePowers.Outcome.PASSED,
			"remaining attacks from the caster pass through outsiders")

	# Physical contacts: overlap kart 0 with outsider 2 -> skipped; overlap kart 0 with partner 1 -> pushed!
	_put(2, manager.track_distance(0), 0.0, 0, 12.0)
	var overlap_outsider: Array[Vector2i] = []
	KartContacts.resolve(_race.karts, overlap_outsider)
	assert_false(Vector2i(0, 2) in overlap_outsider, "no physical collision with outsider")
	_put(2, line + 10.0, 0.0, 0, 12.0)

	_put(1, manager.track_distance(0), 0.2, 0, 12.0)
	var overlap_partner: Array[Vector2i] = []
	KartContacts.resolve(_race.karts, overlap_partner)
	assert_true(Vector2i(0, 1) in overlap_partner, "duelists still collide physically with each other")

	# Outsider projectile aims through duelist 0 -> passes without hit; outsider trap ignored; wall ignored; cloud ignored; Giant ignored; Swap ignored.
	_put(0, line + 32.0, 0.0, 0, 0.0)
	_put(1, line + 42.0, 0.0, 0, 0.0)
	_put(2, line + 26.0, 0.0, 0, 12.0)
	manager.powers.fire(2, PROJECTILE)
	manager.powers.fire(2, TRAP)
	manager.powers.fire(2, RAIN)
	manager.powers.fire(3, GEANT_ULTI)
	manager.powers.fire(2, ESCAMOTEUR.ulti)
	_put(3, manager.track_distance(0), 0.0, 0, 12.0) # Giant outsider physically overlaps duelist 0
	for _t: int in 15:
		manager.step()
	assert_false(_race.karts[0].is_spinning(), "outsider projectile and trap did not hit duelist 0")
	assert_null(SquashEffect.on_kart(_race.karts[0]), "outsider Giant could not squash duelist 0")
	assert_null(InversionEffect.on_kart(_race.karts[0]))

	# The wall placed before the duel no longer intercepts shots from outsiders.
	assert_eq(manager.powers.walls.size(), 1)
	var wall := manager.powers.walls[0]
	var wall_centre := wall.frame.origin + wall.frame.basis.y * wall.effect.height * 0.5
	var from := wall_centre - wall.frame.basis.z * 2.0
	var to := wall_centre + wall.frame.basis.z * 2.0
	assert_false(manager.powers.wall_blocks_shot(from, to, 0.0, 2),
			"outsider ignores duelist's wall")
	assert_true(manager.powers.wall_blocks_shot(from, to, 0.0, 1),
			"duelist's wall can stop the partner's shot")


func test_duel_projectiles_shield_hit_victory_timeout_and_finish() -> void:
	# Part A: held item preserved, duel shots pass through outsiders, shield stops one shot, second hit wins immediately!
	var manager := await _start([DUELLISTE, FONCEUR, GARDIEN] as Array[CharacterDef])
	var line := manager.checkpoints.distances[0]
	_place_ahead(0, line + 10.0, 16.0)
	_place_ahead(1, line + 28.0, 16.0)
	_place_ahead(2, line + 5.0, 16.0) # Outsider behind 0 so 1 is NEXT_AHEAD of 0
	manager.items.held[0] = TRAP
	manager.items.uses_left[0] = TRAP.uses
	manager.items.ready_ticks[0] = manager.tick
	manager.step()
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_true(manager.powers.is_isolated(0))
	assert_true(manager.powers.is_isolated(1))

	# Give rival 1 a shield first: duel shot passes through outsider 2, hits shield, duel stays active!
	manager.powers.fire(1, SHIELD)
	_put(2, manager.track_distance(0) + 4.5, 0.0, 0, 16.0) # directly in projectile path
	_press_item(0)
	assert_eq(IsolationEffect.ammo_of(_race.karts[0]), 2, "item button fires duel shot (3 -> 2)")
	assert_same(manager.items.held[0], TRAP, "held item is preserved untouched during duel")
	for _t: int in 25:
		manager.step()
		if _stopped.size() > 0:
			break
	assert_eq(_stopped, [Vector2i(1, 0)], "duel shot passed through outsider 2 and hit rival 1's shield")
	assert_false(_race.karts[2].is_spinning(), "outsider 2 untouched by duel shot")
	assert_true(manager.powers.is_isolated(0), "shielded hit does not end duel")

	# After overtaking, the shot goes backwards even while rear aim is held.
	_put(0, line + 47.0, 0.0, 0, 18.0)
	_put(1, line + 40.0, 0.0, 0, 18.0)
	_press_item(0, true)
	assert_eq(IsolationEffect.ammo_of(_race.karts[0]), 1)
	for _t: int in 25:
		manager.step()
		if not manager.powers.is_isolated(0):
			break
	assert_false(manager.powers.is_isolated(0), "duel ends immediately on landed hit")
	assert_false(manager.powers.is_isolated(1))
	assert_eq(_ended.size(), 1)
	assert_eq(_ended[0][0], 0, "shooter won the duel")
	assert_eq(_ended[0][1], 1, "hit rival lost the duel")
	assert_true(_race.karts[0].is_boosting(), "winner receives 3 s boost")
	assert_gt(_race.karts[0].state.boost_ticks, Simulation.ticks(2.5), "boost lasts 3 s")
	assert_true(_has_effect(_race.karts[0], _iso_effect().reward_effect), "winner has stronger speed lever")
	assert_gt(_race.karts[0].levers().speed_factor, 1.0)
	assert_true(_has_effect(_race.karts[1], _iso_effect().penalty_effect), "loser receives 2.5 s slowdown")
	assert_lt(_race.karts[1].levers().speed_factor, 1.0)
	assert_same(manager.items.held[0], TRAP, "held item still preserved after duel")
	assert_false(_race.karts[1].is_spinning(), "loser gets slowdown, not spin-out")

	# Part B: 10 s timeout with no hit -> duel ends with NO boost and NO slowdown.
	_race.dispose()
	_race = null
	manager = await _start([DUELLISTE, FONCEUR] as Array[CharacterDef])
	line = manager.checkpoints.distances[0]
	_put(0, line - 20.0, -2.0, 0, 18.0)
	_put(1, line - 11.0, 2.0, 0, 18.0)
	manager.step()
	_drivers[0].input.throttle = 1.0
	_drivers[1].input.throttle = 1.0
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	for _t: int in DURATION_TICKS:
		manager.step()
	assert_false(manager.powers.is_isolated(0))
	assert_false(manager.powers.is_isolated(1))
	assert_eq(_ended.size(), 1)
	assert_eq(_ended[0][0], -1, "timeout ends with no winner")
	assert_eq(_ended[0][1], -1, "timeout ends with no loser")
	assert_false(_race.karts[0].is_boosting(), "no boost on timeout")
	assert_false(_race.karts[1].is_boosting(), "no boost on timeout")
	assert_false(_has_effect(_race.karts[0], _iso_effect().penalty_effect), "no penalty on timeout")
	assert_false(_has_effect(_race.karts[1], _iso_effect().penalty_effect), "no penalty on timeout")

	# Part C: finishing the race mid-duel closes the bubble with no winner and no penalty.
	_race.dispose()
	_race = null
	manager = await _start([DUELLISTE, FONCEUR] as Array[CharacterDef])
	line = manager.checkpoints.distances[0]
	var finish_lap := manager.progress.laps
	_put(0, line - 14.0, 0.0, 0, 22.0)
	_put(1, line - 6.0, 0.0, 0, 22.0)
	manager.progress.gates_passed[0] = finish_lap * manager.checkpoints.count()
	manager.progress.gates_passed[1] = finish_lap * manager.checkpoints.count()
	manager.step()
	_drivers[0].input.throttle = 1.0
	_drivers[1].input.throttle = 1.0
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_true(manager.powers.is_isolated(1))
	for _t: int in 45:
		manager.step()
		if manager.progress.has_finished(1):
			break
	assert_true(manager.progress.has_finished(1), "kart 1 crossed finish line mid-duel")
	assert_false(manager.powers.is_isolated(1), "finisher leaves isolation")
	assert_false(manager.powers.is_isolated(0), "partner also leaves isolation cleanly")
	assert_eq(_ended.size(), 1)
	assert_eq(_ended[0][0], -1, "finish mid-duel ends without winner")
	assert_false(_has_effect(_race.karts[0], _iso_effect().penalty_effect), "partner gets no penalty when duel ends by finish")


func test_laps_gates_and_standings_stay_accurate_during_duel() -> void:
	var circuit := Lab.CIRCUIT.duplicate() as TrackDef
	circuit.checkpoint_spacing = 12.0
	var manager := await _start([DUELLISTE, FONCEUR] as Array[CharacterDef], circuit)
	var line := manager.checkpoints.distances[0]
	_put(0, line - 8.0, 0.0, 0, 22.0)
	_put(1, line + 16.0, 0.0, 0, 18.0) # already across line (24 m ahead)
	_book_gates_before(1, line + 16.0, 1)
	manager.step()
	assert_lt(manager.progress.gates_passed[0], manager.progress.gates_passed[1])
	_drivers[0].input.throttle = 1.0
	_drivers[1].input.throttle = 1.0
	watch_signals(manager)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_true(_teleports.is_empty(), "neither kart jumped across the line")
	assert_eq(manager.progress.gates_passed[0], 0, "the caster still has to cross the line")
	for _t: int in DURATION_TICKS:
		manager.step()
	assert_signal_not_emitted(manager, "checkpoint_missed")
	assert_signal_not_emitted(manager, "kart_respawned")
	assert_gt(manager.progress.gates_passed[0], 3, "gates continued advancing cleanly")


func test_visuals_hud_audio_and_character_selection() -> void:
	# Part A: 3D bubble, per-player outsider dimming, HUD, ScreenEffects, and RaceAudio.
	var manager := await _start([DUELLISTE, SEMEUR, GARDIEN] as Array[CharacterDef])
	var views: Array[PlayerView] = []
	for i: int in 2:
		var visual := KartVisual.new()
		visual.body_color = Color.BLUE if i == 0 else Color.GREEN
		_race.karts[i].add_child(visual)
		var invisibility := InvisibilityView.new()
		invisibility.race_manager = manager
		invisibility.kart = _race.karts[i]
		invisibility.owner_layer = InvisibilityView.layer_for(i + 1)
		visual.add_child(invisibility)
	var bot_visual := KartVisual.new()
	bot_visual.body_color = Color.RED
	_race.karts[2].add_child(bot_visual)
	var bot_invis := InvisibilityView.new()
	bot_invis.race_manager = manager
	bot_invis.kart = _race.karts[2]
	bot_invis.owner_layer = 0
	bot_visual.add_child(bot_invis)

	var iso_view := IsolationView.new()
	iso_view.race_manager = manager
	_race.world.add_child(iso_view)
	for i: int in 2:
		var view := PlayerView.new()
		view.slot_index = i
		view.race_manager = manager
		view.kart = _race.karts[i]
		view.area = PlayerView.layout(2)[i]
		_race.world.add_child(view)
		views.append(view)

	var audio := RaceAudio.new()
	audio.set_process(false)
	_race.world.add_child(audio)
	audio.race_manager = manager
	audio.set_players([0, 1])
	var played: Array[StringName] = []
	audio.sound_played.connect(func(sound_name: StringName) -> void: played.append(sound_name))

	var line := manager.checkpoints.distances[0]
	_place_ahead(0, line + 20.0, 16.0)
	_place_ahead(2, line + 28.0, 16.0) # Target ahead of player 0
	_place_ahead(1, line + 12.0, 16.0) # Outsider player 1
	manager.step()
	await wait_process_frames(2)
	assert_true(views[0].camera.get_cull_mask_value(KartVisual.KART_LAYER))
	assert_false(iso_view.has_bubble(_race.karts[0]))

	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	await wait_process_frames(2)
	assert_has(played, &"ulti_isolement", "isolation sound played")
	assert_true(iso_view.has_bubble(_race.karts[0]), "bubble drawn on caster")
	assert_true(iso_view.has_bubble(_race.karts[2]), "bubble drawn on partner for outsiders")
	assert_false(views[0].camera.get_cull_mask_value(KartVisual.KART_LAYER),
			"isolated player 0 hides normal world kart layer")
	assert_true(views[0].camera.get_cull_mask_value(IsolationView.DIM_LAYER_FIRST),
			"isolated player 0 enables its attenuated outsider layer")
	assert_true(views[1].camera.get_cull_mask_value(KartVisual.KART_LAYER),
			"non-isolated player 1 keeps seeing normal world kart layer")
	var outsider_ghost := iso_view.ghost_for(_race.karts[1])
	var partner_ghost := iso_view.ghost_for(_race.karts[2])
	assert_not_null(outsider_ghost)
	assert_true(outsider_ghost.visible, "outsider has dimmed ghost for isolated player 0")
	assert_ne(outsider_ghost.layers & IsolationView.dim_layer_for(1), 0)
	assert_false(partner_ghost.visible, "duel partner stays opaque, not dimmed")
	assert_gt(views[0].screen_effects.tint().a, 0.0, "isolated view has screen tint")
	assert_almost_eq(views[1].screen_effects.tint().a, 0.0, 0.001, "outsider view has no tint")
	assert_true(views[0].race_hud._isolation.visible, "isolated HUD shows duel banner")
	assert_string_contains(views[0].race_hud._isolation.text, "Duel contre")
	assert_string_contains(views[0].race_hud._isolation.text, "Tirs : 3")
	assert_false(views[1].race_hud._isolation.visible, "outsider HUD hides duel banner")

	_press_item(0)
	await wait_process_frames(2)
	assert_has(played, &"objet_lance", "duel projectile plays launch sound")
	assert_string_contains(views[0].race_hud._isolation.text, "Tirs : 2")

	# End duel: views and layers return to normal.
	for _t: int in DURATION_TICKS:
		manager.step()
	await wait_process_frames(2)
	assert_false(iso_view.has_bubble(_race.karts[0]))
	assert_false(views[0].race_hud._isolation.visible)
	assert_true(views[0].camera.get_cull_mask_value(KartVisual.KART_LAYER))
	assert_false(views[0].camera.get_cull_mask_value(IsolationView.DIM_LAYER_FIRST))

	# Part B: Duelliste selectable in DeckScreen, saved, and excluded from bot deal.
	_race.dispose()
	_race = null
	var session: Node3D = SESSION.instantiate()
	session.set("player_source", Driver.new())
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("profile_path", "user://absent_profil.cfg")
	session.set("touch_enabled", false)
	session.set("level", -1)
	add_child_autofree(session)
	var s_manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_has(screen.character_pool, DUELLISTE, "selectable on DeckScreen")
	for step: int in screen.character_pool.find(DUELLISTE):
		screen.change(0, 1)
	assert_same(screen.characters[0], DUELLISTE)
	screen.confirm()
	assert_same(s_manager.slots[player].character, DUELLISTE)
	var menu: RaceMenu = session.get("menu")
	menu.level_chosen.emit(1)
	assert_has(s_manager.bot_characters, DUELLISTE, "Duelliste included in bot character deal")
	assert_eq(ResultsPanel.character_name(s_manager.slots[player]), "Duelliste")


func test_bots_trigger_on_unprotected_rival_and_ignore_isolated_outsiders() -> void:
	assert_eq(ULTI.bot_moment, PowerDef.BotMoment.ISOLATION_AHEAD)
	var manager := await _start([DUELLISTE, GARDIEN, SEMEUR, FONCEUR] as Array[CharacterDef],
			Lab.CIRCUIT, PackedInt32Array([0, 2]), Lab.HARD)
	var line := manager.checkpoints.distances[0]
	var bot0 := manager.slots[0].input_source as BotInputSource
	var bot2 := manager.slots[2].input_source as BotInputSource
	bot0.begin(manager, 0)
	bot2.begin(manager, 2)

	# Protected rival -> _isolation_pays is false.
	_place_ahead(0, line + 20.0, 18.0)
	_place_ahead(1, line + 38.0, 18.0)
	_place_ahead(2, line + 60.0, 18.0)
	_place_ahead(3, line + 80.0, 18.0)
	manager.step()
	manager.powers.fire(1, SHIELD)
	manager.abilities.gauges[0] = 1.0
	assert_false(bot0._isolation_pays(ULTI), "waits while rival ahead is shielded")

	# Remove shield within ISOLATION_TRIGGER_RANGE -> bot fires!
	for running: RunningEffect in _race.karts[1].state.effects.duplicate():
		if running.effect is ShieldEffect:
			manager.powers.end_effect(1, running)
	_place_ahead(0, line + 20.0, 18.0)
	_place_ahead(1, line + 38.0, 18.0)
	manager.step()
	for _t: int in 90:
		manager.step()
		if manager.powers.is_isolated(0):
			break
	assert_true(manager.powers.is_isolated(0), "bot triggered Isolation on close unprotected rival")
	assert_true(bot0._sees_racer(1), "bot keeps seeing its duel partner")
	assert_false(bot0._sees_racer(2), "isolated bot ignores outsider for targeting")
	assert_false(bot2._sees_racer(0), "outsider bot ignores isolated kart for targeting")
	manager.powers.fire(2, RAIN)
	assert_false(manager.powers.clouds.is_empty(), "outsider created a rain cloud")
	var outsider_cloud := manager.powers.clouds[-1]
	assert_eq(bot0._cloud_gap(outsider_cloud, manager.track_distance(0), manager.track_route(0), 18.0,
			manager.track.path.total_length), INF, "isolated bot ignores outsider cloud")
	# Bot in duel aims and fires a duel shot when the rival is aligned ahead.
	_place_ahead(0, line + 20.0, 18.0)
	_place_ahead(1, line + 32.0, 18.0)
	var shot_fired := false
	for _t: int in 30:
		manager.step()
		if IsolationEffect.ammo_of(_race.karts[0]) < 3:
			shot_fired = true
			break
	assert_true(shot_fired, "bot in duel fires duel projectile when rival is aligned")


func test_only_duel_partners_share_a_wake() -> void:
	var manager := await _start([DUELLISTE, GARDIEN, SEMEUR, FONCEUR] as Array[CharacterDef])
	var line := manager.checkpoints.distances[0]
	var offsets: Array[float] = [20.0, 28.0, 36.0, 12.0]
	manager.slipstream_enabled = true
	for i: int in offsets.size():
		_place_ahead(i, line + offsets[i], 20.0)
	manager.step()
	for i: int in [0, 1, 3]:
		_race.karts[i].state.slipstream_ticks = Slipstream.FULL_TICKS

	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(manager.powers.isolated_partner(0), 1)
	assert_eq(_race.karts[0].state.slipstream_ticks, 1, "rebuilds only from the duelling partner")
	assert_eq(_race.karts[1].state.slipstream_ticks, 0, "drops the outside wake at the start")

	# Keep the same gaps to hold each follower inside the cone in front of it.
	for _tick: int in maxi(Slipstream.BUILDUP_TICKS, Slipstream.FULL_TICKS / Slipstream.DECAY_STEP) + 1:
		for i: int in offsets.size():
			_place_ahead(i, line + offsets[i], 20.0)
		manager.step()
	assert_gt(_race.karts[0].state.slipstream_ticks, Slipstream.BUILDUP_TICKS)
	assert_eq(_race.karts[1].state.slipstream_ticks, 0, "duellist cannot draft an outsider")
	assert_eq(_race.karts[3].state.slipstream_ticks, 0, "outsider cannot draft a duellist")


func _record(race_seed: int, replay: Dictionary = {}) -> Dictionary:
	var chars: Array[CharacterDef] = [DUELLISTE, FONCEUR, GARDIEN, SEMEUR]
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		var slot: PlayerSlot
		if replay.is_empty():
			slot = PlayerSlot.bot(i, Lab.MEDIUM)
		else:
			var frames: Array[KartInput] = []
			frames.assign(replay["inputs"][i])
			slot = PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames))
		slot.character = chars[i % chars.size()]
		slots.append(slot)
	_race = Lab.build(self, slots, race_seed, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.start_race(2)
	var uses := [0]
	var started := [0]
	var ended := [0]
	var iso_ticks := [0]
	manager.abilities.ulti_used.connect(func(_s: int, ulti: PowerDef) -> void:
		if ulti == ULTI:
			uses[0] += 1)
	manager.powers.isolation_started.connect(func(_c: int, _t: int, p: PowerDef) -> void:
		if p == ULTI:
			started[0] += 1)
	manager.powers.isolation_ended.connect(func(_w: int, _l: int, p: PowerDef) -> void:
		if p == ULTI:
			ended[0] += 1)
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var inputs: Array = []
	for i: int in 8:
		inputs.append([])
	var last := manager.go_tick + Simulation.ticks(100.0)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < last:
		manager.step()
		var data: Array = [manager.abilities.gauges]
		for i: int in 8:
			(inputs[i] as Array).append(manager.get_input(i).copy())
			data.append(_race.karts[i].capture_state().to_array())
			if manager.powers.is_isolated(i):
				iso_ticks[0] += 1
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"hash": hashes.finish(), "inputs": inputs, "uses": uses[0], "started": started[0],
			"ended": ended[0], "iso_ticks": iso_ticks[0], "finished": finished}


func test_race_with_duelliste_is_identical_with_same_seed_and_in_replay() -> void:
	var original: Dictionary = await _record(9)
	gut.p("Isolement : %d déclenchements, %d duels démarrés, %d terminés, %d ticks" % [
			original["uses"], original["started"], original["ended"], original["iso_ticks"]])
	assert_true(original["finished"], "all karts finished")
	assert_gt(int(original["uses"]), 0, "Duelliste fired Isolation in race")
	assert_gt(int(original["started"]), 0, "at least one duel started")
	assert_eq(original["ended"], original["started"], "all started duels resolved cleanly")
	assert_gt(int(original["iso_ticks"]), 0)
	var again: Dictionary = await _record(9)
	assert_eq(again["hash"], original["hash"], "same seed -> identical race")
	var replayed: Dictionary = await _record(9, original)
	assert_eq(replayed["hash"], original["hash"], "replayed inputs -> identical race")
	assert_eq(replayed["uses"], original["uses"])
	assert_eq(replayed["started"], original["started"])
	assert_eq(replayed["ended"], original["ended"])
	assert_eq(replayed["iso_ticks"], original["iso_ticks"])
