extends RefCounted

enum Step { WALK, SPRINT, JUMP, DODGE, MELEE, SNOW, COMPLETE }

const SAVE_PATH := "user://camp_progress.cfg"
const SECTION := "snow_threshold"

var guide_seen := false
var step := Step.WALK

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

func acknowledge_guide() -> void:
	if not guide_seen:
		guide_seen = true
		_save()

func advance() -> void:
	if step < Step.COMPLETE:
		step = (step + 1) as Step
		_save()

func _save() -> void:
	var config := ConfigFile.new()
	config.set_value(SECTION, "guide_seen", guide_seen)
	config.set_value(SECTION, "tutorial_step", int(step))
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("Unable to save tutorial progress: %s" % error_string(error))
