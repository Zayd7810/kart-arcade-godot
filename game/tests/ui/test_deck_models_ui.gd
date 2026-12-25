extends GutTest
## UI and persistence for deck models A ("le pari") and B ("devant, derrière"):
## difficulty menu toggle button, persisted choice, and six-slot DeckScreen.

const SESSION := preload("res://ui/race_session.tscn")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const FRIENDS: ItemRules = preload("res://items/regles/entre_amis.tres")
const CLASSIC: ItemDeck = preload("res://items/decks/classique.tres")
const EQUILIBRE_A: ItemDeck = preload("res://items/decks/modele_a/equilibre_a.tres")
const CLASSIQUE_B: ItemDeck = preload("res://items/decks/modele_b/classique_b.tres")
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
const SUPER_ROCKET: ItemDef = preload("res://items/objets/fusee_super.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SUPER_STAR: ItemDef = preload("res://items/objets/etoile_super.tres")
const TEST_SETTINGS := "user://test_deck_models_reglages.cfg"


func after_each() -> void:
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))


func _session(level: int = -1) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	session.set("player_source", AutopilotSource.new())
	session.set("kart_settings_path", "user://absent_reglages_kart.tres")
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_SETTINGS)
	session.set("touch_enabled", false)
	session.set("level", level)
	add_child_autofree(session)
	return session


func _press_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = keycode
		key.pressed = pressed
		Input.parse_input_event(key)


func test_menu_switches_between_three_models_and_persists_choice() -> void:
	var session := _session()
	var menu: RaceMenu = session.get("menu")
	var manager: RaceManager = session.get("race_manager")
	assert_eq(menu.deck_model, ItemRules.DeckModel.CLASSIC, "Classic is the default")
	assert_eq(menu._deck_model_button.text, "Modèle : Classique")
	assert_eq(manager.items.deck_model, ItemRules.DeckModel.CLASSIC)
	assert_eq(manager.bot_decks, FRIENDS.decks)
	menu.switch_boxes()
	assert_eq(manager.items.family_choice, RaceItems.FamilyChoice.BY_COLOUR)

	menu.switch_deck_model()
	assert_eq(menu.deck_model, ItemRules.DeckModel.MODEL_A)
	assert_eq(menu._deck_model_button.text, "Modèle : Le pari")
	assert_eq(manager.items.deck_model, ItemRules.DeckModel.MODEL_A)
	assert_eq(manager.bot_decks, FRIENDS.decks_a)
	assert_true(menu._boxes_button.disabled)
	menu.switch_boxes()
	assert_true(menu.colour_boxes, "the Classic choice stays saved")
	assert_eq(manager.items.family_choice, RaceItems.FamilyChoice.BY_PLACE)

	menu.switch_deck_model()
	assert_eq(menu.deck_model, ItemRules.DeckModel.MODEL_B)
	assert_eq(menu._deck_model_button.text, "Modèle : Devant / derrière")
	assert_eq(manager.items.deck_model, ItemRules.DeckModel.MODEL_B)
	assert_eq(manager.bot_decks, FRIENDS.decks_b)
	assert_true(menu._boxes_button.disabled)
	assert_eq(manager.items.family_choice, RaceItems.FamilyChoice.BY_PLACE)

	_press_key(KEY_M)
	await wait_process_frames(2)
	assert_eq(menu.deck_model, ItemRules.DeckModel.CLASSIC, "M cycles back to Classic")
	assert_eq(menu._deck_model_button.text, "Modèle : Classique")
	assert_false(menu._boxes_button.disabled)
	assert_eq(manager.items.family_choice, RaceItems.FamilyChoice.BY_COLOUR)

	menu.switch_deck_model()
	assert_eq(menu.deck_model, ItemRules.DeckModel.MODEL_A)
	session.free()

	var reopened := _session()
	var reopened_menu: RaceMenu = reopened.get("menu")
	var reopened_manager: RaceManager = reopened.get("race_manager")
	assert_eq(reopened_menu.deck_model, ItemRules.DeckModel.MODEL_A, "persisted across launch")
	assert_eq(reopened_menu._deck_model_button.text, "Modèle : Le pari")
	assert_eq(reopened_manager.items.deck_model, ItemRules.DeckModel.MODEL_A)
	assert_eq(reopened_manager.bot_decks, FRIENDS.decks_a)


func test_deck_screen_in_model_a_and_b_shows_six_slots_titles_and_valid_lists() -> void:
	var session := _session()
	var menu: RaceMenu = session.get("menu")
	var manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))

	# Model A ("Le pari").
	menu.switch_deck_model()
	assert_true(manager.slots[player].deck.matches6(EQUILIBRE_A))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_eq(screen.deck_model, ItemRules.DeckModel.MODEL_A)
	var panel: DeckScreen.DeckPanel = screen._panels[0]
	await wait_process_frames(2)
	assert_true(screen.get_viewport().get_visible_rect().encloses(screen._hint.get_global_rect()),
			"Model A's bottom hint stays on screen")
	assert_true(screen.get_viewport().get_visible_rect().encloses(screen._banner.get_global_rect()),
			"Model A's top banner stays on screen")
	assert_eq(panel.frames.size(), 9, "character, kart, ready-made, and six item slots")
	assert_eq(screen._row_name(3), "Attaque 1")
	assert_eq(screen._row_name(4), "Attaque 2")
	assert_eq(screen._row_name(7), "Turbo 1")
	assert_eq(screen._row_name(8), "Turbo 2")
	# Move to Attack 2 (Bombe, stable) -> check stable description.
	screen.move(0, 4)
	assert_string_contains(panel.detail.text, "Stable")
	# Move to Attack 1 (Projectile, growing) -> check growing description, then cycle.
	screen.move(0, -1)
	assert_string_contains(panel.detail.text, "Qui grandit")
	for step: int in 4:
		screen.change(0, 1)
		assert_true(screen.decks[0].is_valid6(ItemRules.DeckModel.MODEL_A), "deck stays valid in A")
	var chosen_a := screen.decks[0].items6()
	screen.confirm()
	assert_eq(manager.slots[player].deck.items6(), chosen_a)

	# Model B ("Devant / derrière").
	menu.switch_deck_model()
	assert_eq(manager.slots[player].deck.items6(), CLASSIQUE_B.items6())
	session.call("open_decks")
	panel = screen._panels[0]
	await wait_process_frames(2)
	assert_true(screen.get_viewport().get_visible_rect().encloses(panel.ready_button.get_global_rect()),
			"Model B's Ready button stays on screen")
	assert_eq(screen.deck_model, ItemRules.DeckModel.MODEL_B)
	assert_eq(panel.frames.size(), 9)
	assert_eq(screen._row_name(3), "Attaque · de base")
	assert_eq(screen._row_name(4), "Attaque · fort")
	assert_eq(screen._row_name(7), "Turbo · de base")
	assert_eq(screen._row_name(8), "Turbo · fort")
	assert_string_contains(screen._banner.text, "Devant / derrière")
	assert_false(screen.pool.has(ROCKET), "reduced Rocket absent from B")
	assert_false(screen.pool.has(STAR), "reduced Star absent from B")
	assert_true(screen.pool.has(SUPER_ROCKET), "full Rocket in B")
	assert_true(screen.pool.has(SUPER_STAR), "full Star in B")
	# Base Boost slot must only offer base/either items; Strong Boost slot only strong/either items.
	var base_choices := screen.decks[0].choices6(ItemDeck.Slot6.BOOST_1, screen.pool, ItemRules.DeckModel.MODEL_B)
	var strong_choices := screen.decks[0].choices6(ItemDeck.Slot6.BOOST_2, screen.pool, ItemRules.DeckModel.MODEL_B)
	assert_false(base_choices.has(SUPER_ROCKET))
	assert_true(strong_choices.has(SUPER_ROCKET))
	assert_true(strong_choices.has(SUPER_STAR))
	screen.move(0, 8)
	assert_string_contains(panel.detail.text, "Emplacement fort")
	for step: int in 2:
		screen.change(0, 1)
		assert_true(screen.decks[0].is_valid6(ItemRules.DeckModel.MODEL_B), "deck stays valid in B")
	var chosen_b := screen.decks[0].items6()
	screen.confirm()
	assert_eq(manager.slots[player].deck.items6(), chosen_b)

	# Switch back to Classic: 4-slot UI intact and Classic deck untouched.
	menu.switch_deck_model()
	assert_true(manager.slots[player].deck.matches(CLASSIC))
	session.call("open_decks")
	panel = screen._panels[0]
	assert_eq(panel.frames.size(), 7, "Classic keeps character, kart, ready-made, and 4 item slots")
	screen.confirm()
	session.free()

	# Reopen and verify Model A and B decks persisted separately.
	var reopened := _session()
	var r_menu: RaceMenu = reopened.get("menu")
	var r_manager: RaceManager = reopened.get("race_manager")
	r_menu.switch_deck_model()
	assert_eq(r_manager.slots[player].deck.items6(), chosen_a, "Model A deck persisted")
	r_menu.switch_deck_model()
	assert_eq(r_manager.slots[player].deck.items6(), chosen_b, "Model B deck persisted")
