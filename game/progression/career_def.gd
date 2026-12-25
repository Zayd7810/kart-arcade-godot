class_name CareerDef
extends Resource
## Full career definition: global progression settings, ordered chapters,
## and general cosmetic catalogue available across chests.

@export var display_name: String = ""
@export var settings: ProgressionSettings
@export var chapters: Array[ChapterDef] = []
@export var general_cosmetics: PackedStringArray = PackedStringArray()


func find_chapter(chapter_id: StringName) -> ChapterDef:
	for ch: ChapterDef in chapters:
		if ch != null and ch.id == chapter_id:
			return ch
	return null


func find_chapter_for_stage(stage_id: StringName) -> ChapterDef:
	for ch: ChapterDef in chapters:
		if ch != null and ch.contains_stage(stage_id):
			return ch
	return null


func find_stage(stage_id: StringName) -> StageDef:
	for ch: ChapterDef in chapters:
		if ch != null:
			var st: StageDef = ch.find_stage(stage_id)
			if st != null:
				return st
	return null


func is_valid() -> bool:
	if display_name.is_empty() or settings == null or not settings.is_valid():
		return false
	if chapters.is_empty() or chapters.has(null):
		return false
	var seen_chapters: Dictionary = {}
	var seen_stages: Dictionary = {}
	for ch: ChapterDef in chapters:
		if not ch.is_valid() or seen_chapters.has(ch.id):
			return false
		seen_chapters[ch.id] = true
		for st: StageDef in ch.stages:
			if seen_stages.has(st.id):
				return false
			seen_stages[st.id] = true
	return true
