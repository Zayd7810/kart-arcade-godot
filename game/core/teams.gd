class_name Teams
extends RefCounted
## Pure Duo team model (no UI dependency): pairs karts in teams of two,
## computes race and cup team scores, and breaks ties by best individual place
## in the most recent race.

const TEAM_NAMES: Array[String] = [
	"Équipe rouge",
	"Équipe bleue",
	"Équipe verte",
	"Équipe jaune",
	"Équipe violette",
	"Équipe orange",
]

const TEAM_COLORS: Array[Color] = [
	Color(0.90, 0.22, 0.20),
	Color(0.20, 0.48, 0.96),
	Color(0.22, 0.75, 0.32),
	Color(0.96, 0.80, 0.18),
	Color(0.65, 0.30, 0.88),
	Color(0.98, 0.55, 0.16),
]


class Team extends RefCounted:
	var id: int = 0
	var name: String = ""
	var color: Color = Color.WHITE
	var members := PackedInt32Array()


class ScoreEntry extends RefCounted:
	var team_id: int = 0
	var name: String = ""
	var color: Color = Color.WHITE
	var points: int = 0
	var last_race_points: int = 0
	var best_last_place: int = 999
	var members := PackedInt32Array()
	var member_names: PackedStringArray = PackedStringArray()
	var has_local_human: bool = false


var teams: Array[Team] = []
var _slot_teams := PackedInt32Array()


static func name_for(team_id: int) -> String:
	if team_id >= 0 and team_id < TEAM_NAMES.size():
		return TEAM_NAMES[team_id]
	return "Équipe %d" % (team_id + 1)


static func color_for(team_id: int) -> Color:
	if team_id >= 0 and team_id < TEAM_COLORS.size():
		return TEAM_COLORS[team_id]
	return Color.from_hsv(fposmod(float(team_id) * 0.19, 1.0), 0.72, 0.90)


## Builds deterministic teams of two from `slots`.
## When any slot already carries a fixed team (`slot.team >= 0`, e.g. Grand Prix
## reversed grid or replay), those team IDs are preserved across races.
## Otherwise, bots are paired in slot order, local humans are paired (J1+J2,
## J3+J4), an unpaired local human pairs with the nearest bot, and an odd
## leftover kart forms a single-kart team at the end.
func setup(slots: Array[PlayerSlot]) -> void:
	teams.clear()
	_slot_teams.resize(slots.size())
	_slot_teams.fill(-1)
	if slots.is_empty():
		return
	var has_preset := false
	for slot: PlayerSlot in slots:
		if slot.team >= 0:
			has_preset = true
			break
	if has_preset:
		_setup_from_preset(slots)
		return
	var groups := _pair_slots(slots)
	for team_id: int in groups.size():
		_add_team(team_id, groups[team_id])


func _setup_from_preset(slots: Array[PlayerSlot]) -> void:
	var by_id: Dictionary[int, PackedInt32Array] = {}
	for i: int in slots.size():
		var tid := slots[i].team
		if tid < 0:
			continue
		if not by_id.has(tid):
			by_id[tid] = PackedInt32Array()
		var list := by_id[tid]
		list.append(i)
		by_id[tid] = list
	var ids: Array[int] = []
	for tid: int in by_id.keys():
		ids.append(tid)
	ids.sort()
	for tid: int in ids:
		_add_team(tid, by_id[tid])


func _pair_slots(slots: Array[PlayerSlot]) -> Array[PackedInt32Array]:
	var humans: Array[PlayerSlot] = []
	var bots: Array[int] = []
	for i: int in slots.size():
		if slots[i].is_local_human():
			humans.append(slots[i])
		else:
			bots.append(i)
	var groups: Array[PackedInt32Array] = []
	if humans.is_empty():
		for i: int in range(0, slots.size(), 2):
			if i + 1 < slots.size():
				groups.append(PackedInt32Array([i, i + 1]))
			else:
				groups.append(PackedInt32Array([i]))
		return groups

	humans.sort_custom(func(a: PlayerSlot, b: PlayerSlot) -> bool:
		return a.local_player_number < b.local_player_number)
	var by_num: Dictionary[int, int] = {}
	for h: PlayerSlot in humans:
		by_num[h.local_player_number] = h.index

	var unpaired_humans: Array[int] = []
	for pair: Array in [[1, 2], [3, 4]]:
		var first: int = by_num.get(pair[0], -1)
		var second: int = by_num.get(pair[1], -1)
		if first >= 0 and second >= 0:
			groups.append(PackedInt32Array([mini(first, second), maxi(first, second)]))
		elif first >= 0:
			unpaired_humans.append(first)
		elif second >= 0:
			unpaired_humans.append(second)

	var singles: Array[PackedInt32Array] = []
	for h_idx: int in unpaired_humans:
		if not bots.is_empty():
			var best_pos := 0
			var best_dist := absi(bots[0] - h_idx)
			for k: int in range(1, bots.size()):
				var dist := absi(bots[k] - h_idx)
				if dist < best_dist:
					best_dist = dist
					best_pos = k
			var b_idx := bots[best_pos]
			bots.remove_at(best_pos)
			groups.append(PackedInt32Array([mini(b_idx, h_idx), maxi(b_idx, h_idx)]))
		else:
			singles.append(PackedInt32Array([h_idx]))

	for i: int in range(0, bots.size(), 2):
		if i + 1 < bots.size():
			groups.append(PackedInt32Array([bots[i], bots[i + 1]]))
		else:
			singles.append(PackedInt32Array([bots[i]]))

	groups.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool:
		return a[0] < b[0])
	groups.append_array(singles)
	return groups


func _add_team(team_id: int, members: PackedInt32Array) -> void:
	var team := Team.new()
	team.id = team_id
	team.name = name_for(team_id)
	team.color = color_for(team_id)
	team.members = members
	teams.append(team)
	for slot_idx: int in members:
		if slot_idx >= 0 and slot_idx < _slot_teams.size():
			_slot_teams[slot_idx] = team_id


func team_count() -> int:
	return teams.size()


func team_of(slot_index: int) -> int:
	if slot_index < 0 or slot_index >= _slot_teams.size():
		return -1
	return _slot_teams[slot_index]


func team_by_id(team_id: int) -> Team:
	for team: Team in teams:
		if team.id == team_id:
			return team
	return null


func teammate_of(slot_index: int) -> int:
	var tid := team_of(slot_index)
	if tid < 0:
		return -1
	var team := team_by_id(tid)
	if team == null:
		return -1
	for member: int in team.members:
		if member != slot_index:
			return member
	return -1


func are_teammates(slot_a: int, slot_b: int) -> bool:
	if slot_a < 0 or slot_b < 0 or slot_a == slot_b:
		return false
	var ta := team_of(slot_a)
	return ta >= 0 and ta == team_of(slot_b)


func team_name(team_id: int) -> String:
	var team := team_by_id(team_id)
	return team.name if team != null else name_for(team_id)


func team_color(team_id: int) -> Color:
	var team := team_by_id(team_id)
	return team.color if team != null else color_for(team_id)


func members_of(team_id: int) -> PackedInt32Array:
	var team := team_by_id(team_id)
	return team.members if team != null else PackedInt32Array()


## Sorted team standings for a single race using Grand Prix points per kart.
func race_standings(progress: RaceProgress, slots: Array[PlayerSlot]) -> Array[ScoreEntry]:
	var entries: Array[ScoreEntry] = []
	if progress == null:
		return entries
	for team: Team in teams:
		var entry := ScoreEntry.new()
		entry.team_id = team.id
		entry.name = team.name
		entry.color = team.color
		entry.members = team.members.duplicate()
		for member: int in team.members:
			if member < 0 or member >= progress.places.size():
				continue
			var place := progress.places[member]
			var pts := CupState.points_for_place(place - 1)
			entry.points += pts
			entry.last_race_points += pts
			if place > 0 and place < entry.best_last_place:
				entry.best_last_place = place
			if member < slots.size():
				entry.member_names.append(slots[member].display_name)
				if slots[member].is_local_human():
					entry.has_local_human = true
		entries.append(entry)
	return sort_scores(entries)


static func sort_scores(entries: Array[ScoreEntry]) -> Array[ScoreEntry]:
	var ranked := entries.duplicate()
	ranked.sort_custom(_compare_scores)
	return ranked


static func _compare_scores(a: ScoreEntry, b: ScoreEntry) -> bool:
	if a.points != b.points:
		return a.points > b.points
	if a.best_last_place != b.best_last_place:
		return a.best_last_place < b.best_last_place
	return a.team_id < b.team_id


func fingerprint() -> Array:
	var out: Array = [_slot_teams]
	for team: Team in teams:
		out.append([team.id, team.members])
	return out
