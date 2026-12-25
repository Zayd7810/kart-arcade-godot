class_name LobbyScreen
extends CanvasLayer
## The Wi-Fi entry screen and the connected room, styled with MenuTheme.

signal menu_sound(sound_name: StringName)
signal closed

var race_settings_path: String
var initial_settings: NetRaceConfig
var lobby: NetLobby
var discovery: LanDiscovery
## Ports of the game connection and of the announcements; tests use their
## own so that a game left open on the PC never gets in their way.
var game_port: int = NetLobby.GAME_PORT
var discovery_port: int = LanDiscovery.PORT
var discovery_address: String = LanDiscovery.BROADCAST_ADDRESS
var friends_mode: bool = false:
	set(value):
		friends_mode = value
		_apply_theme()

var _default_theme: Theme
var _friends_theme: Theme
var _root: Control
var _margins: MarginContainer
var _friends_banner: PanelContainer
var _entry: VBoxContainer
var _room: VBoxContainer
var _name_field: LineEdit
var _address: LineEdit
var _host: Button
var _join: Button
var _return: Button
var _games: VBoxContainer
var _status: Label
var _roster: Label
var _room_status: Label
var _address_info: Label
var _options: VBoxContainer
var _summary: Label
var _track: Button
var _laps: Label
var _preset: Button
var _boxes: Button
var _bots: Button
var _launch: Button
var _leave: Button
var _latency_delay: SpinBox
var _latency_jitter: SpinBox
var _latency_loss: SpinBox
var _latency_override: NetLatencySim.Settings
var _opening: bool = false


func _ready() -> void:
	layer = 12
	visible = false
	_default_theme = MenuTheme.build(MenuTheme.VariantKind.DEFAULT)
	_friends_theme = MenuTheme.build(MenuTheme.VariantKind.FRIENDS)

	lobby = NetLobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	_latency_override = NetLatencySim.command_line(OS.get_cmdline_user_args())
	lobby.roster_changed.connect(_on_roster_changed)
	lobby.settings_changed.connect(_refresh_room)
	lobby.join_failed.connect(_show_entry)
	lobby.host_left.connect(_on_host_left)
	lobby.race_started.connect(_on_race_started)
	discovery = LanDiscovery.new()
	add_child(discovery)
	discovery.sessions_changed.connect(_refresh_games)

	_root = Control.new()
	_root.name = "LobbyRoot"
	_root.theme = _friends_theme if friends_mode else _default_theme
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := Panel.new()
	backdrop.name = "Backdrop"
	backdrop.theme_type_variation = &"BackdropPanel"
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_margins = MarginContainer.new()
	_margins.name = "SafeMargins"
	_root.add_child(_margins)
	_margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_safe_margins()

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 14)
	_margins.add_child(shell)

	var header := PanelContainer.new()
	header.theme_type_variation = &"HeaderBannerPanel"
	shell.add_child(header)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	header.add_child(bar)

	_return = _button(bar, "◀ Retour", _back)
	_return.name = "LobbyReturnButton"
	_return.custom_minimum_size = Vector2(150.0, MenuTheme.TOUCH_MIN_HEIGHT)

	var title := _label(bar, "Wi-Fi local", &"TitleLabel")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_friends_banner = PanelContainer.new()
	_friends_banner.theme_type_variation = &"FriendsBanner"
	_friends_banner.visible = friends_mode
	bar.add_child(_friends_banner)
	var badge := Label.new()
	badge.theme_type_variation = &"BannerLabel"
	badge.text = "Entre amis"
	_friends_banner.add_child(badge)

	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(card)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	card.add_child(body)

	_entry = VBoxContainer.new()
	_entry.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_entry.add_theme_constant_override("separation", 12)
	body.add_child(_entry)
	_build_entry()

	_room = VBoxContainer.new()
	_room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_room.add_theme_constant_override("separation", 12)
	body.add_child(_room)
	_build_room()
	_room.hide()

	get_viewport().size_changed.connect(_apply_safe_margins)


func _build_entry() -> void:
	var host_card := _sub_card(_entry)
	var row := _row(host_card)
	_label(row, "Nom", &"SectionLabel")
	_name_field = _field(row, "Nom")
	_name_field.max_length = NetRaceConfig.MAX_NAME_LENGTH
	_host = _button(row, "Héberger", _host_game, &"LaunchButton")
	_host.custom_minimum_size = Vector2(190.0, MenuTheme.TOUCH_MIN_HEIGHT)

	_label(_entry, "Parties trouvées", &"SectionLabel")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 140.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_entry.add_child(scroll)
	_games = VBoxContainer.new()
	_games.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_games.add_theme_constant_override("separation", 8)
	scroll.add_child(_games)

	var join_card := _sub_card(_entry)
	row = _row(join_card)
	_label(row, "Adresse", &"SectionLabel")
	_address = _field(row, "Adresse IP de l’hôte")
	_address.text_submitted.connect(_join_address.unbind(1))
	_join = _button(row, "Rejoindre", _join_address)
	_join.custom_minimum_size = Vector2(190.0, MenuTheme.TOUCH_MIN_HEIGHT)

	_status = _label(_entry, "", &"ErrorLabel")


func _build_room() -> void:
	_address_info = _label(_room, "", &"SubtitleLabel")

	var roster_card := _sub_card(_room)
	var roster_col := VBoxContainer.new()
	roster_col.add_theme_constant_override("separation", 6)
	roster_card.add_child(roster_col)
	_label(roster_col, "Joueurs connectés", &"SectionLabel")
	_roster = _label(roster_col, "", &"BannerLabel")

	var opts_card := _sub_card(_room)
	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 10)
	opts_card.add_child(_options)
	var row := _row(_options)
	_track = _button(row, "", _change.bind("track_path", 1), &"ChoiceButton")
	_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var minus := _button(row, "−", _change.bind("laps", -1))
	minus.custom_minimum_size = Vector2(MenuTheme.TOUCH_MIN_HEIGHT, MenuTheme.TOUCH_MIN_HEIGHT)
	_laps = _label(row, "", &"BannerLabel")
	_laps.custom_minimum_size.x = 110.0
	var plus := _button(row, "+", _change.bind("laps", 1))
	plus.custom_minimum_size = Vector2(MenuTheme.TOUCH_MIN_HEIGHT, MenuTheme.TOUCH_MIN_HEIGHT)
	row = _row(_options)
	_preset = _button(row, "", _change.bind("item_preset", 1), &"ChoiceButton")
	_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boxes = _button(row, "", _change.bind("colour_boxes", 1), &"ChoiceButton")
	_boxes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bots = _button(row, "", _change.bind("bot_level", 1), &"ChoiceButton")
	_bots.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_summary = _label(_room, "", &"SubtitleLabel")
	_room_status = _label(_room, "", &"TitleLabel")
	_label(_room, "Réseau simulé (envoi)" if _latency_override == null
			else "Réseau simulé (ligne de commande)", &"SubtitleLabel")
	row = _row(_room)
	_latency_delay = _latency_field(row, "Retard", "ms", NetLatencySim.MAX_DELAY_MS)
	_latency_jitter = _latency_field(row, "Gigue", "ms", NetLatencySim.MAX_JITTER_MS)
	_latency_loss = _latency_field(row, "Perte", "%", NetLatencySim.MAX_LOSS_PERCENT)
	row = _row(_room)
	_launch = _button(row, "Lancer", lobby.launch, &"LaunchButton")
	_launch.custom_minimum_size = Vector2(240.0, 64.0)
	_leave = _button(row, "Quitter la salle", _back)
	_leave.custom_minimum_size = Vector2(210.0, MenuTheme.TOUCH_MIN_HEIGHT)


func open(choices: NetRaceConfig, character: CharacterDef, kart_type: KartStats) -> void:
	_apply_safe_margins()
	_apply_theme()
	initial_settings = choices
	lobby.character_path = character.resource_path
	lobby.kart_stats_path = kart_type.resource_path
	_name_field.text = TuningStore.load_network_name(race_settings_path)
	var latency := _latency_override if _latency_override != null \
			else TuningStore.load_network_latency(race_settings_path)
	lobby.latency.settings = latency
	_latency_delay.set_value_no_signal(latency.delay_ms)
	_latency_jitter.set_value_no_signal(latency.jitter_ms)
	_latency_loss.set_value_no_signal(latency.loss_percent)
	_show_entry()


func _latency_field(row: HBoxContainer, title: String, unit: String, maximum: int) -> SpinBox:
	_label(row, title, &"SubtitleLabel")
	var field := SpinBox.new()
	field.suffix = unit
	field.max_value = maximum
	field.editable = _latency_override == null
	field.value_changed.connect(_save_latency)
	row.add_child(field)
	return field


func _save_latency(_value: float) -> void:
	if _latency_override != null:
		return
	lobby.latency.settings = NetLatencySim.Settings.new(
			int(_latency_delay.value), int(_latency_jitter.value), int(_latency_loss.value))
	TuningStore.save_network_latency(lobby.latency.settings, race_settings_path)


func show_room() -> void:
	visible = true
	_entry.hide()
	_return.hide()
	_room.show()
	_refresh_room()
	_focus(_launch if _launch.visible else _leave)
	if lobby.role == NetLobby.Role.HOST and not lobby.in_race:
		var maximum := clampi(lobby.max_players, 1, RaceSession.KART_COUNT)
		discovery.announce(lobby.local_name, lobby.game_port, lobby.roster.size(), maximum,
				discovery_address, discovery_port)
	else:
		discovery.stop()


func _show_entry(message: String = "") -> void:
	visible = true
	_room.hide()
	_entry.show()
	_return.show()
	_status.text = message
	_host.disabled = false
	_join.disabled = false
	discovery.listen(discovery_port)
	_refresh_games()
	_focus(_host)


func _save_name() -> void:
	var chosen := NetRaceConfig.clean_name(_name_field.text)
	lobby.local_name = chosen if not chosen.is_empty() else TuningStore.load_network_name(race_settings_path)
	_name_field.text = lobby.local_name
	TuningStore.save_network_name(lobby.local_name, race_settings_path)


func _host_game() -> void:
	if lobby.role != NetLobby.Role.IDLE:
		return
	_save_name()
	lobby.settings = NetRaceConfig.from_settings(initial_settings.settings_dict())
	lobby.host(game_port)


func _join_address() -> void:
	_join_game(_address.text.strip_edges(), game_port)


func _join_game(address: String, port: int) -> void:
	if not visible or not _entry.visible or lobby.role != NetLobby.Role.IDLE:
		return
	_save_name()
	if not address.is_valid_ip_address():
		_status.text = NetLobby.CANNOT_CONNECT
		return
	if lobby.join(address, port) == OK:
		_status.text = "Connexion en cours…"
		_host.disabled = true
		_join.disabled = true
		discovery.stop()


func _on_roster_changed() -> void:
	if not visible:
		return
	if not _room.visible:
		show_room()
	else:
		_refresh_room()
		if lobby.role == NetLobby.Role.HOST and not lobby.in_race:
			discovery.update_announcement(lobby.local_name, lobby.game_port, lobby.roster.size(),
					clampi(lobby.max_players, 1, RaceSession.KART_COUNT))


func _on_race_started(_config: NetRaceConfig, _local_peer_id: int) -> void:
	discovery.stop()
	visible = false


func _on_host_left() -> void:
	if visible:
		_show_entry(NetLobby.HOST_LEFT)


func _back() -> void:
	if _entry.visible:
		_save_name()
	lobby.leave()
	discovery.stop()
	visible = false
	closed.emit()


func _refresh_games() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var selected: Variant = focus.get_meta("game") if focus != null and focus.has_meta("game") else null
	for child: Control in _games.get_children():
		child.hide()
		child.queue_free()
	var games := discovery.sessions()
	var previous := _host
	var next_focus: Control = _host
	if games.is_empty():
		_label(_games, "Aucune partie trouvée", &"SubtitleLabel")
	for game: Dictionary in games:
		var button := _button(_games, "%s · %s · %d/%d" % [
			game["name"], game["address"], game["players"], game["maximum"]],
			_join_game.bind(game["address"], game["port"]), &"ListItemButton")
		var key := "%s:%d" % [game["address"], game["port"]]
		button.set_meta("game", key)
		_link_vertical(previous, button)
		previous = button
		if key == selected:
			next_focus = button
	_link_vertical(previous, _join)
	_link_vertical(_join, _return)
	if selected != null and visible and _entry.visible:
		_focus(_address if _host.disabled else next_focus)


func _link_vertical(upper: Control, lower: Control) -> void:
	upper.focus_neighbor_bottom = upper.get_path_to(lower)
	lower.focus_neighbor_top = lower.get_path_to(upper)


## The address to type on the other PC, the likeliest first; the others
## (virtual network cards, most often) in small print after it.
static func address_text(addresses: PackedStringArray) -> String:
	if addresses.is_empty():
		return "Adresse IP locale · indisponible"
	var text := "Adresse IP locale · " + addresses[0]
	if addresses.size() > 1:
		text += "   (autres : %s)" % ", ".join(addresses.slice(1))
	return text


func _refresh_room() -> void:
	var is_host := lobby.role == NetLobby.Role.HOST
	_options.visible = is_host
	_options.get_parent().visible = is_host
	_launch.visible = is_host
	_address_info.visible = is_host
	if is_host:
		_address_info.text = address_text(LanDiscovery.lan_addresses(IP.get_local_addresses()))
	var names := PackedStringArray()
	for player: Dictionary in lobby.roster:
		names.append(player["name"] + (" (hôte)" if player["peer_id"] == NetLobby.HOST_ID else ""))
	_roster.text = "\n".join(names)
	_room_status.text = "" if is_host else "En attente de l'hôte"
	var choices := lobby.settings if lobby.settings != null else initial_settings
	if choices == null:
		return
	var track_index := NetRaceConfig.resource_index(RaceSession.TRACKS, choices.track_path)
	var track_name := RaceSession.TRACKS[track_index].display_name
	var rules := RaceSession.ITEM_PRESETS[choices.item_preset].display_name
	var can_colour := choices.deck_model == ItemRules.DeckModel.CLASSIC
	var boxes := "de couleur" if choices.colour_boxes and can_colour else "mystère"
	var bot_level: String = RaceMenu.LEVELS[choices.bot_level][0]
	_track.text = "Circuit · " + track_name
	_laps.text = "%d tour%s" % [choices.laps, "s" if choices.laps > 1 else ""]
	_preset.text = "Règles · " + rules
	_boxes.text = "Boîtes · " + boxes
	_boxes.disabled = not can_colour
	_bots.text = "Bots · " + bot_level
	var model := "Modèle · %s     Aspiration · %s" % [
		ItemRules.DECK_MODEL_NAMES[choices.deck_model], "oui" if choices.slipstream else "non"]
	_summary.text = model if is_host else "%s · %s\n%s · Boîtes %s · Bots %s\n%s" % [
		track_name, _laps.text, rules, boxes, bot_level, model]


func _change(field: String, amount: int) -> void:
	var current := lobby.settings
	var updated := NetRaceConfig.from_settings(current.settings_dict())
	match field:
		"track_path":
			var index := NetRaceConfig.resource_index(RaceSession.TRACKS, updated.track_path)
			var definition := RaceSession.TRACKS[(index + 1) % RaceSession.TRACKS.size()]
			updated.track_path = definition.resource_path
			updated.laps = clampi(definition.laps, 1, 9)
		"laps":
			updated.laps = clampi(updated.laps + amount, 1, 9)
		"item_preset":
			updated.item_preset = (updated.item_preset + 1) % RaceSession.ITEM_PRESETS.size()
		"colour_boxes":
			updated.colour_boxes = not updated.colour_boxes
		"bot_level":
			updated.bot_level = (updated.bot_level + 1) % RaceSession.SKILLS.size()
	lobby.update_settings(updated)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_cancel()
	elif pad != null and pad.pressed and pad.button_index == JOY_BUTTON_B:
		get_viewport().set_input_as_handled()
		_cancel()
	elif pad != null and pad.pressed and pad.button_index == JOY_BUTTON_A:
		var button := get_viewport().gui_get_focus_owner() as Button
		if button != null and is_ancestor_of(button) and not button.disabled:
			get_viewport().set_input_as_handled()
			button.pressed.emit()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and not key.echo and key.physical_keycode == KEY_BACKSPACE:
		get_viewport().set_input_as_handled()
		_cancel()


func _cancel() -> void:
	menu_sound.emit(&"menu_retour")
	_back()


func _focus(control: Control) -> void:
	_opening = true
	control.grab_focus()
	_opening = false


func _apply_theme() -> void:
	if _root != null and _default_theme != null and _friends_theme != null:
		_root.theme = _friends_theme if friends_mode else _default_theme
	if _friends_banner != null:
		_friends_banner.visible = friends_mode


func _apply_safe_margins() -> void:
	if _margins != null and is_inside_tree():
		MenuTheme.apply_safe_margins(_margins, get_viewport().get_visible_rect().size)


func _sub_card(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"SettingCardPanel"
	parent.add_child(panel)
	return panel


func _label(parent: Control, content: String, variation: StringName = &"BannerLabel") -> Label:
	var label := Label.new()
	label.text = content
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.theme_type_variation = variation
	parent.add_child(label)
	return label


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	return row


func _field(parent: Control, placeholder: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = MenuTheme.TOUCH_MIN_HEIGHT
	field.focus_entered.connect(_on_focus)
	parent.add_child(field)
	return field


func _button(parent: Control, content: String, action: Callable,
		variation: StringName = &"ActionButton") -> Button:
	var button := Button.new()
	button.text = content
	button.theme_type_variation = variation
	button.custom_minimum_size.y = MenuTheme.TOUCH_MIN_HEIGHT
	button.focus_entered.connect(_on_focus)
	button.pressed.connect(func() -> void:
		menu_sound.emit(&"menu_retour" if action == _back else &"menu_valider")
		action.call())
	parent.add_child(button)
	return button


func _on_focus() -> void:
	if visible and not _opening:
		menu_sound.emit(&"menu_deplacement")
