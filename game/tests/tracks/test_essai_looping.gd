extends GutTest
## Drives the circuit from the menu in Jolt, including the loop and the two
## banked turns, with a test driver and the normal race referee.

const Lab := preload("res://tests/support/driving_lab.gd")
const Races := preload("res://tests/support/race_lab.gd")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const DEFINITION: TrackDef = preload("res://tracks/essai_looping.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")


func test_layout_closes_and_the_loop_has_clear_level_lanes() -> void:
	var path := TrackPath.of(DEFINITION)
	var start := path.frame_at(0.0)
	var end := path.end_frame()
	assert_almost_eq(end.origin.distance_to(start.origin), 0.0, 1e-3, "same position and height")
	assert_almost_eq(end.basis.z.distance_to(start.basis.z), 0.0, 1e-5, "same heading")
	assert_almost_eq(end.basis.y.distance_to(start.basis.y), 0.0, 1e-5, "same bank")

	var loop := DEFINITION.segments[1]
	var width := DEFINITION.road_width + 2.0 * (DEFINITION.shoulder_width + DEFINITION.wall_thickness)
	assert_between(loop.loop_radius, 8.0, 10.0)
	assert_gt(absf(loop.loop_shift), width, "entry and exit clear each other's rails")
	var span := path.segment_range(1)
	for joint: float in [span.x, span.y]:
		for offset: float in [-0.01, 0.0, 0.01]:
			var up := path.frame_at(joint + offset).basis.y
			assert_almost_eq(up.dot(Vector3.UP), 1.0, 1e-5, "level on both sides of the joint")


func test_racing_line_gaps_use_height_on_the_loop_and_overhang() -> void:
	var track := Track.new()
	track.definition = DEFINITION
	add_child_autofree(track)
	var line := RacingLine.lines_of(track)[0]
	for segment: int in [1, 4]:
		var span := track.path.segment_range(segment)
		var index := line.index_at_track_distance((span.x + span.y) * 0.5)
		assert_eq(line.holding_points[index], 1)
		var point := line.points[index]
		var road := track.path.frame_at(line.alongs[index])
		assert_eq(line.closest_index(point + road.basis.y * 0.55), index)
		assert_almost_eq(line.gap_to(index, point + Vector3.UP * 3.0), 3.0, 1e-4)
		var next := index + 1
		assert_almost_eq(line.distances[next] - line.distances[index],
				point.distance_to(line.points[next]), 1e-6)


func test_both_barriers_share_an_edge_at_each_holding_road_joint() -> void:
	var track := Track.new()
	track.definition = DEFINITION
	add_child_autofree(track)
	var path := track.path
	var walls := _barrier_faces(track, "Murs/Collision")
	var rails := _barrier_faces(track, "Rails/Collision")
	var offsets := track.wall_offsets().abs()
	# From the run-up through the loop, wall, overhang and return to level.
	for next: int in range(1, 8):
		var previous := next - 1
		var frame := path.frame_at(path.segment_range(next).x)
		var across := frame.basis.x
		if next == 1 or next == 2:
			across = path.loop_across(1)
		var top := frame.origin + frame.basis.y * DEFINITION.wall_height
		for side: float in [-1.0, 1.0]:
			var inner := top + across * (side * offsets.x)
			var outer := top + across * (side * offsets.y)
			var wall_edges := _count_edges(walls, inner, outer)
			var rail_edges := _count_edges(rails, inner, outer)
			var expected_walls := int(not path.holds(previous)) + int(not path.holds(next))
			var joint := "%s → %s, side %d" % [DEFINITION.segments[previous].label,
					DEFINITION.segments[next].label, int(side)]
			assert_eq(wall_edges, expected_walls, "wall ends at the joint: " + joint)
			assert_eq(rail_edges, 2 - expected_walls, "rail ends at the same joint: " + joint)


func _barrier_faces(track: Track, collision_path: NodePath) -> PackedVector3Array:
	var collision := track.get_node(collision_path) as CollisionShape3D
	return (collision.shape as ConcavePolygonShape3D).get_faces()


func _count_edges(faces: PackedVector3Array, from: Vector3, to: Vector3) -> int:
	const TOLERANCE: float = 0.001
	var count := 0
	for i: int in range(0, faces.size(), 3):
		var has_from := false
		var has_to := false
		for k: int in range(i, i + 3):
			has_from = has_from or faces[k].distance_to(from) < TOLERANCE
			has_to = has_to or faces[k].distance_to(to) < TOLERANCE
		count += int(has_from and has_to)
	return count


func test_a_kart_drives_the_loop_from_rest_without_turning_the_wheel() -> void:
	var track := Track.new()
	track.definition = DEFINITION
	add_child_autofree(track)
	await wait_physics_frames(2)
	var path := track.path
	var span := path.segment_range(1)
	var kart := Lab.spawn_at(track, path.frame_at(DEFINITION.start_distance))
	var throttle := KartInput.create(1.0, 0.0, 0.0)
	var distance := DEFINITION.start_distance
	var entry_speed := 0.0
	var highest_bank := 0.0
	var speed_upside_down := 0.0
	var airborne := 0
	for tick: int in Simulation.ticks(12.0):
		kart.simulate(throttle)
		distance = path.closest_distance(kart.global_position, distance)
		airborne += 0 if kart.is_grounded() else 1
		if distance < span.x:
			entry_speed = kart.get_forward_speed()
		var bank := kart.global_basis.y.angle_to(Vector3.UP)
		if bank > highest_bank:
			highest_bank = bank
			speed_upside_down = kart.get_forward_speed()
		if distance >= span.y + 10.0:
			break
	gut.p("Looping R%.0f : %.1f m/s à l'entrée, %.1f tête en bas, %.1f dix mètres après la sortie" % [
			DEFINITION.segments[1].loop_radius, entry_speed, speed_upside_down, kart.get_forward_speed()])
	assert_gte(distance, span.y + 10.0, "out on the next straight")
	assert_gt(rad_to_deg(highest_bank), 175.0, "upside down at the top")
	assert_eq(airborne, 0, "grounded from the run-up through the exit")
	assert_lt(absf(path.lateral_offset(kart.global_position, distance)), 0.25, "out near the centre")


func test_the_autopilot_finishes_two_laps_without_losing_the_road() -> void:
	var pilot := AutopilotSource.new()
	pilot.drive_in_plane = true
	var race := Races.build(self, [PlayerSlot.local_human(0, 1, pilot)], 1, null, DEFINITION)
	autofree(race.world)
	await wait_physics_frames(2)
	var manager := race.manager
	var path := race.track.path
	var kart := race.karts[0]
	pilot.kart = kart
	pilot.path = path
	watch_signals(manager)
	manager.start_race()
	var airborne := 0
	var widest := 0.0
	var first_airborne_at := NAN
	var tilt_by_piece := PackedFloat64Array()
	tilt_by_piece.resize(path.segment_count())
	for tick: int in Simulation.ticks(90.0):
		manager.step()
		if manager.is_racing():
			var distance := manager.track_distance(0)
			var piece := path.segment_at(distance)
			var tilt := rad_to_deg(kart.global_basis.y.angle_to(Vector3.UP))
			tilt_by_piece[piece] = maxf(tilt_by_piece[piece], tilt)
			widest = maxf(widest, absf(path.lateral_offset(kart.global_position, distance)))
			if not kart.is_grounded():
				if airborne == 0:
					first_airborne_at = distance
				airborne += 1
		if manager.phase == RaceManager.Phase.FINISHED or get_signal_emit_count(manager, "kart_respawned") > 0:
			break
	gut.p("%.1f m par tour, %.1f s en course, écart maximal %.2f m, inclinaisons %s" % [
			path.total_length, (manager.tick - manager.go_tick) * Simulation.DT, widest, tilt_by_piece])
	assert_eq(manager.progress.laps_done(0), 2, "two laps counted by the referee")
	assert_eq(manager.phase, RaceManager.Phase.FINISHED)
	assert_eq(get_signal_emit_count(manager, "kart_respawned"), 0, "never put back")
	assert_eq(airborne, 0, "grounded on every racing tick (first loss at %.2f m)" % first_airborne_at)
	assert_lt(widest, DEFINITION.road_width * 0.5, "stayed on the road")
	assert_gt(tilt_by_piece[1], 175.0, "drove upside down in the loop")
	assert_between(tilt_by_piece[3], 88.0, 98.0, "drove on the wall")
	assert_gt(tilt_by_piece[4], 100.0, "drove under the overhang")


func test_easy_bots_finish_without_losing_the_holding_road() -> void:
	await _check_bot_pack(Races.EASY)


func test_medium_bots_finish_without_losing_the_holding_road() -> void:
	await _check_bot_pack(Races.MEDIUM)


func test_hard_bots_finish_without_losing_the_holding_road() -> void:
	await _check_bot_pack(Races.HARD)


func _check_bot_pack(skill: BotSkill) -> void:
	const KART_COUNT: int = 8
	var race := Races.build(self, Races.bots(KART_COUNT, skill), 1, null, DEFINITION)
	autofree(race.world)
	await wait_physics_frames(2)
	var manager := race.manager
	var path := race.track.path
	manager.start_race()
	var respawns: Array[int] = []
	var misses: Array[int] = []
	manager.kart_respawned.connect(func(slot: int) -> void: respawns.append(slot))
	manager.checkpoint_missed.connect(func(slot: int) -> void: misses.append(slot))
	var entries: Array[float] = []
	var entry_order := PackedInt32Array()
	var exit_order := PackedInt32Array()
	var laps: Array[float] = []
	manager.lap_completed.connect(func(slot: int, _lap: int) -> void:
		laps.append(manager.progress.last_lap_times[slot]))
	var airborne := 0
	var bad_inputs := 0
	var lifted_on_entry := 0
	var first_loss := ""
	var losses := PackedInt32Array()
	losses.resize(path.segment_count())
	var contacts := 0
	var before := PackedInt32Array()
	before.resize(KART_COUNT)
	var committed := PackedByteArray()
	committed.resize(KART_COUNT)
	var entry := path.segment_range(1).x
	for tick: int in Simulation.ticks(100.0):
		for i: int in KART_COUNT:
			var along := manager.track_distance(i)
			before[i] = -1 if manager.progress.has_finished(i) else path.segment_at(along)
			committed[i] = int(along >= entry - 20.0 and along < entry)
		manager.step()
		contacts += manager.contacts
		if tick >= manager.go_tick:
			for i: int in KART_COUNT:
				if before[i] < 0:
					continue
				var along := manager.track_distance(i)
				var piece := path.segment_at(along)
				var kart := race.karts[i]
				if path.is_loop(piece) and not path.is_loop(before[i]):
					entries.append(kart.get_forward_speed())
					entry_order.append(i)
				if committed[i] and manager.get_input(i).throttle != 1.0:
					lifted_on_entry += 1
				if path.is_loop(before[i]):
					if not path.is_loop(piece):
						exit_order.append(i)
					var input := manager.get_input(i)
					if input.throttle != 1.0 or input.brake != 0.0 or input.steer != 0.0 or input.drift \
							or input.use_item or input.use_ability:
						bad_inputs += 1
				if path.holds(piece) and not kart.is_grounded():
					if airborne == 0:
						first_loss = "kart %d, tick %d, %.2f m, %.2f m/s, lat %.2f, turn %.2f" % [
							i, tick, along, kart.get_forward_speed(), path.lateral_offset(kart.global_position, along),
							manager.get_input(i).steer]
					airborne += 1
					losses[piece] += 1
		if manager.phase == RaceManager.Phase.FINISHED:
			break
	var entries_text := "aucune"
	if not entries.is_empty():
		entries_text = "%.2f–%.2f m/s" % [entries.min(), entries.max()]
	gut.p("%s, %d bots : %d entrées à %s, tours %.2f–%.2f s, %d ticks en l’air, %d remises en piste" % [
		skill.display_name, KART_COUNT, entries.size(), entries_text, laps.min() if not laps.is_empty() else NAN,
		laps.max() if not laps.is_empty() else NAN,
		airborne, respawns.size()])
	gut.p("Détail %s, contacts %d : %s" % [losses, contacts, first_loss])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, skill.display_name)
	assert_eq(misses.size(), 0, skill.display_name + ": no missed gate")
	assert_eq(respawns.size(), 0, skill.display_name + ": no respawn")
	assert_eq(airborne, 0, skill.display_name + ": no loss of contact (" + first_loss + ")")
	assert_eq(lifted_on_entry, 0, skill.display_name + ": full throttle in the last 20 m of the run-up")
	assert_eq(bad_inputs, 0, skill.display_name + ": full throttle and no steering, drift or firing in the loop")
	assert_eq(entry_order, exit_order, skill.display_name + ": no overtake in the loop")
	assert_eq(entries.size(), KART_COUNT * DEFINITION.laps, skill.display_name + ": each bot entered every lap")
	if not entries.is_empty():
		assert_gt(float(entries.min()), 24.0, skill.display_name + ": arrived with a full run-up")


func test_a_bot_keeps_its_projectile_until_it_leaves_the_loop() -> void:
	var race := Races.build(self, Races.bots(1, Races.MEDIUM), 1, Races.ITEMS, DEFINITION)
	autofree(race.world)
	await wait_physics_frames(2)
	var manager := race.manager
	var path := race.track.path
	var span := path.segment_range(1)
	manager.start_race()
	while manager.track_distance(0) < span.x and manager.tick < Simulation.ticks(15.0):
		manager.step()
	assert_between(manager.track_distance(0), span.x, span.y, "reached the helix")
	var projectile := PROJECTILE.duplicate() as ItemDef
	projectile.bot_wait_max = 0.0
	manager.items.held[0] = projectile
	manager.items.uses_left[0] = 1
	manager.items.ready_ticks[0] = manager.tick
	var fired: Array[float] = []
	manager.items.item_used.connect(func(slot: int, _item: ItemDef) -> void:
		fired.append(manager.track_distance(slot)))
	for tick: int in Simulation.ticks(5.0):
		manager.step()
		if not fired.is_empty():
			break
	assert_eq(fired.size(), 1, "the bot eventually uses its projectile")
	if not fired.is_empty():
		assert_gte(fired[0], float(span.y), "fires only after leaving the helix")
