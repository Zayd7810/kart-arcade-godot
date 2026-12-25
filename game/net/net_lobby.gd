class_name NetLobby
extends Node
## The host owns the roster, room settings and start signal.

signal roster_changed
signal settings_changed
signal race_started(config: NetRaceConfig, local_peer_id: int)
signal room_reopened
signal join_failed(reason: String)
signal host_left
signal kart_states_received(sender_id: int, data: PackedByteArray)
signal item_use_requested(seat: int, tick: int, aim_back: bool)
signal ulti_use_requested(seat: int, tick: int)
signal ulti_gauges_received(values: PackedFloat64Array)
signal rewind_reported(seat: int, order: int, from: Transform3D, to: Transform3D)
signal item_incident_reported(seat: int, tick: int, incident: NetItemWire.Incident)
signal item_event_received(tick: int, kind: int, data: Array)
signal item_world_received(tick: int, rows: Array)
signal race_pong(peer_id: int, tick: int)
signal countdown_started
signal race_seat_taken_over(seat: int)
signal finish_countdown_started(ticks: int)
signal kart_finish_reported(seat: int, time: float, best_lap: float)
signal kart_finish_announced(seat: int, time: float, best_lap: float)
signal race_results_received(times: PackedFloat64Array, best_laps: PackedFloat64Array,
	final_standings: PackedInt32Array, arrivals: PackedInt32Array)

const PROTOCOL: int = 7
const GAME_PORT: int = 24680
const HOST_ID: int = 1
const VERSION_MISMATCH: String = "Version différente"
const ROOM_FULL: String = "Salle pleine"
const CANNOT_CONNECT: String = "Connexion impossible"
const RACE_IN_PROGRESS: String = "Course déjà lancée"
const HOST_LEFT: String = "L'hôte a quitté la partie"
const JOIN_TIMEOUT_MS: int = 5000
const PEER_TIMEOUT_MIN_MS: int = 1500
const PEER_TIMEOUT_MAX_MS: int = 4000
const PEER_PING_INTERVAL_MS: int = 200
const CLOSE_GRACE_SECONDS: float = 0.25
const FINISH_DELAY_TICKS: int = 45 * Simulation.TICK_RATE
const CHANNEL_COUNT: int = 3
const LatencyPeer := preload("res://net/net_latency_peer.gd")

enum Role { IDLE, HOST, CLIENT }

var role: Role = Role.IDLE
var admitted: bool = false
var in_race: bool = false
var max_players: int = RaceSession.KART_COUNT
var game_port: int = GAME_PORT
var local_name: String = "Joueur"
var character_path: String = "res://abilities/personnages/fonceur.tres"
var kart_stats_path: String = "res://kart/stats/equilibre.tres"
var decks: Array[PackedStringArray] = NetRaceConfig.empty_decks()
var roster: Array[Dictionary] = []
var settings: NetRaceConfig
var latency := NetLatencySim.new(Time.get_ticks_usec())
var race_ping_ms: int = -1

var _api: SceneMultiplayer
var _path: NodePath
var _peer: ENetMultiplayerPeer
var _transport: MultiplayerPeer
var _rng := RandomNumberGenerator.new()
var _join_deadline: int
var _pending: Dictionary[int, int] = {}
var _race_seed: int
## Only the human pilots who are still in the current race.
var _race_seats: Dictionary[int, int] = {}
var _ready_peers: Dictionary[int, bool] = {}
var _countdown_announced: bool = false
var _last_item_event_id: int = 0


func _ready() -> void:
	_path = get_path()
	_api = SceneMultiplayer.new()
	get_tree().set_multiplayer(_api, _path)
	_api.connected_to_server.connect(_send_hello)
	_api.connection_failed.connect(_fail_join.bind(CANNOT_CONNECT))
	_api.server_disconnected.connect(_on_server_disconnected)
	_api.peer_connected.connect(_on_peer_connected)
	_api.peer_disconnected.connect(_on_peer_disconnected)
	_rng.randomize()
	set_process(false)


func _exit_tree() -> void:
	leave()
	get_tree().set_multiplayer(null, _path)


func host(port: int = GAME_PORT) -> Error:
	leave()
	var self_player := _player(HOST_ID, local_name, character_path, kart_stats_path, decks)
	if not NetRaceConfig.valid_player(self_player):
		join_failed.emit(CANNOT_CONNECT)
		return ERR_INVALID_PARAMETER
	if settings == null:
		settings = NetRaceConfig.new()
		settings.track_path = RaceSession.TRACKS[0].resource_path
		settings.laps = RaceSession.TRACKS[0].laps
	var peer := ENetMultiplayerPeer.new()
	# Keep extra transport seats so the host can send the reason for refusal.
	var error := peer.create_server(port, RaceSession.KART_COUNT * 2, CHANNEL_COUNT)
	if error != OK:
		join_failed.emit(CANNOT_CONNECT)
		return error
	game_port = port
	role = Role.HOST
	admitted = true
	roster.append(self_player)
	_attach(peer)
	roster_changed.emit()
	return OK


func join(address: String, port: int = GAME_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if address.is_empty() or port < 1 or port > 65535:
		join_failed.emit(CANNOT_CONNECT)
		return ERR_INVALID_PARAMETER
	var error := peer.create_client(address, port, CHANNEL_COUNT)
	if error != OK:
		join_failed.emit(CANNOT_CONNECT)
		return error
	role = Role.CLIENT
	_join_deadline = Time.get_ticks_msec() + JOIN_TIMEOUT_MS
	_attach(peer)
	return OK


func leave() -> void:
	role = Role.IDLE
	admitted = false
	in_race = false
	race_ping_ms = -1
	roster.clear()
	_pending.clear()
	_race_seats.clear()
	set_process(false)
	if _peer != null:
		_api.multiplayer_peer = null
		_transport.close()
		_transport = null
		_peer = null


func _attach(peer: ENetMultiplayerPeer) -> void:
	_peer = peer
	_transport = LatencyPeer.new(peer, latency)
	_api.multiplayer_peer = _transport
	set_process(true)


## Round trip measured by ENet on the underlying Wi-Fi link.
func ping_ms() -> int:
	if not admitted:
		return -1
	if role == Role.CLIENT:
		return _peer_ping_ms(HOST_ID)
	var worst: int = -1
	for player: Dictionary in roster:
		var id: int = player["peer_id"]
		if id != HOST_ID:
			worst = maxi(worst, _peer_ping_ms(id))
	return worst


func _peer_ping_ms(id: int) -> int:
	var packet_peer := _peer.get_peer(id)
	if packet_peer == null or packet_peer.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return -1
	return roundi(packet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func probe_race_ping(tick: int) -> void:
	if not in_race:
		return
	for peer_id: int in _race_seats:
		if peer_id != _api.get_unique_id() and _is_direct_race_peer(peer_id):
			_receive_race_ping.rpc_id(peer_id, _race_seed, tick)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _receive_race_ping(seed_value: int, tick: int) -> void:
	var sender := _api.get_remote_sender_id()
	if _matches_race(seed_value) and _is_direct_race_peer(sender) and tick > 0:
		_receive_race_pong.rpc_id(sender, seed_value, tick)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _receive_race_pong(seed_value: int, tick: int) -> void:
	var sender := _api.get_remote_sender_id()
	if _matches_race(seed_value) and _is_direct_race_peer(sender) and tick > 0:
		race_pong.emit(sender, tick)


func _is_direct_race_peer(peer_id: int) -> bool:
	return race_seat(peer_id) >= 0 and (role == Role.HOST or peer_id == HOST_ID)


func update_settings(choices: NetRaceConfig) -> void:
	if role != Role.HOST or in_race:
		return
	var data := choices.settings_dict()
	var received := NetRaceConfig.from_settings(data)
	if received == null:
		return
	settings = received
	_receive_settings.rpc(data)
	settings_changed.emit()


func launch() -> void:
	if role != Role.HOST or in_race or settings == null:
		return
	var data := settings.settings_dict()
	data["protocol"] = PROTOCOL
	data["race_seed"] = _rng.randi()
	data["players"] = roster
	var config := NetRaceConfig.from_dict(data)
	if config == null:
		return
	_prepare_race(config)
	_receive_start.rpc(config.to_dict())
	race_started.emit(config, HOST_ID)


## Returning on the host reopens the room for everyone. A client can also
## stop locally and wait for the host to reopen it or launch the next race.
func reopen_room() -> void:
	if role != Role.HOST or not in_race:
		return
	in_race = false
	_receive_reopen.rpc()
	room_reopened.emit()


## Keep the room connection for the next start, but give up this race seat.
func withdraw_from_race() -> void:
	if role == Role.CLIENT and in_race:
		_receive_withdrawal.rpc_id(HOST_ID, _race_seed)


func leave_gracefully() -> void:
	if role == Role.CLIENT and in_race:
		var id := _api.get_unique_id()
		if race_seat(id) >= 0:
			# Reliable withdrawal follows any queued finish. Keep polling until
			# the host confirms the takeover or the short grace period expires.
			withdraw_from_race()
			var grace := get_tree().create_timer(_close_grace(), true, false, true)
			while in_race and race_seat(id) >= 0 and grace.time_left > 0.0:
				await get_tree().process_frame
	elif latency.last_reliable_due() >= 0:
		await get_tree().create_timer(_close_grace(), true, false, true).timeout
	leave()


func _close_grace() -> float:
	var queued_ms := maxi(0, latency.last_reliable_due() - Time.get_ticks_msec())
	return CLOSE_GRACE_SECONDS + queued_ms / 1000.0


@rpc("any_peer", "call_remote", "reliable")
func _receive_withdrawal(race_seed: int) -> void:
	if role == Role.HOST and _matches_race(race_seed):
		_release_race_seat(_api.get_remote_sender_id())


func _release_race_seat(peer_id: int) -> void:
	var seat := race_seat(peer_id)
	if not in_race or seat < 0:
		return
	_race_seats.erase(peer_id)
	_ready_peers.erase(peer_id)
	_announce_takeover.rpc(_race_seed, peer_id)
	race_seat_taken_over.emit(seat)
	_start_if_ready()


@rpc("authority", "call_remote", "reliable")
func _announce_takeover(race_seed: int, peer_id: int) -> void:
	if role != Role.CLIENT or not _matches_race(race_seed) or peer_id == HOST_ID:
		return
	var seat := race_seat(peer_id)
	if seat >= 0:
		_race_seats.erase(peer_id)
		race_seat_taken_over.emit(seat)


func send_kart_states(data: PackedByteArray) -> void:
	if not in_race:
		return
	if role == Role.HOST:
		relay_kart_states(HOST_ID, data)
	elif role == Role.CLIENT:
		_receive_kart_states.rpc_id(HOST_ID, _race_seed, 0, data)


## Called by the host after accepting a client's snapshot, with the original bytes.
func relay_kart_states(sender_id: int, data: PackedByteArray) -> void:
	if role != Role.HOST or not in_race:
		return
	for player: Dictionary in roster:
		var id: int = player["peer_id"]
		if id != HOST_ID and id != sender_id:
			_receive_kart_states.rpc_id(id, _race_seed, sender_id, data)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _receive_kart_states(race_seed: int, driver_id: int, data: PackedByteArray) -> void:
	# Unreliable packets can arrive after the reliable start of a new race.
	if not _matches_race(race_seed):
		return
	var sender := _api.get_remote_sender_id()
	if role == Role.HOST and race_seat(sender) >= 0:
		kart_states_received.emit(sender, data)
	elif role == Role.CLIENT and sender == HOST_ID:
		# Relayed snapshots keep the original clock. Old packets from a
		# replaced pilot can still arrive after the reliable takeover.
		if driver_id == HOST_ID or race_seat(driver_id) >= 0:
			kart_states_received.emit(driver_id, data)


func request_item_use(seat: int, tick: int, aim_back: bool) -> void:
	if role == Role.CLIENT and in_race:
		_receive_item_use.rpc_id(HOST_ID, _race_seed, seat, tick, aim_back)


@rpc("any_peer", "call_remote", "reliable")
func _receive_item_use(seed_value: int, seat: int, tick: int, aim_back: bool) -> void:
	if role == Role.HOST and _matches_race(seed_value) and _countdown_announced \
			and NetItemWire.valid_request(seat, tick, race_seat(_api.get_remote_sender_id())):
		item_use_requested.emit(seat, tick, aim_back)


func request_ulti_use(seat: int, tick: int) -> void:
	if role == Role.CLIENT and in_race:
		_receive_ulti_use.rpc_id(HOST_ID, _race_seed, seat, tick)


@rpc("any_peer", "call_remote", "reliable")
func _receive_ulti_use(seed_value: int, seat: int, tick: int) -> void:
	if role == Role.HOST and _matches_race(seed_value) and _countdown_announced \
			and NetItemWire.valid_request(seat, tick, race_seat(_api.get_remote_sender_id())):
		ulti_use_requested.emit(seat, tick)


func send_ulti_gauges(values: PackedFloat64Array) -> void:
	if role == Role.HOST and in_race:
		_receive_ulti_gauges.rpc(_race_seed, values)


@rpc("authority", "call_remote", "reliable")
func _receive_ulti_gauges(seed_value: int, values: PackedFloat64Array) -> void:
	if role != Role.CLIENT or not _matches_race(seed_value) or values.size() > RaceSession.KART_COUNT:
		return
	for value: float in values:
		if not (value >= 0.0 and value <= 1.0):
			return
	ulti_gauges_received.emit(values)


func report_rewind(seat: int, order: int, from: Transform3D, to: Transform3D) -> void:
	if role == Role.CLIENT and in_race:
		_receive_rewind.rpc_id(HOST_ID, _race_seed, seat, order, from, to)


@rpc("any_peer", "call_remote", "reliable")
func _receive_rewind(seed_value: int, seat: int, order: int, from: Transform3D, to: Transform3D) -> void:
	if role == Role.HOST and _matches_race(seed_value) and seat == race_seat(_api.get_remote_sender_id()) \
			and NetItemWire.valid_rewind_result(seat, from, to):
		rewind_reported.emit(seat, order, from, to)


func report_item_incident(seat: int, tick: int, incident: NetItemWire.Incident) -> void:
	if role == Role.CLIENT and in_race:
		_receive_item_incident.rpc_id(HOST_ID, _race_seed, seat, tick, incident)


@rpc("any_peer", "call_remote", "reliable")
func _receive_item_incident(seed_value: int, seat: int, tick: int, incident: int) -> void:
	if role == Role.HOST and _matches_race(seed_value) and _countdown_announced \
			and NetItemWire.valid_request(seat, tick, race_seat(_api.get_remote_sender_id())) \
			and incident >= 0 and incident < NetItemWire.Incident.size():
		item_incident_reported.emit(seat, tick, incident)


func send_item_event(tick: int, kind: int, data: Array) -> void:
	if role == Role.HOST and in_race:
		_last_item_event_id += 1
		_receive_item_event.rpc(_race_seed, _last_item_event_id, tick, kind, data)


@rpc("authority", "call_remote", "reliable")
func _receive_item_event(seed_value: int, event_id: int, tick: int, kind: int, data: Array) -> void:
	if role == Role.CLIENT and _matches_race(seed_value) and event_id > _last_item_event_id \
			and event_id <= 0xffffffff and tick >= 0 and tick <= 0xffffffff \
			and NetItemWire.valid_event(kind, data):
		_last_item_event_id = event_id
		item_event_received.emit(tick, kind, data)


func send_item_world(tick: int, rows: Array, changed: bool = false) -> void:
	if role == Role.HOST and in_race:
		if changed:
			_receive_item_world_changed.rpc(_race_seed, tick, rows)
		else:
			_receive_item_world.rpc(_race_seed, tick, rows)


@rpc("authority", "call_remote", "reliable", 2)
func _receive_item_world_changed(seed_value: int, tick: int, rows: Array) -> void:
	if role == Role.CLIENT and _matches_race(seed_value):
		item_world_received.emit(tick, rows)


@rpc("authority", "call_remote", "unreliable", 1)
func _receive_item_world(seed_value: int, tick: int, rows: Array) -> void:
	if role == Role.CLIENT and _matches_race(seed_value):
		item_world_received.emit(tick, rows)


func race_seat(peer_id: int) -> int:
	return _race_seats.get(peer_id, -1)


func send_race_ready(race_seed: int) -> void:
	if not _matches_race(race_seed):
		return
	if role == Role.HOST:
		_mark_race_ready(HOST_ID)
	elif role == Role.CLIENT:
		_receive_race_ready.rpc_id(HOST_ID, race_seed)


@rpc("any_peer", "call_remote", "reliable")
func _receive_race_ready(race_seed: int) -> void:
	if role == Role.HOST and _matches_race(race_seed):
		_mark_race_ready(_api.get_remote_sender_id())


func _mark_race_ready(peer_id: int) -> void:
	if _countdown_announced or not _race_seats.has(peer_id):
		return
	_ready_peers[peer_id] = true
	_start_if_ready()


func _start_if_ready() -> void:
	if not _countdown_announced and _ready_peers.size() == _race_seats.size():
		_countdown_announced = true
		_receive_countdown.rpc(_race_seed)
		countdown_started.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_countdown(race_seed: int) -> void:
	if role == Role.CLIENT and _matches_race(race_seed) and not _countdown_announced:
		_countdown_announced = true
		countdown_started.emit()


func send_finish(race_seed: int, seat: int, time: float, best_lap: float) -> void:
	if not _matches_race(race_seed) or not _countdown_announced:
		return
	if role == Role.HOST:
		_announce_finish.rpc(race_seed, seat, time, best_lap)
	elif role == Role.CLIENT:
		_report_finish.rpc_id(HOST_ID, race_seed, seat, time, best_lap)


@rpc("any_peer", "call_remote", "reliable")
func _report_finish(race_seed: int, seat: int, time: float, best_lap: float) -> void:
	if role == Role.HOST and _matches_race(race_seed) and _countdown_announced \
			and seat >= 0 and seat == race_seat(_api.get_remote_sender_id()) \
			and _valid_finish(time, best_lap):
		kart_finish_reported.emit(seat, time, best_lap)


@rpc("authority", "call_remote", "reliable")
func _announce_finish(race_seed: int, seat: int, time: float, best_lap: float) -> void:
	if role == Role.CLIENT and _matches_race(race_seed) and _countdown_announced \
			and seat >= 0 and seat < RaceSession.KART_COUNT and _valid_finish(time, best_lap):
		kart_finish_announced.emit(seat, time, best_lap)


func send_finish_countdown(race_seed: int, ticks: int) -> void:
	if role == Role.HOST and _matches_race(race_seed):
		_receive_finish_countdown.rpc(race_seed, ticks)


@rpc("authority", "call_remote", "reliable")
func _receive_finish_countdown(race_seed: int, ticks: int) -> void:
	if role == Role.CLIENT and _matches_race(race_seed) and _countdown_announced \
			and ticks > 0 and ticks <= FINISH_DELAY_TICKS:
		finish_countdown_started.emit(ticks)


func send_race_results(race_seed: int, progress: RaceProgress) -> void:
	if role == Role.HOST and _matches_race(race_seed):
		_announce_results.rpc(race_seed, progress.finish_times, progress.best_lap_times,
				progress.standings, progress.finish_order)


@rpc("authority", "call_remote", "reliable")
func _announce_results(race_seed: int, times: PackedFloat64Array, best_laps: PackedFloat64Array,
		final_standings: PackedInt32Array, arrivals: PackedInt32Array) -> void:
	if role != Role.CLIENT or not _matches_race(race_seed) or not _countdown_announced:
		return
	if times.size() != RaceSession.KART_COUNT or best_laps.size() != times.size() \
			or not _valid_order(final_standings) or arrivals.is_empty() or arrivals.size() > times.size():
		return
	var arrived := PackedByteArray()
	arrived.resize(times.size())
	for seat: int in arrivals:
		if seat < 0 or seat >= times.size() or arrived[seat] or not _valid_finish(times[seat], best_laps[seat]):
			return
		arrived[seat] = 1
	for seat: int in times.size():
		if not arrived[seat] and (times[seat] != -1.0 or not is_finite(best_laps[seat]) \
				or (best_laps[seat] < 0.0 and best_laps[seat] != -1.0)):
			return
	for place: int in final_standings.size():
		if bool(arrived[final_standings[place]]) != (place < arrivals.size()):
			return
	race_results_received.emit(times, best_laps, final_standings, arrivals)


func _prepare_race(config: NetRaceConfig) -> void:
	in_race = true
	race_ping_ms = -1
	_last_item_event_id = 0
	_race_seed = config.race_seed
	_race_seats.clear()
	_ready_peers.clear()
	_countdown_announced = false
	var first_player := RaceSession.KART_COUNT - config.players.size()
	for i: int in config.players.size():
		_race_seats[config.players[i]["peer_id"]] = first_player + i


func _matches_race(race_seed: int) -> bool:
	return in_race and race_seed == _race_seed


static func _valid_finish(time: float, best_lap: float) -> bool:
	return is_finite(time) and time >= 0.0 and is_finite(best_lap) and best_lap >= 0.0 and best_lap <= time


static func _valid_order(order: PackedInt32Array) -> bool:
	if order.size() != RaceSession.KART_COUNT:
		return false
	for seat: int in RaceSession.KART_COUNT:
		if not order.has(seat):
			return false
	return true


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if role == Role.CLIENT and not admitted and now >= _join_deadline:
		_fail_join(CANNOT_CONNECT)
	elif role == Role.HOST:
		for id: int in _pending.keys():
			if now >= _pending[id]:
				_pending.erase(id)
				_transport.disconnect_peer(id)


func _on_peer_connected(id: int) -> void:
	if role == Role.HOST:
		_configure_peer_timeout(id)
		_pending[id] = Time.get_ticks_msec() + JOIN_TIMEOUT_MS


func _on_peer_disconnected(id: int) -> void:
	if role != Role.HOST:
		return
	_pending.erase(id)
	for index: int in range(1, roster.size()):
		if roster[index]["peer_id"] == id:
			roster.remove_at(index)
			_release_race_seat(id)
			_share_roster()
			return


func _on_server_disconnected() -> void:
	if role != Role.CLIENT:
		return
	if admitted:
		leave()
		host_left.emit()
	else:
		_fail_join(CANNOT_CONNECT)


func _fail_join(reason: String) -> void:
	leave()
	join_failed.emit(reason)


func _send_hello() -> void:
	_configure_peer_timeout(HOST_ID)
	_hello.rpc_id(HOST_ID, PROTOCOL, local_name, character_path, kart_stats_path, decks)


func _configure_peer_timeout(id: int) -> void:
	var packet_peer := _peer.get_peer(id)
	packet_peer.ping_interval(PEER_PING_INTERVAL_MS)
	packet_peer.set_timeout(1, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)


@rpc("any_peer", "call_remote", "reliable")
func _hello(protocol: int, player_name: String, character: String, kart_type: String, player_decks: Array) -> void:
	var id := _api.get_remote_sender_id()
	if role != Role.HOST or not _pending.has(id):
		return
	var player := _player(id, player_name, character, kart_type, player_decks)
	var reason := ""
	if protocol != PROTOCOL:
		reason = VERSION_MISMATCH
	elif in_race:
		reason = RACE_IN_PROGRESS
	elif roster.size() >= clampi(max_players, 1, RaceSession.KART_COUNT):
		reason = ROOM_FULL
	elif not NetRaceConfig.valid_player(player):
		reason = CANNOT_CONNECT
	if not reason.is_empty():
		# The client disconnects after reading the reliable refusal. Expire
		# this transport connection even if an incompatible client stays.
		_reject.rpc_id(id, reason)
		return
	_pending.erase(id)
	roster.append(player)
	_receive_settings.rpc_id(id, settings.settings_dict())
	_share_roster()


func _share_roster() -> void:
	_receive_roster.rpc(roster)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _reject(reason: String) -> void:
	if role == Role.CLIENT and not admitted:
		_fail_join.call_deferred(reason)


@rpc("authority", "call_remote", "reliable")
func _receive_roster(data: Array) -> void:
	var received := NetRaceConfig.read_roster(data)
	if received.any(func(player: Dictionary) -> bool: return player["peer_id"] == _api.get_unique_id()):
		roster = received
		admitted = true
		roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_settings(data: Dictionary) -> void:
	var received := NetRaceConfig.from_settings(data)
	if received != null:
		settings = received
		settings_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_start(data: Dictionary) -> void:
	if not admitted or in_race:
		return
	var config := NetRaceConfig.from_dict(data)
	var local_peer_id := _api.get_unique_id()
	if config != null and config.players.any(func(player: Dictionary) -> bool: return player["peer_id"] == local_peer_id):
		_prepare_race(config)
		race_started.emit(config, local_peer_id)


@rpc("authority", "call_remote", "reliable")
func _receive_reopen() -> void:
	if admitted and in_race:
		in_race = false
		room_reopened.emit()


static func _player(id: int, player_name: String, character: String, kart_type: String, player_decks: Array) -> Dictionary:
	var cleaned := NetRaceConfig.clean_name(player_name)
	return {"peer_id": id, "name": cleaned if not cleaned.is_empty() else "Joueur",
		"character_path": character, "kart_stats_path": kart_type, "decks": player_decks.duplicate()}
