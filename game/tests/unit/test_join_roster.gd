extends GutTest
## Who plays on the PC (docs §4.5): the keyboard stays with player 1, each
## gamepad joins with A, up to four players.


func test_player_1_starts_alone_with_the_keyboard_and_every_gamepad() -> void:
	var roster := JoinRoster.new()
	assert_eq(roster.player_count(), 1)
	var sources := roster.sources()
	assert_eq(sources.size(), 1)
	var combined := sources[0] as CombinedInputSource
	assert_not_null(combined, "keyboard and gamepads together")
	assert_true(combined.sources[0] is KeyboardInputSource)
	assert_eq((combined.sources[1] as GamepadInputSource).device, GamepadInputSource.ANY_DEVICE,
			"alone, no need to join: any gamepad drives")


func test_the_first_gamepad_joins_player_1_and_the_next_ones_get_players_of_their_own() -> void:
	var roster := JoinRoster.new()
	assert_true(roster.press_join(3))
	assert_eq(roster.player_count(), 1, "player 1, keyboard and gamepad")
	assert_eq(roster.player_of(3), 1)
	assert_false(roster.press_join(3), "pressing A again changes nothing")
	assert_true(roster.press_join(0))
	assert_true(roster.press_join(1))
	assert_true(roster.press_join(2))
	assert_eq(roster.player_count(), 4, "four gamepads, four players")
	assert_true(roster.is_full())
	assert_false(roster.press_join(5), "no fifth player")
	assert_eq(roster.player_of(5), 0)
	assert_eq(roster.pads, [3, 0, 1, 2] as Array[int])


func test_y_gives_player_1s_gamepad_a_player_of_its_own() -> void:
	var roster := JoinRoster.new()
	roster.press_join(0)
	assert_false(roster.press_split(1), "only player 1's gamepad splits")
	assert_true(roster.press_split(0))
	assert_eq(roster.player_count(), 2, "keyboard against gamepad")
	assert_eq(roster.pads, [JoinRoster.NO_PAD, 0] as Array[int])
	assert_true(roster.press_join(1), "the next gamepad goes to player 1, with the keyboard")
	assert_eq(roster.player_of(1), 1)


func test_b_leaves_and_the_players_after_move_up() -> void:
	var roster := JoinRoster.new()
	for pad: int in [0, 1, 2, 3]:
		roster.press_join(pad)
	assert_true(roster.press_leave(1))
	assert_eq(roster.pads, [0, 2, 3] as Array[int])
	assert_true(roster.press_leave(0))
	assert_eq(roster.pads, [JoinRoster.NO_PAD, 2, 3] as Array[int], "player 1 stays, keyboard alone")
	assert_false(roster.press_leave(7), "a gamepad that never joined")


func test_once_others_have_joined_player_1_reads_only_its_own_devices() -> void:
	var roster := JoinRoster.new()
	roster.press_join(0)
	roster.press_split(0)
	var sources := roster.sources()
	assert_eq(sources.size(), 2)
	var first := sources[0] as CombinedInputSource
	assert_eq(first.sources.size(), 1, "the keyboard only, not every gamepad")
	assert_true(first.sources[0] is KeyboardInputSource)
	assert_eq((sources[1] as GamepadInputSource).device, 0)
	roster.press_join(4)
	var with_pad := roster.sources()[0] as CombinedInputSource
	assert_eq((with_pad.sources[1] as GamepadInputSource).device, 4, "player 1's own gamepad")


func test_each_player_is_described_in_words() -> void:
	var roster := JoinRoster.new()
	assert_eq(roster.describe(1), "Clavier (et toute manette)")
	roster.press_join(0)
	roster.press_join(1)
	assert_eq(roster.describe(1), "Clavier et manette 1")
	assert_eq(roster.describe(2), "Manette 2")
	assert_eq(roster.describe(3), "", "nobody there yet")
