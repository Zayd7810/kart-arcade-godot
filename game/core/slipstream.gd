class_name Slipstream
extends RefCounted
## Slipstream behind a leading kart (docs/conception/karts-bots-course.md §5.2):
## the referee reads karts' places and headings after they move and counts
## `KartState.slipstream_ticks` up inside a narrow cone behind a moving kart,
## down outside it. The effect flows solely through `KartLevers` so driving
## stays one path for players, bots and replays.

## Longitudinal zone behind the front kart (metres, centre to centre).
const MAX_DISTANCE: float = 12.0
const MIN_DISTANCE: float = 1.6
## Half-angle of the slipstream cone behind the front kart's nose axis (degrees).
const HALF_CONE_DEG: float = 14.0
## Maximum heading difference between follower and leader (degrees): rules out
## two-way oncoming traffic and sideways passes.
const HEADING_ALIGNMENT_DEG: float = 35.0
## Vertical clearance normal to the front kart's road plane (metres): lets hills
## and banked ramps align while filtering overpasses and bridges.
const HEIGHT_CLEARANCE: float = 1.2
## Hard world-Y cap as an extra guard across steep changes of floor.
const MAX_WORLD_Y_GAP: float = 5.0
## Forward speeds required (m/s): neither standing starts nor stopped karts
## trigger slipstream.
const MIN_SPEED: float = 14.0
const LEADER_MIN_SPEED: float = 12.0

## Time spent inside the zone before the slipstream begins to pull, then to reach
## full strength (seconds), matched at 60 Hz (`BUILDUP_TICKS` / `FULL_TICKS`).
const BUILDUP_TIME: float = 0.3
const FULL_TIME: float = 0.7
const BUILDUP_TICKS: int = 18
const FULL_TICKS: int = 42
## Extra time the counter keeps counting up once at full strength. Leaving the
## zone, the follower keeps full strength for that long (the counter has to run
## down to FULL_TICKS first), so it can pull out at the last moment and use the
## wake to pass (seconds / ticks).
const HOLD_TIME: float = 0.5
const HOLD_TICKS: int = 30
const MAX_TICKS: int = FULL_TICKS + HOLD_TICKS
## Ticks lost each tick outside the zone, after the hold: the strength then
## fades cleanly in ~0.4 s, without an instant cliff.
const DECAY_STEP: int = 1

## Levers granted at full slipstream: moderate top speed and crisp acceleration
## so drafting feels tangible without erasing cornering skill.
const SPEED_BONUS: float = 0.22
const ACCELERATION_BONUS: float = 0.25

const EPSILON: float = 1e-6


## Normalized slipstream strength in [0, 1] from stored `slipstream_ticks`.
static func intensity(slipstream_ticks: int) -> float:
	if slipstream_ticks <= BUILDUP_TICKS or FULL_TICKS <= BUILDUP_TICKS:
		return 0.0
	return clampf(float(slipstream_ticks - BUILDUP_TICKS) / float(FULL_TICKS - BUILDUP_TICKS), 0.0, 1.0)


## Writes this tick's slipstream `KartLevers` into `out` (neutral below buildup).
static func apply_levers(slipstream_ticks: int, out: KartLevers) -> void:
	out.reset()
	var share := intensity(slipstream_ticks)
	if share <= 0.0:
		return
	out.speed_factor = 1.0 + SPEED_BONUS * share
	out.acceleration_factor = 1.0 + ACCELERATION_BONUS * share


## Updates `KartState.slipstream_ticks` for every kart in the race from pure
## geometry and speed, ignoring finished, spinning, airborne or hidden karts.
## A wake can only connect karts that can interact during an isolation duel.
static func resolve(karts: Array[Kart], progress: RaceProgress = null,
		powers: RacePowers = null) -> void:
	var count := karts.size()
	if count == 0:
		return
	var positions := PackedVector3Array()
	var forwards := PackedVector3Array()
	var ups := PackedVector3Array()
	var finished := PackedByteArray()
	var spinning := PackedByteArray()
	var can_draft := PackedByteArray()
	var can_lead := PackedByteArray()
	positions.resize(count)
	forwards.resize(count)
	ups.resize(count)
	finished.resize(count)
	spinning.resize(count)
	can_draft.resize(count)
	can_lead.resize(count)

	for i: int in count:
		var kart := karts[i]
		var xform := kart.state.transform
		positions[i] = xform.origin
		var fwd := -xform.basis.z
		fwd = fwd.normalized() if fwd.length_squared() > EPSILON else Vector3(0.0, 0.0, -1.0)
		forwards[i] = fwd
		var up := xform.basis.y
		up = up.normalized() if up.length_squared() > EPSILON else Vector3.UP
		ups[i] = up
		var is_finished := progress != null and progress.is_out(i)
		var is_spinning := kart.is_spinning()
		finished[i] = 1 if is_finished else 0
		spinning[i] = 1 if is_spinning else 0
		var grounded := kart.is_grounded()
		var hidden := _is_hidden(kart)
		var forward_speed := kart.state.velocity.dot(fwd)
		can_draft[i] = 1 if (not is_finished and not is_spinning and grounded and not hidden
				and forward_speed >= MIN_SPEED) else 0
		can_lead[i] = 1 if (not is_finished and not is_spinning and grounded and not hidden
				and forward_speed >= LEADER_MIN_SPEED) else 0

	var max_dist_sq := MAX_DISTANCE * MAX_DISTANCE
	var cos_cone := cos(deg_to_rad(HALF_CONE_DEG))
	var cos_cone_sq := cos_cone * cos_cone
	var cos_heading := cos(deg_to_rad(HEADING_ALIGNMENT_DEG))

	for i: int in count:
		var state := karts[i].state
		if finished[i] == 1 or spinning[i] == 1:
			state.slipstream_ticks = 0
			continue
		if can_draft[i] == 0:
			state.slipstream_ticks = maxi(0, state.slipstream_ticks - DECAY_STEP)
			continue
		var in_wake := false
		var pos_i := positions[i]
		var fwd_i := forwards[i]
		for j: int in count:
			if i == j or can_lead[j] == 0:
				continue
			if fwd_i.dot(forwards[j]) < cos_heading:
				continue
			var delta := pos_i - positions[j]
			if absf(delta.y) > MAX_WORLD_Y_GAP:
				continue
			var up_j := ups[j]
			var up_gap := delta.dot(up_j)
			if absf(up_gap) > HEIGHT_CLEARANCE:
				continue
			var plane := delta - up_j * up_gap
			var plane_sq := plane.length_squared()
			if plane_sq <= EPSILON or plane_sq > max_dist_sq:
				continue
			var behind := -plane.dot(forwards[j])
			if behind < MIN_DISTANCE:
				continue
			if behind * behind < plane_sq * cos_cone_sq:
				continue
			if powers != null and powers.isolated_apart(i, j):
				continue
			in_wake = true
			break
		if in_wake:
			state.slipstream_ticks = mini(MAX_TICKS, state.slipstream_ticks + 1)
		else:
			state.slipstream_ticks = maxi(0, state.slipstream_ticks - DECAY_STEP)


static func _is_hidden(kart: Kart) -> bool:
	if kart.levers().ghost or InvisibilityEffect.on_kart(kart) != null:
		return true
	for running: RunningEffect in kart.state.effects:
		if running.kind == RunningEffect.Kind.LASTING and running.effect.ignores_kart_contacts():
			return true
	return false
