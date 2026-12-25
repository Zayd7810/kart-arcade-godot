class_name StageEventDef
extends Resource
## One event (épreuve) inside a career stage: mode, circuit, lap override,
## optional bot skill override, and scoring thresholds.

enum Mode {
	RACE,
	GRAND_PRIX,
	ELIMINATION,
	TIME_TRIAL,
	DUEL,
}

const MODE_IDS: Array[StringName] = [
	&"race",
	&"grand_prix",
	&"elimination",
	&"time_trial",
	&"duel",
]

@export var mode: Mode = Mode.RACE
@export var track: TrackDef
## 0 keeps the track's default lap count.
@export_range(0, 20) var laps: int = 0
## Optional per-event bot skill; null inherits StageDef.bot_skill.
@export var bot_skill: BotSkill
## Points awarded by 0-based finish place (defaults to Grand Prix table).
@export var points_by_place: PackedInt32Array = PackedInt32Array([15, 12, 10, 8, 7, 6, 5, 4, 3, 2, 1, 0])
## Target total times in seconds (bronze, silver, gold) when mode == TIME_TRIAL.
@export var time_trial_thresholds: PackedFloat64Array = PackedFloat64Array()


static func mode_id(mode_value: Mode) -> StringName:
	var idx: int = int(mode_value)
	if idx >= 0 and idx < MODE_IDS.size():
		return MODE_IDS[idx]
	return &"race"


func effective_laps() -> int:
	if laps > 0:
		return laps
	return track.laps if track != null else 1


func points_for_place(place_zero_based: int) -> int:
	if place_zero_based < 0 or place_zero_based >= points_by_place.size():
		return 0
	return maxi(0, int(points_by_place[place_zero_based]))


func is_valid() -> bool:
	if track == null:
		return false
	if mode == Mode.TIME_TRIAL and time_trial_thresholds.size() > 0:
		for i: int in range(1, time_trial_thresholds.size()):
			if time_trial_thresholds[i] > time_trial_thresholds[i - 1]:
				return false
	return true
