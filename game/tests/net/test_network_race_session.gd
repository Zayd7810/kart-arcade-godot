extends GutTest

const SESSION := preload("res://ui/race_session.tscn")
const HOST_SETTINGS: String = "user://test_wifi_hote.cfg"
const CLIENT_SETTINGS: String = "user://test_wifi_client.cfg"
const OBSERVER_SETTINGS: String = "user://test_wifi_observateur.cfg"
## Not the game's own ports: a game left open on the PC must not get in the way.
## Nor those of the other network test files: the parallel test groups may run them at once.
const GAME_PORT: int = 34692
const DISCOVERY_PORT: int = 34693

class ThrottleSource extends InputSource:
	func poll(_tick: int) -> KartInput:
		return KartInput.create(1.0, 0.0, 0.0)


func before_each() -> void:
	_remove_test_settings()


func after_each() -> void:
	_remove_test_settings()


func _remove_test_settings() -> void:
	for path: String in [HOST_SETTINGS, CLIENT_SETTINGS, OBSERVER_SETTINGS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _session(path: String) -> RaceSession:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(1280, 720)
	add_child_autofree(viewport)
	var session: RaceSession = SESSION.instantiate()
	session.player_source = InputSource.new()
	session.platform_name = "Windows"
	session.touch_enabled = false
	session.kart_settings_path = "user://wifi_absent_kart.tres"
	session.camera_settings_path = "user://wifi_absent_camera.cfg"
	session.gauge_settings_path = "user://wifi_absent_jauge.tres"
	session.sound_settings_path = "user://wifi_absent_son.cfg"
	session.quality_settings_path = "user://wifi_absent_qualite.cfg"
	session.race_settings_path = path
	session.network_game_port = GAME_PORT
	session.network_discovery_port = DISCOVERY_PORT
	viewport.add_child(session)
	session._ensure_lobby()
	session.lobby_screen.discovery_address = "127.0.0.1"
	return session


func test_wifi_button_and_w_emit_the_menu_signal() -> void:
	var menu := RaceMenu.new()
	menu.network_available = true
	add_child_autofree(menu)
	menu.open()
	watch_signals(menu)
	assert_eq(menu._network_button.text, "Wi-Fi local")
	menu._network_button.pressed.emit()
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_W
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)
	assert_signal_emit_count(menu, "network_requested", 2)


func test_lobby_navigation_from_keyboard_and_gamepad() -> void:
	var session := _session(HOST_SETTINGS)
	session.menu._network_button.pressed.emit()
	var screen := session.lobby_screen
	var viewport := session.get_viewport()
	await wait_process_frames(2)
	assert_true(screen.visible)
	assert_same(viewport.gui_get_focus_owner(), screen._host)
	_press_pad(viewport, JOY_BUTTON_DPAD_DOWN)
	assert_same(viewport.gui_get_focus_owner(), screen._join)
	_press_pad(viewport, JOY_BUTTON_DPAD_DOWN)
	assert_same(viewport.gui_get_focus_owner(), screen._return)
	_press_pad(viewport, JOY_BUTTON_A)
	assert_true(session.menu.visible, "A activates the focused Retour button")
	session.open_network()
	_press_key(viewport, KEY_BACKSPACE)
	assert_true(session.menu.visible, "Backspace returns to the race menu")
	session.open_network()
	_press_pad(viewport, JOY_BUTTON_B)
	assert_true(session.menu.visible, "B returns to the race menu")


func test_network_start_uses_the_same_grid_on_both_pcs_and_keeps_offline_choices() -> void:
	var saved_characters: Array[CharacterDef] = [RaceSession.CHARACTERS[2]]
	var saved_karts: Array[KartStats] = [RaceSession.KART_TYPES[1]]
	TuningStore.save_characters(saved_characters, CLIENT_SETTINGS)
	TuningStore.save_kart_types(saved_karts, CLIENT_SETTINGS)
	TuningStore.save_network_name("Invitée", CLIENT_SETTINGS)
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	host.open_network()
	client.open_network()
	assert_eq(client.lobby_screen._name_field.text, "Invitée")
	assert_eq(client.lobby_screen.lobby.character_path, RaceSession.CHARACTERS[2].resource_path)
	assert_eq(client.lobby_screen.lobby.kart_stats_path, RaceSession.KART_TYPES[1].resource_path)
	var config := _race_config()
	host.start_network_race(config, 1)
	client.start_network_race(config, 42)
	var host_race := host.race_manager
	var client_race := client.race_manager
	for session: RaceSession in [host, client]:
		var race := session.race_manager
		assert_true(session.network_race)
		assert_true(session.tuning.locked)
		assert_false(session.tuning.visible)
		session.tuning.toggle()
		assert_false(session.tuning.visible, "locked menu")
		assert_same(session.track.definition, RaceSession.TRACKS[1])
		assert_eq(race.phase, RaceManager.Phase.COUNTDOWN)
		assert_true(race.waiting_for_start)
		assert_eq(race.progress.laps, 6)
		assert_eq(race.race_seed, config.race_seed)
		assert_same(race.items.rules, RaceSession.ITEM_PRESETS[1])
		assert_eq(race.items.family_choice, RaceItems.FamilyChoice.BY_COLOUR)
		assert_true(race.slipstream_enabled)
		assert_false(race.abilities.is_active())
		assert_eq(race.abilities.gauges.size(), race.kart_count())
		assert_eq(race.abilities.gauges[session.player_index], 0.0)
		assert_eq(race.local_human_count(), 1)
		assert_same(session.camera.target, session.kart)
		assert_false(session._recorder.is_recording())
		assert_false(session.save_current_replay()["ok"])
		assert_false(session.lobby_screen.visible)
		session.open_players()
		assert_false(session.join.visible)
	for index: int in RaceSession.KART_COUNT:
		var a := host_race.slots[index]
		var b := client_race.slots[index]
		assert_eq(a.display_name, b.display_name)
		assert_same(a.character, b.character)
		assert_same(a.kart_stats, b.kart_stats)
		assert_eq(a.kind, PlayerSlot.Kind.BOT if index < 6 else (
			PlayerSlot.Kind.LOCAL_HUMAN if index == 6 else PlayerSlot.Kind.REMOTE))
		assert_eq(b.kind, PlayerSlot.Kind.BOT if index < 6 else (
			PlayerSlot.Kind.REMOTE if index == 6 else PlayerSlot.Kind.LOCAL_HUMAN))
		assert_eq(host_race.is_driven_elsewhere(index), index == 7)
		assert_eq(client_race.is_driven_elsewhere(index), index != 7)
		if index < 6:
			assert_same((a.input_source as BotInputSource).skill, RaceSession.SKILLS[2])
			assert_false(b.input_source is BotInputSource)
			assert_true(b.input_source.poll(0).is_neutral())
	assert_eq(host.player_index, 6)
	assert_eq(client.player_index, 7)
	assert_eq(host_race.slots[6].display_name, "Hôte")
	assert_eq(host_race.slots[7].display_name, "Invitée")
	assert_same(host_race.slots[7].character, RaceSession.CHARACTERS[2])
	assert_same(host_race.slots[7].kart_stats, RaceSession.KART_TYPES[1])
	assert_eq(host_race.slots[7].input_source.poll(0).throttle, 0.0)
	var remote_mark := host.karts[7].global_transform
	host_race.stop()
	for tick: int in 5:
		host_race.step()
	assert_eq(host.karts[7].global_transform, remote_mark, "the start mark holds before any snapshot arrives")
	client.results.open()
	assert_false(client.results._save_replay.visible)
	client.results.menu_requested.emit()
	assert_true(client.lobby_screen.visible)
	assert_eq(client_race.phase, RaceManager.Phase.FREE)
	assert_true(client.network_race)
	client.lobby_screen._leave.pressed.emit()
	assert_false(client.network_race)
	assert_null(client._net_kart_sync)
	assert_true(client_race.driven_elsewhere.is_empty())
	assert_false(client.tuning.locked)
	assert_true(client.menu.visible)
	assert_same(client.track.definition, RaceSession.TRACKS[0])
	assert_same(client_race.items.rules, RaceSession.ITEM_PRESETS[0])
	assert_eq(TuningStore.load_race(CLIENT_SETTINGS), {}, "the host's race choices were never saved")
	client.start_race(1)
	assert_eq(client_race.progress.laps, RaceSession.TRACKS[0].laps)
	assert_eq(client_race.race_seed, RaceSession.FIRST_SEED)
	assert_eq(client_race.slots[7].kind, PlayerSlot.Kind.LOCAL_HUMAN)
	assert_same(client_race.slots[7].character, RaceSession.CHARACTERS[2])
	assert_true(client._recorder.is_recording())


func test_connected_screens_return_and_relaunch_then_show_a_lost_host() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	host.open_network()
	var host_screen := host.lobby_screen
	host_screen._name_field.text = "Hôte"
	host_screen._host.pressed.emit()
	assert_eq(host_screen.lobby.role, NetLobby.Role.HOST, host_screen._status.text)
	if host_screen.lobby.role != NetLobby.Role.HOST:
		return
	_announce_loopback(host_screen)
	client.open_network()
	var client_screen := client.lobby_screen
	client_screen._name_field.text = "Invitée"
	client_screen._address.text = "127.0.0.1"
	client_screen._join.pressed.emit()
	var connected: bool = await wait_until(func() -> bool: return client_screen.lobby.admitted, 6.0)
	assert_true(connected, client_screen._status.text)
	if not connected:
		return
	assert_eq(TuningStore.load_network_name(CLIENT_SETTINGS), "Invitée")
	assert_eq(client_screen._roster.text, "Hôte (hôte)\nInvitée")
	assert_false(client_screen._options.visible)
	assert_false(client_screen._launch.visible)
	host_screen._track.pressed.emit()
	host_screen._change("laps", 1)
	host_screen._preset.pressed.emit()
	host_screen._boxes.pressed.emit()
	host_screen._bots.pressed.emit()
	var updated: bool = await wait_until(func() -> bool: return client_screen.lobby.settings.bot_level == 2, 6.0)
	assert_true(updated)
	assert_string_contains(client_screen._summary.text, RaceSession.TRACKS[1].display_name)
	assert_string_contains(client_screen._summary.text, "Boîtes de couleur")
	assert_string_contains(client_screen._summary.text, "Bots Difficile")
	host_screen._launch.pressed.emit()
	var launched: bool = await wait_until(func() -> bool: return client.network_race, 6.0)
	assert_true(launched)
	if not launched:
		return
	assert_eq(client.race_manager.race_seed, host.race_manager.race_seed)
	assert_false(host_screen.discovery.is_processing(), "UDP announcements stop during a race")
	client.restart()
	assert_true(client_screen.visible)
	assert_true(client_screen.lobby.admitted)
	assert_true(host.race_manager.running)
	var replaced: bool = await wait_until(func() -> bool:
		return host.race_manager.slots[client.player_index].kind == PlayerSlot.Kind.BOT, 6.0)
	assert_true(replaced, "returning to the room releases the seat right away")
	_press_key(host.get_viewport(), KEY_BACKSPACE)
	assert_true(host_screen.visible)
	assert_true(host_screen.discovery.is_processing())
	_announce_loopback(host_screen)
	host_screen._launch.pressed.emit()
	var relaunched: bool = await wait_until(func() -> bool: return client.race_manager.running, 6.0)
	assert_true(relaunched)
	assert_eq(host.race_manager.slots[client.player_index].kind, PlayerSlot.Kind.REMOTE)
	host_screen.lobby.leave()
	var lost_host: bool = await wait_until(func() -> bool: return client.menu.visible, 6.0)
	assert_true(lost_host)
	assert_true(client.menu._notice.is_visible_in_tree())
	assert_eq(client.menu._notice.text, "L'hôte a quitté la partie")
	assert_false(client_screen.visible)
	assert_false(client.network_race)
	assert_false(client.race_manager.running)


func test_loopback_race_sends_bots_and_the_client_kart_during_play() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _connect_loopback(host, client):
		return
	var host_lobby := host.lobby_screen.lobby
	var client_lobby := client.lobby_screen.lobby
	var sent: Array[NetKartState.Packet] = []
	client_lobby.kart_states_received.connect(
		func(_sender: int, data: PackedByteArray) -> void: sent.append(NetKartState.decode(data)))
	# Pause after the grid is built but before its first tick can report ready.
	client_lobby.race_started.connect(func(_config: NetRaceConfig, _peer: int) -> void:
		client.race_manager.stop(), CONNECT_ONE_SHOT)
	host_lobby.launch()
	var countdown_packets: bool = await wait_until(func() -> bool: return sent.size() >= 3, 6.0)
	assert_true(countdown_packets, "the host sends snapshots on the waiting grid")
	if not countdown_packets:
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	assert_eq(host_race.phase, RaceManager.Phase.COUNTDOWN)
	assert_eq(client_race.phase, RaceManager.Phase.COUNTDOWN)
	assert_true(host_race.waiting_for_start)
	assert_true(client_race.waiting_for_start)
	assert_eq(host_race.go_tick, -1)
	assert_eq(client_race.go_tick, -1)
	client_lobby._receive_race_ready.rpc_id(NetLobby.HOST_ID, client_race.race_seed + 1)
	await wait_physics_frames(15)
	assert_true(host_race.waiting_for_start, "a ready packet from another race cannot start this one")
	assert_true(client_race.waiting_for_start)
	for session: RaceSession in [host, client]:
		var hud: RaceHud = session.views[0].race_hud
		hud._update_countdown()
		assert_true(hud._waiting.visible)
		assert_eq(hud._waiting.text, "En attente des autres joueurs…")
		assert_false(hud._countdown.visible)
	for packet: NetKartState.Packet in sent:
		assert_not_null(packet)
		if packet == null:
			return
		assert_eq(packet.tick % 2, 0)
		assert_eq(packet.states.size(), 7, "six bots and the host")
		assert_false(packet.states.has(client.player_index))
	assert_false(client_race.slots[0].input_source is BotInputSource)
	assert_true(client_race.is_driven_elsewhere(0))
	var bot_start := host.karts[0].global_position
	var client_start := client.kart.global_position
	client_race.slots[client.player_index].input_source = ThrottleSource.new()
	var go_frames: Array[int] = []
	for race: RaceManager in [host_race, client_race]:
		race.race_started.connect(func() -> void: go_frames.append(Engine.get_physics_frames()))
	client_race.start()
	var armed: bool = await wait_until(func() -> bool:
		return not host_race.waiting_for_start and not client_race.waiting_for_start, 6.0)
	assert_true(armed)
	if not armed:
		return
	var hud: RaceHud = client.views[0].race_hud
	hud._update_countdown()
	assert_true(hud._countdown.visible)
	assert_false(hud._waiting.visible)
	assert_eq(hud._countdown.text, "3")
	var started: bool = await wait_until(func() -> bool: return go_frames.size() == 2, 5.0)
	assert_true(started)
	if not started:
		return
	assert_lte(absi(go_frames[1] - go_frames[0]), 2, "the two signals are nearly simultaneous")
	await wait_physics_frames(150)
	var host_bot := host.karts[0].global_position
	var client_bot := client.karts[0].global_position
	var client_copy := host.karts[client.player_index].global_position
	assert_gt(host_bot.distance_to(bot_start), 10.0)
	assert_lt(client_bot.distance_to(host_bot), 3.0, "the bot display follows the host")
	assert_gt(client_copy.distance_to(client_start), 5.0, "the client drove on the host's screen")
	assert_lt(client_copy.distance_to(client.kart.global_position), 3.0)
	_assert_close_standings(host_race.progress, client_race.progress)


func _assert_close_standings(host: RaceProgress, client: RaceProgress) -> void:
	for kart: int in host.kart_count():
		for other: int in range(kart + 1, host.kart_count()):
			if (host.places[kart] < host.places[other]) != (client.places[kart] < client.places[other]):
				var pair := "seats %d and %d" % [kart, other]
				assert_lt(absf(host.race_distances[kart] - host.race_distances[other]), 3.0, pair)
				assert_lt(absf(client.race_distances[kart] - client.race_distances[other]), 3.0, pair)


func test_client_finishes_locally_then_gets_the_hosts_final_results() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _connect_loopback(host, client):
		return
	var host_lobby := host.lobby_screen.lobby
	var client_lobby := client.lobby_screen.lobby
	var choices := NetRaceConfig.from_settings(host_lobby.settings.settings_dict())
	choices.laps = 1
	host_lobby.update_settings(choices)
	host_lobby.launch()
	var host_race := host.race_manager
	var client_race := client.race_manager
	var racing: bool = await wait_until(func() -> bool:
		return host_race.is_racing() and client_race.is_racing(), 5.0)
	assert_true(racing)
	if not racing:
		return
	host_race.stop()
	client_race.stop()
	for slot: PlayerSlot in host_race.slots:
		slot.input_source = InputSource.new()
	client_race.slots[client.player_index].input_source = InputSource.new()
	watch_signals(host_lobby)
	watch_signals(client_race)
	var announced: Array[int] = []
	client_race.kart_finished.connect(func(seat: int) -> void: announced.append(seat))
	var client_seat := client.player_index
	var seed_value := host_race.race_seed
	client_lobby._report_finish.rpc_id(NetLobby.HOST_ID, seed_value, host.player_index, 1.0, 0.9)
	client_lobby._report_finish.rpc_id(NetLobby.HOST_ID, seed_value + 1, client_seat, 1.0, 0.9)

	# The first arrival is reported by the host, with a slower elapsed time.
	for i: int in 15:
		host_race.step()
	_drive_across_finish(host_race, 0)
	_drive_across_finish(client_race, client_seat)
	var measured := client_race.progress.finish_times[client_seat]
	assert_gt(measured, 0.0)
	assert_true(client_race._finish_drivers[client_seat] is BotInputSource)
	assert_true(client.results.visible, "the results appear as soon as the local kart finishes")
	assert_signal_emitted_with_parameters(client_race, "lap_completed", [client_seat, 1])
	assert_signal_emit_count(client_race, "kart_finished", 1)
	var reported: bool = await wait_until(func() -> bool:
		return host_race.progress.has_finished(client_seat), 6.0)
	assert_true(reported)
	if not reported:
		return
	assert_eq(host_race.progress.finish_times[client_seat], measured)
	assert_eq(host_race.progress.best_lap_times[client_seat], client_race.progress.best_lap_times[client_seat])
	assert_eq(host_race.progress.finish_order, PackedInt32Array([0, client_seat]))
	assert_eq(host_race.progress.standings[0], client_seat)
	assert_signal_emit_count(host_lobby, "kart_finish_reported", 1, "wrong seat and old race ignored")
	assert_false(host_race.progress.has_finished(host.player_index))
	assert_eq(host_race.result_winner_time(), measured)
	assert_eq(host_race.finish_deadline_tick - host_race.tick, Simulation.ticks(45.0))

	# Keep the reliable finish announcements flowing but delay the final results.
	host_race.race_finished.disconnect(host._net_kart_sync._on_race_finished)
	for seat: int in range(1, client_seat):
		_drive_across_finish(host_race, seat)
	assert_eq(host_race.phase, RaceManager.Phase.FINISHED)
	var all_arrived: bool = await wait_until(func() -> bool: return client_race.progress.all_finished(), 6.0)
	assert_true(all_arrived)
	if not all_arrived:
		return
	client_race.step()
	assert_eq(client_race.phase, RaceManager.Phase.RACING)
	assert_signal_not_emitted(client_race, "race_finished")
	assert_signal_emit_count(client_race, "kart_finished", RaceSession.KART_COUNT)
	assert_eq(client_race.result_winner_time(), measured)
	for seat: int in RaceSession.KART_COUNT:
		assert_eq(announced.count(seat), 1)
	client.results._refresh()
	var second: Label = client.results._rows[1][2]
	var gap := client_race.progress.finish_times[client_race.progress.standings[1]] - measured
	assert_string_contains(second.text, "(+%.2f)" % gap)
	client_race.progress.finish_times[client_seat] += 5.0
	client_race.progress.best_lap_times[client_seat] += 1.0
	host_lobby._announce_results.rpc(seed_value + 1, host_race.progress.finish_times,
			host_race.progress.best_lap_times, host_race.progress.standings, host_race.progress.finish_order)
	await wait_process_frames(3)
	assert_eq(client_race.phase, RaceManager.Phase.RACING)
	host._net_kart_sync._on_race_finished()
	var final_received: bool = await wait_until(func() -> bool:
		return client_race.phase == RaceManager.Phase.FINISHED, 6.0)
	assert_true(final_received)
	assert_eq(client_race.progress.finish_times, host_race.progress.finish_times)
	assert_eq(client_race.progress.best_lap_times, host_race.progress.best_lap_times)
	assert_eq(client_race.progress.standings, host_race.progress.standings)
	assert_eq(client_race.progress.places, host_race.progress.places)
	assert_eq(client_race.progress.finish_order, host_race.progress.finish_order)
	assert_signal_emit_count(client_race, "race_finished", 1)


func test_simulated_latency_in_the_room_delays_start_and_delivers_race_results() -> void:
	TuningStore.save_network_latency(NetLatencySim.Settings.new(120, 30, 3), HOST_SETTINGS)
	TuningStore.save_network_latency(NetLatencySim.Settings.new(120, 30, 3), CLIENT_SETTINGS)
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _connect_loopback(host, client):
		return
	var host_screen := host.lobby_screen
	var client_screen := client.lobby_screen
	assert_true(host_screen._latency_delay.is_visible_in_tree())
	assert_true(client_screen._latency_delay.is_visible_in_tree())
	assert_eq(host_screen._latency_delay.value, 120.0)
	assert_eq(client_screen._latency_jitter.value, 30.0)
	client_screen._latency_loss.value = 25.0
	assert_eq(TuningStore.load_network_latency(CLIENT_SETTINGS).loss_percent, 25)
	assert_eq(host_screen.lobby.latency.settings.loss_percent, 3)
	assert_eq(client_screen.lobby.latency.settings.loss_percent, 25)

	var received_start: Array[int] = []
	client_screen.lobby.race_started.connect(func(_config: NetRaceConfig, _id: int) -> void:
		received_start.append(Time.get_ticks_msec()))
	var launched_at := Time.get_ticks_msec()
	if not await _launch_short_race(host, [client]):
		return
	assert_eq(received_start.size(), 1)
	if not received_start.is_empty():
		assert_gte(received_start[0] - launched_at, 90)
	assert_true(host.race_manager.is_racing())
	assert_true(client.race_manager.is_racing())
	host.hud.set_performance_shown(true)
	client.hud.set_performance_shown(true)
	await wait_process_frames(2)
	assert_string_contains(host.hud._performance.text, "120 ± 30 ms · 3 %")
	assert_string_contains(client.hud._performance.text, "25 % de perte · Ping Wi-Fi")

	var host_race := host.race_manager
	var client_race := client.race_manager
	var client_seat := client.player_index
	for seat: int in range(client_seat):
		_drive_across_finish(host_race, seat)
	_drive_across_finish(client_race, client_seat)
	var received_results: bool = await wait_until(func() -> bool:
		return client_race.phase == RaceManager.Phase.FINISHED, 6.0)
	assert_true(received_results)
	assert_true(host_race.progress.has_finished(client_seat))
	assert_eq(client_race.progress.finish_times, host_race.progress.finish_times)
	assert_eq(client_race.progress.finish_order, host_race.progress.finish_order)
	assert_eq(client_race.progress.finish_order.size(), RaceSession.KART_COUNT)


func _drive_across_finish(race: RaceManager, seat: int) -> void:
	var progress := race.progress
	var line := race.checkpoints.distances[0]
	progress.gates_passed[seat] = race.checkpoints.count()
	progress.highest_gates_passed[seat] = progress.gates_passed[seat]
	race._place(seat, race.track.path.frame_at(line - 1.0))
	var kart := race.karts[seat]
	var state := kart.capture_state()
	state.transform.origin += race.checkpoints.forwards[0] * 2.0
	kart.restore_state(state)
	race.step()
	assert_true(progress.has_finished(seat), "the driven kart crossed the last gate")
	race._place(seat, race.track.grid_transform(seat))


func test_client_session_closes_before_ready_and_the_host_starts() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _connect_loopback(host, client):
		return
	var client_lobby := client.lobby_screen.lobby
	client_lobby.race_started.connect(func(_config: NetRaceConfig, _peer: int) -> void:
		client.race_manager.stop())
	var lobby := host.lobby_screen.lobby
	lobby.launch()
	var on_grid: bool = await wait_until(func() -> bool:
		return client.network_race and lobby._ready_peers.has(NetLobby.HOST_ID), 6.0)
	assert_true(on_grid)
	if not on_grid:
		return
	var seat := client.player_index
	assert_true(host.race_manager.waiting_for_start)
	assert_true(client.race_manager.waiting_for_start)
	client.queue_free()
	var countdown: bool = await wait_until(func() -> bool: return not host.race_manager.waiting_for_start, 6.0)
	assert_true(countdown, "freeing the session closes ENet without waiting for a timeout")
	assert_eq(lobby.roster.size(), 1)
	assert_true(host.race_manager.slots[seat].input_source is BotInputSource)


func test_host_completes_the_race_after_the_last_client_leaves() -> void:
	_pick_character(CLIENT_SETTINGS, "rembobineur")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _connect_loopback(host, client) or not await _launch_short_race(host, [client]):
		return
	var race := host.race_manager
	var seat := client.player_index
	var latest := await _send_near_finish(client, client.race_manager.tick + 2, host._net_kart_sync)
	if latest == null:
		return
	assert_almost_eq(race.progress.race_distances[seat], latest.race_distance, 0.001)
	var item := load("res://items/objets/fusee.tres") as ItemDef
	_give_item(race, seat, item)
	race.abilities.gauges[seat] = 0.4
	client.lobby_screen.lobby.leave()
	var replaced: bool = await wait_until(func() -> bool: return not race.is_driven_elsewhere(seat), 6.0)
	assert_true(replaced)
	if not replaced:
		return
	assert_eq(race.karts[seat].global_position, latest.position)
	assert_eq(race.karts[seat].state.velocity, latest.velocity)
	assert_eq(race.progress.gates_passed[seat], latest.gates_passed)
	assert_eq(race.progress.highest_gates_passed[seat], latest.highest_gates_passed)
	assert_eq(race.progress.lap_start_times[seat], latest.lap_start_time)
	assert_same(race.items.held[seat], item)
	assert_almost_eq(race.abilities.gauges[seat], 0.4, 0.000001)
	assert_true(race.abilities._rewinds.has(seat))
	assert_false(host._net_kart_sync._buffers.has(seat))
	var bot := race.slots[seat].input_source as BotInputSource
	assert_not_null(bot)
	if bot != null:
		assert_same(bot.skill, RaceSession.SKILLS[host.level])
	assert_string_ends_with(race.slots[seat].display_name, " (bot)")
	_step_until_finished(race, seat)
	assert_eq(race.finish_deadline_tick, -1, "a replacement bot cannot start the timer")
	for other: int in seat:
		_drive_across_finish(race, other)
	assert_true(race.progress.all_finished())
	assert_eq(race.phase, RaceManager.Phase.FINISHED)
	assert_true(host.results.visible)


func test_observer_uses_the_hosts_clock_and_name_for_a_replaced_pilot() -> void:
	var host := _session(HOST_SETTINGS)
	var departing := _session(CLIENT_SETTINGS)
	var observer := _session(OBSERVER_SETTINGS)
	if not await _connect_loopback(host, departing):
		return
	observer.open_network()
	var observer_lobby := observer.lobby_screen.lobby
	observer_lobby.local_name = "Observatrice"
	assert_eq(observer_lobby.join("127.0.0.1", GAME_PORT), OK)
	var joined: bool = await wait_until(func() -> bool: return observer_lobby.admitted, 6.0)
	assert_true(joined)
	if not joined or not await _launch_short_race(host, [departing, observer]):
		return
	var lobby := host.lobby_screen.lobby
	var departed_id := departing.lobby_screen.lobby._api.get_unique_id()
	var observer_id := observer_lobby._api.get_unique_id()
	var seat := departing.player_index
	var sync := observer._net_kart_sync
	var old_buffer := sync._buffers[seat]
	var old_name := observer.race_manager.slots[seat].display_name
	var latest := await _send_near_finish(departing, 10000, sync)
	if latest == null:
		return
	departing.lobby_screen.lobby.leave()
	var replaced: bool = await wait_until(func() -> bool: return sync._buffers[seat] != old_buffer, 6.0)
	assert_true(replaced)
	if not replaced:
		return
	assert_true(observer.race_manager.is_driven_elsewhere(seat))
	assert_eq(observer.race_manager.slots[seat].display_name, old_name + " (bot)")
	var late: Dictionary[int, NetKartState] = {seat: latest}
	lobby._receive_kart_states.rpc_id(observer_id, host.race_manager.race_seed, departed_id,
			NetKartState.encode(10002, late))
	await wait_process_frames(4)
	assert_null(sync._buffers[seat].latest(), "late relays from the previous driver are ignored")
	var moved: bool = await wait_until(func() -> bool:
		# Keep sending while waiting, as a live physics loop would.
		for _i: int in 4:
			host.race_manager.step()
		var snapshot := sync._buffers[seat].latest()
		return snapshot != null and snapshot.position.distance_to(latest.position) > 2.0, 2.0)
	assert_true(moved, "the host's much lower ticks are accepted after the handover")
	for _i: int in 25:
		observer.race_manager.step()
	assert_gt(observer.karts[seat].global_position.distance_to(latest.position), 2.0)
	observer.race_hud._process(0.0)
	var place := observer.race_manager.progress.places[seat] - 1
	assert_string_contains(observer.race_hud._standings[place].text, old_name + " (bot)")
	_step_until_finished(host.race_manager, seat)
	for other: int in seat:
		_drive_across_finish(host.race_manager, other)
	_drive_across_finish(observer.race_manager, observer.player_index)
	var got_results: bool = await wait_until(func() -> bool:
		return observer.race_manager.phase == RaceManager.Phase.FINISHED, 6.0)
	assert_true(got_results)
	assert_eq(observer.race_manager.progress.finish_times, host.race_manager.progress.finish_times)
	observer.results._refresh()
	place = observer.race_manager.progress.places[seat] - 1
	assert_eq((observer.results._rows[place][1] as Label).text, old_name + " (bot)")


func test_departure_after_the_finish_keeps_the_time_and_arrival() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _connect_loopback(host, client) or not await _launch_short_race(host, [client]):
		return
	var seat := client.player_index
	var race := host.race_manager
	_drive_across_finish(client.race_manager, seat)
	var finish_time := client.race_manager.progress.finish_times[seat]
	var best_lap := client.race_manager.progress.best_lap_times[seat]
	assert_false(race.progress.has_finished(seat), "the client closes before the host polls the finish")
	await client.lobby_screen.lobby.leave_gracefully()
	assert_false(race.is_driven_elsewhere(seat))
	if race.is_driven_elsewhere(seat):
		return
	assert_true(race.progress.has_finished(seat))
	var driver := race._finish_drivers[seat] as BotInputSource
	assert_not_null(driver)
	if driver != null:
		assert_same(driver.skill, RaceManager.FINISH_DRIVER_SKILL)
	for other: int in seat:
		_drive_across_finish(race, other)
	assert_eq(race.phase, RaceManager.Phase.FINISHED)
	assert_eq(race.progress.finish_times[seat], finish_time)
	assert_eq(race.progress.best_lap_times[seat], best_lap)
	assert_eq(race.progress.finish_order[0], seat)
	assert_eq(race.progress.finish_order.count(seat), 1)


func test_finish_countdown_closes_the_race_with_unfinished_karts() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _connect_loopback(host, client) or not await _launch_short_race(host, [client]):
		return
	var race := host.race_manager
	var remote := client.race_manager
	var lobby := host.lobby_screen.lobby
	var progress := race.progress
	var seat := client.player_index
	assert_eq(host._net_kart_sync.finish_delay_ticks, Simulation.ticks(45.0))
	host._net_kart_sync.finish_delay_ticks = Simulation.ticks(2.0)
	_drive_across_finish(race, 0)
	assert_eq(race.finish_deadline_tick, -1, "an original bot does not start the timer")
	_drive_across_finish(race, host.player_index)
	var countdown: bool = await wait_until(func() -> bool: return remote.finish_deadline_tick >= 0, 6.0)
	assert_true(countdown)
	if not countdown:
		return
	for session: RaceSession in [host, client]:
		session.race_hud._process(0.0)
		assert_true(session.race_hud._finish_countdown.visible)
		assert_eq(session.race_hud._finish_countdown.text, "Fin de la course dans 2 s")
	assert_false(client.results.visible)
	assert_false(progress.has_finished(seat))
	var bad_arrivals := progress.finish_order.duplicate()
	bad_arrivals.append(seat)
	lobby._announce_results.rpc(race.race_seed, progress.finish_times, progress.best_lap_times,
			progress.standings, bad_arrivals)
	await wait_process_frames(4)
	assert_eq(remote.phase, RaceManager.Phase.RACING, "a no-time kart cannot be listed as an arrival")

	# Put an unfinished bot ahead of the stationary player by distance.
	_put_for_item(race, 1, race.checkpoints.distances[0] + 20.0)
	progress.gates_passed[1] = 1
	progress.highest_gates_passed[1] = 1
	while race.tick + 1 < race.finish_deadline_tick:
		race.step()
	assert_eq(race.phase, RaceManager.Phase.RACING)
	race.step()
	var got_results: bool = await wait_until(func() -> bool: return remote.phase == RaceManager.Phase.FINISHED, 6.0)
	assert_true(got_results)
	assert_eq(progress.finish_times[seat], -1.0)
	assert_eq(progress.finish_order, PackedInt32Array([0, host.player_index]))
	assert_eq(progress.standings[2], 1, "the leading unfinished kart comes after both arrivals")
	assert_eq(remote.progress.finish_times, progress.finish_times)
	assert_eq(remote.progress.finish_order, progress.finish_order)
	assert_eq(remote.progress.standings, progress.standings)
	assert_false(remote.progress.all_finished())
	for session: RaceSession in [host, client]:
		assert_true(session.results.visible)
		session.results._refresh()
		var row := session.race_manager.progress.places[seat] - 1
		assert_eq((session.results._rows[row][2] as Label).text, "—")
		session.race_hud._process(0.0)
		assert_false(session.race_hud._finish_countdown.visible)
	var standings := progress.standings.duplicate()
	client.lobby_screen.lobby.send_finish(race.race_seed, seat, 90.0, 90.0)
	_put_for_item(race, 1, race.checkpoints.distances[0] - 3.0)
	race.step()
	await wait_process_frames(4)
	assert_eq(progress.finish_times[seat], -1.0, "a late finish leaves the results intact")
	assert_eq(progress.standings, standings, "later movement leaves the results intact")


func _launch_short_race(host: RaceSession, clients: Array[RaceSession]) -> bool:
	var lobby := host.lobby_screen.lobby
	lobby.settings.laps = 1
	lobby.launch()
	var armed: bool = await wait_until(func() -> bool:
		return not host.race_manager.waiting_for_start and clients.all(func(client: RaceSession) -> bool:
			return client.network_race and not client.race_manager.waiting_for_start), 6.0)
	assert_true(armed)
	if not armed:
		return false
	var sessions: Array[RaceSession] = [host]
	sessions.append_array(clients)
	for session: RaceSession in sessions:
		var race := session.race_manager
		race.stop()
		race.tick = race.go_tick + 24
		for slot: PlayerSlot in race.slots:
			slot.input_source = InputSource.new()
		race.step()
	return true


func _send_near_finish(client: RaceSession, first_tick: int, receiver: NetKartSync) -> NetKartState:
	var race := client.race_manager
	var seat := client.player_index
	_put_for_item(race, seat, race.checkpoints.distances[0] - 11.0, 14.0)
	var snapshot := NetKartState.from_kart_state(race.karts[seat].state)
	snapshot.gates_passed = race.checkpoints.count()
	snapshot.highest_gates_passed = snapshot.gates_passed
	snapshot.race_distance = race.checkpoints.track_length - 11.0
	snapshot.lap_start_time = 0.125
	snapshot.racing = true
	var states: Dictionary[int, NetKartState] = {seat: snapshot}
	# Reproduce the continuous snapshot stream until one unreliable packet arrives.
	# 6 s in all: the parallel test groups can slow a busy PC a lot.
	for attempt: int in 24:
		client.lobby_screen.lobby.send_kart_states(NetKartState.encode(first_tick + attempt * 2, states))
		var received: bool = await wait_until(func() -> bool:
			var latest := receiver._latest_snapshot(seat)
			return latest != null and latest.gates_passed == snapshot.gates_passed, 0.25)
		if received:
			return snapshot
	fail_test("the last pose did not reach the receiving session")
	return null


func _step_until_finished(race: RaceManager, seat: int) -> void:
	for _i: int in 120:
		if race.progress.has_finished(seat):
			break
		race.step()
	assert_true(race.progress.has_finished(seat), "the host bot drives through the next gate")


func test_host_accepts_and_relays_only_the_senders_seat() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _connect_loopback(host, client):
		return
	var host_lobby := host.lobby_screen.lobby
	var client_lobby := client.lobby_screen.lobby
	var observer := NetLobby.new()
	add_child_autofree(observer)
	var join_error := observer.join("127.0.0.1", GAME_PORT)
	assert_eq(join_error, OK)
	if join_error != OK:
		return
	var admitted: bool = await wait_until(func() -> bool: return observer.admitted, 6.0)
	assert_true(admitted)
	if not admitted:
		return
	host_lobby.launch()
	host.race_manager.stop()
	var launched: bool = await wait_until(func() -> bool: return client.network_race and observer.in_race, 6.0)
	assert_true(launched)
	if not launched:
		return
	client.race_manager.stop()
	var received: Array[PackedByteArray] = []
	var relayed: Array[PackedByteArray] = []
	var received_by_client: Array[PackedByteArray] = []
	host_lobby.kart_states_received.connect(
		func(_sender: int, data: PackedByteArray) -> void: received.append(data))
	observer.kart_states_received.connect(
		func(_sender: int, data: PackedByteArray) -> void: relayed.append(data))
	client_lobby.kart_states_received.connect(
		func(_sender: int, data: PackedByteArray) -> void: received_by_client.append(data))
	var own_seat := client.player_index
	var other_seat := own_seat + 1
	var own_start := host.karts[own_seat].global_position
	var other_start := host.karts[other_seat].global_position
	var snapshot := NetKartState.new()
	snapshot.position = other_start + Vector3(20.0, 0.0, 0.0)
	var wrong_seat: Dictionary[int, NetKartState] = {other_seat: snapshot}
	var mixed: Dictionary[int, NetKartState] = {own_seat: snapshot, other_seat: snapshot}
	var forged := NetKartState.encode(100, wrong_seat)
	var forged_mixed := NetKartState.encode(102, mixed)
	var delivered: bool = await _send_until(func() -> void:
			client_lobby.send_kart_states(forged)
			client_lobby.send_kart_states(forged_mixed),
		func() -> bool: return received.has(forged) and received.has(forged_mixed))
	assert_true(delivered, "the spoofed packets reached the real host lobby")
	for _i: int in 8:
		host.race_manager.step()
	assert_eq(host.karts[own_seat].global_position, own_start, "reject the entire mixed packet")
	assert_eq(host.karts[other_seat].global_position, other_start, "the other client's kart stays put")
	assert_false(relayed.has(forged))
	assert_false(relayed.has(forged_mixed))
	var own: Dictionary[int, NetKartState] = {own_seat: snapshot}
	snapshot.gates_passed = 2
	snapshot.highest_gates_passed = 4
	snapshot.race_distance = 25.5
	snapshot.last_lap_time = 36.1
	snapshot.best_lap_time = 35.2
	var valid := NetKartState.encode(10, own)
	var forwarded: bool = await _send_until(func() -> void: client_lobby.send_kart_states(valid),
		func() -> bool: return relayed.has(valid))
	assert_true(forwarded, "the host forwards the accepted bytes unchanged")
	assert_eq(host.race_manager.progress.gates_passed[own_seat], 2)
	assert_eq(host.race_manager.progress.highest_gates_passed[own_seat], 4)
	assert_eq(host.race_manager.progress.race_distances[own_seat], 25.5)
	assert_eq(host.race_manager.progress.last_lap_times[own_seat], 36.1)
	assert_eq(host.race_manager.progress.best_lap_times[own_seat], 35.2)
	assert_eq(host.karts[own_seat].global_position, own_start, "progress arrives before the display moves")
	for _i: int in 8:
		host.race_manager.step()
	assert_eq(host.karts[own_seat].global_position, snapshot.position)
	assert_eq(host.karts[other_seat].global_position, other_start)
	assert_false(received_by_client.has(valid), "the relay skips the sending client")
	var sent_back: bool = await _send_until(func() -> void: host_lobby.send_kart_states(valid),
		func() -> bool: return received_by_client.has(valid))
	assert_true(sent_back)
	for _i: int in 8:
		client.race_manager.step()
	assert_eq(client.kart.global_position, own_start, "the client ignores snapshots for its own seat")


## Kart states travel unreliably: on a busy PC (the parallel test groups) one packet can be lost.
## Send again every 0.1 s until it arrives, like the game does every tick.
func _send_until(send: Callable, arrived: Callable, timeout: float = 3.0) -> bool:
	var waited := 0.0
	while waited < timeout:
		send.call()
		if await wait_until(arrived, 0.1):
			return true
		waited += 0.1
	return false


func _connect_loopback(host: RaceSession, client: RaceSession) -> bool:
	host.open_network()
	var host_screen := host.lobby_screen
	host_screen._host.pressed.emit()
	assert_eq(host_screen.lobby.role, NetLobby.Role.HOST, host_screen._status.text)
	if host_screen.lobby.role != NetLobby.Role.HOST:
		return false
	_announce_loopback(host_screen)
	client.open_network()
	var client_screen := client.lobby_screen
	client_screen._address.text = "127.0.0.1"
	client_screen._join.pressed.emit()
	var admitted: bool = await wait_until(func() -> bool: return client_screen.lobby.admitted, 6.0)
	assert_true(admitted, client_screen._status.text)
	return admitted


func _announce_loopback(screen: LobbyScreen) -> void:
	var room := screen.lobby
	assert_eq(screen.discovery.announce(room.local_name, GAME_PORT, room.roster.size(),
		RaceSession.KART_COUNT, "127.0.0.1", DISCOVERY_PORT), OK)


func test_clicking_a_discovered_room_joins_its_announced_address() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	host.open_network()
	var host_screen := host.lobby_screen
	host_screen._name_field.text = "Salle trouvée"
	host_screen._host.pressed.emit()
	assert_eq(host_screen.lobby.role, NetLobby.Role.HOST, host_screen._status.text)
	if host_screen.lobby.role != NetLobby.Role.HOST:
		return
	client.open_network()
	var client_screen := client.lobby_screen
	assert_eq(host_screen.discovery.announce("Salle trouvée", GAME_PORT, 1,
		RaceSession.KART_COUNT, "127.0.0.1", DISCOVERY_PORT), OK)
	var found: bool = await wait_until(func() -> bool: return not client_screen.discovery.sessions().is_empty(), 6.0)
	assert_true(found)
	if not found:
		return
	var game := client_screen._games.get_child(-1) as Button
	assert_string_contains(game.text, "Salle trouvée")
	game.pressed.emit()
	var joined: bool = await wait_until(func() -> bool: return client_screen.lobby.admitted, 6.0)
	assert_true(joined, client_screen._status.text)


func _press_pad(viewport: Viewport, button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		viewport.push_input(event)


func _press_key(viewport: Viewport, code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		viewport.push_input(key)


func _race_config() -> NetRaceConfig:
	return NetRaceConfig.from_dict({
		"protocol": NetLobby.PROTOCOL, "track_path": RaceSession.TRACKS[1].resource_path,
		"laps": 6, "race_seed": 123456, "item_preset": 1, "colour_boxes": true,
		"deck_model": ItemRules.DeckModel.CLASSIC, "slipstream": true, "bot_level": 2,
		"players": [
			{"peer_id": 1, "name": "Hôte", "character_path": RaceSession.CHARACTERS[0].resource_path,
				"kart_stats_path": RaceSession.KART_TYPES[0].resource_path, "decks": NetRaceConfig.empty_decks()},
			{"peer_id": 42, "name": "Invitée", "character_path": RaceSession.CHARACTERS[2].resource_path,
				"kart_stats_path": RaceSession.KART_TYPES[1].resource_path, "decks": NetRaceConfig.empty_decks()},
		],
	})


class ItemTestProgress extends RaceProgress:
	func update(_tick: int, _before: PackedVector3Array, _after: PackedVector3Array,
			_along: PackedFloat64Array, _driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
		return PackedInt32Array()


class ItemButtons extends InputSource:
	var item: bool = false
	var ulti: bool = false
	var rear: bool = false
	var driving := KartInput.new()

	func poll(_tick: int) -> KartInput:
		var input := driving.copy()
		input.use_item = item
		input.use_ability = ulti
		input.aim_item_back = rear
		return input


func _start_item_race(host: RaceSession, client: RaceSession) -> bool:
	if not await _connect_loopback(host, client):
		return false
	var lobby := host.lobby_screen.lobby
	lobby.settings.colour_boxes = true
	lobby.launch()
	var armed: bool = await wait_until(func() -> bool:
		return client.network_race and not host.race_manager.waiting_for_start \
				and not client.race_manager.waiting_for_start, 6.0)
	assert_true(armed)
	if not armed:
		return false
	for session: RaceSession in [host, client]:
		var race := session.race_manager
		race.items.box_positions = PackedVector3Array()
		race.items.box_back_ticks = PackedInt32Array()
		race.items.box_colours = PackedInt32Array()
		for slot: PlayerSlot in race.slots:
			slot.input_source = ItemButtons.new()
			if not race.is_driven_elsewhere(slot.index):
				_put_for_item(race, slot.index, 140.0 + 12.0 * slot.index)
		race.progress = ItemTestProgress.new(race.checkpoints, 3, race.kart_count(), race.tick)
		race.phase = RaceManager.Phase.RACING
	await wait_physics_frames(10)
	return true


func _put_for_item(race: RaceManager, seat: int, along: float, speed: float = 0.0) -> void:
	var frame := race.track.path.frame_at(along)
	race._place(seat, frame)
	race.karts[seat].state.velocity = -frame.basis.z * speed


func _give_item(race: RaceManager, seat: int, item: ItemDef) -> void:
	race.items.held[seat] = item
	race.items.uses_left[seat] = item.uses
	race.items.ready_ticks[seat] = race.tick
	race.items.hand_changed.emit(seat)


func test_host_draws_from_the_clients_deck_and_resolves_a_client_shot() -> void:
	var chosen: ItemDeck = preload("res://items/decks/optionnels/impulsion.tres")
	var decks: Array[ItemDeck] = [chosen]
	TuningStore.save_decks(decks, CLIENT_SETTINGS)
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	assert_true(chosen.matches(host_race.slots[seat].deck), "the host received the selected deck")
	assert_true(chosen.matches(client_race.slots[seat].deck))
	assert_true(host_race.items.rules.items.has(chosen.boost), "the optional choices are eligible")
	var spot := host_race.track.path.frame_at(25.0).origin + Vector3.UP * RaceItems.BOX_HEIGHT
	for race: RaceManager in [host_race, client_race]:
		race.items.box_positions = PackedVector3Array([spot])
		race.items.box_back_ticks = PackedInt32Array([0])
		race.items.box_colours = PackedInt32Array([ItemDef.Family.ATTACK])
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.state = host_race._rng.state
	for i: int in 3:
		expected_rng.randf()
	var client_rng := client_race._rng.state
	_put_for_item(host_race, 0, 68.0)
	_put_for_item(client_race, seat, 25.0)
	var drawing: bool = await wait_until(func() -> bool: return client_race.items.is_drawing(seat), 6.0)
	assert_true(drawing)
	if not drawing:
		return
	assert_same(host_race.items.held[seat], chosen.attack)
	assert_same(client_race.items.held[seat], chosen.attack)
	assert_false(client_race.items.is_box_there(0))
	assert_eq(host_race._rng.state, expected_rng.state, "the box uses exactly three draws")
	assert_eq(client_race._rng.state, client_rng, "the client consumed no draw")
	var ready: bool = await wait_until(func() -> bool: return client_race.items.usable_item(seat) != null, 6.0)
	assert_true(ready)
	if not ready:
		return

	# Move the test box off the shot line after checking who drew it.
	for race: RaceManager in [host_race, client_race]:
		race.items.box_positions = PackedVector3Array([Vector3(1000.0, 0.0, 1000.0)])
	_give_item(host_race, host.player_index, chosen.attack)
	client.lobby_screen.lobby.request_item_use(host.player_index, client_race.tick, false)
	await wait_physics_frames(8)
	assert_same(host_race.items.held[host.player_index], chosen.attack, "a different seat cannot be used")
	assert_true(host_race.powers.hazards.is_empty())

	var input := client_race.slots[seat].input_source as ItemButtons
	input.item = true
	var seen_shots: Dictionary[String, Vector2i] = {"host": Vector2i(-1, -1), "client": Vector2i(-1, -1)}
	var visible_shot: bool = await wait_until(func() -> bool:
		if seen_shots["host"].x < 0 and not host_race.powers.hazards.is_empty():
			seen_shots["host"] = Vector2i(host_race.powers.hazards[0].id, host_race.powers.hazards[0].owner)
		if seen_shots["client"].x < 0 and not client_race.powers.hazards.is_empty():
			seen_shots["client"] = Vector2i(client_race.powers.hazards[0].id, client_race.powers.hazards[0].owner)
		return seen_shots["host"].x >= 0 and seen_shots["client"].x >= 0, 6.0)
	input.item = false
	assert_true(visible_shot)
	if not visible_shot:
		return
	assert_eq(seen_shots["client"].x, seen_shots["host"].x)
	assert_eq(seen_shots["client"].y, seat)
	assert_null(client_race.items.held[seat])
	assert_eq(client_race.items.uses_left[seat], 0)
	# Watch both PCs at once and remember what was seen: a spin is short, and on a busy PC
	# the client's one could start or end while a sequential wait still watched the host.
	var seen: Dictionary[String, bool] = {"host": false, "client": false}
	await wait_until(func() -> bool:
		seen["host"] = seen["host"] or host_race.karts[0].is_spinning()
		seen["client"] = seen["client"] or client_race.karts[0].is_spinning()
		return seen["host"] and seen["client"], 6.0)
	assert_true(seen["host"])
	assert_true(seen["client"], "the host-driven bot also spins on the client")


func test_delayed_box_and_roulette_keep_the_time_left_on_the_host() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var race := client.race_manager
	race.stop()
	var tick := race.tick
	var seat := client.player_index
	race.items.box_back_ticks = PackedInt32Array([0])
	var clock := RemoteKartBuffer.new()
	clock.receive(200, NetKartState.new(), tick)
	clock.sample(tick)
	var sync := client._net_kart_sync._items
	var item: ItemDef = preload("res://items/objets/projectile.tres")
	sync._queue_event(190, NetItemWire.Event.BOX, [seat, 0, 20])
	sync._queue_event(190, NetItemWire.Event.HAND, [seat, item.resource_path, 1, 25])
	sync.step(tick, clock, 4.0)
	assert_eq(race.items.box_back_ticks[0], tick + 6)
	assert_eq(race.items.ready_ticks[seat], tick + 11)
	assert_same(race.items.held[seat], item)
	sync._queue_event(180, NetItemWire.Event.BOX, [seat, 0, 15])
	sync.step(tick, clock, 4.0)
	assert_true(race.items.is_box_there(0), "an already elapsed respawn is displayed immediately")


func test_host_shot_and_client_item_turbo_act_on_the_driving_pc() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	var input := client_race.slots[seat].input_source as ItemButtons
	var turbo: ItemDef = preload("res://items/objets/turbo.tres")
	_give_item(host_race, seat, turbo)
	var has_turbo: bool = await wait_until(func() -> bool: return client_race.items.usable_item(seat) == turbo, 6.0)
	assert_true(has_turbo)
	watch_signals(host_race.abilities)
	watch_signals(client_race.abilities)
	input.item = true
	var boosted: bool = await wait_until(func() -> bool: return client.kart.state.boost_ticks > 0, 6.0)
	input.item = false
	assert_true(boosted, "the actual client kart received the turbo")
	assert_null(host_race.items.held[seat])
	for race: RaceManager in [host_race, client_race]:
		assert_true(race.abilities.is_active())
		assert_signal_not_emitted(race.abilities, "ulti_used")

	_put_for_item(host_race, host.player_index, 25.0)
	_put_for_item(client_race, seat, 48.0)
	await wait_physics_frames(12)
	_give_item(host_race, host.player_index, preload("res://items/objets/projectile.tres"))
	watch_signals(client_race.powers)
	(host_race.slots[host.player_index].input_source as ItemButtons).item = true
	var hit: bool = await wait_until(func() -> bool: return client.kart.is_spinning(), 6.0)
	assert_true(hit, "the host's hit reached the actual client kart")
	var feedback: bool = await wait_until(func() -> bool:
		return get_signal_emit_count(client_race.powers, "kart_hit") > 0, 6.0)
	assert_true(feedback)
	assert_signal_emitted_with_parameters(client_race.powers, "kart_hit", [seat, host.player_index])


func test_wall_from_the_host_blocks_the_client_on_its_own_pc() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	_put_for_item(host_race, host.player_index, 51.0)
	await wait_physics_frames(4)
	_give_item(host_race, host.player_index, preload("res://items/objets/mur.tres"))
	(host_race.slots[host.player_index].input_source as ItemButtons).item = true
	await wait_physics_frames(4)
	assert_false(host_race.powers.walls.is_empty(), "the host placed its wall on the item press")
	var received: bool = await wait_until(func() -> bool: return not client_race.powers.walls.is_empty(), 4.0)
	assert_true(received, "the client presented the host's wall")
	if not received:
		return
	var wall := client_race.powers.walls[0]
	assert_eq(wall.id, host_race.powers.walls[0].id)
	var hits := wall.hits_left
	# Stop host ticks: the client's wall still pushes even without host judgement.
	host_race.stop()
	_put_for_item(client_race, seat, 43.0, 19.0)
	var touched: bool = await wait_until(func() -> bool: return wall.touching[seat] == 1, 6.0)
	assert_true(touched, "the locally driven kart physically touched the replicated wall")
	var ahead := (client.kart.global_position - wall.frame.origin).dot(-wall.frame.basis.z)
	assert_lt(ahead, 0.0, "the kart remained on the entry side")
	assert_gte(client.kart.state.velocity.dot(wall.frame.basis.z), 0.0, "the wall stopped forward motion")
	assert_eq(wall.hits_left, hits, "clients do not spend wall hits")


func test_use_request_keeps_rear_aim_and_uses_the_latest_pose_instead_of_the_display() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	var item: ItemDef = preload("res://items/objets/projectile_triple.tres")
	host_race.stop()
	client_race.stop()
	_put_for_item(host_race, seat, 22.0)
	var display := host_race.karts[seat].state.transform
	_put_for_item(client_race, seat, 40.0)
	var snapshot := NetKartState.from_kart_state(client.kart.state)
	snapshot.grounded = true
	var states: Dictionary[int, NetKartState] = {seat: snapshot}
	var client_lobby := client.lobby_screen.lobby
	var packet := NetKartState.encode(client_race.tick + 2, states)
	var buffer := host._net_kart_sync._buffers[seat]
	var arrived: bool = await _send_until(
		func() -> void: client_lobby.send_kart_states(packet),
		func() -> bool: return buffer.latest().position.is_equal_approx(snapshot.position),
		6.0)
	assert_true(arrived)
	if not arrived:
		return
	_give_item(host_race, seat, item)
	watch_signals(host.lobby_screen.lobby)
	client_lobby.request_item_use(seat, client_race.tick + 2, true)
	var accepted: bool = await wait_until(func() -> bool:
		return get_signal_emit_count(host.lobby_screen.lobby, "item_use_requested") == 1, 6.0)
	assert_true(accepted)
	if not accepted:
		return
	host._net_kart_sync._items._use_requested_items()
	assert_eq(host_race.karts[seat].state.transform, display)
	assert_eq(host_race.items.uses_left[seat], 2)
	assert_eq(host_race.powers.hazards.size(), 1)
	if host_race.powers.hazards.is_empty():
		return
	var projectile := host_race.powers.hazards[0]
	assert_true(projectile.aimed_back)
	assert_lt(projectile.along, 40.0)
	assert_gt(projectile.along, 35.0)
	await wait_process_frames(2)
	client_race.step()
	assert_eq(client_race.items.uses_left[seat], 2, "the remaining uses reach the client reliably")


func test_client_shield_is_judged_and_spent_by_the_host() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	var input := client_race.slots[seat].input_source as ItemButtons
	var shield: ItemDef = preload("res://items/objets/bouclier.tres")
	_give_item(host_race, seat, shield)
	input.item = true
	var protected: bool = await wait_until(func() -> bool: return client_race.powers.is_protected(seat), 6.0)
	input.item = false
	assert_true(protected)
	assert_true(host_race.powers.is_protected(seat))
	var shot: ItemDef = preload("res://items/objets/projectile.tres")
	var outcome := host_race.powers.strike(seat, RacePowers.Strike.new(host.player_index, shot, shot.hazard()))
	assert_eq(outcome, RacePowers.Outcome.STOPPED)
	var spent: bool = await wait_until(func() -> bool: return not client_race.powers.is_protected(seat), 6.0)
	assert_true(spent)
	assert_false(client.kart.is_spinning())


func test_fragile_track_impact_from_client_reaches_the_host_and_breaks_the_mark() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	var mark: ItemDef = preload("res://items/objets/fragile.tres")
	var outcome := host_race.powers.strike(seat,
		RacePowers.Strike.new(host.player_index, mark, mark.effects[0]))
	assert_eq(outcome, RacePowers.Outcome.LANDED)
	var visible_mark: bool = await wait_until(func() -> bool: return FragileEffect.on_kart(client.kart) != null, 6.0)
	assert_true(visible_mark)
	client_race.powers.track_impact(seat)
	var broken: bool = await wait_until(func() -> bool: return client.kart.is_spinning(), 6.0)
	assert_true(broken)
	assert_null(FragileEffect.on_kart(host_race.karts[seat]))
	assert_null(FragileEffect.on_kart(client.kart))


func test_client_teleport_uses_the_hosts_landing_and_plays_feedback() -> void:
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	var item: ItemDef = preload("res://items/objets/teleportation.tres")
	_put_for_item(client_race, seat, 26.0)
	await wait_physics_frames(10)
	var before := client.kart.state.transform.origin
	_give_item(host_race, seat, item)
	watch_signals(client_race.powers)
	var input := client_race.slots[seat].input_source as ItemButtons
	input.item = true
	var landed: bool = await wait_until(func() -> bool:
		return client.kart.state.transform.origin.distance_to(before) > 20.0, 6.0)
	input.item = false
	assert_true(landed)
	assert_almost_eq(client_race.track_distance(seat), 54.0, 0.25)
	var feedback: bool = await wait_until(func() -> bool:
		return get_signal_emit_count(client_race.powers, "kart_teleported") > 0, 6.0)
	assert_true(feedback)


func _pick_character(path: String, name: String) -> void:
	var character := load("res://abilities/personnages/%s.tres" % name) as CharacterDef
	var selected: Array[CharacterDef] = [character]
	TuningStore.save_characters(selected, path)


func _place_ulti_kart(session: RaceSession, along: float, speed: float = 0.0) -> void:
	var race := session.race_manager
	var seat := session.player_index
	_put_for_item(race, seat, along, speed)
	var gates := race.checkpoints
	var progress := race.progress
	var from_line := wrapf(along - gates.distances[0], -gates.track_length * 0.5, gates.track_length * 0.5)
	var passed := 0
	for gate: float in gates.lap_distances:
		if gate > from_line:
			break
		passed += 1
	progress.gates_passed[seat] = passed
	progress.highest_gates_passed[seat] = passed
	progress.race_distances[seat] = progress._race_distance(seat, along)
	progress._rank()


func _ulti_button(session: RaceSession) -> ItemButtons:
	return session.race_manager.slots[session.player_index].input_source as ItemButtons


func test_host_fills_the_client_hud_and_only_the_client_can_request_its_guardian() -> void:
	_pick_character(CLIENT_SETTINGS, "gardien")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	var before := client_race.abilities.gauges[seat]
	client_race.abilities.fill(seat, 1.0)
	client_race.powers.kart_hit.emit(seat, host.player_index)
	assert_eq(client_race.abilities.gauges[seat], before, "a client never fills the gauge")

	host_race.abilities.fill(seat, 0.9)
	var shot: ItemDef = preload("res://items/objets/projectile.tres")
	assert_eq(host_race.powers.strike(seat,
		RacePowers.Strike.new(host.player_index, shot, shot.hazard())), RacePowers.Outcome.LANDED)
	var hud := client.race_hud
	var full: bool = await wait_until(func() -> bool: return hud._gauge.shown_fill == 1.0, 6.0)
	assert_true(full, "the host's hit fills the client HUD")
	assert_eq(host_race.abilities.gauges[seat], 1.0)
	var spun: bool = await wait_until(func() -> bool: return client.kart.is_spinning(), 6.0)
	assert_true(spun)
	var recovered: bool = await wait_until(func() -> bool: return not client.kart.is_spinning(), 6.0)
	assert_true(recovered)
	await wait_physics_frames(6)
	host_race.abilities.fill(host.player_index, 1.0)
	watch_signals(host.lobby_screen.lobby)
	watch_signals(host_race.abilities)
	client.lobby_screen.lobby.request_ulti_use(host.player_index, client_race.tick)
	await wait_physics_frames(8)
	assert_signal_not_emitted(host.lobby_screen.lobby, "ulti_use_requested")
	assert_signal_not_emitted(host_race.abilities, "ulti_used")
	assert_eq(host_race.abilities.gauges[host.player_index], 1.0)

	assert_not_null(host_race.abilities.usable_ulti(seat))
	var sent_recovery: bool = await wait_until(func() -> bool:
		return host._net_kart_sync._latest_snapshot(seat).spin_ticks == 0, 6.0)
	assert_true(sent_recovery, "the host has the recovered driver's latest state")
	_ulti_button(client).ulti = true
	var protected: bool = await wait_until(func() -> bool:
		return client_race.powers.is_protected(seat) and hud._gauge.shown_fill == 0.0, 6.0)
	_ulti_button(client).ulti = false
	assert_signal_emitted(host.lobby_screen.lobby, "ulti_use_requested")
	assert_true(protected)
	assert_eq(host_race.abilities.gauges[seat], 0.0)
	assert_eq(client_race.abilities.gauges[seat], 0.0)
	assert_true(host_race.powers.is_protected(seat))


func test_hosts_explosion_charges_on_both_pcs_and_spins_the_client() -> void:
	_pick_character(HOST_SETTINGS, "artificier")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var caster := host.player_index
	_place_ulti_kart(host, 26.0)
	_place_ulti_kart(client, 31.5)
	await wait_physics_frames(10)
	watch_signals(client_race.powers)
	host_race.abilities.fill(caster, 1.0)
	_ulti_button(host).ulti = true
	var charging: bool = await wait_until(func() -> bool:
		return client_race.powers.charging(caster) != null, 6.0)
	_ulti_button(host).ulti = false
	assert_true(charging)
	assert_false(client.kart.is_spinning())
	var hit: bool = await wait_until(func() -> bool: return client.kart.is_spinning(), 6.0)
	assert_true(hit, "the host's explosion spins the actual driving kart")
	var exploded: bool = await wait_until(func() -> bool:
		return get_signal_emit_count(client_race.powers, "hazard_exploded") == 1, 6.0)
	assert_true(exploded, "the visual explosion is sent exactly once")


func test_client_rewinds_with_its_history_and_sends_the_rewound_pose_and_gates() -> void:
	_pick_character(HOST_SETTINGS, "rembobineur")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var caster := host.player_index
	var seat := client.player_index
	_place_ulti_kart(host, 18.0)
	_place_ulti_kart(client, 26.0)
	await wait_physics_frames(5)
	var old_pose := client.kart.state.transform
	var old_gates := client_race.progress.driven_gates(seat)
	host_race.abilities.fill(caster, 1.0)
	_ulti_button(host).ulti = true
	await wait_physics_frames(10)
	_ulti_button(host).ulti = false
	assert_eq(host_race.abilities.gauges[caster], 1.0, "the grid and incomplete history do not count")
	await wait_physics_frames(RewindHistory.DELAY)
	_place_ulti_kart(client, 90.0)
	# Keep a later official gate so the driver's rewind must restore the gate to repass.
	client_race.progress.gates_passed[seat] = old_gates + 1
	client_race.progress.highest_gates_passed[seat] = old_gates + 1
	var synced_ahead: bool = await wait_until(func() -> bool:
		return host_race.karts[seat].state.transform.origin.distance_to(old_pose.origin) > 10.0 \
				and host_race.progress.highest_gates_passed[seat] == old_gates + 1, 6.0)
	assert_true(synced_ahead, "host observes the forward pose and gate before rewind")

	_ulti_button(host).ulti = true
	var rewound: bool = await wait_until(func() -> bool:
		return client.kart.state.transform.origin.distance_to(old_pose.origin) < 0.10, 6.0)
	_ulti_button(host).ulti = false
	assert_true(rewound, "the driver returns to the pose of its own ring")
	assert_eq(client_race.progress.driven_gates(seat), old_gates)
	assert_eq(client_race.progress.highest_gates_passed[seat], old_gates + 1)
	var mirrored: bool = await wait_until(func() -> bool:
		return host_race.karts[seat].state.transform.origin.distance_to(old_pose.origin) < 0.1, 6.0)
	assert_true(mirrored)
	assert_eq(host_race.progress.driven_gates(seat), old_gates)
	assert_eq(host_race.progress.highest_gates_passed[seat], old_gates + 1)
	assert_lt(host_race.abilities.gauges[caster], 0.1)
	assert_lt(client_race.abilities.gauges[caster], 0.1)


func test_clients_swap_moves_each_driving_kart_and_both_displayed_copies() -> void:
	_pick_character(CLIENT_SETTINGS, "escamoteur")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	_place_ulti_kart(client, 52.0)
	_place_ulti_kart(host, 72.0)
	await wait_physics_frames(12)
	var host_race := host.race_manager
	var client_race := client.race_manager
	var host_seat := host.player_index
	var client_seat := client.player_index
	var host_spot := host.kart.state.transform.origin
	var client_spot := client.kart.state.transform.origin
	watch_signals(client_race.powers)
	host_race.abilities.fill(client_seat, 1.0)
	_ulti_button(client).ulti = true
	var warned: bool = await wait_until(func() -> bool:
		return SwapEffect.pending_on(host_race.karts[client_seat]) != null \
			and SwapEffect.pending_on(client.kart) != null, 6.0)
	assert_true(warned, "the host and the client see the same warning")
	if warned:
		assert_eq(SwapEffect.pending_on(client.kart).count, host_seat)
		assert_signal_not_emitted(client_race.powers, "kart_swapped")
	var swapped: bool = await wait_until(func() -> bool:
		return host.kart.state.transform.origin.distance_to(client_spot) < 0.1 \
			and client.kart.state.transform.origin.distance_to(host_spot) < 0.1, 6.0)
	_ulti_button(client).ulti = false
	assert_true(swapped)
	var mirrored: bool = await wait_until(func() -> bool:
		return host_race.karts[client_seat].state.transform.origin.distance_to(host_spot) < 0.1 \
			and client_race.karts[host_seat].state.transform.origin.distance_to(client_spot) < 0.1, 6.0)
	assert_true(mirrored)
	assert_signal_emitted(client_race.powers, "kart_swapped")


func test_clients_invisibility_changes_contacts_on_both_pcs() -> void:
	_pick_character(CLIENT_SETTINGS, "fantome")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	host_race.abilities.fill(seat, 1.0)
	_ulti_button(client).ulti = true
	var invisible: bool = await wait_until(func() -> bool:
		return client_race.powers.is_invisible(seat), 6.0)
	_ulti_button(client).ulti = false
	assert_true(invisible)
	assert_true(host_race.powers.is_invisible(seat))
	for race: RaceManager in [host_race, client_race]:
		assert_true(race.karts[seat].state.effects[0].levers().ghost)
		assert_true(race.powers.passes(seat, null))


func test_puppet_uses_the_remote_players_raw_driving_and_shares_autopilot() -> void:
	_pick_character(CLIENT_SETTINGS, "marionnettiste")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	_place_ulti_kart(client, 52.0)
	_place_ulti_kart(host, 70.0)
	await wait_physics_frames(12)
	var host_race := host.race_manager
	var client_race := client.race_manager
	var input := _ulti_button(client)
	host_race.abilities.fill(client.player_index, 1.0)
	input.ulti = true
	var puppeted: bool = await wait_until(func() -> bool:
		return client_race.powers.is_taken_over(client.player_index) \
			and PuppetEffect.on_kart(host.kart) != null, 6.0)
	input.ulti = false
	assert_true(puppeted)
	input.driving = KartInput.create(0.6, 0.2, -0.4, true)
	var followed: bool = await wait_until(func() -> bool:
		var driving := host_race._driving_inputs[host.player_index]
		return is_equal_approx(driving.steer, -0.4) and is_equal_approx(driving.throttle, 0.6) \
			and is_equal_approx(driving.brake, 0.2) and driving.drift, 2.0)
	assert_true(followed, "the victim gets the master's commands while the master is on autopilot")


func test_rift_is_displayed_on_both_pcs_and_the_host_judges_a_client_crossing() -> void:
	_pick_character(HOST_SETTINGS, "passeur")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var seat := client.player_index
	_place_ulti_kart(host, 26.0)
	_place_ulti_kart(client, 12.0)
	await wait_physics_frames(10)
	host_race.abilities.fill(host.player_index, 1.0)
	_ulti_button(host).ulti = true
	var visible: bool = await wait_until(func() -> bool: return not client_race.powers.rifts.is_empty(), 6.0)
	_ulti_button(host).ulti = false
	assert_true(visible)
	if not visible:
		return
	var rift := host_race.powers.rifts[0]
	assert_eq(client_race.powers.rifts[0].frame, rift.frame)
	assert_eq(client_race.powers.rifts[0].exit_frame, rift.exit_frame)
	assert_almost_eq(rift.along, 38.0, 0.1)
	# The host's parked caster leaves the centre of the entrance free.
	_place_ulti_kart(host, 105.0)
	_place_ulti_kart(client, rift.along - 7.5, 20.0)
	_ulti_button(client).driving.throttle = 1.0
	var crossed: bool = await wait_until(func() -> bool:
		return rift.crossed[seat] == 1 and client_race.track_distance(seat) >= rift.exit_along - 0.1, 6.0)
	assert_true(crossed)
	assert_lt(absf(client_race.track_distance(seat) - rift.exit_along), 4.0)


func test_clone_and_its_box_are_replicated_without_drawing_an_item_on_the_client() -> void:
	_pick_character(HOST_SETTINGS, "sosie")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var owner := host.player_index
	_place_ulti_kart(host, 26.0)
	await wait_physics_frames(6)
	host_race.abilities.fill(owner, 1.0)
	_ulti_button(host).ulti = true
	var visible: bool = await wait_until(func() -> bool: return not client_race.powers.clones.is_empty(), 6.0)
	_ulti_button(host).ulti = false
	assert_true(visible)
	if not visible:
		return
	var clone := host_race.powers.clones[0]
	assert_eq(client_race.powers.clones[0].id, clone.id)
	var rng := client_race._rng.state
	for race: RaceManager in [host_race, client_race]:
		race.items.box_positions = PackedVector3Array([clone.frame.origin])
		race.items.box_back_ticks = PackedInt32Array([0])
		race.items.box_colours = PackedInt32Array([ItemDef.Family.ATTACK])
	var taken: bool = await wait_until(func() -> bool:
		return clone.held_item != null and client_race.powers.clones[0].held_item != null \
			and not client_race.items.is_box_there(0), 6.0)
	assert_true(taken)
	assert_same(client_race.powers.clones[0].held_item, clone.held_item)
	assert_false(host_race.items.is_box_there(0))
	assert_null(host_race.items.held[owner])
	assert_null(client_race.items.held[owner])
	assert_eq(client_race._rng.state, rng)


func test_black_night_gives_the_two_local_views_their_own_darkness() -> void:
	_pick_character(CLIENT_SETTINGS, "noctambule")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var caster := client.player_index
	host_race.abilities.fill(caster, 1.0)
	_ulti_button(client).ulti = true
	var night: bool = await wait_until(func() -> bool:
		return BlackNightEffect.on_kart(client.kart) != null \
			and BlackNightEffect.on_kart(client_race.karts[host.player_index]) != null, 6.0)
	_ulti_button(client).ulti = false
	assert_true(night)
	assert_true(BlackNightEffect.is_affected(host.kart))
	assert_true(BlackNightEffect.is_affected(client_race.karts[host.player_index]))
	assert_false(BlackNightEffect.is_affected(client.kart))
	assert_false(BlackNightEffect.is_affected(host_race.karts[caster]))


func test_remote_leader_picks_nearest_safe_spot_when_its_own_landing_is_blocked() -> void:
	_pick_character(HOST_SETTINGS, "rembobineur")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var caster := host.player_index
	_place_ulti_kart(host, 50.0)
	_place_ulti_kart(client, 65.0)
	await wait_physics_frames(6)
	var old_spot := client.kart.state.transform.origin
	await wait_physics_frames(RewindHistory.DELAY)
	_place_ulti_kart(client, 95.0)
	# This collider exists on the driver's PC only.
	var blocker := StaticBody3D.new()
	blocker.collision_layer = PhysicsLayers.WORLD
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	blocker.add_child(collision)
	client.add_child(blocker)
	blocker.global_position = old_spot
	await wait_physics_frames(12)

	watch_signals(host_race.powers)
	host_race.abilities.fill(caster, 1.0)
	_ulti_button(host).ulti = true
	var confirmed: bool = await wait_until(func() -> bool:
		return get_signal_emit_count(host_race.powers, "kart_rewound") == 1, 6.0)
	_ulti_button(host).ulti = false
	assert_true(confirmed, "rewinds to a nearby safe spot instead of refusing")
	var landed_gap := client.kart.state.transform.origin.distance_to(old_spot)
	assert_between(landed_gap, 0.5, 6.0, "chose a nearby safe spot around the blocked landing")


func test_remote_ulti_ready_icon_syncs_and_clears_on_fire() -> void:
	_pick_character(HOST_SETTINGS, "gardien")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var host_seat := host.player_index
	var client_hud: RaceHud = client.views[0].race_hud
	client.views[0].hud.set_help_shown(false)
	var client_ready_view: UltiReadyView = null
	for child: Node in client.get_children():
		if child is UltiReadyView:
			client_ready_view = child as UltiReadyView
			break
	assert_not_null(client_ready_view)
	assert_false(client_race.abilities.is_ready(host_seat))

	host_race.abilities.fill(host_seat, 1.0)
	var seen_ready: bool = await wait_until(func() -> bool:
		var rank := client_race.progress.standings.find(host_seat)
		return client_race.abilities.is_ready(host_seat) \
				and client_ready_view.has_sign(host_seat) \
				and client_hud.is_ready_shown(rank), 6.0)
	assert_true(seen_ready, "client sees host kart's ulti-ready 3D and HUD icons")

	_ulti_button(host).ulti = true
	var cleared: bool = await wait_until(func() -> bool:
		var rank := client_race.progress.standings.find(host_seat)
		return not client_race.abilities.is_ready(host_seat) \
				and not client_ready_view.has_sign(host_seat) \
				and not client_hud.is_ready_shown(rank), 6.0)
	_ulti_button(host).ulti = false
	assert_true(cleared, "ready icons disappear on client when host fires ulti")


func test_remote_duel_projectiles_sync_ammo_and_resolve_hit_on_both_pcs() -> void:
	_pick_character(HOST_SETTINGS, "duelliste")
	_pick_character(CLIENT_SETTINGS, "fonceur")
	var host := _session(HOST_SETTINGS)
	var client := _session(CLIENT_SETTINGS)
	if not await _start_item_race(host, client):
		return
	var host_race := host.race_manager
	var client_race := client.race_manager
	var host_seat := host.player_index
	var client_seat := client.player_index
	_place_ulti_kart(host, 52.0)
	_place_ulti_kart(client, 60.0)
	await wait_physics_frames(12)

	host_race.abilities.fill(host_seat, 1.0)
	_ulti_button(host).ulti = true
	var started: bool = await wait_until(func() -> bool:
		return host_race.powers.is_isolated(host_seat) and client_race.powers.is_isolated(client_seat), 6.0)
	_ulti_button(host).ulti = false
	assert_true(started, "duel starts on both PCs")
	assert_eq(IsolationEffect.ammo_of(client.kart), 3, "client sees initial 3 duel shots")

	# Give host a shield: even with rear aim held, the leading client's duel
	# shot still aims automatically back at the host, breaks the shield, and
	# syncs the spent round without ending the duel.
	host_race.powers.fire(host_seat, preload("res://items/objets/bouclier.tres"))
	var client_buttons := _ulti_button(client)
	client_buttons.rear = true
	client_buttons.item = true
	var spent: bool = await wait_until(func() -> bool:
		return IsolationEffect.ammo_of(client.kart) == 2 and not host_race.powers.is_protected(host_seat), 6.0)
	client_buttons.item = false
	client_buttons.rear = false
	assert_true(spent, "client duel shot aims toward host even with rear held, consumes shield, and syncs ammo")
	assert_true(host_race.powers.is_isolated(host_seat), "shielded hit keeps duel active")

	_ulti_button(host).item = true
	var won: bool = await wait_until(func() -> bool:
		return not host_race.powers.is_isolated(host_seat) \
				and not client_race.powers.is_isolated(client_seat) \
				and client.kart.levers().speed_factor < 1.0, 6.0)
	_ulti_button(host).item = false
	assert_true(won, "host duel hit ends duel immediately and slows remote loser")
