class_name TuningPanel
extends CanvasLayer
## In-game settings menu (docs §7): sliders for every kart setting, for the
## camera and for how the ulti gauges fill, applied at once while driving.
## Built from the ranges declared on KartStats, ChaseCamera and GaugeRules,
## with French names and readable units below.
## Mouse only, and nothing takes keyboard focus, so driving keys keep driving.

## Setting -> [French name, unit, display factor]. Values stay in the units
## of the code (m/s, rad/s, shares); the factor only changes what is shown.
const KART_LABELS: Dictionary[String, Array] = {
	"max_speed": ["Vitesse maximale", "km/h", 3.6],
	"acceleration": ["Accélération au départ", "m/s²", 1.0],
	"acceleration_curve": ["Tenue de l'accélération", "", 1.0],
	"coast_deceleration": ["Ralentissement sans gaz", "m/s²", 1.0],
	"brake_deceleration": ["Freinage", "m/s²", 1.0],
	"reverse_max_speed": ["Vitesse en marche arrière", "km/h", 3.6],
	"reverse_acceleration": ["Accélération en marche arrière", "m/s²", 1.0],
	"over_speed_deceleration": ["Perte au-dessus de la vitesse max", "m/s²", 1.0],
	"turn_rate": ["Vitesse de braquage", "°/s", 57.29578],
	"turn_full_speed": ["Vitesse pour braquer à fond", "km/h", 3.6],
	"high_speed_turn_factor": ["Braquage gardé à pleine vitesse", "%", 100.0],
	"steer_response": ["Réactivité du volant", "/s", 1.0],
	"grip": ["Retour dans l'axe (adhérence)", "/s", 1.0],
	"max_grip": ["Adhérence maximale", "m/s²", 1.0],
	"drift_min_speed": ["Vitesse minimale pour déraper", "km/h", 3.6],
	"drift_entry_window": ["Délai pour choisir le côté", "s", 1.0],
	"drift_turn_rate": ["Virage en dérapage (volant au centre)", "°/s", 57.29578],
	"drift_steer_range": ["Effet du volant en dérapage", "°/s", 57.29578],
	"drift_slip_angle": ["Angle de glisse", "°", 1.0],
	"drift_grip": ["Installation de la glisse", "/s", 1.0],
	"drift_entry_nose_share": ["Glisse d'entrée par le nez", "%", 100.0],
	"drift_drag": ["Vitesse perdue en dérapage", "m/s²", 1.0],
	"drift_tight_bonus": ["Charge en plus en serrant", "%", 100.0],
	"drift_level_1_charge": ["Charge du niveau bleu", "s", 1.0],
	"drift_level_2_charge": ["Charge du niveau orange", "s", 1.0],
	"drift_level_3_charge": ["Charge du niveau violet", "s", 1.0],
	"mini_turbo_1_duration": ["Mini-turbo bleu", "s", 1.0],
	"mini_turbo_2_duration": ["Mini-turbo orange", "s", 1.0],
	"mini_turbo_3_duration": ["Mini-turbo violet", "s", 1.0],
	"drift_max_air_time": ["Saut le plus long en dérapage", "s", 1.0],
	"boost_speed_bonus": ["Vitesse en plus pendant un turbo", "km/h", 3.6],
	"boost_acceleration": ["Poussée du turbo", "m/s²", 1.0],
	"spin_deceleration": ["Freinage quand on est touché", "m/s²", 1.0],
	"ride_height": ["Garde au sol", "m", 1.0],
	"max_extension": ["Débattement de la suspension", "m", 1.0],
	"ray_origin_height": ["Hauteur des capteurs de sol", "m", 1.0],
	"suspension_stiffness": ["Raideur de la suspension", "", 1.0],
	"suspension_damping": ["Amortissement", "", 1.0],
	"landing_absorption": ["Absorption à l'atterrissage", "%", 100.0],
	"max_ground_angle": ["Pente la plus raide roulable", "°", 1.0],
	"ground_align_rate": ["Inclinaison avec le sol", "/s", 1.0],
	"lean_hold_speed": ["Vitesse qui tient dans les virages penchés", "km/h", 3.6],
	"stick_speed": ["Vitesse qui tient au looping et au mur (0 : toujours)", "km/h", 3.6],
	"gravity": ["Gravité", "m/s²", 1.0],
	"air_align_rate": ["Remise à plat en l'air", "/s", 1.0],
	"air_steer_factor": ["Contrôle en l'air", "%", 100.0],
	"air_carve": ["Trajectoire qui suit en l'air", "%", 100.0],
	"air_drag": ["Freinage dans l'air", "%/s", 100.0],
	"wall_friction": ["Vitesse perdue contre un mur", "%", 100.0],
	"wall_bounce": ["Rebond sur les murs", "%", 100.0],
	"wall_align": ["Redressement le long des murs", "%", 100.0],
}
const CAMERA_LABELS: Dictionary[String, Array] = {
	"distance": ["Distance", "m", 1.0],
	"height": ["Hauteur", "m", 1.0],
	"base_fov": ["Champ de vision", "°", 1.0],
	"turn_rate": ["Réactivité", "/s", 1.0],
}
## Shares of the gauge, shown in percent.
const GAUGE_LABELS: Dictionary[String, Array] = {
	"per_second": ["Chaque seconde de course", "%", 100.0],
	"mini_turbo_1": ["Mini-turbo bleu", "%", 100.0],
	"mini_turbo_2": ["Mini-turbo orange", "%", 100.0],
	"mini_turbo_3": ["Mini-turbo violet", "%", 100.0],
	"passing": ["Dépasser un kart (une fois par tour)", "%", 100.0],
	"landing": ["Toucher un kart (objet ou ulti)", "%", 100.0],
	"hit": ["Être touché", "%", 100.0],
	"put_back": ["Être remis en piste", "%", 100.0],
	"passed": ["Se faire dépasser (une fois par tour)", "%", 100.0],
}
const GAUGE_GROUP_NAMES: Dictionary[String, String] = {
	"Time": "Jauge d'ulti : le temps",
	"Driving": "Jauge d'ulti : le pilotage",
	"Mishaps": "Jauge d'ulti : les malheurs",
}
const GROUP_NAMES: Dictionary[String, String] = {
	"Engine": "Moteur",
	"Steering": "Direction",
	"Grip": "Adhérence",
	"Drift": "Dérapage",
	"Boost": "Turbo",
	"Hits": "Touché par un objet",
	"Suspension": "Suspension",
	"Hold": "Looping et mur",
	"Air": "En l'air",
	"Walls": "Murs",
}
signal quality_changed(level: int)
signal style_changed(style: int)

const DEFAULT_KART: String = "res://kart/stats/equilibre.tres"
const DEFAULT_GAUGE: String = "res://abilities/jauge.tres"
const PANEL_WIDTH: float = 480.0
const ACCENT := Color(1.0, 0.75, 0.3)

var kart: Kart
## Base stats restored by "Défaut" (the player's selected kart type, or DEFAULT_KART).
var base_stats: KartStats
var camera: ChaseCamera
var race_manager: RaceManager
var hud: DrivingHud
## How the ulti gauges fill, in every race (null: no such sliders).
var gauge: GaugeRules
var kart_settings_path: String = TuningStore.KART_PATH
var camera_settings_path: String = TuningStore.CAMERA_PATH
var gauge_settings_path: String = TuningStore.GAUGE_PATH
var sound_settings_path: String = TuningStore.SOUND_PATH
var quality_settings_path: String = TuningStore.QUALITY_PATH
## Current and platform-default graphics quality (GraphicsQuality.Level).
var quality_level: int = GraphicsQuality.Level.HIGH
var default_quality_level: int = GraphicsQuality.Level.HIGH
## Current render style (CartoonStyle.Style).
var render_style: int = CartoonStyle.DEFAULT_STYLE
var style_buttons: Array[Button] = []
## While the race scene waits on its level menu, "Reprendre" stays off: the
## race must start from the menu, not run behind it.
var resume_blocked: bool = false
## Set during a network race: the menu is a developer tool that changes the
## kart and the gauge under the race (or pauses it), which every machine
## must run the same. Locking closes it and keeps it from opening.
var locked: bool = false:
	set(value):
		locked = value
		if locked and visible:
			toggle()

## Sliders by setting name, to refresh them and for tests.
var kart_sliders: Dictionary[String, HSlider] = {}
var camera_sliders: Dictionary[String, HSlider] = {}
var gauge_sliders: Dictionary[String, HSlider] = {}
var follow_motion_button: CheckButton
## Volume of the sound effects (RaceAudio.set_volume), 0 to 1.
var sound_slider: HSlider
var quality_buttons: Array[Button] = []
var quality_description: Label
var style_description: Label
var pause_button: Button

var _value_labels: Dictionary[HSlider, Label] = {}
var _factors: Dictionary[HSlider, float] = {}
var _units: Dictionary[HSlider, String] = {}


func _ready() -> void:
	layer = 10
	visible = false
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.9)
	style.content_margin_left = 16.0
	style.content_margin_right = 12.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -PANEL_WIDTH

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	column.add_child(_text("Réglages", 26, ACCENT))
	column.add_child(_text("Tab pour fermer. Tout s'applique tout de suite, même en roulant.", 14,
			Color(0.8, 0.8, 0.85)))
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	pause_button = _button(buttons, "Pause", toggle_pause)
	_button(buttons, "Défaut", reset_to_defaults)
	_button(buttons, "Enregistrer", save)
	_button(buttons, "Copier", copy_to_clipboard)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)

	rows.add_child(_text("Qualité graphique", 20, ACCENT))
	var quality_row := HBoxContainer.new()
	quality_row.add_theme_constant_override("separation", 8)
	rows.add_child(quality_row)
	for level: int in GraphicsQuality.LEVEL_COUNT:
		var button := Button.new()
		button.text = GraphicsQuality.label(level)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 36.0
		button.pressed.connect(_on_quality_pressed.bind(level))
		quality_row.add_child(button)
		quality_buttons.append(button)
	quality_description = _text("", 14, Color(0.8, 0.85, 0.95))
	rows.add_child(quality_description)
	rows.add_child(_text("Style graphique", 20, ACCENT))
	var style_grid := GridContainer.new()
	style_grid.columns = 2
	style_grid.add_theme_constant_override("h_separation", 8)
	style_grid.add_theme_constant_override("v_separation", 6)
	rows.add_child(style_grid)
	for style_index: int in CartoonStyle.STYLE_COUNT:
		var style_button := Button.new()
		style_button.text = CartoonStyle.label(style_index)
		style_button.toggle_mode = true
		style_button.focus_mode = Control.FOCUS_NONE
		style_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		style_button.custom_minimum_size.y = 34.0
		style_button.pressed.connect(_on_style_pressed.bind(style_index))
		style_grid.add_child(style_button)
		style_buttons.append(style_button)
	style_description = _text("", 14, Color(0.8, 0.85, 0.95))
	rows.add_child(style_description)

	rows.add_child(_text("Son", 20, ACCENT))
	sound_slider = _row(rows, {"name": "bruitages", "min": 0.0, "max": 1.0, "step": 0.05},
			["Volume des bruitages", "%", 100.0], RaceAudio.volume())
	sound_slider.value_changed.connect(_on_sound_value)

	rows.add_child(_text("Caméra", 20, ACCENT))
	follow_motion_button = CheckButton.new()
	follow_motion_button.text = "Suit le mouvement (sinon le nez)"
	follow_motion_button.focus_mode = Control.FOCUS_NONE
	follow_motion_button.toggled.connect(_on_follow_motion_toggled)
	rows.add_child(follow_motion_button)
	for property: Dictionary in TuningStore.tunable_properties(camera):
		var slider := _row(rows, property, _label_for(CAMERA_LABELS, property), camera.get(property["name"]))
		slider.value_changed.connect(_on_camera_value.bind(String(property["name"])))
		camera_sliders[property["name"]] = slider

	var group := ""
	for property: Dictionary in TuningStore.tunable_properties(kart.stats):
		if property["group"] != group:
			group = property["group"]
			rows.add_child(_text(GROUP_NAMES.get(group, group), 20, ACCENT))
		var slider := _row(rows, property, _label_for(KART_LABELS, property), kart.stats.get(property["name"]))
		slider.value_changed.connect(_on_kart_value.bind(String(property["name"])))
		kart_sliders[property["name"]] = slider

	if gauge != null:
		for property: Dictionary in TuningStore.tunable_properties(gauge):
			if property["group"] != group:
				group = property["group"]
				rows.add_child(_text(GAUGE_GROUP_NAMES.get(group, group), 20, ACCENT))
			var slider := _row(rows, property, _label_for(GAUGE_LABELS, property), gauge.get(property["name"]))
			slider.value_changed.connect(_on_gauge_value.bind(String(property["name"])))
			gauge_sliders[property["name"]] = slider
	refresh()


func toggle() -> void:
	if locked and not visible:
		return
	visible = not visible
	if hud != null:
		hud.menu_open = visible
	if visible:
		refresh()


## Puts every slider back on the values in use (after loading or resetting).
func refresh() -> void:
	for name: String in kart_sliders:
		_show(kart_sliders[name], kart.stats.get(name))
	for name: String in camera_sliders:
		_show(camera_sliders[name], camera.get(name))
	for name: String in gauge_sliders:
		_show(gauge_sliders[name], gauge.get(name))
	follow_motion_button.set_pressed_no_signal(camera.follows_motion)
	_show(sound_slider, RaceAudio.volume())
	_refresh_quality()
	pause_button.text = "Reprendre" if not race_manager.running else "Pause"
	pause_button.disabled = resume_blocked and not race_manager.running


func set_quality(level: int) -> void:
	var clamped := GraphicsQuality.clamp_level(level)
	var changed := quality_level != clamped
	quality_level = clamped
	_refresh_quality()
	if changed:
		quality_changed.emit(quality_level)


func set_style(style: int) -> void:
	var clamped := CartoonStyle.clamp_style(style)
	var changed := render_style != clamped
	render_style = clamped
	_refresh_quality()
	if changed:
		style_changed.emit(render_style)


func _refresh_quality() -> void:
	var clamped_style := CartoonStyle.clamp_style(render_style)
	for i: int in style_buttons.size():
		style_buttons[i].set_pressed_no_signal(i == clamped_style)
	if style_description != null:
		style_description.text = CartoonStyle.description(clamped_style)
	var clamped := GraphicsQuality.clamp_level(quality_level)
	for i: int in quality_buttons.size():
		quality_buttons[i].set_pressed_no_signal(i == clamped)
	if quality_description != null:
		quality_description.text = GraphicsQuality.description(clamped)


func toggle_pause() -> void:
	if resume_blocked and not race_manager.running:
		_notify("Choisis d'abord le niveau des bots")
		return
	race_manager.running = not race_manager.running
	refresh()


## Back to the kart's file and the camera's defaults (nothing saved yet).
func reset_to_defaults() -> void:
	var shipped: KartStats
	if base_stats != null and base_stats.resource_path == "":
		shipped = base_stats
	else:
		var source_path := base_stats.resource_path if base_stats != null else DEFAULT_KART
		shipped = ResourceLoader.load(source_path, "", ResourceLoader.CACHE_MODE_IGNORE) as KartStats
	TuningStore.copy_values(shipped, kart.stats)
	_apply_stats()
	var fresh := ChaseCamera.new()
	TuningStore.copy_values(fresh, camera)
	fresh.free()
	if gauge != null:
		TuningStore.copy_values(ResourceLoader.load(DEFAULT_GAUGE, "", ResourceLoader.CACHE_MODE_IGNORE), gauge)
	RaceAudio.set_volume(1.0)
	set_quality(default_quality_level)
	refresh()
	_notify("Réglages par défaut (pas encore enregistrés)")


func save() -> void:
	var kart_saved := TuningStore.save_kart(kart.stats, kart_settings_path)
	var camera_saved := TuningStore.save_camera(camera, camera_settings_path)
	var gauge_saved := TuningStore.save_gauge(gauge, gauge_settings_path) if gauge != null else OK
	var sound_saved := TuningStore.save_sound(sound_settings_path)
	var quality_saved := TuningStore.save_quality(quality_level, quality_settings_path)
	if quality_saved == OK:
		quality_saved = TuningStore.save_style(render_style, quality_settings_path)
	if kart_saved == OK and camera_saved == OK and gauge_saved == OK and sound_saved == OK and quality_saved == OK:
		_notify("Réglages enregistrés : ils reviendront au prochain lancement")
	else:
		_notify("Impossible d'enregistrer les réglages")


func copy_to_clipboard() -> void:
	DisplayServer.clipboard_set(TuningStore.describe(kart.stats))
	_notify("Réglages copiés : colle-les dans la discussion")


func _on_kart_value(value: float, name: String) -> void:
	kart.stats.set(name, value)
	_apply_stats()
	_update_value_label(kart_sliders[name])


func _on_camera_value(value: float, name: String) -> void:
	camera.set(name, value)
	_update_value_label(camera_sliders[name])


func _on_gauge_value(value: float, name: String) -> void:
	gauge.set(name, value)
	_update_value_label(gauge_sliders[name])


func _on_sound_value(value: float) -> void:
	RaceAudio.set_volume(value)
	_update_value_label(sound_slider)


func _on_style_pressed(style: int) -> void:
	render_style = CartoonStyle.clamp_style(style)
	_refresh_quality()
	style_changed.emit(render_style)


func _on_quality_pressed(level: int) -> void:
	quality_level = GraphicsQuality.clamp_level(level)
	_refresh_quality()
	quality_changed.emit(quality_level)


func _on_follow_motion_toggled(pressed: bool) -> void:
	camera.follows_motion = pressed


## Every kart driving the same stats as the player's (in a race, all of
## them: the bots drive the player's kart) takes the change.
func _apply_stats() -> void:
	kart.apply_stats()
	if race_manager == null:
		return
	for other: Kart in race_manager.karts:
		if other != kart and other.stats == kart.stats:
			other.apply_stats()


## French name, unit and factor of a setting; its code name if it has none
## yet (a test makes sure that never ships).
func _label_for(labels: Dictionary[String, Array], property: Dictionary) -> Array:
	return labels.get(String(property["name"]), [String(property["name"]), "", 1.0])


func _notify(text: String) -> void:
	if hud != null:
		hud.notify(text)


func _row(parent: Control, property: Dictionary, label: Array, value: float) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var name_label := _text(String(label[0]), 15, Color.WHITE)
	name_label.custom_minimum_size.x = 215.0
	name_label.tooltip_text = String(property["name"])
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = property["min"]
	slider.max_value = property["max"]
	slider.step = property["step"]
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_label := _text("", 15, Color(0.85, 0.9, 1.0))
	value_label.custom_minimum_size.x = 88.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_value_labels[slider] = value_label
	_factors[slider] = float(label[2])
	_units[slider] = String(label[1])
	_show(slider, value)
	return slider


func _show(slider: HSlider, value: float) -> void:
	slider.set_value_no_signal(value)
	_update_value_label(slider, value)


## Shown value: the setting itself when given (it may sit between two slider
## steps), else the slider's.
func _update_value_label(slider: HSlider, value: float = NAN) -> void:
	var shown := (slider.value if is_nan(value) else value) * _factors[slider]
	var shown_step := slider.step * _factors[slider]
	var decimals := 0 if shown_step >= 1.0 else (1 if shown_step >= 0.1 else (2 if shown_step >= 0.01 else 3))
	_value_labels[slider].text = ("%." + str(decimals) + "f %s") % [shown, _units[slider]]


func _text(content: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button
