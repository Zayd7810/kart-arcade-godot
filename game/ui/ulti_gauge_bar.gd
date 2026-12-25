class_name UltiGaugeBar
extends Control
## The ulti gauge of one player (docs §5.3, "Ulti"), right under the item in
## hand: a bar that fills in the colour of the ulti, with the character and
## its ulti written on it; full, it glows and names the button to press;
## while the ulti is under way, it says so. Hidden for a kart without a
## character, outside races and once the kart has finished. Reads the race,
## changes nothing.

const BAR_SIZE := Vector2(340.0, 24.0)
## Middle of the bar, as a share of the screen height (the item in hand is
## above it, the race messages below).
const HEIGHT: float = 0.115
## Full, it glows this many times a second.
const GLOW_RATE: float = 2.0
const FONT_SIZE: int = 16

var race_manager: RaceManager
var player_index: int = 0
## The ulti button, as the player's controls name it.
var button_name: String = "R ou Y"

## What the bar says now (tests).
var text: String = ""
## Share of the bar filled, and whether it glows (tests).
var shown_fill: float = 0.0
var glowing: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = HEIGHT
	anchor_bottom = HEIGHT
	offset_left = -BAR_SIZE.x * 0.5
	offset_right = BAR_SIZE.x * 0.5
	offset_top = -BAR_SIZE.y * 0.5
	offset_bottom = BAR_SIZE.y * 0.5
	visible = false


func _process(_delta: float) -> void:
	var abilities := race_manager.abilities
	var progress := race_manager.progress
	var character := race_manager.slots[player_index].character \
			if player_index < race_manager.slots.size() else null
	var ulti := abilities.ulti(player_index)
	visible = abilities.is_active() and ulti != null and player_index < abilities.gauges.size() \
			and not (progress != null and progress.is_out(player_index))
	if not visible:
		return
	shown_fill = abilities.gauges[player_index]
	glowing = shown_fill >= 1.0
	if abilities.is_acting(player_index):
		text = "%s !" % ulti.display_name
	elif glowing:
		text = "Prête : %s (%s)" % [ulti.display_name, button_name]
	else:
		text = "%s · %s" % [character.display_name, ulti.display_name]
	queue_redraw()


func _draw() -> void:
	var abilities := race_manager.abilities
	var ulti := abilities.ulti(player_index)
	if ulti == null:
		return
	var rect := Rect2(Vector2.ZERO, size)
	var colour := ulti.color
	var glow := 0.0
	if glowing:
		glow = 0.5 + 0.5 * sin(race_manager.tick * Simulation.DT * TAU * GLOW_RATE)
		draw_rect(rect.grow(3.0 + 3.0 * glow), Color(colour, 0.35 + 0.35 * glow))
	draw_rect(rect, Color(0.0, 0.0, 0.0, 0.55))
	var filled := Rect2(rect.position, Vector2(rect.size.x * clampf(shown_fill, 0.0, 1.0), rect.size.y))
	draw_rect(filled, colour.lightened(0.3 * glow))
	draw_rect(rect, Color(1.0, 1.0, 1.0, 0.85), false, 2.0)
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var at := Vector2((rect.size.x - width) * 0.5, rect.size.y * 0.5 + FONT_SIZE * 0.35)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, Color(0.0, 0.0, 0.0, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
