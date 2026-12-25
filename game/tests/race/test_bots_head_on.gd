extends GutTest
## Bots on the head-on stretch of the circuit des limites (docs/conception/
## circuits.md, §5.1, part 2, piece 3 bis b): there, their racing line keeps
## to the right of the road, and they see the karts coming the other way,
## far along the circuit but close on the road, and go round them.

const Lab := preload("res://tests/support/race_lab.gd")
const DEFINITION: TrackDef = preload("res://tracks/circuit_limites.tres")
## Pieces of the circuit (test_head_on.gd): the stretch driven out, and back.
var OUT: int = _piece("Face-à-face (aller)")
var BACK: int = _piece("Face-à-face (retour)")


## Index of the segment of the circuit named `label`: found by name, so that
## adding pieces elsewhere on the circuit does not move it.
static func _piece(label: String) -> int:
	for i: int in DEFINITION.segments.size():
		if DEFINITION.segments[i].label == label:
			return i
	push_error("no segment named %s" % label)
	return -1
## Centre to centre, closer than this two karts nose to nose touch.
const TOUCH: float = 1.9

var _race: Lab.Race


## Full throttle, straight ahead.
class Straight:
	extends InputSource

	func poll(_tick: int) -> KartInput:
		return KartInput.create(1.0, 0.0, 0.0)


func after_each() -> void:
	if _race != null:
		_race.dispose()
		_race = null


func _build(slots: Array[PlayerSlot]) -> RaceManager:
	_race = Lab.build(self, slots, 5, null, DEFINITION)
	await wait_physics_frames(2)
	_race.manager.start_race()
	while _race.manager.phase == RaceManager.Phase.COUNTDOWN:
		_race.manager.step()
	return _race.manager


## Puts kart `slot` `distance` metres along the centre line, shifted `side`
## metres to the right, at `speed`, and tells the referee where it is.
func _put(slot: int, distance: float, side: float, speed: float) -> void:
	var manager := _race.manager
	manager._respawn_at(slot, distance)
	var frame := _race.track.path.frame_at(distance)
	var kart := _race.karts[slot]
	var moved := kart.capture_state()
	moved.transform = Transform3D(frame.basis, frame.origin + frame.basis.x * side
			+ frame.basis.y * kart.rest_height())
	moved.velocity = -frame.basis.z * speed
	kart.restore_state(moved)


func _flat_gap(a: int, b: int) -> float:
	var from := _race.karts[a].global_position
	var to := _race.karts[b].global_position
	return Vector2(from.x - to.x, from.z - to.z).length()


## Whether kart `slot` is on the head-on stretch, out or back.
func _on_stretch(slot: int) -> int:
	var path := _race.track.path
	var along := _race.manager.track_distance(slot)
	for piece: int in [OUT, BACK]:
		var span := path.segment_range(piece)
		if along >= span.x and along < span.y:
			return piece
	return -1


func test_on_the_head_on_stretch_the_racing_line_keeps_right() -> void:
	await _build(Lab.bots(1, Lab.MEDIUM))
	var path := _race.track.path
	var line := RacingLine.lines_of(_race.track)[0]
	var checked := 0
	var least := INF
	for i: int in line.points.size():
		for piece: int in [OUT, BACK]:
			var span := path.segment_range(piece)
			if line.alongs[i] >= span.x and line.alongs[i] < span.y:
				var frame := path.frame_at(line.alongs[i])
				var right := (line.points[i] - frame.origin).dot(frame.basis.x)
				least = minf(least, right)
				assert_almost_eq(line.room_left[i], right - RacingLine.KEEP_RIGHT, 0.01,
						"room on the left stops at the middle of the road")
				checked += 1
	gut.p("Ligne de course au face-à-face : %d points, au moins %.2f m à droite du milieu" % [checked, least])
	assert_gt(checked, 50, "both ways of the stretch")
	assert_gt(least, RacingLine.KEEP_RIGHT - 0.01, "always on its own half of the road")


func test_two_bots_meeting_head_on_pass_each_other() -> void:
	var manager: RaceManager = await _build(Lab.bots(2, Lab.MEDIUM))
	var path := _race.track.path
	_put(0, path.segment_range(OUT).x + 4.0, 0.0, 18.0)
	_put(1, path.segment_range(BACK).x + 4.0, 0.0, 18.0)
	var nearest := INF
	for tick: int in Simulation.ticks(3.0):
		manager.step()
		nearest = minf(nearest, _flat_gap(0, 1))
	gut.p("Deux bots face à face : %.2f m au plus près" % nearest)
	assert_gt(nearest, TOUCH + 0.6, "they keep right and pass")
	assert_gt(_race.karts[0].get_forward_speed(), 12.0, "without slowing down")
	assert_gt(_race.karts[1].get_forward_speed(), 12.0)


func test_a_bot_goes_round_a_kart_coming_down_its_side_of_the_road() -> void:
	var slots: Array[PlayerSlot] = [PlayerSlot.bot(0, Lab.MEDIUM),
			PlayerSlot.local_human(1, 1, Straight.new())]
	var manager: RaceManager = await _build(slots)
	var path := _race.track.path
	var out := path.segment_range(OUT)
	# The other kart drives back straight down the bot's half of the road.
	_put(0, out.x + 2.0, 2.5, 18.0)
	_put(1, path.segment_range(BACK).x + 2.0, -2.5, 18.0)
	var nearest := INF
	for tick: int in Simulation.ticks(3.0):
		manager.step()
		nearest = minf(nearest, _flat_gap(0, 1))
	gut.p("Bot face à un kart sur sa moitié : %.2f m au plus près" % nearest)
	assert_gt(nearest, TOUCH, "the bot goes round it")


func test_bots_racing_the_circuit_seldom_crash_head_on() -> void:
	# Twelve bots of three levels with items: the field spreads out, the first
	# back out of the dead end meet the last going in. Before this piece,
	# there were 11 crashes for 29 meetings in this race.
	var slots: Array[PlayerSlot] = []
	for i: int in 12:
		slots.append(PlayerSlot.bot(i, [Lab.HARD, Lab.EASY, Lab.MEDIUM][i % 3]))
	_race = Lab.build(self, slots, 12, Lab.ITEMS, DEFINITION)
	await wait_physics_frames(2)
	var manager := _race.manager
	manager.start_race()
	var path := _race.track.path
	var out := path.segment_range(OUT)
	var back := path.segment_range(BACK)
	var met := {}
	var hit := {}
	while manager.phase != RaceManager.Phase.FINISHED and manager.tick < Simulation.ticks(300.0):
		manager.step()
		for a: int in 12:
			if _on_stretch(a) != OUT:
				continue
			for b: int in 12:
				if _on_stretch(b) != BACK:
					continue
				# Coming toward each other: b still further down the stretch.
				var pair := a * 12 + b
				var into := manager.track_distance(a) - out.x
				if into < out.y - out.x - (manager.track_distance(b) - back.x):
					met[pair] = true
				if met.has(pair) and _flat_gap(a, b) < TOUCH:
					hit[pair] = true
	gut.p("Course de 12 bots : %d croisements au face-à-face, %d chocs ou frôlements" % [met.size(), hit.size()])
	assert_eq(manager.phase, RaceManager.Phase.FINISHED, "every bot finished")
	assert_gt(met.size(), 15, "they do meet there")
	assert_lte(hit.size() * 5, met.size(), "and seldom touch")
