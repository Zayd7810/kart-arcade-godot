extends GutTest
## Guards the engine settings the design relies on (docs §2 and §4).


func test_engine_is_the_frozen_version() -> void:
	var version := Engine.get_version_info()
	assert_eq(version["major"], 4)
	assert_eq(version["minor"], 7)


func test_simulation_ticks_at_60_hz() -> void:
	assert_eq(Engine.physics_ticks_per_second, 60)
	assert_eq(Simulation.TICK_RATE, Engine.physics_ticks_per_second,
			"the simulation clock matches the engine's physics ticks")


func test_collision_layers_are_named_like_the_code_uses_them() -> void:
	assert_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_1"), "monde")
	assert_eq(PhysicsLayers.WORLD, 1 << 0)
	assert_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_2"), "karts")
	assert_eq(PhysicsLayers.KART, 1 << 1)


func test_renderers_are_forward_plus_on_pc_and_mobile_on_phone() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "forward_plus")
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"), "mobile")


## docs/decision-moteur-physique.md. "DEFAULT" would mean GodotPhysics3D here.
func test_physics_engine_is_set_to_jolt() -> void:
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")


## The setting alone proves nothing: a misspelled engine name silently falls
## back to GodotPhysics3D. Jolt is recognised by a documented behaviour: a ray
## hitting a ConcavePolygonShape3D reports face_index -1 while
## physics/jolt_physics_3d/queries/enable_ray_cast_face_index is off, where
## GodotPhysics3D reports the real index.
func test_active_physics_server_is_jolt() -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(PackedVector3Array([
		Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, -1.0), Vector3(-1.0, 0.0, 1.0),
	]))
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.add_child(collision)
	add_child_autofree(body)
	await wait_physics_frames(2)

	var space := body.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(-0.5, 1.0, -0.5), Vector3(-0.5, -1.0, -0.5)))
	assert_false(hit.is_empty(), "the probe ray must hit the triangle")
	assert_eq(hit.get("face_index", -99), -1, "face_index -1 means Jolt is the active engine")
