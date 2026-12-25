class_name NetItemWorld
extends RefCounted
## Presents host snapshots on the same timeline as the host's kart.

class Frame:
	var tick: int
	var rows: Dictionary[Vector2i, Array] = {}

var _frames: Array[Frame] = []
var _live: Dictionary[Vector2i, RefCounted] = {}


static func capture(powers: RacePowers) -> Array:
	var rows: Array = []
	for hazard: RacePowers.Hazard in powers.hazards:
		rows.append(hazard_row(hazard))
	for cloud: RacePowers.Cloud in powers.clouds:
		rows.append([NetItemWire.World.CLOUD, cloud.id, cloud.power.resource_path,
			cloud.power.effects.find(cloud.effect), cloud.owner, cloud.over, cloud.along,
			cloud.route, cloud.span, cloud.low, cloud.high, cloud.born_tick, cloud.wet_tick, cloud.end_tick])
	for wall: RacePowers.Wall in powers.walls:
		rows.append([NetItemWire.World.WALL, wall.id, wall.power.resource_path,
			wall.power.effects.find(wall.effect), wall.owner, wall.frame, wall.low, wall.high,
			wall.end_tick, wall.hits_left])
	for hook: GrappleEffect.Hook in powers.hooks:
		rows.append([NetItemWire.World.HOOK, hook.id, hook.power.resource_path,
			hook.power.effects.find(hook.effect), hook.owner, hook.position, hook.direction,
			hook.target, hook.attached])
	for copy: RacePowers.Decoy in powers.decoys:
		if copy is RacePowers.Clone:
			continue
		rows.append([NetItemWire.World.DECOY, copy.id, copy.power.resource_path,
			copy.power.effects.find(copy.brick), copy.owner, copy.frame, copy.size])
	for clone: RacePowers.Clone in powers.clones:
		rows.append([NetItemWire.World.CLONE, clone.id, clone.power.resource_path,
			NetItemWire.brick_index(clone.power, clone.effect), clone.owner, clone.frame, clone.size,
			clone.held_item.resource_path if clone.held_item != null else "", clone.boost_ticks])
	for rift: RacePowers.Rift in powers.rifts:
		rows.append([NetItemWire.World.RIFT, rift.id, rift.power.resource_path,
			NetItemWire.brick_index(rift.power, rift.effect), rift.owner, rift.frame, rift.exit_frame,
			rift.low, rift.high, rift.end_tick])
	for ball: VisionEffect.FlashBall in powers.flashes:
		rows.append([NetItemWire.World.FLASH, ball.id, ball.power.resource_path,
			ball.power.effects.find(ball.effect), ball.owner, ball.position, ball.born_tick, ball.explode_tick])
	return rows


static func hazard_row(hazard: RacePowers.Hazard) -> Array:
	return [NetItemWire.World.HAZARD, hazard.id, hazard.power.resource_path,
		NetItemWire.brick_index(hazard.power, hazard.effect), hazard.owner, hazard.position, hazard.ground_normal,
		hazard.landing, hazard.along, hazard.route, hazard.target_index,
		hazard.target_decoy.id if hazard.target_decoy != null else 0,
		hazard.born_tick, hazard.land_tick, hazard.end_tick]


static func unpack_hazard(row: Array, hazard: RacePowers.Hazard = null) -> RacePowers.Hazard:
	if hazard == null:
		hazard = RacePowers.Hazard.new()
		hazard.id = row[1]
		hazard.power = NetRaceConfig.read_power(row[2])
		hazard.effect = NetItemWire.brick(row[2], row[3]) as HazardEffect
	hazard.owner = row[4]
	hazard.position = row[5]
	hazard.ground_normal = row[6]
	hazard.landing = row[7]
	hazard.along = row[8]
	hazard.route = row[9]
	hazard.target_index = row[10]
	hazard.born_tick = row[12]
	hazard.land_tick = row[13]
	hazard.end_tick = row[14]
	return hazard


func receive(tick: int, rows: Array, path: TrackPath) -> bool:
	if (not _frames.is_empty() and tick <= _frames[-1].tick) or not NetItemWire.valid_world(tick, rows):
		return false
	var frame := Frame.new()
	frame.tick = tick
	for row: Array in rows:
		if (row[0] == NetItemWire.World.HAZARD and row[9] > path.branches.size()) \
				or (row[0] == NetItemWire.World.CLOUD and row[7] > path.branches.size()):
			return false
		frame.rows[Vector2i(row[0], row[1])] = row
	_frames.append(frame)
	while _frames.size() > 2 and _frames[1].tick < tick - RemoteKartBuffer.HISTORY_TICKS:
		_frames.pop_front()
	return true


func present(read_tick: float, powers: RacePowers) -> void:
	powers.remote_world_tick = read_tick
	if _frames.is_empty() or read_tick < _frames[0].tick:
		return
	var before := _frames[0]
	var after: Frame = null
	var previous: Frame = null
	for frame: Frame in _frames:
		if frame.tick > read_tick:
			after = frame
			break
		previous = before
		before = frame
	var next: Dictionary[Vector2i, RefCounted] = {}
	powers.hazards.clear()
	powers.clouds.clear()
	powers.flashes.clear()
	powers.walls.clear()
	powers.hooks.clear()
	powers.decoys.clear()
	powers.clones.clear()
	powers.rifts.clear()
	var path := powers.race.track.path
	# Objects keep their identity between snapshots so views keep their meshes.
	for key: Vector2i in before.rows:
		var row := _sample_row(key, before, after, previous, read_tick, path.total_length)
		next[key] = _apply(key, row, powers, path)
	for key: Vector2i in before.rows:
		if key.x == NetItemWire.World.HAZARD:
			var hazard := next[key] as RacePowers.Hazard
			var target: int = before.rows[key][11]
			hazard.target_decoy = next.get(Vector2i(NetItemWire.World.DECOY, target),
					next.get(Vector2i(NetItemWire.World.CLONE, target)))
	_live = next


static func _sample_row(key: Vector2i, before: Frame, after: Frame, previous: Frame,
		tick: float, length: float) -> Array:
	var row := before.rows[key]
	var kind := key.x
	if kind == NetItemWire.World.WALL or kind == NetItemWire.World.CLOUD or kind == NetItemWire.World.RIFT:
		return row
	var first: Array
	var last: Array
	var weight: float
	if after != null and after.rows.has(key):
		first = row
		last = after.rows[key]
		weight = (tick - before.tick) / (after.tick - before.tick)
	elif after == null and previous != null and previous != before and previous.rows.has(key):
		first = previous.rows[key]
		last = row
		weight = 1.0 + minf(tick - before.tick, RemoteKartBuffer.MAX_EXTRAPOLATION_TICKS) \
				/ (before.tick - previous.tick)
	else:
		return row
	var result := row.duplicate()
	if kind == NetItemWire.World.DECOY or kind == NetItemWire.World.CLONE:
		var pose: Transform3D = first[5]
		var end: Transform3D = last[5]
		if pose.origin.distance_to(end.origin) <= RemoteKartBuffer.TELEPORT_DISTANCE:
			var smooth := pose.interpolate_with(end, minf(weight, 1.0))
			smooth.origin = pose.origin.lerp(end.origin, weight)
			result[5] = smooth
	else:
		var start: Vector3 = first[5]
		var end: Vector3 = last[5]
		if start.distance_to(end) <= RemoteKartBuffer.TELEPORT_DISTANCE:
			result[5] = start.lerp(end, weight)
			if kind == NetItemWire.World.HOOK and first[8] == last[8]:
				result[6] = first[6].slerp(last[6], minf(weight, 1.0)).normalized()
			elif kind == NetItemWire.World.HAZARD and first[9] == last[9]:
				var travel := wrapf(last[8] - first[8], -length * 0.5, length * 0.5)
				result[8] = fposmod(first[8] + travel * weight, length)
	return result


func _apply(key: Vector2i, row: Array, powers: RacePowers, path: TrackPath) -> RefCounted:
	match key.x:
		NetItemWire.World.HAZARD:
			var hazard := unpack_hazard(row, _live.get(key))
			powers.hazards.append(hazard)
			return hazard
		NetItemWire.World.CLOUD:
			var cloud: RacePowers.Cloud = _live.get(key)
			if cloud == null:
				cloud = RacePowers.Cloud.new()
				cloud.id = row[1]
				cloud.power = NetRaceConfig.read_item(row[2])
				cloud.effect = cloud.power.effects[row[3]] as CloudEffect
				cloud.owner = row[4]
				cloud.over = row[5]
				cloud.along = row[6]
				cloud.route = row[7]
				cloud.span = row[8]
				cloud.low = row[9]
				cloud.high = row[10]
				cloud.born_tick = row[11]
				cloud.wet_tick = row[12]
				cloud.end_tick = row[13]
				cloud.reached.resize(powers.race.kart_count())
				if cloud.over < 0 and (cloud.effect == null or not cloud.effect.whole_track):
					var steps := maxi(1, ceili(cloud.effect.length / RacePowers.CLOUD_STEP))
					for step: int in steps + 1:
						cloud.frames.append(path.frame_at(cloud.along + cloud.span * step / steps, cloud.route))
			powers.clouds.append(cloud)
			return cloud
		NetItemWire.World.WALL:
			var wall: RacePowers.Wall = _live.get(key)
			if wall == null:
				wall = RacePowers.Wall.new()
				wall.id = row[1]
				wall.power = NetRaceConfig.read_item(row[2])
				wall.effect = wall.power.effects[row[3]] as WallEffect
				wall.owner = row[4]
				wall.frame = row[5]
				wall.low = row[6]
				wall.high = row[7]
				wall.end_tick = row[8]
				wall.touching.resize(powers.race.kart_count())
			wall.hits_left = row[9]
			powers.walls.append(wall)
			return wall
		NetItemWire.World.HOOK:
			var hook: GrappleEffect.Hook = _live.get(key)
			if hook == null:
				hook = GrappleEffect.Hook.new()
				hook.id = row[1]
				hook.power = NetRaceConfig.read_item(row[2])
				hook.effect = hook.power.effects[row[3]] as GrappleEffect
				hook.owner = row[4]
			hook.position = row[5]
			hook.direction = row[6]
			hook.target = row[7]
			hook.attached = row[8]
			powers.hooks.append(hook)
			return hook
		NetItemWire.World.DECOY:
			var copy: RacePowers.Decoy = _live.get(key)
			if copy == null:
				copy = RacePowers.Decoy.new()
				copy.id = row[1]
				copy.power = NetRaceConfig.read_item(row[2])
				copy.brick = copy.power.effects[row[3]] as DecoyEffect
				copy.owner = row[4]
				copy.size = row[6]
			copy.frame = row[5]
			powers.decoys.append(copy)
			return copy
		NetItemWire.World.CLONE:
			var clone: RacePowers.Clone = _live.get(key)
			if clone == null:
				clone = RacePowers.Clone.new()
				clone.id = row[1]
				clone.power = NetRaceConfig.read_power(row[2])
				clone.effect = NetItemWire.brick(row[2], row[3]) as CloneEffect
				clone.owner = row[4]
				clone.size = row[6]
			clone.frame = row[5]
			clone.held_item = NetRaceConfig.read_item(row[7])
			clone.boost_ticks = row[8]
			powers.clones.append(clone)
			powers.decoys.append(clone)
			return clone
		NetItemWire.World.RIFT:
			var rift: RacePowers.Rift = _live.get(key)
			if rift == null:
				rift = RacePowers.Rift.new()
				rift.id = row[1]
				rift.power = NetRaceConfig.read_power(row[2])
				rift.effect = NetItemWire.brick(row[2], row[3]) as RiftEffect
				rift.owner = row[4]
				rift.frame = row[5]
				rift.exit_frame = row[6]
				rift.low = row[7]
				rift.high = row[8]
				rift.end_tick = row[9]
			powers.rifts.append(rift)
			return rift
		NetItemWire.World.FLASH:
			var ball: VisionEffect.FlashBall = _live.get(key)
			if ball == null:
				ball = VisionEffect.FlashBall.new()
				ball.id = row[1]
				ball.power = NetRaceConfig.read_power(row[2])
				ball.effect = ball.power.effects[row[3]] as VisionEffect
				ball.owner = row[4]
				ball.born_tick = row[6]
				ball.explode_tick = row[7]
			ball.position = row[5]
			powers.flashes.append(ball)
			return ball
	return null
