class_name TrackObstacle
extends Resource
## A pendulum over the road (TrackDef.obstacles): a ball on a chain hung from
## a gantry across the road, swinging from one side to the other. Where it
## is depends on the tick alone (race tick, RaceManager.tick), so a race run
## again, or replayed, meets the same pendulum, and bots can tell where it
## will be. It knocks karts aside (ObstacleContacts), worked out by the
## simulation itself, not by the physics engine.
##
## Its pivot stands `pivot_height` above the centre line, `distance` metres
## along the loop; it swings across the road, in the upright plane through
## the road's right (seen from above). The ball rises toward the ends of its
## swing: a long chain keeps it low across the whole road.

## Name shown on the track plan.
@export var label: String = "Pendule"
## Told to the kart it hits.
@export var hit_message: String = "Touché par le pendule !"
## Metres along the loop (never on a fork's branch).
@export var distance: float = 0.0
## Height of the pivot above the road, in metres.
@export_range(2.0, 60.0, 0.5) var pivot_height: float = 25.3
## From the pivot to the ball's centre, in metres.
@export_range(1.0, 60.0, 0.5) var chain_length: float = 24.0
@export_range(0.2, 5.0, 0.1) var ball_radius: float = 1.2
## One full swing, there and back, in seconds (a whole number of ticks).
@export_range(0.5, 20.0, 0.05) var period: float = 4.0
## Widest angle of the chain from upright, each side, in degrees.
@export_range(1.0, 80.0, 0.5) var swing: float = 20.0
## Share of a period already gone at tick 0, so that pendulums need not
## swing together. 0 starts in the middle, swinging to the right.
@export_range(0.0, 1.0, 0.01) var phase: float = 0.0

@export_group("Hit")
## Spin of a kart hit (Kart.spin_out), in seconds.
@export_range(0.0, 3.0, 0.05) var hit_time: float = 0.6
## Share of its speed a kart hit keeps.
@export_range(0.0, 1.0, 0.01) var speed_kept: float = 0.67
## Speed across the road given to a kart hit, away from the ball, beyond
## the ball's own speed across, in m/s: it gets clear of the ball.
@export_range(0.0, 30.0, 0.5) var extra_push: float = 4.0


func period_ticks() -> int:
	return maxi(1, Simulation.ticks(period))


## Angle of the chain from upright at `tick`, in radians, positive toward
## the road's right.
func angle_at(tick: int) -> float:
	var ticks := period_ticks()
	var into := posmod(tick + roundi(phase * ticks), ticks)
	return deg_to_rad(swing) * sin(TAU * into / ticks)


## Rate of turn of the chain at `tick`, in radians per second.
func turn_rate_at(tick: int) -> float:
	var ticks := period_ticks()
	var into := posmod(tick + roundi(phase * ticks), ticks)
	return deg_to_rad(swing) * TAU / (ticks * Simulation.DT) * cos(TAU * into / ticks)


## Centre of the ball at `tick`; `pivot` from Track.obstacle_pivots (origin
## on the pivot, x across the road, y up).
func ball_at(pivot: Transform3D, tick: int) -> Vector3:
	var angle := angle_at(tick)
	return pivot.origin + pivot.basis.x * chain_length * sin(angle) - pivot.basis.y * chain_length * cos(angle)


## Velocity of the ball at `tick`, in m/s.
func ball_velocity(pivot: Transform3D, tick: int) -> Vector3:
	var angle := angle_at(tick)
	var speed := chain_length * turn_rate_at(tick)
	return (pivot.basis.x * cos(angle) + pivot.basis.y * sin(angle)) * speed
