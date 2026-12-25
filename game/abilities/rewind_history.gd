class_name RewindHistory
extends RefCounted
## A fixed ring of start-of-tick driving states for one rewind carrier.

const DELAY: int = 3 * Simulation.TICK_RATE
## The current tick is recorded before the power reads the oldest one.
const CAPACITY: int = DELAY + 1

class Point:
	var tick: int
	var state: KartState
	var distance: float
	var route: int
	var gates: int


var mishap_tick: int = -1
var _points: Array[Point] = []


func _init() -> void:
	_points.resize(CAPACITY)


func remember(race: RaceManager, index: int) -> void:
	var cell := race.tick % CAPACITY
	var point := _points[cell]
	if point == null:
		point = Point.new()
		point.state = KartState.new()
		_points[cell] = point
	point.tick = race.tick
	point.distance = race.track_distance(index)
	point.route = race.track_route(index)
	point.gates = race.progress.driven_gates(index) if race.progress != null else 0
	var live := race.karts[index].state
	var saved := point.state
	saved.transform = live.transform
	saved.velocity = live.velocity
	saved.steer = live.steer
	saved.grounded = live.grounded
	saved.air_ticks = live.air_ticks
	saved.drift_direction = live.drift_direction
	saved.drift_charge = live.drift_charge
	saved.drift_button_ticks = live.drift_button_ticks
	saved.boost_ticks = live.boost_ticks
	saved.spin_ticks = live.spin_ticks
	saved.slipstream_ticks = live.slipstream_ticks


func at(tick: int) -> Point:
	if tick < 0:
		return null
	var point := _points[tick % CAPACITY]
	return point if point != null and point.tick == tick else null
