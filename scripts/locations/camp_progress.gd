extends RefCounted

enum Step { WALK, SPRINT, JUMP, DODGE, MELEE, SNOW, COMPLETE }

const SAVE_PATH := "user://camp_progress.cfg"
const SECTION := "snow_threshold"
const SHARDS := ["warrior_village", "mage_village", "watch_village"]

var valid := false
var shield := false
var potions := 0
var collections := PackedStringArray()
var artifacts := PackedStringArray()
var defeated := PackedStringArray()
var seconds := 0.0
var throne_claimed := false
var guide_seen := false
var step := Step.WALK
var chapter := 0
var route := -1
var arrival_from_north := false
var saved_position := Vector3.INF
var saved_hp := 0
var furthest := 0
var story := PackedInt32Array([0, 0, 0, 0, 0])
var shards := PackedStringArray()

func load_progress() -> void:
	var config := ConfigFile.new()
	var error := config.load(SAVE_PATH)
	if error != OK:
		if error != ERR_FILE_NOT_FOUND:
			push_warning("Unable to read campaign progress: %s" % error_string(error))
		return
	var legacy_step: Variant = config.get_value(SECTION, "tutorial_step", null)
	var campaign_chapter: Variant = config.get_value("journey", "chapter", null)
	if legacy_step is not int and campaign_chapter is not int:
		return
	valid = true
	shield = config.get_value("inventory", "shield", false) == true
	var count: Variant = config.get_value("inventory", "potions", 0)
	potions = clampi(count, 0, 99) if count is int else 0
	var opened: Variant = config.get_value("inventory", "collections", PackedStringArray())
	collections = opened if opened is PackedStringArray else PackedStringArray()
	var saved_defeated: Variant = config.get_value("journey", "defeated", PackedStringArray())
	defeated = saved_defeated if saved_defeated is PackedStringArray else PackedStringArray()
	var found: Variant = config.get_value("inventory", "artifacts", PackedStringArray())
	artifacts = found if found is PackedStringArray else PackedStringArray()
	var elapsed: Variant = config.get_value("journey", "seconds", 0.0)
	seconds = clampf(float(elapsed), 0.0, 1e8) if elapsed is float and is_finite(elapsed) else 0.0
	throne_claimed = config.get_value("journey", "throne_claimed", false) == true
	var seen: Variant = config.get_value(SECTION, "guide_seen", false)
	guide_seen = seen is bool and seen
	var saved_step: Variant = config.get_value(SECTION, "tutorial_step", Step.WALK)
	if saved_step is int:
		step = clampi(saved_step, Step.WALK, Step.COMPLETE) as Step
	var saved_chapter: Variant = config.get_value("journey", "chapter", 0)
	if saved_chapter is int:
		chapter = clampi(saved_chapter, 0, 4)
	var path: Variant = config.get_value("journey", "route", -1)
	route = clampi(path, -1, 3) if path is int else -1
	arrival_from_north = config.get_value("journey", "arrival_from_north", false) == true
	var point: Variant = config.get_value("journey", "position", Vector3.INF)
	saved_position = point if point is Vector3 and point.is_finite() and point.length() < 1000 else Vector3.INF
	var hp: Variant = config.get_value("journey", "hp", 0)
	saved_hp = maxi(0, hp) if hp is int else 0
	var far: Variant = config.get_value("journey", "furthest", chapter)
	furthest = clampi(far, chapter, 4) if far is int else chapter
	var saved_story: Variant = config.get_value("journey", "story", PackedInt32Array())
	if saved_story is PackedInt32Array:
		for index in mini(saved_story.size(), story.size()):
			story[index] = clampi(saved_story[index], 0, 3)
	shield = shield or story[3] == 3
	if not config.has_section_key("journey", "throne_claimed") and story[4] == 3:
		throne_claimed = true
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

func enter_chapter(next: int, next_route := -1, north := false) -> bool:
	var previous := chapter
	var last_furthest := furthest
	var old_route := route
	var old_arrival := arrival_from_north
	var old_position := saved_position
	var old_hp := saved_hp
	route = next_route
	arrival_from_north = north
	saved_position = Vector3.INF
	saved_hp = 0
	chapter = next
	furthest = maxi(furthest, chapter)
	if _save():
		return true
	route = old_route
	arrival_from_north = old_arrival
	saved_position = old_position
	saved_hp = old_hp
	chapter = previous
	furthest = last_furthest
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
	var previous_shield := shield
	if location == 3:
		shield = true
	shards.append(SHARDS[location - 1])
	story[location] = 3
	if _save():
		return true
	shield = previous_shield
	shards.remove_at(shards.size() - 1)
	story[location] = previous
	return false

func collect(id: String, artifact: String, amount: int) -> bool:
	if collections.has(id):
		return false
	var old_count := potions
	var new_artifact := not artifact.is_empty() and not artifacts.has(artifact)
	if new_artifact:
		artifacts.append(artifact)
	potions = mini(99, potions + amount)
	collections.append(id)
	if _save():
		return true
	collections.remove_at(collections.size() - 1)
	if new_artifact:
		artifacts.remove_at(artifacts.size() - 1)
	potions = old_count
	return false

func claim_throne() -> bool:
	if throne_claimed or story[4] < 3:
		return false
	throne_claimed = true
	if _save():
		return true
	throne_claimed = false
	return false

func save() -> bool:
	return _save()

func _save() -> bool:
	var config := ConfigFile.new()
	config.set_value(SECTION, "guide_seen", guide_seen)
	config.set_value(SECTION, "tutorial_step", int(step))
	config.set_value("crown", "shards", shards)
	config.set_value("journey", "chapter", chapter)
	config.set_value("journey", "furthest", furthest)
	config.set_value("journey", "route", route)
	config.set_value("journey", "arrival_from_north", arrival_from_north)
	if saved_position.is_finite():
		config.set_value("journey", "position", saved_position)
	config.set_value("journey", "hp", saved_hp)
	config.set_value("journey", "story", story)
	config.set_value("inventory", "shield", shield)
	config.set_value("inventory", "potions", potions)
	config.set_value("inventory", "collections", collections)
	config.set_value("inventory", "artifacts", artifacts)
	config.set_value("journey", "seconds", seconds)
	config.set_value("journey", "defeated", defeated)
	config.set_value("journey", "throne_claimed", throne_claimed)
	var temporary := SAVE_PATH + ".tmp"
	var error := config.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, SAVE_PATH)
	if error != OK:
		push_warning("Unable to save campaign progress: %s" % error_string(error))
	if error == OK:
		valid = true
	return error == OK
