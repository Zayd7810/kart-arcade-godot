class_name RaceFingerprint
extends RefCounted
## Reference race fingerprints (docs §4.3): plays the eight reference bot races
## deterministically without rendering or UI, hashes every tick, and prints,
## saves or compares the eight summary lines. Shared by tools/empreinte_courses.gd
## and the exported game's `--empreinte` mode.

const CIRCUIT: TrackDef = preload("res://tracks/circuit_gris.tres")
const LIMITS: TrackDef = preload("res://tracks/circuit_limites.tres")
const EASY: BotSkill = preload("res://input/bots/facile.tres")
const MEDIUM: BotSkill = preload("res://input/bots/moyen.tres")
const HARD: BotSkill = preload("res://input/bots/difficile.tres")
const ITEMS: ItemRules = preload("res://items/regles/entre_amis.tres")
const COMPETITION: ItemRules = preload("res://items/regles/competition.tres")

const FLAG: String = "--empreinte"
const FLAG_PREFIX: String = "--empreinte="
const FORWARD_ONLY_FLAG: String = "--visee-devant-seulement"
const SLIPSTREAM_FLAG: String = "--aspiration"


class ForwardBot extends BotInputSource:
	func _rear_shot_pays(_item: ItemDef) -> bool:
		return false


class Reference extends RefCounted:
	var name: String
	var skill: BotSkill
	var race_seed: int
	var rules: ItemRules
	var colours: bool
	var karts: int
	var circuit: TrackDef

	func _init(p_name: String, p_skill: BotSkill, p_seed: int, p_rules: ItemRules, p_colours: bool,
			p_karts: int = 8, p_circuit: TrackDef = CIRCUIT) -> void:
		name = p_name
		skill = p_skill
		race_seed = p_seed
		rules = p_rules
		colours = p_colours
		karts = p_karts
		circuit = p_circuit


class Options extends RefCounted:
	var enabled: bool = false
	var path: String = ""
	var rear_aim: bool = true
	var slipstream: bool = false
	var error: String = ""


class RaceInstance extends RefCounted:
	var world: Node3D
	var track: Track
	var manager: RaceManager
	var karts: Array[Kart] = []

	## Frees the whole race at once.
	func dispose() -> void:
		if world != null:
			if world.get_parent() != null:
				world.get_parent().remove_child(world)
			world.free()
			world = null


static func references() -> Array[Reference]:
	var list: Array[Reference] = [
		Reference.new("sans objets, moyen, graine 1", MEDIUM, 1, null, false),
		Reference.new("entre amis, facile, graine 4, mystère", EASY, 4, ITEMS, false),
		Reference.new("entre amis, moyen, graine 4, couleur", MEDIUM, 4, ITEMS, true),
		Reference.new("compétition, difficile, graine 4, couleur", HARD, 4, COMPETITION, true),
		Reference.new("compétition, moyen, graine 5, mystère", MEDIUM, 5, COMPETITION, false),
		Reference.new("entre amis, moyen, graine 6, mystère, 12 karts", MEDIUM, 6, ITEMS, false, 12),
		Reference.new("limites, sans objets, difficile, graine 2", HARD, 2, null, false, 8, LIMITS),
		Reference.new("limites, entre amis, moyen, graine 3, mystère", MEDIUM, 3, ITEMS, false, 8, LIMITS),
	]
	return list


## Parses user command-line arguments (`OS.get_cmdline_user_args()`).
## When `require_flag` is true (exported game startup), `--empreinte` must be
## present or `enabled` remains false so the normal game starts unchanged.
static func parse_args(args: PackedStringArray, require_flag: bool = true) -> Options:
	var options := Options.new()
	var has_flag := false
	for arg: String in args:
		if arg == FLAG or arg.begins_with(FLAG_PREFIX):
			has_flag = true
			break
	if require_flag and not has_flag:
		return options
	options.enabled = true
	var flag_seen := false
	for arg: String in args:
		if arg == FLAG:
			if flag_seen:
				options.error = "Option répétée : %s" % FLAG
				return options
			flag_seen = true
		elif arg.begins_with(FLAG_PREFIX):
			if flag_seen:
				options.error = "Option répétée : %s" % FLAG
				return options
			flag_seen = true
			var inline_path := arg.substr(FLAG_PREFIX.length())
			if inline_path.is_empty():
				options.error = "Chemin manquant après %s" % FLAG_PREFIX
				return options
			if not options.path.is_empty():
				options.error = "Trop de fichiers : %s" % inline_path
				return options
			options.path = inline_path
		elif arg == FORWARD_ONLY_FLAG:
			options.rear_aim = false
		elif arg == SLIPSTREAM_FLAG:
			options.slipstream = true
		elif arg.begins_with("--"):
			options.error = "Option inconnue : %s" % arg
			return options
		else:
			if not options.path.is_empty():
				options.error = "Trop de fichiers : %s" % arg
				return options
			options.path = arg
	return options


static func bot_slots(count: int, skill: BotSkill) -> Array[PlayerSlot]:
	var slots: Array[PlayerSlot] = []
	for i: int in count:
		slots.append(PlayerSlot.bot(i, skill))
	return slots


## Track, karts and referee for `slots`, under `parent`, with items handed
## out by `rules` (none when null), on the grey circuit unless `circuit` is
## given. The caller awaits two physics frames before calling manager.start_race().
static func build_race(parent: Node, slots: Array[PlayerSlot], race_seed: int,
		rules: ItemRules = null, circuit: TrackDef = CIRCUIT) -> RaceInstance:
	var race := RaceInstance.new()
	race.world = Node3D.new()
	parent.add_child(race.world)
	race.track = Track.new()
	race.track.definition = circuit
	race.world.add_child(race.track)
	if race.track.path == null:
		race.track.build()
	var stats := KartStats.new()
	for i: int in slots.size():
		var kart := Kart.new()
		kart.stats = stats
		kart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		race.world.add_child(kart)
		race.karts.append(kart)
	race.manager = RaceManager.new()
	race.manager.items.rules = rules
	race.world.add_child(race.manager)
	race.manager.setup(race_seed, slots)
	race.manager.set_karts(race.karts)
	race.manager.set_track(race.track)
	return race


## What a tick of the race left behind, in names that stay the same.
static func tick_data(manager: RaceManager, karts: Array[Kart], include_slipstream: bool = false) -> Array:
	var data: Array = []
	for kart: Kart in karts:
		var state := kart.state
		data.append_array([state.transform, state.velocity, state.steer, state.grounded, state.air_ticks,
				state.drift_direction, state.drift_charge, state.drift_button_ticks, state.boost_ticks,
				state.spin_ticks, kart.is_all_terrain()])
		if include_slipstream:
			data.append(state.slipstream_ticks)
	var items := manager.items
	for i: int in items.held.size():
		data.append(items.held[i].display_name if items.held[i] != null else "")
	data.append(items.uses_left)
	data.append(items.ready_ticks)
	data.append(items.box_back_ticks)
	for hazard: RacePowers.Hazard in manager.powers.hazards:
		data.append(hazard.position)
	return data


## Compares `computed` lines against the contents of a saved fingerprint file.
## Returns the names of the races that differ (empty when all match).
static func compare_lines(computed: PackedStringArray, saved_text: String,
		refs: Array[Reference] = []) -> Array[String]:
	var ref_list := references() if refs.is_empty() else refs
	var saved := saved_text.strip_edges().split("\n")
	var differs: Array[String] = []
	for i: int in computed.size():
		var same := i < saved.size() and saved[i].strip_edges() == computed[i]
		if not same:
			var label := ref_list[i].name if i < ref_list.size() else "course %d" % (i + 1)
			differs.append(label)
	return differs


## Prints, saves (when absent) or compares (when present) the computed lines
## against `path`. Returns `{code, action, differs, messages}`.
static func apply_output(lines: PackedStringArray, path: String,
		exported_game: bool = false) -> Dictionary:
	if path.is_empty():
		return {
			"code": 0,
			"action": "print",
			"differs": [] as Array[String],
			"messages": PackedStringArray(),
		}
	if FileAccess.file_exists(path):
		var reader := FileAccess.open(path, FileAccess.READ)
		if reader == null:
			return {
				"code": 1,
				"action": "error",
				"differs": [] as Array[String],
				"messages": PackedStringArray(["Impossible de lire %s" % path]),
			}
		var saved_text := reader.get_as_text()
		reader.close()
		var differs := compare_lines(lines, saved_text)
		var messages := PackedStringArray()
		var difference_label := "Course différente" if exported_game else "DIFFÉRENTE"
		for diff_name: String in differs:
			messages.append("%s : %s" % [difference_label, diff_name])
		messages.append("Toutes les courses sont identiques." if differs.is_empty() else "Des courses ont changé.")
		return {
			"code": 0 if differs.is_empty() else 1,
			"action": "match" if differs.is_empty() else "differ",
			"differs": differs,
			"messages": messages,
		}
	var dir := path.get_base_dir()
	if not dir.is_empty() and dir != "user://" and dir != "res://":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var writer := FileAccess.open(path, FileAccess.WRITE)
	if writer == null:
		return {
			"code": 1,
			"action": "error",
			"differs": [] as Array[String],
			"messages": PackedStringArray(["Impossible d'enregistrer %s" % path]),
		}
	writer.store_string("\n".join(lines) + "\n")
	writer.close()
	return {
		"code": 0,
		"action": "saved",
		"differs": [] as Array[String],
		"messages": PackedStringArray(["Empreintes enregistrées dans %s" % path]),
	}


func compute_all(parent: Node, tree: SceneTree, rear_aim: bool = true,
		slipstream: bool = false, echo: bool = false) -> PackedStringArray:
	var refs := references()
	var lines := PackedStringArray()
	for reference: Reference in refs:
		var line: String = await fingerprint_race(parent, tree, reference, rear_aim, slipstream)
		if echo:
			print(line)
		lines.append(line)
	return lines


func run_and_apply(parent: Node, tree: SceneTree, options: Options,
		exported_game: bool = false) -> int:
	if not options.error.is_empty():
		print(options.error)
		return 1
	print("Visée des bots : devant et derrière." if options.rear_aim else "Visée des bots : devant seulement.")
	print("Aspiration : activée." if options.slipstream else "Aspiration : désactivée.")
	var lines: PackedStringArray = await compute_all(parent, tree, options.rear_aim, options.slipstream, true)
	var result := apply_output(lines, options.path, exported_game)
	var messages: PackedStringArray = result.get("messages", PackedStringArray())
	for message: String in messages:
		print(message)
	return int(result.get("code", 1))


func fingerprint_race(parent: Node, tree: SceneTree, reference: Reference,
		rear_aim: bool = true, slipstream: bool = false) -> String:
	var slots := bot_slots(reference.karts, reference.skill)
	if not rear_aim:
		for slot: PlayerSlot in slots:
			slot.input_source = ForwardBot.new(reference.skill)
	var race := build_race(parent, slots, reference.race_seed, reference.rules, reference.circuit)
	var manager := race.manager
	manager.slipstream_enabled = slipstream
	manager.key_enabled = false
	manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR if reference.colours \
			else RaceItems.FamilyChoice.BY_PLACE
	if reference.rules != null:
		manager.bot_decks = reference.rules.decks
	await tree.physics_frame
	await tree.physics_frame
	manager.start_race()
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	var last := manager.go_tick + Simulation.ticks(90.0 * manager.progress.laps)
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < last:
		manager.step()
		hashing.update(var_to_bytes(tick_data(manager, race.karts, slipstream)))
	var ticks := manager.tick
	race.dispose()
	await tree.physics_frame
	return "%s : %d ticks, %s" % [reference.name, ticks, hashing.finish().hex_encode()]
