extends CharacterBody3D

signal defeated
signal boss_status(title: String, current: int, maximum: int)

enum State { APPROACH, WINDUP, RECOVER, TRANSFORM, DEAD }
enum Strike { CUT, HEAVY, COMBO, BERSERK, SLAM }

const Recovery := preload("res://scripts/characters/ground_recovery.gd")
const Steering := preload("res://scripts/characters/ground_steering.gd")
const LevelNavigation := preload("res://scripts/locations/level_navigation.gd")
const Sword := preload("res://assets/models/threshold_sword.glb")
const Effects := preload("res://scripts/combat/frost_effects.gd")
const Cracks := preload("res://scripts/combat/king_cracks.gdshader")
const Shockwave := preload("res://scripts/combat/king_shockwave.gd")
const Blade := preload("res://scripts/combat/blade_ribbon.gd")
const BerserkModel := preload("res://assets/models/barserk_nutcracker_rig.scn")
const HallGrowthPoint := Vector3(0, 0, -56)
const PHASE_ONE := "Phase I · The False King"
const PHASE_TWO := "Phase II · Broken King"
const FIRST_PATTERN := [Strike.CUT, Strike.HEAVY, Strike.COMBO]
const SECOND_PATTERN := [Strike.BERSERK, Strike.SLAM, Strike.HEAVY, Strike.SLAM]

@onready var health := $Health
@onready var visual: Node3D = $Visual
@onready var body: CollisionShape3D = $Body
@onready var warning: MeshInstance3D = $AttackWarning
@onready var telegraph: Label3D = $Telegraph
@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var model: Node3D = $Visual/Model
@onready var animation: AnimationPlayer = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
@onready var skeleton: Skeleton3D = model.find_child("Skeleton3D", true, false) as Skeleton3D

var target: CharacterBody3D
var engaged := true
var state := State.APPROACH
var phase := 1
var transformations := 0
var _timer := 0.0
var _pattern_index := 0
var _strike := Strike.CUT
var _combo_left := 0
var _frost_time := 0.0
var _steering := Steering.new()
var _ground_recovery := Recovery.new()
var _growth_waiting := false
var _growth_space := Vector3.INF
var _growth := 1.0
var _attack_range := 0.0
var _blade: MeshInstance3D
var _grip_mark: Marker3D
var _tip_mark: Marker3D
var _damage_meshes: Array[Node] = []
var _crack_coat: ShaderMaterial
var _hovered := false
var _base_health := 0

func _ready() -> void:
	add_to_group("opponents")
	add_to_group("boss")
	_base_health = health.maximum
	health.maximum = GameSettings.enemy_health(_base_health)
	health.current = health.maximum
	GameSettings.difficulty_changed.connect(_apply_difficulty)
	health.changed.connect(_announce_hp)
	health.depleted.connect(_die)
	body.shape = body.shape.duplicate()
	_ground_recovery.fallback = HallGrowthPoint
	_loop_gaits()
	_damage_meshes = visual.find_children("*", "MeshInstance3D", true, false)
	_blade = Blade.new()
	add_child(_blade)
	_create_sword()
	_play(&"CombatIdle")
	if engaged:
		_announce_hp(health.current, health.maximum)

## Difficulty changed: rescale, keeping the damage already dealt; quietly before the duel.
func _apply_difficulty() -> void:
	if state == State.DEAD:
		return
	if engaged:
		health.set_maximum(GameSettings.enemy_health(_base_health))
	else:
		health.maximum = GameSettings.enemy_health(_base_health)
		health.current = health.maximum

func begin_duel() -> void:
	engaged = true
	_announce_hp(health.current, health.maximum)

func _physics_process(delta: float) -> void:
	if not engaged or state == State.DEAD or not is_instance_valid(target):
		return
	_frost_time = maxf(0.0, _frost_time - delta)
	var offset := target.global_position - global_position
	var flat := Vector3(offset.x, 0, offset.z)
	var distance := flat.length()
	var travel := Vector3.ZERO
	match state:
		State.APPROACH:
			if target.active and distance <= (4.5 if phase == 2 else 2.58):
				_start_attack()
			elif target.active:
				travel = _steering.direction(self, agent, target.global_position, delta) * (2.55 if phase == 2 else 3.28) * (0.69 if _frost_time > 0 else GameSettings.enemy_speed())
				_play(&"Walk" if phase == 2 or _frost_time > 0 else &"Run")
		State.WINDUP:
			var was := _timer
			_timer -= delta
			if _strike != Strike.SLAM and was > 0.12 and _timer <= 0.12:
				_blade.begin(_grip_mark, _tip_mark)
			if _timer <= 0:
				_impact(distance, flat, offset.y)
		State.RECOVER:
			_timer -= delta
			if _timer <= 0:
				state = State.APPROACH
		State.TRANSFORM:
			if _growth_waiting:
				if LevelNavigation.clear_capsule(self, global_position, 1.38, 4.60):
					_growth_waiting = false
					_animate_growth()
				else:
					if not _growth_space.is_finite() or Vector2(_growth_space.x - global_position.x, _growth_space.z - global_position.z).length() < 0.055:
						_growth_space = LevelNavigation.safe_point(self, HallGrowthPoint, 1.43, 4.68, 2, HallGrowthPoint)
					if _growth_space.is_finite():
						var step := _growth_space - global_position
						step.y = 0.0
						if step.length() < 1.10 and not test_move(global_transform, step):
							travel = step.normalized() * minf(3.05, step.length() / delta)
						else:
							travel = _steering.direction(self, agent, _growth_space, delta) * 3.05
			else:
				_timer -= delta
				if _timer <= 0:
					state = State.RECOVER
					phase = 2
					_timer = 0.64
					telegraph.hide()
					_announce_hp(health.current, health.maximum)
	if state in [State.APPROACH, State.RECOVER] and flat.length_squared() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-flat.x, -flat.z), minf(delta * 7.0, 1.0))
	velocity.x = travel.x
	velocity.z = travel.z
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	move_and_slide()
	var capsule := body.shape as CapsuleShape3D
	if _ground_recovery.update(self, delta, capsule.radius, capsule.height, agent.navigation_layers):
		_steering = Steering.new()

func receive_hit(amount: int, slow: float, kind: StringName = &"", attacker: Node3D = null, impact := Vector3.INF) -> bool:
	if not engaged or state in [State.DEAD, State.TRANSFORM] or amount <= 0:
		return false
	_frost_time = maxf(_frost_time, slow)
	var point := impact if impact.is_finite() else CombatFeedback.contact(self, attacker, 0.92 * _growth, 0.39 * _growth)
	var threshold := ceili(health.maximum * 0.30)
	if phase == 1 and health.current - amount <= threshold:
		var applied: bool = health.damage(health.current - threshold)
		_transform()
		if applied:
			CombatFeedback.hit(self, _damage_meshes, kind, point)
		return applied
	var was_hit: bool = health.damage(amount)
	if was_hit:
		CombatFeedback.hit(self, _damage_meshes, kind, point, state == State.DEAD)
	if was_hit and state == State.RECOVER:
		_play(&"Hit", true)
	return was_hit

func _start_attack() -> void:
	var choices := FIRST_PATTERN if phase == 1 else SECOND_PATTERN
	_strike = choices[_pattern_index % choices.size()] as Strike
	_pattern_index += 1
	_combo_left = 1 if _strike == Strike.COMBO else 0
	_begin_windup()

func _begin_windup() -> void:
	state = State.WINDUP
	var clip: StringName
	match _strike:
		Strike.HEAVY:
			clip = &"HeavyAttack"
			_timer = 0.8
			_attack_range = 5.15 if phase == 2 else 3.18
			telegraph.text = "Тяжёлый удар"
		Strike.SLAM:
			clip = &"GroundSlam"
			_timer = 31.0 / 30.0
			_attack_range = 6.8
			telegraph.text = "Ударная волна"
		Strike.BERSERK:
			clip = &"BerserkAttack"
			_timer = 0.60
			_attack_range = 4.85
			telegraph.text = "Удар сломанного короля"
		_:
			clip = &"SwordAttack"
			_timer = 13.0 / 30.0
			_attack_range = 2.85
			telegraph.text = "Двойной взмах" if _strike == Strike.COMBO else "Взмах"
	_play(clip, true)
	warning.scale = Vector3(_attack_range, 1.0, _attack_range)
	warning.show()
	telegraph.show()

func _impact(distance: float, flat: Vector3, height: float) -> void:
	if _strike == Strike.SLAM:
		var shock := Shockwave.new()
		shock.position = position + Vector3.UP * 0.08
		shock.target = target
		shock.maximum = _attack_range
		get_parent().add_child(shock)
		Effects.burst(get_parent(), global_position + Vector3.UP * 0.15, 1.5, Color("#ff694c"))
		_shake(0.25, 0.055)
	elif target.active and distance <= _attack_range and absf(height) <= 2.0:
		var in_arc := distance < 0.5 or (-visual.global_basis.z).dot(flat.normalized()) > 0.19
		var eye := global_position + Vector3.UP * _growth
		var ray := PhysicsRayQueryParameters3D.create(eye, target.global_position + Vector3.UP, 1)
		if in_arc and get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			var heavy := _strike == Strike.HEAVY or _strike == Strike.BERSERK
			target.receive_hit((39 if heavy else 27) if phase == 2 else (31 if heavy else 20), 0.0, &"melee", self)
	if _combo_left > 0:
		_combo_left -= 1
		_begin_windup()
		return
	warning.hide()
	telegraph.hide()
	state = State.RECOVER
	_timer = (0.92 if _strike in [Strike.HEAVY, Strike.SLAM] else 0.66) * GameSettings.enemy_rest()

func _transform() -> void:
	state = State.TRANSFORM
	transformations += 1
	if not LevelNavigation.clear_capsule(self, global_position, 1.38, 4.60):
		_growth_waiting = true
		agent.path_desired_distance = 0.16
		agent.target_desired_distance = 0.12
		_growth_space = LevelNavigation.safe_point(self, global_position, 1.43, 4.68, 2, HallGrowthPoint)
		telegraph.text = "Корона трескается…"
		telegraph.show()
		_play(&"Walk")
		return
	_animate_growth()

func _animate_growth() -> void:
	Soundtrack.set_berserk(true)
	_timer = 1.64
	warning.hide()
	_blade.clear()
	telegraph.text = "Корона трескается…"
	telegraph.show()
	_become_berserk()
	_play(&"BerserkTransformation", true)
	_announce_hp(health.current, health.maximum)
	_crack_coat = ShaderMaterial.new()
	_crack_coat.shader = Cracks
	set_hovered(_hovered)
	for piece: MeshInstance3D in _damage_meshes:
		for surface in piece.mesh.get_surface_count():
			var original := piece.mesh.surface_get_material(surface) as StandardMaterial3D
			if original != null and ("eye" in original.resource_name.to_lower() or "pupil" in original.resource_name.to_lower()):
				var glow := original.duplicate() as StandardMaterial3D
				glow.albedo_color = Color("#ff4b29")
				glow.emission_enabled = true
				glow.emission = Color("#ff3821")
				glow.emission_energy_multiplier = 2.9
				piece.set_surface_override_material(surface, glow)
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_growth, 1.0, 2.5, 1.36)
	for delay in [0.0, 0.34, 0.76]:
		var burst := create_tween()
		burst.tween_interval(delay)
		burst.tween_callback(func() -> void: Effects.burst(get_parent(), global_position + Vector3.UP * _growth * 0.62, 1.35, Color("#ff694c")))
	_shake(1.29, 0.065)

func set_hovered(hovered: bool) -> void:
	_hovered = hovered
	var coating: Material = Effects.hover_coat(_crack_coat) if hovered else _crack_coat
	for piece: MeshInstance3D in _damage_meshes:
		piece.material_overlay = coating

func _set_growth(value: float) -> void:
	_growth = value
	visual.scale = Vector3.ONE * value
	var capsule := body.shape as CapsuleShape3D
	capsule.height = 1.84 * value
	capsule.radius = 0.53 * value
	body.position.y = 0.92 * value
	agent.radius = 0.57 * value
	if value >= 2.45 and agent.navigation_layers != LevelNavigation.BERSERK_LAYER:
		agent.navigation_layers = LevelNavigation.BERSERK_LAYER
		_steering = Steering.new()
	agent.path_desired_distance = 0.55 * value
	agent.target_desired_distance = 0.62 * value
	telegraph.position.y = 2.28 * value

func _play(clip: StringName, restart := false) -> void:
	if restart:
		animation.stop()
	if animation.current_animation != clip or not animation.is_playing():
		animation.play(clip, 0.06)

func _announce_hp(current: int, maximum: int) -> void:
	boss_status.emit(PHASE_TWO if phase == 2 or transformations > 0 else PHASE_ONE, current, maximum)

func _die() -> void:
	state = State.DEAD
	remove_from_group("opponents")
	set_hovered(false)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	velocity = Vector3.ZERO
	warning.hide()
	telegraph.hide()
	_blade.clear()
	_play(&"Death", true)
	var ending := create_tween()
	ending.tween_interval(1.1)
	ending.tween_callback(defeated.emit)

func _loop_gaits() -> void:
	for name_in_clip in [&"Idle", &"Walk", &"Run", &"CombatIdle"]:
		animation.get_animation(name_in_clip).loop_mode = Animation.LOOP_LINEAR

## Во второй фазе обычный Щелкунчик сменяется моделью берсерка на том же скелете.
func _become_berserk() -> void:
	var berserk := BerserkModel.instantiate() as Node3D
	berserk.name = "Model"
	berserk.transform = model.transform
	model.name = "FalseKing"
	model.queue_free()
	visual.add_child(berserk)
	model = berserk
	animation = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	_loop_gaits()
	_damage_meshes = model.find_children("*", "MeshInstance3D", true, false)
	_create_sword()

func _create_sword() -> void:
	var binding := BoneAttachment3D.new()
	binding.bone_name = "Hand.R"
	skeleton.add_child(binding)
	var grip := Node3D.new()
	grip.position = Vector3(-0.015,0.071,-0.005)
	grip.quaternion = Quaternion(Vector3.UP, Vector3(-0.52,0.79,0.33).normalized())
	grip.scale = Vector3.ONE * 1.26
	binding.add_child(grip)
	var sword := Sword.instantiate() as Node3D
	sword.rotation.x = PI * 0.5
	grip.add_child(sword)
	_grip_mark = Marker3D.new()
	_grip_mark.position.y = 0.13
	grip.add_child(_grip_mark)
	_tip_mark = Marker3D.new()
	_tip_mark.position.y = 0.875
	grip.add_child(_tip_mark)

func _shake(duration: float, strength: float) -> void:
	if not is_instance_valid(target):
		return
	var camera: Camera3D = target.camera
	var shake := create_tween()
	shake.tween_method(func(t: float) -> void:
		var fade := (1.0-t)*strength
		camera.h_offset = cos(t * 75.0) * fade
		camera.v_offset = sin(t * 102.0) * fade,
		0.0, 1.0, duration)

func _exit_tree() -> void:
	if is_instance_valid(target) and is_instance_valid(target.camera):
		target.camera.h_offset = 0
		target.camera.v_offset = 0
