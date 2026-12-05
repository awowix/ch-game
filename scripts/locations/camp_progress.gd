extends RefCounted

enum Step { WALK, SPRINT, JUMP, DODGE, MELEE, SNOW, COMPLETE }

const SAVE_PATH := "user://camp_progress.cfg"
const SECTION := "snow_threshold"
const SHARDS := ["warrior_village", "mage_village", "watch_village"]

var guide_seen := false
var step := Step.WALK
var chapter := 0
var story := PackedInt32Array([0, 0, 0, 0, 0])
var shards := PackedStringArray()

func load_progress() -> void:
	var config := ConfigFile.new()
	var error := config.load(SAVE_PATH)
	if error != OK:
		if error != ERR_FILE_NOT_FOUND:
			push_warning("Unable to read campaign progress: %s" % error_string(error))
		return
	var seen: Variant = config.get_value(SECTION, "guide_seen", false)
	guide_seen = seen is bool and seen
	var saved_step: Variant = config.get_value(SECTION, "tutorial_step", Step.WALK)
	if saved_step is int:
		step = clampi(saved_step, Step.WALK, Step.COMPLETE) as Step
	var saved_chapter: Variant = config.get_value("journey", "chapter", 0)
	if saved_chapter is int:
		chapter = clampi(saved_chapter, 0, 4)
	var saved_story: Variant = config.get_value("journey", "story", PackedInt32Array())
	if saved_story is PackedInt32Array:
		for index in mini(saved_story.size(), story.size()):
			story[index] = clampi(saved_story[index], 0, 3)
	var saved_shards: Variant = config.get_value("crown", "shards", PackedStringArray())
	if saved_shards is PackedStringArray:
		for id in SHARDS:
			if saved_shards.has(id):
				shards.append(id)

func acknowledge_guide() -> void:
	if not guide_seen:
		guide_seen = true
		_save()

func advance() -> void:
	if step < Step.COMPLETE:
		step = (step + 1) as Step
		_save()

func enter_chapter(next: int) -> bool:
	var previous := chapter
	chapter = next
	if _save():
		return true
	chapter = previous
	return false

func set_stage(location: int, stage: int) -> bool:
	if stage <= story[location]:
		return true
	var previous := story[location]
	story[location] = stage
	if _save():
		return true
	story[location] = previous
	return false

func award(location: int) -> bool:
	if location < 1 or location > SHARDS.size() or shards.has(SHARDS[location - 1]):
		return false
	var previous := story[location]
	shards.append(SHARDS[location - 1])
	story[location] = 3
	if _save():
		return true
	shards.remove_at(shards.size() - 1)
	story[location] = previous
	return false

func _save() -> bool:
	var config := ConfigFile.new()
	config.set_value(SECTION, "guide_seen", guide_seen)
	config.set_value(SECTION, "tutorial_step", int(step))
	config.set_value("crown", "shards", shards)
	config.set_value("journey", "chapter", chapter)
	config.set_value("journey", "story", story)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("Unable to save campaign progress: %s" % error_string(error))
	return error == OK
