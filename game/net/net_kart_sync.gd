class_name NetKartSync
extends Node
## Sends the karts driven here and presents the others on the local physics tick.

const SEND_INTERVAL_TICKS: int = 2
const PING_INTERVAL_TICKS: int = Simulation.TICK_RATE
const RECOVERY_CONTACT_TICKS: int = 2

var finish_delay_ticks: int = NetLobby.FINISH_DELAY_TICKS

var _race: RaceManager
var _lobby: NetLobby
var _is_host: bool
var _bot_skill: BotSkill
var _ready_sent: bool = false
var _local_slots: Array[int] = []
var _local_positions: Dictionary[int, Vector3] = {}
var _warp_ticks: Dictionary[int, int] = {}
var _buffers: Dictionary[int, RemoteKartBuffer] = {}
var _items: NetItemSync
var _ping_ticks: Dictionary[int, float] = {}
var _answered_at: Dictionary[int, int] = {}


func setup(race: RaceManager, lobby: NetLobby, local_peer_id: int, bot_skill: BotSkill) -> void:
	_race = race
	_lobby = lobby
	_is_host = local_peer_id == NetLobby.HOST_ID
	_bot_skill = bot_skill
	var mask := PackedByteArray()
	mask.resize(race.kart_count())
	for slot: PlayerSlot in race.slots:
		if slot.kind == PlayerSlot.Kind.REMOTE or (slot.kind == PlayerSlot.Kind.BOT and not _is_host):
			mask[slot.index] = 1
			_buffers[slot.index] = RemoteKartBuffer.new()
		else:
			_local_slots.append(slot.index)
	race.driven_elsewhere = mask
	race.wait_for_host_results = not _is_host
	race.tick_processed.connect(_on_tick_processed)
	race.kart_finished.connect(_on_kart_finished)
	if _is_host:
		race.race_finished.connect(_on_race_finished)
		lobby.kart_finish_reported.connect(_on_kart_finish_received)
	else:
		lobby.kart_finish_announced.connect(_on_kart_finish_received)
		lobby.race_results_received.connect(_on_race_results_received)
		lobby.finish_countdown_started.connect(_on_finish_countdown_started)
	lobby.countdown_started.connect(_on_countdown_started)
	lobby.race_seat_taken_over.connect(_on_race_seat_taken_over)
	lobby.kart_states_received.connect(_on_kart_states_received)
	lobby.race_pong.connect(_on_race_pong)
	_items = NetItemSync.new()
	add_child(_items)
	_items.setup(race, lobby, _is_host, _latest_snapshot)
	race.powers.remote_input = _remote_input
	if _is_host:
		race.abilities.remote_rewind_point = _remote_rewind_point


func _on_kart_states_received(sender_id: int, data: PackedByteArray) -> void:
	var packet := NetKartState.decode(data)
	if packet == null:
		return
	if _is_host:
		var slot := _lobby.race_seat(sender_id)
		if not _buffers.has(slot) or packet.states.size() != 1 or not packet.states.has(slot):
			return
		if _receive_snapshot(slot, packet.tick, packet.states[slot]):
			_lobby.relay_kart_states(sender_id, data)
	else:
		for slot: int in packet.states:
			if _buffers.has(slot) and (slot == _lobby.race_seat(sender_id) \
					or (sender_id == NetLobby.HOST_ID and _race.slots[slot].kind == PlayerSlot.Kind.BOT)):
				_receive_snapshot(slot, packet.tick, packet.states[slot])


func _receive_snapshot(slot: int, tick: int, snapshot: NetKartState) -> bool:
	var buffer := _buffers[slot]
	var previous := buffer.latest()
	if _is_host and _race.abilities.needs_rewind_history(slot):
		buffer.history_ticks = RewindHistory.DELAY + RemoteKartBuffer.HISTORY_TICKS
	if not buffer.receive(tick, snapshot, _race.tick):
		return false
	if _is_host and snapshot.rewind_tick > 0 and (previous == null or snapshot.rewind_tick > previous.rewind_tick):
		_race.abilities.on_rewound(slot)
	_race.receive_kart_progress(slot, snapshot.gates_passed, snapshot.highest_gates_passed,
			snapshot.race_distance, snapshot.last_lap_time, snapshot.best_lap_time, snapshot.lap_start_time)
	return true


func _on_tick_processed(tick: int) -> void:
	if not _ready_sent and _lobby.in_race:
		_ready_sent = true
		_lobby.send_race_ready(_race.race_seed)
	if tick % PING_INTERVAL_TICKS == 0:
		_lobby.probe_race_ping(tick)
		_update_ping_display(tick)
	for slot: int in _buffers:
		var buffer := _buffers[slot]
		var snapshot := buffer.sample(tick)
		if snapshot == null:
			continue
		_present_snapshot(slot, snapshot, buffer.jumped)
		if buffer.contact_uncertain:
			for local_slot: int in _local_slots:
				_items.hold_contacts(slot, local_slot, RECOVERY_CONTACT_TICKS)
	for slot: int in _local_slots:
		var position := _race.karts[slot].state.transform.origin
		if _local_positions.has(slot) \
				and _local_positions[slot].distance_to(position) > RemoteKartBuffer.TELEPORT_DISTANCE:
			_warp_ticks[slot] = tick
		_local_positions[slot] = position
	if tick % SEND_INTERVAL_TICKS == 0 and _lobby.in_race:
		var states: Dictionary[int, NetKartState] = {}
		var progress := _race.progress
		for slot: int in _local_slots:
			var snapshot := NetKartState.from_kart_state(_race.karts[slot].state)
			snapshot.gates_passed = progress.driven_gates(slot)
			snapshot.highest_gates_passed = progress.highest_gates_passed[slot]
			snapshot.race_distance = progress.race_distances[slot]
			snapshot.lap_start_time = progress.lap_start_times[slot]
			snapshot.last_lap_time = progress.last_lap_times[slot]
			snapshot.best_lap_time = progress.best_lap_times[slot]
			snapshot.driving = _race.get_input(slot)
			snapshot.racing = _race.is_racing()
			snapshot.rewind_tick = _items.last_rewind_tick() if not _is_host else 0
			snapshot.warp_tick = _warp_ticks.get(slot, 0)
			states[slot] = snapshot
		_lobby.send_kart_states(NetKartState.encode(tick, states))


	var host_buffer := _buffers.get(_lobby.race_seat(NetLobby.HOST_ID)) as RemoteKartBuffer
	var host_rtt: float = _ping_ticks.get(NetLobby.HOST_ID, 0.0) if _ping_is_fresh(NetLobby.HOST_ID, tick) else 0.0
	_items.step(tick, host_buffer, host_rtt * 0.5)


func _on_race_pong(peer_id: int, sent_tick: int) -> void:
	var elapsed := _race.tick - sent_tick
	if sent_tick % PING_INTERVAL_TICKS != 0 or elapsed < 0 or elapsed > 2 * PING_INTERVAL_TICKS \
			or sent_tick <= _answered_at.get(peer_id, -1):
		return
	_answered_at[peer_id] = sent_tick
	_ping_ticks[peer_id] = lerpf(_ping_ticks.get(peer_id, float(elapsed)), elapsed, 0.25)
	_update_ping_display(_race.tick)


func _ping_is_fresh(peer_id: int, tick: int) -> bool:
	return _answered_at.has(peer_id) and tick - _answered_at[peer_id] <= 4 * PING_INTERVAL_TICKS


func _update_ping_display(tick: int) -> void:
	var worst := -1.0
	for peer_id: int in _ping_ticks:
		if _lobby.race_seat(peer_id) >= 0 and _ping_is_fresh(peer_id, tick):
			worst = maxf(worst, _ping_ticks[peer_id])
	_lobby.race_ping_ms = roundi(worst * 1000.0 * Simulation.DT) if worst >= 0.0 else -1


func _present_snapshot(slot: int, snapshot: NetKartState, jumped: bool) -> void:
	var state := _race.karts[slot].capture_state()
	snapshot.apply_to(state)
	_race.present_remote_pose(slot, state, jumped)


func _on_race_seat_taken_over(seat: int) -> void:
	var slot := _race.slots[seat]
	if slot.kind != PlayerSlot.Kind.REMOTE:
		return
	if _is_host:
		var snapshot := _latest_snapshot(seat)
		if snapshot != null:
			_present_snapshot(seat, snapshot, true)
			# The last snapshot can arrive even if the reliable finish was lost.
			var progress := _race.progress
			var final_gate := progress.laps * progress.checkpoints.count() + 1
			if progress.gates_passed[seat] == final_gate and progress.best_lap_times[seat] >= 0.0 \
					and progress.best_lap_times[seat] <= progress.lap_start_times[seat]:
				_race.receive_kart_finish(seat, progress.lap_start_times[seat], progress.best_lap_times[seat])
		_buffers.erase(seat)
		_race.take_over_remote_kart(seat, _bot_skill)
		_local_slots.append(seat)
	else:
		_buffers[seat] = RemoteKartBuffer.new()
	slot.kind = PlayerSlot.Kind.BOT
	slot.display_name += " (bot)"


func _latest_snapshot(slot: int) -> NetKartState:
	return _buffers[slot].latest() if _buffers.has(slot) else null


func _remote_input(slot: int) -> KartInput:
	var snapshot := _latest_snapshot(slot)
	return snapshot.driving if snapshot != null else KartInput.new()


func _remote_rewind_point(slot: int) -> RewindHistory.Point:
	var snapshot := _buffers[slot].rewind_preview()
	if snapshot == null or not snapshot.grounded:
		return null
	var point := RewindHistory.Point.new()
	point.state = KartState.new()
	snapshot.apply_to(point.state)
	return point


func _on_countdown_started() -> void:
	_race.start_countdown()


func _on_kart_finished(slot: int) -> void:
	var progress := _race.progress
	if _is_host or not _race.is_driven_elsewhere(slot):
		_lobby.send_finish(_race.race_seed, slot, progress.finish_times[slot], progress.best_lap_times[slot])
	if _is_host and _race.slots[slot].kind != PlayerSlot.Kind.BOT and not progress.all_finished() \
			and _race.start_finish_countdown(finish_delay_ticks):
		_lobby.send_finish_countdown(_race.race_seed, finish_delay_ticks)


func _on_finish_countdown_started(ticks: int) -> void:
	_race.start_finish_countdown(ticks)


func _on_kart_finish_received(slot: int, time: float, best_lap: float) -> void:
	_race.receive_kart_finish(slot, time, best_lap)


func _on_race_finished() -> void:
	_lobby.send_race_results(_race.race_seed, _race.progress)


func _on_race_results_received(times: PackedFloat64Array, best_laps: PackedFloat64Array,
		final_standings: PackedInt32Array, arrivals: PackedInt32Array) -> void:
	_race.receive_race_results(times, best_laps, final_standings, arrivals)
