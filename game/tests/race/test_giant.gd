extends GutTest
## The Giant ulti ("Géant", Colosse character): gauge and firing, duration,
## faster top speed on road, normal slowdown on grass/mud (unlike Star),
## untouchable to hazards and shots, enlarged visual crush zone hitting once
## per kart through RacePowers.strike() (shield and untouchable protect),
## flattened mark slowing victims then restoring them, unchanged physical
## contacts against walls and karts, bots triggering and dodging, selectable
## character in the deck screen, visual scale/camera/HUD, and bit-for-bit
## determinism + replay with Giants in play.

const Lab := preload("res://tests/support/race_lab.gd")
const DrivingTrack := preload("res://tests/support/track_builder.gd")
const SessionScript := preload("res://ui/race_session.gd")
const COLOSSE: CharacterDef = preload("res://abilities/personnages/colosse.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const PIEGE: ItemDef = preload("res://items/objets/piege.tres")
const ETOILE: ItemDef = preload("res://items/objets/etoile_super.tres")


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


func _giant_race(characters: Array[CharacterDef]) -> RaceManager:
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


func _giant_effect() -> GiantEffect:
	return COLOSSE.ulti.effects[0] as GiantEffect


# --- Gauge, trigger, duration --------------------------------------------------

func test_gauge_trigger_and_duration() -> void:
	var manager: RaceManager = await _giant_race([COLOSSE] as Array[CharacterDef])
	var abilities := manager.abilities
	var kart := _race.karts[0]
	var giant := _giant_effect()
	assert_eq(COLOSSE.display_name, "Colosse")
	assert_eq(COLOSSE.ulti.display_name, "Géant")
	assert_almost_eq(giant.duration, 7.0, 0.001)
	assert_almost_eq(giant.levers.speed_factor, 1.25, 0.001)
	assert_eq(abilities.gauges[0], 0.0)

	_press_ulti(0)
	assert_null(GiantEffect.on_kart(kart), "not full: does not fire")

	abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(abilities.gauges[0], 0.0, "gauge emptied on fire")
	assert_not_null(GiantEffect.on_kart(kart), "Giant effect is active")
	assert_true(abilities.is_acting(0), "ulti acting")
	assert_eq(manager.powers.giants.size(), 1, "crush zone registered")

	_steps(giant.duration - 0.1)
	assert_not_null(GiantEffect.on_kart(kart), "still Giant just before duration ends")
	assert_true(abilities.is_acting(0))
	assert_eq(abilities.gauges[0], 0.0, "passive time does not fill gauge while Giant acts")

	_steps(0.2)
	assert_null(GiantEffect.on_kart(kart), "Giant ended after duration")
	assert_false(abilities.is_acting(0))
	assert_eq(manager.powers.giants.size(), 0, "crush zone removed")
	assert_gt(abilities.gauges[0], 0.0, "gauge fills again after ulti ends")


# --- Speed on road vs grass ----------------------------------------------------

func test_faster_on_road_but_slows_on_grass_like_normal_kart() -> void:
	var manager: RaceManager = await _giant_race([COLOSSE, null, null] as Array[CharacterDef])
	var giant_kart := _race.karts[0]
	var normal_kart := _race.karts[1]
	var grass_normal := _race.karts[2]
	_put(0, 0.0, -2.5)
	_put(1, 0.0, 2.5)
	_put(2, 0.0, -10.0) # On interior grass of grey circuit.
	for i: int in 3:
		_drivers[i].input = KartInput.create(1.0, 0.0, 0.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	_steps(2.0)
	assert_gt(giant_kart.get_forward_speed(), normal_kart.get_forward_speed() * 1.1,
			"Giant drives faster on the road")
	assert_false(giant_kart.is_all_terrain(), "Giant does not ignore rough ground")

	# Put both Giant and normal kart motionless on interior grass (+x inside the loop).
	var grass_frame := _race.track.path.frame_at(10.0)
	var gs := giant_kart.capture_state()
	gs.transform = Transform3D(grass_frame.basis, grass_frame.origin + grass_frame.basis.x * 10.0
			+ Vector3.UP * giant_kart.rest_height())
	gs.velocity = Vector3.ZERO
	giant_kart.restore_state(gs)
	_put(2, 10.0, 12.0)
	_steps(3.0)
	var giant_grass_speed := giant_kart.get_forward_speed()
	var normal_grass_speed := grass_normal.get_forward_speed()
	assert_lt(giant_grass_speed, normal_kart.stats.max_speed * 0.65,
			"Giant slows down strongly on grass, unlike Star")
	assert_almost_eq(giant_grass_speed, normal_grass_speed * _giant_effect().levers.speed_factor, 1.5,
			"Giant grass top speed is normal grass speed times its lever factor")
	assert_true(ETOILE.effects[1].kart_levers().ignore_rough, "sanity: Star ignores rough")


# --- Untouchable to hazards & shots -------------------------------------------

func test_untouchable_to_hazards_and_shots() -> void:
	var manager: RaceManager = await _giant_race([COLOSSE, null] as Array[CharacterDef])
	var giant := _race.karts[0]
	_put(0, 40.0, 0.0)
	_put(1, 32.0, 0.0)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_true(giant.levers().untouchable)
	var hits := []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))

	# Drop a trap right ahead of Giant, and shoot a projectile from behind.
	var frame := _race.track.path.frame_at(45.0)
	manager.powers.add_hazard(PIEGE.hazard(), PIEGE, 1, frame.origin, -frame.basis.z)
	manager.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 1, _race.track.path.frame_at(35.0).origin,
			-_race.track.path.frame_at(35.0).basis.z)
	_drivers[0].input = KartInput.create(1.0, 0.0, 0.0)
	_steps(1.0)
	assert_false(giant.is_spinning(), "Giant does not spin out on traps or projectiles")
	assert_true(hits.is_empty(), "no hit recorded on Giant")


# --- Crushing once per kart, shield & untouchable protection, flattened effect -

func test_crush_zone_flattens_once_per_kart_and_recovers() -> void:
	var manager: RaceManager = await _giant_race([COLOSSE, null, null] as Array[CharacterDef])
	var giant_kart := _race.karts[0]
	var victim := _race.karts[1]
	var normal := _race.karts[2]
	# Put victim 1.45 m sideways from Giant: outside normal kart contact (1.2 m)
	# but inside Giant's enlarged visual crush zone (1.68 m).
	_put(0, 40.0, 0.0)
	_put(1, 40.0, 1.45)
	_put(2, 40.0, 5.0)
	var hits: Array = []
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(hits, [[1, 0]], "victim crushed inside enlarged zone without physical overlap")
	assert_not_null(SquashEffect.on_kart(victim), "victim has SquashEffect mark")
	assert_false(victim.is_spinning(), "flattened, not spun out")
	assert_gt(manager.abilities.gauges[0], 0.0, "crushing a kart earns ulti gauge")

	# Stay overlapping for another second: still crushed only once.
	_steps(1.0)
	assert_eq(hits.size(), 1, "only crushed once per Giant activation")

	# Victim drives forward while flattened (move via restore_state to keep SquashEffect).
	_put(0, 200.0, 0.0)
	var straight := _race.track.path.total_length - 70.0
	var f_drive := _race.track.path.frame_at(straight)
	var vs := victim.capture_state()
	vs.transform = Transform3D(f_drive.basis, f_drive.origin + Vector3.UP * victim.rest_height())
	vs.velocity = Vector3.ZERO
	victim.restore_state(vs)
	_put(2, straight, 3.0)
	_drivers[1].input = KartInput.create(1.0, 0.0, 0.0)
	_drivers[2].input = KartInput.create(1.0, 0.0, 0.0)
	_steps(1.6)
	assert_not_null(SquashEffect.on_kart(victim), "still flattened before 3 s")
	assert_lt(victim.get_forward_speed(), normal.get_forward_speed() * 0.8,
			"flattened kart is slowed down")

	# Wait for the SquashEffect (3.0 s total) to expire: speed recovers.
	_steps(0.6)
	assert_null(SquashEffect.on_kart(victim), "SquashEffect expired")
	_steps(2.0)
	assert_almost_eq(victim.get_forward_speed(), normal.get_forward_speed(), 0.3,
			"normal top speed recovered after flattening ends")


func test_shield_and_untouchable_protect_from_crush() -> void:
	var manager: RaceManager = await _giant_race([COLOSSE, GARDIEN, null] as Array[CharacterDef])
	var shielded := _race.karts[1]
	var star := _race.karts[2]
	var stopped: Array = []
	var hits: Array = []
	manager.powers.strike_stopped.connect(func(slot: int, by: int) -> void: stopped.append([slot, by]))
	manager.powers.kart_hit.connect(func(slot: int, by: int) -> void: hits.append([slot, by]))

	# Place karts overlapping Giant's zone BEFORE firing their protections (place() clears state).
	_put(0, 40.0, 0.0)
	_put(1, 40.0, 1.35)
	_put(2, 40.0, -1.35)
	manager.abilities.gauges[1] = 1.0
	_press_ulti(1)
	manager.powers.fire(2, STAR)
	assert_true(manager.powers.is_protected(1))
	assert_true(star.levers().untouchable)

	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_eq(stopped, [[1, 0]], "Guardian shield stops the crush")
	assert_true(manager.powers.is_protected(1), "Guardian shield lasts its full duration")
	assert_null(SquashEffect.on_kart(shielded), "shielded kart not flattened")
	assert_null(SquashEffect.on_kart(star), "untouchable kart not flattened")
	assert_true(hits.is_empty(), "neither protected kart took a hit")

	_ticks(5)
	assert_null(SquashEffect.on_kart(shielded), "shielded kart stays spared for that Giant")


func test_colosse_crushed_by_another_colosse_still_fills_passive_gauge() -> void:
	var manager: RaceManager = await _giant_race([COLOSSE, COLOSSE] as Array[CharacterDef])
	_put(0, 40.0, 0.0)
	_put(1, 40.0, 1.35)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	assert_not_null(SquashEffect.on_kart(_race.karts[1]))
	assert_false(manager.abilities.is_acting(1), "being squashed by another Colosse is not acting one's own ulti")
	var before := manager.abilities.gauges[1]
	_steps(0.5)
	assert_gt(manager.abilities.gauges[1], before, "squashed Colosse still gains passive gauge")


# --- Unchanged physical contacts against wall and kart ------------------------

func test_physical_contacts_with_wall_and_kart_match_normal_kart() -> void:
	# Build two clean isolated worlds/races: Giant vs normal kart with identical speed levers,
	# crashing into the outer wall and pushing an untouchable kart.
	var giant_data := await _simulate_contact_run(true)
	var plain_data := await _simulate_contact_run(false)
	assert_eq(giant_data, plain_data,
			"Giant physical contacts with wall and kart are identical to a normal kart")


func _simulate_contact_run(as_giant: bool) -> Array:
	var slots: Array[PlayerSlot] = []
	var drivers: Array[Driver] = []
	for i: int in 2:
		var d := Driver.new()
		drivers.append(d)
		var slot := PlayerSlot.new(i, PlayerSlot.Kind.BOT, d)
		if i == 0 and as_giant:
			slot.character = COLOSSE
		slots.append(slot)
	var race := Lab.build(self, slots, 1, Lab.ITEMS)
	await wait_physics_frames(2)
	var manager := race.manager
	manager.phase = RaceManager.Phase.RACING
	manager.powers.begin(manager)
	manager.items.begin(manager)
	manager.abilities.begin(manager)
	var frame := race.track.path.frame_at(40.0)
	race.karts[0].place(Transform3D(frame.basis, frame.origin + frame.basis.x * 5.0 + Vector3.UP * race.karts[0].rest_height()))
	race.karts[1].place(Transform3D(frame.basis, frame.origin + frame.basis.x * 6.0 + Vector3.UP * race.karts[1].rest_height()))
	# Make kart 1 untouchable so crush doesn't alter kart 1's speed via SquashEffect.
	var untouchable := LeverEffect.new()
	untouchable.levers = KartLevers.new()
	untouchable.levers.untouchable = true
	untouchable.duration = 10.0
	manager.powers.add_lasting(1, null, untouchable, Simulation.ticks(10.0), 1)
	if as_giant:
		manager.abilities.gauges[0] = 1.0
		drivers[0].input.use_ability = true
		manager.step()
		drivers[0].input.use_ability = false
	else:
		# Apply exact same speed/acceleration/untouchable levers without GiantEffect.
		var levers_only := LeverEffect.new()
		levers_only.levers = _giant_effect().levers.duplicate() as KartLevers
		levers_only.duration = _giant_effect().duration
		manager.powers.add_lasting(0, null, levers_only, Simulation.ticks(levers_only.duration), 0)
		drivers[0].input.use_ability = false
		manager.step()
	# Steer right into kart 1 and then into the outer wall.
	drivers[0].input = KartInput.create(1.0, 0.0, 0.6)
	drivers[1].input = KartInput.create(1.0, 0.0, 0.0)
	for t: int in 90:
		manager.step()
	var result := [
		race.karts[0].state.transform,
		race.karts[0].state.velocity,
		race.karts[1].state.transform,
		race.karts[1].state.velocity,
	]
	race.dispose()
	await wait_physics_frames(2)
	return result


# --- Visual, camera, HUD -----------------------------------------------------

func test_visual_scale_camera_pullback_and_hud() -> void:
	var manager: RaceManager = await _giant_race([COLOSSE, null] as Array[CharacterDef])
	var giant := _race.karts[0]
	var victim := _race.karts[1]
	var visual_giant := KartVisual.new()
	giant.add_child(visual_giant)
	var visual_victim := KartVisual.new()
	victim.add_child(visual_victim)
	var cam := ChaseCamera.new()
	cam.target = giant
	_race.world.add_child(cam)
	var hud := RaceHud.new()
	hud.race_manager = manager
	hud.player_index = 1
	_race.world.add_child(hud)
	await wait_physics_frames(2)
	cam._process(0.1)
	var normal_dist := cam.global_position.distance_to(giant.global_position)

	_put(0, 40.0, 0.0)
	_put(1, 40.0, 1.3)
	manager.abilities.gauges[0] = 1.0
	_press_ulti(0)
	await wait_physics_frames(15)
	for i: int in 10:
		cam._process(0.1)
	hud._process(0.016)

	assert_gt(visual_giant.scale.y, 1.7, "Giant kart visual grew")
	assert_gt(visual_giant.position.y, 0.35, "Giant wheels stay on ground")
	assert_lt(visual_victim.scale.y, 0.45, "Victim kart visual flattened")
	assert_lt(visual_victim.position.y, -0.25, "Flattened wheels stay on ground")
	assert_gt(cam.global_position.distance_to(giant.global_position), normal_dist + 1.5,
			"Giant chase camera pulls back for readability")
	assert_true(hud._squashed.visible, "Flattened timer shown on victim HUD")
	assert_string_contains(hud._squashed.text, "Aplati")


# --- Bots: triggering and dodging --------------------------------------------

func test_bots_trigger_giant_on_pack_or_incoming_hazard_and_dodge_giant() -> void:
	# 1. Bot alone with nobody ahead and no hazard waits rather than firing immediately.
	var alone := BotInputSource.new(Lab.MEDIUM)
	var d_wait := Driver.new()
	_race = Lab.build(self, [PlayerSlot.bot(0, Lab.MEDIUM), PlayerSlot.new(1, PlayerSlot.Kind.BOT, d_wait)], 1, Lab.ITEMS)
	_race.manager.slots[0].character = COLOSSE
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
	assert_null(GiantEffect.on_kart(_race.karts[0]), "bot alone ahead holds Giant")

	# 2. Incoming projectile triggers Giant!
	var shot_along := fposmod(m.track_distance(0) - 10.0, m.track.path.total_length)
	var frame := m.track.path.frame_at(shot_along)
	var lateral := m.track.path.lateral_offset(_race.karts[0].state.transform.origin, m.track_distance(0), 0)
	m.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 1, frame.origin + frame.basis.x * lateral, -frame.basis.z)
	_steps(1.5)
	assert_not_null(GiantEffect.on_kart(_race.karts[0]), "bot triggers Giant when a shot comes at it")
	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	# 3. Bot triggers Giant when a pack (2+ karts) is ahead!
	var pack_race := await _giant_race([null, null, null] as Array[CharacterDef])
	_race.dispose()
	_race = null
	await wait_physics_frames(2)
	var p_slots: Array[PlayerSlot] = [
		PlayerSlot.bot(0, Lab.MEDIUM),
		PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()),
		PlayerSlot.new(2, PlayerSlot.Kind.BOT, Driver.new()),
	]
	p_slots[0].character = COLOSSE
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
	assert_not_null(GiantEffect.on_kart(_race.karts[0]), "bot triggers Giant when a pack is ahead")
	_race.dispose()
	_race = null
	await wait_physics_frames(2)

	# 4. Bot in front of a Giant approaching from behind steers aside compared to no Giant.
	var offset_with_giant := await _bot_dodge_offset(true)
	var offset_without_giant := await _bot_dodge_offset(false)
	assert_gt(absf(offset_with_giant - offset_without_giant), 1.0,
			"bot moves laterally out of an approaching Giant's path")


func _bot_dodge_offset(giant_behind: bool) -> float:
	var slots: Array[PlayerSlot] = [
		PlayerSlot.bot(0, Lab.HARD),
		PlayerSlot.new(1, PlayerSlot.Kind.BOT, Driver.new()),
	]
	slots[1].character = COLOSSE
	var race := Lab.build(self, slots, 3, Lab.ITEMS)
	await wait_physics_frames(2)
	var m := race.manager
	m.start_race(1)
	m.phase = RaceManager.Phase.RACING
	m.powers.begin(m)
	m.items.begin(m)
	m.abilities.begin(m)
	var f0 := race.track.path.frame_at(25.0)
	var f1 := race.track.path.frame_at(13.0)
	race.karts[0].place(Transform3D(f0.basis, f0.origin + Vector3.UP * race.karts[0].rest_height()))
	race.karts[1].place(Transform3D(f1.basis, f1.origin + Vector3.UP * race.karts[1].rest_height()))
	var s0 := race.karts[0].capture_state()
	s0.velocity = -f0.basis.z * 24.0
	race.karts[0].restore_state(s0)
	var s1 := race.karts[1].capture_state()
	s1.velocity = -f1.basis.z * 29.5
	race.karts[1].restore_state(s1)
	if giant_behind:
		m.abilities.gauges[1] = 1.0
		m.powers.fire(1, COLOSSE.ulti)
	var driver1 := slots[1].input_source as Driver
	driver1.input = KartInput.create(1.0, 0.0, 0.0)
	for t: int in 65:
		m.step()
	var along := m.track_distance(0)
	var lat := race.track.path.lateral_offset(race.karts[0].state.transform.origin, along, m.track_route(0))
	race.dispose()
	await wait_physics_frames(2)
	return lat


# --- Selectable character in deck screen ------------------------------------

func test_colosse_is_selectable_on_deck_screen() -> void:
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
	var colosse_idx := SessionScript.CHARACTERS.find(COLOSSE)
	assert_gte(colosse_idx, 0, "Colosse is in RaceSession.CHARACTERS")
	for i: int in colosse_idx:
		screen.change(0, 1)
	assert_same(screen.characters[0], COLOSSE, "Colosse selected on character row")
	assert_string_contains(screen._panels[0].detail.text, "Géant")


# --- Same seed and replay determinism with Giants in play -------------------

func _record(race_seed: int, replay: Dictionary = {}) -> Dictionary:
	var characters: Array[CharacterDef] = [COLOSSE, GARDIEN, SEMEUR, FONCEUR]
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
	var giant_uses := [0]
	var giant_hits := [0]
	manager.abilities.ulti_used.connect(func(_slot: int, ulti: PowerDef) -> void:
		if ulti == COLOSSE.ulti:
			giant_uses[0] += 1)
	manager.powers.kart_hit.connect(func(slot: int, _by: int) -> void:
		if SquashEffect.on_kart(_race.karts[slot]) != null:
			giant_hits[0] += 1)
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
		"giant_uses": giant_uses[0],
		"giant_hits": giant_hits[0],
	}


func _first_difference(a: Array, b: Array) -> int:
	for i: int in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


func test_same_seed_and_replay_identical_with_giant_in_play() -> void:
	var original: Dictionary = await _record(5)
	assert_true(original["finished"], "race finished")
	assert_gt(int(original["giant_uses"]), 0, "at least one Giant ulti fired")
	gut.p("Course avec Géant : %d ultis Géant déclenchées, %d karts aplatis"
			% [original["giant_uses"], original["giant_hits"]])
	var again: Dictionary = await _record(5)
	assert_eq(_first_difference(original["states"], again["states"]), -1,
			"same seed gives identical race")
	var replayed: Dictionary = await _record(5, original)
	assert_eq(_first_difference(original["states"], replayed["states"]), -1,
			"replay gives identical race")
	assert_eq(replayed["giant_uses"], original["giant_uses"])
	assert_eq(replayed["giant_hits"], original["giant_hits"])
