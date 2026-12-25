extends GutTest
## The circuit des limites (docs/conception/circuits.md, §5.1, part 2): a
## figure of eight whose bridge passes over the start straight, banked turns
## at 30°, 50° and 70°, climbs and descents. What its layout offers, what its
## collision says, a lap on the test autopilot and a race of bots over and
## under the bridge. Full races at every level, and the same race from the
## same seed or a replay: tests/race/test_bot_races.gd.

const Lab := preload("res://tests/support/driving_lab.gd")
const Races := preload("res://tests/support/race_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_limites.tres")
const GREY: TrackDef = preload("res://tracks/circuit_gris.tres")
const BANKS: Array[float] = [30.0, 50.0, 70.0]
## How far the bridge passes over the road below, at least.
const BRIDGE_MIN_HEIGHT: float = 8.0
## Room left above the road everywhere but under the deck.
const HEADROOM: float = 6.0
const KARTS: int = 8
## The two jumps (part 2, piece 5a): a lip at the top of the steep descent
## (the suspension holds a kart onto a mere crest), then the big ramp.
const LIP: String = "Tremplin du bord"
const BIG_RAMP: String = "Grande rampe"
## Shortest flight off each, in seconds.
const LONGEST_FLIGHTS := {"Tremplin du bord": 0.75, "Grande rampe": 0.7}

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


func _segment_labelled(label: String) -> int:
	for i: int in DEFINITION.segments.size():
		if DEFINITION.segments[i].label == label:
			return i
	assert_true(false, "no segment named %s" % label)
	return -1


## The jump a kart taking off `along` the centre line leaves from (its
## piece, or just past its end: the lip is at the very end of its own), ""
## for none.
func _jump_at(path: TrackPath, along: float) -> String:
	for jump: String in LONGEST_FLIGHTS:
		var span := path.segment_range(_segment_labelled(jump))
		if along >= span.x and along < span.y + 5.0:
			return jump
	return ""


## Index of the segment leaning `bank` degrees, either way.
func _banked_segment(bank: float) -> int:
	for i: int in DEFINITION.segments.size():
		if absf(DEFINITION.segments[i].bank) == bank:
			return i
	return -1


func _bridge_segment() -> int:
	for i: int in DEFINITION.segments.size():
		if DEFINITION.segments[i].bridge:
			return i
	return -1


## Distances along the centre line of the crossing: on the road below (x)
## and on the bridge (y), where the two meet seen from above.
static func _crossing(path: TrackPath) -> Vector2:
	var best := Vector2.ZERO
	var nearest := INF
	var bridge := Vector2.ZERO
	for i: int in path.segment_count():
		if path.is_bridge(i):
			bridge = path.segment_range(i)
	var above := bridge.x
	while above <= bridge.y:
		var point := path.frame_at(above).origin
		var below := 0.0
		while below < path.total_length:
			if below < bridge.x - 1.0 or below > bridge.y + 1.0:
				var other := path.frame_at(below).origin
				var apart := Vector2(point.x - other.x, point.z - other.z).length()
				if apart < nearest:
					nearest = apart
					best = Vector2(below, above)
			below += 0.5
		above += 0.5
	return best


func _ray(track: Track, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	query.hit_back_faces = false
	return track.get_world_3d().direct_space_state.intersect_ray(query)


## What the karts' ground rays find under `point`: body name and normal.
func _ground_under(track: Track, point: Vector3, down: Vector3 = Vector3.DOWN) -> Dictionary:
	var hit := _ray(track, point - down * 5.0, point + down * 5.0)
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
	assert_almost_eq(path.total_turn, 0.0, 1e-9, "a figure of eight turns as much each way")


func test_layout_has_what_the_limits_need() -> void:
	var banks: Array[float] = []
	var climbs := 0
	var descents := 0
	var rise := 0.0
	var bridges := 0
	for segment: TrackSegment in DEFINITION.segments:
		if segment.bank != 0.0:
			banks.append(absf(segment.bank))
			assert_true(segment.is_arc(), "%s: only turns lean" % segment.label)
			assert_eq(signf(segment.bank), signf(segment.angle), "%s: leans into the turn" % segment.label)
		climbs += 1 if segment.rise > 0.0 else 0
		descents += 1 if segment.rise < 0.0 else 0
		rise += segment.rise
		bridges += 1 if segment.bridge else 0
	assert_eq(banks, BANKS, "turns leaning 30°, 50° and 70°, in that order")
	assert_gte(climbs, 2, "climbs")
	assert_gte(descents, 2, "and descents")
	assert_eq(rise, 0.0, "back down to where it started")
	assert_eq(bridges, 1, "one bridge")
	var lip := _segment_labelled(LIP)
	var steep := DEFINITION.segments[lip + 1]
	assert_gt(DEFINITION.segments[lip].ramp_height, 0.0, "a lip at the top edge of the steep descent")
	assert_lt(steep.grade(), -0.25, "a steep descent behind it")
	assert_lte(steep.rise, -10.0, "and a long one")
	assert_gte(DEFINITION.segments[_segment_labelled(BIG_RAMP)].ramp_height, 3.0,
			"a big ramp (the grey circuit's is 1.8 m)")
	assert_eq(DEFINITION.laps, 2, "two laps: three made the race too long (chosen on 31/10)")
	var path := TrackPath.of(DEFINITION)
	var crossing := _crossing(path)
	var below := path.frame_at(crossing.x)
	var above := path.frame_at(crossing.y)
	gut.p("Circuit des limites : %.0f m par tour (circuit gris : %.0f m), croisement à %.0f m et %.0f m, pont à %.1f m"
			% [path.total_length, TrackPath.of(GREY).total_length, crossing.x, crossing.y, above.origin.y - below.origin.y])
	assert_almost_eq(Vector2(below.origin.x, below.origin.z).distance_to(Vector2(above.origin.x, above.origin.z)),
			0.0, 0.5, "the road passes over itself")
	assert_gte(above.origin.y - below.origin.y, BRIDGE_MIN_HEIGHT, "the bridge high enough over the road below")
	assert_almost_eq(below.origin.y, 0.0, 1e-3, "the road below on the ground")
	assert_eq(path.segment_inside_side(path.segment_at(crossing.x)), 0.0, "walls on both sides under the bridge")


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


func test_the_centre_line_and_the_bots_line_know_which_level_a_kart_is_on() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var crossing := _crossing(path)
	var spot := path.frame_at(crossing.x).origin
	var height := path.frame_at(crossing.y).origin.y
	var lifted := Vector3.UP * 0.4
	assert_almost_eq(path.closest_distance(spot + lifted), crossing.x, 0.5, "on the road below")
	assert_almost_eq(path.closest_distance(spot + Vector3.UP * height + lifted), crossing.y, 0.5, "on the bridge")
	var line: RacingLine = RacingLine.lines_of(track)[0]
	var below := line.closest_index(spot + lifted)
	var above := line.closest_index(spot + Vector3.UP * height + lifted)
	assert_almost_eq(path.closest_distance(line.points[below]), crossing.x, 4.0, "the bots' point below")
	assert_almost_eq(path.closest_distance(line.points[above]), crossing.y, 4.0, "the bots' point on the bridge")


# --- Collision -----------------------------------------------------------------

func test_the_road_below_runs_free_under_the_bridge_and_nothing_hangs_over_the_road() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var half := DEFINITION.road_width * 0.5
	var crossing := _crossing(path)
	var height := path.frame_at(crossing.y).origin.y - path.frame_at(crossing.x).origin.y
	var bridge := path.segment_range(_bridge_segment())
	var blocked: Array[String] = []
	var distance := 1.0
	while distance < path.total_length:
		var frame := path.frame_at(distance)
		var under_deck := absf(distance - crossing.x) < 20.0
		var room := height - Track.DECK_THICKNESS - 0.6 if under_deck else HEADROOM
		for across: float in [-half, 0.0, half]:
			var foot := frame.origin + frame.basis.x * across + frame.basis.y * 0.3
			if not _ray(track, foot, foot + frame.basis.y * room).is_empty():
				blocked.append("%.0f m, %+.0f m across" % [distance, across])
		distance += 2.0
	assert_eq(blocked, [] as Array[String], "room above the road all the way round")
	# Along the road below, right through the crossing, at a kart's height.
	var spot := path.frame_at(crossing.x)
	var along := _ray(track, spot.origin + spot.basis.z * 40.0 + Vector3.UP * 0.6,
			spot.origin - spot.basis.z * 40.0 + Vector3.UP * 0.6)
	assert_true(along.is_empty(), "nothing across the road below")
	var deck := _ray(track, spot.origin + Vector3.UP * (height + 3.0), spot.origin + Vector3.UP * 0.3)
	assert_false(deck.is_empty(), "the deck above")
	if not deck.is_empty():
		assert_eq(String((deck["collider"] as Node).name), "Route")
		assert_almost_eq((deck["position"] as Vector3).y, height, 0.05)
	assert_gt(crossing.y, bridge.x + absf(track.wall_offsets().y) + 5.0,
			"the climb to the bridge stays clear of the road below and its walls")
	assert_lt(crossing.y, bridge.y - absf(track.wall_offsets().y) - 5.0, "and so does the descent")


func test_walls_stand_where_each_piece_says() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var wall := absf(track.wall_offsets().x)
	for segment: int in path.segment_count():
		var span := path.segment_range(segment)
		# Off the joints of the wall's faces, where a ray may slip between two.
		var frame := path.frame_at((span.x + span.y) * 0.5 + 0.3)
		# Low enough to meet the wall of a steep banked turn, which stands up
		# straight on its leaning verge.
		var eye := frame.origin + frame.basis.y * 0.3
		var label := DEFINITION.segments[segment].label
		for side: float in [-1.0, 1.0]:
			var hit := _ray(track, eye, eye + frame.basis.x * side * (wall + 3.0))
			var hit_name := "" if hit.is_empty() else String((hit["collider"] as Node).name)
			var walled := path.segment_inside_side(segment) != side
			var where := "%s, %s side" % [label, "right" if side > 0.0 else "left"]
			if walled:
				assert_eq(hit_name, "Murs", "%s: a wall" % where)
			else:
				assert_ne(hit_name, "Murs", "%s: open grass" % where)


func test_banked_turns_lean_as_the_data_says_and_count_as_road() -> void:
	var track: Track = await _built_track()
	var path := track.path
	for bank: float in BANKS:
		var segment := _banked_segment(bank)
		var span := path.segment_range(segment)
		var frame := path.frame_at((span.x + span.y) * 0.5)
		assert_almost_eq(rad_to_deg(frame.basis.y.angle_to(Vector3.UP)), bank, 0.5,
				"%d°: the frame leans that much" % bank)
		for offset: float in [-5.0, 0.0, 5.0]:
			var found := _ground_under(track, frame.origin + frame.basis.x * offset, -frame.basis.y)
			assert_eq(found["name"], "Route", "%d°, %.0f m across: road under the kart" % [bank, offset])
			var normal: Vector3 = found["normal"]
			assert_almost_eq(rad_to_deg(normal.angle_to(Vector3.UP)), bank, 1.0,
					"%d°: the road's surface leans that much" % bank)
		var outside := frame.origin - frame.basis.x * path.segment_inside_side(segment) \
				* (DEFINITION.road_width * 0.5 + 2.5)
		assert_eq(_ground_under(track, outside, -frame.basis.y)["name"], "Herbe",
				"%d°: a grass verge out to the wall" % bank)


func test_bots_know_how_much_each_turn_leans() -> void:
	var track: Track = await _built_track()
	var line := RacingLine.lines_of(track)[0]
	var leans: Array[float] = []
	for turn: int in line.turn_leans.size():
		leans.append(roundf(rad_to_deg(line.turn_leans[turn])))
	leans.sort()
	assert_eq(leans, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 30.0, 50.0, 70.0] as Array[float],
			"six flat turns (three of them in and out of the head-on stretch), and 30°, 50° and 70°")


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
		assert_almost_eq(found["normal"].angle_to(Vector3.UP), 0.0, 1e-3, "on flat road")


# --- Driving -------------------------------------------------------------------

func test_a_kart_laps_the_circuit_on_autopilot_and_holds_every_banked_turn() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var kart := Lab.spawn_at(track, track.grid_transform(0))
	var distance := path.closest_distance(kart.global_position)
	var progress := 0.0
	var ticks := 0
	var widest := 0.0
	var stats_by_bank := {}
	for bank: float in BANKS:
		stats_by_bank[bank] = {"ticks": 0, "grounded": 0, "fastest": 0.0}
	# Slower where ice makes the road slippery, as a driver would be.
	var slippery: Array[Vector3] = []
	for i: int in DEFINITION.segments.size():
		for patch: TrackPatch in DEFINITION.segments[i].patches:
			if patch.surface.grip_factor < 1.0:
				var from := path.segment_range(i).x + patch.start
				slippery.append(Vector3(from, from + patch.length, patch.surface.grip_factor))
	# Flights off the two jumps: [from, to, ticks, speed before, speed after].
	var flights := {}
	var flight := 0
	var took_off := 0.0
	var speed_before := 0.0
	var lowest_up := 1.0
	while progress < path.total_length and ticks < Simulation.ticks(150.0):
		var speed := kart.state.velocity.length()
		kart.simulate(Lab.autopilot(kart, path, distance, slippery))
		ticks += 1
		var now := path.closest_distance(kart.global_position, distance)
		progress += wrapf(now - distance, -path.total_length * 0.5, path.total_length * 0.5)
		distance = now
		widest = maxf(widest, absf(path.lateral_offset(kart.global_position, distance)))
		var jump := _jump_at(path, distance)
		if jump != "":
			lowest_up = minf(lowest_up, kart.global_basis.y.y)
		if not kart.is_grounded():
			if flight == 0:
				took_off = distance
				speed_before = speed
			flight += 1
		elif flight > 0:
			var from := _jump_at(path, took_off)
			if from != "" and not flights.has(from):
				flights[from] = [took_off, distance, flight, speed_before, kart.state.velocity.length()]
			flight = 0
		for bank: float in BANKS:
			var span := path.segment_range(_banked_segment(bank))
			if distance > span.x and distance < span.y:
				var seen: Dictionary = stats_by_bank[bank]
				seen["ticks"] += 1
				seen["grounded"] += 1 if kart.is_grounded() else 0
				seen["fastest"] = maxf(seen["fastest"], kart.get_forward_speed())
	gut.p("Tour du circuit des limites en pilote automatique : %.1f s, écart le plus grand %.1f m"
			% [ticks * Simulation.DT, widest])
	for bank: float in BANKS:
		var seen: Dictionary = stats_by_bank[bank]
		gut.p("  virage à %d° : %d ticks, au sol %d, %.1f m/s au plus" % [bank, seen["ticks"], seen["grounded"], seen["fastest"]])
		assert_gt(seen["ticks"], 0, "%d°: driven through" % bank)
		assert_eq(seen["grounded"], seen["ticks"], "%d°: wheels on the road all the way" % bank)
	for jump: String in LONGEST_FLIGHTS:
		assert_true(flights.has(jump), "%s: the kart takes off" % jump)
		if not flights.has(jump):
			continue
		var seen: Array = flights[jump]
		gut.p("  saut « %s » : %.2f s en l'air, %.1f m (de %.0f à %.0f m), %.1f m/s avant, %.1f m/s après"
				% [jump, seen[2] * Simulation.DT, seen[1] - seen[0], seen[0], seen[1], seen[3], seen[4]])
		assert_gte(seen[2] * Simulation.DT, LONGEST_FLIGHTS[jump], "%s: a real flight" % jump)
		assert_gt(seen[4], seen[3] * 0.85, "%s: landing costs little speed" % jump)
	if flights.has(LIP):
		var steep := path.segment_range(_segment_labelled(LIP) + 1)
		var landed: float = flights[LIP][1]
		assert_lt(landed, steep.y, "off the lip, the kart lands on the descent, not at its foot")
	assert_gt(lowest_up, 0.8, "never tipping over around the jumps")
	assert_gte(progress, path.total_length, "a full lap")
	assert_lt(widest, DEFINITION.road_width * 0.5 + 1.0, "staying on the road")


func test_bots_race_over_and_under_the_bridge_each_on_its_own_level() -> void:
	_race = Races.build(self, Races.bots(KARTS, Races.MEDIUM), 3, null, DEFINITION)
	await wait_physics_frames(2)
	var manager := _race.manager
	var missed := [0]
	var put_back := [0]
	manager.checkpoint_missed.connect(func(_index: int) -> void: missed[0] += 1)
	manager.kart_respawned.connect(func(_index: int) -> void: put_back[0] += 1)
	var path := _race.track.path
	var crossing := _crossing(path)
	var height := path.frame_at(crossing.y).origin.y
	var seen_above := 0
	var seen_below := 0
	manager.start_race(1)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(150.0):
		manager.step()
		for i: int in KARTS:
			var along := manager.track_distance(i)
			if absf(along - crossing.y) < 5.0:
				seen_above += 1
				assert_gt(_race.karts[i].global_position.y, height - 1.0, "on the bridge, up there")
			elif absf(along - crossing.x) < 5.0:
				seen_below += 1
				assert_lt(_race.karts[i].global_position.y, 2.0, "below, down there")
	gut.p("Circuit des limites, 1 tour : %.1f s, %d portes manquées, %d remises en piste"
			% [manager.tick * Simulation.DT, missed[0], put_back[0]])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "every bot finished")
	assert_eq(missed[0], 0, "no gate of the other level counted")
	assert_eq(put_back[0], 0, "no bot fell off")
	assert_gt(seen_above, 0)
	assert_gt(seen_below, 0)
