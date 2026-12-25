class_name Simulation
extends RefCounted
## Fixed-step clock shared by the whole race simulation (docs §4.1, rule 1).
## Gameplay code advances by DT, never by the frame delta, so a tick is the
## same amount of time on every machine and in replays.

const TICK_RATE: int = 60
const DT: float = 1.0 / TICK_RATE


## Whole number of ticks closest to a duration in seconds.
static func ticks(seconds: float) -> int:
	return roundi(seconds * TICK_RATE)
