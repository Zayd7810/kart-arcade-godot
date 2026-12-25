extends GutTest
## Patches of other ground laid on part of the road (TrackPatch, circuit des
## limites, part 2, piece 4): booster pads, ice, mud. Where they may lie,
## how Track cuts them out of the road, and what they do to a kart.

const Lab := preload("res://tests/support/driving_lab.gd")
const Builder := preload("res://tests/support/track_builder.gd")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")
const BOOSTER: SurfaceDef = preload("res://tracks/surfaces/booster.tres")
const ICE: SurfaceDef = preload("res://tracks/surfaces/glace.tres")
const MUD: SurfaceDef = preload("res://tracks/surfaces/boue.tres")
const Session := preload("res://ui/race_session.gd")

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)


## An oval: a 200 m straight, a half turn, another straight, another half
## turn, `patches` on the first straight.
func _oval(patches: Array[TrackPatch]) -> TrackDef:
	var definition := TrackDef.new()
	definition.start_distance = 20.0
	for k: int in 2:
		var straight := TrackSegment.new()
		straight.length = 200.0
		var turn := TrackSegment.new()
		turn.radius = 40.0
		turn.angle = 180.0
		definition.segments.append(straight)
		definition.segments.append(turn)
	definition.segments[0].patches = patches
	return definition


func _patch(surface: SurfaceDef, start: float, length: float, left: float, right: float) -> TrackPatch:
	var patch := TrackPatch.new()
	patch.surface = surface
	patch.start = start
	patch.length = length
	patch.left = left
	patch.right = right
	return patch


func _built(definition: TrackDef) -> Track:
	var track := Track.new()
	track.definition = definition
	_world.add_child(track)
	if track.path == null:
		track.build()
	await wait_physics_frames(2)
	return track


func _ground_name(track: Track, point: Vector3) -> String:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 5.0, point + Vector3.DOWN * 5.0,
			PhysicsLayers.WORLD)
	query.hit_back_faces = false
	var hit := track.get_world_3d().direct_space_state.intersect_ray(query)
	return "" if hit.is_empty() else String((hit["collider"] as Node).name)


## Area of the collision faces of the body of `track` named `body_name`.
func _area(track: Track, body_name: String) -> float:
	var body := track.get_node_or_null(body_name)
	if body == null:
		return 0.0
	var faces := ((body.get_node("Collision") as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces()
	var area := 0.0
	for k: int in range(0, faces.size(), 3):
		area += (faces[k + 1] - faces[k]).cross(faces[k + 2] - faces[k]).length() * 0.5
	return area


## Every piece of the circuits of the menu, with the segment list it belongs
## to: [definition, segments, index].
func _pieces() -> Array[Array]:
	var found: Array[Array] = []
	for definition: TrackDef in Session.TRACKS:
		var lists: Array = [definition.segments]
		for branch: TrackBranch in definition.branches:
			lists.append(branch.segments)
		for segments: Array in lists:
			for i: int in segments.size():
				found.append([definition, segments, i])
	return found


# --- Where they may lie --------------------------------------------------------

func test_every_patch_lies_within_its_piece_and_the_road() -> void:
	var count := 0
	for piece: Array in _pieces():
		var definition: TrackDef = piece[0]
		var segment: TrackSegment = piece[1][piece[2]]
		var half := definition.road_width * 0.5
		for patch: TrackPatch in segment.patches:
			count += 1
			var where := "%s, %s" % [definition.display_name, segment.label]
			assert_true(patch.start >= 0.0 and patch.start + patch.length <= segment.path_length() + 1e-6,
					"%s: within its piece" % where)
			assert_true(-half <= patch.left and patch.left < patch.right and patch.right <= half,
					"%s: within the road" % where)
			assert_not_null(patch.surface, "%s: a ground of its own" % where)
	assert_gt(count, 0, "some track has patches")


func test_patches_of_a_piece_do_not_overlap() -> void:
	var pairs := 0
	for piece: Array in _pieces():
		var segment: TrackSegment = piece[1][piece[2]]
		for a: int in segment.patches.size():
			for b: int in range(a + 1, segment.patches.size()):
				var one := segment.patches[a]
				var other := segment.patches[b]
				var along := one.start < other.start + other.length and other.start < one.start + one.length
				var across := one.left < other.right and other.left < one.right
				assert_false(along and across, "%s: patches %d and %d apart" % [segment.label, a, b])
				pairs += 1
	gut.p("%d paires de plaques d'un même morceau" % pairs)
	# The rule holds for patches side by side or one after the other.
	var road := TrackSegment.new()
	road.length = 100.0
	road.patches = [_patch(MUD, 10.0, 20.0, -7.0, -1.0), _patch(BOOSTER, 10.0, 4.0, 1.0, 5.0),
			_patch(ICE, 30.0, 20.0, -7.0, 7.0)]
	assert_eq(Track.patches_across(road, 12.0), [road.patches[0], road.patches[1]], "side by side, left first")
	assert_eq(Track.patches_across(road, 40.0), [road.patches[2]], "one after the other")
	assert_eq(Track.patches_across(road, 60.0), [], "none further on")


func test_no_patch_on_road_driven_both_ways_nor_on_a_ramp() -> void:
	for piece: Array in _pieces():
		var segments: Array = piece[1]
		var index: int = piece[2]
		var segment: TrackSegment = segments[index]
		if segment.patches.is_empty():
			continue
		assert_false(segment.is_retrace(), "%s: not driven back over another" % segment.label)
		assert_eq(segment.ramp_height, 0.0, "%s: no jump ramp" % segment.label)
		for other: TrackSegment in segments:
			assert_ne(other.retrace, index, "%s: not driven back over" % segment.label)


# --- How Track builds them -------------------------------------------------------

func test_a_patch_is_cut_out_of_the_road_not_laid_on_it() -> void:
	var plain := await _built(_oval([]))
	var road_area := _area(plain, "Route")
	var track := await _built(_oval([_patch(MUD, 120.0, 40.0, -7.0, -1.0), _patch(BOOSTER, 60.0, 4.0, -3.0, 3.0)]))
	var mud := _area(track, "Boue")
	var pad := _area(track, "Plaque de turbo")
	assert_almost_eq(mud, 40.0 * 6.0, 1e-2, "mud as large as its patch")
	assert_almost_eq(pad, 4.0 * 6.0, 1e-2, "pad as large as its patch")
	assert_almost_eq(_area(track, "Route") + mud + pad, road_area, 1e-2, "the road gives way to them")


func test_each_patch_of_the_limits_circuit_is_its_own_ground_under_a_kart() -> void:
	var track := await _built(LIMITS)
	var routes: Array[TrackPath] = [track.path]
	routes.append_array(track.path.branches)
	var count := 0
	for k: int in routes.size():
		var route := routes[k]
		var segments := LIMITS.segments if k == 0 else LIMITS.branches[k - 1].segments
		for i: int in segments.size():
			var from := route.segment_range(i).x
			for patch: TrackPatch in segments[i].patches:
				count += 1
				var middle := (patch.left + patch.right) * 0.5
				var inside := route.frame_at(from + patch.start + patch.length * 0.5)
				assert_eq(_ground_name(track, inside.origin + inside.basis.x * middle), patch.surface.display_name,
						"%s: its patch under the kart" % segments[i].label)
				# Just before it, plain road again (no patch starts a piece here).
				var before := route.frame_at(from + patch.start - 0.5)
				assert_eq(_ground_name(track, before.origin + before.basis.x * middle), "Route",
						"%s: road before its patch" % segments[i].label)
	assert_eq(count, 5, "mud, ice and three booster pads")


# --- What they do to a kart ------------------------------------------------------

func test_a_kart_driven_over_a_pad_on_the_track_boosts() -> void:
	var track := await _built(_oval([_patch(BOOSTER, 60.0, 4.0, -3.0, 3.0)]))
	var kart := Lab.spawn_at(_world, track.grid_transform(1))
	var boosted_before := false
	var boosted := false
	for tick: int in 300:
		var distance := track.path.closest_distance(kart.global_position)
		kart.simulate(Lab.autopilot(kart, track.path, distance))
		if distance < 59.0:
			boosted_before = boosted_before or kart.is_boosting()
		elif distance < 100.0:
			boosted = boosted or kart.is_boosting()
	assert_false(boosted_before, "no boost before the pad")
	assert_true(boosted, "boosted by the pad")


func test_mud_holds_a_kart_well_under_its_top_speed() -> void:
	var track := await _built(_oval([_patch(MUD, 80.0, 100.0, -7.0, 7.0)]))
	var kart := Lab.spawn_at(_world, track.grid_transform(1))
	var on_entry := 0.0
	var at_exit := 0.0
	for tick: int in 600:
		var distance := track.path.closest_distance(kart.global_position)
		kart.simulate(Lab.autopilot(kart, track.path, distance))
		if distance < 80.0:
			on_entry = kart.get_forward_speed()
		elif distance < 178.0:
			at_exit = kart.get_forward_speed()
	assert_gt(on_entry, 0.75 * kart.stats.max_speed, "fast on the road")
	assert_lt(at_exit, kart.stats.max_speed * MUD.speed_factor + 1e-3, "held to the mud's speed")


## Full lock at speed for one second: on ice the kart's path bends much less
## than on the road, its nose swinging round while it slides on.
func test_on_ice_a_kart_slides_through_a_turn() -> void:
	var turned: Array[float] = []
	for surface: SurfaceDef in [null, ICE]:
		var world := Node3D.new()
		_world.add_child(world)
		Builder.ground(world)
		if surface != null:
			Builder.box(world, Vector3(400.0, 0.04, 400.0), Vector3(0.0, 0.0, -330.0), surface)
		await wait_physics_frames(2)
		var kart := Lab.spawn(world, Vector3(0.0, 0.0, 30.0))
		while kart.global_position.z > -140.0:
			kart.simulate(KartInput.create(1.0, 0.0, 0.0))
		var before := kart.state.velocity
		Lab.run(kart, KartInput.create(1.0, 0.0, 1.0), 60)
		var after := kart.state.velocity
		turned.append(absf(Vector3(before.x, 0.0, before.z).signed_angle_to(Vector3(after.x, 0.0, after.z), Vector3.UP)))
		world.queue_free()
	assert_gt(turned[0], 0.5, "a sharp turn on the road")
	assert_lt(turned[1], turned[0] * 0.7, "much wider on ice")
