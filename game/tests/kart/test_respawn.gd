extends GutTest
## The referee puts karts back on the road when they fall or stray too far
## off course, and leaves them alone when they only cut across the grass.

const CIRCUIT: TrackDef = preload("res://tracks/circuit_gris.tres")

var _track: Track
var _manager: RaceManager
var _kart: Kart


func _race() -> void:
	_track = Track.new()
	_track.definition = CIRCUIT
	add_child_autofree(_track)
	if _track.path == null:
		_track.build()
	await wait_physics_frames(2)
	_kart = Kart.new()
	_kart.stats = KartStats.new()
	_kart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child_autofree(_kart)
	_manager = autofree(RaceManager.new())
	var race_slots: Array[PlayerSlot] = [PlayerSlot.local_human(0, 1, InputSource.new())]
	_manager.setup(0, race_slots)
	var race_karts: Array[Kart] = [_kart]
	_manager.set_karts(race_karts)
	_manager.set_track(_track)
	_manager.place_on_grid()


## Moves the kart by hand to `point`, motionless, as if it had got there.
func _teleport(point: Vector3) -> void:
	var moved := _kart.capture_state()
	moved.transform = Transform3D(Basis.IDENTITY, point)
	moved.velocity = Vector3.ZERO
	_kart.restore_state(moved)


func _drive_on_road(distance: float) -> void:
	var frame := _track.path.frame_at(distance)
	_teleport(frame.origin + Vector3.UP * _kart.rest_height())
	_manager.step()


func test_grid_start_puts_the_kart_on_its_slot() -> void:
	await _race()
	var slot := _track.grid_transform(0)
	assert_almost_eq(_kart.global_position.distance_to(slot.origin + Vector3.UP * _kart.rest_height()), 0.0, 1e-3)
	assert_almost_eq((-_kart.global_basis.z).distance_to(-slot.basis.z), 0.0, 1e-5, "facing along the track")


func test_a_kart_that_falls_is_put_back_where_it_left_the_road() -> void:
	await _race()
	_drive_on_road(150.0)
	_teleport(Vector3(60.0, -30.0, -20.0))
	var respawned := [0]
	_manager.kart_respawned.connect(func(_slot: int) -> void: respawned[0] += 1)
	_manager.step()
	assert_eq(respawned[0], 1, "put back at once")
	var back := _track.path.frame_at(150.0 - RaceManager.RESPAWN_SETBACK)
	assert_almost_eq(Vector2(_kart.global_position.x, _kart.global_position.z).distance_to(
			Vector2(back.origin.x, back.origin.z)), 0.0, 1e-3, "on the centre line, just before")
	assert_eq(_kart.state.velocity, Vector3.ZERO, "motionless")


func test_a_kart_far_off_course_comes_back_after_a_while() -> void:
	await _race()
	_drive_on_road(320.0)
	var deep_inside := Vector3(95.0, 0.0, -20.0)
	_teleport(deep_inside + Vector3.UP * _kart.rest_height())
	for i: int in Simulation.ticks(RaceManager.OFF_COURSE_TIME) - 5:
		_manager.step()
	assert_lt(_kart.global_position.distance_to(deep_inside), 1.0, "not straight away")
	for i: int in 10:
		_manager.step()
	var back := _track.path.frame_at(320.0 - RaceManager.RESPAWN_SETBACK)
	assert_lt(Vector2(_kart.global_position.x, _kart.global_position.z).distance_to(
			Vector2(back.origin.x, back.origin.z)), 1.0, "then back on the road")


func test_a_kart_thrown_just_over_the_outer_wall_comes_back() -> void:
	await _race()
	_drive_on_road(180.0)
	var frame := _track.path.frame_at(185.0)
	var behind_wall := frame.origin + frame.basis.x * -_track.path.inside_side() \
			* (absf(_track.wall_offsets().y) + 3.0)
	_teleport(behind_wall + Vector3.UP * _kart.rest_height())
	for i: int in Simulation.ticks(RaceManager.OFF_COURSE_TIME) + 5:
		_manager.step()
	var back := _track.path.frame_at(180.0 - RaceManager.RESPAWN_SETBACK)
	assert_lt(Vector2(_kart.global_position.x, _kart.global_position.z).distance_to(
			Vector2(back.origin.x, back.origin.z)), 1.0, "3 m behind the wall is already out")


func test_cutting_across_the_grass_or_taking_the_shortcut_is_left_alone() -> void:
	await _race()
	var respawned := [0]
	_manager.kart_respawned.connect(func(_slot: int) -> void: respawned[0] += 1)
	var near_edge := _track.path.frame_at(100.0)
	_teleport(near_edge.origin + near_edge.basis.x * _track.path.inside_side() * 15.0
			+ Vector3.UP * _kart.rest_height())
	for i: int in 300:
		_manager.step()
	var from := _track.path.frame_at(CIRCUIT.shortcut_from).origin
	var to := _track.path.frame_at(CIRCUIT.shortcut_to).origin
	_teleport(from.lerp(to, 0.5) + Vector3.UP * _kart.rest_height())
	for i: int in 300:
		_manager.step()
	assert_eq(respawned[0], 0, "grass next to the road and the shortcut are fair game")
