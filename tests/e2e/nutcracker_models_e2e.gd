extends Node
## E2E-проверка новых моделей Щелкунчика в реальной сцене королевства (глава 4).
## Запускает уровень в окне игры, проходит бой с солдатами, босса (фаза I -> берсерк -> смерть) и коронацию,
## проверяет модели/скелет/анимации/меч и сохраняет скриншоты игрового окна.
##
## Запуск из корня проекта (нужно окно, не --headless):
##   godot --path . --resolution 1280x720 res://tests/e2e/nutcracker_models_e2e.tscn -- --out=<папка для скриншотов>
## Сохранение игрока (user://camp_progress.cfg) копируется перед тестом и восстанавливается после.

const Progress := preload("res://scripts/locations/camp_progress.gd")
const Boss := preload("res://scripts/characters/nutcracker.gd")
const KINGDOM := "res://scenes/locations/kingdom.tscn"
const BASIC := "res://assets/models/basic_nutcracker_rig.scn"
const BERSERK := "res://assets/models/barserk_nutcracker_rig.scn"
const BACKUP := "user://camp_progress.cfg.e2e-backup"

var out_dir := "user://e2e/nutcracker"
var level: Node3D
var checks := 0
var failures: PackedStringArray = []
var shots := 0
var _closeup: Camera3D

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_backup_save()
	await get_tree().process_frame
	await _soldiers_case()
	await _boss_case()
	await _coronation_case()
	_restore_save()
	print("E2E RESULT: %d checks, %d failures" % [checks, failures.size()])
	for failure in failures:
		print("E2E FAIL: ", failure)
	get_tree().quit(0 if failures.is_empty() else 1)

# --- Сценарий 1: солдаты-щелкунчики ---------------------------------------------------------

func _soldiers_case() -> void:
	print("== soldiers")
	await _open_level(0)
	var player: CharacterBody3D = level.player
	await _walk(player, Vector3(0, 0, -1), func() -> bool: return level.opponents.size() > 0, 6.0)
	_check(level.opponents.size() == 4, "в главе 4 появились 4 солдата (есть %d)" % level.opponents.size())
	for unit: CharacterBody3D in level.opponents:
		var model := unit.get_node("Visual/Warrior/Model") as Node3D
		_check(model.scene_file_path == BASIC, "%s одет в basic_nutcracker (%s)" % [unit.name, model.scene_file_path])
		_check(is_equal_approx(model.scale.x, 0.81), "%s: масштаб модели 0.81" % unit.name)
		_check_rig(model, unit.name)
		var warrior: Node = unit.get_node("Visual/Warrior")
		_check(warrior.animation_tree != null and warrior.animation_tree.active, "%s: AnimationTree активен" % unit.name)
		if not unit.ranged:
			_check(is_instance_valid(warrior.weapon), "%s: меч закреплён в руке" % unit.name)
		var body := model.find_child("Body", true, false) as MeshInstance3D
		var uniform := body.get_surface_override_material(0) as BaseMaterial3D
		var expected := "steel" if unit.ranged else "plum"
		_check(uniform != null and uniform.albedo_texture != null and uniform.albedo_texture.resource_path.ends_with("soldier_%s.png" % expected),
			"%s: мундир %s (%s), не красный как у босса" % [unit.name, expected, uniform.albedo_texture.resource_path if uniform != null and uniform.albedo_texture != null else "нет"])
	await _seconds(0.6)
	_aim_camera(player, level.opponents[0].global_position)
	await _shot("01_soldiers_spawned")
	var nearest: CharacterBody3D = level.opponents[0]
	await _closeup_of(nearest, 3.4, 1.0)
	await _shot("02_soldier_closeup")
	_release_closeup()
	await _closeup_of(level.opponents[1], 3.4, 1.0)
	await _shot("02b_ranged_soldier_closeup")
	_release_closeup()
	# Подпускаем ближайшего солдата и даём ему атаковать.
	player.global_position = nearest.global_position + Vector3(0, 0, 2.3)
	player.reset_physics_interpolation()
	var hp_before: int = player.health.current
	var attacked := false
	for i in 90:
		await _seconds(0.1)
		_aim_camera(player, nearest.global_position)
		if nearest.strike_warning.visible and not attacked:
			attacked = true
			await _seconds(0.25)
			await _shot("03_soldier_attacks")
		if player.health.current < hp_before and attacked:
			break
	_check(attacked, "солдат замахнулся на игрока")
	_check(player.health.current < hp_before, "удар солдата снял здоровье (%d -> %d)" % [hp_before, player.health.current])
	player.health.restore()
	var feet := _bone_y(nearest, "Foot.L")
	var head := _bone_y(nearest, "Head")
	_check(feet < 0.35 and head > 0.8 and head < 1.6, "пропорции солдата: стопа %.2f, голова %.2f м над землёй" % [feet, head])
	nearest.receive_hit(9999, 0.0, &"melee")
	await _seconds(0.12)
	await _shot("04_soldier_dies")
	await _seconds(1.0)
	_close_level()

# --- Сценарий 2: босс ------------------------------------------------------------------------

func _boss_case() -> void:
	print("== boss")
	await _open_level(2)
	var player: CharacterBody3D = level.player
	await _walk(player, Vector3(0, 0, -1), func() -> bool: return is_instance_valid(level._boss), 6.0)
	var boss: CharacterBody3D = level._boss
	_check(is_instance_valid(boss), "босс появился при входе в тронный зал")
	if not is_instance_valid(boss):
		_close_level()
		return
	_aim_camera(player, boss.global_position)
	await _seconds(0.5)
	await _shot("05_boss_intro_dialogue")
	for i in 12:
		if boss.engaged:
			break
		_press(&"interact")
		await _seconds(0.25)
	_check(boss.engaged, "диалог пройден клавишей взаимодействия, дуэль началась")
	_check(boss.model.scene_file_path == BASIC, "фаза I: модель basic_nutcracker (%s)" % boss.model.scene_file_path)
	_check_rig(boss.model, "босс I")
	_check(boss.animation.get_animation_list().size() >= 12, "фаза I: перенесены все анимации (%d)" % boss.animation.get_animation_list().size())
	_check_sword(boss, "фаза I")
	var head := _bone_y(boss, "Head")
	_check(head > 1.0 and head < 1.8, "фаза I: голова на высоте %.2f м" % head)
	await _closeup_of(boss, 4.2, 1.15)
	await _shot("06_boss_phase1_closeup")
	_release_closeup()
	# Ждём атаку и снимаем замах.
	player.global_position = boss.global_position + Vector3(0, 0, 4.0)
	player.reset_physics_interpolation()
	var swung := await _wait_strike(boss, player, "07_boss_phase1_attack")
	_check(swung, "босс фазы I атакует (анимация удара с мечом)")
	var hp_before: int = player.health.current
	await _seconds(1.2)
	_check(player.health.current <= hp_before, "здоровье игрока изменилось корректно")
	player.health.restore()
	# Переход во вторую фазу.
	var old_model: Node3D = boss.model
	boss.receive_hit(boss.health.current, 0.0, &"melee")
	_check(boss.state == Boss.State.TRANSFORM, "при 30% здоровья начинается трансформация")
	await _seconds(0.45)
	_aim_camera(player, boss.global_position, 9.0)
	await _shot("08_boss_transforming")
	for i in 80:
		if boss.state != Boss.State.TRANSFORM:
			break
		_aim_camera(player, boss.global_position, 9.0)
		await _seconds(0.1)
	_check(boss.phase == 2, "босс перешёл во вторую фазу")
	_check(not is_instance_valid(old_model), "старая модель удалена")
	_check(boss.model.scene_file_path == BERSERK, "фаза II: модель barserk_nutcracker (%s)" % boss.model.scene_file_path)
	_check(boss.visual.get_children().filter(func(n: Node) -> bool: return n.name == "Model").size() == 1, "в Visual ровно одна модель")
	_check(is_equal_approx(boss.visual.scale.x, 2.5), "фаза II: босс вырос в 2.5 раза (%.2f)" % boss.visual.scale.x)
	_check_rig(boss.model, "босс II")
	_check_sword(boss, "фаза II")
	_check(boss._damage_meshes.size() > 0 and boss._damage_meshes.all(func(m: Node) -> bool: return is_instance_valid(m)), "трещины накладываются на новую модель")
	var giant_head := _bone_y(boss, "Head")
	_check(giant_head > 3.4, "фаза II: голова гиганта на высоте %.2f м" % giant_head)
	_aim_camera(player, boss.global_position, 9.0)
	await _seconds(0.2)
	await _shot("09_boss_berserk")
	await _closeup_of(boss, 10.5, 2.7)
	await _shot("10_boss_berserk_closeup")
	_release_closeup()
	player.global_position = boss.global_position + Vector3(0, 0, 6.0)
	player.reset_physics_interpolation()
	var smashed := await _wait_strike(boss, player, "11_boss_berserk_attack", 9.0)
	_check(smashed, "берсерк атакует (удар/ударная волна)")
	player.health.restore()
	# Смерть.
	var finished := [false]
	boss.defeated.connect(func() -> void: finished[0] = true)
	var killed: bool = boss.receive_hit(boss.health.current + 10, 0.0, &"melee")
	var started := Time.get_ticks_msec()
	_check(killed and boss.state == Boss.State.DEAD, "смертельный удар принят (state=%d, hp=%d)" % [boss.state, boss.health.current])
	await _seconds(0.35)
	_aim_camera(player, boss.global_position, 9.0)
	await _shot("12_boss_death")
	for i in 40:
		if finished[0]:
			break
		await _seconds(0.1)
	_check(finished[0], "после анимации смерти босс сообщил о поражении (через %.1f с, paused=%s)" % [(Time.get_ticks_msec() - started) / 1000.0, get_tree().paused])
	_check(Journey.progress.story[4] == 3, "сюжет главы 4 перешёл к трону (stage=%d)" % Journey.progress.story[4])
	await _shot("13_after_victory")
	_close_level()

# --- Сценарий 3: коронация и корона на герое -------------------------------------------------

func _coronation_case() -> void:
	print("== coronation")
	await _open_level(3)
	var player: CharacterBody3D = level.player
	await _walk(player, Vector3(0, 0, -1), func() -> bool: return is_instance_valid(player.nearby_interaction), 15.0)
	_press(&"interact")
	for i in 60:
		if is_instance_valid(level._crown):
			break
		await _seconds(0.1)
	_check(is_instance_valid(level._crown), "у трона по E началась коронация и появилась корона")
	if not is_instance_valid(level._crown):
		_close_level()
		return
	var crown: Node3D = level._crown
	_check(crown.get_node_or_null("Band") is MeshInstance3D, "корона новая (обод с зубцами), а не цилиндр")
	_check((crown.get_parent() as BoneAttachment3D).bone_name == "Head", "корона закреплена на кости головы")
	await _seconds(0.9)
	await _shot("14_coronation_crown")
	for i in 60:
		if level.overlay._mode == &"victory":
			break
		await _seconds(0.1)
	await _shot("15_victory_panel")
	_press(&"ui_cancel")
	for i in 60:
		if not player.cinematic:
			break
		await _seconds(0.1)
	_check(not player.cinematic, "после «Исследовать» герой встал с трона")
	await _seconds(0.4)
	var up: float = crown.global_basis.y.normalized().dot(Vector3.UP)
	_check(up > 0.9, "корона стоит ровно (наклон %.0f°)" % rad_to_deg(acos(clampf(up, -1, 1))))
	var skeleton: Skeleton3D = player.warrior.skeleton
	var head: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head"))).origin
	var lift: float = crown.global_position.y - head.y
	_check(lift > 0.03 and lift < 0.3, "корона сидит на макушке (%.2f м над костью головы)" % lift)
	var size: float = (crown.get_node("Band") as MeshInstance3D).get_aabb().size.x * crown.global_basis.x.length()
	_check(size > 0.12 and size < 0.3, "размер короны по голове (%.2f м)" % size)
	await _closeup_of(player, 1.25, 1.45)
	await _shot("16_crown_closeup_front")
	_release_closeup()
	player.orbit.rotation.y = player.visual.rotation.y + PI * 0.8
	player.pitch.rotation.x = -0.25
	await _seconds(0.3)
	await _shot("17_crown_gameplay_front")
	player.orbit.rotation.y = player.visual.rotation.y
	await _seconds(0.3)
	await _shot("18_crown_gameplay_behind")
	_close_level()

# --- Помощники -------------------------------------------------------------------------------

func _open_level(stage: int) -> void:
	var p: Progress = Journey.progress
	p.valid = true
	p.chapter = 4
	p.furthest = 4
	p.guide_seen = true
	p.step = Progress.Step.COMPLETE
	p.story = PackedInt32Array([3, 3, 3, 3, stage])
	p.shards = PackedStringArray(Progress.SHARDS)
	p.defeated = PackedStringArray()
	p.saved_position = Vector3.INF
	p.saved_hp = 0
	p.throne_claimed = false
	level = (load(KINGDOM) as PackedScene).instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await _seconds(1.2)
	level.player.health.set_maximum(100000)
	level.player.health.restore()

func _close_level() -> void:
	_release_closeup()
	get_tree().paused = false
	if is_instance_valid(level):
		level.queue_free()
	level = null

func _walk(player: CharacterBody3D, direction: Vector3, done: Callable, limit: float) -> void:
	player.face(direction)
	player.orbit.rotation.y = atan2(-direction.x, -direction.z)
	Input.action_press(&"walk_forward")
	var time := 0.0
	while time < limit and not done.call():
		await get_tree().physics_frame
		time += get_physics_process_delta_time()
	Input.action_release(&"walk_forward")
	_check(done.call(), "игрок дошёл до триггера пешком за %.1f с" % time)

func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event.call_deferred(release)

func _wait_strike(boss: CharacterBody3D, player: CharacterBody3D, shot: String, distance := 0.0) -> bool:
	for i in 120:
		_aim_camera(player, boss.global_position, distance)
		if boss.state == Boss.State.WINDUP:
			await _seconds(0.3)
			_aim_camera(player, boss.global_position, distance)
			await _shot(shot)
			return true
		await _seconds(0.1)
	return false

func _aim_camera(player: CharacterBody3D, at: Vector3, distance := 0.0) -> void:
	if not is_instance_valid(player):
		return
	var to := at - player.global_position
	player.orbit.rotation.y = atan2(-to.x, -to.z)
	player.pitch.rotation.x = -0.12 if distance > 0.0 else -0.2
	if distance > 0.0:
		player.spring_arm.spring_length = distance
	else:
		player.spring_arm.spring_length = 4.7

func _closeup_of(target: Node3D, distance: float, height: float) -> void:
	_closeup = Camera3D.new()
	_closeup.fov = 50
	level.add_child(_closeup)
	var facing: Vector3 = -target.get_node("Visual").global_basis.z
	facing.y = 0
	facing = facing.normalized() if facing.length() > 0.1 else Vector3.BACK
	_closeup.global_position = target.global_position + (facing + Vector3.RIGHT * 0.45).normalized() * distance + Vector3.UP * height * 1.1
	_closeup.look_at(target.global_position + Vector3.UP * height)
	_closeup.make_current()
	await _seconds(0.15)

func _release_closeup() -> void:
	if is_instance_valid(_closeup):
		_closeup.queue_free()
		if is_instance_valid(level) and is_instance_valid(level.player):
			level.player.camera.make_current()
	_closeup = null

func _check_rig(model: Node3D, who: String) -> void:
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var body := model.find_child("Body", true, false) as MeshInstance3D
	_check(skeleton != null and skeleton.find_bone("Hand.R") >= 0, "%s: скелет с костью Hand.R" % who)
	_check(body != null and body.skin != null and body.skin.get_bind_count() == skeleton.get_bone_count(), "%s: меш привязан к скелету (skin)" % who)
	var material := body.get_active_material(0) as BaseMaterial3D if body != null else null
	_check(material != null and material.albedo_texture != null, "%s: материал с текстурой" % who)

func _check_sword(boss: CharacterBody3D, who: String) -> void:
	var attachments: Array = boss.skeleton.find_children("*", "BoneAttachment3D", false, false)
	_check(attachments.size() == 1, "%s: меч закреплён на текущем скелете (%d креплений)" % [who, attachments.size()])
	var hand: Transform3D = boss.skeleton.global_transform * boss.skeleton.get_bone_global_pose(boss.skeleton.find_bone("Hand.R"))
	var grip: Vector3 = boss._grip_mark.global_position
	var limit: float = 0.35 * boss.visual.scale.x
	_check(grip.distance_to(hand.origin) < limit, "%s: рукоять меча у кисти (%.2f м)" % [who, grip.distance_to(hand.origin)])

func _bone_y(unit: Node3D, bone: String) -> float:
	var skeleton := unit.find_child("Skeleton3D", true, false) as Skeleton3D
	return (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin.y - unit.global_position.y

func _check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures.append(what)

func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := out_dir.path_join(label + ".png")
	image.save_png(path)
	shots += 1
	print("  shot ", path)

func _seconds(time: float) -> void:
	await get_tree().create_timer(time, true, false, true).timeout

func _backup_save() -> void:
	if FileAccess.file_exists(Progress.SAVE_PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(Progress.SAVE_PATH), ProjectSettings.globalize_path(BACKUP))

func _restore_save() -> void:
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(BACKUP), ProjectSettings.globalize_path(Progress.SAVE_PATH))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP))
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.SAVE_PATH))
