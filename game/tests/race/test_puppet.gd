extends GutTest
## Tests for the "Marionnettiste" ulti (PuppetEffect): gauge & reach, shield &
## untouchable defences, 2 s driving takeover (steering/throttle/brake/drift,
## not item/ulti), autopilot on the launcher with raw input preserved for
## replays, human & split-screen HUD/3D visuals, bot trigger & steering,
## selectable test character excluded from bot deal, and deterministic replay.

const Lab := preload("res://tests/support/race_lab.gd")
const SESSION := preload("res://ui/race_session.tscn")
const MARIONNETTISTE: CharacterDef = preload("res://abilities/personnages/marionnettiste.tres")
const FETARD: CharacterDef = preload("res://abilities/personnages/fetard.tres")
const SOSIE: CharacterDef = preload("res://abilities/personnages/sosie.tres")
const ULTI: PowerDef = preload("res://abilities/ultis/marionnettiste.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const TEST_RACE_SETTINGS := "user://test_puppet_reglages_course.cfg"
const DURATION_TICKS: int = 180


class Driver:
	extends InputSource
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


class Standings:
	extends RaceProgress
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
	_hits.clear()
	_stopped.clear()
	if FileAccess.file_exists(TEST_RACE_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RACE_SETTINGS))


func _start(characters: Array[CharacterDef], bot_slot: int = -1,
		skill: BotSkill = Lab.MEDIUM) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	_drivers.clear()
	_hits.clear()
	_stopped.clear()
	for i: int in characters.size():
		var driver := Driver.new()
		_drivers.append(driver)
		var slot: PlayerSlot
		if i == bot_slot:
			slot = PlayerSlot.bot(i, skill)
		else:
			slot = PlayerSlot.local_human(i, i + 1, driver)
		slot.character = characters[i]
		slots.append(slot)
	_race = Lab.build(self, slots, 41, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	var standings := Standings.new(manager.checkpoints, 3, characters.size(), 0)
	for i: int in characters.size():
		standings.places[i] = characters.size() - i
		standings.gates_passed[i] = 1
	manager.progress = standings
	manager.phase = RaceManager.Phase.RACING
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.abilities.begin(manager)
	manager.powers.kart_hit.connect(func(v: int, by: int) -> void: _hits.append(Vector2i(v, by)))
	manager.powers.strike_stopped.connect(func(v: int, by: int) -> void: _stopped.append(Vector2i(v, by)))
	for i: int in characters.size():
		_put(i, 20.0 + 18.0 * i)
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
	_race.manager.step()


func test_gauge_and_reach_control_only_the_kart_just_ahead_within_40_metres() -> void:
	var manager := await _start([MARIONNETTISTE, FONCEUR, MARIONNETTISTE] as Array[CharacterDef])
	var puppet := ULTI.puppet()
	assert_not_null(puppet)
	assert_almost_eq(puppet.duration, 3.0, 0.001)
	assert_almost_eq(puppet.reach, 40.0, 0.001)
	# Kart 2 is 1st in standings -> nobody ahead, gauge stays full.
	manager.abilities.gauges[2] = 1.0
	_press_ulti(2)
	assert_eq(manager.abilities.gauges[2], 1.0, "1st place cannot fire and keeps gauge")
	# Kart 0 is 3rd (ahead = kart 1). Place kart 1 beyond 40 m (at 20 + 50 = 70 m).
	_put(1, 70.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(manager.abilities.gauges[0], 1.0, "out of reach (> 40 m): keeps gauge")
	assert_null(PuppetEffect.on_kart(_race.karts[1]))
	# Move kart 1 within reach (at 20 + 30 = 50 m).
	_put(1, 50.0)
	_press_ulti(0)
	var rules := RaceAbilities.DEFAULT_RULES
	assert_almost_eq(manager.abilities.gauges[0], rules.landing, 0.0001,
			"in reach: fires, empties gauge, and earns landing")
	assert_not_null(PuppetEffect.on_kart(_race.karts[1]), "kart just ahead is controlled")
	assert_null(PuppetEffect.on_kart(_race.karts[2]), "2nd-ahead kart is untouched")
	assert_eq(_hits, [Vector2i(1, 0)])


func test_shield_and_untouchable_block_puppet_without_putting_launcher_on_autopilot() -> void:
	var manager := await _start([MARIONNETTISTE, GARDIEN] as Array[CharacterDef])
	manager.powers.fire(1, SHIELD)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(_stopped, [Vector2i(1, 0)], "shield stops the strike")
	assert_null(PuppetEffect.on_kart(_race.karts[1]), "target is not controlled")
	assert_false(manager.powers.is_taken_over(0), "launcher is not put on autopilot when blocked")
	assert_false(manager.powers.is_protected(1), "shield was spent")
	# Untouchable (Star) also blocks.
	manager.powers.fire(1, STAR)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_null(PuppetEffect.on_kart(_race.karts[1]), "untouchable passes the strike")
	assert_false(manager.powers.is_taken_over(0), "no autopilot on launcher")
	assert_true(_hits.is_empty())


func test_puppeted_kart_applies_inversion_to_the_received_steering() -> void:
	var manager := await _start([MARIONNETTISTE, FONCEUR])
	var inversion: ItemDef = preload("res://items/objets/inversion.tres")
	manager.powers.strike(1, RacePowers.Strike.new(0, inversion, inversion.effects[0]))
	_drivers[0].input = KartInput.create(0.8, 0.0, 0.6)
	_drivers[1].input = KartInput.create(0.0, 0.8, 0.2)
	_drivers[1].input.aim_item_back = true
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_not_null(PuppetEffect.on_kart(_race.karts[1]))
	assert_not_null(InversionEffect.on_kart(_race.karts[1]))
	assert_true(manager.abilities.is_acting(0), "autopilot counts as the launcher's ulti")
	assert_almost_eq(manager._driving_inputs[1].steer, -0.6, 0.001)
	assert_almost_eq(manager._driving_inputs[1].throttle, 0.8, 0.001)
	assert_true(manager._driving_inputs[1].aim_item_back)
	assert_almost_eq(manager.get_input(0).steer, 0.6, 0.001)
	assert_almost_eq(manager.get_input(1).steer, 0.2, 0.001)


func test_ivresse_delays_the_puppeteer_steering_after_inversion() -> void:
	var manager := await _start([MARIONNETTISTE, FONCEUR, FETARD])
	manager.powers.fire(2, FETARD.ulti)
	var inversion: ItemDef = preload("res://items/objets/inversion.tres")
	manager.powers.strike(1, RacePowers.Strike.new(0, inversion, inversion.effects[0]))
	_drivers[0].input = KartInput.create(0.8, 0.0, 0.7)
	_drivers[1].input = KartInput.create(0.0, 0.8, 0.2)
	_drivers[1].input.aim_item_back = true
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_not_null(PuppetEffect.on_kart(_race.karts[1]))
	var drunk := DrunkEffect.on_kart(_race.karts[1])
	assert_not_null(drunk)
	assert_lt(absf(manager._driving_inputs[1].steer), 0.25, "steer still delayed")
	var effect := drunk.effect as DrunkEffect
	for i: int in effect.steer_lag:
		manager.step()
	assert_almost_eq(manager._driving_inputs[1].steer, -0.7, effect.steer_drift + 0.001)
	assert_almost_eq(manager._driving_inputs[1].throttle, 0.8, 0.001)
	assert_true(manager._driving_inputs[1].aim_item_back)
	assert_almost_eq(manager.get_input(0).steer, 0.7, 0.001)
	assert_almost_eq(manager.get_input(1).steer, 0.2, 0.001)
	assert_true(manager.powers.is_taken_over(0))


func test_puppeteer_targets_the_real_kart_and_the_clone_blocks_once() -> void:
	var manager := await _start([MARIONNETTISTE, SOSIE])
	manager.powers.fire(1, SOSIE.ulti)
	assert_not_null(manager.powers.active_clone(1))
	assert_eq(ULTI.puppet().target_ahead(manager.powers, 0), 1)
	manager.powers.fire(0, ULTI)
	assert_eq(_stopped, [Vector2i(1, 0)])
	assert_null(manager.powers.active_clone(1))
	assert_null(PuppetEffect.on_kart(_race.karts[1]))
	assert_false(manager.powers.is_taken_over(0))
	manager.powers.fire(0, ULTI)
	assert_not_null(PuppetEffect.on_kart(_race.karts[1]))


func test_launcher_drives_target_for_2_s_while_autopilot_drives_launcher_and_buttons_stay_separate() -> void:
	var manager := await _start([MARIONNETTISTE, FONCEUR] as Array[CharacterDef])
	_put(0, 20.0, 0.0, 18.0)
	_put(1, 45.0, 0.0, 18.0)
	# Launcher steers hard left, brakes = 0, throttle = 1, drift = false, and holds item button.
	var launcher_cmd := KartInput.create(1.0, 0.0, -0.9, false, true, false)
	# Target asks to steer right, brake, drift = false, and holds its own item (Turbo).
	var target_cmd := KartInput.create(0.2, 0.8, 0.9, false, false, false)
	_drivers[0].input = launcher_cmd.copy()
	_drivers[1].input = target_cmd.copy()
	# Give both karts a Turbo so we can verify whose item button fires.
	manager.items.held[0] = TURBO
	manager.items.uses_left[0] = 1
	manager.items.ready_ticks[0] = manager.tick
	manager.items.held[1] = TURBO
	manager.items.uses_left[1] = 1
	manager.items.ready_ticks[1] = manager.tick

	manager.abilities.gauges[0] = 1.0
	_drivers[0].input.use_ability = true
	var controlled_ticks := 0
	var raw_kept := 0
	for t: int in DURATION_TICKS:
		manager.step()
		_drivers[0].input.use_ability = false
		_drivers[0].input.use_item = false
		var driving_target: KartInput = manager._driving_inputs[1]
		if is_equal_approx(driving_target.steer, -0.9) and is_equal_approx(driving_target.throttle, 1.0) \
				and is_equal_approx(driving_target.brake, 0.0):
			controlled_ticks += 1
		if is_equal_approx(manager.get_input(0).steer, -0.9) \
				and is_equal_approx(manager.get_input(1).steer, 0.9):
			raw_kept += 1
		if t == 0:
			assert_null(manager.items.held[0], "launcher's own item fired on its own button")
			assert_same(manager.items.held[1], TURBO, "launcher's item button did NOT fire target's item")
			assert_true(manager.powers.is_taken_over(0), "launcher runs on autopilot")
		if t == 10:
			# Target presses its own item button while controlled!
			_drivers[1].input.use_item = true
		if t == 11:
			assert_null(manager.items.held[1], "target keeps control of its own item button")
			_drivers[1].input.use_item = false
	assert_eq(controlled_ticks, DURATION_TICKS, "target driven by launcher for all 180 ticks (3 s)")
	assert_eq(raw_kept, DURATION_TICKS, "raw inputs preserved for both karts across all 180 ticks")
	assert_null(PuppetEffect.on_kart(_race.karts[1]), "control ends after 3 s")
	assert_false(manager.powers.is_taken_over(0), "launcher autopilot ends after 3 s")
	# Next tick: target gets its own driving commands back.
	manager.step()
	assert_true(manager._driving_inputs[1].equals(_drivers[1].input), "target drives itself again")


func test_human_controlled_kart_turns_as_ordered_and_split_screen_displays_both_views() -> void:
	var manager := await _start([MARIONNETTISTE, FONCEUR] as Array[CharacterDef])
	_put(0, 20.0, 0.0, 18.0)
	_put(1, 45.0, 0.0, 18.0)
	var views: Array[PlayerView] = []
	for i: int in 2:
		var view := PlayerView.new()
		view.slot_index = i
		view.race_manager = manager
		view.kart = _race.karts[i]
		view.area = PlayerView.layout(2)[i]
		_race.world.add_child(view)
		views.append(view)
	var puppets_view := PuppetsView.new()
	puppets_view.race_manager = manager
	_race.world.add_child(puppets_view)

	_drivers[0].input = KartInput.create(1.0, 0.0, -1.0)
	_drivers[1].input = KartInput.create(1.0, 0.0, 1.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	# Run 30 ticks (0.5 s) so the human target kart physically steers left despite pressing right.
	for t: int in 29:
		manager.step()
	assert_lt(_race.karts[1].state.steer, -0.5, "human kart physically steered left by launcher")
	for view: PlayerView in views:
		view.race_hud._process(0.0)
		view.screen_effects._process(0.0)
	puppets_view._process(0.0)
	assert_true(views[0].race_hud._puppet.visible, "launcher sees HUD label")
	assert_string_contains(views[0].race_hud._puppet.text, "Tu pilotes")
	assert_string_contains(views[0].race_hud._puppet.text, manager.slots[1].display_name)
	assert_false(views[0].screen_effects._tint.visible, "launcher screen is not tinted")
	assert_true(views[1].race_hud._puppet.visible, "target sees HUD label")
	assert_string_contains(views[1].race_hud._puppet.text, "Contrôlé par")
	assert_string_contains(views[1].race_hud._puppet.text, manager.slots[0].display_name)
	assert_string_contains(views[1].race_hud._puppet.text, "2,5 s")
	assert_true(views[1].screen_effects._tint.visible, "only target view is tinted")
	assert_eq(puppets_view._drawn.size(), 1, "3D puppet cross and tether drawn")
	# Finish the remaining ticks: HUD and 3D rig disappear.
	for t: int in DURATION_TICKS - 30:
		manager.step()
	for view: PlayerView in views:
		view.race_hud._process(0.0)
		view.screen_effects._process(0.0)
	puppets_view._process(0.0)
	assert_false(views[0].race_hud._puppet.visible)
	assert_false(views[1].race_hud._puppet.visible)
	assert_false(views[1].screen_effects._tint.visible)
	assert_true(puppets_view._drawn.is_empty())


func test_puppet_rig_hides_when_the_target_uses_invisibility() -> void:
	var fantome: CharacterDef = preload("res://abilities/personnages/fantome.tres")
	var manager := await _start([MARIONNETTISTE, fantome])
	var puppets_view := PuppetsView.new()
	puppets_view.race_manager = manager
	_race.world.add_child(puppets_view)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	puppets_view._process(0.0)
	var rig: Node3D = puppets_view._drawn.get(_race.karts[1])
	assert_not_null(rig)
	if rig == null:
		return
	assert_true(rig.visible)
	manager.abilities.gauges[1] = 1.0
	_press_ulti(1)
	puppets_view._process(0.0)
	assert_not_null(PuppetEffect.on_kart(_race.karts[1]))
	assert_true(manager.powers.is_invisible(1))
	assert_false(rig.visible)


func test_bot_triggers_near_wall_or_hazard_and_steers_target_toward_it() -> void:
	# Bot at slot 0, target human at slot 1 near the right edge / trap.
	var manager := await _start([MARIONNETTISTE, FONCEUR] as Array[CharacterDef], 0, Lab.HARD)
	_put(0, 20.0, 0.0, 20.0)
	# Place target near the right edge (road_width/2 - 1.5 m -> within PUPPET_WALL_EDGE = 3.5 m).
	var right_near := _race.track.definition.road_width * 0.5 - 1.5
	_put(1, 45.0, right_near, 20.0)
	# Also place a trap slightly ahead of kart 1 on the right side.
	var trap_frame := _race.track.path.frame_at(65.0)
	manager.powers.add_hazard(TRAP.hazard(), TRAP, 0, trap_frame.origin + trap_frame.basis.x * 4.0, -trap_frame.basis.z)
	(manager.slots[0].input_source as BotInputSource).begin(manager, 0)
	manager.abilities.gauges[0] = 1.0
	var triggered := false
	var steered_toward_right := false
	for t: int in 100:
		manager.step()
		if PuppetEffect.on_kart(_race.karts[1]) != null:
			triggered = true
			if manager._driving_inputs[1].steer > 0.4:
				steered_toward_right = true
	assert_true(triggered, "bot triggered Marionnettiste when target was near wall/danger")
	assert_true(steered_toward_right, "bot steered target toward the danger/wall")


func test_marionnettiste_is_selectable_saved_and_excluded_from_bot_deal() -> void:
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
	var manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_has(screen.character_pool, MARIONNETTISTE, "selectable on DeckScreen")
	var idx := screen.character_pool.find(MARIONNETTISTE)
	for i: int in idx:
		screen.change(0, 1)
	assert_same(screen.characters[0], MARIONNETTISTE)
	screen.confirm()
	assert_same(manager.slots[player].character, MARIONNETTISTE, "player selected Marionnettiste")
	var menu: RaceMenu = session.get("menu")
	menu.level_chosen.emit(1)
	assert_has(manager.bot_characters, MARIONNETTISTE, "Marionnettiste included in bots' character deal")
	assert_eq(ResultsPanel.character_name(manager.slots[player]), "Marionnettiste")
	session.free()
	# Reloaded on next launch.
	var again: Node3D = SESSION.instantiate()
	again.set("player_source", Driver.new())
	again.set("kart_settings_path", "user://absent_reglages_kart.tres")
	again.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	again.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	again.set("sound_settings_path", "user://absent_reglages_son.cfg")
	again.set("race_settings_path", TEST_RACE_SETTINGS)
	again.set("profile_path", "user://absent_profil.cfg")
	again.set("touch_enabled", false)
	again.set("level", -1)
	add_child_autofree(again)
	var reloaded: RaceManager = again.get("race_manager")
	assert_same(reloaded.slots[int(again.get("player_index"))].character, MARIONNETTISTE,
			"saved and reloaded on restart")


func _record(race_seed: int, replay: Dictionary = {}) -> Dictionary:
	var chars: Array[CharacterDef] = [MARIONNETTISTE, FONCEUR, GARDIEN, SEMEUR]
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
	var puppet_uses := [0]
	var puppet_ticks := [0]
	manager.abilities.ulti_used.connect(func(_s: int, ulti: PowerDef) -> void:
		if ulti == ULTI:
			puppet_uses[0] += 1)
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
			if PuppetEffect.on_kart(_race.karts[i]) != null:
				puppet_ticks[0] += 1
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {"hash": hashes.finish(), "inputs": inputs, "uses": puppet_uses[0],
			"puppet_ticks": puppet_ticks[0], "finished": finished}


func test_race_with_marionnettiste_is_identical_with_same_seed_and_in_replay() -> void:
	var original: Dictionary = await _record(9)
	gut.p("Marionnettiste : %d déclenchements, %d ticks de contrôle" % [original["uses"], original["puppet_ticks"]])
	assert_true(original["finished"], "all karts finished")
	assert_gt(int(original["uses"]), 0, "Marionnettiste fired in race")
	assert_gt(int(original["puppet_ticks"]), 0, "control ticks actually occurred")
	var again: Dictionary = await _record(9)
	assert_eq(again["hash"], original["hash"], "same seed -> identical race")
	var replayed: Dictionary = await _record(9, original)
	assert_eq(replayed["hash"], original["hash"], "replayed inputs -> identical race")
	assert_eq(replayed["uses"], original["uses"])
	assert_eq(replayed["puppet_ticks"], original["puppet_ticks"])
