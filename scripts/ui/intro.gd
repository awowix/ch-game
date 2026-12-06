extends Control
## Visual-novel story scenes. story = &"intro": the fall of the Rat King, played before a new game,
## then starts the game. story = &"outro": the short ending after the coronation, played over the
## castle; emits finished and frees itself.
## Builds its own nodes in code; the stories are the sequences in _run() and _run_outro().
## Click, Space or Enter advances. Esc or the Skip button ends the scene.

signal finished

@export var story := &"intro"

const Storybook := preload("res://scripts/ui/storybook.gd")
const IntroSnow := preload("res://scripts/ui/intro_snow.gd")
const MASK_SHADER: Shader = preload("res://assets/intro/intro_mask.gdshader")
const VIGNETTE_SHADER: Shader = preload("res://assets/intro/intro_vignette.gdshader")
const NAME_FONT: FontFile = preload("res://assets/ui/main_menu/Alegreya.ttf")
const DIR := "res://assets/intro/"
const SFX_DIR := "res://assets/audio/sfx/"
## The same logo as the main menu.
const LOGO := "res://assets/ui/main_menu/logo.png"
const LOGO_SIZE := Vector2(540.0, 422.0)
const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const TYPE_SPEED := 42.0
const PORTRAIT_ASPECT := 683.0 / 1024.0
const INK := Color("#f5ebd4")
const NARRATION := Color("#d6e2f5")
const GOLD := Color("#f2d79a")

enum Plate { NONE, RATS, NUTCRACKER }

var _world: Control
var _layers: Array[TextureRect] = []
var _fg: TextureRect
var _left: TextureRect
var _right: TextureRect
var _snow: IntroSnow
var _stage: Control
var _box: NinePatchRect
var _text: Label
var _hint: Label
var _next: TextureRect
var _plate_rats: NinePatchRect
var _plate_nut: NinePatchRect
var _plate_label: Label
var _choices: VBoxContainer
var _flash: ColorRect
var _veil: ColorRect
var _skip: Button
var _sfx: Array[AudioStreamPlayer] = []

var _done := false
var _advance := false
var _typing := false
var _shown := 0.0
var _choice := -1
var _shake := 0.0
var _time := 0.0
var _next_y := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Storybook.skin()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var back := ColorRect.new()
	back.color = Color.BLACK
	_fill(back)
	_world = Control.new()
	_fill(_world)
	for index in 2:
		var layer := TextureRect.new()
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		var material := ShaderMaterial.new()
		material.shader = MASK_SHADER
		material.set_shader_parameter(&"progress", 0.0)
		layer.material = material
		_fill(layer, _world)
		_layers.append(layer)
	_fg = TextureRect.new()
	_fg.texture = load(DIR + "fg_snow_branches.png")
	_fg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_fg.modulate.a = 0.0
	_fill(_fg, _world)
	_left = _portrait()
	_right = _portrait()

	_snow = IntroSnow.new()
	_fill(_snow)
	var vignette := ColorRect.new()
	var shade := ShaderMaterial.new()
	shade.shader = VIGNETTE_SHADER
	vignette.material = shade
	_fill(vignette)
	_stage = Control.new()
	_fill(_stage)
	_build_dialog()
	_build_choices()
	_flash = ColorRect.new()
	_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	_fill(_flash)
	_veil = ColorRect.new()
	_veil.color = Color.BLACK
	_fill(_veil)
	_build_skip()
	for index in 3:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"Effects"
		add_child(voice)
		_sfx.append(voice)

	resized.connect(_layout)
	_layout()
	if story == &"outro":
		_run_outro()
	else:
		_run()

# --- The story -------------------------------------------------------------

func _run() -> void:
	if not await _wait(0.0):
		return
	# 1. Peace: rats and toys share one kingdom.
	_set_snow(0.25, 0.5, 0.0, 0.0)
	await _bg("bg_01_throne_hall.jpg", "", 0.0, {"from": 1.0, "to": 1.08, "pan": Vector2(-30, -8), "time": 18.0})
	_tween(_veil, "color:a", 0.0, 1.8)
	if not await _wait(1.2):
		return
	_show_box(true)
	_hint.show()
	if not await _say("INTRO_S1_A"):
		return
	_hint.hide()
	_portrait_in(_right, "spr_king_calm.png")
	if not await _say("INTRO_S1_B"):
		return

	# 2. Madness: the Nutcracker turns on his king.
	_portrait_out(_right)
	_play("magic_cast1.mp3")
	_flash_now(0.55, 0.5)
	_shake = 10.0
	if not await _bg("cg_02_madness.jpg", "tr_crack_mask.png", 0.8, {"from": 1.0, "to": 1.14, "time": 10.0}):
		return
	if not await _say("INTRO_S2_A"):
		return
	if not await _bg("bg_01_throne_hall.jpg", "", 0.6, {"from": 1.08, "to": 1.12, "time": 10.0}, Color(1.0, 0.56, 0.5)):
		return
	_portrait_in(_right, "spr_nutcracker_mad.png")
	_shake = 6.0
	if not await _say("INTRO_S2_B", Plate.NUTCRACKER, "INTRO_NAME_NUTCRACKER"):
		return

	# 3. Exile into the snow.
	_portrait_out(_right)
	_set_snow(0.55, 0.8, 0.05, 1.5)
	if not await _bg("cg_03_exile.jpg", "tr_frost_mask.png", 1.4, {"from": 1.14, "to": 1.14, "pan": Vector2(140, 0), "time": 12.0}):
		return
	if not await _say("INTRO_S3_A"):
		return
	_set_snow(1.0, 1.5, 0.35, 1.2)
	if not await _bg("bg_02_snow_wasteland.jpg", "tr_blizzard_mask.png", 1.4, {"from": 1.04, "to": 1.1, "pan": Vector2(-50, 0), "time": 14.0}):
		return
	_tween(_fg, "modulate:a", 1.0, 1.2)
	if not await _say("INTRO_S3_B"):
		return

	# 4. They try to return and are thrown back again and again.
	_tween(_fg, "modulate:a", 0.0, 0.6)
	_set_snow(0.8, 1.2, 0.15, 0.8)
	if not await _bg("cg_04_assault.jpg", "tr_blizzard_mask.png", 0.9, {"from": 1.06, "to": 1.2, "pan": Vector2(0, -24), "time": 9.0}):
		return
	_impact()
	if not await _say("INTRO_S4_A"):
		return
	_impact()
	if not await _say("INTRO_S4_B"):
		return

	# 5. The king falls and his crown breaks into three.
	_set_snow(0.35, 0.45, 0.0, 2.0)
	if not await _bg("cg_05_king_falls.jpg", "tr_crack_mask.png", 1.6, {"from": 1.0, "to": 1.1, "pan": Vector2(0, 12), "time": 18.0}):
		return
	if not await _say("INTRO_S5_A"):
		return
	_portrait_in(_left, "spr_hero_grief.png")
	if not await _say("INTRO_S5_B", Plate.RATS, "INTRO_NAME_HERO"):
		return
	# The heir stays on screen, listening, while his father speaks.
	_tween(_left, "modulate", Color(0.6, 0.63, 0.72), 0.3)
	if not await _say("INTRO_S5_C", Plate.RATS, "INTRO_NAME_KING"):
		return
	_portrait_out(_left)
	_show_box(false)
	if not await _crown_split():
		return
	_show_box(true)
	if not await _say("INTRO_S5_D"):
		return
	_clear_stage()

	# 6. Without a king the army splits into three detachments.
	_set_snow(0.4, 0.6, 0.05, 1.5)
	if not await _bg("cg_06_split.jpg", "tr_frost_mask.png", 1.4, {"from": 1.16, "to": 1.0, "time": 16.0}):
		return
	if not await _say("INTRO_S6_A"):
		return
	_leaders()
	if not await _say("INTRO_S6_B"):
		return
	_clear_stage()

	# 7. The heir's vow.
	_set_snow(0.3, 0.5, 0.0, 1.5)
	if not await _bg("bg_03_exile_camp.jpg", "tr_frost_mask.png", 1.4, {"from": 1.02, "to": 1.08, "pan": Vector2(36, 0), "time": 18.0}):
		return
	_portrait_in(_left, "spr_hero_calm.png")
	if not await _say("INTRO_S7_A", Plate.RATS, "INTRO_NAME_HERO"):
		return
	_swap_portrait(_left, "spr_hero_determined.png")
	if not await _say("INTRO_S7_B", Plate.RATS, "INTRO_NAME_HERO"):
		return
	var vow := await _choose(["INTRO_CHOICE_THRONE", "INTRO_CHOICE_HOME"])
	if vow < 0:
		return
	Journey.set_meta(&"intro_vow", vow)
	_portrait_out(_left)
	if not await _say("INTRO_S7_C"):
		return
	_show_box(false)
	if not await _logo():
		return
	_finish()

func _run_outro() -> void:
	# Fade in over the coronation; the castle keeps rendering underneath until we cover it.
	modulate.a = 0.0
	_veil.color.a = 0.0
	_set_snow(0.3, 0.5, 0.0, 0.0)
	Soundtrack._play_track(&"menu")
	# Without the generated pictures, the ending falls back to pictures from the intro.
	var fallen := _has("cg_10_nutcracker_fallen.jpg")
	await _bg("cg_10_nutcracker_fallen.jpg" if fallen else "bg_01_throne_hall.jpg", "", 0.0, {"from": 1.0, "to": 1.08, "pan": Vector2(0, 12), "time": 14.0}, Color.WHITE if fallen else Color(0.62, 0.7, 0.95))
	_tween(self, "modulate:a", 1.0, 1.2)
	if not await _wait(1.1):
		return
	# 1. The Nutcracker has fallen.
	_show_box(true)
	if not await _say("OUTRO_1"):
		return
	# 2. The crown becomes whole again.
	_show_box(false)
	if not await _crown_join():
		return
	_show_box(true)
	if not await _say("OUTRO_2"):
		return
	_clear_stage()
	# 3. The army is one again.
	_set_snow(0.45, 0.6, 0.05, 1.5)
	if _has("cg_11_army_united.jpg"):
		if not await _bg("cg_11_army_united.jpg", "tr_frost_mask.png", 1.4, {"from": 1.04, "to": 1.12, "pan": Vector2(-40, 0), "time": 14.0}):
			return
	else:
		if not await _bg("bg_03_exile_camp.jpg", "tr_frost_mask.png", 1.4, {"from": 1.02, "to": 1.08, "time": 14.0}):
			return
		_leaders()
	if not await _say("OUTRO_3"):
		return
	_clear_stage()
	# 4. The new king.
	if _has("cg_12_new_king.jpg"):
		if not await _bg("cg_12_new_king.jpg", "tr_frost_mask.png", 1.4, {"from": 1.0, "to": 1.1, "time": 14.0}):
			return
	else:
		if not await _bg("bg_01_throne_hall.jpg", "tr_frost_mask.png", 1.4, {"from": 1.04, "to": 1.1, "time": 14.0}, Color(0.75, 0.8, 1.0)):
			return
		_portrait_in(_left, "spr_hero_crowned.png" if _has("spr_hero_crowned.png") else "spr_hero_determined.png")
	if not await _say("OUTRO_4", Plate.RATS, "INTRO_NAME_HERO"):
		return
	_portrait_out(_left)
	# 5. Christmas again. The last line follows the vow made in the intro.
	_set_snow(0.6, 0.45, 0.0, 2.0)
	var peace := "cg_13_christmas_peace.jpg" if _has("cg_13_christmas_peace.jpg") else "bg_01_throne_hall.jpg"
	if not await _bg(peace, "tr_blizzard_mask.png", 1.6, {"from": 1.0, "to": 1.08, "pan": Vector2(30, 0), "time": 16.0}):
		return
	if not await _say("OUTRO_5_HOME" if _vow() == 1 else "OUTRO_5_THRONE"):
		return
	_show_box(false)
	if not await _logo(true):
		return
	_finish()

# --- Story steps -----------------------------------------------------------

## Shows one line and waits for the player. Narration has no name plate.
func _say(key: String, plate := Plate.NONE, name_key := "") -> bool:
	if _done:
		return false
	_set_plate(plate, tr(name_key) if plate != Plate.NONE else "")
	_text.add_theme_color_override("font_color", NARRATION if plate == Plate.NONE else INK)
	_text.text = tr(key)
	_text.visible_characters = 0
	_shown = 0.0
	_typing = true
	_advance = false
	_next.hide()
	while _typing:
		if not await _wait(0.0):
			return false
	_next.show()
	while not _advance:
		if not await _wait(0.0):
			return false
	_advance = false
	return not _done

## Brings in a new picture through a mask (or a fade) and starts its slow camera move.
## motion: from / to = zoom, pan = drift in pixels, time = seconds.
func _bg(file: String, mask_file: String, seconds: float, motion := {}, tint := Color.WHITE) -> bool:
	if _done:
		return false
	var top := _layers[1]
	var base := _layers[0]
	var material := top.material as ShaderMaterial
	top.texture = load(DIR + file) as Texture2D
	top.modulate = tint
	_move(top, motion)
	material.set_shader_parameter(&"use_mask", not mask_file.is_empty())
	if not mask_file.is_empty():
		material.set_shader_parameter(&"mask", load(DIR + mask_file))
	if seconds <= 0.0:
		material.set_shader_parameter(&"progress", 1.0)
	else:
		material.set_shader_parameter(&"progress", 0.0)
		create_tween().tween_property(material, "shader_parameter/progress", 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if not await _wait(seconds):
			return false
	# The new picture becomes the bottom layer; the old one is cleared for the next change.
	_world.move_child(top, base.get_index())
	_layers = [top, base]
	(base.material as ShaderMaterial).set_shader_parameter(&"progress", 0.0)
	_stop_motion(base)
	base.texture = null
	return true

func _move(layer: TextureRect, motion: Dictionary) -> void:
	_stop_motion(layer)
	var pan: Vector2 = motion.get("pan", Vector2.ZERO)
	var view := size
	# Never zoom out so far that the edge of the picture shows during the pan.
	var least := 1.0 + maxf(absf(pan.x) / maxf(view.x, 1.0), absf(pan.y) / maxf(view.y, 1.0)) + 0.01
	var from_scale := maxf(float(motion.get("from", 1.0)), least)
	var to_scale := maxf(float(motion.get("to", 1.0)), least)
	layer.pivot_offset = view * 0.5
	layer.scale = Vector2.ONE * from_scale
	layer.position = -pan * 0.5
	var drift := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var seconds := float(motion.get("time", 14.0))
	drift.tween_property(layer, "scale", Vector2.ONE * to_scale, seconds)
	drift.tween_property(layer, "position", pan * 0.5, seconds)
	layer.set_meta(&"drift", drift)

func _stop_motion(layer: TextureRect) -> void:
	if layer.has_meta(&"drift"):
		var drift := layer.get_meta(&"drift") as Tween
		if drift != null and drift.is_valid():
			drift.kill()
		layer.remove_meta(&"drift")

func _crown_split() -> bool:
	var view := size
	var side := minf(view.y * 0.62, 460.0)
	var origin := (view - Vector2(side, side)) * 0.5 - Vector2(0.0, 30.0)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.05, 0.0)
	_fill(shade, _stage)
	var crown := _stage_image("crown.png", origin, side)
	var pieces: Array[TextureRect] = []
	for index in 3:
		var piece := _stage_image("crown_piece_%d.png" % (index + 1), origin, side)
		piece.hide()
		pieces.append(piece)
	crown.modulate = Color(1.0, 1.0, 1.0, 0.0)
	crown.scale = Vector2.ONE * 0.85
	var rise := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	rise.tween_property(shade, "color:a", 0.72, 0.8)
	rise.tween_property(crown, "modulate", Color.WHITE, 0.9)
	rise.tween_property(crown, "scale", Vector2.ONE, 1.4)
	if not await _wait(1.3):
		return false
	var glow := create_tween().set_loops(2)
	glow.tween_property(crown, "modulate", Color(1.5, 1.6, 1.9), 0.35)
	glow.tween_property(crown, "modulate", Color.WHITE, 0.35)
	if not await _wait(1.5):
		return false
	_play("magic_hit.mp3")
	_shake = 14.0
	_flash_now(0.85, 0.6)
	crown.hide()
	var spread := [Vector2(-side * 0.62, -side * 0.06), Vector2(0.0, -side * 0.3), Vector2(side * 0.62, -side * 0.06)]
	var turn := [-0.38, 0.0, 0.38]
	var burst := create_tween().set_parallel().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	for index in 3:
		pieces[index].show()
		burst.tween_property(pieces[index], "position", origin + spread[index], 1.3)
		burst.tween_property(pieces[index], "rotation", turn[index], 1.3)
	return await _wait(1.6)

## The reverse of _crown_split: three shards fly together and the crown shines whole.
func _crown_join() -> bool:
	var view := size
	var side := minf(view.y * 0.62, 460.0)
	var origin := (view - Vector2(side, side)) * 0.5 - Vector2(0.0, 30.0)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.05, 0.0)
	_fill(shade, _stage)
	var spread := [Vector2(-side * 0.62, -side * 0.06), Vector2(0.0, -side * 0.3), Vector2(side * 0.62, -side * 0.06)]
	var turn := [-0.38, 0.0, 0.38]
	var pieces: Array[TextureRect] = []
	var appear := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	appear.tween_property(shade, "color:a", 0.72, 0.8)
	for index in 3:
		var piece := _stage_image("crown_piece_%d.png" % (index + 1), origin + spread[index], side)
		piece.rotation = turn[index]
		piece.modulate = Color(1.0, 1.0, 1.0, 0.0)
		appear.tween_property(piece, "modulate:a", 1.0, 0.7)
		pieces.append(piece)
	if not await _wait(1.2):
		return false
	var gather := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	for piece in pieces:
		gather.tween_property(piece, "position", origin, 1.1)
		gather.tween_property(piece, "rotation", 0.0, 1.1)
	if not await _wait(1.1):
		return false
	var crown := _stage_image("crown.png", origin, side)
	crown.modulate = Color(1.7, 1.8, 2.1)
	for piece in pieces:
		piece.hide()
	_play("magic_cast1.mp3")
	_flash_now(0.75, 0.7)
	_tween(crown, "modulate", Color.WHITE, 1.2)
	return await _wait(1.8)

func _leaders() -> void:
	var view := size
	var height := view.y * 0.5
	var width := height * PORTRAIT_ASPECT
	var top := view.y * 0.07
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.05, 0.0)
	_fill(shade, _stage)
	_tween(shade, "color:a", 0.45, 0.6)
	var files := ["spr_leader_warrior.png", "spr_leader_mage.png", "spr_leader_guard.png"]
	var names := ["Воины", "Маги", "Стражи"]
	for index in 3:
		var left := view.x * (0.22 + 0.28 * index) - width * 0.5
		var leader := TextureRect.new()
		leader.texture = load(DIR + files[index])
		leader.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		leader.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		leader.mouse_filter = Control.MOUSE_FILTER_IGNORE
		leader.size = Vector2(width, height)
		leader.position = Vector2(left, top + 40.0)
		leader.modulate.a = 0.0
		_stage.add_child(leader)
		var label := Label.new()
		label.text = tr(names[index])
		Storybook.ink(label, 30, GOLD, 6)
		label.add_theme_font_override("font", NAME_FONT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size = Vector2(width, 44.0)
		label.position = Vector2(left, top + height + 2.0)
		label.modulate.a = 0.0
		_stage.add_child(label)
		var delay := 0.25 * index
		var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(leader, "position:y", top, 0.6).set_delay(delay)
		tween.tween_property(leader, "modulate:a", 1.0, 0.45).set_delay(delay)
		tween.tween_property(label, "modulate:a", 1.0, 0.45).set_delay(delay + 0.2)

func _choose(keys: Array[String]) -> int:
	for child in _choices.get_children():
		child.queue_free()
	_choice = -1
	var normal := StyleBoxTexture.new()
	normal.texture = load(DIR + "ui_choice.png")
	normal.set_texture_margin(SIDE_LEFT, 74.0)
	normal.set_texture_margin(SIDE_RIGHT, 74.0)
	normal.content_margin_left = 84.0
	normal.content_margin_right = 84.0
	normal.modulate_color = Color(0.8, 0.8, 0.86)
	var hover := normal.duplicate() as StyleBoxTexture
	hover.modulate_color = Color.WHITE
	for index in keys.size():
		var button := Button.new()
		button.text = tr(keys[index])
		button.custom_minimum_size = Vector2(620.0, 100.0)
		button.focus_mode = Control.FOCUS_ALL
		for state in ["normal", "disabled"]:
			button.add_theme_stylebox_override(state, normal)
		for state in ["hover", "pressed", "focus", "hover_pressed"]:
			button.add_theme_stylebox_override(state, hover)
		button.add_theme_font_override("font", Storybook.FONT)
		button.add_theme_font_size_override("font_size", 25)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(state, Color("#3a2517"))
		button.pressed.connect(func() -> void: _choice = index)
		_choices.add_child(button)
	_choices.modulate.a = 0.0
	_choices.show()
	_tween(_choices, "modulate:a", 1.0, 0.35)
	(_choices.get_child(0) as Button).grab_focus()
	while _choice < 0:
		if not await _wait(0.0):
			return -1
	_play("weapon_switch.mp3")
	_choices.hide()
	return _choice

func _logo(ending := false) -> bool:
	var view := size
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fill(shade, _stage)
	if ending:
		var the_end := Label.new()
		the_end.text = tr("OUTRO_END")
		Storybook.ink(the_end, 34, GOLD, 6)
		the_end.add_theme_font_override("font", NAME_FONT)
		the_end.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		the_end.size = Vector2(view.x, 50.0)
		# Just under the logo, which is taller than wide.
		the_end.position = Vector2(0.0, (view.y + LOGO_SIZE.y) * 0.5 - 6.0)
		the_end.modulate.a = 0.0
		_stage.add_child(the_end)
		create_tween().tween_property(the_end, "modulate:a", 1.0, 1.0).set_delay(1.0)
	var logo := TextureRect.new()
	logo.texture = load(LOGO)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.size = LOGO_SIZE
	logo.position = (view - logo.size) * 0.5
	logo.pivot_offset = logo.size * 0.5
	logo.scale = Vector2.ONE * 0.9
	logo.modulate.a = 0.0
	_stage.add_child(logo)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(shade, "color:a", 0.55, 1.0)
	tween.tween_property(logo, "modulate:a", 1.0, 1.2)
	tween.tween_property(logo, "scale", Vector2.ONE, 2.4)
	return await _wait(3.6 if ending else 2.8)

## Ends the scene: the intro starts the game, the outro fades away. Safe to call more than once.
func _finish() -> void:
	if _done:
		return
	_done = true
	_skip.disabled = true
	var tween := create_tween()
	if story == &"outro":
		tween.tween_property(self, "modulate:a", 0.0, 0.9)
		await tween.finished
		finished.emit()
		queue_free()
		return
	tween.tween_property(_veil, "color:a", 1.0, 0.6)
	await tween.finished
	if Journey.new_game() != OK:
		get_tree().change_scene_to_file(MENU_SCENE)
		return
	# Remember the heir's vow so the ending can answer it, even after a reload.
	if Journey.has_meta(&"intro_vow") and "vow" in Journey.progress:
		Journey.progress.vow = int(Journey.get_meta(&"intro_vow"))
		Journey.progress.save()

## The vow chosen in the intro: 0 = father's throne, 1 = a home for the rats.
func _vow() -> int:
	if "vow" in Journey.progress and int(Journey.progress.vow) >= 0:
		return int(Journey.progress.vow)
	return int(Journey.get_meta(&"intro_vow", 0))

func _has(file: String) -> bool:
	return ResourceLoader.exists(DIR + file)

# --- Effects ---------------------------------------------------------------

func _portrait_in(rect: TextureRect, file: String) -> void:
	rect.texture = load(DIR + file)
	var home: Vector2 = rect.get_meta(&"home")
	rect.position = home + Vector2(-70.0 if rect == _left else 70.0, 0.0)
	rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	rect.show()
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(rect, "position", home, 0.45)
	tween.tween_property(rect, "modulate:a", 1.0, 0.35)

func _portrait_out(rect: TextureRect) -> void:
	if not rect.visible:
		return
	var home: Vector2 = rect.get_meta(&"home")
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(rect, "position", home + Vector2(-50.0 if rect == _left else 50.0, 0.0), 0.3)
	tween.tween_property(rect, "modulate:a", 0.0, 0.3)
	tween.chain().tween_callback(rect.hide)

func _swap_portrait(rect: TextureRect, file: String) -> void:
	var tween := create_tween()
	tween.tween_property(rect, "modulate", Color(0.55, 0.6, 0.7, 1.0), 0.12)
	tween.tween_callback(func() -> void: rect.texture = load(DIR + file))
	tween.tween_property(rect, "modulate", Color.WHITE, 0.25)

func _stage_image(file: String, origin: Vector2, side: float) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load(DIR + file)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.size = Vector2(side, side)
	image.position = origin
	image.pivot_offset = Vector2(side, side) * 0.5
	_stage.add_child(image)
	return image

func _clear_stage() -> void:
	for child in _stage.get_children():
		var item := child as CanvasItem
		var tween := create_tween()
		tween.tween_property(item, "modulate:a", 0.0, 0.5)
		tween.tween_callback(item.queue_free)

func _set_snow(amount: float, speed: float, wind: float, seconds: float) -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(_snow, "amount", amount, seconds)
	tween.tween_property(_snow, "speed", speed, seconds)
	tween.tween_property(_snow, "wind", wind, seconds)

func _impact() -> void:
	_play("sword_hit.mp3")
	_shake = 9.0
	_flash_now(0.35, 0.3)

func _flash_now(strength: float, seconds: float) -> void:
	_flash.color.a = strength
	_tween(_flash, "color:a", 0.0, seconds)

func _play(file: String) -> void:
	for voice in _sfx:
		if not voice.playing:
			voice.stream = load(SFX_DIR + file)
			voice.play()
			return

func _tween(target: Object, property: String, value: Variant, seconds: float) -> void:
	create_tween().tween_property(target, property, value, seconds).set_trans(Tween.TRANS_SINE)

## Waits about this long (at least one frame). Returns false once the intro is over.
func _wait(seconds: float) -> bool:
	var left := seconds
	while not _done:
		await get_tree().process_frame
		left -= get_process_delta_time()
		if left <= 0.0:
			break
	return not _done

# --- Input and layout ------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()
		return
	if _choices.visible:
		return
	var mouse := event as InputEventMouseButton
	var pressed := event.is_action_pressed(&"ui_accept") or (mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT)
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if _typing:
		_typing = false
		_text.visible_characters = -1
	else:
		_advance = true

func _process(delta: float) -> void:
	_time += delta
	if _typing:
		_shown += delta * TYPE_SPEED
		_text.visible_characters = int(_shown)
		if _shown >= _text.get_total_character_count():
			_text.visible_characters = -1
			_typing = false
	if _shake > 0.0:
		_world.position = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
		_shake = move_toward(_shake, 0.0, delta * 30.0)
	else:
		_world.position = Vector2.ZERO
	_next.position.y = _next_y + sin(_time * 4.0) * 4.0
	_fg.position.x = sin(_time * 0.35) * 14.0
	for rect: TextureRect in [_left, _right]:
		if rect.visible:
			rect.scale = Vector2(1.0, 1.0 + sin(_time * 1.6 + rect.position.x) * 0.006)

func _layout() -> void:
	var view := size
	var height := view.y * 0.88
	var width := height * PORTRAIT_ASPECT
	_left.set_meta(&"home", Vector2(view.x * 0.04, view.y - height + 10.0))
	_right.set_meta(&"home", Vector2(view.x * 0.96 - width, view.y - height + 10.0))
	for rect: TextureRect in [_left, _right]:
		rect.size = Vector2(width, height)
		rect.pivot_offset = Vector2(width * 0.5, height)
		if rect.visible:
			rect.position = rect.get_meta(&"home")
	var box_size := Vector2(minf(view.x - 80.0, 1120.0), 186.0)
	_box.size = box_size
	_box.position = Vector2((view.x - box_size.x) * 0.5, view.y - box_size.y - 18.0)
	_next_y = box_size.y - 62.0
	_next.position = Vector2(box_size.x - 62.0, _next_y)
	_hint.position = _box.position + Vector2(box_size.x - _hint.get_minimum_size().x - 40.0, -30.0)
	_choices.size = Vector2(640.0, 230.0)
	_choices.position = Vector2((view.x - 640.0) * 0.5, view.y * 0.3)
	_place_plate()

func _build_dialog() -> void:
	_box = NinePatchRect.new()
	_box.texture = load(DIR + "ui_dialog_box.png")
	_box.patch_margin_left = 96
	_box.patch_margin_right = 96
	_box.patch_margin_top = 84
	_box.patch_margin_bottom = 84
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.modulate.a = 0.0
	add_child(_box)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Storybook.ink(_text, 25, INK, 4)
	_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text.offset_left = 64.0
	_text.offset_right = -70.0
	_text.offset_top = 32.0
	_text.offset_bottom = -28.0
	_box.add_child(_text)
	_next = TextureRect.new()
	_next.texture = load(DIR + "ui_next.png")
	_next.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next.hide()
	_box.add_child(_next)
	_plate_rats = _plate("ui_chapter_banner.png", 84)
	_plate_nut = _plate("ui_nameplate_nutcracker.png", 64)
	_plate_label = Label.new()
	Storybook.ink(_plate_label, 26, INK, 5)
	_plate_label.add_theme_font_override("font", NAME_FONT)
	_plate_label.hide()
	add_child(_plate_label)
	_hint = Label.new()
	_hint.text = tr("INTRO_HINT")
	Storybook.ink(_hint, 17, Color("#c8d3e3"), 4)
	_hint.hide()
	add_child(_hint)

func _plate(file: String, end: int) -> NinePatchRect:
	var plate := NinePatchRect.new()
	plate.texture = load(DIR + file)
	plate.patch_margin_left = end
	plate.patch_margin_right = end
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.set_meta(&"end", float(end))
	plate.hide()
	add_child(plate)
	return plate

func _set_plate(kind: Plate, speaker: String) -> void:
	_plate_rats.visible = kind == Plate.RATS
	_plate_nut.visible = kind == Plate.NUTCRACKER
	_plate_label.visible = kind != Plate.NONE
	_plate_label.text = speaker
	_place_plate()

func _place_plate() -> void:
	if not _plate_label.visible:
		return
	var plate := _plate_rats if _plate_rats.visible else _plate_nut
	var end: float = plate.get_meta(&"end")
	var label_size := _plate_label.get_minimum_size()
	plate.size = Vector2(label_size.x + end * 2.0, plate.texture.get_height())
	plate.position = _box.position + Vector2(40.0, -plate.size.y * 0.6)
	var lift := 8.0 if plate == _plate_nut else 0.0
	_plate_label.position = plate.position + Vector2(end, (plate.size.y - label_size.y) * 0.5 + lift)

func _show_box(on: bool) -> void:
	var alpha := 0.94 if on else 0.0
	_tween(_box, "modulate:a", alpha, 0.3)
	if not on:
		_set_plate(Plate.NONE, "")

func _build_choices() -> void:
	_choices = VBoxContainer.new()
	_choices.alignment = BoxContainer.ALIGNMENT_CENTER
	_choices.add_theme_constant_override("separation", 18)
	_choices.hide()
	add_child(_choices)

func _build_skip() -> void:
	_skip = Button.new()
	_skip.text = tr("INTRO_SKIP")
	_skip.icon = load(DIR + "ui_icon_skip.png")
	_skip.expand_icon = true
	_skip.flat = true
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.add_theme_constant_override("icon_max_width", 36)
	_skip.add_theme_font_override("font", Storybook.FONT)
	_skip.add_theme_font_size_override("font_size", 21)
	_skip.add_theme_color_override("font_color", INK)
	_skip.add_theme_color_override("font_hover_color", GOLD)
	_skip.add_theme_color_override("font_outline_color", Color("#18202d"))
	_skip.add_theme_constant_override("outline_size", 4)
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.offset_left = -236.0
	_skip.offset_right = -20.0
	_skip.offset_top = 16.0
	_skip.offset_bottom = 64.0
	_skip.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip.pressed.connect(_finish)
	add_child(_skip)

func _portrait() -> TextureRect:
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.hide()
	_world.add_child(rect)
	return rect

func _fill(node: Control, parent: Node = self) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
