extends GutTest
## A loop and a wall as data (circuit des limites, part 3, piece 2): a
## TrackSegment with loop_radius goes once round a level cylinder, the way
## straight ahead on it, its pitch worked out at the height of a kart's
## centre; a leaning piece of road that holds (stick) stands up to 90° and
## beyond. A small circuit built in code: a run-up, the loop, a turn, a
## straight back and a wall turned at 90°.

const Lab := preload("res://tests/support/driving_lab.gd")

const RADIUS: float = 8.0
const SHIFT: float = 14.0
const RUN_UP: float = 150.0
const AFTER: float = 60.0
const TURN_RADIUS: float = 40.0

var _track: Track


func after_each() -> void:
	_track = null


## Run-up north, the loop coming out 14 m to the right, a straight, a flat
## right turn of 180°, a straight back south, and a right turn of 180° on
## road that holds, leaning at 90° (a wall), back to the start.
static func _definition() -> TrackDef:
	var definition := TrackDef.new()
	definition.display_name = "Looping d'essai"
	definition.laps = 1
	definition.road_width = 10.0
	definition.shoulder_width = 1.0
	definition.wall_thickness = 0.5
	var loop := TrackSegment.new()
	loop.label = "Looping"
	loop.loop_radius = RADIUS
	loop.loop_shift = SHIFT
	var wall := _arc(TURN_RADIUS + SHIFT * 0.5)
	wall.label = "Mur"
	wall.stick = true
	wall.bank = 90.0
	var back := RUN_UP + AFTER + SHIFT * tan(TrackPath.loop_tilt(RADIUS, SHIFT))
	definition.segments.assign([_straight(RUN_UP), loop, _straight(AFTER), _arc(TURN_RADIUS),
			_straight(back), wall])
	return definition


static func _straight(length: float) -> TrackSegment:
	var segment := TrackSegment.new()
	segment.length = length
	return segment


static func _arc(radius: float) -> TrackSegment:
	var segment := TrackSegment.new()
	segment.radius = radius
	segment.angle = 180.0
	return segment


func _built_track() -> Track:
	_track = Track.new()
	_track.definition = _definition()
	add_child_autofree(_track)
	if _track.path == null:
		_track.build()
	await wait_physics_frames(2)
	return _track


static func _path() -> TrackPath:
	return TrackPath.of(_definition())


# --- The line ------------------------------------------------------------------

func test_the_pitch_is_worked_out_at_a_karts_centre() -> void:
	var kart := Kart.new()
	kart.stats = KartStats.new()
	assert_almost_eq(TrackPath.KART_CENTRE_HEIGHT, kart.rest_height(), 1e-6,
			"the height a kart's centre rides at")
	kart.free()


func test_the_loop_closes() -> void:
	var path := _path()
	var start := path.frame_at(0.0)
	var end := path.end_frame()
	assert_almost_eq(end.origin.distance_to(start.origin), 0.0, 1e-3, "back where it started")
	assert_almost_eq((-end.basis.z).dot(-start.basis.z), 1.0, 1e-6, "same heading")
	assert_almost_eq(end.basis.y.dot(start.basis.y), 1.0, 1e-6, "leaning the same")


func test_the_loop_comes_out_beside_level_with_the_same_heading() -> void:
	var path := _path()
	var span := path.segment_range(1)
	var tilt := TrackPath.loop_tilt(RADIUS, SHIFT)
	var entry := path.frame_at(span.x)
	var out := path.frame_at(span.y)
	var expected := entry.origin + entry.basis.x * SHIFT - entry.basis.z * SHIFT * tan(tilt)
	assert_almost_eq(out.origin.distance_to(expected), 0.0, 1e-4, "shifted to the side")
	for joint: float in [span.x, span.y]:
		for frame: Transform3D in [path.frame_at(joint - 0.01), path.frame_at(joint),
				path.frame_at(joint + 0.01)]:
			assert_almost_eq(frame.basis.y.dot(Vector3.UP), 1.0, 1e-6, "level at the joints")
			assert_almost_eq((-frame.basis.z).dot(Vector3.FORWARD), 1.0, 1e-6, "heading north")
	var top := path.frame_at(span.x + (span.y - span.x) * 0.5)
	assert_almost_eq(top.origin.y, RADIUS * 2.0, 1e-4, "its top two radii up")
	assert_lt(top.basis.y.y, -0.999, "upside down")
	assert_almost_eq(span.y - span.x, TrackPath.loop_length(RADIUS, SHIFT), 1e-4,
			"its length measured along its road")
	assert_gt(span.y - span.x, TAU * RADIUS, "longer than the circle: it moves along the axis")


func test_frames_are_continuous_along_the_loop_and_its_joints() -> void:
	var path := _path()
	var span := path.segment_range(1)
	var step := 0.05
	var previous := path.frame_at(span.x - 5.0)
	var worst_gap := 0.0
	var worst_turn := 0.0
	var along := span.x - 5.0 + step
	while along <= span.y + 5.0:
		var frame := path.frame_at(along)
		worst_gap = maxf(worst_gap, absf(frame.origin.distance_to(previous.origin) - step))
		worst_turn = maxf(worst_turn, frame.basis.get_rotation_quaternion().angle_to(
				previous.basis.get_rotation_quaternion()))
		previous = frame
		along += step
	gut.p("worst step error %.5f m, worst turn %.3f°" % [worst_gap, rad_to_deg(worst_turn)])
	assert_lt(worst_gap, step * 0.05, "the origin moves on as far as the distance says")
	# Round a circle of 8 m, 5 cm turn the road by 0.36°.
	assert_lt(rad_to_deg(worst_turn), 0.4, "nor does the frame jump")


func test_the_loop_is_sampled_every_two_degrees() -> void:
	var path := _path()
	var span := path.segment_range(1)
	var samples := path.sample_between(span.x, span.y)
	var per_degree := (span.y - span.x) / 360.0
	for k: int in range(1, samples.size()):
		assert_lt(samples[k] - samples[k - 1], per_degree * 2.0 + 1e-6, "at most 2° apart")
	assert_eq(samples.size(), 181, "180 steps round")


func test_points_on_the_loop_are_placed_on_their_turn() -> void:
	var path := _path()
	var span := path.segment_range(1)
	var across := path.loop_across(1)
	# Near the bottom on the way in and on the way out (where the joint line
	# slants across, a point to the side may go to the level piece beside),
	# the sides and the top.
	for degrees: float in [10.0, 90.0, 180.0, 270.0, 350.0]:
		var distance := span.x + (span.y - span.x) * degrees / 360.0
		var frame := path.frame_at(distance)
		for side: float in [-3.0, 0.0, 3.0]:
			var point := frame.origin + across * side + frame.basis.y * TrackPath.KART_CENTRE_HEIGHT
			var place := path.locate(point)
			assert_almost_eq(place[0], distance, 1e-3, "%d°, %.0f m to the side" % [degrees, side])
			assert_eq(place[1], 0.0, "on the loop")
			assert_almost_eq(path.lateral_offset(point, place[0]), side, 1e-3, "that far to the side")


func test_the_top_and_the_bottom_are_told_apart() -> void:
	var path := _path()
	var span := path.segment_range(1)
	var top := path.frame_at(span.x + (span.y - span.x) * 0.5)
	# A kart fallen from the top, 3 m under it, is still placed at the top;
	# a kart at the bottom, under the top, is placed at the bottom.
	var fallen := top.origin + top.basis.y * 3.0
	assert_almost_eq(path.closest_distance(fallen), span.x + (span.y - span.x) * 0.5, 1e-3,
			"fallen from the top")
	var entry := path.frame_at(span.x + 1.0)
	assert_almost_eq(path.closest_distance(entry.origin + entry.basis.y * 0.5), span.x + 1.0, 1e-3,
			"at the bottom, coming in")
	var before := path.frame_at(span.x - 3.0)
	assert_almost_eq(path.closest_distance(before.origin + Vector3.UP * 0.5), span.x - 3.0, 1e-3,
			"on the run-up just before")
	var after := path.frame_at(span.y + 3.0)
	assert_almost_eq(path.closest_distance(after.origin + Vector3.UP * 0.5), span.y + 3.0, 1e-3,
			"on the straight just after")


func test_a_wall_leans_at_ninety_degrees_on_its_lower_edge() -> void:
	var path := _path()
	var span := path.segment_range(5)
	var middle := path.frame_at((span.x + span.y) * 0.5)
	assert_almost_eq(middle.basis.y.y, 0.0, 1e-6, "the road stands upright")
	var half := _definition().road_width * 0.5
	assert_almost_eq((middle.origin + middle.basis.x * half).y, 0.0, 1e-6, "its lower edge on the ground")
	assert_true(path.holds(5), "road that holds")
	assert_false(path.holds(4), "the straight before does not")
	assert_true(path.holds(1), "a loop always holds")
	assert_false(path.is_loop(5), "the wall is no loop")


# --- The track -----------------------------------------------------------------

func test_road_that_holds_is_built_in_bodies_that_hold() -> void:
	var track := await _built_track()
	var holding: Array[String] = []
	for child: Node in track.get_children():
		var body := child as TrackSurface
		if body != null and body.sticky:
			holding.append(String(body.name))
	holding.sort()
	assert_eq(holding, ["Herbe (retient)", "Rails", "Route (retient)"], "road, shoulders and rails")
	var span := track.path.segment_range(1)
	var top := track.path.frame_at((span.x + span.y) * 0.5)
	var hit := _ray(track, top.origin + top.basis.y * 1.0, top.origin - top.basis.y * 1.0)
	assert_false(hit.is_empty(), "road at the top of the loop")
	assert_true((hit["collider"] as TrackSurface).sticky, "that holds")
	assert_almost_eq((hit["normal"] as Vector3).dot(Vector3.DOWN), 1.0, 1e-3, "facing down")
	var run_up := track.path.frame_at(span.x - 20.0)
	hit = _ray(track, run_up.origin + Vector3.UP, run_up.origin + Vector3.DOWN)
	assert_false((hit["collider"] as TrackSurface).sticky, "the run-up is plain road")


func test_the_joints_of_the_loop_leave_no_gap() -> void:
	var track := await _built_track()
	var span := track.path.segment_range(1)
	var half := track.definition.road_width * 0.5
	for joint: float in [span.x, span.y]:
		var frame := track.path.frame_at(joint)
		# Square across the level road, either side of the joint line, out to
		# both edges: road everywhere (a gap would let the ray down to the
		# grass), low at the foot of the loop.
		for along: float in [-1.5, -0.5, 0.5, 1.5]:
			for side: float in [-0.97, -0.5, 0.0, 0.5, 0.97]:
				var at := frame.origin - frame.basis.z * along + frame.basis.x * side * half
				var hit := _ray(track, at + Vector3.UP * 1.5, at + Vector3.DOWN * 0.1)
				assert_false(hit.is_empty(), "road %.1f m from the joint, %.2f across" % [along, side])
				if not hit.is_empty():
					assert_lt((hit["position"] as Vector3).y, 1.0, "at the foot of the loop")
					assert_eq((hit["collider"] as TrackSurface).surface, Track.ROAD,
							"road %.1f m from the joint, %.2f across" % [along, side])


func test_rails_stand_along_both_edges_of_the_loop() -> void:
	var track := await _built_track()
	var span := track.path.segment_range(1)
	var across := track.path.loop_across(1)
	var definition := track.definition
	for degrees: float in [45.0, 135.0, 225.0, 315.0]:
		var frame := track.path.frame_at(span.x + (span.y - span.x) * degrees / 360.0)
		for side: float in [-1.0, 1.0]:
			var from := frame.origin + frame.basis.y * 0.6
			# Off to the side, a little off a sample, toward the rail.
			var to := from + across.normalized() * side * (absf(track.wall_offsets().y) + 2.0)
			var hit := _ray(track, from, to)
			assert_false(hit.is_empty(), "a rail at %d°, side %d" % [degrees, side])
			if not hit.is_empty():
				var gap := (hit["position"] as Vector3 - from).length()
				assert_almost_eq(gap, absf(track.wall_offsets().x) / cos(TrackPath.loop_tilt(RADIUS, SHIFT)),
						0.05, "at the shoulder's edge")
				assert_eq(String((hit["collider"] as Node).name), "Rails")
	assert_gt(definition.wall_height, 0.6, "taller than where the rays look")


func test_plain_circuits_have_no_road_that_holds() -> void:
	for file: String in ["res://tracks/circuit_gris.tres", "res://tracks/circuit_angles.tres",
			"res://tracks/circuit_limites.tres"]:
		var track := Track.new()
		track.definition = load(file) as TrackDef
		track.build()
		for child: Node in track.get_children():
			var body := child as TrackSurface
			assert_false(body != null and body.sticky, "%s: %s" % [file, child.name])
		track.free()


# --- Karts ---------------------------------------------------------------------

func test_a_kart_goes_round_the_loop_without_steering_and_out_in_the_middle() -> void:
	var track := await _built_track()
	var path := track.path
	var span := path.segment_range(1)
	var kart := Lab.spawn_at(track, path.frame_at(span.x - 80.0))
	var air := 0
	var lowest_up := 1.0
	var place := span.x - 80.0
	var out := INF
	for tick: int in Simulation.ticks(12.0):
		kart.simulate(KartInput.create(1.0, 0.0, 0.0))
		place = path.closest_distance(kart.global_position)
		if place > span.x + 1.0 and place < span.y - 1.0:
			if not kart.is_grounded():
				air += 1
			lowest_up = minf(lowest_up, kart.global_basis.y.y)
		if place > span.y + 20.0:
			out = path.lateral_offset(kart.global_position, place)
			break
	gut.p("out %.2f m from the middle of the lane" % out)
	assert_eq(air, 0, "on its road all round")
	assert_lt(lowest_up, -0.99, "upside down at the top")
	assert_lt(absf(out), 0.25, "out in the middle of the lane beside, without steering")
	assert_almost_eq(Lab.forward_of(kart).dot(Vector3.FORWARD), 1.0, 1e-3, "heading on north")


func test_a_kart_holds_to_the_wall_at_ninety_degrees() -> void:
	var track := await _built_track()
	var path := track.path
	var span := path.segment_range(5)
	var start := (span.x + span.y) * 0.5 - 25.0
	var kart := Lab.spawn_at(track, path.frame_at(start))
	kart.state.velocity = -path.frame_at(start).basis.z * 22.0
	var place := start
	var held := 0
	var worst := 0.0
	var ticks := Simulation.ticks(2.0)
	for tick: int in ticks:
		var aim := path.frame_at(place + 12.0).origin
		kart.simulate(KartInput.create(1.0, Lab.steer_in_plane(kart, aim), 0.0))
		place = path.closest_distance(kart.global_position)
		if kart.is_grounded():
			held += 1
		worst = maxf(worst, absf(path.lateral_offset(kart.global_position, place)))
	gut.p("held %d of %d ticks, at most %.2f m from the middle, %.1f m/s" % [held, ticks, worst,
			kart.get_forward_speed()])
	assert_eq(held, ticks, "on the wall all along")
	assert_lt(worst, 1.0, "without sliding down it")
	assert_lt(absf(kart.global_basis.y.y), 0.2, "lying on the wall")
	assert_gt(place, start + 40.0, "and along it")


func _ray(track: Track, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	query.hit_back_faces = false
	return track.get_world_3d().direct_space_state.intersect_ray(query)
