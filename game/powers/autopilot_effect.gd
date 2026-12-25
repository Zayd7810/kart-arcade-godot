class_name AutopilotEffect
extends PowerEffect
## Autopilot brick (docs §5.3, lot 1 of items: the Rocket): for a while it
## lasts on the kart that used the power and takes over its commands
## (drive(), asked by the socket before the karts move: RacePowers.take_over).
## It drives the kart along the road it is on (the loop, or a fork's branch,
## TrackPath), keeping the place across the road the kart had (within
## EDGE_MARGIN of the edges), accelerator down, braking just enough for the
## bends ahead (the kart's own steering model, Kart._yaw_rate()). The item
## and ulti buttons stay the player's. It never steers round anything nor
## takes a shortcut: that is its price against a plain turbo. A hit ends it
## when ends_on_hit says so. With a BoostEffect beside it, a rocket; with a
## LeverEffect (weight), one that pushes the karts aside. Its commands are
## worked out from the kart and the track alone, nothing kept from one tick
## to the next: a replayed race gets the same.

## How long it lasts on the kart.
@export_range(0.1, 30.0, 0.05) var duration: float = 1.5
## Aims this far ahead along the road, plus LOOKAHEAD_TIME times its speed.
@export_range(1.0, 30.0, 0.5) var lookahead: float = 6.0

## Seconds of speed added to the lookahead.
const LOOKAHEAD_TIME: float = 0.45
## In a bend, it aims no further than this share of the bend's radius.
const BEND_REACH: float = 0.65
## Room kept between the kart's centre and the road's edges.
const EDGE_MARGIN: float = 2.0
## Share of the tyres' grip and brakes the autopilot counts on.
const GRIP_SHARE: float = 0.68
const BRAKE_SHARE: float = 0.8
## Bends are looked for this often (metres) up to the braking distance,
## STOP_RANGE at most.
const SAMPLE_STEP: float = 2.0
const STOP_RANGE: float = 120.0
## The ground's grip is read this often (metres), looking for it this far
## above and below the road.
const GROUND_STEP: float = 6.0
const GROUND_SEARCH: float = 1.5

var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	_ray.collision_mask = PhysicsLayers.WORLD
	_ray.hit_back_faces = false


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.add_lasting(index, power, self, Simulation.ticks(duration), index)


func takes_over() -> bool:
	return true


func drive(powers: RacePowers, index: int, input: KartInput) -> void:
	var race := powers.race
	var kart := race.karts[index]
	var stats := kart.stats
	var path := race.track.path
	var along := race.track_distance(index)
	var route := race.track_route(index)
	var position := kart.state.transform.origin
	var speed := kart.get_forward_speed()
	var half := maxf(race.track.definition.road_width * 0.5 - EDGE_MARGIN, 0.0)
	var offset := clampf(path.lateral_offset(position, along, route), -half, half)

	# Steering: a point ahead on the road, at the kart's place across it,
	# and the turn rate that curves the path onto it.
	var stretch := path.stretch_at(along, route)
	var reach := lookahead + LOOKAHEAD_TIME * maxf(speed, 0.0)
	# Nearer in a tight bend, so as not to cut across its inside.
	var bend := absf(path.curvature_at(along, route))
	if bend > 1e-4:
		reach = clampf(BEND_REACH / bend, lookahead, reach)
	var frame := path.frame_at(fposmod(along + reach / stretch, path.total_length), route)
	var target := frame.origin + frame.basis.x * offset
	var to_target := Vector3(target.x - position.x, 0.0, target.z - position.z)
	var forward := -kart.state.transform.basis.z
	var heading := atan2(forward.x, -forward.z)
	var alpha := wrapf(atan2(to_target.x, -to_target.z) - heading, -PI, PI)
	var levers := kart.levers()
	var wanted_rate := 2.0 * sin(alpha) / maxf(to_target.length(), 1.0) * maxf(absf(speed), 4.0)
	var full_rate := maxf(turn_rate_at(speed, stats, levers.grip_factor) * absf(levers.steer_factor), 0.1)

	input.steer = wanted_rate / full_rate * signf(levers.steer_factor if levers.steer_factor != 0.0 else 1.0)
	input.drift = false
	input.throttle = 0.0
	input.brake = 0.0
	var top := (stats.max_speed + (stats.boost_speed_bonus if kart.is_boosting() else 0.0)) * levers.speed_factor
	var wanted := _safe_speed(race, path, along, route, offset, speed, top, stats, levers)
	# A boost speeds the kart up unless it brakes: a touch of brake as soon
	# as it goes too fast.
	if speed > wanted:
		input.brake = clampf((speed - wanted) / 3.0, 0.15, 1.0)
	else:
		input.throttle = 1.0


## Fastest speed now that lets the kart, braking, take every bend within
## braking distance at offset `offset` of the road (its curvature there).
func _safe_speed(race: RaceManager, path: TrackPath, along: float, route: int, offset: float, speed: float, top: float,
		stats: KartStats, levers: KartLevers) -> float:
	var braking := stats.brake_deceleration * BRAKE_SHARE
	var range_ahead := minf(maxf(speed, 0.0) * maxf(speed, 0.0) / (2.0 * braking) + SAMPLE_STEP, STOP_RANGE)
	var stretch := path.stretch_at(along, route)
	var wanted := top
	var ahead := 0.0
	var ground := 1.0
	var space := race.track.get_world_3d().direct_space_state
	while ahead <= range_ahead:
		var distance := fposmod(along + ahead / stretch, path.total_length)
		if fmod(ahead, GROUND_STEP) < SAMPLE_STEP * 0.5:
			ground = _ground_grip(space, path.frame_at(distance, route), offset)
		var curvature := path.curvature_at(distance, route)
		if absf(curvature) > 1e-4:
			# Tighter on the inside of the bend; on the outside, counted as
			# on the centre line (the kart may be running wide already).
			var bend := absf(curvature) / maxf(1.0 - maxf(offset * curvature, 0.0), 0.2)
			var corner := corner_speed(bend, stats, levers.grip_factor * ground * GRIP_SHARE, top)
			wanted = minf(wanted, sqrt(corner * corner + 2.0 * braking * ahead))
		ahead += SAMPLE_STEP
	return wanted


## Grip of the ground `offset` metres across the road at `frame` (ice
## patches...), read on the body under it as the kart reads it
## (TrackSurface); 1 for plain road or nothing found.
func _ground_grip(space: PhysicsDirectSpaceState3D, frame: Transform3D, offset: float) -> float:
	var spot := frame.origin + frame.basis.x * offset
	_ray.from = spot + frame.basis.y * GROUND_SEARCH
	_ray.to = spot - frame.basis.y * GROUND_SEARCH
	var hit := space.intersect_ray(_ray)
	if hit.is_empty():
		return 1.0
	var body := hit["collider"] as TrackSurface
	return body.surface.grip_factor if body != null and body.surface != null else 1.0


## Fastest speed at which a bend of `curvature` (1/m) can be held with grip
## factor `grip`, at most `top`.
static func corner_speed(curvature: float, stats: KartStats, grip: float, top: float) -> float:
	if curvature < 1e-4:
		return top
	var low := 0.0
	var high := top
	for i: int in 24:
		var middle := (low + high) * 0.5
		if middle * curvature <= turn_rate_at(middle, stats, grip):
			low = middle
		else:
			high = middle
	return low


## Fastest the kart turns with grip at `speed`, in radians per second (the
## kart's own steering model, Kart._yaw_rate(), steering full).
static func turn_rate_at(speed: float, stats: KartStats, grip: float) -> float:
	var size := absf(speed)
	var low := clampf(size / stats.turn_full_speed, 0.0, 1.0)
	var high := lerpf(1.0, stats.high_speed_turn_factor, clampf(size / stats.max_speed, 0.0, 1.0))
	var rate := stats.turn_rate * low * high
	if size > 0.0:
		rate = minf(rate, stats.max_grip * grip / size)
	return rate
