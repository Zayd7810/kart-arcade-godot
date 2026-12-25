class_name MainMenu
extends CanvasLayer
## Main menu "E" (tiles + top tab bar) with a dedicated "Entre amis" space.
## Styled exclusively through MenuTheme (default and friends variations) and
## designed phone-first (>= 48 dp touch buttons, notch-safe margins, full
## gamepad and keyboard navigation).

signal quick_race_requested
signal mode_race_requested(mode: StringName)
signal players_requested
signal network_requested
signal replays_requested
signal decks_requested
signal settings_requested
signal character_selected(character: CharacterDef)
signal kart_selected(kart_stats: KartStats)
signal menu_sound(sound_name: StringName)

enum Tab {
	SHOP,
	COLLECTION,
	HOME,
	CAREER,
	RANKED,
}

enum CollectionSub {
	DRIVERS,
	ITEMS,
	KARTS,
	COSMETICS,
}

const TAB_NAMES: Array[String] = ["Boutique", "Collection", "Accueil", "Carrière", "Classé"]
const COLLECTION_SUB_NAMES: Array[String] = ["Pilotes", "Objets", "Karts", "Cosmétiques"]

var profile: PlayerProfile = PlayerProfile.new()
var character_pool: Array[CharacterDef] = []
var selected_character: CharacterDef
var kart_pool: Array[KartStats] = []
var selected_kart: KartStats
var deck_summary_text: String = ""
var network_available: bool = OS.has_feature("pc")
var input_blocked: bool = false

var active_tab: int = Tab.HOME
var active_subtab: int = CollectionSub.DRIVERS
var in_friends: bool = false

var _default_theme: Theme
var _friends_theme: Theme
var _root: Control
var _margins: MarginContainer
var _money_badge: PanelContainer
var _money_label: Label
var _tab_bar_panel: PanelContainer
var _tab_buttons: Array[Button] = []
var _settings_button: Button
var _friends_banner: PanelContainer
var _quit_friends_button: Button
var _pages_root: Control
var _tab_pages: Array[Control] = []
var _friends_page: Control

var _career_tile: Button
var _hero_slot: Control
var _quick_race_tile: Button
var _friends_tile: Button

var _subtab_buttons: Array[Button] = []
var _subtab_pages: Array[Control] = []
var _drivers_grid: GridContainer
var _driver_buttons: Array[Button] = []
var _driver_detail: Label
var _deck_button: Button
var _deck_summary: Label
var _karts_grid: GridContainer
var _kart_buttons: Array[Button] = []
var _kart_detail: Label
var _karts_deck_button: Button
var _cosmetics_placeholder: Button

var _shop_placeholder: Button
var _career_placeholder: Button
var _ranked_placeholder: Button

var _friends_grid: GridContainer
var _friends_players_button: Button
var _friends_race_button: Button
var _friends_network_button: Button
var _friends_gp_button: Button
var _friends_elim_button: Button
var _friends_duo_button: Button
var _friends_tt_button: Button
var _friends_replays_button: Button

var _built_characters: Array[CharacterDef] = []
var _built_karts: Array[KartStats] = []
var _opening: bool = false


func _ready() -> void:
	layer = 9
	visible = false
	_default_theme = MenuTheme.build(MenuTheme.VariantKind.DEFAULT)
	_friends_theme = MenuTheme.build(MenuTheme.VariantKind.FRIENDS)

	_root = Control.new()
	_root.name = "MenuRoot"
	_root.theme = _default_theme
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
	shell.add_theme_constant_override("separation", 18)
	_margins.add_child(shell)

	_build_top_bar(shell)

	_pages_root = Control.new()
	_pages_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pages_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(_pages_root)

	_tab_pages.append(_build_placeholder_page("Boutique", "Boutique — bientôt", true))
	_tab_pages.append(_build_collection_page())
	_tab_pages.append(_build_home_page())
	_tab_pages.append(_build_placeholder_page("Carrière", "Carrière — bientôt", false))
	_tab_pages.append(_build_placeholder_page("Classé", "Classé — bientôt", false, true))
	for page: Control in _tab_pages:
		_pages_root.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_friends_page = _build_friends_page()
	_pages_root.add_child(_friends_page)
	_friends_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	get_viewport().size_changed.connect(_apply_safe_margins)
	refresh()


func open(tab: int = Tab.HOME, friends: bool = false) -> void:
	_apply_safe_margins()
	active_tab = clampi(tab, 0, TAB_NAMES.size() - 1)
	in_friends = friends
	visible = true
	refresh()
	_focus_current_area(true)


func close() -> void:
	visible = false


## Switches to `tab` (0..4). Emits navigation sound when `play_sound` is true.
func select_tab(tab: int, play_sound: bool = true) -> void:
	var target := clampi(tab, 0, TAB_NAMES.size() - 1)
	var changed := in_friends or active_tab != target
	in_friends = false
	active_tab = target
	if play_sound and changed and visible:
		menu_sound.emit(&"menu_deplacement")
	refresh()
	if visible:
		_focus_current_area(true)


## Steps `delta` tabs (+1 or -1) with wrap-around across the 5 tabs.
func step_tab(delta: int) -> void:
	if in_friends:
		return
	select_tab(posmod(active_tab + delta, TAB_NAMES.size()), true)


func select_collection_sub(subtab: int, play_sound: bool = true) -> void:
	var target := clampi(subtab, 0, COLLECTION_SUB_NAMES.size() - 1)
	var changed := active_subtab != target
	active_subtab = target
	if play_sound and changed and visible:
		menu_sound.emit(&"menu_deplacement")
	refresh()
	if visible and active_tab == Tab.COLLECTION and not in_friends:
		_focus_current_area(true)


func enter_friends() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
	in_friends = true
	refresh()
	if visible:
		_focus_current_area(true)


func exit_friends() -> void:
	if not in_friends:
		return
	if visible:
		menu_sound.emit(&"menu_retour")
	in_friends = false
	active_tab = Tab.HOME
	refresh()
	if visible:
		_focus_current_area(true)


func refresh() -> void:
	if _root == null:
		return
	_root.theme = _friends_theme if in_friends else _default_theme
	var money_amount := profile.money if profile != null else 0
	_money_label.text = "Argent : %d" % money_amount
	_money_badge.visible = not in_friends
	_tab_bar_panel.visible = not in_friends
	_settings_button.visible = not in_friends
	_friends_banner.visible = in_friends
	_quit_friends_button.visible = in_friends

	for i: int in _tab_buttons.size():
		var is_active := not in_friends and i == active_tab
		_tab_buttons[i].theme_type_variation = &"ActiveTabButton" if is_active else &"TabButton"
		_tab_buttons[i].set_pressed_no_signal(is_active)

	for i: int in _tab_pages.size():
		_tab_pages[i].visible = not in_friends and i == active_tab
	_friends_page.visible = in_friends

	_friends_network_button.visible = network_available

	_sync_collection_lists()
	for i: int in _subtab_buttons.size():
		var active_sub := i == active_subtab
		_subtab_buttons[i].theme_type_variation = &"ActiveSubTabButton" if active_sub else &"SubTabButton"
		_subtab_buttons[i].set_pressed_no_signal(active_sub)
	for i: int in _subtab_pages.size():
		_subtab_pages[i].visible = i == active_subtab

	for i: int in _driver_buttons.size():
		var is_chosen := i < _built_characters.size() and _built_characters[i] == selected_character
		_driver_buttons[i].theme_type_variation = &"ActiveChipButton" if is_chosen else &"ChipButton"
		_driver_buttons[i].set_pressed_no_signal(is_chosen)
	_driver_detail.text = _driver_detail_text()
	_deck_summary.text = deck_summary_text if not deck_summary_text.is_empty() else "Deck prêt pour la course."

	for i: int in _kart_buttons.size():
		var is_chosen := i < _built_karts.size() and _built_karts[i] == selected_kart
		_kart_buttons[i].theme_type_variation = &"ActiveChipButton" if is_chosen else &"ChipButton"
		_kart_buttons[i].set_pressed_no_signal(is_chosen)
	_kart_detail.text = DeckScreen.kart_detail(selected_kart) if selected_kart != null else ""

	_wire_neighbors()


func _build_top_bar(parent: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.name = "TopBar"
	bar.add_theme_constant_override("separation", 12)
	parent.add_child(bar)

	_money_badge = PanelContainer.new()
	_money_badge.name = "MoneyBadge"
	_money_badge.theme_type_variation = &"MoneyBadge"
	_money_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.add_child(_money_badge)
	_money_label = Label.new()
	_money_label.name = "MoneyLabel"
	_money_label.theme_type_variation = &"MoneyLabel"
	_money_badge.add_child(_money_label)

	var left_spacer := Control.new()
	left_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(left_spacer)

	# Centered tab bar that does not stretch across the full screen width.
	_tab_bar_panel = PanelContainer.new()
	_tab_bar_panel.name = "TabBarPanel"
	_tab_bar_panel.theme_type_variation = &"TopBarPanel"
	_tab_bar_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar.add_child(_tab_bar_panel)
	var tab_row := HBoxContainer.new()
	tab_row.name = "TabBar"
	tab_row.add_theme_constant_override("separation", 6)
	_tab_bar_panel.add_child(tab_row)
	for i: int in TAB_NAMES.size():
		var btn := Button.new()
		btn.name = "Tab_%s" % TAB_NAMES[i]
		btn.text = TAB_NAMES[i]
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(118.0, MenuTheme.TOUCH_MIN_HEIGHT)
		btn.pressed.connect(select_tab.bind(i, true))
		btn.focus_entered.connect(_on_focus)
		tab_row.add_child(btn)
		_tab_buttons.append(btn)

	_friends_banner = PanelContainer.new()
	_friends_banner.name = "FriendsBanner"
	_friends_banner.theme_type_variation = &"FriendsBanner"
	_friends_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar.add_child(_friends_banner)
	var banner_label := Label.new()
	banner_label.name = "FriendsBannerLabel"
	banner_label.theme_type_variation = &"BannerLabel"
	banner_label.text = "Tout est ouvert · rien à gagner ici"
	_friends_banner.add_child(banner_label)

	var right_spacer := Control.new()
	right_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(right_spacer)

	_settings_button = Button.new()
	_settings_button.name = "SettingsButton"
	_settings_button.text = "Réglages"
	_settings_button.theme_type_variation = &"ActionButton"
	_settings_button.custom_minimum_size = Vector2(130.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_settings_button.pressed.connect(_on_settings_pressed)
	_settings_button.focus_entered.connect(_on_focus)
	bar.add_child(_settings_button)

	_quit_friends_button = Button.new()
	_quit_friends_button.name = "QuitFriendsButton"
	_quit_friends_button.text = "Quitter"
	_quit_friends_button.theme_type_variation = &"ActionButton"
	_quit_friends_button.custom_minimum_size = Vector2(130.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_quit_friends_button.pressed.connect(exit_friends)
	_quit_friends_button.focus_entered.connect(_on_focus)
	bar.add_child(_quit_friends_button)


func _build_home_page() -> Control:
	var row := HBoxContainer.new()
	row.name = "HomePage"
	row.add_theme_constant_override("separation", 18)

	_career_tile = Button.new()
	_career_tile.name = "CareerTile"
	_career_tile.text = "Carrière\n\nBientôt"
	_career_tile.disabled = true
	_career_tile.focus_mode = Control.FOCUS_NONE
	_career_tile.theme_type_variation = &"DisabledTileButton"
	_career_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_career_tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_career_tile.size_flags_stretch_ratio = 1.0
	_career_tile.custom_minimum_size = Vector2(220.0, MenuTheme.TOUCH_MIN_HEIGHT)
	row.add_child(_career_tile)

	var hero_frame := PanelContainer.new()
	hero_frame.name = "HeroFrame"
	hero_frame.theme_type_variation = &"HeroPanel"
	hero_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_frame.size_flags_stretch_ratio = 1.25
	hero_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hero_frame)

	_hero_slot = Control.new()
	_hero_slot.name = "HeroSlot"
	_hero_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hero_slot.focus_mode = Control.FOCUS_NONE
	_hero_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_frame.add_child(_hero_slot)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 16)
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	row.add_child(right_col)

	_quick_race_tile = Button.new()
	_quick_race_tile.name = "QuickRaceTile"
	_quick_race_tile.text = "Course rapide\nChoisis mode et circuit"
	_quick_race_tile.theme_type_variation = &"PrimaryTileButton"
	_quick_race_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_race_tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_quick_race_tile.custom_minimum_size = Vector2(220.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_quick_race_tile.pressed.connect(_on_quick_race_pressed)
	_quick_race_tile.focus_entered.connect(_on_focus)
	right_col.add_child(_quick_race_tile)

	_friends_tile = Button.new()
	_friends_tile.name = "FriendsTile"
	_friends_tile.text = "Entre amis\nTout est ouvert · rien à gagner"
	_friends_tile.theme_type_variation = &"FriendsTileButton"
	_friends_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friends_tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_friends_tile.custom_minimum_size = Vector2(220.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_friends_tile.pressed.connect(enter_friends)
	_friends_tile.focus_entered.connect(_on_focus)
	right_col.add_child(_friends_tile)

	return row


func _build_collection_page() -> Control:
	var col := VBoxContainer.new()
	col.name = "CollectionPage"
	col.add_theme_constant_override("separation", 14)

	var sub_row := HBoxContainer.new()
	sub_row.name = "CollectionSubTabs"
	sub_row.add_theme_constant_override("separation", 10)
	col.add_child(sub_row)
	for i: int in COLLECTION_SUB_NAMES.size():
		var btn := Button.new()
		btn.name = "SubTab_%s" % COLLECTION_SUB_NAMES[i]
		btn.text = COLLECTION_SUB_NAMES[i]
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(150.0, MenuTheme.TOUCH_MIN_HEIGHT)
		btn.pressed.connect(select_collection_sub.bind(i, true))
		btn.focus_entered.connect(_on_focus)
		sub_row.add_child(btn)
		_subtab_buttons.append(btn)

	var body := PanelContainer.new()
	body.theme_type_variation = &"CardPanel"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(stack)

	# Sub-tab 0: Pilotes.
	var drivers_box := VBoxContainer.new()
	drivers_box.name = "DriversSubPage"
	drivers_box.add_theme_constant_override("separation", 12)
	stack.add_child(drivers_box)
	drivers_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	drivers_box.add_child(scroll)
	_drivers_grid = GridContainer.new()
	_drivers_grid.columns = 4
	_drivers_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drivers_grid.add_theme_constant_override("h_separation", 10)
	_drivers_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_drivers_grid)
	_driver_detail = Label.new()
	_driver_detail.theme_type_variation = &"SubtitleLabel"
	_driver_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	drivers_box.add_child(_driver_detail)
	_subtab_pages.append(drivers_box)

	# Sub-tab 1: Objets (deck).
	var items_box := VBoxContainer.new()
	items_box.name = "ItemsSubPage"
	items_box.alignment = BoxContainer.ALIGNMENT_CENTER
	items_box.add_theme_constant_override("separation", 16)
	stack.add_child(items_box)
	items_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var items_title := Label.new()
	items_title.text = "Deck du joueur 1"
	items_title.theme_type_variation = &"TitleLabel"
	items_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	items_box.add_child(items_title)
	_deck_summary = Label.new()
	_deck_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_deck_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	items_box.add_child(_deck_summary)
	var deck_btn_row := HBoxContainer.new()
	deck_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	items_box.add_child(deck_btn_row)
	_deck_button = Button.new()
	_deck_button.name = "OpenDecksButton"
	_deck_button.text = "Modifier le deck"
	_deck_button.theme_type_variation = &"ActionButton"
	_deck_button.custom_minimum_size = Vector2(240.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_deck_button.pressed.connect(_on_decks_pressed)
	_deck_button.focus_entered.connect(_on_focus)
	deck_btn_row.add_child(_deck_button)
	_subtab_pages.append(items_box)

	# Sub-tab 2: Karts.
	var karts_box := VBoxContainer.new()
	karts_box.name = "KartsSubPage"
	karts_box.alignment = BoxContainer.ALIGNMENT_CENTER
	karts_box.add_theme_constant_override("separation", 16)
	stack.add_child(karts_box)
	karts_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var karts_title := Label.new()
	karts_title.text = "Type de kart du joueur 1"
	karts_title.theme_type_variation = &"TitleLabel"
	karts_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	karts_box.add_child(karts_title)
	_karts_grid = GridContainer.new()
	_karts_grid.columns = 2
	_karts_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_karts_grid.add_theme_constant_override("h_separation", 14)
	_karts_grid.add_theme_constant_override("v_separation", 14)
	karts_box.add_child(_karts_grid)
	_kart_detail = Label.new()
	_kart_detail.theme_type_variation = &"SubtitleLabel"
	_kart_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kart_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	karts_box.add_child(_kart_detail)
	var karts_deck_row := HBoxContainer.new()
	karts_deck_row.alignment = BoxContainer.ALIGNMENT_CENTER
	karts_box.add_child(karts_deck_row)
	_karts_deck_button = Button.new()
	_karts_deck_button.name = "OpenKartsDeckButton"
	_karts_deck_button.text = "Ouvrir l'écran Deck"
	_karts_deck_button.theme_type_variation = &"ActionButton"
	_karts_deck_button.custom_minimum_size = Vector2(240.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_karts_deck_button.pressed.connect(_on_decks_pressed)
	_karts_deck_button.focus_entered.connect(_on_focus)
	karts_deck_row.add_child(_karts_deck_button)
	_subtab_pages.append(karts_box)

	# Sub-tab 3: Cosmétiques ("bientôt", non clickable).
	var cosm_box := CenterContainer.new()
	cosm_box.name = "CosmeticsSubPage"
	stack.add_child(cosm_box)
	cosm_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cosmetics_placeholder = Button.new()
	_cosmetics_placeholder.name = "CosmeticsSoon"
	_cosmetics_placeholder.text = "Cosmétiques — bientôt"
	_cosmetics_placeholder.disabled = true
	_cosmetics_placeholder.focus_mode = Control.FOCUS_NONE
	_cosmetics_placeholder.theme_type_variation = &"DisabledTileButton"
	_cosmetics_placeholder.custom_minimum_size = Vector2(360.0, 120.0)
	cosm_box.add_child(_cosmetics_placeholder)
	_subtab_pages.append(cosm_box)

	return col


func _build_placeholder_page(node_name: String, label_text: String, is_shop: bool, is_ranked: bool = false) -> Control:
	var center := CenterContainer.new()
	center.name = node_name + "Page"
	var btn := Button.new()
	btn.name = node_name + "Soon"
	btn.text = label_text
	btn.disabled = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.theme_type_variation = &"DisabledTileButton"
	btn.custom_minimum_size = Vector2(440.0, 180.0)
	center.add_child(btn)
	if is_shop:
		_shop_placeholder = btn
	elif is_ranked:
		_ranked_placeholder = btn
	else:
		_career_placeholder = btn
	return center


func _build_friends_page() -> Control:
	var center := CenterContainer.new()
	center.name = "FriendsPage"
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	card.add_child(col)

	var title := Label.new()
	title.text = "Entre amis · Jeu libre"
	title.theme_type_variation = &"TitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	_friends_grid = GridContainer.new()
	_friends_grid.columns = 4
	_friends_grid.add_theme_constant_override("h_separation", 14)
	_friends_grid.add_theme_constant_override("v_separation", 14)
	col.add_child(_friends_grid)

	_friends_players_button = _friends_button("FriendsPlayersButton", "Écran partagé\n(2 à 4 joueurs)",
			_on_players_pressed)
	_friends_race_button = _friends_button("FriendsRaceButton", "Course",
			_on_mode_pressed.bind(&"race"))
	_friends_network_button = _friends_button("FriendsNetworkButton", "Wi-Fi local",
			_on_network_pressed)
	_friends_gp_button = _friends_button("FriendsGrandPrixButton", "Grand prix",
			_on_mode_pressed.bind(&"grand_prix"))
	_friends_elim_button = _friends_button("FriendsEliminationButton", "Élimination",
			_on_mode_pressed.bind(&"elimination"))
	_friends_duo_button = _friends_button("FriendsDuoButton", "Duo",
			_on_mode_pressed.bind(&"duo"))
	_friends_tt_button = _friends_button("FriendsTimeTrialButton", "Contre-la-montre",
			_on_mode_pressed.bind(&"time_trial"))
	_friends_replays_button = _friends_button("FriendsReplaysButton", "Replays",
			_on_replays_pressed)

	return center


func _friends_button(node_name: String, text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = text
	btn.theme_type_variation = &"TileButton"
	btn.custom_minimum_size = Vector2(235.0, 104.0)
	btn.pressed.connect(action)
	btn.focus_entered.connect(_on_focus)
	_friends_grid.add_child(btn)
	return btn


func _sync_collection_lists() -> void:
	if _built_characters != character_pool:
		for old: Button in _driver_buttons:
			old.free()
		_driver_buttons.clear()
		_built_characters = character_pool.duplicate()
		for character: CharacterDef in _built_characters:
			var btn := Button.new()
			btn.text = character.display_name
			btn.toggle_mode = true
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(180.0, MenuTheme.TOUCH_MIN_HEIGHT)
			btn.theme_type_variation = &"ChipButton"
			btn.pressed.connect(_on_driver_pressed.bind(character))
			btn.focus_entered.connect(_on_focus)
			_drivers_grid.add_child(btn)
			_driver_buttons.append(btn)

	if _built_karts != kart_pool:
		for old: Button in _kart_buttons:
			old.free()
		_kart_buttons.clear()
		_built_karts = kart_pool.duplicate()
		for kart_stats: KartStats in _built_karts:
			var btn := Button.new()
			btn.text = kart_stats.display_name
			btn.toggle_mode = true
			btn.custom_minimum_size = Vector2(240.0, MenuTheme.TOUCH_MIN_HEIGHT)
			btn.theme_type_variation = &"ChipButton"
			btn.pressed.connect(_on_kart_pressed.bind(kart_stats))
			btn.focus_entered.connect(_on_focus)
			_karts_grid.add_child(btn)
			_kart_buttons.append(btn)


func _driver_detail_text() -> String:
	if selected_character == null:
		return "Choisis ton pilote pour les courses."
	var detail := DeckScreen.character_detail(selected_character)
	return "%s — %s" % [selected_character.display_name, detail] if not detail.is_empty() else selected_character.display_name


func _focus_current_area(silent: bool) -> void:
	var target: Control = null
	if in_friends:
		target = _friends_players_button
	elif active_tab == Tab.HOME:
		target = _quick_race_tile
	elif active_tab == Tab.COLLECTION:
		if active_subtab == CollectionSub.DRIVERS and not _driver_buttons.is_empty():
			var idx := _built_characters.find(selected_character)
			target = _driver_buttons[idx if idx >= 0 else 0]
		elif active_subtab == CollectionSub.ITEMS:
			target = _deck_button
		elif active_subtab == CollectionSub.KARTS and not _kart_buttons.is_empty():
			var idx := _built_karts.find(selected_kart)
			target = _kart_buttons[idx if idx >= 0 else 0]
		else:
			target = _subtab_buttons[active_subtab]
	else:
		target = _tab_buttons[active_tab]
	if target != null and target.is_visible_in_tree():
		if silent:
			_opening = true
			target.grab_focus()
			_opening = false
		else:
			target.grab_focus()


func _wire_neighbors() -> void:
	if _tab_buttons.is_empty():
		return
	var tab_bottom: Control = null
	if not in_friends:
		if active_tab == Tab.HOME:
			tab_bottom = _quick_race_tile
		elif active_tab == Tab.COLLECTION:
			tab_bottom = _subtab_buttons[active_subtab]
	for btn: Button in _tab_buttons:
		btn.focus_neighbor_bottom = btn.get_path_to(tab_bottom) if tab_bottom != null else NodePath("")
	_quick_race_tile.focus_neighbor_top = _quick_race_tile.get_path_to(_tab_buttons[Tab.HOME])
	_quick_race_tile.focus_neighbor_bottom = _quick_race_tile.get_path_to(_friends_tile)
	_friends_tile.focus_neighbor_top = _friends_tile.get_path_to(_quick_race_tile)
	if not _subtab_buttons.is_empty():
		for sub: Button in _subtab_buttons:
			sub.focus_neighbor_top = sub.get_path_to(_tab_buttons[Tab.COLLECTION])


func _apply_safe_margins() -> void:
	if _margins != null and is_inside_tree():
		MenuTheme.apply_safe_margins(_margins, get_viewport().get_visible_rect().size)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var tab_key := event as InputEventKey
	if tab_key != null and tab_key.pressed and not tab_key.echo \
			and tab_key.physical_keycode == KEY_TAB and not tab_key.ctrl_pressed:
		get_viewport().set_input_as_handled()
		settings_requested.emit()
		return
	if input_blocked:
		return
	var pad := event as InputEventJoypadButton
	if pad != null:
		if pad.pressed and not pad.is_echo():
			if pad.button_index == JOY_BUTTON_LEFT_SHOULDER and not in_friends:
				get_viewport().set_input_as_handled()
				step_tab(-1)
			elif pad.button_index == JOY_BUTTON_RIGHT_SHOULDER and not in_friends:
				get_viewport().set_input_as_handled()
				step_tab(1)
			elif pad.button_index == JOY_BUTTON_B:
				if in_friends:
					get_viewport().set_input_as_handled()
					exit_friends()
				elif active_tab != Tab.HOME:
					get_viewport().set_input_as_handled()
					select_tab(Tab.HOME, true)
			elif pad.button_index == JOY_BUTTON_A:
				var focused := get_viewport().gui_get_focus_owner() as Button
				if focused != null and is_ancestor_of(focused) and not focused.disabled:
					get_viewport().set_input_as_handled()
					focused.pressed.emit()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if not in_friends:
		if key.physical_keycode == KEY_Q:
			get_viewport().set_input_as_handled()
			step_tab(-1)
			return
		if key.physical_keycode == KEY_E:
			get_viewport().set_input_as_handled()
			step_tab(1)
			return
		if key.physical_keycode == KEY_TAB and key.ctrl_pressed:
			get_viewport().set_input_as_handled()
			step_tab(-1 if key.shift_pressed else 1)
			return
	if key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_BACKSPACE:
		if in_friends:
			get_viewport().set_input_as_handled()
			exit_friends()
		elif active_tab != Tab.HOME:
			get_viewport().set_input_as_handled()
			select_tab(Tab.HOME, true)


func _on_focus() -> void:
	if visible and not _opening:
		menu_sound.emit(&"menu_deplacement")


func _on_quick_race_pressed() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		quick_race_requested.emit()


func _on_settings_pressed() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		settings_requested.emit()


func _on_driver_pressed(character: CharacterDef) -> void:
	if not visible:
		return
	selected_character = character
	if profile != null:
		profile.driver_path = character.resource_path
	menu_sound.emit(&"menu_valider")
	refresh()
	character_selected.emit(character)


func _on_kart_pressed(kart_stats: KartStats) -> void:
	if not visible:
		return
	selected_kart = kart_stats
	menu_sound.emit(&"menu_valider")
	refresh()
	kart_selected.emit(kart_stats)


func _on_decks_pressed() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		decks_requested.emit()


func _on_players_pressed() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		players_requested.emit()


func _on_network_pressed() -> void:
	if visible and network_available:
		menu_sound.emit(&"menu_valider")
		network_requested.emit()


func _on_replays_pressed() -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		replays_requested.emit()


func _on_mode_pressed(mode: StringName) -> void:
	if visible:
		menu_sound.emit(&"menu_valider")
		mode_race_requested.emit(mode)
