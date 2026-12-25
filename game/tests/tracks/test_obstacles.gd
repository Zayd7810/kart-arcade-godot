extends GutTest
## Moving obstacles of a track (TrackObstacle, circuit des limites, part 2,
## piece 6a): a pendulum that swings with the race tick alone, how Track
## shows it, and what it does to a kart it hits (ObstacleContacts).

const Lab := preload("res://tests/support/driving_lab.gd")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")
const GREY: TrackDef = preload("res://tracks/circuit_gris.tres")

## Along the oval's first straight.
const PIVOT_DISTANCE: float = 100.0

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)


func _pendulum() -> TrackObstacle:
	var obstacle := TrackObstacle.new()
	obstacle.distance = PIVOT_DISTANCE
	return obstacle


## An oval: a 200 m straight, a half turn, another straight, another half
## turn; the pendulum of the circuit des limites on the first straight.
func _oval() -> TrackDef:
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
	var obstacle := _pendulum()
	var limits := LIMITS.obstacles[0]
	for property: String in ["pivot_height", "chain_length", "ball_radius", "period", "swing", "phase",
			"hit_time", "speed_kept", "extra_push"]:
		obstacle.set(property, limits.get(property))
	definition.obstacles = [obstacle]
	return definition


func _built(definition: TrackDef) -> Track:
	var track := Track.new()
	track.definition = definition
	_world.add_child(track)
	if track.path == null:
		track.build()
	await wait_physics_frames(2)
	return track


## A kart resting `offset` metres right of the centre line, at the pivot's
## distance plus `ahead`, facing along the road.
func _kart_at(track: Track, offset: float, ahead: float = 0.0) -> Kart:
	var frame := track.path.frame_at(PIVOT_DISTANCE + ahead)
	return Lab.spawn_at(_world, Transform3D(frame.basis, frame.origin + frame.basis.x * offset))


func _lasting(levers: KartLevers) -> RunningEffect:
	var lever := LeverEffect.new()
	lever.levers = levers
	return RunningEffect.create(RunningEffect.Kind.LASTING, null, lever, 600, -1)


## Ticks from `from` to `to` with `kart` left to itself (no input); the
## hits of the pendulum on it, in order.
func _hits_on(track: Track, kart: Kart, from: int, to: int) -> Array[int]:
	var hits: Array[int] = []
	var karts: Array[Kart] = [kart]
	for tick: int in range(from, to):
		kart.simulate(KartInput.new())
		for hit: Vector2i in ObstacleContacts.resolve(karts, track, tick):
			hits.append(tick)
	return hits


# --- The pendulum alone -----------------------------------------------------------

func test_the_pendulum_moves_with_the_tick_alone_and_comes_back_each_period() -> void:
	var obstacle := _pendulum()
	var ticks := obstacle.period_ticks()
	assert_eq(ticks, Simulation.ticks(obstacle.period), "a whole number of ticks")
	assert_eq(obstacle.angle_at(0), 0.0, "phase 0: upright at tick 0")
	assert_gt(obstacle.turn_rate_at(0), 0.0, "swinging to the right")
	assert_almost_eq(obstacle.angle_at(ticks / 4), deg_to_rad(obstacle.swing), 1e-9, "widest on the right")
	assert_almost_eq(obstacle.angle_at(3 * ticks / 4), -deg_to_rad(obstacle.swing), 1e-9, "widest on the left")
	for tick: int in [-7, 0, 13, 101, 5000]:
		assert_eq(obstacle.angle_at(tick + ticks), obstacle.angle_at(tick), "bit for bit a period later")
		assert_eq(obstacle.angle_at(tick + 37 * ticks), obstacle.angle_at(tick), "and many periods later")
	obstacle.phase = 0.25
	assert_almost_eq(obstacle.angle_at(0), deg_to_rad(obstacle.swing), 1e-9, "a phase shifts it")


func test_the_ball_goes_as_its_velocity_says_and_rises_at_the_ends_of_its_swing() -> void:
	var obstacle := _pendulum()
	var pivot := Transform3D(Basis.IDENTITY, Vector3(3.0, 20.0, -4.0))
	var ticks := obstacle.period_ticks()
	for tick: int in [0, 17, ticks / 4 - 3, ticks / 2 + 9, 200]:
		var measured := (obstacle.ball_at(pivot, tick + 1) - obstacle.ball_at(pivot, tick - 1)) \
				/ (2.0 * Simulation.DT)
		assert_almost_eq(obstacle.ball_velocity(pivot, tick).distance_to(measured), 0.0, 0.05,
				"velocity at tick %d" % tick)
		assert_almost_eq(obstacle.ball_at(pivot, tick).distance_to(pivot.origin), obstacle.chain_length, 1e-4,
				"on its chain")
	var lowest := obstacle.ball_at(pivot, 0)
	var widest := obstacle.ball_at(pivot, ticks / 4)
	assert_almost_eq(lowest.y, pivot.origin.y - obstacle.chain_length, 1e-4, "lowest in the middle")
	assert_gt(widest.y - lowest.y, 1.0, "higher at the end of its swing")
	assert_gt(widest.x - pivot.origin.x, 7.0, "out past the edge of a 14 m road")


# --- On a track -------------------------------------------------------------------

func test_a_track_hangs_the_pendulum_over_its_road_and_shows_the_ball_where_the_tick_says() -> void:
	var track := await _built(_oval())
	assert_eq(track.obstacle_pivots.size(), 1)
	var obstacle := track.definition.obstacles[0]
	var pivot := track.obstacle_pivots[0]
	var frame := track.path.frame_at(PIVOT_DISTANCE)
	assert_almost_eq(pivot.origin.distance_to(frame.origin + Vector3.UP * obstacle.pivot_height), 0.0, 1e-6,
			"pivot right above the centre line")
	assert_almost_eq(pivot.basis.x.dot(frame.basis.x), 1.0, 1e-6, "swinging across the road")
	assert_almost_eq(pivot.basis.y.dot(Vector3.UP), 1.0, 1e-6, "hanging upright")
	var ball: Node3D = track.get_node("Pendule 0/Boule")
	for tick: int in [0, 31, 77, 160]:
		track.show_obstacles(tick)
		assert_almost_eq(ball.global_position.distance_to(obstacle.ball_at(pivot, tick)), 0.0, 1e-4,
				"ball drawn where it is at tick %d" % tick)
	assert_not_null(track.get_node_or_null("Portique 0"), "a gantry carries it")


func test_no_track_without_obstacles_gets_any() -> void:
	var track := await _built(GREY)
	assert_eq(track.obstacle_pivots.size(), 0)
	assert_eq(track.get_children().filter(func(node: Node) -> bool: return node.name.begins_with("Pendule")).size(), 0)


func test_the_ball_sweeps_the_whole_road_low_but_passes_over_karts_at_the_ends_of_its_swing() -> void:
	var track := await _built(_oval())
	var obstacle := track.definition.obstacles[0]
	var ticks := obstacle.period_ticks()
	var half_road := track.definition.road_width * 0.5
	var kart := _kart_at(track, 0.0)
	var edge := half_road - kart.stats.chassis_size.x * 0.5
	var karts: Array[Kart] = [kart]
	for offset: float in [-edge, -3.5, 0.0, 3.5, edge]:
		var touched := 0
		for tick: int in ticks:
			var frame := track.path.frame_at(PIVOT_DISTANCE)
			kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * offset
					+ frame.basis.y * kart.rest_height()))
			touched += ObstacleContacts.resolve(karts, track, tick).size()
		assert_gt(touched, 0, "a kart resting %.1f m from the middle is hit at some point" % offset)
	# At the end of its swing, the ball hangs over the kart's own side: it
	# passes over a kart right under it.
	for side: float in [-1.0, 1.0]:
		var tick := ticks / 4 if side > 0.0 else 3 * ticks / 4
		var under := track.path.lateral_offset(obstacle.ball_at(track.obstacle_pivots[0], tick), PIVOT_DISTANCE)
		var frame := track.path.frame_at(PIVOT_DISTANCE)
		kart.place(Transform3D(frame.basis, frame.origin + frame.basis.x * clampf(under, -edge, edge)
				+ frame.basis.y * kart.rest_height()))
		assert_eq(ObstacleContacts.resolve(karts, track, tick).size(), 0,
				"widest on the %s, it passes over a kart under it" % ("right" if side > 0.0 else "left"))


func test_a_resting_kart_the_ball_runs_into_spins_and_is_thrown_the_way_it_goes_once() -> void:
	var track := await _built(_oval())
	var obstacle := track.definition.obstacles[0]
	var kart := _kart_at(track, 1.0)
	var start := kart.state.transform.origin
	# From well before it comes (on the left, swinging right) to well after.
	var hits := _hits_on(track, kart, -40, 30)
	assert_eq(hits.size(), 1, "hit once: %s" % [hits])
	var right := track.obstacle_pivots[0].basis.x
	assert_gt(kart.state.transform.origin.distance_to(start), 1.0, "knocked away")
	assert_gt((kart.state.transform.origin - start).dot(right), 1.0, "to the right, the way the ball went")
	assert_gt(kart.state.spin_ticks, 0, "still spinning")
	assert_lte(kart.state.spin_ticks, Simulation.ticks(obstacle.hit_time))


func test_a_pendulum_does_not_move_a_remotely_driven_kart() -> void:
	var track := await _built(_oval())
	var kart := _kart_at(track, 0.0)
	var before := kart.capture_state()
	var karts: Array[Kart] = [kart]
	var mask := PackedByteArray([1])
	var period := track.definition.obstacles[0].period_ticks()
	var hits := 0
	for tick: int in period:
		hits += ObstacleContacts.resolve(karts, track, tick, mask).size()
	assert_eq(hits, 0)
	assert_eq(kart.state.to_array(), before.to_array())
	assert_gt(_hits_on(track, kart, 0, period).size(), 0, "the ball would hit a locally driven kart")


func test_a_kart_driving_into_the_ball_loses_at_least_a_third_of_its_speed_and_spins() -> void:
	var track := await _built(_oval())
	var obstacle := track.definition.obstacles[0]
	# 20 m/s, timed to meet the ball in the middle of the road (tick 0).
	var kart := _kart_at(track, 0.0, -2.2 - 20.0 * 15.0 / Simulation.TICK_RATE)
	var forward := -kart.state.transform.basis.z
	kart.state.velocity = forward * 20.0
	var karts: Array[Kart] = [kart]
	var before := 0.0
	var after := 0.0
	const NO_HIT: int = -999
	var hit_tick := NO_HIT
	for tick: int in range(-15, 15):
		var throttle := KartInput.new()
		throttle.throttle = 1.0
		kart.simulate(throttle)
		var speed := Vector2(kart.state.velocity.x, kart.state.velocity.z).length()
		if not ObstacleContacts.resolve(karts, track, tick).is_empty():
			assert_eq(hit_tick, NO_HIT, "hit once")
			hit_tick = tick
			before = speed
			after = Vector2(kart.state.velocity.x, kart.state.velocity.z).dot(Vector2(forward.x, forward.z))
	assert_ne(hit_tick, NO_HIT, "it meets the ball")
	gut.p("Kart à %.1f m/s dans la boule au tick %d : %.1f m/s vers l'avant après" % [before, hit_tick, after])
	assert_lte(after, before * obstacle.speed_kept + 0.01, "at least a third of its speed gone")
	assert_gt(after, before * 0.6, "but thrown aside, not stopped dead")
	var right := track.obstacle_pivots[0].basis.x
	assert_gt(absf(kart.state.velocity.dot(right)), obstacle.extra_push, "across the road")
	assert_gt(kart.state.spin_ticks, 0, "spinning")


func test_a_ghost_goes_through_and_an_untouchable_kart_is_only_pushed_aside() -> void:
	var track := await _built(_oval())
	var ghost_levers := KartLevers.new()
	ghost_levers.ghost = true
	var ghost := _kart_at(track, 1.0)
	ghost.add_effect(_lasting(ghost_levers))
	var start := ghost.state.transform.origin
	assert_eq(_hits_on(track, ghost, -40, 30).size(), 0, "a ghost is never hit")
	assert_almost_eq(ghost.state.transform.origin.distance_to(start), 0.0, 0.05, "nor moved")

	var untouchable_levers := KartLevers.new()
	untouchable_levers.untouchable = true
	ghost.free()
	var untouchable := _kart_at(track, 1.0)
	untouchable.add_effect(_lasting(untouchable_levers))
	var moved := 0.0
	var karts: Array[Kart] = [untouchable]
	for tick: int in range(-40, 30):
		untouchable.simulate(KartInput.new())
		assert_eq(ObstacleContacts.resolve(karts, track, tick).size(), 0, "no hit told")
		assert_eq(untouchable.state.spin_ticks, 0, "no spin")
		moved = maxf(moved, untouchable.state.transform.origin.distance_to(start))
	assert_gt(moved, 1.0, "but pushed out of the ball's way")


func test_a_shield_does_not_stop_the_pendulum_and_is_kept() -> void:
	var track := await _built(_oval())
	var kart := _kart_at(track, 1.0)
	var shield := RunningEffect.create(RunningEffect.Kind.LASTING, null, ShieldEffect.new(), 600, 0)
	kart.add_effect(shield)
	assert_eq(_hits_on(track, kart, -40, 30).size(), 1, "the track is not an attack: hit all the same")
	assert_has(kart.state.effects, shield, "the shield is still there for a real attack")


# --- In a race --------------------------------------------------------------------

func test_the_referee_moves_the_pendulum_with_the_race_tick_and_tells_of_each_hit() -> void:
	var track := await _built(_oval())
	var obstacle := track.definition.obstacles[0]
	var kart := _kart_at(track, 0.0)
	kart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var manager := RaceManager.new()
	_world.add_child(manager)
	var slots: Array[PlayerSlot] = [PlayerSlot.new(0, PlayerSlot.Kind.BOT, ReplayInputSource.new())]
	manager.setup(1, slots)
	var karts: Array[Kart] = [kart]
	manager.set_karts(karts)
	manager.set_track(track)
	var hits: Array[Array] = []
	manager.obstacle_hit.connect(func(slot: int, which: int) -> void: hits.append([slot, manager.tick, which]))
	var ball: Node3D = track.get_node("Pendule 0/Boule")
	var ticks := obstacle.period_ticks()
	for k: int in ticks + 10:
		manager.step()
		assert_almost_eq(ball.global_position.distance_to(obstacle.ball_at(track.obstacle_pivots[0], manager.tick - 1)),
				0.0, 1e-4, "ball shown where the hits of the tick were worked out")
	assert_gt(hits.size(), 0, "a kart resting in the middle of the road is hit")
	assert_eq(hits[0][0], 0, "kart 0")
	assert_eq(hits[0][2], 0, "by the pendulum")


func test_the_limits_circuit_hangs_its_pendulum_over_the_landing_before_the_bridge() -> void:
	assert_eq(LIMITS.obstacles.size(), 1, "one pendulum")
	var obstacle := LIMITS.obstacles[0]
	var path := TrackPath.of(LIMITS)
	var piece := -1
	for i: int in LIMITS.segments.size():
		if LIMITS.segments[i].label == "Palier avant le pont":
			piece = i
	var span := path.segment_range(piece)
	assert_eq(path.segment_at(obstacle.distance), piece, "on the landing before the bridge")
	assert_gt(obstacle.distance - span.x, 20.0, "clear of the climb's transition")
	assert_gt(span.y - obstacle.distance, 20.0, "and of the bridge")
	var frame := path.frame_at(obstacle.distance)
	assert_almost_eq(frame.basis.y.dot(Vector3.UP), 1.0, 1e-6, "on level road")
	assert_false(LIMITS.doubled_by_branch(obstacle.distance, path.total_length), "on no fork")
	for row: float in LIMITS.item_rows:
		assert_gt(absf(row - obstacle.distance), 50.0, "away from the boxes")
	var sweep := obstacle.chain_length * sin(deg_to_rad(obstacle.swing)) + obstacle.ball_radius
	assert_lt(sweep, LIMITS.road_width * 0.5 + LIMITS.shoulder_width, "never into the wall")
	assert_eq(obstacle.hit_message, "Touché par le pendule !")
