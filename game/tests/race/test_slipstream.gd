extends GutTest
## Slipstream (docs/conception/karts-bots-course.md §5.2): zone behind a leading
## kart, buildup delay, straight-line catch-up, exit decay, off-switch zero
## impact, state copy/restore/rewind, split-screen visuals and sound, menu
## persistence, bot determinism/replay and 12-kart tick cost.

const Lab := preload("res://tests/support/race_lab.gd")
const Track := preload("res://tests/support/track_builder.gd")
const SESSION := preload("res://ui/race_session.tscn")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const FANTOME: CharacterDef = preload("res://abilities/personnages/fantome.tres")
const SLIPSTREAM := preload("res://abilities/jauge.tres")
const REMBOBINEUR: CharacterDef = preload("res://abilities/personnages/rembobineur.tres")
const TEST_RACE_SETTINGS := "user://test_aspiration_reglages_course.cfg"


class Driver extends InputSource:
	var input := KartInput.new()

	func poll(_tick: int) -> KartInput:
		return input.copy()


var _cleanup_nodes: Array[Node] = []
var _races: Array[Lab.Race] = []


func after_each() -> void:
	for race: Lab.Race in _races:
		race.dispose()
	_races.clear()
	for node: Node in _cleanup_nodes:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_cleanup_nodes.clear()
	if FileAccess.file_exists(TEST_RACE_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RACE_SETTINGS))


func _pose_kart(parent: Node, origin: Vector3, speed: float, yaw_deg: float = 0.0,
		grounded: bool = true) -> Kart:
	var kart := Kart.new()
	kart.stats = KartStats.new()
	kart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(kart)
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	kart.state.transform = Transform3D(basis, origin)
	kart.state.velocity = -basis.z * speed
	kart.state.grounded = grounded
	return kart


func _straight_lab(slipstream_on: bool) -> Dictionary:
	var world := Node3D.new()
	add_child(world)
	_cleanup_nodes.append(world)
	Track.strip(world, 60.0, -500.0, null, 45.0)
	var d_lead := Driver.new()
	var d_follow := Driver.new()
	var d_solo := Driver.new()
	d_lead.input.throttle = 1.0
	d_follow.input.throttle = 1.0
	d_solo.input.throttle = 1.0
	var slots: Array[PlayerSlot] = [
		PlayerSlot.local_human(0, 1, d_lead),
		PlayerSlot.local_human(1, 2, d_follow),
		PlayerSlot.local_human(2, 3, d_solo),
	]
	var karts: Array[Kart] = []
	var stats := KartStats.new()
	var leader := Kart.new()
	leader.stats = stats
	leader.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(leader)
	leader.place(Transform3D(Basis.IDENTITY, Vector3(0.0, leader.rest_height(), 0.0)))
	karts.append(leader)

	var follower := Kart.new()
	follower.stats = stats
	follower.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(follower)
	follower.place(Transform3D(Basis.IDENTITY, Vector3(0.0, follower.rest_height(), 10.5)))
	karts.append(follower)

	var solo := Kart.new()
	solo.stats = stats
	solo.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(solo)
	solo.place(Transform3D(Basis.IDENTITY, Vector3(22.0, solo.rest_height(), 10.5)))
	karts.append(solo)

	var manager := RaceManager.new()
	manager.slipstream_enabled = slipstream_on
	world.add_child(manager)
	manager.setup(1, slots)
	manager.set_karts(karts)
	manager.phase = RaceManager.Phase.RACING
	return {
		"world": world,
		"manager": manager,
		"karts": karts,
		"drivers": [d_lead, d_follow, d_solo],
	}


func test_tick_constants_match_simulation_rate() -> void:
	assert_eq(Slipstream.BUILDUP_TICKS, Simulation.ticks(Slipstream.BUILDUP_TIME))
	assert_eq(Slipstream.FULL_TICKS, Simulation.ticks(Slipstream.FULL_TIME))
	assert_eq(Slipstream.intensity(0), 0.0)
	assert_eq(Slipstream.intensity(Slipstream.BUILDUP_TICKS), 0.0)
	assert_gt(Slipstream.intensity(Slipstream.BUILDUP_TICKS + 1), 0.0)
	assert_eq(Slipstream.intensity(Slipstream.FULL_TICKS), 1.0)


func test_zone_accepts_cone_behind_and_rejects_sides_ahead_far_slow_height_headon_and_hidden() -> void:
	var arena := Node3D.new()
	add_child(arena)
	_cleanup_nodes.append(arena)
	var leader := _pose_kart(arena, Vector3.ZERO, 26.0)
	var inside_center := _pose_kart(arena, Vector3(0.0, 0.0, 8.0), 26.0)
	var inside_cone := _pose_kart(arena, Vector3(1.5, 0.0, 8.0), 26.0)
	var outside_cone := _pose_kart(arena, Vector3(3.0, 0.0, 8.0), 26.0)
	var beside := _pose_kart(arena, Vector3(2.5, 0.0, 0.0), 26.0)
	var ahead := _pose_kart(arena, Vector3(0.0, 0.0, -8.0), 26.0)
	var too_far := _pose_kart(arena, Vector3(0.0, 0.0, 14.0), 26.0)
	var too_slow := _pose_kart(arena, Vector3(0.0, 0.0, 8.0), 8.0)
	var overpass := _pose_kart(arena, Vector3(0.0, 6.0, 8.0), 26.0)
	var oncoming := _pose_kart(arena, Vector3(0.0, 0.0, 8.0), 26.0, 180.0)
	var airborne := _pose_kart(arena, Vector3(0.0, 0.0, 8.0), 26.0, 0.0, false)

	for pair: Array in [
		[inside_center, true, "directly behind within range triggers"],
		[inside_cone, true, "inside 14-degree cone triggers"],
		[outside_cone, false, "outside cone does not trigger"],
		[beside, false, "side-by-side does not trigger"],
		[ahead, false, "ahead of leader does not trigger"],
		[too_far, false, "beyond max distance does not trigger"],
		[too_slow, false, "follower below minimum speed does not trigger"],
		[overpass, false, "overpass height difference does not trigger"],
		[oncoming, false, "opposite heading does not trigger"],
		[airborne, false, "airborne follower does not trigger"],
	]:
		var candidate := pair[0] as Kart
		var should_draft := bool(pair[1])
		var message := String(pair[2])
		candidate.state.slipstream_ticks = 0
		leader.state.slipstream_ticks = 0
		Slipstream.resolve([leader, candidate])
		if should_draft:
			assert_eq(candidate.state.slipstream_ticks, 1, message)
		else:
			assert_eq(candidate.state.slipstream_ticks, 0, message)

	# Stopped / slow leader creates no wake.
	var slow_leader := _pose_kart(arena, Vector3.ZERO, 5.0)
	var fast_follower := _pose_kart(arena, Vector3(0.0, 0.0, 8.0), 26.0)
	Slipstream.resolve([slow_leader, fast_follower])
	assert_eq(fast_follower.state.slipstream_ticks, 0, "slow leader creates no slipstream")

	# Invisible / ghost leader creates no wake, nor does invisible follower gain slipstream.
	var hidden_leader := _pose_kart(arena, Vector3.ZERO, 26.0)
	hidden_leader.add_effect(RunningEffect.create(RunningEffect.Kind.LASTING, FANTOME.ulti,
			FANTOME.ulti.effects[0], 120, 0))
	fast_follower.state.slipstream_ticks = 0
	Slipstream.resolve([hidden_leader, fast_follower])
	assert_eq(fast_follower.state.slipstream_ticks, 0, "invisible leader gives no slipstream")

	var active_leader := _pose_kart(arena, Vector3.ZERO, 26.0)
	var hidden_follower := _pose_kart(arena, Vector3(0.0, 0.0, 8.0), 26.0)
	hidden_follower.add_effect(RunningEffect.create(RunningEffect.Kind.LASTING, FANTOME.ulti,
			FANTOME.ulti.effects[0], 120, 1))
	hidden_follower.state.slipstream_ticks = 20
	Slipstream.resolve([active_leader, hidden_follower])
	assert_lt(hidden_follower.state.slipstream_ticks, 20, "invisible follower loses slipstream")

	# Spin-out and finish clear slipstream immediately.
	fast_follower.state.slipstream_ticks = Slipstream.FULL_TICKS
	fast_follower.spin_out(20)
	assert_eq(fast_follower.state.slipstream_ticks, 0, "spin_out clears slipstream")


func test_buildup_delay_straight_catchup_and_decay_on_exit() -> void:
	var lab: Dictionary = _straight_lab(true)
	await wait_physics_frames(2)
	var manager: RaceManager = lab["manager"]
	var karts: Array[Kart] = lab["karts"]
	var drivers: Array = lab["drivers"]
	var leader: Kart = karts[0]
	var follower: Kart = karts[1]
	var solo: Kart = karts[2]

	# Accelerate until follower crosses MIN_SPEED and starts building slipstream.
	var safety := 0
	while follower.state.slipstream_ticks == 0 and safety < 180:
		manager.step()
		safety += 1
	assert_gt(follower.state.slipstream_ticks, 0, "follower enters slipstream once up to speed")

	# During the 0.5 s buildup window, effect stays 0 and follower matches solo twin.
	for _t: int in Slipstream.BUILDUP_TICKS - 2:
		manager.step()
	assert_lte(follower.state.slipstream_ticks, Slipstream.BUILDUP_TICKS)
	assert_eq(follower.levers().speed_factor, 1.0, "no speed bonus during buildup delay")
	assert_almost_eq(follower.global_position.z, solo.global_position.z, 1e-3,
			"twin karts cover identical distance before buildup finishes")

	# Keep drafting straight for 2.5 seconds (clear of leader's rear bumper):
	# top speed rises clearly and follower closes several metres of the gap.
	var gap_before := follower.global_position.z - leader.global_position.z
	for _t: int in Simulation.ticks(2.5):
		manager.step()
	var gap_after := follower.global_position.z - leader.global_position.z
	assert_eq(follower.state.slipstream_ticks, Slipstream.MAX_TICKS, "reached full slipstream and its hold")
	assert_gt(follower.get_forward_speed(), solo.get_forward_speed() + 1.5,
			"drafting kart reaches a clearly higher speed than identical solo kart")
	assert_lt(follower.global_position.z, solo.global_position.z - 2.5,
			"drafting kart pulls several metres ahead of solo twin")
	assert_lt(gap_after, gap_before - 2.5, "drafting kart catches up behind leader")
	assert_eq(leader.state.slipstream_ticks, 0, "leader receives no slipstream")
	assert_eq(solo.state.slipstream_ticks, 0, "solo kart outside cone receives no slipstream")

	# Exit the cone by steering sideways: slipstream decays down cleanly to zero.
	var d_follow: Driver = drivers[1]
	d_follow.input.steer = 0.8
	var decayed := false
	var prev_ticks := follower.state.slipstream_ticks
	for _t: int in 140:
		manager.step()
		if follower.state.slipstream_ticks < prev_ticks:
			assert_eq(follower.state.slipstream_ticks, maxi(0, prev_ticks - Slipstream.DECAY_STEP),
					"exiting zone decays slipstream by DECAY_STEP per tick")
			decayed = true
		prev_ticks = follower.state.slipstream_ticks
		if follower.state.slipstream_ticks == 0:
			break
	assert_true(decayed, "follower saw decay step on exit")
	assert_eq(follower.state.slipstream_ticks, 0, "slipstream fell cleanly back to zero")
	assert_eq(follower.levers().speed_factor, 1.0, "speed lever returned to neutral")


func test_disabled_setting_leaves_state_and_trajectories_untouched() -> void:
	var off_a: Dictionary = _straight_lab(false)
	await wait_physics_frames(2)
	var manager_a: RaceManager = off_a["manager"]
	var karts_a: Array[Kart] = off_a["karts"]
	assert_false(manager_a.slipstream_enabled, "slipstream disabled by default")
	for _t: int in Simulation.ticks(4.0):
		manager_a.step()
		for kart: Kart in karts_a:
			assert_eq(kart.state.slipstream_ticks, 0, "no slipstream ticks when disabled")
	assert_almost_eq(karts_a[1].global_position.z, karts_a[2].global_position.z, 1e-5,
			"follower and solo twin remain identical when slipstream is disabled")

	# Compare against an independent race run on the limits or grey circuit with same seed.
	var race1 := Lab.build(self, Lab.bots(8, Lab.MEDIUM), 7, Lab.ITEMS)
	_races.append(race1)
	var race2 := Lab.build(self, Lab.bots(8, Lab.MEDIUM), 7, Lab.ITEMS)
	_races.append(race2)
	await wait_physics_frames(2)
	assert_false(race1.manager.slipstream_enabled)
	race1.manager.start_race(1)
	race2.manager.start_race(1)
	for _t: int in Simulation.ticks(12.0):
		race1.manager.step()
		race2.manager.step()
		for i: int in 8:
			assert_eq(race1.karts[i].state.slipstream_ticks, 0)
			assert_true(race1.karts[i].capture_state().equals(race2.karts[i].capture_state()))


func test_disabling_during_slipstream_clears_the_bonus_immediately() -> void:
	var lab := _straight_lab(true)
	await wait_physics_frames(2)
	var manager: RaceManager = lab["manager"]
	var karts: Array[Kart] = lab["karts"]
	var follower := karts[1]
	for _t: int in Simulation.ticks(2.0):
		manager.step()
	assert_gt(follower.levers().speed_factor, 1.0)
	manager.slipstream_enabled = false
	assert_eq(follower.state.slipstream_ticks, 0)
	assert_eq(follower.levers().speed_factor, 1.0)
	manager.step()
	assert_eq(follower.state.slipstream_ticks, 0)


func test_visual_streaks_and_audio_follow_active_slipstream_in_split_screen() -> void:
	TuningStore.save_slipstream(true, TEST_RACE_SETTINGS)
	var session: Node3D = SESSION.instantiate()
	var drivers: Array[InputSource] = [Driver.new(), Driver.new()]
	session.set("player_sources", drivers)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("touch_enabled", false)
	session.set("level", 1)
	session.set("laps", 1)
	add_child_autofree(session)
	await wait_physics_frames(2)

	var race_manager: RaceManager = session.get("race_manager")
	var audio: RaceAudio = session.get("audio")
	assert_true(race_manager.slipstream_enabled, "saved setting enabled slipstream")
	race_manager.stop()
	race_manager.phase = RaceManager.Phase.RACING
	race_manager.tick = race_manager.go_tick + 1
	for index: int in race_manager.slots.size():
		if race_manager.slots[index].kind == PlayerSlot.Kind.BOT:
			race_manager.slots[index].input_source = Driver.new()
			race_manager._place(index, race_manager.track.path.frame_at(200.0 + 5.0 * index))

	var indices: Array[int] = []
	indices.assign(session.get("player_indices"))
	var karts: Array[Kart] = []
	karts.assign(session.get("karts"))
	var lead_kart := karts[indices[0]]
	var draft_kart := karts[indices[1]]

	# Start before the line on an empty straight, updating the referee's position
	# along with each kart's pose.
	for player: int in indices.size():
		var index := indices[player]
		var frame := race_manager.track.path.frame_at(19.0 - 10.0 * player)
		race_manager._place(index, frame)
		var state := karts[index].capture_state()
		state.velocity = -frame.basis.z * 24.0
		state.grounded = true
		karts[index].restore_state(state)
	(drivers[0] as Driver).input.throttle = 1.0
	(drivers[1] as Driver).input.throttle = 1.0

	for _t: int in Slipstream.FULL_TICKS + 2:
		race_manager.step()
	# Let the kart meshes update without advancing the simulation.
	await wait_physics_frames(2)
	race_manager.running = true
	audio.update(Simulation.DT)

	var lead_visual := _find_visual(lead_kart)
	var draft_visual := _find_visual(draft_kart)
	assert_not_null(lead_visual)
	assert_not_null(draft_visual)
	assert_gt(draft_kart.state.slipstream_ticks, Slipstream.BUILDUP_TICKS)
	assert_eq(lead_kart.state.slipstream_ticks, 0)
	assert_true(draft_visual.is_showing_slipstream(), "air streaks shown on drafting kart")
	assert_false(lead_visual.is_showing_slipstream(), "no air streaks on non-drafting leader")
	assert_true(audio.slipstreams[1].playing, "light wind sound plays for drafting local player")
	assert_false(audio.slipstreams[0].playing, "wind sound stays off when not drafting")
	race_manager.running = false
	audio.update(Simulation.DT)
	assert_false(audio.slipstreams[1].playing, "wind loop stops when race is paused or stopped")

	# Invisibility hides the slipstream streaks along with the rest of the kart.
	draft_kart.add_effect(RunningEffect.create(RunningEffect.Kind.LASTING, FANTOME.ulti,
			FANTOME.ulti.effects[0], 60, indices[1]))
	await wait_process_frames(2)
	var streak_node := draft_visual.get_node("Sillage1") as MeshInstance3D
	assert_eq(streak_node.layers, 0, "InvisibilityView hides slipstream streaks on cloaked kart")


func test_heard_race_with_slipstream_is_identical_to_unheard() -> void:
	var quiet := Lab.build(self, Lab.bots(8, Lab.MEDIUM), 9, Lab.ITEMS)
	_races.append(quiet)
	var heard := Lab.build(self, Lab.bots(8, Lab.MEDIUM), 9, Lab.ITEMS)
	_races.append(heard)
	await wait_physics_frames(2)
	quiet.manager.slipstream_enabled = true
	heard.manager.slipstream_enabled = true
	quiet.manager.start_race(1)
	heard.manager.start_race(1)
	heard.manager.running = true
	var audio := RaceAudio.new()
	audio.set_process(false)
	heard.world.add_child(audio)
	audio.race_manager = heard.manager
	audio.set_players([0, 3])
	for _t: int in Simulation.ticks(20.0):
		quiet.manager.step()
		heard.manager.step()
		audio.update(Simulation.DT)
		for i: int in 8:
			assert_true(quiet.karts[i].capture_state().equals(heard.karts[i].capture_state()),
					"listening to slipstream changes nothing in the simulation")


func test_menu_toggles_slipstream_defaults_off_and_persists_across_sessions() -> void:
	var first := _menu_session()
	var menu: RaceMenu = first.get("menu")
	var manager: RaceManager = first.get("race_manager")
	assert_false(menu.slipstream, "slipstream off by default in menu")
	assert_false(manager.slipstream_enabled, "slipstream off by default in manager")
	assert_eq(menu._slipstream_button.text, "Aspiration : non")

	# Toggle with keyboard A then via button method.
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_A
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)
	assert_true(menu.slipstream, "KEY_A enables slipstream")
	assert_true(manager.slipstream_enabled)
	assert_eq(menu._slipstream_button.text, "Aspiration : oui")
	assert_string_contains(menu._option_hint.text, "Aspiration activée")

	var second := _menu_session()
	var second_menu: RaceMenu = second.get("menu")
	var second_manager: RaceManager = second.get("race_manager")
	assert_true(second_menu.slipstream, "reloaded session remembers slipstream on")
	assert_true(second_manager.slipstream_enabled)
	assert_eq(second_menu._slipstream_button.text, "Aspiration : oui")
	second_menu.switch_slipstream()
	assert_false(second_menu.slipstream)
	assert_false(second_manager.slipstream_enabled)
	assert_eq(second_menu._slipstream_button.text, "Aspiration : non")


func test_rewind_restores_slipstream_ticks() -> void:
	var d0 := Driver.new()
	var d1 := Driver.new()
	var s0 := PlayerSlot.local_human(0, 1, d0)
	var s1 := PlayerSlot.local_human(1, 2, d1)
	s1.character = REMBOBINEUR
	var race := Lab.build(self, [s0, s1], 21, ItemRules.new())
	_races.append(race)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.slipstream_enabled = true
	manager.start_race(1)
	manager.tick = manager.go_tick
	manager.phase = RaceManager.Phase.RACING

	for pair: Array in [[1, 40.0], [0, 26.0]]:
		var idx: int = pair[0]
		var dist: float = pair[1]
		var f := race.track.path.frame_at(dist)
		var k := race.karts[idx]
		k.place(f.translated_local(Vector3(0.0, k.rest_height(), 0.0)))
		var st := k.capture_state()
		st.grounded = true
		k.restore_state(st)
		manager._positions[idx] = st.transform.origin
		manager._track_distances[idx] = dist
		manager._track_routes[idx] = 0

	# RewindHistory + Rembobineur flow: slipstream_ticks from DELAY ticks ago is restored.
	var history := RewindHistory.new()
	race.karts[0].state.slipstream_ticks = 47
	history.remember(manager, 0)
	var snapshot := history.at(manager.tick)
	assert_not_null(snapshot)
	assert_eq(snapshot.state.slipstream_ticks, 47, "RewindHistory captures slipstream_ticks")
	race.karts[0].state.slipstream_ticks = 5
	manager.rewind_kart(0, snapshot)
	assert_eq(race.karts[0].state.slipstream_ticks, 47, "rewind_kart restores slipstream_ticks")

	# Full RaceAbilities Rembobineur test: record leader at 40 m with active slipstream,
	# move ahead cleanly to 80 m so the old spot is clear and slipstream fades,
	# then trigger Rembobinage DELAY ticks later from kart 1 behind.
	_put_slipstream_kart(race, 1, 14.0)
	manager.progress.gates_passed[0] = 2
	manager.progress.gates_passed[1] = 1
	race.karts[0].state.slipstream_ticks = 50
	manager.step()
	_put_slipstream_kart(race, 0, 80.0)
	race.karts[0].state.slipstream_ticks = 0
	for _t: int in RewindHistory.DELAY - 1:
		manager.step()
	assert_eq(race.karts[0].state.slipstream_ticks, 0, "slipstream is zero before rewind")
	manager.abilities.gauges[1] = 1.0
	d1.input.use_ability = true
	manager.step()
	d1.input.use_ability = false
	assert_eq(race.karts[0].state.slipstream_ticks, 50 - Slipstream.DECAY_STEP,
			"Rembobineur ulti restores leader's saved slipstream_ticks from 3 s earlier")


func _put_slipstream_kart(race: Lab.Race, idx: int, dist: float) -> void:
	var f := race.track.path.frame_at(dist)
	var k := race.karts[idx]
	var st := k.capture_state()
	st.transform = f.translated_local(Vector3(0.0, k.rest_height(), 0.0))
	st.velocity = Vector3.ZERO
	st.grounded = true
	k.restore_state(st)
	race.manager._positions[idx] = st.transform.origin
	race.manager._track_distances[idx] = dist
	race.manager._track_routes[idx] = 0


func test_same_seed_and_replay_bot_race_with_slipstream_are_bit_identical() -> void:
	var first := await _record_bot_race(14, Lab.ITEMS)
	assert_gt(int(first["max_slipstream"]), Slipstream.BUILDUP_TICKS,
			"bots naturally reach active slipstream in a race without chasing it")
	var again := await _record_bot_race(14, Lab.ITEMS)
	assert_eq(again["times"], first["times"], "same seed gives same finish times")
	assert_eq(again["states"], first["states"], "same seed gives identical kart states per tick")

	var replayed := await _record_bot_race(14, Lab.ITEMS, first)
	assert_eq(replayed["times"], first["times"], "replay gives same finish times")
	assert_eq(replayed["states"], first["states"], "replay with slipstream matches tick for tick")


func test_twelve_kart_slipstream_stays_well_under_tick_budget() -> void:
	var race := Lab.build(self, Lab.bots(12, Lab.MEDIUM), 4, Lab.ITEMS)
	_races.append(race)
	race.manager.slipstream_enabled = true
	await wait_physics_frames(2)
	var manager := race.manager
	manager.start_race()
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()
	var started := Time.get_ticks_usec()
	for _t: int in 900:
		manager.step()
	var ms_per_tick := (Time.get_ticks_usec() - started) / 1000.0 / 900.0
	gut.p("Aspiration activée, 12 karts sur circuit gris : %.3f ms par tick" % ms_per_tick)
	assert_lt(ms_per_tick, 6.0, "12 karts with slipstream remain far under a 16.7 ms tick")


func _record_bot_race(race_seed: int, rules: ItemRules, replay: Dictionary = {}) -> Dictionary:
	var count := 8
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		if replay.is_empty():
			slots.append(PlayerSlot.bot(i, Lab.MEDIUM))
		else:
			var frames: Array[KartInput] = []
			frames.assign(replay["inputs"][i])
			var slot := PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames))
			slot.deck = replay["decks"][i]
			slots.append(slot)
	var race := Lab.build(self, slots, race_seed, rules)
	_races.append(race)
	var manager := race.manager
	manager.slipstream_enabled = true
	if rules != null and replay.is_empty():
		manager.bot_decks = rules.decks
	await wait_physics_frames(2)
	manager.start_race(1)
	var decks: Array = []
	for slot: PlayerSlot in manager.slots:
		decks.append(slot.deck)
	var states: Array = []
	var inputs: Array = []
	for i: int in count:
		inputs.append([])
	var max_slipstream := 0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(90.0):
		manager.step()
		var tick_states: Array = []
		for i: int in count:
			var kart := race.karts[i]
			max_slipstream = maxi(max_slipstream, kart.state.slipstream_ticks)
			tick_states.append(kart.capture_state().to_array())
			(inputs[i] as Array).append(manager.get_input(i).copy())
		states.append(tick_states)
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "bot race with slipstream finishes cleanly")
	var times := manager.progress.finish_times.duplicate()
	race.dispose()
	_races.erase(race)
	await wait_physics_frames(2)
	return {
		"states": states,
		"inputs": inputs,
		"times": times,
		"decks": decks,
		"max_slipstream": max_slipstream,
	}


func _menu_session() -> Node3D:
	var session: Node3D = SESSION.instantiate()
	var autopilot := AutopilotSource.new()
	session.set("player_source", autopilot)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("touch_enabled", false)
	session.set("level", -1)
	add_child_autofree(session)
	autopilot.kart = session.get("kart")
	autopilot.path = (session.get("track") as Track).path
	return session


func _find_visual(kart: Kart) -> KartVisual:
	for child: Node in kart.get_children():
		if child is KartVisual:
			return child as KartVisual
	return null

## Whatever the kart types, the slowest one drafting can overtake the fastest:
## its top speed in full slipstream beats the fastest kart's top speed.
func test_the_slowest_kart_in_full_slipstream_outruns_the_fastest() -> void:
	var types: Array[KartStats] = [
		preload("res://kart/stats/equilibre.tres"),
		preload("res://kart/stats/vitesse.tres"),
		preload("res://kart/stats/acceleration.tres"),
		preload("res://kart/stats/maniabilite.tres"),
	]
	var levers := KartLevers.new()
	Slipstream.apply_levers(Slipstream.FULL_TICKS, levers)
	var slowest := INF
	var fastest := 0.0
	for stats: KartStats in types:
		slowest = minf(slowest, stats.max_speed)
		fastest = maxf(fastest, stats.max_speed)
	assert_gt(slowest * levers.speed_factor, fastest,
			"drafting lets the slowest kart type catch the fastest one")

## Pulling out at the last moment keeps the wake: full strength for the hold
## time, then a fade, so the follower can use it to pass.
func test_the_wake_stays_at_full_strength_for_a_moment_after_leaving_the_zone() -> void:
	var held := Slipstream.MAX_TICKS
	for _t: int in Slipstream.HOLD_TICKS:
		held = maxi(0, held - Slipstream.DECAY_STEP)
	assert_eq(Slipstream.intensity(held), 1.0, "still full strength after the hold time")
	for _t: int in Slipstream.FULL_TICKS - Slipstream.BUILDUP_TICKS:
		held = maxi(0, held - Slipstream.DECAY_STEP)
	assert_eq(Slipstream.intensity(held), 0.0, "gone once the fade has run")
