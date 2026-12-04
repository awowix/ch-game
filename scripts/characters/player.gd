extends CharacterBody3D

signal performed(action: StringName)
signal landed_hit(kind: StringName, target: Node3D)

const FrostBolt := preload("res://scenes/combat/frost_bolt.tscn")
const WALK_SPEED := 4.0
const RUN_SPEED := 7.0
const DODGE_DURATION := 0.24
const GRAVITY := 20.0
const LOOK_SENSITIVITY := 0.0028

@onready var health := $Health
@onready var visual: Node3D = $Visual
@onready var orbit: Node3D = $CameraYaw
@onready var pitch: Node3D = $CameraYaw/Pitch
@onready var spring_arm: SpringArm3D = $CameraYaw/Pitch/SpringArm
@onready var camera: Camera3D = $CameraYaw/Pitch/SpringArm/Camera3D
@onready var slash: MeshInstance3D = $Visual/Slash
@onready var warrior := $Visual/Warrior

var active := true
var controls_captured := false
var dodge_time := 0.0
var dodge_cooldown := 0.0
var attack_cooldown := 0.0
var dodge_direction := Vector3.ZERO
var capture_click_consumed := false

func _ready() -> void:
	spring_arm.add_excluded_object(get_rid())
	# The first-visit guide can pause before the spring arm has its first physics update.
	camera.position.z = spring_arm.spring_length
	health.depleted.connect(_on_depleted)
	set_controls_captured(true)

func set_controls_captured(captured: bool) -> void:
	controls_captured = captured
	capture_click_consumed = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and active:
		set_controls_captured(false)

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("ui_cancel"):
		set_controls_captured(false)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not controls_captured:
		set_controls_captured(true)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and controls_captured:
		var look_scale: float = LOOK_SENSITIVITY * GameSettings.mouse_sensitivity
		orbit.rotate_y(-event.screen_relative.x * look_scale)
		pitch.rotation.x = clampf(pitch.rotation.x - event.screen_relative.y * look_scale, -1.05, 0.45)

func _physics_process(delta: float) -> void:
	if not active:
		return
	dodge_time = maxf(dodge_time - delta, 0.0)
	dodge_cooldown = maxf(dodge_cooldown - delta, 0.0)
	attack_cooldown = maxf(attack_cooldown - delta, 0.0)
	var captured := controls_captured
	var axes := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_back") if captured else Vector2.ZERO
	var direction := orbit.transform.basis * Vector3(axes.x, 0, axes.y)
	var grounded := is_on_floor()
	var sprinting := captured and Input.is_action_pressed("sprint")
	if not grounded:
		velocity.y -= GRAVITY * delta
	if captured and grounded and Input.is_action_just_pressed("dodge") and dodge_cooldown == 0.0:
		dodge_direction = direction.normalized() if not direction.is_zero_approx() else -orbit.transform.basis.z
		face(dodge_direction)
		dodge_time = DODGE_DURATION
		dodge_cooldown = 0.72
		warrior.play_action(&"Dodge")
		performed.emit(&"dodge")
	elif captured and grounded and Input.is_action_just_pressed("jump") and dodge_time == 0.0:
		velocity.y = 6.4
		warrior.play_action(&"Jump")
		performed.emit(&"jump")

	var desired := direction * (RUN_SPEED if sprinting else WALK_SPEED)
	if dodge_time > 0.0:
		desired = dodge_direction * 11.0
	elif not direction.is_zero_approx():
		face(direction)
	velocity.x = desired.x
	velocity.z = desired.z
	move_and_slide()
	var speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if grounded and speed > 0.8 and dodge_time == 0.0:
		performed.emit(&"sprint" if sprinting else &"walk")
	if captured and not capture_click_consumed and dodge_time == 0.0 and attack_cooldown == 0.0:
		if Input.is_action_just_pressed("melee"):
			if direction.is_zero_approx():
				face(-orbit.transform.basis.z)
			_melee()
		elif Input.is_action_just_pressed("snow"):
			face(-orbit.transform.basis.z)
			_cast_snow()
	capture_click_consumed = false
	warrior.update_locomotion(delta, speed, is_on_floor(), sprinting)

func face(direction: Vector3) -> void:
	visual.rotation.y = atan2(-direction.x, -direction.z)

func receive_hit(amount: int, _slow: float = 0.0) -> bool:
	if not active or dodge_time > 0.0:
		return false
	var applied: bool = health.damage(amount)
	if applied and active:
		warrior.play_action(&"Hit")
	return applied

func set_finished() -> void:
	active = false
	velocity = Vector3.ZERO
	set_controls_captured(false)
	warrior.reset_to_idle()

func _on_depleted() -> void:
	set_finished()
	warrior.play_action(&"Death")

func respawn_at(point: Vector3) -> void:
	global_position = point
	reset_physics_interpolation()
	visual.rotation = Vector3.ZERO
	orbit.rotation.y = 0.0
	pitch.rotation.x = -0.22
	dodge_time = 0.0
	dodge_cooldown = 0.0
	attack_cooldown = 0.0
	slash.hide()
	velocity = Vector3.ZERO
	health.restore()
	warrior.reset_to_idle()
	active = true
	set_controls_captured(true)

func _melee() -> void:
	attack_cooldown = 0.42
	warrior.play_action(&"SwordAttack")
	var forward := -visual.global_basis.z
	for node in get_tree().get_nodes_in_group("opponents"):
		var target := node as Node3D
		var offset := target.global_position - global_position
		var flat := Vector3(offset.x, 0, offset.z)
		if absf(offset.y) > 1.2 or flat.length_squared() > 2.5 * 2.5:
			continue
		if not flat.is_zero_approx() and forward.dot(flat.normalized()) < 0.24:
			continue
		var eye := global_position + Vector3.UP * 0.75
		var query := PhysicsRayQueryParameters3D.create(eye, eye + offset, 1)
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty() and target.receive_hit(28, 0.0, &"melee"):
			landed_hit.emit(&"melee", target)
	slash.show()
	slash.rotation.y = 0.95
	var swing := create_tween()
	swing.tween_property(slash, "rotation:y", -0.95, 0.19)
	swing.tween_callback(slash.hide)

func _cast_snow() -> void:
	attack_cooldown = 0.67
	warrior.play_action(&"MagicCast")
	var bolt := FrostBolt.instantiate()
	bolt.direction = -visual.global_basis.z
	bolt.source = self
	get_parent().add_child(bolt)
	bolt.global_position = global_position + Vector3.UP * 0.81
