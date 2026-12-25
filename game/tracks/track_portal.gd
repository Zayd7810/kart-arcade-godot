class_name TrackPortal
extends Resource
## A key on an optional detour and a gate across TrackDef's shortcut.
## Distances to the key are along and across the loop. The gate's distance
## is measured along the shortcut chord, from its centre-line departure.

@export var key_distance: float
@export var key_offset: float
@export var gate_distance: float
@export var gate_width: float = 6.0

## Optional layout used for the grey circuit's gated trial.
@export var trial_segments: Array[TrackSegment] = []
@export var trial_shortcut_to: float
@export var trial_item_rows: PackedFloat64Array
@export var detour_mark_length: float = 0.0
