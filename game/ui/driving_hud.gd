class_name DrivingHud
extends CanvasLayer
## On-screen display for one player: speed, drift charge and boost, plus the
## controls (F1, full screen only) and performance figures (F3, or double-tap
## top-left on touch screens). Reads the kart and the race, changes neither.

signal performance_toggled(shown: bool)

const HELP := "Clavier : Z (ou W) / flèche haut accélérer · S / flèche bas freiner, reculer · Q (ou A) et D / flèches tourner · Maj ou Espace déraper · E objet · R ulti · V regarder derrière\n" \
		+ "Manette : RT ou A accélérer · LT ou B freiner, reculer · stick gauche tourner · LB ou RB déraper · X objet · Y ulti · Haut ou R3 regarder derrière\n" \
		+ "Objets : passe dans une boîte · Turbo pour toi · Projectile vers l'avant · Piège posé derrière\n" \
		+ "Ulti : la jauge sous l'objet se remplit avec le temps, en pilotant et quand tu prends des coups ; pleine, elle brille\n" \
		+ "Dérapage : appuie sur déraper puis choisis un côté ; relâche pour le mini-turbo (bleu, orange, violet)\n" \
		+ "Turbo de départ : appuie sur accélérer juste avant le départ (dans la dernière demi-seconde)\n" \
		+ "Entrée ou Start : recommencer la course · Retour arrière : changer de difficulté · Tab : réglages\n" \
		+ "C ou Select : caméra (mouvement ou nez) · Échap : quitter · F1 : cette aide · F3 : performances"
const TOUCH_HELP := "Le kart accélère tout seul · flèches à gauche : tourner · FREIN : freiner, reculer · OBJET : utiliser l'objet\n" \
		+ "ULTI : ton ulti, quand la jauge sous l'objet est pleine (temps, pilotage, coups reçus)\n" \
		+ "DÉRAPAGE : appuie puis choisis un côté avec les flèches ; relâche pour le mini-turbo (bleu, orange, violet)\n" \
		+ "Turbo de départ : garde FREIN pendant le compte à rebours, lâche-le juste avant le départ\n" \
		+ "En haut à droite : Réglages et Recommencer · Double appui en haut à gauche : performances"
## How long a notice stays on screen, in seconds.
const NOTICE_TIME: float = 2.0

var kart: Kart
var race_manager: RaceManager
var network_lobby: NetLobby
## The settings menu covers the right of the screen: the help steps aside.
var menu_open: bool = false
## Split views have no room for the help: the join screen explains instead.
var help_allowed: bool = true

## How far speed comes down in a short view (use_short_layout).
const SHORT_DROP: float = 40.0

var _speed: Label
var _drift: Label
var _boost: Label
var _help: Label
var _performance: Label
var _perf_button: Button
var _notice: Label
var _notice_left: float = 0.0
var _help_wanted: bool = true
var _web_perf_button: bool = false


func _ready() -> void:
	_speed = _label(64, Vector2(40.0, -150.0), Control.PRESET_BOTTOM_LEFT)
	_drift = _label(30, Vector2(44.0, -70.0), Control.PRESET_BOTTOM_LEFT)
	_boost = _label(40, Vector2(-40.0, -110.0), Control.PRESET_BOTTOM_RIGHT)
	_boost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boost.add_theme_color_override("font_color", Color(1.0, 0.7, 0.2))
	_help = _label(18, Vector2(24.0, 20.0), Control.PRESET_TOP_LEFT)
	_help.text = HELP
	_performance = _label(18, Vector2(-24.0, 20.0), Control.PRESET_TOP_RIGHT)
	_performance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_performance.visible = false
	var perf_box := StyleBoxFlat.new()
	perf_box.bg_color = Color(0.05, 0.06, 0.09, 0.72)
	perf_box.set_corner_radius_all(6)
	perf_box.content_margin_left = 10.0
	perf_box.content_margin_right = 10.0
	perf_box.content_margin_top = 6.0
	perf_box.content_margin_bottom = 6.0
	_performance.add_theme_stylebox_override("normal", perf_box)
	_perf_button = Button.new()
	_perf_button.name = "BoutonPerfWeb"
	_perf_button.text = "Perf"
	_perf_button.focus_mode = Control.FOCUS_NONE
	_perf_button.visible = _web_perf_button
	_perf_button.add_theme_font_size_override("font_size", 16)
	_perf_button.pressed.connect(toggle_performance)
	add_child(_perf_button)
	_perf_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_perf_button.offset_left = -424.0
	_perf_button.offset_right = -350.0
	_perf_button.offset_top = 24.0
	_perf_button.offset_bottom = 66.0
	_notice = _label(32, Vector2(0.0, -80.0), Control.PRESET_CENTER_BOTTOM)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Touch screens: help for the on-screen buttons, speed and drift lifted
## above them, performance figures shown (they are what the phone build is
## for).
func use_touch_layout() -> void:
	_help.text = TOUCH_HELP
	_speed.position.y -= 190.0
	_drift.position.y -= 190.0
	_boost.position.y -= 230.0
	# Below the Réglages and Recommencer buttons of the top right corner.
	if _performance.anchor_bottom == 0.0:
		_performance.position.y += 64.0


## Short views (split screen in a grid, 3 or 4 players): speed and drift
## come down closer to the bottom edge, below the race display's standings.
func use_short_layout() -> void:
	_speed.position.y += SHORT_DROP
	_drift.position.y += SHORT_DROP - 10.0


## Split-screen views shrink the HUD by `text_scale`; lift the performance
## readout's font size and keep it away from the item and ulti gauge.
func use_split_layout(text_scale: float) -> void:
	var perf_size := clampi(roundi(18.0 / maxf(text_scale, 0.4)), 18, 28)
	_performance.add_theme_font_size_override("font_size", perf_size)
	_performance.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	_performance.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_performance.position += Vector2(-24.0, -12.0)
	_boost.position.y -= 32.0


func set_performance_shown(shown: bool) -> void:
	_performance.visible = shown


func set_web_perf_button(enabled: bool) -> void:
	_web_perf_button = enabled
	if _perf_button != null:
		_perf_button.visible = enabled


func is_web_perf_button_shown() -> bool:
	return _perf_button != null and _perf_button.visible


func toggle_performance() -> void:
	_performance.visible = not _performance.visible
	performance_toggled.emit(_performance.visible)


func is_showing_performance() -> bool:
	return _performance.visible


## The help is shown on the grid and hidden once the race is on; F1 still
## shows or hides it at any time.
func set_help_shown(shown: bool) -> void:
	_help_wanted = shown


func is_showing_help() -> bool:
	return _help.visible


## Shows a short message at the bottom centre for a couple of seconds.
func notify(text: String) -> void:
	_notice.text = text
	_notice_left = NOTICE_TIME


func _process(delta: float) -> void:
	_notice_left = maxf(_notice_left - delta, 0.0)
	_notice.visible = _notice_left > 0.0
	_help.visible = _help_wanted and help_allowed and not menu_open
	if kart == null:
		return
	_speed.text = "%d km/h" % roundi(absf(kart.get_forward_speed()) * 3.6)
	var level := kart.get_drift_level()
	if kart.state.drift_direction != 0:
		_drift.text = "Dérapage  " + "●".repeat(level) + "○".repeat(3 - level)
		# Same colours as the sparks behind the kart.
		var color := KartVisual.LEVEL_COLORS[level - 1].lightened(0.2) if level > 0 else Color.WHITE
		_drift.add_theme_color_override("font_color", color)
	else:
		_drift.text = ""
	_boost.text = "TURBO" if kart.is_boosting() else ""
	if _performance.visible:
		var fps := Engine.get_frames_per_second()
		_performance.text = "%d i/s · %.1f ms/img\nSimu : %.2f ms/tick · Tick : %.2f ms\n%s · %s" % [
				fps,
				1000.0 / fps if fps > 0.0 else 0.0,
				race_manager.step_cost_usec / 1000.0 if race_manager != null else 0.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				ProjectSettings.get_setting("physics/3d/physics_engine"),
				RenderingServer.get_current_rendering_method()]
		if is_instance_valid(network_lobby):
			var settings := network_lobby.latency.settings
			var ping := network_lobby.ping_ms()
			var ping_text := "%d ms" % ping if ping >= 0 else "—"
			if settings.is_active():
				_performance.text += "\nEnvoi simulé : %d ± %d ms · %d %% de perte · Ping Wi-Fi : %s" % [
						settings.delay_ms, settings.jitter_ms, settings.loss_percent, ping_text]
			else:
				_performance.text += "\nPing Wi-Fi : %s" % ping_text
			if network_lobby.race_ping_ms >= 0:
				_performance.text += " · Ping jeu : %d ms" % network_lobby.race_ping_ms


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_F1:
		_help_wanted = not _help_wanted
	elif key.physical_keycode == KEY_F3:
		toggle_performance()


func _label(font_size: int, offset: Vector2, preset: Control.LayoutPreset) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", maxi(4, font_size / 6))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	add_child(label)
	label.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	# Labels pinned to the right or the bottom grow away from that edge.
	if preset == Control.PRESET_TOP_RIGHT or preset == Control.PRESET_BOTTOM_RIGHT:
		label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if preset == Control.PRESET_BOTTOM_LEFT or preset == Control.PRESET_BOTTOM_RIGHT:
		label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.position += offset
	return label
