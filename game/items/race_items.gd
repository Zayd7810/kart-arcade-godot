class_name RaceItems
extends RefCounted
## The items of a race (docs §5.3), kept by the referee (RaceManager): the
## boxes along the track and the item each kart holds. Karts ask through
## KartInput.use_item; this decides, and sets the item off on the socket
## common to items and ultis (RacePowers: what the items do, the hazards
## they put on the track, the hits). What a box gives is drawn from the
## race's seeded generator (ItemRules); all the rest follows from where the
## karts are, so a race with items stays determined by its seed and the
## inputs.
## The family of what a box gives comes from the kart's place (mystery
## boxes) or from the box's colour (TrackDef.item_row_families), as
## family_choice says; the item within that family from the kart's deck
## (PlayerSlot.deck); its version from the kart's gap to the leader. Who
## drives the kart, a player or a bot, plays no part.
## Karts that have finished neither take boxes nor use items.

## Box `box` (index in box_positions) was taken by kart `slot_index`, which
## now draws an item (the roulette). What it will get is already decided.
signal box_taken(slot_index: int, box: int)
signal clone_box_taken(box: int)
## The roulette of kart `slot_index` is over: `item` can be used.
signal item_ready(slot_index: int, item: ItemDef)
signal item_used(slot_index: int, item: ItemDef)
signal hand_changed(slot_index: int)
signal item_stolen(victim: int, thief: int, item: ItemDef)
signal steal_failed(thief: int, reason: StealFailure)

enum StealFailure { OUT_OF_REACH, NO_AVAILABLE_ITEM, PROTECTED, DECOY }

## Boxes float this high above the road and reach this far from their centre.
const BOX_HEIGHT: float = 0.9
const BOX_RADIUS: float = 0.9
const BOX_CELL_SIZE: float = 24.0
const BOX_CELL_REACH: float = 4.0
## Keep the roundoff allowance in the box index larger than the rounding
## of the Vector2 operations in the capsule test.
const BOX_CELL_MAX_COORD: float = 100000.0

## Where the family of what a box gives comes from.
enum FamilyChoice { BY_PLACE, BY_COLOUR }

## Null: no items in this race.
var rules: ItemRules
var family_choice := FamilyChoice.BY_PLACE:
	get:
		return family_choice if deck_model == ItemRules.DeckModel.CLASSIC else FamilyChoice.BY_PLACE
## Which deck model is active (ItemRules.DeckModel).
var deck_model: int = ItemRules.DeckModel.CLASSIC
var box_positions := PackedVector3Array():
	set(value):
		box_positions = value
		_index_boxes()
## Per box: its colour on the track (ItemDef.Family), -1 for none.
var box_colours := PackedInt32Array()
## Per box: tick it is back after being taken (there from that tick on).
var box_back_ticks := PackedInt32Array()
## Per kart: the item in hand (null: none), its uses left, and the tick its
## roulette ends, from which it can be used.
var held: Array[ItemDef] = []
var uses_left := PackedInt32Array()
var ready_ticks := PackedInt32Array()

## Set by the network session. The authority alone changes the world and hands.
var authoritative: bool = true
var request_use: Callable
var run_requested_uses: Callable

var _race: RaceManager
var _box_cells: Dictionary[Vector2i, PackedInt32Array] = {}
var _box_candidates := PackedByteArray()
var _box_index_ready: bool
## The item button of every kart: a use needs a press.
var _button := PowerButton.new()


## Readies the items of a race on `race`'s track: every box there, no item
## in hand. Inert when `rules` is null.
func begin(race: RaceManager) -> void:
	_race = race
	var count := race.karts.size()
	held.resize(count)
	held.fill(null)
	uses_left.resize(count)
	uses_left.fill(0)
	ready_ticks.resize(count)
	ready_ticks.fill(0)
	_button.reset(count)
	box_positions = race.track.item_box_positions(BOX_HEIGHT) if rules != null else PackedVector3Array()
	box_colours = race.track.item_box_families() if rules != null else PackedInt32Array()
	box_back_ticks.resize(box_positions.size())
	box_back_ticks.fill(0)


## No more items (free driving).
func clear() -> void:
	_race = null
	held.clear()
	box_positions = PackedVector3Array()
	box_colours = PackedInt32Array()
	box_back_ticks.resize(0)


func is_active() -> bool:
	return _race != null and rules != null


func is_box_there(box: int) -> bool:
	return box_back_ticks[box] <= _race.tick


## The family box `box` gives (ItemDef.Family), whoever takes it; -1 for a
## mystery box, whose family depends on the kart's place.
func box_family(box: int) -> int:
	return box_colours[box] if family_choice == FamilyChoice.BY_COLOUR else -1


## Items the roulette of kart `index` rolls through on screen, out of its
## deck: both versions of the items of its box's family when the box had a
## colour, every normal item for a mystery box.
func roulette_items(index: int) -> Array[ItemDef]:
	var deck := _deck(index)
	if family_choice == FamilyChoice.BY_PLACE or index >= held.size() or held[index] == null:
		return rules.offered_all(deck, deck_model)
	var found: Array[ItemDef] = []
	for item: ItemDef in rules.offered(held[index].family, deck, deck_model):
		found.append(item)
		var show_strong := (deck_model == ItemRules.DeckModel.CLASSIC or
				(deck_model == ItemRules.DeckModel.MODEL_A and item.has_strong_form))
		if show_strong and rules.gives_strong(item):
			found.append(item.strong_version as ItemDef)
	return found


## The item kart `index` can use now: null while it has none, or while its
## roulette runs.
func usable_item(index: int) -> ItemDef:
	if not is_active() or index >= held.size() or _race.tick < ready_ticks[index]:
		return null
	return held[index]


func is_drawing(index: int) -> bool:
	return is_active() and index < held.size() and held[index] != null and _race.tick < ready_ticks[index]


## Only a settled, unused item can change hands. A new box may give the
## same card as a power still running: that new item is independent.
func stealable_item(index: int) -> ItemDef:
	var item := usable_item(index)
	return item if item != null and uses_left[index] == item.uses else null


## Called by the steal brick after the victim's defences have answered.
func transfer_stolen_item(victim: int, thief: int) -> void:
	if not authoritative:
		return
	var item := stealable_item(victim)
	if item == null or held[thief] != null:
		return
	discard(victim)
	held[thief] = item
	uses_left[thief] = item.uses
	ready_ticks[thief] = _race.tick
	if hand_changed.has_connections():
		hand_changed.emit(thief)
	item_stolen.emit(victim, thief, item)


## Kart `index` lets go of its item (it finished).
func discard(index: int) -> void:
	if authoritative and index < held.size():
		var changed := held[index] != null
		held[index] = null
		uses_left[index] = 0
		if changed and hand_changed.has_connections():
			hand_changed.emit(index)


## Sets off the items whose button went down this tick, on the socket
## (RacePowers.fire), for karts that may (RacePowers.can_fire). The referee
## calls it before the karts move, so that a boost acts at once.
func use(inputs: Array[KartInput]) -> void:
	if run_requested_uses.is_valid():
		run_requested_uses.call()
	for i: int in held.size():
		if _race.is_driven_elsewhere(i) or not _button.pressed(i, inputs[i].use_item):
			continue
		if authoritative:
			use_item(i, inputs[i].aim_item_back)
		elif request_use.is_valid():
			request_use.call(i, _race.tick, inputs[i].aim_item_back)


## The same authority-side path for local buttons and accepted remote presses.
func use_item(index: int, aim_back: bool) -> void:
	if not authoritative:
		return
	if _race != null and _race.powers.is_isolated(index):
		_race.powers.fire_duel_shot(index)
		return
	var item := usable_item(index)
	if item == null:
		return
	var powers := _race.powers
	aim_back = item.can_aim_back and aim_back
	if not powers.can_fire(index, item, aim_back):
		return
	uses_left[index] -= 1
	if uses_left[index] <= 0:
		held[index] = null
	if hand_changed.has_connections():
		hand_changed.emit(index)
	powers.fire(index, item, aim_back)
	item_used.emit(index, item)


## Once every kart has moved (and the socket has run): karts take boxes,
## roulettes end.
func update() -> void:
	if not authoritative:
		return
	var tick := _race.tick
	_take_boxes(tick)
	for i: int in held.size():
		if held[i] != null and ready_ticks[i] == tick:
			item_ready.emit(i, held[i])


# --- Boxes ---------------------------------------------------------------------

## A box touched by a kart with free hands goes for a while, and the first
## such kart in slot order draws an item. Karts with an item in hand (or
## drawing one) pass through boxes and leave them to the others.
func _take_boxes(tick: int) -> void:
	var indexed := _mark_nearby_boxes()
	for box: int in box_positions.size():
		if (indexed and _box_candidates[box] == 0) or box_back_ticks[box] > tick:
			continue
		var position := box_positions[box]
		var taken := false
		for i: int in _race.karts.size():
			if held[i] != null or _has_finished(i) or _race.powers.is_invisible(i) \
					or not _race.powers.touches(_race.karts[i], position, position, BOX_RADIUS):
				continue
			box_back_ticks[box] = tick + Simulation.ticks(rules.box_respawn_time)
			var item := _draw(i, box)
			held[i] = item
			uses_left[i] = item.uses if item != null else 0
			ready_ticks[i] = tick + Simulation.ticks(rules.roulette_time)
			box_taken.emit(i, box)
			# A listener can act synchronously. Use live checks for all the
			# following boxes if it changed any position or eligibility.
			indexed = false
			taken = true
			break
		if taken or _race.powers.clones.is_empty():
			continue
		for clone: RacePowers.Clone in _race.powers.clones:
			if clone.held_item != null or _has_finished(clone.owner) \
					or not _race.powers.copy_touches(clone, position, position, BOX_RADIUS):
				continue
			box_back_ticks[box] = tick + Simulation.ticks(rules.box_respawn_time)
			var item := _draw(clone.owner, box)
			clone.take_item(item, tick, rules.roulette_time)
			clone_box_taken.emit(box)
			break


## A cell includes any box that could touch a normal chassis in that cell.
## Exact contacts and the box-first, slot-second order remain in _take_boxes.
func _index_boxes() -> void:
	_box_cells.clear()
	_box_index_ready = false
	for box: int in box_positions.size():
		var p := box_positions[box]
		if not p.is_finite() or maxf(absf(p.x), absf(p.z)) > BOX_CELL_MAX_COORD:
			return
		var low_x := floori((p.x - BOX_CELL_REACH) / BOX_CELL_SIZE)
		var high_x := floori((p.x + BOX_CELL_REACH) / BOX_CELL_SIZE)
		var low_z := floori((p.z - BOX_CELL_REACH) / BOX_CELL_SIZE)
		var high_z := floori((p.z + BOX_CELL_REACH) / BOX_CELL_SIZE)
		for x: int in range(low_x, high_x + 1):
			for z: int in range(low_z, high_z + 1):
				var cell := Vector2i(x, z)
				var boxes: PackedInt32Array = _box_cells.get(cell, PackedInt32Array())
				boxes.append(box)
				_box_cells[cell] = boxes
	_box_index_ready = true


func _mark_nearby_boxes() -> bool:
	if not _box_index_ready or box_positions.is_empty():
		return false
	_box_candidates.resize(box_positions.size())
	_box_candidates.fill(0)
	for i: int in held.size():
		if held[i] != null or _has_finished(i):
			continue
		var kart := _race.karts[i]
		if not _mark_box_cell(kart.state.transform.origin, kart.stats.chassis_size):
			return false
	for clone: RacePowers.Clone in _race.powers.clones:
		if clone.held_item != null or _has_finished(clone.owner):
			continue
		if not _mark_box_cell(clone.frame.origin, clone.size):
			return false
	return true


func _mark_box_cell(position: Vector3, size: Vector3) -> bool:
	# The capsule extends at most max(width, length) / 2 from its centre.
	# Keep half a metre in reserve for vector rounding at the indexed scale.
	if not position.is_finite() or not size.is_finite() or size.x < 0.0 \
			or maxf(size.x, size.z) * 0.5 + BOX_RADIUS > BOX_CELL_REACH - 0.5 \
			or maxf(absf(position.x), absf(position.z)) > BOX_CELL_MAX_COORD:
		return false
	var cell := Vector2i(floori(position.x / BOX_CELL_SIZE), floori(position.z / BOX_CELL_SIZE))
	var boxes: PackedInt32Array = _box_cells.get(cell, PackedInt32Array())
	for box: int in boxes:
		_box_candidates[box] = 1
	return true


## What box `box` gives kart `index`. Three numbers come from the race's
## generator, always three and in this order (family, item, version),
## whether the box and the rules use them or not.
func _draw(index: int, box: int) -> ItemDef:
	var family_roll := _race.roll_unit()
	var item_roll := _race.roll_unit()
	var strong_roll := _race.roll_unit()
	var place := 1
	var count := 1
	var gap := 0.0
	var progress := _race.progress
	if progress != null:
		place = progress.places[index]
		count = progress.alive_count()
		gap = progress.gap_to_leader(index)
	var family := box_family(box)
	if family < 0:
		family = ItemRules.pick_family(rules.family_weights(place, count), family_roll)
	var deck := _deck(index)
	match deck_model:
		ItemRules.DeckModel.MODEL_A:
			return rules.draw_a(family as ItemDef.Family, item_roll, strong_roll, place, gap, deck)
		ItemRules.DeckModel.MODEL_B:
			return rules.draw_b(family as ItemDef.Family, item_roll, strong_roll, place, gap, deck)
	return rules.draw(family as ItemDef.Family, item_roll, strong_roll, place, gap, deck)


## The deck of kart `index`; null for none (every item of the rules).
func _deck(index: int) -> ItemDeck:
	return _race.slots[index].deck if _race != null and index < _race.slots.size() else null


func _has_finished(index: int) -> bool:
	return _race.is_out(index)

