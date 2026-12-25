class_name JoinScreen
extends CanvasLayer
## Before the race menu: who plays (docs §4.5). One card per player, up to
## four. Each gamepad joins with A and leaves with B; player 1 keeps the
## keyboard (JoinRoster has the rules). Entrée, Start or Continuer goes on.
## Its buttons never take the focus, so A only ever means "join".
## With two players, X (or D on the keyboard, or a click) chooses how they
## share the screen: side by side or one above the other.

signal confirmed
signal cancelled
## A menu sound to play (RaceAudio.play_menu): menu_deplacement,
## menu_valider or menu_retour. The screen makes no sound itself.
signal menu_sound(sound_name: StringName)
## The two-player layout was switched (true: one view above the other).
signal layout_changed(stacked: bool)

var roster := JoinRoster.new()
## Kart colour of each player, for the cards.
var colors: Array[Color] = []
## Two players: one view above the other instead of side by side.
var stacked: bool = false
var friends_mode: bool = false:
	set(value):
		friends_mode = value
		_apply_theme()

var _default_theme: Theme
var _friends_theme: Theme
var _root: Control
var _margins: MarginContainer
var _friends_banner: PanelContainer
var _names: Array[Label] = []
var _devices: Array[Label] = []
var _cards: Array[PanelContainer] = []
var _swatches: Array[ColorRect] = []
var _layout_row: HBoxContainer
var _layout_button: Button
var _back_button: Button
var _continue_button: Button


func _ready() -> void:
	layer = 12
	visible = false
	_default_theme = MenuTheme.build(MenuTheme.VariantKind.DEFAULT)
	_friends_theme = MenuTheme.build(MenuTheme.VariantKind.FRIENDS)

	_root = Control.new()
	_root.name = "JoinRoot"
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
	shell.add_theme_constant_override("separation", 16)
	_margins.add_child(shell)

	var header := PanelContainer.new()
	header.theme_type_variation = &"HeaderBannerPanel"
	shell.add_child(header)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	header.add_child(bar)

	_back_button = Button.new()
	_back_button.name = "JoinBackButton"
	_back_button.text = "◀ Retour"
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.theme_type_variation = &"ActionButton"
	_back_button.custom_minimum_size = Vector2(150.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_back_button.pressed.connect(cancel)
	bar.add_child(_back_button)

	var title := Label.new()
	title.text = "Joueurs · Écran partagé"
	title.theme_type_variation = &"TitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.add_child(title)

	_friends_banner = PanelContainer.new()
	_friends_banner.theme_type_variation = &"FriendsBanner"
	_friends_banner.visible = friends_mode
	bar.add_child(_friends_banner)
	var badge := Label.new()
	badge.theme_type_variation = &"BannerLabel"
	badge.text = "Entre amis"
	_friends_banner.add_child(badge)

	var body := PanelContainer.new()
	body.theme_type_variation = &"CardPanel"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(body)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	body.add_child(column)

	var subtitle := Label.new()
	subtitle.text = "Appuie sur A avec chaque manette pour rejoindre (jusqu'à 4 joueurs) · le clavier reste au joueur 1."
	subtitle.theme_type_variation = &"SubtitleLabel"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(subtitle)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)

	for player: int in PlayerSlot.MAX_LOCAL_PLAYERS:
		var card := PanelContainer.new()
		card.theme_type_variation = &"SettingCardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(205.0, 150.0)
		row.add_child(card)
		var lines := VBoxContainer.new()
		lines.add_theme_constant_override("separation", 10)
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(lines)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(0.0, 8.0)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(swatch)
		var name_lbl := Label.new()
		name_lbl.text = "Joueur %d" % (player + 1)
		name_lbl.theme_type_variation = &"TitleLabel"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(name_lbl)
		var device := Label.new()
		device.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		device.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(device)
		_cards.append(card)
		_swatches.append(swatch)
		_names.append(name_lbl)
		_devices.append(device)

	_layout_row = HBoxContainer.new()
	_layout_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_layout_row.add_theme_constant_override("separation", 12)
	var layout_lbl := Label.new()
	layout_lbl.text = "Écran à deux :"
	_layout_row.add_child(layout_lbl)
	_layout_button = Button.new()
	_layout_button.name = "JoinLayoutButton"
	_layout_button.focus_mode = Control.FOCUS_NONE
	_layout_button.theme_type_variation = &"ChoiceButton"
	_layout_button.custom_minimum_size = Vector2(220.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_layout_button.tooltip_text = "Touches X (manette) ou D (clavier) pour basculer."
	_layout_button.pressed.connect(toggle_layout)
	_layout_row.add_child(_layout_button)
	column.add_child(_layout_row)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	shell.add_child(buttons)
	_continue_button = Button.new()
	_continue_button.name = "JoinContinueButton"
	_continue_button.text = "Continuer"
	_continue_button.focus_mode = Control.FOCUS_NONE
	_continue_button.theme_type_variation = &"LaunchButton"
	_continue_button.custom_minimum_size = Vector2(260.0, 64.0)
	_continue_button.pressed.connect(confirm)
	buttons.add_child(_continue_button)

	get_viewport().size_changed.connect(_apply_safe_margins)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	refresh()


func open() -> void:
	_apply_safe_margins()
	visible = true
	refresh()


func close() -> void:
	visible = false


func confirm() -> void:
	if visible:
		close()
		menu_sound.emit(&"menu_valider")
		confirmed.emit()


func cancel() -> void:
	if visible:
		close()
		menu_sound.emit(&"menu_retour")
		cancelled.emit()


## Switches the two-player layout; only while exactly two players are in.
func toggle_layout() -> void:
	if not visible or roster.player_count() != 2:
		return
	stacked = not stacked
	menu_sound.emit(&"menu_deplacement")
	refresh()
	layout_changed.emit(stacked)


static func layout_name(is_stacked: bool) -> String:
	return "Haut et bas" if is_stacked else "Côte à côte"


func is_layout_shown() -> bool:
	return _layout_row.visible


func layout_text() -> String:
	return _layout_button.text


func refresh() -> void:
	if _cards.is_empty():
		return
	_apply_theme()
	_layout_row.visible = roster.player_count() == 2
	_layout_button.text = layout_name(stacked)
	for player: int in _cards.size():
		var joined := player < roster.player_count()
		var color := colors[player] if player < colors.size() else Color.WHITE
		_swatches[player].color = color if joined else Color(0.28, 0.32, 0.40, 0.5)
		_cards[player].modulate = Color.WHITE if joined else Color(0.85, 0.85, 0.9, 0.72)
		_names[player].theme_type_variation = &"TitleLabel" if joined else &"SubtitleLabel"
		_devices[player].text = roster.describe(player + 1) if joined else "Appuie sur A"
		_devices[player].theme_type_variation = &"BannerLabel" if joined else &"SubtitleLabel"


func _apply_theme() -> void:
	if _root != null and _default_theme != null and _friends_theme != null:
		_root.theme = _friends_theme if friends_mode else _default_theme
	if _friends_banner != null:
		_friends_banner.visible = friends_mode


func _apply_safe_margins() -> void:
	if _margins != null and is_inside_tree():
		MenuTheme.apply_safe_margins(_margins, get_viewport().get_visible_rect().size)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			confirm()
			return
		if key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			cancel()
			return
		if key.physical_keycode == KEY_D:
			get_viewport().set_input_as_handled()
			toggle_layout()
			return
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	get_viewport().set_input_as_handled()
	if button.button_index == JOY_BUTTON_START:
		confirm()
	elif button.button_index == JOY_BUTTON_A:
		_changed(roster.press_join(button.device), &"menu_valider")
	elif button.button_index == JOY_BUTTON_B:
		if not roster.press_leave(button.device):
			cancel()
		else:
			menu_sound.emit(&"menu_retour")
			refresh()
	elif button.button_index == JOY_BUTTON_Y:
		_changed(roster.press_split(button.device), &"menu_valider")
	elif button.button_index == JOY_BUTTON_X:
		toggle_layout()


func _changed(changed: bool, sound_name: StringName = &"") -> void:
	if changed:
		if sound_name != &"":
			menu_sound.emit(sound_name)
		refresh()


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if not connected:
		_changed(roster.press_leave(device))
