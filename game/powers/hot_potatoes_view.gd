class_name HotPotatoesView
extends Node3D
## A world-space marker shared by the cameras. The timer faces each camera
## and shrinks with distance so clustered carriers are easier to tell apart.

class Marker extends Node3D:
	var timer: Label3D
	var spark: MeshInstance3D


const SPARK_SIZE: float = 0.20

var race_manager: RaceManager
var _markers: Dictionary[int, Marker] = {}


func _process(_delta: float) -> void:
	for index: int in _markers.keys():
		if index >= race_manager.karts.size():
			_remove_marker(index)
	for index: int in race_manager.karts.size():
		var kart := race_manager.karts[index]
		var running := HotPotatoEffect.on_kart(kart)
		if running == null:
			_remove_marker(index)
			continue
		if not _markers.has(index):
			_markers[index] = _add_marker()
		var marker := _markers[index]
		marker.visible = InvisibilityEffect.on_kart(kart) == null
		marker.global_position = kart.get_global_transform_interpolated().origin + Vector3.UP * 1.05
		var tenths := ceilf(running.ticks_left * Simulation.DT * 10.0 - 0.00001)
		marker.timer.text = "%.1f" % (tenths / 10.0)
		marker.timer.modulate = Color(1.0, 0.90, 0.69) if running.ticks_left > 60 else Color(1.0, 0.53, 0.25)
		marker.spark.scale = Vector3.ONE * SPARK_SIZE * (0.8 + 0.25 * sin(running.ticks_left * 0.5))


func _remove_marker(index: int) -> void:
	if _markers.has(index):
		_markers[index].queue_free()
		_markers.erase(index)


func _add_marker() -> Marker:
	var marker := Marker.new()
	marker.name = "Patate"
	add_child(marker)
	var skin := Color(0.72, 0.40, 0.16)
	var body := _ball(marker, skin, Vector3.ZERO, Vector3(0.77, 0.47, 0.53))
	body.rotation_degrees.z = -14.0
	var eye := Color(0.29, 0.14, 0.06)
	_ball(marker, eye, Vector3(-0.20, 0.08, 0.21), Vector3(0.12, 0.10, 0.07))
	_ball(marker, eye, Vector3(0.14, -0.04, 0.24), Vector3(0.09, 0.08, 0.07))
	_ball(marker, Color(0.33, 0.22, 0.15), Vector3(0.22, 0.24, 0.0), Vector3(0.08, 0.30, 0.08))
	marker.spark = _ball(marker, Color(1.0, 0.40, 0.08), Vector3(0.22, 0.40, 0.0), Vector3.ONE * SPARK_SIZE)
	var hot := marker.spark.material_override as StandardMaterial3D
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.timer = Label3D.new()
	marker.timer.name = "Compte à rebours"
	marker.timer.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.timer.font_size = 54
	marker.timer.outline_size = 10
	marker.timer.pixel_size = 0.012
	marker.timer.position.y = 0.73
	marker.add_child(marker.timer)
	return marker


func _ball(parent: Node3D, color: Color, where: Vector3, size: Vector3) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radial_segments = 12
	shape.rings = 6
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color * 0.23
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.material_override = material
	mesh.position = where
	mesh.scale = size
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	return mesh
