extends SceneTree
## Deux salles ENet sur la boucle locale, avec le temps de simulation injecté.

const SESSION := preload("res://ui/race_session.tscn")
const BOMB: ItemDef = preload("res://items/objets/bombe.tres")
const PORT: int = 34724
const JUMP_METRES: float = 1.5
const PROFILES: Array[Vector3i] = [
	Vector3i(0, 0, 0), Vector3i(60, 0, 0), Vector3i(120, 30, 3), Vector3i(200, 50, 5),
]


class BenchLatency extends NetLatencySim:
	var now_ms: int

	func enqueue(packet: NetLatencySim.Packet, _now_ms: int) -> void:
		super.enqueue(packet, now_ms)

	func take_ready(_now_ms: int) -> Array[NetLatencySim.Packet]:
		return super.take_ready(now_ms)


class Driver extends BotInputSource:
	var press_at: int = -1
	var fire_back: bool

	func poll(tick: int) -> KartInput:
		var input := super.poll(tick)
		input.use_item = tick == press_at
		input.aim_item_back = fire_back
		return input


class Shot extends RefCounted:
	var press: int = -1
	var effect: Array[int] = [-1, -1]
	var feedback: Array[int] = [0, 0]

	func observe(side: int, seat: int, race: RaceManager, tick: int) -> void:
		if press < 0 or effect[side] >= 0:
			return
		for hazard: RacePowers.Hazard in race.powers.hazards:
			if hazard.owner == seat and hazard.power == BOMB:
				effect[side] = tick - press + 1
				return

	func used(seat: int, item: ItemDef, owner: int, side: int) -> void:
		if seat == owner and item == BOMB and press >= 0:
			feedback[side] += 1


class Measurements extends RefCounted:
	var errors: float
	var worst: float
	var age: float
	var samples: int
	var jumps: int
	var motion_jumps: int
	var box_frames: int
	var hand_frames: int
	var world_frames: int
	var lap_frames: int
	var rank_frames: int
	var frames: int
	var last_displayed: Dictionary[int, Vector3] = {}
	var last_true: Dictionary[int, Vector3] = {}

	func pose(observer: RaceSession, driver: RaceSession, seat: int) -> void:
		var buffer := observer._net_kart_sync._buffers[seat]
		if buffer.latest() == null:
			return
		var actual := driver.karts[seat].state.transform.origin
		var shown := observer.karts[seat].state.transform.origin
		var error := actual.distance_to(shown)
		errors += error
		worst = maxf(worst, error)
		age += driver.race_manager.tick - buffer.read_tick
		samples += 1
		if last_displayed.has(seat) and shown.distance_to(last_displayed[seat]) > JUMP_METRES:
			jumps += 1
		if last_true.has(seat) and actual.distance_to(last_true[seat]) > JUMP_METRES:
			motion_jumps += 1
		last_displayed[seat] = shown
		last_true[seat] = actual

	func shared(host: RaceManager, guest: RaceManager) -> void:
		frames += 1
		for box: int in host.items.box_back_ticks.size():
			if host.items.is_box_there(box) != guest.items.is_box_there(box):
				box_frames += 1
				break
		if host.items.held != guest.items.held or host.items.uses_left != guest.items.uses_left:
			hand_frames += 1
		if _world_ids(host.powers) != _world_ids(guest.powers):
			world_frames += 1
		for seat: int in host.kart_count():
			if host.progress.current_lap(seat) != guest.progress.current_lap(seat):
				lap_frames += 1
				break
		if host.progress.standings != guest.progress.standings:
			rank_frames += 1

	static func _world_ids(powers: RacePowers) -> Array[int]:
		var ids: Array[int] = []
		for group: Array in [powers.hazards, powers.walls, powers.clouds, powers.hooks, powers.decoys, powers.rifts]:
			for element: RefCounted in group:
				ids.append(element.id)
		ids.sort()
		return ids


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	multiplayer_poll = false
	var port := PORT
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--port="):
			port = argument.trim_prefix("--port=").to_int()
	if port < 1 or port > 65535:
		push_error("Port du banc invalide.")
		quit(1)
		return
	print("Profil | m moyen/max | age ms | sauts affiches/reels | tours/rang | boites/mains/piste | tir hote H/C | tir client H/C | arrivees | verdict")
	var success := true
	for profile: Vector3i in PROFILES:
		success = await _measure(profile, port) and success
		if OS.get_cmdline_user_args().has("--local"):
			break
	quit(0 if success else 1)


func _session(side: String) -> RaceSession:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(640, 360)
	root.add_child(viewport)
	var session: RaceSession = SESSION.instantiate()
	session.platform_name = "Windows"
	session.touch_enabled = false
	session.kart_settings_path = "user://banc_reseau_absent.tres"
	session.camera_settings_path = "user://banc_reseau_absent.cfg"
	session.gauge_settings_path = session.kart_settings_path
	session.sound_settings_path = session.camera_settings_path
	session.quality_settings_path = session.camera_settings_path
	session.race_settings_path = "user://banc_reseau_%s_absent.cfg" % side
	viewport.add_child(session)
	session._ensure_lobby()
	return session


func _measure(profile: Vector3i, port: int) -> bool:
	var host := _session("hote")
	var guest := _session("client")
	var first := host.lobby_screen.lobby
	var second := guest.lobby_screen.lobby
	var outgoing := BenchLatency.new(4298)
	var incoming := BenchLatency.new(4299)
	first.latency = outgoing
	second.latency = incoming
	if first.host(port) != OK or second.join("127.0.0.1", port) != OK:
		push_error("Ouverture des salles du banc impossible sur le port %d." % port)
		host.get_parent().free()
		guest.get_parent().free()
		return false
	var join_deadline := Time.get_ticks_msec() + 5000
	while not second.admitted and Time.get_ticks_msec() < join_deadline:
		_poll_rooms(first, second)
		await process_frame
	if not second.admitted:
		push_error("Le client du banc n'a pas rejoint la salle.")
		host.get_parent().free()
		guest.get_parent().free()
		return false
	outgoing.settings = NetLatencySim.Settings.new(profile.x, profile.y, profile.z)
	incoming.settings = NetLatencySim.Settings.new(profile.x, profile.y, profile.z)
	first.settings.laps = 1
	first._rng.seed = 83
	for session: RaceSession in [host, guest]:
		session.lobby_screen.lobby.race_started.connect(func(_config: NetRaceConfig, _id: int) -> void:
			var race := session.race_manager
			race.stop()
			var driver := Driver.new(RaceSession.SKILLS[1])
			race.slots[session.player_index].input_source = driver
			driver.begin(race, session.player_index))
	first.launch()
	await physics_frame
	await physics_frame

	var host_race := host.race_manager
	var guest_race := guest.race_manager
	var host_seat := host.player_index
	var guest_seat: int = RaceSession.KART_COUNT - 1
	var host_shot := Shot.new()
	var guest_shot := Shot.new()
	var metrics := Measurements.new()
	var connected_shots := false
	var realtime := not OS.get_cmdline_user_args().has("--accelere")
	for tick: int in 60 * 105:
		if realtime:
			await physics_frame
		outgoing.now_ms = _milliseconds(tick)
		incoming.now_ms = outgoing.now_ms
		_poll_rooms(first, second)
		host_race.step()
		if not guest.network_race:
			continue
		# The scripted driver consults the bots' contact bookkeeping on replicated clouds.
		for cloud: RacePowers.Cloud in guest_race.powers.clouds:
			cloud.reached.resize(guest_race.kart_count())
		guest_race.step()
		if not connected_shots:
			_watch_shots(host_race, host_shot, guest_shot, host_seat, guest_seat, 0)
			_watch_shots(guest_race, host_shot, guest_shot, host_seat, guest_seat, 1)
			connected_shots = true
		if tick == 560:
			_give_bomb(host_race, host_seat)
			(host_race.slots[host_seat].input_source as Driver).press_at = host_race.tick
			host_shot.press = tick + 1
		if tick == 760:
			_give_bomb(host_race, guest_seat)
			var driver := guest_race.slots[guest_seat].input_source as Driver
			driver.press_at = guest_race.tick + 24
			driver.fire_back = true
			guest_shot.press = tick + 25
		host_shot.observe(0, host_seat, host_race, tick)
		host_shot.observe(1, host_seat, guest_race, tick)
		guest_shot.observe(0, guest_seat, host_race, tick)
		guest_shot.observe(1, guest_seat, guest_race, tick)
		if host_race.is_racing() and guest_race.is_racing():
			for seat: int in host_race.kart_count():
				if seat == guest_seat:
					metrics.pose(host, guest, seat)
				else:
					metrics.pose(guest, host, seat)
			metrics.shared(host_race, guest_race)
		if host_race.phase == RaceManager.Phase.FINISHED and guest_race.phase == RaceManager.Phase.FINISHED:
			break
	var arrivals := host_race.progress.finish_order.size()
	var same := arrivals == RaceSession.KART_COUNT and guest_race.phase == RaceManager.Phase.FINISHED \
			and host_race.progress.gates_passed == guest_race.progress.gates_passed \
			and host_race.progress.finish_times == guest_race.progress.finish_times \
			and host_race.progress.finish_order == guest_race.progress.finish_order \
			and host_race.progress.standings == guest_race.progress.standings
	print("%d/%d/%d | %.3f/%.3f | %.1f | %d/%d | %d/%d sur %d | %d/%d/%d | %d/%d | %d/%d | %d | %s" % [
		profile.x, profile.y, profile.z, metrics.errors / maxf(1, metrics.samples), metrics.worst,
		metrics.age * 1000.0 * Simulation.DT / maxf(1, metrics.samples), metrics.jumps, metrics.motion_jumps,
		metrics.lap_frames, metrics.rank_frames, metrics.frames, metrics.box_frames, metrics.hand_frames, metrics.world_frames,
		_milliseconds(host_shot.effect[0]), _milliseconds(host_shot.effect[1]),
		_milliseconds(guest_shot.effect[0]), _milliseconds(guest_shot.effect[1]), arrivals, "identiques" if same else "DIFFERENTS",
	])
	var shots_ok := host_shot.feedback == [1, 1] and guest_shot.feedback == [1, 1] \
			and not host_shot.effect.has(-1) and not guest_shot.effect.has(-1)
	if not shots_ok:
		push_warning("Tirs du banc, annonces hôte %s, client %s." % [host_shot.feedback, guest_shot.feedback])
	first.leave()
	second.leave()
	host.get_parent().free()
	guest.get_parent().free()
	await process_frame
	return same and shots_ok


func _give_bomb(race: RaceManager, seat: int) -> void:
	race.items.held[seat] = BOMB
	race.items.uses_left[seat] = BOMB.uses
	race.items.ready_ticks[seat] = race.tick
	race.items.hand_changed.emit(seat)


func _watch_shots(race: RaceManager, host_shot: Shot, guest_shot: Shot,
		host_seat: int, guest_seat: int, side: int) -> void:
	race.items.item_used.connect(host_shot.used.bind(host_seat, side))
	race.items.item_used.connect(guest_shot.used.bind(guest_seat, side))


func _poll_rooms(first: NetLobby, second: NetLobby) -> void:
	for _pass: int in 2:
		first._api.poll()
		second._api.poll()


func _milliseconds(ticks: int) -> int:
	return roundi(ticks * Simulation.DT * 1000.0) if ticks >= 0 else -1
