extends GutTest
## The head-on stretch of the circuit des limites (docs/conception/circuits.md,
## §5.1, part 2, piece 3 bis): a dead end driven out and back on the same
## road, a loop at its end to turn round. A piece that drives back over
## another (TrackSegment.retrace), where the race places a kart on a road two
## parts of the track share (from where it was the tick before), what is
## built, a kart put back on the side of the trip it was on, a projectile,
## two karts meeting head-on, and a lap through it all.

const Lab := preload("res://tests/support/driving_lab.gd")
const Races := preload("res://tests/support/race_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_limites.tres")
const GREY: TrackDef = preload("res://tracks/circuit_gris.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
## Segments of the circuit des limites: the way in, the stretch out, the
## loop's three arcs, the stretch back (driving back over the stretch out)
## and the way out.
var WAY_IN: int = _piece("Vers le face-à-face (R30)")
var OUT: int = _piece("Face-à-face (aller)")
var LOOP_FIRST: int = _piece("Raquette : entrée (R25)")
var LOOP_LAST: int = _piece("Raquette : sortie (R25)")
var BACK: int = _piece("Face-à-face (retour)")
var WAY_OUT: int = _piece("Sortie du face-à-face (R30)")


## Index of the segment of the circuit named `label`: found by name, so that
## adding pieces elsewhere on the circuit does not move it.
static func _piece(label: String) -> int:
	for i: int in DEFINITION.segments.size():
		if DEFINITION.segments[i].label == label:
			return i
	push_error("no segment named %s" % label)
	return -1


## Drives its kart round the track with the test autopilot, looking ahead
## along the centre line from where the race places it.
class Pilot:
	extends InputSource

	var race: RaceManager
	var slot: int = 0

	func poll(_tick: int) -> KartInput:
		var kart := race.karts[slot]
		var path := race.track.path
		var along := race.track_distance(slot)
		var speed := kart.get_forward_speed()
		var ahead := path.frame_at(along + 6.0 + 0.45 * maxf(speed, 0.0))
		var steer := Lab.steer_toward(kart, ahead.origin)
		var tightest := path.tightest_radius_between(along, along + 12.0 + speed * 1.2)
		var safe := tightest * kart.stats.turn_rate * kart.stats.high_speed_turn_factor * 0.9
		if speed > safe:
			return KartInput.create(0.0, 1.0 if speed > safe + 1.0 else 0.0, steer)
		return KartInput.create(1.0, 0.0, steer)


## Full throttle, straight ahead.
class Straight:
	extends InputSource

	func poll(_tick: int) -> KartInput:
		return KartInput.create(1.0, 0.0, 0.0)


var _race: Races.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


## Out along a straight, round a loop, back over the straight, round a loop
## at the other end: a closed line that drives its one road both ways.
func _dumbbell() -> TrackPath:
	var segments: Array[TrackSegment] = []
	var straight := TrackSegment.new()
	straight.length = 40.0
	segments.append(straight)
	segments.append_array(_loop_end())
	var back := TrackSegment.new()
	back.retrace = 0
	segments.append(back)
	segments.append_array(_loop_end())
	return TrackPath.new(segments, 14.0)


## Right 60°, left 300°, right 60°: back where it began, heading back.
func _loop_end() -> Array[TrackSegment]:
	var arcs: Array[TrackSegment] = []
	for angle: float in [60.0, -300.0, 60.0]:
		var arc := TrackSegment.new()
		arc.radius = 20.0
		arc.angle = angle
		arcs.append(arc)
	return arcs


## segment_range() is in single precision: distances built on it are good
## to a millimetre.
func _start(path: TrackPath, index: int) -> float:
	return path.segment_range(index).x


func _built_track() -> Track:
	var track := Track.new()
	track.definition = DEFINITION
	add_child_autofree(track)
	if track.path == null:
		track.build()
	await wait_physics_frames(2)
	return track


func _name_hit(track: Track, from: Vector3, to: Vector3) -> String:
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	query.hit_back_faces = false
	var hit := track.get_world_3d().direct_space_state.intersect_ray(query)
	return "" if hit.is_empty() else String((hit["collider"] as Node).name)


## Frames are kept in single precision: equal to a few hundredths of a
## millimetre.
func _assert_turned_round(back: Transform3D, out: Transform3D, what: String) -> void:
	assert_almost_eq(back.origin.distance_to(out.origin), 0.0, 1e-4, what + ": same place")
	assert_almost_eq(back.basis.x.distance_to(-out.basis.x), 0.0, 1e-5, what + ": right turned round")
	assert_almost_eq(back.basis.z.distance_to(-out.basis.z), 0.0, 1e-5, what + ": heading back")
	assert_almost_eq(back.basis.y.distance_to(out.basis.y), 0.0, 1e-5, what + ": same road surface")


## Every joint of `path` is seamless: the line neither jumps nor kinks.
func _assert_seamless(path: TrackPath) -> void:
	for i: int in path.segment_count():
		var joint := path.segment_range(i).x
		var before := path.frame_at(joint - 0.001)
		var after := path.frame_at(joint + 0.001)
		assert_lt(before.origin.distance_to(after.origin), 0.01, "no jump at segment %d" % i)
		assert_lt(before.basis.z.distance_to(after.basis.z), 0.01, "no kink at segment %d" % i)


# --- The centre line ------------------------------------------------------------

func test_a_piece_driven_back_over_another_runs_on_its_road_turned_round() -> void:
	var path := _dumbbell()
	assert_almost_eq(path.end_frame().origin.distance_to(path.frame_at(0.0).origin), 0.0, 1e-3,
			"the loop closes")
	assert_almost_eq(path.end_frame().basis.z.distance_to(path.frame_at(0.0).basis.z), 0.0, 1e-3)
	_assert_seamless(path)
	var back := _start(path, 4)
	assert_true(path.is_retrace(4))
	assert_false(path.is_retrace(0))
	assert_true(path.has_retrace())
	assert_false(TrackPath.of(GREY).has_retrace())
	for along: float in [0.0, 10.0, 25.5, 40.0]:
		_assert_turned_round(path.frame_at(back + along), path.frame_at(40.0 - along),
				"%.1f m back" % along)
	assert_eq(path.curvature_at(back + 20.0), 0.0)


func test_on_shared_road_a_place_goes_to_the_side_of_the_trip_the_kart_was_on() -> void:
	var path := _dumbbell()
	var back := _start(path, 4)
	var point := path.frame_at(15.0).origin + path.frame_at(15.0).basis.x * 3.0 + Vector3.UP * 0.4
	assert_almost_eq(path.closest_distance(point), 15.0, 1e-3, "without a hint: the way out")
	assert_almost_eq(path.closest_distance(point, 14.6), 15.0, 1e-3, "on the way out before")
	assert_almost_eq(path.closest_distance(point, back + 24.6), back + 25.0, 1e-3,
			"on the way back before")
	assert_almost_eq(path.closest_distance(point, 2.0), 15.0, 1e-3, "the nearest of the two to the hint")
	var shoulder := path.frame_at(15.0).origin - path.frame_at(15.0).basis.x * 10.0
	assert_almost_eq(path.closest_distance(shoulder, back + 24.6), back + 25.0, 1e-3,
			"off the road, between its walls: still the way back")
	assert_almost_eq(path.closest_distance(shoulder), 15.0, 1e-3)


func test_where_roads_meet_in_a_v_a_place_keeps_to_its_own_road() -> void:
	var path := TrackPath.of(DEFINITION)
	var mouth := _start(path, OUT)
	var way_out := _start(path, WAY_OUT)
	var point := path.frame_at(mouth - 5.0).origin + Vector3.UP * 0.4
	assert_almost_eq(path.closest_distance(point, mouth - 5.4), mouth - 5.0, 1e-3, "coming in")
	assert_almost_eq(path.closest_distance(point, way_out + 4.6), way_out + 5.0, 1.0, "going out")
	var v_frame := path.frame_at(mouth - 0.5)
	var shoulder := v_frame.origin - v_frame.basis.x * 7.2 + Vector3.UP * 0.5
	assert_almost_eq(path.closest_distance(shoulder, mouth - 1.0), mouth - 0.5, 1.5,
			"on the outer shoulder at the V mouth: stays coming in")
	assert_almost_eq(path.closest_distance(shoulder, way_out + 1.0), way_out + 0.5, 1.5,
			"on the outer shoulder at the V mouth: stays going out")
	var loop_mouth := _start(path, LOOP_FIRST)
	var loop_end := path.segment_range(LOOP_LAST).y
	var inner := path.frame_at(loop_mouth + 4.0).origin + Vector3.UP * 0.4
	assert_almost_eq(path.closest_distance(inner, loop_mouth + 3.6), loop_mouth + 4.0, 1e-3,
			"into the loop")
	assert_almost_eq(path.closest_distance(inner, loop_end - 4.4), loop_end - 4.0, 1.0,
			"out of the loop")


func test_hints_change_nothing_where_no_road_is_shared() -> void:
	var path := TrackPath.of(GREY)
	var along := 0.0
	while along < path.total_length:
		var frame := path.frame_at(along)
		for offset: float in [-12.0, -6.0, -2.0, 0.0, 3.0, 7.0, 15.0]:
			var point := frame.origin + frame.basis.x * offset + Vector3.UP * 0.4
			var plain := path.locate(point)
			assert_eq(path.locate(point, along), plain, "%.0f m, %.0f m across" % [along, offset])
			assert_eq(path.locate(point, fposmod(along + 300.0, path.total_length)), plain)
		along += 9.0


func test_the_circuit_drives_its_dead_end_out_and_back() -> void:
	var path := TrackPath.of(DEFINITION)
	_assert_seamless(path)
	assert_almost_eq(path.end_frame().origin.distance_to(path.frame_at(0.0).origin), 0.0, 1e-3,
			"the loop still closes")
	var out := path.segment_range(OUT)
	var back := path.segment_range(BACK)
	assert_eq(DEFINITION.segments[BACK].retrace, OUT)
	for along: float in [0.0, 20.0, 45.0, out.y - out.x]:
		_assert_turned_round(path.frame_at(back.x + along), path.frame_at(out.y - along),
				"%.0f m back" % along)
	var loop_back := path.frame_at(path.segment_range(LOOP_LAST).y - 0.001)
	assert_lt(loop_back.origin.distance_to(path.frame_at(out.y).origin), 0.01,
			"the loop at the end brings the road back to its mouth")
	assert_eq(path.inside_side_at((out.x + out.y) * 0.5), 0.0, "walls on both sides, out")
	assert_eq(path.inside_side_at((back.x + back.y) * 0.5), 0.0, "and back")
	gut.p("Face-à-face : %.0f m à double sens, %.0f m de raquette, circuit de %.0f m"
			% [out.y - out.x, back.x - out.y, path.total_length])
	assert_almost_eq(out.y - out.x, 60.0, 1e-3)


func test_the_bots_line_finds_the_pass_the_kart_is_on() -> void:
	var track: Track = await _built_track()
	var line := RacingLine.lines_of(track)[0]
	assert_true(line.shares_road)
	var path := track.path
	var out := path.segment_range(OUT)
	var back := path.segment_range(BACK)
	var point := path.frame_at(out.x + 30.0).origin + Vector3.UP * 0.4
	for along: float in [out.x + 30.0, back.x + 30.0]:
		var index := line.closest_index(point, -1, 6, 24, along)
		assert_lt(absf(line.alongs[index] - along), 6.0, "the line point is on that pass")
		assert_lt(line.gap_to(index, point), 6.0, "and close by")
	var grey := Track.new()
	grey.definition = GREY
	add_child_autofree(grey)
	if grey.path == null:
		grey.build()
	assert_false(RacingLine.lines_of(grey)[0].shares_road, "the grey circuit shares no road")


# --- What is built -----------------------------------------------------------------

func test_one_road_between_two_walls_and_open_where_the_roads_part() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var out := path.segment_range(OUT)
	var reach := absf(track.wall_offsets().y) + 1.0
	var lift := Vector3.UP * 0.5
	var middle := path.frame_at((out.x + out.y) * 0.5 + 0.3)
	assert_eq(_name_hit(track, middle.origin + lift * 4.0, middle.origin - lift * 4.0),
			Track.ROAD.display_name, "road on the head-on stretch")
	for side: float in [-1.0, 1.0]:
		assert_eq(_name_hit(track, middle.origin + lift, middle.origin + lift + middle.basis.x * side * reach),
				"Murs", "a wall on each side")
	var coming := path.frame_at(_start(path, WAY_IN) + 15.3)
	var going := path.frame_at(path.segment_range(WAY_OUT).y - 15.3)
	assert_eq(_name_hit(track, coming.origin + lift, going.origin + lift), "",
			"nothing stands between the way in and the way out")
	var loop := path.frame_at((_start(path, LOOP_FIRST + 1) + path.segment_range(LOOP_FIRST + 1).y) * 0.5 + 0.3)
	assert_eq(_name_hit(track, loop.origin + lift, loop.origin + lift + loop.basis.x * reach), "Murs",
			"a wall round the loop")
	assert_eq(_name_hit(track, loop.origin + lift, loop.origin + lift - loop.basis.x * 30.0), "",
			"open grass inside it")


# --- Race ----------------------------------------------------------------------

func test_a_kart_that_falls_on_the_way_back_is_put_back_on_the_way_back() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, InputSource.new())]
	_race = Races.build(self, slots, 1, null, DEFINITION)
	await wait_physics_frames(2)
	var manager := _race.manager
	var kart := _race.karts[0]
	var path := _race.track.path
	var back := path.segment_range(BACK)
	manager._respawn_at(0, back.x + 40.0)
	manager.step()
	assert_almost_eq(manager.track_distance(0), back.x + 40.0, 0.5, "placed on the way back")
	var moved := kart.capture_state()
	moved.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, -30.0, 0.0))
	kart.restore_state(moved)
	manager.step()
	var along := manager.track_distance(0)
	assert_almost_eq(along, back.x + 40.0 - RaceManager.RESPAWN_SETBACK, 0.5,
			"put back on the way back, just before: %.1f m" % along)
	var heading := -kart.global_transform.basis.z
	assert_gt(heading.dot(-path.frame_at(along).basis.z), 0.99, "facing the way back")


func test_a_projectile_thrown_on_the_way_back_runs_back_out() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, InputSource.new())]
	_race = Races.build(self, slots, 1, Races.ITEMS, DEFINITION)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.place_on_grid()
	manager.powers.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	var path := _race.track.path
	var back := path.segment_range(BACK)
	manager._respawn_at(0, back.x + 10.0)
	manager.step()
	var frame := path.frame_at(back.x + 16.0)
	var hazard := manager.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, 0, frame.origin,
			-frame.basis.z)
	assert_not_null(hazard)
	assert_almost_eq(hazard.along, back.x + 16.0, 0.5, "let go on the way back")
	var furthest := 0.0
	var ticks := 0
	while ticks < Simulation.ticks(6.0) and manager.powers.hazards.has(hazard):
		manager.step()
		ticks += 1
		furthest = maxf(furthest, hazard.along - back.y)
	gut.p("Projectile sur le retour : %.0f m au-delà du face-à-face" % furthest)
	assert_gt(furthest, 20.0, "back out of the dead end, on along the way out")


func test_two_karts_meeting_head_on_collide() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, Straight.new()),
			PlayerSlot.local_human(1, 1, Straight.new())]
	_race = Races.build(self, slots, 1, null, DEFINITION)
	await wait_physics_frames(2)
	var manager := _race.manager
	var path := _race.track.path
	var out := path.segment_range(OUT)
	var back := path.segment_range(BACK)
	manager._respawn_at(0, out.x + 2.0)
	manager._respawn_at(1, back.x + 2.0)
	var nearest := INF
	var slowest := INF
	for tick: int in Simulation.ticks(4.0):
		manager.step()
		var a := _race.karts[0].global_position
		var b := _race.karts[1].global_position
		nearest = minf(nearest, Vector2(a.x - b.x, a.z - b.z).length())
		if nearest < 4.0:
			slowest = minf(slowest, _race.karts[0].get_forward_speed())
	gut.p("Choc de face : %.2f m au plus près, %.1f m/s au plus lent après" % [nearest, slowest])
	assert_lt(nearest, 3.0, "they meet")
	assert_gt(nearest, 0.5, "and do not drive through each other")
	assert_lt(slowest, 5.0, "the crash stops them")
	assert_lt(manager.track_distance(0), out.y, "each one still on its own side of the trip")
	assert_gt(manager.track_distance(1), back.x)


func test_a_kart_laps_through_the_head_on_stretch_without_losing_its_place() -> void:
	var pilot := Pilot.new()
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, pilot)]
	_race = Races.build(self, slots, 1, null, DEFINITION)
	await wait_physics_frames(2)
	var manager := _race.manager
	pilot.race = manager
	var missed := [0]
	var put_back := [0]
	manager.checkpoint_missed.connect(func(_index: int) -> void: missed[0] += 1)
	manager.kart_respawned.connect(func(_index: int) -> void: put_back[0] += 1)
	manager.start_race(1)
	var back := manager.track.path.segment_range(BACK)
	var on_way_back := 0
	var last := -INF
	var largest_drop := 0.0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(200.0):
		manager.step()
		var along := manager.track_distance(0)
		on_way_back += 1 if along > back.x and along < back.y else 0
		if not manager.progress.has_started(0):
			continue
		var covered := manager.progress.race_distances[0]
		largest_drop = maxf(largest_drop, last - covered)
		last = covered
	gut.p("Tour par le face-à-face : %.1f s, %d ticks sur le retour, %d portes manquées, %d remises en piste"
			% [manager.tick * Simulation.DT, on_way_back, missed[0], put_back[0]])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "finished")
	assert_gt(on_way_back, Simulation.ticks(1.5), "drove the way back as the way back")
	assert_eq(missed[0], 0, "no gate missed")
	assert_eq(put_back[0], 0, "never put back")
	assert_lt(largest_drop, 1.0, "never went back in the standings")
