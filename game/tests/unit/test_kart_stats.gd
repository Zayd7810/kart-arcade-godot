extends GutTest
## Kart and surface data files (docs §4.2).


func test_balanced_kart_file_loads_on_top_of_the_script_defaults() -> void:
	var stats := load("res://kart/stats/equilibre.tres") as KartStats
	assert_not_null(stats, "equilibre.tres is a KartStats")
	assert_eq(stats.display_name, "Équilibré")
	assert_gt(stats.max_speed, stats.drift_min_speed, "drifting is possible below top speed")


func test_drift_levels_follow_the_charge_thresholds() -> void:
	var stats := KartStats.new()
	assert_eq(stats.drift_level_for(0.0), 0)
	assert_eq(stats.drift_level_for(stats.drift_level_1_charge - 0.01), 0)
	assert_eq(stats.drift_level_for(stats.drift_level_1_charge), 1)
	assert_eq(stats.drift_level_for(stats.drift_level_2_charge), 2)
	assert_eq(stats.drift_level_for(stats.drift_level_3_charge + 5.0), 3)


func test_only_a_charged_drift_gives_a_mini_turbo() -> void:
	var stats := KartStats.new()
	assert_eq(stats.mini_turbo_duration(0), 0.0)
	assert_eq(stats.mini_turbo_duration(1), stats.mini_turbo_1_duration)
	assert_eq(stats.mini_turbo_duration(2), stats.mini_turbo_2_duration)
	assert_eq(stats.mini_turbo_duration(3), stats.mini_turbo_3_duration)
	assert_lt(stats.mini_turbo_1_duration, stats.mini_turbo_2_duration)
	assert_lt(stats.mini_turbo_2_duration, stats.mini_turbo_3_duration)


func test_surface_files_load() -> void:
	var road := load("res://tracks/surfaces/route.tres") as SurfaceDef
	var grass := load("res://tracks/surfaces/herbe.tres") as SurfaceDef
	var booster := load("res://tracks/surfaces/booster.tres") as SurfaceDef
	assert_eq(road.speed_factor, 1.0, "road changes nothing")
	assert_eq(road.boost_duration, 0.0)
	assert_lt(grass.speed_factor, 1.0, "grass is slower")
	assert_gt(booster.boost_duration, 0.0, "the booster boosts")


func test_ticks_round_durations_to_the_nearest_tick() -> void:
	assert_eq(Simulation.ticks(0.25), 15)
	assert_eq(Simulation.ticks(1.0), Simulation.TICK_RATE)
	assert_eq(Simulation.ticks(0.0), 0)
