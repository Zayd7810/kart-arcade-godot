extends GutTest
## The fork of the circuit des limites (docs/conception/circuits.md, §5.1,
## part 2, piece 3): a second road (TrackBranch) leaves the long straight
## and joins it again further on. Its layout, where the race places a kart
## on either way, gates, walls, a kart put back on the way it was on, a
## projectile that runs down the branch, and a whole race down it.

const Lab := preload("res://tests/support/driving_lab.gd")
const Races := preload("res://tests/support/race_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_limites.tres")
const GREY: TrackDef = preload("res://tracks/circuit_gris.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
## At their widest, the two ways stand at least this far apart, centre to
## centre.
const MIN_SPREAD: float = 25.0


## Drives its kart round the track with the test autopilot, down the branch
## of route `route` at the fork: it looks ahead on that route.
class ForkPilot:
	extends InputSource

	var race: RaceManager
	var slot: int = 0
	var route: int = 1

	func poll(_tick: int) -> KartInput:
		var kart := race.karts[slot]
		var path := race.track.path
		var along := race.track_distance(slot)
		var speed := kart.get_forward_speed()
		var ahead := path.frame_at(along + 6.0 + 0.45 * maxf(speed, 0.0), route)
		var steer := Lab.steer_toward(kart, ahead.origin)
		var tightest := path.tightest_radius_between(along, along + 12.0 + speed * 1.2)
		var branch := path.branches[route - 1]
		if path.on_branch(along + 40.0, route) or path.on_branch(along, route):
			tightest = minf(tightest, branch.tightest_radius_between(0.0, branch.total_length))
		var safe := tightest * kart.stats.turn_rate * kart.stats.high_speed_turn_factor * 0.9
		if speed > safe:
			return KartInput.create(0.0, 1.0 if speed > safe + 1.0 else 0.0, steer)
		return KartInput.create(1.0, 0.0, steer)


var _race: Races.Race


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _fork() -> TrackBranch:
	return DEFINITION.branches[0]


## Distance along the loop of the place `along` metres down the branch.
func _on_loop(path: TrackPath, along: float) -> float:
	return _fork().from + along * (_fork().to - _fork().from) / path.branches[0].total_length


func _built_track() -> Track:
	var track := Track.new()
	track.definition = DEFINITION
	add_child_autofree(track)
	if track.path == null:
		track.build()
	await wait_physics_frames(2)
	return track


func _ray(track: Track, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	query.hit_back_faces = false
	return track.get_world_3d().direct_space_state.intersect_ray(query)


func _name_hit(track: Track, from: Vector3, to: Vector3) -> String:
	var hit := _ray(track, from, to)
	return "" if hit.is_empty() else String((hit["collider"] as Node).name)


# --- Layout --------------------------------------------------------------------

func test_the_branch_leaves_and_joins_the_road_exactly() -> void:
	var path := TrackPath.of(DEFINITION)
	assert_eq(path.route_count(), 2, "the loop and one branch")
	var branch := path.branches[0]
	var leave := path.frame_at(_fork().from)
	var join := path.frame_at(_fork().to)
	var start := branch.frame_at(0.0)
	var end := branch.end_frame()
	assert_almost_eq(start.origin.distance_to(leave.origin), 0.0, 1e-4, "leaves from the road")
	assert_almost_eq(start.basis.x.distance_to(leave.basis.x), 0.0, 1e-5, "heading its way, level")
	assert_almost_eq(start.basis.y.distance_to(leave.basis.y), 0.0, 1e-5)
	assert_almost_eq(end.origin.distance_to(join.origin), 0.0, 1e-3,
			"joins it again: %.5f m off" % end.origin.distance_to(join.origin))
	assert_almost_eq(end.basis.x.distance_to(join.basis.x), 0.0, 1e-5, "heading its way, level")
	assert_almost_eq(end.basis.y.distance_to(join.basis.y), 0.0, 1e-5)


func test_the_two_ways_differ_in_length_and_stand_apart() -> void:
	var path := TrackPath.of(DEFINITION)
	var branch := path.branches[0]
	var span := _fork().to - _fork().from
	var widest := 0.0
	var along := 0.0
	while along <= branch.total_length:
		var here := branch.frame_at(along).origin
		var there := path.frame_at(path.closest_distance(here)).origin
		widest = maxf(widest, Vector2(here.x - there.x, here.z - there.z).length())
		along += 1.0
	gut.p("Bifurcation : %.1f m tout droit, %.1f m par le chemin, %.1f m d'écart au plus"
			% [span, branch.total_length, widest])
	assert_gt(branch.total_length, span + 10.0, "the branch is the longer way")
	assert_gt(widest, MIN_SPREAD, "the two roads part")


func test_a_place_on_either_way_is_told_along_the_loop_with_its_route() -> void:
	var path := TrackPath.of(DEFINITION)
	var branch := path.branches[0]
	var span := _fork().to - _fork().from
	for share: float in [0.25, 0.5, 0.75]:
		var along := branch.total_length * share
		var place := path.locate(branch.frame_at(along).origin + Vector3.UP * 0.5)
		assert_eq(int(place[1]), 1, "%.2f down the branch: on it" % share)
		assert_almost_eq(place[0], _on_loop(path, along), 0.05, "spread over the stretch it doubles")
		var frame := path.frame_at(place[0], 1)
		assert_almost_eq(frame.origin.distance_to(branch.frame_at(along).origin), 0.0, 0.05,
				"and back onto the branch")
		var on_road := path.locate(path.frame_at(_fork().from + span * share).origin + Vector3.UP * 0.5)
		assert_eq(int(on_road[1]), 0, "%.2f down the straight: on the loop" % share)
		assert_almost_eq(on_road[0], _fork().from + span * share, 0.05)
	var before := _fork().from - 10.0
	assert_eq(path.frame_at(before, 1), path.frame_at(before), "away from the fork, one road")
	assert_eq(path.locate(path.frame_at(before).origin)[1], 0.0)


func test_the_grey_circuit_has_one_route() -> void:
	var path := TrackPath.of(GREY)
	assert_eq(path.route_count(), 1)
	for distance: float in [0.0, 200.0, 500.0, 800.0]:
		var place := path.locate(path.frame_at(distance).origin)
		assert_eq(place[1], 0.0)
		assert_eq(place[0], path.closest_distance(path.frame_at(distance).origin))


func test_no_gate_stands_on_either_way_but_one_stands_near_each_end() -> void:
	var track: Track = await _built_track()
	var gates := TrackCheckpoints.new(track, RaceManager.OFF_COURSE_DISTANCE)
	var before := INF
	var after := INF
	for distance: float in gates.distances:
		assert_false(distance > _fork().from and distance < _fork().to,
				"no gate at %.0f m, within the fork" % distance)
		before = minf(before, fposmod(_fork().from - distance, gates.track_length))
		after = minf(after, fposmod(distance - _fork().to, gates.track_length))
	assert_lt(before, DEFINITION.checkpoint_spacing * 1.5, "a gate just before the fork")
	assert_lt(after, DEFINITION.checkpoint_spacing * 1.5, "a gate just after it")


# --- Collision -----------------------------------------------------------------

func test_both_ways_are_road_walled_outside_and_open_between() -> void:
	var track: Track = await _built_track()
	var path := track.path
	var branch := path.branches[0]
	var reach := absf(track.wall_offsets().y) + 1.0
	var along := 0.3
	while along < branch.total_length:
		var frame := branch.frame_at(along)
		var up := frame.basis.y
		# Road, or a patch laid on it (booster pads).
		var index := branch.segment_at(along)
		var patches := Track.patches_across(_fork().segments[index], along - branch.segment_range(index).x)
		var ground := Track.ROAD if patches.is_empty() else patches[0].surface
		assert_eq(_name_hit(track, frame.origin + up * 2.0, frame.origin - up * 2.0),
				ground.display_name, "road under the branch %.0f m down" % along)
		along += 7.0
	var middle := branch.frame_at(branch.total_length * 0.5 + 0.3)
	var lift := Vector3.UP * 0.5
	assert_eq(_name_hit(track, middle.origin + lift, middle.origin + lift + middle.basis.x * reach),
			"Murs", "a wall outside the branch")
	var straight := path.frame_at((_fork().from + _fork().to) * 0.5 + 0.3)
	assert_eq(_name_hit(track, straight.origin + lift, straight.origin + lift - straight.basis.x * reach),
			"Murs", "a wall on the other side of the straight")
	assert_eq(_name_hit(track, straight.origin + lift, middle.origin + lift), "",
			"nothing stands between the two ways")


# --- Race ----------------------------------------------------------------------

func test_a_kart_that_falls_off_the_branch_is_put_back_on_the_branch() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, InputSource.new())]
	_race = Races.build(self, slots, 1, null, DEFINITION)
	await wait_physics_frames(2)
	var manager := _race.manager
	var kart := _race.karts[0]
	manager.place_on_grid()
	var path := _race.track.path
	var branch := path.branches[0]
	var along := branch.total_length * 0.5
	var moved := kart.capture_state()
	moved.transform = Transform3D(branch.frame_at(along).basis,
			branch.frame_at(along).origin + Vector3.UP * kart.rest_height())
	moved.velocity = Vector3.ZERO
	kart.restore_state(moved)
	manager.step()
	assert_eq(manager.track_route(0), 1, "on the branch")
	var left_at := manager.track_distance(0)
	assert_almost_eq(left_at, _on_loop(path, along), 0.1)
	moved.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, -30.0, 0.0))
	kart.restore_state(moved)
	manager.step()
	var back := path.frame_at(left_at - RaceManager.RESPAWN_SETBACK, 1)
	var flat := Vector2(kart.global_position.x - back.origin.x, kart.global_position.z - back.origin.z)
	assert_almost_eq(flat.length(), 0.0, 1e-3, "put back on the branch, just before")
	assert_eq(manager.track_route(0), 1)


func test_a_kart_racing_down_the_branch_keeps_its_place_and_finishes() -> void:
	var pilot := ForkPilot.new()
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
	var on_branch := 0
	var last := -INF
	var largest_drop := 0.0
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(200.0):
		manager.step()
		on_branch += 1 if manager.track_route(0) == 1 else 0
		if not manager.progress.has_started(0):
			continue
		var covered := manager.progress.race_distances[0]
		largest_drop = maxf(largest_drop, last - covered)
		last = covered
	gut.p("Course par le chemin : %.1f s, %d ticks sur le chemin, %d portes manquées, %d remises en piste"
			% [manager.tick * Simulation.DT, on_branch, missed[0], put_back[0]])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "finished")
	assert_gt(on_branch, Simulation.ticks(4.0), "went down the branch")
	assert_eq(missed[0], 0, "the branch is a valid way round")
	assert_eq(put_back[0], 0, "never put back")
	# Where the two ways overlap, at the mouth, the kart may count as on either:
	# a metre at most, not a lurch.
	assert_lt(largest_drop, 1.5, "never went back in the standings")


func test_a_projectile_let_go_on_the_branch_runs_down_it_and_back_onto_the_road() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, InputSource.new())]
	_race = Races.build(self, slots, 1, Races.ITEMS, DEFINITION)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.place_on_grid()
	manager.powers.begin(manager)
	manager.phase = RaceManager.Phase.RACING
	var path := _race.track.path
	var branch := path.branches[0]
	var frame := branch.frame_at(branch.total_length - 60.0)
	var hazard := manager.powers.add_hazard(PROJECTILE.hazard(), PROJECTILE, -1,
			frame.origin + frame.basis.x * 1.0, -frame.basis.z)
	assert_not_null(hazard)
	assert_eq(hazard.route, 1, "let go on the branch")
	var widest := 0.0
	var furthest := 0.0
	var ticks := 0
	while ticks < Simulation.ticks(15.0) and manager.powers.hazards.has(hazard):
		manager.step()
		ticks += 1
		var place := path.locate(hazard.position)
		widest = maxf(widest, absf(path.lateral_offset(hazard.position, place[0], int(place[1]))))
		furthest = maxf(furthest, place[0] - _fork().to)
	gut.p("Projectile sur le chemin : %.1f m au plus du milieu de la route, %.0f m au-delà de la sortie"
			% [widest, furthest])
	assert_lt(widest, DEFINITION.road_width * 0.5, "on the road all along")
	assert_gt(furthest, 30.0, "down the branch and on along the road")
