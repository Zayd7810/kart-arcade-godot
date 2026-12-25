extends GutTest
## Decks (ItemDeck, docs §5.3): one slot per family plus a free one, the
## six ready-made decks the bots get, the swaps that keep a deck valid,
## what a box draws from a deck, saving by item file names, and the deal
## of the ready-made decks to the bots.

const FRIENDS: ItemRules = preload("res://items/regles/entre_amis.tres")
const COMPETITION: ItemRules = preload("res://items/regles/competition.tres")
const CLASSIC: ItemDeck = preload("res://items/decks/classique.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const ALL_TERRAIN: ItemDef = preload("res://items/objets/turbo_tout_terrain.tres")
const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const BOMB: ItemDef = preload("res://items/objets/bombe.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const BALL: ItemDef = preload("res://items/objets/boule_arriere.tres")
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
const CLOUD: ItemDef = preload("res://items/objets/nuage.tres")
const AVERSE: ItemDef = preload("res://items/objets/averse.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const SOIN: ItemDef = preload("res://items/objets/soin.tres")
const ATTACK := ItemDef.Family.ATTACK
const DEFENCE := ItemDef.Family.DEFENCE
const BOOST := ItemDef.Family.BOOST


func _deck(attack: ItemDef, defence: ItemDef, boost: ItemDef, free: ItemDef, name: String = "") -> ItemDeck:
	var deck := ItemDeck.new()
	deck.display_name = name
	deck.attack = attack
	deck.defence = defence
	deck.boost = boost
	deck.free = free
	return deck


# --- The ready-made decks -------------------------------------------------------

func test_six_ready_made_decks_each_valid_and_made_of_the_rules_normal_items() -> void:
	assert_eq(FRIENDS.decks.size(), 6)
	assert_eq(COMPETITION.decks, FRIENDS.decks, "the same decks in both presets")
	var names: Array[String] = []
	for deck: ItemDeck in FRIENDS.decks:
		assert_true(deck.is_valid(), deck.display_name)
		assert_ne(deck.display_name, "", "named, for the finish screen")
		assert_false(names.has(deck.display_name), "names told apart")
		names.append(deck.display_name)
		assert_true(deck.defence != null and deck.defence.family == DEFENCE,
				"%s: something to defend with" % deck.display_name)
		for item: ItemDef in deck.items():
			assert_true(FRIENDS.items.has(item), "%s: %s is a normal item of the rules" % [deck.display_name, item.display_name])
			assert_false(FRIENDS.is_strong(item), "never a strong version in a deck")
	assert_eq(names, ["Classique", "Artilleur", "Rempart", "Hérisson", "Bolide", "Baroudeur"] as Array[String])


func test_the_ready_made_decks_favour_no_item_and_no_family() -> void:
	var holding: Dictionary[String, int] = {}
	var doubled := [0, 0, 0]
	for deck: ItemDeck in FRIENDS.decks:
		doubled[deck.doubled_family()] += 1
		for item: ItemDef in deck.items():
			holding[item.display_name] = holding.get(item.display_name, 0) + 1
	# 24 slots. The standalone strong attack appears in one ready-made deck.
	for item: ItemDef in FRIENDS.items:
		var expected := 2 if [PROJECTILE, ROCKET, CLOUD, WALL, TRAP, BALL, SOIN].has(item) else 3
		if item == AVERSE:
			expected = 1
		assert_eq(holding.get(item.display_name, 0), expected, "%s in %d decks of six" % [item.display_name, expected])
	assert_eq(doubled, [2, 2, 2], "each family doubled in two decks")
	for i: int in FRIENDS.decks.size():
		for j: int in range(i + 1, FRIENDS.decks.size()):
			assert_false(FRIENDS.decks[i].matches(FRIENDS.decks[j]),
					"%s and %s draw differently" % [FRIENDS.decks[i].display_name, FRIENDS.decks[j].display_name])


func test_the_default_deck_is_the_classic_one_and_comes_first() -> void:
	assert_same(FRIENDS.decks[0], CLASSIC)
	assert_eq(CLASSIC.display_name, "Classique")
	assert_eq(CLASSIC.items(), [PROJECTILE, TRAP, TURBO, BOMB] as Array[ItemDef],
			"projectile, trap and turbo, and the bomb in the free slot")


# --- What a deck holds ------------------------------------------------------------

func test_the_free_slot_adds_a_second_item_to_its_family() -> void:
	assert_eq(CLASSIC.items_of(ATTACK), [PROJECTILE, BOMB] as Array[ItemDef])
	assert_eq(CLASSIC.items_of(DEFENCE), [TRAP] as Array[ItemDef])
	assert_eq(CLASSIC.items_of(BOOST), [TURBO] as Array[ItemDef])
	assert_eq(CLASSIC.doubled_family(), ATTACK)


func test_a_deck_is_valid_with_each_family_in_its_slot_and_no_item_twice() -> void:
	assert_true(_deck(PROJECTILE, TRAP, TURBO, BALL).is_valid())
	assert_false(_deck(PROJECTILE, TRAP, TURBO, TRAP).is_valid(), "the free slot repeats an item")
	assert_false(_deck(TRAP, PROJECTILE, TURBO, BOMB).is_valid(), "items in another family's slot")
	assert_false(_deck(PROJECTILE, TRAP, null, BOMB).is_valid(), "a slot left empty")
	assert_false(_deck(PROJECTILE, TRAP, TURBO, null).is_valid(), "the free slot empty")


func test_the_free_slot_offers_only_items_not_in_the_deck() -> void:
	var deck := _deck(PROJECTILE, TRAP, TURBO, BOMB)
	assert_eq(deck.choices(ItemDeck.Slot.FREE, FRIENDS.items), [ALL_TERRAIN, BOMB, BALL, ROCKET, CLOUD, WALL, SOIN, AVERSE] as Array[ItemDef])
	assert_eq(deck.choices(ItemDeck.Slot.ATTACK, FRIENDS.items), [PROJECTILE, BOMB, CLOUD, AVERSE] as Array[ItemDef])


func test_putting_the_free_item_in_its_family_swaps_the_two() -> void:
	var deck := _deck(PROJECTILE, TRAP, TURBO, BOMB)
	deck.put(ItemDeck.Slot.ATTACK, BOMB)
	assert_same(deck.attack, BOMB)
	assert_same(deck.free, PROJECTILE, "the projectile went to the free slot")
	assert_true(deck.is_valid())
	assert_true(deck.matches(CLASSIC), "the same draw as before")
	deck.put(ItemDeck.Slot.DEFENCE, BALL)
	assert_same(deck.defence, BALL)
	assert_same(deck.free, PROJECTILE, "a swap only with the free slot's own item")


func test_cycling_every_slot_round_keeps_the_deck_valid() -> void:
	var deck := CLASSIC.duplicate() as ItemDeck
	for step: int in [1, -1]:
		for turn: int in 6:
			for slot: int in ItemDeck.Slot.size():
				deck.cycle(slot, FRIENDS.items, step)
				assert_true(deck.is_valid(), "slot %d, step %d, turn %d" % [slot, step, turn])
	var start := CLASSIC.duplicate() as ItemDeck
	start.cycle(ItemDeck.Slot.BOOST, FRIENDS.items, 1)
	assert_same(start.boost, ALL_TERRAIN)
	start.cycle(ItemDeck.Slot.BOOST, FRIENDS.items, 1)
	assert_same(start.boost, ROCKET)
	start.cycle(ItemDeck.Slot.BOOST, FRIENDS.items, 1)
	assert_same(start.boost, TURBO, "round again")
	assert_same(CLASSIC.boost, TURBO, "the ready-made deck itself is untouched")


# --- The draw from a deck ---------------------------------------------------------

func test_a_box_gives_only_items_of_the_deck_half_and_half_in_the_doubled_family() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var seen: Dictionary[String, int] = {}
	for i: int in 3000:
		var family := rng.randi_range(0, 2) as ItemDef.Family
		var item := FRIENDS.draw(family, rng.randf(), rng.randf(), 1, 0.0, CLASSIC)
		assert_eq(item.family, family)
		seen[item.display_name] = seen.get(item.display_name, 0) + 1
	assert_eq(seen.keys().size(), 4, "the deck's four items, nothing else: %s" % [seen])
	assert_almost_eq(float(seen["Projectile"]) / seen["Bombe"], 1.0, 0.15, "half and half in attack")
	assert_almost_eq(float(seen["Piège"]) / (seen["Projectile"] + seen["Bombe"]), 1.0, 0.15,
			"defence as often as attack: the family comes first")


func test_the_strong_version_still_comes_from_the_gap_with_a_deck() -> void:
	assert_same(FRIENDS.draw(DEFENCE, 0.5, 0.0, 8, 30.0, CLASSIC), TRAP.strong_version)
	assert_same(FRIENDS.draw(DEFENCE, 0.5, 0.0, 1, 30.0, CLASSIC), TRAP, "never for the leader")


func test_an_item_the_rules_do_not_hand_out_is_left_out_of_the_deck() -> void:
	var rules := FRIENDS.duplicate() as ItemRules
	var only: Array[ItemDef] = [BOMB]
	rules.items = only
	assert_eq(rules.offered(ATTACK, CLASSIC), [BOMB] as Array[ItemDef])
	assert_same(rules.draw(DEFENCE, 0.5, 0.9, 1, 0.0, CLASSIC), BOMB, "a box always gives something")
	assert_eq(rules.offered_all(CLASSIC), [BOMB] as Array[ItemDef])
	assert_eq(FRIENDS.offered_all(null), FRIENDS.items, "no deck: every item")


func test_a_new_deck_needs_data_only() -> void:
	# A seventh deck, all of it data: dealt to the bots, drawn from like the others.
	var rules := FRIENDS.duplicate() as ItemRules
	rules.decks = FRIENDS.decks.duplicate()
	var rover := _deck(BOMB, BALL, TURBO, ALL_TERRAIN, "Fonceur")
	rules.decks.append(rover)
	assert_true(rover.is_valid())
	var dealt := ItemDeck.deal(rules.decks, 7, 3)
	assert_has(dealt, rover, "dealt with the others")
	assert_eq(rules.offered(BOOST, rover), [TURBO, ALL_TERRAIN] as Array[ItemDef])


# --- Saving -------------------------------------------------------------------------

func test_a_deck_is_saved_by_item_file_names_and_comes_back_the_same() -> void:
	assert_eq(CLASSIC.item_names(), PackedStringArray(["projectile", "piege", "turbo", "bombe"]))
	for deck: ItemDeck in FRIENDS.decks:
		var back := ItemDeck.from_names(deck.item_names(), FRIENDS.items)
		assert_not_null(back, deck.display_name)
		assert_eq(back.items(), deck.items(), deck.display_name + ": slot for slot")


func test_a_saved_deck_that_no_longer_holds_comes_back_as_nothing() -> void:
	assert_null(ItemDeck.from_names(PackedStringArray(["projectile", "piege", "turbo"]), FRIENDS.items), "a slot short")
	assert_null(ItemDeck.from_names(PackedStringArray(["projectile", "piege", "turbo", "inexistant"]), FRIENDS.items),
			"an item that does not exist")
	assert_null(ItemDeck.from_names(PackedStringArray(["piege", "projectile", "turbo", "bombe"]), FRIENDS.items),
			"items out of their family's slot")
	assert_null(ItemDeck.from_names(PackedStringArray(["projectile", "piege", "turbo", "piege"]), FRIENDS.items),
			"an item twice")


func test_saved_decks_come_back_by_player_number_and_keep_the_race_choices() -> void:
	var path := "user://test_decks_reglages_course.cfg"
	TuningStore.save_race(1, true, path)
	var decks: Array[ItemDeck] = [FRIENDS.decks[2], null, FRIENDS.decks[4], null]
	TuningStore.save_decks(decks, path)
	TuningStore.save_race(0, true, path)
	var back := TuningStore.load_decks(FRIENDS.items, path)
	assert_eq(back.size(), 4)
	assert_true(back[0].matches(FRIENDS.decks[2]), "player 1")
	assert_null(back[1], "player 2: none saved")
	assert_true(back[2].matches(FRIENDS.decks[4]), "player 3")
	assert_eq(TuningStore.load_race(path), {"item_preset": 0, "colour_boxes": true}, "both kept in the one file")
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(TuningStore.DECK_SECTION, "joueur_1", PackedStringArray(["piege", "piege", "piege", "piege"]))
	file.save(path)
	assert_null(TuningStore.load_decks(FRIENDS.items, path)[0], "a spoilt deck: nothing, so the default")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_eq(TuningStore.load_decks(FRIENDS.items, path), [null, null, null, null] as Array[ItemDeck], "no file")


# --- Dealing to the bots ----------------------------------------------------------

func test_dealing_gives_every_deck_once_before_any_comes_again() -> void:
	for deal_seed: int in [1, 2, 3, 40]:
		var dealt := ItemDeck.deal(FRIENDS.decks, 7, deal_seed)
		assert_eq(dealt.size(), 7)
		for deck: ItemDeck in FRIENDS.decks:
			assert_has(dealt.slice(0, 6), deck, "seed %d: %s among the first six" % [deal_seed, deck.display_name])
		var four := ItemDeck.deal(FRIENDS.decks, 4, deal_seed)
		for i: int in 4:
			assert_eq(four.count(four[i]), 1, "four bots: four different decks")
	assert_eq(ItemDeck.deal(FRIENDS.decks, 7, 5), ItemDeck.deal(FRIENDS.decks, 7, 5), "the same seed, the same deal")
	var orders: Dictionary[String, bool] = {}
	for deal_seed: int in 10:
		var names := PackedStringArray()
		for deck: ItemDeck in ItemDeck.deal(FRIENDS.decks, 7, deal_seed):
			names.append(deck.display_name)
		orders[",".join(names)] = true
	assert_gt(orders.size(), 5, "other seeds, other deals")
	assert_eq(ItemDeck.deal([] as Array[ItemDeck], 3, 1), [] as Array[ItemDeck], "no decks: none dealt")
