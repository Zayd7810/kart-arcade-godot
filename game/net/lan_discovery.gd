class_name LanDiscovery
extends Node
## UDP announcements are independent of the ENet connection.

signal sessions_changed

const PORT: int = 24681
const BROADCAST_ADDRESS: String = "255.255.255.255"
const ANNOUNCE_INTERVAL_MS: int = 1000
const EXPIRY_MS: int = 3000
const MAX_PACKET_BYTES: int = 256

var _socket: PacketPeerUDP
var _games: Dictionary[String, Dictionary] = {}
var _announcement: String = ""
var _next_announcement: int
## Where announcements go: the limited broadcast leaves by a single network
## card on Windows (a VirtualBox one, if any), so each local network also
## gets its own broadcast (a.b.c.255).
var _targets: PackedStringArray = []
var _target_port: int = PORT


func _ready() -> void:
	set_process(false)


func _exit_tree() -> void:
	stop()


func listen(port: int = PORT) -> Error:
	stop()
	var socket := PacketPeerUDP.new()
	var error := socket.bind(port, "0.0.0.0")
	if error == OK:
		_socket = socket
		set_process(true)
	return error


func announce(host_name: String, game_port: int, players: int, maximum: int,
		address: String = BROADCAST_ADDRESS, port: int = PORT) -> Error:
	stop()
	var socket := PacketPeerUDP.new()
	socket.set_broadcast_enabled(true)
	var error := socket.set_dest_address(address, port)
	if error == OK:
		_socket = socket
		_target_port = port
		_targets = broadcast_targets(IP.get_local_addresses()) if address == BROADCAST_ADDRESS 				else PackedStringArray([address])
		update_announcement(host_name, game_port, players, maximum)
		set_process(true)
	return error


func update_announcement(host_name: String, game_port: int, players: int, maximum: int) -> void:
	_announcement = encode(host_name, game_port, players, maximum)
	_next_announcement = 0


func stop() -> void:
	set_process(false)
	if _socket != null:
		_socket.close()
		_socket = null
	_announcement = ""
	if not _games.is_empty():
		_games.clear()
		sessions_changed.emit()


func sessions() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for game: Dictionary in _games.values():
		found.append(game.duplicate())
	return found


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not _announcement.is_empty():
		if now >= _next_announcement:
			for target: String in _targets:
				_socket.set_dest_address(target, _target_port)
				_socket.put_packet(_announcement.to_utf8_buffer())
			_next_announcement = now + ANNOUNCE_INTERVAL_MS
		return
	var changed := false
	for i: int in mini(_socket.get_available_packet_count(), 64):
		var packet := _socket.get_packet()
		if packet.size() <= MAX_PACKET_BYTES:
			var message := packet.get_string_from_utf8()
			if message.to_utf8_buffer() == packet:
				changed = _remember(message, _socket.get_packet_ip(), now) or changed
	if _expire(now) or changed:
		sessions_changed.emit()


func _remember(packet: String, address: String, now: int) -> bool:
	var game := decode(packet)
	if game.is_empty():
		return false
	game["address"] = address
	var key := "%s:%d" % [address, game["port"]]
	var old: Dictionary = _games.get(key, {})
	var changed: bool = old.is_empty() or old["name"] != game["name"] or old["players"] != game["players"] \
			or old["maximum"] != game["maximum"]
	game["seen"] = now
	_games[key] = game
	return changed


func _expire(now: int) -> bool:
	var changed := false
	for key: String in _games.keys():
		if now - int(_games[key]["seen"]) >= EXPIRY_MS:
			_games.erase(key)
			changed = true
	return changed


## The limited broadcast, then a.b.c.255 for each local IPv4 address
## (home networks are /24), the likeliest real network first.
static func broadcast_targets(local_addresses: PackedStringArray) -> PackedStringArray:
	var targets := PackedStringArray([BROADCAST_ADDRESS])
	for address: String in lan_addresses(local_addresses):
		var target := address.substr(0, address.rfind(".")) + ".255"
		if not targets.has(target):
			targets.append(target)
	return targets


## The IPv4 addresses worth showing or announcing on, without loopback and
## link-local ones, the likeliest real network first: VirtualBox host-only
## (192.168.56.x) and Hyper-V, WSL or Docker (172.16 to 172.31) come last.
static func lan_addresses(local_addresses: PackedStringArray) -> PackedStringArray:
	var real := PackedStringArray()
	var virtual := PackedStringArray()
	for address: String in local_addresses:
		if not address.is_valid_ip_address() or ":" in address 				or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		var parts := address.split(".")
		var second := parts[1].to_int()
		if address.begins_with("192.168.56.") or (parts[0] == "172" and second >= 16 and second <= 31):
			virtual.append(address)
		else:
			real.append(address)
	real.append_array(virtual)
	return real


static func encode(host_name: String, game_port: int, players: int, maximum: int) -> String:
	return "projet-kart|%d|%s|%d|%d/%d" % [
		NetLobby.PROTOCOL, NetRaceConfig.clean_name(host_name), game_port, players, maximum]


static func decode(packet: String) -> Dictionary:
	var fields := packet.split("|")
	if fields.size() != 5 or fields[0] != "projet-kart" or fields[1] != str(NetLobby.PROTOCOL):
		return {}
	if fields[2].is_empty() or fields[2] != NetRaceConfig.clean_name(fields[2]) or not fields[3].is_valid_int():
		return {}
	var seats := fields[4].split("/")
	if seats.size() != 2 or not seats[0].is_valid_int() or not seats[1].is_valid_int():
		return {}
	var game_port := fields[3].to_int()
	var players := seats[0].to_int()
	var maximum := seats[1].to_int()
	if game_port < 1 or game_port > 65535 or players < 1 or players > maximum or maximum > RaceSession.KART_COUNT:
		return {}
	return {"name": fields[2], "port": game_port, "players": players, "maximum": maximum}
