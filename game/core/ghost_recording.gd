class_name GhostRecording
extends RefCounted
## Compact binary recording of a kart's poses every 2 ticks for Time Trial
## ghosts, stored in user://fantomes/<track>_<laps>.bin.

const GHOST_DIR: String = "user://fantomes"
const MAGIC: int = 0x504B4748 # "PKGH"
const FORMAT_VERSION: int = 1
const SAMPLE_INTERVAL: int = 2
const HEADER_BYTES: int = 23
const FRAME_BYTES: int = 41
const MAX_FRAMES: int = 200000
const MAX_STATS_PATH_BYTES: int = 1024


class Pose extends RefCounted:
	var tick: int = 0
	var position: Vector3 = Vector3.ZERO
	var orientation: Quaternion = Quaternion.IDENTITY
	var steer: float = 0.0
	var forward_speed: float = 0.0
	var drift_direction: int = 0
	var boosting: bool = false

	func copy() -> Pose:
		var clone := Pose.new()
		clone.tick = tick
		clone.position = position
		clone.orientation = orientation
		clone.steer = steer
		clone.forward_speed = forward_speed
		clone.drift_direction = drift_direction
		clone.boosting = boosting
		return clone


var version: int = FORMAT_VERSION
var track_id: String = ""
var laps: int = 1
var sample_interval: int = SAMPLE_INTERVAL
var duration_ticks: int = 0
var kart_stats_path: String = ""
var body_color: Color = Color(0.85, 0.22, 0.2)
var frames: Array[Pose] = []


static func file_path(p_track_id: String, p_laps: int, dir: String = GHOST_DIR) -> String:
	var clean_track := p_track_id if not p_track_id.is_empty() else "circuit"
	return dir.path_join("%s_%d.bin" % [clean_track, maxi(1, p_laps)])


func record_kart(rel_tick: int, racer: Kart) -> void:
	if racer == null:
		return
	var state := racer.state
	add_pose(rel_tick, state.transform.origin, state.transform.basis.get_rotation_quaternion().normalized(),
			state.steer, racer.get_forward_speed(), state.drift_direction, racer.is_boosting())


func add_pose(rel_tick: int, pos: Vector3, orient: Quaternion, steer_val: float, speed_val: float,
		drift_dir: int = 0, is_boost: bool = false) -> void:
	if rel_tick < 0:
		return
	if not frames.is_empty() and rel_tick <= frames[-1].tick:
		return
	var pose := Pose.new()
	pose.tick = rel_tick
	pose.position = pos
	pose.orientation = orient.normalized()
	pose.steer = steer_val
	pose.forward_speed = speed_val
	pose.drift_direction = clampi(drift_dir, -1, 1)
	pose.boosting = is_boost
	frames.append(pose)
	if rel_tick > duration_ticks:
		duration_ticks = rel_tick


func finish(end_rel_tick: int, racer: Kart = null) -> void:
	var clamped_end := maxi(0, end_rel_tick)
	if racer != null and (frames.is_empty() or frames[-1].tick < clamped_end):
		record_kart(clamped_end, racer)
	duration_ticks = maxi(duration_ticks, clamped_end)


## Interpolates the ghost pose at fractional race tick `tick_pos` (0 at start
## signal). Returns null outside [0, duration_ticks] or when empty.
func sample(tick_pos: float) -> Pose:
	if frames.is_empty() or not is_finite(tick_pos):
		return null
	if tick_pos < 0.0 or tick_pos > float(duration_ticks):
		return null
	var count := frames.size()
	if count == 1 or tick_pos <= float(frames[0].tick):
		return frames[0].copy()
	if tick_pos >= float(frames[count - 1].tick):
		return frames[count - 1].copy()

	var lo := 0
	var hi := count - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if float(frames[mid].tick) <= tick_pos:
			lo = mid
		else:
			hi = mid
	var a := frames[lo]
	var b := frames[lo + 1]
	var span := float(b.tick - a.tick)
	var weight := clampf((tick_pos - float(a.tick)) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var pose := Pose.new()
	pose.tick = roundi(tick_pos)
	pose.position = a.position.lerp(b.position, weight)
	pose.orientation = a.orientation.slerp(b.orientation, weight)
	pose.steer = lerpf(a.steer, b.steer, weight)
	pose.forward_speed = lerpf(a.forward_speed, b.forward_speed, weight)
	pose.drift_direction = b.drift_direction if weight >= 0.5 else a.drift_direction
	pose.boosting = b.boosting if weight >= 0.5 else a.boosting
	return pose


func encode() -> PackedByteArray:
	var stats_bytes := kart_stats_path.to_utf8_buffer()
	var stream := StreamPeerBuffer.new()
	stream.put_u32(MAGIC)
	stream.put_u16(version)
	stream.put_u16(maxi(1, laps))
	stream.put_u8(maxi(1, sample_interval))
	stream.put_u32(maxi(0, duration_ticks))
	stream.put_u8(body_color.r8)
	stream.put_u8(body_color.g8)
	stream.put_u8(body_color.b8)
	stream.put_u8(body_color.a8)
	stream.put_u16(stats_bytes.size())
	stream.put_u32(frames.size())
	if not stats_bytes.is_empty():
		stream.put_data(stats_bytes)
	for pose: Pose in frames:
		stream.put_u32(pose.tick)
		stream.put_float(pose.position.x)
		stream.put_float(pose.position.y)
		stream.put_float(pose.position.z)
		stream.put_float(pose.orientation.x)
		stream.put_float(pose.orientation.y)
		stream.put_float(pose.orientation.z)
		stream.put_float(pose.orientation.w)
		stream.put_float(pose.steer)
		stream.put_float(pose.forward_speed)
		var flags := (clampi(pose.drift_direction, -1, 1) + 1) | (4 if pose.boosting else 0)
		stream.put_u8(flags)
	return stream.data_array


static func decode(data: PackedByteArray) -> GhostRecording:
	if data.size() < HEADER_BYTES:
		return null
	var stream := StreamPeerBuffer.new()
	stream.data_array = data
	if stream.get_u32() != MAGIC:
		return null
	var ver := stream.get_u16()
	if ver != FORMAT_VERSION:
		return null
	var decoded := GhostRecording.new()
	decoded.version = ver
	decoded.laps = stream.get_u16()
	decoded.sample_interval = stream.get_u8()
	decoded.duration_ticks = stream.get_u32()
	decoded.body_color = Color(stream.get_u8() / 255.0, stream.get_u8() / 255.0,
			stream.get_u8() / 255.0, stream.get_u8() / 255.0)
	var stats_len := stream.get_u16()
	var count := stream.get_u32()
	if decoded.laps < 1 or decoded.sample_interval < 1 or count == 0 or count > MAX_FRAMES \
			or stats_len > MAX_STATS_PATH_BYTES:
		return null
	if data.size() != HEADER_BYTES + stats_len + count * FRAME_BYTES:
		return null
	if stats_len > 0:
		decoded.kart_stats_path = data.slice(HEADER_BYTES, HEADER_BYTES + stats_len).get_string_from_utf8()
		stream.seek(HEADER_BYTES + stats_len)
	var prev_tick := -1
	for _i: int in count:
		var pose := Pose.new()
		pose.tick = stream.get_u32()
		pose.position = Vector3(stream.get_float(), stream.get_float(), stream.get_float())
		pose.orientation = Quaternion(stream.get_float(), stream.get_float(), stream.get_float(),
				stream.get_float())
		pose.steer = stream.get_float()
		pose.forward_speed = stream.get_float()
		var flags := stream.get_u8()
		if flags > 7 or (flags & 3) == 3:
			return null
		pose.drift_direction = (flags & 3) - 1
		pose.boosting = (flags & 4) != 0
		if pose.tick <= prev_tick or pose.tick > decoded.duration_ticks \
				or not pose.position.is_finite() or not pose.orientation.is_normalized() \
				or not is_finite(pose.steer) or not is_finite(pose.forward_speed):
			return null
		prev_tick = pose.tick
		decoded.frames.append(pose)
	return decoded


func save_file(path: String) -> Error:
	var dir := path.get_base_dir()
	if not dir.is_empty():
		var dir_err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		if dir_err != OK:
			return dir_err
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(encode())
	file.close()
	return OK


static func load_file(path: String) -> GhostRecording:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	return decode(bytes)
