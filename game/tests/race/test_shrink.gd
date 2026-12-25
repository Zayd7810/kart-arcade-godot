extends GutTest
## The Shrink ulti ("Rétrécissement", Lilliput character): gauge and firing,
## all other karts shrunk and slowed for the duration then restored, shield and
## untouchable protection, normal kart passing through a shrunk kart with zero
## physical push while triggering spin-out on its small visual contact zone,
## unchanged wall contacts, bots triggering on packs and dodging karts while
## shrunk, selectable character outside the bots' draw, visual/camera/HUD/sound,
## and bit-for-bit same-seed + replay determinism with Shrink in play.

const Lab := preload("res://tests/support/race_lab.gd")
const SessionScript := preload("res://ui/race_session.gd")
const LILLIPUT: CharacterDef = preload("res://abilities/personnages/lilliput.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const COLOSSE: CharacterDef = preload("res://abilities/personnages/colosse.tres")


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


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	_drivers.clear()


func _shrink_race(characters: Array[CharacterDef]) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in characters.size():
		var driver := Driver.new()
		_drivers.append(driver)
		var slot := PlayerSlot.new(i, PlayerSlot.Kind.BOT, driver)
		slot.character = characters[i]
		slots.append(slot)
	_race = Lab.build(self, slots, 1, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	var standings := Standings.new(manager.checkpoints, 3, characters.size(), 0)
	for i: int in characters.size():
		standings.places[i] = i + 1
		standings.gates_passed[i] = 1
	manager.progress = standings
	manager.phase = RaceManager.Phase.RACING
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.abilities.begin(manager)
	for i: int in characters.size():
		_put(i, 20.0 + 15.0 * i)
	return manager


func _put(index: int, distance: float, offset: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height()))


func _move_kart(index: int, distance: float, offset: float = 0.0, speed: float = 0.0) -> void:
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[index]
	var s := kart.capture_state()
	s.transform = Transform3D(frame.basis, frame.origin + frame.basis.x * offset + Vector3.UP * kart.rest_height())
	s.velocity = -frame.basis.z * speed
	s.grounded = true
	kart.restore_state(s)


func _ticks(count: int) -> void:
	for i: int in count:
		_race.manager.step()


func _steps(seconds: float) -> void:
	_ticks(Simulation.ticks(seconds))


func _press_ulti(index: int) -> void:
	_drivers[index].input.use_ability = true
	_race.manager.step()
	_drivers[index].input.use_ability = false
	_race.manager.step()


func _shrink_effect() -> ShrinkEffect:
	return LILLIPUT.ulti.effects[0] as ShrinkEffect


# --- Gauge, firing, duration, slowdown & recovery ----------------------------

func test_gauge_trigger_shrinks_and_slows_all_others_then_restores() -> void:
	var manager: RaceManager = await _shrink_race([LILLIPUT, null, null] as Array[CharacterDef])
	var abilities := manager.abilities
	var caster := _race.karts[0]
	var victim1 := _race.karts[1]
	var victim2 := _race.karts[2]
	var shrink := _shrink_effect()
	assert_eq(LILLIPUT.display_name, "Lilliput")
	assert_eq(LILLIPUT.ulti.display_name, "Rétrécissement")
	assert_almost_eq(shrink.duration, 8.0, 0.001)
	assert_eq(abilities.gauges[0], 0.0)

	_press_ulti(0)
	assert_null(ShrinkEffect.on_kart(victim1), "not full: does not fire")

	_put(0, 0.0, -3.0)
	_put(1, 0.0, 0.0)
	_put(2, 0.0, 3.0)
	for i: int in 3:
		_drivers[i].input = KartInput.create(1.0, 0.0, 0.0)

	var reached: Array = []
	manager.powers.kart_reached.connect(func(slot: int, by: int, _p: PowerDef) -> void: reached.append([slot, by]))
	abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_lt(abilities.gauges[0], 0.001, "gauge emptied on fire")
	assert_null(ShrinkEffect.on_kart(caster), "caster is not shrunk")
	assert_not_null(ShrinkEffect.on_kart(victim1), "victim 1 shrunk")
	assert_not_null(ShrinkEffect.on_kart(victim2), "victim 2 shrunk")
	assert_eq(manager.powers.shrinks.size(), 2, "shrink contact zones registered for victims")
	assert_eq(reached, [[1, 0], [2, 0]], "reached all others through strike()")

	_steps(2.0)
	assert_lt(victim1.get_forward_speed(), caster.get_forward_speed() * 0.85,
			"shrunk kart is slowed down compared to normal caster")
	assert_almost_eq(victim1.get_forward_speed(), caster.get_forward_speed() * shrink.levers.speed_factor, 1.0,
			"shrunk speed matches lever factor")

	# Just before duration expires (2.0 s elapsed + 5.8 s = 7.8 s < 8.0 s).
	_steps(5.8)
	assert_not_null(ShrinkEffect.on_kart(victim1), "still shrunk just before duration ends")

	# After duration expires: restored to normal size and speed.
	_steps(0.4)
	assert_null(ShrinkEffect.on_kart(victim1), "victim 1 restored after duration")
	assert_null(ShrinkEffect.on_kart(victim2), "victim 2 restored after duration")
	assert_eq(manager.powers.shrinks.size(), 0, "shrink zones removed")
	_steps(2.5)
	assert_almost_eq(victim1.get_forward_speed(), caster.get_forward_speed(), 0.5,
			"normal top speed recovered after shrink ends")


# --- Shield and untouchable protection ---------------------------------------

func test_shield_and_untouchable_protect_from_shrink() -> void:
	var manager: RaceManager = await _shrink_race([LILLIPUT, GARDIEN, null, null] as Array[CharacterDef])
	var shielded := _race.karts[1]
	var untouchable := _race.karts[2]
	var victim := _race.karts[3]
	var stopped: Array = []
	manager.powers.strike_stopped.connect(func(slot: int, by: int) -> void: stopped.append([slot, by]))

	manager.abilities.gauges[1] = 1.0
	_press_ulti(1)
	manager.powers.fire(2, STAR)
	assert_true(manager.powers.is_protected(1))
	assert_true(untouchable.levers().untouchable)

	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(stopped, [[1, 0]], "Guardian shield stops the shrink")
	assert_true(manager.powers.is_protected(1), "Guardian shield lasts its full duration")
	assert_null(ShrinkEffect.on_kart(shielded), "shielded kart not shrunk")
	assert_null(ShrinkEffect.on_kart(untouchable), "untouchable kart not shrunk")
	assert_not_null(ShrinkEffect.on_kart(victim), "unprotected kart is shrunk")


# --- Normal kart passes without physical contact & spins out shrunk kart -----

func test_normal_kart_passes_without_contact_and_spins_shrunk_in_small_zone() -> void:
	var manager: RaceManager = await _shrink_race([LILLIPUT, null, null] as Array[CharacterDef])
	var normal := _race.karts[0]
	var shrunk := _race.karts[1]
	var other_shrunk := _race.karts[2]
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_not_null(ShrinkEffect.on_kart(shrunk))
	assert_not_null(ShrinkEffect.on_kart(other_shrunk))

	# 1. Two shrunk karts overlapping do not collide or spin each other out.
	_move_kart(1, 15.0, 0.0)
	_move_kart(2, 15.0, 0.5)
	_ticks(3)
	assert_eq(manager.contacts, 0, "shrunk karts excluded from physical kart contacts")
	assert_false(shrunk.is_spinning(), "shrunk kart does not spin out another shrunk kart")
	assert_false(other_shrunk.is_spinning())

	# 2. Normal kart at 1.0 m sideways (< 1.2 m normal contact, > 0.87 m small shrink zone):
	# passes cleanly with no physical push AND no spin-out!
	_move_kart(2, 200.0, 0.0)
	_move_kart(0, 15.0, 1.0)
	_move_kart(1, 15.0, 0.0)
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))
	_ticks(2)
	assert_eq(manager.contacts, 0, "normal kart does not physically collide with shrunk kart")
	assert_false(shrunk.is_spinning(), "1.0 m sideways is outside shrunk kart's small visual zone")
	assert_true(hits.is_empty())

	# 3. Normal kart drives right through shrunk kart from behind: zero speed loss/push
	# for normal kart, and shrunk kart spins out via strike()!
	_move_kart(0, 10.0, 0.0, 26.0)
	_move_kart(1, 14.0, 0.0, 16.0)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.0)
	_steps(0.8)
	assert_eq(hits, [[1, 0]], "touching small zone spins shrunk kart out once via strike()")
	assert_true(shrunk.is_spinning(), "shrunk kart is spinning out")
	assert_false(normal.is_spinning(), "normal kart is unaffected")
	assert_gt(normal.get_forward_speed(), 25.5, "normal kart keeps full speed passing over shrunk kart")
	assert_not_null(ShrinkEffect.on_kart(shrunk), "victim remains shrunk after spin-out")


# --- Unchanged physical contacts against wall --------------------------------

func test_wall_contacts_unchanged_when_shrunk() -> void:
	var shrunk_data := await _simulate_wall_run(true)
	var plain_data := await _simulate_wall_run(false)
	assert_eq(shrunk_data, plain_data,
			"shrunk kart has identical physical contact against track wall")


func _simulate_wall_run(as_shrunk: bool) -> Array:
	var slots: Array[PlayerSlot] = []
	var drivers: Array[Driver] = []
	for i: int in 2:
		var d := Driver.new()
		drivers.append(d)
		var slot := PlayerSlot.new(i, PlayerSlot.Kind.BOT, d)
		if i == 0:
			slot.character = LILLIPUT
		slots.append(slot)
	var race := Lab.build(self, slots, 1, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.phase = RaceManager.Phase.RACING
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.abilities.begin(manager)
	var frame := race.track.path.frame_at(40.0)
	# Place kart 0 far from kart 1, near outer wall, and steer into the wall.
	race.karts[0].place(Transform3D(frame.basis, frame.origin + frame.basis.x * 200.0 + Vector3.UP * race.karts[0].rest_height()))
	race.karts[1].place(Transform3D(frame.basis, frame.origin + frame.basis.x * 5.0 + Vector3.UP * race.karts[1].rest_height()))
	if as_shrunk:
		manager.abilities.gauges[0] = 1.0
		drivers[0].input.use_ability = true
		manager.step()
		drivers[0].input.use_ability = false
	else:
		var levers_only := LeverEffect.new()
		levers_only.levers = _shrink_effect().levers.duplicate() as KartLevers
		levers_only.duration = _shrink_effect().duration
		manager.powers.add_lasting(1, null, levers_only, Simulation.ticks(levers_only.duration), 0)
		manager.step()
	drivers[1].input = KartInput.create(1.0, 0.0, 0.7)
	for t: int in 90:
		manager.step()
	var result := [
		race.karts[1].state.transform,
		race.karts[1].state.velocity,
	]
	race.dispose()
	await wait_physics_frames(2)
	return result


# --- Visual, camera, HUD, sound ----------------------------------------------

func test_visual_scale_camera_hud_and_sound() -> void:
	var manager: RaceManager = await _shrink_race([LILLIPUT, null] as Array[CharacterDef])
	var victim := _race.karts[1]
	var visual_victim := KartVisual.new()
	victim.add_child(visual_victim)
	var cam := ChaseCamera.new()
	cam.target = victim
	_race.world.add_child(cam)
	var hud := RaceHud.new()
	hud.race_manager = manager
	hud.player_index = 1
	_race.world.add_child(hud)
	var audio := RaceAudio.new()
	audio.set_process(false)
	_race.world.add_child(audio)
	audio.race_manager = manager
	audio.set_players([0, 1])
	var played: Array[StringName] = []
	audio.sound_played.connect(func(s: StringName) -> void: played.append(s))
	await wait_physics_frames(2)
	cam._process(0.1)
	var normal_dist := cam.global_position.distance_to(victim.global_position)

	_put(0, 40.0, 0.0)
	_put(1, 45.0, 0.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	await wait_physics_frames(15)
	for i: int in 10:
		cam._process(0.1)
	hud._process(0.016)

	assert_lt(visual_victim.scale.y, 0.55, "shrunk kart visual scaled down")
	assert_lt(visual_victim.position.y, -0.2, "shrunk wheels stay on ground")
	assert_lt(cam.global_position.distance_to(victim.global_position), normal_dist - 0.5,
			"shrunk kart camera moves closer for readability")
	assert_true(hud._squashed.visible, "shrunk timer shown on victim HUD")
	assert_string_contains(hud._squashed.text, "Rétréci")
	assert_has(played, &"ulti_retrecissement", "Shrink ulti sound played")


# --- Bots: triggering on pack & shrunk bots dodging other karts --------------

func test_bots_trigger_shrink_on_pack_and_shrunk_bots_dodge_karts() -> void:
	# 1. Bot alone ahead holds Shrink rather than firing immediately.
	var d_wait := Driver.new()
	_race = Lab.build(self, [PlayerSlot.bot(0, Lab.MEDIUM), PlayerSlot.new(1, PlayerSlot.Kind.BOT, d_wait)], 1, Lab.ITEMS)
	_race.manager.slots[0].character = LILLIPUT
	(_race.manager.slots[0].input_source as BotInputSource).skill = Lab.MEDIUM
	await wait_physics_frames(2)
	var m := _race.manager
	m.start_race(1)
	m.phase = RaceManager.Phase.RACING
	m.powers.begin(m)
	m.items.begin(m)
	m.abilities.begin(m)
	_put(0, 60.0, 0.0)
	_put(1, 10.0, 0.0)
	m.abilities.gauges[0] = 1.0
	_steps(1.5)
	assert_null(ShrinkEffect.on_kart(_race.karts[1]), "bot with no pack ahead holds Shrink")
	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	# 2. Bot fires Shrink when 2+ karts are close ahead!
	var p_slots: Array[PlayerSlot] = [
		PlayerSlot.bot(0, Lab.MEDIUM),
		PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()),
		PlayerSlot.new(2, PlayerSlot.Kind.BOT, Driver.new()),
	]
	p_slots[0].character = LILLIPUT
	_race = Lab.build(self, p_slots, 2, Lab.ITEMS)
	await wait_physics_frames(2)
	var pm := _race.manager
	pm.start_race(1)
	pm.phase = RaceManager.Phase.RACING
	pm.powers.begin(pm)
	pm.items.begin(pm)
	pm.abilities.begin(pm)
	_put(0, 10.0, 0.0)
	_put(1, 30.0, 0.0)
	_put(2, 42.0, 0.0)
	pm.abilities.gauges[0] = 1.0
	_steps(1.5)
	assert_not_null(ShrinkEffect.on_kart(_race.karts[1]), "bot triggers Shrink when 2+ karts are ahead")
	assert_not_null(ShrinkEffect.on_kart(_race.karts[2]))
	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	# 3. Shrunk bot steers laterally away from an approaching normal kart from behind.
	var offset_shrunk := await _shrunk_dodge_offset(true)
	var offset_normal := await _shrunk_dodge_offset(false)
	assert_gt(absf(offset_shrunk - offset_normal), 1.0,
			"shrunk bot steers out of an approaching kart's path")


func _shrunk_dodge_offset(shrunk: bool) -> float:
	var slots: Array[PlayerSlot] = [
		PlayerSlot.bot(0, Lab.HARD),
		PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()),
	]
	slots[1].character = LILLIPUT
	var race := Lab.build(self, slots, 3, Lab.ITEMS)
	await wait_physics_frames(2)
	var m := race.manager
	m.start_race(1)
	m.phase = RaceManager.Phase.RACING
	m.powers.begin(m)
	m.items.begin(m)
	m.abilities.begin(m)
	var f0 := race.track.path.frame_at(28.0)
	var f1 := race.track.path.frame_at(16.0)
	race.karts[0].place(Transform3D(f0.basis, f0.origin + Vector3.UP * race.karts[0].rest_height()))
	race.karts[1].place(Transform3D(f1.basis, f1.origin + Vector3.UP * race.karts[1].rest_height()))
	var s0 := race.karts[0].capture_state()
	s0.velocity = -f0.basis.z * 20.0
	race.karts[0].restore_state(s0)
	var s1 := race.karts[1].capture_state()
	s1.velocity = -f1.basis.z * 26.0
	race.karts[1].restore_state(s1)
	if shrunk:
		m.abilities.gauges[1] = 1.0
		m.powers.fire(1, LILLIPUT.ulti)
	var driver1 := slots[1].input_source as Driver
	driver1.input = KartInput.create(1.0, 0.0, 0.0)
	for t: int in 60:
		m.step()
	var along := m.track_distance(0)
	var lat := race.track.path.lateral_offset(race.karts[0].state.transform.origin, along, m.track_route(0))
	race.dispose()
	await wait_physics_frames(2)
	return lat


# --- Selectable character outside bot draw -----------------------------------

func test_lilliput_is_selectable_on_deck_screen_and_in_bot_draw() -> void:
	assert_true(SessionScript.CHARACTERS.has(LILLIPUT), "Lilliput is in the full bots' draw")
	var screen := DeckScreen.new()
	screen.pool = Lab.ITEMS.items
	screen.ready_made = Lab.ITEMS.decks
	screen.character_pool = SessionScript.CHARACTERS
	screen.decks.append(Lab.ITEMS.decks[0].duplicate() as ItemDeck)
	screen.characters.append(FONCEUR)
	screen.names.append("Toi")
	screen.colors.append(Color.RED)
	add_child_autofree(screen)
	screen.open()
	var lilliput_idx := screen.character_pool.find(LILLIPUT)
	assert_gte(lilliput_idx, 0)
	for i: int in lilliput_idx:
		screen.change(0, 1)
	assert_same(screen.characters[0], LILLIPUT, "Lilliput selected on character row")
	assert_string_contains(screen._panels[0].detail.text, "Rétrécissement")


func test_giant_resists_shrinking_and_crushes_a_shrunk_kart_on_contact() -> void:
	var manager := await _shrink_race([LILLIPUT, COLOSSE, FONCEUR])
	_put(0, 45.0)
	_put(1, 20.0)
	_put(2, 26.0)
	manager.powers.fire(1, COLOSSE.ulti)
	manager.powers.fire(0, LILLIPUT.ulti)
	assert_not_null(GiantEffect.on_kart(_race.karts[1]))
	assert_null(ShrinkEffect.on_kart(_race.karts[1]), "the Giant is untouchable")
	assert_not_null(ShrinkEffect.on_kart(_race.karts[2]))
	_put(2, 21.0)
	manager.step()
	assert_null(ShrinkEffect.on_kart(_race.karts[2]), "crushing replaces the shrink mark")
	assert_not_null(SquashEffect.on_kart(_race.karts[2]))
	assert_false(_race.karts[1].is_spinning())


# --- Same seed and replay determinism with Shrink in play --------------------

func _record(race_seed: int, replay: Dictionary = {}) -> Dictionary:
	var characters: Array[CharacterDef] = [LILLIPUT, GARDIEN, SEMEUR, FONCEUR, COLOSSE]
	var slots: Array[PlayerSlot] = []
	for i: int in 8:
		var slot: PlayerSlot
		if replay.is_empty():
			slot = PlayerSlot.bot(i, Lab.MEDIUM)
		else:
			var frames: Array[KartInput] = []
			frames.assign(replay["inputs"][i])
			slot = PlayerSlot.new(i, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames))
		slot.character = characters[i % characters.size()]
		slots.append(slot)
	_race = Lab.build(self, slots, race_seed, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.bot_decks = Lab.ITEMS.decks
	manager.start_race()
	var shrink_uses := [0]
	var shrink_spins := [0]
	manager.abilities.ulti_used.connect(func(_slot: int, ulti: PowerDef) -> void:
		if ulti == LILLIPUT.ulti:
			shrink_uses[0] += 1)
	manager.powers.kart_hit.connect(func(slot: int, _by: int) -> void:
		if ShrinkEffect.on_kart(_race.karts[slot]) != null:
			shrink_spins[0] += 1)
	var states: Array = []
	var inputs: Array = []
	for i: int in 8:
		inputs.append([])
	var last := manager.go_tick + Simulation.ticks(60.0 * manager.progress.laps)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < last:
		manager.step()
		var tick_states: Array = []
		for i: int in 8:
			tick_states.append(_race.karts[i].capture_state().to_array())
			(inputs[i] as Array).append(manager.get_input(i).copy())
		tick_states.append(manager.abilities.gauges.duplicate())
		states.append(tick_states)
	var finished := manager.phase == RaceManager.Phase.FINISHED
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	return {
		"states": states,
		"inputs": inputs,
		"finished": finished,
		"shrink_uses": shrink_uses[0],
		"shrink_spins": shrink_spins[0],
	}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_same_seed_and_replay_identical_with_shrink_in_play() -> void:
	var original: Dictionary = await _record(5)
	assert_true(original["finished"], "race finished")
	assert_gt(int(original["shrink_uses"]), 0, "at least one Shrink ulti fired")
	gut.p("Course avec Rétrécissement : %d ultis déclenchées, %d karts rétrécis touchés"
			% [original["shrink_uses"], original["shrink_spins"]])
	var again: Dictionary = await _record(5)
	assert_eq(_first_difference(original["states"], again["states"]), -1,
			"same seed gives identical race")
	var replayed: Dictionary = await _record(5, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"replay gives identical race")
	assert_eq(replayed["shrink_uses"], original["shrink_uses"])
	assert_eq(replayed["shrink_spins"], original["shrink_spins"])
