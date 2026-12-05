extends CharacterBody3D

signal performed(action: StringName)
signal landed_hit(kind: StringName, target: Node3D)

enum Attack { NONE, SWORD, FROST, WAVE }

const GroundRecovery := preload("res://scripts/characters/ground_recovery.gd")
const PlayerAudio := preload("res://scripts/audio/player_audio.gd")
const Interaction := preload("res://scripts/locations/interaction.gd")
const Effects := preload("res://scripts/combat/frost_effects.gd")
const FrostWave := preload("res://scripts/combat/frost_wave.gd")
const FrostBolt := preload("res://scenes/combat/frost_bolt.tscn")
const WALK_SPEED := 4.0
const RUN_SPEED := 7.0
const WALK_TURN_SPEED := 10.0
const RUN_TURN_SPEED := 14.0
const DODGE_DURATION := 0.24
const GRAVITY := 20.0
const MELEE_BASE := 28
const SNOW_BASE := 22
const HP_PER_SHARD := 25
const MELEE_PER_SHARD := 12
const SNOW_PER_SHARD := 10
const LOOK_SENSITIVITY := 0.0028
const FROST_WAVE_COOLDOWN := 4.1
const MELEE_COOLDOWN := 0.42
const SWORD_COOLDOWN := 0.56
const MAGIC_COOLDOWN := 0.72

@onready var health := $Health
@onready var base_hp: int = health.maximum
@onready var visual: Node3D = $Visual
@onready var orbit: Node3D = $CameraYaw
@onready var pitch: Node3D = $CameraYaw/Pitch
@onready var spring_arm: SpringArm3D = $CameraYaw/Pitch/SpringArm
@onready var camera: Camera3D = $CameraYaw/Pitch/SpringArm/Camera3D
@onready var warrior := $Visual/Warrior

var active := true
var squad_heading := Vector3.FORWARD
var _ground_recovery := GroundRecovery.new()
var _audio := PlayerAudio.new()
var _hit_meshes: Array[Node] = []
var magic_selected := false
var hovered_enemy: Node3D
var _attack_requested := false
var _attack_cursor := Vector2.ZERO
var _frost_target: Node3D
var _frost_aim := Vector3.ZERO
var _melee_direction := Vector3.ZERO
var _wave_buffer := 0.0
var _window_focused := true
var _looking := false
var _look_cursor := Vector2.ZERO
var _cursor_position := Vector2.INF
var cinematic := false
var nearby_interaction: Node3D
var _interact_requested := false
const MAGIC_RANGE := 22.0
var crown_rank := 0
var _pending_attack := Attack.NONE
var _contact_delay := 0.0
var _contact_remaining := 0.0
var controls_captured := false
var dodge_time := 0.0
var dodge_cooldown := 0.0
var attack_cooldown := 0.0
var wave_cooldown := 0.0
var movement_slow := 0.0
var dodge_direction := Vector3.ZERO

func _ready() -> void:
	add_to_group("hero")
	_audio.name = "PlayerAudio"
	add_child(_audio)
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin != null:
			_hit_meshes.append(mesh)
	_ground_recovery.fallback = global_position
	spring_arm.add_excluded_object(get_rid())
	# The first-visit guide can pause before the spring arm has its first physics update.
	camera.position.z = spring_arm.spring_length
	health.depleted.connect(_on_depleted)
	_window_focused = get_window().has_focus()
	get_window().mouse_exited.connect(_on_mouse_exited)
	set_controls_captured(true)

func set_controls_captured(captured: bool) -> void:
	controls_captured = captured
	if not captured:
		_clear_control_requests()
	else:
		_cursor_position = get_viewport().get_mouse_position()
	_update_mouse_mode()

func _clear_control_requests() -> void:
	_audio.stop_steps()
	was_sprinting = false
	_interact_requested = false
	_attack_requested = false
	_wave_buffer = 0.0
	_end_camera_look()
	_set_hovered_enemy(null)

func _update_mouse_mode() -> void:
	var capture := _looking and controls_captured and _window_focused and active and not cinematic
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE

func _end_camera_look() -> void:
	if not _looking:
		return
	_looking = false
	_update_mouse_mode()
	if _window_focused:
		_cursor_position = _look_cursor
		get_viewport().warp_mouse(_look_cursor)

func _on_mouse_exited() -> void:
	_cursor_position = Vector2.INF
	_set_hovered_enemy(null)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_window_focused = false
		_clear_control_requests()
		_update_mouse_mode()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_window_focused = true
		_update_mouse_mode()

func _input(event: InputEvent) -> void:
	if event is InputEventMouse and not _looking:
		_cursor_position = event.position
	if _looking and event.is_action_released(&"camera_look"):
		_end_camera_look()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not active or not controls_captured or not _window_focused or cinematic:
		return
	if event.is_action_pressed(&"camera_look"):
		_look_cursor = event.position
		_looking = true
		_set_hovered_enemy(null)
		_update_mouse_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"melee"):
		_attack_requested = true
		_attack_cursor = _look_cursor if _looking else event.position
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"frost_wave") and not event.is_echo():
		request_frost_wave()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"interact"):
		_interact_requested = true
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"select_melee") or event.is_action_pressed(&"select_magic"):
		select_weapon(event.is_action_pressed(&"select_magic"))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _looking:
		var look_scale: float = LOOK_SENSITIVITY * GameSettings.mouse_sensitivity
		orbit.rotate_y(-event.screen_relative.x * look_scale)
		pitch.rotation.x = clampf(pitch.rotation.x - event.screen_relative.y * look_scale, -1.21, 0.83)
		if event.screen_relative.length_squared() >= 4.0:
			performed.emit(&"look")

func select_weapon(select_magic: bool) -> void:
	if magic_selected == select_magic:
		return
	magic_selected = select_magic
	_audio.play_effect(&"weapon_switch")
	performed.emit(&"select_magic" if magic_selected else &"select_melee")

func request_frost_wave() -> void:
	if not active or not controls_captured or crown_rank < 2 or wave_cooldown > 0.0:
		return
	_wave_buffer = maxf(_wave_buffer, 0.85)
func _physics_process(delta: float) -> void:
	if not active or cinematic:
		return
	dodge_time = maxf(dodge_time - delta, 0.0)
	dodge_cooldown = maxf(dodge_cooldown - delta, 0.0)
	attack_cooldown = maxf(attack_cooldown - delta, 0.0)
	wave_cooldown = maxf(wave_cooldown - delta, 0.0)
	movement_slow = maxf(movement_slow - delta, 0.0)
	var captured := controls_captured and _window_focused
	var axes := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_back") if captured else Vector2.ZERO
	var grounded := is_on_floor()
	var sprinting := captured and Input.is_action_pressed(&"sprint")
	var direction := _movement_direction(axes, sprinting)
	if not grounded:
		velocity.y -= GRAVITY * delta
	if captured and grounded and Input.is_action_just_pressed("dodge") and dodge_cooldown == 0.0:
		dodge_direction = -visual.global_basis.z
		face(dodge_direction)
		dodge_time = DODGE_DURATION
		dodge_cooldown = 0.72
		_cancel_attack()
		warrior.play_action(&"Dodge")
		_audio.play_effect(&"dodge")
		performed.emit(&"dodge")
	elif captured and grounded and Input.is_action_just_pressed("jump") and dodge_time == 0.0:
		velocity.y = 6.4
		if _pending_attack == Attack.NONE:
			warrior.play_action(&"Jump")
		_audio.play_effect(&"jump")
		performed.emit(&"jump")

	var desired := direction * (RUN_SPEED if sprinting else WALK_SPEED) * (0.72 if movement_slow > 0.0 else 1.0)
	if dodge_time > 0.0:
		desired = dodge_direction * 11.0
	elif _pending_attack == Attack.NONE and not direction.is_zero_approx():
		_steer_toward(direction, delta, sprinting)
	velocity.x = desired.x
	velocity.z = desired.z
	var impact_speed := -velocity.y
	move_and_slide()
	if _ground_recovery.update(self, delta, 0.42, 1.66):
		_cancel_attack()
		_audio.stop_steps()
		dodge_time = 0.0
		return
	if not grounded and is_on_floor() and impact_speed >= 3.6:
		_audio.play_effect(&"land")
	var stride := get_real_velocity() * Vector3(1, 0, 1)
	var speed := stride.length()
	if is_on_floor() and dodge_time <= 0.0 and speed > 1.0:
		squad_heading = squad_heading.lerp(stride / speed, minf(1.0, delta * 3.3)).normalized()
		if squad_heading.is_zero_approx():
			squad_heading = stride / speed
	if grounded and speed > 0.8 and dodge_time == 0.0:
		performed.emit(&"sprint" if sprinting else &"walk")
	_advance_attack(delta)
	_update_target()
	if captured and crown_rank >= 2 and wave_cooldown == 0.0 and Input.is_action_just_pressed(&"frost_wave"):
		_wave_buffer = 0.85
	if captured and dodge_time == 0.0 and _pending_attack == Attack.NONE:
		if _wave_buffer > 0.0 and wave_cooldown == 0.0:
			_wave_buffer = 0.0
			_cast_wave()
		elif _attack_requested and attack_cooldown == 0.0:
			if magic_selected:
				_cast_snow(_attack_cursor)
			else:
				_melee(_attack_cursor)
	_wave_buffer = maxf(0.0, _wave_buffer - delta)
	_attack_requested = false
	nearby_interaction = Interaction.choose(self) if captured else null
	if _interact_requested:
		_interact_requested = false
		if is_instance_valid(nearby_interaction):
			nearby_interaction.action.call()
	_sync_equipment()
	warrior.update_locomotion(delta, speed, is_on_floor(), sprinting)
	var step_speed := speed if captured and is_on_floor() and dodge_time == 0.0 and not direction.is_zero_approx() else 0.0
	_audio.update_steps(self, warrior.playback, step_speed, delta)

func set_crown_rank(rank: int) -> void:
	crown_rank = maxi(0, rank)
	health.set_maximum(base_hp + HP_PER_SHARD * crown_rank + (12 if Journey.progress.artifacts.has("HEARTHSTONE") else 0))
	_sync_equipment()

func _sync_equipment() -> void:
	var casting: bool = active and not cinematic and (_pending_attack in [Attack.FROST, Attack.WAVE] or warrior.staff_action_active() or (magic_selected and _pending_attack == Attack.NONE))
	warrior.set_equipment(active and not cinematic and crown_rank > 0, casting)

func melee_power() -> int:
	return MELEE_BASE + MELEE_PER_SHARD * crown_rank

func magic_power() -> int:
	return SNOW_BASE + SNOW_PER_SHARD * crown_rank + (8 if Journey.progress.artifacts.has("ICE_CHARM") else 0)

func face(direction: Vector3) -> void:
	visual.rotation.y = atan2(-direction.x, -direction.z)

func _movement_direction(axes: Vector2, sprinting: bool) -> Vector3:
	if axes.is_zero_approx():
		return -visual.global_basis.z if sprinting else Vector3.ZERO
	var direction := orbit.global_basis * Vector3(axes.x, 0.0, axes.y)
	direction.y = 0.0
	return direction.normalized()


func _steer_toward(direction: Vector3, delta: float, sprinting: bool) -> void:
	if direction.is_zero_approx():
		return
	var target_yaw := atan2(-direction.x, -direction.z)
	var turn_speed := RUN_TURN_SPEED if sprinting else WALK_TURN_SPEED
	visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))

func receive_hit(amount: int, slow: float = 0.0, kind: StringName = &"", attacker: Node3D = null, impact: Vector3 = Vector3.INF) -> bool:
	if not active or dodge_time > 0.0:
		return false
	movement_slow = maxf(movement_slow, slow)
	var guarded := amount
	if Journey.progress.artifacts.has("IRON_TOKEN"):
		guarded = maxi(1, roundi(guarded * 0.88))
	for escort in get_tree().get_nodes_in_group("allies"):
		var reduced: int = escort.cover_damage(self, guarded)
		if reduced < guarded:
			guarded = reduced
			break
	var applied: bool = health.damage(guarded)
	if applied:
		_audio.play_effect(&"player_hurt", not active)
		var point := impact if impact.is_finite() else CombatFeedback.contact(self, attacker)
		CombatFeedback.hit(self, _hit_meshes, kind, point)
	if applied and active and _pending_attack == Attack.NONE:
		warrior.play_action(&"Hit")
	return applied

func set_finished() -> void:
	active = false
	_audio.stop_all()
	_sync_equipment()
	velocity = Vector3.ZERO
	set_controls_captured(false)
	_cancel_attack()
	warrior.reset_to_idle()

func _on_depleted() -> void:
	set_finished()
	warrior.play_action(&"Death")

func respawn_at(point: Vector3) -> void:
	_audio.stop_all()
	_ground_recovery.last_floor = Vector3.INF
	_ground_recovery.fallback = point
	squad_heading = Vector3.FORWARD
	global_position = point
	reset_physics_interpolation()
	visual.rotation = Vector3.ZERO
	orbit.rotation.y = 0.0
	pitch.rotation.x = -0.22
	dodge_time = 0.0
	dodge_cooldown = 0.0
	attack_cooldown = 0.0
	wave_cooldown = 0.0
	movement_slow = 0.0
	_cancel_attack()
	velocity = Vector3.ZERO
	health.restore()
	warrior.reset_to_idle()
	active = true
	set_controls_captured(true)

func _melee(cursor: Vector2) -> void:
	var aim_point: Vector3 = _aim(cursor, camera.far).position
	_melee_direction = aim_point - global_position
	_melee_direction.y = 0.0
	if _melee_direction.is_zero_approx():
		_melee_direction = -visual.global_basis.z
	else:
		_melee_direction = _melee_direction.normalized()
	if crown_rank == 0:
		attack_cooldown = MELEE_COOLDOWN
		warrior.play_action(&"SwordAttack")
		_audio.play_effect(&"punch")
		_hit_melee_targets()
		return
	attack_cooldown = SWORD_COOLDOWN
	_begin_attack(Attack.SWORD, &"SwordSlash")

func _cast_snow(cursor: Vector2) -> void:
	var aim := _aim(cursor, MAGIC_RANGE)
	_frost_aim = aim.position
	var opponent := aim.get("collider") as CollisionObject3D
	if is_instance_valid(opponent) and opponent.is_in_group(&"opponents"):
		_frost_target = opponent.shape_owner_get_owner(opponent.shape_find_owner(aim.shape)) as Node3D
	attack_cooldown = MAGIC_COOLDOWN
	_begin_attack(Attack.FROST, &"StaffCast")
	_sync_equipment()
	warrior.begin_charge(crown_rank > 0)

func _begin_attack(kind: Attack, clip: StringName) -> void:
	_pending_attack = kind
	_contact_delay = warrior.contact_time(clip)
	_contact_remaining = _contact_delay
	warrior.play_action(clip)

func _advance_attack(delta: float) -> void:
	if _pending_attack == Attack.NONE:
		return
	var previous := _contact_remaining
	_contact_remaining -= delta
	if _pending_attack == Attack.SWORD:
		if previous > 0.11 and _contact_remaining <= 0.11:
			warrior.start_blade_trail()
			_audio.play_effect(&"sword_swing")
	else:
		warrior.update_charge(clampf(1.0 - _contact_remaining / _contact_delay, 0.0, 1.0), crown_rank > 0)
	if _contact_remaining > 0.0:
		return
	var resolved := _pending_attack
	_pending_attack = Attack.NONE
	match resolved:
		Attack.SWORD: _hit_melee_targets()
		Attack.FROST: _release_snow()
		Attack.WAVE: _release_wave()

func _cancel_attack() -> void:
	_pending_attack = Attack.NONE
	_frost_target = null
	warrior.cancel_effects()

func _hit_melee_targets() -> void:
	var forward := _melee_direction if not _melee_direction.is_zero_approx() else -visual.global_basis.z
	var eye := global_position + Vector3.UP * 0.75
	var space := get_world_3d().direct_space_state
	var reach_squared := pow(_melee_reach(), 2)
	var connected := false
	for opponent: Node3D in get_tree().get_nodes_in_group(&"opponents"):
		var offset := opponent.global_position - global_position
		var flat := Vector3(offset.x, 0.0, offset.z)
		if absf(offset.y) > 1.2 or flat.length_squared() > reach_squared:
			continue
		if not flat.is_zero_approx() and forward.dot(flat.normalized()) < 0.24:
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, eye + offset, 1)
		if space.intersect_ray(query).is_empty() and opponent.receive_hit(melee_power(), 0.0, &"melee", self):
			connected = true
			landed_hit.emit(&"melee", opponent)
	if connected:
		_audio.play_effect(&"sword_hit" if crown_rank > 0 else &"punch_hit")

func _melee_reach() -> float:
	return 2.45 if crown_rank > 0 else 2.0

func points_at_interaction() -> bool:
	if not is_instance_valid(nearby_interaction) or not _cursor_position.is_finite():
		return false
	var point := nearby_interaction.global_position
	if camera.is_position_behind(point):
		return false
	var head := point + Vector3.UP * (0.55 if nearby_interaction.get_parent() is CharacterBody3D else 0.1)
	return camera.unproject_position(head).distance_squared_to(_cursor_position) <= 34.0 * 34.0

func _update_target() -> void:
	var next: Node3D
	if controls_captured and _window_focused and not _looking and get_viewport().get_visible_rect().has_point(_cursor_position):
		var hit := _aim(_cursor_position, camera.far).get("collider") as Node3D
		if is_instance_valid(hit) and hit.is_in_group(&"opponents"):
			next = hit
	_set_hovered_enemy(next)

func _set_hovered_enemy(next: Node3D) -> void:
	if hovered_enemy == next:
		return
	if is_instance_valid(hovered_enemy):
		hovered_enemy.set_hovered(false)
	hovered_enemy = next
	if is_instance_valid(hovered_enemy):
		hovered_enemy.set_hovered(true)

func _aim(cursor: Vector2, distance_from_hero: float) -> Dictionary:
	var origin := camera.project_ray_origin(cursor)
	var ray := camera.project_ray_normal(cursor)
	var end := origin + ray * (distance_from_hero + origin.distance_to(global_position))
	var query := PhysicsRayQueryParameters3D.create(origin, end, 5, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {"position": end}
	return hit

func _release_snow() -> void:
	var hand: Vector3 = warrior.cast_origin()
	var target := _frost_target
	_frost_target = null
	var aim_point := target.global_position if is_instance_valid(target) else _frost_aim
	warrior.end_charge()
	CombatFeedback.cast_staff(hand)
	var strength := 1.0 + 0.38 * minf(crown_rank, 3)
	var chest := global_position + Vector3.UP * 1.0
	var cover := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(chest, hand, 1))
	if not cover.is_empty():
		Effects.burst(get_parent(), cover.position, strength, Effects.ICE, cover.normal)
		return
	var forward := -visual.global_basis.z
	if hand.distance_to(aim_point) < 0.03:
		return
	var bolt := FrostBolt.instantiate()
	bolt.position = get_parent().to_local(hand)
	bolt.direction = (aim_point - hand).normalized()
	bolt.source = self
	bolt.seek_point = target
	bolt.maximum_distance = MAGIC_RANGE if is_instance_valid(target) else minf(MAGIC_RANGE, hand.distance_to(aim_point) + 0.12)
	bolt.damage = magic_power()
	bolt.slow_duration = 2.0 + 0.9 * crown_rank
	bolt.strength = strength
	get_parent().add_child(bolt)
	Effects.burst(get_parent(), hand, 0.65 * strength, Effects.ICE, forward)

func _cast_wave() -> void:
	wave_cooldown = FROST_WAVE_COOLDOWN
	attack_cooldown = 0.55
	_begin_attack(Attack.WAVE, &"StaffWave")
	_sync_equipment()
	warrior.begin_charge(true)

func _release_wave() -> void:
	var tip: Vector3 = warrior.cast_origin()
	warrior.end_charge()
	CombatFeedback.cast_staff(tip, true)
	Effects.burst(get_parent(), tip, 1.2, Effects.ICE)
	var wave := FrostWave.new()
	wave.source = self
	wave.damage = 24 + 7 * crown_rank + (8 if Journey.progress.artifacts.has("ICE_CHARM") else 0)
	wave.position = get_parent().to_local(global_position + Vector3.UP * 0.15)
	get_parent().add_child(wave)

func celebrate_crown() -> void:
	Effects.burst(get_parent(), global_position + Vector3.UP * 0.27, 1.7, Effects.CROWN)
