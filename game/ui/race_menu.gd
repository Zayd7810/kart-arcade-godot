class_name RaceMenu
extends CanvasLayer
## Race preparation screens (mode picker + race setup) styled via MenuTheme.
## Keeps all existing race options, signals and keyboard/gamepad shortcuts.

signal level_chosen(level: int)
## A menu sound to play (RaceAudio.play_menu): menu_deplacement,
## menu_valider or menu_retour. The screen makes no sound itself.
signal menu_sound(sound_name: StringName)
signal players_requested
signal main_menu_requested
signal decks_requested
signal replays_requested
signal network_requested
signal grand_prix_requested(level: int)
signal elimination_requested(level: int)
signal time_trial_requested
## The next circuit was asked for.
signal track_requested
## Lap count was stepped from the setup screen.
signal laps_changed(new_laps: int)
## The preset (index in `presets`) or the kind of boxes was switched.
signal items_changed(preset: int, colour_boxes: bool)
## The deck model was switched.
signal deck_model_changed(model: int)
## Slipstream behind leading karts was switched on or off.
signal slipstream_changed(enabled: bool)
signal key_changed(enabled: bool)
signal duo_changed(enabled: bool)

enum Page {
	MODE_SELECT,
	SETUP,
}

const LEVELS: Array[Array] = [
	["Facile", "Ils hésitent, freinent tôt et dérapent rarement."],
	["Moyen", "Ils roulent bien, avec quelques erreurs."],
	["Difficile", "Précis, rapides à réagir, ils dérapent presque partout."],
]
const MODES: Array[Array] = [
	[&"race", "Course", "Course classique contre les bots."],
	[&"grand_prix", "Grand prix", "Coupe de 4 courses aux points."],
	[&"elimination", "Élimination", "Le dernier est éliminé toutes les 30 s."],
	[&"time_trial", "Contre-la-montre", "Roule seul pour battre ton record et ton fantôme."],
]
const ACCENT := Color(1.0, 0.75, 0.3)


class TrackVignette:
	extends Control

	var road_color: Color = Color(0.55, 0.57, 0.62)
	var grass_color: Color = Color(0.28, 0.48, 0.25)
	var badge_text: String = ""

	func _init() -> void:
		custom_minimum_size = Vector2(72.0, 52.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, grass_color, true)
		var inset := rect.grow(-8.0)
		draw_rect(inset, road_color, false, 6.0)
		var line_x := inset.position.x + inset.size.x * 0.5
		draw_line(Vector2(line_x, inset.position.y - 4.0),
				Vector2(line_x, inset.position.y + 4.0), Color.WHITE, 3.0)
		draw_rect(rect, Color(1.0, 1.0, 1.0, 0.28), false, 2.0)


## Touch screens get the touch version of hints and controls.
var touch: bool = false
var network_available: bool = OS.has_feature("pc") and not OS.has_feature("web"):
	set(value):
		network_available = value
		if _network_button != null:
			_network_button.visible = network_available
var grand_prix_available: bool = true:
	set(value):
		grand_prix_available = value
		_sync_mode_availability()
var elimination_available: bool = true:
	set(value):
		elimination_available = value
		_sync_mode_availability()
var duo_available: bool = true:
	set(value):
		duo_available = value
		if _duo_button != null:
			_duo_button.disabled = not duo_available
		if _mode_duo_button != null:
			_mode_duo_button.disabled = not duo_available

var track_name: String = ""
var track_road_color: Color = Color(0.55, 0.57, 0.62)
var track_grass_color: Color = Color(0.28, 0.48, 0.25)
## Whether the circuit has a shortcut (the menu says it is allowed).
var shortcut: bool = true
var laps: int = 3
var bots: int = 7
## Local players (split screen).
var players: int = 1
var driver_name: String = ""
var kart_name: String = ""
## The presets of the rules to choose from, the chosen one, and whether
## boxes have colours.
var presets: Array[ItemRules] = []
var preset: int = 0
var colour_boxes: bool = false
## Which deck model is active (ItemRules.DeckModel).
var deck_model: int = ItemRules.DeckModel.CLASSIC
var slipstream: bool = false
var key_enabled: bool = false
var duo: bool = false
var has_portal: bool = false
var friends_mode: bool = false:
	set(value):
		friends_mode = value
		_apply_theme()
var selected_mode: StringName = &"race"
var active_page: int = Page.SETUP
var advanced_expanded: bool = false

var _default_theme: Theme
var _friends_theme: Theme
var _root: Control
var _margins: MarginContainer
var _friends_banner: PanelContainer
var _back_to_modes_button: Button
var _main_menu_button: Button
var _title: Label
var _notice: Label

var _pages_root: Control
var _mode_page: Control
var _setup_page: Control
var _mode_tiles: Dictionary[StringName, Button] = {}
var _mode_duo_button: Button

var _race_mode_button: Button
var _grand_prix_button: Button
var _elimination_button: Button
var _time_trial_button: Button
var _track_vignette: TrackVignette
var _track_button: Button
var _laps_minus_button: Button
var _laps_label: Label
var _laps_plus_button: Button
var _players_summary: Label
var _players_button: Button
var _driver_kart_label: Label
var _deck_button: Button
var _buttons: Array[Button] = []
var _bot_note: Label
var _advanced_toggle: Button
var _advanced_body: VBoxContainer
var _preset_button: Button
var _boxes_button: Button
var _deck_model_button: Button
var _slipstream_button: Button
var _key_button: Button
var _duo_button: Button
var _replays_button: Button
var _network_button: Button
var _option_hint: Label
var _launch_button: Button

## True while open() gives the first focus (no sound for it).
var _opening: bool = false
var _selected_level: int = 1
var _came_from_mode_select: bool = false


func _ready() -> void:
	layer = 12
	visible = false
	_default_theme = MenuTheme.build(MenuTheme.VariantKind.DEFAULT)
	_friends_theme = MenuTheme.build(MenuTheme.VariantKind.FRIENDS)

	_root = Control.new()
	_root.name = "RaceMenuRoot"
	_root.theme = _friends_theme if friends_mode else _default_theme
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := Panel.new()
	backdrop.name = "Backdrop"
	backdrop.theme_type_variation = &"BackdropPanel"
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_margins = MarginContainer.new()
	_margins.name = "SafeMargins"
	_root.add_child(_margins)
	_margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_safe_margins()

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 10)
	_margins.add_child(shell)

	_build_top_bar(shell)

	_notice = Label.new()
	_notice.name = "NoticeLabel"
	_notice.theme_type_variation = &"TitleLabel"
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.hide()
	shell.add_child(_notice)

	_pages_root = Control.new()
	_pages_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pages_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(_pages_root)

	_mode_page = _build_mode_page()
	_pages_root.add_child(_mode_page)
	_mode_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_setup_page = _build_setup_page()
	_pages_root.add_child(_setup_page)
	_setup_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	get_viewport().size_changed.connect(_apply_safe_margins)
	refresh_title()
	refresh_items()
	_sync_page()


func _build_top_bar(parent: VBoxContainer) -> void:
	var header := PanelContainer.new()
	header.name = "HeaderBanner"
	header.theme_type_variation = &"HeaderBannerPanel"
	parent.add_child(header)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	header.add_child(bar)

	_main_menu_button = Button.new()
	_main_menu_button.name = "MainMenuButton"
	_main_menu_button.text = "◀ Menu principal"
	_main_menu_button.theme_type_variation = &"ActionButton"
	_main_menu_button.custom_minimum_size = Vector2(180.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_main_menu_button.pressed.connect(_ask_main_menu)
	_main_menu_button.focus_entered.connect(_on_focus)
	bar.add_child(_main_menu_button)

	_back_to_modes_button = Button.new()
	_back_to_modes_button.name = "BackToModesButton"
	_back_to_modes_button.text = "◀ Modes"
	_back_to_modes_button.theme_type_variation = &"ActionButton"
	_back_to_modes_button.custom_minimum_size = Vector2(120.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_back_to_modes_button.pressed.connect(_return_to_modes)
	_back_to_modes_button.focus_entered.connect(_on_focus)
	bar.add_child(_back_to_modes_button)

	_title = Label.new()
	_title.name = "TitleLabel"
	_title.theme_type_variation = &"TitleLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bar.add_child(_title)

	_friends_banner = PanelContainer.new()
	_friends_banner.name = "FriendsBadge"
	_friends_banner.theme_type_variation = &"FriendsBanner"
	_friends_banner.size_flags_horizontal = Control.SIZE_SHRINK_END
	bar.add_child(_friends_banner)
	var badge_lbl := Label.new()
	badge_lbl.theme_type_variation = &"BannerLabel"
	badge_lbl.text = "Entre amis"
	_friends_banner.add_child(badge_lbl)


func _build_mode_page() -> Control:
	var box := VBoxContainer.new()
	box.name = "ModeSelectPage"
	box.add_theme_constant_override("separation", 16)

	var subtitle := Label.new()
	subtitle.text = "Choisis le mode de course"
	subtitle.theme_type_variation = &"SubtitleLabel"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	box.add_child(grid)

	for entry: Array in MODES:
		var mode_id: StringName = entry[0]
		var label_text: String = entry[1]
		var desc_text: String = entry[2]
		var tile := Button.new()
		tile.name = "ModeTile_%s" % String(mode_id)
		tile.text = "%s\n%s" % [label_text, desc_text]
		tile.theme_type_variation = &"PrimaryTileButton" if mode_id == &"race" else &"TileButton"
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tile.custom_minimum_size = Vector2(240.0, 110.0)
		tile.pressed.connect(_on_mode_tile_pressed.bind(mode_id))
		tile.focus_entered.connect(_on_focus)
		grid.add_child(tile)
		_mode_tiles[mode_id] = tile

	var opt_row := HBoxContainer.new()
	opt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	opt_row.add_theme_constant_override("separation", 12)
	box.add_child(opt_row)

	_mode_duo_button = Button.new()
	_mode_duo_button.name = "ModeDuoToggle"
	_mode_duo_button.toggle_mode = true
	_mode_duo_button.custom_minimum_size = Vector2(260.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_mode_duo_button.pressed.connect(switch_duo)
	_mode_duo_button.focus_entered.connect(_on_focus)
	opt_row.add_child(_mode_duo_button)

	return box


func _build_setup_page() -> Control:
	var outer := VBoxContainer.new()
	outer.name = "SetupPage"
	outer.add_theme_constant_override("separation", 10)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	outer.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)

	# Mode selector bar.
	var mode_card := _make_card(content, "ModeCard")
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	mode_card.add_child(mode_row)
	_race_mode_button = _choice_button(mode_row, "Course", _select_mode.bind(&"race", true),
			MODES[0][2])
	_grand_prix_button = _choice_button(mode_row, "Grand prix", _select_mode.bind(&"grand_prix", true),
			MODES[1][2])
	_elimination_button = _choice_button(mode_row, "Élimination", _select_mode.bind(&"elimination", true),
			MODES[2][2])
	_time_trial_button = _choice_button(mode_row, "Contre-la-montre", _select_mode.bind(&"time_trial", true),
			MODES[3][2])

	# Two main cards side by side: Circuit & Laps | Players, Driver & Kart.
	var two_cols := HBoxContainer.new()
	two_cols.add_theme_constant_override("separation", 12)
	two_cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(two_cols)

	# Left card: Circuit & Laps.
	var track_card := _make_card(two_cols, "TrackCard")
	track_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var track_col := VBoxContainer.new()
	track_col.add_theme_constant_override("separation", 10)
	track_card.add_child(track_col)
	track_col.add_child(_section_label("Circuit et tours"))

	var track_row := HBoxContainer.new()
	track_row.add_theme_constant_override("separation", 10)
	track_col.add_child(track_row)
	_track_vignette = TrackVignette.new()
	track_row.add_child(_track_vignette)
	_track_button = _choice_button(track_row, "", _ask_track,
			"Changer de circuit (touche C).")
	_track_button.name = "TrackButton"
	_track_button.toggle_mode = false

	var laps_row := HBoxContainer.new()
	laps_row.add_theme_constant_override("separation", 10)
	track_col.add_child(laps_row)
	var laps_title := Label.new()
	laps_title.text = "Tours"
	laps_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	laps_row.add_child(laps_title)
	_laps_minus_button = _step_button(laps_row, "−", -1)
	_laps_label = Label.new()
	_laps_label.custom_minimum_size.x = 120.0
	_laps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	laps_row.add_child(_laps_label)
	_laps_plus_button = _step_button(laps_row, "+", 1)

	# Right card: Players, Driver & Kart.
	var crew_card := _make_card(two_cols, "CrewCard")
	crew_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var crew_col := VBoxContainer.new()
	crew_col.add_theme_constant_override("separation", 10)
	crew_card.add_child(crew_col)
	crew_col.add_child(_section_label("Joueurs, pilote et kart"))

	var players_row := HBoxContainer.new()
	players_row.add_theme_constant_override("separation", 10)
	crew_col.add_child(players_row)
	_players_summary = Label.new()
	_players_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	players_row.add_child(_players_summary)
	if not touch:
		_players_button = Button.new()
		_players_button.name = "PlayersButton"
		_players_button.text = "Joueurs"
		_players_button.theme_type_variation = &"ActionButton"
		_players_button.custom_minimum_size = Vector2(140.0, MenuTheme.TOUCH_MIN_HEIGHT)
		_players_button.pressed.connect(_ask_players)
		_players_button.focus_entered.connect(_on_hint_focus.bind("Configurer 1 à 4 joueurs en écran partagé (touche J)."))
		players_row.add_child(_players_button)

	var deck_row := HBoxContainer.new()
	deck_row.add_theme_constant_override("separation", 10)
	crew_col.add_child(deck_row)
	_driver_kart_label = Label.new()
	_driver_kart_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_driver_kart_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deck_row.add_child(_driver_kart_label)
	_deck_button = Button.new()
	_deck_button.name = "DeckButton"
	_deck_button.theme_type_variation = &"ActionButton"
	_deck_button.custom_minimum_size = Vector2(140.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_deck_button.pressed.connect(_ask_decks)
	_deck_button.focus_entered.connect(_on_hint_focus.bind("Choisir pilote, type de kart et deck d'objets (touche D)."))
	deck_row.add_child(_deck_button)

	# Bot level card.
	var bots_card := _make_card(content, "BotsCard")
	var bots_col := VBoxContainer.new()
	bots_col.add_theme_constant_override("separation", 8)
	bots_card.add_child(bots_col)
	var bots_head := HBoxContainer.new()
	bots_col.add_child(bots_head)
	var bots_title := _section_label("Niveau des bots")
	bots_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bots_head.add_child(bots_title)
	_bot_note = Label.new()
	_bot_note.theme_type_variation = &"SubtitleLabel"
	_bot_note.text = "Change leur précision et leurs réflexes."
	bots_head.add_child(_bot_note)

	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 12)
	bots_col.add_child(level_row)
	for level_idx: int in LEVELS.size():
		var button := Button.new()
		button.name = "BotLevel_%d" % level_idx
		button.text = "%d. %s" % [level_idx + 1, LEVELS[level_idx][0]]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(180.0, MenuTheme.TOUCH_MIN_HEIGHT)
		button.pressed.connect(_select_level.bind(level_idx))
		button.focus_entered.connect(_on_level_focus.bind(level_idx))
		level_row.add_child(button)
		_buttons.append(button)

	# Collapsible Advanced Settings card.
	var adv_card := _make_card(content, "AdvancedCard")
	var adv_col := VBoxContainer.new()
	adv_col.add_theme_constant_override("separation", 10)
	adv_card.add_child(adv_col)

	_advanced_toggle = Button.new()
	_advanced_toggle.name = "AdvancedToggle"
	_advanced_toggle.theme_type_variation = &"CollapseButton"
	_advanced_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_advanced_toggle.custom_minimum_size.y = MenuTheme.TOUCH_MIN_HEIGHT
	_advanced_toggle.pressed.connect(toggle_advanced)
	_advanced_toggle.focus_entered.connect(_on_hint_focus.bind("Règles d'objets, boîtes, modèle de deck, aspiration, clé, Duo, replays et Wi-Fi."))
	adv_col.add_child(_advanced_toggle)

	_advanced_body = VBoxContainer.new()
	_advanced_body.name = "AdvancedBody"
	_advanced_body.add_theme_constant_override("separation", 10)
	_advanced_body.visible = advanced_expanded
	adv_col.add_child(_advanced_body)

	var adv_grid := GridContainer.new()
	adv_grid.columns = 3
	adv_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	adv_grid.add_theme_constant_override("h_separation", 10)
	adv_grid.add_theme_constant_override("v_separation", 10)
	_advanced_body.add_child(adv_grid)

	_preset_button = _adv_button(adv_grid, "PresetButton", switch_preset)
	_boxes_button = _adv_button(adv_grid, "BoxesButton", switch_boxes)
	_deck_model_button = _adv_button(adv_grid, "DeckModelButton", switch_deck_model)
	_slipstream_button = _adv_button(adv_grid, "SlipstreamButton", switch_slipstream)
	_key_button = _adv_button(adv_grid, "KeyButton", switch_key)
	_duo_button = _adv_button(adv_grid, "DuoButton", switch_duo)
	_replays_button = _adv_button(adv_grid, "ReplaysButton", _ask_replays)
	_replays_button.text = "Replays"
	_replays_button.focus_entered.connect(_on_hint_focus.bind("Revoir une course enregistrée à l'identique (touche P)."))
	_network_button = _adv_button(adv_grid, "NetworkButton", _ask_network)
	_network_button.text = "Wi-Fi local"
	_network_button.visible = network_available
	_network_button.focus_entered.connect(_on_hint_focus.bind("Jouer à plusieurs PC sur le réseau local (touche W)."))

	# Contextual single-sentence hint panel.
	var hint_panel := PanelContainer.new()
	hint_panel.name = "OptionHintPanel"
	hint_panel.theme_type_variation = &"HintPanel"
	content.add_child(hint_panel)
	_option_hint = Label.new()
	_option_hint.name = "OptionHintLabel"
	_option_hint.theme_type_variation = &"HintLabel"
	_option_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_option_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_panel.add_child(_option_hint)

	# Bottom Launch Bar.
	var launch_row := HBoxContainer.new()
	launch_row.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(launch_row)
	_launch_button = Button.new()
	_launch_button.name = "LaunchButton"
	_launch_button.theme_type_variation = &"LaunchButton"
	_launch_button.custom_minimum_size = Vector2(340.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_launch_button.pressed.connect(launch)
	_launch_button.focus_entered.connect(_on_focus)
	launch_row.add_child(_launch_button)

	return outer


## Opens the Setup screen with `focused` bot level selected.
func open(focused: int = 1, notice: String = "", mode: StringName = &"") -> void:
	_apply_safe_margins()
	_notice.text = notice
	_notice.visible = not notice.is_empty()
	if not mode.is_empty():
		selected_mode = mode
		_came_from_mode_select = false
	_selected_level = clampi(focused, 0, _buttons.size() - 1)
	active_page = Page.SETUP
	visible = true
	refresh_title()
	refresh_items()
	_sync_page()
	_give_initial_focus()


## Opens the Mode Picker screen (called from MainMenu "Course rapide").
func open_mode_select(focused: int = 1) -> void:
	_apply_safe_margins()
	_notice.text = ""
	_notice.visible = false
	_selected_level = clampi(focused, 0, _buttons.size() - 1)
	active_page = Page.MODE_SELECT
	_came_from_mode_select = true
	visible = true
	refresh_title()
	refresh_items()
	_sync_page()
	_give_initial_focus()


func close() -> void:
	visible = false


func toggle_advanced() -> void:
	advanced_expanded = not advanced_expanded
	menu_sound.emit(&"menu_deplacement")
	_sync_advanced()


func launch() -> void:
	if not visible:
		return
	match selected_mode:
		&"grand_prix":
			_ask_grand_prix()
		&"elimination":
			_ask_elimination()
		&"time_trial":
			_ask_time_trial()
		_:
			_choose(_selected_level)


## The item buttons and their contextual explanation, as the choices stand.
func refresh_items() -> void:
	if _preset_button == null:
		return
	_sync_mode_availability()
	var rules := presets[preset] if preset < presets.size() else null
	_preset_button.text = "Règles : %s" % (rules.display_name if rules != null else "-")
	var model_index := clampi(deck_model, 0, ItemRules.DECK_MODEL_NAMES.size() - 1)
	_boxes_button.disabled = model_index != ItemRules.DeckModel.CLASSIC
	var visible_colours := colour_boxes and not _boxes_button.disabled
	_boxes_button.text = "Boîtes : de couleur" if visible_colours else "Boîtes : mystère"
	_deck_model_button.text = "Modèle : %s" % ItemRules.DECK_MODEL_NAMES[model_index]
	_deck_button.text = "Deck" if players <= 1 else "Decks"
	_slipstream_button.text = "Aspiration : oui" if slipstream else "Aspiration : non"
	_key_button.text = "Clé : activée" if key_enabled else "Clé : coupée"
	_duo_button.disabled = not duo_available or selected_mode == &"elimination" or selected_mode == &"time_trial"
	_duo_button.text = "Duo : activé" if duo else "Duo : coupé"
	if _mode_duo_button != null:
		_mode_duo_button.disabled = not duo_available
		_mode_duo_button.text = "Option Duo : activée" if duo else "Option Duo : coupée"
		_mode_duo_button.theme_type_variation = &"SelectedChoiceButton" if duo else &"ChoiceButton"
		_mode_duo_button.set_pressed_no_signal(duo)

	for i: int in _buttons.size():
		var is_sel := i == _selected_level
		_buttons[i].theme_type_variation = &"SelectedChoiceButton" if is_sel else &"ChoiceButton"
		_buttons[i].set_pressed_no_signal(is_sel)
		_buttons[i].disabled = selected_mode == &"time_trial"
	_bot_note.text = "Pas de bots en contre-la-montre." if selected_mode == &"time_trial" \
			else "Change leur précision et leurs réflexes."

	_sync_mode_buttons()
	_sync_advanced()
	if _option_hint.text.is_empty():
		_option_hint.text = rules.description if rules != null else String(MODES[0][2])


## The next preset of the rules.
func switch_preset() -> void:
	if not visible or presets.is_empty():
		return
	preset = (preset + 1) % presets.size()
	menu_sound.emit(&"menu_valider")
	refresh_items()
	var rules := presets[preset] if preset < presets.size() else null
	_set_hint(rules.description if rules != null else "")
	items_changed.emit(preset, colour_boxes)


## Mystery boxes or boxes of colour.
func switch_boxes() -> void:
	if not visible or deck_model != ItemRules.DeckModel.CLASSIC:
		return
	colour_boxes = not colour_boxes
	menu_sound.emit(&"menu_valider")
	refresh_items()
	_set_hint(_boxes_hint_text())
	items_changed.emit(preset, colour_boxes)


## Classic (4 slots), Model A ("le pari"), or Model B ("devant, derrière").
func switch_deck_model() -> void:
	if not visible:
		return
	deck_model = (deck_model + 1) % ItemRules.DeckModel.size()
	menu_sound.emit(&"menu_valider")
	refresh_items()
	_set_hint(_deck_model_hint_text())
	deck_model_changed.emit(deck_model)


## Slipstream behind leading karts: on or off.
func switch_slipstream() -> void:
	if not visible:
		return
	slipstream = not slipstream
	menu_sound.emit(&"menu_valider")
	refresh_items()
	refresh_title()
	_set_hint("Aspiration activée : rouler juste derrière un autre kart donne de l'élan." \
			if slipstream else "Aspiration désactivée.")
	slipstream_changed.emit(slipstream)


func switch_key() -> void:
	if not visible:
		return
	key_enabled = not key_enabled
	menu_sound.emit(&"menu_valider")
	refresh_items()
	refresh_title()
	_set_hint("Clé activée : le portail du raccourci s'ouvre avec la clé." \
			if key_enabled else "Clé coupée : tracé sans portail.")
	key_changed.emit(key_enabled)


func switch_duo() -> void:
	if not visible or not duo_available:
		return
	duo = not duo
	menu_sound.emit(&"menu_valider")
	refresh_items()
	refresh_title()
	_set_hint("Mode Duo activé : équipes de 2, sans tir ami." \
			if duo else "Mode Duo coupé : chacun pour soi.")
	duo_changed.emit(duo)


## "toi contre 7 bots" alone, "2 joueurs et 6 bots" in split screen.
func refresh_title() -> void:
	if _title == null:
		return
	var who := "toi contre %d bots" % bots if players <= 1 else "%d joueurs et %d bots" % [players, bots]
	if active_page == Page.MODE_SELECT:
		_title.text = "Course rapide · Mode"
	else:
		_title.text = "Course : %s · %d tours · %s" % [track_name, laps, who]
	if _track_button != null:
		_track_button.text = "Circuit : %s" % track_name
	if _track_vignette != null:
		_track_vignette.road_color = track_road_color
		_track_vignette.grass_color = track_grass_color
		_track_vignette.queue_redraw()
	if _laps_label != null:
		if selected_mode == &"elimination":
			_laps_label.text = "Sans limite"
		else:
			_laps_label.text = "%d tour%s" % [laps, "s" if laps > 1 else ""]
	if _laps_minus_button != null and _laps_plus_button != null:
		var laps_locked := selected_mode == &"elimination"
		_laps_minus_button.disabled = laps_locked or laps <= 1
		_laps_plus_button.disabled = laps_locked or laps >= 9
	if _players_summary != null:
		_players_summary.text = "1 joueur (solo) · %d bots" % bots if players <= 1 \
				else "%d joueurs · %d bots" % [players, bots]
	if _driver_kart_label != null:
		var drv := driver_name if not driver_name.is_empty() else "Par défaut"
		var krt := kart_name if not kart_name.is_empty() else "Équilibré"
		_driver_kart_label.text = "Pilote : %s · Kart : %s" % [drv, krt]


func _select_mode(mode_id: StringName, play_sound: bool = false) -> void:
	if mode_id == &"grand_prix" and not grand_prix_available:
		return
	if mode_id == &"elimination" and not elimination_available:
		return
	selected_mode = mode_id
	if play_sound and visible:
		menu_sound.emit(&"menu_valider")
	refresh_items()
	refresh_title()
	for entry: Array in MODES:
		if entry[0] == mode_id:
			_set_hint(entry[2])
			break


func _on_mode_tile_pressed(mode_id: StringName) -> void:
	if mode_id == &"grand_prix" and not grand_prix_available:
		return
	if mode_id == &"elimination" and not elimination_available:
		return
	selected_mode = mode_id
	_came_from_mode_select = true
	active_page = Page.SETUP
	if visible:
		menu_sound.emit(&"menu_valider")
	refresh_title()
	refresh_items()
	_sync_page()
	_give_initial_focus()


func _return_to_modes() -> void:
	if not visible:
		return
	active_page = Page.MODE_SELECT
	menu_sound.emit(&"menu_retour")
	refresh_title()
	refresh_items()
	_sync_page()
	_give_initial_focus()


func _select_level(level_idx: int) -> void:
	if not visible or selected_mode == &"time_trial":
		return
	_selected_level = clampi(level_idx, 0, LEVELS.size() - 1)
	menu_sound.emit(&"menu_valider")
	refresh_items()
	_set_hint(LEVELS[_selected_level][1])


func _step_laps(delta: int) -> void:
	if not visible or selected_mode == &"elimination":
		return
	var next := clampi(laps + delta, 1, 9)
	if next == laps:
		return
	laps = next
	menu_sound.emit(&"menu_valider")
	refresh_title()
	laps_changed.emit(laps)


func _sync_page() -> void:
	if _mode_page == null or _setup_page == null:
		return
	_mode_page.visible = active_page == Page.MODE_SELECT
	_setup_page.visible = active_page == Page.SETUP
	_back_to_modes_button.visible = active_page == Page.SETUP and _came_from_mode_select
	_friends_banner.visible = friends_mode


func _sync_mode_availability() -> void:
	if _grand_prix_button != null:
		_grand_prix_button.disabled = not grand_prix_available
	if _elimination_button != null:
		_elimination_button.disabled = not elimination_available
	if _mode_tiles.has(&"grand_prix"):
		_mode_tiles[&"grand_prix"].disabled = not grand_prix_available
	if _mode_tiles.has(&"elimination"):
		_mode_tiles[&"elimination"].disabled = not elimination_available


func _sync_mode_buttons() -> void:
	var pairs: Array[Array] = [
		[_race_mode_button, &"race", "Lancer la course"],
		[_grand_prix_button, &"grand_prix", "Lancer le Grand prix"],
		[_elimination_button, &"elimination", "Lancer l'Élimination"],
		[_time_trial_button, &"time_trial", "Lancer le Contre-la-montre"],
	]
	for pair: Array in pairs:
		var btn := pair[0] as Button
		var mode_id: StringName = pair[1]
		var launch_text: String = pair[2]
		if btn == null:
			continue
		var active := selected_mode == mode_id
		btn.theme_type_variation = &"SelectedChoiceButton" if active else &"ChoiceButton"
		btn.set_pressed_no_signal(active)
		if active and _launch_button != null:
			_launch_button.text = launch_text


func _sync_advanced() -> void:
	if _advanced_toggle == null or _advanced_body == null:
		return
	_advanced_body.visible = advanced_expanded
	_advanced_toggle.text = "Réglages avancés ▾" if advanced_expanded else "Réglages avancés ▸"


func _give_initial_focus() -> void:
	_opening = true
	var target: Control = null
	if active_page == Page.MODE_SELECT:
		target = _mode_tiles.get(selected_mode, _mode_tiles.get(&"race"))
	elif selected_mode == &"race" and not _came_from_mode_select and not _buttons.is_empty():
		target = _buttons[_selected_level]
	else:
		target = _launch_button
	if target != null and target.is_visible_in_tree():
		target.grab_focus()
	_opening = false


func _apply_theme() -> void:
	if _root != null and _default_theme != null and _friends_theme != null:
		_root.theme = _friends_theme if friends_mode else _default_theme
	if _friends_banner != null:
		_friends_banner.visible = friends_mode


func _apply_safe_margins() -> void:
	if _margins != null and is_inside_tree():
		MenuTheme.apply_safe_margins(_margins, get_viewport().get_visible_rect().size)


func _set_hint(text: String) -> void:
	if _option_hint != null and not text.is_empty():
		_option_hint.text = text


func _boxes_hint_text() -> String:
	return "Boîtes de couleur : rouge attaque, vert défense, orange turbo." \
			if colour_boxes and deck_model == ItemRules.DeckModel.CLASSIC \
			else "Boîtes mystère : la famille dépend de ta place."


func _deck_model_hint_text() -> String:
	match clampi(deck_model, 0, ItemRules.DECK_MODEL_NAMES.size() - 1):
		ItemRules.DeckModel.MODEL_A:
			return "Le pari : deux objets par famille, stables ou qui grandissent avec le retard."
		ItemRules.DeckModel.MODEL_B:
			return "Devant / derrière : un objet de base devant, un objet fort avec le retard."
	return "Classique : un objet par famille et un emplacement libre."


## Moving from button to button sounds, not the focus given on opening.
func _on_focus() -> void:
	if visible and not _opening:
		menu_sound.emit(&"menu_deplacement")


func _on_hint_focus(hint_text: String) -> void:
	if visible and not _opening:
		_set_hint(hint_text)
	_on_focus()


func _on_level_focus(chosen_level: int) -> void:
	if visible and not _opening:
		_set_hint(LEVELS[chosen_level][1])
	_on_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var button := event as InputEventJoypadButton
	if button != null and button.pressed:
		if button.button_index == JOY_BUTTON_A:
			var focused := get_viewport().gui_get_focus_owner() as Button
			if focused != null and is_ancestor_of(focused) and not focused.disabled:
				get_viewport().set_input_as_handled()
				focused.pressed.emit()
				return
		if button.button_index == JOY_BUTTON_B:
			get_viewport().set_input_as_handled()
			_go_back()
			return
		if button.button_index == JOY_BUTTON_Y and not touch:
			get_viewport().set_input_as_handled()
			_ask_players()
			return
		if button.button_index == JOY_BUTTON_X:
			get_viewport().set_input_as_handled()
			_ask_decks()
			return
		if button.button_index == JOY_BUTTON_BACK:
			get_viewport().set_input_as_handled()
			_ask_replays()
			return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_BACKSPACE:
		get_viewport().set_input_as_handled()
		_go_back()
		return
	if key.physical_keycode == KEY_J and not touch:
		get_viewport().set_input_as_handled()
		_ask_players()
		return
	if key.physical_keycode == KEY_D:
		get_viewport().set_input_as_handled()
		_ask_decks()
		return
	if key.physical_keycode == KEY_C:
		get_viewport().set_input_as_handled()
		_ask_track()
		return
	if key.physical_keycode == KEY_P:
		get_viewport().set_input_as_handled()
		_ask_replays()
		return
	if key.physical_keycode == KEY_G and grand_prix_available:
		get_viewport().set_input_as_handled()
		_ask_grand_prix()
		return
	if key.physical_keycode == KEY_E and elimination_available:
		get_viewport().set_input_as_handled()
		_ask_elimination()
		return
	if key.physical_keycode == KEY_T:
		get_viewport().set_input_as_handled()
		_ask_time_trial()
		return
	if key.physical_keycode == KEY_W and network_available:
		get_viewport().set_input_as_handled()
		_ask_network()
		return
	if key.physical_keycode == KEY_R or key.physical_keycode == KEY_B or key.physical_keycode == KEY_M:
		get_viewport().set_input_as_handled()
		if key.physical_keycode == KEY_R:
			switch_preset()
		elif key.physical_keycode == KEY_B:
			switch_boxes()
		else:
			switch_deck_model()
		return
	if key.physical_keycode == KEY_A:
		get_viewport().set_input_as_handled()
		switch_slipstream()
		return
	if key.physical_keycode == KEY_U and duo_available:
		get_viewport().set_input_as_handled()
		switch_duo()
		return
	for level_idx: int in LEVELS.size():
		if key.physical_keycode == KEY_1 + level_idx or key.physical_keycode == KEY_KP_1 + level_idx:
			_choose(level_idx)
			get_viewport().set_input_as_handled()
			return


func _go_back() -> void:
	if active_page == Page.SETUP and _came_from_mode_select:
		_return_to_modes()
	else:
		_ask_main_menu()


func _ask_players() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		players_requested.emit()


func _ask_main_menu() -> void:
	if visible:
		menu_sound.emit(&"menu_retour")
		main_menu_requested.emit()


func _ask_track() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		track_requested.emit()


func _ask_decks() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		decks_requested.emit()


func _ask_replays() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		replays_requested.emit()


func _ask_time_trial() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		time_trial_requested.emit()


func _ask_grand_prix() -> void:
	if visible and grand_prix_available:
		menu_sound.emit(&"menu_valider")
		grand_prix_requested.emit(_selected_level)


func _ask_elimination() -> void:
	if visible and elimination_available:
		menu_sound.emit(&"menu_valider")
		elimination_requested.emit(_selected_level)


func _ask_network() -> void:
	if visible and network_available:
		menu_sound.emit(&"menu_valider")
		network_requested.emit()


func _choose(chosen_level: int) -> void:
	if visible:
		_selected_level = clampi(chosen_level, 0, LEVELS.size() - 1)
		menu_sound.emit(&"menu_valider")
		level_chosen.emit(_selected_level)


func _make_card(parent: Control, card_name: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = card_name
	card.theme_type_variation = &"SettingCardPanel"
	parent.add_child(card)
	return card


func _section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.theme_type_variation = &"SectionLabel"
	return lbl


func _choice_button(parent: Control, text: String, action: Callable, hint_text: String = "") -> Button:
	var btn := Button.new()
	btn.text = text
	btn.toggle_mode = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(140.0, MenuTheme.TOUCH_MIN_HEIGHT)
	btn.theme_type_variation = &"ChoiceButton"
	btn.pressed.connect(action)
	if hint_text.is_empty():
		btn.focus_entered.connect(_on_focus)
	else:
		btn.focus_entered.connect(_on_hint_focus.bind(hint_text))
	parent.add_child(btn)
	return btn


func _step_button(parent: Control, text: String, delta: int) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.theme_type_variation = &"ActionButton"
	btn.custom_minimum_size = Vector2(MenuTheme.TOUCH_MIN_HEIGHT, MenuTheme.TOUCH_MIN_HEIGHT)
	btn.pressed.connect(_step_laps.bind(delta))
	btn.focus_entered.connect(_on_hint_focus.bind("Nombre de tours de la course (1 à 9)."))
	parent.add_child(btn)
	return btn


func _adv_button(parent: Control, node_name: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(180.0, MenuTheme.TOUCH_MIN_HEIGHT)
	btn.theme_type_variation = &"ChoiceButton"
	btn.pressed.connect(action)
	btn.focus_entered.connect(_on_adv_focus.bind(btn))
	parent.add_child(btn)
	return btn


func _on_adv_focus(btn: Button) -> void:
	if btn == _preset_button:
		var rules := presets[preset] if preset < presets.size() else null
		_set_hint(rules.description if rules != null else "")
	elif btn == _boxes_button:
		_set_hint(_boxes_hint_text())
	elif btn == _deck_model_button:
		_set_hint(_deck_model_hint_text())
	elif btn == _slipstream_button:
		_set_hint("Aspiration activée : rouler juste derrière un autre kart donne de l'élan." \
				if slipstream else "Aspiration désactivée.")
	elif btn == _key_button:
		_set_hint("Clé activée : le portail du raccourci s'ouvre avec la clé." \
				if key_enabled else "Clé coupée : tracé sans portail.")
	elif btn == _duo_button:
		_set_hint("Mode Duo activé : équipes de 2, sans tir ami." \
				if duo else "Mode Duo coupé : chacun pour soi.")
	_on_focus()
