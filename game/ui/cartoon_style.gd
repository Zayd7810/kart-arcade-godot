class_name CartoonStyle
extends RefCounted
## Display-only render styles: the plain prototype look ("Actuel") and
## exaggerated comparison styles (starting with "Dessin animé": sharp two-tone
## toon shading, bold dark outlines, saturated flat colours, golden light).
## Original material values are saved in metadata so switching between any two
## styles or back to "Actuel" restores everything without drift or leaks.
## Never touches the simulation, physics, bots or random numbers.

enum Style { CLASSIC, CARTOON, TOY, COMICS, WATERCOLOR, CLAY, NEON }

const STYLE_COUNT: int = 7
const LABELS: Array[String] = ["Actuel", "Dessin animé", "Jouet verni", "BD / comics",
		"Aquarelle / peint", "Pâte à modeler", "Néon de nuit"]
const KEYS: Array[String] = ["actuel", "dessin", "jouet", "bd", "aquarelle", "argile", "neon"]
const DESCRIPTIONS: Array[String] = [
	"Rendu du prototype : ombrage doux, couleurs d'origine.",
	"Dessin animé poussé : deux tons francs, contours épais, couleurs saturées, lumière dorée.",
	"Plastique verni très brillant, reflets nets, ombres douces, lumière éclatante.",
	"BD / comics : contours noirs très épais, ombres en trame et hachures, couleurs d'imprimé.",
	"Aquarelle / peint : couleurs délavées, bords qui bavent, grain de papier, ombres colorées.",
	"Pâte à modeler : matière mate bosselée, lumière de studio, flou maquette.",
	"Néon de nuit (synthwave) : décor sombre, arêtes lumineuses, halo, ciel violet et rose.",
]
const DEFAULT_STYLE: int = Style.CARTOON

## Material meta set once a material has been restyled.
const META_DONE: StringName = &"cartoon_style"
## Toon edge sharpness: Godot's toon diffuse is smoothstep(-r, r, N·L).
const TOON_ROUGHNESS: float = 0.015
const COMICS_TOON_ROUGHNESS: float = 0.01
const TOY_ROUGHNESS: float = 0.08
const TOY_GROUND_ROUGHNESS: float = 0.36
const WATERCOLOR_ROUGHNESS: float = 0.96
const CLAY_ROUGHNESS: float = 0.90
const NEON_ROUGHNESS: float = 0.22
## Saturation and value gains applied once to lit colours in Cartoon style.
const SATURATION_GAIN: float = 1.40
const VALUE_GAIN: float = 1.10
## Ground checker: the darker square is pulled this far toward the lighter one.
const CHECKER_SOFTEN: float = 0.65
const TOY_CHECKER_SOFTEN: float = 0.45
const COMICS_CHECKER_SOFTEN: float = 0.55
const WATERCOLOR_CHECKER_SOFTEN: float = 0.80
const CLAY_CHECKER_SOFTEN: float = 0.65
## Cartoon colours of the track's plain prototype colours (Track constants):
## a warm golden road and vivid emerald grass instead of neutral greys.
const PALETTE: Dictionary = {
	Color(0.36, 0.37, 0.39): Color(0.76, 0.66, 0.48),
	Color(0.30, 0.31, 0.33): Color(0.68, 0.58, 0.42),
	Color(0.33, 0.48, 0.30): Color(0.32, 0.78, 0.22),
	Color(0.30, 0.44, 0.27): Color(0.27, 0.70, 0.18),
	Color(0.78, 0.78, 0.8): Color(0.98, 0.92, 0.76),
}
const TOY_PALETTE: Dictionary = {
	Color(0.36, 0.37, 0.39): Color(0.24, 0.27, 0.34),
	Color(0.30, 0.31, 0.33): Color(0.20, 0.23, 0.30),
	Color(0.33, 0.48, 0.30): Color(0.14, 0.62, 0.24),
	Color(0.30, 0.44, 0.27): Color(0.11, 0.54, 0.20),
	Color(0.78, 0.78, 0.8): Color(0.92, 0.94, 0.98),
}
const COMICS_PALETTE: Dictionary = {
	Color(0.36, 0.37, 0.39): Color(0.88, 0.83, 0.72),
	Color(0.30, 0.31, 0.33): Color(0.76, 0.71, 0.60),
	Color(0.33, 0.48, 0.30): Color(0.18, 0.68, 0.34),
	Color(0.30, 0.44, 0.27): Color(0.14, 0.54, 0.28),
	Color(0.78, 0.78, 0.8): Color(0.97, 0.94, 0.86),
}
const WATERCOLOR_PALETTE: Dictionary = {
	Color(0.36, 0.37, 0.39): Color(0.86, 0.80, 0.70),
	Color(0.30, 0.31, 0.33): Color(0.81, 0.74, 0.64),
	Color(0.33, 0.48, 0.30): Color(0.54, 0.78, 0.50),
	Color(0.30, 0.44, 0.27): Color(0.49, 0.72, 0.45),
	Color(0.78, 0.78, 0.8): Color(0.96, 0.93, 0.87),
}
const CLAY_PALETTE: Dictionary = {
	Color(0.36, 0.37, 0.39): Color(0.68, 0.56, 0.44),
	Color(0.30, 0.31, 0.33): Color(0.62, 0.50, 0.39),
	Color(0.33, 0.48, 0.30): Color(0.38, 0.64, 0.32),
	Color(0.30, 0.44, 0.27): Color(0.34, 0.58, 0.28),
	Color(0.78, 0.78, 0.8): Color(0.90, 0.86, 0.78),
}
const NEON_PALETTE: Dictionary = {
	Color(0.36, 0.37, 0.39): Color(0.05, 0.88, 1.0),
	Color(0.30, 0.31, 0.33): Color(0.05, 0.88, 1.0),
	Color(0.33, 0.48, 0.30): Color(0.68, 0.06, 0.55),
	Color(0.30, 0.44, 0.27): Color(0.68, 0.06, 0.55),
	Color(0.78, 0.78, 0.8): Color(0.95, 0.14, 0.70),
	Color(0.95, 0.55, 0.15): Color(1.0, 0.45, 0.05),
	Color(0.95, 0.95, 0.95): Color(0.85, 0.96, 1.0),
}
const OUTLINE_SHADER: Shader = preload("res://ui/cartoon_outline.gdshader")
const COMICS_OVERLAY_SHADER: Shader = preload("res://ui/comics_overlay.gdshader")
const WATERCOLOR_OVERLAY_SHADER: Shader = preload("res://ui/watercolor_overlay.gdshader")
const CARTOON_OUTLINE_WIDTH: float = 0.0046
const CARTOON_OUTLINE_COLOR := Color(0.04, 0.03, 0.07, 1.0)
const COMICS_OUTLINE_WIDTH: float = 0.0068
const COMICS_OUTLINE_COLOR := Color(0.015, 0.015, 0.02, 1.0)
const NEON_OUTLINE_WIDTH: float = 0.0036
const NEON_OUTLINE_COLOR := Color(0.08, 0.90, 1.0, 1.0)
const NEON_OUTLINE_GLOW: float = 1.65

static var _cartoon_outline: ShaderMaterial = null
static var _comics_outline: ShaderMaterial = null
static var _neon_outline: ShaderMaterial = null
static var _clay_normal: ImageTexture = null
static var _clay_camera_attributes: CameraAttributesPractical = null


static func clamp_style(style: int) -> int:
	return clampi(style, 0, STYLE_COUNT - 1)


static func label(style: int) -> String:
	return LABELS[clamp_style(style)]


static func key_name(style: int) -> String:
	return KEYS[clamp_style(style)]


static func description(style: int) -> String:
	return DESCRIPTIONS[clamp_style(style)]


static func from_key(raw: String, fallback: int = DEFAULT_STYLE) -> int:
	var idx := KEYS.find(raw.strip_edges().to_lower())
	return idx if idx >= 0 else clamp_style(fallback)


## True when extra material passes/features (outlines, clearcoat, bump, screen
## shaders) are enabled for this quality level (always off in Low quality).
static func effects_enabled(style: int, quality: int) -> bool:
	return clamp_style(style) != Style.CLASSIC \
			and GraphicsQuality.clamp_level(quality) != GraphicsQuality.Level.LOW


## Outlines cost a second draw of each outlined mesh: kept for Medium and High,
## dropped on Low (see docs/technique.md « Styles de rendu » for the figures).
static func outlines_enabled(style: int, quality: int) -> bool:
	return clamp_style(style) in [Style.CARTOON, Style.COMICS, Style.NEON] \
			and GraphicsQuality.clamp_level(quality) != GraphicsQuality.Level.LOW


## Day light and sky of a style: {sky_top, sky_horizon, ground_bottom,
## ambient_color, ambient_energy, sun_energy, sun_color, sun_rotation}.
static func day_palette(style: int) -> Dictionary:
	match clamp_style(style):
		Style.CARTOON:
			return {
				"sky_top": Color(0.14, 0.48, 0.96),
				"sky_horizon": Color(1.0, 0.78, 0.44),
				"ground_bottom": Color(0.30, 0.56, 0.24),
				"ambient_color": Color(0.54, 0.64, 0.96),
				"ambient_energy": 0.78,
				"sun_energy": 1.25,
				"sun_color": Color(1.0, 0.86, 0.56),
				"sun_rotation": Vector3(-40.0, 35.0, 0.0),
			}
		Style.TOY:
			return {
				"sky_top": Color(0.10, 0.44, 0.94),
				"sky_horizon": Color(0.62, 0.84, 0.98),
				"ground_bottom": Color(0.18, 0.54, 0.26),
				"ambient_color": Color(0.55, 0.72, 0.95),
				"ambient_energy": 0.62,
				"sun_energy": 1.25,
				"sun_color": Color(1.0, 0.95, 0.85),
				"sun_rotation": Vector3(-48.0, 32.0, 0.0),
			}
		Style.COMICS:
			return {
				"sky_top": Color(0.24, 0.76, 1.0),
				"sky_horizon": Color(0.76, 0.94, 1.0),
				"ground_bottom": Color(0.20, 0.50, 0.30),
				"ambient_color": Color(0.46, 0.52, 0.78),
				"ambient_energy": 0.68,
				"sun_energy": 1.25,
				"sun_color": Color(1.0, 0.96, 0.86),
				"sun_rotation": Vector3(-42.0, 38.0, 0.0),
			}
		Style.WATERCOLOR:
			return {
				"sky_top": Color(0.44, 0.68, 0.90),
				"sky_horizon": Color(0.98, 0.89, 0.76),
				"ground_bottom": Color(0.54, 0.72, 0.48),
				"ambient_color": Color(0.56, 0.52, 0.86),
				"ambient_energy": 1.05,
				"sun_energy": 0.95,
				"sun_color": Color(1.0, 0.93, 0.80),
				"sun_rotation": Vector3(-45.0, 35.0, 0.0),
			}
		Style.CLAY:
			return {
				"sky_top": Color(0.54, 0.74, 0.92),
				"sky_horizon": Color(0.96, 0.90, 0.82),
				"ground_bottom": Color(0.68, 0.58, 0.48),
				"ambient_color": Color(0.78, 0.74, 0.72),
				"ambient_energy": 0.72,
				"sun_energy": 1.20,
				"sun_color": Color(1.0, 0.93, 0.84),
				"sun_rotation": Vector3(-42.0, 32.0, 0.0),
			}
		Style.NEON:
			return {
				"sky_top": Color(0.03, 0.01, 0.11),
				"sky_horizon": Color(0.86, 0.12, 0.58),
				"ground_bottom": Color(0.02, 0.005, 0.06),
				"ambient_color": Color(0.24, 0.09, 0.44),
				"ambient_energy": 0.42,
				"sun_energy": 0.65,
				"sun_color": Color(0.90, 0.50, 1.0),
				"sun_rotation": Vector3(-28.0, 35.0, 0.0),
			}
	return {
		"sky_top": Color(0.32, 0.5, 0.78),
		"sky_horizon": Color(0.72, 0.8, 0.88),
		"ground_bottom": Color(0.3, 0.38, 0.3),
		"ambient_color": Color(0.62, 0.66, 0.72),
		"ambient_energy": 0.75,
		"sun_energy": 1.1,
		"sun_color": Color.WHITE,
		"sun_rotation": Vector3(-55.0, 35.0, 0.0),
	}


## Tone mapping, reflections and glow of a style.
static func apply_to_environment(environment: Environment, style: int,
		quality: int = GraphicsQuality.Level.HIGH) -> void:
	if environment == null:
		return
	var low := GraphicsQuality.clamp_level(quality) == GraphicsQuality.Level.LOW
	environment.glow_enabled = false
	match clamp_style(style):
		Style.CARTOON, Style.COMICS:
			# Linear keeps flat colours vivid; no sky reflections, so that the low
			# toon roughness does not turn every surface into a mirror.
			environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		Style.TOY:
			environment.tonemap_mode = Environment.TONE_MAPPER_ACES
			environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG
			if not low:
				environment.glow_enabled = true
				environment.glow_hdr_threshold = 1.15
				environment.glow_intensity = 0.42
				environment.glow_strength = 0.65
				environment.glow_bloom = 0.0
		Style.WATERCOLOR, Style.CLAY:
			environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		Style.NEON:
			environment.tonemap_mode = Environment.TONE_MAPPER_ACES
			environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG
			if not low:
				environment.glow_enabled = true
				environment.glow_hdr_threshold = 1.05
				environment.glow_intensity = 0.85
				environment.glow_strength = 0.85
				environment.glow_bloom = 0.0
		_:
			environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG


## World-level extras (sky curve, camera DOF attributes).
static func apply_to_world(world: WorldEnvironment, sky_material: ProceduralSkyMaterial,
		style: int, quality: int = GraphicsQuality.Level.HIGH) -> void:
	var clamped := clamp_style(style)
	if sky_material != null:
		if clamped == Style.NEON:
			sky_material.sky_curve = 0.07
			sky_material.ground_curve = 0.03
		elif clamped == Style.TOY:
			sky_material.sky_curve = 0.12
			sky_material.ground_curve = 0.02
		else:
			sky_material.sky_curve = 0.15
			sky_material.ground_curve = 0.02
	if world != null:
		var use_dof := clamped == Style.CLAY \
				and GraphicsQuality.clamp_level(quality) != GraphicsQuality.Level.LOW
		world.camera_attributes = clay_camera_attributes() if use_dof else null


## Shadow edge softness of a style.
static func apply_to_rendering(style: int, quality: int = GraphicsQuality.Level.HIGH) -> void:
	var level := GraphicsQuality.clamp_level(quality)
	var shadow_quality := RenderingServer.SHADOW_QUALITY_SOFT_LOW
	match clamp_style(style):
		Style.CARTOON, Style.COMICS, Style.NEON:
			shadow_quality = RenderingServer.SHADOW_QUALITY_HARD
		Style.TOY, Style.WATERCOLOR, Style.CLAY:
			shadow_quality = RenderingServer.SHADOW_QUALITY_SOFT_HIGH \
					if level == GraphicsQuality.Level.HIGH \
					else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
	RenderingServer.directional_soft_shadow_filter_set_quality(shadow_quality)
	if clamp_style(style) == Style.CLAY and level != GraphicsQuality.Level.LOW:
		var dof_quality := RenderingServer.DOF_BLUR_QUALITY_MEDIUM \
				if level == GraphicsQuality.Level.HIGH else RenderingServer.DOF_BLUR_QUALITY_LOW
		RenderingServer.camera_attributes_set_dof_blur_quality(dof_quality, true)


## Screen-space overlay shader for a style, or null when none is needed.
static func screen_shader(style: int) -> Shader:
	match clamp_style(style):
		Style.COMICS:
			return COMICS_OVERLAY_SHADER
		Style.WATERCOLOR:
			return WATERCOLOR_OVERLAY_SHADER
	return null


## Seamless bumpy normal map shared by the Clay style (no RNG used).
static func clay_normal_texture() -> ImageTexture:
	if _clay_normal != null:
		return _clay_normal
	const SIZE: int = 64
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	for y: int in SIZE:
		var v := float(y) * TAU / float(SIZE)
		for x: int in SIZE:
			var u := float(x) * TAU / float(SIZE)
			var h := sin(u * 2.0 + cos(v * 2.0)) * 0.45 \
					+ cos(v * 3.0 - u * 1.0) * 0.30 \
					+ sin(u * 4.0 + v * 3.0) * 0.18 \
					+ cos(u * 5.0 - v * 4.0) * 0.10
			heights[y * SIZE + x] = h
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y: int in SIZE:
		var ym := (y + SIZE - 1) % SIZE
		var yp := (y + 1) % SIZE
		for x: int in SIZE:
			var xm := (x + SIZE - 1) % SIZE
			var xp := (x + 1) % SIZE
			var dx := (heights[y * SIZE + xp] - heights[y * SIZE + xm]) * 3.2
			var dy := (heights[yp * SIZE + x] - heights[ym * SIZE + x]) * 3.2
			var n := Vector3(-dx, -dy, 1.0).normalized()
			image.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	image.generate_mipmaps()
	_clay_normal = ImageTexture.create_from_image(image)
	return _clay_normal


## Miniature maquette far depth-of-field blur shared by the Clay style.
static func clay_camera_attributes() -> CameraAttributesPractical:
	if _clay_camera_attributes == null:
		_clay_camera_attributes = CameraAttributesPractical.new()
		_clay_camera_attributes.dof_blur_far_enabled = true
		_clay_camera_attributes.dof_blur_far_distance = 28.0
		_clay_camera_attributes.dof_blur_far_transition = 35.0
		_clay_camera_attributes.dof_blur_amount = 0.22
		_clay_camera_attributes.dof_blur_near_enabled = false
	return _clay_camera_attributes


## The shared outline pass material for `style` (or null when unoutlined).
static func outline_material(style: int = Style.CARTOON) -> ShaderMaterial:
	match clamp_style(style):
		Style.CARTOON:
			if _cartoon_outline == null:
				_cartoon_outline = _make_outline_material(CARTOON_OUTLINE_COLOR, CARTOON_OUTLINE_WIDTH, 30.0)
			return _cartoon_outline
		Style.COMICS:
			if _comics_outline == null:
				_comics_outline = _make_outline_material(COMICS_OUTLINE_COLOR, COMICS_OUTLINE_WIDTH, 16.0)
			return _comics_outline
		Style.NEON:
			if _neon_outline == null:
				_neon_outline = _make_outline_material(NEON_OUTLINE_COLOR, NEON_OUTLINE_WIDTH, 28.0, NEON_OUTLINE_GLOW)
			return _neon_outline
	return null


static func _make_outline_material(color: Color, line_width: float, fade_start: float,
		glow: float = 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter(&"line_color", color)
	mat.set_shader_parameter(&"width", line_width)
	mat.set_shader_parameter(&"fade_start", fade_start)
	mat.set_shader_parameter(&"glow_multiplier", glow)
	return mat


static func _is_style_outline(material: Material) -> bool:
	return material != null and (material == _cartoon_outline or material == _comics_outline \
			or material == _neon_outline)


## Restyles every mesh under `root`. Safe to call again on the same nodes or
## when switching between any two styles: original values are kept in a meta
## and restored before applying another style.
static func apply_to_tree(root: Node, style: int, extra_passes: bool = true) -> void:
	if root == null:
		return
	var clamped := clamp_style(style)
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			apply_to_mesh(node as MeshInstance3D, extra_passes, clamped)
		for child: Node in node.get_children():
			stack.append(child)


static func apply_to_mesh(instance: MeshInstance3D, extra_passes: bool,
		style: int = Style.CARTOON) -> void:
	if instance.mesh == null or instance.name == &"BordsRoute":
		return
	var clamped := clamp_style(style)
	var outline_ok := extra_passes and outlines_suit(instance.mesh)
	if instance.material_override != null:
		_apply_material(instance.material_override, outline_ok, extra_passes, clamped)
		return
	for i: int in instance.mesh.get_surface_count():
		var material := instance.get_surface_override_material(i)
		if material == null:
			material = instance.mesh.surface_get_material(i)
		_apply_material(material, outline_ok, extra_passes, clamped)


## Inverted hulls pushed from the mesh centre only follow convex primitives.
static func outlines_suit(mesh: Mesh) -> bool:
	return mesh is BoxMesh or mesh is SphereMesh or mesh is CylinderMesh \
			or mesh is CapsuleMesh or mesh is PrismMesh


## True when `material` is a lit material that render styles adjust.
static func is_toon_candidate(material: Material) -> bool:
	var standard := material as BaseMaterial3D
	return standard != null and standard.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED


static func _apply_material(material: Material, outline_ok: bool, extra_passes: bool,
		style: int) -> void:
	if not is_toon_candidate(material):
		return
	var standard := material as BaseMaterial3D
	if style == Style.CLASSIC:
		_restore(standard)
		return
	var meta: Dictionary
	if standard.has_meta(META_DONE):
		meta = standard.get_meta(META_DONE)
		if int(meta.get("style", -1)) != style:
			_restore_values(standard, meta)
	else:
		meta = _capture_original(standard)
		standard.set_meta(META_DONE, meta)
	if int(meta.get("style", -1)) != style:
		_style_material(standard, style, meta)
		meta["style"] = style
	_apply_material_passes(standard, style, outline_ok, extra_passes)


static func _capture_original(standard: BaseMaterial3D) -> Dictionary:
	return {
		"style": -1,
		"diffuse_mode": standard.diffuse_mode,
		"specular_mode": standard.specular_mode,
		"roughness": standard.roughness,
		"metallic": standard.metallic,
		"metallic_specular": standard.metallic_specular,
		"clearcoat_enabled": standard.clearcoat_enabled,
		"clearcoat": standard.clearcoat,
		"clearcoat_roughness": standard.clearcoat_roughness,
		"rim_enabled": standard.rim_enabled,
		"rim": standard.rim,
		"rim_tint": standard.rim_tint,
		"emission_enabled": standard.emission_enabled,
		"emission": standard.emission,
		"emission_energy_multiplier": standard.emission_energy_multiplier,
		"emission_operator": standard.emission_operator,
		"emission_texture": standard.emission_texture,
		"normal_enabled": standard.normal_enabled,
		"normal_texture": standard.normal_texture,
		"normal_scale": standard.normal_scale,
		"uv1_triplanar": standard.uv1_triplanar,
		"uv1_world_triplanar": standard.uv1_world_triplanar,
		"uv1_scale": standard.uv1_scale,
		"albedo_color": standard.albedo_color,
		"albedo_texture": standard.albedo_texture,
	}


static func _restore_values(standard: BaseMaterial3D, saved: Dictionary) -> void:
	standard.diffuse_mode = saved["diffuse_mode"]
	standard.specular_mode = saved["specular_mode"]
	standard.roughness = saved["roughness"]
	standard.metallic = saved["metallic"]
	standard.metallic_specular = saved["metallic_specular"]
	standard.clearcoat_enabled = saved["clearcoat_enabled"]
	standard.clearcoat = saved["clearcoat"]
	standard.clearcoat_roughness = saved["clearcoat_roughness"]
	standard.rim_enabled = saved["rim_enabled"]
	standard.rim = saved["rim"]
	standard.rim_tint = saved["rim_tint"]
	standard.emission_enabled = saved["emission_enabled"]
	standard.emission = saved["emission"]
	standard.emission_energy_multiplier = saved["emission_energy_multiplier"]
	standard.emission_operator = saved["emission_operator"]
	standard.emission_texture = saved["emission_texture"]
	standard.normal_enabled = saved["normal_enabled"]
	standard.normal_texture = saved["normal_texture"]
	standard.normal_scale = saved["normal_scale"]
	standard.uv1_triplanar = saved["uv1_triplanar"]
	standard.uv1_world_triplanar = saved["uv1_world_triplanar"]
	standard.uv1_scale = saved["uv1_scale"]
	standard.albedo_color = saved["albedo_color"]
	standard.albedo_texture = saved["albedo_texture"]


static func _restore(standard: BaseMaterial3D) -> void:
	if _is_style_outline(standard.next_pass):
		standard.next_pass = null
	if not standard.has_meta(META_DONE):
		return
	var saved: Dictionary = standard.get_meta(META_DONE)
	standard.remove_meta(META_DONE)
	_restore_values(standard, saved)


static func _style_material(standard: BaseMaterial3D, style: int, saved: Dictionary) -> void:
	var ground := saved["albedo_texture"] is ImageTexture and bool(saved["uv1_triplanar"])
	match style:
		Style.CARTOON:
			standard.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			standard.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			standard.roughness = TOON_ROUGHNESS
			standard.albedo_color = vivid(saved["albedo_color"], Style.CARTOON)
			if ground:
				standard.albedo_texture = soften_checker(saved["albedo_texture"] as ImageTexture, Style.CARTOON)
		Style.TOY:
			standard.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			standard.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			standard.roughness = TOY_GROUND_ROUGHNESS if ground else TOY_ROUGHNESS
			standard.metallic = 0.0
			standard.metallic_specular = 0.35 if ground else 0.95
			standard.clearcoat = 0.25 if ground else 1.0
			standard.clearcoat_roughness = 0.28 if ground else 0.04
			standard.rim = 0.0 if ground else 0.18
			standard.rim_tint = 0.35
			standard.albedo_color = vivid(saved["albedo_color"], Style.TOY)
			if ground:
				standard.albedo_texture = soften_checker(saved["albedo_texture"] as ImageTexture, Style.TOY)
		Style.COMICS:
			standard.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			standard.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			standard.roughness = COMICS_TOON_ROUGHNESS
			standard.albedo_color = vivid(saved["albedo_color"], Style.COMICS)
			if ground:
				standard.albedo_texture = soften_checker(saved["albedo_texture"] as ImageTexture, Style.COMICS)
		Style.WATERCOLOR:
			standard.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			standard.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			standard.roughness = WATERCOLOR_ROUGHNESS
			standard.metallic = 0.0
			standard.metallic_specular = 0.0
			standard.albedo_color = vivid(saved["albedo_color"], Style.WATERCOLOR)
			if ground:
				standard.albedo_texture = soften_checker(saved["albedo_texture"] as ImageTexture, Style.WATERCOLOR)
		Style.CLAY:
			standard.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			standard.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			standard.roughness = CLAY_ROUGHNESS
			standard.metallic = 0.0
			standard.metallic_specular = 0.16
			standard.rim = 0.22
			standard.rim_tint = 0.75
			standard.normal_texture = clay_normal_texture()
			standard.normal_scale = 0.85 if ground else 1.30
			if not ground:
				standard.uv1_triplanar = true
				standard.uv1_world_triplanar = false
				standard.uv1_scale = Vector3.ONE * 1.6
			standard.albedo_color = vivid(saved["albedo_color"], Style.CLAY)
			if ground:
				standard.albedo_texture = soften_checker(saved["albedo_texture"] as ImageTexture, Style.CLAY)
		Style.NEON:
			standard.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			standard.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			standard.roughness = NEON_ROUGHNESS
			standard.metallic = 0.35 if ground else 0.50
			standard.metallic_specular = 0.90
			standard.rim = 0.65
			standard.rim_tint = 0.25
			standard.emission_enabled = true
			if ground:
				var grids := _neon_grid_textures(saved["albedo_texture"] as ImageTexture)
				standard.albedo_color = Color.WHITE
				standard.albedo_texture = grids[0]
				standard.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				standard.emission = Color.WHITE
				standard.emission_texture = grids[1]
				standard.emission_energy_multiplier = 1.65
			else:
				var orig: Color = saved["albedo_color"]
				var accent := vivid(orig, Style.NEON)
				if orig.a < 1.0:
					standard.albedo_color = accent
					standard.emission = Color(accent, 1.0)
					standard.emission_energy_multiplier = 0.90
				elif _same_colour(orig, Track.LINE_COLOR):
					standard.albedo_color = accent
					standard.emission = accent
					standard.emission_energy_multiplier = 1.35
				else:
					standard.albedo_color = Color.from_hsv(orig.h, minf(orig.s * 1.25, 1.0),
							clampf(orig.v * 0.24, 0.04, 0.18), orig.a)
					standard.emission = accent
					var is_decor := _same_colour(orig, CartoonDecor.LEAF_COLOR) \
							or _same_colour(orig, CartoonDecor.PINE_COLOR) \
							or _same_colour(orig, CartoonDecor.TRUNK_COLOR) \
							or _same_colour(orig, CartoonDecor.ROCK_COLOR)
					standard.emission_energy_multiplier = 1.15 if _same_colour(orig, Track.RAMP_COLOR) \
							else (0.14 if is_decor else 0.45)


static func _apply_material_passes(standard: BaseMaterial3D, style: int, outline_ok: bool,
		extra_passes: bool) -> void:
	if style == Style.TOY:
		standard.clearcoat_enabled = extra_passes
		standard.rim_enabled = extra_passes
	elif style == Style.CLAY:
		standard.normal_enabled = extra_passes
		standard.rim_enabled = extra_passes
	elif style == Style.NEON:
		standard.rim_enabled = extra_passes
	var outline := outline_material(style)
	var solid := standard.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
			and standard.albedo_color.a >= 1.0
	if outline != null and outline_ok and solid:
		if standard.next_pass == null or _is_style_outline(standard.next_pass):
			standard.next_pass = outline
	elif _is_style_outline(standard.next_pass):
		standard.next_pass = null


## The styled colour of `color`: its entry in the style's palette, else adjusted
## for that style (greys stay grey, alpha kept).
static func vivid(color: Color, style: int = Style.CARTOON) -> Color:
	var clamped := clamp_style(style)
	if clamped == Style.CLASSIC:
		return color
	var palette := PALETTE
	if clamped == Style.TOY:
		palette = TOY_PALETTE
	elif clamped == Style.COMICS:
		palette = COMICS_PALETTE
	elif clamped == Style.WATERCOLOR:
		palette = WATERCOLOR_PALETTE
	elif clamped == Style.CLAY:
		palette = CLAY_PALETTE
	elif clamped == Style.NEON:
		palette = NEON_PALETTE
	for key: Color in palette:
		if _same_colour(key, color):
			var mapped: Color = palette[key]
			return Color(mapped, color.a)
	if clamped == Style.COMICS:
		return _quantize_print_color(color)
	if clamped == Style.WATERCOLOR:
		return Color.from_hsv(color.h, color.s * 0.78, lerpf(color.v, 0.90, 0.25), color.a)
	if clamped == Style.CLAY:
		return Color.from_hsv(color.h, color.s * 0.86, clampf(color.v * 1.04, 0.18, 0.94), color.a)
	if clamped == Style.NEON:
		return Color.from_hsv(color.h, minf(color.s * 1.35 + 0.15, 1.0), clampf(color.v * 1.15, 0.45, 1.0), color.a)
	var sat_gain := 1.28 if clamped == Style.TOY else SATURATION_GAIN
	var val_gain := 1.12 if clamped == Style.TOY else VALUE_GAIN
	return Color.from_hsv(color.h, minf(color.s * sat_gain, 1.0),
			minf(color.v * val_gain, 1.0), color.a)


static func _quantize_print_color(color: Color) -> Color:
	# Snap hues to 12 primary comic inks and quantize saturation/value into flats.
	var h := roundf(color.h * 12.0) / 12.0 if color.s > 0.12 else color.h
	var s := 0.0 if color.s <= 0.12 else clampf(roundf(minf(color.s * 1.45, 0.95) * 3.0) / 3.0, 0.35, 0.95)
	var v := clampf(roundf(color.v * 4.0) / 4.0, 0.25, 0.96)
	return Color.from_hsv(h, s, v, color.a)


static func _same_colour(a: Color, b: Color) -> bool:
	# The checker goes through an 8-bit image: allow one step of rounding.
	const TOLERANCE: float = 1.5 / 255.0
	return absf(a.r - b.r) <= TOLERANCE and absf(a.g - b.g) <= TOLERANCE and absf(a.b - b.b) <= TOLERANCE


## The ground checker with styled colours and the dark square pulled toward the
## light one. Reads the two colours of the 64×64 checker built by `Track`.
static func soften_checker(texture: ImageTexture, style: int = Style.CARTOON) -> ImageTexture:
	var image := texture.get_image()
	if image == null or image.get_width() < 64 or image.get_height() < 64:
		return texture
	image.decompress()
	var soften := CHECKER_SOFTEN
	if clamp_style(style) == Style.TOY:
		soften = TOY_CHECKER_SOFTEN
	elif clamp_style(style) == Style.COMICS:
		soften = COMICS_CHECKER_SOFTEN
	elif clamp_style(style) == Style.WATERCOLOR:
		soften = WATERCOLOR_CHECKER_SOFTEN
	elif clamp_style(style) == Style.CLAY:
		soften = CLAY_CHECKER_SOFTEN
	var light := vivid(image.get_pixel(48, 0), style)
	var dark := vivid(image.get_pixel(0, 0), style).lerp(light, soften)
	var result := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	result.fill(light)
	result.fill_rect(Rect2i(0, 0, 32, 32), dark)
	result.fill_rect(Rect2i(32, 32, 32, 32), dark)
	result.generate_mipmaps()
	return ImageTexture.create_from_image(result)


## Dark synthwave ground tile with glowing neon grid lines [albedo, emission].
static func _neon_grid_textures(texture: ImageTexture) -> Array[ImageTexture]:
	var sample := Color(0.36, 0.37, 0.39)
	var image := texture.get_image()
	if image != null and image.get_width() >= 64 and image.get_height() >= 64:
		image.decompress()
		sample = image.get_pixel(48, 0)
	var grid := vivid(sample, Style.NEON)
	var fill := Color(0.03, 0.04, 0.11)
	if _same_colour(sample, Track.GRASS_COLORS[0]) or _same_colour(sample, Track.GRASS_COLORS[1]):
		fill = Color(0.02, 0.008, 0.05)
	elif not (_same_colour(sample, Track.ROAD_COLORS[0]) or _same_colour(sample, Track.ROAD_COLORS[1])):
		fill = Color.from_hsv(sample.h, sample.s, 0.08)
	var albedo_img := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	var emit_img := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	albedo_img.fill(fill)
	emit_img.fill(Color.BLACK)
	for line: int in [0, 1, 32, 33]:
		albedo_img.fill_rect(Rect2i(0, line, 64, 1), grid)
		albedo_img.fill_rect(Rect2i(line, 0, 1, 64), grid)
		emit_img.fill_rect(Rect2i(0, line, 64, 1), grid)
		emit_img.fill_rect(Rect2i(line, 0, 1, 64), grid)
	albedo_img.generate_mipmaps()
	emit_img.generate_mipmaps()
	return [ImageTexture.create_from_image(albedo_img), ImageTexture.create_from_image(emit_img)]
