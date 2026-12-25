class_name GraphicsQuality
extends RefCounted
## Display-only graphics quality presets (Low / Medium / High) for PC and Android.
## Never alters the simulation, physics, bots, or RNG: only viewports, sun
## shadows, camera far plane, particles, slipstream streaks, headlights and
## ulti screen overlays.

enum Level { LOW, MEDIUM, HIGH }

const LEVEL_COUNT: int = 3
const LABELS: Array[String] = ["Basse", "Moyenne", "Haute"]
const KEYS: Array[String] = ["basse", "moyenne", "haute"]
const DESCRIPTIONS: Array[String] = [
	"Rendu 60 %, sans ombres ni anticrénelage, effets allégés (idéal mobile).",
	"Rendu 80 %, ombres simples, anticrénelage léger, particules réduites.",
	"Rendu 100 %, ombres complètes, anticrénelage maximal, tous les effets.",
]
const RENDER_SCALES: Array[float] = [0.6, 0.8, 1.0]
const FAR_DISTANCES: Array[float] = [250.0, 450.0, 4000.0]
const SHADOW_DISTANCES: Array[float] = [0.0, 45.0, 80.0]
const SPLIT_SHADOW_DISTANCES: Array[float] = [0.0, 30.0, 50.0]
const PARTICLE_SHARES: Array[float] = [0.0, 0.5, 1.0]


static func clamp_level(level: int) -> int:
	return clampi(level, Level.LOW, Level.HIGH)


## Default level for the running platform: Medium on Android and Web, High on PC.
static func default_level(os_name: String = OS.get_name()) -> int:
	var normalized := os_name.strip_edges().to_lower()
	return Level.MEDIUM if normalized == "android" or normalized == "web" else Level.HIGH


static func label(level: int) -> String:
	return LABELS[clamp_level(level)]


static func key_name(level: int) -> String:
	return KEYS[clamp_level(level)]


static func from_key(raw: String, fallback: int = Level.HIGH) -> int:
	var normalized := raw.strip_edges().to_lower()
	var idx := KEYS.find(normalized)
	if idx >= 0:
		return idx
	if normalized.is_valid_int():
		var parsed := normalized.to_int()
		if parsed >= Level.LOW and parsed <= Level.HIGH:
			return parsed
	return clamp_level(fallback)


static func description(level: int) -> String:
	return DESCRIPTIONS[clamp_level(level)]


static func render_scale(level: int) -> float:
	return RENDER_SCALES[clamp_level(level)]


static func msaa_mode(level: int) -> Viewport.MSAA:
	match clamp_level(level):
		Level.LOW:
			return Viewport.MSAA_DISABLED
		Level.MEDIUM:
			return Viewport.MSAA_2X
	return Viewport.MSAA_4X


static func shadows_enabled(level: int) -> bool:
	return clamp_level(level) != Level.LOW


static func shadow_mode(level: int) -> DirectionalLight3D.ShadowMode:
	if clamp_level(level) == Level.HIGH:
		return DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	return DirectionalLight3D.SHADOW_ORTHOGONAL


static func shadow_distance(level: int, view_count: int = 1) -> float:
	var clamped := clamp_level(level)
	return SPLIT_SHADOW_DISTANCES[clamped] if view_count > 2 else SHADOW_DISTANCES[clamped]


static func far_distance(level: int) -> float:
	return FAR_DISTANCES[clamp_level(level)]


static func particle_share(level: int) -> float:
	return PARTICLE_SHARES[clamp_level(level)]


static func lightweight_effects(level: int) -> bool:
	return clamp_level(level) == Level.LOW


static func apply_to_viewport(viewport: Viewport, level: int) -> void:
	if viewport == null:
		return
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = render_scale(level)
	viewport.msaa_3d = msaa_mode(level)
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED


## Keeps the root window viewport at native 1:1 when split-screen SubViewports
## handle their own 3D scaling and MSAA.
static func reset_compositor_viewport(viewport: Viewport) -> void:
	if viewport == null:
		return
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 1.0
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED


static func apply_to_camera(camera: Camera3D, level: int) -> void:
	if camera == null:
		return
	camera.far = far_distance(level)


static func apply_to_sun(sun: DirectionalLight3D, level: int, view_count: int = 1) -> void:
	if sun == null:
		return
	sun.shadow_enabled = shadows_enabled(level)
	sun.directional_shadow_mode = shadow_mode(level)
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_max_distance = shadow_distance(level, view_count)
