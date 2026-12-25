extends GutTest
## The all-terrain lever (KartLevers.ignore_rough, set by an effect lasting
## on the kart: the all-terrain turbo item): while it lasts, grass and sand
## slow the kart no more than the road; once it ends, they do again. It is
## apart from the boost, and a hit takes it away like any boost. The
## referee counts effects down (RacePowers): here they are put on the kart
## and ended by hand.

const Track := preload("res://tests/support/track_builder.gd")
const Lab := preload("res://tests/support/driving_lab.gd")

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	Track.ground(_world, Track.GRASS)
	await wait_physics_frames(2)


## A kart at full speed on the grass, heading toward -Z, `aside` metres to
## the side (karts here do not touch each other).
func _kart_at_speed(aside: float = 0.0) -> Kart:
	var kart := Lab.spawn(_world, Vector3(aside, 0.0, 0.0))
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(4.0))
	return kart


## The all-terrain lever lasting on `kart`, as the all-terrain turbo puts it
## there; `ends_on_hit` as that turbo's.
func _all_terrain(kart: Kart, seconds: float, ends_on_hit: bool = true) -> RunningEffect:
	var lever := LeverEffect.new()
	lever.levers = KartLevers.new()
	lever.levers.ignore_rough = true
	lever.ends_on_hit = ends_on_hit
	var running := RunningEffect.create(RunningEffect.Kind.LASTING, null, lever, Simulation.ticks(seconds), -1)
	kart.add_effect(running)
	return running


func test_on_grass_an_all_terrain_boost_reaches_the_road_top_speed_and_a_plain_one_does_not() -> void:
	var stats := KartStats.new()
	var plain := _kart_at_speed(-10.0)
	var all_terrain := _kart_at_speed(10.0)
	assert_lt(plain.get_forward_speed(), stats.max_speed * Track.GRASS.speed_factor + 0.1, "slow on grass")
	plain.add_boost(Simulation.ticks(2.0))
	all_terrain.add_boost(Simulation.ticks(2.0))
	_all_terrain(all_terrain, 2.0)
	assert_false(plain.is_all_terrain())
	assert_true(all_terrain.is_all_terrain())
	assert_true(all_terrain.levers().ignore_rough, "a lever the kart reads")
	Lab.run(plain, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(1.5))
	Lab.run(all_terrain, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(1.5))
	var top := stats.max_speed + stats.boost_speed_bonus
	assert_almost_eq(all_terrain.get_forward_speed(), top, 0.5, "all-terrain: as fast as a boost on the road")
	assert_almost_eq(plain.get_forward_speed(), stats.max_speed * Track.GRASS.speed_factor + stats.boost_speed_bonus,
			1.0, "a plain boost: still held back by the grass")


func test_once_over_the_grass_slows_the_kart_again() -> void:
	var kart := _kart_at_speed()
	var grass_speed := kart.get_forward_speed()
	kart.add_boost(Simulation.ticks(1.0))
	var running := _all_terrain(kart, 1.0)
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(1.0))
	assert_gt(kart.get_forward_speed(), grass_speed + 10.0, "fast while it lasted")
	kart.remove_effect(running)
	assert_false(kart.is_all_terrain(), "over")
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(3.0))
	assert_almost_eq(kart.get_forward_speed(), grass_speed, 0.5, "back to grass speed")


func test_without_a_boost_the_all_terrain_gives_the_road_speed_on_grass_and_no_more() -> void:
	var stats := KartStats.new()
	var kart := _kart_at_speed()
	_all_terrain(kart, 3.0)
	Lab.run(kart, KartInput.create(1.0, 0.0, 0.0), Simulation.ticks(3.0))
	assert_false(kart.is_boosting(), "the lever is no boost")
	assert_almost_eq(kart.get_forward_speed(), stats.max_speed, 0.5, "the road's top speed, on grass")


func test_a_hit_takes_the_all_terrain_boost_away() -> void:
	var kart := _kart_at_speed()
	kart.add_boost(Simulation.ticks(2.0))
	_all_terrain(kart, 2.0)
	var lasting := _all_terrain(kart, 2.0, false)
	kart.spin_out(Simulation.ticks(0.5))
	assert_false(kart.is_boosting())
	assert_eq(kart.state.effects, [lasting] as Array[RunningEffect], "gone with the hit, unless it is one a hit does not end")
	kart.remove_effect(lasting)
	assert_false(kart.is_all_terrain())
	kart.add_boost(Simulation.ticks(1.0))
	assert_false(kart.is_boosting(), "no boost while spinning out")
