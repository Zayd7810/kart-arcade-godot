class_name NetItemWire
extends RefCounted
## The RPCs carry only built-in Variant values. Validate a whole message before using it.

enum Event { BOX, HAND, READY, USED, STOLEN, STEAL_FAILED, KART, HIT, STOPPED, REACHED,
	EXPLODED, BOUNCED, TELEPORTED, POTATO_WARNING, POTATO_EXPLODED, ULTI, CLONE_BOX,
	SWAPPED, SWAP_BLOCKED, REWOUND, ISOLATION_STARTED, ISOLATION_ENDED, SWAP_CANCELLED, DUEL_SHOT,
	FLASH_EXPLODED }
enum World { HAZARD, CLOUD, WALL, HOOK, DECOY, CLONE, RIFT, FLASH }
enum Incident { TRACK_IMPACT, RESPAWN, PUT_BACK, MINI_TURBO_1, MINI_TURBO_2, MINI_TURBO_3 }

const EVENT_TYPES: Array[Array] = [
	[TYPE_INT, TYPE_INT, TYPE_INT], # seat, box, ticks to respawn
	[TYPE_INT, TYPE_STRING, TYPE_INT, TYPE_INT], # seat, item, uses, roulette ticks
	[TYPE_INT, TYPE_STRING], [TYPE_INT, TYPE_STRING],
	[TYPE_INT, TYPE_INT, TYPE_STRING], [TYPE_INT, TYPE_INT],
	[TYPE_INT, TYPE_INT, TYPE_ARRAY], # seat, action, arguments
	[TYPE_INT, TYPE_INT], [TYPE_INT, TYPE_INT], [TYPE_INT, TYPE_INT, TYPE_STRING],
	[TYPE_ARRAY], [TYPE_ARRAY], # hazard row
	[TYPE_INT, TYPE_TRANSFORM3D, TYPE_TRANSFORM3D, TYPE_COLOR],
	[TYPE_VECTOR3], [TYPE_VECTOR3],
	[TYPE_INT, TYPE_STRING], [TYPE_INT, TYPE_INT],
	[TYPE_INT, TYPE_INT, TYPE_TRANSFORM3D, TYPE_TRANSFORM3D, TYPE_COLOR],
	[TYPE_INT, TYPE_INT, TYPE_BOOL],
	[TYPE_INT, TYPE_INT, TYPE_TRANSFORM3D, TYPE_TRANSFORM3D, TYPE_STRING],
	[TYPE_INT, TYPE_INT, TYPE_STRING], [TYPE_INT, TYPE_INT, TYPE_STRING],
	[TYPE_INT, TYPE_INT, TYPE_BOOL],
	[TYPE_INT, TYPE_STRING],
	[TYPE_VECTOR3, TYPE_COLOR],
]
const ACTION_TYPES: Array[Array] = [
	[TYPE_INT], [TYPE_INT], [TYPE_VECTOR3, TYPE_VECTOR3],
	[TYPE_TRANSFORM3D, TYPE_VECTOR3, TYPE_FLOAT, TYPE_FLOAT, TYPE_INT],
	[TYPE_STRING, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_BOOL], # power, brick, ticks, source, count, start
	[TYPE_STRING, TYPE_INT], [],
	[TYPE_STRING, TYPE_INT], [TYPE_INT, TYPE_STRING, TYPE_INT, TYPE_INT],
	[TYPE_STRING, TYPE_INT, TYPE_INT],
]
# Each world row starts with kind, id, power path, brick number, and owner.
const WORLD_TYPES: Array[Array] = [
	[TYPE_VECTOR3, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_FLOAT, TYPE_INT, TYPE_INT,
		TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT], # position, normal, landing, along, route, target, decoy, born, land, end
	[TYPE_INT, TYPE_FLOAT, TYPE_INT, TYPE_FLOAT, TYPE_FLOAT, TYPE_FLOAT,
		TYPE_INT, TYPE_INT, TYPE_INT], # kart overhead, along, route, span, edges, born, wet, end
	[TYPE_TRANSFORM3D, TYPE_FLOAT, TYPE_FLOAT, TYPE_INT, TYPE_INT], # pose, edges, end, hits
	[TYPE_VECTOR3, TYPE_VECTOR3, TYPE_INT, TYPE_BOOL], # head, direction, target, attached
	[TYPE_TRANSFORM3D, TYPE_VECTOR3], # pose and chassis size
	[TYPE_TRANSFORM3D, TYPE_VECTOR3, TYPE_STRING, TYPE_INT], # Clone pose, size, hand, boost
	[TYPE_TRANSFORM3D, TYPE_TRANSFORM3D, TYPE_FLOAT, TYPE_FLOAT, TYPE_INT], # Rift frames, edges, end
	[TYPE_VECTOR3, TYPE_INT, TYPE_INT], # Flash position, born, explode
]
static var _bricks: Dictionary[PowerDef, Array] = {}


static func valid_request(seat: int, tick: int, sender_seat: int) -> bool:
	return _seat(seat) and seat == sender_seat and tick >= 0 and tick <= 0xffffffff


static func valid_event(kind: int, data: Array) -> bool:
	if kind < 0 or kind >= EVENT_TYPES.size() or not _matches(data, EVENT_TYPES[kind]):
		return false
	match kind:
		Event.BOX:
			return _seat(data[0]) and data[1] >= 0 and _duration(data[2])
		Event.HAND:
			if not _seat(data[0]) or not _duration(data[3]):
				return false
			if data[1].is_empty():
				return data[2] == 0
			var item := NetRaceConfig.read_item(data[1])
			return item != null and data[2] > 0 and data[2] <= item.uses
		Event.READY, Event.USED:
			return _seat(data[0]) and NetRaceConfig.read_item(data[1]) != null
		Event.STOLEN:
			return _seat(data[0]) and _seat(data[1]) and NetRaceConfig.read_item(data[2]) != null
		Event.STEAL_FAILED:
			return _seat(data[0]) and data[1] >= 0 and data[1] < RaceItems.StealFailure.size()
		Event.KART:
			return _seat(data[0]) and _valid_action(data[1], data[2])
		Event.HIT, Event.STOPPED:
			return _seat(data[0]) and _seat(data[1], true)
		Event.REACHED:
			return _seat(data[0]) and _seat(data[1], true) and NetRaceConfig.read_power(data[2]) != null
		Event.EXPLODED, Event.BOUNCED:
			return _valid_world_row(data[0]) and data[0][0] == World.HAZARD
		Event.TELEPORTED:
			return _seat(data[0])
		Event.ULTI:
			return _seat(data[0]) and NetRaceConfig.read_power(data[1]) != null
		Event.CLONE_BOX:
			return data[0] >= 0 and _duration(data[1])
		Event.SWAPPED, Event.SWAP_BLOCKED, Event.SWAP_CANCELLED:
			return _seat(data[0]) and _seat(data[1]) and data[0] != data[1]
		Event.REWOUND:
			return _seat(data[0]) and _seat(data[1]) and NetRaceConfig.read_power(data[4]) != null
		Event.ISOLATION_STARTED:
			return _seat(data[0]) and _seat(data[1]) and NetRaceConfig.read_power(data[2]) != null
		Event.ISOLATION_ENDED:
			return _seat(data[0], true) and _seat(data[1], true) and NetRaceConfig.read_power(data[2]) != null
		Event.DUEL_SHOT:
			return _seat(data[0]) and NetRaceConfig.read_power(data[1]) != null
	return true


static func valid_world(tick: int, data: Array) -> bool:
	if tick < 0 or tick > 0xffffffff or data.size() > 512:
		return false
	var ids: Dictionary[Vector2i, bool] = {}
	for row: Variant in data:
		if not row is Array or not _valid_world_row(row):
			return false
		var key := Vector2i(row[0], row[1])
		if ids.has(key):
			return false
		ids[key] = true
	return true


static func _valid_action(action: int, args: Array) -> bool:
	if action < 0 or action >= ACTION_TYPES.size() or not _matches(args, ACTION_TYPES[action]):
		return false
	match action:
		RacePowers.KartAction.BOOST, RacePowers.KartAction.SPIN:
			return _duration(args[0])
		RacePowers.KartAction.TELEPORT:
			return args[4] >= -1
		RacePowers.KartAction.KEEP_EFFECT:
			return brick(args[0], args[1]) != null and _duration(args[2]) and _seat(args[3], true)
		RacePowers.KartAction.END_EFFECT:
			return brick(args[0], args[1]) != null
		RacePowers.KartAction.CHARGE:
			return NetRaceConfig.read_power(args[0]) != null and _duration(args[1])
		RacePowers.KartAction.REWIND:
			return _seat(args[0]) and brick(args[1], args[2]) is RewindEffect and _duration(args[3])
		RacePowers.KartAction.REPEAT:
			var effect := brick(args[0], args[1])
			return effect != null and effect.repeat_for > 0.0 and _duration(args[2])
	return true


static func brick(path: String, index: int) -> PowerEffect:
	var power := NetRaceConfig.read_power(path)
	if power == null:
		return null
	var bricks := _power_bricks(power)
	return bricks[index] if index >= 0 and index < bricks.size() else null


static func brick_index(power: PowerDef, effect: PowerEffect) -> int:
	return _power_bricks(power).find(effect)


## Keep the top-level indices, then include nested bricks such as the puppet's autopilot.
static func _power_bricks(power: PowerDef) -> Array:
	if not _bricks.has(power):
		var bricks := power.effects.duplicate()
		var index := 0
		while index < bricks.size():
			var effect: PowerEffect = bricks[index]
			if effect != null:
				var properties: Array[String] = []
				for property: Dictionary in effect.get_property_list():
					if property["type"] == TYPE_OBJECT and property["usage"] & PROPERTY_USAGE_STORAGE:
						properties.append(property["name"])
				properties.sort()
				for property: String in properties:
					var nested: Variant = effect.get(property)
					if nested is PowerEffect and not bricks.has(nested):
						bricks.append(nested)
			index += 1
		_bricks[power] = bricks
	return _bricks[power]


static func valid_rewind_result(seat: int, start: Transform3D, finish: Transform3D) -> bool:
	return _seat(seat) and _matches([start, finish], [TYPE_TRANSFORM3D, TYPE_TRANSFORM3D])


static func _valid_world_row(row: Array) -> bool:
	if row.size() < 5 or not _matches(row.slice(0, 5), [TYPE_INT, TYPE_INT, TYPE_STRING, TYPE_INT, TYPE_INT]):
		return false
	var kind: int = row[0]
	if kind < 0 or kind >= WORLD_TYPES.size() or row[1] < 1 or row[1] > 0x7fffffff \
			or not _seat(row[4], kind == World.HAZARD) or not _matches(row.slice(5), WORLD_TYPES[kind]):
		return false
	var effect := brick(row[2], row[3])
	match kind:
		World.HAZARD:
			return effect is HazardEffect and row[6].is_normalized() and row[9] >= 0 \
					and _seat(row[10], true) and row[11] >= 0 and row[12] <= row[13] and row[13] <= row[14]
		World.CLOUD:
			return effect is CloudEffect and _seat(row[5], true) and row[7] >= 0 \
					and row[8] >= 0.0 and row[9] <= row[10] and row[11] <= row[12] and row[12] <= row[13]
		World.WALL:
			return effect is WallEffect and row[6] < row[7] and row[8] >= 0 and row[9] > 0
		World.HOOK:
			return effect is GrappleEffect and row[6].is_normalized() \
					and _seat(row[7], not row[8])
		World.DECOY:
			return effect is DecoyEffect and row[6].x > 0.0 and row[6].y > 0.0 and row[6].z > 0.0
		World.CLONE:
			return effect is CloneEffect and row[6].x > 0.0 and row[6].y > 0.0 and row[6].z > 0.0 \
					and (row[7].is_empty() or NetRaceConfig.read_item(row[7]) != null) and _duration(row[8])
		World.RIFT:
			return effect is RiftEffect and row[7] < row[8] and _duration(row[9])
		World.FLASH:
			return effect is VisionEffect and (effect as VisionEffect).flash and row[6] >= 0 and row[6] <= row[7]
	return false


static func _matches(data: Array, types: Array) -> bool:
	if data.size() != types.size():
		return false
	for i: int in data.size():
		var value: Variant = data[i]
		if typeof(value) != types[i]:
			return false
		match types[i]:
			TYPE_FLOAT:
				if not is_finite(value):
					return false
			TYPE_VECTOR3:
				if not value.is_finite():
					return false
			TYPE_TRANSFORM3D:
				var pose: Transform3D = value
				if not pose.is_finite() or not is_equal_approx(pose.basis.determinant(), 1.0) \
						or not pose.basis.is_equal_approx(pose.basis.orthonormalized()):
					return false
			TYPE_COLOR:
				var color: Color = value
				if not Vector4(color.r, color.g, color.b, color.a).is_finite():
					return false
	return true


static func _seat(value: int, optional: bool = false) -> bool:
	return value >= (-1 if optional else 0) and value < RaceSession.KART_COUNT


static func _duration(value: int) -> bool:
	return value >= 0 and value <= 0x7fffffff
