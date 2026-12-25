class_name TrackBranch
extends Resource
## A second way along part of a track (a fork): it leaves the centre line
## `from` metres along it, follows its own segments like the centre line
## does, and must come back onto the centre line exactly at `to`, heading
## the same way (test). Both ways are full roads, as wide as the main one,
## with their walls; no gate stands on either between the two ends, so both
## count. The road of the branch lies just under the main road where they
## overlap, at its two ends.

## Name shown on the track plan.
@export var label: String = ""
## Distances along the centre line where the branch leaves it and joins it
## again; `from` < `to`, not across the centre line's start.
@export var from: float = 0.0
@export var to: float = 0.0
## Driven in order from `from`, like TrackDef.segments. Say each one's
## grass_side: a branch has no loop inside of its own (LOOP_INSIDE means the
## main loop's inside).
@export var segments: Array[TrackSegment] = []
