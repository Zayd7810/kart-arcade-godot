class_name GrapplesView
extends Node3D
## The head and the cable are shared by all the cameras.

var race_manager: RaceManager
var _drawn: Dictionary[GrappleEffect.Hook, Node3D] = {}
var _tube := CylinderMesh.new()


func _ready() -> void:
	_tube.height = 1.0
	_tube.top_radius = 1.0
	_tube.bottom_radius = 1.0
	_tube.radial_segments = 8
	_tube.rings = 0


func _process(_delta: float) -> void:
	var hooks := race_manager.powers.hooks
	for hook: GrappleEffect.Hook in _drawn.keys():
		if not hooks.has(hook):
			_drawn[hook].queue_free()
			_drawn.erase(hook)
	for hook: GrappleEffect.Hook in hooks:
		if not _drawn.has(hook):
			_drawn[hook] = _add_hook(hook.power.color)
		var visual := _drawn[hook]
		var from := GrappleEffect.muzzle(race_manager.karts[hook.owner])
		var to := hook.position
		if hook.attached:
			var kart := race_manager.karts[hook.target]
			to = kart.state.transform * Vector3(0.0, 0.0, kart.stats.chassis_size.z * 0.5)
		var cable := visual.get_child(0) as MeshInstance3D
		var head := visual.get_child(1) as Node3D
		var direction := to - from
		cable.visible = direction.length_squared() > 0.0001 and not race_manager.powers.is_invisible(hook.owner)
		if cable.visible:
			cable.global_transform = _tube_between(from, to, 0.045)
		var forward := direction.normalized() if hook.attached and cable.visible else hook.direction
		var up := Vector3.UP if absf(forward.y) < 0.9 else Vector3.RIGHT
		head.global_transform = Transform3D(Basis.looking_at(forward, up), to)


func _add_hook(color: Color) -> Node3D:
	var visual := Node3D.new()
	var cable_material := StandardMaterial3D.new()
	cable_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cable_material.albedo_color = color.darkened(0.34)
	_add_tube(visual, cable_material)
	var head := Node3D.new()
	visual.add_child(head)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = color
	metal.metallic = 0.55
	metal.emission_enabled = true
	metal.emission = color * 0.30
	var points := PackedVector3Array([
		Vector3(0.0, 0.0, 0.29), Vector3(0.0, 0.0, -0.20),
		Vector3(0.22, 0.0, -0.29), Vector3(0.36, 0.0, -0.16), Vector3(0.33, 0.0, 0.01),
	])
	for i: int in points.size() - 1:
		var segment := _add_tube(head, metal)
		segment.transform = _tube_between(points[i], points[i + 1], 0.065)
	add_child(visual)
	return visual


func _add_tube(parent: Node3D, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _tube
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	return mesh


static func _tube_between(from: Vector3, to: Vector3, radius: float) -> Transform3D:
	var axis := to - from
	var up := axis.normalized()
	var right := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(right * radius, axis, right.cross(up) * radius), (from + to) * 0.5)
