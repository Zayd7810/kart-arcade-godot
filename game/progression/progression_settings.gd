class_name ProgressionSettings
extends Resource
## Data-driven tuning and open design choices ([à trancher] in docs/conception/progression.md)
## for career progression, rewards, chests, and mastery. Changing any rule here needs no code.

enum ItemDropMode {
	## Mode A: chapter items are guaranteed at fixed stages (StageDef.guaranteed_item).
	GUARANTEED_AT_STAGES,
	## Mode B: purely random draw from the chapter item pool.
	RANDOM_POOL,
	## Mode C: base chapter items are guaranteed before chapter end, plus one rare item with pity.
	GUARANTEED_WITH_RARE_PITY,
}

@export_group("Départ")
@export var starting_money: int = 0
@export var starting_drivers: Array[CharacterDef] = []
@export var starting_kart_types: Array[KartStats] = []
@export var starting_items: Array[ItemDef] = []

@export_group("Argent et récompenses")
## Share of first_clear_money granted when replaying an already-passed stage.
@export_range(0.0, 1.0, 0.05) var replay_money_ratio: float = 0.35
## Share of first_clear_money granted when a stage attempt fails.
@export_range(0.0, 1.0, 0.05) var fail_money_ratio: float = 0.25
## Extra money per medal level (indexed by StageDef.Medal: NONE, BRONZE, SILVER, GOLD).
@export var medal_money_bonuses: PackedInt32Array = PackedInt32Array([0, 25, 50, 100])
## Money granted when a chest rolls a cosmetic already owned.
@export var duplicate_cosmetic_money: int = 50
## Fixed quick-race money rate per minute of race duration.
@export var quick_race_money_per_minute: int = 15

@export_group("Objets et coffres (à trancher)")
@export var item_drop_mode: ItemDropMode = ItemDropMode.GUARANTEED_WITH_RARE_PITY
@export_range(0.0, 1.0, 0.05) var normal_chest_item_chance: float = 0.50
@export_range(0.0, 1.0, 0.05) var gold_chest_item_chance: float = 0.85
@export_range(0.0, 1.0, 0.05) var rare_item_chance: float = 0.15
## Mode C safety net: rare item is guaranteed after this many chests without it.
@export_range(1, 50) var rare_pity_threshold: int = 15
@export_range(0.0, 1.0, 0.05) var normal_chest_cosmetic_chance: float = 0.40
@export_range(0.0, 1.0, 0.05) var normal_chest_chapter_cosmetic_share: float = 0.25
@export_range(0.0, 1.0, 0.05) var gold_chest_chapter_cosmetic_share: float = 0.65
@export var normal_chest_money_min: int = 20
@export var normal_chest_money_max: int = 40
@export var gold_chest_money_min: int = 60
@export var gold_chest_money_max: int = 100
@export var chapter_chest_money_min: int = 150
@export var chapter_chest_money_max: int = 250

@export_group("Coffre du jour (à trancher)")
@export var daily_chest_enabled: bool = false
@export_range(1, 10) var daily_chest_podiums_required: int = 3
@export var daily_chest_money_bonus: int = 75

@export_group("Maîtrise")
## Thresholds for bronze, silver, gold mastery tiers (cosmetic only).
@export var mastery_thresholds: PackedInt32Array = PackedInt32Array([25, 100, 300])

@export_group("Carrière (à trancher)")
## Number of allowed single-event retries per stage (0 or 1).
@export_range(0, 3) var stage_retry_allowance: int = 1
## Default duel rules (items off / ultis on by default).
@export var duel_items_enabled: bool = false
@export var duel_ultis_enabled: bool = true


func medal_bonus(medal: int) -> int:
	if medal < 0 or medal >= medal_money_bonuses.size():
		return 0
	return maxi(0, int(medal_money_bonuses[medal]))


func is_valid() -> bool:
	if starting_drivers.has(null) or starting_kart_types.has(null) or starting_items.has(null):
		return false
	if normal_chest_money_min > normal_chest_money_max:
		return false
	if gold_chest_money_min > gold_chest_money_max:
		return false
	if chapter_chest_money_min > chapter_chest_money_max:
		return false
	if mastery_thresholds.size() != 3:
		return false
	return mastery_thresholds[0] <= mastery_thresholds[1] and mastery_thresholds[1] <= mastery_thresholds[2]
