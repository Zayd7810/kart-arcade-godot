extends GutTest
## Simulation, no-friendly-fire, bot targeting and determinism tests for Duo:
## - teammate's shot, ground hazard, blast and ulti do not hit partner, while opponents are hit;
## - physical contacts between teammates remain physical;
## - bots never aim at or hold items for their teammate;
## - same seed produces identical race, and recorded Duo race replays identically.

const Lab := preload("res://tests/support/race_lab.gd")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const BOMB: ItemDef = preload("res://items/objets/bombe.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const NIGHT_ULTI: PowerDef = preload("res://abilities/ultis/nuit_noire.tres")
const DRUNK_ULTI: PowerDef = preload("res://abilities/ultis/ivresse.tres")
const NOCTAMBULE: CharacterDef = preload("res://abilities/personnages/noctambule.tres")
const TEST_DIR := "user://test_duo_replay"

var _race: Lab.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null
	var da := DirAccess.open(TEST_DIR)
	if da != null:
		da.list_dir_begin()
		while true:
			var entry := da.get_next()
			if entry.is_empty():
				break
			if not da.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR.path_join(entry)))
		da.list_dir_end()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))


func _build_duo_humans(count: int = 4) -> RaceManager:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		slots.append(PlayerSlot.new(i, PlayerSlot.Kind.LOCAL_HUMAN, InputSource.new(),
				i + 1 if i < 4 else 0, "K%d" % i))
	_race = Lab.build(self, slots, 19, Lab.ITEMS, Lab.CIRCUIT)
	var manager := _race.manager
	manager.duo_enabled = true
	return manager


func _place_along(manager: RaceManager, slot: int, distance: float, offset: float = 0.0) -> void:
	var path := manager.track.path
	var frame := path.frame_at(distance, 0)
	var pos := frame.origin + frame.basis.x * offset + frame.basis.y * manager.karts[slot].rest_height()
	manager.karts[slot].place(Transform3D(frame.basis, pos))
	manager._positions[slot] = pos
	manager._locate(slot)


func test_no_friendly_fire_for_shot_trap_blast_and_ulti_while_enemy_is_hit() -> void:
	var manager := _build_duo_humans(4)
	# Teams: (0, 1) vs (2, 3)
	await wait_physics_frames(2)
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.go_tick = manager.tick
	assert_true(manager.teams.are_teammates(0, 1))
	assert_false(manager.teams.are_teammates(0, 2))

	# 1) Shot: slot 0 fires forward; slot 1 (teammate) stands directly in front at +8 m,
	# slot 2 (enemy) stands behind slot 1 at +15 m. Projectile must pass through slot 1 and hit slot 2!
	_place_along(manager, 0, 20.0, 0.0)
	_place_along(manager, 1, 28.0, 0.0)
	_place_along(manager, 2, 35.0, 0.0)
	_place_along(manager, 3, 200.0, 0.0)
	var hits: Array[Vector2i] = []
	manager.powers.kart_hit.connect(func(v: int, s: int) -> void: hits.append(Vector2i(v, s)))
	manager.powers.fire(0, PROJECTILE)
	for _i: int in 40:
		manager.step()
	assert_false(_race.karts[1].is_spinning(), "teammate is untouched by teammate's shot")
	assert_true(hits.has(Vector2i(2, 0)), "enemy behind teammate is still hit by shot")
	assert_false(hits.has(Vector2i(1, 0)))

	# 2) Ground trap: slot 0 drops trap; teammate 1 sits right on it -> no effect, trap stays;
	# enemy 2 drives onto it -> hit!
	for kart: Kart in _race.karts:
		kart.state.spin_ticks = 0
	hits.clear()
	_place_along(manager, 0, 60.0, 0.0)
	manager.powers.fire(0, TRAP)
	assert_eq(manager.powers.hazards.size(), 1)
	var trap_pos := manager.powers.hazards[0].position
	var trap_frame := manager.track.path.frame_at(manager.powers.hazards[0].along, 0)
	_race.karts[1].place(Transform3D(trap_frame.basis, trap_pos))
	manager.step()
	assert_false(_race.karts[1].is_spinning(), "ground hazard from teammate does not hit partner")
	assert_eq(manager.powers.hazards.size(), 1, "teammate does not consume partner's trap")

	_place_along(manager, 1, 250.0, 0.0)
	_race.karts[2].place(Transform3D(trap_frame.basis, trap_pos))
	manager.step()
	assert_true(_race.karts[2].is_spinning(), "enemy driving on trap is hit")

	# 3) Explosion (Bomb): teammate 1 and enemy 2 both inside blast radius -> only enemy 2 is hit!
	for kart: Kart in _race.karts:
		kart.state.spin_ticks = 0
	hits.clear()
	_place_along(manager, 0, 100.0, 0.0)
	_place_along(manager, 1, 112.0, 0.0)
	_place_along(manager, 2, 112.0, 1.5)
	_place_along(manager, 3, 280.0, 0.0)
	var bomb := manager.powers.add_hazard(BOMB.hazard(), BOMB, 0,
			_race.karts[1].state.transform.origin, -_race.karts[0].state.transform.basis.z)
	assert_not_null(bomb)
	bomb.end_tick = manager.tick
	manager.powers.update()
	assert_false(_race.karts[1].is_spinning(), "teammate in explosion radius is spared")
	assert_true(_race.karts[2].is_spinning(), "enemy in explosion radius is hit")

	# 4) Ulti (Black Night & Drunk): teammate 1 spared, enemies 2 and 3 affected!
	for kart: Kart in _race.karts:
		for running: RunningEffect in kart.state.effects.duplicate():
			kart.remove_effect(running)
	manager.powers.fire(0, NIGHT_ULTI)
	assert_false(BlackNightEffect.is_affected(_race.karts[1]), "teammate is spared from Black Night")
	assert_true(BlackNightEffect.is_affected(_race.karts[2]), "enemy 2 gets Black Night")
	assert_true(BlackNightEffect.is_affected(_race.karts[3]), "enemy 3 gets Black Night")

	manager.powers.fire(0, DRUNK_ULTI)
	assert_null(DrunkEffect.on_kart(_race.karts[1]), "teammate is spared from Drunk")
	assert_not_null(DrunkEffect.on_kart(_race.karts[2]), "enemy 2 gets Drunk")


func test_kart_contacts_between_teammates_remain_physical() -> void:
	var manager := _build_duo_humans(2)
	await wait_physics_frames(2)
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.go_tick = manager.tick
	assert_true(manager.teams.are_teammates(0, 1))
	_place_along(manager, 0, 30.0, -0.3)
	_place_along(manager, 1, 30.0, 0.3)
	manager.step()
	assert_gt(manager.contacts, 0, "teammates still collide physically")


func test_bots_do_not_aim_at_or_hold_items_for_teammate() -> void:
	var slots: Array[PlayerSlot] = [
		PlayerSlot.bot(0, Lab.HARD, "Tireur"),
		PlayerSlot.bot(1, Lab.HARD, "Partenaire"),
		PlayerSlot.bot(2, Lab.HARD, "Ennemi"),
		PlayerSlot.bot(3, Lab.HARD, "Ennemi2"),
	]
	_race = Lab.build(self, slots, 31, Lab.ITEMS, Lab.CIRCUIT)
	var manager := _race.manager
	manager.duo_enabled = true
	await wait_physics_frames(2)
	manager.start_race(1)
	manager.phase = RaceManager.Phase.RACING
	manager.go_tick = manager.tick

	var bot := slots[0].input_source as BotInputSource
	# Place teammate 1 directly ahead (12 m) and behind (-6 m), enemies far away.
	_place_along(manager, 0, 50.0, 0.0)
	_place_along(manager, 1, 62.0, 0.0)
	_place_along(manager, 2, 240.0, 0.0)
	_place_along(manager, 3, 250.0, 0.0)
	assert_false(bot._moment_has_come(PROJECTILE), "bot does not aim forward projectile at teammate")
	assert_false(bot._rear_shot_pays(PROJECTILE), "bot does not aim rear shot at teammate")

	# Teammate right behind -> bot does not trigger Wall for teammate.
	_place_along(manager, 1, 44.0, 0.0)
	assert_false(bot._moment_has_come(WALL), "bot does not drop Wall for teammate following behind")

	# Move enemy 2 ahead in line -> now bot fires forward projectile!
	_place_along(manager, 2, 65.0, 0.0)
	assert_true(bot._moment_has_come(PROJECTILE), "bot aims forward projectile at enemy")


func test_duo_race_determinism_and_identical_replay() -> void:
	var slots_a := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots_a.size():
		slots_a[i].character = NOCTAMBULE
	_race = Lab.build(self, slots_a, 77, Lab.ITEMS, Lab.CIRCUIT)
	_race.manager.duo_enabled = true
	var recorder := ReplayRecorder.new()
	await wait_physics_frames(2)
	_race.manager.start_race(1)
	recorder.begin(_race.manager, [], Lab.ITEMS.resource_path)
	var finished_a := _race.run(95.0)
	assert_true(finished_a, "Duo 8-bot race finishes")
	var hash_a := RaceReplay.state_fingerprint(_race.manager)
	var standings_a := _race.manager.progress.standings.duplicate()
	var replay := recorder.build_replay()
	assert_true(replay.duo_enabled)
	_race.dispose()
	_race = null

	# Same seed -> identical Duo race.
	var slots_b := Lab.bots(8, Lab.MEDIUM)
	for i: int in slots_b.size():
		slots_b[i].character = NOCTAMBULE
	_race = Lab.build(self, slots_b, 77, Lab.ITEMS, Lab.CIRCUIT)
	_race.manager.duo_enabled = true
	await wait_physics_frames(2)
	_race.manager.start_race(1)
	_race.run(95.0)
	assert_eq(RaceReplay.state_fingerprint(_race.manager), hash_a, "same seed yields identical Duo race")
	assert_eq(_race.manager.progress.standings, standings_a)
	_race.dispose()
	_race = null

	# Replay playback -> identical state fingerprint.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var save_res := replay.save_in_dir(TEST_DIR)
	assert_true(bool(save_res["ok"]))
	var loaded := RaceReplay.load_file(String(save_res["path"]))
	assert_true(loaded.ok)
	assert_true(loaded.replay.duo_enabled)

	var r_slots := loaded.replay.build_slots()
	_race = Lab.build(self, r_slots, loaded.replay.race_seed, loaded.replay.build_item_rules(),
			loaded.replay.track_def())
	_race.manager.duo_enabled = loaded.replay.duo_enabled
	await wait_physics_frames(2)
	_race.manager.tick = loaded.replay.start_tick
	_race.manager.start_race(loaded.replay.laps, loaded.replay.race_seed)
	while _race.manager.tick < loaded.replay.end_tick:
		_race.manager.step()
	var verification := loaded.replay.verify(_race.manager)
	assert_true(bool(verification["identical"]), "Duo replay verifies identical")
