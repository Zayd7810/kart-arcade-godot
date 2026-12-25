class_name BotSkill
extends Resource
## How well a bot drives (docs §5.2). Every level drives the same kart as the
## player, with the same top speed and grip: levels only change precision
## and reflexes, never the kart, and nothing here depends on the race
## standings (no catching up).
## Times in seconds, distances in metres.

@export var display_name: String = "Moyen"

@export_group("Reflexes")
## Delay between what happens and the bot's reaction to it.
@export_range(0.0, 0.5, 0.01) var reaction_time: float = 0.15
## Spread of the moment the bot presses the accelerator at the start, around
## the middle of the start boost window.
@export_range(0.0, 1.0, 0.01) var start_spread: float = 0.15

@export_group("Precision")
## How far the bot wanders either side of its racing line, slowly.
@export_range(0.0, 4.0, 0.1) var line_wander: float = 0.9
## Typical miss of the line through a turn, mostly running wide.
@export_range(0.0, 4.0, 0.1) var turn_error: float = 0.8
## Share of the kart's grip the bot dares use in turns: lower means more
## margin, so slower through the tight ones.
@export_range(0.5, 1.0, 0.01) var grip_share: float = 0.9
## Share of the kart's brakes the bot counts on when braking for a turn:
## lower means braking earlier.
@export_range(0.3, 1.0, 0.01) var brake_share: float = 0.65
## Typical misjudgment of how fast each turn can be taken, as a share of
## that speed, always on the careful side: the bot lifts off or brakes for
## turns it could take faster, flat-out ones included.
@export_range(0.0, 0.4, 0.01) var turn_speed_error: float = 0.1

@export_group("Drift")
## Chance to drift through a turn that is worth it.
@export_range(0.0, 1.0, 0.01) var drift_chance: float = 0.75
## Typical error on when the bot lets the drift go, in degrees of turn.
@export_range(0.0, 30.0, 0.5) var drift_release_error: float = 6.0

@export_group("Choices")
## Chance per lap to take the shortcut, when the track has one.
@export_range(0.0, 1.0, 0.01) var shortcut_chance: float = 0.5

@export_group("Items")
## A projectile goes when a kart ahead is at most this far to one side of
## the bot's own place across the road: higher shoots at more karts, and
## misses more of them.
@export_range(0.3, 5.0, 0.1) var item_aim: float = 1.6
## Chance to see a trap lying ahead on the bot's way, and steer round it.
@export_range(0.0, 1.0, 0.01) var trap_awareness: float = 0.65
## Chance to mistake a given decoy for a real kart.
@export_range(0.0, 1.0, 0.01) var decoy_belief: float = 0.50

## Chance to take the hidden key detour when eligible.
@export_range(0.0, 1.0, 0.01) var key_chance: float = 0.40

@export_group("Obstacles")
## Typical misjudgment of when the bot will meet a moving obstacle of the
## track (a pendulum, TrackObstacle), in seconds, early or late: it thinks
## the ball will be where it is that long before or after. Drawn once per
## pass under it.
@export_range(0.0, 0.5, 0.01) var obstacle_timing: float = 0.06
