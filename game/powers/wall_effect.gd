class_name WallEffect
extends PowerEffect
## Solid obstacle brick (docs §5.3, the Wall of lot 1): a wall put on the
## track by the socket (RacePowers.add_wall), a carrier of its own. It
## stands across part of the road (width_share of it, never all of it),
## `thickness` along it, just behind the kart that used the power, centred
## on that kart's place across the road but kept on the road. Every kart
## butts against it, its owner too, worked out by the socket itself like
## the pendulum (RacePowers.bump_walls), never by the physics engine: a
## kart cannot go through it. A kart that runs into it (a choc) goes
## through the gate (RacePowers.strike: a shield stops it, an untouchable
## kart passes) and, if it lands, keeps speed_kept of its speed, turned
## along the wall, toward its nearer end when it came straight at it,
## fast enough to slide past that end (never faster than it came); no
## spin-out; otherwise it keeps all its speed, turned so. A hazard
## running along the road that touches it stops there (one with a blast
## explodes). It lasts `duration`, or until `hits` chocs, karts and hazards
## alike. Its variants are files: wider, longer-lasting...
## Times in seconds, distances in metres.

## Share of the road's width it stands across (centred on the kart, kept
## on the road): never the whole road.
@export_range(0.1, 0.9, 0.01) var width_share: float = 0.33
## Along the road.
@export_range(0.2, 5.0, 0.1) var thickness: float = 1.0
## Above the road: a kart flying higher goes over it.
@export_range(0.3, 5.0, 0.1) var height: float = 1.2
## How long it stands.
@export_range(0.5, 60.0, 0.5) var duration: float = 10.0
## Chocs (karts running into it, hazards stopped) it takes before it is gone.
@export_range(1, 20) var hits: int = 3
## Share of its speed a kart that runs into it keeps.
@export_range(0.0, 1.0, 0.01) var speed_kept: float = 0.4


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.add_wall(self, power, index)


## The socket slows the kart itself once the choc went through the gate
## (RacePowers.bump_walls): it alone knows which way the wall faced it.
func land(_powers: RacePowers, _victim: int, _source: int, _power: PowerDef) -> void:
	pass
