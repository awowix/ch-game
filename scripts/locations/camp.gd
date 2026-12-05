extends Node3D

enum Goal { TUTORIAL, GUARDS, RELIC, COMPLETE }

const Progress := preload("res://scripts/locations/camp_progress.gd")
const FIRST_SHARD := "snow_threshold"
const Guard := preload("res://scenes/characters/guard.tscn")
const Dummy := preload("res://scenes/characters/training_dummy.tscn")
const MOVE_ACTIONS := [&"walk", &"sprint", &"jump", &"dodge"]
const MOVE_PROMPTS := [
	"WASD · Пройдись по двору",
	"Shift · Удерживай для бега вперёд",
	"Пробел · Прыгни",
	"Ctrl · Выполни уклонение",
]

@onready var player := $Player
@onready var hud := $HUD
@onready var gate := $Gate
@onready var actors := $Opponents
@onready var marker: Node3D = $ObjectiveMarker
@onready var relic: Node3D = $Relic
@onready var melee_spot: Marker3D = $MeleeSpot
@onready var snow_spot: Marker3D = $SnowSpot
@onready var checkpoint: Marker3D = $Checkpoint
@onready var guard_spawns: Node3D = $GuardSpawns
@onready var ground := $Village/Ground

var village_spawn: Vector3

var progress := Progress.new()
var goal := Goal.TUTORIAL
var distance_in_lesson := 0.0
var dummy: CharacterBody3D
var guards: Array[CharacterBody3D] = []
var guards_left := 0
var dead := false
var touching_relic := false

func _ready() -> void:
	village_spawn = ground.surface_point(player.global_position, 0.06)
	player.global_position = village_spawn
	checkpoint.global_position = ground.surface_point(checkpoint.global_position, 0.06)
	progress.load_progress()
	player.health.changed.connect(hud.set_health)
	player.health.depleted.connect(_on_death)
	player.performed.connect(_on_performed)
	player.landed_hit.connect(_on_landed_hit)
	hud.respawn_requested.connect(_on_respawn_requested)
	hud.guide_toggled.connect(_on_guide_toggled)
	player.set_crown_rank(progress.shards.size())
	if progress.shards.has(FIRST_SHARD):
		_hide_shard()
	if progress.step == Progress.Step.COMPLETE:
		player.global_position = checkpoint.global_position
		_open_gate()
	else:
		_show_lesson()
	if not progress.guide_seen:
		hud.open_guide(true)

func _physics_process(_delta: float) -> void:
	if goal != Goal.RELIC or dead:
		touching_relic = false
		return
	var near_relic: bool = player.global_position.distance_to(relic.global_position) <= 1.65
	if near_relic and not touching_relic:
		_collect_shard()
	touching_relic = near_relic

func _collect_shard() -> void:
	if not progress.claim_shard(FIRST_SHARD):
		hud.show_power_notice("Не удалось сохранить осколок. Подойди к алтарю ещё раз.")
		return
	player.set_crown_rank(progress.shards.size())
	_finish_relic_goal()
	player.celebrate_crown()
	hud.show_power_notice("Сила короны · Меч получен · +25 HP · Атака и магия усилены")

func _hide_shard() -> void:
	relic.get_node("Shard").hide()
	relic.get_node("AltarGlow").hide()

func _finish_relic_goal() -> void:
	goal = Goal.COMPLETE
	marker.hide()
	_hide_shard()
	hud.set_objective("Снежный Порог защищён")

func _on_performed(action: StringName) -> void:
	if goal != Goal.TUTORIAL or progress.step >= MOVE_ACTIONS.size() or MOVE_ACTIONS[progress.step] != action:
		return
	if progress.step <= Progress.Step.SPRINT:
		var displacement: Vector3 = player.get_position_delta()
		distance_in_lesson += Vector2(displacement.x, displacement.z).length()
		var required_distance := 1.6 if progress.step == Progress.Step.WALK else 2.5
		if distance_in_lesson < required_distance:
			return
	_advance_lesson()

func _on_landed_hit(kind: StringName, target: Node3D) -> void:
	if dead or goal != Goal.TUTORIAL or target != dummy:
		return
	if (progress.step == Progress.Step.MELEE and kind == &"melee") or (progress.step == Progress.Step.SNOW and kind == &"snow"):
		_advance_lesson()

func _advance_lesson() -> void:
	distance_in_lesson = 0.0
	progress.advance()
	if progress.step == Progress.Step.COMPLETE:
		dummy = null
		_open_gate()
	else:
		_show_lesson()

func _show_lesson() -> void:
	if progress.step < MOVE_PROMPTS.size():
		_set_objective(MOVE_PROMPTS[progress.step], $Courtyard.position)
	elif progress.step == Progress.Step.MELEE:
		dummy = _spawn_dummy(melee_spot, &"melee", 28)
		_set_objective("ЛКМ · Ударь манекен", melee_spot.position)
	elif progress.step == Progress.Step.SNOW:
		dummy = _spawn_dummy(snow_spot, &"snow", 22)
		_set_objective("ПКМ · Попади по манекену снежным зарядом", snow_spot.position)

func _spawn_dummy(spot: Marker3D, kind: StringName, hit_points: int) -> CharacterBody3D:
	var opponent := Dummy.instantiate() as CharacterBody3D
	opponent.position = actors.to_local(ground.surface_point(spot.global_position))
	opponent.required_hit = kind
	opponent.get_node("Health").maximum = hit_points
	actors.add_child(opponent)
	return opponent

func _open_gate() -> void:
	goal = Goal.GUARDS
	gate.queue_free()
	checkpoint.show()
	for spot: Marker3D in guard_spawns.get_children():
		var guard := Guard.instantiate() as CharacterBody3D
		guard.position = actors.to_local(ground.surface_point(spot.global_position, 0.04))
		guard.target = player
		guard.defeated.connect(_on_guard_defeated)
		actors.add_child(guard)
		guards.append(guard)
		guards_left += 1
	_show_guards()

func _on_guard_defeated() -> void:
	guards_left -= 1
	if guards_left > 0:
		_show_guards()
	elif progress.shards.has(FIRST_SHARD):
		_finish_relic_goal()
	else:
		goal = Goal.RELIC
		_set_objective("Забери осколок короны у алтаря", relic.position)

func _show_guards() -> void:
	var total := guard_spawns.get_child_count()
	_set_objective("Победи стражей у алтаря · %d / %d" % [total - guards_left, total], $Arena.position)

func _set_objective(message: String, point: Vector3) -> void:
	hud.set_objective(message)
	marker.global_position = ground.surface_point(to_global(point), 2.6)

func _on_death() -> void:
	dead = true
	var destination := "Respawn у ворот · Checkpoint" if goal != Goal.TUTORIAL else "Respawn во дворе. Выполненные уроки сохранены."
	hud.show_result("Наследник пал", destination, "Respawn")

func _on_respawn_requested() -> void:
	if dead:
		for guard in guards:
			if is_instance_valid(guard):
				guard.reset_to_home()
		dead = false
		distance_in_lesson = 0.0
		hud.hide_result()
		player.respawn_at(village_spawn if goal == Goal.TUTORIAL else checkpoint.global_position)

func _on_guide_toggled(open: bool) -> void:
	player.set_controls_captured(not open and not dead)
	get_tree().paused = open
	if not open:
		progress.acknowledge_guide()

func _exit_tree() -> void:
	if is_instance_valid(hud) and hud.is_guide_open():
		get_tree().paused = false
