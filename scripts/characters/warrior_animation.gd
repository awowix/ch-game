extends Node3D

const CLIPS := [&"Idle", &"Walk", &"Run", &"Jump", &"Dodge", &"SwordAttack", &"MagicCast", &"Hit", &"Death"]
const WALK_CLIP_SPEED := 2.1
const RUN_CLIP_SPEED := 4.6

@onready var animation: AnimationPlayer = find_child("AnimationPlayer", true, false) as AnimationPlayer

var animation_tree: AnimationTree
var playback: AnimationNodeStateMachinePlayback
var _requested := &"Idle"
var _action_time := 0.0

func _ready() -> void:
	var states := AnimationNodeStateMachine.new()
	for name_in_clip: StringName in CLIPS:
		var clip := animation.get_animation(name_in_clip)
		var move_loop: bool = name_in_clip in [&"Walk", &"Run"]
		clip.loop_mode = Animation.LOOP_LINEAR if move_loop or name_in_clip == &"Idle" else Animation.LOOP_NONE
		states.add_node(name_in_clip, _clip_node(name_in_clip, move_loop))
	for from in CLIPS:
		for to in CLIPS:
			if from == to:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			transition.xfade_time = 0.075 if to == &"Walk" or to == &"Run" or to == &"Idle" else 0.055
			states.add_transition(from, to, transition)

	animation_tree = AnimationTree.new()
	animation_tree.name = "AnimationTree"
	add_child(animation_tree)
	animation_tree.tree_root = states
	animation_tree.anim_player = animation_tree.get_path_to(animation)
	animation_tree.root_node = animation_tree.get_path_to(animation.get_node(animation.root_node))
	playback = animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	animation_tree.active = true
	reset_to_idle()

func _clip_node(clip_name: StringName, adjustable: bool) -> AnimationNode:
	var clip := AnimationNodeAnimation.new()
	clip.animation = clip_name
	if not adjustable:
		return clip
	var blend := AnimationNodeBlendTree.new()
	blend.add_node(&"Clip", clip)
	blend.add_node(&"Speed", AnimationNodeTimeScale.new())
	blend.connect_node(&"Speed", 0, &"Clip")
	blend.connect_node(&"output", 0, &"Speed")
	return blend

func update_locomotion(delta: float, speed: float, grounded: bool, sprinting: bool) -> void:
	_action_time = maxf(_action_time - delta, 0.0)
	if _action_time > 0.0:
		return
	if not grounded:
		_travel(&"Jump")
	elif speed < 0.4:
		_travel(&"Idle")
	elif sprinting:
		animation_tree.set("parameters/Run/Speed/scale", clampf(speed / RUN_CLIP_SPEED, 0.25, 2.0))
		_travel(&"Run")
	else:
		animation_tree.set("parameters/Walk/Speed/scale", clampf(speed / WALK_CLIP_SPEED, 0.25, 2.0))
		_travel(&"Walk")

func play_action(clip_name: StringName) -> void:
	_action_time = animation.get_animation(clip_name).length
	if clip_name == _requested:
		playback.start(clip_name)
	else:
		_travel(clip_name)

func reset_to_idle() -> void:
	_action_time = 0.0
	_requested = &"Idle"
	playback.start(_requested)
	animation_tree.advance(0.0)

func _travel(clip_name: StringName) -> void:
	if _requested != clip_name:
		_requested = clip_name
		playback.travel(clip_name)
