class_name CupState
extends RefCounted
## Pure Grand Prix cup state (no UI dependency): active cup, race index,
## deterministic per-race seeds, entrant identities fixed across the cup,
## points table, tie-breaking, and reversed starting grids.

## Points awarded by 0-based race finishing place (up to 12 karts).
## Fewer than 12 karts use the leading slice of this table.
const POINTS_BY_PLACE: Array[int] = [15, 12, 10, 8, 7, 6, 5, 4, 3, 2, 1, 0]
## From race 2 onward, grid starts in reverse overall standings (overall leader
## starts last). Set to false for normal standings order (overall leader first).
const REVERSE_GRID: bool = true


class Entrant extends RefCounted:
	var id: int = 0
	var kind: PlayerSlot.Kind = PlayerSlot.Kind.BOT
	var local_player_number: int = 0
	var display_name: String = ""
	var color: Color = Color.WHITE
	var character: CharacterDef
	var kart_stats: KartStats
	var deck: ItemDeck
	var bot_skill: BotSkill
	var points: int = 0
	var last_race_points: int = 0
	## 1-based finishing place in the most recently recorded race (0 before race 1).
	var last_race_place: int = 0
	var team_id: int = -1
	var race_points: Array[int] = []


var cup: CupDef
var cup_seed: int = 1
## 0-based index of the current race within `cup.tracks`.
var race_index: int = 0
## Number of races whose points have been recorded.
var completed_races: int = 0
var duo_enabled: bool = false
var teams: Teams = null
var entrants: Array[Entrant] = []
var _last_grid_order: Array[int] = []


## Points for a 0-based race finishing place (`0` for 1st, `1` for 2nd...).
static func points_for_place(place_index: int) -> int:
	if place_index < 0 or place_index >= POINTS_BY_PLACE.size():
		return 0
	return POINTS_BY_PLACE[place_index]


## Fixed positive race seed derived solely from `p_cup_seed` and `p_race_index`.
static func race_seed_for(p_cup_seed: int, p_race_index: int) -> int:
	var hashed: int = hash([p_cup_seed, p_race_index, &"grand_prix"])
	var positive: int = hashed & 0x7FFFFFFF
	return positive if positive > 0 else p_race_index + 1


## Initialises a fresh cup from its definition, cup seed and starting slots
## (in race-1 grid order: bots first, local humans behind).
func setup(p_cup: CupDef, p_cup_seed: int, initial_slots: Array[PlayerSlot],
		initial_colors: Array[Color] = [], p_duo_enabled: bool = false) -> void:
	cup = p_cup
	cup_seed = p_cup_seed
	race_index = 0
	completed_races = 0
	duo_enabled = p_duo_enabled
	if duo_enabled:
		teams = Teams.new()
		teams.setup(initial_slots)
	else:
		teams = null
	entrants.clear()
	_last_grid_order.clear()
	for i: int in initial_slots.size():
		var slot := initial_slots[i]
		var entrant := Entrant.new()
		entrant.id = i
		entrant.kind = slot.kind
		entrant.local_player_number = slot.local_player_number
		entrant.display_name = slot.display_name
		entrant.color = initial_colors[i] if i < initial_colors.size() else Color.WHITE
		entrant.character = slot.character
		entrant.kart_stats = slot.kart_stats
		entrant.deck = slot.deck
		entrant.team_id = teams.team_of(i) if teams != null else -1
		var bot := slot.input_source as BotInputSource
		entrant.bot_skill = bot.skill if bot != null else null
		entrants.append(entrant)
		_last_grid_order.append(i)


func race_count() -> int:
	return cup.race_count() if cup != null else 0


func current_track() -> TrackDef:
	return cup.track_at(race_index) if cup != null else null


func next_track() -> TrackDef:
	return cup.track_at(race_index + 1) if cup != null else null


func current_race_seed() -> int:
	return race_seed_for(cup_seed, race_index)


func is_finished() -> bool:
	return cup != null and completed_races >= cup.race_count()


## Entrant IDs in starting grid order for `race_index`:
## race 1 keeps the initial grid; subsequent races follow overall standings
## reversed when REVERSE_GRID is true (overall leader last on the grid).
func grid_order() -> Array[int]:
	var order: Array[int] = []
	if race_index == 0:
		for entrant: Entrant in entrants:
			order.append(entrant.id)
		return order
	var ranked := standings()
	if REVERSE_GRID:
		ranked.reverse()
	for entrant: Entrant in ranked:
		order.append(entrant.id)
	return order


## Builds fresh PlayerSlot entries for the current race in grid_order(),
## keeping every entrant's fixed character, kart_stats, deck, and colour.
func build_race_slots(human_sources: Array[InputSource], out_colors: Array[Color] = []) -> Array[PlayerSlot]:
	var order := grid_order()
	_last_grid_order = order.duplicate()
	out_colors.clear()
	var slots: Array[PlayerSlot] = []
	for grid_idx: int in order.size():
		var entrant := entrants[order[grid_idx]]
		var slot: PlayerSlot
		if entrant.kind == PlayerSlot.Kind.LOCAL_HUMAN:
			var player_pos := entrant.local_player_number - 1
			var source: InputSource = human_sources[player_pos] \
					if player_pos >= 0 and player_pos < human_sources.size() else InputSource.new()
			slot = PlayerSlot.new(grid_idx, PlayerSlot.Kind.LOCAL_HUMAN, source,
					entrant.local_player_number, entrant.display_name)
		else:
			slot = PlayerSlot.bot(grid_idx, entrant.bot_skill, entrant.display_name)
		slot.character = entrant.character
		slot.kart_stats = entrant.kart_stats
		slot.deck = entrant.deck
		slot.team = entrant.team_id
		slots.append(slot)
		out_colors.append(entrant.color)
	return slots


## Stores characters, kart types and decks dealt at the start of race 1 so
## every participant keeps them unchanged throughout the cup.
func capture_dealt_slots(slots: Array[PlayerSlot]) -> void:
	for grid_idx: int in mini(slots.size(), _last_grid_order.size()):
		var entrant := entrants[_last_grid_order[grid_idx]]
		var slot := slots[grid_idx]
		entrant.character = slot.character
		entrant.kart_stats = slot.kart_stats
		entrant.deck = slot.deck


## Records finishing places of the current race (`race_standings` holds grid
## slot indices, leader first) and awards points from POINTS_BY_PLACE.
func record_race(race_standings: PackedInt32Array) -> void:
	if is_finished() or entrants.is_empty():
		return
	if _last_grid_order.size() != entrants.size():
		_last_grid_order.clear()
		for i: int in entrants.size():
			_last_grid_order.append(i)
	for place: int in race_standings.size():
		var grid_slot := race_standings[place]
		if grid_slot < 0 or grid_slot >= _last_grid_order.size():
			continue
		var entrant := entrants[_last_grid_order[grid_slot]]
		var pts := points_for_place(place)
		entrant.points += pts
		entrant.last_race_points = pts
		entrant.last_race_place = place + 1
		entrant.race_points.append(pts)
	completed_races += 1


## Advances to the next race in the cup and updates the expected grid order.
func advance() -> bool:
	if cup == null or race_index + 1 >= cup.race_count():
		return false
	race_index += 1
	_last_grid_order = grid_order()
	return true


## Overall cup standings, leader first. Point ties are broken by better
## finishing place in the most recent race, then by initial slot ID.
func standings() -> Array[Entrant]:
	var ranked: Array[Entrant] = entrants.duplicate()
	ranked.sort_custom(_compare_entrants)
	return ranked


## Overall cup team standings in Duo mode, leader first. Point ties are
## broken by best individual finishing place in the most recent race.
func team_standings() -> Array[Teams.ScoreEntry]:
	if not duo_enabled or teams == null:
		return []
	var entries: Array[Teams.ScoreEntry] = []
	for team: Teams.Team in teams.teams:
		var entry := Teams.ScoreEntry.new()
		entry.team_id = team.id
		entry.name = team.name
		entry.color = team.color
		for entrant: Entrant in entrants:
			if entrant.team_id != team.id:
				continue
			entry.points += entrant.points
			entry.last_race_points += entrant.last_race_points
			if entrant.last_race_place > 0 and entrant.last_race_place < entry.best_last_place:
				entry.best_last_place = entrant.last_race_place
			entry.member_names.append(entrant.display_name)
			if entrant.local_player_number > 0:
				entry.has_local_human = true
		entries.append(entry)
	return Teams.sort_scores(entries)


static func _compare_entrants(a: Entrant, b: Entrant) -> bool:
	if a.points != b.points:
		return a.points > b.points
	var place_a := a.last_race_place if a.last_race_place > 0 else 999
	var place_b := b.last_race_place if b.last_race_place > 0 else 999
	if place_a != place_b:
		return place_a < place_b
	return a.id < b.id
