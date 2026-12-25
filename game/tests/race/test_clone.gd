extends GutTest
## Integration and unit checks for the Clone ulti (Sosie): gauge, lifetime, pace,
## aimed-shot detouring, hit absorption for the launcher, item box pickup and
## launches, unchanged standings/gates/finishes, bot deception, same-seed and
## replay determinism, and 12-kart performance budget.

const Lab := preload("res://tests/support/race_lab.gd")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const SOSIE: CharacterDef = preload("res://abilities/personnages/sosie.tres")
const CLONE_ULTI: PowerDef = preload("res://abilities/ultis/clone.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const HOT_POTATO: ItemDef = preload("res://items/objets/patate_chaude.tres")
const SEEKER: ItemDef = preload("res://items/objets/chercheur.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const LOOPING: TrackDef = preload("res://tracks/essai_looping.tres")
const CLONE_DURATION_TICKS: int = 480


class AbilityDriver extends AutopilotSource:
	var fire_ability: bool = false
	var fire_item: bool = false
	var park: bool = false

	func poll(tick: int) -> KartInput:
		var input := KartInput.create(0.0, 1.0, 0.0, false) if park else super.poll(tick)
		if fire_ability:
			input.use_ability = true
			fire_ability = false
		if fire_item:
			input.use_item = true
			fire_item = false
		return input


func _setup_driver(kart: Kart, track: Track, park: bool = false) -> AbilityDriver:
	var driver := AbilityDriver.new()
	driver.kart = kart
	driver.path = track.path
	driver.park = park
	return driver


func _start_past_countdown(race: Lab.Race) -> void:
	var manager := race.manager
	manager.start_race()
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()


func test_gauge_fills_and_triggers_clone_with_closeup_telltales() -> void:
	var slot0 := PlayerSlot.local_human(0, 1, InputSource.new())
	slot0.character = SOSIE
	var slot1 := PlayerSlot.bot(1, Lab.MEDIUM)
	slot1.character = FONCEUR
	var race := Lab.build(self, [slot0, slot1], 11, Lab.ITEMS)
	var kart_visual := KartVisual.new()
	race.karts[0].add_child(kart_visual)
	var view := ClonesView.new()
	view.race_manager = race.manager
	race.world.add_child(view)
	await wait_physics_frames(2)

	var driver := _setup_driver(race.karts[0], race.track)
	slot0.input_source = driver
	var manager := race.manager
	manager.start_race()
	assert_eq(manager.abilities.gauges[0], 0.0, "gauge starts empty")
	while manager.phase == RaceManager.Phase.COUNTDOWN:
		manager.step()
	for _i: int in 120:
		manager.step()
	assert_gt(manager.abilities.gauges[0], 0.0, "gauge fills during driving")

	manager.abilities.gauges[0] = 1.0
	assert_same(manager.abilities.usable_ulti(0), CLONE_ULTI)
	driver.fire_ability = true
	manager.step()

	assert_lt(manager.abilities.gauges[0], 0.01, "trigger empties gauge")
	assert_eq(manager.powers.clones.size(), 1, "clone spawned")
	var clone := manager.powers.active_clone(0)
	assert_not_null(clone)
	assert_true(manager.powers.decoys.has(clone), "clone registered as a decoy copy too")
	assert_not_null(CloneEffect.on_kart(race.karts[0]), "launcher carries CloneEffect lasting state")

	await wait_physics_frames(2)
	assert_true(view._models.has(clone), "ClonesView draws the active Clone")
	var clone_root: Node3D = view._models[clone]["root"]
	var source_body := kart_visual.get_child(0).get_child(0) as MeshInstance3D
	var copied_body := clone_root.get_child(0).get_child(0) as MeshInstance3D
	assert_same(copied_body.mesh, source_body.mesh, "Clone reuses the launcher's chassis mesh")
	assert_same(copied_body.material_override, source_body.material_override)

	race.dispose()


func test_clone_persists_past_eight_seconds_survives_kart_bump_and_ends_on_hit_recast_or_finish() -> void:
	var slot0 := PlayerSlot.local_human(0, 1, InputSource.new())
	slot0.character = SOSIE
	var slot1 := PlayerSlot.bot(1, Lab.MEDIUM)
	var race := Lab.build(self, [slot0, slot1], 17, Lab.ITEMS)
	await wait_physics_frames(2)

	var driver := _setup_driver(race.karts[0], race.track)
	slot0.input_source = driver
	_start_past_countdown(race)
	var manager := race.manager

	manager.abilities.gauges[0] = 1.0
	driver.fire_ability = true
	manager.step()
	var clone := manager.powers.active_clone(0)
	assert_not_null(clone)
	var spawn_origin := clone.frame.origin
	var destroyed_events: Array[Vector2i] = []
	manager.powers.clone_destroyed.connect(func(owner: int, by_slot: int) -> void:
		destroyed_events.append(Vector2i(owner, by_slot)))

	# Wait well past 8 s (600 ticks = 10 s): Clone remains active and gauge keeps filling.
	for _t: int in CLONE_DURATION_TICKS + 120:
		manager.step()
	assert_eq(manager.powers.clones.size(), 1, "clone stays on track past 8 s")
	assert_not_null(CloneEffect.on_kart(race.karts[0]))
	assert_gt(clone.frame.origin.distance_to(spawn_origin), 40.0, "clone drove steadily down track")
	assert_gt(clone.frame.basis.y.dot(Vector3.UP), 0.9, "Clone stays upright on the grey circuit")
	assert_gt(clone.frame.basis.determinant(), 0.0, "Clone drives with a right-handed basis")
	assert_gt(manager.abilities.gauges[0], 0.05, "launcher gauge still refills while Clone is active")

	# Simple kart collision (overlapping a kart) never destroys the Clone or pushes either.
	var rival_state := race.karts[1].capture_state()
	rival_state.transform = clone.frame
	race.karts[1].restore_state(rival_state)
	var clone_before_bump := clone.frame.origin
	manager.step()
	assert_same(manager.powers.active_clone(0), clone, "simple kart overlap does not destroy Clone")
	assert_gt(clone.frame.origin.distance_to(clone_before_bump), 0.05, "Clone keeps driving without collision stop")

	# Relaunching the ulti replaces the active Clone cleanly.
	manager.abilities.gauges[0] = 1.0
	driver.fire_ability = true
	manager.step()
	var second_clone := manager.powers.active_clone(0)
	assert_not_null(second_clone)
	assert_ne(second_clone, clone, "recasting spawns a fresh Clone")
	assert_eq(manager.powers.clones.size(), 1, "only one active Clone per owner")
	assert_eq(destroyed_events, [Vector2i(0, -1)] as Array[Vector2i])

	# Early destruction by attack/item clears the Clone.
	for _t: int in 30:
		manager.step()
	manager.powers.destroy_clone(second_clone, 1)
	assert_true(manager.powers.clones.is_empty(), "early destruction removes clone immediately")
	assert_null(CloneEffect.on_kart(race.karts[0]), "launcher effect clears on early destruction")
	assert_eq(destroyed_events, [Vector2i(0, -1), Vector2i(0, 1)] as Array[Vector2i])

	# Finishing the race destroys any remaining active Clone.
	manager.abilities.gauges[0] = 1.0
	driver.fire_ability = true
	manager.step()
	assert_eq(manager.powers.clones.size(), 1)
	manager.powers.kart_finished(0)
	assert_true(manager.powers.clones.is_empty(), "finishing the race destroys owner's Clone")
	assert_null(CloneEffect.on_kart(race.karts[0]))

	race.dispose()


func _place_on_straight(race: Lab.Race, index: int, along: float, across: float = 0.0,
		speed: float = 0.0) -> void:
	var kart := race.karts[index]
	var frame := race.track.path.frame_at(along)
	var pose := frame.translated_local(Vector3(across, kart.rest_height(), 0.0))
	var state := kart.capture_state()
	state.transform = pose
	state.velocity = -frame.basis.z * speed
	state.grounded = true
	kart.restore_state(state)
	race.manager._positions[index] = pose.origin
	race.manager._track_distances[index] = along


func test_aimed_shots_and_seeker_detour_onto_clone_instead_of_launcher() -> void:
	var slot0 := PlayerSlot.local_human(0, 1, InputSource.new())
	slot0.character = SOSIE
	var slot1 := PlayerSlot.local_human(1, 2, InputSource.new())
	slot1.character = FONCEUR
	var race := Lab.build(self, [slot0, slot1], 23, Lab.ITEMS)
	await wait_physics_frames(2)

	_start_past_countdown(race)
	var manager := race.manager
	var powers := manager.powers
	_place_on_straight(race, 0, 215.0)
	_place_on_straight(race, 1, 205.0)
	manager.progress.places[0] = 1
	manager.progress.places[1] = 2
	manager.progress.standings = PackedInt32Array([0, 1])

	var potato_effect := HOT_POTATO.effects[0] as MarkedShotEffect
	assert_eq(potato_effect.aimed_kart(powers, 1), 0, "Slot 1 lines up behind Slot 0")
	powers.fire(0, CLONE_ULTI)
	var clone := powers.active_clone(0)
	assert_not_null(clone)
	assert_same(powers.aimed_decoy(1, potato_effect.reach, 1.0, MarkedShotEffect.AIM_DOT, 0), clone)
	var destroyed_events: Array[Vector2i] = []
	powers.clone_destroyed.connect(func(owner: int, by_slot: int) -> void:
		destroyed_events.append(Vector2i(owner, by_slot)))
	powers.fire(1, HOT_POTATO)
	assert_null(HotPotatoEffect.on_kart(race.karts[0]), "launcher kept its kart free of the mark")
	assert_true(powers.clones.is_empty(), "aimed shot immediately destroyed the Clone")
	assert_eq(destroyed_events, [Vector2i(0, 1)] as Array[Vector2i])

	# The double inherits the launcher’s pace, so start this evasive case rolling.
	_place_on_straight(race, 0, 215.0, -race.karts[0].stats.chassis_size.x - 0.65, 19.0)
	_place_on_straight(race, 1, 212.0)
	powers.fire(0, CLONE_ULTI)
	clone = powers.active_clone(0)
	assert_not_null(clone)
	assert_true(powers.can_fire(1, SEEKER))
	powers.fire(1, SEEKER)
	assert_eq(powers.hazards.size(), 1)
	if powers.hazards.is_empty():
		race.dispose()
		return
	assert_same(powers.hazards[0].target_decoy, clone, "seeker locked onto the Clone")
	assert_eq(powers.hazards[0].target_index, -1, "seeker gave up the real kart as its target")
	for _t: int in Simulation.ticks(SEEKER.hazard().lifetime):
		manager.tick += 1
		powers.update()
		if powers.hazards.is_empty():
			break
	assert_true(powers.hazards.is_empty(), "seeker lost the Clone when it dodged its path")
	assert_same(powers.active_clone(0), clone, "a Clone can dodge the seeker like a real kart")
	assert_false(race.karts[0].is_spinning(), "launcher spared by seeker detour")

	race.dispose()


func test_clone_takes_direct_hits_and_guards_one_strike_for_launcher() -> void:
	var slot0 := PlayerSlot.local_human(0, 1, InputSource.new())
	slot0.character = SOSIE
	var slot1 := PlayerSlot.bot(1, Lab.MEDIUM)
	var race := Lab.build(self, [slot0, slot1], 31, Lab.ITEMS)
	await wait_physics_frames(2)

	var driver := _setup_driver(race.karts[0], race.track)
	slot0.input_source = driver
	_start_past_countdown(race)
	var manager := race.manager

	# Part A: direct rolling projectile collides with Clone on the track.
	manager.abilities.gauges[0] = 1.0
	driver.fire_ability = true
	manager.step()
	var clone := manager.powers.active_clone(0)
	assert_not_null(clone)
	var clone_fwd := -clone.frame.basis.z
	var shot_origin := clone.frame.origin + clone_fwd * 4.0
	manager.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 1, shot_origin, -clone_fwd)
	for _t: int in 25:
		manager.step()
		if manager.powers.clones.is_empty():
			break
	assert_true(manager.powers.clones.is_empty(), "direct projectile destroys Clone")
	assert_false(race.karts[0].is_spinning(), "launcher untouched by projectile on Clone")

	# Part B: strike landing directly on launcher sacrifices Clone via CloneEffect.guard().
	manager.abilities.gauges[0] = 1.0
	driver.fire_ability = true
	manager.step()
	assert_eq(manager.powers.clones.size(), 1)
	var stopped: Array[Vector2i] = []
	manager.powers.strike_stopped.connect(func(v: int, by: int) -> void:
		stopped.append(Vector2i(v, by)))
	var first := manager.powers.strike(0, RacePowers.Strike.new(1, PROJECTILE, PROJECTILE.hazard()))
	assert_eq(first, RacePowers.Outcome.STOPPED, "Clone intercepts strike targeting launcher")
	assert_eq(stopped, [Vector2i(0, 1)] as Array[Vector2i])
	assert_false(race.karts[0].is_spinning(), "launcher spared")
	assert_true(manager.powers.clones.is_empty(), "guard consumes Clone")
	assert_null(CloneEffect.on_kart(race.karts[0]))

	# Part C: no free 8 s immunity once Clone is spent.
	var second := manager.powers.strike(0, RacePowers.Strike.new(1, PROJECTILE, PROJECTILE.hazard()))
	assert_eq(second, RacePowers.Outcome.LANDED, "subsequent strike hits normally after Clone sacrifice")
	assert_true(race.karts[0].is_spinning())

	race.dispose()


func test_clone_picks_up_box_and_launches_item_independently() -> void:
	var slot0 := PlayerSlot.local_human(0, 1, InputSource.new())
	slot0.character = SOSIE
	var slot1 := PlayerSlot.bot(1, Lab.MEDIUM)
	var race := Lab.build(self, [slot0, slot1], 45, Lab.ITEMS)
	await wait_physics_frames(2)

	var driver := _setup_driver(race.karts[0], race.track)
	slot0.input_source = driver
	_start_past_countdown(race)
	var manager := race.manager

	# Drive 2.5 s (~86 m along Circuit gris), then park launcher while Clone runs through row 0 (145 m).
	for _t: int in 150:
		manager.step()
	manager.abilities.gauges[0] = 1.0
	driver.fire_ability = true
	driver.park = true
	manager.step()

	var clone := manager.powers.active_clone(0)
	assert_not_null(clone)
	var saw_held := false
	for _t: int in CLONE_DURATION_TICKS:
		manager.step()
		if clone.held_item != null:
			saw_held = true
		if saw_held and clone.items_fired > 0:
			break
	assert_true(saw_held, "Clone collected an item box on its own")
	assert_gt(clone.items_fired, 0, "Clone launched the collected item")
	assert_null(manager.items.held[0], "launcher's held slot remained untouched")

	race.dispose()


func test_clone_exceeds_kart_top_speed_only_while_using_a_collected_turbo() -> void:
	var rules := Lab.ITEMS.duplicate() as ItemRules
	rules.items = [TURBO]
	rules.strong_chance = 0.0
	var seat := PlayerSlot.local_human(0, 1, InputSource.new())
	var race := Lab.build(self, [seat], 45, rules)
	await wait_physics_frames(2)
	_start_past_countdown(race)
	var manager := race.manager
	var kart := race.karts[0]
	manager.powers.fire(0, CLONE_ULTI)
	var clone := manager.powers.active_clone(0)
	assert_almost_eq(clone.speed, 0.0, 0.01, "no artificial launch speed from standstill")
	var normal_peak := 0.0
	var turbo_peak := 0.0
	var consumed := false
	var expired := false
	for _tick: int in Simulation.ticks(20.0):
		manager.step()
		if clone.boost_ticks > 0:
			consumed = true
			turbo_peak = maxf(turbo_peak, clone.speed)
		else:
			normal_peak = maxf(normal_peak, clone.speed)
			if consumed:
				expired = true
				break
	assert_true(expired, "the double picks up a turbo, fires it and returns to regular pace")
	assert_gt(normal_peak, 0.0)
	assert_lte(normal_peak, kart.stats.max_speed)
	assert_gt(turbo_peak, kart.stats.max_speed)
	assert_lte(turbo_peak, kart.stats.max_speed + kart.stats.boost_speed_bonus)
	assert_null(manager.items.held[0])
	race.dispose()


func _solo_lap_ticks(stats: KartStats, use_clone: bool, circuit: TrackDef) -> int:
	var seat := PlayerSlot.bot(0, Lab.MEDIUM)
	if use_clone:
		seat = PlayerSlot.local_human(0, 1, InputSource.new())
	var race := Lab.build(self, [seat], 101, null, circuit)
	race.karts[0].stats = stats
	await wait_physics_frames(2)
	_start_past_countdown(race)
	var manager := race.manager
	if use_clone:
		manager.powers.fire(0, CLONE_ULTI)
	var clone := manager.powers.active_clone(0)
	var length := race.track.path.total_length
	var previous := clone.along if use_clone else manager.track_distance(0)
	var distance := 0.0
	var ticks := 0
	var timeout := Simulation.ticks(45.0)
	while distance < length and ticks < timeout:
		manager.step()
		var along := clone.along if use_clone else manager.track_distance(0)
		distance += wrapf(along - previous, -length * 0.5, length * 0.5)
		previous = along
		ticks += 1
	race.dispose()
	assert_lt(ticks, timeout, "completed a full lap")
	return ticks


func test_clone_laps_at_medium_bot_pace_or_slightly_slower() -> void:
	for circuit: TrackDef in [Lab.CIRCUIT, LOOPING]:
		for stats: KartStats in RaceSession.KART_TYPES:
			var bot_ticks := await _solo_lap_ticks(stats, false, circuit)
			var clone_ticks := await _solo_lap_ticks(stats, true, circuit)
			gut.p("%s / %s: bot %.2f s, clone %.2f s" % [circuit.display_name,
				stats.resource_path.get_file(), bot_ticks * Simulation.DT, clone_ticks * Simulation.DT])
			assert_gte(clone_ticks, bot_ticks)
			assert_lt(float(clone_ticks), bot_ticks * 1.15, "clone stays close to the pace of a medium bot")


func test_clone_launches_offensive_projectile_at_rival_never_owner() -> void:
	var slot0 := PlayerSlot.local_human(0, 1, InputSource.new())
	slot0.character = SOSIE
	var slot1 := PlayerSlot.bot(1, Lab.MEDIUM)
	var race := Lab.build(self, [slot0, slot1], 49, Lab.ITEMS)
	await wait_physics_frames(2)

	var driver := _setup_driver(race.karts[0], race.track)
	slot0.input_source = driver
	_start_past_countdown(race)
	var manager := race.manager

	# Hold launcher slightly while Clone starts right behind Slot 1 and holds a Projectile.
	for _t: int in 30:
		manager.step()
	manager.abilities.gauges[0] = 1.0
	driver.fire_ability = true
	driver.park = true
	manager.step()

	var clone := manager.powers.active_clone(0)
	assert_not_null(clone)
	clone.take_item(PROJECTILE, manager.tick, 0.0)
	var hazards_before := manager.powers.hazards.size()
	var saw_hazard := false
	for _t: int in 180:
		manager.step()
		if manager.powers.hazards.size() > hazards_before:
			saw_hazard = true
		if clone.items_fired > 0:
			break
	assert_gt(clone.items_fired, 0, "Clone launched projectile")
	assert_true(saw_hazard, "projectile spawned in world")
	assert_false(race.karts[0].is_spinning(), "Clone never turns its shot against its own launcher")

	race.dispose()


func test_clone_launches_seeker_from_its_own_position() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, InputSource.new()),
			PlayerSlot.local_human(1, 2, InputSource.new())]
	slots[0].character = SOSIE
	var race := Lab.build(self, slots, 49, Lab.ITEMS)
	await wait_physics_frames(2)
	_start_past_countdown(race)
	var manager := race.manager
	var powers := manager.powers
	_place_on_straight(race, 0, 205.0, -race.karts[0].stats.chassis_size.x - 0.65)
	_place_on_straight(race, 1, 220.0)
	powers.fire(0, CLONE_ULTI)
	var clone := powers.active_clone(0)
	_place_on_straight(race, 0, 100.0)
	clone.take_item(SEEKER, manager.tick, 0.0)
	clone.effect.step_items(powers, clone)
	assert_eq(powers.hazards.size(), 1, "the launcher is too far away to fire this Seeker")
	if not powers.hazards.is_empty():
		var shot := powers.hazards[0]
		assert_eq(shot.target_index, 1)
		assert_between(shot.along - clone.along, 0.0, 3.0, "shot starts just in front of the Clone")
		shot.owner_safe_until = manager.tick
		assert_true(powers.passes(0, shot), "the launcher stays safe after the normal grace period")
		assert_false(powers.passes(1, shot))
	race.dispose()


func test_clone_does_not_alter_standings_gates_or_finishes() -> void:
	var slot0 := PlayerSlot.local_human(0, 1, InputSource.new())
	slot0.character = SOSIE
	var slot1 := PlayerSlot.bot(1, Lab.MEDIUM)
	var race := Lab.build(self, [slot0, slot1], 55, Lab.ITEMS)
	await wait_physics_frames(2)

	var parked := _setup_driver(race.karts[0], race.track, true)
	slot0.input_source = parked
	_start_past_countdown(race)
	var manager := race.manager

	manager.abilities.gauges[0] = 1.0
	parked.fire_ability = true
	manager.step()
	var clone := manager.powers.active_clone(0)
	assert_not_null(clone)

	for _t: int in CLONE_DURATION_TICKS:
		manager.step()

	assert_eq(manager.kart_count(), 2, "kart count excludes Clones")
	assert_eq(manager.progress.standings.size(), 2, "standings size matches slots")
	assert_eq(manager.progress.places.size(), 2, "places size matches slots")
	assert_eq(manager.progress.gates_passed[0], 0, "Clone passing gates never advances launcher's gates")
	assert_false(manager.progress.has_finished(0), "Clone never marks launcher finished")

	race.dispose()


func test_bots_are_fooled_like_decoy_and_sosie_bot_uses_clone() -> void:
	var slots: Array[PlayerSlot] = [
		PlayerSlot.bot(0, Lab.MEDIUM),
		PlayerSlot.bot(1, Lab.EASY),
		PlayerSlot.bot(2, Lab.MEDIUM),
		PlayerSlot.bot(3, Lab.HARD),
	]
	slots[0].character = SOSIE
	var race := Lab.build(self, slots, 77, Lab.ITEMS)
	await wait_physics_frames(2)

	_start_past_countdown(race)
	var manager := race.manager
	manager.abilities.gauges[0] = 1.0

	var clone_seen := false
	for _t: int in 900:
		manager.step()
		if not manager.powers.clones.is_empty():
			clone_seen = true
			break
	assert_true(clone_seen, "bot Sosie triggers its Clone ulti automatically during a race")

	# Measure belief rates across fake Clone copies per bot skill (Easy 85%, Medium 50%, Hard 15%).
	var bots: Array[BotInputSource] = [
		slots[1].input_source as BotInputSource,
		slots[2].input_source as BotInputSource,
		slots[3].input_source as BotInputSource,
	]
	var counts := [0, 0, 0]
	for sample_id: int in 400:
		var fake := RacePowers.Clone.new()
		fake.id = sample_id + 100
		fake.owner = 0
		fake.end_tick = manager.tick + CLONE_DURATION_TICKS
		for b: int in 3:
			if bots[b]._believes_decoy(fake):
				counts[b] += 1
	assert_gt(counts[0], counts[1], "Easy bots are fooled by Clones more often than Medium")
	assert_gt(counts[1], counts[2], "Medium bots are fooled more often than Hard")
	assert_between(counts[0], 300, 380, "Easy ~85%")
	assert_between(counts[1], 160, 240, "Medium ~50%")
	assert_between(counts[2], 30, 95, "Hard ~15%")

	race.dispose()


func _snapshot_race(race_seed: int, replay_frames: Array = [], replay_decks: Array = [],
		replay_chars: Array = []) -> Dictionary:
	var slot0 := PlayerSlot.local_human(0, 1, InputSource.new())
	slot0.character = SOSIE
	var slot1 := PlayerSlot.bot(1, Lab.MEDIUM)
	slot1.character = FONCEUR
	var slot2 := PlayerSlot.bot(2, Lab.MEDIUM)
	slot2.character = SOSIE
	var slot3 := PlayerSlot.bot(3, Lab.MEDIUM)
	var slots: Array[PlayerSlot] = [slot0, slot1, slot2, slot3]
	if not replay_frames.is_empty():
		for s: int in slots.size():
			var frames: Array[KartInput] = []
			frames.assign(replay_frames[s])
			slots[s] = PlayerSlot.local_human(s, s + 1, ReplayInputSource.new(frames))
			slots[s].character = replay_chars[s] as CharacterDef
			slots[s].deck = replay_decks[s] as ItemDeck

	var race := Lab.build(self, slots, race_seed, Lab.ITEMS)
	await wait_physics_frames(2)

	var recorded: Array = []
	for _s: int in slots.size():
		var arr: Array[KartInput] = []
		recorded.append(arr)
	var driver0: AbilityDriver = null
	if replay_frames.is_empty():
		driver0 = _setup_driver(race.karts[0], race.track)
		slot0.input_source = driver0

	race.manager.start_race()
	var mid_clone_pos := Vector3.INF
	var mid_clone_items := -1
	var clone_trace: Array[Vector3] = []
	for tick: int in 760:
		if race.manager.phase == RaceManager.Phase.RACING and tick == 200:
			race.manager.abilities.gauges[0] = 1.0
			if driver0 != null:
				driver0.fire_ability = true
		race.manager.step()
		for s: int in slots.size():
			(recorded[s] as Array[KartInput]).append(race.manager.get_input(s).copy())
		if tick >= 250 and tick <= 550 and tick % 60 == 10:
			var clone := race.manager.powers.active_clone(0)
			clone_trace.append(clone.frame.origin if clone != null else Vector3.INF)
			if tick == 250 and clone != null:
				mid_clone_pos = clone.frame.origin
				mid_clone_items = clone.items_fired

	var decks: Array = []
	var chars: Array = []
	for s: int in slots.size():
		decks.append(slots[s].deck)
		chars.append(slots[s].character)
	var transforms: Array[Transform3D] = []
	for k: Kart in race.karts:
		transforms.append(k.state.transform)
	var result := {
		"recorded": recorded,
		"decks": decks,
		"chars": chars,
		"transforms": transforms,
		"distances": race.manager.progress.race_distances.duplicate(),
		"gates": race.manager.progress.gates_passed.duplicate(),
		"standings": race.manager.progress.standings.duplicate(),
		"mid_clone_pos": mid_clone_pos,
		"mid_clone_items": mid_clone_items,
		"clone_trace": clone_trace,
	}
	race.dispose()
	await wait_physics_frames(2)
	return result


func test_same_seed_gives_identical_race_and_replay_with_clone() -> void:
	var first: Dictionary = await _snapshot_race(777)
	var second: Dictionary = await _snapshot_race(777)
	var replay: Dictionary = await _snapshot_race(777, first["recorded"] as Array,
			first["decks"] as Array, first["chars"] as Array)

	assert_ne(first["mid_clone_pos"], Vector3.INF, "Clone was active during the recorded race")
	assert_eq(second["transforms"], first["transforms"], "same seed -> identical final kart transforms")
	assert_eq(second["distances"], first["distances"], "same seed -> identical race distances")
	assert_eq(second["gates"], first["gates"], "same seed -> identical gates passed")
	assert_eq(second["standings"], first["standings"], "same seed -> identical standings")
	assert_eq(second["mid_clone_pos"], first["mid_clone_pos"], "same seed -> identical mid-race Clone position")
	assert_eq(second["mid_clone_items"], first["mid_clone_items"])
	assert_eq(second["clone_trace"], first["clone_trace"])

	assert_eq(replay["transforms"], first["transforms"], "replay -> identical final kart transforms")
	assert_eq(replay["distances"], first["distances"], "replay -> identical race distances")
	assert_eq(replay["gates"], first["gates"], "replay -> identical gates passed")
	assert_eq(replay["standings"], first["standings"], "replay -> identical standings")
	assert_eq(replay["mid_clone_pos"], first["mid_clone_pos"], "replay -> identical mid-race Clone position")
	assert_eq(replay["mid_clone_items"], first["mid_clone_items"])
	assert_eq(replay["clone_trace"], first["clone_trace"])


func test_twelve_karts_with_clones_stay_well_below_tick_budget() -> void:
	var slots := Lab.bots(12, Lab.MEDIUM)
	for i: int in 4:
		slots[i].character = SOSIE
	var race := Lab.build(self, slots, 12, Lab.ITEMS, Lab.CIRCUIT)
	await wait_physics_frames(2)

	_start_past_countdown(race)
	var manager := race.manager
	for i: int in 4:
		manager.abilities.gauges[i] = 1.0

	var clone_ticks := 0
	var started := Time.get_ticks_usec()
	for _t: int in CLONE_DURATION_TICKS:
		manager.step()
		if not manager.powers.clones.is_empty():
			clone_ticks += 1
	var ms_per_tick := (Time.get_ticks_usec() - started) / 1000.0 / float(CLONE_DURATION_TICKS)
	gut.p("Course 12 karts avec Clones actifs : %.3f ms par tick (%d ticks avec clone)"
			% [ms_per_tick, clone_ticks])
	assert_gt(clone_ticks, 100, "Clones actually ran during the measurement")
	assert_lt(ms_per_tick, 6.0, "12 karts with Clones must stay far below 16.7 ms/tick")

	race.dispose()


func test_clone_trajectory_stability_over_full_race() -> void:
	var slots := Lab.bots(8, Lab.MEDIUM)
	var race := Lab.build(self, slots, 101, null, Lab.CIRCUIT)
	await wait_physics_frames(2)
	_start_past_countdown(race)
	var manager := race.manager
	manager.powers.fire(0, CLONE_ULTI)
	var clone := manager.powers.active_clone(0)
	assert_not_null(clone)
	var sign_changes := 0
	var prev_lat_vel := 0.0
	var heading_flips := 0
	var prev_heading_err := 0.0
	var prev_offset := clone.offset
	var ticks := 0
	while manager.phase != RaceManager.Phase.FINISHED and ticks < 4500:
		manager.step()
		if manager.powers.active_clone(0) == null:
			break
		ticks += 1
		var lat_vel := (clone.offset - prev_offset) * Simulation.TICK_RATE
		prev_offset = clone.offset
		if absf(lat_vel) > 0.25:
			if prev_lat_vel != 0.0 and signf(lat_vel) != signf(prev_lat_vel):
				sign_changes += 1
			prev_lat_vel = lat_vel
		var road_frame := race.track.path.frame_at(clone.along, clone.route)
		var clone_fwd := -clone.frame.basis.z
		var road_fwd := -road_frame.basis.z
		var heading_err := clone_fwd.signed_angle_to(road_fwd, road_frame.basis.y)
		if prev_heading_err != 0.0 and signf(heading_err) != signf(prev_heading_err) \
				and absf(heading_err) > 0.02 and absf(prev_heading_err) > 0.02:
			heading_flips += 1
		prev_heading_err = heading_err
	var secs := float(ticks) / Simulation.TICK_RATE
	var lat_flips_per_sec := sign_changes / maxf(secs, 1.0)
	var head_flips_per_sec := heading_flips / maxf(secs, 1.0)
	gut.p("Clone stability: %d ticks (%.1f s), lat_vel sign changes=%d (%.2f/s), heading_flips=%d (%.2f/s)"
			% [ticks, secs, sign_changes, lat_flips_per_sec, heading_flips, head_flips_per_sec])
	assert_gt(ticks, 3000, "Clone stays alive for the whole race when untouched")
	assert_lt(lat_flips_per_sec, 1.2, "Clone lateral steering stays smooth over a full race")
	assert_lt(head_flips_per_sec, 0.3, "Clone heading does not snap left/right")
	race.dispose()
