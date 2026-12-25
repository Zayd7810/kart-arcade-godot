class_name DashEffect
extends PowerEffect
## A short lateral step, using the referee's swept contact movement.
## There is no change to velocity or protection against a hit.

const EDGE_MARGIN: float = 0.15

@export_range(0.05, 1.0, 0.01) var duration: float = 0.2
@export_range(0.1, 6.0, 0.05) var distance: float = 4.0


func fire(powers: RacePowers, index: int, power: PowerDef) -> void:
	powers.add_lasting(index, power, self, Simulation.ticks(duration), index)


func move_kart(powers: RacePowers, index: int, running: RunningEffect, input: KartInput) -> void:
	var race := powers.race
	var kart := race.karts[index]
	var ticks := Simulation.ticks(duration)
	if not kart.is_grounded() or powers.is_taken_over(index):
		return
	var path := race.track.path
	var place := path.locate(kart.state.transform.origin, race.track_distance(index))
	var frame := path.frame_at(place[0], int(place[1]))
	var offset := (kart.state.transform.origin - frame.origin).dot(frame.basis.x)
	if running.ticks_left == ticks:
		if is_zero_approx(input.steer):
			running.count = -1 if offset > 0.0 else 1
		else:
			running.count = int(signf(input.steer)) * facing(kart, frame)
	if running.count == 0:
		return
	var room := road_room(kart, frame, race.track.definition.road_width, running.count)
	var elapsed := float(ticks - running.ticks_left) / ticks
	var next := elapsed + 1.0 / ticks
	var step := distance * (smoothstep(0.0, 1.0, next) - smoothstep(0.0, 1.0, elapsed))
	if room > 0.0:
		kart.apply_contact(frame.basis.x * running.count * minf(step, room), Vector3.ZERO)


## For the same road-side movement, a kart facing back steers the other way.
static func facing(kart: Kart, frame: Transform3D) -> int:
	return 1 if kart.state.transform.basis.x.dot(frame.basis.x) >= 0.0 else -1


## Keep the whole chassis inside the road, even when it is angled across it.
static func road_room(kart: Kart, frame: Transform3D, width: float, side: int) -> float:
	var xform := kart.state.transform
	var right := frame.basis.x
	var offset := (xform.origin - frame.origin).dot(right)
	var road_half := width * 0.5
	if absf(offset) >= road_half:
		return 0.0
	var half := kart.stats.chassis_size * 0.5
	var extent := absf(xform.basis.x.dot(right)) * half.x \
			+ absf(xform.basis.y.dot(right)) * half.y + absf(xform.basis.z.dot(right)) * half.z
	return maxf(0.0, road_half - extent - EDGE_MARGIN - offset * side)
