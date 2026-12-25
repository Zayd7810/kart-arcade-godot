extends GutTest
## Ulti "Faille" (Passeur): opens an entry portal ahead on the road for 3 s;
## launcher and followers cross it and exit 50 m ahead via teleport_on_road,
## keeping speed rotated to the exit road, with safe road rules, exact laps/gates,
## bot triggering & portal aiming, selectable Passeur outside bot deal, and
## deterministic replay.

const Lab := preload("res://tests/support/race_lab.gd")
const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const PASSEUR: CharacterDef = preload("res://abilities/personnages/passeur.tres")
const FAILLE: PowerDef = preload("res://abilities/ultis/faille.tres")
const GARDIEN_ULTI: PowerDef = preload("res://abilities/ultis/gardien.tres")
const FONCEUR_ULTI: PowerDef = preload("res://abilities/ultis/fonceur.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")
const TEST_RACE_SETTINGS := "user://test_rift_reglages_course.cfg"


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _race: Lab.Race
var _drivers: Array[Driver] = []
var _teleports: Array[Array] = []


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()
	_teleports.clear()
	if FileAccess.file_exists(TEST_RACE_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RACE_SETTINGS))


func _start(circuit: TrackDef = Lab.CIRCUIT, bot_count: int = 0, skill: BotSkill = null) -> RaceManager:
	_drivers.clear()
	_teleports.clear()
	var slots: Array[PlayerSlot] = []
	var total := maxi(2, bot_count)
	for i: int in total:
		var slot: PlayerSlot
		if skill != null and i < bot_count:
			slot = PlayerSlot.bot(i, skill)
		else:
			var driver := Driver.new()
			_drivers.append(driver)
			slot = PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver)
		slot.character = PASSEUR if i == 0 else null
		slots.append(slot)
	_race = Lab.build(self, slots, 41, ItemRules.new(), circuit)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race(2)
	manager.phase = RaceManager.Phase.RACING
	manager.tick = manager.go_tick
	manager.powers.kart_teleported.connect(
			func(idx: int, from: Transform3D, to: Transform3D, color: Color) -> void:
				if color == FAILLE.color:
					_teleports.append([idx, from, to, _race.karts[idx].state.velocity]))
	return manager


func _put(index: int, along: float, across: float = 0.0, route: int = 0,
		speed: float = 0.0, yaw: float = 0.0, lift: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(along, route)
	var kart := _race.karts[index]
	var state := KartState.new()
	state.transform = Transform3D(frame.basis * Basis(Vector3.UP, yaw), frame.origin
			+ frame.basis.x * across + frame.basis.y * (kart.rest_height() + lift))
	state.velocity = -state.transform.basis.z * speed
	state.grounded = is_zero_approx(lift)
	kart.restore_state(state)
	var manager := _race.manager
	manager._positions[index] = state.transform.origin
	manager._track_distances[index] = fposmod(along, _race.track.path.total_length)
	manager._track_routes[index] = route


func _book_gates_before(index: int, along: float) -> void:
	var manager := _race.manager
	var gates := manager.checkpoints
	var lap_distance := fposmod(along - gates.distances[0], gates.track_length)
	var passed := 0
	for gate_distance: float in gates.lap_distances:
		if gate_distance >= lap_distance:
			break
		passed += 1
	manager.progress.gates_passed[index] = passed


func _press_ulti(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false


func test_gauge_fills_and_triggers_faille_opening() -> void:
	var manager := await _start()
	_put(0, 26.0, 0.0, 0, 20.0)
	_put(1, 10.0)
	var abilities := manager.abilities
	assert_same(abilities.ulti(0), FAILLE)
	assert_eq(FAILLE.bot_moment, PowerDef.BotMoment.RIFT_AHEAD)
	abilities.gauges[0] = 0.5
	_press_ulti(0)
	assert_true(manager.powers.rifts.is_empty(), "half gauge: nothing opens")
	manager.step()
	abilities.gauges[0] = 1.0
	watch_signals(abilities)
	var launch_at := manager.track_distance(0)
	_press_ulti(0)
	assert_signal_emitted(abilities, "ulti_used")
	assert_eq(abilities.gauges[0], 0.0, "gauge emptied")
	assert_eq(manager.powers.rifts.size(), 1, "one portal pair open")
	assert_true(abilities.is_acting(0), "ulti acting while portal stays open")
	if manager.powers.rifts.is_empty():
		return
	var rift := manager.powers.rifts[0]
	assert_almost_eq(rift.along, launch_at + 12.0, 0.01)
	assert_almost_eq(rift.exit_along, rift.along + 50.0, 0.1)


func test_unsafe_exit_refuses_and_keeps_gauge_full() -> void:
	var manager := await _start()
	var path := _race.track.path
	var ramp := path.segment_range(2)
	var before_ramp := (ramp.x + ramp.y) * 0.5 - 25.0
	_put(0, before_ramp, 0.0, 0, 18.0)
	_book_gates_before(0, before_ramp)
	_put(1, 10.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_true(manager.powers.rifts.is_empty(), "ramp ahead: refused")
	assert_eq(manager.abilities.gauges[0], 1.0, "gauge kept full")

	manager.step()
	var before_shortcut := Lab.CIRCUIT.shortcut_from - 15.0
	_put(0, before_shortcut, 0.0, 0, 18.0)
	_book_gates_before(0, before_shortcut)
	_press_ulti(0)
	assert_true(manager.powers.rifts.is_empty(), "shortcut join ahead: refused")
	assert_eq(manager.abilities.gauges[0], 1.0)

	manager.step()
	_put(0, 26.0, 0.0, 0, 18.0, 0.0, 2.5)
	manager.progress.gates_passed[0] = 0
	_press_ulti(0)
	assert_true(manager.powers.rifts.is_empty(), "airborne: refused")
	assert_eq(manager.abilities.gauges[0], 1.0)


func test_launcher_and_follower_exit_50m_ahead_with_rotated_velocity() -> void:
	var manager := await _start()
	var path := _race.track.path
	# Start at 26 m, portal opens at 38 m, exit is at 88 m (into Virage 1).
	_put(0, 26.0, -1.5, 0, 22.0)
	_put(1, 12.0, -1.5, 0, 22.0)
	_drivers[0].input.throttle = 1.0
	_drivers[1].input.throttle = 1.0
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(manager.powers.rifts.size(), 1)
	if manager.powers.rifts.is_empty():
		return
	var rift := manager.powers.rifts[0]
	var entrance_frame := path.frame_at(rift.along)
	var exit_frame := path.frame_at(rift.exit_along)

	for _t: int in 45:
		manager.step()
		if not _teleports.is_empty():
			break
	assert_gte(_teleports.size(), 1, "launcher traversed the portal")
	if _teleports.is_empty():
		return
	assert_eq(_teleports[0][0], 0)
	var kart0 := _race.karts[0]
	assert_gt(manager.track_distance(0), 87.0)
	# Speed rotated to Virage 1 frame.
	assert_gt((-kart0.state.transform.basis.z).dot(-exit_frame.basis.z), 0.9)
	assert_gt(kart0.state.velocity.dot(-exit_frame.basis.z), 20.0)
	assert_gt(kart0.state.transform.basis.z.distance_to(entrance_frame.basis.z), 0.1)

	for _t: int in 45:
		manager.step()
	assert_eq(_teleports.size(), 2, "follower also traversed the open portal")
	for i: int in _teleports.size():
		assert_eq(_teleports[i][0], i)
		var destination: Transform3D = _teleports[i][2]
		var velocity: Vector3 = _teleports[i][3]
		var exit_place := path.locate(destination.origin, rift.exit_along)
		assert_almost_eq(exit_place[0] - rift.along, 50.0, 0.1)
		assert_gt(velocity.dot(-exit_frame.basis.z), 21.0)
	assert_gt(manager.track_distance(1), 87.0)


func test_kart_arriving_after_3s_passes_without_effect() -> void:
	var manager := await _start()
	_put(0, 26.0, 0.0, 0, 22.0)
	_put(1, 5.0, 0.0, 0, 0.0)
	_drivers[0].input.throttle = 1.0
	manager.abilities.gauges[0] = 1.0
	var closes_at := manager.tick + Simulation.ticks(3.0)
	_press_ulti(0)
	while manager.tick < closes_at - 1:
		manager.step()
	assert_eq(manager.powers.rifts.size(), 1, "rift stays open for its last tick")
	manager.step()
	assert_true(manager.powers.rifts.is_empty(), "rift closed after 3 s")
	assert_false(manager.abilities.is_acting(0))
	assert_eq(_teleports.size(), 1, "only launcher crossed while open")
	_put(1, 25.0, 0.0, 0, 22.0)
	_drivers[1].input.throttle = 1.0
	for _t: int in 40:
		manager.step()
	assert_eq(_teleports.size(), 1, "late kart drives past without teleporting")
	assert_between(manager.track_distance(1), 38.0, 50.0)


func test_blocked_outlet_preserves_gauge_or_refuses_crossing() -> void:
	var manager := await _start()
	var start := 14.0
	var brick := WALL.wall().duplicate() as WallEffect
	brick.width_share = 0.8
	var exit_along := start + RiftEffect.ENTRANCE_LEAD + 50.0
	var wall_gap := _race.karts[1].stats.chassis_size.z * 0.5 + RacePowers.LAUNCH_GAP + brick.thickness * 0.5
	_put(1, exit_along + wall_gap)
	_book_gates_before(1, exit_along + wall_gap)
	var wall := manager.powers.add_wall(brick, WALL, 1)
	_put(0, start)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_true(manager.powers.rifts.is_empty(), "wall leaves no clear landing at 50 m")
	assert_eq(manager.abilities.gauges[0], 1.0)

	manager.powers.walls.clear()
	manager.step()
	_put(0, start, 0.0, 0, 22.0)
	_press_ulti(0)
	assert_eq(manager.powers.rifts.size(), 1)
	manager.powers.walls.append(wall)
	_drivers[0].input.throttle = 1.0
	for _t: int in 40:
		manager.step()
	assert_true(_teleports.is_empty(), "newly blocked outlet leaves the kart on the road")
	assert_between(manager.track_distance(0), start + RiftEffect.ENTRANCE_LEAD, 35.0)


func test_shield_and_untouchable_do_not_block_rift() -> void:
	var manager := await _start()
	_put(0, 26.0, 0.0, 0, 22.0)
	_put(1, 18.0, 0.0, 0, 22.0)
	manager.powers.fire(0, FONCEUR_ULTI)
	manager.powers.fire(1, GARDIEN_ULTI)
	_drivers[0].input.throttle = 1.0
	_drivers[1].input.throttle = 1.0
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	for _t: int in 65:
		manager.step()
	assert_eq(_teleports.size(), 2, "both untouchable and shielded karts traverse")
	assert_true(manager.powers.is_protected(1), "shield is not spent by a rift")


func test_laps_gates_and_standings_stay_exact_near_line_and_gate() -> void:
	var circuit := Lab.CIRCUIT.duplicate() as TrackDef
	circuit.checkpoint_spacing = 12.0
	var manager := await _start(circuit)
	var progress := manager.progress
	var gates := manager.checkpoints
	var line := gates.distances[0]
	_put(0, line - 4.0, 0.0, 0, 22.0)
	_put(1, line - 14.0, 0.0, 0, 22.0)
	_drivers[0].input.throttle = 1.0
	_drivers[1].input.throttle = 1.0
	manager.abilities.gauges[0] = 1.0
	watch_signals(manager)
	_press_ulti(0)
	for _t: int in 65:
		manager.step()
	assert_eq(_teleports.size(), 2)
	assert_gt(progress.gates_passed[0], 3, "crossed start line and gates in order")
	assert_gt(progress.gates_passed[1], 3, "follower also booked gates in order")
	assert_signal_not_emitted(manager, "checkpoint_missed")
	assert_signal_not_emitted(manager, "kart_respawned")
	assert_eq(progress.places[0], 1)
	assert_eq(progress.places[1], 2)

	# Crossing final finish line via rift finishes cleanly once.
	manager.powers.rifts.clear()
	var count := gates.count()
	_book_gates_before(0, line - 16.0)
	progress.gates_passed[0] += count
	progress.highest_gates_passed[0] = progress.gates_passed[0]
	_put(0, line - 16.0, 0.0, 0, 22.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(manager.powers.rifts.size(), 1)
	for _t: int in 40:
		manager.step()
	assert_eq(_teleports.size(), 3)
	assert_true(progress.has_finished(0))
	assert_eq(progress.laps_done(0), 2)
	assert_signal_emit_count(manager, "kart_finished", 1)


func test_two_way_opposite_kart_ignores_portal_and_fork_works() -> void:
	var manager := await _start(LIMITS)
	var path := _race.track.path
	# Find the two-way outbound & return segments in Circuit des limites.
	var out_seg := -1
	var back_seg := -1
	for i: int in LIMITS.segments.size():
		if LIMITS.segments[i].label == "Face-à-face (aller)":
			out_seg = i
		elif LIMITS.segments[i].label == "Face-à-face (retour)":
			back_seg = i
	assert_gt(out_seg, 0)
	assert_gt(back_seg, 0)
	var out_range := path.segment_range(out_seg)
	var back_range := path.segment_range(back_seg)
	_put(0, out_range.x + 5.0, 2.0, 0, 20.0)
	_book_gates_before(0, out_range.x + 5.0)
	# Both pass within the width of the gate, with room between the chassis.
	_put(1, back_range.y - 25.0, 0.25, 0, 20.0)
	_book_gates_before(1, back_range.y - 25.0)
	_drivers[0].input.throttle = 1.0
	_drivers[1].input.throttle = 1.0
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(manager.powers.rifts.size(), 1)
	for _t: int in 60:
		manager.step()
	assert_gt(manager.track_distance(1), back_range.y - 7.5, "opposite kart drove through the same place")
	assert_eq(_teleports.size(), 1, "only launcher crossed; head-on kart on opposite passage ignored it")
	if not _teleports.is_empty():
		assert_eq(_teleports[0][0], 0)

	# Fork branch: stays on branch when far enough from joins.
	var fork := LIMITS.branches[0]
	_put(0, fork.from + 40.0, 0.0, 1, 20.0)
	_book_gates_before(0, fork.from + 40.0)
	_put(1, 10.0, 0.0, 0, 0.0)
	manager.progress.gates_passed[1] = 0
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(manager.powers.rifts.size(), 2)
	for _t: int in 45:
		manager.step()
	assert_eq(_teleports.size(), 2)
	assert_eq(manager.track_route(0), 1, "exited onto the same branch")


func test_bots_trigger_on_safe_stretch_and_followers_aim_for_open_rift() -> void:
	var skill := BotSkill.new()
	skill.line_wander = 0.0
	var manager := await _start(LIMITS, 2, skill)
	var line := manager.checkpoints.distances[0]
	_put(0, line - 20.0, 0.0, 0, 22.0)
	_put(1, line - 27.0, 0.0, 0, 22.0)
	for i: int in 2:
		(manager.slots[i].input_source as BotInputSource).begin(manager, i)
	manager.abilities.gauges[0] = 1.0
	for _t: int in 90:
		manager.step()
		if not manager.powers.rifts.is_empty():
			break
	assert_eq(manager.powers.rifts.size(), 1, "bot triggered Faille on safe straight")

	# Now place a follower bot offset on the left while an open rift sits on the right.
	manager.powers.rifts.clear()
	_put(0, line - 8.0, 4.0, 0, 20.0)
	_put(1, line - 36.0, -4.0, 0, 22.0)
	manager.progress.gates_passed.fill(0)
	(manager.slots[1].input_source as BotInputSource).begin(manager, 1)
	manager.powers.fire(0, FAILLE)
	assert_eq(manager.powers.rifts.size(), 1)
	var before_teleports := _teleports.size()
	for _t: int in 150:
		manager.step()
	var crossed_by_1 := false
	for entry: Array in _teleports.slice(before_teleports):
		if entry[0] == 1:
			crossed_by_1 = true
	assert_true(crossed_by_1, "following bot steered into the open rift")


func test_rifts_view_shows_entry_and_exit_with_time_left() -> void:
	var manager := await _start()
	var view := RiftsView.new()
	view.race_manager = manager
	_race.world.add_child(view)
	_put(0, 26.0, 0.0, 0, 20.0)
	_put(1, 10.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	await wait_physics_frames(2)
	assert_eq(view._shows.size(), 1)
	var rift := manager.powers.rifts[0]
	var show: RiftsView.RiftShow = view._shows[rift]
	assert_eq((show.root.get_child(0) as Node3D).transform, rift.frame)
	assert_almost_eq(rift.along, 38.0, 0.01)
	assert_string_contains(show.entrance_label.text, "s")
	assert_string_contains(show.exit_label.text, "Sortie")
	manager.powers.rifts.clear()
	await wait_physics_frames(2)
	assert_true(view._shows.is_empty())


func test_passeur_is_selectable_saved_and_in_bot_deal() -> void:
	var session := SESSION.instantiate()
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("level", -1)
	add_child_autofree(session)
	var manager: RaceManager = session.get("race_manager")
	assert_has(manager.bot_characters, PASSEUR, "Passeur included in bot deal")
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_has(screen.character_pool, PASSEUR, "Passeur selectable on deck screen")
	var current_index := screen.character_pool.find(screen.characters[0])
	var passeur_index := screen.character_pool.find(PASSEUR)
	screen.change(0, passeur_index - current_index)
	assert_same(screen.characters[0], PASSEUR)
	screen.confirm()
	var player := int(session.get("player_index"))
	assert_same(manager.slots[player].character, PASSEUR)
	var menu: RaceMenu = session.get("menu")
	menu.level_chosen.emit(1)
	for slot: PlayerSlot in manager.slots:
		if slot.kind == PlayerSlot.Kind.BOT:
			assert_has(manager.bot_characters, slot.character, "bots dealt from full pool")
	var reloaded := SESSION.instantiate()
	reloaded.set("kart_settings_path", "user://absent_reglages_kart.tres")
	reloaded.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	reloaded.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	reloaded.set("sound_settings_path", "user://absent_reglages_son.cfg")
	reloaded.set("race_settings_path", TEST_RACE_SETTINGS)
	reloaded.set("level", -1)
	add_child_autofree(reloaded)
	var reloaded_manager: RaceManager = reloaded.get("race_manager")
	assert_same(reloaded_manager.slots[int(reloaded.get("player_index"))].character, PASSEUR,
			"Passeur selection saved and restored")


func _record_race(replay: Array = []) -> Dictionary:
	var slots := Lab.bots(8, Lab.MEDIUM)
	for i: int in 8:
		slots[i].character = PASSEUR if i % 2 == 0 else SessionScript.CHARACTERS[i % 3]
		if not replay.is_empty():
			var frames: Array[KartInput] = []
			frames.assign(replay[i])
			slots[i].input_source = ReplayInputSource.new(frames)
	var race := Lab.build(self, slots, 53, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.start_race(2)
	var rifts_opened: Array[int] = []
	var jumps: Array = []
	manager.abilities.ulti_used.connect(func(_s: int, ulti: PowerDef) -> void:
		if ulti == FAILLE:
			rifts_opened.append(1))
	manager.powers.kart_teleported.connect(func(idx: int, _f: Transform3D, to: Transform3D, color: Color) -> void:
		if color == FAILLE.color:
			jumps.append([idx, to]))
	var inputs: Array = [[], [], [], [], [], [], [], []]
	var hashes := HashingContext.new()
	hashes.start(HashingContext.HASH_SHA256)
	var last := manager.go_tick + Simulation.ticks(120.0)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < last:
		manager.step()
		var data: Array = [manager.progress.gates_passed, manager.progress.finish_times,
			manager.progress.race_distances, manager.abilities.gauges]
		for i: int in 8:
			(inputs[i] as Array).append(manager.get_input(i).copy())
			data.append(race.karts[i].capture_state().to_array())
		for rift: RacePowers.Rift in manager.powers.rifts:
			data.append([rift.id, rift.along, rift.end_tick, rift.crossed])
		hashes.update(var_to_bytes(data))
	var finished := manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	await wait_physics_frames(2)
	return {"hash": hashes.finish(), "inputs": inputs, "rifts": rifts_opened.size(), "jumps": jumps,
		"finished": finished}


func test_full_race_with_faille_is_identical_by_seed_and_replay() -> void:
	var original: Dictionary = await _record_race()
	gut.p("Failles ouvertes : %d ; traversées : %d" % [original["rifts"], (original["jumps"] as Array).size()])
	assert_true(original["finished"])
	assert_gt(int(original["rifts"]), 0)
	assert_gte((original["jumps"] as Array).size(), int(original["rifts"]))
	var again: Dictionary = await _record_race()
	var replayed: Dictionary = await _record_race(original["inputs"])
	assert_eq(again["hash"], original["hash"], "same seed gives identical race")
	assert_eq(replayed["hash"], original["hash"], "replay gives identical race")
	assert_eq(replayed["jumps"], original["jumps"])
