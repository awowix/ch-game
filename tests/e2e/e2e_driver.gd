extends Node
## Drives the game for tests/e2e/e2e.tscn. Lives on the root so it survives scene changes.

const Progress := preload("res://scripts/locations/camp_progress.gd")
const GUARD_MODEL := "res://assets/models/snow_guard.glb"
const KEY_1 := 49
const KEY_2 := 50
const KEY_Q := 81
const KEY_E := 69
const KEY_W := 87
const KEY_D := 68
const KEY_SPACE := 32
const KEY_SHIFT := 4194325
const KEY_CTRL := 4194326
const KEY_ENTER := 4194309
const KEY_ESC := 4194305

var out_dir := "user://e2e"
var _shot_index := 0
var _results: Array[String] = []
var _failures := 0
var _pristine_run := PackedFloat32Array()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out_dir = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()

func _run() -> void:
	_pristine_run = _guard_run_hips()
	await _menu()
	await _intro()
	await _camp()
	await _skip_training()
	await _village()
	await _locations()
	_finish()

# --- Scenarios ---------------------------------------------------------------

func _menu() -> void:
	await _open("res://scenes/ui/main_menu.tscn", 1.5)
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "menu: the pointer is visible")
	await _shot("menu")
	# Settings: the difficulty picker, Normal unless the player chose otherwise.
	var fresh: Node = load("res://scripts/settings/game_settings.gd").new()
	_check(fresh.difficulty == GameSettings.Difficulty.NORMAL, "difficulty: Normal by default")
	fresh.free()
	var menu := get_tree().current_scene
	menu.get_node("%OpenSettings").pressed.emit()
	await _wait(0.6)
	var picker := menu.find_child("Difficulty", true, false) as OptionButton
	_check(picker != null and picker.is_visible_in_tree() and picker.selected == GameSettings.difficulty, "difficulty: picker in the settings shows the current level")
	await _shot("menu_settings")
	if picker != null:
		picker.select(2)
		picker.item_selected.emit(2)
	_check(GameSettings.difficulty == GameSettings.Difficulty.HARD, "difficulty: choosing Hard in the menu applies it")
	GameSettings.set_difficulty(GameSettings.Difficulty.NORMAL)
	menu.get_node("%Back").pressed.emit()
	await _wait(0.4)

func _intro() -> void:
	await _open("res://scenes/ui/intro.tscn", 3.5)
	await _shot("intro_scene1")
	for index in 7:
		await _tap(KEY_ENTER)
		await _wait(0.25)
		await _tap(KEY_ENTER)
		await _wait(1.6)
		await _shot("intro_step%d" % (index + 1))
	await _tap(KEY_ESC)
	await _wait(2.5)
	_check(_scene_path() == "res://scenes/locations/camp.tscn", "intro: Esc starts the game in the camp")

func _camp() -> void:
	if _scene_path() != "res://scenes/locations/camp.tscn":
		_check(Journey.new_game() == OK, "camp: new game")
		await _wait(2.0)
	var camp := get_tree().current_scene
	var hero := _hero()
	await _settle(hero)
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "camp: the mouse is captured in play")
	_check(_crosshair_visible(), "camp: the crosshair is on screen")
	_check(get_tree().current_scene.find_children("WeaponInventory", "", true, false).is_empty(), "hud: only one weapon bar")
	await _shot("camp_start")

	_step_is(Progress.Step.WALK, "tutorial: starts at walking")
	await _hold([KEY_W], 1.6)
	_step_is(Progress.Step.LOOK, "tutorial: walking done")
	var yaw: float = hero.orbit.rotation.y
	for index in 12:
		_move_mouse(Vector2(28, 0))
		await _frames(2)
	_check(absf(hero.orbit.rotation.y - yaw) > 0.3, "controls: moving the mouse turns the camera without holding a button")
	_step_is(Progress.Step.SPRINT, "tutorial: looking done")
	await _shot("camp_look")
	await _hold([KEY_SHIFT, KEY_W], 1.6)
	_step_is(Progress.Step.JUMP, "tutorial: sprint done")
	await _tap(KEY_SPACE)
	await _wait(0.25)
	await _shot("camp_jump")
	await _wait(0.8)
	_step_is(Progress.Step.DODGE, "tutorial: jump done")
	await _tap(KEY_CTRL)
	await _wait(0.12)
	await _shot("camp_dodge")
	await _wait(0.6)
	_step_is(Progress.Step.MELEE, "tutorial: dodge done")

	var dummy: Node3D = camp.dummy
	await _approach(hero, dummy, 1.35)
	await _aim_at(hero, dummy.global_position + Vector3.UP * 0.9)
	_check(hero.hovered_enemy == dummy, "crosshair: the dummy under the crosshair is targeted")
	await _shot("camp_aim_dummy")
	_click()
	await _wait(0.12)
	await _shot("camp_punch")
	await _wait(0.6)
	_step_is(Progress.Step.SELECT, "tutorial: melee hit the dummy")

	_check(not hero.magic_selected, "weapons: fists in hand before pressing 2")
	await _tap(KEY_2)
	await _wait(0.3)
	_check(hero.magic_selected, "weapons: key 2 draws the staff")
	_step_is(Progress.Step.SNOW, "tutorial: staff selected")
	await _shot("camp_staff_selected")
	await _tap(KEY_1)
	await _wait(0.2)
	_check(not hero.magic_selected, "weapons: key 1 goes back to fists")
	await _tap(KEY_2)
	await _wait(0.2)

	dummy = camp.dummy
	await _approach(hero, dummy, 5.5)
	await _aim_at(hero, dummy.global_position + Vector3.UP * 0.9)
	_check(hero.hovered_enemy == dummy, "crosshair: targets the frost dummy")
	_click()
	await _wait(0.35)
	await _shot("camp_cast")
	await _wait(1.4)
	_step_is(Progress.Step.INTERACT, "tutorial: frost bolt hit the dummy")

	var spot: Node3D = camp.snow_spot
	await _place(hero, spot.global_position + Vector3(0, 0, 1.2))
	await _wait(0.3)
	await _shot("camp_interact_prompt")
	await _tap(KEY_E)
	await _wait(0.6)
	_check(Journey.progress.step == Progress.Step.COMPLETE, "tutorial: interaction finishes the tutorial")
	await _wait(0.5)
	await _shot("camp_gate_open")

	# Back against the east palisade (x = 13.61) with the camera looking in from outside:
	# the camera arm must stop at the wall instead of showing the world from behind it.
	var edge: Vector3 = camp.to_global(Vector3(12.9, 0, -4))
	await _place(hero, Vector3(edge.x, hero.global_position.y + 0.2, edge.z))
	hero.orbit.rotation.y = PI * 0.5
	hero.pitch.rotation.x = -0.22
	await _wait(0.4)
	var camera_x: float = camp.to_local(hero.camera.global_position).x
	_check(camera_x < 13.61, "camera: stays inside the palisade at the map edge (x %.2f)" % camera_x)
	await _shot("camp_edge_camera")

	# The guards: fight one with fists and watch its health drop.
	var guards: Array = camp.guards.filter(func(guard: Node) -> bool: return is_instance_valid(guard))
	_check(guards.size() > 0, "camp: guards appear after the tutorial")
	if guards.size() > 0:
		var guard: Node3D = guards[0]
		var before: int = guard.get_node("Health").current
		await _tap(KEY_1)
		for swing in 4:
			if not is_instance_valid(guard) or not hero.active:
				break
			await _approach(hero, guard, 1.3)
			await _aim_at(hero, guard.global_position + Vector3.UP * 0.9)
			_click()
			await _wait(0.5)
			if swing == 1:
				await _shot("camp_guard_fight")
		var after: int = guard.get_node("Health").current if is_instance_valid(guard) else 0
		_check(after < before, "combat: punches damage a guard (%d -> %d)" % [before, after])

func _skip_training() -> void:
	# A fresh game, skipped from the pause menu with a real click on its button.
	_check(Journey.new_game() == OK, "skip: new game")
	await _wait(2.0)
	var camp := get_tree().current_scene
	await _settle(_hero())
	_check(camp.hud.can_skip(), "skip: offered during training")
	await _shot("camp_skip_hint")
	await _tap(KEY_ESC)
	await _wait(0.4)
	var entry := _find_button(camp, "SKIP_TRAINING")
	_check(entry != null and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "skip: the pause menu has it, with the pointer free")
	await _shot("camp_skip_pause")
	if entry != null:
		_click_at(entry.get_global_rect().get_center())
	await _wait(0.6)
	_check_skipped(camp, "pause menu")
	await _shot("camp_skipped")
	# Another fresh game, skipped in play with the K key.
	_check(Journey.new_game() == OK, "skip: second new game")
	await _wait(2.0)
	camp = get_tree().current_scene
	await _settle(_hero())
	await _tap(KEY_K)
	await _wait(0.6)
	_check_skipped(camp, "K key")
	await _difficulty(camp)

## Difficulty must change the fight itself: a real guard strikes the hero on each level.
func _difficulty(camp: Node) -> void:
	var hero := _hero()
	var guard: CharacterBody3D = load("res://scenes/characters/guard.tscn").instantiate()
	guard.get_node("Health").maximum = 72
	guard.target = hero
	guard.position = camp.to_local(hero.global_position + hero.global_basis.z * -1.2)
	camp.add_child(guard)
	await _wait(0.3)
	var expected_hp := {0: 50, 1: 72, 2: 101}
	var expected_hit := {0: 11, 1: 18, 2: 27}
	for level in [0, 1, 2]:
		GameSettings.set_difficulty(level)
		var health: Node = guard.get_node("Health")
		_check(health.maximum == expected_hp[level], "difficulty %s: guard health %d (expected %d)" % [GameSettings.DIFFICULTY_NAMES[level], health.maximum, expected_hp[level]])
		hero.health.restore()
		guard.global_position = hero.global_position + hero.global_basis.z * -1.2
		var before: int = hero.health.current
		var taken := 0
		for frame in 240:
			await get_tree().physics_frame
			if hero.health.current < before:
				taken = before - hero.health.current
				break
		_check(taken == expected_hit[level], "difficulty %s: a guard strike takes %d HP (expected %d)" % [GameSettings.DIFFICULTY_NAMES[level], taken, expected_hit[level]])
		if level == 2:
			await _shot("difficulty_hard_hit")
		await _wait(1.2)
	GameSettings.set_difficulty(GameSettings.Difficulty.NORMAL)
	guard.queue_free()
	hero.health.restore()

func _check_skipped(camp: Node, how: String) -> void:
	var progress := Journey.progress
	_check(progress.step == Progress.Step.COMPLETE and progress.story[0] == 3 and not get_tree().paused, "skip (%s): training counts as done (step %d, story %d)" % [how, progress.step, progress.story[0]])
	_check(not camp.hud.can_skip(), "skip (%s): the hint hides afterwards" % how)
	_check(camp.guards.is_empty() and not is_instance_valid(camp.gate), "skip (%s): no guards, the gate is gone" % how)

func _find_button(root: Node, text: String) -> Button:
	for node in root.find_children("*", "Button", true, false):
		if (node.text == text or node.text == tr(text)) and node.is_visible_in_tree():
			return node
	return null

func _village() -> void:
	# Two shards: sword, staff and frost wave, and two followers.
	var progress := Journey.progress
	progress.valid = true
	progress.step = Progress.Step.COMPLETE
	progress.shards = PackedStringArray(["warrior_village", "mage_village"])
	progress.story = PackedInt32Array([3, 3, 3, 0, 0])
	progress.furthest = 3
	progress.chapter = 1
	progress.saved_position = Vector3.INF
	await _open("res://scenes/locations/warrior_village.tscn", 3.0)
	var hero := _hero()
	await _settle(hero)
	_check(hero.crown_rank == 2, "village: crown rank 2 with two shards")
	await _shot("village_start")
	await _tap(KEY_1)
	await _wait(0.2)
	_check(not hero.magic_selected and hero.warrior.weapon.visible, "weapons: key 1 holds the sword")
	await _shot("village_sword")
	_click()
	await _wait(0.3)
	await _shot("village_sword_swing")
	await _wait(0.5)
	await _tap(KEY_2)
	await _wait(0.2)
	_check(hero.magic_selected and hero.warrior.staff.visible, "weapons: key 2 holds the staff")
	_click()
	await _wait(0.4)
	await _shot("village_staff_cast")
	await _wait(0.8)
	await _tap(KEY_Q)
	await _wait(0.3)
	_check(hero.wave_cooldown > 0.0, "weapons: Q casts the frost wave")
	await _shot("village_wave")
	await _wait(1.0)
	await _shot("village_wave_cooldown")

	# Windows over the game hand the pointer back, and closing them takes it again.
	for window in [[73, "inventory"], [4194332, "guide"], [KEY_ESC, "pause"]]:
		await _tap(window[0])
		await _wait(0.4)
		_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and get_tree().paused, "%s: opens, pauses and frees the pointer" % window[1])
		await _shot("village_" + window[1])
		if window[1] == "pause":
			var settings := _find_button(get_tree().current_scene, "SETTINGS")
			if settings != null:
				settings.pressed.emit()
			await _wait(0.3)
			var picker := get_tree().current_scene.find_child("Difficulty", true, false) as OptionButton
			_check(picker != null and picker.is_visible_in_tree() and picker.selected == GameSettings.difficulty, "difficulty: the pause settings have the picker too")
			await _shot("village_pause_settings")
		await _tap(4194332 if window[1] == "guide" else KEY_ESC)
		await _wait(0.4)
		hero._window_focused = true
		_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not get_tree().paused, "%s: closing returns to play" % window[1])

	# Followers running beside the hero: hips must stay near their rest height.
	await _tap(KEY_1)
	var allies := get_tree().get_nodes_in_group("allies")
	_check(allies.size() == 2, "village: two followers")
	var worst := 0.0
	var airborne := 0
	Input.action_press(&"walk_forward")
	Input.action_press(&"sprint")
	for frame in 16:
		await _wait(0.2)
		for ally: Node3D in allies:
			worst = maxf(worst, _hip_lift(ally))
			if not ally.is_on_floor():
				airborne += 1
		if frame % 4 == 1:
			await _shot("village_run_%d" % frame)
	Input.action_release(&"sprint")
	Input.action_release(&"walk_forward")
	_check(worst < 0.3, "animation: followers' hips stay within 0.3 m of rest while running (worst %.2f m)" % worst)
	_check(airborne <= 4, "animation: followers stay on the ground while running (%d airborne samples)" % airborne)
	# Side view of the hero's own walk and run.
	Input.action_press(&"walk_right")
	await _wait(0.6)
	await _shot("hero_walk_side")
	Input.action_press(&"sprint")
	await _wait(0.6)
	await _shot("hero_run_side_a")
	await _wait(0.17)
	await _shot("hero_run_side_b")
	Input.action_release(&"sprint")
	Input.action_release(&"walk_right")
	var after := _guard_run_hips()
	_check(after == _pristine_run, "animation: the shared Run clip of the guard model is untouched")

func _locations() -> void:
	for path in ["res://scenes/locations/mage_village.tscn", "res://scenes/locations/watch_village.tscn", "res://scenes/locations/kingdom.tscn"]:
		await _open(path, 3.0)
		var hero := _hero()
		if hero == null:
			_check(false, "location loads with a hero: " + path)
			continue
		await _settle(hero)
		await _shot(path.get_file().get_basename())
	await _outro(get_tree().current_scene)

## The ending after the first coronation, played over the paused castle as _claim_throne does.
func _outro(castle: Node) -> void:
	var hero := _hero()
	hero.set_controls_captured(false)
	Journey.progress.vow = 1
	var state := {"done": false}
	var play := func() -> void:
		await castle._play_outro()
		state.done = true
	play.call()
	await _wait(2.5)
	_check(get_tree().paused, "outro: the castle pauses under the ending")
	await _shot("outro_start")
	for step in 16:
		if state.done:
			break
		await _tap(KEY_ENTER)
		await _wait(0.3)
		await _tap(KEY_ENTER)
		await _wait(2.4)
		await _shot("outro_step%d" % (step + 1))
	for second in 12:
		if state.done:
			break
		await _wait(1.0)
	_check(state.done and not get_tree().paused, "outro: plays to the end and hands the castle back")
	# Then the victory card, as after the coronation; shown in English and in Russian.
	var locale := TranslationServer.get_locale()
	for language in ["en", "ru"]:
		TranslationServer.set_locale(language)
		castle.overlay.victory()
		await _wait(1.0)
		_check(get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "victory (%s): the card pauses and frees the pointer" % language)
		await _shot("victory_" + language)
		await _tap(KEY_ESC)
		await _wait(0.4)
		_check(not get_tree().paused, "victory (%s): Continue exploring returns to play" % language)
	TranslationServer.set_locale(locale)

# --- Helpers -----------------------------------------------------------------

func _open(path: String, settle: float) -> void:
	get_tree().paused = false
	var error := get_tree().change_scene_to_file(path)
	_check(error == OK, "scene opens: " + path)
	await get_tree().scene_changed
	await _wait(settle)

func _scene_path() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if scene != null else ""

func _hero() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("hero") as CharacterBody3D

## The test window may start without focus; play as if it had it.
func _settle(hero: CharacterBody3D) -> void:
	hero._window_focused = true
	hero.set_controls_captured(true)
	await _frames(3)

func _crosshair_visible() -> bool:
	for node in get_tree().root.find_children("Crosshair", "TextureRect", true, false):
		if (node as Control).is_visible_in_tree():
			return true
	return false

func _step_is(step: int, label: String) -> void:
	_check(Journey.progress.step == step, "%s (step %d, expected %d)" % [label, Journey.progress.step, step])

func _approach(hero: CharacterBody3D, target: Node3D, distance: float) -> void:
	var away := (hero.global_position - target.global_position) * Vector3(1, 0, 1)
	if away.length() < 0.1:
		away = Vector3.BACK
	await _place(hero, target.global_position + away.normalized() * distance + Vector3.UP * 0.1)

func _place(hero: CharacterBody3D, point: Vector3) -> void:
	hero.global_position = point
	hero.velocity = Vector3.ZERO
	hero.reset_physics_interpolation()
	await _frames(4)

## Turns the camera until the crosshair rests on the point.
func _aim_at(hero: CharacterBody3D, point: Vector3) -> void:
	var camera: Camera3D = hero.camera
	var flat := (point - hero.global_position) * Vector3(1, 0, 1)
	hero.orbit.global_rotation.y = atan2(-flat.x, -flat.z)
	hero.pitch.rotation.x = -0.15
	for attempt in 10:
		await get_tree().physics_frame
		var center: Vector2 = hero.crosshair()
		var focal := center.y / tan(deg_to_rad(camera.fov) * 0.5)
		var offset := camera.unproject_position(point) - center
		if offset.length() < 2.0:
			break
		hero.orbit.rotate_y(-atan(offset.x / focal))
		hero.pitch.rotation.x = clampf(hero.pitch.rotation.x - atan(offset.y / focal), -1.21, 0.83)
	await _frames(2)

func _hip_lift(unit: Node3D) -> float:
	var skeleton := unit.find_child("Skeleton3D", true, false) as Skeleton3D
	var hips := skeleton.find_bone("Hips")
	if hips < 0:
		return 0.0
	var lift := skeleton.get_bone_global_pose(hips).origin.y - skeleton.get_bone_global_rest(hips).origin.y
	return lift * skeleton.global_basis.get_scale().y

func _guard_run_hips() -> PackedFloat32Array:
	var values := PackedFloat32Array()
	var model := (load(GUARD_MODEL) as PackedScene).instantiate()
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null and player.has_animation(&"Run"):
		var clip := player.get_animation(&"Run")
		for track in clip.get_track_count():
			if clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
				for key in clip.track_get_key_count(track):
					values.append((clip.track_get_key_value(track, key) as Vector3).y)
			elif clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and clip.track_get_key_count(track) > 0:
				values.append((clip.track_get_key_value(track, 0) as Quaternion).x)
	model.free()
	return values

func _key_event(code: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.keycode = code as Key
	event.pressed = pressed
	Input.parse_input_event(event)

func _tap(code: int) -> void:
	_key_event(code, true)
	await _frames(3)
	_key_event(code, false)
	await _frames(2)

func _hold(codes: Array, seconds: float) -> void:
	for code: int in codes:
		_key_event(code, true)
	await _wait(seconds)
	for code: int in codes:
		_key_event(code, false)
	await _frames(2)

func _click() -> void:
	var center := get_viewport().get_visible_rect().size * 0.5
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = center
		event.global_position = center
		Input.parse_input_event(event)

func _click_at(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = point
		event.global_position = point
		Input.parse_input_event(event)

func _move_mouse(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	event.screen_relative = relative
	event.position = get_viewport().get_visible_rect().size * 0.5
	Input.parse_input_event(event)

func _frames(count: int) -> void:
	for index in count:
		await get_tree().process_frame

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	_shot_index += 1
	var path := out_dir.path_join("%02d_%s.png" % [_shot_index, label])
	get_viewport().get_texture().get_image().save_png(path)

func _check(passed: bool, label: String) -> void:
	_results.append(("PASS  " if passed else "FAIL  ") + label)
	print(_results[-1])
	if not passed:
		_failures += 1

func _finish() -> void:
	_results.append("%d checks, %d failed" % [_results.size(), _failures])
	var report := FileAccess.open(out_dir.path_join("report.txt"), FileAccess.WRITE)
	if report != null:
		report.store_string("\n".join(_results) + "\n")
	print(_results[-1])
	get_tree().quit(1 if _failures > 0 else 0)
