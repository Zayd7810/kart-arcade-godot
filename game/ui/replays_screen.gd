class_name ReplaysScreen
extends CanvasLayer
## Lists saved replay files in `replays_dir` from the main menu or race menu
## (step 6), styled via MenuTheme. Selecting a valid replay launches playback;
## older or corrupted files are refused cleanly with a clear error message.

signal replay_chosen(replay: RaceReplay, path: String)
signal closed
signal menu_sound(sound_name: StringName)

const ERROR_COLOR := Color(1.0, 0.48, 0.44)
const STICK_THRESHOLD: float = 0.6

var replays_dir: String = RaceReplay.REPLAY_DIR
var touch: bool = false
var friends_mode: bool = false:
	set(value):
		friends_mode = value
		_apply_theme()

var summaries: Array[RaceReplay.Summary] = []
var selected_index: int = -1

var _default_theme: Theme
var _friends_theme: Theme
var _root: Control
var _margins: MarginContainer
var _friends_banner: PanelContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _row_buttons: Array[Button] = []
var _empty_label: Label
var _status: Label
var _watch_button: Button
var _back_button: Button
var _stick_y: int = 0


func _ready() -> void:
	layer = 12
	visible = false
	_default_theme = MenuTheme.build(MenuTheme.VariantKind.DEFAULT)
	_friends_theme = MenuTheme.build(MenuTheme.VariantKind.FRIENDS)

	_root = Control.new()
	_root.name = "ReplaysRoot"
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
	shell.add_theme_constant_override("separation", 14)
	_margins.add_child(shell)

	var header := PanelContainer.new()
	header.theme_type_variation = &"HeaderBannerPanel"
	shell.add_child(header)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	header.add_child(bar)

	_back_button = Button.new()
	_back_button.name = "ReplaysBackButton"
	_back_button.text = "◀ Retour"
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.theme_type_variation = &"ActionButton"
	_back_button.custom_minimum_size = Vector2(150.0, MenuTheme.TOUCH_MIN_HEIGHT)
	_back_button.pressed.connect(close_screen)
	bar.add_child(_back_button)

	var title := Label.new()
	title.text = "Replays"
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

	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	card.add_child(column)

	var subtitle := Label.new()
	subtitle.text = "Choisis une course enregistrée pour la revoir à l'identique."
	subtitle.theme_type_variation = &"SubtitleLabel"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)

	_empty_label = Label.new()
	_empty_label.text = "Aucun replay enregistré pour l'instant.\nTermine une course et clique sur « Enregistrer le replay »."
	_empty_label.theme_type_variation = &"SubtitleLabel"
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.visible = false
	_list.add_child(_empty_label)

	_status = Label.new()
	_status.theme_type_variation = &"ErrorLabel"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	column.add_child(_status)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	shell.add_child(buttons)
	_watch_button = Button.new()
	_watch_button.name = "ReplaysWatchButton"
	_watch_button.text = "Regarder"
	_watch_button.focus_mode = Control.FOCUS_NONE
	_watch_button.theme_type_variation = &"LaunchButton"
	_watch_button.custom_minimum_size = Vector2(240.0, 64.0)
	_watch_button.pressed.connect(activate_selected)
	buttons.add_child(_watch_button)

	get_viewport().size_changed.connect(_apply_safe_margins)


func open() -> void:
	_apply_safe_margins()
	_apply_theme()
	_stick_y = 0
	_status.text = ""
	_status.visible = false
	refresh()
	visible = true


func close() -> void:
	visible = false


func close_screen() -> void:
	if visible:
		close()
		menu_sound.emit(&"menu_retour")
		closed.emit()


## Scans `replays_dir` and rebuilds the displayed rows.
func refresh() -> void:
	for btn: Button in _row_buttons:
		btn.free()
	_row_buttons.clear()
	summaries = RaceReplay.list_files(replays_dir)
	_empty_label.visible = summaries.is_empty()
	for i: int in summaries.size():
		var summary := summaries[i]
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0.0, MenuTheme.TOUCH_MIN_HEIGHT)
		btn.theme_type_variation = &"ListItemButton"
		btn.text = _format_summary(summary)
		if not summary.valid:
			btn.add_theme_color_override("font_color", ERROR_COLOR)
		btn.pressed.connect(_on_row_pressed.bind(i))
		_list.add_child(btn)
		_row_buttons.append(btn)
	selected_index = 0 if not summaries.is_empty() else -1
	_update_selection()


func select(index: int) -> void:
	if summaries.is_empty():
		selected_index = -1
		_update_selection()
		return
	selected_index = clampi(index, 0, summaries.size() - 1)
	_update_selection()


func list_count() -> int:
	return summaries.size()


func row_text(index: int) -> String:
	return _row_buttons[index].text if index >= 0 and index < _row_buttons.size() else ""


func error_text() -> String:
	return _status.text


func activate_selected() -> bool:
	if selected_index < 0 or selected_index >= summaries.size():
		return false
	return try_open_path(summaries[selected_index].path)


func try_open_path(path: String) -> bool:
	var loaded := RaceReplay.load_file(path)
	if not loaded.ok:
		_status.text = loaded.error
		_status.visible = true
		menu_sound.emit(&"menu_retour")
		return false
	_status.text = ""
	_status.visible = false
	close()
	menu_sound.emit(&"menu_valider")
	replay_chosen.emit(loaded.replay, path)
	return true


func _on_row_pressed(index: int) -> void:
	var same := index == selected_index
	selected_index = index
	_update_selection()
	menu_sound.emit(&"menu_deplacement")
	if not summaries[index].valid:
		_status.text = summaries[index].error
		_status.visible = true
	elif same:
		activate_selected()


func _update_selection() -> void:
	_watch_button.disabled = selected_index < 0
	for i: int in _row_buttons.size():
		var selected := i == selected_index
		_row_buttons[i].theme_type_variation = &"SelectedListItemButton" if selected else &"ListItemButton"
	if selected_index >= 0 and selected_index < summaries.size():
		var summary := summaries[selected_index]
		if not summary.valid:
			_status.text = summary.error
			_status.visible = true
		else:
			_status.text = ""
			_status.visible = false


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
		if key.physical_keycode == KEY_UP:
			get_viewport().set_input_as_handled()
			_move(-1)
		elif key.physical_keycode == KEY_DOWN:
			get_viewport().set_input_as_handled()
			_move(1)
		elif key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			activate_selected()
		elif key.physical_keycode == KEY_ESCAPE or key.physical_keycode == KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			close_screen()
		return
	var button := event as InputEventJoypadButton
	if button != null and button.pressed:
		get_viewport().set_input_as_handled()
		if button.button_index == JOY_BUTTON_DPAD_UP:
			_move(-1)
		elif button.button_index == JOY_BUTTON_DPAD_DOWN:
			_move(1)
		elif button.button_index == JOY_BUTTON_A:
			activate_selected()
		elif button.button_index == JOY_BUTTON_B:
			close_screen()
		return
	var motion := event as InputEventJoypadMotion
	if motion != null and motion.axis == JOY_AXIS_LEFT_Y:
		var dir := -1 if motion.axis_value < -STICK_THRESHOLD else (1 if motion.axis_value > STICK_THRESHOLD else 0)
		if dir != 0 and dir != _stick_y:
			get_viewport().set_input_as_handled()
			_move(dir)
		_stick_y = dir


func _move(step: int) -> void:
	if summaries.is_empty():
		return
	select(posmod(selected_index + step, summaries.size()))
	_scroll.ensure_control_visible(_row_buttons[selected_index])
	menu_sound.emit(&"menu_deplacement")


static func _format_summary(summary: RaceReplay.Summary) -> String:
	if not summary.valid:
		return "%s  —  Refusé : %s" % [summary.file_name, summary.error]
	var parts: Array[String] = [
		summary.track_name if not summary.track_name.is_empty() else summary.file_name,
		"Élimination" if summary.elimination_enabled else "%d tour%s" % [summary.laps, "s" if summary.laps > 1 else ""],
		"%d karts" % summary.kart_count,
		RaceHud.format_time(summary.duration_seconds),
	]
	if not summary.winner_name.is_empty():
		parts.append("1er : %s" % summary.winner_name)
	if not summary.created_at.is_empty():
		parts.append(summary.created_at)
	return " · ".join(parts)
