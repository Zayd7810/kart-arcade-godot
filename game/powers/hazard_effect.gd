class_name HazardEffect
extends PowerEffect
## Danger brick (docs §5.3): a hazard put on the track (RacePowers), sent
## ahead of the kart, dropped behind it or left where it is, or thrown that
## way in an arc to land further along the road (a bomb); with a speed it
## then runs along the road (a projectile), without one it stays where it
## lies (a trap). The first kart it touches spins out; one with a blast
## explodes instead, when a kart touches it or when its time is over, and
## spins out every kart within reach. Every kart it reaches goes through the
## gate (RacePowers.strike): its owner is safe from it for a moment.
## Times in seconds, distances in metres, speeds in m/s.

## Where it goes on the track, from the kart.
enum Launch { AHEAD, BEHIND, HERE }

@export var launch := Launch.AHEAD
## Along the road, forward when sent ahead, backward when dropped behind;
## 0 for a hazard that stays where it lies.
@export_range(0.0, 80.0, 0.5) var speed: float = 0.0
## Gone after this long (counted from its launch), if it has not hit
## anything; one with a blast explodes then (0: at once).
@export_range(0.0, 120.0, 0.05) var lifetime: float = 30.0
## Size of the hazard (its reach from its centre).
@export_range(0.1, 3.0, 0.05) var radius: float = 0.6
## How long a kart hit by it spins out.
@export_range(0.1, 5.0, 0.05) var hit_time: float = 1.0
## The kart that put it on the track cannot touch it this long, nor be
## caught in its blast.
@export_range(0.0, 10.0, 0.1) var owner_safe_time: float = 1.0
## Thrown in an arc: it lands this far along the road, flight_time later,
## touching nothing on the way, and lies there harmless a moment more
## (RacePowers.ARM_TIME). 0: put on the track at once.
@export_range(0.0, 100.0, 0.5) var throw_distance: float = 0.0
@export_range(0.1, 3.0, 0.05) var flight_time: float = 0.8
## Explodes when it hits a kart, or when its lifetime is over, and spins
## out every kart within this reach of its centre; 0: it only hits the
## kart that touches it.
@export_range(0.0, 8.0, 0.1) var blast_radius: float = 0.0
## An existing power whose bricks land on contact instead of the usual spin.
@export var contact_power: PowerDef


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.launch(index, self, power)


func fire_aimed_back(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.launch_back(index, self, power)


func land(powers: RacePowers, victim: int, source: int, _power: PowerDef) -> void:
	if contact_power == null:
		powers.spin_kart(victim, Simulation.ticks(hit_time))
	else:
		for effect: PowerEffect in contact_power.effects:
			effect.land(powers, victim, source, contact_power)


func drops_behind() -> bool:
	return launch == Launch.BEHIND


## Runs along the road, rather than staying put.
func moves() -> bool:
	return speed > 0.0


## Thrown in an arc, it lands further along the road.
func is_thrown() -> bool:
	return throw_distance > 0.0


func explodes() -> bool:
	return blast_radius > 0.0


## How far from its centre it can hit a kart, by touch or blast.
func reach() -> float:
	return maxf(radius, blast_radius)
