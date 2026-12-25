extends GutTest
## Deck models 4c (docs §5.3): Classic (4 slots, unchanged), Model A ("le pari":
## 6 slots, stable vs growing items) and Model B ("devant, derrière": 6 slots,
## base list vs strong list).

const FRIENDS: ItemRules = preload("res://items/regles/entre_amis.tres")
const COMPETITION: ItemRules = preload("res://items/regles/competition.tres")
const CLASSIC: ItemDeck = preload("res://items/decks/classique.tres")
const EQUILIBRE_A: ItemDeck = preload("res://items/decks/modele_a/equilibre_a.tres")
const REMONTEE_A: ItemDeck = preload("res://items/decks/modele_a/remontee_a.tres")
const CLASSIQUE_B: ItemDeck = preload("res://items/decks/modele_b/classique_b.tres")
const REMPART_B: ItemDeck = preload("res://items/decks/modele_b/rempart_b.tres")

const PROJECTILE: ItemDef = preload("res://items/objets/projectile.tres")
const PROJECTILE_TRIPLE: ItemDef = preload("res://items/objets/projectile_triple.tres")
const BOMB: ItemDef = preload("res://items/objets/bombe.tres")
const BOMB_GROSSE: ItemDef = preload("res://items/objets/bombe_grosse.tres")
const CLOUD: ItemDef = preload("res://items/objets/nuage.tres")
const AVERSE: ItemDef = preload("res://items/objets/averse.tres")
const SOIN: ItemDef = preload("res://items/objets/soin.tres")
const TRAP: ItemDef = preload("res://items/objets/piege.tres")
const TRAP_GROS: ItemDef = preload("res://items/objets/piege_gros.tres")
const BALL: ItemDef = preload("res://items/objets/boule_arriere.tres")
const BALL_TRIPLE: ItemDef = preload("res://items/objets/boule_arriere_triple.tres")
const WALL: ItemDef = preload("res://items/objets/mur.tres")
const WALL_GRAND: ItemDef = preload("res://items/objets/mur_grand.tres")
const TURBO: ItemDef = preload("res://items/objets/turbo.tres")
const TURBO_TRIPLE: ItemDef = preload("res://items/objets/turbo_triple.tres")
const ALL_TERRAIN: ItemDef = preload("res://items/objets/turbo_tout_terrain.tres")
const ROCKET: ItemDef = preload("res://items/objets/fusee.tres")
const SUPER_ROCKET: ItemDef = preload("res://items/objets/fusee_super.tres")
const SHIELD: ItemDef = preload("res://items/objets/bouclier.tres")
const STAR: ItemDef = preload("res://items/objets/etoile.tres")
const SUPER_STAR: ItemDef = preload("res://items/objets/etoile_super.tres")
const DASH: ItemDef = preload("res://items/objets/dash.tres")


func test_presets_have_valid_ready_made_decks_for_both_models_and_classic_is_unchanged() -> void:
	assert_eq(FRIENDS.decks.size(), 6)
	assert_same(FRIENDS.decks[0], CLASSIC)
	assert_eq(COMPETITION.decks, FRIENDS.decks)
	assert_gte(FRIENDS.decks_a.size(), 1)
	assert_eq(COMPETITION.decks_a, FRIENDS.decks_a)
	var names_a: Array[String] = []
	for deck: ItemDeck in FRIENDS.decks_a:
		assert_true(deck.is_valid6(ItemRules.DeckModel.MODEL_A), deck.display_name)
		assert_ne(deck.display_name, "")
		assert_false(names_a.has(deck.display_name))
		names_a.append(deck.display_name)
		for item: ItemDef in deck.items6():
			assert_true(FRIENDS.items.has(item), "%s: %s in preset pool" % [deck.display_name, item.display_name])
	assert_gte(FRIENDS.decks_b.size(), 1)
	assert_eq(COMPETITION.decks_b, FRIENDS.decks_b)
	var names_b: Array[String] = []
	var pool_b := FRIENDS.pool_for(ItemRules.DeckModel.MODEL_B)
	for deck: ItemDeck in FRIENDS.decks_b:
		assert_true(deck.is_valid6(ItemRules.DeckModel.MODEL_B), deck.display_name)
		assert_ne(deck.display_name, "")
		assert_false(names_b.has(deck.display_name))
		names_b.append(deck.display_name)
		for item: ItemDef in deck.items6():
			assert_true(pool_b.has(item), "%s: %s in B pool" % [deck.display_name, item.display_name])


func test_model_a_has_at_least_one_stable_and_one_growing_item_per_family() -> void:
	var fresh := ItemDef.new()
	assert_false(fresh.has_strong_form, "default ItemDef without strong form is stable")
	assert_eq(fresh.slot_tier, ItemDef.SlotTier.EITHER)
	for family: int in 3:
		var stable := 0
		var growing := 0
		for item: ItemDef in FRIENDS.items_of(family as ItemDef.Family):
			if item.has_strong_form:
				growing += 1
				assert_not_null(item.strong_version, "%s grows, so it has a strong_version" % item.display_name)
			else:
				stable += 1
		assert_gte(stable, 1, "family %d has at least one stable item" % family)
		assert_gte(growing, 1, "family %d has at least one growing item" % family)


func test_model_a_draws_between_the_two_items_and_stable_never_takes_a_strong_version() -> void:
	# Equilibre A has one growing and one stable item in each family.
	assert_same(FRIENDS.draw_a(ItemDef.Family.ATTACK, 0.1, 0.9, 1, 0.0, EQUILIBRE_A), PROJECTILE)
	assert_same(FRIENDS.draw_a(ItemDef.Family.ATTACK, 0.9, 0.9, 1, 0.0, EQUILIBRE_A), BOMB)
	# Growing item: strong behind, never for the leader.
	assert_same(FRIENDS.draw_a(ItemDef.Family.ATTACK, 0.1, 0.0, 1, 30.0, EQUILIBRE_A), PROJECTILE,
			"leader never gets strong version")
	assert_same(FRIENDS.draw_a(ItemDef.Family.ATTACK, 0.1, 0.0, 8, 30.0, EQUILIBRE_A), PROJECTILE_TRIPLE,
			"growing item upgrades with gap and low 3rd roll")
	assert_same(FRIENDS.draw_a(ItemDef.Family.ATTACK, 0.1, 0.9, 8, 30.0, EQUILIBRE_A), PROJECTILE,
			"high 3rd roll keeps base version")
	# Stable items: always one form even far behind with 3rd roll = 0.
	assert_same(FRIENDS.draw_a(ItemDef.Family.ATTACK, 0.9, 0.0, 8, 30.0, EQUILIBRE_A), BOMB,
			"Bombe is stable in Model A")
	assert_same(FRIENDS.draw_a(ItemDef.Family.DEFENCE, 0.1, 0.0, 8, 30.0, EQUILIBRE_A), TRAP,
			"Piège is stable in Model A")
	assert_same(FRIENDS.draw_a(ItemDef.Family.DEFENCE, 0.9, 0.0, 8, 30.0, EQUILIBRE_A), BALL_TRIPLE,
			"Boule arrière grows in Model A")
	assert_same(FRIENDS.draw_a(ItemDef.Family.BOOST, 0.1, 0.0, 8, 30.0, EQUILIBRE_A), ALL_TERRAIN,
			"Turbo tout-terrain is stable in Model A")
	assert_same(FRIENDS.draw_a(ItemDef.Family.BOOST, 0.9, 0.0, 8, 30.0, EQUILIBRE_A), TURBO_TRIPLE,
			"Turbo grows in Model A")
	# Nuage is stable in Model A (no strong form).
	assert_same(COMPETITION.draw_a(ItemDef.Family.ATTACK, 0.9, 0.0, 8, 30.0, FRIENDS.decks_a[1]), CLOUD,
			"Nuage is stable in Model A")


func test_model_b_slot_tiers_lists_and_validation() -> void:
	assert_eq(PROJECTILE.slot_tier, ItemDef.SlotTier.BASE_ONLY)
	assert_eq(PROJECTILE_TRIPLE.slot_tier, ItemDef.SlotTier.STRONG_ONLY)
	assert_eq(TRAP.slot_tier, ItemDef.SlotTier.EITHER)
	assert_eq(SHIELD.slot_tier, ItemDef.SlotTier.EITHER)
	assert_eq(DASH.slot_tier, ItemDef.SlotTier.EITHER)
	assert_eq(ROCKET.slot_tier, ItemDef.SlotTier.NONE)
	assert_eq(SUPER_ROCKET.slot_tier, ItemDef.SlotTier.STRONG_ONLY)
	assert_eq(STAR.slot_tier, ItemDef.SlotTier.NONE)
	assert_eq(SUPER_STAR.slot_tier, ItemDef.SlotTier.STRONG_ONLY)

	var pool_b := FRIENDS.pool_for(ItemRules.DeckModel.MODEL_B)
	assert_false(pool_b.has(ROCKET), "reduced Rocket is excluded from B")
	assert_true(pool_b.has(SUPER_ROCKET), "full Rocket is in B")

	# Valid when swapping an EITHER item (Piège) into strong defence slot.
	var valid_swap := CLASSIQUE_B.duplicate() as ItemDeck
	valid_swap.defence_1 = WALL
	valid_swap.defence_2 = TRAP
	assert_true(valid_swap.is_valid6(ItemRules.DeckModel.MODEL_B))

	# Invalid if putting a STRONG_ONLY item in base slot or BASE_ONLY in strong slot.
	var bad_base := CLASSIQUE_B.duplicate() as ItemDeck
	bad_base.attack_1 = PROJECTILE_TRIPLE
	bad_base.attack_2 = BOMB_GROSSE
	assert_false(bad_base.is_valid6(ItemRules.DeckModel.MODEL_B))

	var bad_strong := CLASSIQUE_B.duplicate() as ItemDeck
	bad_strong.boost_2 = ALL_TERRAIN
	assert_false(bad_strong.is_valid6(ItemRules.DeckModel.MODEL_B))

	# choices6 respects slot_tier in Model B.
	var full_b := pool_b.duplicate()
	full_b.append_array([SHIELD, DASH, SUPER_STAR])
	assert_false(CLASSIQUE_B.choices6(ItemDeck.Slot6.BOOST_1, full_b, ItemRules.DeckModel.MODEL_B).has(SUPER_ROCKET))
	assert_true(CLASSIQUE_B.choices6(ItemDeck.Slot6.BOOST_2, full_b, ItemRules.DeckModel.MODEL_B).has(SUPER_ROCKET))
	assert_true(CLASSIQUE_B.choices6(ItemDeck.Slot6.BOOST_2, full_b, ItemRules.DeckModel.MODEL_B).has(SUPER_STAR))
	assert_true(CLASSIQUE_B.choices6(ItemDeck.Slot6.DEFENCE_1, full_b, ItemRules.DeckModel.MODEL_B).has(SHIELD))
	assert_true(CLASSIQUE_B.choices6(ItemDeck.Slot6.DEFENCE_2, full_b, ItemRules.DeckModel.MODEL_B).has(SHIELD))


func test_model_b_draws_base_or_strong_slot_from_third_roll_and_never_strong_for_leader() -> void:
	# Leader always gets the base slot regardless of 3rd roll.
	assert_same(FRIENDS.draw_b(ItemDef.Family.ATTACK, 0.5, 0.0, 1, 30.0, CLASSIQUE_B), PROJECTILE)
	assert_same(FRIENDS.draw_b(ItemDef.Family.DEFENCE, 0.5, 0.0, 1, 30.0, CLASSIQUE_B), TRAP)
	assert_same(FRIENDS.draw_b(ItemDef.Family.BOOST, 0.5, 0.0, 1, 30.0, CLASSIQUE_B), TURBO)
	# Behind with low 3rd roll: gets the strong slot item.
	assert_same(FRIENDS.draw_b(ItemDef.Family.ATTACK, 0.5, 0.0, 8, 30.0, CLASSIQUE_B), PROJECTILE_TRIPLE)
	assert_same(FRIENDS.draw_b(ItemDef.Family.DEFENCE, 0.5, 0.0, 8, 30.0, CLASSIQUE_B), BALL_TRIPLE)
	assert_same(FRIENDS.draw_b(ItemDef.Family.BOOST, 0.5, 0.0, 8, 30.0, CLASSIQUE_B), TURBO_TRIPLE)
	# Behind with high 3rd roll: gets the base slot item.
	assert_same(FRIENDS.draw_b(ItemDef.Family.ATTACK, 0.5, 0.9, 8, 30.0, CLASSIQUE_B), PROJECTILE)
	# Averse is usable in all modes including Competition; leader still gets base slot (Nuage).
	assert_same(FRIENDS.draw_b(ItemDef.Family.ATTACK, 0.5, 0.0, 1, 30.0, REMPART_B), CLOUD)
	assert_same(FRIENDS.draw_b(ItemDef.Family.ATTACK, 0.5, 0.0, 8, 30.0, REMPART_B), AVERSE)
	assert_same(COMPETITION.draw_b(ItemDef.Family.ATTACK, 0.5, 0.0, 8, 30.0, REMPART_B), AVERSE)
	assert_same(FRIENDS.draw_b(ItemDef.Family.DEFENCE, 0.5, 0.0, 8, 30.0, REMPART_B), TRAP_GROS)
	assert_true(COMPETITION.pool_for(ItemRules.DeckModel.MODEL_B).has(AVERSE))
	assert_true(FRIENDS.pool_for(ItemRules.DeckModel.MODEL_B).has(SOIN))


func test_model_b_never_substitutes_a_strong_item_for_a_missing_base_item() -> void:
	var rules := ItemRules.new()
	rules.items = [PROJECTILE, PROJECTILE_TRIPLE]
	var deck := CLASSIQUE_B.duplicate() as ItemDeck
	deck.attack_1 = BOMB
	assert_same(rules.draw_b(ItemDef.Family.ATTACK, 0.5, 0.0, 1, 30.0, deck), PROJECTILE)
	rules.items = [PROJECTILE_TRIPLE]
	assert_null(rules.draw_b(ItemDef.Family.ATTACK, 0.5, 0.0, 1, 30.0, deck))
	assert_null(rules.draw_b(ItemDef.Family.ATTACK, 0.5, 0.0, 1, 30.0))


func test_model_b_second_roll_selects_from_the_chosen_tier_without_a_deck() -> void:
	var rules := ItemRules.new()
	rules.items = [PROJECTILE, BOMB]
	assert_same(rules.draw_b(ItemDef.Family.ATTACK, 0.1, 0.0, 1, 30.0), PROJECTILE)
	assert_same(rules.draw_b(ItemDef.Family.ATTACK, 0.9, 0.0, 1, 30.0), BOMB)
	assert_same(rules.draw_b(ItemDef.Family.ATTACK, 0.1, 0.0, 8, 30.0), PROJECTILE_TRIPLE)
	assert_same(rules.draw_b(ItemDef.Family.ATTACK, 0.9, 0.0, 8, 30.0), BOMB_GROSSE)


func test_six_slot_decks_save_and_reload_per_model_without_touching_classic() -> void:
	var path := "user://test_models_save_reglages.cfg"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var decks_c: Array[ItemDeck] = [CLASSIC, null, null, null]
	var decks_a: Array[ItemDeck] = [REMONTEE_A, null, null, null]
	var decks_b: Array[ItemDeck] = [REMPART_B, null, null, null]
	TuningStore.save_decks(decks_c, path, ItemRules.DeckModel.CLASSIC)
	TuningStore.save_decks(decks_a, path, ItemRules.DeckModel.MODEL_A)
	TuningStore.save_decks(decks_b, path, ItemRules.DeckModel.MODEL_B)
	TuningStore.save_deck_model(ItemRules.DeckModel.MODEL_B, path)

	var back_c := TuningStore.load_decks(FRIENDS.items, path, ItemRules.DeckModel.CLASSIC)
	var back_a := TuningStore.load_decks(FRIENDS.items, path, ItemRules.DeckModel.MODEL_A)
	var back_b := TuningStore.load_decks(FRIENDS.pool_for(ItemRules.DeckModel.MODEL_B), path, ItemRules.DeckModel.MODEL_B)
	assert_true(back_c[0].matches(CLASSIC))
	assert_true(back_a[0].matches6(REMONTEE_A))
	assert_eq(back_b[0].items6(), REMPART_B.items6())
	assert_eq(int(TuningStore.load_race(path).get("deck_model", -1)), ItemRules.DeckModel.MODEL_B)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
