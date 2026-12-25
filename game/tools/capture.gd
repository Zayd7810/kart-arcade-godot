extends SceneTree
## Plays the race scene with the test autopilot at player 1's wheel, window
## open, and saves screenshots, so the look can be checked without someone
## at the wheel.
##   godot --path game --fixed-fps 60 --disable-vsync --script res://tools/capture.gd -- <out_dir> [options] [seconds...]
## --fixed-fps makes each frame exactly one tick, rendered as fast as possible.
## Options:
##   facile, moyen (default), difficile: the bots' level;
##   menu: the level menu stays open (no race);
##   accueil, amis: the main menu (home tab, or the Entre amis space) stays open;
##   tours=N: N laps instead of the track's own number;
##   derapage: a scripted run replaces the autopilot after the countdown:
##     2 s of throttle up the start straight, a 2 s drift to the right,
##     then the mini-turbo;
##   reglages: the settings menu is open;
##   tactile: the scene behaves as on a touch screen (buttons, touch help);
##   qualite=basse, qualite=moyenne, qualite=haute: force the graphics preset;
##   style=<key>: render style (actuel, dessin, jouet, bd, aquarelle, argile, neon);
##   performances: show performance figures in the first player's view;
##   joueurs=N: N local players (split screen), each driven by the autopilot;
##   hautbas: with joueurs=2, one view above the other instead of side by side;
##   rejoindre: the players screen stays open (no race);
##   competition: the "Compétition" preset of the item rules instead of
##     "Entre amis";
##   couleurs: boxes of colour instead of mystery boxes;
##   objet=<file>: every box gives that item only (items/objets/<file>.tres,
##     e.g. objet=bombe), to look at it in use, whatever the decks;
##   deck: the deck screen stays open (no race), with joueurs=N one panel
##     per player;
##   modele=a or modele=b: use the corresponding six-slot deck;
##   jauge: the local players' ulti gauges stay full once the race is on,
##     to look at the full gauge;
##   perso=<name>: player 1's character (abilities/personnages/<name>.tres);
##   kart=<name>[,<name>...]: kart types in local player order; focuses the Kart row in the deck;
##   ulti: fires player 1's ulti shortly before each shot;
##   fantome: player 1 uses Invisibility shortly before each photo;
##   personnage=<name>: local players' character (abilities/personnages/<name>.tres);
##   ulti=<seconds>: player 1 presses Ulti at that second; for Passeur, an
##     integer is a number of frames before each shot; ulti=marionnettiste
##     stages a takeover with the closest eligible local driver;
##   circuit=<name>: race on tracks/circuit_<name>.tres (e.g. circuit=angles)
##     instead of the first circuit of the menu.
##   circuit=looping: Essai du looping (tracks/essai_looping.tres).
## The player's own saved race choices are ignored.

const SESSION := preload("res://ui/race_session.tscn")
const SessionScript := preload("res://ui/race_session.gd")
const AutopilotSource := preload("res://tests/support/autopilot_source.gd")
const STEAL_PREVIEW_ITEM: ItemDef = preload("res://items/objets/projectile_triple.tres")
const LEVELS: Array[String] = ["facile", "moyen", "difficile"]


class CaptureDriver extends AutopilotSource:
	var preview_item: bool = false
	var preview_ability: bool = false
	var override_steer: float = NAN

	func poll(tick: int) -> KartInput:
		var input := super.poll(tick)
		input.use_item = preview_item
		input.use_ability = preview_ability
		if not is_nan(override_steer):
			input.steer = override_steer
		return input


var _session: Node
var _main_menu_arg: String = ""
var _autopilot := CaptureDriver.new()
## One per local player when several play (joueurs=N).
var _autopilots: Array[CaptureDriver] = []
var _out_dir: String = ""
var _open_settings: bool = false
var _show_performance: bool = false
var _open_decks: bool = false
var _full_gauges: bool = false
var _preview_ulti: bool = false
var _night_fired: bool = false
var _character: CharacterDef
var _kart_types: Array[KartStats] = []
var _preview_invisibility: bool = false
var _only_character: CharacterDef
var _ulti_frame: int = -1
var _trigger_ulti_lead: int = -1
## objet=<file>: the only item boxes give; null for the rules' own.
var _only_item: ItemDef
## ulti=<file>: local players' character (abilities/personnages/<file>.tres).
var _only_ulti: CharacterDef
var _ulti_master: int = -1
var _shot_frames: Array[int] = []
var _frame: int = 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <out_dir> [options] [seconds...]")
		quit(1)
		return
	_out_dir = args[0]
	if DirAccess.make_dir_recursive_absolute(_out_dir) != OK:
		push_error("cannot create " + _out_dir)
		quit(1)
		return
	var scripted := false
	var touch := false
	var level := 1
	var quality := -1
	var style := -1
	var laps := 0
	var players := 1
	var joining := false
	var stacked := false
	var item_preset := 0
	var deck_model := ItemRules.DeckModel.CLASSIC
	var colour_boxes := false
	var only_item := ""
	var only_character := ""
	var ulti_arg := ""
	var track_index := 0
	var seconds: Array[float] = []
	for i: int in range(1, args.size()):
		var arg := args[i]
		if arg == "derapage":
			scripted = true
		elif arg == "reglages":
			_open_settings = true
		elif arg == "tactile":
			touch = true
		elif arg.begins_with("qualite="):
			quality = GraphicsQuality.from_key(arg.trim_prefix("qualite="))
		elif arg.begins_with("style="):
			style = CartoonStyle.from_key(arg.trim_prefix("style="))
		elif arg == "performances":
			_show_performance = true
		elif arg == "accueil" or arg == "amis":
			_main_menu_arg = arg
			level = -1
		elif arg == "menu":
			level = -1
		elif LEVELS.has(arg):
			level = LEVELS.find(arg)
		elif arg.begins_with("tours="):
			laps = arg.trim_prefix("tours=").to_int()
		elif arg.begins_with("joueurs="):
			players = clampi(arg.trim_prefix("joueurs=").to_int(), 1, PlayerSlot.MAX_LOCAL_PLAYERS)
		elif arg == "hautbas":
			stacked = true
		elif arg == "rejoindre":
			joining = true
		elif arg == "deck":
			_open_decks = true
			level = -1
		elif arg == "modele=a":
			deck_model = ItemRules.DeckModel.MODEL_A
		elif arg == "modele=b":
			deck_model = ItemRules.DeckModel.MODEL_B
		elif arg == "competition":
			item_preset = 1
		elif arg == "couleurs":
			colour_boxes = true
		elif arg == "jauge":
			_full_gauges = true
		elif arg == "ulti":
			_preview_ulti = true
		elif arg.begins_with("perso="):
			_character = load("res://abilities/personnages/%s.tres" % arg.trim_prefix("perso=")) as CharacterDef
		elif arg.begins_with("kart="):
			for part: String in arg.trim_prefix("kart=").split(","):
				var stats := load("res://kart/stats/%s.tres" % part) as KartStats
				if stats != null:
					_kart_types.append(stats)
		elif arg == "fantome":
			_preview_invisibility = true
		elif arg.begins_with("personnage="):
			only_character = arg.trim_prefix("personnage=")
		elif arg.begins_with("ulti="):
			ulti_arg = arg.trim_prefix("ulti=")
		elif arg.begins_with("circuit="):
			var name := arg.trim_prefix("circuit=")
			var file := "res://tracks/essai_looping.tres" if name == "looping" \
					else "res://tracks/circuit_%s.tres" % name
			var wanted := load(file) as TrackDef
			_autopilot.drive_in_plane = name == "looping"
			track_index = maxi(SessionScript.TRACKS.find(wanted), 0)
		elif arg.begins_with("objet="):
			only_item = arg.trim_prefix("objet=")
		else:
			seconds.append(arg.to_float())
	if seconds.is_empty():
		seconds = [1.0, 3.2, 6.0, 10.0, 15.0, 20.0, 26.0, 32.0]
	for second: float in seconds:
		_shot_frames.append(roundi(second * Simulation.TICK_RATE))
	_session = SESSION.instantiate()
	if joining:
		level = -1
	elif players > 1:
		var sources: Array[InputSource] = []
		for player: int in players:
			var autopilot := CaptureDriver.new()
			autopilot.drive_in_plane = _autopilot.drive_in_plane
			_autopilots.append(autopilot)
			sources.append(autopilot)
		_session.set("player_sources", sources)
	else:
		_session.set("player_source", _drift_demo() if scripted else _autopilot)
	_session.set("level", level)
	_session.set("quality_level", quality)
	_session.set("render_style", style)
	_session.set("laps", laps)
	_session.set("race_settings_path", "user://capture_sans_reglages_course.cfg")
	_session.set("item_preset", item_preset)
	_session.set("deck_model", deck_model)
	_session.set("colour_boxes", colour_boxes)
	_session.set("track_index", track_index)
	_session.set("stacked_views", stacked)
	if touch:
		_session.set("touch_enabled", true)
	if only_item != "":
		_only_item = load("res://items/objets/%s.tres" % only_item) as ItemDef
	if only_character != "":
		_only_character = load("res://abilities/personnages/%s.tres" % only_character) as CharacterDef
	if not ulti_arg.is_empty():
		if only_character == "passeur" and ulti_arg.is_valid_int():
			_trigger_ulti_lead = ulti_arg.to_int()
		elif ulti_arg.is_valid_float():
			_ulti_frame = roundi(ulti_arg.to_float() * Simulation.TICK_RATE)
		else:
			_only_ulti = load("res://abilities/personnages/%s.tres" % ulti_arg) as CharacterDef
	if _preview_invisibility:
		_character = preload("res://abilities/personnages/fantome.tres")
	var lineup: Array[CharacterDef] = []
	for player: int in players:
		var character := _only_ulti if _only_ulti != null else _only_character
		if player == 0 and _character != null:
			character = _character
		lineup.append(character)
	_session.set("characters", lineup)
	if not _kart_types.is_empty():
		var chosen_karts: Array[KartStats] = []
		for player: int in players:
			chosen_karts.append(_kart_types[mini(player, _kart_types.size() - 1)])
		_session.set("kart_types", chosen_karts)
	root.add_child(_session)
	if not _main_menu_arg.is_empty():
		_session.call_deferred("open_main_menu", 2, _main_menu_arg == "amis")


## Recorded from the very first tick, the countdown included.
func _drift_demo() -> InputSource:
	var frames: Array[KartInput] = []
	for i: int in Simulation.ticks(RaceManager.COUNTDOWN_TIME):
		frames.append(KartInput.new())
	for i: int in Simulation.ticks(2.0):
		frames.append(KartInput.create(1.0, 0.0, 0.0))
	for i: int in Simulation.ticks(2.0):
		frames.append(KartInput.create(1.0, 0.0, 1.0, true))
	for i: int in Simulation.ticks(3.0):
		frames.append(KartInput.create(1.0, 0.0, 0.0))
	return ReplayInputSource.new(frames)


func _process(_delta: float) -> bool:
	# The scene builds itself once the tree starts: hand the autopilot its kart
	# then. Until that, it simply sends nothing.
	if _autopilot.kart == null and _session.get("kart") != null:
		_autopilot.kart = _session.get("kart")
		var track: Track = _session.get("track")
		_autopilot.path = track.path
		var karts: Array[Kart] = []
		karts.assign(_session.get("karts"))
		var indices: Array[int] = []
		indices.assign(_session.get("player_indices"))
		for player: int in _autopilots.size():
			_autopilots[player].kart = karts[indices[player]]
			_autopilots[player].path = track.path
		if _show_performance:
			var hud: DrivingHud = _session.get("hud")
			if not hud.is_showing_performance():
				_session.call("toggle_performance")
		if _open_settings:
			var tuning: TuningPanel = _session.get("tuning")
			tuning.toggle()
		if _open_decks:
			_session.call("open_decks")
			if not _kart_types.is_empty():
				var screen: DeckScreen = _session.get("deck_screen")
				screen.move(0, DeckScreen.KART_ROW)
		if _only_item != null:
			# Boxes read the rules when they are taken: in time for the first.
			var items := (_session.get("race_manager") as RaceManager).items
			var rules := items.rules.duplicate() as ItemRules
			var only: Array[ItemDef] = [_only_item]
			rules.items = only
			if _only_item.bot_moment in [PowerDef.BotMoment.VISION_BEHIND,
					PowerDef.BotMoment.STEAL_BEHIND, PowerDef.BotMoment.DECOY_BEHIND]:
				rules.strong_chance = 0.0
			items.rules = rules
		if _character != null:
			var race_manager := _session.get("race_manager") as RaceManager
			if _preview_ulti and _character.ulti.bot_moment == PowerDef.BotMoment.LEADER_FAR \
					and indices.size() >= 2 and race_manager.phase == RaceManager.Phase.COUNTDOWN:
				# Seat player 2 at the front so the shot can show the caster and victim.
				var victim := indices[1]
				race_manager._place(victim, track.grid_transform(0))
				race_manager._place(0, track.grid_transform(victim))
				race_manager.race_started.connect(func() -> void:
					race_manager.karts[victim].add_boost(Simulation.ticks(2.5)), CONNECT_ONE_SHOT)
	if _full_gauges or _only_ulti != null:
		var race_manager: RaceManager = _session.get("race_manager")
		if race_manager.abilities.is_active():
			for index: int in _session.get("player_indices"):
				race_manager.abilities.gauges[index] = 1.0
	_frame += 1
	_update_ulti_preview()
	if _only_item != null:
		# Send a press before the photo to show these short-lived movements.
		var lead := 0
		var cloud := _only_item.cloud()
		match _only_item.bot_moment:
			PowerDef.BotMoment.CLOUD_TARGETS:
				if cloud != null and cloud.whole_track:
					lead = Simulation.ticks(cloud.form_time + 0.5)
			PowerDef.BotMoment.DODGE_HAZARD: lead = 6
			PowerDef.BotMoment.JUMP_HAZARD: lead = 14
			PowerDef.BotMoment.TELEPORT_AHEAD: lead = 8
			PowerDef.BotMoment.GRAPPLE_AHEAD: lead = 12
			PowerDef.BotMoment.MARK_AHEAD: lead = 15
			PowerDef.BotMoment.VISION_BEHIND: lead = 6
			PowerDef.BotMoment.FRAGILE_AHEAD: lead = 15
			PowerDef.BotMoment.STEAL_BEHIND: lead = 12
			PowerDef.BotMoment.DECOY_BEHIND: lead = 9
		if lead > 0:
			var preview := _shot_frames.has(_frame + lead)
			if preview and (_only_item.bot_moment == PowerDef.BotMoment.DECOY_BEHIND \
					or (cloud != null and cloud.whole_track)):
				_ready_preview_item()
			_autopilot.preview_item = preview
			for driver: CaptureDriver in _autopilots:
				driver.preview_item = preview
			if _only_item.bot_moment == PowerDef.BotMoment.STEAL_BEHIND:
				_preview_steal(preview)
	if _shot_frames.has(_frame):
		var image := root.get_viewport().get_texture().get_image()
		var path := _out_dir.path_join("capture_%04d.png" % _frame)
		if image.save_png(path) != OK:
			push_error("cannot write " + path)
			quit(1)
			return true
		print("Capture : ", path)
	return _frame >= _shot_frames.max()


func _update_ulti_preview() -> void:
	if _only_ulti != null:
		_preview_puppet()
		return
	var driver := _autopilot if _autopilots.is_empty() else _autopilots[0]
	driver.preview_ability = false
	var race: RaceManager = _session.get("race_manager")
	if not race.is_racing():
		return
	var index: int = _session.get("player_index")
	var press := _ulti_frame >= 0 and _frame == _ulti_frame
	if _preview_invisibility:
		press = _shot_frames.has(_frame + 18)
	elif _trigger_ulti_lead >= 0:
		press = _shot_frames.has(_frame + _trigger_ulti_lead)
	elif _preview_ulti:
		if race.abilities.ulti(index).bot_moment == PowerDef.BotMoment.NIGHT_AHEAD:
			press = not _night_fired and race.tick > race.go_tick + 30
			_night_fired = _night_fired or press
		else:
			press = _shot_frames.has(_frame + 4)
	if press:
		race.abilities.gauges[index] = 1.0
		driver.preview_ability = true


## For a steal photo, give the local thief and the next kart their props.
## The real item button and the real strike still perform the transfer.
func _preview_steal(preview: bool) -> void:
	_autopilot.preview_item = false
	for driver: CaptureDriver in _autopilots:
		driver.preview_item = false
	var race: RaceManager = _session.get("race_manager")
	if not preview or not race.is_racing():
		return
	var effect := _only_item.effects[0] as StealEffect
	var indices: Array[int] = _session.get("player_indices")
	for player: int in indices.size():
		var thief := indices[player]
		var victim := effect.target_in_reach(race.powers, thief)
		if victim < 0 or race.powers.is_protected(victim) or race.powers.passes(victim, null):
			continue
		race.items.held[thief] = _only_item
		race.items.uses_left[thief] = _only_item.uses
		race.items.ready_ticks[thief] = race.tick
		race.items.held[victim] = STEAL_PREVIEW_ITEM
		race.items.uses_left[victim] = STEAL_PREVIEW_ITEM.uses
		race.items.ready_ticks[victim] = race.tick
		var driver := _autopilot if _autopilots.is_empty() else _autopilots[player]
		driver.preview_item = true
		return


## Keep the requested demonstration reproducible even if the bots took all
## the boxes. The next press still goes through the usual item controls.
func _ready_preview_item() -> void:
	var race := _session.get("race_manager") as RaceManager
	if not race.is_racing():
		return
	var indices: Array[int] = _session.get("player_indices")
	var index := indices[0]
	race.items.held[index] = _only_item
	race.items.uses_left[index] = _only_item.uses
	race.items.ready_ticks[index] = race.tick


func _preview_puppet() -> void:
	_autopilot.preview_ability = false
	_autopilot.override_steer = NAN
	for driver: CaptureDriver in _autopilots:
		driver.preview_ability = false
		driver.override_steer = NAN
	var race := _session.get("race_manager") as RaceManager
	if not race.is_racing():
		return
	var indices: Array[int] = _session.get("player_indices")
	if _ulti_master >= 0 and PuppetEffect.controlled_by(race.powers, _ulti_master) >= 0:
		var player := indices.find(_ulti_master)
		var driver := _autopilot if _autopilots.is_empty() else _autopilots[player]
		driver.override_steer = -0.75
		return
	if _shot_frames.has(_frame + 45):
		for player: int in range(indices.size() - 1, -1, -1):
			var slot := indices[player]
			if race.powers.can_fire(slot, _only_ulti.ulti):
				_ulti_master = slot
				var driver := _autopilot if _autopilots.is_empty() else _autopilots[player]
				driver.preview_ability = true
				return
