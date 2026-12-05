extends Node3D

const Effects := preload("res://scripts/combat/frost_effects.gd")
const CAST := preload("res://assets/audio/sfx/magic_cast1.mp3")
const MAGIC_IMPACT := preload("res://assets/audio/sfx/magic_hit.mp3")
const ENEMY_HURT := [
	preload("res://assets/audio/sfx/enemy_hurt_1.wav"),
	preload("res://assets/audio/sfx/enemy_hurt_2.wav"),
	preload("res://assets/audio/sfx/enemy_hurt_3.wav"),
]
const ENEMY_DEATH := preload("res://assets/audio/sfx/enemy_die1.mp3")
const VOICE_COUNT := 8
const MAX_BURSTS := 12
const FLASH_META := &"combat_flash"
const BLOOD := Color("#b33c49")
const DUST := Color("#c9a28b")

var _voices: Array[AudioStreamPlayer3D] = []
var _last_cue: Dictionary[StringName, int] = {}
var _active_bursts := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i in VOICE_COUNT:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "CombatVoice%d" % i
		voice.bus = &"Effects"
		voice.unit_size = 5.0
		voice.max_distance = 24.0
		add_child(voice)
		_voices.append(voice)
	get_tree().scene_changed.connect(_stop_audio)

func cast_staff(point: Vector3, wave := false) -> void:
	_play(&"wave" if wave else &"cast", MAGIC_IMPACT if wave else CAST, point,
		-6.0 if wave else -4.0, 0.82 if wave else 1.0, 0, 2 if wave else 1)

func hit(actor: Node3D, meshes: Array, kind: StringName, point: Vector3, killed := false, training := false) -> void:
	var hero := actor.is_in_group(&"hero")
	var ice := kind in [&"snow", &"wave"]
	var tone := Effects.ICE if ice else (DUST if training else BLOOD)
	_burst(point, tone, 11 if ice else 8, 0.28, 1.9, 0.045, ice)
	_flash(actor, meshes, Color("#85dfff") if ice else Color("#ff9a83"))
	if ice:
		_play(&"magic_hit", MAGIC_IMPACT, point, -8.0, 1.06, 90, 2)
	if hero or training:
		return
	if killed:
		_burst(point, Color("#efc58c"), 10, 0.38, 1.28, 0.037, true)
		_play(&"enemy_death", ENEMY_DEATH, point, -6.0, 1.0, 0, 3, 0.14)
	else:
		_play(&"enemy_hurt", ENEMY_HURT.pick_random(), point, -13.0 if ice else -9.0, 1.0, 220, 0)

func contact(actor: Node3D, attacker: Node3D, height := 0.9, radius := 0.34) -> Vector3:
	var point := actor.global_position + Vector3.UP * height
	if is_instance_valid(attacker):
		var toward := (attacker.global_position - actor.global_position) * Vector3(1, 0, 1)
		point += toward.normalized() * radius
	return point

func _play(cue: StringName, stream: AudioStream, at: Vector3, volume: float, pitch: float, cooldown_ms: int, priority: int, offset := 0.0) -> void:
	if get_tree().paused:
		return
	var now := Time.get_ticks_msec()
	if now - _last_cue.get(cue, -1000) < cooldown_ms:
		return
	var chosen: AudioStreamPlayer3D
	var lowest_priority := priority
	for voice in _voices:
		if not voice.playing:
			chosen = voice
			break
		var previous: int = voice.get_meta(&"priority", -1)
		if previous < lowest_priority:
			chosen = voice
			lowest_priority = previous
	if chosen == null:
		return
	chosen.stop()
	chosen.set_meta(&"priority", priority)
	chosen.position = at
	chosen.stream = stream
	chosen.volume_db = volume
	chosen.pitch_scale = pitch * randf_range(0.96, 1.04)
	_last_cue[cue] = now
	chosen.play(offset)

func _stop_audio() -> void:
	for voice in _voices:
		voice.stop()
	_last_cue.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_stop_audio()

func _burst(at: Vector3, tint: Color, amount: int, life: float, speed: float, size: float, glow: bool) -> void:
	var scene := get_tree().current_scene
	if _active_bursts >= MAX_BURSTS or scene == null:
		return
	var particles := Effects.particles(amount, life, tint, speed, 0.018, size, glow)
	particles.name = "ContactParticles"
	particles.one_shot = true
	particles.process_mode = Node.PROCESS_MODE_ALWAYS
	particles.explosiveness = 1.0
	particles.position = at if scene is not Node3D else scene.to_local(at)
	scene.add_child(particles, true)
	_active_bursts += 1
	particles.tree_exited.connect(_release_burst, CONNECT_ONE_SHOT)
	particles.finished.connect(particles.queue_free, CONNECT_ONE_SHOT)
	var cleanup := particles.create_tween()
	cleanup.tween_interval(life + 0.25)
	cleanup.tween_callback(particles.queue_free)
	particles.emitting = true

func _release_burst() -> void:
	_active_bursts -= 1

func _flash(actor: Node3D, meshes: Array, tint: Color) -> void:
	if meshes.is_empty():
		return
	var flash := StandardMaterial3D.new()
	flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash.albedo_color = Color(tint, 0.24)
	for mesh: MeshInstance3D in meshes:
		var original := mesh.material_overlay
		if mesh.has_meta(FLASH_META):
			var last: Array = mesh.get_meta(FLASH_META)
			if original == last[0]:
				original = last[1]
		mesh.set_meta(FLASH_META, [flash, original])
		mesh.material_overlay = flash
	var tween := actor.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(flash, "albedo_color:a", 0.0, 0.14)
	tween.tween_callback(_restore_flash.bind(meshes, flash))

func _restore_flash(meshes: Array, flash: Material) -> void:
	for mesh: MeshInstance3D in meshes:
		if not is_instance_valid(mesh) or not mesh.has_meta(FLASH_META):
			continue
		var restore: Array = mesh.get_meta(FLASH_META)
		if restore[0] == flash:
			if mesh.material_overlay == flash:
				mesh.material_overlay = restore[1]
			mesh.remove_meta(FLASH_META)
