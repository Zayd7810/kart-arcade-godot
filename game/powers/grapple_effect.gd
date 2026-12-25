class_name GrappleEffect
extends PowerEffect
## A straight manual shot from the kart's nose without auto-aim. Hooks onto
## any kart collision box hit along the shot and reels back empty on misses,
## shielded hits or decoys.

const SHOT_SPEED: float = 112.0
const RETURN_SPEED: float = 150.0
const HOOK_RADIUS: float = 0.16
const STOP_GAP: float = 3.0
const EDGE_MARGIN: float = 0.20
const MIN_UP: float = 0.60
const ROAD_HEIGHT_TOLERANCE: float = 1.2

@export_range(10.0, 80.0, 1.0) var reach: float = 50.0
@export_range(0.1, 5.0, 0.05) var duration: float = 2.0
@export_range(1.0, 30.0, 0.5) var pull_speed: float = 18.0
@export_range(0.0, 10.0, 0.1) var brake_rate: float = 5.0


class Hook:
	var id: int
	var effect: GrappleEffect
	var power: PowerDef
	var owner: int
	var target: int = -1
	var decoy: RacePowers.Decoy
	var route: int
	var position: Vector3
	var direction: Vector3
	var last_owner: Vector3
	var last_target: Vector3
	var flight_until: int
	var traveled: float = 0.0
	var attached: bool = false
	var returning: bool = false
	var broken: bool = false


func can_start(_powers: RacePowers, _index: int) -> bool:
	return true


func good_shot(powers: RacePowers, index: int, believes: Callable = Callable()) -> bool:
	var race := powers.race
	if race.track == null:
		return false
	var owner := race.karts[index]
	var from := muzzle(owner)
	var dir := -owner.state.transform.basis.z.normalized()
	var end := from + dir * reach
	if believes.is_valid():
		for copy: RacePowers.Decoy in powers.decoys:
			if copy.owner == index or powers.same_team(index, copy.owner) \
					or powers.isolated_apart(index, copy.owner) or not believes.call(copy):
				continue
			if _box_hit_part(copy.frame, copy.size, from, end, HOOK_RADIUS) >= 0.0:
				return true
	for i: int in race.karts.size():
		if i == index or powers.has_finished_slot(i) or race.is_eliminated(i) \
				or powers.isolated_apart(index, i) or powers.same_team(index, i) \
				or powers.is_protected(i, index) or powers.passes(i, null):
			continue
		var victim := race.karts[i]
		var gap := (victim.state.transform.origin - from).dot(dir)
		if gap <= STOP_GAP or gap > reach:
			continue
		var closing := SHOT_SPEED - victim.state.velocity.dot(dir)
		if closing <= 0.0:
			continue
		var flight := gap / closing
		var future := victim.state.transform
		future.origin += victim.state.velocity * flight
		var to := from + dir * minf(reach, SHOT_SPEED * flight + 1.0)
		if _box_hit_part(future, victim.stats.chassis_size, from, to, 0.0) >= 0.0 \
				and not powers.shot_blocked(from, to, HOOK_RADIUS, index):
			return true
	return false


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	var race := powers.race
	var owner := race.karts[index]
	var hook := Hook.new()
	hook.id = 1 + race.tick * race.kart_count() + index
	hook.effect = self
	hook.power = power
	hook.owner = index
	hook.target = -1
	hook.decoy = null
	hook.route = race.track_route(index)
	hook.position = muzzle(owner)
	hook.direction = -owner.state.transform.basis.z.normalized()
	hook.last_owner = owner.state.transform.origin
	hook.last_target = hook.position
	hook.traveled = 0.0
	hook.flight_until = race.tick + ceili((reach * 2.5) / SHOT_SPEED / Simulation.DT) + 15
	powers.hooks.append(hook)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	powers.add_lasting(source, power, self, Simulation.ticks(duration), victim)


## Once the referee has updated positions and race progress.
func advance(powers: RacePowers, hook: Hook) -> bool:
	var race := powers.race
	var owner := race.karts[hook.owner]
	hook.last_owner = owner.state.transform.origin
	if hook.attached:
		if hook.broken or hook.target < 0 or hook.target >= race.karts.size():
			return false
		var victim := race.karts[hook.target]
		hook.last_target = victim.state.transform.origin
		for running: RunningEffect in owner.state.effects:
			if running.kind == RunningEffect.Kind.LASTING and running.effect == self and running.source == hook.target:
				return not hook.broken and _ends_valid(powers, hook)
		return false
	if hook.returning:
		if race.is_eliminated(hook.owner) or race.tick >= hook.flight_until:
			return false
		var home := muzzle(owner)
		var back := home - hook.position
		var dist := back.length()
		var step := RETURN_SPEED * Simulation.DT
		if dist <= step + 0.4:
			return false
		hook.position += back / dist * step
		return true
	if race.is_eliminated(hook.owner) or race.tick >= hook.flight_until:
		return false
	var step := minf(SHOT_SPEED * Simulation.DT, maxf(0.0, reach - hook.traveled))
	if step <= 0.001:
		hook.returning = true
		return true
	var from := hook.position
	var to := from + hook.direction * step
	hook.traveled += step
	if powers.shot_blocked(from, to, HOOK_RADIUS, hook.owner):
		hook.position = to
		hook.returning = true
		return true

	var best_part := 2.0
	var hit_kart := -1
	var hit_copy: RacePowers.Decoy = null
	for copy: RacePowers.Decoy in powers.decoys:
		if copy.owner == hook.owner or powers.same_team(hook.owner, copy.owner) \
				or powers.isolated_apart(hook.owner, copy.owner):
			continue
		var part := _box_hit_part(copy.frame, copy.size, from, to, HOOK_RADIUS)
		if part >= 0.0 and part < best_part:
			best_part = part
			hit_copy = copy
			hit_kart = -1
	for i: int in race.karts.size():
		if i == hook.owner or race.is_eliminated(i) or powers.has_finished_slot(i) \
				or powers.isolated_apart(hook.owner, i) or powers.same_team(hook.owner, i) \
				or powers.passes(i, null):
			continue
		var kart := race.karts[i]
		var part := _box_hit_part(kart.state.transform, kart.stats.chassis_size, from, to, 0.0)
		if part >= 0.0 and part < best_part:
			best_part = part
			hit_kart = i
			hit_copy = null
	if hit_copy != null:
		powers.hit_decoy(hit_copy, hook.owner)
		hook.position = from.lerp(to, best_part)
		hook.returning = true
		return true
	if hit_kart >= 0:
		var outcome := powers.strike(hit_kart, RacePowers.Strike.new(hook.owner, hook.power, self))
		if outcome == RacePowers.Outcome.LANDED:
			hook.attached = true
			hook.target = hit_kart
			hook.position = race.karts[hit_kart].state.transform.origin
			hook.last_target = hook.position
			return true
		hook.position = from.lerp(to, best_part)
		hook.returning = true
		return true
	hook.position = to
	if hook.traveled >= reach:
		hook.returning = true
	return true


func move_kart(powers: RacePowers, index: int, running: RunningEffect, _input: KartInput) -> void:
	if not powers.authoritative:
		return
	for hook: Hook in powers.hooks:
		if hook.owner != index or hook.target != running.source or hook.effect != self or not hook.attached:
			continue
		if not _pull(powers, hook):
			hook.broken = true
			running.ticks_left = 0
		return
	running.ticks_left = 0


func _pull(powers: RacePowers, hook: Hook) -> bool:
	var race := powers.race
	var owner := race.karts[hook.owner]
	var victim := race.karts[hook.target]
	if not _ends_valid(powers, hook) or powers.is_springing(hook.target) or powers.passes(hook.target, null):
		return false
	var from := owner.state.transform.origin
	var target := victim.state.transform.origin
	var gap := target.distance_to(from)
	if gap <= STOP_GAP or powers.shot_blocked(muzzle(owner), target, HOOK_RADIUS, hook.owner):
		return false
	var up := owner.state.transform.basis.y
	var pull_dir := (target - from).slide(up)
	if pull_dir.length_squared() <= 1e-6:
		return false
	var shift := pull_dir.normalized() * minf(pull_speed * Simulation.DT, gap - STOP_GAP)
	var to := from + shift
	var radius := owner.stats.chassis_size.length() * 0.5 + EDGE_MARGIN
	if powers.wall_blocks_shot(from, to, radius, hook.owner) or owner.test_move(owner.state.transform, shift):
		return false
	for i: int in race.karts.size():
		if i == hook.owner or race.is_eliminated(i) or powers.is_invisible(i) or powers.isolated_apart(hook.owner, i):
			continue
		var kart := race.karts[i]
		var centre := kart.state.transform.origin
		if Geometry3D.get_closest_point_to_segment(centre, from, to).distance_to(centre) \
				<= radius + kart.stats.chassis_size.length() * 0.5:
			return false
	for i: int in race.track.definition.obstacles.size():
		var obstacle := race.track.definition.obstacles[i]
		var ball := obstacle.ball_at(race.track.obstacle_pivots[i], race.tick)
		if Geometry3D.get_closest_point_to_segment(ball, from, to).distance_to(ball) <= radius + obstacle.ball_radius:
			return false
	var path := race.track.path
	var place := path.locate(to, race.track_distance(hook.owner))
	var route := int(place[1])
	var frame := path.frame_at(place[0], route)
	if not _inside(frame, to, race.track.definition.road_width * 0.5 - radius,
			owner.rest_height()):
		return false
	var ray := PhysicsRayQueryParameters3D.create(to + frame.basis.y * 0.5,
			to - frame.basis.y * (owner.rest_height() + EDGE_MARGIN + 0.5), PhysicsLayers.WORLD)
	ray.hit_back_faces = false
	var foot := race.track.get_world_3d().direct_space_state.intersect_ray(ray)
	if foot.is_empty() or not foot["collider"] is TrackSurface:
		return false
	powers.move_with_contact(hook.owner, shift, Vector3.ZERO)
	var velocity := victim.state.velocity
	var forward := -victim.state.transform.basis.z
	powers.move_with_contact(hook.target, Vector3.ZERO,
			-forward * clampf(velocity.dot(forward), 0.0, brake_rate * Simulation.DT))
	return gap - shift.length() > STOP_GAP


func _ends_valid(powers: RacePowers, hook: Hook) -> bool:
	var race := powers.race
	var owner := race.karts[hook.owner]
	var target := race.karts[hook.target]
	return not owner.is_spinning() and not target.is_spinning() \
			and not powers.isolated_apart(hook.owner, hook.target) \
			and not powers.is_springing(hook.owner) and not powers.is_taken_over(hook.owner) \
			and not powers.has_finished_slot(hook.owner) and not powers.has_finished_slot(hook.target) \
			and not race.is_eliminated(hook.owner) and not race.is_eliminated(hook.target)


static func muzzle(kart: Kart) -> Vector3:
	return kart.state.transform * Vector3(0.0, 0.0, -kart.stats.chassis_size.z * 0.5)


static func _inside(frame: Transform3D, point: Vector3, room: float, height: float) -> bool:
	var rel := point - frame.origin
	return frame.basis.y.y >= MIN_UP and absf(rel.dot(frame.basis.x)) <= room \
			and absf(rel.dot(frame.basis.y) - height) <= ROAD_HEIGHT_TOLERANCE


static func _box_hit_part(frame: Transform3D, size: Vector3, from: Vector3, to: Vector3, margin: float) -> float:
	var inverse := frame.affine_inverse()
	var start := inverse * from
	var stop := inverse * to
	var extent := size * 0.5 + Vector3.ONE * margin
	var motion := stop - start
	var enter := 0.0
	var leave := 1.0
	for axis: int in 3:
		if is_zero_approx(motion[axis]):
			if absf(start[axis]) > extent[axis]:
				return -1.0
			continue
		var inv := 1.0 / motion[axis]
		var t1 := (-extent[axis] - start[axis]) * inv
		var t2 := (extent[axis] - start[axis]) * inv
		enter = maxf(enter, minf(t1, t2))
		leave = minf(leave, maxf(t1, t2))
		if enter > leave:
			return -1.0
	return enter
