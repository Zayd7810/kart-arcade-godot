extends GutTest
## A road that passes over itself (docs/conception/circuits.md, §5.1, the
## circuit des limites, part 2): a small figure of eight built in code, its
## second straight a bridge over the first. Each level keeps its karts: the
## centre line, the bots' line and the gates say which road a kart is on;
## nothing stands between the road below and the deck; the walls follow
## each piece's side; and bots race it.

const Races := preload("res://tests/support/race_lab.gd")

## Half the length of each straight, and the radius of both loops.
const SIZE: float = 40.0
const BRIDGE_HEIGHT: float = 8.0
const KARTS: int = 8

var _race: Races.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


## First straight north through the crossing, a right loop of 270° that
## climbs, the bridge west over the first straight, a left loop that comes
## down: 537 m, the crossing 40 m along each straight.
static func _definition() -> TrackDef:
	var definition := TrackDef.new()
	definition.display_name = "Huit d'essai"
	definition.laps = 1
	var below := _straight(SIZE * 2.0)
	below.grass_side = TrackSegment.GrassSide.NONE
	var climb := _arc(270.0, BRIDGE_HEIGHT)
	climb.grass_side = TrackSegment.GrassSide.RIGHT
	var bridge := _straight(SIZE * 2.0)
	bridge.bridge = true
	var descent := _arc(-270.0, -BRIDGE_HEIGHT)
	descent.grass_side = TrackSegment.GrassSide.LEFT
	definition.segments.assign([below, climb, bridge, descent])
	return definition


static func _straight(length: float) -> TrackSegment:
	var segment := TrackSegment.new()
	segment.length = length
	return segment


static func _arc(angle: float, rise: float) -> TrackSegment:
	var segment := TrackSegment.new()
	segment.radius = SIZE
	segment.angle = angle
	segment.rise = rise
	return segment


## Distances along the centre line where each straight crosses the other.
static func _crossings(path: TrackPath) -> Vector2:
	return Vector2(path.segment_range(0).x + SIZE, path.segment_range(2).x + SIZE)


func _built_track() -> Track:
	var track := Track.new()
	track.definition = _definition()
	add_child_autofree(track)
	if track.path == null:
		track.build()
	await wait_physics_frames(2)
	return track


func _ray(track: Track, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	query.hit_back_faces = false
	return track.get_world_3d().direct_space_state.intersect_ray(query)


# --- Layout --------------------------------------------------------------------

func test_the_eight_closes_and_crosses_itself_a_bridge_apart() -> void:
	var path := TrackPath.of(_definition())
	assert_almost_eq(path.end_frame().origin.distance_to(path.frame_at(0.0).origin), 0.0, 1e-3,
			"the loop closes, heights included")
	assert_almost_eq(path.total_turn, 0.0, 1e-9, "a figure of eight turns as much each way")
	var crossings := _crossings(path)
	var below := path.frame_at(crossings.x)
	var above := path.frame_at(crossings.y)
	assert_almost_eq(Vector2(below.origin.x, below.origin.z).distance_to(Vector2(above.origin.x, above.origin.z)),
			0.0, 1e-3, "both straights pass over the same spot")
	assert_almost_eq(above.origin.y - below.origin.y, BRIDGE_HEIGHT, 1e-3, "one above the other")
	assert_almost_eq((-below.basis.z).dot(-above.basis.z), 0.0, 1e-5, "at right angles")


func test_each_piece_has_its_grass_on_the_side_the_data_says() -> void:
	var path := TrackPath.of(_definition())
	assert_eq(path.segment_inside_side(0), 0.0, "walls on both sides under the bridge")
	assert_eq(path.segment_inside_side(1), 1.0, "the right loop's grass on its inside, the right")
	assert_eq(path.segment_inside_side(2), 0.0, "a bridge has walls on both sides")
	assert_eq(path.segment_inside_side(3), -1.0, "the left loop's grass on its left")
	assert_true(path.is_bridge(2))
	assert_false(path.is_bridge(0))
	var grey := TrackPath.of(Races.CIRCUIT)
	for i: int in grey.segment_count():
		assert_eq(grey.segment_inside_side(i), grey.inside_side(), "by default, the inside of the loop")


func test_the_centre_line_knows_which_level_a_kart_is_on() -> void:
	var path := TrackPath.of(_definition())
	var crossings := _crossings(path)
	var spot := path.frame_at(crossings.x)
	var lifted := Vector3.UP * 0.4
	assert_almost_eq(path.closest_distance(spot.origin + lifted), crossings.x, 0.01, "on the road below")
	assert_almost_eq(path.closest_distance(spot.origin + Vector3.UP * BRIDGE_HEIGHT + lifted),
			crossings.y, 0.01, "on the bridge")
	# Out to the walls, either way.
	var below_right := spot.basis.x
	var above_right := path.frame_at(crossings.y).basis.x
	var reach := _definition().road_width * 0.5 + _definition().shoulder_width - 0.5
	for side: float in [-1.0, 1.0]:
		var under := spot.origin + below_right * side * reach + lifted
		assert_almost_eq(path.closest_distance(under), crossings.x, 0.5, "below, %+.0f m across" % (side * reach))
		var over := spot.origin + Vector3.UP * BRIDGE_HEIGHT + above_right * side * reach + lifted
		assert_almost_eq(path.closest_distance(over), crossings.y, 0.5, "above, %+.0f m across" % (side * reach))
	# Off the ground after a bump, still on its own road.
	assert_almost_eq(path.closest_distance(spot.origin + Vector3.UP * 3.0), crossings.x, 0.01)


func test_the_bots_line_knows_which_level_a_kart_is_on() -> void:
	var track: Track = await _built_track()
	var line: RacingLine = RacingLine.lines_of(track)[0]
	var path := track.path
	var crossings := _crossings(path)
	var spot := path.frame_at(crossings.x).origin
	var below := line.closest_index(spot + Vector3.UP * 0.4)
	var above := line.closest_index(spot + Vector3.UP * (BRIDGE_HEIGHT + 0.4))
	assert_almost_eq(path.closest_distance(line.points[below]), crossings.x, 4.0, "the point below")
	assert_almost_eq(path.closest_distance(line.points[above]), crossings.y, 4.0, "the point on the bridge")
	assert_eq(line.closest_index(spot + Vector3.UP * 0.4, below), below, "a local search stays below")
	assert_eq(line.closest_index(spot + Vector3.UP * (BRIDGE_HEIGHT + 0.4), above), above,
			"a local search stays on the bridge")
	assert_lt(line.gap_to(below, spot + Vector3.UP * 0.4), 6.0)
	assert_gt(line.gap_to(below, spot + Vector3.UP * (BRIDGE_HEIGHT + 0.4)), 15.0,
			"a kart on the bridge is lost to the line below: the bot looks for its own")


func test_gates_belong_to_their_own_level() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var checkpoints := TrackCheckpoints.new(track, RaceManager.OFF_COURSE_DISTANCE)
	var crossings := _crossings(path)
	var gate := -1
	for i: int in checkpoints.count():
		if absf(checkpoints.distances[i] - crossings.x) < 3.0:
			gate = i
	assert_gt(gate, -1, "a gate stands on the road below, at the crossing")
	if gate < 0:
		return
	var ahead := checkpoints.forwards[gate]
	var origin := checkpoints.origins[gate]
	# Going along the road below, through the gate.
	var from := origin - ahead * 0.5 + Vector3.UP * 0.4
	var to := origin + ahead * 0.5 + Vector3.UP * 0.4
	assert_gt(checkpoints.crossing(gate, from, to, path.closest_distance(to)), -1.0, "crossed from below")
	# The same move on the bridge, a kart weaving across its deck.
	var lift := Vector3.UP * BRIDGE_HEIGHT
	assert_eq(checkpoints.crossing(gate, from + lift, to + lift, path.closest_distance(to + lift)), -1.0,
			"passed over from the bridge")
	assert_gt(checkpoints.crossing(gate, from + lift, to + lift), -1.0,
			"which the gate alone would have counted")


# --- Collision -----------------------------------------------------------------

func test_the_road_below_runs_free_under_the_deck() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var crossings := _crossings(path)
	var half := _definition().road_width * 0.5
	var range_below := path.segment_range(0)
	var distance := range_below.x + 2.0
	while distance < range_below.y - 2.0:
		var frame := path.frame_at(distance)
		for across: float in [-half, 0.0, half]:
			var foot := frame.origin + frame.basis.x * across
			var hit := _ray(track, foot + Vector3.UP * 0.3, foot + Vector3.UP * (BRIDGE_HEIGHT - Track.DECK_THICKNESS - 0.3))
			assert_true(hit.is_empty(), "room above the road below, %.0f m along, %+.0f m across" % [distance, across])
		distance += 4.0
	var spot := path.frame_at(crossings.x)
	var along := _ray(track, spot.origin + spot.basis.z * 30.0 + Vector3.UP * 0.6,
			spot.origin - spot.basis.z * 30.0 + Vector3.UP * 0.6)
	assert_true(along.is_empty(), "nothing across the road below")
	var deck := _ray(track, spot.origin + Vector3.UP * (BRIDGE_HEIGHT + 3.0), spot.origin + Vector3.UP * 0.3)
	assert_false(deck.is_empty(), "the deck above")
	if not deck.is_empty():
		assert_eq(String((deck["collider"] as Node).name), "Route")
		assert_almost_eq((deck["position"] as Vector3).y, BRIDGE_HEIGHT, 0.05)
	var road := _ray(track, spot.origin + Vector3.UP * 3.0, spot.origin + Vector3.DOWN)
	assert_false(road.is_empty(), "the road below")
	if not road.is_empty():
		assert_eq(String((road["collider"] as Node).name), "Route")
		assert_almost_eq((road["position"] as Vector3).y, 0.0, 0.05)


func test_walls_stand_where_each_piece_says() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var wall := absf(track.wall_offsets().x)
	for segment: int in 4:
		var span := path.segment_range(segment)
		var frame := path.frame_at((span.x + span.y) * 0.5)
		var eye := frame.origin + frame.basis.y * 0.6
		for side: float in [-1.0, 1.0]:
			var hit := _ray(track, eye, eye + frame.basis.x * side * (wall + 3.0))
			var walled := path.segment_inside_side(segment) != side
			assert_eq(not hit.is_empty(), walled, "segment %d, %s side: %s" % [segment,
					"right" if side > 0.0 else "left", "wall" if walled else "open grass"])
			if walled and not hit.is_empty():
				assert_eq(String((hit["collider"] as Node).name), "Murs")
				assert_almost_eq(eye.distance_to(hit["position"]), wall, 0.3)
	var middle := path.segment_range(2)
	var deck := path.frame_at((middle.x + middle.y) * 0.5)
	var shoulder := _ray(track, deck.origin + deck.basis.x * (wall - 1.0) + Vector3.UP * 2.0,
			deck.origin + deck.basis.x * (wall - 1.0) + Vector3.DOWN)
	assert_false(shoulder.is_empty(), "a verge on the deck out to the wall")
	if not shoulder.is_empty():
		assert_eq(String((shoulder["collider"] as Node).name), "Herbe")


# --- Races ---------------------------------------------------------------------

func test_bots_race_the_eight_over_and_under_the_bridge() -> void:
	_race = Races.build(self, Races.bots(KARTS, Races.MEDIUM), 1, null, _definition())
	await wait_physics_frames(2)
	var manager := _race.manager
	var missed := [0]
	var put_back := [0]
	manager.checkpoint_missed.connect(func(_index: int) -> void: missed[0] += 1)
	manager.kart_respawned.connect(func(_index: int) -> void: put_back[0] += 1)
	var path := _race.track.path
	var crossings := _crossings(path)
	var seen_above := 0
	var seen_below := 0
	manager.start_race(2)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(120.0):
		manager.step()
		for i: int in KARTS:
			var along := manager.track_distance(i)
			if absf(along - crossings.y) < 5.0:
				seen_above += 1
				assert_gt(_race.karts[i].global_position.y, BRIDGE_HEIGHT - 1.0, "on the bridge, up there")
			elif absf(along - crossings.x) < 5.0:
				seen_below += 1
				assert_lt(_race.karts[i].global_position.y, 2.0, "below, down there")
	gut.p("Huit d'essai, 2 tours : %.1f s, %d portes manquées, %d remises en piste"
			% [manager.tick * Simulation.DT, missed[0], put_back[0]])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "every bot finished")
	assert_eq(missed[0], 0, "no gate of the other level counted")
	assert_gt(seen_above, 0)
	assert_gt(seen_below, 0)
