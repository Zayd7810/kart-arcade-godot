class_name ReplayHud
extends CanvasLayer
## Compact playback overlay while watching a replay (step 6): lets the user
## switch which kart the camera follows, pause/resume, switch playback speed
## (x1, x2, x4), restart the replay, or return to the replays screen.

signal kart_step_requested(step: int)
signal pause_toggled
signal speed_selected(speed: int)
signal restart_requested
signal exit_requested

const ACCENT := Color(1.0, 0.75, 0.3)
const SPEEDS: Array[int] = [1, 2, 4]

var race_manager: RaceManager
var watched_slot: int = 0
var playback_speed: int = 1

var _kart_label: Label
var _pause_button: Button
var _speed_buttons: Dictionary[int, Button] = {}
var _restart_button: Button
var _exit_button: Button
var _hint_label: Label


func _ready() -> void:
	layer = 8
	visible = false
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.85)
	style.set_content_margin_all(10.0)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = -12.0
	panel.offset_bottom = -12.0

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)

	var badge := Label.new()
	badge.text = "REPLAY"
	badge.add_theme_font_size_override("font_size", 16)
	badge.add_theme_color_override("font_color", ACCENT)
	row.add_child(badge)

	_button(row, "◀", kart_step_requested.emit.bind(-1), 40.0)
	_kart_label = Label.new()
	_kart_label.custom_minimum_size.x = 180.0
	_kart_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kart_label.add_theme_font_size_override("font_size", 17)
	_kart_label.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(_kart_label)
	_button(row, "▶", kart_step_requested.emit.bind(1), 40.0)

	_pause_button = _button(row, "Pause", pause_toggled.emit, 110.0)
	for speed: int in SPEEDS:
		var btn := _button(row, "×%d" % speed, speed_selected.emit.bind(speed), 52.0)
		_speed_buttons[speed] = btn
	_restart_button = _button(row, "Recommencer", restart_requested.emit, 130.0)
	_exit_button = _button(row, "Replays", exit_requested.emit, 100.0)

	_hint_label = Label.new()
	_hint_label.text = "←/→ ou 1-8 : kart · Espace : pause · V (ou ↑/↓) : ×1/×2/×4 · C : caméra · Entrée : recommencer · Retour arrière : replays"
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.75, 0.78, 0.84))
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_hint_label)


func set_touch(is_touch: bool) -> void:
	if _hint_label != null:
		_hint_label.visible = not is_touch


func _process(_delta: float) -> void:
	if visible:
		refresh()


func refresh() -> void:
	if race_manager == null or race_manager.slots.is_empty():
		return
	var idx := clampi(watched_slot, 0, race_manager.slots.size() - 1)
	var name := race_manager.slots[idx].display_name
	var place_text := ""
	if race_manager.progress != null and idx < race_manager.progress.places.size():
		place_text = " (%s)" % RaceHud.place_name(race_manager.progress.places[idx])
	_kart_label.text = "%s%s" % [name, place_text]
	_pause_button.text = "Reprendre" if not race_manager.running else "Pause"
	for speed: int in _speed_buttons:
		_speed_buttons[speed].modulate = ACCENT if speed == playback_speed else Color.WHITE


func _button(parent: Control, text: String, action: Callable, min_width: float) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(min_width, 36.0)
	btn.add_theme_font_size_override("font_size", 16)
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn
