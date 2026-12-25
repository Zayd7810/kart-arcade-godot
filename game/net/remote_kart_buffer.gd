class_name RemoteKartBuffer
extends RefCounted
## Samples the sender's timeline a little behind real time, one kart at a time.

const DELAY_TICKS: int = 4
const MAX_DELAY_TICKS: int = 10
const MAX_EXTRAPOLATION_TICKS: int = 6
const TELEPORT_DISTANCE: float = 6.0
const HISTORY_TICKS: int = 60
const CLOCK_WINDOW_TICKS: int = 120
const CLOCK_CORRECTION_PER_TICK: float = 0.25
const CONTACT_CORRECTION_METRES: float = 0.25

class Frame extends RefCounted:
	var tick: int
	var state: NetKartState
	var teleported: bool

## True for the first sample and on the tick a teleport is displayed.
var jumped: bool = false
var contact_uncertain: bool = false
var read_tick: float = -1.0
var delay_ticks: int = DELAY_TICKS
var history_ticks: int = HISTORY_TICKS

var _frames: Array[Frame] = []
# Sliding maximum and minimum of (local arrival tick, sender minus arrival).
var _offsets: Array[Vector2i] = []
var _late_offsets: Array[Vector2i] = []
var _clock_offset: int
var _last_read_local_tick: int = -1
var _last_teleport_tick: int = -1
var _shown_position: Vector3


func receive(tick: int, state: NetKartState, local_tick: int) -> bool:
	var frame := Frame.new()
	if not _frames.is_empty():
		var last: Frame = _frames.back()
		if tick <= last.tick:
			return false
		frame.teleported = state.rewind_tick > last.state.rewind_tick \
				or state.warp_tick > last.state.warp_tick \
				or (tick - last.tick <= NetKartSync.SEND_INTERVAL_TICKS \
					and last.state.position.distance_to(state.position) > TELEPORT_DISTANCE)
	frame.tick = tick
	frame.state = state
	_frames.append(frame)
	while _frames.size() > 1 and _frames[0].tick < tick - history_ticks:
		_frames.pop_front()
	var offset := tick - local_tick
	while not _offsets.is_empty() and _offsets[-1].y <= offset:
		_offsets.pop_back()
	_offsets.append(Vector2i(local_tick, offset))
	while not _late_offsets.is_empty() and _late_offsets[-1].y >= offset:
		_late_offsets.pop_back()
	_late_offsets.append(Vector2i(local_tick, offset))
	return true


func latest() -> NetKartState:
	return null if _frames.is_empty() else _frames[-1].state


## Sender time at the low end of the observed transit times.
func sender_tick(local_tick: int) -> int:
	return local_tick + _clock_offset


## Read an approximate old pose for the host's rewind safety check.
func rewind_preview() -> NetKartState:
	if _frames.is_empty():
		return null
	var wanted := _frames[-1].tick - RewindHistory.DELAY
	for i: int in range(_frames.size() - 1, -1, -1):
		var frame := _frames[i]
		if frame.tick <= wanted:
			return frame.state if frame.state.racing and wanted - frame.tick <= MAX_EXTRAPOLATION_TICKS else null
	return null


func sample(local_tick: int) -> NetKartState:
	jumped = false
	if _frames.is_empty():
		return null
	var elapsed := maxi(0, local_tick - _last_read_local_tick)
	_advance_clock(local_tick)
	var result := _sample_pose()
	contact_uncertain = jumped or read_tick > _frames[-1].tick + MAX_EXTRAPOLATION_TICKS
	if not jumped:
		# A fresh pose can come in well ahead of a frozen or extrapolated kart.
		var metres_per_tick := maxf(1.4, result.velocity.length() * Simulation.DT + 0.25)
		var shown := _shown_position.move_toward(result.position, elapsed * metres_per_tick)
		contact_uncertain = contact_uncertain or shown.distance_to(result.position) > CONTACT_CORRECTION_METRES
		result.position = shown
	_shown_position = result.position
	return result


func _sample_pose() -> NetKartState:
	var before := _frames[0]
	for after: Frame in _frames:
		if read_tick < after.tick:
			if after == before or after.teleported:
				return before.state.copy()
			var weight := (read_tick - before.tick) / float(after.tick - before.tick)
			return _interpolate(before.state, after.state, weight)
		if after.teleported and after.tick > _last_teleport_tick:
			jumped = true
			_last_teleport_tick = after.tick
		before = after
	var extra_ticks := minf(read_tick - before.tick, MAX_EXTRAPOLATION_TICKS)
	var result := before.state.copy()
	result.position += result.velocity * (extra_ticks * Simulation.DT)
	return result


func _advance_clock(local_tick: int) -> void:
	while not _offsets.is_empty() and _offsets[0].x < local_tick - CLOCK_WINDOW_TICKS:
		_offsets.pop_front()
	while not _late_offsets.is_empty() and _late_offsets[0].x < local_tick - CLOCK_WINDOW_TICKS:
		_late_offsets.pop_front()
	if not _offsets.is_empty():
		_clock_offset = _offsets[0].y
		var variation := _clock_offset - _late_offsets[0].y
		# The minimum covers one lost 30 Hz update. A fraction of the
		# measured spread adds headroom without chasing every late arrival.
		delay_ticks = clampi(NetKartSync.SEND_INTERVAL_TICKS + floori(variation * 0.5),
				DELAY_TICKS, MAX_DELAY_TICKS)
	var target := float(local_tick + _clock_offset - delay_ticks)
	if _last_read_local_tick < 0:
		read_tick = target
		jumped = true
	elif local_tick > _last_read_local_tick:
		var elapsed := float(local_tick - _last_read_local_tick)
		var next := read_tick + elapsed
		var error := target - next
		var correction := elapsed * CLOCK_CORRECTION_PER_TICK
		read_tick = next + clampf(error, -correction, correction)
	_last_read_local_tick = local_tick


static func _interpolate(before: NetKartState, after: NetKartState, weight: float) -> NetKartState:
	var result := (before if weight < 0.5 else after).copy()
	result.position = before.position.lerp(after.position, weight)
	result.orientation = before.orientation.slerp(after.orientation, weight)
	result.velocity = before.velocity.lerp(after.velocity, weight)
	result.steer = lerpf(before.steer, after.steer, weight)
	return result
