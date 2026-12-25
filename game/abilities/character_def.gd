class_name CharacterDef
extends Resource
## A character (docs §5.3, "Ulti"): chosen apart from the kart, which holds
## the driving, it holds the ulti (and later its looks). Every pairing of
## kart and character is allowed. A new character is a new file of
## abilities/personnages/, its ulti a file of abilities/ultis/.

@export var display_name: String = ""
## On screen: the gauge, the menus.
@export var color: Color = Color.WHITE
## Set off with the ulti button once the gauge is full (RaceAbilities).
@export var ulti: PowerDef
## Charge needed for one full gauge, as a share of the standard cost.
@export_range(0.1, 1.0, 0.05) var gauge_cost: float = 1.0
## Its pilot and matching kart (PilotLooks: &"tonneau", &"meche"); empty for
## the plain grey-block kart. Cosmetic only: the race never reads it.
@export var look: StringName = &""


## `count` characters of `characters`, dealt from `deal_seed` like the bots'
## decks (ItemDeck.deal): shuffled, then handed out in turn, a new shuffle
## each time the pack runs out, so that the bots spread over every
## character.
static func deal(characters: Array[CharacterDef], count: int, deal_seed: int) -> Array[CharacterDef]:
	var dealt: Array[CharacterDef] = []
	if characters.is_empty():
		return dealt
	var rng := RandomNumberGenerator.new()
	rng.seed = deal_seed
	var pack: Array[CharacterDef] = []
	while dealt.size() < count:
		if pack.is_empty():
			pack = characters.duplicate()
			for i: int in range(pack.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var kept := pack[i]
				pack[i] = pack[j]
				pack[j] = kept
		dealt.append(pack.pop_back())
	return dealt
