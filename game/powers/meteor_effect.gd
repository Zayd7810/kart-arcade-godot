class_name MeteorEffect
extends HazardEffect
## Meteor shower brick (docs §5.3, "Pluie de météores"): places several
## warning circles on the road ahead of the launcher, deterministically (no
## RNG) from the karts ahead and a fallback spread along the road. After
## `fall_time`, a meteor strikes each circle from above and explodes
## (RacePowers.strike), spinning out every kart inside `blast_radius` at
## impact.

const FALLBACK_LANES: Array[float] = [-0.85, 0.85, 0.0, -0.5, 0.5]

## Number of warning circles and falling meteors spawned per activation.
@export_range(1, 12) var count: int = 5
## Warning duration on the road while the meteor falls from above.
@export_range(0.2, 5.0, 0.05) var fall_time: float = 1.2
## Height above the road from which each meteor drops.
@export_range(5.0, 60.0, 1.0) var fall_height: float = 26.0
## Fallback zone ahead of the launcher when fewer than `count` karts are ahead.
@export_range(5.0, 120.0, 1.0) var zone_start: float = 25.0
@export_range(15.0, 200.0, 1.0) var zone_end: float = 95.0
## Longitudinal window ahead of the launcher for targeting karts.
@export_range(5.0, 120.0, 1.0) var target_min: float = 8.0
@export_range(15.0, 200.0, 1.0) var target_max: float = 95.0
## Maximum forward lead when predicting where a target kart will be at impact.
@export_range(0.0, 60.0, 1.0) var max_lead: float = 35.0


func can_start(powers: RacePowers, _index: int) -> bool:
	return powers.race != null and powers.race.track != null


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	if powers.race == null or powers.race.track == null:
		return
	for spot: PackedFloat64Array in circle_spots(powers, index):
		powers.add_meteor(self, power, index, spot[0], int(spot[1]), spot[2])


## True when at least two unprotected karts are ahead in the targeting window.
func good_shot(powers: RacePowers, index: int) -> bool:
	var available := 0
	for other: int in targets_ahead(powers, index):
		if not powers.is_protected(other, index) and not powers.passes(other, null):
			available += 1
			if available >= 2:
				return true
	return false


## Slot indices of karts still racing ahead of `index` on the same way within
## [target_min, target_max], sorted nearest first.
func targets_ahead(powers: RacePowers, index: int) -> Array[int]:
	var race := powers.race
	if race == null or race.track == null:
		return []
	var path := race.track.path
	var length := path.total_length
	var along := race.track_distance(index)
	var route := race.track_route(index)
	var stretch := path.stretch_at(along, route)
	var pairs: Array[Vector2] = []
	for other: int in race.karts.size():
		if other == index or (race.progress != null and race.progress.is_out(other)):
			continue
		var other_along := race.track_distance(other)
		var other_route := race.track_route(other)
		if not same_way(path, along, route, other_along, other_route):
			continue
		var gap := fposmod(other_along - along, length) * stretch
		if gap < target_min or gap > target_max:
			continue
		pairs.append(Vector2(gap, float(other)))
	pairs.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.x < b.x if not is_equal_approx(a.x, b.x) else a.y < b.y)
	var found: Array[int] = []
	for pair: Vector2 in pairs:
		found.append(int(pair.y))
	return found


## Deterministic circle placements ([along, route, offset]) for `index`:
## first predicted along the road for karts ahead, then spread evenly over
## [zone_start, zone_end] ahead of `index`.
func circle_spots(powers: RacePowers, index: int) -> Array[PackedFloat64Array]:
	var race := powers.race
	var path := race.track.path
	var length := path.total_length
	var along := race.track_distance(index)
	var route := race.track_route(index)
	var road_half := race.track.definition.road_width * 0.5
	var limit := maxf(road_half - blast_radius, 0.0)
	var spots: Array[PackedFloat64Array] = []
	for other: int in targets_ahead(powers, index):
		if spots.size() >= count:
			break
		var kart := race.karts[other]
		var other_along := race.track_distance(other)
		var other_route := race.track_route(other)
		var other_stretch := path.stretch_at(other_along, other_route)
		var lead := minf(maxf(kart.get_forward_speed(), 0.0) * fall_time, max_lead)
		var c_along := fposmod(other_along + lead / other_stretch, length)
		var c_route := other_route if path.on_branch(c_along, other_route) else 0
		var c_offset := clampf(path.lateral_offset(kart.state.transform.origin, other_along, other_route),
				-limit, limit)
		if _overlaps_existing(spots, path, c_along, c_route, c_offset):
			continue
		spots.append(PackedFloat64Array([c_along, float(c_route), c_offset]))
	var remaining := count - spots.size()
	for k: int in remaining:
		var frac := 0.5 if remaining == 1 else float(k) / float(remaining - 1)
		var ahead_dist := lerpf(zone_start, zone_end, frac)
		var c_along := fposmod(along + ahead_dist / path.stretch_at(along, route), length)
		var c_route := route if path.on_branch(c_along, route) else 0
		var c_offset := clampf(FALLBACK_LANES[k % FALLBACK_LANES.size()] * limit, -limit, limit)
		if _overlaps_existing(spots, path, c_along, c_route, c_offset):
			c_offset = -c_offset if absf(c_offset) > 0.5 else limit * 0.75
		spots.append(PackedFloat64Array([c_along, float(c_route), c_offset]))
	return spots


static func same_way(path: TrackPath, along: float, route: int, other_along: float, other_route: int) -> bool:
	var way := route if path.on_branch(along, route) else 0
	var other_way := other_route if path.on_branch(other_along, other_route) else 0
	if way == other_way:
		return true
	if way == 0:
		return not path.on_branch(along, other_way)
	if other_way == 0:
		return not path.on_branch(other_along, way)
	return false


func _overlaps_existing(spots: Array[PackedFloat64Array], path: TrackPath,
		along: float, route: int, offset: float) -> bool:
	var clearance := blast_radius * 0.8
	for existing: PackedFloat64Array in spots:
		if int(existing[1]) != route:
			continue
		var gap := absf(wrapf(existing[0] - along, -path.total_length * 0.5, path.total_length * 0.5)) \
				* path.stretch_at(along, route)
		if gap < clearance and absf(existing[2] - offset) < clearance:
			return true
	return false
