class_name CloneEffect
extends PowerEffect
## Spawns a deterministic Clone of the launcher on the track. It follows a
## RacingLine with a bot profile, lures aimed shots
## and bots like a decoy, collects and launches items without affecting race
## standings or laps, and takes hits instead of its launcher.

const LOOKAHEAD_BASE: float = 5.0
const LOOKAHEAD_TIME: float = 0.28
const CURVE_LOOKAHEAD: float = 28.0
const CURVE_STEP: float = 4.0
const LATERAL_RATE: float = 8.0
const LATERAL_STIFFNESS: float = 8.0
const LATERAL_ACCEL: float = 48.0
const KART_AVOID_RANGE: float = 14.0
const KART_AVOID_GAP: float = 2.4
const HAZARD_AVOID_RANGE: float = 18.0
const WALL_AVOID_RANGE: float = 22.0
const BOX_SEEK_RANGE: float = 26.0
const AIM_FORWARD_REACH: float = 55.0
const AIM_BACK_REACH: float = 28.0
const BEHIND_ITEM_REACH: float = 24.0
const MAX_ITEM_WAIT: float = 2.5
## The guided line avoids most of the braking and errors of a physical kart.
const PACE_FACTOR: float = 0.925
## The guided double also bypasses the traction cost of loops and wall riding.
const HOLDING_ROAD_PACE: float = 0.85

## Driving and item-decision profile of the Clone.
@export var skill: BotSkill = preload("res://input/bots/moyen.tres")
## Forward spawn lead along the track centre line (metres).
@export_range(0.0, 10.0, 0.5) var spawn_lead: float = 3.5
## Short pause after item roulette finishes before firing immediately (seconds).
@export_range(0.0, 2.0, 0.05) var item_react_time: float = 0.15


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.add_clone(self, power, index)
	powers.add_lasting(index, power, self, 1, index)


## Intercepts one incoming strike against the launcher by sacrificing the active Clone.
func guard(powers: RacePowers, victim: int, running: RunningEffect, what: RacePowers.Strike) -> bool:
	# The blackout uses the strike gate for shields, but has no impact to intercept.
	if what.effect is BlackNightEffect:
		return false
	if not powers.destroy_clone_of(victim, what.source, false):
		return false
	running.ticks_left = 0
	powers.end_effect(victim, running)
	return true


func survives_respawn() -> bool:
	return true


func ends_on_finish() -> bool:
	return true


func protects() -> bool:
	return false


func expires_by_time() -> bool:
	return false


func counts_as_acting() -> bool:
	return false


## Active CloneEffect running on `kart`; null for none.
static func on_kart(kart: Kart) -> RunningEffect:
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect is CloneEffect:
			return running
	return null


func choose_line(track: Track, route: int) -> RacingLine:
	var lines := RacingLine.lines_of(track)
	for line: RacingLine in lines:
		if not line.through_shortcut and line.route == route:
			return line
	return lines[0]


func advance_clone(powers: RacePowers, clone: RacePowers.Clone) -> void:
	var race := powers.race
	if race == null or race.track == null or clone.line == null:
		return
	var track := race.track
	var path := track.path
	var stats := race.karts[clone.owner].stats
	var active_skill := skill if skill != null else preload("res://input/bots/moyen.tres")
	var line := clone.line
	clone.line_index = line.closest_index(clone.frame.origin, clone.line_index, 4, 8, clone.along)

	var target_speed := _target_speed(line, clone, stats, active_skill)
	var speed_limit := stats.max_speed
	clone.boost_ticks = maxi(0, clone.boost_ticks - 1)
	clone.star_ticks = maxi(0, clone.star_ticks - 1)
	if clone.boost_ticks > 0:
		speed_limit += stats.boost_speed_bonus
		clone.speed = move_toward(clone.speed, speed_limit, stats.boost_acceleration * Simulation.DT)
	elif clone.speed < target_speed:
		clone.speed = minf(target_speed, clone.speed + stats.acceleration * Simulation.DT)
	else:
		clone.speed = maxf(target_speed, clone.speed - stats.brake_deceleration * Simulation.DT)
	clone.speed = minf(maxf(clone.speed, 4.0), speed_limit)

	var look_dist := LOOKAHEAD_BASE + clone.speed * LOOKAHEAD_TIME
	var line_count := line.points.size()
	var seg_next := (clone.line_index + 1) % line_count
	var seg := line.points[seg_next] - line.points[clone.line_index]
	var seg_len_sq := seg.length_squared()
	var share := clampf((clone.frame.origin - line.points[clone.line_index]).dot(seg) / seg_len_sq,
			0.0, 1.0) if seg_len_sq > 1e-6 else 0.0
	var ahead := line.advance(clone.line_index, share, look_dist)
	var ahead_index := int(ahead.x)
	var ahead_next := (ahead_index + 1) % line_count
	var ahead_pos := line.point_at(ahead_index, ahead.y)
	var along_step := wrapf(line.alongs[ahead_next] - line.alongs[ahead_index],
			-path.total_length * 0.5, path.total_length * 0.5)
	var ahead_along := fposmod(line.alongs[ahead_index] + ahead.y * along_step, path.total_length)
	var line_offset := path.lateral_offset(ahead_pos, ahead_along, line.route)
	line_offset += sin(clone.along * 0.045 + float(clone.id) * 1.7) * active_skill.line_wander * 0.35

	var room := maxf(0.0, track.definition.road_width * 0.5 - clone.size.x * 0.5 - 0.45)
	var desired_offset := _avoidance_offset(powers, clone, active_skill, line_offset, room)
	var target_lat := clampf((desired_offset - clone.offset) * LATERAL_STIFFNESS, -LATERAL_RATE, LATERAL_RATE)
	clone.lateral_velocity = move_toward(clone.lateral_velocity, target_lat, LATERAL_ACCEL * Simulation.DT)
	var raw_offset := clone.offset + clone.lateral_velocity * Simulation.DT
	clone.offset = clampf(raw_offset, -room, room)
	if clone.offset != raw_offset:
		clone.lateral_velocity = 0.0

	# Reserve part of the speed budget for moving sideways across the road.
	var forward_limit := sqrt(maxf(0.0, speed_limit * speed_limit - clone.lateral_velocity * clone.lateral_velocity))
	var stretch := clampf(1.0 - clone.offset * path.curvature_at(clone.along, clone.route), 0.2, 5.0) \
			* path.stretch_at(clone.along, clone.route)
	clone.along = fposmod(clone.along + minf(clone.speed, forward_limit) * Simulation.DT / stretch,
			path.total_length)
	if clone.route > 0 and not path.on_branch(clone.along, clone.route):
		clone.route = 0

	var road_frame := path.frame_at(clone.along, clone.route)
	var foot := road_frame.origin + road_frame.basis.x * clone.offset
	var hit := powers.ground_hit_from(foot, maxf(foot.y + 2.5, clone.frame.origin.y + 1.5), 6.0)
	var next_origin := foot + road_frame.basis.y * clone.rest_height
	var next_up := road_frame.basis.y
	if not hit.is_empty() and hit["collider"] is TrackSurface:
		var surface := (hit["collider"] as TrackSurface).surface
		if surface != null and surface.boost_duration > 0.0:
			clone.boost_ticks = maxi(clone.boost_ticks, Simulation.ticks(surface.boost_duration))
		var ground_pos: Vector3 = hit["position"]
		var hit_normal: Vector3 = hit["normal"]
		next_up = hit_normal.lerp(road_frame.basis.y, 0.5).normalized()
		next_origin = ground_pos + road_frame.basis.y * clone.rest_height
	else:
		var clamped := clampf(clone.offset * 0.5, -room, room)
		var fallback := powers.ground_hit_from(road_frame.origin + road_frame.basis.x * clamped,
				maxf(foot.y + 2.5, clone.frame.origin.y + 1.5), 6.0)
		if not fallback.is_empty() and fallback["collider"] is TrackSurface:
			var fallback_pos: Vector3 = fallback["position"]
			clone.offset = clamped
			next_origin = fallback_pos + road_frame.basis.y * clone.rest_height
		else:
			next_origin.y = lerpf(clone.frame.origin.y, next_origin.y, 0.35)

	var move := next_origin - clone.frame.origin
	var fwd := move.slide(next_up)
	fwd = fwd.normalized() if fwd.length_squared() > 1e-4 else -road_frame.basis.z
	var right := fwd.cross(next_up).normalized()
	if right.length_squared() <= 1e-4:
		right = road_frame.basis.x
	var ortho_up := right.cross(fwd).normalized()
	clone.previous = clone.frame.origin
	clone.frame = Transform3D(Basis(right, ortho_up, -fwd).orthonormalized(), next_origin)


func step_items(powers: RacePowers, clone: RacePowers.Clone) -> void:
	var race := powers.race
	if clone.held_item == null or race == null or not race.is_racing():
		return
	var tick := race.tick
	if tick < clone.item_ready_tick:
		return
	var item := clone.held_item
	var aim := _decide_item_use(powers, clone, item)
	if aim < 0 and tick >= clone.item_wait_until:
		if item.bot_moment == PowerDef.BotMoment.KART_AHEAD \
				and _owner_in_forward_line(powers, clone, 25.0, 2.2):
			if item.can_aim_back:
				aim = 1
			else:
				return
		else:
			aim = 0
	if aim < 0:
		return
	clone.item_uses_left -= 1
	if clone.item_uses_left <= 0:
		clone.held_item = null
	else:
		var react := maxi(1, Simulation.ticks(maxf(item_react_time, 0.35)))
		var wait_s := minf(item.bot_wait_max if item.bot_wait_max > 0.0 else MAX_ITEM_WAIT, MAX_ITEM_WAIT)
		clone.item_ready_tick = tick + react
		clone.item_wait_until = clone.item_ready_tick + maxi(1, Simulation.ticks(wait_s))
	_fire_item(powers, clone, item, aim == 1)
	clone.items_fired += 1


func _target_speed(line: RacingLine, clone: RacePowers.Clone, stats: KartStats, active_skill: BotSkill) -> float:
	var top := stats.max_speed * line.speed_factors[clone.line_index]
	var probe := 0.0
	while probe <= CURVE_LOOKAHEAD:
		var ahead := line.advance(clone.line_index, 0.0, probe)
		var idx := int(ahead.x)
		var curv := absf(line.curvatures[idx])
		if curv > 1e-4:
			var corner := sqrt(stats.max_grip * active_skill.grip_share / curv) \
					* (1.0 - active_skill.turn_speed_error * 0.5)
			top = minf(top, maxf(corner, 10.0))
		probe += CURVE_STEP
	if clone.slip_ticks > 0:
		clone.slip_ticks -= 1
		top *= 0.82
	if line.holding_points[clone.line_index] != 0:
		top *= HOLDING_ROAD_PACE
	return top * PACE_FACTOR


func _avoidance_offset(powers: RacePowers, clone: RacePowers.Clone, active_skill: BotSkill,
		base: float, room: float) -> float:
	var race := powers.race
	var track := race.track
	var path := track.path
	var desired := clampf(base, -room, room)

	if clone.held_item == null and race.items != null and race.items.is_active():
		var items := race.items
		var best_gap := BOX_SEEK_RANGE
		var best_off := desired
		var max_box_sq := (BOX_SEEK_RANGE + 5.0) * (BOX_SEEK_RANGE + 5.0)
		for b: int in items.box_positions.size():
			if items.box_back_ticks[b] > race.tick:
				continue
			var pos := items.box_positions[b]
			if absf(pos.y - clone.frame.origin.y) > RacePowers.HEIGHT_CLEARANCE * 1.5:
				continue
			var dx := pos.x - clone.frame.origin.x
			var dz := pos.z - clone.frame.origin.z
			if dx * dx + dz * dz > max_box_sq:
				continue
			var box_place := path.locate(pos, clone.along)
			if int(box_place[1]) != clone.route:
				continue
			var gap := wrapf(box_place[0] - clone.along, -path.total_length * 0.5, path.total_length * 0.5)
			if gap >= 0.5 and gap < best_gap:
				best_gap = gap
				best_off = clampf(path.lateral_offset(pos, box_place[0], clone.route), -room, room)
		desired = best_off

	for k: int in race.karts.size():
		if powers.is_invisible(k) or race.track_route(k) != clone.route:
			continue
		var kart := race.karts[k]
		if absf(kart.state.transform.origin.y - clone.frame.origin.y) > RacePowers.HEIGHT_CLEARANCE:
			continue
		var gap := wrapf(race.track_distance(k) - clone.along, -path.total_length * 0.5, path.total_length * 0.5)
		if gap < 1.2 or gap > KART_AVOID_RANGE:
			continue
		var kart_off := path.lateral_offset(kart.state.transform.origin, race.track_distance(k), clone.route)
		if absf(kart_off - desired) < KART_AVOID_GAP:
			desired = _pick_clear_side(clone.offset, kart_off - KART_AVOID_GAP,
					kart_off + KART_AVOID_GAP, room)

	for wall: RacePowers.Wall in powers.walls:
		if wall.hits_left <= 0 or wall.end_tick <= race.tick or wall.route != clone.route:
			continue
		var gap := wrapf(wall.along - clone.along, -path.total_length * 0.5, path.total_length * 0.5)
		if gap < 0.0 or gap > WALL_AVOID_RANGE:
			continue
		if desired >= wall.low - 1.1 and desired <= wall.high + 1.1:
			desired = _pick_clear_side(clone.offset, wall.low - 1.4, wall.high + 1.4, room)

	for hazard: RacePowers.Hazard in powers.hazards:
		if hazard.route != clone.route or hazard.end_tick <= race.tick:
			continue
		if absf(hazard.position.y - clone.frame.origin.y) > RacePowers.HEIGHT_CLEARANCE:
			continue
		var gap := wrapf(hazard.along - clone.along, -path.total_length * 0.5, path.total_length * 0.5)
		if gap < 1.0 or gap > HAZARD_AVOID_RANGE:
			continue
		var sees := posmod(hash([race.race_seed, 19, clone.id, hazard.id]), 1000) \
				< roundi(active_skill.trap_awareness * 1000.0)
		if not sees:
			continue
		var margin := hazard.effect.radius + clone.size.x * 0.55 + 0.5
		if absf(hazard.offset - desired) < margin:
			desired = _pick_clear_side(clone.offset, hazard.offset - (margin + 0.4),
					hazard.offset + (margin + 0.4), room)

	return desired


static func _pick_clear_side(current: float, left_clear: float, right_clear: float, room: float) -> float:
	var can_left := left_clear >= -room
	var can_right := right_clear <= room
	var go_left := can_left and (not can_right or absf(left_clear - current) <= absf(right_clear - current))
	return clampf(left_clear if go_left else right_clear, -room, room)


func _decide_item_use(powers: RacePowers, clone: RacePowers.Clone, item: ItemDef) -> int:
	var race := powers.race
	var active_skill := skill if skill != null else preload("res://input/bots/moyen.tres")
	match item.bot_moment:
		PowerDef.BotMoment.CLEAR_ROAD:
			if clone.line != null and absf(clone.line.curvatures[clone.line_index]) < 0.025:
				return 0
			return -1
		PowerDef.BotMoment.KART_AHEAD:
			if _enemy_ahead_in_lane(powers, clone, AIM_FORWARD_REACH, active_skill.item_aim * 1.35) >= 0:
				return 0
			if item.can_aim_back and _enemy_behind_in_lane(powers, clone, AIM_BACK_REACH, active_skill.item_aim) >= 0:
				return 1
			return -1
		PowerDef.BotMoment.KART_BEHIND:
			if _enemy_behind_in_lane(powers, clone, BEHIND_ITEM_REACH, 2.5) >= 0:
				return 0
			return -1
		PowerDef.BotMoment.ROUGH_AHEAD:
			if clone.line != null and clone.line.speed_factors[clone.line_index] < 0.95:
				return 0
			return -1
		PowerDef.BotMoment.ROAD_AHEAD, PowerDef.BotMoment.DODGE_HAZARD:
			if clone.line != null and absf(clone.line.curvatures[clone.line_index]) < 0.015:
				return 0
			return -1
		PowerDef.BotMoment.CLOUD_TARGETS, PowerDef.BotMoment.MARK_AHEAD, PowerDef.BotMoment.STEAL_BEHIND:
			return 0 if _any_enemy_ahead(powers, clone, 90.0) >= 0 else -1
		PowerDef.BotMoment.WALL_BEHIND:
			return 0 if _enemy_behind_in_lane(powers, clone, 20.0, 3.0) >= 0 else -1
		PowerDef.BotMoment.HAZARD_COMING:
			return 0 if _hazard_approaching_clone(powers, clone) else -1
		PowerDef.BotMoment.RICOCHET_TARGET, PowerDef.BotMoment.BOOMERANG_TARGET, PowerDef.BotMoment.SEEKER_TARGET:
			if _enemy_ahead_in_lane(powers, clone, AIM_FORWARD_REACH, 3.5) >= 0:
				return 0
			if item.can_aim_back and _enemy_behind_in_lane(powers, clone, AIM_BACK_REACH, 2.5) >= 0:
				return 1
			return -1
		PowerDef.BotMoment.FRAGILE_AHEAD, PowerDef.BotMoment.VISION_BEHIND:
			return 0 if _any_enemy_ahead(powers, clone, 200.0) >= 0 else -1
		_:
			if race.tick >= clone.item_ready_tick:
				return 0
			return -1


func _enemy_ahead_in_lane(powers: RacePowers, clone: RacePowers.Clone, max_reach: float, max_lat: float) -> int:
	var race := powers.race
	var path := race.track.path
	var best := -1
	var best_gap := max_reach
	var owner_gap := INF
	if not powers.has_finished_slot(clone.owner) and race.track_route(clone.owner) == clone.route:
		var og := wrapf(race.track_distance(clone.owner) - clone.along,
				-path.total_length * 0.5, path.total_length * 0.5)
		var owner_off := path.lateral_offset(race.karts[clone.owner].state.transform.origin,
				race.track_distance(clone.owner), clone.route)
		if og > 0.0 and absf(owner_off - clone.offset) <= max_lat:
			owner_gap = og
	for i: int in race.karts.size():
		if i == clone.owner or powers.same_team(clone.owner, i) or powers.has_finished_slot(i) or powers.is_invisible(i) \
				or powers.is_protected(i, clone.owner) or race.track_route(i) != clone.route:
			continue
		var gap := wrapf(race.track_distance(i) - clone.along, -path.total_length * 0.5, path.total_length * 0.5)
		if gap < 2.5 or gap >= best_gap or gap >= owner_gap:
			continue
		var kart := race.karts[i]
		var lat := path.lateral_offset(kart.state.transform.origin, race.track_distance(i), clone.route)
		if absf(lat - clone.offset) > max_lat:
			continue
		if not powers.shot_blocked(clone.frame.origin, kart.state.transform.origin, 0.0):
			best_gap = gap
			best = i
	return best


func _enemy_behind_in_lane(powers: RacePowers, clone: RacePowers.Clone, max_reach: float, max_lat: float) -> int:
	var race := powers.race
	var path := race.track.path
	var best := -1
	var best_gap := max_reach
	for i: int in race.karts.size():
		if i == clone.owner or powers.same_team(clone.owner, i) or powers.has_finished_slot(i) or powers.is_invisible(i) \
				or powers.is_protected(i, clone.owner) or race.track_route(i) != clone.route:
			continue
		var gap := wrapf(clone.along - race.track_distance(i), -path.total_length * 0.5, path.total_length * 0.5)
		if gap < 2.0 or gap >= best_gap:
			continue
		var kart := race.karts[i]
		var lat := path.lateral_offset(kart.state.transform.origin, race.track_distance(i), clone.route)
		if absf(lat - clone.offset) <= max_lat:
			best_gap = gap
			best = i
	return best


func _any_enemy_ahead(powers: RacePowers, clone: RacePowers.Clone, max_reach: float) -> int:
	var race := powers.race
	var path := race.track.path
	var best := -1
	var best_gap := max_reach
	for i: int in race.karts.size():
		if i == clone.owner or powers.same_team(clone.owner, i) or powers.has_finished_slot(i) or powers.is_invisible(i):
			continue
		var gap := wrapf(race.track_distance(i) - clone.along, -path.total_length * 0.5, path.total_length * 0.5)
		if gap > 0.0 and gap < best_gap:
			best_gap = gap
			best = i
	return best


func _owner_in_forward_line(powers: RacePowers, clone: RacePowers.Clone, max_reach: float, max_lat: float) -> bool:
	var race := powers.race
	var path := race.track.path
	if race.track_route(clone.owner) != clone.route:
		return false
	var gap := wrapf(race.track_distance(clone.owner) - clone.along,
			-path.total_length * 0.5, path.total_length * 0.5)
	if gap <= 0.0 or gap > max_reach:
		return false
	var owner_off := path.lateral_offset(race.karts[clone.owner].state.transform.origin,
			race.track_distance(clone.owner), clone.route)
	return absf(owner_off - clone.offset) <= max_lat


func _hazard_approaching_clone(powers: RacePowers, clone: RacePowers.Clone) -> bool:
	var path := powers.race.track.path
	for hazard: RacePowers.Hazard in powers.hazards:
		if not hazard.effect.moves() or hazard.route != clone.route or hazard.owner == clone.owner:
			continue
		var gap := absf(wrapf(hazard.along - clone.along, -path.total_length * 0.5, path.total_length * 0.5))
		if gap < 14.0:
			return true
	return false


func _fire_item(powers: RacePowers, clone: RacePowers.Clone, item: ItemDef, aim_back: bool) -> void:
	for effect: PowerEffect in item.effects:
		if effect is HazardEffect:
			_fire_hazard(powers, clone, item, effect as HazardEffect, aim_back)
		elif effect is BoostEffect:
			clone.boost_ticks = maxi(clone.boost_ticks, Simulation.ticks((effect as BoostEffect).duration))
		elif effect is LeverEffect:
			var levers := (effect as LeverEffect).levers
			if levers != null and levers.untouchable:
				clone.star_ticks = maxi(clone.star_ticks, Simulation.ticks((effect as LeverEffect).duration))
		elif effect is CloudEffect:
			var target := _any_enemy_ahead(powers, clone, 120.0)
			if target < 0:
				for i: int in powers.race.karts.size():
					if i != clone.owner and not powers.same_team(clone.owner, i) and not powers.has_finished_slot(i):
						target = i
						break
			if target >= 0:
				powers.add_cloud(effect as CloudEffect, item, clone.owner, target)
		elif effect is WallEffect:
			var wall_effect := effect as WallEffect
			var place := powers.wall_place_at(wall_effect, clone.frame, clone.along, clone.route, clone.size)
			powers.add_wall_at(wall_effect, item, clone.owner, place)
		elif effect is ShieldEffect:
			clone.invulnerable_until = maxi(clone.invulnerable_until,
					powers.race.tick + Simulation.ticks((effect as ShieldEffect).duration))
		elif effect is MarkedShotEffect:
			var ms := effect as MarkedShotEffect
			var target := _enemy_ahead_in_lane(powers, clone, ms.reach, 4.0)
			if target >= 0:
				powers.strike(target, RacePowers.Strike.new(clone.owner, item, ms))
		elif effect is FragileEffect:
			var target := _any_enemy_ahead(powers, clone, 250.0)
			if target >= 0:
				powers.strike(target, RacePowers.Strike.new(clone.owner, item, effect))
		elif effect is VisionEffect:
			var target := _any_enemy_ahead(powers, clone, 250.0)
			if target >= 0:
				powers.strike(target, RacePowers.Strike.new(clone.owner, item, effect))


func _fire_hazard(powers: RacePowers, clone: RacePowers.Clone, item: ItemDef,
		effect: HazardEffect, aim_back: bool) -> void:
	var forward := -clone.frame.basis.z
	var ricochet := effect as RicochetEffect
	if effect is SeekerEffect or effect is BoomerangEffect:
		forward = -powers.race.track.path.frame_at(clone.along, clone.route).basis.z
	elif ricochet == null:
		forward.y = 0.0
		forward = forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD
	if aim_back or effect.launch == HazardEffect.Launch.BEHIND:
		forward = -forward
	var start := clone.frame.origin
	if ricochet != null or (not aim_back and effect.launch != HazardEffect.Launch.HERE):
		start += forward * (clone.size.z * 0.5 + effect.radius + RacePowers.LAUNCH_GAP)
	if ricochet != null and not ricochet.fan.is_empty():
		for angle: float in ricochet.fan:
			powers.add_hazard_from_copy(effect, item, clone, start,
					forward.rotated(clone.frame.basis.y, deg_to_rad(angle)), aim_back)
	else:
		powers.add_hazard_from_copy(effect, item, clone, start, forward, aim_back)
