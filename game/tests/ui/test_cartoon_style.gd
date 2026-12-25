extends GutTest
## Render style trial "Dessin animé" (30/11): toon shading, outlines, palette,
## golden light, scenery. Display only: the race must stay bit-identical.

const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const TEST_QUALITY := "user://test_style_qualite.cfg"


func after_each() -> void:
	CartoonStyle.apply_to_rendering(CartoonStyle.Style.CLASSIC)
	var root_vp := get_tree().root
	if root_vp != null:
		GraphicsQuality.reset_compositor_viewport(root_vp)
	if FileAccess.file_exists(TEST_QUALITY):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_QUALITY))


func _box(material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = BoxMesh.new()
	instance.material_override = material
	return instance


func _session(style: int, quality: int, bots: bool = false, laps: int = 0) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	var sources: Array[InputSource] = []
	sources.append(BotInputSource.new(SessionScript.SKILLS[1]) if bots else InputSource.new())
	session.set("player_sources", sources)
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("quality_settings_path", TEST_QUALITY)
	session.set("race_settings_path", "user://absent_reglages_course.cfg")
	session.set("quality_level", quality)
	session.set("render_style", style)
	session.set("touch_enabled", false)
	session.set("level", 1)
	session.set("laps", laps)
	return session


func _kart_body_material(kart: Kart) -> StandardMaterial3D:
	for node: Node in kart.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh is BoxMesh and instance.material_override is StandardMaterial3D:
			var material := instance.material_override as StandardMaterial3D
			if material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
					and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				return material
	return null


func test_keys_labels_and_outlines_by_quality() -> void:
	assert_eq(CartoonStyle.from_key("dessin"), CartoonStyle.Style.CARTOON)
	assert_eq(CartoonStyle.from_key(" Actuel "), CartoonStyle.Style.CLASSIC)
	assert_eq(CartoonStyle.from_key("???"), CartoonStyle.DEFAULT_STYLE)
	assert_eq(CartoonStyle.label(CartoonStyle.Style.CARTOON), "Dessin animé")
	assert_false(CartoonStyle.outlines_enabled(CartoonStyle.Style.CARTOON, GraphicsQuality.Level.LOW))
	assert_true(CartoonStyle.outlines_enabled(CartoonStyle.Style.CARTOON, GraphicsQuality.Level.MEDIUM))
	assert_true(CartoonStyle.outlines_enabled(CartoonStyle.Style.CARTOON, GraphicsQuality.Level.HIGH))
	assert_false(CartoonStyle.outlines_enabled(CartoonStyle.Style.CLASSIC, GraphicsQuality.Level.HIGH))
	var outline := CartoonStyle.outline_material(CartoonStyle.Style.CARTOON)
	assert_not_null(outline)
	assert_gte(float(outline.get_shader_parameter(&"width")), 0.004, "pushed thicker cartoon outline")


func test_cartoon_converts_lit_materials_and_classic_restores_them() -> void:
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color(0.8, 0.2, 0.2)
	lit.roughness = 0.8
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var flat := MeshInstance3D.new()
	flat.mesh = ArrayMesh.new()
	var root := Node3D.new()
	var solid_box := _box(lit)
	root.add_child(solid_box)
	root.add_child(_box(glass))
	root.add_child(_box(flame))
	add_child_autofree(root)

	CartoonStyle.apply_to_tree(root, CartoonStyle.Style.CARTOON, true)
	assert_eq(lit.diffuse_mode, BaseMaterial3D.DIFFUSE_TOON)
	assert_eq(lit.specular_mode, BaseMaterial3D.SPECULAR_DISABLED)
	assert_almost_eq(lit.roughness, CartoonStyle.TOON_ROUGHNESS, 1e-6)
	assert_gt(lit.albedo_color.s, 0.75, "colour made more vivid")
	assert_eq(lit.next_pass, CartoonStyle.outline_material(), "solid box outlined")
	assert_eq(glass.diffuse_mode, BaseMaterial3D.DIFFUSE_TOON)
	assert_null(glass.next_pass, "no outline on a see-through material")
	assert_eq(flame.diffuse_mode, BaseMaterial3D.DIFFUSE_BURLEY, "unshaded effects untouched")
	assert_false(CartoonStyle.outlines_suit(ArrayMesh.new()), "no hull on track ribbons")
	assert_false(CartoonStyle.outlines_suit(TorusMesh.new()), "no hull on concave meshes")

	# Applying twice does not make colours drift.
	var once := lit.albedo_color
	CartoonStyle.apply_to_tree(root, CartoonStyle.Style.CARTOON, false)
	assert_eq(lit.albedo_color, once)
	assert_null(lit.next_pass, "outline removed when outlines are off")

	CartoonStyle.apply_to_tree(root, CartoonStyle.Style.CLASSIC, true)
	assert_eq(lit.diffuse_mode, BaseMaterial3D.DIFFUSE_BURLEY)
	assert_eq(lit.albedo_color, Color(0.8, 0.2, 0.2))
	assert_almost_eq(lit.roughness, 0.8, 1e-6)
	assert_null(lit.next_pass)
	flat.free()


func test_track_palette_and_softened_checker() -> void:
	assert_eq(CartoonStyle.vivid(Track.ROAD_COLORS[0]), CartoonStyle.PALETTE[Track.ROAD_COLORS[0]])
	assert_eq(CartoonStyle.vivid(Color(Track.GRASS_COLORS[0], 0.5)).a, 0.5, "alpha kept")
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	image.fill(Track.ROAD_COLORS[0])
	image.fill_rect(Rect2i(0, 0, 32, 32), Track.ROAD_COLORS[1])
	image.fill_rect(Rect2i(32, 32, 32, 32), Track.ROAD_COLORS[1])
	var soft := CartoonStyle.soften_checker(ImageTexture.create_from_image(image)).get_image()
	var light: Color = soft.get_pixel(48, 0)
	var dark: Color = soft.get_pixel(0, 0)
	var mapped: Color = CartoonStyle.PALETTE[Track.ROAD_COLORS[0]]
	assert_almost_eq(light.r, mapped.r, 2.0 / 255.0, "light square takes the cartoon road")
	var before := absf(Track.ROAD_COLORS[0].v - Track.ROAD_COLORS[1].v)
	assert_lt(absf(light.v - dark.v), before, "checker contrast softened")


func test_style_choice_is_saved_next_to_quality() -> void:
	assert_eq(TuningStore.load_style(TEST_QUALITY), CartoonStyle.DEFAULT_STYLE, "default before any save")
	assert_eq(TuningStore.save_quality(GraphicsQuality.Level.LOW, TEST_QUALITY), OK)
	assert_eq(TuningStore.save_style(CartoonStyle.Style.CLASSIC, TEST_QUALITY), OK)
	assert_eq(TuningStore.save_quality(GraphicsQuality.Level.MEDIUM, TEST_QUALITY), OK)
	assert_eq(TuningStore.load_style(TEST_QUALITY), CartoonStyle.Style.CLASSIC, "kept by a later quality save")
	assert_eq(TuningStore.load_quality(TEST_QUALITY, "Windows"), GraphicsQuality.Level.MEDIUM)


func test_bench_style_option() -> void:
	var options := RaceBenchOptions.parse(PackedStringArray(["banc", "circuit=gris", "karts=8",
			"qualite=haute", "style=actuel"]))
	assert_eq(options.error, "")
	assert_eq(options.scenarios.size(), 1)
	assert_eq(options.scenarios[0].style, CartoonStyle.Style.CLASSIC)
	assert_eq(options.scenarios[0].quality_label(), "haute-actuel")
	var plain := RaceBenchOptions.parse(PackedStringArray(["banc", "circuit=gris", "karts=8", "qualite=haute"]))
	assert_eq(plain.scenarios[0].quality_label(), "haute", "default style keeps the CSV label")
	var wrong := RaceBenchOptions.parse(PackedStringArray(["banc", "style=peint"]))
	assert_ne(wrong.error, "")


func test_cartoon_session_light_karts_scenery_and_menu_switch() -> void:
	var session := _session(CartoonStyle.Style.CARTOON, GraphicsQuality.Level.HIGH)
	add_child_autofree(session)
	await wait_process_frames(2)
	var environment: Environment = session.get("_environment")
	var sun: DirectionalLight3D = session.get("_sun")
	var palette := CartoonStyle.day_palette(CartoonStyle.Style.CARTOON)
	assert_eq(environment.tonemap_mode, Environment.TONE_MAPPER_LINEAR)
	assert_eq(sun.light_color, palette["sun_color"], "golden sun")
	assert_almost_eq(sun.light_energy, float(palette["sun_energy"]), 1e-4)
	var karts: Array[Kart] = session.get("karts")
	var body := _kart_body_material(karts[0])
	assert_not_null(body)
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_TOON)
	assert_eq(body.next_pass, CartoonStyle.outline_material(), "outlined in High")

	var track: Track = session.get("track")
	# The grey circuit is dressed as the pirate island (tests/tracks/test_pirate_decor.gd).
	var decor := track.get_node_or_null("Decor") as PirateDecor
	assert_not_null(decor, "scenery built")
	assert_gt(decor.get_child_count(), 5)
	assert_eq(decor.find_children("*", "CollisionObject3D", true, false).size(), 0, "no collision")

	var tuning: TuningPanel = session.get("tuning")
	assert_eq(tuning.style_description.text, CartoonStyle.description(CartoonStyle.Style.CARTOON))
	tuning.set_quality(GraphicsQuality.Level.LOW)
	assert_null(body.next_pass, "no outlines in Low")
	tuning.style_buttons[CartoonStyle.Style.CLASSIC].pressed.emit()
	assert_eq(session.get("render_style"), CartoonStyle.Style.CLASSIC)
	assert_eq(tuning.style_description.text, CartoonStyle.description(CartoonStyle.Style.CLASSIC))
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_BURLEY, "classic look restored")
	assert_eq(environment.tonemap_mode, Environment.TONE_MAPPER_FILMIC)
	assert_false(decor.visible, "scenery hidden in the classic style")


func test_toy_style_glossy_plastic_clearcoat_and_restore() -> void:
	assert_eq(CartoonStyle.from_key("jouet"), CartoonStyle.Style.TOY)
	var options := RaceBenchOptions.parse(PackedStringArray(["banc", "circuit=gris", "karts=8",
			"qualite=haute", "style=jouet"]))
	assert_eq(options.error, "")
	assert_eq(options.scenarios[0].style, CartoonStyle.Style.TOY)
	assert_eq(options.scenarios[0].quality_label(), "haute-jouet")

	var session := _session(CartoonStyle.Style.TOY, GraphicsQuality.Level.HIGH)
	add_child_autofree(session)
	await wait_process_frames(2)
	var environment: Environment = session.get("_environment")
	assert_eq(environment.tonemap_mode, Environment.TONE_MAPPER_ACES)
	assert_eq(environment.reflected_light_source, Environment.REFLECTION_SOURCE_BG)
	assert_true(environment.glow_enabled, "toy specular highlight bloom enabled in High")
	var karts: Array[Kart] = session.get("karts")
	var body := _kart_body_material(karts[0])
	assert_not_null(body)
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_BURLEY)
	assert_almost_eq(body.roughness, CartoonStyle.TOY_ROUGHNESS, 1e-5)
	assert_true(body.clearcoat_enabled, "clearcoat varnish active in High")
	assert_null(body.next_pass, "no dark outline in toy style")

	var tuning: TuningPanel = session.get("tuning")
	tuning.set_quality(GraphicsQuality.Level.LOW)
	assert_false(body.clearcoat_enabled, "clearcoat dropped in Low")
	assert_false(environment.glow_enabled, "glow dropped in Low")

	tuning.style_buttons[CartoonStyle.Style.CARTOON].pressed.emit()
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_TOON, "clean switch Toy -> Cartoon")
	tuning.style_buttons[CartoonStyle.Style.CLASSIC].pressed.emit()
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_BURLEY)
	assert_almost_eq(body.roughness, 0.8, 1e-5)
	assert_false(body.clearcoat_enabled)
	assert_null(body.next_pass)


func test_comics_style_thick_outlines_halftone_overlay_and_restore() -> void:
	assert_eq(CartoonStyle.from_key("bd"), CartoonStyle.Style.COMICS)
	assert_true(CartoonStyle.outlines_enabled(CartoonStyle.Style.COMICS, GraphicsQuality.Level.HIGH))
	assert_false(CartoonStyle.outlines_enabled(CartoonStyle.Style.COMICS, GraphicsQuality.Level.LOW))
	var outline := CartoonStyle.outline_material(CartoonStyle.Style.COMICS)
	assert_not_null(outline)
	assert_gt(float(outline.get_shader_parameter(&"width")),
			float(CartoonStyle.outline_material(CartoonStyle.Style.CARTOON).get_shader_parameter(&"width")),
			"comics outline thicker than cartoon")

	var session := _session(CartoonStyle.Style.COMICS, GraphicsQuality.Level.HIGH)
	add_child_autofree(session)
	await wait_process_frames(2)
	var karts: Array[Kart] = session.get("karts")
	var body := _kart_body_material(karts[0])
	assert_not_null(body)
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_TOON)
	assert_eq(body.next_pass, outline)
	var views: Array[PlayerView] = []
	views.assign(session.get("views"))
	assert_true(views[0].screen_effects._style_rect.visible, "comics halftone shader active in High")
	assert_same(views[0].screen_effects._style_material.shader, CartoonStyle.COMICS_OVERLAY_SHADER)

	var tuning: TuningPanel = session.get("tuning")
	tuning.set_quality(GraphicsQuality.Level.LOW)
	assert_null(body.next_pass, "comics outline dropped in Low")
	assert_false(views[0].screen_effects._style_rect.visible, "comics screen shader dropped in Low")

	tuning.style_buttons[CartoonStyle.Style.CLASSIC].pressed.emit()
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_BURLEY)
	assert_null(body.next_pass)
	assert_false(views[0].screen_effects._style_rect.visible)


func test_watercolor_style_washed_palette_paper_overlay_and_restore() -> void:
	assert_eq(CartoonStyle.from_key("aquarelle"), CartoonStyle.Style.WATERCOLOR)
	assert_false(CartoonStyle.outlines_enabled(CartoonStyle.Style.WATERCOLOR, GraphicsQuality.Level.HIGH))

	var session := _session(CartoonStyle.Style.WATERCOLOR, GraphicsQuality.Level.HIGH)
	add_child_autofree(session)
	await wait_process_frames(2)
	var karts: Array[Kart] = session.get("karts")
	var body := _kart_body_material(karts[0])
	assert_not_null(body)
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_LAMBERT_WRAP)
	assert_eq(body.specular_mode, BaseMaterial3D.SPECULAR_DISABLED)
	assert_almost_eq(body.roughness, CartoonStyle.WATERCOLOR_ROUGHNESS, 1e-5)
	assert_lt(body.albedo_color.s, 0.72, "washed pastel saturation")
	assert_null(body.next_pass)
	var views: Array[PlayerView] = []
	views.assign(session.get("views"))
	assert_true(views[0].screen_effects._style_rect.visible, "watercolor paper and bleed active in High")
	assert_same(views[0].screen_effects._style_material.shader, CartoonStyle.WATERCOLOR_OVERLAY_SHADER)

	var tuning: TuningPanel = session.get("tuning")
	tuning.set_quality(GraphicsQuality.Level.LOW)
	assert_false(views[0].screen_effects._style_rect.visible, "watercolor shader dropped in Low")

	tuning.style_buttons[CartoonStyle.Style.CLASSIC].pressed.emit()
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_BURLEY)
	assert_almost_eq(body.roughness, 0.8, 1e-5)
	assert_false(views[0].screen_effects._style_rect.visible)


func test_clay_style_matte_bump_studio_dof_and_restore() -> void:
	assert_eq(CartoonStyle.from_key("argile"), CartoonStyle.Style.CLAY)
	assert_false(CartoonStyle.outlines_enabled(CartoonStyle.Style.CLAY, GraphicsQuality.Level.HIGH))

	var session := _session(CartoonStyle.Style.CLAY, GraphicsQuality.Level.HIGH)
	add_child_autofree(session)
	await wait_process_frames(2)
	var world: WorldEnvironment = session.get("_world")
	assert_not_null(world.camera_attributes, "maquette DOF blur enabled in High")
	assert_true((world.camera_attributes as CameraAttributesPractical).dof_blur_far_enabled)
	var karts: Array[Kart] = session.get("karts")
	var body := _kart_body_material(karts[0])
	assert_not_null(body)
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_LAMBERT_WRAP)
	assert_almost_eq(body.roughness, CartoonStyle.CLAY_ROUGHNESS, 1e-5)
	assert_true(body.normal_enabled, "clay bump normal map active in High")
	assert_same(body.normal_texture, CartoonStyle.clay_normal_texture())
	assert_true(body.uv1_triplanar)

	var tuning: TuningPanel = session.get("tuning")
	tuning.set_quality(GraphicsQuality.Level.LOW)
	assert_null(world.camera_attributes, "maquette DOF disabled in Low")
	assert_false(body.normal_enabled, "clay bump disabled in Low")

	tuning.style_buttons[CartoonStyle.Style.CLASSIC].pressed.emit()
	assert_eq(body.diffuse_mode, BaseMaterial3D.DIFFUSE_BURLEY)
	assert_almost_eq(body.roughness, 0.8, 1e-5)
	assert_false(body.normal_enabled)
	assert_false(body.uv1_triplanar)
	assert_null(world.camera_attributes)


func test_neon_style_dark_glow_synthwave_and_restore() -> void:
	assert_eq(CartoonStyle.from_key("neon"), CartoonStyle.Style.NEON)
	assert_true(CartoonStyle.outlines_enabled(CartoonStyle.Style.NEON, GraphicsQuality.Level.HIGH))
	assert_false(CartoonStyle.outlines_enabled(CartoonStyle.Style.NEON, GraphicsQuality.Level.LOW))

	var session := _session(CartoonStyle.Style.NEON, GraphicsQuality.Level.HIGH)
	add_child_autofree(session)
	await wait_process_frames(2)
	var environment: Environment = session.get("_environment")
	assert_true(environment.glow_enabled, "neon halo bloom enabled in High")
	var palette := CartoonStyle.day_palette(CartoonStyle.Style.NEON)
	assert_lt((palette["sky_top"] as Color).v, 0.2, "dark synthwave sky top")
	assert_gt((palette["sky_horizon"] as Color).r, 0.8, "pink/magenta synthwave horizon")

	var karts: Array[Kart] = session.get("karts")
	var body := _kart_body_material(karts[0])
	assert_not_null(body)
	assert_true(body.emission_enabled, "dark neon kart emits accent light")
	assert_lt(body.albedo_color.v, 0.25, "dark synthwave body colour")
	assert_eq(body.next_pass, CartoonStyle.outline_material(CartoonStyle.Style.NEON))

	var track: Track = session.get("track")
	var road_mesh := track.get_node("Route/MeshInstance3D") as MeshInstance3D if track.has_node("Route/MeshInstance3D") else null
	if road_mesh == null:
		for child: Node in track.get_node("Route").get_children():
			if child is MeshInstance3D:
				road_mesh = child as MeshInstance3D
				break
	assert_not_null(road_mesh)
	var road_mat := road_mesh.material_override as StandardMaterial3D
	assert_true(road_mat.emission_enabled)
	assert_eq(road_mat.emission_operator, BaseMaterial3D.EMISSION_OP_MULTIPLY)
	assert_not_null(road_mat.emission_texture, "neon grid emission texture on road")

	var tuning: TuningPanel = session.get("tuning")
	tuning.set_quality(GraphicsQuality.Level.LOW)
	assert_false(environment.glow_enabled, "glow dropped in Low")
	assert_null(body.next_pass, "neon outline dropped in Low")

	tuning.style_buttons[CartoonStyle.Style.CLASSIC].pressed.emit()
	assert_false(body.emission_enabled)
	assert_false(road_mat.emission_enabled)
	assert_eq(road_mat.emission_operator, BaseMaterial3D.EMISSION_OP_ADD)
	assert_null(road_mat.emission_texture)
	assert_null(body.next_pass)


func test_all_styles_round_trip_and_panel_buttons_fit() -> void:
	var session := _session(CartoonStyle.Style.CLASSIC, GraphicsQuality.Level.HIGH)
	add_child_autofree(session)
	await wait_process_frames(2)
	var tuning: TuningPanel = session.get("tuning")
	assert_eq(tuning.style_buttons.size(), CartoonStyle.STYLE_COUNT)
	assert_eq(CartoonStyle.KEYS, ["actuel", "dessin", "jouet", "bd", "aquarelle", "argile", "neon"])
	tuning.toggle()
	await wait_process_frames(2)
	for style: int in CartoonStyle.STYLE_COUNT:
		var btn := tuning.style_buttons[style]
		assert_true(btn.visible)
		assert_lte(btn.position.x + btn.size.x, TuningPanel.PANEL_WIDTH, "button fits panel width")
		assert_eq(TuningStore.save_style(style, TEST_QUALITY), OK)
		assert_eq(TuningStore.load_style(TEST_QUALITY), style)

	var karts: Array[Kart] = session.get("karts")
	var body := _kart_body_material(karts[0])
	var orig_color := body.albedo_color
	var orig_roughness := body.roughness
	var orig_diffuse := body.diffuse_mode
	var orig_specular := body.specular_mode
	var orig_metallic := body.metallic
	var track: Track = session.get("track")
	assert_null(track.get_node_or_null("Decor"), "no decor created when starting in Classic")

	var sequence: Array[int] = [
		CartoonStyle.Style.CARTOON,
		CartoonStyle.Style.TOY,
		CartoonStyle.Style.COMICS,
		CartoonStyle.Style.WATERCOLOR,
		CartoonStyle.Style.CLAY,
		CartoonStyle.Style.NEON,
		CartoonStyle.Style.TOY,
		CartoonStyle.Style.NEON,
		CartoonStyle.Style.COMICS,
		CartoonStyle.Style.WATERCOLOR,
		CartoonStyle.Style.CLAY,
		CartoonStyle.Style.CARTOON,
		CartoonStyle.Style.CLASSIC,
	]
	for style: int in sequence:
		tuning.style_buttons[style].pressed.emit()
		assert_eq(session.get("render_style"), style)
		assert_eq(tuning.style_description.text, CartoonStyle.description(style))
	assert_eq(body.albedo_color, orig_color)
	assert_almost_eq(body.roughness, orig_roughness, 1e-5)
	assert_eq(body.diffuse_mode, orig_diffuse)
	assert_eq(body.specular_mode, orig_specular)
	assert_almost_eq(body.metallic, orig_metallic, 1e-5)
	assert_false(body.clearcoat_enabled)
	assert_false(body.normal_enabled)
	assert_false(body.rim_enabled)
	assert_false(body.emission_enabled)
	assert_null(body.next_pass)
	assert_false(body.has_meta(CartoonStyle.META_DONE))


func _run_bot_race(style: int) -> Dictionary:
	var session := _session(style, GraphicsQuality.Level.HIGH, true, 1)
	add_child(session)
	var manager: RaceManager = session.get("race_manager")
	manager.stop()
	await wait_physics_frames(2)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(90.0):
		manager.step()
	var result := {
		"finished": manager.phase == RaceManager.Phase.FINISHED,
		"tick": manager.tick,
		"hash": RaceReplay.state_fingerprint(manager),
	}
	session.free()
	return result


func test_bot_race_is_identical_in_all_styles() -> void:
	var baseline: Dictionary = await _run_bot_race(CartoonStyle.Style.CLASSIC)
	assert_true(bool(baseline["finished"]))
	for style: int in range(1, CartoonStyle.STYLE_COUNT):
		var current: Dictionary = await _run_bot_race(style)
		assert_true(bool(current["finished"]), "style %s finished" % CartoonStyle.key_name(style))
		assert_eq(baseline["tick"], current["tick"], "same tick in %s" % CartoonStyle.key_name(style))
		assert_eq(baseline["hash"], current["hash"], "bit-identical simulation in %s" % CartoonStyle.key_name(style))
