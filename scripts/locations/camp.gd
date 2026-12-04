extends Node3D

enum Lesson { MOVEMENT, MELEE, SNOW, GUARDS, RELIC, COMPLETE }

const Guard := preload("res://scenes/characters/guard.tscn")
const Dummy := preload("res://scenes/characters/training_dummy.tscn")
const MOVES := [&"walk", &"sprint", &"jump", &"dodge"]
const MOVE_LABELS := ["WASD · ходьба", "Shift · бег", "Пробел · прыжок", "Ctrl · уклонение"]

@onready var player := $Player
@onready var hud := $HUD
@onready var gate := $Gate
@onready var actors := $Opponents
@onready var marker: Node3D = $ObjectiveMarker
@onready var relic: Node3D = $Relic
@onready var melee_spot: Marker3D = $MeleeSpot
@onready var snow_spot: Marker3D = $SnowSpot

var lesson := Lesson.MOVEMENT
var moves_done: Array[StringName] = []
var dummy: CharacterBody3D
var guards_left := 0
var ended := false

func _ready() -> void:
	player.health.changed.connect(hud.set_health)
	player.health.depleted.connect(_on_death)
	player.performed.connect(_on_performed)
	player.landed_hit.connect(_on_landed_hit)
	hud.restart_requested.connect(_restart)
	hud.set_health(player.health.current, player.health.maximum)
	_show_movement()

func _physics_process(_delta: float) -> void:
	if lesson == Lesson.RELIC and not ended and player.global_position.distance_to(relic.global_position) <= 1.65:
		lesson = Lesson.COMPLETE
		ended = true
		player.set_finished()
		marker.hide()
		relic.hide()
		hud.show_result("Осколок короны найден", "Первый осколок вернулся к наследнику. Снежный Порог свободен.")

func _on_performed(action: StringName) -> void:
	if lesson != Lesson.MOVEMENT or not MOVES.has(action) or moves_done.has(action):
		return
	moves_done.append(action)
	if moves_done.size() == MOVES.size():
		lesson = Lesson.MELEE
		dummy = _spawn_dummy(melee_spot, &"melee", 28)
		_set_objective("Тренировочный двор", "Подойди к манекену и ударь ЛКМ.", melee_spot.position)
	else:
		_show_movement()

func _on_landed_hit(kind: StringName, target: Node3D) -> void:
	if ended or target != dummy:
		return
	if lesson == Lesson.MELEE and kind == &"melee":
		lesson = Lesson.SNOW
		dummy = _spawn_dummy(snow_spot, &"snow", 22)
		_set_objective("Первый снег", "Поверни камеру к голубому знаку и попади по манекену снежным зарядом · ПКМ.", snow_spot.position)
	elif lesson == Lesson.SNOW and kind == &"snow":
		lesson = Lesson.GUARDS
		dummy = null
		gate.queue_free()
		_spawn_guards()
		_show_guards()

func _spawn_dummy(spot: Marker3D, kind: StringName, hit_points: int) -> CharacterBody3D:
	var opponent := Dummy.instantiate() as CharacterBody3D
	opponent.position = spot.position
	opponent.required_hit = kind
	opponent.get_node("Health").maximum = hit_points
	actors.add_child(opponent)
	return opponent

func _spawn_guards() -> void:
	for spot in $GuardSpawns.get_children():
		var guard := Guard.instantiate() as CharacterBody3D
		guard.position = spot.position
		guard.target = player
		guard.defeated.connect(_on_guard_defeated)
		actors.add_child(guard)
		guards_left += 1

func _on_guard_defeated() -> void:
	guards_left -= 1
	if ended:
		return
	if guards_left > 0:
		_show_guards()
	else:
		lesson = Lesson.RELIC
		_set_objective("Наследие Короля крыс", "Забери осколок короны у каменного алтаря.", relic.position)

func _show_movement() -> void:
	var checklist := PackedStringArray()
	for index in MOVES.size():
		checklist.append(("%s " % ("✓" if moves_done.has(MOVES[index]) else "○")) + MOVE_LABELS[index])
	_set_objective("Возвращение в Снежный Порог", "Разомнись у фонарей, прежде чем выйти за ворота.\n" + "    ".join(checklist.slice(0, 2)) + "\n" + "    ".join(checklist.slice(2)), $Courtyard.position)

func _show_guards() -> void:
	_set_objective("Стражи ворот  %d / 2" % (2 - guards_left), "Пройди через ворота. Уклоняйся, когда под стражем загорается кольцо.", $Arena.position)

func _set_objective(title: String, message: String, point: Vector3) -> void:
	hud.set_objective(title, message)
	marker.position = point + Vector3.UP * 2.6

func _on_death() -> void:
	ended = true
	hud.show_result("Наследник пал", "Вернись в поселение и попробуй снова.")

func _restart() -> void:
	if ended:
		get_tree().reload_current_scene()


