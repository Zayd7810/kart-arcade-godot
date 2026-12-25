class_name CloudEffect
extends PowerEffect
## Weather brick (docs §5.3, the Rain of lot 1): a rain cloud put on the
## track by the socket (RacePowers.add_cloud), a carrier of its own. Aimed
## at the kart just ahead (target), it lies over a stretch of road ahead of
## that kart, as long as `length`, as wide as width_share of the road,
## centred on the kart's place across it, for `duration`; aimed at every
## kart ahead and over_kart, it hangs over each of them instead, no way
## round it (a strong version). It first forms for form_time, its shadow on
## the ground, and wets nothing: the kart aimed at may go round it, on the
## other half of the road, or lift off. Then a kart under it goes through
## the gate once (RacePowers.strike: a shield stops it), and slides (these
## levers: grip) while it stays under, and wet_after more. Sliding is no
## hit: nothing for the gauges (counts_as_hit()). The kart that sent it is
## never wet by it; with nobody to aim at, the cloud forms ahead of that
## kart, for those behind.
## Its variants are files: longer, wider, over every kart ahead...
## Times in seconds, distances in metres.

## Who it is aimed at: the kart just ahead (RacePowers.Target.NEXT_AHEAD),
## every kart ahead (AHEAD)...
@export var target := RacePowers.Target.NEXT_AHEAD
## Covers the entire circuit: affects every racing kart other than the launcher.
@export var whole_track: bool = false
## Hangs over each kart it is aimed at, rather than lying over the road
## ahead of it: no way round it.
@export var over_kart: bool = false
## Lying over the road: how long a stretch, and what share of the road's
## width (centred on the kart aimed at, kept on the road).
@export_range(5.0, 100.0, 0.5) var length: float = 30.0
@export_range(0.1, 1.0, 0.05) var width_share: float = 0.5
## Its near end this long ahead of the kart aimed at, at that kart's speed,
## and at least lead_min.
@export_range(0.0, 3.0, 0.05) var lead_time: float = 1.0
@export_range(0.0, 50.0, 0.5) var lead_min: float = 8.0
## Forms this long (shadow, no rain) before it wets anything.
@export_range(0.0, 3.0, 0.05) var form_time: float = 1.0
## Wets for this long once formed.
@export_range(0.5, 30.0, 0.1) var duration: float = 8.0
## A kart out from under it slides this much longer.
@export_range(0.0, 3.0, 0.05) var wet_after: float = 0.5
## What a wet kart gets: a slippery road (grip).
@export var levers: KartLevers


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	if whole_track:
		powers.add_cloud(self, power, index, -1)
		return
	var aimed := powers.targets(index, target)
	if aimed.is_empty() and not over_kart:
		aimed.append(index)
	for victim: int in aimed:
		powers.add_cloud(self, power, index, victim)


func land(powers: RacePowers, victim: int, source: int, power: PowerDef) -> void:
	powers.wet(victim, power, self, source)


func kart_levers() -> KartLevers:
	return levers


func counts_as_hit() -> bool:
	return false
