extends GutTest
## The circuit that tries out the angles (docs/conception/circuits.md, §5.1,
## the circuit des limites, part 1): roads that climb and lean, banked turns
## at 30°, 50° and 70°. What its layout offers, what its collision says, a lap
## on the test autopilot and races of bots.

const Lab := preload("res://tests/support/driving_lab.gd")
const Builder := preload("res://tests/support/track_builder.gd")
const Races := preload("res://tests/support/race_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_angles.tres")
const GREY: TrackDef = preload("res://tracks/circuit_gris.tres")
const BANKS: Array[float] = [30.0, 50.0, 70.0]

var _race: Races.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _built_track() -> Track:
	var track := Track.new()
	track.definition = DEFINITION
	add_child_autofree(track)
	if track.path == null:
		track.build()
	await wait_physics_frames(2)
	return track


## Index of the segment leaning `bank` degrees.
func _banked_segment(bank: float) -> int:
	for i: int in DEFINITION.segments.size():
		if DEFINITION.segments[i].bank == bank:
			return i
	return -1


## What the karts' ground rays find under `point`: body name and normal.
func _ground_under(track: Track, point: Vector3, down: Vector3 = Vector3.DOWN) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(point - down * 5.0, point + down * 5.0,
			PhysicsLayers.WORLD)
	query.hit_back_faces = false
	var hit := track.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {"name": "", "normal": Vector3.ZERO}
	return {"name": String((hit["collider"] as Node).name), "normal": hit["normal"]}


# --- Layout --------------------------------------------------------------------

func test_layout_closes_on_itself_heights_and_leans_included() -> void:
	var path := TrackPath.of(DEFINITION)
	var start := path.frame_at(0.0)
	var end := path.end_frame()
	assert_almost_eq(end.origin.distance_to(start.origin), 0.0, 1e-3, "the last turn ends at the start, at its height")
	assert_almost_eq(end.basis.x.distance_to(start.basis.x), 0.0, 1e-5, "leaning as it started")
	assert_almost_eq(end.basis.y.distance_to(start.basis.y), 0.0, 1e-5, "leaning as it started")


func test_layout_has_what_the_angles_test_needs() -> void:
	var banks: Array[float] = []
	var climbs := 0
	var descents := 0
	var steepest := 0.0
	var rise := 0.0
	for segment: TrackSegment in DEFINITION.segments:
		if segment.bank != 0.0:
			banks.append(segment.bank)
			assert_true(segment.is_arc(), "%s: only turns lean" % segment.label)
			assert_eq(signf(segment.bank), signf(segment.angle), "%s: leans into the turn" % segment.label)
		climbs += 1 if segment.rise > 0.0 else 0
		descents += 1 if segment.rise < 0.0 else 0
		steepest = maxf(steepest, absf(segment.grade()))
		rise += segment.rise
	assert_eq(banks, BANKS, "turns leaning 30°, 50° and 70°, in that order")
	assert_gte(climbs, 2, "climbs")
	assert_gte(descents, 2, "and descents")
	assert_gt(steepest, 0.2, "one of them steep")
	assert_eq(rise, 0.0, "back down to where it started")
	var grey_length := TrackPath.of(GREY).total_length
	var length := TrackPath.of(DEFINITION).total_length
	gut.p("Essai des angles : %.0f m par tour (circuit gris : %.0f m)" % [length, grey_length])
	assert_gt(length, grey_length * 1.5, "much longer than the grey circuit")


func test_road_never_dips_into_the_ground_and_never_jumps() -> void:
	var path := TrackPath.of(DEFINITION)
	var half := DEFINITION.road_width * 0.5
	var lowest := INF
	var biggest_step := 0.0
	var biggest_twist := 0.0
	var previous := path.frame_at(0.0)
	var along := 0.25
	while along <= path.total_length:
		var frame := path.frame_at(along)
		lowest = minf(lowest, minf((frame.origin - frame.basis.x * half).y,
				(frame.origin + frame.basis.x * half).y))
		biggest_step = maxf(biggest_step, frame.origin.distance_to(previous.origin))
		biggest_twist = maxf(biggest_twist, frame.basis.y.angle_to(previous.basis.y))
		previous = frame
		along += 0.25
	assert_almost_eq(lowest, 0.0, 1e-3, "the lower edge of the road stays on the ground, never under it")
	assert_lt(biggest_step, 0.3, "no jump in the road over 25 cm")
	assert_lt(rad_to_deg(biggest_twist), 1.5, "no sudden twist over 25 cm")


# --- Collision -----------------------------------------------------------------

func test_banked_turns_lean_as_the_data_says_and_count_as_road() -> void:
	var track: Track = await _built_track()
	var path := track.path
	for bank: float in BANKS:
		var span := path.segment_range(_banked_segment(bank))
		var frame := path.frame_at((span.x + span.y) * 0.5)
		assert_almost_eq(rad_to_deg(frame.basis.y.angle_to(Vector3.UP)), bank, 0.5,
				"%d°: the frame leans that much" % bank)
		for offset: float in [-5.0, 0.0, 5.0]:
			var found := _ground_under(track, frame.origin + frame.basis.x * offset, -frame.basis.y)
			assert_eq(found["name"], "Route", "%d°, %.0f m across: road under the kart" % [bank, offset])
			var normal: Vector3 = found["normal"]
			assert_almost_eq(rad_to_deg(normal.angle_to(Vector3.UP)), bank, 1.0,
					"%d°: the road's surface leans that much" % bank)
		var outside := frame.origin - frame.basis.x * path.inside_side() * (DEFINITION.road_width * 0.5 + 2.5)
		assert_eq(_ground_under(track, outside, -frame.basis.y)["name"], "Herbe",
				"%d°: a grass verge out to the wall" % bank)
	var stats := KartStats.new()
	assert_gt(stats.max_ground_angle, 70.0 + 2.0, "a kart takes the 70° turn for road, not for a wall")


func test_bots_know_how_much_each_turn_leans() -> void:
	var track: Track = await _built_track()
	var line := RacingLine.lines_of(track)[0]
	var leans: Array[float] = []
	for turn: int in line.turn_leans.size():
		leans.append(roundf(rad_to_deg(line.turn_leans[turn])))
	leans.sort()
	assert_eq(leans, [0.0, 30.0, 50.0, 70.0] as Array[float], "the flat turn, and 30°, 50° and 70°")
	for i: int in line.points.size():
		assert_almost_eq(line.rights[i].dot(Vector3(line.tangents[i].x, 0.0, line.tangents[i].z)), 0.0, 1e-5)


func test_the_raised_stretches_stand_on_embankments() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var space := track.get_world_3d().direct_space_state
	var top := path.segment_range(4)
	var frame := path.frame_at((top.x + top.y) * 0.5)
	assert_almost_eq(frame.origin.y, DEFINITION.segments[3].rise, 0.01, "the top of the hill is up there")
	assert_eq(_ground_under(track, frame.origin)["name"], "Route")
	assert_eq(_ground_under(track, frame.origin - frame.basis.x * path.inside_side() * 9.0)["name"], "Herbe",
			"a verge out to the wall")
	# From the inside grass, the side of the embankment is a wall.
	var inward := frame.basis.x * path.inside_side()
	var eye := Vector3(frame.origin.x, 0.6, frame.origin.z) + inward * 15.0
	var query := PhysicsRayQueryParameters3D.create(eye, eye - inward * 15.0, PhysicsLayers.WORLD)
	var hit := space.intersect_ray(query)
	assert_false(hit.is_empty(), "the embankment's side stops a kart on the grass")
	if not hit.is_empty():
		assert_eq(String((hit["collider"] as Node).name), "Murs")
		var normal: Vector3 = hit["normal"]
		assert_almost_eq(normal.y, 0.0, 1e-3, "and it is sheer")


func test_grid_and_boxes_sit_on_the_road() -> void:
	var track: Track = await _built_track()
	for slot: int in 12:
		var start := track.grid_transform(slot)
		assert_eq(_ground_under(track, start.origin)["name"], "Route", "slot %d on the road" % slot)
		assert_almost_eq(start.basis.y.distance_to(Vector3.UP), 0.0, 1e-6, "slot %d flat" % slot)
	var positions := track.item_box_positions(RaceItems.BOX_HEIGHT)
	assert_eq(positions.size(), DEFINITION.item_rows.size() * DEFINITION.item_row_boxes)
	for position: Vector3 in positions:
		var found := _ground_under(track, position - Vector3.UP * RaceItems.BOX_HEIGHT)
		assert_eq(found["name"], "Route", "every box floats over the road")


# --- Driving -------------------------------------------------------------------

## A kart on a long slab leaning `angle` degrees across (its right side
## lower), pointing along it.
func _kart_on_leaning_slab(angle: float) -> Kart:
	var world := Node3D.new()
	add_child_autofree(world)
	var lean := Basis(Vector3.FORWARD, deg_to_rad(angle))
	Builder.box(world, Vector3(60.0, 2.0, 600.0), lean * Vector3.DOWN, null, lean)
	await wait_physics_frames(2)
	return Lab.spawn_at(world, Transform3D(lean, Vector3(0.0, 0.0, 250.0)))


func test_a_leaning_road_holds_a_fast_kart_and_lets_a_stopped_one_slide_down() -> void:
	var kart: Kart = await _kart_on_leaning_slab(70.0)
	var across := kart.global_basis.x
	var start := kart.global_position
	Lab.run(kart, KartInput.new(), Simulation.ticks(2.0))
	var slid := (kart.global_position - start).dot(across)
	gut.p("À l'arrêt sur une route penchée à 70° : %.1f m vers le bas en 2 s" % slid)
	assert_true(kart.is_grounded(), "still on its wheels")
	assert_gt(slid, 0.5, "stopped, the kart slides down the lean")
	assert_lt(slid, 5.0, "slowly: the tyres still grip")

	kart = await _kart_on_leaning_slab(70.0)
	across = kart.global_basis.x
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(2.0))
	assert_gt(kart.get_forward_speed(), kart.stats.lean_hold_speed, "up to speed")
	var from := kart.global_position
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(2.0))
	var drift := (kart.global_position - from).dot(across)
	gut.p("Lancé sur la même route : %.2f m vers le bas en 2 s" % drift)
	assert_true(kart.is_grounded(), "on its wheels")
	assert_almost_eq(drift, 0.0, 0.2, "going fast, the lean no longer pulls it down")


func test_a_kart_laps_the_circuit_on_autopilot_and_holds_every_banked_turn() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var kart := Lab.spawn_at(track, track.grid_transform(0))
	var distance := path.closest_distance(kart.global_position)
	var progress := 0.0
	var ticks := 0
	var widest := 0.0
	var airborne_in_turns := 0
	var stats_by_bank := {}
	for bank: float in BANKS:
		stats_by_bank[bank] = {"ticks": 0, "grounded": 0, "fastest": 0.0, "inward": 0.0}
	while progress < path.total_length and ticks < 5400:
		kart.simulate(Lab.autopilot(kart, path, distance))
		ticks += 1
		var now := path.closest_distance(kart.global_position)
		progress += wrapf(now - distance, -path.total_length * 0.5, path.total_length * 0.5)
		distance = now
		var offset := path.lateral_offset(kart.global_position, distance)
		widest = maxf(widest, absf(offset))
		for bank: float in BANKS:
			var span := path.segment_range(_banked_segment(bank))
			if distance > span.x and distance < span.y:
				var seen: Dictionary = stats_by_bank[bank]
				seen["ticks"] += 1
				seen["grounded"] += 1 if kart.is_grounded() else 0
				seen["fastest"] = maxf(seen["fastest"], kart.get_forward_speed())
				seen["inward"] = maxf(seen["inward"], offset * path.inside_side())
				airborne_in_turns += 0 if kart.is_grounded() else 1
	gut.p("Tour de l'essai des angles en pilote automatique : %.1f s, écart le plus grand %.1f m"
			% [ticks * Simulation.DT, widest])
	for bank: float in BANKS:
		var seen: Dictionary = stats_by_bank[bank]
		gut.p("  virage à %d° : %d ticks, au sol %d, %.1f m/s au plus, %.1f m vers l'intérieur au plus"
				% [bank, seen["ticks"], seen["grounded"], seen["fastest"], seen["inward"]])
		assert_gt(seen["ticks"], 0, "%d°: driven through" % bank)
		assert_eq(seen["grounded"], seen["ticks"], "%d°: wheels on the road all the way" % bank)
	assert_gte(progress, path.total_length, "a full lap")
	assert_lt(widest, DEFINITION.road_width * 0.5 + 1.0, "staying on the road")
