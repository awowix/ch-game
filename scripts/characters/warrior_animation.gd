extends Node3D

const CEREMONY_PATH := "res://assets/animations/coronation.tres"
const BATTLE := preload("res://assets/animations/warrior_combat.tres")
const STAFF := preload("res://assets/models/frostwood_staff.glb")
const STAFF_CLIPS := [&"StaffIdle", &"StaffWalk", &"StaffRun", &"StaffCast", &"StaffWave"]
const STAFF_ARM := ["UpperArm.L", "Forearm.L", "Hand.L"]
const SWORD := preload("res://assets/models/threshold_sword.glb")
const Effects := preload("res://scripts/combat/frost_effects.gd")
const BladeRibbon := preload("res://scripts/combat/blade_ribbon.gd")
const CLIPS := [&"Idle", &"Walk", &"Run", &"Jump", &"Dodge", &"SwordAttack", &"Hit", &"Death"]
const WALK_CLIP_SPEED := 2.1
const RUN_CLIP_SPEED := 4.6

@export var carries_sword := false
@export var uses_ceremony := false
@export var uses_staff := false
@onready var animation: AnimationPlayer = find_child("AnimationPlayer", true, false) as AnimationPlayer
@onready var skeleton: Skeleton3D = find_child("Skeleton3D", true, false) as Skeleton3D

var animation_tree: AnimationTree
var playback: AnimationNodeStateMachinePlayback
var weapon: Node3D
var palm: Marker3D
var staff: Node3D
var staff_tip: Marker3D
var _staff_library: AnimationLibrary
var _staff_tilt := 0.15
var _staff_charge := 0.0
var _blade_base: Marker3D
var _blade_tip: Marker3D
var _ribbon: BladeRibbon
var _charge: Node3D
var _charge_core: MeshInstance3D
var _charge_light: OmniLight3D
var _charge_particles: GPUParticles3D
var _charge_ring: MeshInstance3D
var _orbiting_ice: Array[MeshInstance3D] = []
var _requested := &"Idle"
var _action_time := 0.0
var _ceremony: AnimationLibrary

func _ready() -> void:
	_install_battle_library()
	if uses_ceremony:
		_install_ceremony()
	if uses_staff:
		_install_staff_library()
	var states := AnimationNodeStateMachine.new()
	var clips: Array[StringName] = []
	for state_name: StringName in CLIPS:
		if animation.has_animation(state_name):
			clips.append(state_name)
	clips.append_array([&"GuardStrike"] if carries_sword else [&"SwordSlash", &"FrostCast", &"Guard"])
	if _ceremony != null:
		clips.append_array(_ceremony.get_animation_list())
	if uses_staff:
		clips.append_array(STAFF_CLIPS)
	for state_name: StringName in clips:
		var clip := animation.get_animation(_animation_name(state_name))
		var gait: bool = state_name in [&"Walk", &"Run", &"StaffWalk", &"StaffRun"]
		if not String(_animation_name(state_name)).begins_with("battle/"):
			if state_name == &"Walk":
				_freeze_walk_body(clip)
				if animation.has_animation(&"Idle"):
					_prepare_gait_arms(clip, animation.get_animation(&"Idle"))
				_enhance_motion(clip, state_name)
			elif state_name == &"Run":
				if animation.has_animation(&"Idle"):
					_prepare_gait_arms(clip, animation.get_animation(&"Idle"))
				_enhance_motion(clip, state_name)
			elif state_name == &"SwordAttack":
				_enhance_motion(clip, state_name)
		clip.loop_mode = Animation.LOOP_LINEAR if gait or state_name in [&"Idle", &"SittingIdle", &"StaffIdle"] else Animation.LOOP_NONE
		states.add_node(state_name, _clip_node(state_name, gait or state_name == &"GuardStrike"))
	for from: StringName in clips:
		for to: StringName in clips:
			if from == to:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			transition.xfade_time = 0.075 if to in [&"Walk", &"Run", &"Idle", &"StaffIdle", &"StaffWalk", &"StaffRun"] else 0.055
			states.add_transition(from, to, transition)

	animation_tree = AnimationTree.new()
	animation_tree.name = "AnimationTree"
	animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	animation_tree.process_physics_priority = -5
	add_child(animation_tree)
	animation_tree.tree_root = states
	animation_tree.anim_player = animation_tree.get_path_to(animation)
	animation_tree.root_node = animation_tree.get_path_to(animation.get_node(animation.root_node))
	playback = animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	animation_tree.active = true
	_mount_gear()
	reset_to_idle()

func _install_battle_library() -> void:
	var library := AnimationLibrary.new()
	var path := animation.get_node(animation.root_node).get_path_to(skeleton)
	for clip_name in BATTLE.get_animation_list():
		if (clip_name == "GuardStrike") != carries_sword:
			continue
		var clip := BATTLE.get_animation(clip_name).duplicate() as Animation
		for index in clip.get_track_count():
			var bone := clip.track_get_path(index).get_concatenated_subnames()
			clip.track_set_path(index, NodePath("%s:%s" % [path, bone]))
		_enhance_motion(clip, StringName(clip_name))
		library.add_animation(clip_name, clip)
	if not carries_sword:
		var guard := Animation.new()
		guard.length = 0.32
		var cast := library.get_animation(&"FrostCast")
		for index in cast.get_track_count():
			var bone := cast.track_get_path(index).get_concatenated_subnames()
			if bone not in ["Chest", "UpperArm.L", "Forearm.L", "Hand.L"]:
				continue
			var track := guard.add_track(Animation.TYPE_ROTATION_3D)
			guard.track_set_path(track, cast.track_get_path(index))
			guard.track_insert_key(track, 0.0, cast.rotation_track_interpolate(index, 0.0))
			guard.track_insert_key(track, 0.19, cast.rotation_track_interpolate(index, 0.25))
			guard.track_insert_key(track, 0.32, cast.rotation_track_interpolate(index, 0.25))
		library.add_animation(&"Guard", guard)
	animation.add_animation_library(&"battle", library)

func _install_staff_library() -> void:
	_staff_library = AnimationLibrary.new()
	var cast := animation.get_animation(&"battle/FrostCast")
	var held: Dictionary[String, Quaternion] = {}
	for track in cast.get_track_count():
		var bone := String(cast.track_get_path(track).get_concatenated_subnames())
		if bone in STAFF_ARM and cast.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			held[bone] = cast.rotation_track_interpolate(track, 0.075)
	for gait in [&"Idle", &"Walk", &"Run"]:
		var motion := animation.get_animation(gait).duplicate() as Animation
		for track in motion.get_track_count():
			var bone := String(motion.track_get_path(track).get_concatenated_subnames())
			if not held.has(bone) or motion.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			for key in motion.track_get_key_count(track):
				var rotation: Quaternion = motion.track_get_key_value(track, key)
				motion.track_set_key_value(track, key, rotation.slerp(held[bone], 0.83))
		_staff_library.add_animation(StringName("Staff" + String(gait)), motion)
	_staff_library.add_animation(&"StaffCast", cast.duplicate() as Animation)
	var wave := cast.duplicate() as Animation
	for track in wave.get_track_count():
		var bone := String(wave.track_get_path(track).get_concatenated_subnames())
		if bone != "UpperArm.L" or wave.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		for key in wave.track_get_key_count(track):
			var time := wave.track_get_key_time(track, key)
			var sweep := sin(clampf(time / wave.length, 0.0, 1.0) * PI) * 0.31
			var rotation: Quaternion = wave.track_get_key_value(track, key)
			wave.track_set_key_value(track, key, rotation * Quaternion(Vector3.FORWARD, sweep))
	_staff_library.add_animation(&"StaffWave", wave)
	animation.add_animation_library(&"staff", _staff_library)

func _enhance_motion(clip: Animation, move: StringName) -> void:
	# Add a small, readable follow-through to the imported motion. Keeping this
	# on the existing bone tracks preserves the rig and attack timing.
	var gait := move == &"Walk" or move == &"Run"
	var strength := 1.0 if move != &"Run" else 1.45
	for track in clip.get_track_count():
		var bone := String(clip.track_get_path(track).get_concatenated_subnames())
		if move == &"Run" and bone == "Hips" and clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
			var bounce := 0.085 if move == &"Walk" else 0.12
			for key in clip.track_get_key_count(track):
				var phase := clip.track_get_key_time(track, key) / maxf(clip.length, 0.001)
				var position := clip.position_track_interpolate(track, clip.track_get_key_time(track, key))
				position.y += absf(sin(phase * TAU)) * bounce * strength
				clip.track_set_key_value(track, key, position)
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		if bone not in ["Hips", "Spine", "Chest", "Neck", "Head", "UpperArm.R", "UpperArm.L", "Forearm.R", "Forearm.L", "TailBase"]:
			continue
		for key in clip.track_get_key_count(track):
			var time := clip.track_get_key_time(track, key)
			var phase := time / maxf(clip.length, 0.001)
			var angle := 0.0
			var axis := Vector3.UP
			if gait:
				var cycle := sin(phase * TAU)
				if move == &"Run":
					# The imported model faces +Z locally (its scene instance is
					# rotated 180 degrees), so a positive local X pitch leans forward.
					match bone:
						"Hips": angle = 0.05 - cycle * 0.025
						"Spine": angle = 0.28 - cycle * 0.035
						"Chest": angle = 0.3 - cycle * 0.05
						"Neck": angle = -0.4 + cycle * 0.025
						"Head": angle = -0.38 - cycle * 0.02
						"UpperArm.R": angle = cycle * 0.72
						"UpperArm.L": angle = -cycle * 0.52
						"Forearm.R": angle = 0.38 + absf(cycle) * 0.14
						"Forearm.L": angle = 0.28 + absf(cycle) * 0.12
						"TailBase": angle = -cycle * 0.18
					axis = _local_axis_for_parent(bone, Vector3.RIGHT) if bone in ["Hips", "Spine", "Chest", "Neck", "Head", "UpperArm.R", "UpperArm.L", "Forearm.R", "Forearm.L"] else Vector3.UP
				else:
					match bone:
						"UpperArm.R": angle = cycle * 0.46
						"UpperArm.L": angle = -cycle * 0.36
						"Forearm.R": angle = 0.22 + absf(cycle) * 0.08
						"Forearm.L": angle = 0.18 + absf(cycle) * 0.06
					axis = _local_axis_for_parent(bone, Vector3.RIGHT) if bone in ["UpperArm.R", "UpperArm.L", "Forearm.R", "Forearm.L"] else Vector3.UP
			else:
				# Anticipation, contact, then recoil. Each attack gets its own
				# silhouette and the forearm folds during the wind-up.
				var windup := _motion_pulse(phase, 0.02, 0.38)
				var strike := _motion_pulse(phase, 0.34, 0.78)
				var recover := _motion_pulse(phase, 0.72, 1.0)
				match move:
					&"SwordAttack":
						match bone:
							"Hips": angle = -windup * 0.24 + strike * 0.28
							"Spine": angle = -windup * 0.18 + strike * 0.3
							"Chest": angle = -windup * 0.28 + strike * 0.42 - recover * 0.08
							"UpperArm.R": angle = windup * 0.95 - strike * 1.1
							"Forearm.R": angle = windup * 0.82 - strike * 0.4
							"UpperArm.L": angle = -windup * 0.18 + strike * 0.16
							"Forearm.L": angle = windup * 0.16
							"Head": angle = -windup * 0.08 - strike * 0.1
						axis = _local_axis_for_parent(bone, Vector3.UP if bone == "Hips" else Vector3.RIGHT)
					&"SwordSlash":
						match bone:
							"Hips": angle = windup * 0.16 - strike * 0.32
							"Spine": angle = -windup * 0.24 + strike * 0.34
							"Chest": angle = -windup * 0.32 + strike * 0.44
							"UpperArm.R": angle = windup * 0.9 - strike * 0.95
							"Forearm.R": angle = windup * 0.9 - strike * 0.42
							"UpperArm.L": angle = -windup * 0.22 + strike * 0.18
							"Forearm.L": angle = -strike * 0.18
							"Head": angle = -windup * 0.08 - strike * 0.12
						axis = _local_axis_for_parent(bone, Vector3.UP if bone == "Hips" else Vector3.RIGHT)
					&"FrostCast":
						match bone:
							"Hips": angle = -windup * 0.1 + strike * 0.12
							"Spine": angle = windup * 0.23 - strike * 0.12
							"Chest": angle = -windup * 0.3 + strike * 0.24
							"Forearm.L": angle = windup * 0.78 + strike * 0.24
							"Forearm.R": angle = -windup * 0.22
						axis = _local_axis_for_parent(bone, Vector3.RIGHT)
					&"GuardStrike":
						match bone:
							"Hips": angle = windup * 0.2 - strike * 0.24
							"Spine": angle = -windup * 0.17 + strike * 0.22
							"Chest": angle = windup * 0.27 - strike * 0.32
							"Forearm.R": angle = windup * 0.68 + strike * 0.36
							"Forearm.L": angle = windup * 0.24
						axis = _local_axis_for_parent(bone, Vector3.UP if bone == "Hips" else Vector3.RIGHT)
			if absf(angle) < 0.0001:
				continue
			var original := clip.rotation_track_interpolate(track, time)
			var offset := Quaternion(axis, angle)
			var adjusted := offset * original
			clip.track_set_key_value(track, key, adjusted.normalized())


func _motion_pulse(phase: float, start: float, finish: float) -> float:
	if phase < start or phase > finish:
		return 0.0
	var t := (phase - start) / maxf(finish - start, 0.001)
	return sin(t * PI)


func _freeze_walk_body(clip: Animation) -> void:
	var upper_body := ["Hips", "Spine", "Chest", "Neck", "Head", "TailBase", "TailMid", "TailTip"]
	for track in clip.get_track_count():
		var bone := String(clip.track_get_path(track).get_concatenated_subnames())
		if bone not in upper_body or clip.track_get_key_count(track) == 0:
			continue
		var first_value: Variant = clip.track_get_key_value(track, 0)
		for key in clip.track_get_key_count(track):
			clip.track_set_key_value(track, key, first_value)


func _prepare_gait_arms(run_clip: Animation, idle_clip: Animation) -> void:
	var arm_bones := ["UpperArm.L", "Forearm.L", "Hand.L", "UpperArm.R", "Forearm.R", "Hand.R"]
	for track in run_clip.get_track_count():
		if run_clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(run_clip.track_get_path(track).get_concatenated_subnames())
		if bone not in arm_bones:
			continue
		var neutral_track := _rotation_track_for_bone(idle_clip, bone)
		if neutral_track < 0 or idle_clip.track_get_key_count(neutral_track) == 0:
			continue
		var neutral := idle_clip.rotation_track_interpolate(neutral_track, 0.0)
		for key in run_clip.track_get_key_count(track):
			run_clip.track_set_key_value(track, key, neutral)


func _rotation_track_for_bone(clip: Animation, bone: String) -> int:
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and String(clip.track_get_path(track).get_concatenated_subnames()) == bone:
			return track
	return -1


func _local_axis_for_parent(bone: String, parent_axis: Vector3) -> Vector3:
	var index := skeleton.find_bone(bone)
	if index < 0:
		return parent_axis.normalized()
	return (_global_rest_basis(index).inverse() * parent_axis).normalized()


func _global_rest_basis(bone_index: int) -> Basis:
	var parent := skeleton.get_bone_parent(bone_index)
	var basis := skeleton.get_bone_rest(bone_index).basis
	return _global_rest_basis(parent) * basis if parent >= 0 else basis

func _install_ceremony() -> void:
	if not ResourceLoader.exists(CEREMONY_PATH):
		return
	var original := load(CEREMONY_PATH) as AnimationLibrary
	_ceremony = AnimationLibrary.new()
	var path := animation.get_node(animation.root_node).get_path_to(skeleton)
	for name in original.get_animation_list():
		var clip := original.get_animation(name).duplicate() as Animation
		for index in clip.get_track_count():
			var bone := clip.track_get_path(index).get_concatenated_subnames()
			clip.track_set_path(index, NodePath("%s:%s" % [path, bone]))
		_ceremony.add_animation(name, clip)
	animation.add_animation_library(&"ceremony", _ceremony)

func ceremony_clip(clip: StringName) -> float:
	if _ceremony == null or not _ceremony.has_animation(clip):
		return 0.0
	play_action(clip)
	return _action_time

func _animation_name(state_name: StringName) -> StringName:
	if _staff_library != null and _staff_library.has_animation(state_name):
		return StringName("staff/" + state_name)
	if _ceremony != null and _ceremony.has_animation(state_name):
		return StringName("ceremony/" + state_name)
	return StringName("battle/" + state_name) if BATTLE.has_animation(state_name) or state_name == &"Guard" else state_name

func _clip_node(clip_name: StringName, adjustable: bool) -> AnimationNode:
	var clip := AnimationNodeAnimation.new()
	clip.animation = _animation_name(clip_name)
	if not adjustable:
		return clip
	var blend := AnimationNodeBlendTree.new()
	blend.add_node(&"Clip", clip)
	blend.add_node(&"Speed", AnimationNodeTimeScale.new())
	blend.connect_node(&"Speed", 0, &"Clip")
	blend.connect_node(&"output", 0, &"Speed")
	return blend

func update_locomotion(delta: float, speed: float, grounded: bool, sprinting: bool, guard := false) -> void:
	if is_instance_valid(staff) and staff.visible:
		_pose_staff(delta, speed)
	if guard:
		_travel(&"Guard")
		return
	if _requested == &"Guard":
		_action_time = 0.0
	_action_time = maxf(_action_time - delta, 0.0)
	if _action_time > 0.0:
		return
	var armed := is_instance_valid(staff) and staff.visible
	if not grounded:
		_travel(&"Jump")
	elif speed < 0.4:
		_travel(&"StaffIdle" if armed else &"Idle")
	else:
		var gait := (&"StaffRun" if armed else &"Run") if sprinting else (&"StaffWalk" if armed else &"Walk")
		var clip_speed := RUN_CLIP_SPEED if sprinting else WALK_CLIP_SPEED
		animation_tree.set("parameters/%s/Speed/scale" % gait, clampf(speed / clip_speed, 0.25, 2.0))
		_travel(gait)

func contact_time(clip_name: StringName) -> float:
	return animation.get_animation(_animation_name(clip_name)).get_marker_time(&"contact")

func play_action(clip_name: StringName, time_scale := 1.0) -> void:
	_action_time = animation.get_animation(_animation_name(clip_name)).length / time_scale
	if clip_name == &"GuardStrike":
		animation_tree.set("parameters/GuardStrike/Speed/scale", time_scale)
	if clip_name == _requested:
		playback.start(clip_name)
	else:
		_travel(clip_name)

func reset_to_idle() -> void:
	_action_time = 0.0
	_requested = &"Idle"
	playback.start(_requested)
	animation_tree.advance(0.0)
	cancel_effects()

func _travel(clip_name: StringName) -> void:
	if _requested != clip_name:
		_requested = clip_name
		playback.travel(clip_name)

func _attachment(node_name: String, bone: String) -> BoneAttachment3D:
	var point := BoneAttachment3D.new()
	point.name = node_name
	point.bone_name = bone
	skeleton.add_child(point)
	return point

func _mount_gear() -> void:
	var right := _attachment("SwordHand", "Hand.R")
	weapon = Node3D.new()
	weapon.name = "Sword"
	right.add_child(weapon)
	weapon.position = Vector3(-0.015, 0.071, -0.005)
	weapon.quaternion = Quaternion(Vector3.UP, Vector3(-0.52, 0.79, 0.33).normalized())
	var sword_mesh := SWORD.instantiate() as Node3D
	# The Blender export points along -Z. The grip and ribbon use +Y.
	sword_mesh.rotation.x = PI * 0.5
	weapon.add_child(sword_mesh)
	weapon.visible = carries_sword
	_blade_base = Marker3D.new()
	_blade_base.position = Vector3(0, 0.13, 0)
	weapon.add_child(_blade_base)
	_blade_tip = Marker3D.new()
	_blade_tip.position = Vector3(0, 0.875, 0)
	weapon.add_child(_blade_tip)
	_ribbon = BladeRibbon.new()
	_ribbon.name = "BladeRibbon"
	add_child(_ribbon)

	var left := _attachment("CastingHand", "Hand.L")
	palm = Marker3D.new()
	palm.name = "Palm"
	left.add_child(palm)
	palm.position = Vector3(0.0, 0.085, -0.032)
	if uses_staff:
		staff = STAFF.instantiate() as Node3D
		staff.name = "FrostwoodStaff"
		left.add_child(staff)
		staff.position = palm.position
		staff.hide()
		staff_tip = Marker3D.new()
		staff_tip.name = "CrystalTip"
		staff_tip.position = Vector3(0.021, 0.96, 0.015)
		staff.add_child(staff_tip)
		_pose_staff(1.0, 0.0)

func set_equipment(sword: bool, casting: bool) -> void:
	weapon.visible = sword and not casting
	if is_instance_valid(staff):
		staff.visible = casting

func staff_action_active() -> bool:
	return _action_time > 0.0 and _requested in [&"StaffCast", &"StaffWave"]

func _pose_staff(delta: float, speed: float) -> void:
	var tilt := 0.16 + 0.11 * clampf(speed / 7.0, 0.0, 1.0)
	if staff_action_active():
		tilt += _staff_charge * (1.18 if _requested == &"StaffWave" else 0.78)
	_staff_tilt = lerpf(_staff_tilt, tilt, minf(1.0, delta * 16.0))
	var pole := global_basis * Vector3(-0.11, cos(_staff_tilt), -sin(_staff_tilt))
	staff.global_basis = Basis(Quaternion(Vector3.UP, pole.normalized())).scaled(Vector3.ONE * 0.87)

func cast_origin() -> Vector3:
	return staff_tip.global_position if is_instance_valid(staff_tip) and staff.visible else palm.global_position

func set_sword_visible(equipped: bool) -> void:
	weapon.visible = equipped

func start_blade_trail() -> void:
	if weapon.visible:
		_ribbon.begin(_blade_base, _blade_tip)

func begin_charge(powered: bool) -> void:
	if _charge == null:
		_charge = Node3D.new()
		_charge.name = "IceCharge"
		palm.add_child(_charge)
		_charge_core = Effects.crystal(Effects.ICE, 1.2)
		_charge.add_child(_charge_core)
		_charge_ring = Effects.halo()
		_charge.add_child(_charge_ring)
		for index in 3:
			var flake := Effects.crystal(Color("#caedff") if index == 0 else Effects.ICE, 1.1)
			_orbiting_ice.append(flake)
			_charge.add_child(flake)
		_charge_particles = Effects.particles(17, 0.38, Effects.ICE, 0.65, 0.13, 0.042)
		_charge.add_child(_charge_particles)
		_charge_light = OmniLight3D.new()
		_charge_light.light_color = Color("#7cceff")
		_charge_light.omni_range = 2.6
		_charge.add_child(_charge_light)
	var anchor: Node3D = staff_tip if is_instance_valid(staff_tip) and staff.visible else palm
	if _charge.get_parent() != anchor:
		_charge.reparent(anchor, false)
		_charge.position = Vector3.ZERO
	_charge_particles.amount = 25 if powered else 17
	_charge.show()
	_charge_particles.restart()
	_charge_particles.emitting = true
	update_charge(0.0, powered)

func update_charge(fraction: float, powered: bool) -> void:
	_staff_charge = fraction
	if is_instance_valid(_charge) and _charge.visible:
		var boost := 1.32 if powered else 1.0
		_charge_core.scale = Vector3.ONE * lerpf(0.12, 0.29, fraction) * boost
		_charge_core.rotation.y = TAU * fraction
		_charge_light.light_energy = lerpf(0.42, 1.9, fraction) * boost
		_charge_light.omni_range = 2.6 * boost
		var radius := lerpf(0.13, 0.24, fraction) * boost
		_charge_ring.scale = Vector3.ONE * radius
		_charge_ring.rotation = Vector3(0.68, fraction * 4.0, 0.36)
		for index in _orbiting_ice.size():
			var angle := TAU * (fraction * 1.12 + float(index) / _orbiting_ice.size())
			var crystal := _orbiting_ice[index]
			crystal.position = Vector3(cos(angle), sin(angle * 2.0) * 0.46, sin(angle)) * radius
			crystal.rotation.z = angle
			crystal.scale = Vector3.ONE * lerpf(0.043, 0.086, fraction) * boost

func end_charge() -> void:
	_staff_charge = 0.0
	if is_instance_valid(_charge):
		_charge_particles.emitting = false
		_charge.hide()

func cancel_effects() -> void:
	end_charge()
	if is_instance_valid(_ribbon):
		_ribbon.clear()
