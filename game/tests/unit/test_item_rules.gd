extends GutTest
## Items as data (ItemDef) and what a box gives (ItemRules, docs §5.3): the
## family, from the place for a mystery box; the item within the family, by
## weight; the version, strong more often the further behind the leader,
## never for the leader. Two presets of the same rules.

const FRIENDS: ItemRules = preload("res://items/regles/entre_amis.tres")
const COMPETITION: ItemRules = preload("res://items/regles/competition.tres")
const ATTACK := ItemDef.Family.ATTACK
const DEFENCE := ItemDef.Family.DEFENCE
const BOOST := ItemDef.Family.BOOST


func _item(weight: float, name: String = "", family: ItemDef.Family = BOOST) -> ItemDef:
	var item := ItemDef.new()
	item.display_name = name
	item.weight = weight
	item.family = family
	return item


func _by_name(rules: ItemRules) -> Dictionary[String, ItemDef]:
	var found: Dictionary[String, ItemDef] = {}
	for item: ItemDef in rules.items:
		found[item.display_name] = item
	return found


# --- The items ------------------------------------------------------------------

## The bricks `item` is made of, by kind.
func _kinds(item: PowerDef) -> Array[String]:
	var kinds: Array[String] = []
	for effect: PowerEffect in item.effects:
		kinds.append(effect.get_script().get_global_name())
	return kinds


## How long `item` makes grass and sand as fast as the road for its kart
## (a lever brick on itself that a hit ends); 0 when it does not.
func _all_terrain(item: PowerDef) -> float:
	for effect: PowerEffect in item.effects:
		var levers := effect as LeverEffect
		if levers != null and levers.target == RacePowers.Target.SELF and levers.levers.ignore_rough:
			assert_true(levers.ends_on_hit, "%s: a hit ends the all-terrain, like any boost" % item.display_name)
			return levers.duration
	return 0.0


## The six of the prototype, two per family, then those of the lots of
## items (docs §5.3), so far the Rocket, the Rain and the Wall (lot 1).
func test_the_items_of_the_prototype_are_two_per_family_at_least() -> void:
	var by_name := _by_name(FRIENDS)
	assert_eq(by_name.size(), 11)
	for name: String in ["Turbo", "Projectile", "Piège", "Turbo tout-terrain", "Bombe", "Boule arrière", "Fusée",
			"Nuage", "Mur", "Soin", "Averse"]:
		assert_true(by_name.has(name), name)
	var counts := [0, 0, 0]
	for item: ItemDef in FRIENDS.items:
		counts[item.family] += 1
		assert_eq(item.weight, 0.3 if item == by_name["Averse"] else 1.0, item.display_name)
	assert_eq(counts, [4, 4, 3], "Averse is a separate attack and Soin is a defence")
	assert_eq(COMPETITION.items, FRIENDS.items, "both presets hand out the same items")
	for name: String in ["Turbo", "Turbo tout-terrain"]:
		assert_eq(by_name[name].family, BOOST)
		assert_gt(by_name[name].boost_time(), 0.0, "%s: a boost for oneself" % name)
		assert_null(by_name[name].hazard(), "%s: nothing on the track" % name)
	assert_eq(_all_terrain(by_name["Turbo"]), 0.0)
	var all_terrain := by_name["Turbo tout-terrain"]
	assert_eq(_all_terrain(all_terrain), all_terrain.boost_time(), "grass and sand as fast as the road, all its boost long")
	assert_gt(all_terrain.boost_time(), by_name["Turbo"].boost_time(), "and longer")
	var projectile := by_name["Projectile"].hazard()
	assert_eq(by_name["Projectile"].family, ATTACK)
	assert_true(projectile.moves() and projectile.launch == HazardEffect.Launch.AHEAD,
			"attack: sent ahead along the road")
	var top := KartStats.new().max_speed + KartStats.new().boost_speed_bonus
	assert_gt(projectile.speed, top + 5.0, "it catches karts, boosted ones included")
	var bomb := by_name["Bombe"].hazard()
	assert_eq(by_name["Bombe"].family, ATTACK)
	assert_true(bomb.is_thrown() and bomb.explodes() and not bomb.moves() and bomb.launch == HazardEffect.Launch.AHEAD,
			"attack: thrown ahead, it lies where it lands and explodes")
	assert_gt(bomb.lifetime, bomb.flight_time + RacePowers.ARM_TIME + 2.0, "it lies a while before it goes off")
	var flown := bomb.throw_distance - top * (bomb.flight_time + RacePowers.ARM_TIME)
	assert_gt(flown, 0.0, "it lands beyond where its thrower is once it is armed, boosted or not")
	assert_gt(bomb.owner_safe_time * KartStats.new().max_speed, bomb.throw_distance + bomb.blast_radius,
			"its thrower, driving on at full speed, is past it before it can be caught")
	var trap := by_name["Piège"].hazard()
	assert_eq(by_name["Piège"].family, DEFENCE)
	assert_true(not trap.moves() and trap.drops_behind(), "defence: left behind")
	var ball := by_name["Boule arrière"].hazard()
	assert_eq(by_name["Boule arrière"].family, DEFENCE)
	assert_true(ball.moves() and ball.drops_behind() and not ball.explodes(), "defence: runs back along the road")
	assert_lt(ball.speed, projectile.speed, "slow enough to be seen coming")


func test_each_item_is_made_of_existing_bricks_and_used_by_the_bots_at_its_own_moment() -> void:
	var moments: Dictionary[String, PowerDef.BotMoment] = {
		"Turbo": PowerDef.BotMoment.CLEAR_ROAD,
		"Turbo tout-terrain": PowerDef.BotMoment.ROUGH_AHEAD,
		"Projectile": PowerDef.BotMoment.KART_AHEAD,
		"Bombe": PowerDef.BotMoment.KART_AHEAD,
		"Piège": PowerDef.BotMoment.KART_BEHIND,
		"Boule arrière": PowerDef.BotMoment.KART_BEHIND,
	}
	var by_name := _by_name(FRIENDS)
	for name: String in moments:
		var item := by_name[name]
		assert_false(item.effects.is_empty(), name)
		for effect: PowerEffect in item.effects:
			assert_true(effect is BoostEffect or effect is HazardEffect or effect is LeverEffect,
					"%s: the bricks of the socket so far" % name)
		assert_eq(item.bot_moment, moments[name], "%s: when the bots use it" % name)
		assert_eq(item.charge_time, 0.0, "%s: at once" % name)
	assert_eq(_kinds(by_name["Turbo tout-terrain"]), ["BoostEffect", "LeverEffect"] as Array[String],
			"two bricks: a turbo, and the all-terrain lever for as long")
	assert_eq(by_name["Turbo tout-terrain"].bot_wait_max, 30.0, "kept for the shortcut up to about a lap")
	assert_eq(by_name["Turbo"].bot_wait_max, 8.0)


func test_every_item_says_what_it_does_for_the_deck_screen() -> void:
	for item: ItemDef in FRIENDS.items:
		assert_gt(item.description.length(), 20, item.display_name)
		if item.strong_version != null:
			assert_ne(item.strong_version.description, "", item.strong_version.display_name)


func test_each_item_has_a_strong_version_of_its_own_family_and_bricks() -> void:
	for item: ItemDef in FRIENDS.items:
		var strong := item.strong_version as ItemDef
		if strong == null:
			assert_false(item.has_strong_form, item.display_name)
			continue
		assert_ne(strong.display_name, item.display_name, "told apart on screen")
		assert_eq(strong.family, item.family, "%s: help never changes the family" % item.display_name)
		assert_eq(_kinds(strong), _kinds(item), "%s: made of the same bricks" % item.display_name)
		assert_eq(strong.bot_moment, item.bot_moment, "%s: the bots use both alike" % item.display_name)
		if item.hazard() != null:
			assert_eq(strong.hazard().launch, item.hazard().launch)
			assert_eq(strong.hazard().moves(), item.hazard().moves())
			assert_eq(strong.hazard().is_thrown(), item.hazard().is_thrown())
			assert_eq(strong.hazard().explodes(), item.hazard().explodes())
		assert_eq(_all_terrain(strong) > 0.0, _all_terrain(item) > 0.0)
		assert_null(strong.strong_version, "a strong version has none of its own")
		assert_false(FRIENDS.items.has(strong), "it only comes as a strong version")
		assert_true(FRIENDS.is_strong(strong))
		assert_false(FRIENDS.is_strong(item))


func test_the_strong_versions_of_the_new_items_are_big_bomb_triple_ball_and_super_all_terrain() -> void:
	var by_name := _by_name(FRIENDS)
	var bomb := by_name["Bombe"]
	assert_eq(bomb.strong_version.display_name, "Grosse bombe")
	assert_eq(bomb.strong_version.uses, 1)
	var big := bomb.strong_version.hazard()
	assert_almost_eq(big.blast_radius, bomb.hazard().blast_radius * 1.5, 0.001, "half as wide again")
	for field: String in ["throw_distance", "flight_time", "lifetime", "radius", "hit_time", "owner_safe_time"]:
		assert_eq(big.get(field), bomb.hazard().get(field), "the same bomb otherwise: " + field)
	var ball := by_name["Boule arrière"]
	assert_eq(ball.strong_version.display_name, "Triple boule arrière")
	assert_eq(ball.strong_version.uses, 3)
	for field: String in ["speed", "lifetime", "radius", "hit_time"]:
		assert_eq(ball.strong_version.hazard().get(field), ball.hazard().get(field), "three balls like the one: " + field)
	var all_terrain := by_name["Turbo tout-terrain"]
	var super_one := all_terrain.strong_version
	assert_eq(super_one.display_name, "Super tout-terrain")
	assert_eq(super_one.uses, 1)
	assert_gt(super_one.boost_time(), all_terrain.boost_time() * 1.5, "much longer")
	assert_eq(_all_terrain(super_one), super_one.boost_time(), "all-terrain all its boost long")


func test_the_strong_versions_are_triple_projectile_big_trap_and_triple_turbo() -> void:
	var by_name := _by_name(FRIENDS)
	var turbo := by_name["Turbo"]
	assert_eq(turbo.strong_version.display_name, "Triple turbo")
	assert_eq(turbo.strong_version.uses, 3)
	assert_eq(turbo.strong_version.boost_time(), turbo.boost_time(), "three turbos like the one")
	var projectile := by_name["Projectile"]
	assert_eq(projectile.strong_version.display_name, "Triple projectile")
	assert_eq(projectile.strong_version.uses, 3)
	assert_eq(projectile.strong_version.hazard().speed, projectile.hazard().speed)
	assert_eq(projectile.strong_version.hazard().radius, projectile.hazard().radius)
	var trap := by_name["Piège"]
	assert_eq(trap.strong_version.display_name, "Gros piège")
	assert_eq(trap.strong_version.uses, 1)
	assert_almost_eq(trap.strong_version.hazard().radius, trap.hazard().radius * 2.0, 0.001, "twice as wide")
	assert_eq(trap.strong_version.hazard().hit_time, trap.hazard().hit_time, "the hit lasts as long")


# --- Families by place -------------------------------------------------------------

func test_the_leader_the_middle_and_the_last_get_their_own_weights() -> void:
	assert_eq(FRIENDS.family_weights(1, 8), Vector3(15.0, 70.0, 15.0), "leader: mostly defence")
	assert_eq(FRIENDS.family_weights(5, 9), Vector3(50.0, 25.0, 25.0), "middle: mostly attack")
	assert_eq(FRIENDS.family_weights(8, 8), Vector3(35.0, 10.0, 55.0), "last: mostly boost")
	assert_eq(FRIENDS.family_weights(1, 1), Vector3(15.0, 70.0, 15.0), "alone: the leader")


func test_places_in_between_mix_the_two_nearest() -> void:
	var second := FRIENDS.family_weights(2, 8)
	# 2nd of 8: 1/7 of the way back, 2/7 of the way from the leader to the middle.
	assert_almost_eq(second.x, lerpf(15.0, 50.0, 2.0 / 7.0), 0.001)
	assert_almost_eq(second.y, lerpf(70.0, 25.0, 2.0 / 7.0), 0.001)
	var seventh := FRIENDS.family_weights(7, 8)
	assert_almost_eq(seventh.z, lerpf(25.0, 55.0, 5.0 / 7.0), 0.001)
	var previous := -INF
	for place: int in range(1, 9):
		var boost := FRIENDS.family_weights(place, 8).z
		assert_gte(boost, previous, "more boosts the further back")
		previous = boost


func test_each_family_gets_a_share_of_the_draw_as_wide_as_its_weight() -> void:
	var weights := Vector3(1.0, 2.0, 1.0)
	assert_eq(ItemRules.pick_family(weights, 0.0), ATTACK)
	assert_eq(ItemRules.pick_family(weights, 0.249), ATTACK)
	assert_eq(ItemRules.pick_family(weights, 0.251), DEFENCE)
	assert_eq(ItemRules.pick_family(weights, 0.749), DEFENCE)
	assert_eq(ItemRules.pick_family(weights, 0.751), BOOST)
	assert_eq(ItemRules.pick_family(weights, 0.999), BOOST)
	assert_eq(ItemRules.pick_family(Vector3(0.0, 1.0, 0.0), 0.999), DEFENCE, "weightless families never come")
	assert_eq(ItemRules.pick_family(Vector3.ZERO, 0.5), BOOST, "no weight at all: a boost")


func test_mystery_boxes_lean_with_the_place_but_never_force_a_family() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for place: int in [1, 8]:
		var counts := [0, 0, 0]
		for i: int in 4000:
			counts[ItemRules.pick_family(FRIENDS.family_weights(place, 8), rng.randf())] += 1
		var expected := FRIENDS.family_weights(place, 8) / 100.0
		for family: int in 3:
			assert_almost_eq(counts[family] / 4000.0, expected[family], 0.03,
					"place %d, family %d" % [place, family])
			assert_gt(counts[family], 0, "every family can come")


# --- Strong versions ---------------------------------------------------------------

func test_the_chance_of_a_strong_version_grows_with_the_gap_to_the_leader() -> void:
	assert_eq(FRIENDS.strong_chance_at(2, 0.0), 0.0, "right behind the leader: none")
	assert_almost_eq(FRIENDS.strong_chance_at(4, 3.0), 0.25, 0.001, "half the full gap: half the chance")
	assert_almost_eq(FRIENDS.strong_chance_at(8, 6.0), 0.5, 0.001)
	assert_almost_eq(FRIENDS.strong_chance_at(8, 40.0), 0.5, 0.001, "never more than the ceiling")
	assert_eq(FRIENDS.strong_chance_at(1, 40.0), 0.0, "never for the leader")


func test_the_two_presets_differ_by_how_much_they_help() -> void:
	assert_eq(FRIENDS.display_name, "Entre amis")
	assert_eq(COMPETITION.display_name, "Compétition")
	assert_ne(FRIENDS.description, "")
	assert_ne(COMPETITION.description, "")
	assert_eq(COMPETITION.items, FRIENDS.items, "the same items")
	assert_almost_eq(FRIENDS.strong_chance_at(8, 100.0), 0.5, 0.001, "friends: up to one in two")
	assert_almost_eq(COMPETITION.strong_chance_at(8, 100.0), 0.15, 0.001, "competition: up to 15 %")
	assert_almost_eq(COMPETITION.strong_chance_at(8, 8.0), 0.15, 0.001)
	for gap: float in [0.5, 2.0, 5.0, 10.0]:
		assert_lt(COMPETITION.strong_chance_at(5, gap), FRIENDS.strong_chance_at(5, gap), "less help at %.1f s" % gap)


func test_a_box_gives_the_strong_version_only_under_its_chance() -> void:
	var trap := _by_name(FRIENDS)["Piège"]
	# 7th, 3 s behind: a chance of 0.25. The trap is the first defence draw.
	assert_same(FRIENDS.draw(DEFENCE, 0.1, 0.24, 7, 3.0), trap.strong_version)
	assert_same(FRIENDS.draw(DEFENCE, 0.1, 0.26, 7, 3.0), trap)
	assert_same(FRIENDS.draw(DEFENCE, 0.1, 0.0, 1, 30.0), trap, "the leader never")


func test_help_changes_the_strength_never_the_family() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i: int in 500:
		var family := rng.randi_range(0, 2) as ItemDef.Family
		var gap := rng.randf_range(0.0, 30.0)
		var item := FRIENDS.draw(family, rng.randf(), rng.randf(), rng.randi_range(1, 8), gap)
		assert_eq(item.family, family)


func test_far_behind_about_half_the_items_are_strong_among_friends() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var strong := 0
	for i: int in 2000:
		if FRIENDS.is_strong(FRIENDS.draw(BOOST, rng.randf(), rng.randf(), 8, 20.0)):
			strong += 1
	assert_almost_eq(strong / 2000.0, 0.5, 0.04)


# --- The item within a family ------------------------------------------------------

func test_within_a_family_each_item_gets_a_share_as_wide_as_its_weight() -> void:
	var rules := ItemRules.new()
	var light := _item(1.0, "a", ATTACK)
	var heavy := _item(3.0, "b", ATTACK)
	var other := _item(5.0, "c", DEFENCE)
	rules.items.assign([light, other, heavy])
	assert_same(rules.draw(ATTACK, 0.0, 0.9, 1, 0.0), light)
	assert_same(rules.draw(ATTACK, 0.249, 0.9, 1, 0.0), light)
	assert_same(rules.draw(ATTACK, 0.251, 0.9, 1, 0.0), heavy)
	assert_same(rules.draw(ATTACK, 0.999, 0.9, 1, 0.0), heavy)
	assert_same(rules.draw(DEFENCE, 0.5, 0.9, 1, 0.0), other)


func test_a_family_without_items_falls_back_on_every_item() -> void:
	var rules := ItemRules.new()
	var only := _item(1.0, "seul", ATTACK)
	rules.items.assign([only])
	assert_same(rules.draw(BOOST, 0.5, 0.5, 4, 10.0), only, "a box always gives something")


func test_another_item_joins_the_draw_of_its_family_with_data_only() -> void:
	# Another attack item, with a strong version, all of it data.
	var slow := _item(1.0, "Projectile lent", ATTACK)
	var shot := HazardEffect.new()
	shot.speed = 30.0
	slow.effects = [shot]
	slow.bot_moment = PowerDef.BotMoment.KART_AHEAD
	var strong := slow.duplicate() as ItemDef
	strong.display_name = "Triple projectile lent"
	strong.uses = 3
	slow.strong_version = strong
	var rules := FRIENDS.duplicate() as ItemRules
	rules.items = FRIENDS.items.duplicate()
	rules.items.append(slow)
	assert_eq(rules.items_of(ATTACK).size(), 5)
	var seen: Dictionary[String, int] = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i: int in 600:
		var item := rules.draw(ATTACK, rng.randf(), rng.randf(), 8, 20.0)
		seen[item.display_name] = seen.get(item.display_name, 0) + 1
	for name: String in ["Projectile", "Triple projectile", "Bombe", "Grosse bombe", "Nuage",
			"Projectile lent", "Triple projectile lent"]:
		assert_gt(seen.get(name, 0), 45, name)
	assert_gt(seen.get("Averse", 0), 0)
	assert_eq(seen.size(), 8, "nothing from another family")


func test_draws_among_every_item_follow_the_weights_and_skip_weightless_items() -> void:
	var rules := ItemRules.new()
	var never := _item(0.0, "jamais")
	rules.items.assign([_item(1.0, "a"), never, _item(2.0, "b")])
	var counts: Dictionary[String, int] = {"a": 0, "b": 0, "jamais": 0}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i: int in 3000:
		counts[rules.pick(rng.randf()).display_name] += 1
	assert_eq(counts["jamais"], 0)
	assert_almost_eq(float(counts["b"]) / counts["a"], 2.0, 0.25)


func test_no_items_or_no_weight_draw_nothing() -> void:
	var rules := ItemRules.new()
	assert_null(rules.pick(0.5))
	assert_null(rules.draw(ATTACK, 0.5, 0.5, 3, 5.0))
	rules.items.assign([_item(0.0)])
	assert_null(rules.pick(0.5))
