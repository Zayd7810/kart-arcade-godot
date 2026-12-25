class_name ReplayInputSource
extends InputSource
## Plays back recorded inputs, one per tick (docs §4.3). Supports either a
## full frame array or compact change records (tick + input). Ticks outside the
## recording return a neutral input.

var _frames: Array[KartInput] = []
var _start_tick: int = 0
var _tick_count: int = 0
var _change_ticks := PackedInt32Array()
var _change_inputs: Array[KartInput] = []
var _cursor: int = -1
var _last_rel: int = -1


func _init(frames: Array[KartInput] = [], start_tick: int = 0) -> void:
	_frames = frames
	_start_tick = start_tick
	_tick_count = frames.size()


## Builds a replay source from compact `[relative_tick, input]` changes.
static func from_changes(ticks: PackedInt32Array, inputs: Array[KartInput],
		total_ticks: int, start_tick: int = 0) -> ReplayInputSource:
	assert(ticks.size() == inputs.size(), "ReplayInputSource.from_changes expects matching ticks and inputs")
	var source := ReplayInputSource.new([], start_tick)
	source._change_ticks = ticks
	source._change_inputs = inputs
	source._tick_count = maxi(0, total_ticks)
	return source


func frame_count() -> int:
	return _tick_count


func poll(tick: int) -> KartInput:
	var rel := tick - _start_tick
	if rel < 0 or rel >= _tick_count:
		return KartInput.new()
	if not _frames.is_empty():
		return _frames[rel].copy()
	if _change_ticks.is_empty():
		return KartInput.new()
	if rel < _last_rel:
		_cursor = -1
	_last_rel = rel
	while _cursor + 1 < _change_ticks.size() and _change_ticks[_cursor + 1] <= rel:
		_cursor += 1
	if _cursor < 0:
		return KartInput.new()
	return _change_inputs[_cursor].copy()
