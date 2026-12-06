extends Node3D

const Hall := preload("res://scripts/locations/crownfall_hall.gd")
const Effects := preload("res://scripts/combat/frost_effects.gd")
const Hero := preload("res://scenes/characters/player.tscn")
const Hud := preload("res://scenes/ui/camp_hud.tscn")
const Guard := preload("res://scenes/characters/guard.tscn")
const Overlay := preload("res://scripts/ui/journey_overlay.gd")
const World := preload("res://scripts/locations/settlement_world.gd")
const Relic := preload("res://scripts/locations/steppe_relic.gd")
const Interaction := preload("res://scripts/locations/interaction.gd")
const Resident := preload("res://scripts/characters/resident.gd")
const Castle := preload("res://scripts/locations/crownfall_castle.gd")
const RoyalCrown := preload("res://scripts/characters/royal_crown.gd")
const DevourCutscene := preload("res://scripts/locations/devour_cutscene.gd")
## Where the hero stands when the duel restarts after the Nutcracker devoured him.
const REMATCH_SPAWN := Vector3(0, 0.06, -46.5)
const GUARD_POSITIONS := [Vector3(-3.4,0.05,-19),Vector3(3.4,0.05,-20),Vector3(-7.1,0.05,-23),Vector3(7.1,0.05,-24)]
const LEADER_NAMES := ["", "Предводитель Бран", "Магистра Льдинка", "Капитан Седой"]
const SHARD_NOTICES := ["", "UI_REWARD_SWORD", "UI_REWARD_WAVE", "UI_REWARD_CROWN"]

@export_range(1, 4) var chapter := 1

var player: CharacterBody3D
var hud: CanvasLayer
var overlay: CanvasLayer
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
var _hall: Node3D
var _coronation_camera: Camera3D
var _crown: Node3D
var _uniforms := {}
var _seat_entry: Node3D
var _sitting := false
var _boss_intro := false
var _palace_lock: CollisionShape3D
var _altar: Node3D
var _trap_time := 0.0
var _opening_door: Node3D
var _devour: Node3D

func _ready() -> void:
	var world := World.new()
	add_child(world)
	world.build(chapter)
	_hall = world.hall
	arena = Node3D.new()
	arena.name = "Opponents"
	add_child(arena)
	if chapter == 4 and _stage() >= 2:
		checkpoint = Hall.SAFE_SPAWN
	player = Hero.instantiate() as CharacterBody3D
	player.position = checkpoint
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
		_spawn_village()
	_spawn_followers()
	if _stage() == 1:
		_spawn_challenge()
	if chapter < 4:
		_place_supplies("settlement_%d" % chapter,
			[Vector3(7.6, 0, -8.0), Vector3(-11, 0, -19.8), Vector3(9, 0, -24)][chapter - 1],
			["HEARTHSTONE", "ICE_CHARM", "IRON_TOKEN"][chapter - 1])
	if chapter == 1 and not Journey.progress.collections.has("lost_toy"):
		_place_lost_toy()
	if chapter == 4:
		var throne := Node3D.new()
		throne.position = Hall.THRONE_INTERACT
		add_child(throne)
		_seat_entry = Interaction.register(throne, "SIT_THRONE" if Journey.progress.throne_claimed else "CLAIM_THRONE", _claim_throne, func() -> bool: return _stage() == 3 and not player.cinematic, 3.2)
		var gate := StaticBody3D.new()
		gate.position = Hall.ENTRANCE + Vector3.UP * 2.4
		add_child(gate)
		_palace_lock = CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = Vector3(18.2, 4.8, 0.5)
		_palace_lock.shape = bounds
		gate.add_child(_palace_lock)
		_opening_door = gate
		_make_palace_gate(gate)
	elif chapter == 2:
		_altar = Node3D.new()
		_altar.position = Vector3(0, 0.35, -26.1)
		add_child(_altar)
		Interaction.register(_altar, "COLLECT_SHARD", _award, func() -> bool: return _stage() == 2, 2.75)
	_refresh_goal()

## The village's reward: a relic with a symbol of Kazakhstan or Karaganda instead of a chest.
func _place_supplies(id: String, at: Vector3, artifact := "") -> void:
	var relic := Relic.new()
	relic.id = id
	relic.artifact = artifact
	relic.position = at
	relic.player = player
	relic.hud = hud
	add_child(relic)

func _place_lost_toy() -> void:
	var toy := Node3D.new()
	toy.name = "LostToy"
	toy.position = Vector3(-5.7, 0.28, -8.9)
	add_child(toy)
	var timber := StandardMaterial3D.new()
	timber.albedo_color = Color("#8c5143")
	for piece in [Vector3.ZERO, Vector3(-0.13, 0.15, 0.17), Vector3(0.13, 0.15, 0.17)]:
		var mesh := SphereMesh.new()
		mesh.radial_segments = 8
		mesh.rings = 5
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = timber
		part.position = piece
		part.scale = Vector3(0.37, 0.35, 0.64) if piece == Vector3.ZERO else Vector3(0.13, 0.16, 0.09)
		toy.add_child(part)
	Interaction.register(toy, "LOST_TOY", func() -> void:
		if Journey.progress.collect("lost_toy", ""):
			toy.queue_free()
			hud.show_power_notice("TOY_FOUND"), Callable(), 2.4)

func _make_palace_gate(gate: Node3D) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#633c36")
	material.roughness = 0.81
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("#bd9150")
	# Planks fill the castle's arched gateway; above the arch they are hidden by the façade.
	var half: float = Castle.GATE_HALF + 0.12
	var count := 7
	var width := half * 2.0 / count
	for i in count:
		var x := -half + width * (i + 0.5)
		var top: float = Castle.arch_height(maxf(absf(x) - width * 0.5, 0.0)) + 0.1
		var panel := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(width - 0.03, top, 0.32)
		panel.mesh = box
		panel.material_override = material
		panel.position = Vector3(x, top * 0.5 - gate.position.y, 0)
		gate.add_child(panel)
	for y in [1.2, 4.1, 6.9]:
		var brace := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(half * 2.0, 0.20, 0.30)
		brace.mesh = bar
		brace.material_override = metal
		brace.position = Vector3(0, y - gate.position.y, 0.12)
		gate.add_child(brace)

func _stage() -> int:
	return Journey.progress.story[chapter]

func _spawn_village() -> void:
	var leader_at: Vector3 = [Vector3(0.8, 0.04, -10.3), Vector3(1.4, 0.04, -23.8), Vector3(2.25, 0.04, -21.6)][chapter - 1]
	leader = _resident(LEADER_NAMES[chapter], "Подойди, наследник.", "leader", leader_at, Color("#a06c62"), 1.02)
	leader.visible = _stage() >= 2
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
		follower.formation = [Vector3(-2.15, 0, 1.55), Vector3(0, 0, 3.35), Vector3(2.15, 0, 1.55)][i]
		follower.position = player.position + follower.formation + Vector3.UP * 0.05
		follower.display_name = names[i]
		follower.role = duties[i]
		follower.allied = true
		follower.army_enabled = chapter == 4
		follower.stature = 0.94
		follower.uniform = [Color("#9fa76c"),Color("#769ddf"),Color("#a1adbe")][i]
		follower.player = player
		add_child(follower)
		allies.append(follower)

func _talk(unit: CharacterBody3D) -> void:
	unit.set_talking(true)
	if chapter == 1 and unit.display_name == "Кроха" and Journey.progress.collections.has("lost_toy") and not Journey.progress.collections.has("returned_toy"):
		overlay.open_dialogue(unit.display_name, PackedStringArray(["TOY_THANKS"]), func() -> void:
			unit.set_talking(false)
			if Journey.progress.collect("returned_toy", ""):
				hud.show_power_notice("UI_TOY_RETURNED"))
		return
	if unit != leader:
		overlay.open_dialogue(unit.display_name, PackedStringArray([unit.greeting]), unit.set_talking.bind(false))
		return
	var stage := _stage()
	var text := PackedStringArray()
	if stage == 3:
		text.append("Союз заключён. Дорога к следующему поселению открыта.")
	elif chapter == 1 and stage == 2:
		text = PackedStringArray(["IRONWOOD_LEADER"])
	elif chapter == 3 and stage == 2:
		text = PackedStringArray(["FROSTWOOD_LEADER"])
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
		if stage == 2 and chapter in [1, 3]:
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
	var points: Array = GUARD_POSITIONS
	match chapter:
		1: points = [Vector3(-2.5,0.05,7), Vector3(3.2,0.05,2), Vector3(-4.1,0.05,-7), Vector3(4.4,0.05,-17)]
		2: points = [Vector3(-1.6,0.05,6), Vector3(2.6,0.05,-7.0), Vector3(0,0.05,-22)]
		3: points = [Vector3(-4.3,0.05,4), Vector3(5.0,0.05,-5), Vector3(-3.5,0.05,-14), Vector3(4.4,0.05,-22)]
		4: points = [Vector3(-2.5,0.05,-6), Vector3(2.65,0.05,-10), Vector3(-2.8,0.05,-18), Vector3(2.60,0.05,-22)]
	for i in points.size():
		var opponent_id := "%d_try_%d" % [chapter, i]
		if Journey.progress.defeated.has(opponent_id):
			continue
		var unit := Guard.instantiate() as CharacterBody3D
		unit.position = points[i]
		unit.spawn_anchor = Vector3(0,0,11)
		unit.target = player
		unit.ranged = chapter == 3 or (chapter == 4 and i % 2 == 1)
		unit.heavy = chapter == 2
		unit.detection_range = 10.5 if chapter != 1 else 9.4
		unit.leash_range = 15.0 if chapter != 2 else 11.0
		unit.warning_line = ["", "IRONWOOD_ALERT", "DEPTHS_ALERT", "FROSTWOOD_ALERT", "CROWNFALL_ALERT"][chapter]
		if unit.ranged:
			unit.get_node("Visual/Warrior").carries_sword = false
		unit.opponent_name = ["", "Воин", "DEPTHS_GUARD", "Маг", "Игрушечный солдат"][chapter]
		unit.get_node("Health").maximum = (118 if i == 2 else 65) if chapter == 2 else (68 if chapter == 3 else 72)
		if chapter == 2 and i == 2:
			unit.opponent_name = "DEPTHS_KEEPER"
			unit.get_node("Visual").scale = Vector3.ONE * 1.16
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
	var costume := load("res://assets/models/basic_nutcracker_rig.scn") as PackedScene
	if costume == null:
		return
	var rig := unit.get_node("Visual/Warrior")
	rig.get_node("Model").free()
	var model := costume.instantiate() as Node3D
	model.name = "Model"
	model.rotation.y = PI
	model.scale = Vector3.ONE * 0.81
	rig.add_child(model)
	# Красный мундир — только у самого Щелкунчика: мечники в сливовом, стрелки в стальном.
	var body := model.find_child("Body", true, false) as MeshInstance3D
	body.set_surface_override_material(0, _soldier_uniform(body, unit.ranged))

func _soldier_uniform(body: MeshInstance3D, ranged: bool) -> Material:
	var key := "steel" if ranged else "plum"
	if not _uniforms.has(key):
		var uniform := body.get_active_material(0).duplicate() as BaseMaterial3D
		uniform.albedo_texture = load("res://assets/models/basic_nutcracker_soldier_%s.png" % key) as Texture2D
		_uniforms[key] = uniform
	return _uniforms[key]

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
	if chapter == 1 and not Journey.progress.defeated.has("1_leader"):
		Journey.progress.save()
		var challenger := Guard.instantiate() as CharacterBody3D
		challenger.position = Vector3(0.9, 0.07, -11.6)
		challenger.spawn_anchor = Vector3(0, 0, 9)
		challenger.target = player
		challenger.opponent_name = LEADER_NAMES[chapter]
		challenger.warning_line = "IRONWOOD_ALERT"
		challenger.heavy = true
		challenger.get_node("Health").maximum = 104
		challenger.add_to_group("duelists")
		challenger.defeated.connect(_defeat.bind(challenger, "1_leader"))
		arena.add_child(challenger)
		opponents.append(challenger)
		return
	Journey.progress.set_stage(chapter, 2)
	for member in contestants:
		member.show()
	if is_instance_valid(leader):
		leader.show()

func _award() -> void:
	if not Journey.progress.award(chapter, player.health.maximum + player.HP_PER_SHARD):
		hud.show_power_notice("Награда уже получена или сохранение недоступно.")
		return
	player.set_crown_rank(Journey.progress.shards.size())
	player.health.restore()
	player.celebrate_crown()
	hud.show_power_notice(SHARD_NOTICES[chapter])
	_spawn_followers()
	for unit in residents:
		unit.friendly = true
	_refresh_goal()

func _physics_process(_delta: float) -> void:
	if dead or player.cinematic:
		return
	var z := player.global_position.z
	if _stage() == 0 and z < (16.9 if chapter == 1 else (9.0 if chapter != 4 else 1.5)):
		_start_challenge()
	elif chapter == 4 and _stage() == 2 and not is_instance_valid(_boss) and not _boss_intro and z < Hall.THRESHOLD.z - 1.75:
		_spawn_boss()
	elif chapter == 2 and _stage() < 3:
		_trap_time += _delta
		if _trap_time > 1.35 and player.is_on_floor() and absf(player.position.z + 11.7) < 0.65 and absf(player.position.x) < 2.65:
			_trap_time = 0.0
			player.receive_hit(11, 0.35)
			Effects.burst(self, player.global_position, 0.7, Effects.ICE)

func _spawn_boss(rematch := false) -> void:
	var boss_scene := load("res://scenes/characters/nutcracker.tscn") as PackedScene
	if boss_scene == null:
		return
	_boss = boss_scene.instantiate() as CharacterBody3D
	_boss.target = player
	_boss.position = Hall.BOSS_START
	_boss.engaged = false
	_boss_intro = true
	_boss.boss_status.connect(overlay.show_boss)
	_boss.defeated.connect(_victory)
	arena.add_child(_boss)
	checkpoint = Hall.SAFE_SPAWN
	for follower in allies:
		follower.army_enabled = false
	_refresh_goal()
	if rematch:
		# Straight back into the sealed hall: the challenge was already spoken.
		_boss_intro = false
		_hall.set_sealed(true)
		_boss.begin_duel()
		_refresh_goal()
		return
	overlay.open_dialogue("NUTCRACKER_TITLE", PackedStringArray(["NUTCRACKER_CHALLENGE"]), func() -> void:
		_boss_intro = false
		if is_instance_valid(_boss):
			_hall.set_sealed(true)
			_boss.begin_duel()
			_refresh_goal())

func _victory() -> void:
	Soundtrack.set_berserk(false)
	if Journey.progress.set_stage(chapter, 3, player.health.maximum):
		player.health.restore()
	overlay.hide_boss()
	_hall.set_sealed(false)
	_refresh_goal()

func _claim_throne() -> void:
	if player.cinematic or _stage() != 3:
		return
	var first: bool = not Journey.progress.throne_claimed
	player.cinematic = true
	hud.hide()
	player.set_controls_captured(false)
	player.velocity = Vector3.ZERO
	player.warrior.set_equipment(false, false)
	var start: Vector3 = player.global_position
	player._cancel_attack()
	player.face(Hall.THRONE_STEP - start)
	player.warrior.update_locomotion(0.5, 2.15, true, false)
	var route := create_tween()
	route.tween_method(_ceremony_step.bind(start, Hall.THRONE_STEP), 0.0, 1.0, 1.32)
	await route.finished
	var turn := create_tween().set_trans(Tween.TRANS_SINE)
	turn.tween_property(player.visual, "rotation:y", player.visual.rotation.y + wrapf(PI - player.visual.rotation.y, -PI, PI), 0.47)
	await turn.finished
	_coronation_camera = Camera3D.new()
	add_child(_coronation_camera)
	_coronation_camera.global_transform = player.camera.global_transform
	_coronation_camera.fov = 58
	_coronation_camera.make_current()
	var shot_pos := Vector3(3.15,3.55,-60.05)
	var shot := Transform3D(Basis.looking_at(Vector3(0,2.7,-66.5) - shot_pos), shot_pos)
	var reveal := create_tween().set_trans(Tween.TRANS_SINE)
	reveal.tween_property(_coronation_camera, "global_transform", shot, 2.85)
	if first:
		_ceremonial_escort()
	var duration: float = player.warrior.ceremony_clip(&"SitDown")
	var seat_move := create_tween().set_trans(Tween.TRANS_SINE)
	seat_move.tween_property(player, "global_position", Hall.THRONE_SEAT, maxf(0.45, duration * 0.83))
	await get_tree().create_timer(maxf(1.1, duration)).timeout
	player.warrior.ceremony_clip(&"SittingIdle")
	_sitting = true
	if not first:
		_make_crown()
		overlay.seat_prompt(_stand_up)
		return
	if not Journey.progress.claim_throne():
		hud.show_power_notice("SAVE_ERROR")
		overlay.seat_prompt(_stand_up)
		return
	Journey.progress.saved_position = Hall.THRONE_INTERACT + Vector3(0, 0, 1.3)
	Journey.progress.save()
	_seat_entry.prompt = "SIT_THRONE"
	_make_crown()
	Effects.burst(self, Hall.THRONE_SEAT + Vector3.UP * 1.2, 1.6, Effects.CROWN)
	var halo := OmniLight3D.new()
	halo.position = Vector3(0, 4.6, -65.2)
	halo.light_color = Color("#ffd587")
	halo.omni_range = 9
	halo.light_energy = 2.8
	add_child(halo)
	overlay.show_crown_title()
	_refresh_goal()
	await get_tree().create_timer(2.7).timeout
	halo.queue_free()
	await _play_outro()
	overlay.victory(_stand_up)

## The short visual-novel ending, played over the paused castle after the first coronation.
func _play_outro() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var outro := (load("res://scenes/ui/intro.tscn") as PackedScene).instantiate()
	outro.set(&"story", &"outro")
	layer.add_child(outro)
	get_tree().paused = true
	await outro.finished
	get_tree().paused = false
	layer.queue_free()
	Soundtrack._play_track(&"castle")

func _ceremony_step(weight: float, start: Vector3, end: Vector3) -> void:
	var point := start.lerp(end, weight)
	var ground := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0, point + Vector3.DOWN * 3.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ground)
	if not hit.is_empty():
		point.y = lerpf(player.global_position.y, hit.position.y + 0.028, 0.20)
	player.global_position = point

func _ceremonial_escort() -> void:
	for i in allies.size():
		var unit: CharacterBody3D = allies[i]
		unit.ceremonial = true
		unit._caption.hide()
		var mark := Vector3((i - 1) * 2.05, 0.65, -62.2 - absf(i - 1) * 0.52)
		var footing := PhysicsRayQueryParameters3D.create(mark + Vector3.UP * 2.0, mark + Vector3.DOWN * 2.0, 1)
		var ground := get_world_3d().direct_space_state.intersect_ray(footing)
		if not ground.is_empty():
			mark.y = ground.position.y + 0.025
		var turn := atan2(-(Hall.THRONE_SEAT.x - mark.x), -(Hall.THRONE_SEAT.z - mark.z))
		var move := create_tween()
		unit._pose.update_locomotion(0.4, 2.2, true, false)
		move.tween_property(unit, "global_position", mark, 1.7 + i * 0.14)
		move.parallel().tween_property(unit._pose, "rotation:y", turn, 0.6)
		move.tween_callback(unit._pose.ceremony_clip.bind(&"Bow" if i == 1 else &"Kneel"))

func _make_crown() -> void:
	if is_instance_valid(_crown):
		return
	var mount: BoneAttachment3D = player.warrior._attachment("RoyalCrown", "Head")
	_crown = RoyalCrown.build()
	mount.add_child(_crown)
	# Подобрано по рендерам: корона стоит вертикально на макушке между ушами
	# (учитывает масштаб модели героя 0.87 и наклон кости головы).
	_crown.transform = Transform3D(Basis.from_euler(Vector3(-0.4549, 0, 0)).scaled(Vector3.ONE * 1.264), Vector3(0, 0.1388, -0.0039))

func _stand_up() -> void:
	if not _sitting:
		return
	_sitting = false
	player.set_controls_captured(false)
	var duration: float = player.warrior.ceremony_clip(&"StandUp")
	var step := create_tween().set_trans(Tween.TRANS_SINE)
	step.tween_property(player, "global_position", Hall.THRONE_STEP, maxf(0.62, duration * 0.9))
	await get_tree().create_timer(maxf(0.75, duration)).timeout
	player.warrior.reset_to_idle()
	player.camera.make_current()
	_coronation_camera.queue_free()
	for unit in allies:
		unit.ceremonial = false
		unit._pose.reset_to_idle()
	player.cinematic = false
	player._sync_equipment()
	hud.show()
	player.set_controls_captured(true)

func _refresh_goal() -> void:
	var stage := _stage()
	if chapter == 4:
		if is_instance_valid(_palace_lock):
			_palace_lock.set_deferred("disabled", stage >= 2)
			_opening_door.visible = stage < 2
		match stage:
			0: _objective("Войди в захваченный город вместе с союзниками", Vector3(0,0,2))
			1: _objective(tr("Разбей войско Щелкунчика · Осталось %d") % opponents.size(), Vector3(0,0,-15))
			2:
				var dueling: bool = is_instance_valid(_boss) and _boss.engaged
				_objective("DEFEAT_NUTCRACKER" if dueling else "ENTER_THRONE_ROOM", Hall.BOSS_START, not dueling)
			3: _objective("CAMPAIGN_COMPLETE" if Journey.progress.throne_claimed else "CLAIM_OBJECTIVE", Hall.THRONE_INTERACT, not Journey.progress.throne_claimed)
		return
	match stage:
		0: _objective(["", "IRONWOOD_GOAL", "DEPTHS_GOAL", "FROSTWOOD_GOAL"][chapter], Vector3(0,0,4))
		1:
			var next := Vector3(0,0,-19)
			var distance := INF
			for enemy in opponents:
				var candidate := player.global_position.distance_squared_to(enemy.global_position)
				if candidate < distance:
					next = enemy.global_position
					distance = candidate
			_objective(tr("FIGHT_REMAINING") % opponents.size(), next)
		2:
			_objective("ALTAR_GOAL" if chapter == 2 else "Вернись к предводителю · E", _altar.position if chapter == 2 else leader.position)
		3:
			_objective("UI_OPEN_MAP", Vector3.ZERO, false)

func _objective(copy: String, point: Vector3, show_marker := true) -> void:
	hud.set_objective(copy)
	_marker.position = point + Vector3.UP * 2.6
	_marker.visible = show_marker
	overlay.set_destination(point, show_marker)

func _on_death() -> void:
	dead = true
	if chapter == 4 and _stage() == 2 and is_instance_valid(_boss) and _boss.engaged and DevourCutscene.can_play(_boss):
		_play_devour()
		return
	hud.show_result("DEFEAT", "UI_RESPAWN", "Respawn")

## The Nutcracker's final blow: he eats the hero, then the duel can be fought again at once.
func _play_devour() -> void:
	_devour = DevourCutscene.new()
	_devour.boss = _boss
	_devour.hero = player
	hud.hide()
	overlay.hide()
	overlay.hide_boss()
	if is_instance_valid(_marker):
		_marker.visible = false
	add_child(_devour)
	await _devour.finished
	if not dead:
		return
	hud.show()
	hud.show_result("DEFEAT", "DEVOURED", "FIGHT_AGAIN")

func _respawn() -> void:
	if not dead:
		return
	var rematch := is_instance_valid(_devour)
	if rematch:
		_devour.restore()
		_devour.queue_free()
		_devour = null
		hud.show()
		overlay.show()
	for enemy in opponents:
		if is_instance_valid(enemy):
			enemy.reset_to_home()
	if is_instance_valid(_boss) and _stage() != 3:
		Soundtrack.set_berserk(false)
		_boss.queue_free()
		_boss = null
		_boss_intro = false
		if not rematch:
			_hall.set_sealed(false, true)
		overlay.hide_boss()
	dead = false
	hud.hide_result()
	player.respawn_at(REMATCH_SPAWN if rematch else checkpoint)
	for i in allies.size():
		allies[i].reset_formation(checkpoint + allies[i].formation + Vector3.UP * 0.05)
	_refresh_goal()
	if rematch:
		_spawn_boss(true)

func _guide_toggled(open: bool) -> void:
	player.set_controls_captured(not open and not dead)
	get_tree().paused = open

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and is_instance_valid(_marker):
		_refresh_goal()
