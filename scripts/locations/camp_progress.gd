extends RefCounted

enum Step { WALK, SPRINT, JUMP, DODGE, MELEE, SNOW, COMPLETE }

const SAVE_PATH := "user://camp_progress.cfg"
const SECTION := "snow_threshold"

var guide_seen := false
var step := Step.WALK
var shards := PackedStringArray()

func load_progress() -> void:
	var config := ConfigFile.new()
	var error := config.load(SAVE_PATH)
	if error != OK:
		if error != ERR_FILE_NOT_FOUND:
			push_warning("Unable to read tutorial progress: %s" % error_string(error))
		return
	var seen: Variant = config.get_value(SECTION, "guide_seen", false)
	guide_seen = seen is bool and seen
	var saved_step: Variant = config.get_value(SECTION, "tutorial_step", Step.WALK)
	if saved_step is int:
		step = clampi(saved_step, Step.WALK, Step.COMPLETE) as Step
	var saved_shards: Variant = config.get_value("crown", "shards", PackedStringArray())
	if saved_shards is PackedStringArray:
		for shard: String in saved_shards:
			if not shard.is_empty() and not shards.has(shard):
				shards.append(shard)

func acknowledge_guide() -> void:
	if not guide_seen:
		guide_seen = true
		_save()

func advance() -> void:
	if step < Step.COMPLETE:
		step = (step + 1) as Step
		_save()

func claim_shard(id: String) -> bool:
	if id.is_empty() or shards.has(id):
		return false
	shards.append(id)
	if _save():
		return true
	shards.remove_at(shards.size() - 1)
	return false

func _save() -> bool:
	var config := ConfigFile.new()
	config.set_value(SECTION, "guide_seen", guide_seen)
	config.set_value(SECTION, "tutorial_step", int(step))
	config.set_value("crown", "shards", shards)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("Unable to save tutorial progress: %s" % error_string(error))
	return error == OK
