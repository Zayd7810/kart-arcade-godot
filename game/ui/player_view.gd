class_name PlayerView
extends Node
## One local player's view (docs §4.5): their chase camera, the screen
## effects of items and ultis on their kart (ScreenEffects), their driving
## display and race display. Alone, it draws straight into the window, as before
## split screen. Split, it renders into a SubViewport sharing the window's
## 3D world, shown on its share of the screen; its displays keep the layout
## of a full screen, shrunk by text_scale.
## Cosmetic like the camera: it reads the race, never changes it.

## Space left between two views, in screen units.
const GAP: float = 4.0
const FULL := Rect2(0.0, 0.0, 1.0, 1.0)
const NIGHT_LAYER_FIRST: int = 2
const NIGHT_LAYERS: int = ((1 << PlayerSlot.MAX_LOCAL_PLAYERS) - 1) << (NIGHT_LAYER_FIRST - 1)

var slot_index: int = 0
var race_manager: RaceManager
var kart: Kart
## Share of the screen, in [0, 1] on both axes.
var area: Rect2 = FULL
## Size of the displays against a full screen.
var text_scale: float = 1.0
## Touch screens: race display without the standings.
var compact: bool = false
## Keys reach the displays of a split view only through this flag (F3 for
## the performance figures); the window delivers them to a full-screen one.
var reads_keys: bool = false
var camera_settings_path: String = TuningStore.CAMERA_PATH
## Display-only graphics quality preset applied to this view's viewport, camera
## and screen effects.
var quality_level: int = GraphicsQuality.Level.HIGH
var render_style: int = CartoonStyle.DEFAULT_STYLE

var camera: ChaseCamera
var screen_effects: ScreenEffects
var night_layer: int = NIGHT_LAYER_FIRST
var night_mask: MeshInstance3D
var hud: DrivingHud
var race_hud: RaceHud
## Null when the view draws straight into the window.
var viewport: SubViewport
var picture: TextureRect
var _watched_slot: int = -1


## Where each of `count` views goes: 1 full screen, 2 side by side (or one
## above the other when `stacked`), 3 or 4 in a grid (top left, top right,
## bottom left, bottom right).
static func layout(count: int, stacked: bool = false) -> Array[Rect2]:
	if count <= 1:
		return [FULL]
	if count == 2:
		if stacked:
			return [Rect2(0.0, 0.0, 1.0, 0.5), Rect2(0.0, 0.5, 1.0, 0.5)]
		return [Rect2(0.0, 0.0, 0.5, 1.0), Rect2(0.5, 0.0, 0.5, 1.0)]
	var grid: Array[Rect2] = []
	for i: int in count:
		grid.append(Rect2(0.5 * (i % 2), 0.5 * (i / 2), 0.5, 0.5))
	return grid


## Displays get smaller as views do, but less than the views themselves so
## they stay readable. Half-height views (2 stacked, or the grid) share one
## size, so their displays get the same room from top to bottom.
static func scale_for(count: int, stacked: bool = false) -> float:
	if count <= 1:
		return 1.0
	return 0.8 if count == 2 and not stacked else 0.6


func is_split() -> bool:
	return area != FULL


func _ready() -> void:
	var holder: Node = self
	if is_split():
		viewport = SubViewport.new()
		viewport.name = "Vue"
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.size_2d_override_stretch = true
		add_child(viewport)
		holder = viewport
		var layer := CanvasLayer.new()
		layer.layer = -1
		add_child(layer)
		picture = TextureRect.new()
		picture.texture = viewport.get_texture()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_SCALE
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(picture)
		get_viewport().size_changed.connect(fit)
		fit()

	camera = ChaseCamera.new()
	camera.target = kart
	if race_manager != null:
		camera.track = race_manager.track
		var player := race_manager.slots[slot_index].local_player_number
		camera.cull_mask = (camera.cull_mask & ~(InvisibilityView.PRIVATE_LAYERS | IsolationView.PRIVATE_LAYERS)) \
				| InvisibilityView.layer_for(player) | IsolationView.pair_layer_for(player)
		night_layer += maxi(0, player - 1)
	TuningStore.load_camera(camera, camera_settings_path)
	holder.add_child(camera)
	_build_night_mask()
	_watched_slot = slot_index
	_update_night_mask()
	_update_isolation_layers()
	screen_effects = ScreenEffects.new()
	screen_effects.race_manager = race_manager
	screen_effects.player_index = slot_index
	screen_effects.kart = kart
	holder.add_child(screen_effects)
	hud = DrivingHud.new()
	hud.kart = kart
	hud.race_manager = race_manager
	hud.help_allowed = not is_split()
	holder.add_child(hud)
	if is_split():
		hud.use_split_layout(text_scale)
	if area.size.y < 1.0:
		hud.use_short_layout()
	race_hud = RaceHud.new()
	race_hud.race_manager = race_manager
	race_hud.player_index = slot_index
	race_hud.driving_hud = hud
	race_hud.compact = compact
	holder.add_child(race_hud)
	apply_quality(quality_level)
	apply_style(render_style)


func apply_quality(level: int) -> void:
	quality_level = GraphicsQuality.clamp_level(level)
	if viewport != null:
		GraphicsQuality.apply_to_viewport(viewport, quality_level)
	if camera != null:
		GraphicsQuality.apply_to_camera(camera, quality_level)
	if screen_effects != null:
		screen_effects.set_quality(quality_level)


func apply_style(style: int) -> void:
	render_style = CartoonStyle.clamp_style(style)
	if screen_effects != null:
		screen_effects.set_style(render_style)


## Puts the picture on its share of the window, rendered at the window's
## real pixel size (the window may be stretched from its 1280×720 base).
func fit() -> void:
	if viewport == null:
		return
	var screen := get_viewport().get_visible_rect().size
	var rect := Rect2(area.position * screen, area.size * screen).grow(-GAP * 0.5)
	picture.position = rect.position
	picture.size = rect.size
	var pixels := get_viewport().get_final_transform().get_scale()
	viewport.size = Vector2i(maxi(1, roundi(rect.size.x * pixels.x)), maxi(1, roundi(rect.size.y * pixels.y)))
	viewport.size_2d_override = Vector2i(maxi(1, roundi(rect.size.x / text_scale)),
			maxi(1, roundi(rect.size.y / text_scale)))


func _process(_delta: float) -> void:
	_update_spectator_target()
	_update_look_back()
	_update_night_mask()
	_update_isolation_layers()


func _update_look_back() -> void:
	if camera == null or race_manager == null:
		return
	var watched := _watched_slot if _watched_slot >= 0 and _watched_slot < race_manager.slots.size() else slot_index
	camera.looking_back = race_manager.get_input(watched).look_back


func _update_spectator_target() -> void:
	if race_manager == null or (race_hud != null and race_hud.is_replay):
		return
	var target_slot := slot_index
	if race_manager.is_eliminated(slot_index) and race_manager.progress != null \
			and not race_manager.progress.standings.is_empty():
		target_slot = race_manager.progress.standings[0]
	if target_slot == _watched_slot or target_slot < 0 or target_slot >= race_manager.karts.size():
		return
	_watched_slot = target_slot
	var target_kart := race_manager.karts[target_slot]
	if camera != null:
		camera.target = target_kart
		var player := race_manager.slots[target_slot].local_player_number
		camera.cull_mask = (camera.cull_mask & ~(InvisibilityView.PRIVATE_LAYERS | IsolationView.PRIVATE_LAYERS)) \
				| InvisibilityView.layer_for(player) | IsolationView.pair_layer_for(player)
		camera.set_cull_mask_value(KartVisual.KART_LAYER, true)
		camera.snap()
	if screen_effects != null:
		screen_effects.player_index = target_slot
		screen_effects.kart = target_kart
		screen_effects._flash_left = 0.0
	if hud != null:
		hud.kart = target_kart


func _watched_kart() -> Kart:
	if race_manager != null and _watched_slot >= 0 and _watched_slot < race_manager.karts.size():
		return race_manager.karts[_watched_slot]
	return kart


func _build_night_mask() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://ui/night_overlay.gdshader")
	material.render_priority = Material.RENDER_PRIORITY_MAX - 1
	material.set_shader_parameter(&"beam_range", KartVisual.HEADLIGHT_RANGE)
	material.set_shader_parameter(&"beam_edge_cos", cos(deg_to_rad(KartVisual.HEADLIGHT_ANGLE)))
	night_mask = MeshInstance3D.new()
	night_mask.name = "NuitNoire"
	night_mask.mesh = quad
	night_mask.material_override = material
	night_mask.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	night_mask.layers = 1 << (night_layer - 1)
	night_mask.position.z = -1.0
	night_mask.extra_cull_margin = 1.0
	night_mask.hide()
	camera.add_child(night_mask)
	camera.cull_mask &= ~NIGHT_LAYERS
	camera.set_cull_mask_value(night_layer, true)


func _update_night_mask() -> void:
	if camera == null:
		return
	var watched := camera.target as Kart
	var darkness := ScreenEffects.night_darkness_for(watched)
	night_mask.visible = darkness > 0.001
	if night_mask.visible:
		var beam := watched.get_global_transform_interpolated() * KartVisual.headlight_pose(watched)
		var material := night_mask.material_override as ShaderMaterial
		material.set_shader_parameter(&"darkness", darkness)
		material.set_shader_parameter(&"beam_origin", beam.origin)
		var direction := -beam.basis.z.normalized()
		if InvisibilityEffect.on_kart(watched) != null:
			direction = Vector3.ZERO
		material.set_shader_parameter(&"beam_direction", direction)


func _update_isolation_layers() -> void:
	if camera == null or race_manager == null:
		return
	var watched := _watched_slot if _watched_slot >= 0 and _watched_slot < race_manager.slots.size() else slot_index
	var player := race_manager.slots[watched].local_player_number
	if player <= 0:
		return
	var watched_kart := _watched_kart()
	var isolated := watched_kart != null and IsolationEffect.on_kart(watched_kart) != null
	camera.set_cull_mask_value(KartVisual.KART_LAYER, not isolated)
	camera.set_cull_mask_value(IsolationView.DIM_LAYER_FIRST + player - 1, isolated)


func _unhandled_input(event: InputEvent) -> void:
	if viewport != null and reads_keys and event is InputEventKey:
		viewport.push_input(event)
