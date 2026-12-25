extends GutTest
## The grey prototype circuit (docs §5.1): what its layout offers, what its
## collision says, and a full lap driven on the test autopilot.

const Lab := preload("res://tests/support/driving_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_gris.tres")
const SAND: SurfaceDef = preload("res://tracks/surfaces/sable.tres")


func _built_track() -> Track:
	var track := Track.new()
	track.definition = DEFINITION
	add_child_autofree(track)
	if track.path == null:
		track.build()
	await wait_physics_frames(2)
	return track


## Name of the body under `point`, as the karts' ground rays see it.
func _ground_name(track: Track, point: Vector3) -> String:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 5.0,
			point + Vector3.DOWN * 5.0, PhysicsLayers.WORLD)
	query.hit_back_faces = false
	var hit := track.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ""
	var collider: Node = hit["collider"]
	return String(collider.name)


# --- Layout --------------------------------------------------------------------

func test_layout_closes_on_itself() -> void:
	var path := TrackPath.new(DEFINITION.segments)
	assert_almost_eq(path.end_frame().origin.length(), 0.0, 1e-3, "the last straight ends at the start")
	assert_almost_eq((-path.end_frame().basis.z).distance_to(Vector3.FORWARD), 0.0, 1e-5,
			"heading the way it started")


func test_layout_has_what_the_prototype_needs() -> void:
	var radii := {}
	var hairpins := 0
	var lefts := 0
	var rights := 0
	var ramps := 0
	var sand := 0
	for segment: TrackSegment in DEFINITION.segments:
		if segment.is_arc():
			radii[segment.radius] = true
			hairpins += 1 if segment.radius <= 15.0 and absf(segment.angle) >= 150.0 else 0
			lefts += 1 if segment.angle < 0.0 else 0
			rights += 1 if segment.angle > 0.0 else 0
		ramps += 1 if segment.ramp_height > 0.0 else 0
		sand += 1 if segment.surface == SAND else 0
	assert_gte(radii.size(), 4, "turns of several radii")
	assert_eq(hairpins, 1, "one hairpin, for the drift")
	assert_gt(lefts, 0, "turns both ways")
	assert_gt(rights, 0, "turns both ways")
	assert_eq(ramps, 1, "a jump")
	assert_eq(sand, 1, "a slower stretch")
	assert_true(DEFINITION.has_shortcut(), "a shortcut")


func test_far_apart_parts_of_the_loop_never_touch() -> void:
	var path := TrackPath.new(DEFINITION.segments)
	var track := Track.new()
	track.definition = DEFINITION
	track.path = path
	var wall_offset := track.wall_offsets().x
	track.free()
	var distances: Array[float] = []
	var centres: Array[Vector3] = []
	var walls: Array[Vector3] = []
	var along := 0.0
	while along < path.total_length:
		var frame := path.frame_at(along)
		distances.append(along)
		centres.append(frame.origin)
		walls.append(frame.origin + frame.basis.x * wall_offset)
		along += 4.0
	var closest_roads := INF
	var closest_wall := INF
	for i: int in distances.size():
		for j: int in distances.size():
			var apart := absf(distances[i] - distances[j])
			if minf(apart, path.total_length - apart) < 40.0:
				continue
			closest_roads = minf(closest_roads, centres[i].distance_to(centres[j]))
			closest_wall = minf(closest_wall, walls[i].distance_to(centres[j]))
	assert_gt(closest_roads, DEFINITION.road_width + 2.0, "two stretches of road never overlap")
	assert_gt(closest_wall, DEFINITION.road_width * 0.5 + 1.0, "no wall cuts another stretch of road")


func test_wall_never_folds_on_turns_toward_the_outside() -> void:
	var path := TrackPath.new(DEFINITION.segments)
	var reach := DEFINITION.road_width * 0.5 + DEFINITION.shoulder_width + DEFINITION.wall_thickness
	var tightest_margin := INF
	for segment: TrackSegment in DEFINITION.segments:
		if segment.is_arc() and signf(segment.angle) != path.inside_side():
			tightest_margin = minf(tightest_margin, segment.radius - reach)
	assert_gt(tightest_margin, 1.0, "the wall on the inner side of outward turns keeps a real radius")


# --- Collision -----------------------------------------------------------------

func test_grid_holds_twelve_karts_on_the_road() -> void:
	var track: Track = await _built_track()
	var off_road := 0
	var crowded := INF
	var misplaced := 0
	for slot: int in 12:
		var start := track.grid_transform(slot)
		var distance := track.path.closest_distance(start.origin)
		if absf(track.path.lateral_offset(start.origin, distance)) > DEFINITION.road_width * 0.5 - 1.0:
			misplaced += 1
		if distance >= DEFINITION.start_distance or _ground_name(track, start.origin) != "Route":
			off_road += 1
		for other: int in slot:
			crowded = minf(crowded, start.origin.distance_to(track.grid_transform(other).origin))
	assert_eq(misplaced, 0, "every slot leaves a kart clear of the road edge")
	assert_eq(off_road, 0, "every slot is on the road, behind the start line")
	assert_gt(crowded, 3.0, "slots keep karts apart")


func test_ground_under_each_part_is_the_right_kind() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var outside := -path.inside_side()
	var half := DEFINITION.road_width * 0.5
	var wrong: Array[String] = []
	var along := 0.0
	var sand_span := path.segment_range(5)
	while along < path.total_length:
		var frame := path.frame_at(along)
		var expected := "Sable" if along > sand_span.x + 0.5 and along < sand_span.y - 0.5 else "Route"
		if along < sand_span.x - 0.5 or along > sand_span.y + 0.5 or expected == "Sable":
			var found := _ground_name(track, frame.origin)
			if found != expected and found != "Rampes":
				wrong.append("%.0f m: %s" % [along, found])
		along += 5.0
	assert_eq(wrong, [] as Array[String], "the road is road, the sand stretch is sand")

	var straight := path.frame_at(20.0)
	assert_eq(_ground_name(track, straight.origin - straight.basis.x * outside * (half + 3.0)), "Sol",
			"grass inside the loop")
	assert_eq(_ground_name(track, straight.origin + straight.basis.x * outside * (half + 2.5)), "Sol",
			"grass between the road and the wall")

	var from := path.frame_at(DEFINITION.shortcut_from).origin
	var to := path.frame_at(DEFINITION.shortcut_to).origin
	for share: float in [0.4, 0.5, 0.6]:
		assert_eq(_ground_name(track, from.lerp(to, share)), "Sable", "the shortcut is sand")


func test_ramp_and_wall_stand_where_the_data_puts_them() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var space := track.get_world_3d().direct_space_state
	var ramp := DEFINITION.segments[2]
	var span := path.segment_range(2)
	var near_top := path.frame_at((span.x + span.y) * 0.5 + ramp.ramp_length * 0.5 - 0.5).origin
	var query := PhysicsRayQueryParameters3D.create(near_top + Vector3.UP * 5.0, near_top + Vector3.DOWN,
			PhysicsLayers.WORLD)
	var hit := space.intersect_ray(query)
	assert_eq(String((hit["collider"] as Node).name), "Rampes")
	var hit_point: Vector3 = hit["position"]
	assert_almost_eq(hit_point.y, ramp.ramp_height * (ramp.ramp_length - 0.5) / ramp.ramp_length, 0.06,
			"the ramp climbs to its height")

	var frame := path.frame_at(20.0)
	var outward := frame.basis.x * -path.inside_side()
	var eye := frame.origin + Vector3.UP * 0.6
	var wall_query := PhysicsRayQueryParameters3D.create(eye, eye + outward * 30.0, PhysicsLayers.WORLD)
	var wall_hit := space.intersect_ray(wall_query)
	assert_eq(String((wall_hit["collider"] as Node).name), "Murs")
	var wall_point: Vector3 = wall_hit["position"]
	assert_almost_eq(eye.distance_to(wall_point), DEFINITION.road_width * 0.5 + DEFINITION.shoulder_width,
			0.05, "the wall stands beyond the grass verge")


func test_building_twice_gives_the_same_circuit() -> void:
	var faces: Array[PackedVector3Array] = []
	for attempt: int in 2:
		var track := Track.new()
		track.definition = DEFINITION
		track.build()
		var road := (track.get_node("Route/Collision") as CollisionShape3D).shape as ConcavePolygonShape3D
		var walls := (track.get_node("Murs/Collision") as CollisionShape3D).shape as ConcavePolygonShape3D
		faces.append(road.get_faces() + walls.get_faces())
		track.free()
	assert_eq(faces[0], faces[1])


# --- Driving -------------------------------------------------------------------

func test_a_kart_laps_the_circuit_on_autopilot() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var kart := Lab.spawn_at(track, track.grid_transform(0))
	var distance := path.closest_distance(kart.global_position)
	var progress := 0.0
	var ticks := 0
	var flight := 0
	var longest_flight := 0
	var widest := 0.0
	var lowest_up := 1.0
	while progress < path.total_length and ticks < 3600:
		kart.simulate(Lab.autopilot(kart, path, distance))
		ticks += 1
		var now := path.closest_distance(kart.global_position)
		progress += wrapf(now - distance, -path.total_length * 0.5, path.total_length * 0.5)
		distance = now
		widest = maxf(widest, absf(path.lateral_offset(kart.global_position, distance)))
		lowest_up = minf(lowest_up, kart.global_basis.y.y)
		flight = 0 if kart.is_grounded() else flight + 1
		longest_flight = maxi(longest_flight, flight)
	gut.p("Tour du circuit gris en pilote automatique : %.1f s" % (ticks * Simulation.DT))
	assert_gte(progress, path.total_length, "a full lap")
	assert_lt(ticks * Simulation.DT, 50.0, "in a sensible time")
	assert_lt(widest, DEFINITION.road_width * 0.5 + 1.0, "staying on the road")
	assert_gt(longest_flight, 15, "the ramp makes it jump")
	assert_gt(lowest_up, 0.8, "never tipping over")


func test_the_shortcut_can_be_driven_end_to_end() -> void:
	var track: Track = await _built_track()
	var from := track.path.frame_at(DEFINITION.shortcut_from).origin
	var to := track.path.frame_at(DEFINITION.shortcut_to).origin
	var kart := Lab.spawn_at(track, Transform3D(Basis.looking_at(to - from), from))
	var closest := INF
	for tick: int in 600:
		kart.simulate(KartInput.create(1.0, 0.0, Lab.steer_toward(kart, to)))
		var flat := Vector3(kart.global_position.x, 0.0, kart.global_position.z)
		closest = minf(closest, flat.distance_to(to))
		if closest < 4.0:
			break
	assert_lt(closest, 4.0, "reaches the other end")
	assert_lt(from.distance_to(to), (DEFINITION.shortcut_to - DEFINITION.shortcut_from) * 0.6,
			"much shorter than the road it skips")


func test_every_row_of_boxes_has_the_three_colours_and_defence_on_the_racing_lines() -> void:
	var definition := DEFINITION
	assert_eq(definition.item_row_families.size(), definition.item_rows.size(), "a word of colours per row")
	var track: Track = await _built_track()
	var families := track.item_box_families()
	var positions := track.item_box_positions(RaceItems.BOX_HEIGHT)
	assert_eq(families.size(), positions.size())
	var path := track.path
	var lines := RacingLine.lines_of(track)
	var count := definition.item_row_boxes
	for row: int in definition.item_rows.size():
		var word := definition.item_row_families[row]
		assert_eq(word.length(), count, "row %d: a letter per box" % row)
		var seen := {}
		for k: int in count:
			var family := definition.box_family(row, k)
			assert_between(family, 0, 2, "row %d, box %d: A, D or T" % [row, k])
			seen[family] = true
		assert_eq(seen.size(), 3, "row %d: the three colours mixed" % row)
		# The leader always has something to defend itself with: the box
		# nearest to where each racing line crosses the row is a defence box.
		var distance: float = definition.item_rows[row]
		for line: RacingLine in lines:
			var at := line.closest_index(path.frame_at(distance).origin)
			var crossing := path.lateral_offset(line.points[at], distance)
			var nearest := 0
			var nearest_miss := INF
			for k: int in count:
				var miss := absf(path.lateral_offset(positions[row * count + k], distance) - crossing)
				if miss < nearest_miss:
					nearest = k
					nearest_miss = miss
			assert_eq(definition.box_family(row, nearest), ItemDef.Family.DEFENCE,
					"row %d: defence where the %s line crosses (%.1f m)" % [row,
					"shortcut" if line.through_shortcut else "road", crossing])
