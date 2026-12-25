extends GutTest
## Unit tests for Duo Teams:
## - pairing in slot order, local humans (J1+J2, J3+J4, solo with bot), odd kart counts;
## - race and Grand Prix team scoring using Grand Prix points;
## - tie-breaking by best individual place in the last race;
## - legacy replay format compatibility without duo_enabled.

const COUPE_ESSAI: CupDef = preload("res://cups/coupe_essai.tres")


func test_team_formation_for_bots_and_1_to_4_local_players() -> void:
	# 8 bots: (0,1), (2,3), (4,5), (6,7)
	var bot_slots: Array[PlayerSlot] = []
	for i: int in 8:
		bot_slots.append(PlayerSlot.bot(i))
	var t_bots := Teams.new()
	t_bots.setup(bot_slots)
	assert_eq(t_bots.team_count(), 4)
	for i: int in 4:
		assert_eq(t_bots.team_of(i * 2), i)
		assert_eq(t_bots.team_of(i * 2 + 1), i)
		assert_true(t_bots.are_teammates(i * 2, i * 2 + 1))
	assert_false(t_bots.are_teammates(0, 2))
	assert_eq(t_bots.team_name(0), Teams.TEAM_NAMES[0])
	assert_eq(t_bots.team_color(1), Teams.TEAM_COLORS[1])

	# 1 local player + 7 bots (bots 0..6, J1 at 7): J1 pairs with bot 6.
	var slots_1p: Array[PlayerSlot] = []
	for i: int in 7:
		slots_1p.append(PlayerSlot.bot(i))
	slots_1p.append(PlayerSlot.local_human(7, 1, InputSource.new()))
	var t1 := Teams.new()
	t1.setup(slots_1p)
	assert_eq(t1.team_count(), 4)
	assert_true(t1.are_teammates(6, 7), "solo local human teams up with a bot")
	assert_eq(t1.teammate_of(7), 6)

	# 2 local players + 6 bots (bots 0..5, J1 at 6, J2 at 7): J1 + J2 together.
	var slots_2p: Array[PlayerSlot] = []
	for i: int in 6:
		slots_2p.append(PlayerSlot.bot(i))
	slots_2p.append(PlayerSlot.local_human(6, 1, InputSource.new()))
	slots_2p.append(PlayerSlot.local_human(7, 2, InputSource.new()))
	var t2 := Teams.new()
	t2.setup(slots_2p)
	assert_true(t2.are_teammates(6, 7), "J1 and J2 are teammates")
	assert_true(t2.are_teammates(4, 5))

	# 3 local players + 5 bots (bots 0..4, J1=5, J2=6, J3=7): J1+J2 together, J3 with bot.
	var slots_3p: Array[PlayerSlot] = []
	for i: int in 5:
		slots_3p.append(PlayerSlot.bot(i))
	slots_3p.append(PlayerSlot.local_human(5, 1, InputSource.new()))
	slots_3p.append(PlayerSlot.local_human(6, 2, InputSource.new()))
	slots_3p.append(PlayerSlot.local_human(7, 3, InputSource.new()))
	var t3 := Teams.new()
	t3.setup(slots_3p)
	assert_eq(t3.team_count(), 4)
	assert_true(t3.are_teammates(5, 6), "J1 and J2 stay together with 3 local players")
	assert_true(t3.are_teammates(4, 7), "J3 pairs with a bot")
	assert_false(t3.are_teammates(5, 7))

	# 4 local players + 4 bots (bots 0..3, J1=4..J4=7): J1+J2 and J3+J4.
	var slots_4p: Array[PlayerSlot] = []
	for i: int in 4:
		slots_4p.append(PlayerSlot.bot(i))
	for p: int in range(1, 5):
		slots_4p.append(PlayerSlot.local_human(3 + p, p, InputSource.new()))
	var t4 := Teams.new()
	t4.setup(slots_4p)
	assert_eq(t4.team_count(), 4)
	assert_true(t4.are_teammates(4, 5), "J1 + J2")
	assert_true(t4.are_teammates(6, 7), "J3 + J4")
	assert_false(t4.are_teammates(4, 6))


func test_odd_kart_count_leaves_last_kart_alone_in_its_team() -> void:
	var slots: Array[PlayerSlot] = []
	for i: int in 5:
		slots.append(PlayerSlot.bot(i))
	var teams := Teams.new()
	teams.setup(slots)
	assert_eq(teams.team_count(), 3)
	assert_true(teams.are_teammates(0, 1))
	assert_true(teams.are_teammates(2, 3))
	assert_eq(teams.team_of(4), 2)
	assert_eq(teams.teammate_of(4), -1)
	assert_eq(teams.members_of(2), PackedInt32Array([4]))

	# 3 local humans (odd): J1+J2 together, J3 alone.
	var human_slots: Array[PlayerSlot] = [
		PlayerSlot.local_human(0, 1, InputSource.new()),
		PlayerSlot.local_human(1, 2, InputSource.new()),
		PlayerSlot.local_human(2, 3, InputSource.new()),
	]
	var t_humans := Teams.new()
	t_humans.setup(human_slots)
	assert_eq(t_humans.team_count(), 2)
	assert_true(t_humans.are_teammates(0, 1))
	assert_eq(t_humans.teammate_of(2), -1)


func test_race_and_cup_team_scoring_and_tiebreaker() -> void:
	var slots: Array[PlayerSlot] = [
		PlayerSlot.bot(0, null, "A1"),
		PlayerSlot.bot(1, null, "A2"),
		PlayerSlot.bot(2, null, "B1"),
		PlayerSlot.bot(3, null, "B2"),
	]
	var teams := Teams.new()
	teams.setup(slots)

	# Tie in a single race:
	# Team 0 (A1, A2): 1st (15) + 4th (8) = 23 pts, best = 1st
	# Team 1 (B1, B2): 2nd (12) + 3rd (10) = 22 pts, best = 2nd
	var track := Track.new()
	track.definition = preload("res://tracks/circuit_gris.tres")
	add_child_autofree(track)
	track.build()
	var checkpoints := TrackCheckpoints.new(track, RaceManager.OFF_COURSE_DISTANCE)
	var progress := RaceProgress.new(checkpoints, 1, 4, 0)
	progress.standings = PackedInt32Array([0, 2, 3, 1])
	for place: int in 4:
		progress.places[progress.standings[place]] = place + 1
	var race_scores := teams.race_standings(progress, slots)
	assert_eq(race_scores[0].team_id, 0)
	assert_eq(race_scores[0].points, 23)
	assert_eq(race_scores[1].team_id, 1)
	assert_eq(race_scores[1].points, 22)

	# Grand Prix tiebreaker across 2 races (reversed grid in race 2):
	var cup := CupState.new()
	cup.setup(COUPE_ESSAI, 12, slots, [], true)
	assert_true(cup.duo_enabled)
	assert_eq(cup.entrants[0].team_id, 0)
	assert_eq(cup.entrants[1].team_id, 0)
	assert_eq(cup.entrants[2].team_id, 1)
	assert_eq(cup.entrants[3].team_id, 1)

	# Race 1: places [0, 3, 2, 1] -> Team 0: 15+8=23, Team 1: 12+10=22.
	cup.record_race(PackedInt32Array([0, 3, 2, 1]))
	assert_true(cup.advance())
	# Reversed grid for race 2 is [1, 2, 3, 0].
	var r2_slots := cup.build_race_slots([])
	assert_eq(r2_slots[0].team, 0, "entrant 1 keeps Team 0 on reversed grid")
	assert_eq(r2_slots[1].team, 1, "entrant 2 keeps Team 1 on reversed grid")
	assert_eq(r2_slots[2].team, 1, "entrant 3 keeps Team 1 on reversed grid")
	assert_eq(r2_slots[3].team, 0, "entrant 0 keeps Team 0 on reversed grid")

	# Race 2: grid [1(T0), 2(T1), 3(T1), 0(T0)] finishes in order [1, 3, 0, 2]
	# -> entrant 2 (T1) 1st (+15), entrant 0 (T0) 2nd (+12), entrant 1 (T0) 3rd (+10), entrant 3 (T1) 4th (+8)
	# Totals: Team 0 = 23 + 22 = 45 (best race-2 place = 2nd);
	#         Team 1 = 22 + 23 = 45 (best race-2 place = 1st)!
	cup.record_race(PackedInt32Array([1, 3, 0, 2]))
	var cup_teams := cup.team_standings()
	assert_eq(cup_teams[0].team_id, 1, "tie broken by Team 1's 1st place in the last race")
	assert_eq(cup_teams[0].points, 45)
	assert_eq(cup_teams[1].team_id, 0)
	assert_eq(cup_teams[1].points, 45)


func test_old_replay_without_duo_fields_still_loads() -> void:
	var replay := RaceReplay.new()
	replay.race_seed = 42
	replay.track_path = "res://tracks/circuit_gris.tres"
	replay.track_name = "Circuit gris"
	replay.laps = 1
	var info := RaceReplay.SlotInfo.new()
	info.display_name = "Bot 1"
	replay.slots.append(info)
	replay.input_changes.append([])
	replay.standings = PackedInt32Array([0])
	replay.finish_times = PackedFloat64Array([-1.0])
	replay.final_hash = "abc"
	var raw := replay.to_dict()
	# Simulate an older replay that has neither duo_enabled nor slot.team.
	(raw["rules"] as Dictionary).erase("duo_enabled")
	(raw["slots"][0] as Dictionary).erase("team")

	var loaded := RaceReplay.from_dict(raw)
	assert_true(loaded.ok, loaded.error)
	assert_false(loaded.replay.duo_enabled)
	assert_eq(loaded.replay.slots[0].team, -1)
