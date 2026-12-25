extends GutTest
## Graphics quality presets (Low / Medium / High) and performance readout
## toggles (F3 and touch double-tap): display-only settings, platform defaults,
## persistence, 2-player split screen, and bit-identical simulation.

const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const RAIN: ItemDef = preload("res://tests/fixtures/pluie_route.tres")
const NIGHT: PowerDef = preload("res://abilities/ultis/nuit_noire.tres")
const DRUNK: PowerDef = preload("res://abilities/ultis/ivresse.tres")
const INK: ItemDef = preload("res://items/objets/encre.tres")

const TEST_QUALITY := "user://test_qualite_reglages.cfg"
const TEST_KART := "user://test_qualite_kart.tres"
const TEST_CAMERA := "user://test_qualite_camera.cfg"
const TEST_GAUGE := "user://test_qualite_jauge.tres"
const TEST_SOUND := "user://test_qualite_son.cfg"


func after_each() -> void:
	var root_vp := get_tree().root
	if root_vp != null:
		GraphicsQuality.reset_compositor_viewport(root_vp)
	for path: String in [TEST_QUALITY, TEST_KART, TEST_CAMERA, TEST_GAUGE, TEST_SOUND]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _session(players: int = 1, level: int = 1, laps: int = 0, touch: bool = false,
		platform: String = "Windows", quality_path: String = TEST_QUALITY) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	var sources: Array[InputSource] = []
	if not touch:
		for _p: int in players:
			sources.append(InputSource.new())
		session.set("player_sources", sources)
	session.set("kart_settings_path", TEST_KART)
	session.set("camera_settings_path", TEST_CAMERA)
	session.set("gauge_settings_path", TEST_GAUGE)
	session.set("sound_settings_path", TEST_SOUND)
	session.set("quality_settings_path", quality_path)
	session.set("race_settings_path", "user://absent_reglages_course.cfg")
	session.set("touch_enabled", touch)
	session.set("platform_name", platform)
	session.set("level", level)
	session.set("laps", laps)
	add_child_autofree(session)
	return session


func _find_visual(kart: Kart) -> KartVisual:
	for child: Node in kart.get_children():
		if child is KartVisual:
			return child as KartVisual
	return null


func _touch_press(position: Vector2, pressed: bool, index: int = 0) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	return event


func _key_f3() -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F3
	key.keycode = KEY_F3
	key.pressed = true
	return key


func test_three_levels_apply_expected_settings_to_view_and_effects() -> void:
	var session := _session(1, 1, 0, false, "Windows")
	var tuning: TuningPanel = session.get("tuning")
	var sun: DirectionalLight3D = session.get("_sun")
	var camera: ChaseCamera = session.get("camera")
	var clouds_view: CloudsView = session.get_node("Nuages")
	var manager: RaceManager = session.get("race_manager")
	var views: Array[PlayerView] = []
	views.assign(session.get("views"))
	var view := views[0]
	var player_slot := int(session.get("player_index"))
	var kart := manager.karts[player_slot]
	var visual := _find_visual(kart)
	var vp := session.get_viewport()

	# High (PC default)
	assert_eq(int(session.get("quality_level")), GraphicsQuality.Level.HIGH)
	assert_almost_eq(vp.scaling_3d_scale, 1.0, 1e-5)
	assert_eq(vp.msaa_3d, Viewport.MSAA_4X)
	assert_true(sun.shadow_enabled)
	assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	assert_almost_eq(sun.directional_shadow_max_distance, 80.0, 1e-4)
	assert_almost_eq(camera.far, 4000.0, 1e-3)
	assert_eq(clouds_view.quality_level(), GraphicsQuality.Level.HIGH)
	assert_eq(visual.quality_level(), GraphicsQuality.Level.HIGH)
	assert_false(view.screen_effects.lightweight_overlays)

	# Spawn a wet road cloud, slipstream and ulti overlays to check effect scaling.
	manager.stop()
	manager.phase = RaceManager.Phase.RACING
	var cloud := manager.powers.add_cloud(RAIN.cloud(), RAIN, 0, player_slot)
	manager.tick = cloud.wet_tick + 1
	await wait_physics_frames(2)
	var show: CloudsView.CloudShow = clouds_view._shows[cloud]
	assert_gt(show.rains.size(), 0)
	assert_eq(show.rains[0].amount, 30)
	assert_true(show.rains[0].emitting)
	assert_true(show.rains[0].visible)

	# Switch to Medium
	tuning.quality_buttons[GraphicsQuality.Level.MEDIUM].pressed.emit()
	assert_eq(int(session.get("quality_level")), GraphicsQuality.Level.MEDIUM)
	assert_almost_eq(vp.scaling_3d_scale, 0.8, 1e-5)
	assert_eq(vp.msaa_3d, Viewport.MSAA_2X)
	assert_true(sun.shadow_enabled)
	assert_eq(sun.directional_shadow_mode, DirectionalLight3D.SHADOW_ORTHOGONAL)
	assert_almost_eq(sun.directional_shadow_max_distance, 45.0, 1e-4)
	assert_almost_eq(camera.far, 450.0, 1e-3)
	assert_eq(show.rains[0].amount, 15, "particles halved in Medium")
	assert_true(show.rains[0].emitting)
	assert_false(view.screen_effects.lightweight_overlays)

	# Activate slipstream & ulti screen marks (Night, Drunk, Ink)
	kart.state.slipstream_ticks = Slipstream.FULL_TICKS
	manager.powers.fire(0, NIGHT)
	manager.powers.fire(0, DRUNK)
	manager.powers.strike(player_slot, RacePowers.Strike.new(0, INK, INK.effects[0]))
	BlackNightEffect.on_kart(kart).ticks_left -= Simulation.ticks(BlackNightEffect.FADE_IN_TIME)
	await wait_physics_frames(2)
	view.screen_effects._process(0.0)
	assert_true(visual.is_showing_slipstream())
	assert_true((visual.get_node("Sillage3") as MeshInstance3D).visible)
	assert_true(visual.are_headlights_on())
	assert_not_null(view.night_mask.material_override)
	assert_not_null(view.screen_effects._drunk.material)
	assert_not_null(view.screen_effects._vision.material)
	assert_eq(view.screen_effects.night_darkness, 0.90)
	assert_false(view.screen_effects._vision.visible)

	# Switch to Low
	tuning.quality_buttons[GraphicsQuality.Level.LOW].pressed.emit()
	await wait_physics_frames(2)
	view.screen_effects._process(0.0)
	assert_eq(int(session.get("quality_level")), GraphicsQuality.Level.LOW)
	assert_almost_eq(vp.scaling_3d_scale, 0.6, 1e-5)
	assert_eq(vp.msaa_3d, Viewport.MSAA_DISABLED)
	assert_false(sun.shadow_enabled)
	assert_almost_eq(camera.far, 250.0, 1e-3)
	assert_false(show.rains[0].emitting, "rain particles turned off in Low")
	assert_false(show.rains[0].visible)
	assert_true((visual.get_node("Sillage1") as MeshInstance3D).visible)
	assert_true((visual.get_node("Sillage2") as MeshInstance3D).visible)
	assert_false((visual.get_node("Sillage3") as MeshInstance3D).visible, "only 2 streaks in Low")
	assert_false((visual.get_node("Sillage4") as MeshInstance3D).visible)
	assert_eq(visual._slipstream_material.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED)
	assert_true(visual.are_headlights_on(), "a local victim keeps a headlight even in Low")
	assert_true(view.screen_effects.lightweight_overlays)
	assert_true(view.night_mask.visible)
	assert_false(view.screen_effects._drunk.visible, "Drunk cannot tint the view during the night hold")
	assert_false(view.screen_effects._drunk_background.visible)
	assert_false(view.screen_effects._vision.visible)
	BlackNightEffect.on_kart(kart).ticks_left = 45
	view._process(0.0)
	view.screen_effects._process(0.0)
	var mask := view.night_mask.material_override as ShaderMaterial
	assert_almost_eq(float(mask.get_shader_parameter(&"darkness")), 0.45, 0.03)
	assert_true(view.screen_effects._drunk.visible)
	assert_null(view.screen_effects._drunk.material, "Drunk uses flat tint without BackBufferCopy in Low")
	assert_true(view.screen_effects._vision.visible)
	assert_null(view.screen_effects._vision.material, "Ink uses flat tint in Low")


func test_quality_choice_is_saved_and_read_back() -> void:
	var first := _session(1, 1, 0, false, "Windows")
	var tuning: TuningPanel = first.get("tuning")
	tuning.set_quality(GraphicsQuality.Level.LOW)
	tuning.save()
	assert_true(FileAccess.file_exists(TEST_QUALITY))
	assert_eq(TuningStore.load_quality(TEST_QUALITY, "Windows"), GraphicsQuality.Level.LOW)

	tuning.reset_to_defaults()
	assert_eq(int(first.get("quality_level")), GraphicsQuality.Level.HIGH, "reset returns to PC default")
	assert_true(tuning.quality_buttons[GraphicsQuality.Level.HIGH].button_pressed)
	assert_eq(TuningStore.load_quality(TEST_QUALITY, "Windows"), GraphicsQuality.Level.LOW,
			"reset does not overwrite saved file before Save")
	first.free()

	var second := _session(1, 1, 0, false, "Windows")
	var second_tuning: TuningPanel = second.get("tuning")
	assert_eq(int(second.get("quality_level")), GraphicsQuality.Level.LOW, "saved level restored on startup")
	assert_true(second_tuning.quality_buttons[GraphicsQuality.Level.LOW].button_pressed)
	assert_almost_eq(second.get_viewport().scaling_3d_scale, 0.6, 1e-5)


func test_platform_default_is_high_on_pc_and_medium_on_android() -> void:
	assert_eq(GraphicsQuality.default_level("Windows"), GraphicsQuality.Level.HIGH)
	assert_eq(GraphicsQuality.default_level("Linux"), GraphicsQuality.Level.HIGH)
	assert_eq(GraphicsQuality.default_level("macOS"), GraphicsQuality.Level.HIGH)
	assert_eq(GraphicsQuality.default_level("Android"), GraphicsQuality.Level.MEDIUM)

	var pc := _session(1, 1, 0, false, "Windows", "user://absent_pc_qualite.cfg")
	assert_eq(int(pc.get("quality_level")), GraphicsQuality.Level.HIGH)
	assert_almost_eq(pc.get_viewport().scaling_3d_scale, 1.0, 1e-5)
	pc.free()

	var android := _session(1, 1, 0, true, "Android", "user://absent_android_qualite.cfg")
	assert_eq(int(android.get("quality_level")), GraphicsQuality.Level.MEDIUM)
	assert_almost_eq(android.get_viewport().scaling_3d_scale, 0.8, 1e-5)
	assert_eq((android.get("_sun") as DirectionalLight3D).directional_shadow_mode,
			DirectionalLight3D.SHADOW_ORTHOGONAL)
	assert_almost_eq((android.get("camera") as ChaseCamera).far, 450.0, 1e-3)
	assert_true((android.get("tuning") as TuningPanel).quality_buttons[GraphicsQuality.Level.MEDIUM].button_pressed)


func test_split_screen_two_players_applies_render_scale_to_each_view() -> void:
	var session := _session(2, 1, 0, false, "Windows")
	var tuning: TuningPanel = session.get("tuning")
	var views: Array[PlayerView] = []
	views.assign(session.get("views"))
	assert_eq(views.size(), 2)

	for level: int in [GraphicsQuality.Level.LOW, GraphicsQuality.Level.MEDIUM, GraphicsQuality.Level.HIGH]:
		tuning.set_quality(level)
		assert_almost_eq(session.get_viewport().scaling_3d_scale, 1.0, 1e-5,
				"root compositor stays 1:1 in split screen")
		for player: int in 2:
			var view := views[player]
			assert_not_null(view.viewport)
			assert_almost_eq(view.viewport.scaling_3d_scale, GraphicsQuality.render_scale(level), 1e-5,
					"player %d viewport gets render scale" % (player + 1))
			assert_eq(view.viewport.msaa_3d, GraphicsQuality.msaa_mode(level))
			assert_almost_eq(view.camera.far, GraphicsQuality.far_distance(level), 1e-3)
			assert_eq(view.screen_effects.lightweight_overlays, level == GraphicsQuality.Level.LOW)


func _run_bot_race_fingerprint(quality: int) -> Dictionary:
	var session: Node3D = SESSION.instantiate()
	var bot_sources: Array[InputSource] = [BotInputSource.new(SessionScript.SKILLS[1])]
	session.set("player_sources", bot_sources)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("quality_settings_path", "user://absent_reglages_qualite.cfg")
	session.set("race_settings_path", "user://absent_reglages_course.cfg")
	session.set("quality_level", quality)
	session.set("slipstream_enabled", true)
	session.set("touch_enabled", false)
	session.set("level", 1)
	session.set("laps", 1)
	add_child(session)
	var manager: RaceManager = session.get("race_manager")
	manager.stop()
	await wait_physics_frames(2)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(90.0):
		manager.step()
	var result := {
		"finished": manager.phase == RaceManager.Phase.FINISHED,
		"tick": manager.tick,
		"standings": manager.progress.standings.duplicate(),
		"finish_times": manager.progress.finish_times.duplicate(),
		"hash": RaceReplay.state_fingerprint(manager),
	}
	session.free()
	return result


func test_bot_race_is_identical_in_low_and_high_quality() -> void:
	var low: Dictionary = await _run_bot_race_fingerprint(GraphicsQuality.Level.LOW)
	var high: Dictionary = await _run_bot_race_fingerprint(GraphicsQuality.Level.HIGH)
	assert_true(bool(low["finished"]), "Low quality race finished")
	assert_true(bool(high["finished"]), "High quality race finished")
	assert_eq(low["tick"], high["tick"])
	assert_eq(low["standings"], high["standings"])
	assert_eq(low["finish_times"], high["finish_times"])
	assert_eq(low["hash"], high["hash"], "bit-identical simulation fingerprint")


func test_performance_overlay_toggles_with_f3_in_full_and_split_screen_and_with_touch_gesture() -> void:
	# 1. PC full screen: F3 opens and closes, and displays FPS, ms/frame and simu ms/tick.
	var pc := _session(1, 1, 0, false, "Windows")
	var hud: DrivingHud = pc.get("hud")
	assert_false(hud.is_showing_performance(), "hidden at start on PC")
	hud._unhandled_input(_key_f3())
	assert_true(hud.is_showing_performance(), "F3 opens performance display")
	hud._process(1.0 / 60.0)
	assert_string_contains(hud._performance.text, "i/s")
	assert_string_contains(hud._performance.text, "ms/img")
	assert_string_contains(hud._performance.text, "Simu :")
	assert_string_contains(hud._performance.text, "ms/tick")
	hud._unhandled_input(_key_f3())
	assert_false(hud.is_showing_performance(), "F3 closes performance display")
	pc.free()

	# 2. Split screen 2 players: F3 toggles player 1's view and scales font for readability.
	var split := _session(2, 1, 0, false, "Windows")
	var views: Array[PlayerView] = []
	views.assign(split.get("views"))
	assert_false(views[0].hud.is_showing_performance())
	assert_gt(views[0].hud._performance.get_theme_font_size("font_size"), 18,
			"performance text enlarged against text_scale in split screen")
	views[0]._unhandled_input(_key_f3())
	assert_true(views[0].hud.is_showing_performance(), "F3 routed into view 1 opens it")
	await wait_process_frames(2)
	var performance_box := views[0].hud._performance.get_rect()
	var gauge_box := views[0].race_hud._gauge.get_rect()
	assert_gt(performance_box.position.y, gauge_box.end.y, "performance readout sits below the ulti gauge")
	views[0]._unhandled_input(_key_f3())
	assert_false(views[0].hud.is_showing_performance(), "F3 routed into view 1 closes it")
	split.free()

	# 3. Phone touch gesture: starts visible, double-tap top-left closes then reopens.
	var phone := _session(1, 1, 0, true, "Android")
	var phone_hud: DrivingHud = phone.get("hud")
	var controls: TouchControls = phone.get("touch_controls")
	assert_true(phone_hud.is_showing_performance(), "shown at start on touch screens")
	# Single tap does not toggle.
	controls._input(_touch_press(Vector2(80.0, 60.0), true))
	controls._input(_touch_press(Vector2(80.0, 60.0), false))
	assert_true(phone_hud.is_showing_performance())
	# Second tap in top-left zone toggles off.
	controls._input(_touch_press(Vector2(90.0, 65.0), true))
	controls._input(_touch_press(Vector2(90.0, 65.0), false))
	assert_false(phone_hud.is_showing_performance(), "double-tap top-left closes on phone")
	# Double-tap outside the top-left zone (center screen) does nothing.
	for _t: int in 2:
		controls._input(_touch_press(Vector2(640.0, 360.0), true))
		controls._input(_touch_press(Vector2(640.0, 360.0), false))
	assert_false(phone_hud.is_showing_performance())
	# Double-tap top-left again reopens.
	for _t: int in 2:
		controls._input(_touch_press(Vector2(85.0, 55.0), true))
		controls._input(_touch_press(Vector2(85.0, 55.0), false))
	assert_true(phone_hud.is_showing_performance(), "double-tap top-left reopens on phone")
