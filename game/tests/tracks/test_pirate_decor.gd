extends GutTest
## Pirate island scenery (first world, 30/11) dressing the grey circuit:
## ground colours from the circuit's data, beach, sea and volcano beyond the
## outer wall. Display only: no collision, nothing on the road; races stay
## bit-identical (test_cartoon_style.gd, scripts\empreinte-courses.cmd).

const GRIS := preload("res://tracks/circuit_gris.tres")
const ANGLES := preload("res://tracks/circuit_angles.tres")


func _track(definition: TrackDef) -> Track:
	var track := Track.new()
	track.definition = definition
	add_child_autofree(track)
	return track


## Colour of the light square of a ground body's checker.
func _ground_colour(track: Track, body_name: String) -> Color:
	var body := track.get_node(body_name)
	var visual := body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var material := visual.material_override as StandardMaterial3D
	return (material.albedo_texture as ImageTexture).get_image().get_pixel(48, 0)


func test_grey_circuit_is_the_pirate_island() -> void:
	assert_eq(GRIS.world, &"pirates")
	assert_eq(GRIS.road_colors.size(), 2)
	assert_eq(GRIS.grass_colors.size(), 2)
	assert_eq(GRIS.offroad_colors.size(), 2)
	assert_gt(GRIS.wall_color.a, 0.0)
	assert_eq(ANGLES.world, &"", "other circuits keep the trial scenery")


func test_ground_and_wall_colours_come_from_the_circuit() -> void:
	var track := _track(GRIS)
	var road := _ground_colour(track, "Route")
	assert_almost_eq(road.r, GRIS.road_colors[0].r, 0.01, "road")
	assert_almost_eq(road.b, GRIS.road_colors[0].b, 0.01)
	var grass := _ground_colour(track, "Sol")
	assert_almost_eq(grass.g, GRIS.grass_colors[0].g, 0.01, "grass")
	var walls := track.get_node("Murs").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	assert_eq((walls.material_override as StandardMaterial3D).albedo_color, GRIS.wall_color)
	# Without colours of its own, a circuit keeps the prototype ones.
	var plain := _track(ANGLES)
	assert_almost_eq(_ground_colour(plain, "Route").r, Track.ROAD_COLORS[0].r, 0.01)


func test_offroad_sand_stands_apart_from_the_sand_road() -> void:
	var road := GRIS.road_colors[0]
	var sand := GRIS.offroad_colors[0]
	var gap := absf(road.v - sand.v) + absf(road.s - sand.s)
	assert_gt(gap, 0.12, "soft sand reads differently from the packed sand road")


func test_beach_sea_and_volcano_without_collision() -> void:
	var track := _track(GRIS)
	var decor := PirateDecor.build(track)
	track.add_child(decor)
	assert_eq(decor.find_children("*", "CollisionObject3D", true, false).size(), 0, "no collision")
	for part: String in ["Plage", "Mer", "Large", "Volcan"]:
		assert_not_null(decor.get_node_or_null(part), part)
	var beach := (decor.get_node("Plage") as MeshInstance3D).mesh
	assert_gt(beach.get_surface_count(), 0, "a beach was laid somewhere")
	# Every corner of the beach and sea stands off every road and its walls.
	var reach := absf(track.wall_offsets().y)
	for part: String in ["Plage", "Mer"]:
		var vertices: PackedVector3Array = (decor.get_node(part) as MeshInstance3D).mesh \
				.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_gt(vertices.size(), 60, part + " has strips")
		var near := 0
		for vertex: Vector3 in vertices:
			if not CartoonDecor._clear_of_roads(track, vertex, reach - CartoonDecor.CLEARANCE + PirateDecor.WALL_GAP - 0.01):
				near += 1
		assert_eq(near, 0, part + " never covers a road or a wall")
	# The volcano stands far beyond the ground of the island.
	var volcano := decor.get_node("Volcan") as Node3D
	var middle := PirateDecor._middle(track)
	assert_gt(volcano.position.distance_to(middle), 600.0)


func test_smoke_moves_with_time_only() -> void:
	var track := _track(GRIS)
	var decor := PirateDecor.build(track)
	track.add_child(decor)
	var puffs := decor.find_children("*", "MeshInstance3D", false, false).filter(
			func(node: Node) -> bool: return (node as MeshInstance3D).top_level)
	assert_eq(puffs.size(), PirateDecor.SMOKE_PUFFS)
	var before := (puffs[0] as Node3D).position
	decor._process(1.0)
	assert_ne((puffs[0] as Node3D).position, before, "smoke rises")


func test_trial_scenery_stays_off_the_roads_of_other_circuits() -> void:
	var track := _track(ANGLES)
	var decor := CartoonDecor.build(track)
	track.add_child(decor)
	assert_gt(decor.get_child_count(), 5)
	assert_eq(decor.find_children("*", "CollisionObject3D", true, false).size(), 0, "no collision")
	var reach := absf(track.wall_offsets().y)
	for piece: Node in decor.get_children():
		var spot := (piece as Node3D).global_position
		var found := track.path.locate(spot)
		var origin := track.path.frame_at(found[0], int(found[1])).origin
		assert_gt(Vector2(spot.x - origin.x, spot.z - origin.z).length(), reach + CartoonDecor.CLEARANCE - 0.01,
				"scenery off the road and walls")


func test_roadside_kerbs_fence_and_signs() -> void:
	var track := _track(GRIS)
	var roadside := PirateRoadside.build(track)
	track.add_child(roadside)
	assert_eq(roadside.find_children("*", "CollisionObject3D", true, false).size(), 0, "no collision")
	# Kerbs lie just beyond the road's edges, along the bends only.
	var half := GRIS.road_width * 0.5
	for part: String in ["BordureRouge", "BordureBlanche"]:
		var vertices: PackedVector3Array = (roadside.get_node(part) as MeshInstance3D).mesh \
				.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_gt(vertices.size(), 100, part)
		for vertex: Vector3 in vertices:
			var away := absf(track.path.lateral_offset(vertex, track.path.closest_distance(vertex)))
			assert_between(away, half - 0.05, half + PirateRoadside.KERB_WIDTH + 0.05, part + " beside the road")
			var segment := GRIS.segments[track.path.segment_at(track.path.closest_distance(vertex))]
			if not segment.is_arc():
				var span := track.path.segment_range(track.path.segment_at(track.path.closest_distance(vertex)))
				var d := track.path.closest_distance(vertex)
				assert_true(d - span.x < 0.1 or span.y - d < 0.1, part + " only along bends")
	var posts := roadside.get_node("Poteaux") as MultiMeshInstance3D
	assert_almost_eq(posts.multimesh.instance_count, int(track.path.total_length / PirateRoadside.POST_STEP), 2)
	# One sign before each bend of radius 25 m or less: R18, R25, R12, R20.
	var signs := roadside.get_children().filter(func(node: Node) -> bool: return node.name.begins_with("Panneau"))
	assert_eq(signs.size(), 4)
	var reach := absf(track.wall_offsets().y)
	for sign: Node in signs:
		assert_true(CartoonDecor._clear_of_roads(track, (sign as Node3D).position, reach - CartoonDecor.CLEARANCE + 2.0),
				"sign beyond the wall")


func test_kit_pieces_stand_off_the_road_without_collision() -> void:
	var track := _track(GRIS)
	var props := PirateProps.build(track)
	track.add_child(props)
	assert_eq(props.find_children("*", "CollisionObject3D", true, false).size(), 0, "no collision")
	var reach := absf(track.wall_offsets().y)
	var counts: Dictionary[String, int] = {}
	for piece: Node in props.get_children():
		var group := piece.name.rstrip("0123456789")
		counts[group] = counts.get(group, 0) + 1
		if group in ["Palmier", "Tas", "Canon"]:
			assert_true(CartoonDecor._clear_of_roads(track, (piece as Node3D).position, reach + 0.5),
					"%s off every road and wall" % piece.name)
		elif group == "Rocher":
			assert_true(CartoonDecor._clear_of_roads(track, (piece as Node3D).position,
					PirateProps.INNER_CLEARANCE - CartoonDecor.CLEARANCE), "rock beyond the bring-back line")
	assert_gt(counts.get("Palmier", 0), 30, "palms")
	assert_gt(counts.get("Rocher", 0), 0, "rocks")
	assert_gt(counts.get("Tas", 0), 8, "barrels and crates")
	assert_gt(counts.get("Canon", 0), 3, "cannons")
	# The gate straddles the road beyond both shoulders; the galleon lies on the beach.
	var gate := props.get_node("Portail") as Node3D
	var frame := track.path.frame_at(PirateProps.GATE_DISTANCE)
	assert_almost_eq(Vector2(gate.position.x, gate.position.z).distance_to(Vector2(frame.origin.x, frame.origin.z)),
			0.0, 0.01)
	var half_span := 0.0
	for part: Node in gate.get_children():
		half_span = maxf(half_span, absf((part as Node3D).position.x))
	assert_gt(half_span, reach, "pillars beyond the walls")
	var ship := props.get_node("Galion") as Node3D
	assert_true(CartoonDecor._clear_of_roads(track, ship.position, reach + 10.0), "galleon beside the road")


func test_kit_holds_no_skull_or_face() -> void:
	# Rule of 30/11: no face anywhere. Kenney's pirate flags and sails carry a skull.
	for file: String in DirAccess.get_files_at(PirateProps.KIT):
		assert_false(file.begins_with("flag-pirate") or file.begins_with("ship-pirate")
				or file.begins_with("ship-ghost"), file)
