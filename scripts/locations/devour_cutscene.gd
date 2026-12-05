extends Node3D

## The Nutcracker's victory scene, played when his blow takes the hero's last hit point: he walks
## up to the fallen hero, lifts him in his left hand, stares into him with burning red eyes and
## swallows him. Everything is laid over the live boss and hero; `restore()` gives the hero back
## his body before the duel starts again.

signal finished

const DevourPose := preload("res://scripts/characters/devour_pose.gd")
const Nutcracker := preload("res://scripts/characters/nutcracker.gd")
const Effects := preload("res://scripts/combat/frost_effects.gd")
## Eye and mouth surface points in the Head bone's own space, measured on each rig's idle pose.
const FALSE_KING_FACE := {"eye": Vector3(0.08, 0.297, 0.02), "mouth": Vector3(0, 0.181, 0.103), "size": 0.021}
const BERSERK_FACE := {"eye": Vector3(0.045, 0.203, 0.009), "mouth": Vector3(0, 0.142, 0.066), "size": 0.014}
## Which way the face points in the Head bone's space.
const FACE_FORWARD := Vector3(0, 0.42, 0.91)
const EYE_RED := Color("#ff2a14")
const VIGNETTE := "shader_type canvas_item;
uniform float strength = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, 0.74);
	float edge = smoothstep(0.16, 0.64, length(p));
	COLOR = vec4(mix(vec3(0.46, 0.0, 0.03), vec3(0.03, 0.0, 0.0), edge * 0.7), edge * strength);
}"

var boss: CharacterBody3D
var hero: CharacterBody3D

var _camera: Camera3D
var _fade: ColorRect
var _flash: ColorRect
var _vignette: ShaderMaterial
var _top_bar: ColorRect
var _bottom_bar: ColorRect
var _caption: Label
var _pose: DevourPose
var _skeleton: Skeleton3D
var _head := -1
var _hand := -1
var _fore := -1
var _berserk := false
var _face: Dictionary
var _eye_material: StandardMaterial3D
var _halo_material: StandardMaterial3D
var _eye_light: OmniLight3D
var _forward := Vector3.FORWARD
var _left := Vector3.LEFT
var _eye_point := Vector3.ZERO
var _mouth_point := Vector3.ZERO
var _palm := Vector3.ZERO
var _hero_visual: Node3D
var _hero_skeleton: Skeleton3D
var _hero_head := -1
var _hero_rest: Transform3D
var _held := false
var _grip := Vector3.ZERO
var _sounds := {}
var _track := Callable()
var _time := 0.0
var _over := false
var _skipping := false
var _watch_hero := false
var _closed := false
## Tweened from the timeline.
var shot := 0.0
var glow := 0.0
var hero_scale := 1.0
var lift := 0.0
var shake := 0.0

## Whether the boss is in a state the scene can take over.
static func can_play(nutcracker: Node) -> bool:
	return nutcracker.state != Nutcracker.State.DEAD and nutcracker.state != Nutcracker.State.TRANSFORM and nutcracker.skeleton != null

func _ready() -> void:
	_hero_visual = hero.visual
	_hero_rest = _hero_visual.transform
	_hero_skeleton = hero.warrior.skeleton
	_hero_head = _hero_skeleton.find_bone("Head")
	_skeleton = boss.skeleton
	_head = _skeleton.find_bone("Head")
	_hand = _skeleton.find_bone("Hand.L")
	_fore = _skeleton.find_bone("Forearm.L")
	_berserk = boss.transformations > 0
	_face = BERSERK_FACE if _berserk else FALSE_KING_FACE
	var offset := hero.global_position - boss.global_position
	offset.y = 0.0
	_forward = offset.normalized() if offset.length() > 0.05 else Vector3(-boss.visual.global_basis.z.x, 0, -boss.visual.global_basis.z.z).normalized()
	_left = Vector3.UP.cross(_forward).normalized()
	_take_over_boss()
	_build_screen()
	_build_eyes()
	for kind in [&"step", &"beat", &"growl", &"crunch", &"chew", &"laugh"]:
		_sounds[kind] = _synthesize(kind)
	_camera = Camera3D.new()
	_camera.near = 0.04
	add_child(_camera)
	_camera.global_transform = hero.camera.global_transform
	_camera.fov = hero.camera.fov
	_camera.make_current()
	_skeleton.skeleton_updated.connect(_on_skeleton_updated)
	_run()

func _take_over_boss() -> void:
	boss.engaged = false
	boss.velocity = Vector3.ZERO
	boss.warning.hide()
	boss.telegraph.hide()
	boss._blade.clear()
	boss.set_hovered(false)
	_pose = DevourPose.new()
	_pose.forward = _forward
	_skeleton.add_child(_pose)

## Plays the scene shot by shot; every wait checks whether the player skipped it.
func _run() -> void:
	await _wait(0.55)
	if not _over:
		await _approach()
	if not _over:
		await _lift()
	if not _over:
		await _stare()
	if not _over:
		await _devour()
	if not _over:
		await _finale()
	if not _skipping:
		_close()

func _approach() -> void:
	var growth: float = boss._growth
	var final_growth := maxf(growth, 2.5 if _berserk else 2.2)
	var feet := hero.global_position
	var start := boss.global_position
	var flat := Vector2(feet.x - start.x, feet.z - start.z).length()
	if flat > 6.0:
		start = feet - _forward * 6.0
		start.y = boss.global_position.y
		boss.global_position = start
	var stop := feet - _forward * minf(0.62 * final_growth + 0.25, flat)
	stop.y = start.y
	var turn := create_tween()
	turn.tween_property(boss.visual, "rotation:y", boss.visual.rotation.y + angle_difference(boss.visual.rotation.y, atan2(-_forward.x, -_forward.z)), 0.3)
	var walk_time := clampf(start.distance_to(stop) / 1.6, 1.5, 2.6)
	boss._play(&"Walk")
	_track = func(t: float) -> Array:
		var eye := feet + _forward * (1.75 - t * 0.35) + _left * 0.95 + Vector3.UP * (0.32 + t * 0.12)
		return [eye, boss.global_position + Vector3.UP * boss._growth * 1.45]
	_cut(walk_time + 1.3)
	_letterbox(true)
	var walk := create_tween()
	walk.tween_property(boss, "global_position", stop, walk_time)
	if final_growth > growth:
		create_tween().tween_method(boss._set_growth, growth, final_growth, walk_time).set_trans(Tween.TRANS_SINE)
		_play_sound(&"growl", -4.0)
	var steps := int(walk_time / 0.55)
	for i in steps:
		await _wait(0.55)
		if _over:
			return
		_play_sound(&"step", -2.0)
		shake = maxf(shake, 0.035)
	await _wait(walk_time - steps * 0.55)
	boss._play(&"Idle")
	# He bends over the hero and reaches for him.
	_pose.reach = feet + Vector3.UP * 0.25
	_pose.look = feet
	var reach := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	reach.tween_property(_pose, "bend", 0.5, 1.0)
	reach.tween_property(_pose, "reach_weight", 1.0, 1.0)
	reach.tween_property(_pose, "look_weight", 0.7, 0.8)
	await _wait(1.05)
	if _over:
		return
	await _to_black(0.25)

func _lift() -> void:
	_hold_hero()
	var g: float = boss._growth
	var base := boss.global_position
	var low := base + _forward * 0.62 * g + _left * 0.22 * g + Vector3.UP * 0.95 * g
	lift = 0.0
	_pose.bend = 0.12
	_pose.look_weight = 0.0
	_pose.reach = low
	_watch_hero = true
	create_tween().tween_property(_pose, "look_weight", 0.55, 1.6).set_delay(0.4)
	var side := (_left * 0.82 + _forward * 0.58).normalized()
	_track = func(t: float) -> Array:
		var at := base + _forward * 0.35 * g
		return [at + side * (2.2 - t * 0.3) * g + Vector3.UP * (0.6 + t * 0.3) * g, at + Vector3.UP * (0.95 + t * 0.4) * g]
	_cut(2.5)
	var rise := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rise.tween_interval(0.25)
	rise.tween_property(self, "lift", 1.0, 1.7)
	_play_sound(&"growl", -6.0)
	await _from_black(0.3)
	await _wait(2.0)

func _stare() -> void:
	var g: float = boss._growth
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(_pose, "look_weight", 0.95, 0.45)
	create_tween().tween_property(self, "glow", 1.0, 0.9).set_delay(0.3)
	create_tween().tween_method(func(v: float) -> void: _vignette.set_shader_parameter(&"strength", v), 0.0, 0.85, 1.6)
	_track = func(t: float) -> Array:
		var head := _hero_head_point()
		var away := _forward * (1.15 - t * 0.5) + _left * (0.55 - t * 0.15) + Vector3.UP * 0.03 * g
		return [head + away, head.lerp(_eye_point, 0.72)]
	_camera.fov = 50.0
	create_tween().tween_property(_camera, "fov", 30.0, 3.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_cut(3.2)
	for beat in 3:
		await _wait(0.2 if beat == 0 else 0.85)
		if _over:
			return
		_play_sound(&"beat", -1.0)
		if beat == 1:
			_say(tr("NUTCRACKER_DEVOUR_LINE"))
			_play_sound(&"growl", -3.0)
	await _wait(0.9)

func _devour() -> void:
	var g: float = boss._growth
	_say("")
	_watch_hero = false
	var start_eye := _eye_point
	var profile := (_left * 0.9 + _forward * 0.45).normalized()
	_camera.fov = 42.0
	_track = func(t: float) -> Array:
		var at := start_eye + Vector3.DOWN * 0.15 * g
		return [at + profile * (1.85 - t * 0.25) * g + Vector3.DOWN * 0.12 * g, _eye_point.lerp(_mouth_point, 0.6)]
	_cut(2.2)
	# The head tips back to open the jaws, then the hand stuffs the hero in.
	_pose.look = start_eye + _forward * 2.0 * g + Vector3.UP * 0.9 * g
	_pose.look_weight = 0.75
	var feed := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	feed.tween_interval(0.2)
	feed.tween_property(self, "lift", 2.0, 0.55)
	feed.parallel().tween_property(self, "hero_scale", hero_scale * 0.45, 0.55)
	await _wait(0.78)
	if _over:
		return
	# Crunch.
	_hero_visual.visible = false
	_held = false
	_play_sound(&"crunch", 2.0)
	Effects.burst(get_parent(), _mouth_point, 1.1, Color("#e8c48a"))
	Effects.burst(get_parent(), _mouth_point, 0.8, Color("#ff3b24"))
	shake = 0.16
	_flash.color.a = 0.55
	create_tween().tween_property(_flash, "color:a", 0.0, 0.35)
	_pose.look = start_eye + _forward * 2.0 * g + Vector3.DOWN * 0.35 * g
	var snap := create_tween().set_parallel()
	snap.tween_property(_pose, "bend", 0.26, 0.08)
	snap.tween_property(_pose, "reach_weight", 0.0, 0.7).set_delay(0.1)
	for chew in 2:
		await _wait(0.34)
		if _over:
			return
		_play_sound(&"chew", -2.0)
		shake = maxf(shake, 0.05)
		var nod := create_tween()
		nod.tween_property(_pose, "bend", 0.16, 0.08)
		nod.tween_property(_pose, "bend", 0.24, 0.14)
	await _wait(0.35)

func _finale() -> void:
	var g: float = boss._growth
	var base := boss.global_position
	_pose.look = base + _forward * 6.0 * g + Vector3.UP * 1.2 * g
	var settle := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	settle.tween_property(_pose, "bend", 0.0, 1.0)
	settle.tween_property(_pose, "look_weight", 0.0, 1.2)
	_camera.fov = 46.0
	_track = func(t: float) -> Array:
		var at := base + _forward * (2.6 - t * 0.5) * g + _left * 0.45 * g + Vector3.UP * 0.22 * g
		return [at, _eye_point + Vector3.DOWN * 0.15 * g]
	_cut(3.0)
	_play_sound(&"laugh", 0.0)
	await _wait(1.5)
	if _over:
		return
	await _to_black(1.0)
	await _wait(0.3)

## Ends the scene early: straight to black and the result window.
func skip() -> void:
	if _over:
		return
	_over = true
	_skipping = true
	await _to_black(0.25)
	_close()

func _close() -> void:
	if _closed:
		return
	_closed = true
	_over = true
	_say("")
	# Let the eyes keep burning dimly behind the result window while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	create_tween().tween_property(_fade, "color:a", 0.78, 0.6)
	finished.emit()

## Gives the hero back his body and the player's camera; the boss is freed by the caller.
func restore() -> void:
	_held = false
	if is_instance_valid(_hero_visual):
		_hero_visual.transform = _hero_rest
		_hero_visual.visible = true
	hero.warrior.animation_tree.active = true
	hero.camera.make_current()

func _unhandled_input(event: InputEvent) -> void:
	if _over or _time < 1.0:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		skip()

func _process(delta: float) -> void:
	_time += delta
	if _track.is_valid() and not _closed:
		var frame: Array = _track.call(shot)
		_camera.global_position = _clear_view(frame[1], frame[0])
		if not _camera.global_position.is_equal_approx(frame[1]):
			_camera.look_at(frame[1])
	shake = move_toward(shake, 0.0, delta * 0.25)
	_camera.h_offset = sin(_time * 71.0) * shake
	_camera.v_offset = cos(_time * 97.0) * shake
	var beat := 1.0 + 0.3 * pow(maxf(sin(_time * 7.4), 0.0), 6.0)
	_eye_material.emission_energy_multiplier = glow * 9.0 * beat
	_eye_material.albedo_color = Color(0.25, 0.02, 0.01).lerp(EYE_RED, glow)
	_halo_material.albedo_color.a = glow * 0.75 * beat
	_eye_light.light_energy = glow * 4.0 * beat
	_eye_light.omni_range = 1.5 * boss._growth + 1.2
	if _pose != null and lift > 0.0:
		_pose.reach = _reach_point()
	if _watch_hero:
		_pose.look = _hero_head_point()

## The hand path: up from the waist to in front of the face (lift 0..1), then into the mouth (1..2).
func _reach_point() -> Vector3:
	var g: float = boss._growth
	var base := boss.global_position
	var low := base + _forward * 0.62 * g + _left * 0.22 * g + Vector3.UP * 0.95 * g
	var face := _eye_point + _forward * 0.58 * g + _left * 0.06 * g + Vector3.DOWN * (0.32 * hero_scale + 0.06 * g)
	if lift <= 1.0:
		return low.lerp(face, lift)
	return face.lerp(_mouth_point + _forward * 0.05 * g + Vector3.DOWN * 0.2 * hero_scale, lift - 1.0)

func _on_skeleton_updated() -> void:
	var to_world := _skeleton.global_transform
	var head := to_world * _skeleton.get_bone_global_pose(_head)
	var eye: Vector3 = _face.eye
	_eye_point = head * Vector3(0, eye.y, eye.z)
	_mouth_point = head * (_face.mouth as Vector3)
	var hand := to_world * _skeleton.get_bone_global_pose(_hand).origin
	var fore := to_world * _skeleton.get_bone_global_pose(_fore).origin
	_palm = hand + (hand - fore).normalized() * 0.08 * boss._growth
	if _held:
		var sway := Basis(_forward, sin(_time * 2.1) * 0.08) * Basis(_left, -0.12 + sin(_time * 1.7) * 0.05)
		var facing := sway * Basis.looking_at(-_forward, Vector3.UP)
		facing = facing.scaled(Vector3.ONE * hero_scale)
		_hero_visual.global_transform = Transform3D(facing, _palm - facing * _grip)

## Freezes the hero in a limp, struck pose and puts him in the boss's hand.
func _hold_hero() -> void:
	var warrior: Node = hero.warrior
	warrior.playback.start(&"Hit")
	warrior.animation_tree.advance(0.0)
	warrior.animation_tree.advance(0.16)
	warrior.animation_tree.active = false
	_hero_visual.transform = _hero_rest
	var chest := _hero_skeleton.find_bone("Chest")
	_grip = _hero_visual.global_transform.affine_inverse() * (_hero_skeleton.global_transform * _hero_skeleton.get_bone_global_pose(chest).origin)
	hero_scale = 0.85 if _berserk else 0.7
	_held = true

func _hero_head_point() -> Vector3:
	return _hero_skeleton.global_transform * _hero_skeleton.get_bone_global_pose(_hero_head).origin

## Keeps the camera on this side of walls and pillars.
func _clear_view(subject: Vector3, wanted: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(subject, wanted, 1, [boss.get_rid(), hero.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return wanted
	return hit.position + (subject - wanted).normalized() * 0.25

func _cut(duration: float) -> void:
	shot = 0.0
	create_tween().tween_property(self, "shot", 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _wait(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds, false).timeout

func _to_black(duration: float) -> void:
	var fade := create_tween()
	fade.tween_property(_fade, "color:a", 1.0, duration)
	await fade.finished

func _from_black(duration: float) -> void:
	var fade := create_tween()
	fade.tween_property(_fade, "color:a", 0.0, duration)
	await fade.finished

func _letterbox(closed: bool) -> void:
	var bars := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	bars.tween_property(_top_bar, "anchor_bottom", 0.11 if closed else 0.0, 0.5)
	bars.tween_property(_bottom_bar, "anchor_top", 0.89 if closed else 1.0, 0.5)

func _say(line: String) -> void:
	_caption.text = line
	_caption.modulate.a = 0.0
	if line != "":
		create_tween().tween_property(_caption, "modulate:a", 1.0, 0.35)

func _build_screen() -> void:
	var screen := CanvasLayer.new()
	screen.layer = 0
	add_child(screen)
	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette = ShaderMaterial.new()
	_vignette.shader = Shader.new()
	_vignette.shader.code = VIGNETTE
	vignette.material = _vignette
	screen.add_child(vignette)
	_flash = _rect(screen, Color(1.0, 0.86, 0.8, 0.0))
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top_bar = _rect(screen, Color.BLACK)
	_top_bar.anchor_right = 1.0
	_bottom_bar = _rect(screen, Color.BLACK)
	_bottom_bar.anchor_top = 1.0
	_bottom_bar.anchor_right = 1.0
	_bottom_bar.anchor_bottom = 1.0
	_caption = Label.new()
	_caption.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caption.add_theme_font_size_override(&"font_size", 30)
	_caption.add_theme_color_override(&"font_color", Color("#ffd9cf"))
	_caption.add_theme_color_override(&"font_outline_color", Color("#2a0505"))
	_caption.add_theme_constant_override(&"outline_size", 8)
	_bottom_bar.add_child(_caption)
	_fade = _rect(screen, Color(0, 0, 0, 0))
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)

func _rect(host: Node, tone: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = tone
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(rect)
	return rect

## Burning eyes on the Head bone, with a halo and a red light that falls on the hero's face.
func _build_eyes() -> void:
	var socket := BoneAttachment3D.new()
	socket.name = "DevourEyes"
	socket.bone_name = "Head"
	_skeleton.add_child(socket)
	_eye_material = StandardMaterial3D.new()
	_eye_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_material.emission_enabled = true
	_eye_material.emission = EYE_RED
	_halo_material = StandardMaterial3D.new()
	_halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_material.billboard_keep_scale = true
	_halo_material.no_depth_test = true
	_halo_material.albedo_color = Color(EYE_RED, 0.0)
	var fall := GradientTexture2D.new()
	fall.fill = GradientTexture2D.FILL_RADIAL
	fall.fill_from = Vector2(0.5, 0.5)
	fall.fill_to = Vector2(0.5, 0.0)
	fall.gradient = Gradient.new()
	fall.gradient.set_color(0, Color.WHITE)
	fall.gradient.set_color(1, Color(1, 1, 1, 0))
	_halo_material.albedo_texture = fall
	var size: float = _face.size
	var eye: Vector3 = _face.eye
	for side in [-1.0, 1.0]:
		var at := Vector3(eye.x * side, eye.y, eye.z) - FACE_FORWARD * size * 0.3
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = size
		sphere.height = size * 2.0
		ball.mesh = sphere
		ball.material_override = _eye_material
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.position = at
		socket.add_child(ball)
		var halo := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size * 7.0
		halo.mesh = quad
		halo.material_override = _halo_material
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = at + FACE_FORWARD * size * 1.5
		socket.add_child(halo)
	_eye_light = OmniLight3D.new()
	_eye_light.light_color = EYE_RED
	_eye_light.light_energy = 0.0
	_eye_light.omni_range = 1.5 * boss._growth + 1.2
	_eye_light.shadow_enabled = false
	_eye_light.position = Vector3(0, eye.y, eye.z) + FACE_FORWARD * 0.3
	socket.add_child(_eye_light)

func _play_sound(kind: StringName, volume_db: float) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = _sounds[kind]
	voice.volume_db = volume_db
	add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()

## Small procedural sounds: heavy steps, a heartbeat, a growl, the crunch and chewing, a laugh.
func _synthesize(kind: StringName) -> AudioStreamWAV:
	const RATE := 22050
	var length: float = {&"step": 0.45, &"beat": 0.6, &"growl": 1.7, &"crunch": 0.8, &"chew": 0.3, &"laugh": 1.5}[kind]
	var count := int(length * RATE)
	var noise := RandomNumberGenerator.new()
	noise.seed = hash(kind)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var value := 0.0
		match kind:
			&"step":
				value = sin(TAU * (46.0 - t * 30.0) * t) * exp(-t * 9.0) + noise.randf_range(-1, 1) * exp(-t * 45.0) * 0.25
			&"beat":
				for at in [0.0, 0.2]:
					var u: float = t - at
					if u >= 0.0:
						value += sin(TAU * 50.0 * u) * exp(-u * 16.0) * (1.0 if at == 0.0 else 0.75)
			&"growl":
				var rough := 0.6 + 0.4 * sin(TAU * 9.0 * t) * sin(TAU * 2.3 * t)
				var tone := sin(TAU * 61.0 * t) + 0.5 * sin(TAU * 122.5 * t + sin(TAU * 3.0 * t)) + 0.25 * sin(TAU * 187.0 * t)
				value = (tone * rough + noise.randf_range(-1, 1) * 0.12) * minf(t * 4.0, 1.0) * clampf((length - t) * 2.5, 0.0, 1.0) * 0.55
			&"crunch":
				for at in [0.0, 0.05, 0.11, 0.19, 0.3, 0.44]:
					var u: float = t - at
					if u >= 0.0:
						value += noise.randf_range(-1, 1) * exp(-u * 55.0) * 0.7
				value += sin(TAU * 170.0 * t) * exp(-t * 22.0) * 0.6 + sin(TAU * 52.0 * t) * exp(-t * 7.0) * 0.8
			&"chew":
				for at in [0.0, 0.07]:
					var u: float = t - at
					if u >= 0.0:
						value += noise.randf_range(-1, 1) * exp(-u * 70.0) * 0.6
				value += sin(TAU * 140.0 * t) * exp(-t * 30.0) * 0.4
			&"laugh":
				for at in [0.0, 0.36, 0.72, 1.05]:
					var u: float = t - at
					if u >= 0.0 and u < 0.32:
						var pitch: float = 92.0 - u * 40.0 - at * 6.0
						var shape := sin(PI * u / 0.32)
						value += (sin(TAU * pitch * u) + 0.6 * sin(TAU * pitch * 2.0 * u) + 0.3 * sin(TAU * pitch * 3.0 * u)) * shape * 0.5
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 26000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream
