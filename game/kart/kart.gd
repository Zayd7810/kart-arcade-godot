class_name Kart
extends CharacterBody3D
## Hand-written arcade driving (docs §4.4). The kart is kinematic: each tick,
## its own code turns a KartInput into motion. The physics engine only answers
## two questions: where is the ground (four rays), and what does the chassis
## hit when it moves (move_and_collide). The kart never reads devices, never
## draws random numbers and never uses the frame delta, so the same inputs from
## the same state give the same motion on the same machine.
##
## Everything that carries over between ticks lives in `state`, so it can be
## captured and restored (replay checks now, network correction later).
## Besides its own tick, only the referee changes it: place(), add_boost(),
## spin_out() (hit by an item), apply_contact() (karts pushing each other,
## resolved by KartContacts rather than the physics engine), and the effects
## of items and ultis under way (add_effect(), remove_effect(): RacePowers
## adds them and counts them down). The kart itself only reads the driving
## levers those effects set (KartLevers), every tick: no brick ever touches
## the driving.
## The kart builds its own collision box from `stats`: scenes that add visuals
## must not add another collision shape.
##
## Gravity always pulls down the world. A road that holds (TrackSurface.sticky,
## from TrackSegment.stick: loops, walls) is judged against the kart's own up
## rather than the world's, the kart lies flat on it and its motion turns with
## it; the road then holds it against its weight only as hard as its speed
## allows (_stick_hold, the one place of that rule). Elsewhere, nothing of
## this runs.

const DEFAULT_STATS: KartStats = preload("res://kart/stats/equilibre.tres")
const DEFAULT_SURFACE: SurfaceDef = preload("res://tracks/surfaces/route.tres")
## Most sliding steps per tick when the chassis hits something.
const MAX_SLIDES: int = 4
## Below this forward speed, the brake reverses instead of braking.
const STOP_SPEED: float = 0.5
## Stick deflection needed to pick a drift side.
const DRIFT_STEER_THRESHOLD: float = 0.3
## A drift ends, without mini-turbo, below this share of drift_min_speed.
const DRIFT_KEEP_SPEED_RATIO: float = 0.6
## How far the rays sit inside the chassis corners (sideways, lengthwise).
const RAY_INSET := Vector2(0.1, 0.15)
## Below this tilt (radians) the kart snaps to the ground normal. Rotating by
## less would hit float32 precision limits in Godot's vector maths.
const MIN_TILT: float = 1e-4
## On a road that holds, the motion turns with the kart only for tilts up to
## this per tick (radians): a smooth road bends that little at any speed.
const MAX_FOLLOW_TILT: float = 0.5

@export var stats: KartStats

var state := KartState.new()
## Goes up each time apply_stats() runs.
var stats_revision: int = 0
## Level (1 to 3) of the mini-turbo fired during the last tick, 0 for none:
## what the tick did, read by the referee (the ulti gauge), not state.
var mini_turbo_level: int = 0
## Greatest speed into a wall during the last simulate(), in m/s.
var _wall_impact_speed: float = 0.0

# What the rays found at the start of the last tick. Recomputed every tick,
# hence not part of the state.
var _ground_hits: int = 0
var _ground_normal := Vector3.UP
var _clearance: float = 0.0
var _speed_factor: float = 1.0
var _acceleration_factor: float = 1.0
var _grip_factor: float = 1.0
var _surface_drag: float = 0.0
var _surface_boost_ticks: int = 0
var _steer_factor: float = 1.0
## Some ray found road that holds (TrackSurface.sticky) under the kart.
var _sticky: bool = false
## On such a road, how hard the road pushed the kart (along its up, m/s²)
## to bend its motion this tick: v²/R inside a loop, less than nothing over
## a crest. What the road's hold need not give.
var _curve_push: float = 0.0
## Ground under the wheels at the start of the last tick, for the sound
## (RaceAudio) and nothing else: the first one found that has a rolling
## sound (grass, mud, ice...), otherwise the first one found; null in the
## air. A reading only: the driving never looks at it.
var ground_surface: SurfaceDef = null
## What levers() fills, to spare an allocation per call, and what it gives
## without any effect under way (never changed).
var _levers := KartLevers.new()
var _slipstream_levers := KartLevers.new()
var _neutral := KartLevers.new()

var _collision_box := BoxShape3D.new()
var _ray_corners: Array[Vector3] = []
var _ray_query := PhysicsRayQueryParameters3D.new()
var _min_ground_dot: float = 0.0
## What a kart spinning out gets instead of its driver's input.
var _no_input := KartInput.new()


func _init() -> void:
	collision_layer = PhysicsLayers.KART
	collision_mask = PhysicsLayers.WORLD
	var collision := CollisionShape3D.new()
	collision.name = "ChassisShape"
	collision.shape = _collision_box
	add_child(collision)
	_ray_query.collision_mask = PhysicsLayers.WORLD
	_ray_query.hit_back_faces = false


func _ready() -> void:
	if stats == null:
		stats = DEFAULT_STATS
	apply_stats()
	state.transform = global_transform


## Recomputes what derives from `stats`. Call it after changing them: it
## also bumps `stats_revision`, which tells those who plan with the stats
## (bots) to plan again.
func apply_stats() -> void:
	stats_revision += 1
	var size := stats.chassis_size
	_collision_box.size = size
	var half_width := size.x * 0.5 - RAY_INSET.x
	var half_length := size.z * 0.5 - RAY_INSET.y
	var ray_y := -size.y * 0.5 + stats.ray_origin_height
	_ray_corners = [
		Vector3(-half_width, ray_y, -half_length),
		Vector3(half_width, ray_y, -half_length),
		Vector3(-half_width, ray_y, half_length),
		Vector3(half_width, ray_y, half_length),
	]
	_min_ground_dot = cos(deg_to_rad(stats.max_ground_angle))


## Puts the kart at `where` (chassis centre), motionless, with a fresh state.
## The kart must be in the scene tree.
func place(where: Transform3D) -> void:
	global_transform = where.orthonormalized()
	state = KartState.new()
	state.transform = global_transform
	reset_physics_interpolation()


## Height of the chassis centre above flat ground when the kart rests.
func rest_height() -> float:
	return stats.ride_height + stats.chassis_size.y * 0.5


func capture_state() -> KartState:
	return state.copy()


func restore_state(saved: KartState, keep_interpolation: bool = false) -> void:
	state = saved.copy()
	global_transform = state.transform
	if not keep_interpolation:
		reset_physics_interpolation()


func is_grounded() -> bool:
	return state.grounded


## Signed speed along where the kart points (negative when reversing).
func get_forward_speed() -> float:
	return state.velocity.dot(-global_basis.z)


func get_drift_level() -> int:
	if state.drift_direction == 0:
		return 0
	return stats.drift_level_for(state.drift_charge)


func is_boosting() -> bool:
	return state.boost_ticks > 0


func is_spinning() -> bool:
	return state.spin_ticks > 0


## Grass and sand slow it no more than the road (an all-terrain turbo).
func is_all_terrain() -> bool:
	return levers().ignore_rough


## The driving levers set by the effects under way on the kart, plus active
## slipstream from KartState.slipstream_ticks, all added up (neutral without
## any). The object returned is the kart's own, to be read only, and changes
## with the next call.
func levers() -> KartLevers:
	var in_slipstream := state.slipstream_ticks > Slipstream.BUILDUP_TICKS
	if state.effects.is_empty() and not in_slipstream:
		return _neutral
	_levers.reset()
	for effect: RunningEffect in state.effects:
		var wanted := effect.levers()
		if wanted != null:
			_levers.combine(wanted)
	if in_slipstream:
		Slipstream.apply_levers(state.slipstream_ticks, _slipstream_levers)
		_levers.combine(_slipstream_levers)
	return _levers


## A boost granted by the referee (start boost, items), as long as the
## longest one running. A kart spinning out gets none.
func add_boost(ticks: int) -> void:
	if is_spinning():
		return
	state.boost_ticks = maxi(state.boost_ticks, ticks)


## Hit by an item, as the referee rules: for `ticks` the kart ignores its
## driver and slows down hard (spin_deceleration); any boost, drift or
## slipstream under way is lost, mini-turbo included, and so are the effects of
## items and ultis that a hit ends (an all-terrain turbo, a power charging...).
## The longest hit running wins.
func spin_out(ticks: int) -> void:
	state.spin_ticks = maxi(state.spin_ticks, ticks)
	state.boost_ticks = 0
	state.slipstream_ticks = 0
	state.drift_direction = 0
	state.drift_charge = 0.0
	for k: int in range(state.effects.size() - 1, -1, -1):
		if state.effects[k].ends_on_hit():
			state.effects.remove_at(k)


## An effect of an item or ulti now under way on the kart (RacePowers).
func add_effect(effect: RunningEffect) -> void:
	state.effects.append(effect)


func remove_effect(effect: RunningEffect) -> void:
	state.effects.erase(effect)


## Kart to kart contact, applied by the referee once every kart has moved
## (KartContacts): slides the chassis by `shift`, stopping at walls, and
## changes its velocity by `velocity_change`.
func apply_contact(shift: Vector3, velocity_change: Vector3) -> void:
	global_transform = state.transform
	state.velocity += velocity_change
	if shift.length_squared() > 0.0:
		move_and_collide(shift, false, safe_margin, true)
	state.transform = global_transform


## Advances the kart by one tick (Simulation.DT) under `input`. The tick
## starts from `state`, so only place() and restore_state() may move a kart.
func simulate(input: KartInput, timing: RaceStepTiming = null) -> void:
	_wall_impact_speed = 0.0
	global_transform = state.transform
	var spinning := state.spin_ticks > 0
	if spinning:
		input = _no_input
	mini_turbo_level = 0
	var part_started := Time.get_ticks_usec() if timing != null else 0
	_probe_ground()
	if timing != null:
		part_started = timing.add_since(RaceStepTiming.Part.KART_RAYS, part_started)
	_apply_levers()
	if timing != null:
		timing.add_since(RaceStepTiming.Part.KART_LEVERS, part_started)
	var grounded := _ground_hits > 0
	var landing := grounded and not state.grounded
	state.grounded = grounded
	state.air_ticks = 0 if grounded else state.air_ticks + 1

	var forward_speed := get_forward_speed()
	state.steer = move_toward(state.steer, input.steer, stats.steer_response * Simulation.DT)
	_update_drift(input, grounded, forward_speed)
	if _surface_boost_ticks > 0 and not spinning:
		state.boost_ticks = maxi(state.boost_ticks, _surface_boost_ticks)

	var entry_nose_turn := _drift_entry_nose_turn(global_basis, grounded)
	var yaw_turn := -_yaw_rate(forward_speed, grounded) * Simulation.DT
	if entry_nose_turn != 0.0:
		yaw_turn -= entry_nose_turn
	var basis := _turn_and_align(global_basis, yaw_turn, grounded,
			grounded and _sticky and not landing)
	global_basis = basis
	if grounded:
		_drive(basis, input, landing, entry_nose_turn)
	else:
		_fly(yaw_turn)
	state.velocity += Vector3.DOWN * stats.gravity * Simulation.DT
	state.boost_ticks = maxi(state.boost_ticks - 1, 0)
	state.spin_ticks = maxi(state.spin_ticks - 1, 0)
	if timing != null:
		part_started = Time.get_ticks_usec()
	_move()
	if timing != null:
		timing.add_since(RaceStepTiming.Part.KART_MOVE, part_started)
	state.transform = global_transform


# --- Ground ------------------------------------------------------------------

## Casts the four rays along the kart's down axis and sums up the ground under
## them. Surfaces steeper than max_ground_angle are walls and do not count.
func _probe_ground() -> void:
	var space := get_world_3d().direct_space_state
	var xform := global_transform
	var down := -xform.basis.y
	var length := stats.ray_origin_height + stats.ride_height + stats.max_extension
	var normal_sum := Vector3.ZERO
	var clearance_sum := 0.0
	var speed_sum := 0.0
	var acceleration_sum := 0.0
	var grip_sum := 0.0
	var drag_sum := 0.0
	_ground_hits = 0
	_surface_boost_ticks = 0
	_sticky = false
	ground_surface = null
	for corner: Vector3 in _ray_corners:
		var from := xform * corner
		_ray_query.from = from
		_ray_query.to = from + down * length
		var hit := space.intersect_ray(_ray_query)
		if hit.is_empty():
			continue
		var normal: Vector3 = hit["normal"]
		var collider: Object = hit["collider"]
		var sticky := _is_sticky(collider)
		# Road that holds is judged against the kart's own up: up a loop,
		# the road under the kart may face any way.
		if normal.dot(-down if sticky else Vector3.UP) < _min_ground_dot:
			continue
		var point: Vector3 = hit["position"]
		var surface := _surface_of(collider)
		_sticky = _sticky or sticky
		if ground_surface == null or (ground_surface.rolling_sound == &"" and surface.rolling_sound != &""):
			ground_surface = surface
		_ground_hits += 1
		normal_sum += normal
		clearance_sum += from.distance_to(point) - stats.ray_origin_height
		speed_sum += surface.speed_factor
		acceleration_sum += surface.acceleration_factor
		grip_sum += surface.grip_factor
		drag_sum += surface.drag
		_surface_boost_ticks = maxi(_surface_boost_ticks, Simulation.ticks(surface.boost_duration))
	if _ground_hits == 0:
		_ground_normal = Vector3.UP
		_clearance = 0.0
		_speed_factor = 1.0
		_acceleration_factor = 1.0
		_grip_factor = 1.0
		_surface_drag = 0.0
		return
	var count := float(_ground_hits)
	_ground_normal = normal_sum.normalized()
	_clearance = clearance_sum / count
	_speed_factor = speed_sum / count
	_acceleration_factor = acceleration_sum / count
	_grip_factor = grip_sum / count
	_surface_drag = drag_sum / count


## The levers of the effects under way, on top of the ground under the kart:
## all-terrain first (it lifts what grass and sand take away), then the
## factors. Neutral levers leave every number as it was.
func _apply_levers() -> void:
	var current := levers()
	if current.ignore_rough:
		_ignore_rough_ground()
	_speed_factor *= current.speed_factor
	_acceleration_factor *= current.acceleration_factor
	_grip_factor *= current.grip_factor
	_steer_factor = current.steer_factor


## All-terrain: what slows the kart down on grass or sand is gone; what
## speeds it up (booster pads) stays.
func _ignore_rough_ground() -> void:
	_speed_factor = maxf(_speed_factor, 1.0)
	_acceleration_factor = maxf(_acceleration_factor, 1.0)
	_grip_factor = maxf(_grip_factor, 1.0)
	_surface_drag = 0.0


static func _is_sticky(collider: Object) -> bool:
	var track := collider as TrackSurface
	return track != null and track.sticky


func _surface_of(collider: Object) -> SurfaceDef:
	var track := collider as TrackSurface
	if track != null and track.surface != null:
		return track.surface
	return DEFAULT_SURFACE


# --- Orientation ---------------------------------------------------------------

## Yaws the kart from the steering, then tilts it toward the ground normal (or
## back to level in the air). Off roads that hold, the kart can never end up
## on its back: it only ever leans toward ground no steeper than
## max_ground_angle, or toward level. With `follow_road` (on a road that
## holds, already on it at the tick before), it lies flat on the road at once
## and its motion turns with it (_follow_road).
func _turn_and_align(basis: Basis, yaw_turn: float, grounded: bool,
		follow_road: bool) -> Basis:
	var dt := Simulation.DT
	var up := basis.y
	var forward := (-basis.z).rotated(up, yaw_turn)
	_curve_push = 0.0
	if follow_road:
		forward = _follow_road(up) * forward
		up = _ground_normal
	else:
		var target_up := _ground_normal if grounded else Vector3.UP
		var align_rate := stats.ground_align_rate if grounded else stats.air_align_rate
		var tilt := up.angle_to(target_up)
		if tilt > MIN_TILT:
			var axis := up.cross(target_up)
			if axis.length_squared() < 1e-12:
				# Exactly upside down (fallen from a ceiling): roll over.
				axis = forward
			up = up.rotated(axis.normalized(), tilt * (1.0 - exp(-align_rate * dt)))
		else:
			up = target_up
	forward = (forward - up * forward.dot(up)).normalized()
	var right := forward.cross(up).normalized()
	return Basis(right, up, -forward)


## On a road that holds: the kart's up becomes the ground normal at once, and
## the kart and its motion turn the same way, as the road bends them (up a
## loop, round a wall) without costing speed or turning the kart's nose
## aside. What that turn pushed the kart away from the road goes in
## _curve_push. A tilt too big for a smooth road (over MAX_FOLLOW_TILT) only
## tilts the kart. Returns the turn, for the kart's nose.
func _follow_road(up: Vector3) -> Quaternion:
	var tilt := up.angle_to(_ground_normal)
	if tilt <= MIN_TILT or tilt > MAX_FOLLOW_TILT:
		return Quaternion.IDENTITY
	var turn := Quaternion(up.cross(_ground_normal).normalized(), tilt)
	var turned := turn * state.velocity
	_curve_push = (turned - state.velocity).dot(_ground_normal) / Simulation.DT
	state.velocity = turned
	return turn


## Turn rate in radians per second, positive to the right.
func _yaw_rate(forward_speed: float, grounded: bool) -> float:
	if state.drift_direction != 0:
		var side := float(state.drift_direction)
		var drift_rate := side * (stats.drift_turn_rate + stats.drift_steer_range * state.steer * side)
		return (drift_rate if grounded else drift_rate * stats.air_steer_factor) * _steer_factor
	var speed := absf(forward_speed)
	var low_speed := clampf(speed / stats.turn_full_speed, 0.0, 1.0)
	var high_speed := lerpf(1.0, stats.high_speed_turn_factor,
			clampf(speed / stats.max_speed, 0.0, 1.0))
	var rate := state.steer * stats.turn_rate * low_speed * high_speed * _steer_factor
	if not grounded:
		rate *= stats.air_steer_factor
	elif speed > 0.0:
		# The tyres cannot bend the motion faster than max_grip allows: past
		# that the kart runs wide instead of spinning out.
		var grip_limit := stats.max_grip * _grip_factor / speed
		rate = clampf(rate, -grip_limit, grip_limit)
	return -rate if forward_speed < 0.0 else rate


## Extra inward yaw (radians, positive right) added at drift entry while the
## current slide is below drift_slip_angle on the drift side, so the slide
## builds by turning the nose inward rather than kicking the path outward.
func _drift_entry_nose_turn(basis: Basis, grounded: bool) -> float:
	if state.drift_direction == 0 or stats.drift_entry_nose_share <= 0.0:
		return 0.0
	var v_forward := state.velocity.dot(-basis.z)
	var v_side := state.velocity.dot(basis.x)
	if v_forward * v_forward + v_side * v_side < 1e-6:
		return 0.0
	var side := float(state.drift_direction)
	var target := -side * deg_to_rad(stats.drift_slip_angle)
	var slip := atan2(v_side, v_forward)
	var deficit := (slip - target) * side
	if deficit <= 0.0:
		return 0.0
	var factor := (1.0 if grounded else stats.air_steer_factor) * maxf(_steer_factor, 0.0)
	return side * stats.drift_entry_nose_share * deficit \
			* (1.0 - exp(-stats.drift_grip * Simulation.DT)) * factor


# --- Drift ---------------------------------------------------------------------

## Starts, charges and ends drifts. Pressing drift and picking a side within
## the entry window starts one; releasing the button fires the mini-turbo of
## the level reached. Slowing down too much or flying too long cancels it.
func _update_drift(input: KartInput, grounded: bool, forward_speed: float) -> void:
	state.drift_button_ticks = state.drift_button_ticks + 1 if input.drift else 0
	if state.drift_direction == 0:
		var in_window := state.drift_button_ticks > 0 \
				and state.drift_button_ticks <= maxi(1, Simulation.ticks(stats.drift_entry_window))
		if in_window and grounded and forward_speed >= stats.drift_min_speed \
				and absf(input.steer) >= DRIFT_STEER_THRESHOLD:
			state.drift_direction = 1 if input.steer > 0.0 else -1
			state.drift_charge = 0.0
		return
	var too_slow := forward_speed < stats.drift_min_speed * DRIFT_KEEP_SPEED_RATIO
	var flew_too_long := state.air_ticks > Simulation.ticks(stats.drift_max_air_time)
	if not input.drift or too_slow or flew_too_long:
		# A cancelled drift fires nothing, even if released on that same tick.
		if not input.drift and not too_slow and not flew_too_long:
			var level := get_drift_level()
			state.boost_ticks = maxi(state.boost_ticks, Simulation.ticks(stats.mini_turbo_duration(level)))
			mini_turbo_level = level
		state.drift_direction = 0
		state.drift_charge = 0.0
		return
	if grounded:
		var inward := clampf(state.steer * state.drift_direction, 0.0, 1.0)
		state.drift_charge += Simulation.DT * (1.0 + stats.drift_tight_bonus * inward)


# --- Motion --------------------------------------------------------------------

## Wheels on the ground: engine and brakes along the kart, tyre grip across
## it, suspension along its up axis.
func _drive(basis: Basis, input: KartInput, landing: bool, entry_nose_turn: float = 0.0) -> void:
	var dt := Simulation.DT
	var right := basis.x
	var up := basis.y
	var forward := -basis.z
	var velocity_now := state.velocity
	var v_forward := velocity_now.dot(forward)
	var v_side := velocity_now.dot(right)
	var v_up := velocity_now.dot(up)
	var stick := _stick_hold(absf(v_forward)) if _sticky else 0.0

	if state.drift_direction != 0:
		var drifted := _drift_motion(v_forward, v_side, input, entry_nose_turn)
		v_forward = drifted.x
		v_side = drifted.y
	else:
		v_forward = _update_forward_speed(v_forward, input)
		# Grip pulls the motion in line with the kart: smoothly for small
		# slides, capped for big ones (a hit from the side, a crooked landing).
		var grip_cap := stats.max_grip * _grip_factor * dt
		if _sticky:
			grip_cap *= _load_share(up, stick)
		v_side -= clampf(v_side * (1.0 - exp(-stats.grip * dt)), -grip_cap, grip_cap)
	# A leaning road holds a kart going fast, as a banked turn does: the part
	# of the weight that pulls it sideways down the lean fades out with
	# speed, gone from lean_hold_speed on. Along the kart, slopes still slow
	# it uphill and speed it up downhill. A road that holds does it with its
	# hold instead (down a wall).
	if _sticky:
		v_side += clampf(stats.gravity * right.dot(Vector3.UP), -stick, stick) * dt
	else:
		var hold := clampf(absf(v_forward) / stats.lean_hold_speed, 0.0, 1.0)
		v_side += stats.gravity * right.dot(Vector3.UP) * hold * dt

	if landing and v_up < 0.0:
		v_up *= 1.0 - stats.landing_absorption
	# Spring and damper toward ride height. `support` cancels the weight along
	# the up axis, so the kart rests exactly at ride height; the rest of the
	# weight still pulls it down slopes. A road that holds pulls the kart
	# toward it (support upside down, spring stretched) no harder than its
	# hold, on top of what bending the path took (_curve_push).
	var support := stats.gravity * up.dot(Vector3.UP)
	var road := stats.suspension_stiffness * (stats.ride_height - _clearance) \
			- stats.suspension_damping * v_up + support
	if _sticky:
		road = maxf(road, -stick - _curve_push)
	v_up += road * dt
	state.velocity = forward * v_forward + right * v_side + up * v_up


## How hard a road that holds (TrackSegment.stick: loops, walls) can hold
## the kart against the part of its weight that would take it off (fall
## from a loop or a ceiling, slide down a wall), in m/s². It grows as the
## square of `road_speed` (the speed where the kart points), carrying the
## whole weight from KartStats.stick_speed on: too slow, the kart floats
## away, then falls.
## The only place that rule lives: stick_speed at 0 holds at any speed.
func _stick_hold(road_speed: float) -> float:
	if stats.stick_speed <= 0.0:
		return INF
	var share := road_speed / stats.stick_speed
	return stats.gravity * share * share


## On a road that holds, the tyres grip only as hard as the kart is pressed
## onto it, as a share of its weight on flat ground (0 to 1): by its weight
## (none on a wall, less than none upside down), by the road bending its
## path (_curve_push) and by the road's hold. A kart stopped on a wall slides
## off it; one going fast enough grips as on any road.
func _load_share(up: Vector3, stick: float) -> float:
	var pressed := stats.gravity * up.dot(Vector3.UP) + _curve_push + stick
	return clampf(pressed / stats.gravity, 0.0, 1.0)


## In a drift the slide angle is set rather than fought, so a drift can never
## spin out: the motion settles at drift_slip_angle outside the turn, and the
## speed follows the engine minus drift_drag. An entry nose kick already built
## part of the slide by rotating the kart inward, so only the remainder pulls
## the trajectory. Returns (forward, sideways).
func _drift_motion(v_forward: float, v_side: float, input: KartInput,
		entry_nose_turn: float = 0.0) -> Vector2:
	var dt := Simulation.DT
	var speed := _update_forward_speed(Vector2(v_forward, v_side).length(), input)
	speed = maxf(speed - stats.drift_drag * dt, 0.0)
	var target := -state.drift_direction * deg_to_rad(stats.drift_slip_angle)
	var slip := atan2(v_side, v_forward)
	if entry_nose_turn != 0.0:
		slip += entry_nose_turn
	slip = target + (slip - target) * exp(-stats.drift_grip * dt)
	return Vector2(cos(slip), sin(slip)) * speed


## Engine, brake, reverse, boost and drag along the kart's forward axis.
## Spinning out, only the hard slowdown of the hit.
func _update_forward_speed(v_forward: float, input: KartInput) -> float:
	var dt := Simulation.DT
	if state.spin_ticks > 0:
		return move_toward(v_forward, 0.0, (stats.spin_deceleration + _surface_drag) * dt)
	var boosting := state.boost_ticks > 0
	var top := stats.max_speed * _speed_factor
	if boosting:
		top += stats.boost_speed_bonus
	if v_forward > top:
		v_forward = maxf(top, v_forward - stats.over_speed_deceleration * dt)
	elif v_forward < -stats.reverse_max_speed:
		v_forward = minf(-stats.reverse_max_speed, v_forward + stats.over_speed_deceleration * dt)

	var braking := input.brake > 0.0 and input.brake >= input.throttle
	if braking:
		if v_forward > STOP_SPEED:
			v_forward = maxf(0.0, v_forward - stats.brake_deceleration * input.brake * dt)
		else:
			v_forward = maxf(-stats.reverse_max_speed,
					v_forward - stats.reverse_acceleration * input.brake * dt)
	elif boosting:
		if v_forward < top:
			v_forward = minf(top, v_forward + stats.boost_acceleration * dt)
	elif input.throttle > 0.0:
		if v_forward < -STOP_SPEED:
			# Rolling backward: the throttle first brakes.
			v_forward = minf(0.0, v_forward + stats.brake_deceleration * input.throttle * dt)
		elif v_forward < top:
			var ratio := maxf(v_forward, 0.0) / top
			var push := stats.acceleration * _acceleration_factor \
					* (1.0 - pow(ratio, stats.acceleration_curve))
			v_forward = minf(top, v_forward + push * input.throttle * dt)
	else:
		v_forward = move_toward(v_forward, 0.0, stats.coast_deceleration * dt)
	return move_toward(v_forward, 0.0, _surface_drag * dt)


## In the air: no engine, no grip, a little drag on the horizontal speed.
## The path bends by air_carve of the kart's own turn this tick, around the
## vertical, without gaining or losing speed (a drift in the air too).
func _fly(yaw_turn: float) -> void:
	var keep := 1.0 - stats.air_drag * Simulation.DT
	var flat := Vector3(state.velocity.x * keep, 0.0, state.velocity.z * keep)
	var bend := yaw_turn * stats.air_carve
	if bend != 0.0:
		flat = flat.rotated(Vector3.UP, bend)
	state.velocity = Vector3(flat.x, state.velocity.y, flat.z)


## Read-only report for the referee after simulate(), zero without a wall impact.
func wall_impact_speed() -> float:
	return _wall_impact_speed


## Moves the chassis by one tick of velocity, sliding along what it hits.
func _move() -> void:
	var motion := state.velocity * Simulation.DT
	for i: int in MAX_SLIDES:
		var collision := move_and_collide(motion, false, safe_margin, true)
		if collision == null:
			return
		var normal := collision.get_normal()
		_respond_to_contact(normal, collision.get_collider())
		motion = collision.get_remainder().slide(normal)
		if motion.length_squared() < 1e-10:
			return


## Ground under the chassis (hard landing): keep sliding along it. Wall: keep
## the speed along it minus a friction that grows with how square the hit
## is, bounce back a share of the impact, and turn along the wall. Road that
## holds is judged against the kart's own up, as its rays judge it.
func _respond_to_contact(normal: Vector3, collider: Object) -> void:
	var into := state.velocity.dot(normal)
	if normal.dot(global_basis.y if _is_sticky(collider) else Vector3.UP) >= _min_ground_dot:
		if into < 0.0:
			state.velocity -= normal * into
		return
	_turn_along_wall(normal)
	if into >= 0.0:
		return
	_wall_impact_speed = maxf(_wall_impact_speed, -into)
	var impact := -into / state.velocity.length()
	var along := state.velocity - normal * into
	state.velocity = along * (1.0 - stats.wall_friction * impact * impact) \
			- normal * (into * stats.wall_bounce)


## The end of the kart leading into a wall gets pushed round, as the impact
## on its corner would: a scrape turns the kart along the wall instead of
## leaving it grinding nose-in. Head-on hits have no side to turn to.
func _turn_along_wall(normal: Vector3) -> void:
	var basis := global_basis
	var up := basis.y
	var lead := -basis.z if state.velocity.dot(-basis.z) >= 0.0 else basis.z
	var into := lead.dot(normal)
	if into >= 0.0:
		return
	var along := lead - normal * into
	along -= up * along.dot(up)
	if along.length() < 0.1:
		return
	var angle := lead.signed_angle_to(along.normalized(), up)
	global_basis = basis.rotated(up, angle * stats.wall_align).orthonormalized()
