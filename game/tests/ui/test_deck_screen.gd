extends GutTest
## The deck screen (docs §5.3): a panel per local player, each driven by
## its own gamepad, player 1 by the keyboard too, mouse and touch by the
## buttons; it closes once everyone is ready. A character row on top picks
## the ulti. Then, in the race scene: the level menu opens it, the chosen
## characters and decks go to the players' karts and are kept for the next
## launch, the bots get the ready-made decks and characters dealt, and the
## finish screen names them.

const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const EQUILIBRE: KartStats = preload("res://kart/stats/equilibre.tres")
const VITESSE: KartStats = preload("res://kart/stats/vitesse.tres")
const ACCELERATION: KartStats = preload("res://kart/stats/acceleration.tres")
const MANIABILITE: KartStats = preload("res://kart/stats/maniabilite.tres")
const FRIENDS: ItemRules = preload("res://items/regles/entre_amis.tres")
const CLASSIC: ItemDeck = preload("res://items/decks/classique.tres")
const ECLAT: ItemDeck = preload("res://items/decks/optionnels/eclat.tres")
const ESQUIVE: ItemDeck = preload("res://items/decks/optionnels/esquive.tres")
const TRAJECTORIES: ItemDeck = preload("res://items/decks/optionnels/trajectoires.tres")
const CROSS_FIRE: ItemDeck = preload("res://items/decks/optionnels/tirs_croises.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const ALL_TERRAIN: ItemDef = preload("res://items/objets/turbo_tout_terrain.tres")
const FONCEUR: CharacterDef = preload("res://abilities/personnages/fonceur.tres")
const GARDIEN: CharacterDef = preload("res://abilities/personnages/gardien.tres")
const SEMEUR: CharacterDef = preload("res://abilities/personnages/semeur.tres")
const REMBOBINEUR: CharacterDef = preload("res://abilities/personnages/rembobineur.tres")
const HORLOGER_REMOVED := "horloger"
const FANTOME: CharacterDef = preload("res://abilities/personnages/fantome.tres")
const NOCTAMBULE: CharacterDef = preload("res://abilities/personnages/noctambule.tres")
const FETARD: CharacterDef = preload("res://abilities/personnages/fetard.tres")
const COMETE: CharacterDef = preload("res://abilities/personnages/comete.tres")
const SOSIE: CharacterDef = preload("res://abilities/personnages/sosie.tres")
const CHARACTERS: Array[CharacterDef] = [FONCEUR, GARDIEN, SEMEUR]
const TEST_RACE_SETTINGS := "user://test_deck_reglages_course.cfg"
const TEST_KART_SETTINGS := "user://test_deck_reglages_kart.tres"
const PAD: int = 4


func after_each() -> void:
	for path: String in [TEST_RACE_SETTINGS, TEST_KART_SETTINGS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## The screen alone, `count` players on the classic deck; player 2 on
## gamepad PAD, player 1 on the keyboard.
func _screen(count: int, touch: bool = false) -> DeckScreen:
	var screen := DeckScreen.new()
	screen.touch = touch
	screen.pool = FRIENDS.items
	screen.ready_made = FRIENDS.decks
	screen.character_pool = CHARACTERS
	screen.kart_pool = SessionScript.KART_TYPES
	for player: int in count:
		screen.decks.append(CLASSIC.duplicate() as ItemDeck)
		screen.characters.append(FONCEUR)
		screen.kart_types.append(EQUILIBRE)
		screen.names.append("Joueur %d" % (player + 1))
		screen.colors.append(Color.RED)
	screen.pads.assign([JoinRoster.NO_PAD, PAD] if count > 1 else [JoinRoster.NO_PAD])
	add_child_autofree(screen)
	screen.open()
	return screen


func _key(screen: DeckScreen, keycode: Key) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = keycode
	key.pressed = true
	screen._unhandled_input(key)


func _pad(screen: DeckScreen, device: int, button_index: JoyButton) -> void:
	var button := InputEventJoypadButton.new()
	button.device = device
	button.button_index = button_index
	button.pressed = true
	screen._unhandled_input(button)


func _stick(screen: DeckScreen, device: int, axis: JoyAxis, value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.device = device
	motion.axis = axis
	motion.axis_value = value
	screen._unhandled_input(motion)


# --- The screen alone ---------------------------------------------------------------

func test_each_gamepad_changes_its_own_players_deck_only() -> void:
	var screen := _screen(2)
	assert_eq(screen._panels.size(), 2, "a panel per player")
	# Player 2, on gamepad PAD, down to the boost slot, then over.
	var boost_row := DeckScreen.FIRST_SLOT_ROW + ItemDeck.Slot.BOOST
	var defence_row := DeckScreen.FIRST_SLOT_ROW + ItemDeck.Slot.DEFENCE
	for i: int in boost_row:
		_pad(screen, PAD, JOY_BUTTON_DPAD_DOWN)
	assert_eq(screen.cursor(1), boost_row)
	assert_eq(screen.cursor(0), DeckScreen.CHARACTER_ROW, "player 1's cursor did not move")
	_pad(screen, PAD, JOY_BUTTON_DPAD_RIGHT)
	assert_same(screen.decks[1].boost, ALL_TERRAIN)
	assert_same(screen.decks[0].boost, TURBO, "player 1's deck untouched")
	_pad(screen, 9, JOY_BUTTON_DPAD_RIGHT)
	assert_same(screen.decks[1].boost, ALL_TERRAIN, "a gamepad of no player changes nothing")
	# Player 1 on the keyboard.
	for i: int in defence_row:
		_key(screen, KEY_DOWN)
	_key(screen, KEY_RIGHT)
	assert_eq(screen.cursor(0), defence_row)
	assert_same(screen.decks[0].defence, preload("res://items/objets/boule_arriere.tres"))
	assert_eq((screen._panels[0].values[defence_row] as Label).text, "Boule arrière", "shown on its panel")
	assert_eq((screen._panels[0].values[DeckScreen.READY_MADE_ROW] as Label).text, "Deck perso",
			"like none of the ready-made decks")


func test_the_screen_closes_once_everyone_is_ready() -> void:
	var screen := _screen(2)
	watch_signals(screen)
	_pad(screen, PAD, JOY_BUTTON_A)
	assert_true(screen.is_ready(1))
	assert_true(screen.visible, "player 1 is not ready yet")
	_pad(screen, PAD, JOY_BUTTON_DPAD_RIGHT)
	assert_same(screen.decks[1].attack, CLASSIC.attack, "ready: the deck stays as it is")
	_pad(screen, PAD, JOY_BUTTON_B)
	assert_false(screen.is_ready(1), "B takes it back")
	_pad(screen, PAD, JOY_BUTTON_A)
	_key(screen, KEY_ENTER)
	assert_false(screen.visible, "everyone ready")
	assert_signal_emitted(screen, "closed")


func test_start_or_backspace_closes_for_everyone() -> void:
	var screen := _screen(3)
	_pad(screen, PAD, JOY_BUTTON_START)
	assert_false(screen.visible)
	screen.open()
	_key(screen, KEY_BACKSPACE)
	assert_false(screen.visible)


func test_alone_any_gamepad_drives_player_1() -> void:
	var screen := _screen(1)
	_pad(screen, 7, JOY_BUTTON_DPAD_DOWN)
	assert_eq(screen.cursor(0), 1)
	_pad(screen, 7, JOY_BUTTON_A)
	assert_false(screen.visible, "alone, ready closes the screen")


func test_a_stick_moves_once_per_push() -> void:
	var screen := _screen(2)
	_stick(screen, PAD, JOY_AXIS_LEFT_Y, 0.9)
	_stick(screen, PAD, JOY_AXIS_LEFT_Y, 1.0)
	_stick(screen, PAD, JOY_AXIS_LEFT_Y, 0.5)
	assert_eq(screen.cursor(1), 1, "held down: one row")
	_stick(screen, PAD, JOY_AXIS_LEFT_Y, 0.0)
	_stick(screen, PAD, JOY_AXIS_LEFT_Y, 0.8)
	assert_eq(screen.cursor(1), 2, "let go and pushed again: another")
	for extra: int in 2:
		_stick(screen, PAD, JOY_AXIS_LEFT_Y, 0.0)
		_stick(screen, PAD, JOY_AXIS_LEFT_Y, 0.8)
	_stick(screen, PAD, JOY_AXIS_LEFT_Y, 0.0)
	_stick(screen, PAD, JOY_AXIS_LEFT_X, -0.9)
	assert_same(screen.decks[1].defence, preload("res://items/objets/soin.tres"), "sideways: changes the row (backward, round to the last)")


func test_the_ready_made_row_goes_through_the_bots_decks_and_tells_a_deck_of_ones_own() -> void:
	var screen := _screen(1)
	var panel: DeckScreen.DeckPanel = screen._panels[0]
	screen.move(0, DeckScreen.READY_MADE_ROW)
	assert_eq(panel.values[DeckScreen.READY_MADE_ROW].text, "Classique")
	for i: int in FRIENDS.decks.size():
		screen.change(0, 1)
		assert_true(screen.decks[0].matches(FRIENDS.decks[(i + 1) % FRIENDS.decks.size()]))
	assert_eq(panel.values[DeckScreen.READY_MADE_ROW].text, "Classique", "round again")
	assert_not_same(screen.decks[0], CLASSIC, "a copy: the ready-made deck itself never changes")
	screen.change(0, -1)
	assert_eq(panel.values[DeckScreen.READY_MADE_ROW].text, "Baroudeur", "backwards")
	screen.move(0, 1)
	screen.change(0, 1)
	assert_eq(panel.values[DeckScreen.READY_MADE_ROW].text, "Deck perso", "a deck like none of them")
	assert_string_contains(panel.summary.text, "Attaque : Nuage")
	assert_string_contains(panel.detail.text, "Un nuage suit la cible", "a word on the item under the cursor")
	screen.move(0, -1)
	screen.change(0, 1)
	assert_eq(panel.values[DeckScreen.READY_MADE_ROW].text, "Classique", "from a deck of one's own: the first ready-made one")


func test_the_character_row_goes_round_the_characters_and_tells_their_ulti() -> void:
	var screen := _screen(2)
	screen.character_pool = [FONCEUR, GARDIEN, SEMEUR, NOCTAMBULE]
	var panel: DeckScreen.DeckPanel = screen._panels[0]
	assert_eq(screen.cursor(0), DeckScreen.CHARACTER_ROW, "the character comes first")
	assert_eq(panel.values[DeckScreen.CHARACTER_ROW].text, "Fonceur")
	assert_string_contains(panel.detail.text, FONCEUR.ulti.display_name, "a word on its ulti")
	_key(screen, KEY_RIGHT)
	assert_same(screen.characters[0], GARDIEN)
	assert_same(screen.characters[1], FONCEUR, "player 2's character untouched")
	assert_eq(panel.values[DeckScreen.CHARACTER_ROW].text, "Gardien", "shown on its panel")
	assert_string_contains(panel.detail.text, GARDIEN.ulti.description)
	_key(screen, KEY_RIGHT)
	assert_same(screen.characters[0], SEMEUR)
	_key(screen, KEY_RIGHT)
	assert_same(screen.characters[0], NOCTAMBULE)
	assert_string_contains(panel.detail.text, NOCTAMBULE.ulti.display_name)
	_key(screen, KEY_RIGHT)
	assert_same(screen.characters[0], FONCEUR, "round again")
	_key(screen, KEY_LEFT)
	assert_same(screen.characters[0], NOCTAMBULE, "backwards")
	_pad(screen, PAD, JOY_BUTTON_DPAD_LEFT)
	assert_same(screen.characters[1], NOCTAMBULE, "each gamepad its own player's")
	assert_true(screen.decks[0].matches(CLASSIC), "the deck untouched")


func test_the_summary_says_what_each_familys_boxes_give() -> void:
	assert_eq(DeckScreen.summary(CLASSIC), "Attaque : Projectile ou Bombe\nDéfense : Piège\nTurbo : Turbo")


func test_mouse_and_touch_press_the_arrows_and_the_ready_button() -> void:
	var screen := _screen(2, true)
	var panel: DeckScreen.DeckPanel = screen._panels[1]
	var boost_row := DeckScreen.FIRST_SLOT_ROW + ItemDeck.Slot.BOOST
	var boost_line := panel.frames[boost_row].get_child(0).get_child(-1) as HBoxContainer
	var right := boost_line.get_child(2) as Button
	assert_eq(right.text, "▶")
	assert_gte(right.custom_minimum_size.x, 64.0, "big enough for a thumb")
	assert_eq(right.focus_mode, Control.FOCUS_NONE, "never takes the focus")
	right.pressed.emit()
	assert_eq(screen.cursor(1), boost_row, "the cursor goes to the row pressed")
	assert_same(screen.decks[1].boost, ALL_TERRAIN)
	assert_false(screen._hint.visible, "no keys to tell on a touch screen")
	assert_eq(panel.values[boost_row].text, "Turbo : Turbo tout-terrain", "the row's name before what it holds, to save room")
	panel.ready_button.pressed.emit()
	assert_true(screen.is_ready(1))
	panel.ready_button.pressed.emit()
	assert_false(screen.is_ready(1), "pressed again: not ready")


# --- In the race scene ---------------------------------------------------------------

func _session(level: int = -1, sources: Array[InputSource] = [], touch: bool = false) -> Node3D:
	var session: Node3D = SESSION.instantiate()
	if not sources.is_empty():
		session.set("player_sources", sources)
	elif not touch:
		session.set("player_source", AutopilotSource.new())
	session.set("kart_settings_path", TEST_KART_SETTINGS)
	session.set("camera_settings_path", "user://absent_reglages_camera.cfg")
	session.set("gauge_settings_path", "user://absent_reglages_jauge.tres")
	session.set("sound_settings_path", "user://absent_reglages_son.cfg")
	session.set("race_settings_path", TEST_RACE_SETTINGS)
	session.set("profile_path", "user://absent_profil.cfg")
	session.set("touch_enabled", touch)
	session.set("level", level)
	add_child_autofree(session)
	return session


func test_eclat_is_selectable_saved_and_dealt_when_chosen() -> void:
	_check_optional_deck(ECLAT)


func test_esquive_is_selectable_saved_and_dealt_when_chosen() -> void:
	_check_optional_deck(ESQUIVE)


func test_trajectories_is_selectable_saved_and_dealt_when_chosen() -> void:
	_check_optional_deck(TRAJECTORIES)


func test_cross_fire_is_selectable_saved_and_dealt_when_chosen() -> void:
	_check_optional_deck(CROSS_FIRE)


func _check_optional_deck(deck: ItemDeck) -> void:
	var session := _session()
	var manager: RaceManager = session.get("race_manager")
	var player: int = session.get("player_index")
	assert_same(manager.items.rules, FRIENDS)
	assert_false(manager.bot_decks.has(deck))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	screen.move(0, DeckScreen.READY_MADE_ROW)
	var index := screen.ready_made.find(deck)
	assert_gt(index, 0, "listed after the starting deck")
	screen.change(0, index)
	assert_true(screen.decks[0].matches(deck))
	_key(screen, KEY_ENTER)
	assert_true(manager.slots[player].deck.matches(deck))
	assert_true(manager.bot_decks.has(deck))
	assert_eq(manager.bot_decks.has(CROSS_FIRE), deck == CROSS_FIRE,
			"bots only get Tirs croisés if a local deck uses Ricochet")
	assert_false(FRIENDS.decks.has(deck), "the preset resource is intact")
	assert_eq(manager.items.rules.offered(ItemDef.Family.DEFENCE, manager.slots[player].deck),
			deck.items_of(ItemDef.Family.DEFENCE))
	var reopened := _session()
	var reloaded: RaceManager = reopened.get("race_manager")
	assert_true(reloaded.slots[player].deck.matches(deck))
	assert_true(reloaded.bot_decks.has(deck))
	reopened.call("open_decks")
	screen = reopened.get("deck_screen")
	screen.move(0, DeckScreen.READY_MADE_ROW)
	screen.change(0, -index)
	_key(screen, KEY_ENTER)
	assert_same(reloaded.items.rules, FRIENDS)
	assert_false(reloaded.bot_decks.has(deck))


func test_the_level_menu_opens_the_deck_screen_and_the_deck_goes_to_the_players_kart_and_is_kept() -> void:
	var session := _session()
	var menu: RaceMenu = session.get("menu")
	var screen: DeckScreen = session.get("deck_screen")
	var race_manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	assert_true(race_manager.slots[player].deck.matches(CLASSIC), "the classic deck by default")
	assert_eq(menu._deck_button.text, "Deck")
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_D
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)
	assert_true(screen.visible, "D opens the deck screen")
	assert_false(menu.visible)
	assert_eq(screen.player_count(), 1)
	assert_eq(screen.names, ["Toi"] as Array[String])
	screen.change(0, 1)
	screen.move(0, DeckScreen.FIRST_SLOT_ROW + ItemDeck.Slot.BOOST)
	screen.change(0, 1)
	_key(screen, KEY_ENTER)
	assert_false(screen.visible)
	assert_true(menu.visible, "back to the level menu")
	var deck := race_manager.slots[player].deck
	assert_same(deck.boost, ALL_TERRAIN, "the player's kart has the deck chosen")
	assert_same(race_manager.slots[player].character, GARDIEN, "and the character")
	menu.level_chosen.emit(1)
	assert_same(race_manager.slots[player].deck, deck, "and keeps it for the race")
	assert_same(race_manager.slots[player].character, GARDIEN)
	var bot_characters: Array[CharacterDef] = []
	for slot: PlayerSlot in race_manager.slots:
		if slot.kind == PlayerSlot.Kind.BOT:
			assert_has(FRIENDS.decks, slot.deck, "%s: a ready-made deck" % slot.display_name)
			assert_eq(ResultsPanel.deck_name(slot), slot.deck.display_name, "named on the finish screen")
			assert_has(SessionScript.CHARACTERS, slot.character, "%s: a character" % slot.display_name)
			assert_eq(ResultsPanel.character_name(slot), slot.character.display_name, "named on the finish screen")
			assert_false(bot_characters.has(slot.character), "%s: distinct bot character in the deal" % slot.display_name)
			bot_characters.append(slot.character)
	assert_eq(bot_characters.size(), 7, "all 7 bots get distinct characters from the full catalogue")
	assert_eq(ResultsPanel.deck_name(race_manager.slots[player]), "", "not the player's")
	assert_eq(ResultsPanel.character_name(race_manager.slots[player]), "Gardien", "the player's character is")
	session.call("restart")
	assert_same(race_manager.slots[player].character, GARDIEN, "kept from race to race")
	# The next launch starts with the same deck.
	var again := _session()
	var again_manager: RaceManager = again.get("race_manager")
	var again_deck := again_manager.slots[int(again.get("player_index"))].deck
	assert_eq(again_deck.items(), deck.items(), "read back at start")
	assert_same(again_manager.slots[int(again.get("player_index"))].character, GARDIEN, "the character too")


func test_fantome_is_selectable_and_saved_for_the_player_only() -> void:
	var session := _session()
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_eq(screen.cursor(0), DeckScreen.CHARACTER_ROW)
	screen.change(0, screen.character_pool.find(FANTOME))
	assert_same(screen.characters[0], FANTOME)
	assert_string_contains(screen._panels[0].detail.text, FANTOME.ulti.display_name)
	screen.set_ready(0, true)
	var race: RaceManager = session.get("race_manager")
	var player: int = session.get("player_index")
	assert_same(race.slots[player].character, FANTOME)
	assert_eq(race.bot_characters, SessionScript.CHARACTERS)
	var reopened := _session()
	var restored: Array[CharacterDef] = reopened.get("characters")
	assert_same(restored[0], FANTOME)


func test_x_on_a_gamepad_opens_the_deck_screen_too() -> void:
	var session := _session()
	var screen: DeckScreen = session.get("deck_screen")
	for pressed: bool in [true, false]:
		var button := InputEventJoypadButton.new()
		button.button_index = JOY_BUTTON_X
		button.pressed = pressed
		Input.parse_input_event(button)
		await wait_process_frames(2)
	assert_true(screen.visible)


func test_the_rembobineur_is_selectable_and_saved_and_in_the_bot_draw() -> void:
	var session := _session()
	var race: RaceManager = session.get("race_manager")
	var player: int = session.get("player_index")
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_eq(screen.cursor(0), DeckScreen.CHARACTER_ROW)
	assert_eq(screen.character_pool.size(), 16, "16 characters after removing Horloger")
	screen.change(0, screen.character_pool.find(REMBOBINEUR))
	assert_same(screen.characters[0], REMBOBINEUR)
	assert_string_contains(screen._panels[0].detail.text, "Rembobinage")
	_key(screen, KEY_ENTER)
	assert_same(race.slots[player].character, REMBOBINEUR)
	assert_eq(race.bot_characters, SessionScript.CHARACTERS)
	var reopened := _session()
	var reopened_race: RaceManager = reopened.get("race_manager")
	assert_same(reopened_race.slots[player].character, REMBOBINEUR)


func test_the_sosie_is_selectable_and_saved_and_in_the_bot_draw() -> void:
	var session := _session()
	var race: RaceManager = session.get("race_manager")
	var player: int = session.get("player_index")
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_eq(screen.cursor(0), DeckScreen.CHARACTER_ROW)
	screen.change(0, screen.character_pool.find(SOSIE))
	assert_same(screen.characters[0], SOSIE)
	assert_string_contains(screen._panels[0].detail.text, "Clone")
	_key(screen, KEY_ENTER)
	assert_same(race.slots[player].character, SOSIE)
	assert_eq(race.bot_characters, SessionScript.CHARACTERS)
	var reopened := _session()
	var reopened_race: RaceManager = reopened.get("race_manager")
	assert_same(reopened_race.slots[player].character, SOSIE)


func test_in_split_screen_each_player_has_a_panel_and_a_deck_of_their_own() -> void:
	var sources: Array[InputSource] = []
	for player: int in 3:
		sources.append(AutopilotSource.new())
	var session := _session(-1, sources)
	var menu: RaceMenu = session.get("menu")
	assert_eq(menu._deck_button.text, "Decks")
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_eq(screen.player_count(), 3)
	assert_eq(screen.names, ["Joueur 1", "Joueur 2", "Joueur 3"] as Array[String])
	assert_eq(screen.characters, [FONCEUR, GARDIEN, SEMEUR] as Array[CharacterDef], "apart, before they choose")
	screen.change(1, 1)
	for player: int in 3:
		screen.move(player, DeckScreen.READY_MADE_ROW)
	screen.change(0, 1)
	screen.change(0, 1)
	for press: int in screen.ready_made.size() - FRIENDS.decks.size() + 1:
		screen.change(2, -1)
	screen.confirm()
	var race_manager: RaceManager = session.get("race_manager")
	var indices: Array[int] = []
	indices.assign(session.get("player_indices"))
	assert_same(race_manager.slots[indices[0]].character, FONCEUR, "player 1: unchanged")
	assert_same(race_manager.slots[indices[1]].character, SEMEUR, "player 2: the next one")
	var saved_characters := TuningStore.load_characters(SessionScript.CHARACTERS, TEST_RACE_SETTINGS)
	assert_eq(saved_characters, [FONCEUR, SEMEUR, SEMEUR, REMBOBINEUR] as Array[CharacterDef],
			"saved by player number, player 4, absent, with the default")
	assert_true(race_manager.slots[indices[0]].deck.matches(FRIENDS.decks[2]), "player 1: Rempart")
	assert_true(race_manager.slots[indices[1]].deck.matches(CLASSIC), "player 2: unchanged")
	assert_true(race_manager.slots[indices[2]].deck.matches(FRIENDS.decks[5]), "player 3: Baroudeur")
	var saved := TuningStore.load_decks(FRIENDS.items, TEST_RACE_SETTINGS)
	assert_true(saved[0].matches(FRIENDS.decks[2]), "saved by player number")
	assert_true(saved[2].matches(FRIENDS.decks[5]))
	assert_true(saved[3].matches(CLASSIC), "player 4, absent, keeps the default")


func test_on_a_touch_screen_the_menu_has_the_deck_button() -> void:
	var session := _session(-1, [], true)
	var menu: RaceMenu = session.get("menu")
	menu._deck_button.pressed.emit()
	var screen: DeckScreen = session.get("deck_screen")
	assert_true(screen.visible)
	assert_true(screen.touch)
	screen._panels[0].ready_button.pressed.emit()
	assert_false(screen.visible, "the one player ready: closed")
	assert_true(menu.visible)


func test_escamoteur_is_selectable_in_session_and_saved() -> void:
	var escamoteur: CharacterDef = preload("res://abilities/personnages/escamoteur.tres")
	var session := _session()
	var manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	var idx := screen.character_pool.find(escamoteur)
	assert_gt(idx, 0, "Escamoteur is in the character pool")
	for step: int in idx:
		screen.change(0, 1)
	assert_same(screen.characters[0], escamoteur)
	assert_string_contains(screen._panels[0].detail.text, escamoteur.ulti.display_name)
	_key(screen, KEY_ENTER)
	assert_same(manager.slots[player].character, escamoteur)
	var again := _session()
	var reloaded: RaceManager = again.get("race_manager")
	assert_same(reloaded.slots[int(again.get("player_index"))].character, escamoteur, "saved across sessions")


func test_duelliste_is_selectable_in_session_and_saved() -> void:
	var duelliste: CharacterDef = preload("res://abilities/personnages/duelliste.tres")
	var session := _session()
	var manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	var idx := screen.character_pool.find(duelliste)
	assert_gt(idx, 0, "Duelliste is in the character pool")
	for step: int in idx:
		screen.change(0, 1)
	assert_same(screen.characters[0], duelliste)
	assert_string_contains(screen._panels[0].detail.text, duelliste.ulti.display_name)
	_key(screen, KEY_ENTER)
	assert_same(manager.slots[player].character, duelliste)
	for slot: PlayerSlot in manager.slots:
		if slot.kind == PlayerSlot.Kind.BOT:
			assert_ne(slot.character, duelliste)
	var again := _session()
	var reloaded: RaceManager = again.get("race_manager")
	assert_same(reloaded.slots[int(again.get("player_index"))].character, duelliste, "saved across sessions")


func test_a_spoilt_saved_deck_gives_the_default_one() -> void:
	var file := ConfigFile.new()
	file.set_value(TuningStore.DECK_SECTION, "joueur_1", PackedStringArray(["bombe", "bombe", "bombe", "bombe"]))
	file.save(TEST_RACE_SETTINGS)
	var session := _session()
	var race_manager: RaceManager = session.get("race_manager")
	assert_true(race_manager.slots[int(session.get("player_index"))].deck.matches(CLASSIC))


func test_fetard_is_selectable_in_deck_screen_but_excluded_from_bot_deal() -> void:
	var session := _session()
	var race_manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_has(screen.character_pool, FETARD)
	var steps := screen.character_pool.find(FETARD)
	assert_gt(steps, 0)
	for i: int in steps:
		screen.change(0, 1)
	assert_same(screen.characters[0], FETARD)
	_key(screen, KEY_ENTER)
	assert_same(race_manager.slots[player].character, FETARD)
	var menu: RaceMenu = session.get("menu")
	menu.level_chosen.emit(1)
	assert_same(race_manager.slots[player].character, FETARD)
	assert_eq(race_manager.bot_characters, SessionScript.CHARACTERS)
	var reloaded := _session()
	var reloaded_manager: RaceManager = reloaded.get("race_manager")
	assert_same(reloaded_manager.slots[int(reloaded.get("player_index"))].character, FETARD)


func test_the_meteor_test_character_is_selectable_for_players_and_in_bot_deals() -> void:
	var SessionScript := preload("res://ui/race_session.gd")
	assert_has(SessionScript.CHARACTERS, COMETE, "selectable in the deck screen")
	var session := _session()
	var race_manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	assert_has(screen.character_pool, COMETE)
	var steps := screen.character_pool.find(COMETE) - screen.character_pool.find(screen.characters[0])
	for k: int in posmod(steps, screen.character_pool.size()):
		_key(screen, KEY_RIGHT)
	assert_same(screen.characters[0], COMETE)
	_key(screen, KEY_ENTER)
	assert_same(race_manager.slots[player].character, COMETE)
	var menu: RaceMenu = session.get("menu")
	menu.level_chosen.emit(1)
	var seen_bot_chars := 0
	for slot: PlayerSlot in race_manager.slots:
		if slot.kind == PlayerSlot.Kind.BOT:
			assert_not_null(slot.character, "%s: bot got a character" % slot.display_name)
			assert_has(SessionScript.CHARACTERS, slot.character, "%s: bots draw from catalogue" % slot.display_name)
			seen_bot_chars += 1
	assert_eq(seen_bot_chars, 7)
	var again := _session()
	var again_manager: RaceManager = again.get("race_manager")
	assert_same(again_manager.slots[int(again.get("player_index"))].character, COMETE, "saved and reloaded")


func test_the_kart_row_cycles_all_types_independently_and_describes_them() -> void:
	var screen := _screen(2)
	var panel: DeckScreen.DeckPanel = screen._panels[0]
	_key(screen, KEY_DOWN)
	assert_eq(screen.cursor(0), DeckScreen.KART_ROW, "Kart sits right next to Personnage")
	assert_eq(panel.values[DeckScreen.KART_ROW].text, "Équilibré")
	assert_string_contains(panel.detail.text, "108 km/h max")
	_key(screen, KEY_RIGHT)
	assert_same(screen.kart_types[0], VITESSE)
	assert_same(screen.kart_types[1], EQUILIBRE, "player 2's kart untouched")
	assert_eq(panel.values[DeckScreen.KART_ROW].text, "Vitesse")
	assert_string_contains(panel.detail.text, VITESSE.description)
	_key(screen, KEY_RIGHT)
	assert_same(screen.kart_types[0], ACCELERATION)
	_key(screen, KEY_RIGHT)
	assert_same(screen.kart_types[0], MANIABILITE)
	_key(screen, KEY_RIGHT)
	assert_same(screen.kart_types[0], EQUILIBRE, "wraps around cleanly")
	_pad(screen, PAD, JOY_BUTTON_DPAD_DOWN)
	_pad(screen, PAD, JOY_BUTTON_DPAD_LEFT)
	assert_same(screen.kart_types[1], MANIABILITE, "each gamepad cycles its own kart")


func test_kart_choice_applies_to_players_kart_persists_and_leaves_bots_on_equilibre() -> void:
	var session := _session()
	var manager: RaceManager = session.get("race_manager")
	var player := int(session.get("player_index"))
	var karts: Array[Kart] = []
	karts.assign(session.get("karts"))
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	_key(screen, KEY_DOWN)
	_key(screen, KEY_RIGHT)
	assert_same(screen.kart_types[0], VITESSE)
	_key(screen, KEY_ENTER)
	assert_same(manager.slots[player].kart_stats, VITESSE)
	assert_eq(karts[player].stats.display_name, "Vitesse")
	assert_eq(karts[player].stats.max_speed, VITESSE.max_speed)
	assert_eq(ResultsPanel.kart_type_name(manager.slots[player]), "Vitesse")
	for i: int in karts.size():
		if manager.slots[i].kind == PlayerSlot.Kind.BOT:
			assert_same(manager.slots[i].kart_stats, EQUILIBRE)
			assert_eq(karts[i].stats.display_name, "Équilibré", "bots stay on Équilibré")
	session.free()

	var reopened := _session()
	var reopened_manager: RaceManager = reopened.get("race_manager")
	var reopened_player := int(reopened.get("player_index"))
	var reopened_karts: Array[Kart] = []
	reopened_karts.assign(reopened.get("karts"))
	assert_same(reopened_manager.slots[reopened_player].kart_stats, VITESSE, "persisted across launch")
	assert_eq(reopened_karts[reopened_player].stats.max_speed, VITESSE.max_speed)


func test_switching_back_to_a_kart_restores_its_saved_tuning() -> void:
	var stats := VITESSE.duplicate() as KartStats
	stats.max_speed = 31.0
	assert_eq(TuningStore.save_kart(stats, TEST_KART_SETTINGS), OK)
	var session := _session()
	var kart: Kart = session.get("kart")
	assert_eq(kart.stats.max_speed, EQUILIBRE.max_speed)
	var steps: Array[int] = [1, 1, -1]
	var expected_speeds: Array[float] = [stats.max_speed, ACCELERATION.max_speed, stats.max_speed]
	for i: int in steps.size():
		session.call("open_decks")
		var screen: DeckScreen = session.get("deck_screen")
		screen.move(0, DeckScreen.KART_ROW)
		screen.change(0, steps[i])
		screen.confirm()
		assert_eq(kart.stats.max_speed, expected_speeds[i])


func test_in_split_screen_each_player_chooses_and_keeps_their_own_kart() -> void:
	var sources: Array[InputSource] = []
	for player: int in 2:
		sources.append(AutopilotSource.new())
	var session := _session(-1, sources)
	session.call("open_decks")
	var screen: DeckScreen = session.get("deck_screen")
	screen.move(0, DeckScreen.KART_ROW)
	screen.move(1, DeckScreen.KART_ROW)
	screen.change(0, 1)
	screen.change(1, -1)
	assert_same(screen.kart_types[0], VITESSE)
	assert_same(screen.kart_types[1], MANIABILITE)
	screen.confirm()
	var manager: RaceManager = session.get("race_manager")
	var indices: Array[int] = []
	indices.assign(session.get("player_indices"))
	var karts: Array[Kart] = []
	karts.assign(session.get("karts"))
	assert_same(manager.slots[indices[0]].kart_stats, VITESSE)
	assert_same(manager.slots[indices[1]].kart_stats, MANIABILITE)
	assert_eq(karts[indices[0]].stats.max_speed, VITESSE.max_speed)
	assert_eq(karts[indices[1]].stats.turn_rate, MANIABILITE.turn_rate)
	var saved := TuningStore.load_kart_types(SessionScript.KART_TYPES, TEST_RACE_SETTINGS)
	assert_eq(saved, [VITESSE, MANIABILITE, EQUILIBRE, EQUILIBRE] as Array[KartStats],
			"saved choices for players 1 and 2, defaults for the other seats")
	session.free()

	var reopened := _session(-1, sources)
	var reopened_manager: RaceManager = reopened.get("race_manager")
	var reopened_indices: Array[int] = []
	reopened_indices.assign(reopened.get("player_indices"))
	assert_same(reopened_manager.slots[reopened_indices[0]].kart_stats, VITESSE)
	assert_same(reopened_manager.slots[reopened_indices[1]].kart_stats, MANIABILITE)
