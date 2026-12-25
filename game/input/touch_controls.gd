class_name TouchControls
extends Control
## On-screen buttons for touch screens (docs §4.6, variant A): left and right
## under the left thumb, brake and drift under the right thumb, the item
## and the ulti above them; the kart accelerates by itself. Several fingers work at once and a thumb may slide
## from one button to the next. This node only records which buttons are
## held; TouchInputSource turns that into a KartInput each tick.
## Settings and restart are small buttons in the top right corner.

signal settings_requested
signal restart_requested
signal performance_requested

enum Pad { LEFT, RIGHT, BRAKE, DRIFT, SETTINGS, RESTART, ITEM, ULTI }

const RADIUS: float = 80.0
## A touch this much beyond a round button still counts: thumbs are imprecise.
const SLACK: float = 1.3
const PILL_SIZE := Vector2(150.0, 46.0)
const DRIVING_PADS: Array[Pad] = [Pad.LEFT, Pad.RIGHT, Pad.BRAKE, Pad.DRIFT, Pad.ITEM, Pad.ULTI]
const ITEM_HINT: String = "Glisse vers le bas pour tirer derrière"
const ITEM_HINT_TIME: float = 4.0
const FALLBACK_DPI: float = 160.0
## Double-tap in the top-left corner toggles the performance overlay on phones,
## well clear of all driving thumbs and top-right buttons.
const PERF_TAP_ZONE := Rect2(0.0, 0.0, 360.0, 180.0)
const PERF_DOUBLE_TAP_MS: int = 400
const PERF_DOUBLE_TAP_RADIUS: float = 80.0

var race_settings_path: String = TuningStore.RACE_PATH
var item_hint_seen: bool = false
var item_can_aim_back: bool = false:
	set(value):
		if item_can_aim_back == value:
			return
		item_can_aim_back = value
		_clear_item_gesture()
		queue_redraw()

## While the settings menu is open it covers the right of the screen: the
## driving buttons then ignore touches, so moving a slider never drifts.
var blocked: bool = false:
	set(value):
		blocked = value
		if blocked:
			_held.clear()
			_clear_item_gesture()
		queue_redraw()

## Touch index -> button held by that finger.
var _held: Dictionary[int, Pad] = {}
var _item_finger: int = -1
var _item_start_y: float = 0.0
var _item_back: bool = false
var _item_presses: Array[bool] = []
var _release_item_tick: bool = false
var _item_hint_left: float = 0.0
var _last_perf_tap_ms: int = 0
var _last_perf_tap_pos := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Anchors and offsets both: anchors alone would keep the zero size of a
	# new node and put every button off screen.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func is_held(pad: Pad) -> bool:
	return (pad == Pad.ITEM and _item_finger >= 0) or _held.values().has(pad)


## -1: no press, 0: forward, 1: rear. Leave a released tick between taps
## even if two gestures land before the simulation polls.
func poll_item() -> int:
	if blocked:
		return -1
	if _release_item_tick:
		_release_item_tick = false
		return -1
	if not _item_presses.is_empty():
		_release_item_tick = true
		return 1 if _item_presses.pop_front() else 0
	return 0 if not item_can_aim_back and is_held(Pad.ITEM) else -1


## One centimetre in viewport units, accounting for canvas_items stretch.
func item_swipe_threshold() -> float:
	var dpi := float(DisplayServer.screen_get_dpi(get_window().current_screen))
	if dpi <= 0.0:
		dpi = FALLBACK_DPI
	return dpi / (2.54 * get_screen_transform().y.length())


func _clear_item_gesture() -> void:
	_item_finger = -1
	_item_presses.clear()
	_release_item_tick = false
	for finger: int in _held.keys():
		if _held[finger] == Pad.ITEM:
			_held.erase(finger)


func _process(delta: float) -> void:
	if item_can_aim_back and not blocked and is_visible_in_tree() and not item_hint_seen:
		item_hint_seen = true
		TuningStore.save_item_aim_hint(race_settings_path)
		_item_hint_left = ITEM_HINT_TIME
		queue_redraw()
	elif _item_hint_left > 0.0:
		_item_hint_left = maxf(0.0, _item_hint_left - delta)
		if _item_hint_left == 0.0:
			queue_redraw()


## Centre of a button, placed from the screen corners so every aspect ratio
## keeps them under the thumbs.
func pad_center(pad: Pad) -> Vector2:
	var area := size
	match pad:
		Pad.LEFT:
			return Vector2(130.0, area.y - 130.0)
		Pad.RIGHT:
			return Vector2(330.0, area.y - 130.0)
		Pad.BRAKE:
			return Vector2(area.x - 340.0, area.y - 120.0)
		Pad.DRIFT:
			return Vector2(area.x - 140.0, area.y - 170.0)
		Pad.ITEM:
			return Vector2(area.x - 330.0, area.y - 330.0)
		Pad.ULTI:
			return Vector2(area.x - 120.0, area.y - 390.0)
		Pad.SETTINGS:
			return Vector2(area.x - 95.0, 45.0)
		Pad.RESTART:
			return Vector2(area.x - 265.0, 45.0)
	return Vector2.ZERO


## Button under a screen point, or -1.
func pad_at(point: Vector2) -> int:
	for pad: Pad in [Pad.SETTINGS, Pad.RESTART]:
		if Rect2(pad_center(pad) - PILL_SIZE * 0.5, PILL_SIZE).has_point(point):
			return pad
	var best := -1
	var best_gap := RADIUS * SLACK
	for pad: Pad in DRIVING_PADS:
		var gap := point.distance_to(pad_center(pad))
		if gap < best_gap:
			best = pad
			best_gap = gap
	return best


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_press(touch.index, touch.position)
		else:
			if touch.index == _item_finger:
				if not touch.canceled:
					_item_presses.append(_item_back or touch.position.y - _item_start_y >= item_swipe_threshold())
				_item_finger = -1
			_held.erase(touch.index)
		queue_redraw()
		return
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _item_finger:
		_item_back = _item_back or drag.position.y - _item_start_y >= item_swipe_threshold()
		return
	if drag != null and _held.has(drag.index):
		# Sliding onto another driving button moves the finger there; sliding
		# off every button keeps the last one, thumbs wander.
		var pad := pad_at(drag.position)
		if pad == Pad.ITEM and item_can_aim_back:
			_start_item_gesture(drag.index, drag.position)
		elif pad >= 0 and DRIVING_PADS.has(pad):
			_held[drag.index] = pad as Pad
		queue_redraw()


func _press(index: int, point: Vector2) -> void:
	var pad := pad_at(point)
	if pad == Pad.SETTINGS:
		settings_requested.emit()
	elif pad == Pad.RESTART:
		restart_requested.emit()
	elif pad == Pad.ITEM and item_can_aim_back and not blocked:
		_start_item_gesture(index, point)
	elif pad >= 0 and not blocked:
		_held[index] = pad as Pad
	elif pad < 0 and is_visible_in_tree() and PERF_TAP_ZONE.has_point(point):
		var now := Time.get_ticks_msec()
		if _last_perf_tap_ms > 0 and (now - _last_perf_tap_ms) <= PERF_DOUBLE_TAP_MS \
				and point.distance_to(_last_perf_tap_pos) <= PERF_DOUBLE_TAP_RADIUS:
			_last_perf_tap_ms = 0
			performance_requested.emit()
		else:
			_last_perf_tap_ms = now
			_last_perf_tap_pos = point


func _start_item_gesture(index: int, point: Vector2) -> void:
	if _item_finger >= 0:
		return
	_held.erase(index)
	_item_finger = index
	_item_start_y = point.y
	_item_back = false


func _draw() -> void:
	var font := ThemeDB.fallback_font
	# Dark disc, white ring and white sign: readable on any ground, bright or
	# dark. A held button lights up.
	for pad: Pad in DRIVING_PADS:
		var held := is_held(pad)
		var center := pad_center(pad)
		var strength := 0.35 if blocked else 1.0
		var fill := Color(1.0, 1.0, 1.0, 0.45) if held else Color(0.0, 0.0, 0.0, 0.35)
		draw_circle(center, RADIUS, Color(fill, fill.a * strength))
		draw_arc(center, RADIUS, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.85 * strength), 4.0)
		match pad:
			Pad.LEFT:
				_draw_arrow(center, -1.0, 0.95 * strength)
			Pad.RIGHT:
				_draw_arrow(center, 1.0, 0.95 * strength)
			Pad.BRAKE:
				_draw_caption(font, center, "FREIN", 0.95 * strength)
			Pad.DRIFT:
				_draw_caption(font, center, "DÉRAPAGE", 0.95 * strength)
			Pad.ITEM:
				var caption := center + (Vector2(0.0, -9.0) if item_can_aim_back else Vector2.ZERO)
				_draw_caption(font, caption, "OBJET", 0.95 * strength)
				if item_can_aim_back:
					var arrow := center + Vector2(0.0, 20.0)
					draw_colored_polygon(PackedVector2Array([arrow + Vector2(-12.0, -7.0),
						arrow + Vector2(12.0, -7.0), arrow + Vector2(0.0, 8.0)]), Color(1.0, 1.0, 1.0, strength))
			Pad.ULTI:
				_draw_caption(font, center, "ULTI", 0.95 * strength)
	for pad: Pad in [Pad.SETTINGS, Pad.RESTART]:
		var rect := Rect2(pad_center(pad) - PILL_SIZE * 0.5, PILL_SIZE)
		draw_rect(rect, Color(0.0, 0.0, 0.0, 0.45))
		draw_rect(rect, Color(1.0, 1.0, 1.0, 0.6), false, 2.0)
		_draw_caption(font, rect.get_center(), "Réglages" if pad == Pad.SETTINGS else "Recommencer", 0.9)
	if not blocked and item_can_aim_back and _item_hint_left > 0.0:
		var center := pad_center(Pad.ITEM) + Vector2(0.0, -RADIUS - 25.0)
		var width := font.get_string_size(ITEM_HINT, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 28.0
		draw_rect(Rect2(center - Vector2(width * 0.5, 19.0), Vector2(width, 38.0)), Color(0.0, 0.0, 0.0, 0.8))
		_draw_caption(font, center, ITEM_HINT, 1.0)


func _draw_arrow(center: Vector2, direction: float, alpha: float) -> void:
	var tip := center + Vector2(32.0 * direction, 0.0)
	var back := center - Vector2(22.0 * direction, 0.0)
	draw_colored_polygon(PackedVector2Array([tip, back + Vector2(0.0, -30.0), back + Vector2(0.0, 30.0)]),
			Color(1.0, 1.0, 1.0, minf(alpha, 1.0)))


func _draw_caption(font: Font, center: Vector2, text: String, alpha: float) -> void:
	var font_size := 20
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, center + Vector2(-width * 0.5, font_size * 0.35), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 1.0, 1.0, minf(alpha, 1.0)))
