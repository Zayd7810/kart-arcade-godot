extends GutTest
## Unit tests for GhostRecording (binary encode/decode, interpolation, invalid
## files) and TimeTrialRecords (persistence per circuit and lap count).

const TEST_DIR := "user://test_ghost_unit"
const TEST_RECORDS := "user://test_ghost_unit/records_chrono.cfg"


func after_each() -> void:
	var da := DirAccess.open(TEST_DIR)
	if da != null:
		da.list_dir_begin()
		while true:
			var entry := da.get_next()
			if entry.is_empty():
				break
			if not da.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR.path_join(entry)))
		da.list_dir_end()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))


func test_ghost_encode_decode_round_trip_and_file_save_load() -> void:
	var ghost := GhostRecording.new()
	ghost.track_id = "circuit_gris"
	ghost.laps = 3
	ghost.kart_stats_path = "res://kart/stats/vitesse.tres"
	ghost.body_color = Color(0.85, 0.22, 0.2, 1.0)
	ghost.add_pose(0, Vector3(1.5, 0.55, -10.0), Quaternion(Vector3.UP, 0.25), 0.0, 0.0, 0, false)
	ghost.add_pose(2, Vector3(1.75, 0.55, -12.5), Quaternion(Vector3.UP, 0.4), -0.65, 24.5, -1, true)
	ghost.add_pose(4, Vector3(2.2, 0.6, -15.0), Quaternion(Vector3.UP, 0.55), 0.3, 28.0, 1, false)
	ghost.finish(5, null)

	var bytes := ghost.encode()
	var decoded := GhostRecording.decode(bytes)
	assert_not_null(decoded)
	if decoded == null:
		return
	assert_eq(decoded.version, GhostRecording.FORMAT_VERSION)
	assert_eq(decoded.laps, 3)
	assert_eq(decoded.sample_interval, 2)
	assert_eq(decoded.duration_ticks, 5)
	assert_eq(decoded.kart_stats_path, "res://kart/stats/vitesse.tres")
	assert_almost_eq(decoded.body_color.r, ghost.body_color.r, 0.01)
	assert_almost_eq(decoded.body_color.g, ghost.body_color.g, 0.01)
	assert_almost_eq(decoded.body_color.b, ghost.body_color.b, 0.01)
	assert_eq(decoded.frames.size(), 3)
	assert_eq(decoded.frames[1].tick, 2)
	assert_almost_eq(decoded.frames[1].position.distance_to(Vector3(1.75, 0.55, -12.5)), 0.0, 1e-5)
	assert_almost_eq(decoded.frames[1].orientation.angle_to(Quaternion(Vector3.UP, 0.4)), 0.0, 1e-5)
	assert_almost_eq(decoded.frames[1].steer, -0.65, 1e-5)
	assert_almost_eq(decoded.frames[1].forward_speed, 24.5, 1e-5)
	assert_eq(decoded.frames[1].drift_direction, -1)
	assert_true(decoded.frames[1].boosting)

	var path := GhostRecording.file_path("circuit_gris", 3, TEST_DIR)
	assert_eq(ghost.save_file(path), OK)
	var from_disk := GhostRecording.load_file(path)
	assert_not_null(from_disk)
	assert_eq(from_disk.frames.size(), 3)
	assert_eq(from_disk.duration_ticks, 5)


func test_ghost_interpolates_between_two_poses_and_ends_at_duration() -> void:
	var ghost := GhostRecording.new()
	var q0 := Quaternion(Vector3.UP, 0.0)
	var q2 := Quaternion(Vector3.UP, 1.0)
	ghost.add_pose(0, Vector3(0.0, 0.5, 0.0), q0, 0.0, 10.0, 0, false)
	ghost.add_pose(2, Vector3(4.0, 1.5, -6.0), q2, 0.8, 20.0, 1, true)
	ghost.finish(2, null)

	var start := ghost.sample(0.0)
	assert_not_null(start)
	assert_almost_eq(start.position.distance_to(Vector3(0.0, 0.5, 0.0)), 0.0, 1e-5)

	var mid := ghost.sample(1.0)
	assert_not_null(mid)
	assert_almost_eq(mid.position.distance_to(Vector3(2.0, 1.0, -3.0)), 0.0, 1e-5)
	assert_true(mid.orientation.is_equal_approx(Quaternion(Vector3.UP, 0.5)))
	# Quaternion components are 32-bit floats: 1 ULP in dot near 1.0 yields ~7e-4 rad in angle_to().
	assert_almost_eq(mid.orientation.angle_to(Quaternion(Vector3.UP, 0.5)), 0.0, 1e-3)
	assert_almost_eq(mid.steer, 0.4, 1e-5)
	assert_almost_eq(mid.forward_speed, 15.0, 1e-5)

	assert_null(ghost.sample(-0.5), "before start signal")
	assert_null(ghost.sample(2.1), "disappears past the end of its recording")


func test_corrupted_empty_and_wrong_version_ghost_files_are_ignored() -> void:
	assert_null(GhostRecording.load_file(TEST_DIR.path_join("absent.bin")), "missing file ignored")
	assert_null(GhostRecording.decode(PackedByteArray()), "empty bytes ignored")

	var ghost := GhostRecording.new()
	ghost.add_pose(0, Vector3.ZERO, Quaternion.IDENTITY, 0.0, 0.0)
	ghost.finish(0, null)
	var valid := ghost.encode()
	for size: int in valid.size():
		assert_null(GhostRecording.decode(valid.slice(0, size)), "truncated to %d bytes" % size)

	var trailing := valid.duplicate()
	trailing.append(0)
	assert_null(GhostRecording.decode(trailing), "trailing byte ignored")

	var wrong_magic := valid.duplicate()
	wrong_magic[0] = 0
	assert_null(GhostRecording.decode(wrong_magic), "wrong magic ignored")

	var wrong_version := valid.duplicate()
	wrong_version[4] = GhostRecording.FORMAT_VERSION + 1
	assert_null(GhostRecording.decode(wrong_version), "other version ignored")

	var bad_quat := ghost.encode()
	# Corrupt orientation.x..w to zero (non-normalized) at frame start.
	var frame_offset := GhostRecording.HEADER_BYTES
	for offset: int in range(frame_offset + 16, frame_offset + 32):
		bad_quat[offset] = 0
	assert_null(GhostRecording.decode(bad_quat), "non-normalized quaternion ignored")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var empty_path := TEST_DIR.path_join("vide.bin")
	var f_empty := FileAccess.open(empty_path, FileAccess.WRITE)
	f_empty.close()
	assert_null(GhostRecording.load_file(empty_path), "empty file ignored")

	var garbage_path := TEST_DIR.path_join("corrompu.bin")
	var f_garbage := FileAccess.open(garbage_path, FileAccess.WRITE)
	f_garbage.store_string("pas un fantome valide")
	f_garbage.close()
	assert_null(GhostRecording.load_file(garbage_path), "corrupted file ignored")


func test_records_replace_only_on_better_times_and_reload_identically() -> void:
	var initial := TimeTrialRecords.load_record("circuit_gris", 3, TEST_RECORDS)
	assert_false(initial.has_best_time())
	assert_false(initial.has_best_lap())

	var first := TimeTrialRecords.save_run("circuit_gris", 3, 95.40, 31.20,
			PackedFloat64Array([32.10, 63.30, 95.40]), TEST_RECORDS)
	assert_eq(first.error, OK)
	assert_true(first.new_best_time)
	assert_true(first.new_best_lap)
	assert_lt(first.previous_best_time, 0.0)

	var slower := TimeTrialRecords.save_run("circuit_gris", 3, 98.00, 32.00,
			PackedFloat64Array([32.50, 65.00, 98.00]), TEST_RECORDS)
	assert_false(slower.new_best_time, "longer total time does not replace record")
	assert_false(slower.new_best_lap, "longer lap does not replace best lap")
	assert_almost_eq(slower.record.best_time, 95.40, 1e-6)
	assert_almost_eq(slower.record.best_lap, 31.20, 1e-6)

	var faster_lap_only := TimeTrialRecords.save_run("circuit_gris", 3, 96.10, 30.45,
			PackedFloat64Array([33.00, 65.65, 96.10]), TEST_RECORDS)
	assert_false(faster_lap_only.new_best_time)
	assert_true(faster_lap_only.new_best_lap, "shorter best lap updates independently")
	assert_almost_eq(faster_lap_only.record.best_time, 95.40, 1e-6)
	assert_almost_eq(faster_lap_only.record.best_lap, 30.45, 1e-6)

	var faster_total := TimeTrialRecords.save_run("circuit_gris", 3, 94.15, 30.80,
			PackedFloat64Array([31.50, 62.30, 94.15]), TEST_RECORDS)
	assert_true(faster_total.new_best_time)
	assert_false(faster_total.new_best_lap)

	# Separate record per lap count and per circuit.
	TimeTrialRecords.save_run("circuit_gris", 1, 30.10, 30.10,
			PackedFloat64Array([30.10]), TEST_RECORDS)
	TimeTrialRecords.save_run("circuit_limites", 3, 140.0, 45.0,
			PackedFloat64Array([47.0, 95.0, 140.0]), TEST_RECORDS)

	var reloaded := TimeTrialRecords.load_record("circuit_gris", 3, TEST_RECORDS)
	assert_almost_eq(reloaded.best_time, 94.15, 1e-6)
	assert_almost_eq(reloaded.best_lap, 30.45, 1e-6)
	assert_eq(reloaded.lap_splits.size(), 3)
	assert_almost_eq(reloaded.lap_splits[1], 62.30, 1e-6)

	var one_lap := TimeTrialRecords.load_record("circuit_gris", 1, TEST_RECORDS)
	assert_almost_eq(one_lap.best_time, 30.10, 1e-6)
	var other_track := TimeTrialRecords.load_record("circuit_limites", 3, TEST_RECORDS)
	assert_almost_eq(other_track.best_time, 140.0, 1e-6)
