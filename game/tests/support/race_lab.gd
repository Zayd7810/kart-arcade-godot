extends RefCounted
## Races on the grey circuit (or another) for tests, stepped by hand faster than real
## time (docs §7). Karts get the script's default stats, as in the driving
## tests: the tests check the mechanics, not the tuning of the moment.

const Fingerprint := preload("res://core/race_fingerprint.gd")

const CIRCUIT: TrackDef = Fingerprint.CIRCUIT
const EASY: BotSkill = Fingerprint.EASY
const MEDIUM: BotSkill = Fingerprint.MEDIUM
const HARD: BotSkill = Fingerprint.HARD
const ITEMS: ItemRules = Fingerprint.ITEMS
const COMPETITION: ItemRules = Fingerprint.COMPETITION


## The test supplies the order independently of its hand-placed karts.
class FixedStandings extends RaceProgress:
	func update(_tick: int, _from: PackedVector3Array, _to: PackedVector3Array,
			_along: PackedFloat64Array, _driven_elsewhere: PackedByteArray = []) -> PackedInt32Array:
		return PackedInt32Array()


class Race:
	var world: Node3D
	var track: Track
	var manager: RaceManager
	var karts: Array[Kart] = []

	## Steps until the race is over or `max_seconds` of race have passed.
	## Returns true when every kart finished.
	func run(max_seconds: float) -> bool:
		var last := manager.tick + Simulation.ticks(max_seconds)
		while manager.tick < last:
			manager.step()
			if manager.phase == RaceManager.Phase.FINISHED:
				return true
		return false

	## Frees the whole race at once.
	func dispose() -> void:
		world.get_parent().remove_child(world)
		world.free()


## Track, karts and referee for `slots`, under `parent`, with items handed
## out by `rules` (none when null), on the grey circuit unless `circuit` is
## given. The physics engine needs a couple of physics frames to know the
## track before the race starts: await them, then call manager.start_race().
static func build(parent: Node, slots: Array[PlayerSlot], race_seed: int,
		rules: ItemRules = null, circuit: TrackDef = CIRCUIT) -> Race:
	var race := Race.new()
	var built := Fingerprint.build_race(parent, slots, race_seed, rules, circuit)
	race.world = built.world
	race.track = built.track
	race.manager = built.manager
	race.karts = built.karts
	return race


static func bots(count: int, skill: BotSkill) -> Array[PlayerSlot]:
	return Fingerprint.bot_slots(count, skill)
