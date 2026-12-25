class_name ClonesView
extends Node3D
## Renders each active Clone on the track with the launcher's kart mesh,
## subtle close-up holographic telltale marks, held-item indicator and boost flame.

var race_manager: RaceManager
var _models: Dictionary[RacePowers.Clone, Dictionary] = {}


func _physics_process(_delta: float) -> void:
	if race_manager == null:
		return
	var active := race_manager.powers.clones
	for clone: RacePowers.Clone in _models.keys():
		if not active.has(clone):
			(_models[clone]["root"] as Node3D).queue_free()
			_models.erase(clone)
	for clone: RacePowers.Clone in active:
		if not _models.has(clone):
			var entry := _make_model(clone)
			var root: Node3D = entry["root"]
			add_child(root)
			root.global_transform = clone.frame
			root.reset_physics_interpolation()
			_models[clone] = entry
		var entry := _models[clone]
		var root: Node3D = entry["root"]
		root.global_transform = clone.frame
		var orb: MeshInstance3D = entry["orb"]
		orb.visible = clone.held_item != null
		if clone.held_item != null:
			var orb_mat: StandardMaterial3D = entry["orb_mat"]
			orb_mat.albedo_color = clone.held_item.color
			orb_mat.emission = clone.held_item.color
		var flame: MeshInstance3D = entry["flame"]
		flame.visible = clone.boost_ticks > 0


func _make_model(clone: RacePowers.Clone) -> Dictionary:
	var root := Node3D.new()
	for child: Node in race_manager.karts[clone.owner].get_children():
		if child is KartVisual:
			for rig: Node in child.get_children():
				if rig.get_class() == "Node3D":
					root.add_child(_copy_meshes(rig as Node3D))
			break

	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.25, 0.92, 1.0, 0.85)
	visor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(0.25, 0.92, 1.0)
	visor_mat.emission_energy_multiplier = 0.7

	var visor := MeshInstance3D.new()
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.32, 0.06, 0.12)
	visor.mesh = visor_mesh
	visor.material_override = visor_mat
	visor.position = Vector3(0.0, -clone.size.y * 0.5 + 0.92, 0.05)
	root.add_child(visor)

	var strip_mat := StandardMaterial3D.new()
	strip_mat.albedo_color = Color(0.25, 0.92, 1.0, 0.65)
	strip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	strip_mat.emission_enabled = true
	strip_mat.emission = Color(0.25, 0.92, 1.0)
	strip_mat.emission_energy_multiplier = 0.35
	var strip_mesh := BoxMesh.new()
	strip_mesh.size = Vector3(0.045, 0.05, clone.size.z * 0.56)
	for side: float in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		strip.mesh = strip_mesh
		strip.material_override = strip_mat
		strip.position = Vector3(side * (clone.size.x * 0.5 - 0.14), -clone.size.y * 0.5 + 0.36, 0.0)
		root.add_child(strip)

	var orb_mat := StandardMaterial3D.new()
	orb_mat.emission_enabled = true
	orb_mat.emission_energy_multiplier = 0.85
	var orb := MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.15
	orb_mesh.height = 0.3
	orb.mesh = orb_mesh
	orb.material_override = orb_mat
	orb.position = Vector3(0.0, -clone.size.y * 0.5 + 0.72, clone.size.z * 0.45)
	orb.visible = false
	root.add_child(orb)

	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(0.3, 0.95, 1.0, 0.9)
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(0.3, 0.95, 1.0)
	flame_mat.emission_energy_multiplier = 1.2
	var flame := MeshInstance3D.new()
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.16
	flame_mesh.height = 0.55
	flame.mesh = flame_mesh
	flame.rotation.x = PI * 0.5
	flame.material_override = flame_mat
	flame.position = Vector3(0.0, -clone.size.y * 0.5 + 0.22, clone.size.z * 0.58)
	flame.visible = false
	root.add_child(flame)

	return {
		"root": root,
		"orb": orb,
		"orb_mat": orb_mat,
		"flame": flame,
	}


func _copy_meshes(original: Node3D) -> Node3D:
	var copy: Node3D
	if original is MeshInstance3D:
		var mesh := MeshInstance3D.new()
		mesh.mesh = original.mesh
		mesh.material_override = original.material_override
		copy = mesh
	else:
		copy = Node3D.new()
	copy.transform = original.transform
	for child: Node in original.get_children():
		if child is Node3D:
			copy.add_child(_copy_meshes(child))
	return copy
