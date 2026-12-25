extends InputSource
## Drives a kart round a track with the test autopilot (driving_lab.gd), for
## smoke tests and screenshots. Unlike a real source it looks at the kart:
## fine for tooling, not how bots will work (step 2).

const Lab := preload("res://tests/support/driving_lab.gd")

var kart: Kart
var path: TrackPath
## The looping course needs steering relative to the kart's up.
var drive_in_plane: bool = false


func poll(_tick: int) -> KartInput:
	if kart == null or path == null:
		return KartInput.new()
	var distance := path.closest_distance(kart.global_position)
	if drive_in_plane:
		return Lab.autopilot_in_plane(kart, path, distance)
	return Lab.autopilot(kart, path, distance)
