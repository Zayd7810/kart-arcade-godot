extends RefCounted
## Helpers to drive karts in tests faster than real time: the simulation is
## stepped directly, many ticks per frame, as docs §7 asks.

const Track := preload("res://tests/support/track_builder.gd")


## Adds a kart resting on flat ground at `ground_point`, pointing toward -Z
## rotated by `yaw_degrees` (positive turns it to the left). Without `stats`
## it gets the script defaults rather than the tuned .tres, so the tests check
## the mechanics, not the current tuning.
static func spawn(parent: Node, ground_point: Vector3 = Vector3.ZERO, yaw_degrees: float = 0.0,
		stats: KartStats = null) -> Kart:
	var kart := Kart.new()
	kart.stats = stats if stats != null else KartStats.new()
	# The tests move karts outside the engine's own physics ticks.
	kart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(kart)
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_degrees))
	kart.place(Transform3D(basis, ground_point + Vector3.UP * kart.rest_height()))
	return kart


## Adds a kart resting on the ground point and heading of `ground`.
static func spawn_at(parent: Node, ground: Transform3D, stats: KartStats = null) -> Kart:
	var kart := Kart.new()
	kart.stats = stats if stats != null else KartStats.new()
	kart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(kart)
	kart.place(Transform3D(ground.basis, ground.origin + ground.basis.y * kart.rest_height()))
	return kart


## Steering that points the kart at `target`, seen from above.
static func steer_toward(kart: Kart, target: Vector3) -> float:
	var forward := forward_of(kart)
	var aim := target - kart.global_position
	var angle := Vector3(forward.x, 0.0, forward.z).signed_angle_to(Vector3(aim.x, 0.0, aim.z), Vector3.UP)
	return clampf(-angle * 2.5, -1.0, 1.0)


## Test autopilot: follows a track's centre line, aiming at a point ahead and
## slowing before turns too tight to take flat out. Not a bot (step 2), just
## enough to drive a lap. `slippery` gives stretches of the centre line as
## [from, to, grip factor] (ice): the turns there are taken slower.
static func autopilot(kart: Kart, path: TrackPath, distance: float,
		slippery: Array[Vector3] = []) -> KartInput:
	var speed := kart.get_forward_speed()
	var steer := steer_toward(kart, path.frame_at(distance + 6.0 + 0.45 * maxf(speed, 0.0)).origin)
	var reach := distance + 12.0 + speed * 1.2
	var tightest := path.tightest_radius_between(distance, reach)
	var safe := tightest * kart.stats.turn_rate * kart.stats.high_speed_turn_factor * 0.95
	for stretch: Vector3 in slippery:
		if stretch.x < reach and stretch.y > distance:
			var radius := path.tightest_radius_between(maxf(distance, stretch.x), minf(reach, stretch.y))
			safe = minf(safe, sqrt(kart.stats.max_grip * stretch.z * radius) * 0.9)
	if speed > safe + 1.0:
		return KartInput.create(0.0, 1.0, steer)
	if speed > safe:
		return KartInput.create(0.0, 0.0, steer)
	return KartInput.create(1.0, 0.0, steer)


## Test pilot for the looping course. The helix is straight ahead in the
## kart's plane. Ease off for the twists into and out of the banked turns.
static func autopilot_in_plane(kart: Kart, path: TrackPath, distance: float) -> KartInput:
	if path.is_loop(path.segment_at(distance)):
		return KartInput.create(1.0, 0.0, 0.0)
	var look_ahead := 6.0 + 0.45 * maxf(kart.get_forward_speed(), 0.0)
	var target_distance := distance + look_ahead
	var target_segment := path.segment_at(target_distance)
	var target := path.frame_at(target_distance).origin
	if path.is_loop(target_segment):
		# Aim along the flat run-up until the kart reaches the loop.
		var entry_distance := path.segment_range(target_segment).x
		var entry := path.frame_at(entry_distance)
		target = entry.origin - entry.basis.z * (target_distance - entry_distance)
	var steer := steer_in_plane(kart, target)
	var on_bank := path.holds(path.segment_at(distance)) or path.holds(target_segment)
	var speed := kart.get_forward_speed()
	if on_bank and not path.is_loop(target_segment) and speed > 25.0:
		return KartInput.create(0.0, 0.3, steer)
	return KartInput.create(1.0, 0.0, steer)


static func run(kart: Kart, input: KartInput, ticks: int) -> void:
	for i: int in ticks:
		kart.simulate(input)


static func forward_of(kart: Kart) -> Vector3:
	return -kart.global_basis.z


## Heading in radians: 0 toward -Z, positive when turned to the right (+X).
static func heading_of(kart: Kart) -> float:
	var forward := forward_of(kart)
	return atan2(forward.x, -forward.z)


## Runs `ticks` ticks and returns how far the kart turned, in radians,
## positive to the right, counting full turns.
static func run_and_measure_turn(kart: Kart, input: KartInput, ticks: int) -> float:
	var total := 0.0
	var previous := heading_of(kart)
	for i: int in ticks:
		kart.simulate(input)
		var current := heading_of(kart)
		total += wrapf(current - previous, -PI, PI)
		previous = current
	return total


## Closed test arena with a bit of everything: waves, a jump, grass, a
## booster pad, walls all around. Karts start near (0, 0, 30).
static func build_arena(parent: Node) -> void:
	Track.ground(parent)
	Track.waves(parent, -24.0, -96.0, 0.5, 24.0, 25.0)
	Track.ramp(parent, -150.0, 12.0, 2.0)
	Track.box(parent, Vector3(50.0, 0.04, 40.0), Vector3(0.0, 0.0, -220.0), Track.GRASS)
	Track.box(parent, Vector3(6.0, 0.04, 6.0), Vector3(0.0, 0.0, -280.0), Track.BOOSTER)
	Track.wall_facing_right(parent, -25.0, 50.0, -350.0)
	Track.wall_facing_left(parent, 25.0, 50.0, -350.0)
	Track.wall_across(parent, -350.0, true)
	Track.wall_across(parent, 50.0, false)


## Mixed inputs that change every 20 to 45 ticks: mostly throttle, some
## braking, steering both ways, drifts held for a while. Same seed, same list.
static func scripted_inputs(count: int, input_seed: int) -> Array[KartInput]:
	var rng := RandomNumberGenerator.new()
	rng.seed = input_seed
	var inputs: Array[KartInput] = []
	var current := KartInput.create(1.0, 0.0, 0.0)
	var change_at := 0
	for i: int in count:
		if i >= change_at:
			var braking := rng.randf() < 0.12
			current = KartInput.create(
					0.0 if braking else (1.0 if rng.randf() < 0.85 else 0.0),
					1.0 if braking else 0.0,
					rng.randf_range(-1.0, 1.0),
					rng.randf() < 0.3)
			change_at = i + rng.randi_range(20, 45)
		inputs.append(current)
	return inputs


## Steering that points the kart at `target`, in the kart's own plane (on a
## wall or upside down, "from above" means nothing).
static func steer_in_plane(kart: Kart, target: Vector3) -> float:
	var up := kart.global_basis.y
	var aim := target - kart.global_position
	aim -= up * aim.dot(up)
	var angle := forward_of(kart).signed_angle_to(aim, up)
	return clampf(-angle * 2.5, -1.0, 1.0)


## Index of the frame of `frames` closest to `point`, searched from `from`
## up to `reach` frames further: a kart's place along a loop, which seen
## from above passes over itself.
static func closest_frame(frames: Array[Transform3D], point: Vector3, from: int,
		reach: int = 20) -> int:
	var best := from
	var best_gap := INF
	for k: int in range(maxi(from - 2, 0), mini(from + reach, frames.size())):
		var gap := frames[k].origin.distance_squared_to(point)
		if gap < best_gap:
			best_gap = gap
			best = k
	return best
