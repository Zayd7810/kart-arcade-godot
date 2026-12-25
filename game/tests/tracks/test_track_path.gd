extends GutTest
## Centre line maths (TrackPath) on a simple loop: four 50 m straights joined
## by four right turns of radius 10 m.


func _square(road_width: float = 0.0) -> TrackPath:
	var segments: Array[TrackSegment] = []
	for i: int in 4:
		var straight := TrackSegment.new()
		straight.length = 50.0
		segments.append(straight)
		var turn := TrackSegment.new()
		turn.radius = 10.0
		turn.angle = 90.0
		segments.append(turn)
	return TrackPath.new(segments, road_width)


func test_square_loop_closes_and_measures_its_length() -> void:
	var path := _square()
	assert_almost_eq(path.total_length, 200.0 + TAU * 10.0, 1e-6)
	assert_almost_eq(path.end_frame().origin.length(), 0.0, 1e-4, "ends where it started")
	assert_almost_eq(path.total_turn, 360.0, 1e-9)
	assert_eq(path.inside_side(), 1.0, "driven clockwise: the inside is on the right")


func test_frames_follow_the_pen() -> void:
	var path := _square()
	var start := path.frame_at(0.0)
	assert_almost_eq((-start.basis.z).distance_to(Vector3.FORWARD), 0.0, 1e-6, "starts toward -Z")
	assert_almost_eq(start.basis.x.distance_to(Vector3.RIGHT), 0.0, 1e-6, "right is +X")
	assert_almost_eq(path.frame_at(50.0).origin.distance_to(Vector3(0.0, 0.0, -50.0)), 0.0, 1e-5)
	var after_turn := path.frame_at(50.0 + PI * 5.0)
	assert_almost_eq(after_turn.origin.distance_to(Vector3(10.0, 0.0, -60.0)), 0.0, 1e-4,
			"a right turn of radius 10 moves 10 m right and 10 m on")
	assert_almost_eq((-after_turn.basis.z).distance_to(Vector3.RIGHT), 0.0, 1e-5, "now heading +X")
	assert_almost_eq(path.frame_at(path.total_length).origin.distance_to(start.origin), 0.0, 1e-9,
			"distances wrap round the loop")


func test_closest_distance_finds_points_back() -> void:
	var path := _square()
	var missed := 0
	for distance: float in [0.0, 12.5, 49.0, 57.0, 66.0, 130.0, 200.0, 250.0]:
		var frame := path.frame_at(distance)
		var beside := frame.origin + frame.basis.x * 3.0
		if absf(path.closest_distance(beside) - distance) > 1e-3:
			missed += 1
		assert_almost_eq(path.lateral_offset(beside, distance), 3.0, 1e-4)
	assert_eq(missed, 0, "points 3 m right of the line map back to their distance")


func test_locate_searches_the_full_arc_and_keeps_the_hint_on_overlapping_roads() -> void:
	for angle: float in [-360.0, 360.0]:
		var inner := TrackSegment.new()
		inner.radius = 9.0
		inner.angle = angle
		var outer := TrackSegment.new()
		outer.radius = 10.0
		outer.angle = angle
		var path := TrackPath.new([inner, outer], 14.0)
		var inner_mid := PI * inner.radius
		var outer_mid := inner.path_length() + PI * outer.radius
		var far_end := path.frame_at(outer_mid).origin
		assert_almost_eq(path.closest_distance(far_end), outer_mid, 1e-4,
				"an arc can reach far beyond its endpoints")
		var shared := path.frame_at(inner_mid).origin
		assert_almost_eq(path.closest_distance(shared), inner_mid, 1e-4)
		assert_almost_eq(path.closest_distance(shared, outer_mid), outer_mid, 1e-4,
				"the farther centre line can still be the hinted road")


func test_locate_with_a_hint_also_finds_the_edge_grass_and_other_levels() -> void:
	var path := _square(14.0)
	for point: Vector3 in [Vector3(-7.0, 0.0, -25.0), Vector3(-25.0, 0.0, -25.0),
			Vector3(0.0, 30.0, -25.0)]:
		assert_eq(path.locate(point, 24.0), PackedFloat64Array([25.0, 0.0]),
				"the closest piece still wins when the road-width search finds nothing")


func test_projection_grid_returns_the_exact_exhaustive_route_and_distance() -> void:
	for path_name: String in ["gris", "limites"]:
		var definition := load("res://tracks/circuit_%s.tres" % path_name) as TrackDef
		var path := TrackPath.of(definition)
		var routes: Array[TrackPath] = [path]
		routes.append_array(path.branches)
		for road: TrackPath in routes:
			assert_true(road._has_projection_grid, path_name)
		var mismatches := 0
		for sample: int in 180:
			var hint := path.total_length * sample / 180.0
			for route: int in path.route_count():
				if route > 0 and not path.on_branch(hint, route):
					continue
				var frame := path.frame_at(hint, route)
				if not path.can_lean_at(hint, route):
					assert_eq(frame.basis.x.y, 0.0)
				for offset: float in [-30.0, -7.0, 0.0, 7.0, 30.0]:
					var query := frame.origin + frame.basis.x * offset
					var indexed := path.locate(query, hint)
					for road: TrackPath in routes:
						road._has_projection_grid = false
					var exhaustive := path.locate(query, hint)
					for road: TrackPath in routes:
						road._has_projection_grid = true
					if indexed != exhaustive:
						mismatches += 1
		assert_eq(mismatches, 0, path_name)


func test_samples_cover_the_loop_finely() -> void:
	var path := _square()
	var samples := path.sample_between(0.0, path.total_length)
	assert_eq(samples[0], 0.0)
	assert_almost_eq(samples[samples.size() - 1], path.total_length, 1e-9)
	var widest_gap := 0.0
	var backwards := false
	for i: int in range(1, samples.size()):
		widest_gap = maxf(widest_gap, samples[i] - samples[i - 1])
		backwards = backwards or samples[i] <= samples[i - 1]
	assert_false(backwards, "samples only go forward")
	assert_lt(widest_gap, TrackPath.SAMPLE_STEP + 1e-6)
	var arc_samples := path.sample_between(path.segment_range(1).x, path.segment_range(1).y)
	var arc_step := (arc_samples[1] - arc_samples[0]) / 10.0
	assert_lt(rad_to_deg(arc_step), TrackPath.SAMPLE_ANGLE + 1e-6, "arcs are cut finely")


func test_tightest_radius_ahead() -> void:
	var path := _square()
	assert_eq(path.tightest_radius_between(0.0, 40.0), INF, "only straight road ahead")
	assert_eq(path.tightest_radius_between(0.0, 60.0), 10.0)
	assert_eq(path.tightest_radius_between(path.total_length - 5.0, path.total_length + 5.0), 10.0,
			"looks across the start line")


# --- Relief --------------------------------------------------------------------

## The square, its second straight climbing `rise` metres and its fourth
## coming down again, its second turn leaning `bank` degrees.
func _hilly_square(rise: float, bank: float) -> TrackPath:
	var segments: Array[TrackSegment] = []
	for i: int in 4:
		var straight := TrackSegment.new()
		straight.length = 50.0
		straight.rise = rise if i == 1 else (-rise if i == 3 else 0.0)
		segments.append(straight)
		var turn := TrackSegment.new()
		turn.radius = 10.0
		turn.angle = 90.0
		turn.bank = bank if i == 1 else 0.0
		turn.transition = 10.0
		segments.append(turn)
	return TrackPath.new(segments, 8.0)


func test_flat_pieces_give_flat_frames_exactly() -> void:
	var path := _square()
	for distance: float in [0.0, 25.0, 57.0, 120.0, 230.0]:
		var frame := path.frame_at(distance)
		assert_eq(frame.basis.y, Vector3.UP, "%.0f m: up is straight up" % distance)
		assert_eq(frame.origin.y, 0.0, "%.0f m: at y = 0" % distance)


func test_a_rise_climbs_evenly_between_smooth_transitions() -> void:
	var path := _hilly_square(5.0, 0.0)
	var climb := path.segment_range(2)
	var middle := path.frame_at((climb.x + climb.y) * 0.5)
	assert_almost_eq(middle.origin.y, 2.5, 1e-6, "halfway up, half the rise")
	assert_almost_eq(middle.basis.y.angle_to(Vector3.UP), atan(0.1), 1e-6, "tilted by the slope")
	assert_almost_eq((-middle.basis.z).y, 0.1 / sqrt(1.01), 1e-6, "heading up the slope")
	assert_almost_eq(path.frame_at(climb.x + 10.0).origin.y, 1.0, 1e-6,
			"where the transition ends, the height the straight slope gives")
	assert_almost_eq(path.frame_at(climb.y + 30.0).origin.y, 5.0, 1e-6, "level at the top")
	var top := path.frame_at(climb.y + 30.0)
	assert_eq(top.basis.y, Vector3.UP, "flat again up there")
	assert_almost_eq(path.end_frame().origin.distance_to(path.frame_at(0.0).origin), 0.0, 1e-4,
			"back down where it started")


func test_slope_and_height_change_without_a_jump_anywhere() -> void:
	var path := _hilly_square(5.0, 40.0)
	var previous := path.frame_at(0.0)
	var along := 0.05
	var biggest_step := 0.0
	var biggest_turn := 0.0
	while along <= path.total_length:
		var frame := path.frame_at(along)
		biggest_step = maxf(biggest_step, frame.origin.distance_to(previous.origin))
		biggest_turn = maxf(biggest_turn, maxf(frame.basis.y.angle_to(previous.basis.y),
				frame.basis.z.angle_to(previous.basis.z)))
		previous = frame
		along += 0.05
	assert_lt(biggest_step, 0.06, "no jump over 5 cm")
	assert_lt(rad_to_deg(biggest_turn), 1.0, "no sudden twist over 5 cm")


func test_a_banked_turn_leans_into_the_turn_on_its_lower_edge() -> void:
	var path := _hilly_square(0.0, 40.0)
	var turn := path.segment_range(3)
	var frame := path.frame_at((turn.x + turn.y) * 0.5)
	assert_almost_eq(rad_to_deg(frame.basis.y.angle_to(Vector3.UP)), 40.0, 1e-4, "leaning 40°")
	assert_lt(frame.basis.x.y, 0.0, "a positive bank lowers the right edge, inside this right turn")
	assert_almost_eq((frame.origin + frame.basis.x * 4.0).y, 0.0, 1e-6, "the lower edge stays on the ground")
	assert_almost_eq((frame.origin - frame.basis.x * 4.0).y, 8.0 * sin(deg_to_rad(40.0)), 1e-5,
			"the upper edge rises")
	assert_almost_eq(frame.basis.determinant(), 1.0, 1e-6, "still a rotation")
	var flat := _square()
	assert_almost_eq(path.closest_distance(frame.origin), flat.closest_distance(frame.origin), 1e-6,
			"seen from above, the same line")
