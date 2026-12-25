class_name ChapterDef
extends Resource
## One career chapter (chapitre): ordered stages, item reserve, rare item,
## drivers to earn, kart type milestone, and themed cosmetics.

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var note: String = ""
@export var stages: Array[StageDef] = []

@export_group("Réserve et déblocages")
@export var chapter_items: Array[ItemDef] = []
@export var rare_item: ItemDef
@export var chapter_drivers: Array[CharacterDef] = []
@export var unlock_kart_type: KartStats
@export var chapter_cosmetics: PackedStringArray = PackedStringArray()
@export var completion_money_bonus: int = 150
@export var grants_mega_chest_on_complete: bool = true


func stage_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for st: StageDef in stages:
		if st != null:
			ids.append(st.id)
	return ids


func contains_stage(stage_id: StringName) -> bool:
	for st: StageDef in stages:
		if st != null and st.id == stage_id:
			return true
	return false


func find_stage(stage_id: StringName) -> StageDef:
	for st: StageDef in stages:
		if st != null and st.id == stage_id:
			return st
	return null


func is_valid() -> bool:
	if id.is_empty() or display_name.is_empty():
		return false
	if stages.is_empty() or stages.has(null):
		return false
	if chapter_items.has(null) or chapter_drivers.has(null):
		return false
	var seen_ids: Dictionary = {}
	for st: StageDef in stages:
		if not st.is_valid():
			return false
		if seen_ids.has(st.id):
			return false
		seen_ids[st.id] = true
	return completion_money_bonus >= 0
