extends Node3D

const Hero := preload("res://scenes/characters/player.tscn")
const Hud := preload("res://scenes/ui/camp_hud.tscn")
const Guard := preload("res://scenes/characters/guard.tscn")
const Overlay := preload("res://scripts/ui/journey_overlay.gd")
const World := preload("res://scripts/locations/settlement_world.gd")
const Road := preload("res://scripts/locations/road_exit.gd")
const Chest := preload("res://scripts/locations/supply_chest.gd")
const Interaction := preload("res://scripts/locations/interaction.gd")
const Resident := preload("res://scripts/characters/resident.gd")
const GUARD_POSITIONS := [Vector3(-3.4,0.05,-19),Vector3(3.4,0.05,-20),Vector3(-7.1,0.05,-23),Vector3(7.1,0.05,-24)]
const LEADER_NAMES := ["", "Предводитель Бран", "Магистра Льдинка", "Капитан Седой"]
const SHARD_NOTICES := ["", "Первый осколок · Меч и поддержка воинов", "Второй осколок · Frost Wave (Q) и поддержка магов", "Корона восстановлена · Стражи вступили в союз"]

@export_range(1, 4) var chapter := 1

var player: CharacterBody3D
var hud: CanvasLayer
var overlay: CanvasLayer
var road: Node3D
var arena: Node3D
var leader: CharacterBody3D
var residents: Array[CharacterBody3D] = []
var contestants: Array[CharacterBody3D] = []
var opponents: Array[CharacterBody3D] = []
var allies: Array[CharacterBody3D] = []
var checkpoint := Vector3(0, 0.06, 16.5)
var dead := false
var _boss: CharacterBody3D
var _marker: Label3D

func _ready() -> void:
	var world := World.new()
	add_child(world)
	world.build(chapter)
	arena = Node3D.new()
	arena.name = "Opponents"
	add_child(arena)
	if chapter == 4 and _stage() >= 2:
		checkpoint = Vector3(0,0.06,-17.1)
	player = Hero.instantiate() as CharacterBody3D
	player.position = Vector3(0, 0.06, -29.0) if Journey.progress.arrival_from_north else checkpoint
	add_child(player)
	hud = Hud.instantiate() as CanvasLayer
	add_child(hud)
	overlay = Overlay.new()
	overlay.player = player
	overlay.chapter = chapter
	add_child(overlay)
	player.health.changed.connect(hud.set_health)
	player.health.depleted.connect(_on_death)
	hud.respawn_requested.connect(_respawn)
	hud.guide_toggled.connect(_guide_toggled)
	player.set_crown_rank(Journey.progress.shards.size())
	Journey.restore_player(player)
	_marker = Label3D.new()
	_marker.text = "◆"
	_marker.modulate = Color("#ffe197")
	_marker.font_size = 48
	_marker.pixel_size = 0.007
	_marker.outline_size = 9
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_marker)
	if chapter < 4:
		road = Road.new()
		road.position = Vector3(0, 0, -33)
		road.player = player
		road.next_chapter = chapter + 1
		add_child(road)
		_spawn_village()
	var back := Road.new()
	back.position = Vector3(0, 0, 20)
	back.rotation.y = PI
	back.next_chapter = chapter - 1
	back.player = player
	add_child(back)
	back.set_open()
	_spawn_followers()
	if _stage() == 1:
		_spawn_challenge()
	var chest := Chest.new()
	chest.id = "settlement_%d" % chapter
	chest.artifact = ["HEARTHSTONE", "ICE_CHARM", "IRON_TOKEN", ""][chapter - 1]
	chest.position = [Vector3(10, 0, -9), Vector3(-13, 0, -21), Vector3(9, 0, -24), Vector3(-12, 0, 10)][chapter - 1]
	chest.player = player
	chest.hud = hud
	add_child(chest)
	if chapter == 4:
		var throne := Node3D.new()
		throne.position = Vector3(0, 0.34, -30.45)
		add_child(throne)
		Interaction.register(throne, "CLAIM_THRONE", _claim_throne, func() -> bool: return _stage() == 3 and not Journey.progress.throne_claimed, 3.7)
	_refresh_goal()

func _stage() -> int:
	return Journey.progress.story[chapter]

func _spawn_village() -> void:
	leader = _resident(LEADER_NAMES[chapter], "Подойди, наследник.", "leader", Vector3(0.1,0.04,-7.2), Color("#a06c62"), 1.02)
	match chapter:
		1:
			_resident("Кузнец Гвоздь", "Сталь помнит сильную руку.", "forge", Vector3(-7.8,0.04,-4.1), Color("#8c5b45"), 1.00, Vector3(-0.6,0,1.1))
			_resident("Торговка Мелка", "Дороги нынче пусты.", "merchant", Vector3(-7.5,0.04,7.6), Color("#7f527b"), 0.81, Vector3(1.4,0,-0.3))
			_resident("Кроха", "У тебя такой же взгляд, как у короля.", "civilian", Vector3(5.4,0.04,3.8), Color("#688c79"), 0.76, Vector3(1.1,0,2.4))
			_resident("Сайка", "Мне обещали, что вернутся обозы.", "civilian", Vector3(7.7,0.04,-3.7), Color("#8d7859"), 0.83, Vector3(-1.2,0,1.9))
			_resident("Старик Прут", "Твой отец всегда приходил пешком.", "civilian", Vector3(-5.1,0.04,11.1), Color("#727b92"), 0.87, Vector3(1.2,0,1.4))
			for i in 4:
				contestants.append(_resident(tr("Воин ") + tr(["Яр", "Рыж", "Берест", "Тис"][i]), "Поединок решит спор.", "warrior", GUARD_POSITIONS[i] + Vector3(0,0,2.0), Color("#a47b5c"), 0.96, Vector3(0.9,0,1.0)))
		2:
			_resident("Лисса", "Лёд откликается на корону.", "mage", Vector3(-6.2,0.05,-4), Color("#6773b9"), 0.84, Vector3(1,0,1.1))
			_resident("Тихон", "В трещинах слышно, как идёт весна.", "civilian", Vector3(6,0.05,5), Color("#527c9c"), 0.83, Vector3(-1.2,0,1.3))
			for i in 3:
				contestants.append(_resident(tr("Маг ") + tr(["Снегирь", "Кедр", "Капель"][i]), "Испытание начнётся у алтаря.", "mage", GUARD_POSITIONS[i], Color("#6987cf"), 0.88, Vector3(0.8,0,1.1)))
		3:
			for i in 4:
				var x := -7.0 if i % 2 == 0 else 7.0
				_resident(tr("Дозорный %d") % (i + 1), "Союзники идут этой дорогой.", "watch", Vector3(x,0.04,11.0-i*6.0), Color("#768c9d"), 0.94, Vector3(0,0,-2.8))
			_resident("Смотрительница", "Казармы уже готовы принять воинов.", "civilian", Vector3(6,0.04,-5), Color("#8b795d"), 0.84, Vector3(1.3,0,0.3))

func _resident(title: String, line: String, duty: String, at: Vector3, tone: Color, scale_factor: float, travel := Vector3.ZERO) -> CharacterBody3D:
	var unit := Resident.new()
	unit.display_name = title
	unit.greeting = line
	unit.friendly = _stage() == 3
	unit.role = duty
	unit.uniform = tone
	unit.stature = scale_factor
	unit.player = player
	unit.position = at
	if not travel.is_zero_approx():
		unit.route.assign([at + travel, at])
	add_child(unit)
	Interaction.register(unit, "TALK", _talk.bind(unit))
	residents.append(unit)
	return unit

func _spawn_followers() -> void:
	var duties := ["warrior", "mage", "watch"]
	var names := ["Воин Яр", "Маг Лисса", "Дозорный Орех"]
	while allies.size() < Journey.progress.shards.size():
		var i := allies.size()
		var follower := Resident.new()
		follower.position = player.position + Vector3(float(i - 1) * 1.75, 0.01, 2.2)
		follower.display_name = names[i]
		follower.role = duties[i]
		follower.allied = true
		follower.army_enabled = chapter == 4
		follower.stature = 0.94
		follower.uniform = [Color("#9fa76c"),Color("#769ddf"),Color("#a1adbe")][i]
		follower.formation = Vector3(float(i - 1) * 1.8,0,2.5)
		follower.player = player
		add_child(follower)
		allies.append(follower)

func _talk(unit: CharacterBody3D) -> void:
	unit.set_talking(true)
	if chapter == 1 and unit.display_name == "Кроха" and Journey.progress.collections.has("lost_toy") and not Journey.progress.collections.has("returned_toy"):
		overlay.open_dialogue(unit.display_name, PackedStringArray(["TOY_THANKS"]), func() -> void:
			unit.set_talking(false)
			if Journey.progress.collect("returned_toy", "", 2):
				hud.show_power_notice("CHEST_REWARD"))
		return
	if unit != leader:
		overlay.open_dialogue(unit.display_name, PackedStringArray([unit.greeting]), unit.set_talking.bind(false))
		return
	var stage := _stage()
	var text := PackedStringArray()
	if stage == 3:
		text.append("Союз заключён. Дорога к следующему поселению открыта.")
	elif chapter == 1 and stage == 0:
		text = PackedStringArray(["Щелкунчик пришёл под видом союзника. Пока твой отец спасал обозы, деревянные солдаты заняли трон.", "Наш отряд пойдёт за тем, кто умеет держать удар. Выиграй поединок на площадке, и я отвечу за своих."])
	elif chapter == 2 and stage == 0:
		text = PackedStringArray(["За стенами королевства солдаты жгут наши книги. Мы спрятали осколок в алтаре до возвращения наследника.", "Воины уже поверили тебе. Выдержи ледяное испытание, и мы принесём к воротам свою магию."])
	elif stage == 1:
		text.append("Испытание ещё идёт. Площадка за моей спиной.")
	elif chapter == 3 and Journey.progress.shards.size() != 2:
		text.append("Приведи воинов и магов. Стражи выступят вместе с обоими поселениями.")
	elif chapter == 3:
		text = PackedStringArray(["Наши разведчики видели твоих воинов и магов на дороге. Ты привёл союзников туда, где другие принесли бы войну.", "Возьми третий осколок. Корона снова цела. Мы идём с тобой к городским воротам."])
	else:
		text = PackedStringArray(["Испытание окончено. Ты удержался на ногах и не отступил.", "Осколок твой. Наши бойцы присоединятся к тебе на дороге."])
	overlay.open_dialogue(unit.display_name, text, func() -> void:
		unit.set_talking(false)
		if chapter == 3 and stage == 0 and Journey.progress.shards.size() == 2:
			_award()
		elif stage == 0 and chapter < 3:
			_start_challenge()
		elif stage == 2:
			_award())

func _start_challenge() -> void:
	if _stage() == 0 and Journey.progress.set_stage(chapter, 1):
		_spawn_challenge()
		_refresh_goal()

func _spawn_challenge() -> void:
	if not opponents.is_empty():
		return
	for member in contestants:
		member.hide()
	var count := 3 if chapter == 2 else 4
	for i in count:
		var opponent_id := "%d_try_%d" % [chapter, i]
		if Journey.progress.defeated.has(opponent_id):
			continue
		var unit := Guard.instantiate() as CharacterBody3D
		unit.position = GUARD_POSITIONS[i] + (Vector3(0,0,5.0) if chapter == 4 else Vector3.ZERO)
		unit.target = player
		unit.ranged = chapter == 2
		if unit.ranged:
			unit.get_node("Visual/Warrior").carries_sword = false
		unit.opponent_name = "Маг" if chapter == 2 else ("Игрушечный солдат" if chapter == 4 else "Воин")
		unit.get_node("Health").maximum = 66 if chapter == 2 else 72
		if chapter != 4:
			unit.add_to_group("duelists")
		else:
			_style_soldier(unit)
		unit.defeated.connect(_defeat.bind(unit, opponent_id))
		arena.add_child(unit)
		opponents.append(unit)
	if opponents.is_empty() and _stage() == 1:
		_finish_challenge()

func _style_soldier(unit: CharacterBody3D) -> void:
	var costume := load("res://assets/models/nutcracker_king.glb") as PackedScene
	if costume == null:
		return
	var rig := unit.get_node("Visual/Warrior")
	rig.get_node("Model").free()
	var model := costume.instantiate() as Node3D
	model.name = "Model"
	model.rotation.y = PI
	model.scale = Vector3.ONE * 0.81
	rig.add_child(model)

func _defeat(unit: CharacterBody3D, id: String) -> void:
	opponents.erase(unit)
	if not Journey.progress.defeated.has(id):
		Journey.progress.defeated.append(id)
	if opponents.is_empty() and _stage() == 1:
		_finish_challenge()
	else:
		Journey.progress.save()
	_refresh_goal()

func _finish_challenge() -> void:
	Journey.progress.set_stage(chapter, 2)
	for member in contestants:
		member.show()

func _award() -> void:
	if not Journey.progress.award(chapter):
		hud.show_power_notice("Награда уже получена или сохранение недоступно.")
		return
	player.set_crown_rank(Journey.progress.shards.size())
	player.celebrate_crown()
	hud.show_power_notice(SHARD_NOTICES[chapter])
	_spawn_followers()
	for unit in residents:
		unit.friendly = true
	_refresh_goal()

func _physics_process(_delta: float) -> void:
	if chapter != 4 or dead:
		return
	if _stage() == 0 and player.global_position.z <= 1.5:
		_start_challenge()
	elif _stage() == 2 and _boss == null and player.global_position.z <= -18.1:
		_spawn_boss()

func _spawn_boss() -> void:
	var boss_scene := load("res://scenes/characters/nutcracker.tscn") as PackedScene
	if boss_scene == null:
		return
	_boss = boss_scene.instantiate() as CharacterBody3D
	_boss.target = player
	_boss.position = Vector3(0,0.07,-25.8)
	_boss.boss_status.connect(overlay.show_boss)
	_boss.defeated.connect(_victory)
	arena.add_child(_boss)
	checkpoint = Vector3(0,0.06,-17.1)
	for follower in allies:
		follower.army_enabled = false
	_refresh_goal()

func _victory() -> void:
	Journey.progress.set_stage(chapter, 3)
	overlay.hide_boss()
	_refresh_goal()

func _claim_throne() -> void:
	if not Journey.progress.claim_throne():
		return
	_refresh_goal()
	var coronation := Camera3D.new()
	add_child(coronation)
	coronation.global_position = Vector3(4.6, 3.1, -22.2)
	coronation.look_at(Vector3(0, 1.22, -30.3))
	coronation.fov = 54.0
	coronation.make_current()
	player.warrior.reset_to_idle()
	player.warrior.process_mode = Node.PROCESS_MODE_ALWAYS
	var move_camera := coronation.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	move_camera.tween_property(coronation, "position", coronation.position + Vector3(-0.72, 0.32, -0.76), 2.4).set_trans(Tween.TRANS_SINE)
	overlay.ending(func() -> void:
		player.warrior.process_mode = Node.PROCESS_MODE_INHERIT
		player.camera.make_current()
		coronation.queue_free()
		overlay.victory())

func _refresh_goal() -> void:
	var stage := _stage()
	if chapter == 4:
		match stage:
			0: _objective("Войди в захваченный город вместе с союзниками", Vector3(0,0,2))
			1: _objective(tr("Разбей войско Щелкунчика · Осталось %d") % opponents.size(), Vector3(0,0,-15))
			2: _objective("Брось вызов Щелкунчику у трона", Vector3(0,0,-26))
			3: _objective("CAMPAIGN_COMPLETE" if Journey.progress.throne_claimed else "CLAIM_OBJECTIVE", Vector3(0, 0.34, -30.45), not Journey.progress.throne_claimed)
		return
	match stage:
		0: _objective("Найди предводителя · E — разговор", leader.position)
		1: _objective(tr("Пройди испытание · Осталось %d") % opponents.size(), Vector3(0,0,-19))
		2: _objective("Вернись к предводителю · E", leader.position)
		3:
			road.set_open()
			_objective("Продолжай по северной дороге", road.position)

func _objective(copy: String, point: Vector3, show_marker := true) -> void:
	hud.set_objective(copy)
	_marker.position = point + Vector3.UP * 2.6
	_marker.visible = show_marker
	overlay.set_destination(point, show_marker)

func _on_death() -> void:
	dead = true
	hud.show_result("DEFEAT", "Respawn · Вернуться к контрольной точке", "Respawn")

func _respawn() -> void:
	if not dead:
		return
	for enemy in opponents:
		if is_instance_valid(enemy):
			enemy.reset_to_home()
	if is_instance_valid(_boss) and _stage() != 3:
		_boss.queue_free()
		_boss = null
		overlay.hide_boss()
	dead = false
	hud.hide_result()
	player.respawn_at(checkpoint)
	for i in allies.size():
		allies[i].reset_formation(checkpoint + Vector3(float(i - 1) * 1.8, 0.01, 2.4))
	_refresh_goal()

func _guide_toggled(open: bool) -> void:
	player.set_controls_captured(not open and not dead)
	get_tree().paused = open
