extends CharacterBody3D

enum State { IDLE, CHASE, WINDUP, RECOVER, RETURN, DEAD }

signal defeated

const Effects := preload("res://scripts/combat/frost_effects.gd")
const WINDUP_DURATION := 0.58
const Bolt := preload("res://scenes/combat/frost_bolt.tscn")

@export var training_target := false
@export var ranged := false
@export var opponent_name := "Страж"
@export var detection_range := 10.0
@export var leash_range := 16.0

@onready var health := $Health
@onready var visual: Node3D = $Visual
@onready var status: Label3D = $Status
@onready var strike_warning: MeshInstance3D = $StrikeWarning
@onready var home := global_position
@onready var warrior := visual.get_node_or_null("Warrior")
@onready var frost_meshes := visual.find_children("*", "MeshInstance3D", true, false)

var required_hit: StringName
var target: CharacterBody3D
var state := State.IDLE
var timer := 0.0
var frost_time := 0.0
var hit_flash := 0.0
var _coated := false

func _ready() -> void:
	add_to_group("opponents")
	health.changed.connect(_show_health)
	health.depleted.connect(_die)
	_show_health(health.current, health.maximum)

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	frost_time = maxf(frost_time - delta, 0.0)
	_update_status_color(delta)
	_refresh_frost_effect()
	if training_target:
		return
	var to_target := Vector3.ZERO
	if is_instance_valid(target):
		to_target = target.global_position - global_position
	var flat := Vector3(to_target.x, 0, to_target.z)
	var distance := flat.length()
	var can_see: bool = is_instance_valid(target) and target.active and _clear_path(to_target)
	var desired := Vector3.ZERO
	match state:
		State.IDLE:
			if can_see and distance < detection_range:
				state = State.CHASE
		State.CHASE:
			if not is_instance_valid(target) or not target.active or home.distance_to(global_position) > leash_range or distance > leash_range:
				state = State.RETURN
			elif can_see and distance < (7.3 if ranged else 1.65) and absf(to_target.y) < 1.15:
				state = State.WINDUP
				timer = WINDUP_DURATION
				var strike := &"FrostCast" if ranged else &"GuardStrike"
				warrior.play_action(strike, warrior.contact_time(strike) / WINDUP_DURATION if not ranged else 1.0)
				if ranged:
					timer = warrior.contact_time(strike)
					warrior.begin_charge(false)
			else:
				desired = flat.normalized() * (1.25 if frost_time > 0.0 else 3.25)
		State.WINDUP:
			var previous := timer
			timer -= delta
			if ranged:
				warrior.update_charge(clampf(1.0 - timer / 0.34, 0.0, 1.0), false)
			elif previous > 0.12 and timer <= 0.12:
				warrior.start_blade_trail()
			if timer <= 0.0:
				if ranged:
					warrior.end_charge()
					if can_see and distance < 9.0:
						_throw_frost()
				elif can_see and distance < 1.9 and absf(to_target.y) < 1.15:
					target.receive_hit(18, 0.0, &"melee", self)
				state = State.RECOVER
				timer = 0.75
		State.RECOVER:
			timer -= delta
			if timer <= 0.0:
				state = State.CHASE
		State.RETURN:
			var to_home := home - global_position
			to_home.y = 0.0
			if to_home.length() < 0.35:
				state = State.IDLE
			else:
				desired = to_home.normalized() * 2.85

	var look_direction := desired if state == State.RETURN else flat
	if state != State.IDLE and not look_direction.is_zero_approx():
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-look_direction.x, -look_direction.z), minf(delta * 12.0, 1.0))
	velocity.x = desired.x
	velocity.z = desired.z
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	move_and_slide()
	var speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	warrior.update_locomotion(delta, speed, is_on_floor(), state == State.CHASE and frost_time == 0.0)
	strike_warning.visible = state == State.WINDUP

func receive_hit(amount: int, slow: float, kind: StringName = &"") -> bool:
	if training_target and required_hit != kind:
		return false
	if state == State.DEAD:
		return false
	if not training_target and state == State.IDLE:
		state = State.CHASE
	hit_flash = 0.18
	frost_time = maxf(frost_time, slow)
	var applied: bool = health.damage(amount)
	if applied and warrior != null and state != State.WINDUP and state != State.DEAD:
		warrior.play_action(&"Hit")
	_refresh_frost_effect()
	return applied

func _throw_frost() -> void:
	var bolt := Bolt.instantiate()
	var palm: Vector3 = warrior.palm.global_position
	bolt.position = get_parent().to_local(palm)
	bolt.direction = (target.global_position + Vector3.UP * 0.9 - palm).normalized()
	bolt.source = self
	bolt.damage = 14
	bolt.slow_duration = 1.25
	bolt.collision_layers = 3
	get_parent().add_child(bolt)

func _clear_path(offset: Vector3) -> bool:
	var eye := global_position + Vector3.UP * 0.8
	var query := PhysicsRayQueryParameters3D.create(eye, eye + offset, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _show_health(current: int, maximum: int) -> void:
	status.text = "%s   %d / %d" % [tr("Манекен" if training_target else opponent_name), current, maximum]

func _update_status_color(delta: float) -> void:
	hit_flash = maxf(hit_flash - delta, 0.0)
	if hit_flash > 0.0 or state == State.WINDUP:
		status.modulate = Color("#ffc287")
	elif frost_time > 0.0:
		status.modulate = Color("#86edff")
	else:
		status.modulate = Color("#f0f5ff")

func _refresh_frost_effect() -> void:
	var frozen := frost_time > 0.0 and state != State.DEAD
	if frozen == _coated:
		return
	_coated = frozen
	for faded_mesh: MeshInstance3D in frost_meshes:
		faded_mesh.material_overlay = Effects.coat() if frozen else null

func _die() -> void:
	state = State.DEAD
	remove_from_group("opponents")
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	status.hide()
	strike_warning.hide()
	defeated.emit()
	_refresh_frost_effect()
	if warrior != null:
		warrior.cancel_effects()
		warrior.play_action(&"Death")
		var wait := create_tween()
		wait.tween_interval(1.16)
		wait.tween_callback(queue_free)
	else:
		var fall := create_tween()
		fall.tween_property(visual, "rotation:z", -1.43, 0.26)
		fall.tween_interval(0.45)
		fall.tween_property(visual, "scale", Vector3.ZERO, 0.25)
		fall.tween_callback(queue_free)
func reset_to_home() -> void:
	if state == State.DEAD:
		return
	global_position = home
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	timer = 0.0
	frost_time = 0.0
	hit_flash = 0.0
	state = State.IDLE
	_refresh_frost_effect()
	if warrior != null:
		warrior.reset_to_idle()
	strike_warning.hide()
