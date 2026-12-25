class_name ScreenEffects
extends CanvasLayer
## A player's screen effects (docs §5.3, "la prise": one layer per view): a
## tint over their view while an effect with a screen colour lasts on their
## kart (PowerEffect.screen_color), the latest on top. It lies over the 3D
## and under the displays, inside the view, so that in split screen only
## the player it lasts on sees it. Cosmetic only: it reads the kart's state,
## never changes it.

const REWIND_FLASH_TIME: float = 0.45
const REWIND_FLASH_ALPHA: float = 0.38
const MAX_NIGHT_DARKNESS: float = 0.90

var race_manager: RaceManager
var player_index: int = -1
var kart: Kart
## Current Black Night darkening applied to this view (0: daylight; tests).
var night_darkness: float = 0.0
## Low graphics quality replaces screen-reading / procedural shaders with simple
## flat tints and drops BackBufferCopy overhead.
var lightweight_overlays: bool = false

var _quality_level: int = GraphicsQuality.Level.HIGH
var _render_style: int = CartoonStyle.DEFAULT_STYLE

var _style_rect: ColorRect
var _style_material := ShaderMaterial.new()
var _tint: ColorRect
var _drunk_background: BackBufferCopy
var _drunk: ColorRect
var _drunk_material := ShaderMaterial.new()
var _vision: ColorRect
var _ink := ShaderMaterial.new()
var _flash := Color(0.0, 0.0, 0.0, 0.0)
var _flash_left: float = 0.0


func _ready() -> void:
	layer = 0
	_style_rect = ColorRect.new()
	_style_rect.name = "StyleRendu"
	_style_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_style_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_rect.material = _style_material
	_style_rect.visible = false
	add_child(_style_rect)
	_tint = ColorRect.new()
	_tint.name = "Teinte"
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.visible = false
	add_child(_tint)
	# When another overlay has already drawn, sample its output as well.
	_drunk_background = BackBufferCopy.new()
	_drunk_background.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_drunk_background.hide()
	add_child(_drunk_background)
	_drunk_material.shader = preload("res://ui/drunk_overlay.gdshader")
	_drunk = ColorRect.new()
	_drunk.name = "Ivresse"
	_drunk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drunk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drunk.material = _drunk_material
	_drunk.visible = false
	add_child(_drunk)
	var vision_layer := CanvasLayer.new()
	vision_layer.layer = 5
	add_child(vision_layer)
	_ink.shader = preload("res://ui/ink_overlay.gdshader")
	_vision = ColorRect.new()
	_vision.name = "VueObscurcie"
	_vision.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vision.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vision.hide()
	vision_layer.add_child(_vision)
	if race_manager != null:
		race_manager.powers.kart_rewound.connect(_on_kart_rewound)
	set_quality(_quality_level)


func set_quality(level: int) -> void:
	_quality_level = GraphicsQuality.clamp_level(level)
	lightweight_overlays = GraphicsQuality.lightweight_effects(_quality_level)
	if is_node_ready():
		_process(0.0)


func set_style(style: int) -> void:
	_render_style = CartoonStyle.clamp_style(style)
	if is_node_ready():
		_update_style_overlay()


func quality_level() -> int:
	return _quality_level


static func night_darkness_for(target: Kart) -> float:
	var night := BlackNightEffect.on_kart(target)
	return MAX_NIGHT_DARKNESS * (night.effect as BlackNightEffect).darkness(night) if night != null else 0.0


func _update_style_overlay() -> void:
	var shader := CartoonStyle.screen_shader(_render_style) if not lightweight_overlays else null
	_style_material.shader = shader
	_style_rect.visible = shader != null and night_darkness <= 0.001


func _process(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	night_darkness = night_darkness_for(kart)
	# Strong screen flashes would light up the whole track during the hold.
	var overlay_weight := 1.0 - night_darkness / MAX_NIGHT_DARKNESS
	_update_style_overlay()
	var tint_color := tint()
	tint_color.a *= overlay_weight
	_tint.color = tint_color
	_tint.visible = _tint.color.a > 0.0
	var drunk := DrunkEffect.on_kart(kart) if kart != null else null
	_drunk.visible = drunk != null and overlay_weight > 0.0
	if _drunk.visible:
		var drunk_effect := drunk.effect as DrunkEffect
		var intensity := drunk_effect.intensity(drunk.ticks_left) * overlay_weight
		_drunk_material.set_shader_parameter(&"intensity", intensity)
		_drunk_material.set_shader_parameter(&"phase", float(drunk.source) * 1.37)
		if lightweight_overlays:
			_drunk_background.visible = false
			_drunk.material = null
			_drunk.color = Color(0.55, 0.22, 0.68, 0.30 * intensity)
		else:
			_drunk.material = _drunk_material
			_drunk.color = Color.WHITE
			_drunk_background.visible = _style_rect.visible or _tint.visible
	else:
		_drunk_background.visible = false
		_drunk_material.set_shader_parameter(&"intensity", 0.0)
	var mark := VisionEffect.on_kart(kart) if kart != null else null
	_vision.visible = mark != null and overlay_weight > 0.0
	if mark != null:
		var effect := mark.effect as VisionEffect
		var opacity := effect.opacity(mark.ticks_left, mark.count) * overlay_weight
		if lightweight_overlays:
			_vision.material = null
			_vision.color = Color(1.0, 1.0, 1.0, opacity) if effect.flash \
					else Color(0.10, 0.03, 0.14, 0.72 * opacity)
		else:
			_vision.material = null if effect.flash else _ink
			_vision.color = Color(1.0, 1.0, 1.0, opacity)


func _on_kart_rewound(victim: int, _source: int, _from: Transform3D, _to: Transform3D, power: PowerDef) -> void:
	if victim == player_index:
		_flash = power.color
		_flash_left = REWIND_FLASH_TIME


## The colour over the view now: the latest effect with a screen colour
## lasting on the kart, or a brief rewind flash; clear for none.
func tint() -> Color:
	var color := Color(0.0, 0.0, 0.0, 0.0)
	if kart != null:
		for running: RunningEffect in kart.state.effects:
			if running.kind == RunningEffect.Kind.LASTING and running.effect.screen_color.a > 0.0:
				color = running.effect.screen_color
	if _flash_left > 0.0:
		var flash := Color(_flash.r, _flash.g, _flash.b, REWIND_FLASH_ALPHA * (_flash_left / REWIND_FLASH_TIME))
		color = color.blend(flash) if color.a > 0.0 else flash
	return color
