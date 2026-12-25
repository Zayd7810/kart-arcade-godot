class_name CupDef
extends Resource
## A Grand Prix cup as data: display name, ordered list of circuits, and
## optional lap count override (0 uses the menu / each track's own laps).

@export var display_name: String = ""
## Ordered circuits raced during the cup.
@export var tracks: Array[TrackDef] = []
## Fixed lap count for every race of the cup; 0 keeps the menu / track count.
@export_range(0, 20) var laps: int = 0


func is_valid() -> bool:
	return not display_name.is_empty() and not tracks.is_empty() and not tracks.has(null)


func race_count() -> int:
	return tracks.size()


func track_at(index: int) -> TrackDef:
	return tracks[index] if index >= 0 and index < tracks.size() else null


## Lap count for race `index`, preferring an explicit session/menu override,
## then the cup's own lap setting, then the track's default.
func laps_for(index: int, override_laps: int = 0) -> int:
	if override_laps > 0:
		return override_laps
	if laps > 0:
		return laps
	var track := track_at(index)
	return track.laps if track != null else 1
