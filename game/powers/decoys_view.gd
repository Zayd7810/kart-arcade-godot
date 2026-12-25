class_name DecoysView
extends Node3D
## One world model per copy, visible to every race camera.

var race_manager: RaceManager
var _models: Dictionary[RacePowers.Decoy, Node3D] = {}


func _physics_process(_delta: float) -> void:
	var copies := race_manager.powers.decoys
	for decoy: RacePowers.Decoy in _models.keys():
		if not copies.has(decoy):
			_models[decoy].queue_free()
			_models.erase(decoy)
	for decoy: RacePowers.Decoy in copies:
		if decoy is RacePowers.Clone:
			continue
		if not _models.has(decoy):
			var model := _make_model(decoy)
			add_child(model)
			model.global_transform = decoy.frame
			model.reset_physics_interpolation()
			_models[decoy] = model
		_models[decoy].global_transform = decoy.frame


func _make_model(decoy: RacePowers.Decoy) -> Node3D:
	var model := Node3D.new()
	# The body and wheel rigs are the plain Node3D children of KartVisual.
	# Sparks, flames and power effects are separate mesh children.
	for child: Node in race_manager.karts[decoy.owner].get_children():
		if child is KartVisual:
			for rig: Node in child.get_children():
				if rig.get_class() == "Node3D":
					model.add_child(_copy_meshes(rig as Node3D))
			break
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.30, 0.95, 1.0)
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 0.45
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.10, 0.11, decoy.size.z * 0.73)
	for side: float in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		strip.mesh = mesh
		strip.material_override = material
		strip.position = Vector3(side * (decoy.size.x * 0.5 - 0.16), -decoy.size.y * 0.5 + 0.37, 0.0)
		model.add_child(strip)
	return model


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
