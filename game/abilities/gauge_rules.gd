class_name GaugeRules
extends Resource
## How the ulti gauge fills (docs §5.3, "Ulti"), from empty (0) to full (1):
## with the race time, the driving (mini-turbos, karts passed, karts hit)
## and the mishaps (hit, put back on the road, passed by another kart).
## Time alone
## fills about 60 % of it over a race of about 80 s; the driving and the
## mishaps fill as much again, so that a kart has its ulti about once a
## race, twice only now and then, never three times. Defaults set with
## races of bots (Moyen, 8 karts, 6 seeds, 30/10): first gauge full at 43 s
## on average (the middle of lap 2), 7 karts out of 48 with two ultis, none
## with three. A kart passed counts once a lap only (for the one passing and
## for the one passed), so that swapping places back and forth fills
## nothing more. Nothing fills the gauge once the kart has finished, nor,
## while its ulti is under way, but what that ulti earns: the karts it hits
## (a trail of traps, a projectile sent back) and the karts passed (a
## super-boost), so that an ulti well used pays a little.
## Set in each preset of the rules (ItemRules.gauge), tuned in the settings
## menu. Shares of the gauge.

@export_group("Time")
## Every second of race.
@export_range(0.0, 0.05, 0.0005) var per_second: float = 0.0075

@export_group("Driving")
## A mini-turbo of each level (blue, orange, purple).
@export_range(0.0, 0.2, 0.005) var mini_turbo_1: float = 0.03
@export_range(0.0, 0.2, 0.005) var mini_turbo_2: float = 0.06
@export_range(0.0, 0.2, 0.005) var mini_turbo_3: float = 0.09
## Passing a kart.
@export_range(0.0, 0.2, 0.005) var passing: float = 0.06
## Hitting another kart with an item or an ulti (each kart hit), well
## below what the kart hit gets, so that it still catches up.
@export_range(0.0, 0.2, 0.005) var landing: float = 0.04

@export_group("Mishaps")
## Hit by an item or an ulti (a spin-out, a blast).
@export_range(0.0, 0.5, 0.005) var hit: float = 0.15
## Put back on the road after a fall or a long way off it.
@export_range(0.0, 0.5, 0.005) var put_back: float = 0.1
## Passed by a kart.
@export_range(0.0, 0.2, 0.005) var passed: float = 0.03


## What a mini-turbo of `level` (1 to 3) gives.
func mini_turbo(level: int) -> float:
	match level:
		1:
			return mini_turbo_1
		2:
			return mini_turbo_2
		3:
			return mini_turbo_3
	return 0.0
