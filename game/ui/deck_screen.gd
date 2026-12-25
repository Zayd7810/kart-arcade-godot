class_name DeckScreen
extends CanvasLayer
## Before a race, from the level menu: each local player's character, kart type
## and deck (docs §5.3), one panel per player, side by side, all edited at
## once. Each panel shows the character, kart type, a ready-made deck, then the
## four Classic slots or the six Model A or B slots, each changed with ◀ ▶;
## under them, what the boxes of each family will give, and a word on the
## choice under the cursor.
## Each gamepad drives its own player's panel only (JoinRoster.pads):
## up and down pick the row, left and right change it, A says "ready", B
## takes it back. The keyboard drives player 1 (arrows, Entrée). Mouse and
## touch press the arrows and the "Prêt" button. Once every player is
## ready, or on Start or Retour arrière, the screen closes. Its buttons
## never take the focus, so that A and the arrows only ever mean what is
## said above.

signal closed
## A menu sound to play (RaceAudio.play_menu): menu_deplacement,
## menu_valider or menu_retour. The screen makes no sound itself.
signal menu_sound(sound_name: StringName)

const ACCENT := Color(1.0, 0.75, 0.3)
const DIM := Color(0.7, 0.72, 0.78)
## Row 0 of a panel is the character, row 1 the kart type, row 2 the ready-made
## deck, then FIRST_SLOT_ROW + ItemDeck.Slot the slots.
const CHARACTER_ROW: int = 0
const KART_ROW: int = 1
const READY_MADE_ROW: int = 2
const FIRST_SLOT_ROW: int = 3
const ROWS: int = FIRST_SLOT_ROW + 4
## Rows on screen, in row order.
const ROW_NAMES: Array[String] = ["Personnage", "Kart", "Deck tout prêt", "Attaque", "Défense", "Turbo", "Libre"]
const ROW_NAMES_A: Array[String] = [
	"Personnage", "Kart", "Deck tout prêt",
	"Attaque 1", "Attaque 2", "Défense 1", "Défense 2", "Turbo 1", "Turbo 2",
]
const ROW_NAMES_B: Array[String] = [
	"Personnage", "Kart", "Deck tout prêt",
	"Attaque · de base", "Attaque · fort",
	"Défense · de base", "Défense · fort",
	"Turbo · de base", "Turbo · fort",
]
## A stick pushed further than this moves the cursor, once per push.
const STICK_THRESHOLD: float = 0.6

## Bigger buttons for thumbs.
var touch: bool = false
## Active deck model (ItemRules.DeckModel).
var deck_model: int = ItemRules.DeckModel.CLASSIC
## Normal items decks are made of, and the ready-made decks.
var pool: Array[ItemDef] = []
var ready_made: Array[ItemDeck] = []
## Each local player's deck, in player order, edited in place (a ready-made
## deck taken replaces it by a copy); their names and kart colours.
var decks: Array[ItemDeck] = []
## The characters to choose from, and each local player's, in player order
## (as many as decks).
var character_pool: Array[CharacterDef] = []
var characters: Array[CharacterDef] = []
## The kart types to choose from, and each local player's, in player order.
var kart_pool: Array[KartStats] = []
var kart_types: Array[KartStats] = []
var names: Array[String] = []
var colors: Array[Color] = []
## Gamepad device of each player (JoinRoster.pads). Player 1 alone with no
## gamepad joined listens to every gamepad.
var pads: Array[int] = [JoinRoster.NO_PAD]

## Per player: the row under the cursor, and whether they are ready.
var _cursors := PackedInt32Array()
var _ready_flags := PackedByteArray()
## Per gamepad device: the way its left stick is pushed (-1, 0, 1 on each axis).
var _sticks: Dictionary[int, Vector2i] = {}
var _row: HBoxContainer
var _panels: Array[DeckPanel] = []
var _banner: Label
var _hint: Label


class DeckPanel:
	var root: PanelContainer
	var title: Label
	## Per row: its frame (lit under the cursor) and what it holds.
	var frames: Array[PanelContainer] = []
	var values: Array[Label] = []
	var summary: Label
	var detail: Label
	var ready_button: Button


func _ready() -> void:
	layer = 12
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.35)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.08, 0.1, 0.92), 10.0))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	_banner = _text("", 15, ACCENT)
	column.add_child(_banner)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 10)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_row)
	_hint = _text("", 13, DIM)
	column.add_child(_hint)


## Shows a panel for each of `decks`, cursors on the character row,
## nobody ready.
func open() -> void:
	for old: DeckPanel in _panels:
		old.root.free()
	_panels.clear()
	var count := decks.size()
	_cursors.resize(count)
	_cursors.fill(CHARACTER_ROW)
	_ready_flags.resize(count)
	_ready_flags.fill(0)
	_sticks.clear()
	for player: int in count:
		_panels.append(_build_panel(player, count))
	_banner.text = _banner_text()
	_hint.visible = not touch
	_hint.text = "Manette : flèches · A prêt · B revenir · Start : fini      " \
			+ "Clavier (joueur 1) : flèches · Entrée prêt · Retour arrière : fini"
	visible = true
	refresh()


## Closes the screen for everyone, decks as they stand.
func confirm() -> void:
	if visible:
		visible = false
		menu_sound.emit(&"menu_valider")
		closed.emit()


func player_count() -> int:
	return decks.size()


func cursor(player: int) -> int:
	return _cursors[player]


func is_ready(player: int) -> bool:
	return _ready_flags[player] != 0


## Moves `player`'s cursor `step` rows down (up when negative), round.
func move(player: int, step: int) -> void:
	if not _can_edit(player):
		return
	_cursors[player] = posmod(_cursors[player] + step, _row_count())
	menu_sound.emit(&"menu_deplacement")
	refresh()


## Changes what the row under `player`'s cursor holds, `step` (1 or -1)
## along its choices.
func change(player: int, step: int) -> void:
	if not _can_edit(player):
		return
	var row := _cursors[player]
	if row == CHARACTER_ROW:
		if character_pool.is_empty():
			return
		var at := character_pool.find(characters[player])
		characters[player] = character_pool[posmod(at + step, character_pool.size()) if at >= 0 else 0]
	elif row == KART_ROW:
		if kart_pool.is_empty():
			return
		var at := kart_pool.find(kart_types[player])
		kart_types[player] = kart_pool[posmod(at + step, kart_pool.size()) if at >= 0 else 0]
	elif row == READY_MADE_ROW:
		if ready_made.is_empty():
			return
		var at := ready_made_index(player)
		var next := posmod(at + step, ready_made.size()) if at >= 0 else (0 if step > 0 else ready_made.size() - 1)
		decks[player] = ready_made[next].duplicate() as ItemDeck
	elif deck_model == ItemRules.DeckModel.CLASSIC:
		decks[player].cycle(row - FIRST_SLOT_ROW, pool, step)
	else:
		decks[player].cycle6(row - FIRST_SLOT_ROW, pool, step, deck_model)
	menu_sound.emit(&"menu_deplacement")
	refresh()


## `player` is ready, or no longer; once everyone is, the screen closes.
func set_ready(player: int, done: bool) -> void:
	if not visible or player < 0 or player >= _ready_flags.size():
		return
	_ready_flags[player] = 1 if done else 0
	if not done or _ready_flags.has(0):
		menu_sound.emit(&"menu_valider" if done else &"menu_retour")
	refresh()
	if not _ready_flags.has(0):
		confirm()


## Index in ready_made of the deck `player` holds; -1 for a deck of their own.
func ready_made_index(player: int) -> int:
	for i: int in ready_made.size():
		if deck_model == ItemRules.DeckModel.CLASSIC:
			if decks[player].matches(ready_made[i]):
				return i
		elif deck_model == ItemRules.DeckModel.MODEL_A:
			if decks[player].matches6(ready_made[i]):
				return i
		elif decks[player].items6() == ready_made[i].items6():
			return i
	return -1


func refresh() -> void:
	var row_margin := 3.0 if deck_model == ItemRules.DeckModel.CLASSIC else 1.5
	for player: int in _panels.size():
		var panel := _panels[player]
		var deck := decks[player]
		var character := characters[player] if player < characters.size() else null
		panel.values[CHARACTER_ROW].text = _row_text(CHARACTER_ROW,
				character.display_name if character != null else "-")
		panel.values[CHARACTER_ROW].add_theme_color_override("font_color",
				character.color.lightened(0.25) if character != null else DIM)
		var kart_type := kart_types[player] if player < kart_types.size() else null
		panel.values[KART_ROW].text = _row_text(KART_ROW,
				kart_type.display_name if kart_type != null else "-")
		var kart_color := DIM
		if kart_type != null:
			var trim := kart_type.visual_trim_color
			kart_color = Color.WHITE if (trim.r + trim.g + trim.b) < 0.6 else trim.lightened(0.35)
		panel.values[KART_ROW].add_theme_color_override("font_color", kart_color)
		var at := ready_made_index(player)
		panel.values[READY_MADE_ROW].text = _row_text(READY_MADE_ROW, ready_made[at].display_name if at >= 0 else "Deck perso")
		panel.values[READY_MADE_ROW].add_theme_color_override("font_color", Color.WHITE)
		for slot: int in _slot_count():
			var item := deck.item(slot) if deck_model == ItemRules.DeckModel.CLASSIC else deck.item6(slot)
			var value := panel.values[FIRST_SLOT_ROW + slot]
			value.text = _row_text(FIRST_SLOT_ROW + slot, item.display_name if item != null else "-")
			value.add_theme_color_override("font_color",
					ItemDef.FAMILY_COLORS[item.family].lightened(0.25) if item != null else DIM)
		for row: int in _row_count():
			var lit := row == _cursors[player] and not is_ready(player)
			panel.frames[row].add_theme_stylebox_override("panel",
					_style(Color(0.24, 0.26, 0.32, 0.95) if lit else Color(0.12, 0.13, 0.16, 0.9), row_margin))
		if panel.summary != null:
			panel.summary.text = summary(deck)
		panel.detail.text = _detail(player)
		panel.ready_button.text = "Prêt !" if is_ready(player) else "Prêt"
		panel.ready_button.modulate = ACCENT if is_ready(player) else Color.WHITE


func _slot_count() -> int:
	return 4 if deck_model == ItemRules.DeckModel.CLASSIC else 6


func _row_count() -> int:
	return FIRST_SLOT_ROW + _slot_count()


func _row_name(row: int) -> String:
	match deck_model:
		ItemRules.DeckModel.MODEL_A:
			return ROW_NAMES_A[row]
		ItemRules.DeckModel.MODEL_B:
			return ROW_NAMES_B[row]
	return ROW_NAMES[row]


func _banner_text() -> String:
	match deck_model:
		ItemRules.DeckModel.MODEL_A:
			return "Le pari · Chaque objet est stable ou grandit avec le retard."
		ItemRules.DeckModel.MODEL_B:
			return "Devant / derrière · L’objet fort peut sortir avec le retard."
	return "Personnage : ulti jauge pleine (R / Y). Kart : vitesse, accélération, poids et virage. Deck : famille puis objet dans cette famille."


## What row `row` shows: `value`, after the row's name on touch screens.
func _row_text(row: int, value: String) -> String:
	return "%s : %s" % [_row_name(row), value] if touch else value


## What the boxes of each family give with `deck`, a line per family.
static func summary(deck: ItemDeck) -> String:
	var lines := PackedStringArray()
	for family: int in 3:
		var given := PackedStringArray()
		for item: ItemDef in deck.items_of(family as ItemDef.Family):
			given.append(item.display_name)
		lines.append("%s : %s" % [ItemDef.FAMILY_NAMES[family], " ou ".join(given)])
	return "\n".join(lines)


func _detail(player: int) -> String:
	if is_ready(player):
		return "Prêt. B ou le bouton pour changer encore." if not touch else "Prêt."
	var row := _cursors[player]
	if row == CHARACTER_ROW:
		return character_detail(characters[player] if player < characters.size() else null)
	if row == KART_ROW:
		return kart_detail(kart_types[player] if player < kart_types.size() else null)
	if row == READY_MADE_ROW:
		return "Un deck tout fait, pour commencer : les bots jouent avec ceux-là."
	var slot := row - FIRST_SLOT_ROW
	var item := decks[player].item(slot) if deck_model == ItemRules.DeckModel.CLASSIC else decks[player].item6(slot)
	if item == null:
		return ""
	var text := item.description
	if deck_model == ItemRules.DeckModel.CLASSIC:
		if item.strong_version != null:
			text += "\nVersion forte : " + item.strong_version.display_name
			if item.strong_version.unparried:
				text += " (sans parade : « Entre amis » seulement)"
		if slot == ItemDeck.Slot.FREE:
			text = "Le libre ajoute un 2ᵉ objet à sa famille : ses boîtes donnent l'un ou l'autre.\n" + text
		return text
	if deck_model == ItemRules.DeckModel.MODEL_A:
		if item.has_strong_form and item.strong_version != null:
			text += "\nQui grandit — version forte : " + item.strong_version.display_name
			if item.strong_version.unparried:
				text += " (sans parade : « Entre amis » seulement)"
		else:
			text += "\nStable : une seule forme, même en retard."
		return text
	if slot % 2 == 0:
		text += "\nEmplacement de base (servi en tête et devant)."
	else:
		text += "\nEmplacement fort (servi avec le retard)."
		if item.unparried:
			text += " (sans parade : « Entre amis » seulement)"
	return text


## What the character row says of `character`: its ulti.
static func character_detail(character: CharacterDef) -> String:
	if character == null or character.ulti == null:
		return ""
	return "Ulti : %s. %s" % [character.ulti.display_name, character.ulti.description]


## What the kart row says of `kart_type`: top speed and trade-offs.
static func kart_detail(kart_type: KartStats) -> String:
	if kart_type == null:
		return ""
	var top_kmh := roundi(kart_type.max_speed * 3.6)
	if kart_type.description != "":
		return "%d km/h max · %s" % [top_kmh, kart_type.description]
	return "%d km/h max" % top_kmh


func _can_edit(player: int) -> bool:
	return visible and player >= 0 and player < decks.size() and not is_ready(player)


## Player (from 0) whose panel gamepad `device` drives; -1 for none.
func player_of_pad(device: int) -> int:
	var player := pads.find(device)
	if player >= 0 and player < decks.size():
		return player
	if decks.size() == 1 and (pads.is_empty() or pads.size() == 1):
		return 0
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key != null:
		if key.pressed and _on_key(key.physical_keycode):
			get_viewport().set_input_as_handled()
		return
	var button := event as InputEventJoypadButton
	if button != null:
		if button.pressed:
			_on_pad_button(player_of_pad(button.device), button.button_index)
		get_viewport().set_input_as_handled()
		return
	var motion := event as InputEventJoypadMotion
	if motion != null and (motion.axis == JOY_AXIS_LEFT_X or motion.axis == JOY_AXIS_LEFT_Y):
		_on_stick(motion.device, motion.axis, motion.axis_value)
		get_viewport().set_input_as_handled()


## True when the key meant something here.
func _on_key(keycode: Key) -> bool:
	match keycode:
		KEY_UP:
			move(0, -1)
		KEY_DOWN:
			move(0, 1)
		KEY_LEFT:
			change(0, -1)
		KEY_RIGHT:
			change(0, 1)
		KEY_ENTER, KEY_KP_ENTER:
			set_ready(0, true)
		KEY_ESCAPE, KEY_BACKSPACE:
			confirm()
		_:
			return false
	return true


func _on_pad_button(player: int, index: JoyButton) -> void:
	if index == JOY_BUTTON_START:
		confirm()
		return
	if player < 0:
		return
	match index:
		JOY_BUTTON_DPAD_UP:
			move(player, -1)
		JOY_BUTTON_DPAD_DOWN:
			move(player, 1)
		JOY_BUTTON_DPAD_LEFT:
			change(player, -1)
		JOY_BUTTON_DPAD_RIGHT:
			change(player, 1)
		JOY_BUTTON_A:
			set_ready(player, true)
		JOY_BUTTON_B:
			set_ready(player, false)


## A stick acts like the arrows, once each time it is pushed past
## STICK_THRESHOLD.
func _on_stick(device: int, axis: JoyAxis, value: float) -> void:
	var pushed: Vector2i = _sticks.get(device, Vector2i.ZERO)
	var way := 0
	if value > STICK_THRESHOLD:
		way = 1
	elif value < -STICK_THRESHOLD:
		way = -1
	elif absf(value) > STICK_THRESHOLD * 0.5:
		# Between the two: as it was, so that a stick resting near the
		# threshold does not flicker.
		way = pushed.x if axis == JOY_AXIS_LEFT_X else pushed.y
	var before := pushed.x if axis == JOY_AXIS_LEFT_X else pushed.y
	if axis == JOY_AXIS_LEFT_X:
		pushed.x = way
	else:
		pushed.y = way
	_sticks[device] = pushed
	if way == 0 or way == before:
		return
	var player := player_of_pad(device)
	if axis == JOY_AXIS_LEFT_X:
		change(player, way)
	else:
		move(player, way)


func _build_panel(player: int, count: int) -> DeckPanel:
	var panel := DeckPanel.new()
	var inline_arrows := deck_model != ItemRules.DeckModel.CLASSIC and not touch
	var size := 22 if touch else (16 if inline_arrows else 17)
	panel.root = PanelContainer.new()
	var color := colors[player] if player < colors.size() else Color(0.4, 0.4, 0.45)
	panel.root.add_theme_stylebox_override("panel", _style(Color(color.darkened(0.6), 0.95), 6.0 if inline_arrows or touch else 8.0))
	panel.root.custom_minimum_size.x = 520.0 if count == 1 else (400.0 if count == 2 else 290.0)
	_row.add_child(panel.root)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2 if inline_arrows else 3)
	panel.root.add_child(lines)
	panel.title = _text(names[player] if player < names.size() else "Joueur %d" % (player + 1),
			19 if inline_arrows else 21, Color.WHITE)
	lines.add_child(panel.title)
	for row: int in _row_count():
		var frame := PanelContainer.new()
		lines.add_child(frame)
		var inside := VBoxContainer.new()
		inside.add_theme_constant_override("separation", 0)
		frame.add_child(inside)
		if not touch and not inline_arrows:
			# On touch screens the name goes before what the row holds, to save room.
			inside.add_child(_text(_row_name(row), 12, DIM))
		var line := HBoxContainer.new()
		inside.add_child(line)
		line.add_child(_arrow("◀", player, row, -1))
		var value_box: Container = line
		if inline_arrows:
			var captions := VBoxContainer.new()
			captions.add_theme_constant_override("separation", 0)
			captions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(captions)
			captions.add_child(_text(_row_name(row), 11, DIM))
			value_box = captions
		var value := _text("", size, Color.WHITE)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		value_box.add_child(value)
		line.add_child(_arrow("▶", player, row, 1))
		panel.frames.append(frame)
		panel.values.append(value)
	if deck_model == ItemRules.DeckModel.CLASSIC:
		panel.summary = _text("", 13, Color(0.85, 0.87, 0.9))
		lines.add_child(panel.summary)
	panel.detail = _text("", 12 if inline_arrows else 13, DIM)
	panel.detail.custom_minimum_size.y = 44.0 if inline_arrows else 48.0
	lines.add_child(panel.detail)
	panel.ready_button = Button.new()
	panel.ready_button.focus_mode = Control.FOCUS_NONE
	panel.ready_button.custom_minimum_size = Vector2(160.0, 56.0 if touch else 34.0)
	panel.ready_button.add_theme_font_size_override("font_size", 22 if touch else 18)
	panel.ready_button.pressed.connect(func() -> void: set_ready(player, not is_ready(player)))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_child(panel.ready_button)
	lines.add_child(buttons)
	return panel


## A ◀ or ▶ button: brings `player`'s cursor to `row`, then changes it.
func _arrow(text: String, player: int, row: int, step: int) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	var touch_height := 42.0 if _slot_count() > 4 else 52.0
	var width := 36.0 if _slot_count() > 4 else 40.0
	button.custom_minimum_size = Vector2(64.0, touch_height) if touch else Vector2(width, 28.0)
	button.add_theme_font_size_override("font_size", 22 if touch else 18)
	button.pressed.connect(func() -> void:
		if _can_edit(player):
			_cursors[player] = row
			change(player, step))
	return button


func _style(color: Color, margin: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_content_margin_all(margin)
	style.set_corner_radius_all(8)
	return style


func _text(content: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
