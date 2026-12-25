class_name RaceAbilities
extends RefCounted
## The ultis of a race (docs §5.3, "Ulti"), kept by the referee
## (RaceManager.abilities): each kart's gauge, and its ulti button. The
## ulti comes from the kart's character (PlayerSlot.character); a kart
## without one has no gauge. The gauge fills as GaugeRules says, from the
## race time, the driving and the mishaps, all read from the race (karts,
## standings, hits), so that a race with ultis stays determined by its seed
## and the inputs. Full, a fresh press of the ulti button
## (KartInput.use_ability) sets the ulti off on the socket (RacePowers.fire),
## for a kart that may (RacePowers.can_fire), and empties the gauge.
## Nothing fills it once the kart has finished, nor, while the ulti is
## under way on its kart (an effect of it lasting, repeating or charging
## there), but what the ulti earns: karts hit and karts passed.

## Kart `slot_index` set its ulti off.
signal ulti_used(slot_index: int, ulti: PowerDef)
## The gauge of kart `slot_index` just got full.
signal gauge_filled(slot_index: int)
signal mini_turbo_earned(slot_index: int, level: int)
signal put_back(slot_index: int)

## Used without rules of the race's own (ItemRules.gauge).
const DEFAULT_RULES: GaugeRules = preload("res://abilities/jauge.tres")

## Per kart: its gauge, from 0 (empty) to 1 (full).
var gauges := PackedFloat64Array()
var enabled: bool = true
var authoritative: bool = true
var request_use: Callable
var run_requested_uses: Callable
var remote_rewind_point: Callable

var _race: RaceManager
var _button := PowerButton.new()
## Places at the end of the last tick, to see who passed whom.
var _places := PackedInt32Array()
## Per pair of karts (i * count + j): the lap of i, plus one, in which
## passing j last filled i's gauge; and in which being passed by j last
## filled it (0: never).
var _passing_laps := PackedInt32Array()
var _passed_laps := PackedInt32Array()
var _gauge_costs := PackedFloat64Array()
## Self-rewind carriers keep a history. A leader rewind needs every kart's.
var _rewinds: Dictionary[int, RewindHistory] = {}
var _rewind_seats := PackedByteArray()
var _rewound: Array[int] = []


## Readies the ultis of a race of `race`: every gauge empty.
func begin(race: RaceManager) -> void:
	_race = race
	var count := race.karts.size()
	gauges.resize(count)
	gauges.fill(0.0)
	_button.reset(count)
	_places = race.progress.places.duplicate() if race.progress != null else PackedInt32Array()
	_passing_laps.resize(count * count)
	_passing_laps.fill(0)
	_passed_laps.resize(count * count)
	_passed_laps.fill(0)
	_gauge_costs.resize(count)
	_rewinds.clear()
	_rewind_seats.resize(count)
	_rewind_seats.fill(0)
	_rewound.clear()
	var any_leader_rewind := false
	for i: int in count:
		var character := race.slots[i].character
		_gauge_costs[i] = character.gauge_cost if character != null else 1.0
		var own := ulti(i)
		if own != null:
			for effect: PowerEffect in own.effects:
				if effect is LeaderRewindEffect:
					any_leader_rewind = true
					break
				if effect is RewindEffect:
					_rewind_seats[i] = 1
	if any_leader_rewind:
		_rewind_seats.fill(1)
	for i: int in count:
		if not race.is_driven_elsewhere(i):
			begin_rewind_history(i)
	if not race.powers.kart_hit.is_connected(_on_kart_hit):
		race.powers.kart_hit.connect(_on_kart_hit)


## No more race (free driving).
func clear() -> void:
	if _race != null and _race.powers.kart_hit.is_connected(_on_kart_hit):
		_race.powers.kart_hit.disconnect(_on_kart_hit)
	_race = null
	gauges.resize(0)
	_rewinds.clear()
	_rewind_seats.clear()
	_rewound.clear()


func is_active() -> bool:
	return _race != null and enabled and _race.is_racing()


## The rules the gauges fill by: the race's preset's, or the defaults.
func rules() -> GaugeRules:
	var items := _race.items.rules if _race != null else null
	return items.gauge if items != null and items.gauge != null else DEFAULT_RULES


## The ulti of kart `index`, from its character; null for none.
func ulti(index: int) -> PowerDef:
	if _race == null or index >= _race.slots.size():
		return null
	var character := _race.slots[index].character
	return character.ulti if character != null else null


## The ulti kart `index` can set off now: null unless its gauge is full.
func usable_ulti(index: int) -> PowerDef:
	if not is_active() or index >= gauges.size() or gauges[index] < 1.0:
		return null
	return ulti(index)


## Whether kart `index` has a full gauge ready to fire (not acting or finished).
func is_ready(index: int) -> bool:
	return is_active() and index >= 0 and index < gauges.size() and gauges[index] >= 1.0 \
			and ulti(index) != null and not is_acting(index) and not _has_finished(index)


## Whether the ulti of kart `index` is under way on it: charging, firing
## again, or lasting there.
func is_acting(index: int) -> bool:
	var own := ulti(index)
	if own == null:
		return false
	for running: RunningEffect in _race.karts[index].state.effects:
		if (running.source == index or running.source < 0) \
				and (running.power == own or (own.strong_version != null and running.power == own.strong_version)) \
				and (running.effect == null or running.effect.counts_as_acting()):
			return true
	return false


## Adds `amount` to the gauge of kart `index`, unless it has finished, or
## its ulti is under way and `earned` is false (what the ulti itself earns:
## karts hit, karts passed). No gauge without an ulti. Full at 1.
func fill(index: int, amount: float, earned: bool = false) -> void:
	if not authoritative or not is_active() or index >= gauges.size() or amount <= 0.0 or gauges[index] >= 1.0:
		return
	if ulti(index) == null or _has_finished(index) or (not earned and is_acting(index)):
		return
	gauges[index] = minf(gauges[index] + amount / _gauge_costs[index], 1.0)
	if gauges[index] >= 1.0:
		gauge_filled.emit(index)


## Sets off the ultis whose button went down this tick, for full gauges of
## karts that may (RacePowers.can_fire). The referee calls it before the
## karts move, right after the items.
func use(inputs: Array[KartInput]) -> void:
	if run_requested_uses.is_valid():
		run_requested_uses.call()
	for i: int in gauges.size():
		if _race.is_driven_elsewhere(i) or not _button.pressed(i, inputs[i].use_ability):
			continue
		if authoritative:
			use_ulti(i)
		elif request_use.is_valid():
			request_use.call(i, _race.tick)


func use_ulti(index: int) -> void:
	var own := usable_ulti(index)
	if not authoritative or own == null or not _race.powers.can_fire(index, own):
		return
	gauges[index] = 0.0
	_race.powers.fire(index, own)
	ulti_used.emit(index, own)


func receive_gauges(values: PackedFloat64Array) -> void:
	if authoritative or values.size() != gauges.size():
		return
	var old := gauges
	gauges = values
	for i: int in values.size():
		if values[i] == 1.0 and old[i] < 1.0:
			gauge_filled.emit(i)


## The state at the start of the tick, before any item or ulti goes off.
func remember_rewind_states() -> void:
	if not enabled or _rewinds.is_empty():
		return
	for index: int in _rewinds:
		if not _race.is_driven_elsewhere(index) and not _has_finished(index):
			_rewinds[index].remember(_race, index)


func needs_rewind_history(index: int) -> bool:
	return index < _rewind_seats.size() and _rewind_seats[index] != 0


func begin_rewind_history(index: int) -> void:
	if needs_rewind_history(index):
		_rewinds[index] = RewindHistory.new()


func rewind_point(index: int) -> RewindHistory.Point:
	if _race.is_driven_elsewhere(index):
		if authoritative and needs_rewind_history(index) and remote_rewind_point.is_valid():
			return remote_rewind_point.call(index)
		return null
	var history: RewindHistory = _rewinds.get(index)
	return history.at(_race.tick - RewindHistory.DELAY) if history != null else null


func on_rewound(index: int) -> void:
	_rewound.append(index)
	if _rewinds.has(index):
		_rewinds[index].mishap_tick = -1


func recent_rewind_mishap(index: int) -> bool:
	var history: RewindHistory = _rewinds.get(index)
	return history != null and history.mishap_tick >= 0 \
			and _race.tick - history.mishap_tick <= Simulation.ticks(2.0)


## Once every kart has moved and the race is booked: the race time and the
## mini-turbos of the tick, then the karts passed.
func update() -> void:
	if not authoritative:
		for i: int in gauges.size():
			var level := _race.karts[i].mini_turbo_level
			if level > 0 and not _race.is_driven_elsewhere(i):
				mini_turbo_earned.emit(i, level)
		_rewound.clear()
		return
	var gauge := rules()
	var per_tick := gauge.per_second * Simulation.DT
	for i: int in gauges.size():
		var level := 0 if _race.is_driven_elsewhere(i) else _race.karts[i].mini_turbo_level
		fill(i, per_tick + gauge.mini_turbo(level))
	_count_passes(gauge)
	_rewound.clear()


## Kart `index` was put back on the road (the referee tells, for falls and
## long ways off the road only: not for a gate skipped).
func on_put_back(index: int) -> void:
	fill(index, rules().put_back)
	if not authoritative and not _race.is_driven_elsewhere(index):
		put_back.emit(index)
	if _rewinds.has(index):
		_rewinds[index].mishap_tick = _race.tick


## The kart hit fills its gauge; the one that hit it too, a little.
func _on_kart_hit(slot_index: int, by_slot: int) -> void:
	var gauge := rules()
	fill(slot_index, gauge.hit)
	if _rewinds.has(slot_index):
		_rewinds[slot_index].mishap_tick = _race.tick
	if by_slot >= 0 and by_slot != slot_index:
		fill(by_slot, gauge.landing, true)


## Karts that swapped places since the last tick: the one passing and the
## one passed each fill their gauge, once a lap for the same pair.
func _count_passes(gauge: GaugeRules) -> void:
	var progress := _race.progress
	if progress == null:
		return
	var places := progress.places
	if places == _places:
		return
	var count := gauges.size()
	if _places.size() == count:
		for i: int in count:
			if places[i] >= _places[i]:
				continue
			# Kart i moved up: every kart it was behind and is now ahead of.
			for j: int in count:
				if j == i or _places[j] >= _places[i] or places[j] <= places[i]:
					continue
				_count_pass(i, j, count, gauge)
	_places = places.duplicate()


## Kart `ahead` passed kart `behind`.
func _count_pass(ahead: int, behind: int, count: int, gauge: GaugeRules) -> void:
	if ahead in _rewound or behind in _rewound or _has_finished(ahead) or _has_finished(behind):
		return
	var progress := _race.progress
	var lap := progress.current_lap(ahead) + 1
	if _passing_laps[ahead * count + behind] != lap:
		_passing_laps[ahead * count + behind] = lap
		fill(ahead, gauge.passing, true)
	lap = progress.current_lap(behind) + 1
	if _passed_laps[behind * count + ahead] != lap:
		_passed_laps[behind * count + ahead] = lap
		fill(behind, gauge.passed)


func _has_finished(index: int) -> bool:
	return _race.is_out(index)
