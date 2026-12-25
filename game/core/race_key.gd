class_name RaceKey
extends RefCounted
## The single key and its gate. All deadlines use the race's physics tick.

signal taken(slot: int)
signal dropped(where: Vector3)
signal opened(where: Vector3)
signal used(slot: int)
signal passed(slot: int)

const OPEN_TICKS: int = 2 * Simulation.TICK_RATE
const DROP_TICKS: int = 5 * Simulation.TICK_RATE
const RETURN_TICKS: int = 10 * Simulation.TICK_RATE
const APPROACH: float = 20.0
const PICKUP_RADIUS: float = 2.2
const WALL_HEIGHT: float = 3.2

var carrier: int = -1
var carrier_lap: int = -1
var home: Vector3
var position: Vector3
var ground_until: int = -1
var return_at: int = -1
var opened_until: int = -1
var approaching: bool = false
var gate_frame: Transform3D
var gate_width: float
var enabled: bool:
	get:
		return is_instance_valid(_wall)

var _wall: TrackSurface
var _dropper: int = -1
var _drop_tick: int = -1
var _appeared_at: int = -1


func begin(track: Track, active: bool) -> void:
	clear()
	if not active or track.definition.portal == null or not track.definition.has_shortcut():
		return
	var specification := track.definition.portal
	var path := track.path
	var key_frame := path.frame_at(specification.key_distance)
	home = key_frame * Vector3(specification.key_offset, 0.8, 0.0)
	position = home
	var entrance := path.frame_at(track.definition.shortcut_from).origin
	var exit := path.frame_at(track.definition.shortcut_to).origin
	var direction := (exit - entrance).normalized()
	var across := direction.cross(Vector3.UP).normalized()
	gate_frame = Transform3D(Basis(across, Vector3.UP, -direction),
			entrance + direction * specification.gate_distance)
	gate_width = specification.gate_width
	_wall = TrackSurface.new()
	_wall.name = "Portail"
	_wall.transform = gate_frame
	var shape := BoxShape3D.new()
	shape.size = Vector3(gate_width, WALL_HEIGHT, 0.65)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = WALL_HEIGHT * 0.5
	_wall.add_child(collision)
	track.add_child(_wall)


func clear() -> void:
	if is_instance_valid(_wall):
		_wall.free()
	_wall = null
	carrier = -1
	carrier_lap = -1
	ground_until = -1
	return_at = -1
	opened_until = -1
	approaching = false
	_dropper = -1
	_drop_tick = -1
	_appeared_at = -1


func is_open(tick: int) -> bool:
	return enabled and (approaching or tick < opened_until)


func seconds_left(tick: int) -> int:
	return ceili(float(maxi(0, opened_until - tick)) / Simulation.TICK_RATE)


func is_available() -> bool:
	return enabled and carrier < 0 and return_at < 0


func can_take(race: RaceManager, slot: int) -> bool:
	return is_available() and not race.progress.is_out(slot) \
			and race.progress.has_started(slot) and race.progress.places[slot] != 1


func distance_to_gate(where: Vector3) -> float:
	return gate_frame.basis.z.dot(where - gate_frame.origin)


func across_gate(where: Vector3) -> float:
	return gate_frame.basis.x.dot(where - gate_frame.origin)


## Run before motion so the physical wall is open for the approach.
func prepare(race: RaceManager) -> void:
	if not enabled or not race.is_racing():
		return
	if carrier >= 0 and (race.progress.is_out(carrier)
			or race.progress.current_lap(carrier) != carrier_lap):
		consume(race.tick)
	if (return_at >= 0 and race.tick >= return_at) \
			or (ground_until >= 0 and race.tick >= ground_until):
		return_at = -1
		ground_until = -1
		_dropper = -1
		position = home
		_appeared_at = race.tick
	var was_open := is_open(race.tick)
	approaching = false
	if carrier >= 0:
		var state := race.karts[carrier].state
		var point := state.transform.origin
		var remaining := distance_to_gate(point)
		var heading := -state.transform.basis.z
		var forwards := -gate_frame.basis.z
		var advance := heading.dot(forwards)
		if remaining >= 0.0 and remaining <= APPROACH and advance > 0.5:
			var predicted := point + heading * remaining / advance
			approaching = absf(across_gate(point)) <= gate_width * 0.65 \
					and absf(across_gate(predicted)) <= gate_width * 0.5
	_sync_wall(race.tick)
	if approaching and not was_open:
		opened.emit(gate_frame.origin)


## Book the shortcut through an open gate before RaceProgress counts road gates.
func check_passages(race: RaceManager, before: PackedVector3Array) -> void:
	if not is_open(race.tick):
		return
	for slot: int in race.karts.size():
		if race.progress.is_out(slot):
			continue
		var from := before[slot]
		var to := race.karts[slot].state.transform.origin
		if from.distance_squared_to(to) > RaceProgress.MAX_MOVE * RaceProgress.MAX_MOVE:
			continue
		if _crosses_gate(from, to):
			race.progress.book_portal_pass(slot, race.tick)
			if slot == carrier:
				opened_until = race.tick + OPEN_TICKS + 1
				consume(race.tick)
				used.emit(slot)
			passed.emit(slot)


## Check the driven motion, using the updated standings for pickup.
func update(race: RaceManager, before: PackedVector3Array) -> void:
	if carrier >= 0 and (race.progress.is_out(carrier)
			or race.progress.current_lap(carrier) != carrier_lap):
		consume(race.tick)
	if not race.is_racing() or not is_available():
		return
	for slot: int in race.karts.size():
		if not can_take(race, slot) or (slot == _dropper and race.tick == _drop_tick):
			continue
		var from := before[slot]
		var to := race.karts[slot].state.transform.origin
		if from.distance_squared_to(to) > RaceProgress.MAX_MOVE * RaceProgress.MAX_MOVE:
			continue
		var closest := Geometry3D.get_closest_point_to_segment(position, from, to)
		if closest.distance_squared_to(position) <= PICKUP_RADIUS * PICKUP_RADIUS:
			carrier = slot
			carrier_lap = race.progress.current_lap(slot)
			ground_until = -1
			_dropper = -1
			taken.emit(slot)
			return


func _crosses_gate(from: Vector3, to: Vector3) -> bool:
	var a := distance_to_gate(from)
	var b := distance_to_gate(to)
	if a <= 0.0 or b > 0.0:
		return false
	var crossing := from.lerp(to, a / (a - b))
	return absf(across_gate(crossing)) <= gate_width * 0.5 \
			and absf(crossing.y - gate_frame.origin.y) <= WALL_HEIGHT


func drop(race: RaceManager, slot: int) -> void:
	if not enabled or slot != carrier or not race.is_racing():
		return
	var pose := race.karts[slot].state.transform
	position = pose.origin + pose.basis.x * (PICKUP_RADIUS + 0.5)
	var query := PhysicsRayQueryParameters3D.create(position + Vector3.UP * 1.0,
			position + Vector3.DOWN * 8.0, PhysicsLayers.WORLD)
	var hit := _wall.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var floor_point: Vector3 = hit["position"]
		position = floor_point + Vector3.UP * 0.55
	carrier = -1
	carrier_lap = -1
	approaching = false
	ground_until = race.tick + DROP_TICKS
	_dropper = slot
	_drop_tick = race.tick
	dropped.emit(position)


func consume(tick: int) -> void:
	carrier = -1
	carrier_lap = -1
	approaching = false
	return_at = tick + RETURN_TICKS


func arrival_scale(tick: int) -> float:
	return clampf(float(tick - _appeared_at) / 18.0, 0.12, 1.0) if _appeared_at >= 0 else 1.0


func fingerprint() -> Array:
	return [carrier, carrier_lap, position, ground_until, return_at, opened_until,
			approaching, _dropper, _drop_tick, _appeared_at]


func _sync_wall(tick: int) -> void:
	var layer := 0 if is_open(tick) else PhysicsLayers.WORLD
	if _wall.collision_layer != layer:
		_wall.collision_layer = layer
