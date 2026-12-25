class_name ResultsPanel
extends CanvasLayer
## The finish screen (docs §5.4): opens once every local player has crossed
## the line for the last time and keeps filling in as the bots finish.
## Place, name, race time (or the gap still being raced), best lap, every
## kart's character and each bot's deck, to see who played what; the local
## players' rows stand out.
## Its buttons never take the focus: it opens while the player may still be
## pressing Space (drift) or A (accelerate), which would press a focused
## button. Keys and gamepad go through the race scene instead.

signal restart_requested
signal menu_requested
signal save_replay_requested
signal replays_requested
signal cup_standings_requested
signal cup_next_race_requested

enum CupView { RACE, STANDINGS }

const ACCENT := Color(1.0, 0.75, 0.3)
const PLAYER_COLOR := Color(1.0, 0.85, 0.3)
const OK_COLOR := Color(0.45, 0.95, 0.5)
const FAIL_COLOR := Color(1.0, 0.42, 0.38)
const PODIUM_GOLD := Color(1.0, 0.84, 0.22)
const PODIUM_SILVER := Color(0.82, 0.86, 0.94)
const PODIUM_BRONZE := Color(0.88, 0.56, 0.30)
const HEADINGS: Array[String] = ["", "Kart", "Temps", "Meilleur tour", "Personnage", "Deck", "Type"]
const TEAM_HEADINGS: Array[String] = ["", "Équipe", "Pilotes", "Points"]
const CUP_HEADINGS: Array[String] = ["", "Pilote", "Course", "Total"]
const CUP_TEAM_HEADINGS: Array[String] = ["", "Équipe", "Course", "Total"]

var race_manager: RaceManager
## Slots of the local players, in player order.
var player_indices: Array[int] = [0]
var replay_mode: bool = false
var network_race: bool = false
var time_trial_mode: bool = false
var time_trial_track_name: String = ""
var time_trial_total: float = -1.0
var time_trial_best_lap: float = -1.0
var time_trial_previous_best: float = -1.0
var time_trial_new_record: bool = false
var time_trial_new_best_lap: bool = false
var replay_check_ok: bool = true
var replay_check_text: String = ""
var cup_mode: bool = false
var cup_view: CupView = CupView.RACE
var cup_name: String = ""
var cup_race_number: int = 1
var cup_total_races: int = 1
var cup_track_name: String = ""
var cup_finished: bool = false

var _title: Label
var _cup_subtitle: Label
var _table: GridContainer
var _team_winner_label: Label
var _team_table: GridContainer
var _cup_table: GridContainer
var _cup_team_table: GridContainer
var _time_trial_box: VBoxContainer
var _tt_time_label: Label
var _tt_best_lap_label: Label
var _tt_record_label: Label
var _rows: Array[Array] = []
var _team_rows: Array[Array] = []
var _cup_rows: Array[Array] = []
var _cup_team_rows: Array[Array] = []
var _restart: Button
var _menu_button: Button
var _save_replay: Button
var _replays_button: Button
var _replay_status: Label
var _hint_label: Label


func _ready() -> void:
	layer = 11
	visible = false
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.9)
	style.set_content_margin_all(22.0)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.custom_minimum_size.x = 700.0
	panel.add_child(column)
	_title = _cell("", 30, ACCENT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_cup_subtitle = _cell("", 20, ACCENT)
	_cup_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cup_subtitle.visible = false
	column.add_child(_cup_subtitle)
	_replay_status = _cell("", 18, OK_COLOR)
	_replay_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_replay_status.visible = false
	column.add_child(_replay_status)
	_table = GridContainer.new()
	_table.columns = HEADINGS.size()
	_table.add_theme_constant_override("h_separation", 24)
	_table.add_theme_constant_override("v_separation", 4)
	column.add_child(_table)
	_rebuild_rows()
	_team_winner_label = _cell("", 20, PODIUM_GOLD)
	_team_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_team_winner_label.visible = false
	column.add_child(_team_winner_label)
	_team_table = GridContainer.new()
	_team_table.columns = TEAM_HEADINGS.size()
	_team_table.add_theme_constant_override("h_separation", 24)
	_team_table.add_theme_constant_override("v_separation", 4)
	_team_table.visible = false
	column.add_child(_team_table)
	_cup_table = GridContainer.new()
	_cup_table.columns = CUP_HEADINGS.size()
	_cup_table.add_theme_constant_override("h_separation", 28)
	_cup_table.add_theme_constant_override("v_separation", 6)
	_cup_table.visible = false
	column.add_child(_cup_table)
	_cup_team_table = GridContainer.new()
	_cup_team_table.columns = CUP_TEAM_HEADINGS.size()
	_cup_team_table.add_theme_constant_override("h_separation", 28)
	_cup_team_table.add_theme_constant_override("v_separation", 6)
	_cup_team_table.visible = false
	column.add_child(_cup_team_table)
	_time_trial_box = VBoxContainer.new()
	_time_trial_box.add_theme_constant_override("separation", 8)
	_time_trial_box.visible = false
	column.add_child(_time_trial_box)
	_tt_time_label = _cell("", 26, Color.WHITE)
	_tt_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_trial_box.add_child(_tt_time_label)
	_tt_best_lap_label = _cell("", 22, PLAYER_COLOR)
	_tt_best_lap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_trial_box.add_child(_tt_best_lap_label)
	_tt_record_label = _cell("", 18, Color(0.8, 0.85, 0.92))
	_tt_record_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_trial_box.add_child(_tt_record_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	_restart = _button(buttons, "Recommencer", _on_primary_pressed)
	_save_replay = _button(buttons, "Enregistrer le replay", save_replay_requested.emit)
	_replays_button = _button(buttons, "Replays", replays_requested.emit)
	_menu_button = _button(buttons, "Changer de difficulté", menu_requested.emit)
	_hint_label = _cell("Entrée ou Start : recommencer · Retour arrière ou Y : changer de difficulté", 15,
			Color(0.7, 0.72, 0.78))
	column.add_child(_hint_label)


func _rebuild_rows() -> void:
	for child: Node in _table.get_children():
		child.free()
	_rows.clear()
	for heading: String in HEADINGS:
		_table.add_child(_cell(heading, 16, Color(0.7, 0.72, 0.78)))
	if race_manager == null:
		return
	for i: int in race_manager.kart_count():
		var row: Array[Label] = []
		for column_index: int in HEADINGS.size():
			var cell := _cell("", 20, Color.WHITE)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL if column_index == 1 else Control.SIZE_FILL
			_table.add_child(cell)
			row.append(cell)
		_rows.append(row)


func open() -> void:
	if race_manager != null and not time_trial_mode and _rows.size() != race_manager.kart_count():
		_rebuild_rows()
	_table.visible = not time_trial_mode
	_team_winner_label.visible = false
	_team_table.visible = false
	_time_trial_box.visible = time_trial_mode
	_cup_table.visible = false
	_cup_team_table.visible = false
	_restart.visible = not network_race
	_menu_button.visible = true
	if time_trial_mode:
		_cup_subtitle.visible = false
		_save_replay.visible = false
		_replays_button.visible = false
		_restart.text = "Recommencer"
		_menu_button.text = "Menu"
		_replay_status.visible = time_trial_new_record
		_replay_status.text = "Nouveau record !"
		_replay_status.add_theme_color_override("font_color", OK_COLOR)
		_hint_label.text = "Entrée ou Start : recommencer · Retour arrière ou Y : menu"
	elif network_race:
		_cup_subtitle.visible = false
		_save_replay.visible = false
		_replays_button.visible = false
		_replay_status.visible = false
		_menu_button.text = "Salle d’attente"
		_hint_label.text = "Entrée, Retour arrière, Start ou Y : salle d’attente"
	elif replay_mode:
		_cup_subtitle.visible = false
		_save_replay.visible = false
		_replays_button.visible = true
		_restart.text = "Revoir le replay"
		_menu_button.text = "Menu principal"
		_replay_status.visible = not replay_check_text.is_empty()
		_replay_status.text = replay_check_text
		_replay_status.add_theme_color_override("font_color", OK_COLOR if replay_check_ok else FAIL_COLOR)
		_hint_label.text = "Entrée ou Start : revoir · Retour arrière ou Y : liste des replays"
	elif cup_mode:
		cup_view = CupView.RACE
		_cup_subtitle.visible = not cup_name.is_empty()
		_cup_subtitle.text = "%s · Course %d / %d · %s" % [cup_name, cup_race_number, cup_total_races, cup_track_name]
		_cup_subtitle.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
		_save_replay.visible = true
		_save_replay.disabled = false
		_save_replay.text = "Enregistrer le replay"
		_replays_button.visible = false
		_restart.text = "Classement général"
		_menu_button.text = "Abandonner la coupe"
		_replay_status.text = ""
		_replay_status.visible = false
		_hint_label.text = "Entrée ou Start : classement général · Retour arrière ou Y : abandonner la coupe"
	else:
		_cup_subtitle.visible = false
		_save_replay.visible = true
		_save_replay.disabled = false
		_save_replay.text = "Enregistrer le replay"
		_replays_button.visible = false
		_restart.text = "Recommencer"
		_menu_button.text = "Changer de difficulté"
		_replay_status.text = ""
		_replay_status.visible = false
		_hint_label.text = "Entrée ou Start : recommencer · Retour arrière ou Y : changer de difficulté"
	visible = true
	_refresh()


func open_cup_standings(state: CupState) -> void:
	cup_mode = true
	cup_view = CupView.STANDINGS
	cup_finished = state.is_finished()
	cup_name = state.cup.display_name if state.cup != null else ""
	cup_race_number = state.race_index + 1
	cup_total_races = state.race_count()
	var upcoming := state.next_track()
	cup_track_name = upcoming.display_name if upcoming != null else ""
	_table.visible = false
	_team_winner_label.visible = false
	_team_table.visible = false
	_time_trial_box.visible = false
	_replay_status.visible = false
	_cup_table.visible = true
	_cup_subtitle.visible = true
	var ranked := state.standings()
	_populate_cup_standings(ranked)
	var team_ranked := state.team_standings()
	_cup_team_table.visible = state.duo_enabled and not team_ranked.is_empty()
	if _cup_team_table.visible:
		_populate_cup_team_standings(team_ranked)
	if cup_finished:
		_title.text = "Classement final · %s" % cup_name if not cup_name.is_empty() else "Classement final"
		var podium_parts: Array[String] = []
		for i: int in mini(3, ranked.size()):
			podium_parts.append("%s %s" % [RaceHud.place_name(i + 1), ranked[i].display_name])
		var subtitle := "Podium : " + " · ".join(podium_parts)
		if not team_ranked.is_empty():
			subtitle += "  |  Équipe gagnante : %s (%d pts)" % [team_ranked[0].name, team_ranked[0].points]
		_cup_subtitle.text = subtitle
		_cup_subtitle.add_theme_color_override("font_color", PODIUM_GOLD)
		_restart.visible = false
		_menu_button.visible = true
		_menu_button.text = "Retour au menu"
		_hint_label.text = "Entrée, Retour arrière, Start ou Y : retour au menu"
	else:
		_title.text = "Classement général · %s" % cup_name if not cup_name.is_empty() else "Classement général"
		_cup_subtitle.text = "Course %d / %d · %s" % [state.race_index + 2, cup_total_races, cup_track_name]
		_cup_subtitle.add_theme_color_override("font_color", ACCENT)
		_restart.visible = true
		_restart.text = "Course suivante"
		_menu_button.visible = true
		_menu_button.text = "Abandonner la coupe"
		_hint_label.text = "Entrée ou Start : course suivante · Retour arrière ou Y : abandonner la coupe"
	_save_replay.visible = false
	_replays_button.visible = false
	visible = true


func _rebuild_cup_rows(count: int) -> void:
	for child: Node in _cup_table.get_children():
		child.free()
	_cup_rows.clear()
	for heading: String in CUP_HEADINGS:
		_cup_table.add_child(_cell(heading, 16, Color(0.7, 0.72, 0.78)))
	for i: int in count:
		var row: Array[Label] = []
		for column_index: int in CUP_HEADINGS.size():
			var cell := _cell("", 20, Color.WHITE)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL if column_index == 1 else Control.SIZE_FILL
			_cup_table.add_child(cell)
			row.append(cell)
		_cup_rows.append(row)


func _populate_cup_standings(ranked: Array[CupState.Entrant]) -> void:
	if _cup_rows.size() != ranked.size():
		_rebuild_cup_rows(ranked.size())
	for place: int in ranked.size():
		var entrant := ranked[place]
		var row: Array = _cup_rows[place]
		var is_local := entrant.local_player_number > 0
		var is_podium := cup_finished and place < 3
		var podium_color := PODIUM_GOLD if place == 0 else (PODIUM_SILVER if place == 1 else PODIUM_BRONZE)
		var base_color := podium_color if is_podium else (PLAYER_COLOR if is_local else Color.WHITE)
		var font_size := 24 if (is_podium and place == 0) else (22 if (is_podium and place == 1) else (21 if is_podium else 20))
		(row[0] as Label).text = RaceHud.place_name(place + 1) if is_podium else "%d." % (place + 1)
		(row[1] as Label).text = entrant.display_name
		(row[2] as Label).text = "+%d" % entrant.last_race_points
		(row[3] as Label).text = "%d pts" % entrant.points
		for col: int in row.size():
			var cell := row[col] as Label
			cell.add_theme_font_size_override("font_size", font_size)
			var cell_color := PLAYER_COLOR if (is_local and col == 1 and not is_podium) else base_color
			cell.add_theme_color_override("font_color", cell_color)


func _on_primary_pressed() -> void:
	if cup_mode:
		if cup_view == CupView.RACE:
			cup_standings_requested.emit()
		elif not cup_finished:
			cup_next_race_requested.emit()
		return
	restart_requested.emit()


func mark_replay_saved(message: String, ok: bool = true) -> void:
	_replay_status.text = message
	_replay_status.visible = true
	_replay_status.add_theme_color_override("font_color", OK_COLOR if ok else FAIL_COLOR)
	if ok:
		_save_replay.disabled = true
		_save_replay.text = "Replay enregistré"


func _process(_delta: float) -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	if cup_mode and cup_view == CupView.STANDINGS:
		return
	if time_trial_mode:
		_title.text = "Contre-la-montre · %s" % time_trial_track_name \
				if not time_trial_track_name.is_empty() else "Contre-la-montre"
		var delta_text := ""
		if time_trial_previous_best >= 0.0 and time_trial_total >= 0.0:
			delta_text = "  (%s)" % RaceHud.format_delta(time_trial_total - time_trial_previous_best)
		_tt_time_label.text = "Temps total : %s%s" % [RaceHud.format_time(time_trial_total), delta_text]
		_tt_best_lap_label.text = "Meilleur tour : %s%s" % [
			RaceHud.format_time(time_trial_best_lap),
			"  · Record du tour !" if time_trial_new_best_lap else "",
		]
		var record_time := time_trial_total if time_trial_new_record else time_trial_previous_best
		_tt_record_label.text = "Record du circuit : %s" % RaceHud.format_time(record_time) \
				if record_time >= 0.0 else ""
		return
	var progress := race_manager.progress
	if progress == null:
		return
	if _rows.size() != race_manager.kart_count():
		_rebuild_rows()
	_title.text = ("Fin du replay · Élimination" if race_manager.elimination != null else "Fin du replay") \
			if (replay_mode and player_indices.is_empty()) \
			else (("%s · Course %d / %d" % [title(race_manager, player_indices), cup_race_number, cup_total_races])
			if cup_mode else title(race_manager, player_indices))
	var winner_time := race_manager.result_winner_time()
	var elim := race_manager.elimination
	for place: int in _rows.size():
		var index := progress.standings[place]
		var row: Array = _rows[place]
		var time := progress.finish_times[index]
		(row[0] as Label).text = "%d." % (place + 1)
		(row[1] as Label).text = race_manager.slots[index].display_name
		if elim != null:
			if index == elim.winner_index:
				(row[2] as Label).text = "Vainqueur"
			elif elim.is_eliminated(index):
				(row[2] as Label).text = "éliminé à %s" % format_clock(elim.elimination_times[index])
			else:
				(row[2] as Label).text = "en course"
		elif time < 0.0:
			(row[2] as Label).text = "—" if network_race and race_manager.phase == RaceManager.Phase.FINISHED \
					else "en course"
		elif place == 0:
			(row[2] as Label).text = RaceHud.format_time(time)
		else:
			(row[2] as Label).text = "%s  (+%.2f)" % [RaceHud.format_time(time), time - winner_time]
		(row[3] as Label).text = RaceHud.format_time(progress.best_lap_times[index])
		(row[4] as Label).text = character_name(race_manager.slots[index])
		(row[5] as Label).text = deck_name(race_manager.slots[index])
		(row[6] as Label).text = kart_type_name(race_manager.slots[index])
		for cell: Label in row:
			cell.add_theme_color_override("font_color", PLAYER_COLOR if player_indices.has(index) else Color.WHITE)
		var character := race_manager.slots[index].character
		if character != null and not player_indices.has(index):
			# The character in the colour of its ulti, as on its gauge.
			(row[4] as Label).add_theme_color_override("font_color", character.color.lightened(0.25))
	_refresh_race_teams()


func _refresh_race_teams() -> void:
	var teams := race_manager.teams if race_manager != null else null
	var progress := race_manager.progress if race_manager != null else null
	if teams == null or progress == null or time_trial_mode:
		_team_winner_label.visible = false
		_team_table.visible = false
		return
	var ranked := teams.race_standings(progress, race_manager.slots)
	_team_table.visible = not ranked.is_empty()
	_team_winner_label.visible = not ranked.is_empty()
	if ranked.is_empty():
		return
	_team_winner_label.text = "Équipe gagnante : %s (%d pts)" % [ranked[0].name, ranked[0].points]
	if _team_rows.size() != ranked.size():
		_rebuild_team_grid(_team_table, _team_rows, TEAM_HEADINGS, ranked.size())
	for place: int in ranked.size():
		var entry := ranked[place]
		var row: Array = _team_rows[place]
		var is_winner := place == 0
		var base_color := PODIUM_GOLD if is_winner else (PLAYER_COLOR if entry.has_local_human else Color.WHITE)
		var font_size := 21 if is_winner else 19
		(row[0] as Label).text = RaceHud.place_name(place + 1) if is_winner else "%d." % (place + 1)
		(row[1] as Label).text = entry.name
		(row[2] as Label).text = " · ".join(entry.member_names)
		(row[3] as Label).text = "%d pts" % entry.points
		for col: int in row.size():
			var cell := row[col] as Label
			cell.add_theme_font_size_override("font_size", font_size)
			var cell_color := base_color if (is_winner or col != 1) else entry.color.lightened(0.25)
			cell.add_theme_color_override("font_color", cell_color)


func _populate_cup_team_standings(ranked: Array[Teams.ScoreEntry]) -> void:
	if _cup_team_rows.size() != ranked.size():
		_rebuild_team_grid(_cup_team_table, _cup_team_rows, CUP_TEAM_HEADINGS, ranked.size())
	for place: int in ranked.size():
		var entry := ranked[place]
		var row: Array = _cup_team_rows[place]
		var is_podium := cup_finished and place < 3
		var podium_color := PODIUM_GOLD if place == 0 else (PODIUM_SILVER if place == 1 else PODIUM_BRONZE)
		var base_color := podium_color if is_podium else (PLAYER_COLOR if entry.has_local_human else Color.WHITE)
		var font_size := 22 if (is_podium and place == 0) else (20 if is_podium else 19)
		(row[0] as Label).text = RaceHud.place_name(place + 1) if is_podium else "%d." % (place + 1)
		(row[1] as Label).text = entry.name
		(row[2] as Label).text = "+%d" % entry.last_race_points
		(row[3] as Label).text = "%d pts" % entry.points
		for col: int in row.size():
			var cell := row[col] as Label
			cell.add_theme_font_size_override("font_size", font_size)
			var cell_color := base_color if (is_podium or col != 1) else entry.color.lightened(0.25)
			cell.add_theme_color_override("font_color", cell_color)


func _rebuild_team_grid(grid: GridContainer, rows: Array[Array], headings: Array[String], count: int) -> void:
	for child: Node in grid.get_children():
		child.free()
	rows.clear()
	for heading: String in headings:
		grid.add_child(_cell(heading, 15, Color(0.7, 0.72, 0.78)))
	for i: int in count:
		var row: Array[Label] = []
		for column_index: int in headings.size():
			var cell := _cell("", 19, Color.WHITE)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL if column_index == 1 or column_index == 2 else Control.SIZE_FILL
			grid.add_child(cell)
			row.append(cell)
		rows.append(row)


static func format_clock(seconds: float) -> String:
	if seconds < 0.0:
		return "-:--"
	var total := floori(seconds)
	return "%d:%02d" % [total / 60, total % 60]


## "Arrivée : 2e sur 8" alone; "Arrivée : Joueur 1 2e · Joueur 2 5e" when
## several play.
static func title(race: RaceManager, players: Array[int]) -> String:
	var progress := race.progress
	if race.elimination != null:
		if players.size() == 1:
			var p := players[0]
			if p == race.elimination.winner_index:
				return "Victoire : 1er sur %d" % progress.kart_count()
			return "Éliminé : %s sur %d" % [RaceHud.place_name(progress.places[p]), progress.kart_count()]
		var elim_places: Array[String] = []
		for index: int in players:
			elim_places.append("%s %s" % [race.slots[index].display_name, RaceHud.place_name(progress.places[index])])
		return "Élimination : " + " · ".join(elim_places)
	if players.size() == 1:
		var heading := "Fin de course" if race.phase == RaceManager.Phase.FINISHED \
				and not progress.has_finished(players[0]) else "Arrivée"
		return "%s : %s sur %d" % [heading, RaceHud.place_name(progress.places[players[0]]), progress.kart_count()]
	var places: Array[String] = []
	for index: int in players:
		places.append("%s %s" % [race.slots[index].display_name, RaceHud.place_name(progress.places[index])])
	return "Arrivée : " + " · ".join(places)


## Every kart's character by name; nothing for a kart without one.
static func character_name(slot: PlayerSlot) -> String:
	return slot.character.display_name if slot.character != null else ""


## A bot's deck by name; nothing for players, whose decks are their own.
static func deck_name(slot: PlayerSlot) -> String:
	return slot.deck.display_name if slot.kind == PlayerSlot.Kind.BOT and slot.deck != null else ""


## Every kart's kind by name ("Équilibré", "Vitesse", ...).
static func kart_type_name(slot: PlayerSlot) -> String:
	return slot.kart_stats.display_name if slot.kart_stats != null else ""


func _cell(content: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(220.0, 52.0)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
