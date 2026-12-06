extends CharacterBody3D

enum State { IDLE, WALK, WORK, TALK, COMBAT, FOLLOW }

const CaptionFont := preload("res://assets/ui/main_menu/Alegreya.ttf")
const Recovery := preload("res://scripts/characters/ground_recovery.gd")
const Steering := preload("res://scripts/characters/ground_steering.gd")
const LevelNavigation := preload("res://scripts/locations/level_navigation.gd")
const Model := preload("res://assets/models/snow_guard.glb")
const Animator := preload("res://scripts/characters/warrior_animation.gd")
const Bolt := preload("res://scenes/combat/frost_bolt.tscn")

var state := State.IDLE
var display_name := ""
var greeting := ""
var friendly := false
var uniform := Color.WHITE
var stature := 1.0
var role := ""
var route: Array[Vector3] = []
var player: CharacterBody3D
var formation := Vector3.ZERO
var allied := false
var army_enabled := false
var ceremonial := false
var _waypoint := 0
var _wait := 0.9
var _rng := RandomNumberGenerator.new()
var _ranged := false
var _weapon := false
var _strike_wait := 0.0
var _cooldown := 0.0
var _cover_cooldown := 0.0
var _steering := Steering.new()
var _check_spawn := true
var _ground_recovery := Recovery.new()
var _search_wait := 0.0
var _scan_angle := 0.0
var _idle_clock := 0.0
var _target: Node3D
var _agent: NavigationAgent3D
var _pose: Node3D
var _caption: Label3D
var _meshes: Array[GeometryInstance3D] = []
var _fade := 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 9
	floor_snap_length = 0.2
	var body := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.62
	body.position.y = 0.81
	body.shape = capsule
	add_child(body)
	add_to_group("allies" if allied else "residents")
	_ranged = role == "mage"
	_weapon = role in ["warrior", "watch", "leader"]
	_pose = Animator.new()
	_pose.carries_sword = _weapon
	_pose.uses_ceremony = allied
	var display := Model.instantiate() as Node3D
	display.rotation.y = PI
	display.scale = Vector3.ONE * stature
	_pose.add_child(display)
	add_child(_pose)
	_tint(display)
	_meshes.assign(display.find_children("*", "GeometryInstance3D", true, false))
	if role == "watch":
		_equip_shield()
	_caption = Label3D.new()
	_caption.position.y = 1.95 * stature
	_caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_caption.font = CaptionFont
	_caption.font_size = 25
	_caption.outline_size = 5
	_caption.pixel_size = 0.004
	_caption.modulate = Color("#a2e6bf") if allied else Color("#fae5b9")
	_rng.seed = hash(display_name)
	_wait += _rng.randf_range(0.0, 1.1)
	_caption.text = tr(display_name)
	_caption.hide()
	add_child(_caption)
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.48
	_agent.target_desired_distance = 0.50
	_agent.radius = 0.38
	_ground_recovery.fallback = global_position
	add_child(_agent)

func set_talking(on: bool) -> void:
	if on:
		state = State.TALK
	else:
		state = State.IDLE

func _physics_process(delta: float) -> void:
	if ceremonial or not visible or not is_instance_valid(player):
		return
	if _check_spawn and NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) > 0:
		_check_spawn = false
		var candidate := LevelNavigation.safe_point(self, global_position, 0.38, 1.62, 1, player.global_position)
		if candidate.is_finite():
			global_position = candidate
			_ground_recovery.fallback = candidate
	_caption.text = tr(display_name)
	_caption.visible = global_position.distance_squared_to(player.global_position) < 23.04
	var desired := Vector3.ZERO
	var face_at := Vector3.ZERO
	if state == State.TALK:
		face_at = player.global_position - global_position
	elif allied:
		desired = _follow(delta)
		if is_instance_valid(_target):
			face_at = _target.global_position - global_position
		elif desired.length_squared() < 0.06:
			_idle_clock -= delta
			if _idle_clock <= 0.0:
				_idle_clock = _rng.randf_range(1.8, 3.7)
				_scan_angle = _rng.randf_range(-0.65, 0.65)
			face_at = player.squad_heading.rotated(Vector3.UP, _scan_angle)
	else:
		desired = _walk_route(delta)
		for opponent: Node3D in get_tree().get_nodes_in_group("opponents"):
			var separation := global_position - opponent.global_position
			separation.y = 0.0
			if separation.length_squared() > 0.03 and separation.length_squared() < 18.0:
				desired = _walk_toward(global_position + separation.normalized() * 3.0, 2.4, delta)
				break
	if face_at.length_squared() < 0.03:
		face_at = desired
	if face_at.length_squared() > 0.03:
		_pose.rotation.y = lerp_angle(_pose.rotation.y, atan2(-face_at.x, -face_at.z), minf(delta * 11.0, 1.0))
	velocity.x = desired.x
	velocity.z = desired.z
	if not is_on_floor():
		velocity.y -= delta * 20.0
	move_and_slide()
	if _ground_recovery.update(self, delta, 0.38, 1.62):
		_steering = Steering.new()
	_pose.update_locomotion(delta, Vector2(velocity.x, velocity.z).length(), is_on_floor(), desired.length() > 3.0)
	if allied:
		_fade_near_camera()

## A follower that steps right in front of the camera would fill the screen and hide the hero,
## so it turns see-through while it is that close.
func _fade_near_camera() -> void:
	var eye: Vector3 = player.camera.global_position
	var gap := eye.distance_to(global_position + Vector3.UP * 0.9 * stature)
	var fade := clampf((2.2 - gap) / 1.0, 0.0, 0.8)
	if absf(fade - _fade) < 0.02:
		return
	_fade = fade
	for mesh in _meshes:
		mesh.transparency = fade

func _walk_route(delta: float) -> Vector3:
	if route.is_empty():
		state = State.IDLE
		return Vector3.ZERO
	if _wait > 0.0:
		_wait -= delta
		state = State.WORK if role in ["forge", "merchant", "warrior", "mage"] else State.IDLE
		if _wait <= 0.0:
			if role in ["forge", "warrior"]:
				_pose.play_action(&"GuardStrike" if _weapon else &"SwordSlash")
			elif role == "mage":
				_pose.play_action(&"FrostCast")
		return Vector3.ZERO
	var offset := route[_waypoint] - global_position
	offset.y = 0
	if offset.length() <= 0.35:
		_waypoint = (_waypoint + 1) % route.size()
		_wait = _rng.randf_range(1.4, 3.0)
		return Vector3.ZERO
	state = State.WALK
	return _walk_toward(route[_waypoint], 1.22, delta)

func _walk_toward(destination: Vector3, pace: float, delta: float) -> Vector3:
	var direction := _steering.direction(self, _agent, destination, delta)
	if direction.is_zero_approx():
		return Vector3.ZERO
	for other: Node3D in get_tree().get_nodes_in_group("residents"):
		if other == self or not other.visible:
			continue
		var away := global_position - other.global_position
		away.y = 0
		if away.length_squared() > 0.01 and away.length_squared() < 0.67:
			direction += away.normalized() * 0.31
	return direction.normalized() * pace

func _follow(delta: float) -> Vector3:
	_cooldown = maxf(0, _cooldown - delta)
	_cover_cooldown = maxf(0, _cover_cooldown - delta)
	if not player.active:
		_target = null
		return Vector3.ZERO
	if _strike_wait > 0:
		_strike_wait -= delta
		if _strike_wait <= 0 and is_instance_valid(_target):
			_strike(_target)
		return Vector3.ZERO
	_search_wait -= delta
	if _search_wait <= 0.0:
		_target = _closest_enemy() if army_enabled else null
		_search_wait = 0.36
	var facing: Vector3 = player.squad_heading
	var right := facing.cross(Vector3.UP)
	var destination := _clear_camera_line(player.global_position + right * formation.x - facing * formation.z)
	state = State.FOLLOW
	var stop_radius := 0.86
	if is_instance_valid(_target):
		state = State.COMBAT
		var offset := _target.global_position - global_position
		var attack_distance := 7.0 if _ranged else 1.88
		if offset.length() < attack_distance and _clear_path(_target):
			if _cooldown == 0:
				var clip := &"FrostCast" if _ranged else &"GuardStrike"
				_pose.play_action(clip)
				_strike_wait = _pose.contact_time(clip)
				_cooldown = 1.22
				return Vector3.ZERO
			return _squad_spacing() * 1.3
		var approach := global_position - _target.global_position
		approach.y = 0.0
		if approach.length_squared() < 0.04:
			approach = -facing
		var flank := -0.46 if role == "warrior" else (0.5 if role == "watch" else 0.0)
		destination = _target.global_position + approach.normalized().rotated(Vector3.UP, flank) * (4.5 if _ranged else 1.24)
		stop_radius = 0.38
	var separation := _squad_spacing()
	var remaining := (global_position - destination) * Vector3(1, 0, 1)
	if remaining.length() < stop_radius:
		return separation * 1.2
	var direction := _steering.direction(self, _agent, destination, delta)
	if direction.is_zero_approx():
		return separation * 1.1
	var gap := global_position.distance_to(player.global_position)
	var pace := minf(7.1 if gap > 6.8 else 4.45, 1.6 + remaining.length() * 1.45)
	var desired := (direction + separation * 0.72).normalized() * pace
	if test_move(global_transform, desired * delta * 2.0):
		return direction * pace
	return desired

# The rear formation slot sits on the camera's sight line, so the follower hid the hero.
# Slide any slot that falls between the camera and the hero out to the side.
func _clear_camera_line(destination: Vector3) -> Vector3:
	var eye: Vector3 = player.camera.global_position
	var sight := (player.global_position - eye) * Vector3(1, 0, 1)
	var length := sight.length()
	if length < 0.1:
		return destination
	var along := sight / length
	var offset := (destination - eye) * Vector3(1, 0, 1)
	var depth := offset.dot(along)
	if depth <= 0.0 or depth >= length:
		return destination
	var lateral := offset - along * depth
	const CLEARANCE := 1.3
	if lateral.length() >= CLEARANCE:
		return destination
	var side := lateral.normalized() if lateral.length() > 0.05 else along.cross(Vector3.UP) * (-1.0 if formation.x < 0.0 else 1.0)
	# Also keep the follower out of the camera's near field, where it would fill the frame.
	var cleared := eye + along * maxf(depth, length * 0.5) + side * CLEARANCE
	return Vector3(cleared.x, destination.y, cleared.z)

func _squad_spacing() -> Vector3:
	var push := Vector3.ZERO
	for unit: Node3D in get_tree().get_nodes_in_group("allies"):
		if unit == self:
			continue
		var away := (global_position - unit.global_position) * Vector3(1, 0, 1)
		var distance := away.length()
		if distance < 1.5:
			push += away.normalized() * (1.5 - distance)
	var from_player := (global_position - player.global_position) * Vector3(1, 0, 1)
	if from_player.length() < 1.42:
		push += from_player.normalized() * (1.42 - from_player.length()) * 1.2
	return push.limit_length(1.0)

func _closest_enemy() -> Node3D:
	var best: Node3D
	var score := INF
	for candidate: Node3D in get_tree().get_nodes_in_group("opponents"):
		if candidate.is_in_group("duelists") or candidate.is_in_group("boss") or candidate.training_target:
			continue
		var protected_distance := candidate.global_position.distance_to(player.global_position)
		var own_distance := candidate.global_position.distance_to(global_position)
		if protected_distance > 13.0 or own_distance > 15.0:
			continue
		var rank := protected_distance * (0.85 if role == "watch" else 0.41) + own_distance * (0.65 if _ranged else 1.0)
		if _ranged and _clear_path(candidate):
			rank -= 2.0
		for ally: Node3D in get_tree().get_nodes_in_group("allies"):
			if ally != self and ally._target == candidate:
				rank += 3.2
		if candidate == _target:
			rank -= 0.9
		if rank < score:
			score = rank
			best = candidate
	return best

func _clear_path(enemy: Node3D) -> bool:
	var eye := global_position + Vector3.UP
	var toward := enemy.global_position + Vector3.UP
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, toward, 1)).is_empty()

func _strike(enemy: Node3D) -> void:
	if not enemy.is_in_group("opponents") or not _clear_path(enemy):
		return
	if _ranged and global_position.distance_to(enemy.global_position) < 8.5:
		var bolt := Bolt.instantiate()
		var origin: Vector3 = _pose.palm.global_position
		bolt.position = get_parent().to_local(origin)
		bolt.direction = (enemy.global_position + Vector3.UP - origin).normalized()
		bolt.source = self
		bolt.damage = 13
		bolt.slow_duration = 0.75
		get_parent().add_child(bolt)
	elif global_position.distance_to(enemy.global_position) <= 2.35:
		_pose.start_blade_trail()
		enemy.receive_hit(16 if role == "watch" else 19, 0.0, &"ally", self)

func reset_formation(at: Vector3) -> void:
	global_position = at
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_target = null
	_strike_wait = 0.0
	_cooldown = 0.0
	_cover_cooldown = 0.0
	_steering = Steering.new()
	_check_spawn = true
	_ground_recovery.fallback = at
	_ground_recovery.last_floor = Vector3.INF
	_pose.reset_to_idle()

func cover_damage(hero: CharacterBody3D, damage: int) -> int:
	if role != "watch" or not army_enabled or _cover_cooldown > 0 or global_position.distance_to(hero.global_position) > 3.2:
		return damage
	_cover_cooldown = 2.7
	return maxi(1, roundi(damage * 0.67))

func _equip_shield() -> void:
	var hand := BoneAttachment3D.new()
	hand.bone_name = "Hand.L"
	_pose.skeleton.add_child(hand)
	var shield := MeshInstance3D.new()
	var roundel := CylinderMesh.new()
	roundel.top_radius = 0.245
	roundel.bottom_radius = 0.23
	roundel.height = 0.09
	roundel.radial_segments = 22
	shield.mesh = roundel
	shield.rotation.x = PI * 0.5
	shield.position = Vector3(0, 0.12, -0.075)
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color("#7693ad")
	bronze.metallic = 0.65
	bronze.roughness = 0.36
	shield.material_override = bronze
	hand.add_child(shield)

func _tint(display: Node3D) -> void:
	for piece: MeshInstance3D in display.find_children("*", "MeshInstance3D", true, false):
		for index in piece.mesh.get_surface_count():
			var source := piece.mesh.surface_get_material(index) as StandardMaterial3D
			if source != null and (source.metallic > 0.3 or "wool" in source.resource_name.to_lower()):
				var dyed := source.duplicate() as StandardMaterial3D
				dyed.albedo_color = dyed.albedo_color.lerp(uniform, 0.55)
				if role in ["merchant", "civilian", "mage"]:
					dyed.metallic = 0.12
					dyed.roughness = 0.82
				piece.set_surface_override_material(index, dyed)
