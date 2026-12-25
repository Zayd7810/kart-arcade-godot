class_name NetLatencySim
extends RefCounted
## Schedules outgoing game packets using an injected clock and a private seed.

const MAX_DELAY_MS: int = 500
const MAX_JITTER_MS: int = 250
const MAX_LOSS_PERCENT: int = 50
const RETRY_DELAY_MS: int = 100
const ARG_PREFIX: String = "--latence="

class Settings:
	var delay_ms: int
	var jitter_ms: int
	var loss_percent: int

	func _init(delay: int = 0, jitter: int = 0, loss: int = 0) -> void:
		delay_ms = clampi(delay, 0, MAX_DELAY_MS)
		jitter_ms = clampi(jitter, 0, MAX_JITTER_MS)
		loss_percent = clampi(loss, 0, MAX_LOSS_PERCENT)

	func is_active() -> bool:
		return delay_ms > 0 or jitter_ms > 0 or loss_percent > 0


class Packet:
	var data: PackedByteArray
	var peer_id: int
	var mode: MultiplayerPeer.TransferMode
	var channel: int
	var due_ms: int
	var sequence: int

	func _init(bytes: PackedByteArray, target: int, transfer: MultiplayerPeer.TransferMode,
			lane: int) -> void:
		data = bytes
		peer_id = target
		mode = transfer
		channel = lane


var settings := Settings.new()
var _rng := RandomNumberGenerator.new()
var _queue: Array[Packet] = []
var _reliable_due: Dictionary[Vector2i, int] = {}
var _sequence: int = 0


func _init(seed_value: int) -> void:
	_rng.seed = seed_value


static func command_line(args: PackedStringArray) -> Settings:
	var result: Settings = null
	for arg: String in args:
		if not arg.begins_with(ARG_PREFIX):
			continue
		var values := arg.trim_prefix(ARG_PREFIX).split(",")
		if values.size() == 3 and values[0].is_valid_int() and values[1].is_valid_int() \
				and values[2].is_valid_int():
			result = Settings.new(values[0].to_int(), values[1].to_int(), values[2].to_int())
	return result


func enqueue(packet: Packet, now_ms: int) -> void:
	var reliable := packet.mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var delay := settings.delay_ms
	if settings.jitter_ms > 0:
		delay += _rng.randi_range(-settings.jitter_ms, settings.jitter_ms)
	delay = maxi(delay, 0)
	if settings.loss_percent > 0 and _rng.randi_range(1, 100) <= settings.loss_percent:
		if not reliable:
			return
		delay += RETRY_DELAY_MS
	packet.due_ms = now_ms + delay
	if reliable:
		var stream := Vector2i(packet.peer_id, packet.channel)
		packet.due_ms = maxi(packet.due_ms, _reliable_due.get(stream, now_ms))
		_reliable_due[stream] = packet.due_ms
	packet.sequence = _sequence
	_sequence += 1
	_queue.append(packet)


func take_ready(now_ms: int) -> Array[Packet]:
	var ready: Array[Packet] = []
	var pending: Array[Packet] = []
	for packet: Packet in _queue:
		if packet.due_ms <= now_ms:
			ready.append(packet)
		else:
			pending.append(packet)
	_queue = pending
	ready.sort_custom(func(a: Packet, b: Packet) -> bool:
		return a.sequence < b.sequence if a.due_ms == b.due_ms else a.due_ms < b.due_ms)
	return ready


func has_pending() -> bool:
	return not _queue.is_empty()


func last_reliable_due() -> int:
	var latest: int = -1
	for packet: Packet in _queue:
		if packet.mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE:
			latest = maxi(latest, packet.due_ms)
	return latest


func discard_peer(peer_id: int) -> void:
	_queue = _queue.filter(func(packet: Packet) -> bool: return packet.peer_id != peer_id)
	for stream: Vector2i in _reliable_due.keys():
		if stream.x == peer_id:
			_reliable_due.erase(stream)


func clear() -> void:
	_queue.clear()
	_reliable_due.clear()
