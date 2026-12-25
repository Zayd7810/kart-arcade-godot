extends GutTest

const PORT: int = 34690

class OtherVersion extends NetLobby:
	func _send_hello() -> void:
		_hello.rpc_id(HOST_ID, 6, local_name, character_path, kart_stats_path, decks)


func _lobby(player_name: String) -> NetLobby:
	var lobby := NetLobby.new()
	lobby.local_name = player_name
	add_child_autofree(lobby)
	return lobby


func _host(lobby: NetLobby) -> bool:
	var error := lobby.host(PORT)
	assert_eq(error, OK, "bind ENet on localhost")
	return error == OK


func _join(client: NetLobby) -> bool:
	var error := client.join("127.0.0.1", PORT)
	assert_eq(error, OK, "connect ENet on localhost")
	return error == OK


func test_two_clients_see_ordered_rosters_live_choices_and_the_same_start() -> void:
	var host := _lobby("Alice")
	var client := _lobby("Benoît")
	var last := _lobby("Chloé")
	if not _host(host) or not _join(client):
		return
	var admitted: bool = await wait_until(func() -> bool: return client.admitted, 6.0)
	assert_true(admitted, "first client admitted on its own MultiplayerAPI")
	if not admitted or not _join(last):
		return
	var all_connected: bool = await wait_until(func() -> bool: return last.admitted and client.roster.size() == 3, 6.0)
	assert_true(all_connected)
	if not all_connected:
		return
	assert_eq(host.roster.map(func(player: Dictionary) -> String: return player["name"]), ["Alice", "Benoît", "Chloé"])
	assert_eq(client.roster, host.roster)
	assert_eq(last.roster, host.roster)
	var choices := NetRaceConfig.from_settings(host.settings.settings_dict())
	choices.track_path = RaceSession.TRACKS[2].resource_path
	choices.laps = 6
	choices.item_preset = 1
	choices.colour_boxes = true
	choices.bot_level = 2
	client.update_settings(choices)
	assert_ne(client.settings.laps, choices.laps, "the client cannot change its choices")
	watch_signals(client)
	watch_signals(host)
	host.update_settings(choices)
	var updated: bool = await wait_until(func() -> bool: return client.settings.laps == 6, 6.0)
	assert_true(updated)
	assert_signal_emitted(client, "settings_changed")
	assert_eq(client.settings.settings_dict(), host.settings.settings_dict())
	host.launch()
	var started: bool = await wait_until(func() -> bool: return client.in_race, 6.0)
	assert_true(started)
	assert_signal_emitted(host, "race_started")
	assert_signal_emitted(client, "race_started")
	if not started:
		return
	var from_host: Array = get_signal_parameters(host, "race_started")
	var from_client: Array = get_signal_parameters(client, "race_started")
	assert_eq(from_host[0].to_dict(), from_client[0].to_dict())
	assert_eq(from_host[1], 1)
	assert_eq(from_client[1], host.roster[1]["peer_id"])
	last.leave()
	var left: bool = await wait_until(func() -> bool: return client.roster.size() == 2, 6.0)
	assert_true(left)
	assert_eq(client.roster, host.roster)
	assert_true(client.in_race, "a client leaving does not stop another player's race")
	host.reopen_room()
	var returned: bool = await wait_until(func() -> bool: return not client.in_race, 6.0)
	assert_true(returned)
	assert_signal_emitted(client, "room_reopened")
	assert_true(client.admitted)
	host.leave()
	var lost_host: bool = await wait_until(func() -> bool: return client.role == NetLobby.Role.IDLE, 6.0)
	assert_true(lost_host)
	assert_signal_emitted(client, "host_left")


func test_reliable_item_events_are_idempotent_and_keep_distinct_events_in_the_same_tick() -> void:
	var host := _lobby("Alice")
	var client := _lobby("Benoît")
	if not _host(host) or not _join(client):
		return
	var admitted: bool = await wait_until(func() -> bool: return client.admitted, 6.0)
	assert_true(admitted)
	if not admitted:
		return
	host.launch()
	var started: bool = await wait_until(func() -> bool: return client.in_race, 6.0)
	assert_true(started)
	if not started:
		return
	var received: Array[int] = []
	client.item_event_received.connect(func(_tick: int, kind: int, _data: Array) -> void:
		received.append(kind))
	var seed_value := host._race_seed
	var operation := [RaceSession.KART_COUNT - 1, RacePowers.KartAction.SPIN, [60]]
	host.send_item_event(200, NetItemWire.Event.KART, operation)
	host._receive_item_event.rpc(seed_value, 1, 200, NetItemWire.Event.KART, operation)
	host._receive_item_event.rpc(seed_value + 1, 100, 200, NetItemWire.Event.HIT, [7, 0])
	host._receive_item_event.rpc(seed_value, 100, 200, NetItemWire.Event.HIT, [7])
	host.send_item_event(200, NetItemWire.Event.HIT, [7, 0])
	var world_ticks: Array[int] = []
	client.item_world_received.connect(func(tick: int, _rows: Array) -> void: world_ticks.append(tick))
	host.send_item_world(200, [], true)
	var pongs: Array[Vector2i] = []
	client.race_pong.connect(func(peer_id: int, tick: int) -> void: pongs.append(Vector2i(peer_id, tick)))
	client.probe_race_ping(60)
	var delivered: bool = await wait_until(func() -> bool: return received.size() >= 2 and not world_ticks.is_empty(), 6.0)
	assert_true(delivered)
	assert_eq(received, [NetItemWire.Event.KART, NetItemWire.Event.HIT])
	assert_eq(world_ticks, [200])
	var ping_received: bool = await wait_until(func() -> bool: return not pongs.is_empty(), 2.0)
	assert_true(ping_received)
	assert_eq(pongs, [Vector2i(NetLobby.HOST_ID, 60)])


func test_refuses_another_protocol_a_full_room_and_a_started_race() -> void:
	var host := _lobby("Alice")
	var old := OtherVersion.new()
	add_child_autofree(old)
	watch_signals(old)
	if not _host(host) or not _join(old):
		return
	var refused: bool = await wait_until(func() -> bool: return old.role == NetLobby.Role.IDLE, 6.0)
	assert_true(refused)
	assert_signal_emitted_with_parameters(old, "join_failed", [NetLobby.VERSION_MISMATCH])
	assert_eq(host.roster.size(), 1)
	host.max_players = 1
	var client := _lobby("Benoît")
	watch_signals(client)
	if not _join(client):
		return
	refused = await wait_until(func() -> bool: return client.role == NetLobby.Role.IDLE, 6.0)
	assert_true(refused)
	assert_signal_emitted_with_parameters(client, "join_failed", [NetLobby.ROOM_FULL])
	assert_eq(host.roster.size(), 1)
	host.max_players = RaceSession.KART_COUNT
	host.launch()
	var later := _lobby("Chloé")
	watch_signals(later)
	if not _join(later):
		return
	refused = await wait_until(func() -> bool: return later.role == NetLobby.Role.IDLE, 6.0)
	assert_true(refused)
	assert_signal_emitted_with_parameters(later, "join_failed", [NetLobby.RACE_IN_PROGRESS])
	assert_eq(host.roster.size(), 1)


func test_active_transport_drops_unreliable_packets_and_drains_a_finish_when_closing() -> void:
	var host := _lobby("Alice")
	var client := _lobby("Benoît")
	client.latency = NetLatencySim.new(41)
	if not _host(host) or not _join(client):
		return
	var admitted: bool = await wait_until(func() -> bool: return client.admitted, 6.0)
	assert_true(admitted)
	if not admitted:
		return
	host.launch()
	var started: bool = await wait_until(func() -> bool: return client.in_race, 6.0)
	assert_true(started)
	if not started:
		return
	host.send_race_ready(host._race_seed)
	client.send_race_ready(host._race_seed)
	var ready: bool = await wait_until(func() -> bool: return client._countdown_announced, 6.0)
	assert_true(ready)
	if not ready:
		return

	var received: Array[int] = []
	var times: Array[int] = []
	host.kart_states_received.connect(func(_sender: int, data: PackedByteArray) -> void:
		received.append(data[0])
		times.append(Time.get_ticks_msec()))
	var reference := NetLatencySim.new(41)
	reference.settings = NetLatencySim.Settings.new(500, 0, 50)
	client.latency.settings = reference.settings
	var sent_at := Time.get_ticks_msec()
	for number: int in 24:
		var data := PackedByteArray([number])
		client.send_kart_states(data)
		reference.enqueue(NetLatencySim.Packet.new(data, NetLobby.HOST_ID,
				MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, 1), sent_at)
	var expected: Array[int] = []
	for packet: NetLatencySim.Packet in reference.take_ready(sent_at + 500):
		expected.append(packet.data[0])
	assert_between(expected.size(), 1, 23)

	watch_signals(host)
	var seat := client.race_seat(client._api.get_unique_id())
	client.send_finish(host._race_seed, seat, 10.0, 10.0)
	await client.leave_gracefully()
	assert_signal_emitted_with_parameters(host, "kart_finish_reported", [seat, 10.0, 10.0])
	assert_eq(received, expected)
	for received_at: int in times:
		assert_gte(received_at - sent_at, 500)


func test_host_detects_a_silent_client_within_five_seconds() -> void:
	await _check_silent_peer_timeout(true)


func test_client_detects_a_silent_host_within_five_seconds() -> void:
	await _check_silent_peer_timeout(false)


func _check_silent_peer_timeout(client_disappears: bool) -> void:
	var host := _lobby("Hôte")
	var client := _lobby("Invitée")
	if not _host(host) or not _join(client):
		return
	var admitted: bool = await wait_until(func() -> bool: return client.admitted, 6.0)
	assert_true(admitted)
	if not admitted:
		return
	var client_id := client._api.get_unique_id()
	assert_eq(host._peer.get_peer(client_id).get_state(), ENetPacketPeer.STATE_CONNECTED)
	assert_eq(client._peer.get_peer(NetLobby.HOST_ID).get_state(), ENetPacketPeer.STATE_CONNECTED)

	# Keep the socket open but stop polling it, so no disconnect or ACK is sent.
	var disappeared := client if client_disappears else host
	disappeared._api.multiplayer_peer = null
	var started := Time.get_ticks_msec()
	var detected: bool = await wait_until(func() -> bool:
		return host.roster.size() == 1 if client_disappears else client.role == NetLobby.Role.IDLE, 5.0)
	assert_true(detected, "the connected ENet peer times out without a close packet")
	assert_lte(Time.get_ticks_msec() - started, 5000)
