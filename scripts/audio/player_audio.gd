extends Node

const EFFECTS := {
	&"jump": preload("res://assets/audio/sfx/jump.mp3"),
	&"land": preload("res://assets/audio/sfx/land.mp3"),
	&"dodge": preload("res://assets/audio/sfx/dodge.mp3"),
	&"punch": preload("res://assets/audio/sfx/punch.mp3"),
	&"punch_hit": preload("res://assets/audio/sfx/punch_hit.mp3"),
	&"sword_swing": preload("res://assets/audio/sfx/sword_swing.mp3"),
	&"sword_hit": preload("res://assets/audio/sfx/sword_hit.mp3"),
	&"weapon_switch": preload("res://assets/audio/sfx/weapon_switch.mp3"),
	&"player_hurt": preload("res://assets/audio/sfx/player_hurt.mp3"),
}
const SNOW_STEPS := [
	preload("res://assets/audio/sfx/walk_snow_1.wav"),
	preload("res://assets/audio/sfx/walk_snow_2.wav"),
	preload("res://assets/audio/sfx/walk_snow_3.wav"),
]
const STONE_STEPS := [
	preload("res://assets/audio/sfx/walk_stone_1.wav"),
	preload("res://assets/audio/sfx/walk_stone_2.wav"),
	preload("res://assets/audio/sfx/walk_stone_3.wav"),
]
const GAITS := [&"Walk", &"Run", &"StaffWalk", &"StaffRun"]
const EFFECT_LEVELS := {
	&"jump": -5.0, &"land": -6.0, &"dodge": -3.0, &"punch": -4.0,
	&"punch_hit": -2.0, &"sword_swing": -3.0, &"sword_hit": -3.0,
	&"weapon_switch": 1.0, &"player_hurt": 6.0,
}
const EFFECT_CUE_POINTS := {&"jump": 0.28, &"land": 0.28, &"sword_hit": 0.04, &"player_hurt": 0.60}

var _step: AudioStreamPlayer
var _effects: Dictionary[StringName, AudioStreamPlayer] = {}
var _gait: StringName
var _beat := -1
var _step_distance := 0.0
var _last_sample := -1

func _ready() -> void:
	for effect: StringName in EFFECTS:
		var voice := _new_voice(effect)
		voice.stream = EFFECTS[effect]
		voice.volume_db = EFFECT_LEVELS[effect]
		_effects[effect] = voice
	_step = _new_voice(&"Footstep")

func _new_voice(label: StringName) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.name = label
	voice.bus = &"Effects"
	voice.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(voice)
	return voice

func play_effect(effect: StringName, play_while_paused := false) -> void:
	if get_tree().paused and not play_while_paused:
		return
	var voice := _effects[effect]
	var landing := effect == &"land"
	var takeoff := effect == &"jump"
	var pitch_center := 0.86 if landing else (1.13 if takeoff else 1.0)
	voice.pitch_scale = pitch_center * randf_range(0.96, 1.04)
	voice.play(EFFECT_CUE_POINTS.get(effect, 0.0))

func update_steps(hero: CharacterBody3D, gait: AnimationNodeStateMachinePlayback, speed: float, delta: float) -> void:
	var clip := gait.get_current_node()
	var length := gait.get_current_length()
	if speed <= 0.4 or clip not in GAITS or length <= 0.0:
		stop_steps()
		return
	var running := clip in [&"Run", &"StaffRun"]
	var stride := 1.57 if running else 1.42
	if _gait != clip:
		if _gait.is_empty():
			_step_distance = stride * 0.64
		_gait = clip
		_beat = -1
	var beat := floori(gait.get_current_play_position() / length * 2.0 + 0.12) % 2
	var near_contact := beat != _beat and _step_distance >= stride * 0.87
	_beat = beat
	# Arc length sets the cadence. Nearby animated contacts advance the cue slightly.
	_step_distance += speed * delta
	if _step_distance < stride and not near_contact:
		return
	_step_distance = maxf(0.0, _step_distance - stride)
	var samples := STONE_STEPS if _on_stone(hero) else SNOW_STEPS
	_last_sample = (_last_sample + randi_range(1, samples.size() - 1)) % samples.size()
	_step.stream = samples[_last_sample]
	_step.volume_db = -6.0 if running else -9.0
	_step.pitch_scale = randf_range(0.93, 1.07)
	_step.play()

func _on_stone(hero: CharacterBody3D) -> bool:
	var world := get_tree().current_scene
	if world != null and world.scene_file_path == "res://scenes/locations/mage_village.tscn":
		return true
	var at := hero.global_position
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.24, at - Vector3.UP * 0.65, 1)
	var floor_hit := hero.get_world_3d().direct_space_state.intersect_ray(query)
	var below := floor_hit.get("collider") as Node
	while below != null and below != world:
		if below.is_in_group(&"stone_steps"):
			return true
		below = below.get_parent()
	return false

func stop_steps() -> void:
	if is_instance_valid(_step):
		_step.stop()
	_gait = &""
	_beat = -1
	_step_distance = 0.0

func stop_all() -> void:
	stop_steps()
	for voice in _effects.values():
		voice.stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and is_instance_valid(_step):
		stop_all()
