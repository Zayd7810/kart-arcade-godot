extends GutTest
## The chase camera, driven frame by frame next to a kart stepped by hand.

const Builder := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")
const LOOPING: TrackDef = preload("res://tracks/essai_looping.tres")
const ANGLES: TrackDef = preload("res://tracks/circuit_angles.tres")


## Drives a kart into a right drift and returns, once the slide has settled,
## the angle in degrees between the camera's view and the kart's nose.
func _view_off_nose_in_a_drift(follows_motion: bool) -> float:
	var world := Node3D.new()
	add_child_autofree(world)
	Builder.ground(world)
	await wait_physics_frames(2)
	var kart := Lab.spawn(world)
	var camera := ChaseCamera.new()
	camera.target = kart
	camera.follows_motion = follows_motion
	world.add_child(camera)
	var inputs: Array[KartInput] = []
	for i: int in 180:
		inputs.append(KartInput.create(1.0, 0.0, 0.0))
	for i: int in 90:
		inputs.append(KartInput.create(1.0, 0.0, 1.0, true))
	for input: KartInput in inputs:
		kart.simulate(input)
		camera._process(Simulation.DT)
	var view := -camera.global_basis.z
	var nose := -kart.global_basis.z
	return rad_to_deg(Vector3(view.x, 0.0, view.z).angle_to(Vector3(nose.x, 0.0, nose.z)))


func test_the_camera_can_follow_the_motion_or_the_nose() -> void:
	var following_motion: float = await _view_off_nose_in_a_drift(true)
	var following_nose: float = await _view_off_nose_in_a_drift(false)
	assert_gt(following_motion, following_nose + 5.0,
			"in a drift, following the motion shows the kart side-on, following the nose does not")


func test_the_camera_keeps_its_view_off_the_holding_banks() -> void:
	for definition: TrackDef in [LOOPING, ANGLES]:
		var track := Track.new()
		track.definition = definition
		add_child(track)
		var kart := Lab.spawn_at(track, track.path.frame_at(0.0))
		var camera := _camera_for(kart, track)
		var level := _camera_for(kart, null)
		await wait_physics_frames(2)
		for i: int in track.path.segment_count():
			if track.path.holds(i) and not track.path.is_loop(i):
				continue
			var span := track.path.segment_range(i)
			var frame := track.path.frame_at((span.x + span.y) * 0.5)
			kart.place(Transform3D(frame.basis, frame.origin + frame.basis.y * kart.rest_height()))
			for view: ChaseCamera in [camera, level]:
				view.snap()
				view._process(Simulation.DT)
			assert_eq(camera.global_transform, level.global_transform, definition.segments[i].label)
		track.free()


func test_the_camera_sees_more_of_the_overhang_from_above_its_road_plane() -> void:
	var track := Track.new()
	track.definition = LOOPING
	add_child_autofree(track)
	var span := track.path.segment_range(4)
	var road := track.path.frame_at((span.x + span.y) * 0.5)
	assert_almost_eq(rad_to_deg(Vector3.UP.angle_to(road.basis.y)), 105.0, 0.01)
	var kart := Lab.spawn_at(track, road)
	var camera := _camera_for(kart, track)
	var level := _camera_for(kart, null)
	await wait_physics_frames(2)
	for view: ChaseCamera in [camera, level]:
		view._process(Simulation.DT)
	var before := _angle_above_road(level, road)
	var after := _angle_above_road(camera, road)
	gut.p("Angle au-dessus de la route du surplomb : %.1f° → %.1f°" % [before, after])
	assert_gt(after, 15.0, "looks down onto the road")
	assert_gt(after - before, 10.0, "the road is seen at least 10 degrees less edge-on")


func _camera_for(kart: Kart, track: Track) -> ChaseCamera:
	var camera := ChaseCamera.new()
	camera.target = kart
	camera.track = track
	kart.get_parent().add_child(camera)
	camera.set_process(false)
	return camera


func _angle_above_road(camera: ChaseCamera, road: Transform3D) -> float:
	var to_camera := (camera.global_position - road.origin).normalized()
	return rad_to_deg(asin(clampf(to_camera.dot(road.basis.y), -1.0, 1.0)))


# --- Never through the track (limits circuit, part 2, piece 7b) ---------------

const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")
const Races := preload("res://tests/support/race_lab.gd")


func test_a_wall_between_the_kart_and_the_camera_brings_it_in_front_of_the_wall() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	Builder.ground(world)
	Builder.box(world, Vector3(10.0, 6.0, 1.0), Vector3(0.0, 3.0, 5.0))
	await wait_physics_frames(2)
	var camera := ChaseCamera.new()
	world.add_child(camera)
	var pivot := Vector3(0.0, 1.0, 0.0)
	var behind_the_wall := Vector3(0.0, 2.0, 10.0)
	var placed := camera.clear_view(pivot, behind_the_wall)
	assert_almost_eq(placed.z, 4.5 - ChaseCamera.CLEARANCE, 0.05, "short of the wall's face, by the gap")
	assert_almost_eq(placed.x, 0.0, 0.01, "on the line from the kart")
	var clear := Vector3(0.0, 2.0, -6.0)
	assert_eq(camera.clear_view(pivot, clear), clear, "nothing in the way: where it wanted to be")
	var right_behind := camera.clear_view(Vector3(0.0, 1.0, 4.4), Vector3(0.0, 1.0, 12.0))
	assert_almost_eq(right_behind.distance_to(Vector3(0.0, 1.0, 4.4)), ChaseCamera.MIN_ARM, 0.01,
			"a kart against the wall: the camera keeps its least distance")


func test_the_camera_keeps_out_of_a_ball_unless_the_ball_is_on_the_kart() -> void:
	var centre := Vector3(0.0, 1.0, 6.0)
	var pivot := Vector3(0.0, 1.0, 0.0)
	var inside := ChaseCamera._out_of_ball(Vector3(0.5, 1.0, 6.0), pivot, centre, 1.2)
	assert_almost_eq(inside.distance_to(centre), 1.2 + ChaseCamera.CLEARANCE, 0.001, "pushed out, by the gap")
	assert_gt(inside.x, 0.0, "straight out, on its side")
	var outside := Vector3(0.0, 1.0, 9.0)
	assert_eq(ChaseCamera._out_of_ball(outside, pivot, centre, 1.2), outside, "away from the ball: untouched")
	var on_kart := Vector3(0.0, 1.5, 6.5)
	assert_eq(ChaseCamera._out_of_ball(on_kart, Vector3(0.0, 1.0, 6.3), centre, 1.2), on_kart,
			"the ball hitting the kart: nothing to keep out of")


## Bots race the limits circuit, two cameras behind each: the default one and
## the farthest, lowest one the settings allow. Neither ever shows its kart
## through the road, the bridge, a wall or a banked turn, nor sits inside the
## pendulum's ball. Without the fix, the far low one went up to 10 m into the
## road (steep descent, ramp, 70° turn), and the ball held a camera 5 to 10
## frames a race.
func test_on_the_limits_circuit_the_camera_never_looks_through_anything() -> void:
	var race := Races.build(self, Races.bots(8, Races.EASY), 3, null, LIMITS)
	await wait_physics_frames(2)
	var cameras: Array[ChaseCamera] = []
	for kart: Kart in race.karts:
		for setting: Vector2 in [Vector2(6.5, 2.6), Vector2(14.0, 0.5)]:
			var camera := ChaseCamera.new()
			camera.target = kart
			camera.track = race.track
			camera.distance = setting.x
			camera.height = setting.y
			race.world.add_child(camera)
			cameras.append(camera)
	var space := race.track.get_world_3d().direct_space_state
	var radius := LIMITS.obstacles[0].ball_radius
	var hidden := 0
	var in_ball := 0
	var near_ball := 0
	race.manager.start_race(1)
	while race.manager.phase != RaceManager.Phase.FINISHED and race.manager.tick < Simulation.ticks(160.0):
		race.manager.step()
		for camera: ChaseCamera in cameras:
			camera._process(Simulation.DT)
			if race.manager.tick < Simulation.ticks(3.5):
				continue
			var kart := camera.target
			var pivot := kart.global_position + kart.global_basis.y.normalized() * ChaseCamera.PIVOT_HEIGHT
			var query := PhysicsRayQueryParameters3D.create(pivot, camera.global_position, PhysicsLayers.WORLD)
			if not space.intersect_ray(query).is_empty():
				hidden += 1
			var apart := race.track.ball_centre(0).distance_to(camera.global_position)
			if apart < radius + 0.05:
				in_ball += 1
			if apart < radius + 2.0:
				near_ball += 1
	var finished := race.manager.phase == RaceManager.Phase.FINISHED
	race.dispose()
	assert_true(finished, "every bot finished")
	assert_gt(near_ball, 0, "the cameras did come by the ball")
	assert_eq(hidden, 0, "never through the road, the bridge or a wall")
	assert_eq(in_ball, 0, "never inside the ball")


# --- Fixed distance, boost pullback, speed FOV --------------------------------


func _spawn_flat_chase() -> ChaseCamera:
	var world := Node3D.new()
	add_child_autofree(world)
	Builder.ground(world)
	await wait_physics_frames(2)
	var kart := Lab.spawn(world)
	var camera := ChaseCamera.new()
	camera.target = kart
	world.add_child(camera)
	camera.set_process(false)
	return camera


func _step(kart: Kart, camera: ChaseCamera, input: KartInput, ticks: int) -> void:
	for tick: int in ticks:
		kart.simulate(input)
		camera._process(Simulation.DT)


func _horizontal_distance(camera: ChaseCamera, kart: Kart) -> float:
	var gap := camera.global_position - kart.global_position
	return Vector2(gap.x, gap.z).length()


func test_in_normal_driving_the_camera_keeps_a_fixed_distance_at_any_speed() -> void:
	var camera: ChaseCamera = await _spawn_flat_chase()
	var kart := camera.target
	var throttle := KartInput.create(1.0, 0.0, 0.0)
	var low_speed_distance := 0.0
	var max_gap := 0.0
	for tick: int in 300:
		kart.simulate(throttle)
		camera._process(Simulation.DT)
		var gap := _horizontal_distance(camera, kart)
		max_gap = maxf(max_gap, absf(gap - camera.distance))
		if tick == 29:
			low_speed_distance = gap
	var top_speed_distance := _horizontal_distance(camera, kart)
	assert_false(kart.is_boosting(), "no boost during straight run")
	assert_gt(kart.get_forward_speed(), kart.stats.max_speed - 0.5, "reached top speed")
	assert_lt(max_gap, 0.3, "horizontal distance stays within 0.3 m of camera.distance")
	assert_almost_eq(top_speed_distance, low_speed_distance, 0.3,
			"top-speed distance matches low-speed distance")


func test_during_a_boost_the_camera_pulls_back_then_returns() -> void:
	var camera: ChaseCamera = await _spawn_flat_chase()
	var kart := camera.target
	var throttle := KartInput.create(1.0, 0.0, 0.0)
	_step(kart, camera, throttle, 300)

	kart.add_boost(Simulation.ticks(1.2))
	_step(kart, camera, throttle, Simulation.ticks(1.0))
	assert_true(kart.is_boosting(), "still boosting after one second")
	assert_gt(_horizontal_distance(camera, kart), camera.distance + 1.2,
			"pulls back past distance + 1.2 m during a boost")

	while kart.is_boosting():
		kart.simulate(throttle)
		camera._process(Simulation.DT)
	_step(kart, camera, throttle, Simulation.ticks(1.5))
	assert_almost_eq(_horizontal_distance(camera, kart), camera.distance, 0.3,
			"returns within 0.3 m of distance 1.5 s after the boost ends")


func test_field_of_view_widens_with_speed() -> void:
	var camera: ChaseCamera = await _spawn_flat_chase()
	var kart := camera.target
	_step(kart, camera, KartInput.new(), 30)
	assert_almost_eq(camera.fov, camera.base_fov, 0.5, "at standstill, fov stays near base_fov")

	_step(kart, camera, KartInput.create(1.0, 0.0, 0.0), 300)
	assert_false(kart.is_boosting(), "no boost")
	assert_gt(camera.fov, camera.base_fov + 4.0,
			"at full speed without boost, fov widens beyond base_fov + 4")


func test_looking_back_places_camera_ahead_looking_backward_and_snaps_back() -> void:
	var camera: ChaseCamera = await _spawn_flat_chase()
	var kart := camera.target
	camera.snap()
	camera._process(Simulation.DT)
	var normal_pos := camera.global_position
	var nose := -kart.global_basis.z
	assert_lt((normal_pos - kart.global_position).dot(nose), 0.0, "normal view is behind the kart")

	camera.looking_back = true
	camera._process(Simulation.DT)
	var rear_pos := camera.global_position
	var look := -camera.global_basis.z
	assert_gt((rear_pos - kart.global_position).dot(nose), 0.0, "rear view is in front of the kart")
	assert_lt(look.dot(nose), -0.7, "rear view looks back along the road")

	camera.looking_back = false
	camera._process(Simulation.DT)
	assert_almost_eq(camera.global_position.distance_to(normal_pos), 0.0, 0.25, "toggling back snaps cleanly")
