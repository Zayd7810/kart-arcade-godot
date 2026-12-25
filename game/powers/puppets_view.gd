class_name PuppetsView
extends Node3D
## World-space puppet cross, control strings and glowing link between launcher
## and target, shared by all cameras in split screen.

const CROSS_HEIGHT: float = 1.85
const CROSS_ARM: float = 0.75
const THREAD_RADIUS: float = 0.032
const LINK_RADIUS: float = 0.05

var race_manager: RaceManager

var _drawn: Dictionary = {}
var _tube := CylinderMesh.new()
var _bar := BoxMesh.new()


func _ready() -> void:
	_tube.height = 1.0
	_tube.top_radius = 1.0
	_tube.bottom_radius = 1.0
	_tube.radial_segments = 6
	_tube.rings = 0
	_bar.size = Vector3(CROSS_ARM * 2.0, 0.07, 0.11)


func _process(_delta: float) -> void:
	if race_manager == null:
		return
	for key: Variant in _drawn.keys():
		if not is_instance_valid(key):
			(_drawn[key] as Node).queue_free()
			_drawn.erase(key)
			continue
		var kart := key as Kart
		if kart == null or not race_manager.karts.has(kart) or PuppetEffect.on_kart(kart) == null:
			(_drawn[kart] as Node).queue_free()
			_drawn.erase(kart)
	for i: int in race_manager.karts.size():
		var kart := race_manager.karts[i]
		if not is_instance_valid(kart):
			continue
		var running := PuppetEffect.on_kart(kart)
		if running == null:
			continue
		if race_manager.powers.is_invisible(i):
			if _drawn.has(kart):
				(_drawn[kart] as Node3D).hide()
			continue
		if not _drawn.has(kart):
			_drawn[kart] = _build_rig(running.power.color if running.power != null else PuppetEffect.MARK_COLOR)
		var rig := _drawn[kart] as Node3D
		rig.show()
		var target_xf := kart.get_global_transform_interpolated()
		var cross := rig.get_child(0) as Node3D
		var cross_pos := target_xf.origin + target_xf.basis.y * CROSS_HEIGHT
		var steer_tilt := target_xf.basis.z * (-kart.state.steer * 0.25)
		cross.global_transform = Transform3D(target_xf.basis.rotated(target_xf.basis.z, -kart.state.steer * 0.25), cross_pos)
		var size := kart.stats.chassis_size
		var tips: Array[Vector3] = [
			cross.global_transform * Vector3(-CROSS_ARM, 0.0, 0.0),
			cross.global_transform * Vector3(CROSS_ARM, 0.0, 0.0),
			cross.global_transform * Vector3(0.0, 0.0, -CROSS_ARM * 0.8),
			cross.global_transform * Vector3(0.0, 0.0, CROSS_ARM * 0.8),
		]
		var anchors: Array[Vector3] = [
			target_xf * Vector3(-size.x * 0.4, 0.15, 0.0),
			target_xf * Vector3(size.x * 0.4, 0.15, 0.0),
			target_xf * Vector3(0.0, 0.15, -size.z * 0.4),
			target_xf * Vector3(0.0, 0.15, size.z * 0.4),
		]
		for k: int in 4:
			var thread := rig.get_child(1 + k) as MeshInstance3D
			thread.global_transform = GrapplesView._tube_between(anchors[k], tips[k] + steer_tilt * 0.0, THREAD_RADIUS)
		var link := rig.get_child(5) as MeshInstance3D
		if running.source >= 0 and running.source < race_manager.karts.size() \
				and not race_manager.powers.is_invisible(running.source):
			var master := race_manager.karts[running.source]
			var from := master.get_global_transform_interpolated().origin + Vector3.UP * 1.15
			link.visible = from.distance_squared_to(cross_pos) > 0.01
			if link.visible:
				link.global_transform = GrapplesView._tube_between(from, cross_pos, LINK_RADIUS)
		else:
			link.visible = false


func _build_rig(color: Color) -> Node3D:
	var rig := Node3D.new()
	var bar_mat := StandardMaterial3D.new()
	bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar_mat.albedo_color = color
	var thread_mat := StandardMaterial3D.new()
	thread_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	thread_mat.albedo_color = color.lightened(0.4)
	var cross := Node3D.new()
	rig.add_child(cross)
	for angle: float in [0.0, PI * 0.5]:
		var bar := MeshInstance3D.new()
		bar.mesh = _bar
		bar.rotation.y = angle
		bar.material_override = bar_mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cross.add_child(bar)
	for k: int in 4:
		var thread := MeshInstance3D.new()
		thread.mesh = _tube
		thread.material_override = thread_mat
		thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(thread)
	var link := MeshInstance3D.new()
	link.mesh = _tube
	link.material_override = bar_mat
	link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(link)
	add_child(rig)
	return rig
