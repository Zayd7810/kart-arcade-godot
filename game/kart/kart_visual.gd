class_name KartVisual
extends Node3D
## Grey-block look of a kart, to be added as a child of a Kart. Cosmetic only:
## it reads the kart's state and never changes it. The front wheels steer, all
## wheels spin, the body swings a little further into drifts, sparks behind
## the rear wheels show the drift level and a flame shows a boost (bigger
## and green when it is all-terrain). A kart hit by an item spins round on
## itself until it is back in control. Effects of items and ultis under way
## on it (docs §5.3) show as a bubble round it, in the colour of the latest
## with an aura (PowerEffect.aura_color), and a power it charges as a ring
## on the ground, in the power's colour, that widens as it nears going off.
## Updated on physics ticks, so the engine's interpolation smooths it.

## Drift sparks by level: blue, orange, purple.
const LEVEL_COLORS: Array[Color] = [Color(0.3, 0.6, 1.0), Color(1.0, 0.55, 0.1), Color(0.9, 0.3, 1.0)]
const WHEEL_RADIUS: float = 0.3
const WHEEL_WIDTH: float = 0.26
const MAX_WHEEL_TURN: float = 0.45
## Extra swing of the body into a drift, on top of the real slide (radians).
const DRIFT_SWING: float = 0.15
## Turn of the whole kart per tick left spinning out (two turns a second).
const SPIN_STEP: float = TAU * 2.0 / Simulation.TICK_RATE
## Boost flame; bigger and green for an all-terrain boost.
const FLAME_COLOR := Color(1.0, 0.65, 0.15)
const ALL_TERRAIN_FLAME_COLOR := Color(0.55, 1.0, 0.3)
## Size of the ring of a charge, from its start to its end (scale).
const CHARGE_SCALE := Vector2(0.4, 1.0)

## Headlight cone while Black Night is active.
const HEADLIGHT_ENERGY: float = 3.0
const HEADLIGHT_RANGE: float = 7.0
const HEADLIGHT_ANGLE: float = 44.0
const HEADLIGHT_PITCH: float = -22.0
## Camera layer holding normal kart meshes so isolated views can substitute
## attenuated silhouettes for karts outside their duel.
const KART_LAYER: int = 12
## Slipstream wind streaks framing the kart: cool ice-white, clearly distinct
## from orange/green exhaust boost flames and drift sparks even in 4-way split.
const SLIPSTREAM_COLOR := Color(0.86, 0.96, 1.0)
const SLIPSTREAM_TRAVEL: float = 0.9
const SLIPSTREAM_CYCLE: int = 12

@export var body_color := Color(0.85, 0.22, 0.2)
@export var team_color := Color(0.0, 0.0, 0.0, 0.0)

## The kart's seat in the race: its character's look (PilotLooks) dresses
## the kart and seats the pilot. Null or no look: the plain grey-block kart.
var slot: PlayerSlot
var _kart: Kart
var _body: Node3D
## The plain hull, cowl and helmet, hidden under a character's look.
var _plain: Array[Node3D] = []
var _look_name: StringName = &""
var _look: Node3D
var _pilot: Node3D
var _lean: float = 0.0
var _body_size: Vector3
var _body_bottom: float
var _seat_z: float
var _steering: Array[Node3D] = []
var _spinning: Array[Node3D] = []
var _sparks: Array[MeshInstance3D] = []
var _spark_material := StandardMaterial3D.new()
var _flame: MeshInstance3D
var _flame_material := StandardMaterial3D.new()
var _all_terrain_material := StandardMaterial3D.new()
var _aura: MeshInstance3D
var _aura_material := StandardMaterial3D.new()
var _charge: MeshInstance3D
var _charge_material := StandardMaterial3D.new()
var _headlight: SpotLight3D
var _headlight_bulbs: Array[MeshInstance3D] = []
var _taillight_bulbs: Array[MeshInstance3D] = []
var _charge_zone: MeshInstance3D
var _charge_zone_material := StandardMaterial3D.new()
var _charge_outer_radius: float = 1.8
var _slipstream: Array[MeshInstance3D] = []
var _slipstream_bases: Array[Vector3] = []
var _slipstream_material := StandardMaterial3D.new()
var _team_flag: Node3D
var _team_flag_material := StandardMaterial3D.new()
var _wheel_turn: float = 0.0
var _wheel_radius: float = WHEEL_RADIUS
var _swing: float = 0.0
var _flicker: int = 0
var _quality_level: int = GraphicsQuality.Level.HIGH
var _slipstream_limit: int = 4
var _headlights_enabled: bool = true
var _local_headlight: bool = false


func _ready() -> void:
	_kart = get_parent() as Kart
	assert(_kart != null, "KartVisual must be a child of a Kart")
	var size := _kart.stats.chassis_size
	var bottom := -size.y * 0.5
	var body_scale := _kart.stats.visual_body_scale
	var wheel_scale := _kart.stats.visual_wheel_scale
	var wing_scale := _kart.stats.visual_wing_scale
	var trim_color := _kart.stats.visual_trim_color
	var body_size := Vector3((size.x - 0.2) * body_scale.x, 0.3 * body_scale.y, (size.z - 0.1) * body_scale.z)
	var body_bottom := bottom + 0.05
	var body_top := body_bottom + body_size.y
	var cowl_height := 0.35 * body_scale.y
	var cowl_z := 0.25 * body_scale.z

	_body = Node3D.new()
	add_child(_body)
	_body_size = body_size
	_body_bottom = body_bottom
	_seat_z = cowl_z
	var hull := _block(body_size, Vector3(0.0, body_bottom + body_size.y * 0.5, 0.0), body_color)
	_body.add_child(hull)
	var cowl := _block(Vector3(0.7 * body_scale.x, cowl_height, 0.6 * body_scale.z),
			Vector3(0.0, body_top - 0.025 + cowl_height * 0.5, cowl_z), body_color.darkened(0.35))
	_body.add_child(cowl)
	var helmet := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	helmet.mesh = sphere
	helmet.material_override = _material(Color(0.95, 0.95, 0.95))
	helmet.position = Vector3(0.0, body_top + cowl_height + 0.2, cowl_z)
	_body.add_child(helmet)
	_plain.assign([hull, cowl, helmet])
	_body.add_child(_block(Vector3((size.x - 0.1) * body_scale.x * wing_scale.x, 0.08 * wing_scale.y,
			0.25 * wing_scale.z), Vector3(0.0, body_top + 0.07 * wing_scale.y, body_size.z * 0.5), trim_color))
	_body.add_child(_block(Vector3(body_size.x * 0.65, 0.06, 0.1),
			Vector3(0.0, body_bottom + 0.06, -body_size.z * 0.5 - 0.02), trim_color))

	_team_flag = Node3D.new()
	_team_flag.name = "FanionEquipe"
	var flag_x := body_size.x * 0.38
	var flag_base_y := body_top + 0.07 * wing_scale.y
	var flag_z := body_size.z * 0.48
	var pole := _block(Vector3(0.045, 0.72, 0.045), Vector3(flag_x, flag_base_y + 0.36, flag_z), Color(0.18, 0.19, 0.22))
	_team_flag.add_child(pole)
	_team_flag_material.albedo_color = team_color
	_team_flag_material.roughness = 0.4
	_team_flag_material.emission_enabled = true
	_team_flag_material.emission = team_color
	_team_flag_material.emission_energy_multiplier = 0.25
	var pennant := _block(Vector3(0.05, 0.28, 0.48), Vector3(flag_x, flag_base_y + 0.58, flag_z + 0.24), Color.WHITE)
	pennant.material_override = _team_flag_material
	_team_flag.add_child(pennant)
	_team_flag.visible = team_color.a > 0.0
	_body.add_child(_team_flag)

	_wheel_radius = WHEEL_RADIUS * wheel_scale.x
	var wheel_width := WHEEL_WIDTH * wheel_scale.y
	var wheel_x := maxf(size.x * 0.5, body_size.x * 0.5) + wheel_width * 0.5 - 0.13
	var wheel_y := bottom + (_wheel_radius - WHEEL_RADIUS)
	var wheel_z := maxf(size.z * 0.5, body_size.z * 0.5 + 0.05) - 0.3
	for corner: Vector3 in [Vector3(-wheel_x, wheel_y, -wheel_z), Vector3(wheel_x, wheel_y, -wheel_z),
			Vector3(-wheel_x, wheel_y, wheel_z), Vector3(wheel_x, wheel_y, wheel_z)]:
		var steer := Node3D.new()
		steer.position = corner
		add_child(steer)
		var spin := Node3D.new()
		steer.add_child(spin)
		var wheel := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = _wheel_radius
		cylinder.bottom_radius = _wheel_radius
		cylinder.height = wheel_width
		cylinder.radial_segments = 12
		wheel.mesh = cylinder
		wheel.rotation.z = PI * 0.5
		wheel.material_override = _material(Color(0.12, 0.12, 0.13))
		spin.add_child(wheel)
		spin.add_child(_block(Vector3(wheel_width + 0.02, 0.12 * wheel_scale.x, 0.12 * wheel_scale.x),
				Vector3.ZERO, Color(0.6, 0.6, 0.62)))
		_spinning.append(spin)
		if corner.z < 0.0:
			_steering.append(steer)

	_spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for side: float in [-wheel_x, wheel_x]:
		var spark := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.18, 0.18, 0.45)
		spark.mesh = box
		spark.material_override = _spark_material
		spark.position = Vector3(side, bottom - 0.15, wheel_z + 0.45)
		spark.visible = false
		add_child(spark)
		_sparks.append(spark)

	_flame = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.22
	cone.height = 0.9
	_flame.mesh = cone
	# Tip toward the back of the kart.
	_flame.rotation.x = PI * 0.5
	_flame.position = Vector3(0.0, bottom + 0.3, maxf(size.z * 0.5, body_size.z * 0.5 + 0.05) + 0.45)
	_flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_material.albedo_color = FLAME_COLOR
	_all_terrain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_all_terrain_material.albedo_color = ALL_TERRAIN_FLAME_COLOR
	_flame.material_override = _flame_material
	_flame.visible = false
	add_child(_flame)

	_aura = MeshInstance3D.new()
	_aura.name = "Bulle"
	var bubble := SphereMesh.new()
	bubble.radius = 1.0
	bubble.height = 2.0
	_aura.mesh = bubble
	_aura.scale = Vector3(size.x * 0.5 + 0.45, size.y * 0.5 + 0.7, size.z * 0.5 + 0.35)
	_aura.position = Vector3(0.0, 0.2, 0.0)
	_aura_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aura_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aura_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_aura.material_override = _aura_material
	_aura.visible = false
	add_child(_aura)

	_charge = MeshInstance3D.new()
	_charge.name = "Charge"
	var ring := TorusMesh.new()
	_charge_outer_radius = size.z * 0.5 + 0.9
	ring.inner_radius = size.z * 0.5 + 0.6
	ring.outer_radius = _charge_outer_radius
	_charge.mesh = ring
	_charge.position = Vector3(0.0, bottom - 0.1, 0.0)
	_charge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge.material_override = _charge_material
	_charge.visible = false
	add_child(_charge)

	_charge_zone = MeshInstance3D.new()
	_charge_zone.name = "ZoneCharge"
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.05
	disc.radial_segments = 32
	_charge_zone.mesh = disc
	_charge_zone.position = Vector3(0.0, bottom - 0.14, 0.0)
	_charge_zone_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_zone_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_zone_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_charge_zone.material_override = _charge_zone_material
	_charge_zone.visible = false
	add_child(_charge_zone)

	_slipstream_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slipstream_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slipstream_material.albedo_color = Color(SLIPSTREAM_COLOR, 0.55)
	var half_x := size.x * 0.5
	var streak_offsets: Array[Vector3] = [
		Vector3(-(half_x + 0.28), bottom + 0.36, 0.0),
		Vector3(half_x + 0.28, bottom + 0.36, 0.0),
		Vector3(-size.x * 0.36, bottom + 0.92, 0.15),
		Vector3(size.x * 0.36, bottom + 0.92, 0.15),
	]
	for i: int in streak_offsets.size():
		var streak := MeshInstance3D.new()
		streak.name = "Sillage%d" % (i + 1)
		var bar := BoxMesh.new()
		bar.size = Vector3(0.055, 0.055, 1.5)
		streak.mesh = bar
		streak.position = streak_offsets[i]
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		streak.material_override = _slipstream_material
		streak.visible = false
		add_child(streak)
		_slipstream.append(streak)
		_slipstream_bases.append(streak_offsets[i])

	_headlight = SpotLight3D.new()
	_headlight.name = "Phare"
	_headlight.transform = headlight_pose(_kart)
	_headlight.light_color = Color(1.0, 0.96, 0.86)
	_headlight.light_energy = HEADLIGHT_ENERGY
	_headlight.spot_range = HEADLIGHT_RANGE
	_headlight.spot_angle = HEADLIGHT_ANGLE
	_headlight.spot_attenuation = 1.3
	_headlight.shadow_enabled = false
	_headlight.visible = false
	add_child(_headlight)

	var front_mat := _lamp_material(Color(1.0, 0.97, 0.82))
	var rear_mat := _lamp_material(Color(1.0, 0.16, 0.12))
	for side: float in [-1.0, 1.0]:
		var front := _lamp(Vector3(0.22, 0.14, 0.08),
				Vector3(side * (body_size.x * 0.38), body_bottom + body_size.y * 0.55, -body_size.z * 0.5 - 0.03),
				front_mat)
		_body.add_child(front)
		_headlight_bulbs.append(front)
		var rear := _lamp(Vector3(0.22, 0.12, 0.08),
				Vector3(side * (body_size.x * 0.38), body_bottom + body_size.y * 0.55, body_size.z * 0.5 + 0.03),
				rear_mat)
		_body.add_child(rear)
		_taillight_bulbs.append(rear)

	var kart_layer_mask := 1 << (KART_LAYER - 1)
	for child: Node in find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).layers = kart_layer_mask
	set_quality(_quality_level)
	_update_look()


## Dresses the kart in its character's look, or back in the plain one, when
## the character changes (bots get theirs as the race is set up).
func _update_look() -> void:
	var wanted: StringName = &""
	if slot != null and slot.character != null and PilotLooks.has(slot.character.look):
		wanted = slot.character.look
	if wanted == _look_name and (wanted == &"" or _look != null):
		return
	_look_name = wanted
	if _look != null:
		_look.free()
		_look = null
		_pilot = null
	for part: Node3D in _plain:
		part.visible = wanted == &""
	if wanted == &"":
		return
	_look = PilotLooks.build(wanted, _body_size, _body_bottom, _seat_z, body_color)
	_pilot = _look.get_node("Pilote") as Node3D
	_body.add_child(_look)
	var kart_layer_mask := 1 << (KART_LAYER - 1)
	for child: Node in _look.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).layers = kart_layer_mask


## The look's name in use (&"" for the plain kart).
func look_name() -> StringName:
	return _look_name


func set_quality(level: int, local_headlight: bool = false) -> void:
	_quality_level = GraphicsQuality.clamp_level(level)
	var light := GraphicsQuality.lightweight_effects(_quality_level)
	_slipstream_limit = 2 if (light and _slipstream.size() >= 2) else _slipstream.size()
	_slipstream_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if light \
			else BaseMaterial3D.TRANSPARENCY_ALPHA
	_headlights_enabled = not light
	_local_headlight = local_headlight
	if _kart != null:
		_update_slipstream()
		_update_headlights()


func quality_level() -> int:
	return _quality_level


func are_headlights_on() -> bool:
	return _headlight != null and _headlight.visible


func set_team_color(color: Color) -> void:
	team_color = color
	if _team_flag == null:
		return
	_team_flag.visible = color.a > 0.0
	_team_flag_material.albedo_color = color
	_team_flag_material.emission = color


func has_team_badge() -> bool:
	return _team_flag != null and _team_flag.visible


func team_badge_color() -> Color:
	return team_color


func _physics_process(_delta: float) -> void:
	var state := _kart.state
	for wheel: Node3D in _steering:
		wheel.rotation.y = -state.steer * MAX_WHEEL_TURN
	_wheel_turn = fmod(_wheel_turn + _kart.get_forward_speed() * Simulation.DT / _wheel_radius, TAU)
	for wheel: Node3D in _spinning:
		wheel.rotation.x = -_wheel_turn
	_swing = lerpf(_swing, -state.drift_direction * DRIFT_SWING, 0.2)
	_body.rotation.y = _swing
	_update_look()
	if _pilot != null:
		# The pilot leans into the turn and bobs a little with speed.
		_lean = lerpf(_lean, -state.steer * 0.2, 0.25)
		_pilot.rotation.z = _lean
		_pilot.position.y = _body_bottom + _body_size.y 				+ 0.015 * sin(float(_flicker) * 0.5) * minf(absf(_kart.get_forward_speed()) / 20.0, 1.0)
		var spark := _pilot.get_node_or_null("Casque/Etincelle") as Node3D
		if spark != null:
			spark.scale = Vector3.ONE * (0.7 + 0.6 * float(_flicker % 3) / 2.0)
	# Counted down to nothing: the spin ends facing the way the kart goes.
	rotation.y = state.spin_ticks * SPIN_STEP

	_flicker += 1
	var level := _kart.get_drift_level()
	for spark: MeshInstance3D in _sparks:
		spark.visible = level > 0
		spark.scale = Vector3.ONE * (0.8 + 0.4 * float(_flicker % 4) / 3.0)
	if level > 0:
		_spark_material.albedo_color = LEVEL_COLORS[level - 1]
	_flame.visible = _kart.is_boosting()
	var all_terrain := _kart.is_all_terrain()
	_flame.material_override = _all_terrain_material if all_terrain else _flame_material
	_flame.scale = Vector3.ONE * (0.85 + 0.3 * float(_flicker % 3) / 2.0) * (1.25 if all_terrain else 1.0)
	var wanted_scale := target_scale(_kart)
	scale = scale.lerp(wanted_scale, 0.35)
	if scale.is_equal_approx(wanted_scale):
		scale = wanted_scale
	position.y = -_kart.rest_height() * (1.0 - scale.y)
	_show_effects(state)
	_update_slipstream()
	_update_headlights()


func is_showing_slipstream() -> bool:
	return not _slipstream.is_empty() and _slipstream[0].visible


## Translucent air streaks streaming backward along the kart while drafting.
func _update_slipstream() -> void:
	var share := Slipstream.intensity(_kart.state.slipstream_ticks)
	if share <= 0.0:
		for streak: MeshInstance3D in _slipstream:
			streak.visible = false
		return
	_slipstream_material.albedo_color = Color(SLIPSTREAM_COLOR, lerpf(0.28, 0.72, share))
	var streak_scale := Vector3(1.0, 1.0, lerpf(0.65, 1.25, share))
	for i: int in _slipstream.size():
		var streak := _slipstream[i]
		if i >= _slipstream_limit:
			streak.visible = false
			continue
		streak.visible = true
		var phase := float((_flicker + i * 3) % SLIPSTREAM_CYCLE) / float(SLIPSTREAM_CYCLE)
		streak.position = _slipstream_bases[i] + Vector3(0.0, 0.0, (phase - 0.5) * SLIPSTREAM_TRAVEL)
		streak.scale = streak_scale


## Headlights turn on for every kart while Black Night is active in the race.
func _update_headlights() -> void:
	var night := _night_intensity()
	var bulbs_on := night > 0.0 and InvisibilityEffect.on_kart(_kart) == null
	_headlight.visible = bulbs_on and (_headlights_enabled
			or (_local_headlight and BlackNightEffect.is_affected(_kart)))
	_headlight.light_energy = HEADLIGHT_ENERGY * night
	for bulb: MeshInstance3D in _headlight_bulbs:
		bulb.visible = bulbs_on
	for bulb: MeshInstance3D in _taillight_bulbs:
		bulb.visible = bulbs_on


func _night_intensity() -> float:
	var intensity := 0.0
	var running := BlackNightEffect.on_kart(_kart)
	if running != null:
		intensity = (running.effect as BlackNightEffect).opacity(running.ticks_left)
	var parent := _kart.get_parent()
	if parent != null:
		for child: Node in parent.get_children():
			if child is Kart:
				var sibling := BlackNightEffect.on_kart(child as Kart)
				if sibling != null:
					intensity = maxf(intensity, (sibling.effect as BlackNightEffect).opacity(sibling.ticks_left))
	return intensity


## Local pose shared by the spotlight and the camera's night filter.
static func headlight_pose(kart: Kart) -> Transform3D:
	var size := kart.stats.chassis_size
	var origin := Vector3(0.0, -size.y * 0.5 + 0.55, -size.z * 0.45)
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(HEADLIGHT_PITCH)), origin)


func _lamp(size: Vector3, center: Vector3, material: ShaderMaterial) -> MeshInstance3D:
	var lamp := _block(size, center, Color.WHITE)
	lamp.material_override = material
	lamp.visible = false
	return lamp


func _lamp_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://kart/night_lamp.gdshader")
	material.render_priority = Material.RENDER_PRIORITY_MAX
	material.set_shader_parameter(&"lamp_color", color)
	return material


static func target_scale(kart: Kart) -> Vector3:
	if kart == null:
		return Vector3.ONE
	var wanted := Vector3.ONE
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING:
			wanted *= running.effect.kart_scale()
	return wanted


## The bubble of the latest effect with an aura lasting on the kart, and the
## ring of a power charging, wider as its moment nears.
func _show_effects(state: KartState) -> void:
	var aura := Color(0.0, 0.0, 0.0, 0.0)
	var charge: RunningEffect = null
	for running: RunningEffect in state.effects:
		if running.kind == RunningEffect.Kind.CHARGE:
			charge = running
		elif running.kind == RunningEffect.Kind.LASTING and running.effect.aura_color.a > 0.0:
			aura = running.effect.aura_color
	_aura.visible = aura.a > 0.0
	_aura_material.albedo_color = aura
	_charge.visible = charge != null
	var hazard := charge.power.hazard() if charge != null and charge.power != null else null
	var blast_radius := hazard.blast_radius if hazard != null and hazard.explodes() else 0.0
	_charge_zone.visible = blast_radius > 0.0
	if charge != null:
		var total := maxi(1, Simulation.ticks(charge.power.charge_time))
		var done := 1.0 - float(charge.ticks_left) / total
		var end_scale := blast_radius / _charge_outer_radius if blast_radius > 0.0 else CHARGE_SCALE.y
		var ring_scale := lerpf(CHARGE_SCALE.x, end_scale, done)
		_charge.scale = Vector3(ring_scale, minf(ring_scale, 1.5), ring_scale)
		_charge_material.albedo_color = charge.power.color.lightened(0.2 * float(_flicker % 2))
		if blast_radius > 0.0:
			_charge_zone.scale = Vector3(blast_radius, 1.0, blast_radius) / scale
			_charge_zone_material.albedo_color = Color(charge.power.color, lerpf(0.16, 0.38, done))


func _block(size: Vector3, center: Vector3, color: Color) -> MeshInstance3D:
	var block := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	block.mesh = box
	block.position = center
	block.material_override = _material(color)
	return block


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	return material
