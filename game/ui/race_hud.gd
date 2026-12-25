class_name RaceHud
extends CanvasLayer
## Race display for one player (docs §5.4): place, lap, race and best lap
## times, live standings, the countdown, the item in hand and the ulti
## gauge under it (docs §5.3, UltiGaugeBar), and short race messages (last lap, gate missed, wrong way, start boost,
## hits, finish). Reads the race, changes nothing.

## How long a message stays, in seconds.
const MESSAGE_TIME: float = 2.5
## "Partez !" stays this long after the start signal.
const GO_TIME: float = 1.0
## Going backward along the track faster than this for WRONG_WAY_TIME.
const WRONG_WAY_SPEED: float = 3.0
const WRONG_WAY_TIME: float = 1.0
const PLAYER_COLOR := Color(1.0, 0.85, 0.3)
const FINISHED_COLOR := Color(0.75, 0.9, 1.0)
const ELIMINATION_DANGER_COLOR := Color(1.0, 0.25, 0.22)
const ELIMINATED_COLOR := Color(0.55, 0.56, 0.62)
## While an item is drawn, names roll by at this many per second.
const ROULETTE_RATE: float = 10.0
const DELTA_DISPLAY_TIME: float = 4.0
const DELTA_FASTER_COLOR := Color(0.35, 0.95, 0.45)
const DELTA_SLOWER_COLOR := Color(1.0, 0.38, 0.35)

var race_manager: RaceManager
var player_index: int = 0
## The driving display: its help covers the top left, where the race block
## goes, so the block steps aside while the help shows.
var driving_hud: DrivingHud
## Touch screens: no standings list, the screen is small enough already.
var compact: bool = false
## True while watching a replay (hides split-screen "waiting for others").
var is_replay: bool = false
## Solo Time Trial mode: hides place/standings and shows record split deltas.
var time_trial: bool = false

var _place: Label
var _lap: Label
var _time: Label
var _best: Label
var _delta_label: Label
var _standings: Array[Label] = []
var _standings_ready: Array[Label] = []
var _countdown: Label
var _waiting: Label
var _finish_countdown: Label
var _elimination_countdown: Label
var _item: Label
var _key: Label
var _gauge: UltiGaugeBar
var _message: Label
var _inversion: Label
var _fragile: Label
var _puppet: Label
var _squashed: Label
var _isolation: Label
var _team_box: VBoxContainer
var _teammate_label: Label
var _team_scores: Array[Label] = []
var _message_left: float = 0.0
var _delta_left: float = 0.0
var _delta_sticky: bool = false
var _tt_record: TimeTrialRecords.Record
var _backward_time: float = 0.0
var _specific_hit_tick: int = -1
var _in_duel: bool = false


func _ready() -> void:
	layer = 4
	_place = _label(60, Vector2(24.0, 12.0))
	_lap = _label(26, Vector2(26.0, 88.0))
	_time = _label(24, Vector2(26.0, 122.0))
	_best = _label(18, Vector2(26.0, 154.0))
	_delta_label = _label(24, Vector2(26.0, 184.0))
	_delta_label.visible = false
	if not compact:
		for i: int in race_manager.kart_count():
			_standings.append(_label(18, Vector2(26.0, 192.0 + 23.0 * i)))
			var ready := _label(16, Vector2(26.0, 192.0 + 23.0 * i))
			ready.text = UltiReadyView.SYMBOL
			ready.visible = false
			_standings_ready.append(ready)
	_countdown = _centered(150, 0.42)
	_waiting = _centered(36, 0.42)
	_waiting.text = "En attente des autres joueurs…"
	_finish_countdown = _centered(28, 0.90)
	_elimination_countdown = _centered(32, 0.82)
	_item = _centered(34, 0.07)
	_key = _centered(25 if compact else 28, 0.96)
	_key.add_theme_color_override("font_color", PLAYER_COLOR)
	_message = _centered(40, 0.17)
	_inversion = _centered(32, 0.25)
	_inversion.add_theme_color_override("font_color", InversionEffect.MARK_COLOR)
	_fragile = _centered(32, 0.32)
	_fragile.add_theme_color_override("font_color", FragileEffect.MARK_COLOR)
	_puppet = _centered(32, 0.39)
	_puppet.add_theme_color_override("font_color", PuppetEffect.MARK_COLOR.lightened(0.25))
	_squashed = _centered(32, 0.48)
	_squashed.add_theme_color_override("font_color", Color(1.0, 0.55, 0.25))
	_isolation = _centered(32, 0.56)
	_isolation.add_theme_color_override("font_color", IsolationView.DEFAULT_COLOR.lightened(0.35))
	_team_box = VBoxContainer.new()
	_team_box.name = "EquipesHud"
	_team_box.add_theme_constant_override("separation", 3)
	_team_box.visible = false
	add_child(_team_box)
	_team_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	_team_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_team_box.offset_left = -280.0
	_team_box.offset_right = -24.0
	_team_box.offset_top = 76.0 if compact else 20.0
	_teammate_label = _box_label(_team_box, 19)
	_gauge = UltiGaugeBar.new()
	_gauge.race_manager = race_manager
	_gauge.player_index = player_index
	_gauge.button_name = "ULTI" if compact else "R ou Y"
	add_child(_gauge)
	race_manager.powers.kart_hit.connect(_on_kart_hit)
	race_manager.powers.kart_reached.connect(_on_kart_reached)
	race_manager.powers.kart_rewound.connect(_on_kart_rewound)
	race_manager.powers.kart_swapped.connect(_on_kart_swapped)
	race_manager.powers.swap_blocked.connect(_on_swap_blocked)
	race_manager.powers.swap_cancelled.connect(_on_swap_cancelled)
	race_manager.powers.isolation_started.connect(_on_isolation_started)
	race_manager.powers.isolation_ended.connect(_on_isolation_ended)
	race_manager.items.item_stolen.connect(_on_item_stolen)
	race_manager.items.steal_failed.connect(_on_steal_failed)
	race_manager.lap_completed.connect(_on_lap_completed)
	race_manager.checkpoint_missed.connect(_on_checkpoint_missed)
	race_manager.obstacle_hit.connect(_on_obstacle_hit)
	race_manager.start_boost_given.connect(_on_start_boost)
	race_manager.kart_finished.connect(_on_kart_finished)
	race_manager.kart_eliminated.connect(_on_kart_eliminated)
	race_manager.abilities.gauge_filled.connect(_on_gauge_filled)


func is_ready_shown(place: int) -> bool:
	return place >= 0 and place < _standings_ready.size() and _standings_ready[place].visible


func ready_badge(place: int) -> Label:
	return _standings_ready[place] if place >= 0 and place < _standings_ready.size() else null


## Switches the HUD to follow another kart during replay playback.
func reset_for_kart(slot_index: int) -> void:
	player_index = slot_index
	if _gauge != null:
		_gauge.player_index = slot_index
	_message_left = 0.0
	_delta_left = 0.0
	_delta_sticky = false
	_backward_time = 0.0
	_specific_hit_tick = -1
	_in_duel = false


## Sets the target record used in Time Trial to show lap/finish deltas.
func set_time_trial_record(record: TimeTrialRecords.Record) -> void:
	_tt_record = record
	_delta_left = 0.0
	_delta_sticky = false
	if _delta_label != null:
		_delta_label.text = ""
		_delta_label.visible = false


func _rebuild_standings() -> void:
	for label: Label in _standings:
		label.free()
	_standings.clear()
	for ready: Label in _standings_ready:
		ready.free()
	_standings_ready.clear()
	if not compact and race_manager != null:
		for i: int in race_manager.kart_count():
			_standings.append(_label(18, Vector2(26.0, 192.0 + 23.0 * i)))
			var ready := _label(16, Vector2(26.0, 192.0 + 23.0 * i))
			ready.text = UltiReadyView.SYMBOL
			ready.visible = false
			_standings_ready.append(ready)


## Short message at the top centre, for a couple of seconds.
func notify(text: String) -> void:
	_message.text = text
	_message_left = MESSAGE_TIME


## "1er", "2e", "3e"...
static func place_name(place: int) -> String:
	return "1er" if place == 1 else "%de" % place


## Race time as 1:02.35.
static func format_time(seconds: float) -> String:
	if seconds < 0.0:
		return "-:--.--"
	var minutes := floori(seconds / 60.0)
	return "%d:%05.2f" % [minutes, seconds - minutes * 60.0]


## Time Trial split delta as "−0,42 s" or "+1,10 s".
static func format_delta(delta: float) -> String:
	var sign_text := "−" if delta < 0.0 else "+"
	var value_text := ("%.2f" % absf(delta)).replace(".", ",")
	return "%s%s s" % [sign_text, value_text]


func _process(delta: float) -> void:
	var progress := race_manager.progress
	_message_left = maxf(_message_left - delta, 0.0)
	_delta_left = maxf(_delta_left - delta, 0.0)
	var block_shown := progress != null and not (driving_hud != null and driving_hud.is_showing_help())
	_place.visible = block_shown and not time_trial
	for label: Label in [_lap, _time, _best]:
		label.visible = block_shown
	for label: Label in _standings:
		label.visible = block_shown and not time_trial
	if not block_shown or time_trial:
		for ready: Label in _standings_ready:
			ready.visible = false
	_lap.position.y = 20.0 if time_trial else 88.0
	_time.position.y = 56.0 if time_trial else 122.0
	_best.position.y = 92.0 if time_trial else 154.0
	_delta_label.position.y = 124.0
	_delta_label.visible = time_trial and block_shown and (_delta_left > 0.0 or _delta_sticky) \
			and not _delta_label.text.is_empty()
	_update_countdown()
	var finish_left := race_manager.finish_countdown_left()
	_finish_countdown.visible = finish_left >= 0.0
	if _finish_countdown.visible:
		_finish_countdown.text = "Fin de la course dans %d s" % ceili(finish_left)
	_update_elimination_countdown()
	_update_item()
	_update_key()
	_update_teams(block_shown)
	_update_wrong_way(delta)
	var kart := race_manager.karts[player_index]
	_update_mark_timer(_inversion, InversionEffect.on_kart(kart), "Direction inversée")
	_update_mark_timer(_fragile, FragileEffect.on_kart(kart), "Fragile")
	_update_puppet_banner(kart)
	var squash_mark := SquashEffect.on_kart(kart)
	var squash_effect := squash_mark.effect as SquashEffect if squash_mark != null else null
	if squash_effect != null:
		_squashed.add_theme_color_override("font_color", squash_effect.mark_color)
	_update_mark_timer(_squashed, squash_mark, squash_effect.mark_title if squash_effect != null else "Aplati")
	_update_isolation_banner(kart)
	var elim := race_manager.elimination
	var elim_out := not is_replay and elim != null and elim.is_eliminated(player_index) \
			and race_manager.phase == RaceManager.Phase.RACING
	# Split screen: a player home before the others is told why the finish
	# screen waits (a bot drives their kart meanwhile).
	var waiting := not is_replay and progress != null and progress.has_finished(player_index) \
			and race_manager.local_human_count() > 1
	_message.visible = _message_left > 0.0 or _backward_time >= WRONG_WAY_TIME or waiting or elim_out
	if _message_left <= 0.0:
		if elim_out:
			_message.text = "Éliminé · %s" % place_name(progress.places[player_index])
		elif waiting:
			_message.text = "Arrivée : %s · on attend les autres" % place_name(progress.places[player_index])
		elif _backward_time >= WRONG_WAY_TIME:
			_message.text = "Mauvais sens !"
	if not block_shown:
		return
	if not compact and _standings.size() != race_manager.kart_count():
		_rebuild_standings()
	var warning := elim != null and elim.is_warning(race_manager.tick) and race_manager.phase == RaceManager.Phase.RACING
	var at_risk := elim.last_alive(progress) if (warning and elim != null) else -1
	if elim != null:
		if elim.is_eliminated(player_index):
			_place.text = "Éliminé · %s" % place_name(progress.places[player_index])
			_place.add_theme_color_override("font_color", ELIMINATION_DANGER_COLOR)
		else:
			_place.text = "%s / %d" % [place_name(progress.places[player_index]), elim.alive_count()]
			_place.add_theme_color_override("font_color",
					ELIMINATION_DANGER_COLOR if at_risk == player_index else Color.WHITE)
		_lap.text = "Tour %d" % maxi(1, progress.current_lap(player_index))
		if elim.is_eliminated(player_index):
			_time.text = format_time(elim.elimination_times[player_index])
		else:
			_time.text = format_time(maxf(progress.time_at(race_manager.tick), 0.0))
	else:
		var count := progress.kart_count()
		_place.text = "%s / %d" % [place_name(progress.places[player_index]), count]
		_place.add_theme_color_override("font_color", Color.WHITE)
		_lap.text = "Tour %d / %d" % [maxi(1, progress.current_lap(player_index)), progress.laps]
		if progress.has_finished(player_index):
			_time.text = format_time(progress.finish_times[player_index])
		else:
			_time.text = format_time(maxf(progress.time_at(race_manager.tick), 0.0))
	var best := progress.best_lap_times[player_index]
	_best.text = "Meilleur tour %s" % format_time(best) if best >= 0.0 else ""
	for place: int in _standings.size():
		var index := progress.standings[place]
		var label := _standings[place]
		var name := race_manager.slots[index].display_name
		if elim != null and elim.is_eliminated(index):
			label.text = "%d. %s  (éliminé)" % [place + 1, name]
			label.add_theme_color_override("font_color", ELIMINATED_COLOR)
		elif index == at_risk:
			label.text = "%d. %s" % [place + 1, name]
			label.add_theme_color_override("font_color", ELIMINATION_DANGER_COLOR)
		else:
			label.text = "%d. %s%s" % [place + 1, name, "  (arrivé)" if progress.has_finished(index) else ""]
			var color := PLAYER_COLOR if index == player_index else \
					(FINISHED_COLOR if progress.has_finished(index) else Color.WHITE)
			label.add_theme_color_override("font_color", color)
		if place < _standings_ready.size():
			var ready := _standings_ready[place]
			var show_ready := race_manager.abilities.is_ready(index)
			ready.visible = show_ready
			if show_ready:
				var character := race_manager.slots[index].character
				var ulti := race_manager.abilities.ulti(index)
				var badge_color := character.color if character != null else (ulti.color if ulti != null else Color.WHITE)
				ready.add_theme_color_override("font_color", badge_color)
				ready.position = Vector2(label.position.x + label.get_combined_minimum_size().x + 6.0,
						label.position.y + 1.0)


func _update_elimination_countdown() -> void:
	var elim := race_manager.elimination
	if elim == null or race_manager.phase != RaceManager.Phase.RACING:
		_elimination_countdown.visible = false
		return
	var left := elim.seconds_until_next(race_manager.tick)
	if left < 0.0:
		_elimination_countdown.visible = false
		return
	_elimination_countdown.visible = true
	var warning := elim.is_warning(race_manager.tick)
	if warning:
		var at_risk := elim.last_alive(race_manager.progress)
		var text := "Élimination dans %d s !" % ceili(left)
		if at_risk == player_index and not elim.is_eliminated(player_index):
			text += " · TU ES DERNIER !"
		_elimination_countdown.text = text
		_elimination_countdown.add_theme_font_size_override("font_size", 34)
		_elimination_countdown.add_theme_color_override("font_color", ELIMINATION_DANGER_COLOR)
	else:
		_elimination_countdown.text = "Élimination dans %d s" % ceili(left)
		_elimination_countdown.add_theme_font_size_override("font_size", 22)
		_elimination_countdown.add_theme_color_override("font_color", Color(0.92, 0.92, 0.95))


func _update_key() -> void:
	var key := race_manager.race_key
	_key.visible = key.enabled and not time_trial and race_manager.is_racing()
	if not _key.visible:
		return
	if key.carrier >= 0:
		_key.text = "Clé : %s (%s)" % [race_manager.slots[key.carrier].display_name,
				place_name(race_manager.progress.places[key.carrier])]
	elif key.return_at >= 0:
		var seconds := ceili(float(maxi(0, key.return_at - race_manager.tick)) / Simulation.TICK_RATE)
		_key.text = "Clé : revient dans %d s" % seconds
	else:
		_key.text = "Clé : à prendre"


func _update_teams(block_shown: bool) -> void:
	if _team_box == null:
		return
	var teams := race_manager.teams if race_manager != null else null
	var progress := race_manager.progress if race_manager != null else null
	_team_box.visible = teams != null and progress != null and not time_trial and block_shown
	if not _team_box.visible:
		return
	var perf_top := not compact and driving_hud != null and driving_hud.is_showing_performance() \
			and driving_hud._performance != null and driving_hud._performance.anchor_bottom == 0.0
	_team_box.offset_top = 96.0 if perf_top else (76.0 if compact else 20.0)
	var my_team := teams.team_of(player_index)
	var teammate := teams.teammate_of(player_index)
	if teammate >= 0 and teammate < race_manager.slots.size():
		_teammate_label.text = "%s · Coéquipier : %s (%s)" % [
			teams.team_name(my_team),
			race_manager.slots[teammate].display_name,
			place_name(progress.places[teammate]),
		]
	else:
		_teammate_label.text = "%s · Seul" % teams.team_name(my_team)
	_teammate_label.add_theme_color_override("font_color", teams.team_color(my_team).lightened(0.25))
	var ranked := teams.race_standings(progress, race_manager.slots)
	if _team_scores.size() != ranked.size():
		for label: Label in _team_scores:
			label.free()
		_team_scores.clear()
		for i: int in ranked.size():
			_team_scores.append(_box_label(_team_box, 17))
	for i: int in ranked.size():
		var entry := ranked[i]
		var label := _team_scores[i]
		label.text = "%d. %s : %d pts" % [i + 1, entry.name, entry.points]
		var color := PLAYER_COLOR if entry.team_id == my_team else entry.color.lightened(0.25)
		label.add_theme_color_override("font_color", color)


func _box_label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", maxi(4, font_size / 6))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	parent.add_child(label)
	return label


func _update_mark_timer(label: Label, running: RunningEffect, title: String) -> void:
	label.visible = running != null
	if running != null:
		var tenths := ceili(float(running.ticks_left * 10) / Simulation.TICK_RATE)
		label.text = "%s  ·  %d,%d s" % [title, tenths / 10, tenths % 10]


func _update_puppet_banner(kart: Kart) -> void:
	var controlled := PuppetEffect.on_kart(kart)
	if controlled != null and controlled.source >= 0 and controlled.source < race_manager.slots.size():
		_puppet.add_theme_color_override("font_color", PuppetEffect.MARK_COLOR.lightened(0.25))
		_update_mark_timer(_puppet, controlled,
				"Contrôlé par %s" % race_manager.slots[controlled.source].display_name)
		return
	var driving := PuppetEffect.running_for_master(race_manager.powers, player_index)
	var victim := PuppetEffect.controlled_by(race_manager.powers, player_index)
	if driving != null and victim >= 0 and victim < race_manager.slots.size():
		_puppet.add_theme_color_override("font_color", Color(0.95, 0.78, 1.0))
		_update_mark_timer(_puppet, driving, "Tu pilotes %s" % race_manager.slots[victim].display_name)
		return
	_puppet.visible = false


func _update_isolation_banner(kart: Kart) -> void:
	var running := IsolationEffect.on_kart(kart)
	var partner := IsolationEffect.partner_of(kart)
	if running != null and partner >= 0 and partner < race_manager.slots.size():
		_in_duel = true
		var ammo := IsolationEffect.ammo_of(kart)
		if running.power != null:
			_isolation.add_theme_color_override("font_color", running.power.color.lightened(0.35))
		_update_mark_timer(_isolation, running,
				"Duel contre %s  ·  Tirs : %d" % [race_manager.slots[partner].display_name, ammo])
	else:
		_isolation.visible = false


func _update_countdown() -> void:
	_waiting.visible = race_manager.waiting_for_start
	if _waiting.visible:
		_countdown.hide()
		return
	if race_manager.phase == RaceManager.Phase.COUNTDOWN:
		_countdown.visible = true
		_countdown.text = str(ceili(race_manager.countdown_left()))
		return
	var since_go := (race_manager.tick - race_manager.go_tick) * Simulation.DT
	_countdown.visible = race_manager.is_racing() and since_go < GO_TIME
	_countdown.text = "Partez !"


## The item in hand, in its colour (with its uses left when more than one),
## or names rolling by while it is drawn.
func _update_item() -> void:
	var items := race_manager.items
	var finished := race_manager.progress != null and race_manager.progress.is_out(player_index)
	_item.visible = items.is_active() and not finished
	if not _item.visible:
		return
	if items.is_drawing(player_index):
		var names := items.roulette_items(player_index)
		var roll := floori(race_manager.tick * Simulation.DT * ROULETTE_RATE)
		_item.text = names[roll % names.size()].display_name if not names.is_empty() else ""
		_item.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
		return
	var item := items.usable_item(player_index)
	if item == null:
		_item.text = ""
		return
	var uses := items.uses_left[player_index]
	_item.text = item.display_name + (" ×%d" % uses if uses > 1 else "")
	if not compact and item.can_aim_back:
		_item.text += "  ·  ↓ ou frein + objet"
	_item.add_theme_color_override("font_color", item.color.lightened(0.2))


## The player's kart going the wrong way round for a while (cosmetic: read
## from the kart and the centre line).
func _update_wrong_way(delta: float) -> void:
	if not race_manager.is_racing() or race_manager.track == null or race_manager.is_eliminated(player_index):
		_backward_time = 0.0
		return
	var kart := race_manager.karts[player_index]
	var frame := race_manager.track.path.frame_at(race_manager.track_distance(player_index),
			race_manager.track_route(player_index))
	if kart.state.velocity.dot(-frame.basis.z) < -WRONG_WAY_SPEED:
		_backward_time += delta
	else:
		_backward_time = 0.0


func _on_lap_completed(slot_index: int, lap: int) -> void:
	if slot_index != player_index:
		return
	if time_trial:
		_update_time_trial_delta(slot_index, lap)
	if race_manager.elimination != null:
		notify("Tour %d" % (lap + 1))
		return
	if race_manager.progress.has_finished(slot_index):
		return
	if lap == race_manager.progress.laps - 1:
		notify("Dernier tour !")
	else:
		notify("Tour %d / %d" % [lap + 1, race_manager.progress.laps])


func _update_time_trial_delta(slot_index: int, lap: int) -> void:
	if _tt_record == null or race_manager.progress == null:
		return
	var progress := race_manager.progress
	var finished := progress.has_finished(slot_index)
	var delta := 0.0
	var has_delta := false
	if finished:
		if _tt_record.has_best_time():
			delta = progress.finish_times[slot_index] - _tt_record.best_time
			has_delta = true
	elif _tt_record.lap_splits.size() >= progress.laps and lap >= 1 and lap <= _tt_record.lap_splits.size():
		delta = progress.lap_start_times[slot_index] - _tt_record.lap_splits[lap - 1]
		has_delta = true
	elif _tt_record.has_best_lap() and progress.last_lap_times[slot_index] >= 0.0:
		delta = progress.last_lap_times[slot_index] - _tt_record.best_lap
		has_delta = true
	if has_delta:
		_show_record_delta(delta, finished)


func _show_record_delta(delta: float, sticky: bool) -> void:
	if _delta_label == null:
		return
	_delta_label.text = format_delta(delta)
	_delta_label.add_theme_color_override("font_color",
			DELTA_FASTER_COLOR if delta < 0.0 else DELTA_SLOWER_COLOR)
	_delta_left = DELTA_DISPLAY_TIME
	_delta_sticky = sticky


func _on_checkpoint_missed(slot_index: int) -> void:
	if slot_index == player_index:
		notify("Point de passage manqué : retour juste avant")


func _on_obstacle_hit(slot_index: int, obstacle: int) -> void:
	if slot_index == player_index:
		notify(race_manager.track.definition.obstacles[obstacle].hit_message)


func _on_start_boost(slot_index: int) -> void:
	if slot_index == player_index:
		notify("Turbo de départ !")


func _on_kart_hit(slot_index: int, by_slot: int) -> void:
	if _specific_hit_tick == race_manager.tick and (slot_index == player_index or by_slot == player_index):
		return
	if slot_index == player_index:
		notify("Touché !" if by_slot == slot_index or by_slot < 0
				else "Touché par %s !" % race_manager.slots[by_slot].display_name)
	elif by_slot == player_index:
		notify("Tu as touché %s !" % race_manager.slots[slot_index].display_name)


func _on_kart_rewound(victim: int, source: int, _from: Transform3D, _to: Transform3D, _power: PowerDef) -> void:
	if victim == player_index:
		_specific_hit_tick = race_manager.tick
		notify("Rembobiné par %s !" % race_manager.slots[source].display_name)
	elif source == player_index:
		_specific_hit_tick = race_manager.tick
		notify("%s rembobiné !" % race_manager.slots[victim].display_name)


## Reached by what is no hit (rain): said by its name.
func _on_kart_reached(slot_index: int, by_slot: int, power: PowerDef) -> void:
	if power.bot_moment == PowerDef.BotMoment.STEAL_BEHIND \
			or power.bot_moment == PowerDef.BotMoment.SWAP_AHEAD \
			or power.bot_moment == PowerDef.BotMoment.ISOLATION_AHEAD:
		return # Dedicated signals supply the messages.
	if slot_index == player_index:
		notify("%s !" % power.display_name if by_slot == slot_index or by_slot < 0
				else "%s de %s !" % [power.display_name, race_manager.slots[by_slot].display_name])
	elif by_slot == player_index:
		if power.bot_moment == PowerDef.BotMoment.NIGHT_AHEAD:
			notify("%s !" % power.display_name)
		else:
			notify("%s sur %s !" % [power.display_name, race_manager.slots[slot_index].display_name])


func _on_kart_swapped(caster: int, target: int, _caster_from: Transform3D, _target_from: Transform3D,
		_color: Color) -> void:
	if player_index == target:
		notify("Échangé par %s !" % race_manager.slots[caster].display_name)
	elif player_index == caster:
		notify("Échange avec %s !" % race_manager.slots[target].display_name)


func _on_swap_blocked(caster: int, target: int, shielded: bool) -> void:
	if player_index == caster:
		notify("Échange bloqué !" if shielded else "Échange sans effet !")
	elif player_index == target and shielded:
		notify("Échange paré !")


func _on_swap_cancelled(caster: int, target: int, by_ghost: bool) -> void:
	if player_index == caster or player_index == target:
		notify("Échange annulé par le Fantôme !" if by_ghost else "Échange annulé !")


func _on_isolation_started(caster: int, target: int, _power: PowerDef) -> void:
	if player_index == caster:
		_in_duel = true
		notify("Duel contre %s !" % race_manager.slots[target].display_name)
	elif player_index == target:
		_in_duel = true
		notify("Isolé par %s !" % race_manager.slots[caster].display_name)


func _on_isolation_ended(winner: int, loser: int, _power: PowerDef) -> void:
	var was_in_duel := _in_duel
	if player_index == winner or player_index == loser or (winner < 0 and was_in_duel):
		_in_duel = false
	if race_manager.progress != null and race_manager.progress.is_out(player_index):
		return
	if player_index == winner:
		notify("Duel gagné · Turbo !")
	elif player_index == loser:
		notify("Duel perdu · Ralenti !")
	elif winner < 0 and was_in_duel:
		notify("Duel terminé !")


func _on_item_stolen(victim: int, thief: int, item: ItemDef) -> void:
	if victim == player_index:
		notify("Objet volé par %s !" % race_manager.slots[thief].display_name)
	elif thief == player_index:
		notify("%s récupéré !" % item.display_name)


func _on_steal_failed(thief: int, reason: RaceItems.StealFailure) -> void:
	if thief != player_index:
		return
	match reason:
		RaceItems.StealFailure.OUT_OF_REACH:
			notify("Vol raté · aucun poursuivant à portée")
		RaceItems.StealFailure.NO_AVAILABLE_ITEM:
			notify("Vol raté · aucun objet disponible")
		RaceItems.StealFailure.PROTECTED:
			notify("Vol bloqué !")
		RaceItems.StealFailure.DECOY:
			notify("Vol raté · un leurre !")


func _on_gauge_filled(slot_index: int) -> void:
	if slot_index == player_index:
		notify("Ulti prête !")


func _on_kart_finished(slot_index: int) -> void:
	if slot_index == player_index:
		notify("Arrivée !" if time_trial
				else "Arrivée : %s !" % place_name(race_manager.progress.places[slot_index]))


func _on_kart_eliminated(slot_index: int, place: int) -> void:
	if slot_index == player_index:
		notify("Éliminé · %s" % place_name(place))
	elif race_manager != null and slot_index < race_manager.slots.size():
		notify("%s éliminé (%s)" % [race_manager.slots[slot_index].display_name, place_name(place)])


func _label(font_size: int, at: Vector2) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", maxi(4, font_size / 6))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	label.position = at
	add_child(label)
	return label


## Label centred across the screen, its middle at `height` (share of the
## screen height).
func _centered(font_size: int, height: float) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", maxi(6, font_size / 8))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(label)
	label.anchor_left = 0.0
	label.anchor_right = 1.0
	label.anchor_top = height
	label.anchor_bottom = height
	label.offset_top = -font_size
	label.offset_bottom = font_size
	label.visible = false
	return label
