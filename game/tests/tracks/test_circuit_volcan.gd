extends GutTest
## The grey Volcano circuit (docs/conception/univers.md): a climb to the
## crater, tight turns, a gangway ramp, and the key and its portal from the
## start (docs/conception/cle-portail.md). Layout, key and portal placement,
## and whole races of bots with and without the key.

const Lab := preload("res://tests/support/race_lab.gd")
const Driving := preload("res://tests/support/driving_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_volcan.tres")


func _built_track() -> Track:
	var track := Track.new()
	track.definition = DEFINITION
	add_child_autofree(track)
	if track.path == null:
		track.build()
	await wait_physics_frames(2)
	return track


# --- Layout --------------------------------------------------------------------

func test_layout_closes_on_itself_height_included() -> void:
	var path := TrackPath.of(DEFINITION)
	var end := path.end_frame()
	assert_almost_eq(end.origin.length(), 0.0, 1e-3, "the last straight ends at the start")
	assert_almost_eq((-end.basis.z).distance_to(Vector3.FORWARD), 0.0, 1e-5, "heading the way it started")
	assert_almost_eq(end.origin.y, 0.0, 1e-3, "at the height it started")


func test_layout_climbs_to_a_crater_with_tight_turns_a_hairpin_and_a_ramp() -> void:
	var path := TrackPath.of(DEFINITION)
	var highest := -INF
	var along := 0.0
	var highest_at := 0.0
	while along < path.total_length:
		var height := path.frame_at(along).origin.y
		if height > highest:
			highest = height
			highest_at = along
		along += 5.0
	assert_gt(highest, 6.0, "a real climb")
	assert_between(highest_at / path.total_length, 0.35, 0.65, "the crater is about half way round")
	var hairpins := 0
	var tight := 0
	var ramps := 0
	var lefts := 0
	var rights := 0
	for segment: TrackSegment in DEFINITION.segments:
		if segment.is_arc():
			hairpins += 1 if absf(segment.angle) >= 150.0 else 0
			tight += 1 if segment.radius <= 25.0 else 0
			lefts += 1 if segment.angle < 0.0 else 0
			rights += 1 if segment.angle > 0.0 else 0
		ramps += 1 if segment.ramp_height > 0.0 else 0
	assert_eq(hairpins, 1, "one hairpin")
	assert_gte(tight, 4, "tight turns")
	assert_gt(lefts, 0)
	assert_gt(rights, 0)
	assert_eq(ramps, 1, "one gangway ramp")
	var steepest_bank := 0.0
	var surfaces := {}
	for segment: TrackSegment in DEFINITION.segments:
		steepest_bank = maxf(steepest_bank, absf(segment.bank))
		for patch: TrackPatch in segment.patches:
			surfaces[patch.surface.resource_path.get_file()] = true
	assert_gte(steepest_bank, 20.0, "a banked curve")
	assert_eq(surfaces.keys().size(), 3, "booster pads, a lava flow and ash: %s" % [surfaces.keys()])
	assert_eq(DEFINITION.obstacles.size(), 1, "the galleon's anchor swings over the road")
	assert_eq(DEFINITION.branches.size(), 1, "a fork")
	assert_eq(DEFINITION.world, &"", "plain grey: no scenery yet")


func test_far_apart_parts_of_the_loop_never_touch() -> void:
	var path := TrackPath.of(DEFINITION)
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
	# The key's way, told by the distance along the loop where it stands
	# beside: far from the loop's other parts, as the loop is from itself.
	var branch: TrackPath = path.branches[0]
	var fork := DEFINITION.branches[0]
	along = 0.0
	while along < branch.total_length:
		var frame := branch.frame_at(along)
		distances.append(fork.from + along * (fork.to - fork.from) / branch.total_length)
		centres.append(frame.origin)
		walls.append(frame.origin - frame.basis.x * wall_offset)
		along += 4.0
	var closest_roads := INF
	var closest_wall := INF
	for i: int in distances.size():
		for j: int in distances.size():
			var apart := absf(distances[i] - distances[j])
			if minf(apart, path.total_length - apart) < 40.0:
				continue
			var flat_a := Vector2(centres[i].x, centres[i].z)
			closest_roads = minf(closest_roads, flat_a.distance_to(Vector2(centres[j].x, centres[j].z)))
			closest_wall = minf(closest_wall, Vector2(walls[i].x, walls[i].z).distance_to(
					Vector2(centres[j].x, centres[j].z)))
	assert_gt(closest_roads, DEFINITION.road_width + 2.0, "two stretches of road never overlap")
	assert_gt(closest_wall, DEFINITION.road_width * 0.5 + 1.0, "no wall cuts another stretch of road")


func test_the_key_way_leaves_and_joins_the_road_exactly_and_is_longer() -> void:
	var path := TrackPath.of(DEFINITION)
	var fork := DEFINITION.branches[0]
	var branch: TrackPath = path.branches[0]
	var joint := path.frame_at(fork.to)
	assert_almost_eq(branch.end_frame().origin.distance_to(joint.origin), 0.0, 1e-3, "back on the road")
	assert_almost_eq((-branch.end_frame().basis.z).distance_to(-joint.basis.z), 0.0, 1e-5, "heading along it")
	assert_gt(branch.total_length, fork.to - fork.from + 5.0, "the key's way is the longer one")
	assert_false(DEFINITION.skipped_by_shortcut(fork.from, path.total_length), "fork and shortcut apart")
	assert_false(DEFINITION.skipped_by_shortcut(fork.to, path.total_length), "fork and shortcut apart")


func test_grid_holds_twelve_karts_on_the_road() -> void:
	var track: Track = await _built_track()
	var bad := 0
	for slot: int in 12:
		var start := track.grid_transform(slot)
		var distance := track.path.closest_distance(start.origin)
		if absf(track.path.lateral_offset(start.origin, distance)) > DEFINITION.road_width * 0.5 - 1.0 \
				or distance >= DEFINITION.start_distance:
			bad += 1
	assert_eq(bad, 0)


func test_the_circuit_is_in_the_level_menu() -> void:
	assert_true(RaceSession.TRACKS.has(DEFINITION), "chosen with the circuit key in the menu")


func test_building_twice_gives_the_same_circuit() -> void:
	var faces: Array[PackedVector3Array] = []
	for attempt: int in 2:
		var track := Track.new()
		track.definition = DEFINITION
		track.build()
		var road := (track.get_node("Route/Collision") as CollisionShape3D).shape as ConcavePolygonShape3D
		faces.append(road.get_faces())
		track.free()
	assert_eq(faces[0], faces[1])


# --- Key and portal --------------------------------------------------------------

func test_the_key_lies_in_the_first_half_and_the_portal_in_the_second() -> void:
	var path := TrackPath.of(DEFINITION)
	var portal := DEFINITION.portal
	assert_not_null(portal, "key and portal from the start")
	assert_true(DEFINITION.has_shortcut())
	assert_true(portal.trial_segments.is_empty(), "no separate layout: the circuit is the gated one")
	assert_lt(portal.key_distance, path.total_length * 0.5, "key in the first half")
	var from := path.frame_at(DEFINITION.shortcut_from).origin
	var to := path.frame_at(DEFINITION.shortcut_to).origin
	var chord := from.distance_to(to)
	var share := portal.gate_distance / chord
	var gate_lap := DEFINITION.shortcut_from + (DEFINITION.shortcut_to - DEFINITION.shortcut_from) * share
	assert_gt(gate_lap, path.total_length * 0.5, "portal in the second half")
	assert_lt(portal.gate_distance + portal.gate_width * 0.5, chord, "the gate stands on the chord")
	assert_lt(chord, (DEFINITION.shortcut_to - DEFINITION.shortcut_from) * 0.6, "much shorter than the road it skips")


func test_the_key_waits_on_the_longer_way_and_the_shortcut_can_be_driven() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var portal := DEFINITION.portal
	var frame := path.frame_at(portal.key_distance)
	var spot := frame * Vector3(portal.key_offset, 0.0, 0.0)
	assert_gt(absf(portal.key_offset), DEFINITION.road_width + 2.0, "off the main road: a detour")
	var fork := DEFINITION.branches[0]
	assert_between(portal.key_distance, fork.from, fork.to, "beside the key's way")
	var branch: TrackPath = path.branches[0]
	var on_way := branch.frame_at(branch.closest_distance(spot)).origin
	assert_lt(Vector2(on_way.x, on_way.z).distance_to(Vector2(spot.x, spot.z)), 0.5, "in the middle of the key's way")
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 5.0, spot + Vector3.DOWN * 8.0,
			PhysicsLayers.WORLD)
	var hit := track.get_world_3d().direct_space_state.intersect_ray(query)
	assert_has(["Route", "Sable"], String((hit["collider"] as Node).name), "on the key's way, part sand")
	var from := path.frame_at(DEFINITION.shortcut_from).origin
	var to := path.frame_at(DEFINITION.shortcut_to).origin
	var kart := Driving.spawn_at(track, Transform3D(Basis.looking_at(to - from), from))
	var closest := INF
	for tick: int in 600:
		kart.simulate(KartInput.create(1.0, 0.0, Driving.steer_toward(kart, to)))
		closest = minf(closest, Vector3(kart.global_position.x, 0.0, kart.global_position.z).distance_to(
				Vector3(to.x, 0.0, to.z)))
		if closest < 4.0:
			break
	assert_lt(closest, 4.0, "the shortcut leads to its other end")


# --- Races -----------------------------------------------------------------------

func _race_of_bots(key: bool, race_seed: int, skill: BotSkill) -> Dictionary:
	var race := Lab.build(self, Lab.bots(8, skill), race_seed, null, DEFINITION)
	race.manager.key_enabled = key
	await wait_physics_frames(2)
	var counts := {"taken": 0, "used": 0, "passed": 0}
	race.manager.race_key.taken.connect(func(_slot: int) -> void: counts["taken"] += 1)
	race.manager.race_key.used.connect(func(_slot: int) -> void: counts["used"] += 1)
	race.manager.race_key.passed.connect(func(_slot: int) -> void: counts["passed"] += 1)
	race.manager.start_race(2, race_seed)
	var finished := race.run(150.0)
	var result := {
		"finished": finished,
		"enabled": race.manager.race_key.enabled,
		"counts": counts,
		"places": race.manager.progress.places.duplicate(),
		"tick": race.manager.tick,
		"times": race.manager.progress.finish_times.duplicate(),
	}
	race.dispose()
	await wait_physics_frames(2)
	return result


func test_bots_finish_a_full_race_and_use_the_portal() -> void:
	var result: Dictionary = await _race_of_bots(true, 3, Lab.HARD)
	assert_true(result["finished"], "the race ends")
	assert_true(result["enabled"])
	var counts: Dictionary = result["counts"]
	gut.p("Volcan, 2 tours, 8 bots difficiles : %d prises, %d usages, %d passages" % [
			counts["taken"], counts["used"], counts["passed"]])
	assert_gt(counts["taken"], 0, "somebody took the key")
	assert_gt(counts["used"], 0, "and opened the portal")


func test_bots_finish_without_the_key_and_the_portal_stays_out_of_the_race() -> void:
	var result: Dictionary = await _race_of_bots(false, 4, Lab.MEDIUM)
	assert_true(result["finished"], "the race ends")
	assert_false(result["enabled"], "no key, no portal wall: the shortcut stays free")


func test_same_seed_gives_the_same_race() -> void:
	var first: Dictionary = await _race_of_bots(true, 5, Lab.MEDIUM)
	var second: Dictionary = await _race_of_bots(true, 5, Lab.MEDIUM)
	assert_true(first["finished"])
	assert_eq(first["tick"], second["tick"])
	assert_eq(first["times"], second["times"])
	assert_eq(first["places"], second["places"])
