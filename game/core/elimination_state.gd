class_name EliminationState
extends RefCounted
## Pure Elimination mode state (no UI dependency, ready for host broadcast):
## every INTERVAL_SECONDS after the start signal, the last-placed alive kart
## is eliminated until a single survivor remains.

const INTERVAL_SECONDS: float = 30.0
const WARNING_SECONDS: float = 5.0

var interval_ticks: int = Simulation.ticks(INTERVAL_SECONDS)
var warning_ticks: int = Simulation.ticks(WARNING_SECONDS)
var next_elimination_tick: int = -1
var eliminated := PackedByteArray()
var elimination_order := PackedInt32Array()
var elimination_ticks := PackedInt32Array()
var elimination_times := PackedFloat64Array()
var winner_index: int = -1


func begin(kart_count: int, go_tick: int, p_interval_ticks: int = -1) -> void:
	if p_interval_ticks > 0:
		interval_ticks = p_interval_ticks
	eliminated.resize(kart_count)
	eliminated.fill(0)
	elimination_order.clear()
	elimination_ticks.resize(kart_count)
	elimination_ticks.fill(-1)
	elimination_times.resize(kart_count)
	elimination_times.fill(-1.0)
	winner_index = -1
	reset_schedule(go_tick)


func reset_schedule(go_tick: int) -> void:
	next_elimination_tick = go_tick + interval_ticks if go_tick >= 0 else -1


func is_eliminated(index: int) -> bool:
	return index >= 0 and index < eliminated.size() and eliminated[index] != 0


func alive_count() -> int:
	return maxi(0, eliminated.size() - elimination_order.size())


## 0-based order in which `index` was eliminated (0 = first out), or -1 if alive.
func elimination_rank(index: int) -> int:
	return elimination_order.find(index)


func is_warning(tick: int) -> bool:
	return next_elimination_tick >= 0 and winner_index < 0 \
			and tick < next_elimination_tick and next_elimination_tick - tick <= warning_ticks


func ticks_until_next(tick: int) -> int:
	if next_elimination_tick < 0 or winner_index >= 0:
		return -1
	return maxi(0, next_elimination_tick - tick)


func seconds_until_next(tick: int) -> float:
	var left := ticks_until_next(tick)
	return left * Simulation.DT if left >= 0 else -1.0


## Last-placed alive kart according to `progress.standings` (or highest alive slot).
func last_alive(progress: RaceProgress) -> int:
	if progress != null:
		for i: int in range(progress.standings.size() - 1, -1, -1):
			var slot := progress.standings[i]
			if not is_eliminated(slot):
				return slot
	for slot: int in range(eliminated.size() - 1, -1, -1):
		if not is_eliminated(slot):
			return slot
	return -1


## First-placed alive kart according to `progress.standings`.
func first_alive(progress: RaceProgress) -> int:
	if progress != null:
		for slot: int in progress.standings:
			if not is_eliminated(slot):
				return slot
	for slot: int in eliminated.size():
		if not is_eliminated(slot):
			return slot
	return -1


func record_elimination(index: int, tick: int, race_time: float) -> void:
	if index < 0 or index >= eliminated.size() or eliminated[index] != 0:
		return
	eliminated[index] = 1
	elimination_order.append(index)
	elimination_ticks[index] = tick
	elimination_times[index] = race_time
	next_elimination_tick += interval_ticks
