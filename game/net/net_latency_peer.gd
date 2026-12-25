extends MultiplayerPeerExtension
## Wraps ENet at the point where SceneMultiplayer has serialized each message.
## The queue only changes outgoing game packets. ENet still owns the connection.

var _peer: ENetMultiplayerPeer
var _sim: NetLatencySim
var _connected: Dictionary[int, bool] = {}
var _target: int = TARGET_PEER_BROADCAST
var _mode: TransferMode = TRANSFER_MODE_RELIABLE
var _channel: int = 0


func _init(peer: ENetMultiplayerPeer, sim: NetLatencySim) -> void:
	_peer = peer
	_sim = sim
	_peer.peer_connected.connect(_on_connected)
	_peer.peer_disconnected.connect(_on_disconnected)


func _on_connected(id: int) -> void:
	_connected[id] = true
	peer_connected.emit(id)


func _on_disconnected(id: int) -> void:
	_forget_peer(id)
	peer_disconnected.emit(id)


func _forget_peer(id: int) -> void:
	_connected.erase(id)
	_sim.discard_peer(id)


func _put_packet_script(data: PackedByteArray) -> Error:
	if not _sim.settings.is_active() and not _sim.has_pending():
		return _send(data, _target, _mode, _channel)
	if _peer.get_connection_status() != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	var now := Time.get_ticks_msec()
	if _target > 0:
		if not _connected.has(_target):
			return ERR_INVALID_PARAMETER
		_sim.enqueue(NetLatencySim.Packet.new(data, _target, _mode, _channel), now)
	else:
		# Capture recipients now: a player joining later must not receive old packets.
		for id: int in _connected:
			if id != -_target:
				_sim.enqueue(NetLatencySim.Packet.new(data, id, _mode, _channel), now)
	return OK


func _send(data: PackedByteArray, target: int, mode: TransferMode, channel: int) -> Error:
	_peer.set_target_peer(target)
	_peer.transfer_mode = mode
	_peer.transfer_channel = channel
	return _peer.put_packet(data)


func _poll() -> void:
	_peer.poll()
	if _peer.get_connection_status() == CONNECTION_CONNECTED and _sim.has_pending():
		for packet: NetLatencySim.Packet in _sim.take_ready(Time.get_ticks_msec()):
			_send(packet.data, packet.peer_id, packet.mode, packet.channel)


func _close() -> void:
	_sim.clear()
	_connected.clear()
	_peer.close()


func _disconnect_peer(id: int, force: bool) -> void:
	_peer.disconnect_peer(id, force)
	if force:
		_forget_peer(id)


func _get_packet_script() -> PackedByteArray:
	return _peer.get_packet()


func _get_available_packet_count() -> int:
	return _peer.get_available_packet_count()


func _get_max_packet_size() -> int:
	return _peer.get_max_packet_size()


func _get_packet_peer() -> int:
	return _peer.get_packet_peer()


func _get_packet_channel() -> int:
	return _peer.get_packet_channel()


func _get_packet_mode() -> TransferMode:
	return _peer.get_packet_mode()


func _set_target_peer(id: int) -> void:
	_target = id


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _get_unique_id() -> int:
	return _peer.get_unique_id()


func _is_server() -> bool:
	return _peer.get_unique_id() == TARGET_PEER_SERVER


func _is_server_relay_supported() -> bool:
	return _peer.is_server_relay_supported()


func _set_refuse_new_connections(enabled: bool) -> void:
	_peer.set_refuse_new_connections(enabled)


func _is_refusing_new_connections() -> bool:
	return _peer.is_refusing_new_connections()


func _get_connection_status() -> ConnectionStatus:
	return _peer.get_connection_status()
