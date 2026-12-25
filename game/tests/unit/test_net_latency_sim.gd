extends GutTest

const RELIABLE: MultiplayerPeer.TransferMode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
const UNRELIABLE: MultiplayerPeer.TransferMode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE


func _packet(number: int, mode: MultiplayerPeer.TransferMode,
		peer_id: int = 2, channel: int = 0) -> NetLatencySim.Packet:
	return NetLatencySim.Packet.new(PackedByteArray([number]), peer_id, mode, channel)


func _trace(seed_value: int) -> Dictionary[int, int]:
	var sim := NetLatencySim.new(seed_value)
	sim.settings = NetLatencySim.Settings.new(120, 30, 30)
	for number: int in 80:
		sim.enqueue(_packet(number, UNRELIABLE), 1000)
	assert_true(sim.take_ready(1089).is_empty())
	var delays: Dictionary[int, int] = {}
	for packet: NetLatencySim.Packet in sim.take_ready(1150):
		delays[packet.data[0]] = packet.due_ms - 1000
	return delays


func test_same_seed_repeats_jitter_and_losses() -> void:
	var trace := _trace(41)
	assert_eq(trace, _trace(41))
	assert_ne(trace, _trace(42))
	assert_between(trace.size(), 1, 79)
	var delays := trace.values()
	assert_gte(int(delays.min()), 90)
	assert_lte(int(delays.max()), 150)
	assert_ne(delays.min(), delays.max())


func test_zero_settings_keep_packets_and_order_at_the_injected_time() -> void:
	var sim := NetLatencySim.new(41)
	var a := _packet(1, UNRELIABLE)
	var b := _packet(2, RELIABLE)
	var c := _packet(3, UNRELIABLE)
	for packet: NetLatencySim.Packet in [a, b, c]:
		sim.enqueue(packet, 100)
	assert_true(sim.take_ready(99).is_empty())
	assert_eq(sim.take_ready(100), [a, b, c])
	assert_eq(b.channel, 0)
	assert_eq(b.peer_id, 2)
	assert_eq(b.data, PackedByteArray([2]))
	assert_false(sim.has_pending())


func test_reliable_loss_adds_retry_time_without_losing_or_reordering_packets() -> void:
	var sim := NetLatencySim.new(41)
	sim.settings = NetLatencySim.Settings.new(120, 0, 50)
	var sent: Array[NetLatencySim.Packet] = []
	for number: int in 80:
		var packet := _packet(number, RELIABLE)
		sim.enqueue(packet, 1000)
		sent.append(packet)
	var first := sim.take_ready(1120)
	var retried := sim.take_ready(1220)
	assert_gt(retried.size(), 0, "the seed triggers at least one simulated retransmission")
	first.append_array(retried)
	assert_eq(first, sent)
	assert_false(sim.has_pending())


func test_switching_off_keeps_the_reliable_order_by_recipient_and_channel() -> void:
	var sim := NetLatencySim.new(41)
	sim.settings = NetLatencySim.Settings.new(120)
	var queued := _packet(1, RELIABLE)
	sim.enqueue(queued, 100)
	sim.settings = NetLatencySim.Settings.new()
	var following := _packet(2, RELIABLE)
	var other_peer := _packet(3, RELIABLE, 3)
	var other_channel := _packet(4, RELIABLE, 2, 1)
	for packet: NetLatencySim.Packet in [following, other_peer, other_channel]:
		sim.enqueue(packet, 110)
	assert_eq(sim.take_ready(110), [other_peer, other_channel])
	assert_eq(sim.take_ready(220), [queued, following])
	sim.enqueue(queued, 230)
	sim.discard_peer(2)
	assert_false(sim.has_pending())


func test_command_line_bounds_settings_and_ignores_invalid_arguments() -> void:
	assert_null(NetLatencySim.command_line(PackedStringArray(["--latence=120,non,3"])))
	var settings := NetLatencySim.command_line(PackedStringArray(["--latence=120,30,3", "--latence=0"]))
	assert_eq(Vector3i(settings.delay_ms, settings.jitter_ms, settings.loss_percent), Vector3i(120, 30, 3))
	settings = NetLatencySim.command_line(PackedStringArray(["--latence=1000,-10,99"]))
	assert_eq(settings.delay_ms, NetLatencySim.MAX_DELAY_MS)
	assert_eq(settings.jitter_ms, 0)
	assert_eq(settings.loss_percent, NetLatencySim.MAX_LOSS_PERCENT)
	assert_false(NetLatencySim.Settings.new().is_active())
