class_name StageDef
extends Resource
## One career stage (étape) as data: fixed bot skill, ordered list of events,
## optional late-career / duel conditions, medal point thresholds, and rewards.

enum Medal {
	NONE,
	BRONZE,
	SILVER,
	GOLD,
}

@export var id: StringName = &""
@export var display_name: String = ""
## Optional designer note or tutorial phrase (e.g. "Exemple, à remplacer").
@export_multiline var note: String = ""
@export var events: Array[StageEventDef] = []
## Fixed difficulty imposed by the career for this stage.
@export var bot_skill: BotSkill

@export_group("Conditions")
@export var items_enabled: bool = true
## Optional forced kart type; null leaves the player's choice.
@export var forced_kart: KartStats
@export var require_gold_to_pass: bool = false
@export var is_duel: bool = false
@export var duel_driver: CharacterDef
## -1 uses ProgressionSettings.duel_items_enabled, 0 forces off, 1 forces on.
@export_range(-1, 1) var duel_items_override: int = -1

@export_group("Seuils de points")
@export var pass_points: int = 10
@export var bronze_points: int = 10
@export var silver_points: int = 20
@export var gold_points: int = 28

@export_group("Récompenses")
@export var first_clear_money: int = 100
## 0 computes replay money from ProgressionSettings.replay_money_ratio.
@export var replay_money: int = 0
## Item guaranteed on this stage when ItemDropMode.GUARANTEED_AT_STAGES is active.
@export var guaranteed_item: ItemDef
## Item introduced "à l'essai" for this stage.
@export var trial_item: ItemDef
## Driver unlocked upon clearing this stage (on top of duel_driver if any).
@export var unlock_driver: CharacterDef
## Optional kart type unlocked upon clearing this stage.
@export var unlock_kart: KartStats


func medal_for_points(total_points: int) -> Medal:
	if total_points >= gold_points:
		return Medal.GOLD
	if total_points >= silver_points:
		return Medal.SILVER
	if total_points >= bronze_points:
		return Medal.BRONZE
	return Medal.NONE


func is_passed(total_points: int, duel_won: bool = true) -> bool:
	if total_points < pass_points:
		return false
	if is_duel and not duel_won:
		return false
	if require_gold_to_pass and medal_for_points(total_points) != Medal.GOLD:
		return false
	return true


func is_valid() -> bool:
	if id.is_empty() or display_name.is_empty():
		return false
	if events.is_empty() or events.has(null):
		return false
	for ev: StageEventDef in events:
		if not ev.is_valid():
			return false
	if bronze_points > silver_points or silver_points > gold_points:
		return false
	if first_clear_money < 0 or replay_money < 0:
		return false
	if is_duel and duel_driver == null and unlock_driver == null:
		return false
	return true
