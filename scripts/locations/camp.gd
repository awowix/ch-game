extends Node3D

enum Goal { TUTORIAL, GUARDS, COMPLETE }

const LevelNavigation := preload("res://scripts/locations/level_navigation.gd")
const PlayBounds := preload("res://scripts/locations/play_bounds.gd")
const Progress := preload("res://scripts/locations/camp_progress.gd")
const Interaction := preload("res://scripts/locations/interaction.gd")
const Overlay := preload("res://scripts/ui/journey_overlay.gd")
const Guard := preload("res://scenes/characters/guard.tscn")
const Dummy := preload("res://scenes/characters/training_dummy.tscn")
const PRACTICE: Dictionary = {
	Progress.Step.WALK: [&"walk", "TUTOR_WALK", "WASD"],
	Progress.Step.LOOK: [&"look", "TUTOR_LOOK", "KEY_MOUSE"],
	Progress.Step.SPRINT: [&"sprint", "TUTOR_SPRINT", "Shift"],
	Progress.Step.JUMP: [&"jump", "TUTOR_JUMP", "Space"],
	Progress.Step.DODGE: [&"dodge", "TUTOR_DODGE", "Ctrl"],
	Progress.Step.SELECT: [&"select_magic", "TUTOR_SELECT", "2"],
}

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
var overlay: CanvasLayer
var goal := Goal.TUTORIAL
var distance_in_lesson := 0.0
var dummy: CharacterBody3D
var practice_entry: Node3D
var guards: Array[CharacterBody3D] = []
var guards_left := 0
var dead := false


func _ready() -> void:
	village_spawn = ground.surface_point(player.global_position, 0.06)
	player.global_position = village_spawn
	player._ground_recovery.fallback = village_spawn
	checkpoint.global_position = ground.surface_point(checkpoint.global_position, 0.06)
	relic.get_node("Shard").hide()
	relic.get_node("AltarGlow").hide()
	_solid_plinth()
	# Inner faces of the palisade (camp.tscn: walls at x = ±14.04, z = 19 and z = -27). On the
	# inner face rather than outside, the walls leave no room to stand on: from the snowbank
	# in the north-east corner the hero could jump onto the 1.74 m side wall and walk its top.
	PlayBounds.enclose(self, PackedVector2Array([Vector2(-13.61, 18.56), Vector2(13.61, 18.56), Vector2(13.61, -26.56), Vector2(-13.61, -26.56)]))
	LevelNavigation.build(self, "camp", AABB(Vector3(-44,-4,-48), Vector3(88,14,86)))
	overlay = Overlay.new()
	overlay.player = player
	add_child(overlay)
	player.health.changed.connect(hud.set_health)
	player.health.depleted.connect(_on_death)
	player.performed.connect(_on_performed)
	player.landed_hit.connect(_on_landed_hit)
	hud.respawn_requested.connect(_on_respawn_requested)
	hud.guide_toggled.connect(_on_guide_toggled)
	hud.skip_requested.connect(_skip_training)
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
	hud.set_skip_visible(goal != Goal.COMPLETE)
	Journey.restore_player(player)

func _finish_training() -> void:
	goal = Goal.COMPLETE
	hud.set_skip_visible(false)
	if progress.story[0] < 3 and progress.set_stage(0, 3, player.health.maximum):
		player.health.restore()
	hud.clear_lesson()
	hud.set_objective("UI_OPEN_MAP")
	marker.hide()
	overlay.set_destination(Vector3.ZERO, false)

## Skips the lessons and the guard fight: the gate opens and the world map leads on.
func _skip_training() -> void:
	if dead or goal == Goal.COMPLETE or get_tree().paused:
		return
	while progress.step != Progress.Step.COMPLETE:
		progress.advance()
	distance_in_lesson = 0.0
	for leftover: Node in [dummy, practice_entry, gate]:
		if is_instance_valid(leftover):
			leftover.queue_free()
	dummy = null
	practice_entry = null
	for guard in guards:
		if is_instance_valid(guard):
			guard.queue_free()
	guards.clear()
	guards_left = 0
	checkpoint.show()
	_finish_training()

func _on_performed(action: StringName) -> void:
	if goal != Goal.TUTORIAL or not PRACTICE.has(progress.step) or PRACTICE[progress.step][0] != action:
		return
	if progress.step in [Progress.Step.WALK, Progress.Step.SPRINT]:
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
		hud.clear_lesson()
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
	match progress.step:
		Progress.Step.MELEE:
			dummy = _spawn_dummy(melee_spot, &"melee", 28)
			_practice("TUTOR_MELEE", "LMB", melee_spot.position)
		Progress.Step.SNOW:
			player.magic_selected = true
			dummy = _spawn_dummy(snow_spot, &"snow", 22)
			_practice("TUTOR_SNOW", "LMB", snow_spot.position)
		Progress.Step.INTERACT:
			practice_entry = Interaction.register(snow_spot, "TUTOR_MARKER", _finish_interaction)
			_practice("TUTOR_INTERACT", "E", snow_spot.position)
		_:
			var lesson: Array = PRACTICE[progress.step]
			_practice(lesson[1], lesson[2], $Courtyard.position)

func _practice(text: String, key: String, point: Vector3) -> void:
	_set_objective(text, point)
	hud.set_lesson(key, progress.step + 1, Progress.Step.COMPLETE)

func _finish_interaction() -> void:
	if progress.step == Progress.Step.INTERACT:
		practice_entry.queue_free()
		_advance_lesson()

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
	hud.show_result("DEFEAT", "UI_RESPAWN", "Respawn")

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

# The altar plinth had no collision, so the hero walked straight through it.
func _solid_plinth() -> void:
	var body := StaticBody3D.new()
	body.name = "PlinthBody"
	var shape := CylinderShape3D.new()
	shape.radius = 0.68
	shape.height = 1.05
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.52
	body.add_child(collider)
	relic.add_child(body)
