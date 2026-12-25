class_name NetItemSync
extends Node
## Reliable decisions for hands, kart effects and feedback. World poses are sampled separately.

var _race: RaceManager
var _lobby: NetLobby
var _host: bool
var _latest_snapshot: Callable
var _world := NetItemWorld.new()
enum Request { FIRE, FIRE_BACK, ULTI, INCIDENT }
const GAUGE_SEND_INTERVAL: int = 6
const SWAP_CONTACT_TICKS: int = RemoteKartBuffer.DELAY_TICKS + RemoteKartBuffer.MAX_EXTRAPOLATION_TICKS
var _last_request: Dictionary[Vector2i, int] = {}
var _requests: Array[Vector3i] = []
var _ulti_requests: Array[int] = []
var _inbox: Array[Array] = []
var _delayed: Array[Array] = []
var _world_keys: Array[Vector2i] = []
var _last_gauges := PackedFloat64Array()
var _pending_rewinds: Dictionary[int, Array] = {}
var _last_rewind_tick: int = 0


func setup(race: RaceManager, lobby: NetLobby, host: bool, latest_snapshot: Callable) -> void:
	_race = race
	_lobby = lobby
	_host = host
	_latest_snapshot = latest_snapshot
	race.items.authoritative = host
	race.powers.authoritative = host
	race.abilities.authoritative = host
	race.kart_respawned.connect(_on_respawn)
	if host:
		race.items.run_requested_uses = _use_requested_items
		race.abilities.run_requested_uses = _use_requested_ultis
		race.powers.with_driver_pose = _with_latest_pose
		lobby.item_use_requested.connect(_queue_use)
		lobby.ulti_use_requested.connect(_queue_ulti)
		lobby.item_incident_reported.connect(_queue_incident)
		lobby.rewind_reported.connect(_on_rewind_reported)
		_connect_announcements()
	else:
		race.items.request_use = lobby.request_item_use
		race.abilities.request_use = lobby.request_ulti_use
		lobby.ulti_gauges_received.connect(race.abilities.receive_gauges)
		lobby.item_event_received.connect(_queue_event)
		lobby.item_world_received.connect(_receive_world)
		race.powers.marked_track_impact.connect(_on_track_impact)
		race.abilities.mini_turbo_earned.connect(_on_mini_turbo)
		race.abilities.put_back.connect(_on_put_back)


func _exit_tree() -> void:
	_race.items.authoritative = true
	_race.items.run_requested_uses = Callable()
	_race.items.request_use = Callable()
	_race.powers.authoritative = true
	_race.powers.with_driver_pose = Callable()
	_race.powers.remote_input = Callable()
	_race.powers.remote_world_tick = -1.0
	_race.abilities.authoritative = true
	_race.abilities.request_use = Callable()
	_race.abilities.run_requested_uses = Callable()
	_race.abilities.remote_rewind_point = Callable()
	_race.swapped_contacts_until.clear()
	if not _host and _lobby.ulti_gauges_received.is_connected(_race.abilities.receive_gauges):
		_lobby.ulti_gauges_received.disconnect(_race.abilities.receive_gauges)


func step(tick: int, host_buffer: RemoteKartBuffer, host_transit_ticks: float) -> void:
	for pair: Vector2i in _race.swapped_contacts_until.keys():
		if _race.swapped_contacts_until[pair] <= tick:
			_race.swapped_contacts_until.erase(pair)
	if _host:
		if _lobby.in_race and tick % NetKartSync.SEND_INTERVAL_TICKS == 0 and _race.powers.is_active():
			_send_world(tick)
		if tick % GAUGE_SEND_INTERVAL == 0 and _race.abilities.is_active():
			_send_gauges()
		return
	if not _race.powers.is_active():
		return
	var has_host_clock := host_buffer != null and host_buffer.latest() != null
	var estimated_host_tick := host_buffer.sender_tick(tick) + roundi(host_transit_ticks) if has_host_clock else 0
	for event: Array in _inbox:
		var kind: int = event[1]
		var data: Array = event[2]
		var age := maxi(0, estimated_host_tick - event[0]) if has_host_clock else 0
		if kind <= NetItemWire.Event.KART or kind in [NetItemWire.Event.CLONE_BOX,
				NetItemWire.Event.ULTI, NetItemWire.Event.SWAPPED] \
				or (kind in [NetItemWire.Event.HIT, NetItemWire.Event.STOPPED, NetItemWire.Event.REACHED] \
					and not _race.is_driven_elsewhere(data[0])):
			_play_event(kind, data, age)
		else:
			_delayed.append(event)
	_inbox.clear()
	if host_buffer == null or host_buffer.read_tick < 0.0:
		return
	var lead := clampf(host_transit_ticks - 1.0, 0.0,
			host_buffer.delay_ticks + RemoteKartBuffer.MAX_EXTRAPOLATION_TICKS)
	var world_tick := maxf(_race.powers.remote_world_tick, host_buffer.read_tick + lead)
	_world.present(world_tick, _race.powers)
	while not _delayed.is_empty() and _delayed[0][0] < world_tick:
		var event: Array = _delayed.pop_front()
		_play_event(event[1], event[2])


func _send_world(tick: int) -> void:
	var rows := NetItemWorld.capture(_race.powers)
	var keys: Array[Vector2i] = []
	for row: Array in rows:
		keys.append(Vector2i(row[0], row[1]))
	_lobby.send_item_world(tick, rows, keys != _world_keys)
	_world_keys = keys


func _queue_use(seat: int, tick: int, aim_back: bool) -> void:
	_queue_request(seat, tick, Request.FIRE_BACK if aim_back else Request.FIRE)


func _queue_ulti(seat: int, tick: int) -> void:
	_queue_request(seat, tick, Request.ULTI)


func _queue_incident(seat: int, tick: int, incident: NetItemWire.Incident) -> void:
	_queue_request(seat, tick, Request.INCIDENT, incident)


func _queue_request(seat: int, tick: int, request: Request, incident: int = -1) -> void:
	var kind := Request.FIRE if request == Request.FIRE_BACK else request
	var key := Vector2i(seat, kind if incident < 0 else Request.size() + incident)
	if tick <= _last_request.get(key, -1) or _requests.size() + _ulti_requests.size() >= 4 * _race.kart_count():
		return
	_last_request[key] = tick
	if request == Request.ULTI:
		_ulti_requests.append(seat)
	else:
		_requests.append(Vector3i(seat, request, incident))


func _use_requested_items() -> void:
	for request: Vector3i in _requests:
		var seat := request.x
		if not _race.is_driven_elsewhere(seat):
			continue
		match request.y:
			Request.FIRE, Request.FIRE_BACK:
				_with_latest_pose(seat, _race.items.use_item.bind(seat, request.y == Request.FIRE_BACK))
			Request.INCIDENT:
				_apply_incident(seat, request.z)
	_requests.clear()


func _use_requested_ultis() -> void:
	for seat: int in _ulti_requests:
		_with_latest_pose(seat, _race.abilities.use_ulti.bind(seat))
	_ulti_requests.clear()


func _with_latest_pose(seat: int, action: Callable) -> void:
	var snapshot: NetKartState = _latest_snapshot.call(seat)
	if snapshot != null:
		var pose := _race.karts[seat].capture_state()
		snapshot.apply_to(pose)
		_race.with_remote_pose(seat, pose, action)


func _apply_incident(seat: int, incident: int) -> void:
	match incident:
		NetItemWire.Incident.TRACK_IMPACT:
			_race.powers.track_impact(seat)
		NetItemWire.Incident.RESPAWN:
			_race.powers.clear_effects_on_remote_respawn(seat)
			_on_kart_operation(seat, RacePowers.KartAction.RESPAWN, [])
		NetItemWire.Incident.PUT_BACK:
			_race.abilities.on_put_back(seat)
		_:
			var level := incident - NetItemWire.Incident.MINI_TURBO_1 + 1
			_race.abilities.fill(seat, _race.abilities.rules().mini_turbo(level))


func _on_mini_turbo(seat: int, level: int) -> void:
	_lobby.report_item_incident(seat, _race.tick, NetItemWire.Incident.MINI_TURBO_1 + level - 1)


func _on_put_back(seat: int) -> void:
	_lobby.report_item_incident(seat, _race.tick, NetItemWire.Incident.PUT_BACK)


func _on_track_impact(seat: int) -> void:
	_lobby.report_item_incident(seat, _race.tick, NetItemWire.Incident.TRACK_IMPACT)


func _on_respawn(seat: int) -> void:
	if _host:
		_on_kart_operation(seat, RacePowers.KartAction.RESPAWN, [])
	elif not _race.is_driven_elsewhere(seat):
		_lobby.report_item_incident(seat, _race.tick, NetItemWire.Incident.RESPAWN)


func _queue_event(tick: int, kind: int, data: Array) -> void:
	_inbox.append([tick, kind, data])


func _receive_world(tick: int, rows: Array) -> void:
	_world.receive(tick, rows, _race.track.path)


func _send(kind: NetItemWire.Event, args: Array) -> void:
	_lobby.send_item_event(_race.tick, kind, args)


func _connect_announcements() -> void:
	var items := _race.items
	items.box_taken.connect(_on_box_taken)
	items.clone_box_taken.connect(_on_clone_box_taken)
	items.hand_changed.connect(_send_hand)
	items.item_ready.connect(_on_item_signal.bind(NetItemWire.Event.READY))
	items.item_used.connect(_on_item_signal.bind(NetItemWire.Event.USED))
	items.item_stolen.connect(_on_item_stolen)
	items.steal_failed.connect(_on_seat_pair.bind(NetItemWire.Event.STEAL_FAILED))
	var powers := _race.powers
	powers.kart_operation.connect(_on_kart_operation)
	powers.kart_hit.connect(_on_seat_pair.bind(NetItemWire.Event.HIT))
	powers.strike_stopped.connect(_on_seat_pair.bind(NetItemWire.Event.STOPPED))
	powers.kart_reached.connect(_on_kart_reached)
	powers.hazard_exploded.connect(_on_hazard_signal.bind(NetItemWire.Event.EXPLODED))
	powers.hazard_bounced.connect(_on_hazard_signal.bind(NetItemWire.Event.BOUNCED))
	powers.kart_teleported.connect(_on_teleported)
	powers.kart_swapped.connect(_on_swapped)
	powers.swap_blocked.connect(_on_swap_blocked)
	powers.swap_cancelled.connect(_on_swap_cancelled)
	powers.kart_rewound.connect(_on_rewound)
	powers.isolation_started.connect(_on_duel.bind(NetItemWire.Event.ISOLATION_STARTED))
	powers.isolation_ended.connect(_on_duel.bind(NetItemWire.Event.ISOLATION_ENDED))
	powers.duel_shot_fired.connect(_on_duel_shot_fired)
	powers.potato_warning.connect(_on_spot.bind(NetItemWire.Event.POTATO_WARNING))
	powers.potato_exploded.connect(_on_spot.bind(NetItemWire.Event.POTATO_EXPLODED))
	powers.flash_exploded.connect(_on_flash_exploded)
	_race.abilities.gauge_filled.connect(_on_gauge_filled)
	_race.abilities.ulti_used.connect(_on_ulti_used)


func _send_gauges() -> void:
	var values := _race.abilities.gauges
	if values != _last_gauges:
		_last_gauges = values.duplicate()
		_lobby.send_ulti_gauges(values)


func _on_gauge_filled(_seat: int) -> void:
	_send_gauges()


func _on_ulti_used(seat: int, power: PowerDef) -> void:
	_send_gauges()
	_send(NetItemWire.Event.ULTI, [seat, power.resource_path])


func _on_box_taken(seat: int, box: int) -> void:
	_send_hand(seat)
	_send(NetItemWire.Event.BOX, [seat, box, maxi(0, _race.items.box_back_ticks[box] - _race.tick)])


func _on_clone_box_taken(box: int) -> void:
	_send(NetItemWire.Event.CLONE_BOX, [box, maxi(0, _race.items.box_back_ticks[box] - _race.tick)])


func _send_hand(seat: int) -> void:
	var items := _race.items
	var item := items.held[seat]
	_send(NetItemWire.Event.HAND, [seat, item.resource_path if item != null else "",
		items.uses_left[seat], maxi(0, items.ready_ticks[seat] - _race.tick) if item != null else 0])


func _on_item_signal(seat: int, item: ItemDef, kind: NetItemWire.Event) -> void:
	_send(kind, [seat, item.resource_path])


func _on_item_stolen(victim: int, thief: int, item: ItemDef) -> void:
	_send(NetItemWire.Event.STOLEN, [victim, thief, item.resource_path])


func _on_seat_pair(first: int, second: int, kind: NetItemWire.Event) -> void:
	_send(kind, [first, second])


func _on_kart_reached(victim: int, source: int, power: PowerDef) -> void:
	_send(NetItemWire.Event.REACHED, [victim, source, power.resource_path])


func _on_hazard_signal(hazard: RacePowers.Hazard, kind: NetItemWire.Event) -> void:
	_send(kind, [NetItemWorld.hazard_row(hazard)])


func _on_teleported(seat: int, from: Transform3D, to: Transform3D, color: Color) -> void:
	_send(NetItemWire.Event.TELEPORTED, [seat, from, to, color])


func _on_swapped(caster: int, target: int, caster_from: Transform3D, target_from: Transform3D, color: Color) -> void:
	_hold_swapped_pair(caster, target)
	_send(NetItemWire.Event.SWAPPED, [caster, target, caster_from, target_from, color])


func _hold_swapped_pair(first: int, second: int) -> void:
	if _race.is_driven_elsewhere(first) or _race.is_driven_elsewhere(second):
		hold_contacts(first, second, SWAP_CONTACT_TICKS)


func hold_contacts(first: int, second: int, ticks: int) -> void:
	var pair := Vector2i(mini(first, second), maxi(first, second))
	var held_until := _race.swapped_contacts_until.get(pair, 0) as int
	_race.swapped_contacts_until[pair] = maxi(held_until, _race.tick + ticks)


func _on_swap_blocked(caster: int, target: int, shielded: bool) -> void:
	_send(NetItemWire.Event.SWAP_BLOCKED, [caster, target, shielded])


func _on_swap_cancelled(caster: int, target: int, by_ghost: bool) -> void:
	_send(NetItemWire.Event.SWAP_CANCELLED, [caster, target, by_ghost])


func _on_rewound(victim: int, source: int, from: Transform3D, to: Transform3D, power: PowerDef) -> void:
	_send(NetItemWire.Event.REWOUND, [victim, source, from, to, power.resource_path])


func _on_rewind_reported(seat: int, order: int, from: Transform3D, to: Transform3D) -> void:
	var pending: Array = _pending_rewinds.get(seat, [])
	if not _race.abilities.is_active() or pending.is_empty() or order != pending[0]:
		return
	_pending_rewinds.erase(seat)
	if _race.tick - order > RewindHistory.DELAY:
		return
	RewindEffect.show_rewind(_race.powers, seat, pending[1], pending[2], from, to)


func _on_duel(first: int, second: int, power: PowerDef, kind: NetItemWire.Event) -> void:
	_send(kind, [first, second, power.resource_path])


func _on_duel_shot_fired(seat: int, power: PowerDef) -> void:
	_send(NetItemWire.Event.DUEL_SHOT, [seat, power.resource_path])


func _on_spot(spot: Vector3, kind: NetItemWire.Event) -> void:
	_send(kind, [spot])


func _on_flash_exploded(where: Vector3, color: Color) -> void:
	_send(NetItemWire.Event.FLASH_EXPLODED, [where, color])


func _on_kart_operation(seat: int, action: RacePowers.KartAction, args: Array) -> void:
	if action == RacePowers.KartAction.BOOST and not _race.is_driven_elsewhere(seat):
		return
	if action in [RacePowers.KartAction.KEEP_EFFECT, RacePowers.KartAction.END_EFFECT, RacePowers.KartAction.REPEAT]:
		var power: PowerDef = args[0]
		var effect: PowerEffect = args[1]
		args = [power.resource_path, NetItemWire.brick_index(power, effect)] + args.slice(2)
	elif action == RacePowers.KartAction.REWIND:
		var pending: Array = _pending_rewinds.get(seat, [])
		if not pending.is_empty() and pending[0] == _race.tick:
			return
		var power: PowerDef = args[1]
		_pending_rewinds[seat] = [_race.tick, args[0], power]
		args = [args[0], power.resource_path, NetItemWire.brick_index(power, args[2]), _race.tick]
	_send(NetItemWire.Event.KART, [seat, action, args])


func _play_event(kind: int, data: Array, age: int = 0) -> void:
	var items := _race.items
	var powers := _race.powers
	match kind:
		NetItemWire.Event.BOX:
			var box: int = data[1]
			if box < items.box_back_ticks.size():
				items.box_back_ticks[box] = _race.tick + maxi(0, data[2] - age)
				items.box_taken.emit(data[0], box)
		NetItemWire.Event.CLONE_BOX:
			var box: int = data[0]
			if box < items.box_back_ticks.size():
				items.box_back_ticks[box] = _race.tick + maxi(0, data[1] - age)
		NetItemWire.Event.HAND:
			var seat: int = data[0]
			items.held[seat] = NetRaceConfig.read_item(data[1])
			items.uses_left[seat] = data[2]
			items.ready_ticks[seat] = _race.tick + maxi(0, data[3] - age)
		NetItemWire.Event.READY:
			items.ready_ticks[data[0]] = _race.tick
			items.item_ready.emit(data[0], NetRaceConfig.read_item(data[1]))
		NetItemWire.Event.USED:
			items.item_used.emit(data[0], NetRaceConfig.read_item(data[1]))
		NetItemWire.Event.STOLEN:
			items.item_stolen.emit(data[0], data[1], NetRaceConfig.read_item(data[2]))
		NetItemWire.Event.STEAL_FAILED:
			items.steal_failed.emit(data[0], data[1])
		NetItemWire.Event.KART:
			_play_operation(data[0], data[1], data[2])
		NetItemWire.Event.HIT:
			powers.kart_hit.emit(data[0], data[1])
		NetItemWire.Event.STOPPED:
			powers.strike_stopped.emit(data[0], data[1])
		NetItemWire.Event.REACHED:
			powers.kart_reached.emit(data[0], data[1], NetRaceConfig.read_power(data[2]))
		NetItemWire.Event.EXPLODED:
			powers.hazard_exploded.emit(NetItemWorld.unpack_hazard(data[0]))
		NetItemWire.Event.BOUNCED:
			powers.hazard_bounced.emit(NetItemWorld.unpack_hazard(data[0]))
		NetItemWire.Event.TELEPORTED:
			powers.kart_teleported.emit(data[0], data[1], data[2], data[3])
		NetItemWire.Event.POTATO_WARNING:
			powers.potato_warning.emit(data[0])
		NetItemWire.Event.POTATO_EXPLODED:
			powers.potato_exploded.emit(data[0])
		NetItemWire.Event.FLASH_EXPLODED:
			powers.flash_exploded.emit(data[0], data[1])
		NetItemWire.Event.ULTI:
			_race.abilities.ulti_used.emit(data[0], NetRaceConfig.read_power(data[1]))
		NetItemWire.Event.SWAPPED:
			_hold_swapped_pair(data[0], data[1])
			powers.kart_swapped.emit(data[0], data[1], data[2], data[3], data[4])
		NetItemWire.Event.SWAP_BLOCKED:
			powers.swap_blocked.emit(data[0], data[1], data[2])
		NetItemWire.Event.SWAP_CANCELLED:
			powers.swap_cancelled.emit(data[0], data[1], data[2])
		NetItemWire.Event.REWOUND:
			powers.kart_rewound.emit(data[0], data[1], data[2], data[3], NetRaceConfig.read_power(data[4]))
		NetItemWire.Event.ISOLATION_STARTED:
			powers.isolation_started.emit(data[0], data[1], NetRaceConfig.read_power(data[2]))
		NetItemWire.Event.ISOLATION_ENDED:
			powers.isolation_ended.emit(data[0], data[1], NetRaceConfig.read_power(data[2]))
		NetItemWire.Event.DUEL_SHOT:
			powers.duel_shot_fired.emit(data[0], NetRaceConfig.read_power(data[1]))


func _play_operation(seat: int, action: int, args: Array) -> void:
	var powers := _race.powers
	var driven_here := not _race.is_driven_elsewhere(seat)
	match action:
		RacePowers.KartAction.BOOST:
			if driven_here:
				powers.boost_kart(seat, args[0])
		RacePowers.KartAction.SPIN:
			if driven_here:
				powers.spin_kart(seat, args[0])
			else:
				# The displayed spin itself comes from the driver's snapshots.
				for running: RunningEffect in _race.karts[seat].state.effects.duplicate():
					if running.ends_on_hit():
						powers.end_effect(seat, running)
		RacePowers.KartAction.CONTACT:
			if driven_here:
				powers.move_with_contact(seat, args[0], args[1])
		RacePowers.KartAction.TELEPORT:
			if driven_here and args[4] <= _race.track.path.branches.size():
				powers.teleport_kart(seat, args[0], args[1], args[2], args[3], args[4])
		RacePowers.KartAction.KEEP_EFFECT, RacePowers.KartAction.END_EFFECT:
			_play_lasting(seat, action, args)
		RacePowers.KartAction.RESPAWN:
			if not driven_here:
				powers.clear_effects_on_remote_respawn(seat)
		RacePowers.KartAction.CHARGE:
			powers.start_charge(seat, NetRaceConfig.read_power(args[0]), args[1])
		RacePowers.KartAction.REPEAT:
			powers.start_repeat(seat, NetRaceConfig.read_power(args[0]), NetItemWire.brick(args[0], args[1]), args[2])
		RacePowers.KartAction.REWIND:
			if driven_here and not _race.progress.has_finished(seat):
				_rewind_here(seat, args)


func _rewind_here(seat: int, args: Array) -> void:
	var effect := NetItemWire.brick(args[1], args[2]) as RewindEffect
	# The order arrives between ticks. The driver's ring still holds the point.
	var point := effect.landing(_race.powers, seat)
	if point == null:
		return
	var from := _race.karts[seat].state.transform
	_race.rewind_kart(seat, point)
	_last_rewind_tick = _race.tick
	_lobby.report_rewind(seat, args[3], from, point.state.transform)


func last_rewind_tick() -> int:
	return _last_rewind_tick


func _play_lasting(seat: int, action: int, args: Array) -> void:
	var power := NetRaceConfig.read_power(args[0])
	var effect := NetItemWire.brick(args[0], args[1])
	var powers := _race.powers
	for running: RunningEffect in _race.karts[seat].state.effects:
		if running.kind != RunningEffect.Kind.LASTING or running.effect != effect:
			continue
		if action == RacePowers.KartAction.END_EFFECT or args[5]:
			powers.end_effect(seat, running)
			break
		else:
			running.ticks_left = maxi(running.ticks_left, args[2])
			running.source = args[3]
			running.count = args[4]
			return
	if action == RacePowers.KartAction.KEEP_EFFECT:
		var running := RunningEffect.create(RunningEffect.Kind.LASTING, power, effect, args[2], args[3])
		running.count = args[4]
		powers.start_lasting(seat, running)
