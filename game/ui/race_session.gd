class_name RaceSession
extends Node3D
## The playable race, on the circuit chosen in the level menu (the grey
## circuit at first): 1 to 4 local players (split screen, docs §4.5) and
## bots up to 8 karts. First the players screen
## (each gamepad joins with A, the keyboard stays with player 1), then the
## bots' level, then the race. The local players start at the back of the
## grid; each local player picks a kart type (Équilibré by default, saved by
## player number; bots drive Équilibré by default, and player 1 can also tune
## sliders live in the settings menu). Boxes along the track hand out items, by one of the
## presets of the rules (ITEM_PRESETS), from mystery boxes or boxes of
## colour, as chosen in the level menu and saved for the next launch. Each
## local player's deck is chosen on the deck screen, from the level menu,
## and saved by player number; the bots get the rules' ready-made decks,
## dealt anew at every race. Every kart has a character, and so an ulti
## (docs §5.3): each local player's is chosen on the same screen, above the
## deck, and saved by player number; the bots get all characters dealt anew at
## every race, on a stream of their own (RaceManager.bot_characters).
## Alone, keyboard and any gamepad drive player 1 together.
## Entrée or Start restarts the race, Retour arrière (or Y on the finish
## screen) opens the level menu, J or Y there the players screen, C or
## Select switches that player's camera, Tab opens the settings, Échap quits.
## On touch screens there is no players screen: one player, as before.
## Built in code so the .tscn stays trivial.

## The circuits to choose from in the level menu, the first by default.
const TRACKS: Array[TrackDef] = [
	preload("res://tracks/circuit_gris.tres"),
	preload("res://tracks/circuit_angles.tres"),
	preload("res://tracks/circuit_limites.tres"),
	preload("res://tracks/essai_looping.tres"),
	preload("res://tracks/circuit_volcan.tres"),
]
const CUPS: Array[CupDef] = [
	preload("res://cups/coupe_essai.tres"),
]
const KART_STATS: KartStats = preload("res://kart/stats/equilibre.tres")
const KART_TYPES: Array[KartStats] = [
	KART_STATS,
	preload("res://kart/stats/vitesse.tres"),
	preload("res://kart/stats/acceleration.tres"),
	preload("res://kart/stats/maniabilite.tres"),
]
## How items are handed out (docs §5.3): the presets of the rules.
const ITEM_PRESETS: Array[ItemRules] = [
	preload("res://items/regles/entre_amis.tres"),
	preload("res://items/regles/competition.tres"),
]
const OPTIONAL_DECK_FOLDER := "res://items/decks/optionnels/"
const CHARACTERS: Array[CharacterDef] = [
	preload("res://abilities/personnages/fonceur.tres"),
	preload("res://abilities/personnages/gardien.tres"),
	preload("res://abilities/personnages/semeur.tres"),
	preload("res://abilities/personnages/rembobineur.tres"),
	preload("res://abilities/personnages/fantome.tres"),
	preload("res://abilities/personnages/noctambule.tres"),
	preload("res://abilities/personnages/escamoteur.tres"),
	preload("res://abilities/personnages/artificier.tres"),
	preload("res://abilities/personnages/marionnettiste.tres"),
	preload("res://abilities/personnages/colosse.tres"),
	preload("res://abilities/personnages/lilliput.tres"),
	preload("res://abilities/personnages/passeur.tres"),
	preload("res://abilities/personnages/fetard.tres"),
	preload("res://abilities/personnages/comete.tres"),
	preload("res://abilities/personnages/sosie.tres"),
	preload("res://abilities/personnages/duelliste.tres"),
]
const SKILLS: Array[BotSkill] = [
	preload("res://input/bots/facile.tres"),
	preload("res://input/bots/moyen.tres"),
	preload("res://input/bots/difficile.tres"),
]
## Karts in every race, local players and bots together.
const KART_COUNT: int = 8
## The local players take the first colours (player 1 red), the bots the
## rest, each bot named after its colour.
const KART_NAMES: Array[String] = ["Rouge", "Bleu", "Vert", "Jaune", "Violet", "Orange", "Cyan", "Blanc"]
const KART_COLORS: Array[Color] = [Color(0.85, 0.22, 0.2), Color(0.2, 0.45, 0.95), Color(0.25, 0.7, 0.3),
		Color(0.95, 0.8, 0.2), Color(0.6, 0.3, 0.85), Color(1.0, 0.55, 0.15), Color(0.2, 0.8, 0.85),
		Color(0.9, 0.9, 0.92)]
## Player 1's name when playing alone; together they are "Joueur 1" to 4.
const PLAYER_NAME: String = "Toi"
## Sun shadows reach this far, closer with 3 or 4 views (docs §4.5).
const SHADOW_DISTANCE: float = 80.0
const SPLIT_SHADOW_DISTANCE: float = 50.0
## Each race gets its own seed, from this one on.
const FIRST_SEED: int = 1

## Drives player 1 instead of keyboard and gamepad when set before the scene
## enters the tree (screenshots, smoke tests).
var player_source: InputSource
## Every local player's source, in player order, set before the scene enters
## the tree: as many players, and no players screen (tests, screenshots).
var player_sources: Array[InputSource] = []
## True while the race is played over the network: the settings menu (Tab or
## the touch button, a developer tool) is closed and will not open, since
## retuning the kart or pausing mid-race would split the machines' races.
var network_race: bool = false:
	set(value):
		network_race = value
		if tuning != null:
			tuning.locked = value
			if touch_controls != null:
				touch_controls.blocked = tuning.visible or (menu != null and menu.visible) \
						or (main_menu != null and main_menu.visible)
		if menu != null:
			menu.grand_prix_available = not value
			menu.elimination_available = not value
			menu.duo_available = not value
## Where the settings menu saves and the scene reads tuned values. Tests point
## them elsewhere so the player's own tuning never leaks into them.
var kart_settings_path: String = TuningStore.KART_PATH
var camera_settings_path: String = TuningStore.CAMERA_PATH
var gauge_settings_path: String = TuningStore.GAUGE_PATH
var sound_settings_path: String = TuningStore.SOUND_PATH
var quality_settings_path: String = TuningStore.QUALITY_PATH
## Platform name read at startup for the default graphics quality ("Android" -> Medium, PC -> High).
var platform_name: String = OS.get_name()
## True when running in a browser export (hides local Wi-Fi and shows the web Perf button).
var web_mode: bool = OS.has_feature("web")
## Active graphics quality (GraphicsQuality.Level). Negative before _ready() reads saved/default settings.
var quality_level: int = -1
## Active render style (CartoonStyle.Style). Negative before _ready() reads the saved one.
var render_style: int = -1
## Where the level menu's race choices are saved, and read back at start.
var race_settings_path: String = TuningStore.RACE_PATH
## Where the player profile (driver, money, career, unlocks) is stored.
var profile_path: String = PlayerProfile.DEFAULT_PATH
var profile: PlayerProfile
## Opens MainMenu at startup when true (enabled automatically for real launches
## when no level/sources were pre-set; defaults false for tests and tools).
var show_main_menu: bool = false
## Folder where saved replay files live. Tests point it elsewhere so the
## player's own replays are never touched.
var replays_dir: String = RaceReplay.REPLAY_DIR
## Where Time Trial records and ghosts live. Tests point them elsewhere so
## the player's own records and ghosts are never touched.
var time_trial_records_path: String = TimeTrialRecords.DEFAULT_PATH
var ghosts_dir: String = GhostRecording.GHOST_DIR
## Ghost visibility toggle (G key during Time Trial), kept for the session.
var ghost_enabled: bool = true
## How items are handed out: index in ITEM_PRESETS, and whether boxes have
## colours (else mystery boxes, by place). Choices saved at
## race_settings_path replace them at start; the level menu changes them.
var item_preset: int = 0
var colour_boxes: bool = false
var deck_model: int = ItemRules.DeckModel.CLASSIC
## Slipstream behind leading karts: disabled by default, saved beside the choices above.
var slipstream_enabled: bool = false
var key_enabled: bool = false
var duo_enabled: bool = false
## The circuit raced on, index in TRACKS: saved like the choices above.
var track_index: int = 0
## The Grand Prix cup to launch from the menu.
var cup_index: int = 0
## Two players: one view above the other instead of side by side (chosen on
## the players screen, kept in the race settings).
var stacked_views: bool = false
## Deck of each player number (index 0 for player 1), whether they play
## or not: saved ones read back at start, the default deck otherwise.
## Separate lists for classic (4 slots), model A and model B (6 slots).
var decks: Array[ItemDeck] = []
var decks_a: Array[ItemDeck] = []
var decks_b: Array[ItemDeck] = []
var _optional_decks: Array[ItemDeck] = []
## Character of each player number, likewise: saved ones, else
## default_character().
var characters: Array[CharacterDef] = []
## Kart type of each player number, likewise: saved ones, else KART_STATS (Équilibré).
var kart_types: Array[KartStats] = []
## On-screen buttons for touch screens. Tests force it.
var touch_enabled: bool = _detect_touchscreen()
## Bots' level, index in SKILLS. Below 0 the menus open at start; tests and
## tools set it to go straight to the countdown.
var level: int = -1
## Laps of each race, 0 for the track's own number (tests use fewer).
var laps: int = 0
## A benchmark fields only bots and uses the first kart for the local view.
var bench_kart_count: int = 0

var track: Track
var race_manager: RaceManager
## Every kart in slot order, and player 1's.
var karts: Array[Kart] = []
var kart: Kart
## Slot of each local player, in player order (they are the last slots),
## and player 1's.
var player_indices: Array[int] = []
var player_index: int = 0
## One view per local player, in player order; player 1's camera and
## displays.
var views: Array[PlayerView] = []
var camera: ChaseCamera
var hud: DrivingHud
var race_hud: RaceHud
var tuning: TuningPanel
var touch_controls: TouchControls
var join: JoinScreen
var menu: RaceMenu
var main_menu: MainMenu
var deck_screen: DeckScreen
var replays_screen: ReplaysScreen
var lobby_screen: LobbyScreen
var replay_hud: ReplayHud
var results: ResultsPanel
## The race's sound effects, one for the whole screen.
var audio: RaceAudio


var _races: int = 0
var _world: WorldEnvironment
var _sun: DirectionalLight3D
var _night_light: float = 0.0
var _environment: Environment
var _sky_material: ProceduralSkyMaterial
var _views_node: Node
var _backdrop: CanvasLayer
var _fixed_sources: Array[InputSource] = []
var _slot_colors: Array[Color] = []
var _recorder := ReplayRecorder.new()
var _in_replay: bool = false
var _active_replay: RaceReplay
var _replay_watched: int = 0
var _replay_verified: bool = false
var _in_time_trial: bool = false
var _ghost_recording: GhostRecording
var _ghost_playback: GhostRecording
var _ghost_view: GhostKartView
var _tt_target_record: TimeTrialRecords.Record
var _tt_lap_splits := PackedFloat64Array()
var _in_cup: bool = false
var _cup_state: CupState
var _cup_race_recorded: bool = false
var _in_elimination: bool = false
var _clouds_view: CloudsView
var _default_quality_level: int = GraphicsQuality.Level.HIGH
## Day light and sky of the active render style (CartoonStyle.day_palette).
var _performance_shown: bool = false
var _offline_choices: NetRaceConfig
## Ports of the local Wi-Fi game and announcements (tests use their own).
var network_game_port: int = NetLobby.GAME_PORT
var network_discovery_port: int = LanDiscovery.PORT
var _net_kart_sync: NetKartSync
var _quitting: bool = false
var _return_to_main_menu: bool = false
var _in_friends_flow: bool = false


## Configure a fresh scene before entering the tree.
func configure_bench(scenario: RaceBenchOptions.Scenario) -> void:
	bench_kart_count = scenario.karts
	track_index = TRACKS.find(load("res://tracks/circuit_%s.tres" % scenario.track) as TrackDef)
	quality_level = scenario.quality
	render_style = scenario.style
	level = 1
	# Keep items and driving active until the measured interval ends.
	laps = 99
	# Use the shipped race and camera settings on every device.
	race_settings_path = ""
	gauge_settings_path = ""
	camera_settings_path = ""


func _run_fingerprint(options: RaceFingerprint.Options) -> void:
	if not options.error.is_empty():
		push_error(options.error)
		get_tree().quit(1)
		return
	var runner := RaceFingerprint.new()
	var code: int = await runner.run_and_apply(self, get_tree(), options, true)
	get_tree().quit(code)


func _ready() -> void:
	if get_parent() == get_tree().root:
		var fingerprint_options := RaceFingerprint.parse_args(OS.get_cmdline_user_args(), true)
		if fingerprint_options.enabled:
			set_process(false)
			set_process_unhandled_input(false)
			_run_fingerprint.call_deferred(fingerprint_options)
			return
		var args := RaceBenchOptions.launch_arguments()
		if RaceBenchOptions.requested(args):
			set_process(false)
			set_process_unhandled_input(false)
			var bench := RaceBench.new()
			add_child(bench)
			bench.launch.call_deferred(args)
			return
	if get_parent() == get_tree().root and level < 0 and player_source == null \
			and player_sources.is_empty() and bench_kart_count == 0 \
			and OS.get_cmdline_user_args().is_empty():
		show_main_menu = true
	profile = PlayerProfile.load_from(profile_path)
	_default_quality_level = GraphicsQuality.default_level(platform_name)
	if quality_level < 0:
		quality_level = TuningStore.load_quality(quality_settings_path, platform_name)
	else:
		quality_level = GraphicsQuality.clamp_level(quality_level)
	if render_style < 0:
		render_style = TuningStore.load_style(quality_settings_path)
	render_style = CartoonStyle.clamp_style(render_style)
	_performance_shown = touch_enabled
	get_tree().node_added.connect(_on_node_added)
	_build_environment()
	var saved := TuningStore.load_race(race_settings_path)
	for i: int in TRACKS.size():
		if TRACKS[i].resource_path == String(saved.get("track", "")):
			track_index = i
	_build_track()

	race_manager = RaceManager.new()
	race_manager.name = "RaceManager"
	item_preset = clampi(int(saved.get("item_preset", item_preset)), 0, ITEM_PRESETS.size() - 1)
	deck_model = clampi(int(saved.get("deck_model", deck_model)), 0, ItemRules.DeckModel.size() - 1)
	stacked_views = bool(saved.get("stacked_views", stacked_views))
	colour_boxes = bool(saved.get("colour_boxes", colour_boxes))
	slipstream_enabled = bool(saved.get("slipstream", slipstream_enabled))
	key_enabled = bool(saved.get("key_enabled", key_enabled))
	duo_enabled = bool(saved.get("duo", duo_enabled))
	race_manager.slipstream_enabled = slipstream_enabled
	var deck_files := ResourceLoader.list_directory(OPTIONAL_DECK_FOLDER)
	deck_files.sort()
	for file: String in deck_files:
		if file.get_extension() == "tres":
			var deck := load(OPTIONAL_DECK_FOLDER + file) as ItemDeck
			if deck != null and deck.is_valid():
				_optional_decks.append(deck)
	_apply_item_choices()
	# Every preset shares these gauge rules: tuned ones replace them in place.
	TuningStore.load_gauge(RaceAbilities.DEFAULT_RULES, gauge_settings_path)
	TuningStore.load_sound(sound_settings_path)
	decks = TuningStore.load_decks(_item_pool(ItemRules.DeckModel.CLASSIC), race_settings_path,
			ItemRules.DeckModel.CLASSIC)
	decks_a = TuningStore.load_decks(_item_pool(ItemRules.DeckModel.MODEL_A), race_settings_path,
			ItemRules.DeckModel.MODEL_A)
	decks_b = TuningStore.load_decks(_item_pool(ItemRules.DeckModel.MODEL_B), race_settings_path,
			ItemRules.DeckModel.MODEL_B)
	for player: int in PlayerSlot.MAX_LOCAL_PLAYERS:
		if decks[player] == null:
			decks[player] = default_deck(ItemRules.DeckModel.CLASSIC)
		if decks_a[player] == null:
			decks_a[player] = default_deck(ItemRules.DeckModel.MODEL_A)
		if decks_b[player] == null:
			decks_b[player] = default_deck(ItemRules.DeckModel.MODEL_B)
	var saved_characters := TuningStore.load_characters(CHARACTERS, race_settings_path)
	while characters.size() < PlayerSlot.MAX_LOCAL_PLAYERS:
		characters.append(null)
	for player: int in characters.size():
		if characters[player] == null:
			characters[player] = saved_characters[player]
			if characters[player] == null and player == 0 and profile != null \
					and not profile.driver_path.is_empty():
				for candidate: CharacterDef in CHARACTERS:
					if candidate.resource_path == profile.driver_path:
						characters[player] = candidate
						break
			if characters[player] == null:
				characters[player] = default_character(player)
	var saved_kart_types := TuningStore.load_kart_types(KART_TYPES, race_settings_path)
	while kart_types.size() < PlayerSlot.MAX_LOCAL_PLAYERS:
		kart_types.append(null)
	for player: int in kart_types.size():
		if kart_types[player] == null:
			kart_types[player] = saved_kart_types[player]
			if kart_types[player] == null:
				kart_types[player] = KART_STATS
	race_manager.bot_characters = CHARACTERS.duplicate()
	add_child(race_manager)
	var items_view := RaceItemsView.new()
	items_view.name = "Objets"
	items_view.race_manager = race_manager
	add_child(items_view)
	var hazards_view := HazardsView.new()
	hazards_view.name = "Dangers"
	hazards_view.race_manager = race_manager
	add_child(hazards_view)
	var key_view := RaceKeyView.new()
	key_view.race_manager = race_manager
	add_child(key_view)
	var decoys_view := DecoysView.new()
	decoys_view.name = "Leurres"
	decoys_view.race_manager = race_manager
	add_child(decoys_view)

	var clones_view := ClonesView.new()
	clones_view.name = "Clones"
	clones_view.race_manager = race_manager
	add_child(clones_view)
	var clouds_view := CloudsView.new()
	clouds_view.name = "Nuages"
	clouds_view.race_manager = race_manager
	add_child(clouds_view)
	_clouds_view = clouds_view
	var flash_view := FlashView.new()
	flash_view.name = "Flashs"
	flash_view.race_manager = race_manager
	add_child(flash_view)
	var walls_view := WallsView.new()
	walls_view.name = "Murs"
	walls_view.race_manager = race_manager
	add_child(walls_view)
	var teleport_view := TeleportView.new()
	teleport_view.name = "Téléportations"
	teleport_view.race_manager = race_manager
	add_child(teleport_view)
	var rifts_view := RiftsView.new()
	rifts_view.name = "Failles"
	rifts_view.race_manager = race_manager
	add_child(rifts_view)
	race_manager.powers.kart_teleported.connect(teleport_view.show_jump)
	race_manager.powers.kart_rewound.connect(teleport_view.show_rewind)
	race_manager.powers.kart_teleported.connect(_on_kart_teleported)
	race_manager.powers.kart_swapped.connect(teleport_view.show_swap)
	race_manager.powers.kart_swapped.connect(_on_kart_swapped)
	var grapples_view := GrapplesView.new()
	grapples_view.name = "Grappins"
	grapples_view.race_manager = race_manager
	add_child(grapples_view)
	var potatoes_view := HotPotatoesView.new()
	potatoes_view.name = "Patates chaudes"
	potatoes_view.race_manager = race_manager
	add_child(potatoes_view)
	var inversions_view := InversionsView.new()
	inversions_view.name = "Inversions"
	inversions_view.race_manager = race_manager
	add_child(inversions_view)
	var fragile_view := FragileMarksView.new()
	fragile_view.name = "Fragile"
	fragile_view.race_manager = race_manager
	add_child(fragile_view)
	var puppets_view := PuppetsView.new()
	puppets_view.name = "Marionnettes"
	puppets_view.race_manager = race_manager
	add_child(puppets_view)
	var isolation_view := IsolationView.new()
	isolation_view.name = "Isolement"
	isolation_view.race_manager = race_manager
	add_child(isolation_view)
	var ulti_ready_view := UltiReadyView.new()
	ulti_ready_view.name = "UltisPretes"
	ulti_ready_view.race_manager = race_manager
	add_child(ulti_ready_view)
	var elimination_view := EliminationView.new()
	elimination_view.name = "Elimination"
	elimination_view.race_manager = race_manager
	add_child(elimination_view)
	audio = RaceAudio.new()
	audio.name = "Bruitages"
	audio.race_manager = race_manager
	add_child(audio)
	if touch_enabled:
		var layer := CanvasLayer.new()
		layer.name = "Tactile"
		layer.layer = 5
		add_child(layer)
		touch_controls = TouchControls.new()
		touch_controls.race_settings_path = race_settings_path
		touch_controls.item_hint_seen = bool(saved.get("item_aim_hint_seen", false))
		layer.add_child(touch_controls)
		if bench_kart_count > 0:
			touch_controls.set_process_input(false)
			touch_controls.item_hint_seen = true
		touch_controls.settings_requested.connect(_toggle_settings)
		touch_controls.restart_requested.connect(restart)
		touch_controls.performance_requested.connect(toggle_performance)
	var sources: Array[InputSource] = player_sources.duplicate()
	if sources.is_empty() and player_source != null:
		sources.append(player_source)
	if bench_kart_count == 0 and sources.is_empty() and touch_controls != null:
		var devices: Array[InputSource] = [KeyboardInputSource.new(),
				GamepadInputSource.new(GamepadInputSource.ANY_DEVICE), TouchInputSource.new(touch_controls)]
		sources.append(CombinedInputSource.new(devices))
	var choose_players := sources.is_empty() and level < 0

	_fixed_sources = sources.duplicate()
	# Each kart owns its own duplicate so players, bots and live tuning never
	# mutate the shared .tres resources or leak into another slot.
	for i: int in (bench_kart_count if bench_kart_count > 0 else KART_COUNT):
		var racer := Kart.new()
		racer.name = "Kart%d" % (i + 1)
		racer.stats = KART_STATS.duplicate() as KartStats
		add_child(racer)
		karts.append(racer)
	race_manager.kart_respawned.connect(_on_kart_respawned)
	race_manager.lap_completed.connect(_on_lap_completed)
	race_manager.kart_finished.connect(_on_kart_finished)
	race_manager.race_started.connect(_on_race_started)
	race_manager.tick_processed.connect(_on_tick_processed)

	_backdrop = CanvasLayer.new()
	_backdrop.name = "Fond"
	_backdrop.layer = -2
	var black := ColorRect.new()
	black.color = Color(0.02, 0.02, 0.03)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(black)
	add_child(_backdrop)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_views_node = Node.new()
	_views_node.name = "Vues"
	add_child(_views_node)
	join = JoinScreen.new()
	join.colors.assign(KART_COLORS.slice(0, PlayerSlot.MAX_LOCAL_PLAYERS))
	join.stacked = stacked_views
	set_players(sources if not sources.is_empty() else join.roster.sources())

	tuning = TuningPanel.new()
	tuning.kart = kart
	tuning.base_stats = kart_types[0]
	tuning.camera = camera
	tuning.race_manager = race_manager
	tuning.hud = hud
	tuning.kart_settings_path = kart_settings_path
	tuning.camera_settings_path = camera_settings_path
	tuning.gauge = RaceAbilities.DEFAULT_RULES
	tuning.gauge_settings_path = gauge_settings_path
	tuning.sound_settings_path = sound_settings_path
	tuning.quality_settings_path = quality_settings_path
	tuning.quality_level = quality_level
	tuning.default_quality_level = _default_quality_level
	tuning.quality_changed.connect(_on_quality_changed)
	tuning.render_style = render_style
	tuning.style_changed.connect(set_render_style)
	add_child(tuning)
	tuning.locked = network_race

	results = ResultsPanel.new()
	results.race_manager = race_manager
	results.player_indices = player_indices
	results.restart_requested.connect(restart)
	results.menu_requested.connect(open_menu)
	results.save_replay_requested.connect(save_current_replay)
	results.replays_requested.connect(open_replays)
	results.cup_standings_requested.connect(show_cup_standings)
	results.cup_next_race_requested.connect(next_cup_race)
	results.restart_requested.connect(audio.play_menu.bind(&"menu_valider"))
	results.menu_requested.connect(audio.play_menu.bind(&"menu_retour"))
	results.save_replay_requested.connect(audio.play_menu.bind(&"menu_valider"))
	results.replays_requested.connect(audio.play_menu.bind(&"menu_retour"))
	results.cup_standings_requested.connect(audio.play_menu.bind(&"menu_valider"))
	results.cup_next_race_requested.connect(audio.play_menu.bind(&"menu_valider"))
	add_child(results)
	race_manager.race_finished.connect(_on_race_finished)
	menu = RaceMenu.new()
	menu.touch = touch_enabled
	menu.network_available = not web_mode and platform_name in ["Windows", "Linux", "macOS"]
	menu.grand_prix_available = not network_race
	menu.elimination_available = not network_race
	menu.duo_available = not network_race
	menu.track_name = TRACKS[track_index].display_name
	menu.shortcut = TRACKS[track_index].has_shortcut()
	menu.has_portal = TRACKS[track_index].portal != null
	menu.laps = laps if laps > 0 else TRACKS[track_index].laps
	menu.players = race_manager.local_human_count()
	menu.bots = karts.size() - menu.players
	menu.presets.assign(ITEM_PRESETS)
	menu.preset = item_preset
	menu.colour_boxes = colour_boxes
	menu.deck_model = deck_model
	menu.slipstream = slipstream_enabled
	menu.key_enabled = key_enabled
	menu.duo = duo_enabled
	menu.level_chosen.connect(start_race)
	menu.players_requested.connect(open_players)
	menu.main_menu_requested.connect(_on_race_menu_main_menu)
	menu.decks_requested.connect(open_decks)
	menu.replays_requested.connect(open_replays)
	menu.network_requested.connect(open_network)
	menu.grand_prix_requested.connect(start_cup)
	menu.elimination_requested.connect(start_elimination)
	menu.time_trial_requested.connect(start_time_trial)
	menu.track_requested.connect(next_track)
	menu.laps_changed.connect(_on_laps_changed)
	menu.items_changed.connect(_on_items_changed)
	menu.deck_model_changed.connect(_on_deck_model_changed)
	menu.slipstream_changed.connect(_on_slipstream_changed)
	menu.key_changed.connect(_on_key_changed)
	menu.duo_changed.connect(_on_duo_changed)
	menu.menu_sound.connect(audio.play_menu)
	add_child(menu)
	_sync_menu_identity()
	deck_screen = DeckScreen.new()
	deck_screen.touch = touch_enabled
	deck_screen.closed.connect(_on_decks_closed)
	deck_screen.menu_sound.connect(audio.play_menu)
	add_child(deck_screen)
	replays_screen = ReplaysScreen.new()
	replays_screen.touch = touch_enabled
	replays_screen.replays_dir = replays_dir
	replays_screen.replay_chosen.connect(_on_replay_chosen)
	replays_screen.closed.connect(_on_replays_closed)
	replays_screen.menu_sound.connect(audio.play_menu)
	add_child(replays_screen)
	main_menu = MainMenu.new()
	main_menu.network_available = menu.network_available
	main_menu.character_pool = CHARACTERS
	main_menu.kart_pool = KART_TYPES
	main_menu.quick_race_requested.connect(_on_main_menu_quick_race)
	main_menu.mode_race_requested.connect(_on_main_menu_mode_race)
	main_menu.players_requested.connect(_on_main_menu_players)
	main_menu.network_requested.connect(_on_main_menu_network)
	main_menu.replays_requested.connect(_on_main_menu_replays)
	main_menu.decks_requested.connect(_on_main_menu_decks)
	main_menu.settings_requested.connect(_toggle_settings)
	main_menu.character_selected.connect(_on_main_menu_character_selected)
	main_menu.kart_selected.connect(_on_main_menu_kart_selected)
	main_menu.menu_sound.connect(audio.play_menu)
	add_child(main_menu)
	replay_hud = ReplayHud.new()
	replay_hud.race_manager = race_manager
	replay_hud.kart_step_requested.connect(switch_replay_kart)
	replay_hud.pause_toggled.connect(toggle_replay_pause)
	replay_hud.speed_selected.connect(set_replay_speed)
	replay_hud.restart_requested.connect(restart_replay)
	replay_hud.exit_requested.connect(open_replays)
	add_child(replay_hud)
	replay_hud.set_touch(touch_enabled)
	join.confirmed.connect(_on_players_confirmed)
	join.cancelled.connect(_on_players_cancelled)
	join.layout_changed.connect(_on_layout_changed)
	join.menu_sound.connect(audio.play_menu)
	add_child(join)
	_apply_quality()
	if level >= 0:
		start_race(level)
	elif show_main_menu:
		open_main_menu()
	elif choose_players:
		open_players()
	else:
		open_menu()


func _exit_tree() -> void:
	var vp := get_viewport()
	if vp != null:
		GraphicsQuality.reset_compositor_viewport(vp)


## Seats `sources.size()` local players (1 to 4) at the back of the grid,
## bots in front up to KART_COUNT karts, and gives each player a view.
## Everything stands still on the grid afterwards.
func set_players(sources: Array[InputSource]) -> void:
	var colors: Array[Color] = []
	var race_slots := _initial_slots(sources, colors)
	_assign_player_indices(race_slots)
	var humans := player_indices.size() if bench_kart_count == 0 else 0
	_seat_grid(race_slots, colors, FIRST_SEED + _races, humans, karts.size() - humans)


func _initial_slots(sources: Array[InputSource], colors: Array[Color]) -> Array[PlayerSlot]:
	var humans := clampi(sources.size(), 1, PlayerSlot.MAX_LOCAL_PLAYERS)
	if bench_kart_count > 0:
		humans = 0
	var bots := karts.size() - humans
	var skill := SKILLS[clampi(level, 0, SKILLS.size() - 1)] if level >= 0 else SKILLS[1]
	var race_slots := _bot_grid(humans, bots, skill, colors)
	for player: int in humans:
		var index := race_slots.size()
		var seat := PlayerSlot.new(index, PlayerSlot.Kind.LOCAL_HUMAN, sources[player], player + 1,
				PLAYER_NAME if humans == 1 else "Joueur %d" % (player + 1))
		seat.deck = _active_decks()[player]
		seat.character = characters[player]
		seat.kart_stats = kart_types[player]
		race_slots.append(seat)
		colors.append(KART_COLORS[player])
	return race_slots


func _assign_player_indices(race_slots: Array[PlayerSlot]) -> void:
	player_indices.clear()
	for player_num: int in range(1, PlayerSlot.MAX_LOCAL_PLAYERS + 1):
		for i: int in race_slots.size():
			if race_slots[i].is_local_human() and race_slots[i].local_player_number == player_num:
				player_indices.append(i)
				break


func _bot_grid(humans: int, bots: int, skill: BotSkill, colors: Array[Color]) -> Array[PlayerSlot]:
	var race_slots: Array[PlayerSlot] = []
	for i: int in bots:
		var palette_index := humans + i
		var bot_name := KART_NAMES[palette_index] if palette_index < KART_NAMES.size() else "Bot %d" % (i + 1)
		var bot := PlayerSlot.bot(i, skill, bot_name)
		bot.kart_stats = KART_STATS
		race_slots.append(bot)
		colors.append(KART_COLORS[palette_index] if palette_index < KART_COLORS.size() else
				Color.from_hsv(float(i - KART_COLORS.size()) * 0.25 + 0.08, 0.45, 0.65))
	return race_slots


func _seat_grid(race_slots: Array[PlayerSlot], colors: Array[Color], seed_value: int,
		humans: int, bots: int) -> void:
	_slot_colors = colors.duplicate()
	race_manager.stop()
	race_manager.setup(seed_value, race_slots)
	race_manager.slipstream_enabled = slipstream_enabled
	_apply_item_choices()
	for i: int in karts.size():
		karts[i].stats = _stats_for_slot(race_slots[i])
		karts[i].apply_stats()
	_rebuild_kart_visuals(race_slots, colors)
	race_manager.set_karts(karts)
	race_manager.set_track(track)
	race_manager.place_on_grid()
	if bench_kart_count > 0:
		player_indices.append(0)
	player_index = player_indices[0]
	kart = karts[player_index]
	_build_views()
	if tuning != null:
		tuning.kart = kart
		tuning.base_stats = kart_types[0]
		tuning.camera = camera
		tuning.hud = hud
		tuning.refresh()
	if results != null:
		results.player_indices = player_indices
	if menu != null:
		menu.players = humans
		menu.bots = bots
		menu.refresh_title()
		menu.refresh_items()


## A new race against bots of `chosen` level (index in SKILLS): karts on the
## grid, countdown running.
func start_race(chosen: int) -> void:
	_exit_replay()
	_exit_time_trial()
	_exit_cup()
	_exit_elimination()
	level = clampi(chosen, 0, SKILLS.size() - 1)
	for slot: PlayerSlot in race_manager.slots:
		var bot := slot.input_source as BotInputSource
		if bot != null:
			bot.skill = SKILLS[level]
	var seed_value := FIRST_SEED + _races
	_races += 1
	_begin_race(seed_value)


## Starts a local Elimination race (1 to 4 local players + bots) using all
## ordinary race settings: every 30 s the last-placed kart is eliminated.
func start_elimination(chosen: int = -1, interval_override: int = -1) -> void:
	if network_race or _offline_choices != null:
		return
	_exit_replay()
	_exit_time_trial()
	_exit_cup()
	_exit_elimination()
	if chosen >= 0:
		level = clampi(chosen, 0, SKILLS.size() - 1)
	elif level < 0:
		level = 1
	for slot: PlayerSlot in race_manager.slots:
		var bot := slot.input_source as BotInputSource
		if bot != null:
			bot.skill = SKILLS[level]
	for player: int in player_indices.size():
		var slot_index := player_indices[player]
		var seat := race_manager.slots[slot_index]
		seat.deck = _active_decks()[player]
		seat.character = characters[player]
		seat.kart_stats = kart_types[player]
		karts[slot_index].stats = _stats_for_slot(seat)
		karts[slot_index].apply_stats()
	_apply_item_choices()
	_in_elimination = true
	race_manager.elimination_enabled = true
	race_manager.elimination_interval_ticks = interval_override if interval_override > 0 \
			else Simulation.ticks(EliminationState.INTERVAL_SECONDS)
	var seed_value := FIRST_SEED + _races
	_races += 1
	_begin_race(seed_value)


func _exit_elimination() -> void:
	if not _in_elimination:
		return
	_in_elimination = false
	race_manager.elimination_enabled = false
	race_manager.elimination_interval_ticks = Simulation.ticks(EliminationState.INTERVAL_SECONDS)
	race_manager.key_enabled = false
	race_manager.stop()
	race_manager.end_race()
	for racer: Kart in karts:
		racer.visible = true
	if results != null:
		results.visible = false
	_clear_views()
	_sync_karts(KART_COUNT)
	if track == null or track.definition != TRACKS[track_index]:
		_replace_track(TRACKS[track_index])
	race_manager.bot_characters = CHARACTERS.duplicate()
	race_manager.bot_kart_types = []
	set_players(_current_sources())


func _begin_race(seed_value: int, override_laps: int = -1) -> void:
	race_manager.key_enabled = key_enabled and not _in_time_trial and not network_race and bench_kart_count <= 0
	race_manager.duo_enabled = (_cup_state.duo_enabled if _in_cup and _cup_state != null else duo_enabled) \
			and not _in_time_trial and not _in_elimination and not network_race and bench_kart_count <= 0
	var active_laps := override_laps if override_laps >= 0 else laps
	race_manager.start_race(active_laps, seed_value, _net_kart_sync != null)
	_update_kart_team_colors()
	if network_race or _in_time_trial:
		_recorder.stop()
	else:
		_recorder.begin(race_manager, _slot_colors, ITEM_PRESETS[item_preset].resource_path)
	results.replay_mode = false
	results.network_race = network_race
	results.time_trial_mode = _in_time_trial
	results.cup_mode = _in_cup
	if _in_cup and _cup_state != null:
		results.cup_name = _cup_state.cup.display_name
		results.cup_race_number = _cup_state.race_index + 1
		results.cup_total_races = _cup_state.race_count()
		results.cup_track_name = track.definition.display_name
		results.cup_finished = false
	if replay_hud != null:
		replay_hud.visible = false
	menu.close()
	if main_menu != null:
		main_menu.close()
	join.close()
	if lobby_screen != null:
		lobby_screen.hide()
	if replays_screen != null:
		replays_screen.close()
	results.visible = false
	# Space (drift) must not press a menu button left with the focus.
	get_viewport().gui_release_focus()
	if touch_controls != null:
		touch_controls.visible = true
		touch_controls.blocked = tuning.visible
	for view: PlayerView in views:
		view.hud.set_help_shown(true)
		view.camera.snap()
	race_manager.start()
	tuning.resume_blocked = false
	tuning.refresh()


## Starts a solo Time Trial on the selected circuit: player 1 alone, no bots,
## no items or boxes, no ulti, no slipstream, with best-run ghost playback.
func start_time_trial() -> void:
	_exit_replay()
	_exit_cup()
	_exit_elimination()
	_in_time_trial = true
	_recorder.stop()
	race_manager.stop()
	race_manager.end_race()
	_clear_net_kart_sync()
	network_race = false
	_clear_ghost_view()
	_ghost_recording = null
	_ghost_playback = null
	_tt_target_record = null
	_tt_lap_splits.clear()

	var sources := _current_sources()
	var p1_source := sources[0] if not sources.is_empty() else InputSource.new()
	var seat := PlayerSlot.new(0, PlayerSlot.Kind.LOCAL_HUMAN, p1_source, 1, PLAYER_NAME)
	seat.deck = _active_decks()[0]
	seat.character = characters[0]
	seat.kart_stats = kart_types[0]
	var race_slots: Array[PlayerSlot] = [seat]
	var colors: Array[Color] = [KART_COLORS[0]]
	player_indices = [0]
	kart = null
	if tuning != null:
		tuning.kart = null
		tuning.camera = null
		tuning.hud = null
	_clear_views()
	_sync_karts(1)

	var seed_value := FIRST_SEED + _races
	_races += 1
	race_manager.bot_decks = []
	race_manager.bot_characters = []
	race_manager.bot_kart_types = []
	_seat_grid(race_slots, colors, seed_value, 1, 0)
	race_manager.items.rules = null
	race_manager.abilities.enabled = false
	race_manager.slipstream_enabled = false

	var active_laps := laps if laps > 0 else track.definition.laps
	var track_id := TimeTrialRecords.track_key(track.definition)
	_tt_target_record = TimeTrialRecords.load_record(track_id, active_laps, time_trial_records_path)
	_tt_lap_splits.clear()
	_ghost_recording = GhostRecording.new()
	_ghost_recording.track_id = track_id
	_ghost_recording.laps = active_laps
	_ghost_recording.kart_stats_path = seat.kart_stats.resource_path if seat.kart_stats != null else ""
	_ghost_recording.body_color = KART_COLORS[0]
	_ghost_playback = GhostRecording.load_file(GhostRecording.file_path(track_id, active_laps, ghosts_dir))

	_begin_race(seed_value)
	for view: PlayerView in views:
		view.race_hud.time_trial = true
		view.race_hud.set_time_trial_record(_tt_target_record)
	if _ghost_playback != null:
		_ghost_view = GhostKartView.new()
		_ghost_view.name = "Fantome"
		_ghost_view.recording = _ghost_playback
		_ghost_view.race_manager = race_manager
		_ghost_view.ghost_enabled = ghost_enabled
		add_child(_ghost_view)


func _exit_time_trial() -> void:
	if not _in_time_trial:
		return
	_in_time_trial = false
	_clear_ghost_view()
	_ghost_recording = null
	_ghost_playback = null
	_tt_target_record = null
	_tt_lap_splits.clear()
	race_manager.stop()
	race_manager.end_race()
	race_manager.abilities.enabled = true
	race_manager.slipstream_enabled = slipstream_enabled
	if results != null:
		results.time_trial_mode = false
		results.visible = false
	_clear_views()
	_sync_karts(KART_COUNT)
	race_manager.bot_characters = CHARACTERS.duplicate()
	set_players(_current_sources())


func _clear_ghost_view() -> void:
	if _ghost_view != null:
		_ghost_view.free()
		_ghost_view = null


func toggle_ghost() -> void:
	if not _in_time_trial:
		return
	ghost_enabled = not ghost_enabled
	if _ghost_view != null:
		_ghost_view.ghost_enabled = ghost_enabled
	if hud != null:
		hud.notify("Fantôme : visible" if ghost_enabled else "Fantôme : caché")


## Starts a local Grand Prix cup (1 to 4 local players + bots) using the
## selected difficulty, items, decks, characters, kart types and slipstream.
func start_cup(chosen: int = -1, cup: CupDef = null, cup_seed_override: int = -1) -> void:
	if network_race or _offline_choices != null:
		return
	_exit_replay()
	_exit_time_trial()
	_exit_elimination()
	_clear_cup_state()
	var chosen_cup := cup if cup != null else CUPS[clampi(cup_index, 0, CUPS.size() - 1)]
	if chosen_cup == null or not chosen_cup.is_valid():
		return
	if chosen >= 0:
		level = clampi(chosen, 0, SKILLS.size() - 1)
	elif level < 0:
		level = 1
	if karts.size() != KART_COUNT:
		_sync_karts(KART_COUNT)
	var cup_seed := cup_seed_override if cup_seed_override >= 0 else (FIRST_SEED + _races)
	if cup_seed_override < 0:
		_races += 1
	var initial_colors: Array[Color] = []
	var initial_slots := _initial_slots(_current_sources(), initial_colors)
	_cup_state = CupState.new()
	_cup_state.setup(chosen_cup, cup_seed, initial_slots, initial_colors, duo_enabled)
	_in_cup = true
	_start_cup_race()


func _start_cup_race() -> void:
	if not _in_cup or _cup_state == null:
		return
	_cup_race_recorded = false
	var target_track := _cup_state.current_track()
	if target_track != null and (track == null or track.definition != target_track):
		_replace_track(target_track)
	var colors: Array[Color] = []
	var race_slots := _cup_state.build_race_slots(_current_sources(), colors)
	_assign_player_indices(race_slots)
	var humans := player_indices.size()
	var bots := race_slots.size() - humans
	var race_seed := _cup_state.current_race_seed()
	_seat_grid(race_slots, colors, race_seed, humans, bots)
	if _cup_state.race_index == 0:
		race_manager.bot_characters = CHARACTERS.duplicate()
	else:
		race_manager.bot_decks = []
		race_manager.bot_characters = []
		race_manager.bot_kart_types = []
	var race_laps := laps if laps > 0 else _cup_state.cup.laps
	_begin_race(race_seed, race_laps)
	if _cup_state.race_index == 0:
		_cup_state.capture_dealt_slots(race_manager.slots)


func show_cup_standings() -> void:
	if not _in_cup or _cup_state == null:
		return
	if not _cup_race_recorded:
		if race_manager.progress != null:
			_cup_state.record_race(race_manager.progress.standings)
		_cup_race_recorded = true
	race_manager.stop()
	results.open_cup_standings(_cup_state)


func next_cup_race() -> void:
	if not _in_cup or _cup_state == null or _cup_state.is_finished():
		return
	if _cup_state.advance():
		_start_cup_race()


func _clear_cup_state() -> void:
	_in_cup = false
	_cup_state = null
	_cup_race_recorded = false


func _exit_cup() -> void:
	if not _in_cup:
		return
	_clear_cup_state()
	race_manager.stop()
	race_manager.end_race()
	if results != null:
		results.cup_mode = false
		results.visible = false
	_clear_views()
	_sync_karts(KART_COUNT)
	if track == null or track.definition != TRACKS[track_index]:
		_replace_track(TRACKS[track_index])
	race_manager.bot_characters = CHARACTERS.duplicate()
	race_manager.bot_kart_types = []
	set_players(_current_sources())


func open_network() -> void:
	if not menu.network_available or _offline_choices != null:
		return
	_exit_time_trial()
	_exit_cup()
	_exit_elimination()
	_wait_on_grid()
	if tuning.visible:
		tuning.toggle()
	menu.close()
	if main_menu != null:
		main_menu.close()
	join.close()
	_ensure_lobby()
	lobby_screen.friends_mode = _in_friends_flow
	var choices := _race_choices()
	choices.laps = clampi(track.definition.laps, 1, 9)
	choices.bot_level = level if level >= 0 else 1
	for model: int in ItemRules.DeckModel.size():
		lobby_screen.lobby.decks[model] = NetRaceConfig.deck_paths(_active_decks(model)[0], model)
	lobby_screen.open(choices, characters[0], kart_types[0])


func _ensure_lobby() -> void:
	if lobby_screen != null:
		return
	if get_parent() == get_tree().root:
		get_tree().auto_accept_quit = false
		get_tree().root.close_requested.connect(_quit)
	lobby_screen = LobbyScreen.new()
	lobby_screen.name = "Wifi"
	lobby_screen.race_settings_path = race_settings_path
	lobby_screen.game_port = network_game_port
	lobby_screen.discovery_port = network_discovery_port
	lobby_screen.menu_sound.connect(audio.play_menu)
	lobby_screen.closed.connect(_on_lobby_closed)
	add_child(lobby_screen)
	lobby_screen.lobby.race_started.connect(start_network_race)
	lobby_screen.lobby.room_reopened.connect(_return_to_lobby)
	lobby_screen.lobby.host_left.connect(_on_host_left)


func start_network_race(config: NetRaceConfig, local_peer_id: int) -> void:
	if not config.players.any(func(player: Dictionary) -> bool: return player["peer_id"] == local_peer_id):
		return
	_exit_replay()
	_exit_elimination()
	_ensure_lobby()
	if _offline_choices == null:
		_offline_choices = _race_choices()
	lobby_screen.initial_settings = config
	race_manager.stop()
	_clear_net_kart_sync()
	network_race = true
	_apply_race_choices(config)

	var human_count := config.players.size()
	var bots := KART_COUNT - human_count
	var colors: Array[Color] = []
	var race_slots := _bot_grid(human_count, bots, SKILLS[level], colors)
	if local_peer_id != NetLobby.HOST_ID:
		for bot: PlayerSlot in race_slots:
			bot.input_source = InputSource.new()
	var devices: Array[InputSource] = [KeyboardInputSource.new(),
			GamepadInputSource.new(GamepadInputSource.ANY_DEVICE)]
	var local_source := CombinedInputSource.new(devices)
	player_indices.clear()
	for player: int in human_count:
		var entry := config.players[player]
		var index := race_slots.size()
		var is_local: bool = entry["peer_id"] == local_peer_id
		var kind := PlayerSlot.Kind.LOCAL_HUMAN if is_local else PlayerSlot.Kind.REMOTE
		var seat := PlayerSlot.new(index, kind, local_source if is_local else InputSource.new(),
				1 if is_local else 0, entry["name"])
		seat.character = CHARACTERS[NetRaceConfig.resource_index(CHARACTERS, entry["character_path"])]
		seat.kart_stats = KART_TYPES[NetRaceConfig.resource_index(KART_TYPES, entry["kart_stats_path"])]
		seat.deck = NetRaceConfig.read_deck(entry["decks"][deck_model], deck_model)
		if seat.deck == null:
			seat.deck = default_deck()
		race_slots.append(seat)
		colors.append(KART_COLORS[player])
		if is_local:
			player_indices.append(index)
	_seat_grid(race_slots, colors, config.race_seed, 1, bots)
	hud.network_lobby = lobby_screen.lobby
	_net_kart_sync = NetKartSync.new()
	add_child(_net_kart_sync)
	_net_kart_sync.setup(race_manager, lobby_screen.lobby, local_peer_id, SKILLS[level])
	_begin_race(config.race_seed)


func _race_choices() -> NetRaceConfig:
	var choices := NetRaceConfig.new()
	choices.track_path = TRACKS[track_index].resource_path
	choices.laps = laps
	choices.item_preset = item_preset
	choices.colour_boxes = colour_boxes
	choices.deck_model = deck_model
	choices.slipstream = slipstream_enabled
	choices.bot_level = level
	return choices


func _apply_race_choices(choices: NetRaceConfig) -> void:
	track_index = NetRaceConfig.resource_index(TRACKS, choices.track_path)
	if TRACKS[track_index] != track.source_definition():
		_replace_track(TRACKS[track_index])
	laps = choices.laps
	item_preset = choices.item_preset
	colour_boxes = choices.colour_boxes
	deck_model = choices.deck_model
	slipstream_enabled = choices.slipstream
	level = choices.bot_level


func _return_to_lobby() -> void:
	_clear_net_kart_sync()
	_wait_on_grid()
	lobby_screen.show_room()


func _restore_offline_race() -> void:
	if _offline_choices == null:
		return
	race_manager.stop()
	_clear_net_kart_sync()
	network_race = false
	results.network_race = false
	_apply_race_choices(_offline_choices)
	_offline_choices = null
	set_players(_current_sources())
	_wait_on_grid()


func _on_host_left() -> void:
	var was_driving := _net_kart_sync != null
	_restore_offline_race()
	if was_driving:
		menu.open(level if level >= 0 else 1, NetLobby.HOST_LEFT)


func _clear_net_kart_sync() -> void:
	if _net_kart_sync != null:
		_net_kart_sync.free()
		_net_kart_sync = null
	race_manager.driven_elsewhere.clear()
	race_manager.wait_for_host_results = false


func _on_lobby_closed() -> void:
	_restore_offline_race()
	if _return_to_main_menu:
		_return_to_main_menu = false
		open_main_menu(MainMenu.Tab.HOME, true)
	else:
		open_menu()


func _quit() -> void:
	if _quitting:
		return
	_quitting = true
	if lobby_screen != null:
		await lobby_screen.lobby.leave_gracefully()
	get_tree().quit()


## The same race again, at the same level (or the menu, if none was chosen).
func restart() -> void:
	if _offline_choices != null:
		open_menu()
		return
	if _in_replay:
		restart_replay()
		return
	if _in_time_trial:
		start_time_trial()
		return
	if _in_elimination:
		start_elimination(level)
		return
	if _in_cup:
		if not results.visible:
			return
		if results.cup_view == ResultsPanel.CupView.RACE:
			show_cup_standings()
		elif _cup_state != null and not _cup_state.is_finished():
			next_cup_race()
		else:
			open_menu()
		return
	if level < 0:
		open_menu()
	else:
		start_race(level)


## Everything stops on the grid while the bots' level is chosen: the race
## is given up, and the settings menu cannot set it running again.
func open_menu() -> void:
	if _offline_choices != null:
		if lobby_screen.lobby.role == NetLobby.Role.HOST and lobby_screen.lobby.in_race:
			lobby_screen.lobby.reopen_room()
		else:
			lobby_screen.lobby.withdraw_from_race()
			_return_to_lobby()
		return
	_return_to_main_menu = false
	_exit_replay()
	_exit_time_trial()
	_exit_cup()
	_exit_elimination()
	_recorder.stop()
	_wait_on_grid()
	if main_menu != null:
		main_menu.close()
	join.close()
	if replays_screen != null:
		replays_screen.close()
	_sync_menu_identity()
	menu.friends_mode = _in_friends_flow
	menu.open(level if level >= 0 else 1)


## Opens the main menu "E" on `tab` (or in the "Entre amis" space when `friends` is true).
func open_main_menu(tab: int = MainMenu.Tab.HOME, friends: bool = false) -> void:
	if _offline_choices != null:
		open_menu()
		return
	_return_to_main_menu = false
	_in_friends_flow = friends
	_exit_replay()
	_exit_time_trial()
	_exit_cup()
	_exit_elimination()
	_recorder.stop()
	_wait_on_grid()
	menu.close()
	join.close()
	if replays_screen != null:
		replays_screen.close()
	if deck_screen != null:
		deck_screen.visible = false
	if lobby_screen != null:
		lobby_screen.hide()
	if main_menu != null:
		main_menu.profile = profile
		main_menu.selected_character = characters[0]
		main_menu.selected_kart = kart_types[0]
		main_menu.deck_summary_text = DeckScreen.summary(_active_decks()[0])
		main_menu.network_available = menu.network_available
		main_menu.input_blocked = tuning != null and tuning.visible
		main_menu.open(tab, friends)
	if touch_controls != null:
		touch_controls.blocked = true


func _on_race_menu_main_menu() -> void:
	open_main_menu(MainMenu.Tab.HOME, _in_friends_flow)


func _on_main_menu_quick_race() -> void:
	if main_menu != null:
		main_menu.close()
	_in_friends_flow = false
	_return_to_main_menu = false
	_wait_on_grid()
	_sync_menu_identity()
	menu.friends_mode = false
	menu.open_mode_select(level if level >= 0 else 1)


func _on_main_menu_mode_race(mode: StringName) -> void:
	if main_menu != null:
		main_menu.close()
	_in_friends_flow = true
	_return_to_main_menu = false
	var target_mode := mode
	if mode == &"duo":
		target_mode = &"race"
		if not duo_enabled:
			duo_enabled = true
			menu.duo = true
			TuningStore.save_duo(true, race_settings_path)
	_wait_on_grid()
	_sync_menu_identity()
	menu.friends_mode = true
	menu.open(level if level >= 0 else 1, "", target_mode)


func _on_main_menu_players() -> void:
	if main_menu != null:
		main_menu.close()
	_in_friends_flow = true
	_return_to_main_menu = true
	open_players()


func _on_main_menu_network() -> void:
	if main_menu != null:
		main_menu.close()
	_in_friends_flow = true
	_return_to_main_menu = true
	open_network()


func _on_main_menu_replays() -> void:
	if main_menu != null:
		main_menu.close()
	_in_friends_flow = true
	_return_to_main_menu = true
	open_replays()


func _on_main_menu_decks() -> void:
	if main_menu != null:
		main_menu.close()
	_return_to_main_menu = true
	open_decks()


func _on_replays_closed() -> void:
	if _return_to_main_menu:
		_return_to_main_menu = false
		open_main_menu(MainMenu.Tab.HOME, true)
	else:
		open_menu()


func _on_main_menu_character_selected(character: CharacterDef) -> void:
	characters[0] = character
	if not player_indices.is_empty():
		race_manager.slots[player_indices[0]].character = character
	TuningStore.save_characters(characters, race_settings_path)
	if profile != null:
		profile.driver_path = character.resource_path
		profile.save(profile_path)


func _on_main_menu_kart_selected(kart_stats: KartStats) -> void:
	kart_types[0] = kart_stats
	if not player_indices.is_empty():
		var slot_index := player_indices[0]
		var slot := race_manager.slots[slot_index]
		slot.kart_stats = kart_stats
		karts[slot_index].stats = _stats_for_slot(slot)
		karts[slot_index].apply_stats()
		_rebuild_kart_visual(slot_index, KART_COLORS[0], slot.local_player_number, slot)
	if tuning != null:
		tuning.base_stats = kart_types[0]
		tuning.refresh()
	TuningStore.save_kart_types(kart_types, race_settings_path)


## Opens the Replays screen from the main menu or after a replay.
func open_replays() -> void:
	if _offline_choices != null:
		return
	_exit_replay()
	_exit_time_trial()
	_exit_cup()
	_exit_elimination()
	_recorder.stop()
	_wait_on_grid()
	menu.close()
	if main_menu != null:
		main_menu.close()
	join.close()
	if deck_screen != null:
		deck_screen.visible = false
	get_viewport().gui_release_focus()
	replays_screen.friends_mode = _in_friends_flow
	replays_screen.replays_dir = replays_dir
	replays_screen.open()


## Saves the current or finished race into `replays_dir`.
func save_current_replay() -> Dictionary:
	if network_race:
		return {"ok": false, "path": "", "error": "Aucun replay en course Wi-Fi."}
	var replay := _recorder.build_replay()
	if replay == null:
		results.mark_replay_saved("Aucun replay à enregistrer.", false)
		return {"ok": false, "path": "", "error": "Aucun replay à enregistrer."}
	var res := replay.save_in_dir(replays_dir)
	if bool(res["ok"]):
		results.mark_replay_saved("Replay enregistré : %s" % String(res["path"]).get_file(), true)
	else:
		results.mark_replay_saved(String(res["error"]), false)
	return res


## Starts watching `replay` with every kart driven by ReplayInputSource.
func start_replay(replay: RaceReplay) -> void:
	_recorder.stop()
	_in_replay = true
	_active_replay = replay
	_replay_verified = false
	menu.close()
	if main_menu != null:
		main_menu.close()
	join.close()
	if replays_screen != null:
		replays_screen.close()
	results.visible = false
	tuning.visible = false
	tuning.resume_blocked = true

	var target_track := replay.track_def()
	if target_track != null and (track == null or track.source_definition() != target_track):
		_replace_track(target_track)

	_clear_views()
	var replay_slots := replay.build_slots()
	_sync_karts(replay_slots.size())
	for i: int in karts.size():
		karts[i].stats = replay.build_slot_kart_stats(i)
		karts[i].apply_stats()
	var colors: Array[Color] = []
	for info: RaceReplay.SlotInfo in replay.slots:
		colors.append(info.color)
	_rebuild_kart_visuals(replay_slots, colors)

	race_manager.stop()
	race_manager.bot_decks = []
	race_manager.bot_characters = []
	race_manager.bot_kart_types = []
	race_manager.setup(replay.race_seed, replay_slots)
	race_manager.slipstream_enabled = replay.slipstream_enabled
	race_manager.elimination_enabled = replay.elimination_enabled
	race_manager.elimination_interval_ticks = replay.elimination_interval_ticks
	race_manager.key_enabled = replay.key_enabled
	race_manager.duo_enabled = replay.duo_enabled
	race_manager.items.rules = replay.build_item_rules()
	race_manager.items.deck_model = replay.deck_model
	race_manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR if replay.colour_boxes \
			else RaceItems.FamilyChoice.BY_PLACE
	race_manager.set_karts(karts)
	race_manager.set_track(track)
	race_manager.tick = replay.start_tick
	race_manager.start_race(replay.laps, replay.race_seed)
	_update_kart_team_colors()
	race_manager.playback_speed = 1
	race_manager.stop_at_tick = replay.end_tick

	var locals := replay.local_player_indices()
	_replay_watched = locals[0] if not locals.is_empty() else 0
	_build_replay_view()

	results.player_indices = locals
	results.replay_mode = true
	results.time_trial_mode = false
	results.replay_check_text = ""
	if touch_controls != null:
		touch_controls.visible = false
		touch_controls.blocked = true
	replay_hud.watched_slot = _replay_watched
	replay_hud.playback_speed = 1
	replay_hud.visible = true
	replay_hud.refresh()
	get_viewport().gui_release_focus()
	if replay.tick_count == 0:
		_finish_replay_check()
	else:
		race_manager.start()


func restart_replay() -> void:
	if _in_replay and _active_replay != null:
		start_replay(_active_replay)


func toggle_replay_pause() -> void:
	if not _in_replay or _replay_verified:
		return
	race_manager.running = not race_manager.running
	replay_hud.refresh()


func set_replay_speed(speed: int) -> void:
	if not _in_replay:
		return
	var chosen := speed if ReplayHud.SPEEDS.has(speed) else 1
	race_manager.playback_speed = chosen
	replay_hud.playback_speed = chosen
	replay_hud.refresh()


func cycle_replay_speed() -> void:
	if not _in_replay:
		return
	var idx := ReplayHud.SPEEDS.find(race_manager.playback_speed)
	set_replay_speed(ReplayHud.SPEEDS[(idx + 1) % ReplayHud.SPEEDS.size()])


func step_replay_speed(delta_index: int) -> void:
	if not _in_replay:
		return
	var idx := ReplayHud.SPEEDS.find(race_manager.playback_speed)
	if idx < 0:
		idx = 0
	set_replay_speed(ReplayHud.SPEEDS[clampi(idx + delta_index, 0, ReplayHud.SPEEDS.size() - 1)])


func switch_replay_kart(step: int) -> void:
	if not _in_replay or karts.is_empty():
		return
	set_replay_kart(posmod(_replay_watched + step, karts.size()))


func set_replay_kart(index: int) -> void:
	if not _in_replay or karts.is_empty() or views.is_empty():
		return
	_replay_watched = clampi(index, 0, karts.size() - 1)
	var target_kart := karts[_replay_watched]
	var view := views[0]
	view.slot_index = _replay_watched
	view.kart = target_kart
	view.camera.target = target_kart
	var player := race_manager.slots[_replay_watched].local_player_number
	view.camera.cull_mask = (view.camera.cull_mask & ~(InvisibilityView.PRIVATE_LAYERS | IsolationView.PRIVATE_LAYERS)) \
			| InvisibilityView.layer_for(player) | IsolationView.pair_layer_for(player)
	view.camera.set_cull_mask_value(KartVisual.KART_LAYER, true)
	view.camera.snap()
	view._update_night_mask()
	view._update_isolation_layers()
	view.screen_effects.player_index = _replay_watched
	view.screen_effects.kart = target_kart
	view.screen_effects._flash_left = 0.0
	view.hud.kart = target_kart
	view.race_hud.reset_for_kart(_replay_watched)
	audio.set_players([_replay_watched])
	kart = target_kart
	player_index = _replay_watched
	replay_hud.watched_slot = _replay_watched
	replay_hud.refresh()


func _on_replay_chosen(replay: RaceReplay, _path: String) -> void:
	start_replay(replay)


func _exit_replay() -> void:
	if not _in_replay:
		return
	_in_replay = false
	_active_replay = null
	_replay_verified = false
	race_manager.stop()
	race_manager.elimination_enabled = false
	race_manager.elimination_interval_ticks = Simulation.ticks(EliminationState.INTERVAL_SECONDS)
	race_manager.key_enabled = false
	race_manager.playback_speed = 1
	race_manager.stop_at_tick = -1
	if replay_hud != null:
		replay_hud.visible = false
	if results != null:
		results.replay_mode = false
		results.visible = false
	_clear_views()
	_sync_karts(KART_COUNT)
	if track == null or track.source_definition() != TRACKS[track_index]:
		_replace_track(TRACKS[track_index])
	race_manager.bot_characters = CHARACTERS.duplicate()
	if touch_controls != null:
		touch_controls.visible = true
	set_players(_current_sources())


func _current_sources() -> Array[InputSource]:
	return _fixed_sources if not _fixed_sources.is_empty() else join.roster.sources()


func _sync_karts(count: int, stats: KartStats = null) -> void:
	while karts.size() > count:
		var removed: Kart = karts.pop_back()
		remove_child(removed)
		removed.free()
	while karts.size() < count:
		var racer := Kart.new()
		racer.name = "Kart%d" % (karts.size() + 1)
		racer.stats = stats if stats != null else KART_STATS.duplicate() as KartStats
		add_child(racer)
		karts.append(racer)
	for racer: Kart in karts:
		racer.stats = stats if stats != null else KART_STATS.duplicate() as KartStats
		racer.apply_stats()


func _rebuild_kart_visuals(race_slots: Array[PlayerSlot], colors: Array[Color]) -> void:
	for i: int in karts.size():
		var color := colors[i] if i < colors.size() else Color.WHITE
		_rebuild_kart_visual(i, color, race_slots[i].local_player_number, race_slots[i])


func _replace_track(definition: TrackDef) -> void:
	if track != null:
		remove_child(track)
		track.free()
	track = Track.new()
	track.name = "Circuit"
	track.definition = definition
	add_child(track)
	race_manager.set_track(track)


## The next circuit of TRACKS, karts on its grid, the level menu still
## open: it holds from the next race on, and for the next launch.
func next_track() -> void:
	_wait_on_grid()
	track_index = (track_index + 1) % TRACKS.size()
	TuningStore.save_track(TRACKS[track_index].resource_path, race_settings_path)
	# Gone at once, so that nothing finds its ground any more.
	remove_child(track)
	track.free()
	_build_track()
	race_manager.set_track(track)
	race_manager.place_on_grid()
	for view: PlayerView in views:
		view.camera.track = track
		view.camera.snap()
	_sync_menu_identity()
	menu.refresh_title()


func _sync_menu_identity() -> void:
	if menu == null:
		return
	var current_track := TRACKS[track_index]
	menu.track_name = current_track.display_name
	menu.track_road_color = current_track.road_colors[0] if not current_track.road_colors.is_empty() \
			else Color(0.55, 0.57, 0.62)
	menu.track_grass_color = current_track.grass_colors[0] if not current_track.grass_colors.is_empty() \
			else Color(0.28, 0.48, 0.25)
	menu.shortcut = current_track.has_shortcut()
	menu.has_portal = current_track.portal != null
	menu.laps = laps if laps > 0 else current_track.laps
	menu.driver_name = characters[0].display_name if not characters.is_empty() and characters[0] != null else ""
	menu.kart_name = kart_types[0].display_name if not kart_types.is_empty() and kart_types[0] != null else ""


func _on_laps_changed(new_laps: int) -> void:
	laps = clampi(new_laps, 1, 9)


## The players screen, everything waiting on the grid as for the level menu;
## the players are seated again once it is confirmed.
func open_players() -> void:
	if _offline_choices != null:
		return
	_exit_time_trial()
	_exit_cup()
	_exit_elimination()
	_wait_on_grid()
	menu.close()
	if main_menu != null:
		main_menu.close()
	get_viewport().gui_release_focus()
	join.friends_mode = _in_friends_flow
	join.open()


## The deck screen, one panel per local player, everything waiting on the
## grid; the level menu comes back once it is closed.
func open_decks() -> void:
	_exit_time_trial()
	_exit_cup()
	_exit_elimination()
	_wait_on_grid()
	menu.close()
	if main_menu != null:
		main_menu.close()
	join.close()
	get_viewport().gui_release_focus()
	var count := player_indices.size()
	deck_screen.deck_model = deck_model
	deck_screen.pool = _item_pool(deck_model)
	deck_screen.ready_made = _ready_decks(deck_model)
	deck_screen.decks.assign(_active_decks().slice(0, count))
	deck_screen.character_pool = CHARACTERS
	deck_screen.characters.assign(characters.slice(0, count))
	deck_screen.kart_pool = KART_TYPES
	deck_screen.kart_types.assign(kart_types.slice(0, count))
	deck_screen.names.clear()
	deck_screen.colors.clear()
	for player: int in count:
		deck_screen.names.append(race_manager.slots[player_indices[player]].display_name)
		deck_screen.colors.append(KART_COLORS[player])
	# Players set by a test or a tool have no gamepad of their own.
	deck_screen.pads.assign(join.roster.pads if player_sources.is_empty() else [JoinRoster.NO_PAD])
	deck_screen.open()


static func _detect_touchscreen() -> bool:
	if DisplayServer.is_touchscreen_available():
		return true
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var js := Engine.get_singleton("JavaScriptBridge")
		if js != null:
			var detected: Variant = js.call("eval",
					"('ontouchstart' in window) || (navigator.maxTouchPoints > 0) || (window.matchMedia && window.matchMedia('(pointer: coarse)').matches)",
					true)
			return bool(detected)
	return false


## Character of `player` (0 for player 1) before they choose: one each,
## in turn, so that players together start apart.
static func default_character(player: int) -> CharacterDef:
	return CHARACTERS[player % CHARACTERS.size()]


## A copy of the rules' default deck (their first ready-made one) for `model`.
func default_deck(model: int = deck_model) -> ItemDeck:
	var ready_made := ITEM_PRESETS[item_preset].ready_decks(model)
	return ready_made[0].duplicate() as ItemDeck if not ready_made.is_empty() else null


func _active_decks(model: int = deck_model) -> Array[ItemDeck]:
	match model:
		ItemRules.DeckModel.MODEL_A:
			return decks_a
		ItemRules.DeckModel.MODEL_B:
			return decks_b
	return decks


## Switches the camera of `player` (0 for player 1) between following the
## kart's motion and its nose.
func toggle_camera(player: int = 0) -> void:
	var view := views[clampi(player, 0, views.size() - 1)]
	view.camera.follows_motion = not view.camera.follows_motion
	if not _in_replay:
		tuning.refresh()
	view.hud.notify("Caméra : suit le mouvement" if view.camera.follows_motion else "Caméra : suit le nez")


## Player (0 to 3) holding gamepad `device`; player 1 for a gamepad that
## has not joined (alone, every gamepad drives player 1).
func player_of_pad(device: int) -> int:
	return maxi(join.roster.player_of(device) - 1, 0) if player_sources.is_empty() else 0


func _unhandled_input(event: InputEvent) -> void:
	if bench_kart_count > 0:
		return
	var key := event as InputEventKey
	if join.visible or deck_screen.visible or (replays_screen != null and replays_screen.visible) \
			or (lobby_screen != null and lobby_screen.visible) \
			or (main_menu != null and main_menu.visible):
		# These screens take Entrée, arrows, Échap and gamepads themselves.
		if key != null and key.pressed and key.physical_keycode == KEY_ESCAPE \
				and main_menu != null and main_menu.visible and not main_menu.in_friends \
				and main_menu.active_tab == MainMenu.Tab.HOME:
			_quit()
		return
	if _in_replay and not menu.visible:
		_handle_replay_input(event)
		return
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
			restart()
		elif key.physical_keycode == KEY_BACKSPACE:
			open_menu()
		elif key.physical_keycode == KEY_C:
			toggle_camera()
		elif key.physical_keycode == KEY_G and _in_time_trial and not menu.visible:
			toggle_ghost()
		elif key.physical_keycode == KEY_TAB:
			_toggle_settings()
		elif key.physical_keycode == KEY_ESCAPE:
			_quit()
	var button := event as InputEventJoypadButton
	if button != null and button.pressed and not menu.visible:
		if button.button_index == JOY_BUTTON_START:
			restart()
		elif button.button_index == JOY_BUTTON_BACK:
			toggle_camera(player_of_pad(button.device))
		elif button.button_index == JOY_BUTTON_Y and results.visible:
			# A bot drives the finished player home: Y is free for the menu.
			open_menu()


func _handle_replay_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_ESCAPE:
			get_tree().quit()
		elif key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
			restart_replay()
		elif key.physical_keycode == KEY_BACKSPACE:
			open_replays()
		elif key.physical_keycode == KEY_C:
			toggle_camera()
		elif key.physical_keycode == KEY_SPACE or key.physical_keycode == KEY_P:
			toggle_replay_pause()
		elif key.physical_keycode == KEY_V or key.physical_keycode == KEY_F:
			cycle_replay_speed()
		elif key.physical_keycode == KEY_UP:
			step_replay_speed(1)
		elif key.physical_keycode == KEY_DOWN:
			step_replay_speed(-1)
		elif key.physical_keycode == KEY_LEFT or key.physical_keycode == KEY_Q or key.physical_keycode == KEY_A:
			switch_replay_kart(-1)
		elif key.physical_keycode == KEY_RIGHT or key.physical_keycode == KEY_D:
			switch_replay_kart(1)
		elif key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
			var slot := int(key.physical_keycode) - int(KEY_1)
			if slot < karts.size():
				set_replay_kart(slot)
		elif key.physical_keycode >= KEY_KP_1 and key.physical_keycode <= KEY_KP_9:
			var slot := int(key.physical_keycode) - int(KEY_KP_1)
			if slot < karts.size():
				set_replay_kart(slot)
		return
	var button := event as InputEventJoypadButton
	if button != null and button.pressed:
		if button.button_index == JOY_BUTTON_START:
			restart_replay()
		elif button.button_index == JOY_BUTTON_BACK:
			toggle_camera()
		elif button.button_index == JOY_BUTTON_A and not results.visible:
			toggle_replay_pause()
		elif button.button_index == JOY_BUTTON_X:
			cycle_replay_speed()
		elif button.button_index == JOY_BUTTON_B or (button.button_index == JOY_BUTTON_Y and results.visible):
			open_replays()
		elif button.button_index == JOY_BUTTON_LEFT_SHOULDER or button.button_index == JOY_BUTTON_DPAD_LEFT:
			switch_replay_kart(-1)
		elif button.button_index == JOY_BUTTON_RIGHT_SHOULDER or button.button_index == JOY_BUTTON_DPAD_RIGHT:
			switch_replay_kart(1)


## Opens or closes the settings menu; while it is open the touch buttons
## under it stand down.
func _toggle_settings() -> void:
	if _in_replay:
		return
	tuning.toggle()
	if main_menu != null:
		main_menu.input_blocked = tuning.visible
	if touch_controls != null:
		touch_controls.blocked = tuning.visible or menu.visible or (main_menu != null and main_menu.visible)


func toggle_performance() -> void:
	if views.is_empty() or views[0].hud == null:
		return
	views[0].hud.toggle_performance()


func _on_performance_toggled(shown: bool) -> void:
	_performance_shown = shown


func _on_quality_changed(level: int) -> void:
	quality_level = GraphicsQuality.clamp_level(level)
	_apply_quality()


## Sky, sun and ambient light of the active style.
func _apply_style_light() -> void:
	var level := _active_quality()
	CartoonStyle.apply_to_environment(_environment, render_style, level)
	CartoonStyle.apply_to_world(_world, _sky_material, render_style, level)
	CartoonStyle.apply_to_rendering(render_style, level)
	_apply_night_light()


func _apply_night_light() -> void:
	var day := CartoonStyle.day_palette(render_style)
	var sun: Color = day["sun_color"]
	var ambient: Color = day["ambient_color"]
	var sky: Color = day["sky_top"]
	var horizon: Color = day["sky_horizon"]
	var ground: Color = day["ground_bottom"]
	_sun.rotation_degrees = day["sun_rotation"]
	_sun.light_color = sun.lerp(Color(0.52, 0.65, 0.92), _night_light)
	_sun.light_energy = lerpf(day["sun_energy"], 0.20, _night_light)
	_environment.ambient_light_energy = lerpf(day["ambient_energy"], 0.23, _night_light)
	_environment.ambient_light_color = ambient.lerp(Color(0.40, 0.53, 0.80), _night_light)
	_sky_material.sky_top_color = sky.lerp(Color(0.008, 0.012, 0.024), _night_light)
	_sky_material.sky_horizon_color = horizon.lerp(Color(0.028, 0.040, 0.083), _night_light)
	_sky_material.ground_horizon_color = _sky_material.sky_horizon_color
	_sky_material.ground_bottom_color = ground.lerp(Color(0.015, 0.020, 0.037), _night_light)


func _update_night_light() -> void:
	var intensity := 0.0
	for racer: Kart in karts:
		var mark := BlackNightEffect.on_kart(racer)
		if mark != null:
			intensity = maxf(intensity, (mark.effect as BlackNightEffect).opacity(mark.ticks_left))
	if intensity != _night_light:
		_night_light = intensity
		_apply_night_light()


## Switches the render style during play (menu).
func set_render_style(style: int) -> void:
	render_style = CartoonStyle.clamp_style(style)
	if _environment != null:
		_apply_style_light()
	_update_decor()
	_apply_quality()


## New meshes (karts, items, effects) take the style once their material is set.
func _on_node_added(node: Node) -> void:
	if render_style != CartoonStyle.Style.CLASSIC and node is MeshInstance3D and is_ancestor_of(node):
		_style_new_mesh.call_deferred(node)


## Untyped: the mesh may be freed before the deferred call runs.
func _style_new_mesh(node: Variant) -> void:
	if not is_instance_valid(node):
		return
	var instance := node as MeshInstance3D
	if instance != null and instance.is_inside_tree():
		CartoonStyle.apply_to_mesh(instance,
				CartoonStyle.effects_enabled(render_style, _active_quality()), render_style)


func _active_quality() -> int:
	return GraphicsQuality.clamp_level(quality_level) if quality_level >= 0 else _default_quality_level


func _apply_quality() -> void:
	var level := _active_quality()
	var root_vp := get_viewport()
	if root_vp != null:
		if views.size() <= 1 and (views.is_empty() or views[0].viewport == null):
			GraphicsQuality.apply_to_viewport(root_vp, level)
		else:
			GraphicsQuality.reset_compositor_viewport(root_vp)
	for view: PlayerView in views:
		view.apply_quality(level)
		view.apply_style(render_style)
	if _sun != null:
		GraphicsQuality.apply_to_sun(_sun, level, views.size())
	if _environment != null:
		_apply_style_light()
	if _clouds_view != null:
		_clouds_view.set_quality(level)
	for index: int in karts.size():
		for child: Node in karts[index].get_children():
			if child is KartVisual:
				(child as KartVisual).set_quality(level, index in player_indices)
	CartoonStyle.apply_to_tree(self, render_style, CartoonStyle.effects_enabled(render_style, level))


func _process(_delta: float) -> void:
	_update_night_light()
	if not _in_replay and touch_controls != null and not player_indices.is_empty():
		var index := player_indices[0]
		var item := race_manager.items.usable_item(index) if not race_manager.is_eliminated(index) else null
		touch_controls.item_can_aim_back = (not race_manager.powers.is_isolated(index)
				and item != null and item.can_aim_back)


func _clear_views() -> void:
	for old: PlayerView in views:
		old.free()
	views.clear()


func _build_views() -> void:
	_clear_views()
	var active_quality := _active_quality()
	var areas := PlayerView.layout(player_indices.size(), stacked_views)
	for player: int in player_indices.size():
		var view := PlayerView.new()
		view.name = "Joueur%d" % (player + 1)
		view.slot_index = player_indices[player]
		view.race_manager = race_manager
		view.kart = karts[player_indices[player]]
		view.area = areas[player]
		view.text_scale = PlayerView.scale_for(areas.size(), stacked_views)
		view.compact = touch_enabled
		view.reads_keys = player == 0
		view.camera_settings_path = camera_settings_path
		view.quality_level = active_quality
		view.render_style = render_style
		_views_node.add_child(view)
		views.append(view)
	audio.set_players(player_indices)
	camera = views[0].camera
	hud = views[0].hud
	race_hud = views[0].race_hud
	if touch_enabled:
		hud.use_touch_layout()
	hud.set_web_perf_button(web_mode)
	hud.set_performance_shown(_performance_shown)
	hud.performance_toggled.connect(_on_performance_toggled)
	_backdrop.visible = views.size() > 1
	_apply_quality()


func _build_replay_view() -> void:
	_clear_views()
	var active_quality := _active_quality()
	player_index = _replay_watched
	kart = karts[player_index]
	var view := PlayerView.new()
	view.name = "Replay"
	view.slot_index = _replay_watched
	view.race_manager = race_manager
	view.kart = kart
	view.area = PlayerView.FULL
	view.text_scale = 1.0
	view.compact = touch_enabled
	view.reads_keys = true
	view.camera_settings_path = camera_settings_path
	view.quality_level = active_quality
	view.render_style = render_style
	_views_node.add_child(view)
	views.append(view)
	audio.set_players([_replay_watched])
	camera = view.camera
	hud = view.hud
	race_hud = view.race_hud
	race_hud.is_replay = true
	hud.set_help_shown(false)
	if touch_enabled:
		hud.use_touch_layout()
	hud.set_web_perf_button(web_mode)
	hud.set_performance_shown(_performance_shown)
	hud.performance_toggled.connect(_on_performance_toggled)
	camera.snap()
	_backdrop.visible = false
	_apply_quality()


## Everything stops on the grid for a menu: the race is given up, and the
## settings menu cannot set it running again.
func _build_track() -> void:
	track = Track.new()
	track.name = "Circuit"
	track.definition = TRACKS[track_index]
	add_child(track)
	_update_decor()


## Scenery shown for all stylised modes, built on the first need and hidden in Actuel.
func _update_decor() -> void:
	if track == null or track.path == null:
		return
	var decor := track.get_node_or_null("Decor") as Node3D
	var show_decor := render_style != CartoonStyle.Style.CLASSIC
	if decor == null and show_decor:
		if track.definition.world == &"pirates":
			decor = PirateDecor.build(track)
		else:
			decor = CartoonDecor.build(track)
		track.add_child(decor)
	if decor != null:
		decor.visible = show_decor
		decor.process_mode = Node.PROCESS_MODE_INHERIT if show_decor else Node.PROCESS_MODE_DISABLED


func _wait_on_grid() -> void:
	race_manager.stop()
	race_manager.end_race()
	_update_kart_team_colors()
	tuning.resume_blocked = true
	tuning.refresh()
	results.visible = false
	race_manager.place_on_grid()
	for view: PlayerView in views:
		view.camera.snap()
		# The menus say what matters; the help comes back with the countdown.
		view.hud.set_help_shown(false)
	if touch_controls != null:
		touch_controls.blocked = true


## The level menu switched how items are handed out: it holds from the
## next race on, and for the next launch.
func _on_items_changed(preset: int, colours: bool) -> void:
	item_preset = preset
	colour_boxes = colours
	_apply_item_choices()
	TuningStore.save_race(item_preset, colour_boxes, race_settings_path)


func _on_deck_model_changed(model: int) -> void:
	deck_model = model
	var active := _active_decks()
	for player: int in player_indices.size():
		race_manager.slots[player_indices[player]].deck = active[player]
	_apply_item_choices()
	TuningStore.save_deck_model(deck_model, race_settings_path)


func _on_slipstream_changed(enabled: bool) -> void:
	slipstream_enabled = enabled
	race_manager.slipstream_enabled = enabled
	TuningStore.save_slipstream(slipstream_enabled, race_settings_path)


func _on_key_changed(enabled: bool) -> void:
	key_enabled = enabled
	TuningStore.save_key_enabled(enabled, race_settings_path)


func _on_duo_changed(enabled: bool) -> void:
	duo_enabled = enabled
	TuningStore.save_duo(enabled, race_settings_path)


func _apply_item_choices() -> void:
	var deck_seats := _deck_seats()
	var rules := ITEM_PRESETS[item_preset]
	if deck_model == ItemRules.DeckModel.CLASSIC:
		# An optional deck enters the bot deal once a player chooses an
		# item outside the preset's pool.
		for index: int in deck_seats:
			var deck := race_manager.slots[index].deck
			if deck == null or deck.items().all(func(item: ItemDef) -> bool: return rules.items.has(item)):
				continue
			rules = rules.duplicate() as ItemRules
			rules.items = _item_pool(ItemRules.DeckModel.CLASSIC)
			rules.decks = _ready_decks(ItemRules.DeckModel.CLASSIC).filter(func(candidate: ItemDeck) -> bool:
				return candidate.bot_requires_item == null or _chosen_decks_have(candidate.bot_requires_item))
			break
		race_manager.bot_decks = rules.decks
	else:
		var preset_pool := rules.pool_for(deck_model)
		for index: int in deck_seats:
			var deck := race_manager.slots[index].deck
			if deck == null or deck.items6().all(func(item: ItemDef) -> bool: return preset_pool.has(item)):
				continue
			rules = rules.duplicate() as ItemRules
			rules.items = _item_pool(ItemRules.DeckModel.MODEL_A)
			break
		race_manager.bot_decks = rules.ready_decks(deck_model)
	race_manager.items.rules = rules
	race_manager.items.deck_model = deck_model
	race_manager.items.family_choice = RaceItems.FamilyChoice.BY_COLOUR if colour_boxes \
			else RaceItems.FamilyChoice.BY_PLACE


func _deck_seats() -> Array[int]:
	if not network_race:
		return player_indices
	var seats: Array[int] = []
	for slot: PlayerSlot in race_manager.slots:
		if slot.kind != PlayerSlot.Kind.BOT:
			seats.append(slot.index)
	return seats


func _chosen_decks_have(item: ItemDef) -> bool:
	for index: int in _deck_seats():
		var deck := race_manager.slots[index].deck
		if deck != null and deck.active_items().has(item):
			return true
	return false


func _ready_decks(model: int = deck_model) -> Array[ItemDeck]:
	if model == ItemRules.DeckModel.CLASSIC:
		return ITEM_PRESETS[item_preset].decks + _optional_decks
	return ITEM_PRESETS[item_preset].ready_decks(model)


## The items decks are made of, for `model`.
func _item_pool(model: int = deck_model) -> Array[ItemDef]:
	var pool := ITEM_PRESETS[item_preset].items.duplicate()
	for deck: ItemDeck in _optional_decks:
		for item: ItemDef in deck.items():
			if not pool.has(item):
				pool.append(item)
	if model != ItemRules.DeckModel.MODEL_B:
		return pool
	var pool_b: Array[ItemDef] = []
	for item: ItemDef in pool:
		if item.slot_tier != ItemDef.SlotTier.NONE and not pool_b.has(item):
			pool_b.append(item)
		var strong := item.strong_version as ItemDef
		if strong != null and strong.slot_tier != ItemDef.SlotTier.NONE and not pool_b.has(strong):
			pool_b.append(strong)
	return pool_b


func _stats_for_slot(slot: PlayerSlot) -> KartStats:
	var chosen := slot.kart_stats if slot.kart_stats != null else KART_STATS
	var stats := chosen.duplicate() as KartStats
	if not network_race and slot.local_player_number == 1 and FileAccess.file_exists(kart_settings_path):
		var saved := ResourceLoader.load(kart_settings_path, "", ResourceLoader.CACHE_MODE_IGNORE) as KartStats
		if saved != null and saved.display_name == stats.display_name:
			TuningStore.copy_values(saved, stats)
	return stats


func _team_color_for(index: int) -> Color:
	if race_manager == null or race_manager.teams == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	var team_id := race_manager.teams.team_of(index)
	return race_manager.teams.team_color(team_id) if team_id >= 0 else Color(0.0, 0.0, 0.0, 0.0)


func _update_kart_team_colors() -> void:
	for i: int in karts.size():
		var color := _team_color_for(i)
		for child: Node in karts[i].get_children():
			if child is KartVisual:
				(child as KartVisual).set_team_color(color)


func _rebuild_kart_visual(index: int, color: Color, local_player_number: int,
		slot: PlayerSlot = null) -> void:
	for old: Node in karts[index].get_children():
		if old is KartVisual:
			# Freed at once: never called from the visual itself.
			old.free()
	var visual := KartVisual.new()
	visual.body_color = color
	visual.slot = slot
	visual.team_color = _team_color_for(index)
	visual.set_quality(_active_quality(), local_player_number > 0)
	karts[index].add_child(visual)
	var invisibility := InvisibilityView.new()
	invisibility.race_manager = race_manager
	invisibility.kart = karts[index]
	invisibility.owner_layer = InvisibilityView.layer_for(local_player_number)
	visual.add_child(invisibility)


## The deck screen closed: each player's character, kart type and deck hold
## from the next race on, and for the next launch.
func _on_decks_closed() -> void:
	var active := _active_decks()
	var refresh_tuning := false
	for player: int in deck_screen.decks.size():
		var slot_index := player_indices[player]
		var slot := race_manager.slots[slot_index]
		active[player] = deck_screen.decks[player]
		characters[player] = deck_screen.characters[player]
		slot.deck = active[player]
		slot.character = characters[player]
		var chosen_kart := deck_screen.kart_types[player] if player < deck_screen.kart_types.size() and deck_screen.kart_types[player] != null else KART_STATS
		slot.kart_stats = chosen_kart
		if kart_types[player] != chosen_kart:
			kart_types[player] = chosen_kart
			karts[slot_index].stats = _stats_for_slot(slot)
			karts[slot_index].apply_stats()
			_rebuild_kart_visual(slot_index, KART_COLORS[player], slot.local_player_number, slot)
			if player == 0:
				refresh_tuning = true
	if refresh_tuning and tuning != null:
		tuning.base_stats = kart_types[0]
		tuning.refresh()
	TuningStore.save_decks(active, race_settings_path, deck_model)
	TuningStore.save_characters(characters, race_settings_path)
	TuningStore.save_kart_types(kart_types, race_settings_path)
	_apply_item_choices()
	if _return_to_main_menu:
		_return_to_main_menu = false
		if profile != null and characters[0] != null:
			profile.driver_path = characters[0].resource_path
			profile.save(profile_path)
		open_main_menu(MainMenu.Tab.COLLECTION)
	else:
		open_menu()


## The players screen switched how two players share the screen: kept for
## the next races, the views follow once the players are confirmed.
func _on_layout_changed(stacked: bool) -> void:
	stacked_views = stacked
	TuningStore.save_stacked_views(stacked, race_settings_path)


func _on_players_confirmed() -> void:
	_return_to_main_menu = false
	set_players(join.roster.sources())
	open_menu()


func _on_players_cancelled() -> void:
	if _return_to_main_menu:
		_return_to_main_menu = false
		open_main_menu(MainMenu.Tab.HOME, _in_friends_flow)
	else:
		open_menu()


func _on_kart_respawned(slot_index: int) -> void:
	for view: PlayerView in views:
		if view.slot_index == slot_index:
			view.camera.snap()


func _on_kart_teleported(slot_index: int, _from: Transform3D, _to: Transform3D, _color: Color) -> void:
	_on_kart_respawned(slot_index)


func _on_kart_swapped(caster: int, target: int, _caster_from: Transform3D, _target_from: Transform3D,
		_color: Color) -> void:
	_on_kart_respawned(caster)
	_on_kart_respawned(target)


func _on_race_started() -> void:
	for view: PlayerView in views:
		view.hud.set_help_shown(false)
	if _in_time_trial and _ghost_recording != null and not karts.is_empty():
		_ghost_recording.record_kart(0, karts[0])


func _on_lap_completed(slot_index: int, _lap: int) -> void:
	if _in_time_trial and slot_index == 0 and race_manager.progress != null:
		_tt_lap_splits.append(race_manager.progress.lap_start_times[0])


## The finish screen waits for every local player (in replay mode, opens at end_tick).
func _on_kart_finished(slot_index: int) -> void:
	if bench_kart_count > 0 or _in_replay or not player_indices.has(slot_index):
		return
	if _in_time_trial:
		_finish_time_trial()
		return
	for index: int in player_indices:
		if not race_manager.progress.has_finished(index):
			return
	results.open()


func _finish_time_trial() -> void:
	if race_manager.progress == null or karts.is_empty():
		return
	var active_laps := race_manager.progress.laps
	var track_id := TimeTrialRecords.track_key(track.definition)
	var total_time := race_manager.progress.finish_times[0]
	var best_lap := race_manager.progress.best_lap_times[0]
	if _ghost_recording != null:
		var end_rel_tick := (race_manager.tick + 1) - race_manager.go_tick
		_ghost_recording.finish(end_rel_tick, karts[0])
	var save_result := TimeTrialRecords.save_run(track_id, active_laps, total_time, best_lap,
			_tt_lap_splits, time_trial_records_path)
	if save_result.new_best_time and _ghost_recording != null:
		_ghost_recording.save_file(GhostRecording.file_path(track_id, active_laps, ghosts_dir))
	results.time_trial_mode = true
	results.time_trial_track_name = track.definition.display_name
	results.time_trial_total = total_time
	results.time_trial_best_lap = best_lap
	results.time_trial_previous_best = save_result.previous_best_time
	results.time_trial_new_record = save_result.new_best_time
	results.time_trial_new_best_lap = save_result.new_best_lap
	results.open()

func _on_race_finished() -> void:
	if (network_race or (race_manager.elimination != null and not _in_replay and bench_kart_count == 0)) \
			and not results.visible:
		results.open()


func _on_tick_processed(new_tick: int) -> void:
	if _in_time_trial and _ghost_recording != null and race_manager.phase == RaceManager.Phase.RACING \
			and not karts.is_empty():
		var rel_tick := new_tick - race_manager.go_tick
		if rel_tick > 0 and rel_tick % GhostRecording.SAMPLE_INTERVAL == 0:
			_ghost_recording.record_kart(rel_tick, karts[0])
	if _in_replay and _active_replay != null and new_tick >= _active_replay.end_tick and not _replay_verified:
		_finish_replay_check()


func _finish_replay_check() -> void:
	_replay_verified = true
	race_manager.stop()
	var check := _active_replay.verify(race_manager)
	if bool(check["identical"]):
		results.replay_check_ok = true
		results.replay_check_text = "Contrôle du replay : IDENTIQUE à la course d'origine"
	else:
		var diffs: Array[String] = []
		if not bool(check["standings_match"]):
			diffs.append("classement")
		if not bool(check["times_match"]):
			diffs.append("temps")
		if not bool(check["hash_match"]):
			diffs.append("état final")
		results.replay_check_ok = false
		results.replay_check_text = "Contrôle du replay : DIFFÉRENT (%s)" % ", ".join(diffs)
	results.open()
	replay_hud.refresh()


func _build_environment() -> void:
	_sky_material = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = _sky_material
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	# A fixed ambient colour rather than the sky's: the Compatibility renderer
	# (phones without Vulkan) adds sky light far stronger and bluer than
	# Forward+ and Mobile, which washed the circuit out.
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_world = WorldEnvironment.new()
	_world.environment = _environment
	add_child(_world)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = SHADOW_DISTANCE
	_apply_style_light()
	add_child(_sun)
