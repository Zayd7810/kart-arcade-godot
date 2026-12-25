class_name PlayerSlot
extends RefCounted
## One kart's seat in a race (docs §4.1, rule 4). There is no global "player":
## a race holds a list of slots, whatever mix of local humans, bots and (later)
## remote players.

enum Kind { LOCAL_HUMAN, BOT, REMOTE }

const MAX_LOCAL_PLAYERS: int = 4

var index: int
var kind: Kind
## 1 to 4 for local humans (split-screen view), 0 otherwise.
var local_player_number: int
var display_name: String
var input_source: InputSource
## The items its boxes give (docs §5.3), part of the race like its place on
## the grid: a replay keeps it. Null: every item of the rules.
var deck: ItemDeck
## Its character, which holds its ulti (docs §5.3), part of the race like
## its deck: a replay keeps it. Null: no ulti.
var character: CharacterDef
## Its kart settings (equilibre, vitesse, acceleration, maniabilite), part of
## the race like deck and character: a replay keeps it. Null: Kart.DEFAULT_STATS.
var kart_stats: KartStats
## Fixed team ID in Duo mode (-1 when unassigned or outside Duo).
var team: int = -1


func _init(p_index: int, p_kind: Kind, p_input_source: InputSource,
		p_local_player_number: int = 0, p_display_name: String = "") -> void:
	assert(p_kind != Kind.LOCAL_HUMAN
			or (p_local_player_number >= 1 and p_local_player_number <= MAX_LOCAL_PLAYERS),
			"A local human needs a player number between 1 and 4")
	index = p_index
	kind = p_kind
	input_source = p_input_source
	local_player_number = p_local_player_number if p_kind == Kind.LOCAL_HUMAN else 0
	display_name = p_display_name if p_display_name != "" else "Kart %d" % (p_index + 1)


static func local_human(p_index: int, player_number: int, source: InputSource) -> PlayerSlot:
	return PlayerSlot.new(p_index, Kind.LOCAL_HUMAN, source, player_number,
			"Joueur %d" % player_number)


static func bot(p_index: int, skill: BotSkill = null, p_display_name: String = "") -> PlayerSlot:
	return PlayerSlot.new(p_index, Kind.BOT, BotInputSource.new(skill), 0,
			p_display_name if p_display_name != "" else "Bot %d" % (p_index + 1))


func is_local_human() -> bool:
	return kind == Kind.LOCAL_HUMAN
