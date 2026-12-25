class_name NetKartState
extends RefCounted
## The part of a kart's state sent by its driver.

# Tick (u32), entry count (u8), then fixed-size entries, all little-endian.
const HEADER_BYTES: int = 5
const ENTRY_BYTES: int = 114

class Packet extends RefCounted:
	var tick: int
	var states: Dictionary[int, NetKartState] = {}

var position: Vector3 = Vector3.ZERO
var orientation: Quaternion = Quaternion.IDENTITY
var velocity: Vector3 = Vector3.ZERO
var steer: float = 0.0
var grounded: bool = false
var drift_direction: int = 0
var drift_charge: float = 0.0
var boost_ticks: int = 0
var spin_ticks: int = 0
var gates_passed: int = 0
var highest_gates_passed: int = 0
var race_distance: float = 0.0
var lap_start_time: float = 0.0
var last_lap_time: float = -1.0
var best_lap_time: float = -1.0
var driving := KartInput.new()
var racing: bool = false
var rewind_tick: int = 0
var warp_tick: int = 0


static func from_kart_state(state: KartState) -> NetKartState:
	var snapshot := NetKartState.new()
	snapshot.position = state.transform.origin
	snapshot.orientation = state.transform.basis.get_rotation_quaternion()
	snapshot.velocity = state.velocity
	snapshot.steer = state.steer
	snapshot.grounded = state.grounded
	snapshot.drift_direction = state.drift_direction
	snapshot.drift_charge = state.drift_charge
	snapshot.boost_ticks = state.boost_ticks
	snapshot.spin_ticks = state.spin_ticks
	return snapshot


func apply_to(state: KartState) -> void:
	state.transform = Transform3D(Basis(orientation), position)
	state.velocity = velocity
	state.steer = steer
	state.grounded = grounded
	state.drift_direction = drift_direction
	state.drift_charge = drift_charge
	state.boost_ticks = boost_ticks
	state.spin_ticks = spin_ticks


func copy() -> NetKartState:
	var snapshot := NetKartState.new()
	snapshot.position = position
	snapshot.orientation = orientation
	snapshot.velocity = velocity
	snapshot.steer = steer
	snapshot.grounded = grounded
	snapshot.drift_direction = drift_direction
	snapshot.drift_charge = drift_charge
	snapshot.boost_ticks = boost_ticks
	snapshot.spin_ticks = spin_ticks
	snapshot.gates_passed = gates_passed
	snapshot.highest_gates_passed = highest_gates_passed
	snapshot.race_distance = race_distance
	snapshot.lap_start_time = lap_start_time
	snapshot.last_lap_time = last_lap_time
	snapshot.best_lap_time = best_lap_time
	snapshot.driving = driving
	snapshot.racing = racing
	snapshot.rewind_tick = rewind_tick
	snapshot.warp_tick = warp_tick
	return snapshot


static func encode(tick: int, states: Dictionary[int, NetKartState]) -> PackedByteArray:
	var stream := StreamPeerBuffer.new()
	stream.put_u32(tick)
	stream.put_u8(states.size())
	for slot: int in states:
		var snapshot := states[slot]
		stream.put_u8(slot)
		# Bits 0-1 encode the drift direction (-1 to 1), then grounded, drift input, racing and look_back.
		stream.put_u8((snapshot.drift_direction + 1) | (4 if snapshot.grounded else 0)
				| (8 if snapshot.driving.drift else 0) | (16 if snapshot.racing else 0)
				| (32 if snapshot.driving.look_back else 0))
		_write_vector(stream, snapshot.position)
		stream.put_float(snapshot.orientation.x)
		stream.put_float(snapshot.orientation.y)
		stream.put_float(snapshot.orientation.z)
		stream.put_float(snapshot.orientation.w)
		_write_vector(stream, snapshot.velocity)
		stream.put_float(snapshot.steer)
		stream.put_float(snapshot.drift_charge)
		stream.put_u32(snapshot.boost_ticks)
		stream.put_u32(snapshot.spin_ticks)
		stream.put_u32(snapshot.gates_passed)
		stream.put_u32(snapshot.highest_gates_passed)
		stream.put_float(snapshot.race_distance)
		stream.put_double(snapshot.lap_start_time)
		stream.put_double(snapshot.last_lap_time)
		stream.put_double(snapshot.best_lap_time)
		stream.put_float(snapshot.driving.throttle)
		stream.put_float(snapshot.driving.brake)
		stream.put_float(snapshot.driving.steer)
		stream.put_u32(snapshot.rewind_tick)
		stream.put_u32(snapshot.warp_tick)
	return stream.data_array


## A null result rejects the whole packet, before any seat is updated.
static func decode(data: PackedByteArray) -> Packet:
	if data.size() < HEADER_BYTES:
		return null
	var count := int(data[4])
	if count == 0 or count > RaceSession.KART_COUNT or data.size() != HEADER_BYTES + count * ENTRY_BYTES:
		return null
	var stream := StreamPeerBuffer.new()
	stream.data_array = data
	var packet := Packet.new()
	packet.tick = stream.get_u32()
	stream.get_u8()
	for _entry: int in count:
		var slot := stream.get_u8()
		var flags := stream.get_u8()
		if slot >= RaceSession.KART_COUNT or packet.states.has(slot) or flags > 63 or (flags & 3) == 3:
			return null
		var snapshot := NetKartState.new()
		snapshot.grounded = (flags & 4) != 0
		snapshot.drift_direction = (flags & 3) - 1
		snapshot.position = _read_vector(stream)
		snapshot.orientation = Quaternion(stream.get_float(), stream.get_float(), stream.get_float(),
				stream.get_float())
		snapshot.velocity = _read_vector(stream)
		snapshot.steer = stream.get_float()
		snapshot.drift_charge = stream.get_float()
		snapshot.boost_ticks = stream.get_u32()
		snapshot.spin_ticks = stream.get_u32()
		snapshot.gates_passed = stream.get_u32()
		snapshot.highest_gates_passed = stream.get_u32()
		snapshot.race_distance = stream.get_float()
		snapshot.lap_start_time = stream.get_double()
		snapshot.last_lap_time = stream.get_double()
		snapshot.best_lap_time = stream.get_double()
		var throttle := stream.get_float()
		var brake := stream.get_float()
		var steer := stream.get_float()
		snapshot.rewind_tick = stream.get_u32()
		snapshot.warp_tick = stream.get_u32()
		if not snapshot.position.is_finite() or not snapshot.orientation.is_normalized() \
				or not snapshot.velocity.is_finite() or not is_finite(snapshot.steer) \
				or not is_finite(snapshot.drift_charge) or not is_finite(snapshot.race_distance) \
				or snapshot.gates_passed > snapshot.highest_gates_passed or snapshot.rewind_tick > packet.tick \
				or snapshot.warp_tick > packet.tick \
				or not is_finite(snapshot.lap_start_time) or snapshot.lap_start_time < 0.0 \
				or not _valid_lap_time(snapshot.last_lap_time) or not _valid_lap_time(snapshot.best_lap_time) \
				or not (throttle >= 0.0 and throttle <= 1.0 and brake >= 0.0 and brake <= 1.0 \
					and steer >= -1.0 and steer <= 1.0):
			return null
		snapshot.driving = KartInput.create(throttle, brake, steer, (flags & 8) != 0,
				false, false, false, (flags & 32) != 0)
		snapshot.racing = (flags & 16) != 0
		packet.states[slot] = snapshot
	return packet


static func _valid_lap_time(time: float) -> bool:
	return time == -1.0 or (is_finite(time) and time >= 0.0)


static func _write_vector(stream: StreamPeerBuffer, value: Vector3) -> void:
	stream.put_float(value.x)
	stream.put_float(value.y)
	stream.put_float(value.z)


static func _read_vector(stream: StreamPeerBuffer) -> Vector3:
	return Vector3(stream.get_float(), stream.get_float(), stream.get_float())
