class_name ItemRules
extends Resource
## How items are handed out in a race (docs §4.2, §5.3): one preset of the
## rules ("Entre amis", "Compétition"), each a file of items/regles/. Boxes
## stand in rows across the road (TrackDef); a kart that drives through one,
## with no item in hand, gets one, decided by three questions:
## - the family (attack, defence, boost): from the box's colour, or, for a
##   mystery box, drawn with weights that lean with the kart's place
##   (family_weights);
## - the item: drawn among the items of that family in the kart's deck
##   (ItemDeck; every item of the family for a kart without one), by their
##   weights;
## - the version: the strong one, with a chance that grows with the kart's
##   gap to the leader in seconds (strong_chance_at). The leader never gets
##   one.
## Help only ever changes how strong an item is, never its family. Strong
## versions with no counter but a shield come only with unparried_attacks. The
## draw takes roulette_time before the item can be used. A box comes back
## box_respawn_time after it was taken. Karts with an item in hand pass
## through boxes and leave them to the others.
##
## Three deck models (deck_model, docs §5.3 "Deux modèles de deck"):
## - CLASSIC (default): the current four-slot deck (attack, defence, boost,
##   free). The 2nd number picks the item by weight among those of the family.
##   The 3rd number decides the strong version.
## - MODEL_A ("le pari"): six slots (two per family), no free. The 2nd
##   number picks one of the two items. The 3rd number decides the strong
##   version for "growing" items (has_strong_form); stable items have one
##   form only. Pari = gamble on being ahead or behind.
## - MODEL_B ("devant, derrière"): six slots (one base, one strong per
##   family). The 3rd number decides base or strong slot: the leader always
##   gets the base slot. The 2nd number draws within that slot's list.
##   Each item has one form; strong versions become standalone items.
## Defaults are the "Entre amis" preset; each file stores only its
## differences. Times in seconds.

## The three deck models.
enum DeckModel { CLASSIC, MODEL_A, MODEL_B }

## Labels for the button in the difficulty menu.
const DECK_MODEL_NAMES: Array[String] = ["Classique", "Le pari", "Devant / derrière"]

@export var display_name: String = "Entre amis"
## What sets the preset apart, in a sentence, for the menu.
@export_multiline var description: String = "Plus tu es loin du premier, plus tu as de chances d'avoir la version forte de ton objet (jusqu'à une fois sur deux)."
## Standalone items and base versions. Variants come through ItemDef.strong_version.
@export var items: Array[ItemDef] = []
## Ready-made decks, the default one first: dealt to the bots at every
## race, and offered to players to start from.
@export var decks: Array[ItemDeck] = []
## Ready-made six-slot decks for models A and B.
@export var decks_a: Array[ItemDeck] = []
@export var decks_b: Array[ItemDeck] = []
@export_range(0.0, 3.0, 0.05) var roulette_time: float = 1.0
@export_range(0.1, 10.0, 0.1) var box_respawn_time: float = 1.0
## How the ulti gauges fill in a race of this preset (RaceAbilities); null:
## the defaults (abilities/jauge.tres).
@export var gauge: GaugeRules

@export_group("Families by place")
## Weights of attack, defence and boost (x, y, z) out of a mystery box for
## the leader, the kart in the middle of the standings, and the last one.
## Places in between mix the two nearest.
@export var leader_families := Vector3(15.0, 70.0, 15.0)
@export var middle_families := Vector3(50.0, 25.0, 25.0)
@export var last_families := Vector3(35.0, 10.0, 55.0)

@export_group("Strong versions")
## Chance of the strong version for a kart strong_full_gap seconds or more
## behind the leader; closer, in proportion to the gap.
@export_range(0.0, 1.0, 0.01) var strong_chance: float = 0.5
@export_range(0.5, 30.0, 0.5) var strong_full_gap: float = 6.0
## Strong versions with no counter but a shield (PowerDef.unparried, docs
## §5.3 "Attaques sans parade") are given; else the normal version comes
## instead.
@export var unparried_attacks: bool = true


## Weights of attack, defence and boost (x, y, z) for the kart in place
## `place` (from 1) of `count`: the leader's at the front, the middle's
## halfway down, the last one's at the back.
func family_weights(place: int, count: int) -> Vector3:
	var back := 0.0 if count <= 1 else clampf(float(place - 1) / (count - 1), 0.0, 1.0)
	if back <= 0.5:
		return leader_families.lerp(middle_families, back * 2.0)
	return middle_families.lerp(last_families, back * 2.0 - 1.0)


## The family `roll`, a number in [0, 1), falls on: each family gets a
## share as wide as its weight. Boost when no family has any weight.
static func pick_family(weights: Vector3, roll: float) -> ItemDef.Family:
	var left := roll * (maxf(weights.x, 0.0) + maxf(weights.y, 0.0) + maxf(weights.z, 0.0))
	var last := ItemDef.Family.BOOST
	for family: int in 3:
		var share := maxf(weights[family], 0.0)
		if share <= 0.0:
			continue
		last = family as ItemDef.Family
		left -= share
		if left < 0.0:
			return last
	return last


## Chance of the strong version for the kart in place `place`, `gap`
## seconds behind the leader.
func strong_chance_at(place: int, gap: float) -> float:
	if place <= 1:
		return 0.0
	return strong_chance * clampf(gap / strong_full_gap, 0.0, 1.0)


## Ready-made decks for `model` (CLASSIC, MODEL_A, MODEL_B).
func ready_decks(model: int) -> Array[ItemDeck]:
	match model:
		DeckModel.MODEL_A:
			return decks_a
		DeckModel.MODEL_B:
			return decks_b
	return decks


## Items available under these rules for `model`: Model B promotes strong
## versions to standalone items and skips items excluded from B (NONE).
func pool_for(model: int) -> Array[ItemDef]:
	if model != DeckModel.MODEL_B:
		return items
	var found: Array[ItemDef] = []
	for item: ItemDef in items:
		if item.slot_tier != ItemDef.SlotTier.NONE and (unparried_attacks or not item.unparried) and not found.has(item):
			found.append(item)
		var strong := item.strong_version as ItemDef
		if strong != null and strong.slot_tier != ItemDef.SlotTier.NONE \
				and (unparried_attacks or not strong.unparried) and not found.has(strong):
			found.append(strong)
	return found


## The items of `family`; every item when the rules have none of it, so
## that a box always gives something.
func items_of(family: ItemDef.Family) -> Array[ItemDef]:
	var found: Array[ItemDef] = []
	for item: ItemDef in items:
		if item.family == family:
			found.append(item)
	return found if not found.is_empty() else items


## Model B items of `family` allowed in the strong (or base) slot.
func items_b_of(family: ItemDef.Family, strong_slot: bool) -> Array[ItemDef]:
	var pool := pool_for(DeckModel.MODEL_B)
	var found: Array[ItemDef] = []
	for item: ItemDef in pool:
		if item.family == family and item.allows_in_slot_b(strong_slot):
			found.append(item)
	return found


## The items a box of `family` may give a kart holding `deck`: the deck's
## items of that family that these rules hand out; without a deck, or when
## the rules hand out none of them, items_of(family).
func offered(family: ItemDef.Family, deck: ItemDeck = null, model: int = DeckModel.CLASSIC) -> Array[ItemDef]:
	if model == DeckModel.MODEL_A:
		if deck != null and deck.has_six_slots():
			var found: Array[ItemDef] = []
			for item: ItemDef in deck.items6_of(family):
				if items.has(item):
					found.append(item)
			if not found.is_empty():
				return found
		return items_of(family)
	if model == DeckModel.MODEL_B:
		var pool := pool_for(DeckModel.MODEL_B)
		if deck != null and deck.has_six_slots():
			var found: Array[ItemDef] = []
			for item: ItemDef in deck.items6_of(family):
				if pool.has(item):
					found.append(item)
			if not found.is_empty():
				return found
		var family_pool: Array[ItemDef] = []
		for item: ItemDef in pool:
			if item.family == family:
				family_pool.append(item)
		return family_pool if not family_pool.is_empty() else pool
	if deck != null:
		var found: Array[ItemDef] = []
		for item: ItemDef in deck.items_of(family):
			if items.has(item):
				found.append(item)
		if not found.is_empty():
			return found
	return items_of(family)


## Every item a box may give a kart holding `deck`, whatever the family:
## the deck's items that these rules hand out; all of them without a deck.
func offered_all(deck: ItemDeck = null, model: int = DeckModel.CLASSIC) -> Array[ItemDef]:
	var pool := pool_for(model)
	if deck == null:
		return pool
	var source := deck.items6() if (model != DeckModel.CLASSIC and deck.has_six_slots()) else deck.items()
	var found: Array[ItemDef] = []
	for item: ItemDef in source:
		if pool.has(item):
			found.append(item)
	return found if not found.is_empty() else pool


## What a box of `family` gives the kart in place `place`, `gap` seconds
## behind the leader, holding `deck`: the item `item_roll` falls on among
## those offered, in its strong version when `strong_roll` is under the
## chance of one. Rolls are numbers in [0, 1) from the race's generator.
## Null when no item has any weight.
func draw(family: ItemDef.Family, item_roll: float, strong_roll: float, place: int, gap: float,
		deck: ItemDeck = null) -> ItemDef:
	var item := pick_among(offered(family, deck), item_roll)
	if item != null and gives_strong(item) and strong_roll < strong_chance_at(place, gap):
		return item.strong_version as ItemDef
	return item


## Model A draw: the 2nd number picks one of the two items of the family
## in the deck (by weight, 50/50 at equal weights); the 3rd number decides
## the strong version for growing items. Stable items (has_strong_form false)
## never get a strong version.
func draw_a(family: ItemDef.Family, item_roll: float, strong_roll: float, place: int, gap: float,
		deck: ItemDeck = null) -> ItemDef:
	var chosen := pick_among(offered(family, deck, DeckModel.MODEL_A), item_roll)
	if chosen != null and chosen.has_strong_form and gives_strong(chosen) and strong_roll < strong_chance_at(place, gap):
		return chosen.strong_version as ItemDef
	return chosen


## Model B draw: the 3rd number decides base or strong slot (leader always
## gets the base slot); the 2nd number picks within that slot's tier (with
## a 1-per-tier deck it selects that slot's single item; without a deck,
## among the tier's pool).
func draw_b(family: ItemDef.Family, item_roll: float, strong_roll: float, place: int, gap: float,
		deck: ItemDeck = null) -> ItemDef:
	var want_strong := strong_roll < strong_chance_at(place, gap)
	if deck != null and deck.has_six_slots():
		var allowed := pool_for(DeckModel.MODEL_B)
		var base_item := deck.item6(family * 2)
		var strong_item := deck.item6(family * 2 + 1)
		if want_strong and allowed.has(strong_item) and strong_item.allows_in_slot_b(true) and strong_item.weight > 0.0:
			return strong_item
		if allowed.has(base_item) and base_item.allows_in_slot_b(false) and base_item.weight > 0.0:
			return base_item
		return pick_among(items_b_of(family, false), item_roll)
	if want_strong:
		var strong := pick_among(items_b_of(family, true), item_roll)
		if strong != null:
			return strong
	return pick_among(items_b_of(family, false), item_roll)


## Whether `item` has a strong version these rules give.
func gives_strong(item: ItemDef) -> bool:
	return item.strong_version != null and (unparried_attacks or not item.strong_version.unparried)


## True for the strong version of one of the items.
func is_strong(item: ItemDef) -> bool:
	for normal: ItemDef in items:
		if normal.strong_version == item:
			return true
	return false


## The item `roll`, a number in [0, 1), falls on among every item: each
## gets a share of [0, 1) as wide as its weight. Null when no item has any
## weight.
func pick(roll: float) -> ItemDef:
	return pick_among(items, roll)


static func pick_among(candidates: Array[ItemDef], roll: float) -> ItemDef:
	var total := 0.0
	for item: ItemDef in candidates:
		total += maxf(item.weight, 0.0)
	if total <= 0.0:
		return null
	var left := roll * total
	var last: ItemDef = null
	for item: ItemDef in candidates:
		if item.weight <= 0.0:
			continue
		last = item
		left -= item.weight
		if left < 0.0:
			return item
	return last
