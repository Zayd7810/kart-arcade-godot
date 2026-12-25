class_name GhostKartView
extends Node3D
## Visual-only half-transparent ghost kart for Time Trial. Has no physics
## body, no collision shape, and is not part of RaceManager.karts or progress.

const GHOST_ALPHA: float = 0.45

var recording: GhostRecording
var race_manager: RaceManager
var ghost_enabled: bool = true:
	set(value):
		ghost_enabled = value
		_update_visibility()

var _body: Node3D
var _steering: Array[Node3D] = []
var _spinning: Array[Node3D] = []
var _flame: MeshInstance3D
var _wheel_turn: float = 0.0
var _wheel_radius: float = KartVisual.WHEEL_RADIUS
var _swing: float = 0.0
var _has_active_pose: bool = false
var _connected_manager: RaceManager


func _ready() -> void:
	_build_meshes()
	_connect_manager()
	update_pose()


func _exit_tree() -> void:
	_disconnect_manager()


func _connect_manager() -> void:
	if _connected_manager == race_manager:
		return
	_disconnect_manager()
	_connected_manager = race_manager
	if _connected_manager != null and not _connected_manager.tick_processed.is_connected(_on_tick_processed):
		_connected_manager.tick_processed.connect(_on_tick_processed)


func _disconnect_manager() -> void:
	if _connected_manager != null and is_instance_valid(_connected_manager) \
			and _connected_manager.tick_processed.is_connected(_on_tick_processed):
		_connected_manager.tick_processed.disconnect(_on_tick_processed)
	_connected_manager = null


func _on_tick_processed(_tick: int) -> void:
	update_pose()


func _build_meshes() -> void:
	var stats := _resolve_stats()
	var size := stats.chassis_size
	var bottom := -size.y * 0.5
	var body_scale := stats.visual_body_scale
	var wheel_scale := stats.visual_wheel_scale
	var wing_scale := stats.visual_wing_scale
	var base_color := recording.body_color if recording != null else Color(0.85, 0.22, 0.2)
	var ghost_color := base_color.lerp(Color(0.75, 0.9, 1.0), 0.35)
	var trim_color := stats.visual_trim_color.lerp(Color(0.75, 0.9, 1.0), 0.35)
	var body_size := Vector3((size.x - 0.2) * body_scale.x, 0.3 * body_scale.y, (size.z - 0.1) * body_scale.z)
	var body_bottom := bottom + 0.05
	var body_top := body_bottom + body_size.y
	var cowl_height := 0.35 * body_scale.y
	var cowl_z := 0.25 * body_scale.z

	_body = Node3D.new()
	add_child(_body)
	_body.add_child(_block(body_size, Vector3(0.0, body_bottom + body_size.y * 0.5, 0.0), ghost_color))
	_body.add_child(_block(Vector3(0.7 * body_scale.x, cowl_height, 0.6 * body_scale.z),
			Vector3(0.0, body_top - 0.025 + cowl_height * 0.5, cowl_z), ghost_color.darkened(0.25)))
	var helmet := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	helmet.mesh = sphere
	helmet.material_override = _ghost_material(Color(0.9, 0.95, 1.0))
	helmet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	helmet.position = Vector3(0.0, body_top + cowl_height + 0.2, cowl_z)
	_body.add_child(helmet)
	_body.add_child(_block(Vector3((size.x - 0.1) * body_scale.x * wing_scale.x, 0.08 * wing_scale.y,
			0.25 * wing_scale.z), Vector3(0.0, body_top + 0.07 * wing_scale.y, body_size.z * 0.5), trim_color))
	_body.add_child(_block(Vector3(body_size.x * 0.65, 0.06, 0.1),
			Vector3(0.0, body_bottom + 0.06, -body_size.z * 0.5 - 0.02), trim_color))

	_wheel_radius = KartVisual.WHEEL_RADIUS * wheel_scale.x
	var wheel_width := KartVisual.WHEEL_WIDTH * wheel_scale.y
	var wheel_x := maxf(size.x * 0.5, body_size.x * 0.5) + wheel_width * 0.5 - 0.13
	var wheel_y := bottom + (_wheel_radius - KartVisual.WHEEL_RADIUS)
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
		wheel.material_override = _ghost_material(Color(0.25, 0.3, 0.36))
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin.add_child(wheel)
		spin.add_child(_block(Vector3(wheel_width + 0.02, 0.12 * wheel_scale.x, 0.12 * wheel_scale.x),
				Vector3.ZERO, Color(0.65, 0.72, 0.78)))
		_spinning.append(spin)
		if corner.z < 0.0:
			_steering.append(steer)

	_flame = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.22
	cone.height = 0.9
	_flame.mesh = cone
	_flame.rotation.x = PI * 0.5
	_flame.position = Vector3(0.0, bottom + 0.3, maxf(size.z * 0.5, body_size.z * 0.5 + 0.05) + 0.45)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.albedo_color = Color(0.45, 0.85, 1.0, GHOST_ALPHA)
	_flame.material_override = flame_mat
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.visible = false
	add_child(_flame)


func _resolve_stats() -> KartStats:
	if recording != null and not recording.kart_stats_path.is_empty() \
			and ResourceLoader.exists(recording.kart_stats_path):
		var loaded := load(recording.kart_stats_path) as KartStats
		if loaded != null:
			return loaded
	return Kart.DEFAULT_STATS


func update_pose() -> void:
	_connect_manager()
	var tick_pos := _current_tick_pos()
	var pose := recording.sample(tick_pos) if (recording != null and not is_nan(tick_pos)) else null
	if pose == null:
		_has_active_pose = false
		_update_visibility()
		return
	var was_active := _has_active_pose
	_has_active_pose = true
	_update_visibility()
	global_transform = Transform3D(Basis(pose.orientation), pose.position)
	for wheel: Node3D in _steering:
		wheel.rotation.y = -pose.steer * KartVisual.MAX_WHEEL_TURN
	_wheel_turn = fmod(_wheel_turn + pose.forward_speed * Simulation.DT / _wheel_radius, TAU)
	for wheel: Node3D in _spinning:
		wheel.rotation.x = -_wheel_turn
	_swing = lerpf(_swing, -pose.drift_direction * KartVisual.DRIFT_SWING, 0.2)
	if _body != null:
		_body.rotation.y = _swing
	if _flame != null:
		_flame.visible = pose.boosting
	if not was_active or tick_pos == 0.0:
		reset_physics_interpolation()


func _current_tick_pos() -> float:
	if race_manager == null or race_manager.phase == RaceManager.Phase.FREE:
		return NAN
	if race_manager.phase == RaceManager.Phase.COUNTDOWN:
		return 0.0
	return float(race_manager.tick - race_manager.go_tick)


func _update_visibility() -> void:
	visible = _has_active_pose and ghost_enabled


func _block(size: Vector3, center: Vector3, color: Color) -> MeshInstance3D:
	var block := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	block.mesh = box
	block.position = center
	block.material_override = _ghost_material(color)
	block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return block


func _ghost_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, GHOST_ALPHA)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.8
	return material
