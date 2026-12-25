class_name ItemDef
extends PowerDef
## One item as data (docs §4.2, §5.3): a power (PowerDef: name, colour, what
## it does, the bricks it is made of, uses, strong version, when the bots
## use it) that comes out of the boxes along the track. A new item is a new
## .tres file, no code, as long as it is made of bricks that exist: a boost
## (BoostEffect), a hazard put on the track (HazardEffect: projectile, trap,
## bomb, back ball...) and driving levers for a while (LeverEffect: the
## all-terrain of the all-terrain turbo...).
## Every item belongs to a family (attack, defence, boost): a box first
## decides the family, then the item within it (ItemRules). Its strong
## version, given instead of it to karts behind the leader, is an item too.
##
## Deck model A ("le pari"): items are either stable (one form, no strong
## version in model A) or growing (weaker base, a strong version with the
## gap). The default is stable (has_strong_form false).
## Deck model B ("devant, derrière"): each item may sit in the base slot,
## the strong slot, or both (slot_tier). Items with no version change; the
## current strong versions become standalone items on the strong list.

enum Family { ATTACK, DEFENCE, BOOST }
## Which slot an item is allowed in, for deck model B (NONE excludes reduced
## base versions whose full form stands in the strong list instead).
enum SlotTier { EITHER, BASE_ONLY, STRONG_ONLY, NONE }

## Families on screen and on the boxes of their colour, in Family order.
const FAMILY_NAMES: Array[String] = ["Attaque", "Défense", "Turbo"]
const FAMILY_COLORS: Array[Color] = [Color(0.95, 0.25, 0.45), Color(0.7, 0.95, 0.2), Color(1.0, 0.6, 0.15)]

@export var family: Family = Family.BOOST
## Its launch bricks accept rear aim at the press (immediate, single fire).
@export var can_aim_back: bool = false
## Chance to come out of a box of its family, against the weights of the
## other items of that family.
@export_range(0.0, 10.0, 0.05) var weight: float = 1.0

@export_group("Deck models")
## Model A: true when this item has a strong form that grows with the gap
## (a "growing" item). False (default) means stable (one form only in A).
@export var has_strong_form: bool = false
## Model B: which slot this item is allowed in (base, strong, either, or none).
@export var slot_tier: SlotTier = SlotTier.EITHER


## True when this item may sit in Model B's `strong_slot` (else base slot).
func allows_in_slot_b(strong_slot: bool) -> bool:
	if slot_tier == SlotTier.NONE:
		return false
	if strong_slot:
		return slot_tier == SlotTier.EITHER or slot_tier == SlotTier.STRONG_ONLY
	return slot_tier == SlotTier.EITHER or slot_tier == SlotTier.BASE_ONLY
