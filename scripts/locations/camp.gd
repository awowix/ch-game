extends Node3D

enum Goal { TUTORIAL, GUARDS, COMPLETE }

const Progress := preload("res://scripts/locations/camp_progress.gd")
const Overlay := preload("res://scripts/ui/journey_overlay.gd")
const Road := preload("res://scripts/locations/road_exit.gd")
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

var progress := Journey.progress
var road: Node3D
var overlay: CanvasLayer
var goal := Goal.TUTORIAL
var distance_in_lesson := 0.0
var dummy: CharacterBody3D
var guards: Array[CharacterBody3D] = []
var guards_left := 0
var dead := false


func _ready() -> void:
	village_spawn = ground.surface_point(player.global_position, 0.06)
	player.global_position = village_spawn
	checkpoint.global_position = ground.surface_point(checkpoint.global_position, 0.06)
	relic.get_node("Shard").hide()
	relic.get_node("AltarGlow").hide()
	_make_exit()
	overlay = Overlay.new()
	overlay.player = player
	add_child(overlay)
	player.health.changed.connect(hud.set_health)
	player.health.depleted.connect(_on_death)
	player.performed.connect(_on_performed)
	player.landed_hit.connect(_on_landed_hit)
	hud.respawn_requested.connect(_on_respawn_requested)
	hud.guide_toggled.connect(_on_guide_toggled)
	player.set_crown_rank(progress.shards.size())
	if progress.step == Progress.Step.COMPLETE:
		player.global_position = checkpoint.global_position
		if progress.story[0] >= 3:
			gate.queue_free()
			checkpoint.show()
			_finish_training()
		else:
			_open_gate()
	else:
		_show_lesson()
	if progress.arrival_from_north and progress.story[0] >= 3:
		player.global_position = ground.surface_point(road.global_position + Vector3(0, 0, 2.4), 0.06)
	Journey.restore_player(player)
	if not progress.guide_seen:
		hud.open_guide(true)

func _make_exit() -> void:
	var old_wall: StaticBody3D = $Village/NorthWall
	var cap: MeshInstance3D = $Village/NorthWallSnow
	# Keep the existing materials and divide the perimeter wall around the road.
	for side in [-1.0, 1.0]:
		var half := old_wall.duplicate() as StaticBody3D
		half.position.x = side * 8.35
		var shape := half.get_node("Shape") as CollisionShape3D
		var bounds := shape.shape.duplicate() as BoxShape3D
		bounds.size.x = 11.35
		shape.shape = bounds
		var display := half.get_node("Mesh") as MeshInstance3D
		var mesh := display.mesh.duplicate() as BoxMesh
		mesh.size.x = 11.35
		display.mesh = mesh
		$Village.add_child(half)
		var snow_cap := cap.duplicate() as MeshInstance3D
		var snow_mesh := snow_cap.mesh.duplicate() as BoxMesh
		snow_mesh.size.x = 11.45
		snow_cap.mesh = snow_mesh
		snow_cap.position.x = side * 8.35
		$Village.add_child(snow_cap)
	old_wall.queue_free()
	cap.queue_free()
	road = Road.new()
	road.position = Vector3(0, 0, -27)
	road.next_chapter = 1
	road.player = player
	add_child(road)

func _finish_training() -> void:
	goal = Goal.COMPLETE
	progress.set_stage(0, 3)
	road.set_open()
	_set_objective("Иди через северные ворота в поселение воинов", road.position)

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
		if progress.story[0] >= 3:
			gate.queue_free()
			checkpoint.show()
			_finish_training()
		else:
			_open_gate()
	else:
		_show_lesson()

func _show_lesson() -> void:
	if progress.step < MOVE_PROMPTS.size():
		_set_objective(MOVE_PROMPTS[progress.step], $Courtyard.position)
	elif progress.step == Progress.Step.MELEE:
		dummy = _spawn_dummy(melee_spot, &"melee", 28)
		_set_objective("MELEE_LESSON", melee_spot.position)
	elif progress.step == Progress.Step.SNOW:
		dummy = _spawn_dummy(snow_spot, &"snow", 22)
		_set_objective("COLDEL_LESSON", snow_spot.position)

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
	else:
		_finish_training()

func _show_guards() -> void:
	var total := guard_spawns.get_child_count()
	_set_objective(tr("Победи стражей у алтаря · %d / %d") % [total - guards_left, total], $Arena.position)

func _set_objective(message: String, point: Vector3) -> void:
	hud.set_objective(message)
	marker.global_position = ground.surface_point(to_global(point), 2.6)
	overlay.set_destination(marker.global_position)

func _on_death() -> void:
	dead = true
	var destination := "Respawn у ворот · Checkpoint" if goal != Goal.TUTORIAL else "Respawn во дворе. Выполненные уроки сохранены."
	hud.show_result("DEFEAT", destination, "Respawn")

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
