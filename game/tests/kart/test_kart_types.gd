extends GutTest
## The four kart types (docs §5.2): valid stats matching the unchanged
## Équilibré defaults, distinct balanced strengths and weaknesses on track, and
## per-type visual silhouettes with grounded wheels.

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

const EQUILIBRE: KartStats = preload("res://kart/stats/equilibre.tres")
const VITESSE: KartStats = preload("res://kart/stats/vitesse.tres")
const ACCELERATION: KartStats = preload("res://kart/stats/acceleration.tres")
const MANIABILITE: KartStats = preload("res://kart/stats/maniabilite.tres")
const ALL_TYPES: Array[KartStats] = [EQUILIBRE, VITESSE, ACCELERATION, MANIABILITE]

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)


func _settle() -> void:
	await wait_physics_frames(2)


func _ticks_to_speed(stats: KartStats, target_speed: float) -> int:
	var kart := Lab.spawn(_world, Vector3.ZERO, 0.0, stats)
	var throttle := KartInput.create(1.0, 0.0, 0.0)
	for tick: int in 600:
		kart.simulate(throttle)
		if kart.get_forward_speed() >= target_speed:
			kart.free()
			return tick + 1
	kart.free()
	return 601


func _drift_turn(stats: KartStats, ticks: int) -> float:
	var kart := Lab.spawn(_world, Vector3.ZERO, 0.0, stats)
	var state := kart.capture_state()
	state.velocity = Vector3(0.0, 0.0, -22.0)
	kart.restore_state(state)
	# Enter a right drift within the entry window, then steer inside the curve.
	kart.simulate(KartInput.create(1.0, 0.0, 0.5, true))
	var turned := Lab.run_and_measure_turn(kart, KartInput.create(1.0, 0.0, 1.0, true), ticks)
	kart.free()
	return turned


func test_all_four_types_load_with_distinct_names_and_equilibre_matches_defaults() -> void:
	var baseline := KartStats.new()
	var seen_names: Array[String] = []
	for stats: KartStats in ALL_TYPES:
		assert_not_null(stats)
		assert_ne(stats.display_name, "")
		assert_ne(stats.description, "")
		assert_false(seen_names.has(stats.display_name), "unique display name: %s" % stats.display_name)
		seen_names.append(stats.display_name)
		assert_eq(stats.chassis_size, baseline.chassis_size, "physical chassis unchanged for %s" % stats.display_name)
		# Even steering away from the drift direction must keep turning toward the drift.
		assert_gt(stats.drift_turn_rate - stats.drift_steer_range, 0.0,
				"outward drift stays positive for %s" % stats.display_name)
	assert_eq(EQUILIBRE.display_name, "Équilibré")
	assert_eq(EQUILIBRE.max_speed, baseline.max_speed)
	assert_eq(EQUILIBRE.acceleration, baseline.acceleration)
	assert_eq(EQUILIBRE.turn_rate, baseline.turn_rate)
	assert_eq(EQUILIBRE.weight, baseline.weight)
	assert_eq(EQUILIBRE.drift_turn_rate, baseline.drift_turn_rate)
	assert_eq(EQUILIBRE.drift_entry_nose_share, baseline.drift_entry_nose_share)


func test_types_have_balanced_tradeoffs_no_type_dominates_everywhere() -> void:
	# Vitesse: fastest top speed & heaviest, but slowest launch and widest steering.
	assert_gt(VITESSE.max_speed, EQUILIBRE.max_speed)
	assert_gt(EQUILIBRE.max_speed, ACCELERATION.max_speed)
	assert_gt(VITESSE.weight, EQUILIBRE.weight)
	assert_lt(VITESSE.acceleration, EQUILIBRE.acceleration)
	assert_lt(VITESSE.turn_rate, EQUILIBRE.turn_rate)
	# Accélération: fastest launch & fastest mini-turbo charges, but light and slower max speed.
	assert_gt(ACCELERATION.acceleration, MANIABILITE.acceleration)
	assert_gt(ACCELERATION.acceleration, EQUILIBRE.acceleration)
	assert_lt(ACCELERATION.drift_level_1_charge, EQUILIBRE.drift_level_1_charge)
	assert_gt(ACCELERATION.mini_turbo_3_duration, EQUILIBRE.mini_turbo_3_duration)
	assert_lt(ACCELERATION.weight, EQUILIBRE.weight)
	# Maniabilité: highest grip, turning & drift tightness, lower top speed & lighter weight.
	assert_gt(MANIABILITE.turn_rate, ACCELERATION.turn_rate)
	assert_gt(MANIABILITE.max_grip, EQUILIBRE.max_grip)
	assert_gt(MANIABILITE.drift_turn_rate, EQUILIBRE.drift_turn_rate)
	assert_lt(MANIABILITE.drift_drag, EQUILIBRE.drift_drag)
	assert_lt(MANIABILITE.max_speed, EQUILIBRE.max_speed)
	assert_lt(MANIABILITE.weight, EQUILIBRE.weight)


func test_straight_top_speed_and_acceleration_differ_meaningfully_on_track() -> void:
	Track.ground(_world)
	await _settle()
	var speeds: Dictionary[String, float] = {}
	var throttle := KartInput.create(1.0, 0.0, 0.0)
	for stats: KartStats in ALL_TYPES:
		var kart := Lab.spawn(_world, Vector3.ZERO, 0.0, stats)
		Lab.run(kart, throttle, 480)
		speeds[stats.display_name] = kart.get_forward_speed()
		kart.free()
	assert_gt(speeds["Vitesse"], speeds["Équilibré"] + 2.0, "Vitesse clearly pulls ahead on a straight")
	assert_gt(speeds["Équilibré"], speeds["Accélération"] + 1.0)
	assert_gt(speeds["Équilibré"], speeds["Maniabilité"] + 1.0)

	var ticks_accel := _ticks_to_speed(ACCELERATION, 20.0)
	var ticks_mani := _ticks_to_speed(MANIABILITE, 20.0)
	var ticks_eq := _ticks_to_speed(EQUILIBRE, 20.0)
	var ticks_vit := _ticks_to_speed(VITESSE, 20.0)
	assert_lt(ticks_accel, ticks_mani, "Accélération reaches 20 m/s quickest")
	assert_lt(ticks_eq, ticks_vit, "Vitesse takes noticeably longer to get up to speed")


func test_steering_and_drift_turn_tighter_with_maniabilite_than_equilibre_and_vitesse() -> void:
	Track.ground(_world)
	await _settle()
	var grip_radii: Dictionary[String, float] = {}
	for stats: KartStats in [VITESSE, EQUILIBRE, MANIABILITE]:
		var kart := Lab.spawn(_world, Vector3.ZERO, 0.0, stats)
		var state := kart.capture_state()
		state.velocity = Vector3(0.0, 0.0, -23.0)
		kart.restore_state(state)
		var steering := KartInput.create(1.0, 0.0, 1.0)
		Lab.run(kart, steering, 60)
		var start := kart.global_position
		Lab.run(kart, steering, 30)
		var middle := kart.global_position - start
		Lab.run(kart, steering, 30)
		var end := kart.global_position - start
		# Radius of the circle through the three sampled points of the trajectory.
		grip_radii[stats.display_name] = middle.length() * end.length() * middle.distance_to(end) \
				/ (2.0 * absf(middle.cross(end).y))
		kart.free()
	assert_lt(grip_radii["Maniabilité"], grip_radii["Équilibré"] - 1.0,
			"Maniabilité carves a smaller circle without drifting")
	assert_lt(grip_radii["Équilibré"], grip_radii["Vitesse"] - 1.0,
			"Vitesse turns wider at high speed")

	var drift_mani := _drift_turn(MANIABILITE, 60)
	var drift_eq := _drift_turn(EQUILIBRE, 60)
	var drift_vit := _drift_turn(VITESSE, 60)
	assert_gt(drift_mani, drift_eq + 0.15, "Maniabilité drifts tighter")
	assert_gt(drift_eq, drift_vit + 0.1, "Vitesse drifts wider")


func test_all_types_enter_drift_nose_inward_without_swinging_outward() -> void:
	Track.ground(_world)
	await _settle()
	for i: int in ALL_TYPES.size():
		var stats := ALL_TYPES[i]
		var kart := Lab.spawn(_world, Vector3(i * 60.0 - 90.0, 0.0, 0.0), 0.0, stats)
		Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), 420)
		var start_pos := kart.global_position
		var start_heading := Lab.heading_of(kart)
		var max_left := 0.0
		var nose_at_02s := 0.0
		var ticks_02s := Simulation.ticks(0.2)
		for tick: int in Simulation.ticks(0.5):
			kart.simulate(KartInput.create(1.0, 0.0, 1.0, true))
			max_left = maxf(max_left, start_pos.x - kart.global_position.x)
			if tick + 1 == ticks_02s:
				nose_at_02s = wrapf(Lab.heading_of(kart) - start_heading, -PI, PI)
		assert_lt(max_left, 0.25, "no outward swing for %s" % stats.display_name)
		assert_gte(nose_at_02s, deg_to_rad(stats.drift_slip_angle) * 0.7,
				"nose turns inward at 0.2 s for %s" % stats.display_name)
		kart.free()


func test_heavy_vitesse_pushes_light_acceleration_harder_in_contacts() -> void:
	Track.ground(_world)
	await _settle()
	var heavy := Lab.spawn(_world, Vector3(-0.475, 0.0, 0.0), 0.0, VITESSE)
	var light := Lab.spawn(_world, Vector3(0.475, 0.0, 0.0), 0.0, ACCELERATION)
	var frames_zero: Array[KartInput] = []
	for i: int in 30:
		frames_zero.append(KartInput.new())
	var slots: Array[PlayerSlot] = [
		PlayerSlot.new(0, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames_zero)),
		PlayerSlot.new(1, PlayerSlot.Kind.BOT, ReplayInputSource.new(frames_zero)),
	]
	var manager: RaceManager = autofree(RaceManager.new())
	manager.setup(0, slots)
	manager.set_karts([heavy, light] as Array[Kart])
	manager.step()
	var heavy_push := absf(heavy.global_position.x - (-0.475))
	var light_push := absf(light.global_position.x - 0.475)
	assert_gt(light_push, heavy_push * 1.6, "lighter Accélération absorbs more of the push")


func test_visuals_differ_by_type_while_wheels_stay_grounded() -> void:
	var expected_bottom := -EQUILIBRE.chassis_size.y * 0.5 - KartVisual.WHEEL_RADIUS
	var body_sizes: Array[Vector3] = []
	for stats: KartStats in ALL_TYPES:
		var kart := Lab.spawn(_world, Vector3.ZERO, 0.0, stats)
		var visual := KartVisual.new()
		kart.add_child(visual)
		var body := visual.get_child(0) as Node3D
		var chassis := body.get_child(0) as MeshInstance3D
		body_sizes.append((chassis.mesh as BoxMesh).size)
		var wing := body.get_child(3) as MeshInstance3D
		var mat := wing.material_override as StandardMaterial3D
		assert_eq(mat.albedo_color, stats.visual_trim_color)
		# Child 1..4 of KartVisual are wheel steering pivots; their lowest edge touches y = expected_bottom.
		var steer := visual.get_child(1) as Node3D
		var spin := steer.get_child(0) as Node3D
		var cyl := (spin.get_child(0) as MeshInstance3D).mesh as CylinderMesh
		assert_almost_eq(steer.position.y - cyl.top_radius, expected_bottom, 1e-4,
				"wheels stay flush on the ground for %s" % stats.display_name)
		kart.free()
	assert_gt(body_sizes[1].z, body_sizes[0].z, "Vitesse looks longer than Équilibré")
	assert_lt(body_sizes[2].z, body_sizes[0].z, "Accélération looks more compact lengthwise")
	assert_lt(body_sizes[3].x, body_sizes[0].x, "Maniabilité looks narrower than Équilibré")
