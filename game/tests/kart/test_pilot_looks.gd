extends GutTest
## Pilots and matching karts of the first world (30/11): Capitaine Tonneau
## (Semeur) and Mèche (Artificier), plain shapes, about 3.5 heads, a big
## pilot in a small kart, no face. Cosmetic only: KartVisual reads the
## slot's character, the race never reads the look.

const Lab := preload("res://tests/support/driving_lab.gd")
const SEMEUR := preload("res://abilities/personnages/semeur.tres")
const ARTIFICIER := preload("res://abilities/personnages/artificier.tres")
const REMBOBINEUR := preload("res://abilities/personnages/rembobineur.tres")
const FONCEUR := preload("res://abilities/personnages/fonceur.tres")
const NOCTAMBULE := preload("res://abilities/personnages/noctambule.tres")

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)


func _visual(character: CharacterDef) -> KartVisual:
	var kart := Lab.spawn(_world, Vector3.ZERO, 0.0)
	var slot := PlayerSlot.new(0, PlayerSlot.Kind.BOT, InputSource.new())
	slot.character = character
	var visual := KartVisual.new()
	visual.slot = slot
	kart.add_child(visual)
	return visual


## Height of the highest point of every mesh under `node`, in `visual` space.
func _top(node: Node3D, visual: Node3D) -> float:
	var top := -INF
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var box := visual.global_transform.affine_inverse() * mesh.global_transform * mesh.mesh.get_aabb()
		top = maxf(top, box.end.y)
	return top


func test_characters_name_their_looks() -> void:
	assert_eq(SEMEUR.look, &"tonneau")
	assert_eq(ARTIFICIER.look, &"meche")
	assert_eq(REMBOBINEUR.look, &"rouage")
	assert_eq(NOCTAMBULE.look, &"comte")
	assert_eq(FONCEUR.look, &"", "characters without a pilot yet keep the plain kart")
	for look: StringName in PilotLooks.LOOKS:
		assert_true(PilotLooks.has(look))
	assert_false(PilotLooks.has(&"inconnu"))


func test_look_dresses_the_kart_and_hides_the_plain_one() -> void:
	for character: CharacterDef in [SEMEUR, ARTIFICIER, REMBOBINEUR]:
		var visual := _visual(character)
		assert_eq(visual.look_name(), character.look)
		var look := visual.find_child("Look", true, false) as Node3D
		assert_not_null(look, character.display_name)
		assert_not_null(look.get_node_or_null("Pilote"))
		assert_not_null(look.get_node_or_null("Habillage"))
		var plain := visual.get("_plain") as Array
		for part: Node3D in plain:
			assert_false(part.visible, "plain hull, cowl and helmet hidden")
		assert_eq(look.find_children("*", "CollisionObject3D", true, false).size(), 0, "no collision")
		for mesh: Node in look.find_children("*", "GeometryInstance3D", true, false):
			assert_eq((mesh as GeometryInstance3D).layers, 1 << (KartVisual.KART_LAYER - 1), "kart layer")


func test_big_pilot_in_a_small_kart() -> void:
	for character: CharacterDef in [SEMEUR, ARTIFICIER, REMBOBINEUR]:
		var visual := _visual(character)
		var look := visual.find_child("Look", true, false) as Node3D
		var pilot := look.get_node("Pilote") as Node3D
		var kart := visual.get_parent() as Kart
		var bottom: float = -kart.stats.chassis_size.y * 0.5 - KartVisual.WHEEL_RADIUS
		var total: float = _top(look, visual) - bottom
		var seat := pilot.position.y
		# The pilot stands above the seat for half the total height or more,
		# the tricorne included (decision of 30/11: a big pilot, a small kart).
		assert_between((_top(pilot, visual) - seat) / total, 0.45, 0.8, character.display_name)


func test_look_follows_the_character_and_back() -> void:
	var visual := _visual(null)
	assert_eq(visual.look_name(), &"")
	assert_null(visual.find_child("Look", true, false))
	visual.slot.character = SEMEUR
	visual._physics_process(Simulation.DT)
	assert_eq(visual.look_name(), &"tonneau", "a bot dealt its character after the visual was built")
	visual.slot.character = ARTIFICIER
	visual._physics_process(Simulation.DT)
	assert_eq(visual.look_name(), &"meche")
	visual.slot.character = REMBOBINEUR
	visual._physics_process(Simulation.DT)
	assert_eq(visual.look_name(), &"rouage")
	assert_eq(visual.find_children("Look", "", true, false).size(), 1, "one look at a time")
	visual.slot.character = FONCEUR
	visual._physics_process(Simulation.DT)
	assert_eq(visual.look_name(), &"")
	for part: Node3D in visual.get("_plain") as Array:
		assert_true(part.visible, "plain kart back")


func test_pilot_leans_into_turns_and_the_fuse_sparkles() -> void:
	var visual := _visual(ARTIFICIER)
	var kart := visual.get_parent() as Kart
	var pilot := visual.find_child("Pilote", true, false) as Node3D
	kart.state.steer = 1.0
	for i: int in 20:
		visual._physics_process(Simulation.DT)
	assert_lt(pilot.rotation.z, -0.1, "leans right into a right turn")
	var spark := pilot.get_node("Casque/Etincelle") as Node3D
	var sizes: Dictionary[float, bool] = {}
	for i: int in 3:
		visual._physics_process(Simulation.DT)
		sizes[snappedf(spark.scale.x, 0.01)] = true
	assert_gt(sizes.size(), 1, "the fuse flickers")


func test_no_face_shapes_on_the_heads() -> void:
	# The rule of 30/11: no eyes, no mouth. Mèche's head is one round helmet,
	# plus visor, fuse cap, fuse and spark; nothing else on the front of it.
	var meche := PilotLooks.build(&"meche", Vector3(1.0, 0.3, 1.7), -0.2, 0.25, Color.RED)
	var helmet := meche.get_node("Pilote/Casque")
	assert_eq(helmet.get_child_count(), 5, "shell, visor, fuse cap, fuse, spark")
	meche.free()
	var rouage := PilotLooks.build(&"rouage", Vector3(1.0, 0.3, 1.7), -0.2, 0.25, Color.RED)
	var dial := rouage.get_node("Pilote/Cadran")
	assert_eq(dial.get_child_count(), 6, "dial, casing, brim, crown, band, hat gear (no eyes or mouth)")
	rouage.free()


func test_tonneau_is_the_model_made_by_trellis() -> void:
	var tonneau := PilotLooks.build(&"tonneau", Vector3(1.0, 0.3, 1.7), -0.2, 0.25, Color.RED)
	var model := tonneau.get_node("Pilote/ModeleIA") as Node3D
	assert_not_null(model, "the pilot is the model, not shapes made by code")
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	assert_gt(meshes.size(), 0)
	var triangles := 0
	for node: Node in meshes:
		var mesh := (node as MeshInstance3D).mesh
		triangles += (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		for i: int in mesh.get_surface_count():
			var material := mesh.surface_get_material(i) as BaseMaterial3D
			assert_not_null(material, "textured material")
			assert_almost_eq(material.metallic, 0.0, 0.01, "not metallic: black without reflections in the cartoon style")
			assert_not_null(material.albedo_texture, "painted by the model's texture")
	assert_between(triangles, 1000, 6000, "light enough for 8 karts on the phone")
	assert_eq(model.find_children("*", "CollisionObject3D", true, false).size(), 0, "no collision")
	tonneau.free()


func test_pilot_model_file_stays_light() -> void:
	var file := FileAccess.open("res://kart/pilots/tonneau-trellis.glb", FileAccess.READ)
	assert_not_null(file)
	assert_lt(file.get_length(), 1_000_000, "under 1 MB")


func test_comte_is_a_model_turned_to_show_his_back() -> void:
	var comte := PilotLooks.build(&"comte", Vector3(1.0, 0.3, 1.7), -0.2, 0.25, Color.RED)
	var model := comte.get_node("Pilote/ModeleIA") as Node3D
	assert_not_null(model, "the pilot is the model")
	assert_almost_eq(absf(model.rotation.y), PI, 0.01, "the visor looks away from the chase camera")
	var triangles := 0
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		triangles += (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var material := mesh.surface_get_material(0) as BaseMaterial3D
		assert_almost_eq(material.metallic, 0.0, 0.01, "not metallic")
		assert_not_null(material.albedo_texture)
	assert_between(triangles, 1000, 6000, "light enough for 8 karts on the phone")
	assert_not_null(comte.get_node_or_null("Habillage"))
	assert_eq(comte.find_children("*", "CollisionObject3D", true, false).size(), 0, "no collision")
	comte.free()


func test_comte_model_file_stays_light() -> void:
	var file := FileAccess.open("res://kart/pilots/comte-trellis.glb", FileAccess.READ)
	assert_not_null(file)
	assert_lt(file.get_length(), 1_000_000, "under 1 MB")
