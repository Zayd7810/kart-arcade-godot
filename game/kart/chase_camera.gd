class_name ChaseCamera
extends Camera3D
## Camera following a kart from behind and above. Cosmetic: it runs on the
## display frame rate, reads the kart's interpolated transform, and never
## touches the simulation. It smooths the camera-to-kart offset rather than
## its world position so speed adds no lag in normal driving, pulls back
## smoothly during boosts (BOOST_PULLBACK), and widens its field of view with
## forward speed (SPEED_FOV_BONUS) and boosts (BOOST_FOV_BONUS). By default it
## turns with the kart's motion rather than its nose, so drifts swing the kart
## under the camera instead of the view; follows_motion off makes it stick to
## the nose.
## It never goes through the track: when the road or a wall stands between
## the kart and where it would be, it comes in closer, in front of it, and it
## keeps out of the pendulums' balls (read-only queries: nothing of the race
## changes).
## The exported values are the player's camera settings (settings menu).

const LOOK_AHEAD: float = 4.0
const LOOK_HEIGHT: float = 1.0
## How fast the camera catches up with its offset, per second.
const FOLLOW_RATE: float = 9.0
## Extra distance behind the kart during a boost, in metres (before scale zoom).
const BOOST_PULLBACK: float = 1.8
## How fast boost pullback eases in and out, per second.
const BOOST_PULLBACK_RATE: float = 3.0
## Extra field of view at full forward speed, in degrees.
const SPEED_FOV_BONUS: float = 6.0
## Extra field of view during a boost, in degrees.
const BOOST_FOV_BONUS: float = 10.0
## Beyond this gap the camera jumps instead of flying (respawn, restart).
const SNAP_DISTANCE: float = 25.0
## Point above the kart (along its own up) that the camera must always see.
const PIVOT_HEIGHT: float = 1.0
## Gap kept between the camera and what it would otherwise pass into.
const CLEARANCE: float = 0.3
## The camera never comes closer to that point than this.
const MIN_ARM: float = 1.0
## Part of the road's tilt used for position, aim and roll on holding banks.
const BANK_FOLLOW: float = 0.65

## True: follow where the kart goes. False: follow where its nose points.
@export var follows_motion: bool = true
@export_range(3.0, 14.0, 0.1) var distance: float = 6.5
@export_range(0.5, 8.0, 0.1) var height: float = 2.6
## Field of view in degrees, outside boosts.
@export_range(50.0, 100.0, 1.0) var base_fov: float = 70.0
## How fast the camera turns to follow the kart, per second.
@export_range(1.0, 20.0, 0.5) var turn_rate: float = 5.0

var target: Kart
## The track supplies pendulums and banked stretches that hold karts.
var track: Track:
	set(value):
		track = value
		_has_holding_banks = false
		if track != null and track.definition != null:
			_has_holding_banks = track.definition.segments.any(_can_follow_bank)
			for branch: TrackBranch in track.definition.branches:
				_has_holding_banks = _has_holding_banks or branch.segments.any(_can_follow_bank)

var _has_holding_banks: bool = false
var _direction := Vector3.FORWARD
var _offset := Vector3.ZERO
var _snap_pending: bool = true
var _scale_zoom: float = 1.0
var _boost_pullback: float = 0.0
var looking_back: bool = false
var _was_looking_back: bool = false


func _ready() -> void:
	# Moved every displayed frame, so the engine must not interpolate it.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = base_fov
	current = true


## Jump straight behind the kart on the next frame.
func snap() -> void:
	_snap_pending = true


func _process(delta: float) -> void:
	if target == null:
		return
	var kart := target.get_global_transform_interpolated()
	var nose := kart.basis.z if looking_back else -kart.basis.z
	var aim := Vector3(nose.x, 0.0, nose.z)
	var motion := Vector3(target.state.velocity.x, 0.0, target.state.velocity.z)
	if not looking_back and follows_motion and motion.length() > 4.0 and motion.dot(aim) > 0.0:
		aim = aim.normalized().slerp(motion.normalized(), 0.6)
	if aim.length_squared() < 1e-6:
		aim = _direction
	aim = aim.normalized()

	var up := _view_up(kart.origin)
	var scale_y := KartVisual.target_scale(target).y
	var zoom_scale := clampf(scale_y, 0.65, 1.0) if ShrinkEffect.on_kart(target) != null else maxf(scale_y, 1.0)
	var wanted_zoom := lerpf(1.0, zoom_scale, 0.5)
	var wanted_pullback: float = BOOST_PULLBACK if target.is_boosting() else 0.0
	if _snap_pending or looking_back != _was_looking_back:
		_scale_zoom = wanted_zoom
		_boost_pullback = wanted_pullback
	else:
		_scale_zoom = lerpf(_scale_zoom, wanted_zoom, 1.0 - exp(-6.0 * delta))
		_boost_pullback = lerpf(_boost_pullback, wanted_pullback, 1.0 - exp(-BOOST_PULLBACK_RATE * delta))
	var dist := (distance + _boost_pullback) * _scale_zoom
	var h := height * _scale_zoom
	var wanted_offset := -aim * dist + up * h
	var wanted := kart.origin + wanted_offset
	if _snap_pending or looking_back != _was_looking_back or global_position.distance_to(wanted) > SNAP_DISTANCE:
		_direction = aim
		_offset = wanted_offset
		global_position = wanted
		_snap_pending = false
		_was_looking_back = looking_back
	else:
		_direction = _direction.slerp(aim, 1.0 - exp(-turn_rate * delta)).normalized()
		wanted_offset = -_direction * dist + up * h
		_offset = _offset.lerp(wanted_offset, 1.0 - exp(-FOLLOW_RATE * delta))
		global_position = kart.origin + _offset
	global_position = clear_view(kart.origin + kart.basis.y.normalized() * (PIVOT_HEIGHT * _scale_zoom),
			global_position)
	_offset = global_position - kart.origin
	look_at(kart.origin + _direction * LOOK_AHEAD + up * (LOOK_HEIGHT * _scale_zoom), up)
	var max_speed: float = target.stats.max_speed if target.stats != null else 0.0
	var speed_share: float = clampf(target.state.velocity.dot(nose.normalized()) / max_speed, 0.0, 1.0) if max_speed > 0.0 else 0.0
	var wanted_fov: float = base_fov + SPEED_FOV_BONUS * speed_share + (BOOST_FOV_BONUS if target.is_boosting() else 0.0)
	fov = lerpf(fov, wanted_fov, 1.0 - exp(-4.0 * delta))


static func _can_follow_bank(segment: TrackSegment) -> bool:
	return segment.stick and not segment.is_loop()


## Use the road's bank, independent of how the kart is turning. The helix
## keeps its level view, as do ordinary roads.
func _view_up(position: Vector3) -> Vector3:
	if not _has_holding_banks or not is_instance_valid(track) or track.path == null:
		return Vector3.UP
	var route := track.path
	var place := route.locate(position)
	var along := place[0]
	if place[1] > 0.0:
		route = route.branches[int(place[1]) - 1]
		along = route.closest_distance(position)
	var segment := route.segment_at(along)
	if not route.holds(segment) or route.is_loop(segment):
		return Vector3.UP
	return Vector3.UP.slerp(route.frame_at(along).basis.y, BANK_FOLLOW)


## Where the camera goes instead of `wanted` so that it shows `pivot`
## through nothing of the track: out of any pendulum ball (pushed straight
## out of it, CLEARANCE beyond its surface: the ball swings by too fast to
## come in front of it), then, on the line from `pivot`, CLEARANCE short of
## the first road or wall in the way, MIN_ARM from `pivot` at the least.
## `wanted` itself when the view is clear.
func clear_view(pivot: Vector3, wanted: Vector3) -> Vector3:
	var place := wanted
	if track != null and is_instance_valid(track):
		for i: int in track.definition.obstacles.size():
			place = _out_of_ball(place, pivot, track.ball_centre(i), track.definition.obstacles[i].ball_radius)
	var arm := place - pivot
	var length := arm.length()
	if length <= MIN_ARM:
		return place
	var along := arm / length
	var world := get_world_3d()
	if world == null:
		return place
	var query := PhysicsRayQueryParameters3D.create(pivot, place + along * CLEARANCE, PhysicsLayers.WORLD)
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return place
	var free := minf(length, pivot.distance_to(hit["position"]) - CLEARANCE)
	return pivot + along * maxf(free, MIN_ARM)


## `place` moved straight out of the ball of `radius` at `centre` when it is
## in it or nearer than CLEARANCE; `place` itself otherwise, or when the ball
## is on the kart (`pivot` in it: it is hitting the kart, nothing to avoid).
static func _out_of_ball(place: Vector3, pivot: Vector3, centre: Vector3, radius: float) -> Vector3:
	var reach := radius + CLEARANCE
	if pivot.distance_squared_to(centre) <= radius * radius:
		return place
	var away := place - centre
	if away.length_squared() >= reach * reach:
		return place
	if away.length_squared() < 1e-6:
		away = pivot - centre
	return centre + away.normalized() * reach
