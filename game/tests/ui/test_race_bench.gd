extends GutTest

const SESSION := preload("res://ui/race_session.tscn")


func test_default_options_cover_the_twelve_scenarios_in_under_fifteen_minutes() -> void:
	var options := RaceBenchOptions.parse(PackedStringArray(["banc"]))
	assert_eq(options.error, "")
	assert_eq(options.scenarios.size(), 12)
	assert_eq(options.seconds, 60.0)
	assert_eq(options.warmup, 3.0)
	var total := options.scenarios.size() * (options.seconds + options.warmup + RaceManager.COUNTDOWN_TIME)
	assert_lt(total, 900.0)
	var combinations: Array[String] = []
	for scenario: RaceBenchOptions.Scenario in options.scenarios:
		var key := "%s/%d/%d" % [scenario.track, scenario.karts, scenario.quality]
		assert_false(combinations.has(key))
		combinations.append(key)


func test_filters_timings_and_launch_identifier() -> void:
	var options := RaceBenchOptions.parse(PackedStringArray([
		"banc", "id=adb_123", "circuit=limites", "karts=12", "qualite=moyenne", "duree=0.25", "chauffe=0",
	]))
	assert_eq(options.error, "")
	assert_eq(options.run_id, "adb_123")
	assert_eq(options.seconds, 0.25)
	assert_eq(options.warmup, 0.0)
	assert_eq(options.scenarios.size(), 1)
	assert_eq(options.scenarios[0].track, "limites")
	assert_eq(options.scenarios[0].karts, 12)
	assert_eq(options.scenarios[0].quality, GraphicsQuality.Level.MEDIUM)


func test_invalid_options_do_not_start_any_races() -> void:
	for argument: String in ["circuit=angles", "karts=10", "qualite=low", "duree=0",
			"duree=nan", "duree=601", "chauffe=-1", "chauffe=61", "inconnu=2", "karts", "id=../banc"]:
		var options := RaceBenchOptions.parse(PackedStringArray(["banc", argument]))
		assert_ne(options.error, "", argument)
		assert_eq(options.scenarios.size(), 0, argument)
	var duplicate := RaceBenchOptions.parse(PackedStringArray(["banc", "karts=8", "karts=12"]))
	assert_ne(duplicate.error, "")
	assert_false(RaceBenchOptions.requested(PackedStringArray()))
	assert_false(RaceBenchOptions.requested(PackedStringArray(["capture", "banc"])))


func test_two_short_races_follow_the_first_bot_and_write_two_csv_rows() -> void:
	var bench := RaceBench.new()
	bench.quit_on_finish = false
	bench.output_dir = "user://tests_banc_%d" % OS.get_process_id()
	add_child_autofree(bench)
	var rosters: Array[int] = []
	bench.scenario_started.connect(func(session: Node3D) -> void:
		var manager := session.get("race_manager") as RaceManager
		rosters.append(manager.kart_count())
		assert_eq(manager.local_human_count(), 0)
		assert_eq(manager.race_seed, 1)
		assert_eq(manager.track.definition.resource_path, "res://tracks/circuit_limites.tres")
		assert_eq(manager.items.rules.resource_path, "res://items/regles/entre_amis.tres")
		assert_eq(manager.phase, RaceManager.Phase.COUNTDOWN)
		for slot: PlayerSlot in manager.slots:
			assert_eq(slot.kind, PlayerSlot.Kind.BOT)
			assert_same((slot.input_source as BotInputSource).skill, load("res://input/bots/moyen.tres"))
		var camera := session.get("camera") as ChaseCamera
		var hud := session.get("hud") as DrivingHud
		var race_hud := session.get("race_hud") as RaceHud
		assert_same(camera.target, manager.karts[0])
		assert_same(hud.kart, manager.karts[0])
		assert_eq(race_hud.player_index, 0)
	)
	bench.launch(PackedStringArray(["banc", "circuit=limites", "qualite=basse", "duree=0.25", "chauffe=0.1"]))
	var completed: bool = await wait_for_signal(bench.finished, 30.0)
	assert_true(completed, "both scenarios finish")
	if not completed:
		return
	var completion: Array = get_signal_parameters(bench, "finished")
	assert_eq(completion[0], 0)
	assert_eq(rosters, [8, 12])
	var path := String(completion[1])
	var file := FileAccess.open(path, FileAccess.READ)
	assert_not_null(file)
	if file == null:
		return
	var columns := file.get_csv_line()
	assert_eq(columns, RaceBench.COLUMNS.split(","))
	for count: int in rosters:
		var row := file.get_csv_line()
		assert_eq(row.size(), columns.size())
		if row.size() != columns.size():
			break
		assert_eq(row[0], "limites")
		assert_eq(row[1].to_int(), count)
		assert_eq(row[2], "basse")
		assert_gt(row[columns.find("ips")].to_float(), 0.0)
		assert_gt(row[columns.find("images")].to_int(), 1)
		assert_gt(row[columns.find("ticks")].to_int(), 0)
		assert_gt(row[columns.find("simulation_ms_tick")].to_float(), 0.0)
		var measured := 0.0
		for part: String in ["entrees_bots", "karts", "contacts", "prise", "progression",
				"aspiration", "signaux", "reste"]:
			var value := row[columns.find(part + "_ms_tick")].to_float()
			assert_gte(value, 0.0, part)
			measured += value
		assert_almost_eq(measured, row[columns.find("simulation_ms_tick")].to_float(), 0.02)
		assert_gt(row[columns.find("bots_localisation_ms_tick")].to_float(), 0.0)
		assert_gt(row[columns.find("bots_trajectoire_ms_tick")].to_float(), 0.0)
		assert_gt(row[columns.find("karts_rayons_ms_tick")].to_float(), 0.0)
		assert_gt(row[columns.find("karts_jolt_ms_tick")].to_float(), 0.0)
		assert_lt(row[columns.find("karts_rayons_ms_tick")].to_float(),
				row[columns.find("karts_ms_tick")].to_float())
		assert_gte(row[columns.find("p95_ms")].to_float(), row[columns.find("mediane_ms")].to_float())
		assert_gte(row[columns.find("p99_ms")].to_float(), row[columns.find("p95_ms")].to_float())
		assert_gte(row[columns.find("pire_ms")].to_float(), row[columns.find("p99_ms")].to_float())
		assert_gte(row[columns.find("pire_s_course")].to_float(), 0.1)
		assert_gte(row[columns.find("images_gt_33_ms")].to_int(), row[columns.find("images_gt_50_ms")].to_int())
	assert_eq(file.get_position(), file.get_length(), "one header and exactly two results")
	file.close()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(bench.output_dir)


func test_the_main_scene_without_banc_keeps_its_normal_startup() -> void:
	var session := SESSION.instantiate() as Node3D
	session.set("touch_enabled", false)
	session.set("race_settings_path", "")
	session.set("gauge_settings_path", "")
	session.set("kart_settings_path", "")
	session.set("camera_settings_path", "")
	session.set("sound_settings_path", "")
	session.set("quality_settings_path", "")
	session.set("profile_path", "")
	autofree(session)
	get_tree().root.add_child(session)
	var manager := session.get("race_manager") as RaceManager
	var join := session.get("join") as JoinScreen
	var main_menu := session.get("main_menu") as MainMenu
	assert_not_null(join)
	assert_not_null(main_menu)
	assert_true(main_menu.visible, "the main menu opens first on a real launch")
	assert_false(join.visible)
	assert_false(manager.running)
	assert_eq(manager.kart_count(), 8)
	assert_eq(manager.local_human_count(), 1)
	assert_true(manager.slots[7].is_local_human())
