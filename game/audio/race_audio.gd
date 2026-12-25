class_name RaceAudio
extends Node
## The race's sound effects (docs/technique.md "Bruitages"). It listens to the
## race like the camera and the displays do: it reads the karts and the
## referee's signals, never the devices, and changes nothing in the race (a
## race sounds the same whether it is heard or not: test). One for the
## whole screen, even in split screen: one engine per local player, every
## other sound once for all of them, quieter the farther it is from the
## nearest local player (`play_at`).
##
## The sounds are free CC0 files (SoundBank) and go through their own bus, BUS, so that a volume setting can turn them all down at once.

## Says which sound just started (tests, and nothing else).
signal sound_played(sound_name: StringName)

const BUS := &"Bruitages"
## How many one-off sounds can play at once; the oldest is cut beyond.
const VOICES: int = 12
const ENGINE_DB: float = -14.0
## Engine pitch standing still, and at the kart's top speed.
const IDLE_PITCH: float = 0.9
const TOP_PITCH: float = 2.0
## Added to the engine pitch while boosting, and while the wheels are off the
## ground (the engine races).
const BOOST_PITCH: float = 0.18
const AIR_PITCH: float = 0.12
## How fast the engine pitch follows the speed, per second.
const PITCH_FOLLOW: float = 10.0
## Engines of several local players, slightly apart so that they do not
## blend into one.
const PLAYER_PITCH_STEP: float = 0.04
## Beyond this distance from every local player's kart, a sound of the race
## is not heard; it fades linearly up to there.
const HEARING_DISTANCE: float = 60.0
const SILENT_DB: float = -60.0
## Drift: the skid loop of a local player rises a little with each level,
## and each level reached beeps once, higher and higher.
const SKID_DB: float = -12.0
const SKID_LEVEL_PITCH: float = 0.08
const LEVEL_PITCH: Array[float] = [1.0, 1.0, 1.19, 1.41]
## A boost is new (whoosh) when the kart's boost goes up by more than this
## in one tick: a booster pad, which tops it up every tick, whooshes once.
const BOOST_RISE: float = 0.2
## Rolling loop of the ground (grass, mud, ice): full from this speed on,
## silent standing still.
const ROLL_FULL_SPEED: float = 15.0
const ROLL_DB: float = -8.0
## Slipstream wind loop of a local player while drafting, light enough not to
## mask engines, drift beeps or item cues even in split screen.
const SLIPSTREAM_DB: float = -12.0
const SLIPSTREAM_PITCH_GAIN: float = 0.15
## Leaving the ground faster than this upward is a jump.
const JUMP_SPEED: float = 3.0
## Back on the ground after at least this long in the air is a landing,
## louder the faster it was falling (full at LANDING_FULL_SPEED).
const LANDING_AIR: float = 0.25
const LANDING_FULL_SPEED: float = 12.0
## A bump: the kart's speed across the ground changes by more than this in
## one tick, which driving alone never does; full at BUMP_FULL. Against a
## kart when another kart is within BUMP_KART_DISTANCE, else a wall. One
## bump per kart per BUMP_PAUSE at most.
const BUMP_SPEED: float = 3.0
const BUMP_FULL: float = 12.0
const BUMP_KART_DISTANCE: float = 2.6
const BUMP_PAUSE: float = 0.3
## Sound of each brick of the items and ultis (PowerEffect), by its class
## name, heard when a power goes off (a card can have its own instead:
## PowerDef.sound). A new brick = a line here (test). Empty: none of its own
## (a boost is heard by its whoosh).
const BRICK_SOUNDS: Dictionary[StringName, StringName] = {
	&"AutopilotEffect": &"fusee",
	&"BlackNightEffect": &"ulti_nuit_noire",
	&"BoostEffect": &"",
	&"BoomerangEffect": &"objet_lance",
	&"CloudEffect": &"nuage",
	&"DashEffect": &"dash",
	&"DecoyEffect": &"piege_pose",
	&"DrunkEffect": &"ivresse",
	&"DuelShotEffect": &"objet_lance",
	&"FragileEffect": &"objet_effet",
	&"GiantEffect": &"ulti_geant",
	&"GrappleEffect": &"grappin",
	&"HazardEffect": &"objet_lance",
	&"TrapTrailEffect": &"ulti_semeur",
	&"HotPotatoEffect": &"objet_lance",
	&"InvisibilityEffect": &"teleportation",
	&"InversionEffect": &"inversion",
	&"IsolationEffect": &"ulti_isolement",
	&"LeverEffect": &"objet_effet",
	&"MarkedShotEffect": &"objet_lance",
	&"PuppetEffect": &"marionnettiste",
	&"MeteorEffect": &"ulti_meteores",
	&"RicochetEffect": &"objet_lance",
	&"RiftEffect": &"ulti_faille",
	&"SeekerEffect": &"objet_lance",
	&"ShieldEffect": &"bouclier",
	&"ShrinkEffect": &"ulti_retrecissement",
	&"SlipHazardEffect": &"objet_effet",
	&"SoinEffect": &"soin",
	&"SpringEffect": &"objet_effet",
	&"SquashEffect": &"kart_touche",
	&"StealEffect": &"grappin",
	&"SwapEffect": &"ulti_escamoteur",
	&"TeleportEffect": &"teleportation",
	&"RewindEffect": &"teleportation",
	&"LeaderRewindEffect": &"ulti_rembobinage",
	&"VisionEffect": &"piege_pose",
	&"WallEffect": &"mur_pose",
	&"CloneEffect": &"ulti_clone",
}


## What the sound remembers of a kart from the tick before: its own notes,
## never the race's.
class Heard:
	var velocity := Vector3.ZERO
	var drift_level: int = 0
	var boost_ticks: int = 0
	var spin_ticks: int = 0
	var grounded: bool = true
	var air_ticks: int = 0
	var quiet_ticks: int = 0
	## Just placed or put back on the track: nothing to compare with yet.
	var fresh: bool = true
	## Its bump this tick is told by something else (the pendulum).
	var bump_told: bool = false

	func note(kart: Kart) -> void:
		velocity = kart.state.velocity
		drift_level = kart.get_drift_level()
		boost_ticks = kart.state.boost_ticks
		spin_ticks = kart.state.spin_ticks
		grounded = kart.state.grounded
		air_ticks = kart.state.air_ticks
		fresh = false
		bump_told = false

var race_manager: RaceManager:
	set = set_race_manager
## Slot of each local player, in the order of their views.
var player_indices: Array[int] = []
## One engine per local player, in the order of player_indices.
var engines: Array[AudioStreamPlayer] = []
## Skid loop, rolling loop and slipstream wind loop of each local player, same order.
var skids: Array[AudioStreamPlayer] = []
var rolls: Array[AudioStreamPlayer] = []
var slipstreams: Array[AudioStreamPlayer] = []

## What the sound remembers of each kart, by slot.
var _heard: Array[Heard] = []
## Sounds already started this tick: one of each per tick (eight karts
## boosting off the grid whoosh once).
var _played_this_tick: Dictionary[StringName, bool] = {}

## Pitches of the last sounds started, oldest first (tests).
var last_pitches: Array[float] = []

var _voices: Array[AudioStreamPlayer] = []
## The menus' own voice: not cut by the pause.
var _menu_voice := AudioStreamPlayer.new()
## Whether the race was running at the last update (pause cuts its sounds).
var _was_live: bool = false
var _next_voice: int = 0
## Whole seconds of countdown left, as last heard (a beep each time it drops).
var _countdown_heard: int = 0


func _init() -> void:
	ensure_bus()
	for i: int in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "Voix%d" % (i + 1)
		voice.bus = BUS
		add_child(voice)
		_voices.append(voice)
	_menu_voice.name = "VoixMenus"
	_menu_voice.bus = BUS
	add_child(_menu_voice)


func _process(delta: float) -> void:
	update(delta)


## Volume of every sound effect, 0 (silent) to 1 (as made): the bus's,
## set from the settings menu (TuningStore.load_sound).
static func set_volume(share: float) -> void:
	ensure_bus()
	var index := AudioServer.get_bus_index(BUS)
	share = clampf(share, 0.0, 1.0)
	AudioServer.set_bus_mute(index, share <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(share, 0.001)))


static func volume() -> float:
	ensure_bus()
	var index := AudioServer.get_bus_index(BUS)
	if AudioServer.is_bus_mute(index):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(index)), 0.0, 1.0)


## Plays a sound of the menus (moving, confirming, going back), for everyone;
## the pause does not cut it.
func play_menu(sound_name: StringName) -> void:
	_menu_voice.stream = SoundBank.get_sound(sound_name)
	_menu_voice.volume_db = SoundBank.volume_of(sound_name)
	_menu_voice.pitch_scale = SoundBank.pitch_of(sound_name)
	_menu_voice.play()
	sound_played.emit(sound_name)


## The sound effects bus, added under Master when the project has none.
static func ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, BUS)
	AudioServer.set_bus_send(index, &"Master")


func set_race_manager(manager: RaceManager) -> void:
	if race_manager != null:
		race_manager.race_started.disconnect(_on_race_started)
		race_manager.lap_completed.disconnect(_on_lap_completed)
		race_manager.kart_finished.disconnect(_on_kart_finished)
		race_manager.kart_eliminated.disconnect(_on_kart_eliminated)
		race_manager.race_finished.disconnect(_on_race_finished)
		race_manager.tick_processed.disconnect(_on_tick)
		race_manager.kart_respawned.disconnect(_on_kart_respawned)
		race_manager.obstacle_hit.disconnect(_on_obstacle_hit)
		race_manager.race_key.taken.disconnect(_on_key_taken)
		race_manager.race_key.dropped.disconnect(_on_key_dropped)
		race_manager.race_key.opened.disconnect(_on_portal_opened)
		race_manager.items.box_taken.disconnect(_on_box_taken)
		race_manager.items.item_ready.disconnect(_on_item_ready)
		race_manager.items.item_used.disconnect(_on_power_used)
		race_manager.abilities.ulti_used.disconnect(_on_power_used)
		race_manager.abilities.gauge_filled.disconnect(_on_gauge_filled)
		race_manager.powers.kart_hit.disconnect(_on_kart_hit)
		race_manager.powers.strike_stopped.disconnect(_on_strike_stopped)
		race_manager.powers.hazard_exploded.disconnect(_on_hazard_exploded)
		race_manager.powers.potato_warning.disconnect(_on_potato_warning)
		race_manager.powers.potato_exploded.disconnect(_play_explosion)
		race_manager.powers.hazard_bounced.disconnect(_on_hazard_bounced)
		race_manager.powers.kart_rewound.disconnect(_on_kart_rewound)
		race_manager.powers.kart_teleported.disconnect(_on_kart_teleported)
		race_manager.powers.kart_swapped.disconnect(_on_kart_swapped)
		race_manager.powers.duel_shot_fired.disconnect(_on_duel_shot_fired)
	race_manager = manager
	_heard.clear()
	if race_manager != null:
		race_manager.race_started.connect(_on_race_started)
		race_manager.lap_completed.connect(_on_lap_completed)
		race_manager.kart_finished.connect(_on_kart_finished)
		race_manager.kart_eliminated.connect(_on_kart_eliminated)
		race_manager.race_finished.connect(_on_race_finished)
		race_manager.tick_processed.connect(_on_tick)
		race_manager.kart_respawned.connect(_on_kart_respawned)
		race_manager.obstacle_hit.connect(_on_obstacle_hit)
		race_manager.race_key.taken.connect(_on_key_taken)
		race_manager.race_key.dropped.connect(_on_key_dropped)
		race_manager.race_key.opened.connect(_on_portal_opened)
		race_manager.items.box_taken.connect(_on_box_taken)
		race_manager.items.item_ready.connect(_on_item_ready)
		race_manager.items.item_used.connect(_on_power_used)
		race_manager.abilities.ulti_used.connect(_on_power_used)
		race_manager.abilities.gauge_filled.connect(_on_gauge_filled)
		race_manager.powers.kart_hit.connect(_on_kart_hit)
		race_manager.powers.strike_stopped.connect(_on_strike_stopped)
		race_manager.powers.hazard_exploded.connect(_on_hazard_exploded)
		race_manager.powers.potato_warning.connect(_on_potato_warning)
		race_manager.powers.potato_exploded.connect(_play_explosion)
		race_manager.powers.hazard_bounced.connect(_on_hazard_bounced)
		race_manager.powers.kart_rewound.connect(_on_kart_rewound)
		race_manager.powers.kart_teleported.connect(_on_kart_teleported)
		race_manager.powers.kart_swapped.connect(_on_kart_swapped)
		race_manager.powers.duel_shot_fired.connect(_on_duel_shot_fired)


## Local players change (1 to 4): one engine each.
func set_players(indices: Array[int]) -> void:
	player_indices = indices.duplicate()
	for loop: AudioStreamPlayer in engines + skids + rolls + slipstreams:
		loop.free()
	engines.clear()
	skids.clear()
	rolls.clear()
	slipstreams.clear()
	var share := -10.0 * log(maxf(1.0, indices.size())) / log(10.0)
	for i: int in indices.size():
		var engine := _loop_player("Moteur%d" % (i + 1), &"moteur")
		engine.volume_db = ENGINE_DB + share
		engine.pitch_scale = IDLE_PITCH
		engines.append(engine)
		var skid := _loop_player("Derapage%d" % (i + 1), &"derapage")
		skid.volume_db = SKID_DB + SoundBank.volume_of(&"derapage") + share
		skids.append(skid)
		rolls.append(_loop_player("Sol%d" % (i + 1), &""))
		slipstreams.append(_loop_player("Aspiration%d" % (i + 1), &"aspiration"))


func _loop_player(node_name: String, sound_name: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	if sound_name != &"":
		player.stream = SoundBank.get_sound(sound_name)
	player.bus = BUS
	add_child(player)
	return player


## Follows the race for `delta` seconds of display: engines, countdown.
func update(delta: float) -> void:
	var live := race_manager != null and race_manager.running
	if _was_live and not live:
		for voice: AudioStreamPlayer in _voices:
			voice.stop()
	_was_live = live
	for i: int in engines.size():
		var engine := engines[i]
		if not live or player_indices[i] >= race_manager.karts.size() \
				or race_manager.is_eliminated(player_indices[i]):
			for loop: AudioStreamPlayer in [engine, skids[i], rolls[i], slipstreams[i]]:
				if loop.playing:
					loop.stop()
			continue
		var kart := race_manager.karts[player_indices[i]]
		var target := engine_pitch(kart) + PLAYER_PITCH_STEP * i
		engine.pitch_scale = lerpf(engine.pitch_scale, target, minf(1.0, PITCH_FOLLOW * delta))
		if not engine.playing:
			engine.play()
		_update_skid(skids[i], kart)
		_update_roll(rolls[i], kart, engines.size())
		_update_slipstream(slipstreams[i], kart, engines.size())
	var left := ceili(race_manager.countdown_left()) if live else 0
	if left != _countdown_heard and left > 0:
		play(&"bip")
	_countdown_heard = left


## Skid loop of a local player: while drifting on the ground, a little
## higher with each level.
func _update_skid(skid: AudioStreamPlayer, kart: Kart) -> void:
	var drifting := kart.state.drift_direction != 0 and kart.is_grounded()
	if not drifting:
		if skid.playing:
			skid.stop()
		return
	skid.pitch_scale = SoundBank.pitch_of(&"derapage") * (1.0 + SKID_LEVEL_PITCH * kart.get_drift_level())
	if not skid.playing:
		skid.play()


## Rolling loop of a local player: the sound of the ground under its wheels
## (SurfaceDef.rolling_sound), louder with the speed; none on the road or in
## the air.
func _update_roll(roll: AudioStreamPlayer, kart: Kart, players: int) -> void:
	var wanted := rolling_sound(kart)
	if wanted == &"":
		if roll.playing:
			roll.stop()
		return
	var stream := SoundBank.get_sound(wanted)
	if roll.stream != stream:
		roll.stream = stream
		roll.pitch_scale = SoundBank.pitch_of(wanted)
	var level := clampf(absf(kart.get_forward_speed()) / ROLL_FULL_SPEED, 0.0, 1.0)
	roll.volume_db = ROLL_DB + SoundBank.volume_of(wanted) + maxf(SILENT_DB, linear_to_db(level)) \
			- 10.0 * log(float(players)) / log(10.0)
	if not roll.playing:
		roll.play()


## Slipstream air loop of a local player while actively drafting, louder and
## slightly brighter as intensity builds up.
func _update_slipstream(player: AudioStreamPlayer, kart: Kart, players: int) -> void:
	var share := Slipstream.intensity(kart.state.slipstream_ticks)
	if share <= 0.0:
		if player.playing:
			player.stop()
		return
	player.pitch_scale = SoundBank.pitch_of(&"aspiration") * (1.0 + SLIPSTREAM_PITCH_GAIN * share)
	player.volume_db = SLIPSTREAM_DB + SoundBank.volume_of(&"aspiration") \
			+ maxf(SILENT_DB, linear_to_db(share)) - 10.0 * log(float(players)) / log(10.0)
	if not player.playing:
		player.play()


## The rolling sound `kart` makes now: its ground's, when it rolls on it.
static func rolling_sound(kart: Kart) -> StringName:
	if not kart.is_grounded() or kart.ground_surface == null or absf(kart.get_forward_speed()) < 1.0:
		return &""
	return kart.ground_surface.rolling_sound


## Engine pitch `kart` calls for now: rising with its speed, higher still
## while boosting or in the air, low while spinning.
static func engine_pitch(kart: Kart) -> float:
	var top := maxf(1.0, kart.stats.max_speed)
	var share := clampf(absf(kart.get_forward_speed()) / top, 0.0, 1.3)
	var pitch := lerpf(IDLE_PITCH, TOP_PITCH, share)
	if kart.is_boosting():
		pitch += BOOST_PITCH
	if not kart.is_grounded():
		pitch += AIR_PITCH
	if kart.is_spinning():
		pitch = minf(pitch, IDLE_PITCH + 0.2)
	return pitch


## Whether slot `slot_index` is a local player's kart.
func is_local(slot_index: int) -> bool:
	return player_indices.has(slot_index)


## Plays `sound_name` once, for everyone.
func play(sound_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = SoundBank.get_sound(sound_name)
	voice.volume_db = SoundBank.volume_of(sound_name) + volume_db
	voice.pitch_scale = SoundBank.pitch_of(sound_name) * pitch
	voice.play()
	last_pitches.append(voice.pitch_scale)
	if last_pitches.size() > VOICES:
		last_pitches.remove_at(0)
	sound_played.emit(sound_name)


## Plays `sound_name` once, for a happening at `where`: full near a local
## player's kart, fading to nothing at HEARING_DISTANCE from all of them.
## Returns false when too far to be heard (nothing plays).
func play_at(sound_name: StringName, where: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> bool:
	var level := hearing(where)
	if level <= 0.0 or _played_this_tick.has(sound_name):
		return false
	_played_this_tick[sound_name] = true
	play(sound_name, volume_db + maxf(SILENT_DB, linear_to_db(level)), pitch)
	return true


## How loud a sound at `where` is heard, 0 to 1: from the nearest local
## player's kart.
func hearing(where: Vector3) -> float:
	if race_manager == null:
		return 0.0
	var nearest := INF
	for slot: int in player_indices:
		var ear := slot
		if race_manager.is_eliminated(slot) and race_manager.progress != null \
				and not race_manager.progress.standings.is_empty():
			ear = race_manager.progress.standings[0]
		if ear >= 0 and ear < race_manager.karts.size():
			nearest = minf(nearest, race_manager.karts[ear].global_position.distance_to(where))
	return clampf(1.0 - nearest / HEARING_DISTANCE, 0.0, 1.0)


## After each tick of the race: what each kart just did, read from the kart
## and compared with what the sound noted of it the tick before.
func _on_tick(_tick: int) -> void:
	_played_this_tick.clear()
	var karts := race_manager.karts
	while _heard.size() < karts.size():
		_heard.append(Heard.new())
	for i: int in karts.size():
		listen_kart(i)
	listen_obstacles(race_manager.tick)


## The track's swinging obstacles (the pendulum): a whoosh each time the
## ball sweeps through the bottom of its swing, where it is fastest.
func listen_obstacles(tick: int) -> void:
	var track := race_manager.track
	if track == null or track.definition == null:
		return
	var obstacles := track.definition.obstacles
	for o: int in mini(obstacles.size(), track.obstacle_pivots.size()):
		var obstacle := obstacles[o]
		if (obstacle.angle_at(tick) >= 0.0) != (obstacle.angle_at(tick - 1) >= 0.0):
			play_at(&"pendule_passe", obstacle.ball_at(track.obstacle_pivots[o], tick))


## What kart `index` did during the last tick that sounds: drift levels,
## mini-turbo, a new boost, a jump, a landing, a bump.
func listen_kart(index: int) -> void:
	if race_manager.is_eliminated(index):
		return
	var kart := race_manager.karts[index]
	var heard := _heard[index]
	if heard.fresh:
		heard.note(kart)
		return
	var state := kart.state
	var where := kart.global_position
	var level := kart.get_drift_level()
	if level > heard.drift_level and level > 0 and is_local(index):
		play(&"mini_turbo_niveau", 0.0, LEVEL_PITCH[mini(level, LEVEL_PITCH.size() - 1)])
	if kart.mini_turbo_level > 0:
		play_at(&"mini_turbo", where)
	if state.boost_ticks - heard.boost_ticks > Simulation.ticks(BOOST_RISE):
		play_at(&"turbo", where)
	if heard.grounded and not state.grounded and state.velocity.y > JUMP_SPEED:
		play_at(&"saut", where)
	if not heard.grounded and state.grounded and heard.air_ticks >= Simulation.ticks(LANDING_AIR):
		var fall := clampf(-heard.velocity.y / LANDING_FULL_SPEED, 0.15, 1.0)
		play_at(&"atterrissage", where, linear_to_db(fall))
	heard.quiet_ticks = maxi(0, heard.quiet_ticks - 1)
	var change := state.velocity - heard.velocity
	change.y = 0.0
	var hit_now := state.spin_ticks > heard.spin_ticks
	if change.length() > BUMP_SPEED and heard.quiet_ticks == 0 and not hit_now and not heard.bump_told:
		var strength := clampf(change.length() / BUMP_FULL, 0.2, 1.0)
		play_at(&"choc_kart" if _kart_near(index) else &"choc_mur", where, linear_to_db(strength))
		heard.quiet_ticks = Simulation.ticks(BUMP_PAUSE)
	heard.note(kart)


## Whether another kart is close enough to kart `index` to have been what it
## bumped into.
func _kart_near(index: int) -> bool:
	var karts := race_manager.karts
	var where := karts[index].global_position
	for other: int in karts.size():
		if other != index and not race_manager.is_eliminated(other) \
				and not race_manager.powers.isolated_apart(index, other) \
				and karts[other].global_position.distance_to(where) < BUMP_KART_DISTANCE:
			return true
	return false


func _on_kart_respawned(slot_index: int) -> void:
	if slot_index < _heard.size():
		_heard[slot_index].fresh = true


func _on_kart_teleported(slot_index: int, _from: Transform3D, _to: Transform3D, _color: Color) -> void:
	_on_kart_respawned(slot_index)


func _on_kart_swapped(caster: int, target: int, _caster_from: Transform3D, _target_from: Transform3D,
		_color: Color) -> void:
	_on_kart_respawned(caster)
	_on_kart_respawned(target)


func _on_obstacle_hit(slot_index: int, _obstacle: int) -> void:
	if slot_index < _heard.size():
		_heard[slot_index].bump_told = true
	play_at(&"pendule_frappe", _kart_position(slot_index))


## The sound `power` makes going off: its own, else its first brick's.
static func power_sound(power: PowerDef) -> StringName:
	if power.sound != &"":
		return power.sound
	for effect: PowerEffect in power.effects:
		var script := effect.get_script() as Script
		var brick := script.get_global_name() if script != null else &""
		if BRICK_SOUNDS.get(brick, &"") != &"":
			return BRICK_SOUNDS[brick]
	return &""


func _kart_position(slot_index: int) -> Vector3:
	return race_manager.karts[slot_index].global_position


func _on_key_taken(slot: int) -> void:
	play_at(&"objet_pret", _kart_position(slot))


func _on_key_dropped(where: Vector3) -> void:
	play_at(&"bouclier_pare", where, -3.0)


func _on_portal_opened(where: Vector3) -> void:
	play_at(&"bouclier", where)


func _on_box_taken(slot_index: int, _box: int) -> void:
	play_at(&"boite", _kart_position(slot_index))


func _on_item_ready(slot_index: int, _item: ItemDef) -> void:
	if is_local(slot_index):
		play(&"objet_pret")


func _on_power_used(slot_index: int, power: PowerDef) -> void:
	var sound_name := power_sound(power)
	if sound_name != &"":
		play_at(sound_name, _kart_position(slot_index))


func _on_duel_shot_fired(slot_index: int, _power: PowerDef) -> void:
	play_at(&"objet_lance", _kart_position(slot_index))


func _on_kart_rewound(_victim: int, _source: int, _from: Transform3D, to: Transform3D, power: PowerDef) -> void:
	var sound_name := power_sound(power)
	if sound_name != &"":
		play_at(sound_name, to.origin)


func _on_gauge_filled(slot_index: int) -> void:
	if is_local(slot_index):
		play(&"jauge_pleine")


func _on_kart_hit(slot_index: int, _by_slot: int) -> void:
	play_at(&"kart_touche", _kart_position(slot_index))


func _on_strike_stopped(slot_index: int, _by_slot: int) -> void:
	play_at(&"bouclier_pare", _kart_position(slot_index))


func _on_hazard_exploded(hazard: RacePowers.Hazard) -> void:
	_play_explosion(hazard.position)


func _on_potato_warning(where: Vector3) -> void:
	play_at(&"patate_alerte", where)


func _play_explosion(where: Vector3) -> void:
	play_at(&"explosion", where)


func _on_hazard_bounced(hazard: RacePowers.Hazard) -> void:
	play_at(&"atterrissage", hazard.position)


func _on_race_started() -> void:
	play(&"depart")


func _on_lap_completed(slot_index: int, lap: int) -> void:
	if not is_local(slot_index) or race_manager.progress == null:
		return
	if race_manager.elimination != null:
		play(&"tour")
		return
	var laps := race_manager.progress.laps
	if lap >= laps:
		return  # the finish says it
	play(&"dernier_tour" if lap == laps - 1 else &"tour")


func _on_kart_finished(slot_index: int) -> void:
	if is_local(slot_index):
		play(&"arrivee")


func _on_kart_eliminated(slot_index: int, _place: int) -> void:
	if is_local(slot_index):
		play(&"explosion")
	elif slot_index >= 0 and slot_index < race_manager.karts.size():
		play_at(&"explosion", _kart_position(slot_index))


func _on_race_finished() -> void:
	if race_manager.elimination != null and is_local(race_manager.elimination.winner_index):
		play(&"arrivee")
