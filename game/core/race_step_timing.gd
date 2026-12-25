class_name RaceStepTiming
extends RefCounted
## Optional per-tick stopwatch. Its values are read by the benchmark only.

enum Part {
	INPUTS, BOT_LOCATE, BOT_ITEMS, BOT_LINE, KARTS, KART_RAYS, KART_MOVE, KART_LEVERS,
	CONTACTS, POWERS, PROGRESS, SLIPSTREAM, SIGNALS, OTHER, COUNT
}

const COLUMNS: String = "entrees_bots_ms_tick,bots_localisation_ms_tick,bots_objets_ms_tick," + \
		"bots_trajectoire_ms_tick,karts_ms_tick,karts_rayons_ms_tick,karts_jolt_ms_tick," + \
		"karts_leviers_ms_tick,contacts_ms_tick,prise_ms_tick,progression_ms_tick," + \
		"aspiration_ms_tick,signaux_ms_tick,reste_ms_tick"

var usec := PackedInt64Array()
var _last: int
var _marked_signals: int


func _init() -> void:
	usec.resize(Part.COUNT)


func begin(started: int) -> void:
	usec.fill(0)
	_last = started
	_marked_signals = 0


## Top-level intervals exclude independently timed RaceManager signals.
func mark(part: Part) -> void:
	var now := Time.get_ticks_usec()
	var signals := usec[Part.SIGNALS]
	usec[part] += now - _last - (signals - _marked_signals)
	_marked_signals = signals
	_last = now


func add_since(part: Part, started: int) -> int:
	var now := Time.get_ticks_usec()
	usec[part] += now - started
	return now


func finish() -> void:
	mark(Part.OTHER)
	usec[Part.BOT_LINE] = usec[Part.INPUTS] - usec[Part.BOT_LOCATE] - usec[Part.BOT_ITEMS]
