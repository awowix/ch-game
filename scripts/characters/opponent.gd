extends CharacterBody3D

enum State { IDLE, CHASE, WINDUP, RECOVER, RETURN, DEAD }

signal defeated

const Recovery := preload("res://scripts/characters/ground_recovery.gd")
const Steering := preload("res://scripts/characters/ground_steering.gd")
const LevelNavigation := preload("res://scripts/locations/level_navigation.gd")
const Effects := preload("res://scripts/combat/frost_effects.gd")
const WINDUP_DURATION := 0.58
const Bolt := preload("res://scenes/combat/frost_bolt.tscn")

@export var training_target := false
@export var ranged := false
@export var heavy := false
var warning_line := ""
var _warning_time := 0.0
var _nav: NavigationAgent3D
var _steering := Steering.new()
var _ground_recovery := Recovery.new()
var spawn_anchor := Vector3.INF
var _place_on_navigation := true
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
var _hovered := false
var _base_health := 0

func _ready() -> void:
	add_to_group("opponents")
	if not training_target:
		_base_health = health.maximum
		health.maximum = GameSettings.enemy_health(_base_health)
		health.current = health.maximum
		GameSettings.difficulty_changed.connect(_apply_difficulty)
	health.changed.connect(_show_health)
	health.depleted.connect(_die)
	_show_health(health.current, health.maximum)
	_ground_recovery.fallback = global_position
	if not training_target:
		_nav = NavigationAgent3D.new()
		_nav.path_desired_distance = 0.48
		_nav.target_desired_distance = 0.43
		add_child(_nav)

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	frost_time = maxf(frost_time - delta, 0.0)
	_update_status_color(delta)
	_refresh_frost_effect()
	if _warning_time > 0.0:
		_warning_time -= delta
		if _warning_time <= 0.0:
			_show_health(health.current, health.maximum)
	if training_target:
		return
	if _place_on_navigation and NavigationServer3D.map_get_iteration_id(_nav.get_navigation_map()) > 0:
		_place_on_navigation = false
		if spawn_anchor.is_finite():
			var candidate := LevelNavigation.safe_point(self, global_position, 0.46, 1.78, 1, spawn_anchor, true)
			if not candidate.is_finite():
				candidate = LevelNavigation.safe_point(self, spawn_anchor, 0.46, 1.78, 1, spawn_anchor, true)
			if candidate.is_finite():
				global_position = candidate
				home = candidate
				_ground_recovery.fallback = candidate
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
				if not warning_line.is_empty():
					status.text = tr(warning_line)
					_warning_time = 1.65
		State.CHASE:
			if not is_instance_valid(target) or not target.active or home.distance_to(global_position) > leash_range or distance > leash_range:
				state = State.RETURN
			elif can_see and distance < (7.3 if ranged else 1.65) and absf(to_target.y) < 1.15:
				state = State.WINDUP
				timer = (0.91 if heavy else WINDUP_DURATION) * GameSettings.enemy_windup()
				var strike := &"FrostCast" if ranged else &"GuardStrike"
				warrior.play_action(strike, warrior.contact_time(strike) / timer if not ranged else 1.0)
				if ranged:
					timer = warrior.contact_time(strike)
					warrior.begin_charge(false)
			else:
				desired = _steering.direction(self, _nav, target.global_position, delta) * (1.25 if frost_time > 0.0 else (2.45 if heavy else 3.25) * GameSettings.enemy_speed())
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
					target.receive_hit(27 if heavy else 18, 0.0, &"melee", self)
				state = State.RECOVER
				timer = (1.05 if heavy else 0.75) * GameSettings.enemy_rest()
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
				desired = _steering.direction(self, _nav, home, delta) * 2.85

	var look_direction := desired if state == State.RETURN else flat
	if state != State.IDLE and not look_direction.is_zero_approx():
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-look_direction.x, -look_direction.z), minf(delta * 12.0, 1.0))
	velocity.x = desired.x
	velocity.z = desired.z
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	move_and_slide()
	if _ground_recovery.update(self, delta, 0.46, 1.78):
		_steering = Steering.new()
		state = State.RETURN
		warrior.cancel_effects()
	var speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	warrior.update_locomotion(delta, speed, is_on_floor(), state == State.CHASE and frost_time == 0.0)
	strike_warning.visible = state == State.WINDUP

## Difficulty changed mid-fight: rescale, keeping the damage already dealt.
func _apply_difficulty() -> void:
	if state != State.DEAD:
		health.set_maximum(GameSettings.enemy_health(_base_health))

func receive_hit(amount: int, slow: float, kind: StringName = &"", attacker: Node3D = null, impact := Vector3.INF) -> bool:
	if training_target and required_hit != kind:
		return false
	if state == State.DEAD:
		return false
	if not training_target and state == State.IDLE:
		state = State.CHASE
	frost_time = maxf(frost_time, slow)
	var applied: bool = health.damage(amount)
	if applied:
		hit_flash = 0.18
	if applied and warrior != null and state != State.WINDUP and state != State.DEAD:
		warrior.play_action(&"Hit")
	_refresh_frost_effect()
	if applied:
		var point := impact if impact.is_finite() else CombatFeedback.contact(self, attacker)
		CombatFeedback.hit(self, frost_meshes, kind, point, state == State.DEAD, training_target)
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
	_refresh_coating()

func set_hovered(hovered: bool) -> void:
	_hovered = hovered
	_refresh_coating()

func _refresh_coating() -> void:
	var coating: Material = Effects.coat() if _coated else null
	if _hovered and state != State.DEAD:
		coating = Effects.hover_coat(coating)
	for faded_mesh: MeshInstance3D in frost_meshes:
		faded_mesh.material_overlay = coating

func _die() -> void:
	state = State.DEAD
	remove_from_group("opponents")
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	status.hide()
	strike_warning.hide()
	defeated.emit()
	_refresh_frost_effect()
	if _hovered:
		set_hovered(false)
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
	_ground_recovery.last_floor = Vector3.INF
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
