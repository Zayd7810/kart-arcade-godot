class_name ItemDeck
extends Resource
## A deck (docs §5.3): the items a kart's boxes give, chosen before the
## race. In the classic mode: one slot per family plus a free slot (four
## items). In deck models A and B: two slots per family (six items), no
## free slot: slot_1 and slot_2 of each family.
## A box first decides the family (by place or colour), then draws among
## the deck's items of that family. Normal versions only; the strong one
## still comes from the gap to the leader (classic and A) or from the
## slot tier (B). Every deck has a defence item.
## Ready-made decks are files of items/decks/, listed by the rules
## (ItemRules.decks): the bots get them, and players may start from them.

## Classic mode slots.
enum Slot { ATTACK, DEFENCE, BOOST, FREE }
## Model A and B: two items per family.
enum Slot6 { ATTACK_1, ATTACK_2, DEFENCE_1, DEFENCE_2, BOOST_1, BOOST_2 }

@export var display_name: String = ""
@export var attack: ItemDef
@export var defence: ItemDef
@export var boost: ItemDef
@export var free: ItemDef
## Optional decks may join the bot deal only when a local deck uses this item.
@export var bot_requires_item: ItemDef

## Model A and B: two items per family (six items total).
## When both are null, the classic slots are used.
@export_group("Models A and B")
@export var attack_1: ItemDef
@export var attack_2: ItemDef
@export var defence_1: ItemDef
@export var defence_2: ItemDef
@export var boost_1: ItemDef
@export var boost_2: ItemDef


## True when the six-slot fields are filled (model A or B deck).
func has_six_slots() -> bool:
	return attack_1 != null and attack_2 != null and defence_1 != null and defence_2 != null \
			and boost_1 != null and boost_2 != null


## Active items of the deck, whether it uses the four classic slots or six.
func active_items() -> Array[ItemDef]:
	return items6() if has_six_slots() else items()


## The item in `slot` (Slot, classic mode).
func item(slot: int) -> ItemDef:
	match slot:
		Slot.ATTACK:
			return attack
		Slot.DEFENCE:
			return defence
		Slot.BOOST:
			return boost
	return free


## The item in `slot6` (Slot6, model A or B).
func item6(slot6: int) -> ItemDef:
	match slot6:
		Slot6.ATTACK_1:
			return attack_1
		Slot6.ATTACK_2:
			return attack_2
		Slot6.DEFENCE_1:
			return defence_1
		Slot6.DEFENCE_2:
			return defence_2
		Slot6.BOOST_1:
			return boost_1
		Slot6.BOOST_2:
			return boost_2
	return null


## Every item of the deck, in slot order (none missing in a valid deck).
func items() -> Array[ItemDef]:
	var found: Array[ItemDef] = []
	for slot: int in Slot.size():
		if item(slot) != null:
			found.append(item(slot))
	return found


## Every item of the six-slot deck, in slot order.
func items6() -> Array[ItemDef]:
	var found: Array[ItemDef] = []
	for slot6: int in Slot6.size():
		if item6(slot6) != null:
			found.append(item6(slot6))
	return found


## The deck's items of `family`: its slot's, and the free one if of that
## family.
func items_of(family: ItemDef.Family) -> Array[ItemDef]:
	var found: Array[ItemDef] = []
	for candidate: ItemDef in [item(family), free]:
		if candidate != null and candidate.family == family and not found.has(candidate):
			found.append(candidate)
	return found


## The two items of `family` in the six-slot deck.
func items6_of(family: ItemDef.Family) -> Array[ItemDef]:
	var found: Array[ItemDef] = []
	var i1 := item6(family * 2)
	var i2 := item6(family * 2 + 1)
	if i1 != null:
		found.append(i1)
	if i2 != null and not found.has(i2):
		found.append(i2)
	return found


## The family whose boxes give two items (the free slot's); -1 for none.
func doubled_family() -> int:
	return free.family if free != null else -1


## Each family slot holds an item of its family, and the free slot an item
## found in no other slot.
func is_valid() -> bool:
	for family: int in 3:
		if item(family) == null or item(family).family != family:
			return false
	return free != null and not [attack, defence, boost].has(free)


## True when the six-slot deck is valid: two items per family, each in its
## family, no duplicate; in Model B, each slot also matches its tier.
func is_valid6(model: int = ItemRules.DeckModel.MODEL_A) -> bool:
	var seen: Array[ItemDef] = []
	for slot6: int in Slot6.size():
		var it := item6(slot6)
		if it == null:
			return false
		var family_index: int = slot6 / 2
		if it.family != family_index:
			return false
		if model == ItemRules.DeckModel.MODEL_B and not it.allows_in_slot_b(slot6 % 2 == 1):
			return false
		if seen.has(it):
			return false
		seen.append(it)
	return true


## The same draw as `other`: the same items, wherever they stand.
func matches(other: ItemDeck) -> bool:
	if other == null:
		return false
	var mine := items()
	var theirs := other.items()
	if mine.size() != theirs.size():
		return false
	for candidate: ItemDef in mine:
		if not theirs.has(candidate):
			return false
	return true


## Same draw comparison for six-slot decks.
func matches6(other: ItemDeck) -> bool:
	if other == null:
		return false
	var mine := items6()
	var theirs := other.items6()
	if mine.size() != theirs.size():
		return false
	for candidate: ItemDef in mine:
		if not theirs.has(candidate):
			return false
	return true


## What `slot` may hold, out of `pool` (normal items): the items of its
## family for a family slot, the items in no family slot for the free one.
func choices(slot: int, pool: Array[ItemDef]) -> Array[ItemDef]:
	var found: Array[ItemDef] = []
	for candidate: ItemDef in pool:
		if slot == Slot.FREE:
			if not [attack, defence, boost].has(candidate):
				found.append(candidate)
		elif candidate.family == slot:
			found.append(candidate)
	return found


## What `slot6` may hold, out of `pool` (items for model A or B): items
## of its family not already in the other slot of the same family, and
## allowed in this slot tier in Model B.
func choices6(slot6: int, pool: Array[ItemDef], model: int = ItemRules.DeckModel.MODEL_A) -> Array[ItemDef]:
	var found: Array[ItemDef] = []
	var family_index: int = slot6 / 2
	var other_slot: int = slot6 + 1 if slot6 % 2 == 0 else slot6 - 1
	var other := item6(other_slot)
	var strong_slot := slot6 % 2 == 1
	for candidate: ItemDef in pool:
		if candidate.family != family_index or candidate == other:
			continue
		if model == ItemRules.DeckModel.MODEL_B and not candidate.allows_in_slot_b(strong_slot):
			continue
		found.append(candidate)
	return found


## Puts `what` in `slot`. Put in its family's slot, the item that was in
## the free slot swaps places with the one it replaces, so that the deck
## stays valid.
func put(slot: int, what: ItemDef) -> void:
	if slot == Slot.FREE:
		free = what
		return
	if what == free:
		free = item(slot)
	match slot:
		Slot.ATTACK:
			attack = what
		Slot.DEFENCE:
			defence = what
		Slot.BOOST:
			boost = what


## Puts `what` in `slot6` (model A or B).
func put6(slot6: int, what: ItemDef) -> void:
	match slot6:
		Slot6.ATTACK_1:
			attack_1 = what
		Slot6.ATTACK_2:
			attack_2 = what
		Slot6.DEFENCE_1:
			defence_1 = what
		Slot6.DEFENCE_2:
			defence_2 = what
		Slot6.BOOST_1:
			boost_1 = what
		Slot6.BOOST_2:
			boost_2 = what


## The next of `slot`'s choices out of `pool`, `step` (1 or -1) away from
## what it holds.
func cycle(slot: int, pool: Array[ItemDef], step: int) -> void:
	var options := choices(slot, pool)
	if options.is_empty():
		return
	var at := options.find(item(slot))
	put(slot, options[posmod(at + step, options.size()) if at >= 0 else (0 if step > 0 else options.size() - 1)])


## Cycles `slot6` among its choices in `pool` (model A or B).
func cycle6(slot6: int, pool: Array[ItemDef], step: int, model: int = ItemRules.DeckModel.MODEL_A) -> void:
	var options := choices6(slot6, pool, model)
	if options.is_empty():
		return
	var at := options.find(item6(slot6))
	put6(slot6, options[posmod(at + step, options.size()) if at >= 0 else (0 if step > 0 else options.size() - 1)])


## The deck's items by the name of their file (items/objets/<name>.tres),
## in slot order, as saved.
func item_names() -> PackedStringArray:
	var names := PackedStringArray()
	for slot: int in Slot.size():
		names.append(item(slot).resource_path.get_file().get_basename() if item(slot) != null else "")
	return names


## The six-slot item names, in Slot6 order, as saved.
func item_names6() -> PackedStringArray:
	var names := PackedStringArray()
	for slot6: int in Slot6.size():
		names.append(item6(slot6).resource_path.get_file().get_basename() if item6(slot6) != null else "")
	return names


## The deck made of the items of `pool` named `names` (item_names()); null
## when one is not in `pool` or the deck is not valid.
static func from_names(names: PackedStringArray, pool: Array[ItemDef]) -> ItemDeck:
	if names.size() != Slot.size():
		return null
	var deck := ItemDeck.new()
	for slot: int in Slot.size():
		var found: ItemDef = null
		for candidate: ItemDef in pool:
			if candidate.resource_path.get_file().get_basename() == names[slot]:
				found = candidate
		if found == null:
			return null
		if slot == Slot.FREE:
			deck.free = found
		else:
			deck.put(slot, found)
	return deck if deck.is_valid() else null


## Builds a six-slot deck from names (item_names6()); null when invalid.
static func from_names6(names: PackedStringArray, pool: Array[ItemDef],
		model: int = ItemRules.DeckModel.MODEL_A) -> ItemDeck:
	if names.size() != Slot6.size():
		return null
	var deck := ItemDeck.new()
	for slot6: int in Slot6.size():
		var found: ItemDef = null
		for candidate: ItemDef in pool:
			if candidate.resource_path.get_file().get_basename() == names[slot6]:
				found = candidate
		if found == null:
			return null
		deck.put6(slot6, found)
	return deck if deck.is_valid6(model) else null


## `count` decks out of `decks`, dealt like shuffled cards: every deck once
## before any comes again. Drawn from a stream of its own, seeded with
## `deal_seed`, so that dealing leaves every other draw as it was.
static func deal(decks: Array[ItemDeck], count: int, deal_seed: int) -> Array[ItemDeck]:
	var dealt: Array[ItemDeck] = []
	if decks.is_empty():
		return dealt
	var rng := RandomNumberGenerator.new()
	rng.seed = deal_seed
	var pack: Array[ItemDeck] = []
	while dealt.size() < count:
		if pack.is_empty():
			pack = decks.duplicate()
			for i: int in range(pack.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var kept := pack[i]
				pack[i] = pack[j]
				pack[j] = kept
		dealt.append(pack.pop_back())
	return dealt
