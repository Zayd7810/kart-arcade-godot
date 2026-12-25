class_name KartState
extends RefCounted
## Everything that carries over from one tick to the next for one kart. Equal
## states fed equal inputs on the same track give equal next states on the
## same machine: that is what replays check (step 6), and what the network
## will send to correct a kart (after the prototype).

var transform: Transform3D = Transform3D.IDENTITY
var velocity: Vector3 = Vector3.ZERO
## Steering actually applied, -1 (left) to 1 (right), smoothed from the input.
var steer: float = 0.0
var grounded: bool = false
var air_ticks: int = 0
## -1 left, 1 right, 0 when not drifting.
var drift_direction: int = 0
var drift_charge: float = 0.0
## Ticks the drift button has been held, 0 once released.
var drift_button_ticks: int = 0
var boost_ticks: int = 0
## Ticks left spinning out after a hit (items): the driver has no control.
var spin_ticks: int = 0
## Ticks spent in a leading kart's slipstream, raised by the referee and decayed
## outside; drives Slipstream levers cleanly through state.
var slipstream_ticks: int = 0
## Effects of items and ultis under way on the kart (RacePowers), in the
## order they came.
var effects: Array[RunningEffect] = []


func copy() -> KartState:
	return KartState.from_array(to_array())


## Flat form, for exact comparisons and, later, the network.
func to_array() -> Array:
	var running: Array = []
	for effect: RunningEffect in effects:
		running.append(effect.to_array())
	return [transform, velocity, steer, grounded, air_ticks, drift_direction,
			drift_charge, drift_button_ticks, boost_ticks, spin_ticks, running,
			slipstream_ticks]


static func from_array(data: Array) -> KartState:
	assert(data.size() == 12, "KartState.from_array expects 12 values")
	var restored := KartState.new()
	restored.transform = data[0]
	restored.velocity = data[1]
	restored.steer = data[2]
	restored.grounded = data[3]
	restored.air_ticks = data[4]
	restored.drift_direction = data[5]
	restored.drift_charge = data[6]
	restored.drift_button_ticks = data[7]
	restored.boost_ticks = data[8]
	restored.spin_ticks = data[9]
	var running: Array = data[10]
	for effect: Array in running:
		restored.effects.append(RunningEffect.from_array(effect))
	restored.slipstream_ticks = data[11]
	return restored


func equals(other: KartState) -> bool:
	return other != null and to_array() == other.to_array()
