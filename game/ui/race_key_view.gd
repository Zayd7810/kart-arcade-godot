class_name RaceKeyView
extends Node3D
## Shared 3D signs. The parked key is culled separately by each split camera.

const KEY_COLOR := Color(1.0, 0.74, 0.22)
const OPEN_COLOR := Color(0.35, 1.0, 0.82)
const CLOSED_COLOR := Color(0.95, 0.29, 0.24)
const FRAME_COLOR := Color(0.22, 0.25, 0.29)

var race_manager: RaceManager
var _key: Node3D
var _carried: Node3D
var _gate: Node3D
var _bars: Node3D
var _countdown: Label3D
var _width: float
var _light_material: StandardMaterial3D
var _trail: MeshInstance3D


func _process(_delta: float) -> void:
	var state := race_manager.race_key
	visible = state.enabled
	if not visible:
		return
	if _gate == null or not is_equal_approx(_width, state.gate_width):
		_build(state.gate_width)
	_gate.global_transform = state.gate_frame
	var open := state.is_open(race_manager.tick)
	_bars.visible = not open
	_countdown.visible = open
	_countdown.text = "OUVERT" if state.approaching else "%d s" % state.seconds_left(race_manager.tick)
	_light_material.albedo_color = OPEN_COLOR if open else CLOSED_COLOR
	_light_material.emission = _light_material.albedo_color
	var spin := race_manager.tick * Simulation.DT * 2.5
	_key.visible = state.is_available()
	_key.global_position = state.position + Vector3.UP * 0.12 * sin(spin)
	_key.rotation.y = spin
	_key.scale = Vector3.ONE * state.arrival_scale(race_manager.tick)
	_carried.visible = state.carrier >= 0
	if _carried.visible:
		_carried.global_position = race_manager.karts[state.carrier].global_position + Vector3.UP * 2.35
		_carried.rotation.y = spin
	var specification := race_manager.track.definition.portal
	var frame := race_manager.track.path.frame_at(specification.key_distance)
	var grass := frame.origin + frame.basis.x * specification.key_offset
	_trail.visible = specification.detour_mark_length > 0.0
	if _trail.visible:
		_trail.scale.z = specification.detour_mark_length
		_trail.global_position = grass - Vector3.UP * 0.013
		_trail.rotation = frame.basis.get_euler()


func _build(width: float) -> void:
	_width = width
	if _gate != null:
		_gate.free()
		_key.free()
		_carried.free()
		_trail.free()
	_key = _make_key(false)
	_carried = _make_key(true)
	_carried.scale = Vector3.ONE * 1.6
	_trail = _box(self, Vector3(3.2, 0.005, 1.0), Vector3.ZERO,
			_material(Color(0.28, 0.36, 0.24), false, false))
	_trail.visibility_range_end = 48.0
	_gate = Node3D.new()
	add_child(_gate)
	var frame := _material(FRAME_COLOR, false, false)
	var closed := _material(CLOSED_COLOR, true, false)
	_light_material = _material(CLOSED_COLOR, true, false)
	var height := RaceKey.WALL_HEIGHT
	for side: float in [-1.0, 1.0]:
		_box(_gate, Vector3(0.45, height + 0.4, 0.65),
				Vector3(side * (width + 0.45) * 0.5, (height + 0.4) * 0.5, 0.0), frame)
	_box(_gate, Vector3(width, 0.25, 0.55), Vector3(0.0, height + 0.25, 0.0), _light_material)
	_bars = Node3D.new()
	_gate.add_child(_bars)
	_box(_bars, Vector3(width, height, 0.65), Vector3(0.0, height * 0.5, 0.0), frame)
	for i: int in maxi(2, roundi(width)):
		_box(_bars, Vector3(0.22, height - 0.3, 0.69),
				Vector3(-width * 0.5 + 0.5 + i, height * 0.5, 0.0), closed)
	_countdown = Label3D.new()
	_countdown.position.y = height + 1.0
	_countdown.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_countdown.modulate = OPEN_COLOR
	_countdown.font_size = 100
	_countdown.pixel_size = 0.017
	_countdown.outline_size = 16
	_gate.add_child(_countdown)


func _make_key(carried: bool) -> Node3D:
	var key := Node3D.new()
	add_child(key)
	var gold := _material(KEY_COLOR, true, carried)
	var loop := TorusMesh.new()
	loop.inner_radius = 0.19
	loop.outer_radius = 0.33
	loop.rings = 16
	loop.ring_segments = 8
	var ring := MeshInstance3D.new()
	ring.mesh = loop
	ring.material_override = gold
	ring.rotation.x = PI * 0.5
	ring.position.y = 0.37
	key.add_child(ring)
	_box(key, Vector3(0.18, 0.8, 0.14), Vector3(0.0, -0.22, 0.0), gold)
	_box(key, Vector3(0.37, 0.16, 0.14), Vector3(0.1, -0.54, 0.0), gold)
	_box(key, Vector3(0.27, 0.13, 0.14), Vector3(0.05, -0.3, 0.0), gold)
	for part: Node in key.get_children():
		var mesh := part as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = 0.0 if carried else 24.0
	return key


static func _box(parent: Node3D, size: Vector3, where: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	instance.mesh = box
	instance.material_override = material
	instance.position = where
	parent.add_child(instance)
	return instance


static func _material(color: Color, emissive: bool, through_walls: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = emissive
	material.emission = color
	material.no_depth_test = through_walls
	if through_walls:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.render_priority = 2
	return material
