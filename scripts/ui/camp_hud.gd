extends CanvasLayer

const Storybook := preload("res://scripts/ui/storybook.gd")
const Dock := preload("res://scripts/ui/ability_dock.gd")

signal respawn_requested
signal guide_toggled(open: bool)
signal skip_requested

@onready var screen: Control = $Screen
var health_bar: ProgressBar
var health_readout: Label
var objective: Label
const OBJECTIVE_WIDTH := 440.0
var guide: Control
var guide_button: Button
var close_guide_button: Button
var result: Control
var result_title: Label
var result_message: Label
var respawn_button: Button
var player: CharacterBody3D
var _lesson_key: Label
var _lesson_step: Label
var _shards := HBoxContainer.new()
var _shard_count := -1
var _dock: Control
var _area_title: Label
var _skip: Button

func _ready() -> void:
	screen.theme = Storybook.skin()
	_make_vitals()
	_make_objective()
	_make_book()
	_make_result()
	_make_skip()
	_dock = Dock.new()
	_place(screen, _dock, Vector2(0.5, 1.0), Rect2(Vector2(-Dock.SIZE.x * 0.5, -Dock.SIZE.y - 14), Dock.SIZE))
	_area_title = Label.new()
	_area_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Storybook.ink(_area_title, 43, Color("#fff0c2"), 9)
	_area_title.hide()
	_place(screen, _area_title, Vector2(0.5, 0.2), Rect2(-375, 0, 750, 60))
	# Keep the dock and the area title under the guide and result veils instead of drawing over them.
	for overlay: Control in [_dock, _area_title]:
		screen.move_child(overlay, guide.get_index())

func _process(_delta: float) -> void:
	var amount: int = Journey.progress.shards.size()
	if _shard_count == amount:
		return
	_shard_count = amount
	for i in 3:
		_shards.get_child(i).texture = Storybook.icon(Storybook.Icon.SHARD if i < amount else Storybook.Icon.EMPTY_SHARD)

func bind_hero(hero: CharacterBody3D, display_name: String) -> void:
	player = hero
	_dock.player = hero
	_area_title.text = display_name
	_area_title.modulate.a = 0.0
	_area_title.show()
	var fade := _area_title.create_tween()
	fade.tween_property(_area_title, "modulate:a", 1.0, 0.55)
	fade.tween_interval(2.0)
	fade.tween_property(_area_title, "modulate:a", 0.0, 0.7)
	fade.tween_callback(_area_title.hide)

func _make_vitals() -> void:
	var vitals := VBoxContainer.new()
	_place(screen, vitals, Vector2.ZERO, Rect2(22, 17, 210, 100))
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 4)
	vitals.add_child(hp_row)
	hp_row.add_child(Storybook.image(Storybook.icon(Storybook.Icon.HEART), Vector2(40, 40)))
	var gauge := VBoxContainer.new()
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(gauge)
	health_readout = Label.new()
	Storybook.ink(health_readout, 20)
	gauge.add_child(health_readout)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size.y = 10
	health_bar.show_percentage = false
	health_bar.add_theme_stylebox_override("background", _bar(Color("#351f30")))
	health_bar.add_theme_stylebox_override("fill", _bar(Color("#c9444c")))
	gauge.add_child(health_bar)
	_shards.add_theme_constant_override("separation", 0)
	vitals.add_child(_shards)
	for i in 3:
		_shards.add_child(Storybook.image(Storybook.icon(Storybook.Icon.EMPTY_SHARD), Vector2(41, 38)))

func _bar(tone: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tone
	style.set_corner_radius_all(4)
	style.set_border_width_all(1)
	style.border_color = Color("#e2a682") if tone.r > 0.5 else Color("#28171d")
	return style

func _make_objective() -> void:
	var card := PanelContainer.new()
	_place(screen, card, Vector2(0.5, 0), Rect2(-OBJECTIVE_WIDTH * 0.5, 10, OBJECTIVE_WIDTH, 58))
	var style := Storybook.panel()
	style.set_content_margin(SIDE_TOP, 9)
	style.set_content_margin(SIDE_BOTTOM, 9)
	card.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	card.add_child(column)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	_lesson_key = Label.new()
	_lesson_key.modulate = Color("#f5ce8b")
	row.add_child(_lesson_key)
	_lesson_step = Label.new()
	_lesson_step.modulate = Color("#acc3cc")
	row.add_child(_lesson_step)
	objective = Label.new()
	objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(objective)
	clear_lesson()
	guide_button = Button.new()
	guide_button.icon = Storybook.icon(Storybook.Icon.SCROLL)
	guide_button.expand_icon = true
	guide_button.tooltip_text = "CONTROLS"
	guide_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_place(screen, guide_button, Vector2(1, 0), Rect2(-77, 8, 62, 60))
	guide_button.mouse_filter = Control.MOUSE_FILTER_STOP
	guide_button.pressed.connect(open_guide)
	var guide_key := Label.new()
	guide_key.text = "F1"
	guide_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Storybook.ink(guide_key, 16)
	_place(screen, guide_key, Vector2(1, 0), Rect2(-77, 58, 62, 23))

## "Skip training" at the top right, beside the controls scroll, like the intro's Skip.
## In play the pointer is captured, so K skips; the same choice sits in the pause menu (Esc).
func _make_skip() -> void:
	_skip = Button.new()
	_skip.name = "SkipTraining"
	_skip.text = tr("SKIP_TRAINING") + "  ·  K"
	_skip.icon = load("res://assets/intro/ui_icon_skip.png")
	_skip.expand_icon = true
	_skip.flat = true
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip.add_theme_constant_override("icon_max_width", 30)
	_skip.add_theme_font_size_override("font_size", 19)
	_skip.add_theme_color_override("font_color", Color("#f5ebd4"))
	_skip.add_theme_color_override("font_hover_color", Color("#f2d79a"))
	_skip.add_theme_color_override("font_outline_color", Color("#18202d"))
	_skip.add_theme_constant_override("outline_size", 5)
	_skip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip.pressed.connect(func() -> void: skip_requested.emit())
	_place(screen, _skip, Vector2(1, 0), Rect2(-400, 18, 310, 42))
	_skip.mouse_filter = Control.MOUSE_FILTER_STOP
	_skip.hide()

func set_skip_visible(on: bool) -> void:
	_skip.visible = on

func can_skip() -> bool:
	return _skip.visible

func set_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_readout.text = "%d / %d HP" % [current, maximum]

## Long goals ("Defeat the Nutcracker's troops · 4 left" in Russian) shrink to stay on one line.
func set_objective(message: String) -> void:
	objective.text = message
	var font := objective.get_theme_font(&"font")
	var room := OBJECTIVE_WIDTH - 60.0
	var font_size := 21
	while font_size > 15 and font.get_string_size(tr(message), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		font_size -= 1
	objective.add_theme_font_size_override("font_size", font_size)

func set_lesson(key: String, ordinal: int, total: int) -> void:
	_lesson_key.text = key
	_lesson_step.text = "   %d / %d" % [ordinal, total]
	_lesson_key.get_parent().show()

func clear_lesson() -> void:
	_lesson_key.get_parent().hide()

func show_power_notice(message: String) -> void:
	var existing := screen.get_node_or_null("PowerNotice")
	if existing != null:
		existing.queue_free()
	var card := PanelContainer.new()
	card.name = "PowerNotice"
	_place(screen, card, Vector2(0.5, 0.68), Rect2(-265, 0, 530, 75))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(Storybook.image(Storybook.icon(Storybook.Icon.CROWN), Vector2(45, 42)))
	var copy := Label.new()
	copy.text = message
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(copy)
	var fade := card.create_tween()
	fade.tween_interval(4.6)
	fade.tween_property(card, "modulate:a", 0.0, 0.45)
	fade.tween_callback(card.queue_free)

func _make_book() -> void:
	guide = _veil()
	guide.name = "Guide"
	var page_art := Storybook.image(Storybook.BOOK)
	page_art.stretch_mode = TextureRect.STRETCH_SCALE
	_place(guide, page_art, Vector2(0.5, 0.5), Rect2(-471, -273, 942, 546))
	var pages := HBoxContainer.new()
	pages.add_theme_constant_override("separation", 74)
	_place(page_art, pages, Vector2.ZERO, Rect2(97, 57, 748, 411))
	var movement := _page(pages, "BOOK_MOVEMENT")
	_guide_row(movement, "WASD", "TUTOR_WALK", Storybook.move(0))
	_guide_row(movement, "KEY_MOUSE", "TUTOR_LOOK", Storybook.move(1))
	_guide_row(movement, "Shift", "TUTOR_SPRINT", Storybook.move(2))
	_guide_row(movement, "Space", "TUTOR_JUMP", Storybook.move(3))
	_guide_row(movement, "Ctrl", "TUTOR_DODGE", Storybook.move(4))
	_guide_row(movement, "E", "BOOK_INTERACT", Storybook.move(5))
	var combat := _page(pages, "BOOK_COMBAT")
	_guide_row(combat, "1", "BOOK_MELEE", Storybook.icon(Storybook.Icon.FIST))
	_guide_row(combat, "2", "BOOK_MAGIC", Storybook.icon(Storybook.Icon.STAFF))
	_guide_row(combat, "LMB", "ATTACK_GUIDE", Storybook.CROSSHAIR)
	_guide_row(combat, "Q", "BOOK_WAVE", Storybook.icon(Storybook.Icon.WAVE))
	_guide_row(combat, "M / I / Esc", "BOOK_WINDOWS")
	close_guide_button = _button(page_art, "CLOSE", close_guide)
	_place(page_art, close_guide_button, Vector2.ZERO, Rect2(358, 477, 226, 43))
	close_guide_button.mouse_filter = Control.MOUSE_FILTER_STOP
	close_guide_button.theme = Storybook.skin(true)

func _page(pages: HBoxContainer, heading: String) -> VBoxContainer:
	var side := VBoxContainer.new()
	side.theme = Storybook.skin(true)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	pages.add_child(side)
	var title := Label.new()
	title.text = heading
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 31)
	side.add_child(title)
	return side

func _guide_row(parent: Control, key: String, text: String, art: Texture2D = null) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 48
	parent.add_child(row)
	var keycap := PanelContainer.new()
	keycap.custom_minimum_size = Vector2(87, 36)
	keycap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var border := StyleBoxTexture.new()
	border.texture = Storybook.SLOT
	for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		border.set_texture_margin(edge, 13.0)
	keycap.add_theme_stylebox_override("panel", border)
	row.add_child(keycap)
	var mark := Label.new()
	mark.text = key
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Storybook.ink(mark, 16, Color("#f4deb2"), 1)
	keycap.add_child(mark)
	if art != null:
		row.add_child(Storybook.image(art, Vector2(40, 39)))
	var description := Label.new()
	description.text = text
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.add_theme_font_size_override("font_size", 17)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(description)

func _make_result() -> void:
	result = _veil()
	result.name = "Result"
	var card := PanelContainer.new()
	_place(result, card, Vector2(0.5, 0.5), Rect2(-240, -144, 480, 288))
	card.theme = Storybook.skin()
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(column)
	var emblem := Storybook.image(Storybook.icon(Storybook.Icon.HEART), Vector2(58, 55))
	column.add_child(emblem)
	result_title = Label.new()
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Storybook.ink(result_title, 36, Color("#f6c990"))
	column.add_child(result_title)
	result_message = Label.new()
	result_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(result_message)
	respawn_button = _button(column, "Respawn", func(): respawn_requested.emit())
	_button(column, "MAIN_MENU", Journey.main_menu)

func _veil() -> ColorRect:
	var veil := ColorRect.new()
	veil.color = Color("#111927c9")
	screen.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.hide()
	return veil

func _button(parent: Control, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size.y = 36
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _place(parent: Control, control: Control, anchor: Vector2, area: Rect2) -> void:
	if control.get_parent() == null:
		parent.add_child(control)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = area.position.x
	control.offset_top = area.position.y
	control.offset_right = area.end.x
	control.offset_bottom = area.end.y

func is_guide_open() -> bool:
	return guide.visible

func open_guide() -> void:
	if guide.visible or result.visible or get_tree().paused:
		return
	guide.show()
	Storybook.cursor()
	close_guide_button.grab_focus()
	guide_toggled.emit(true)

func close_guide() -> void:
	if guide.visible:
		guide.hide()
		guide_toggled.emit(false)

func show_result(title: String, message: String, button_text: String) -> void:
	result_title.text = title
	result_message.text = message
	respawn_button.text = button_text
	result.show()
	Storybook.cursor()
	get_tree().paused = true
	respawn_button.grab_focus()

func hide_result() -> void:
	result.hide()
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"show_guide") or (guide.visible and event.is_action_pressed(&"ui_cancel")):
		get_viewport().set_input_as_handled()
		if guide.visible:
			close_guide()
		else:
			open_guide()
	elif _skip.visible and not guide.visible and not result.visible and event.is_action_pressed(&"skip_training"):
		get_viewport().set_input_as_handled()
		skip_requested.emit()
	elif result.visible and event.is_action_pressed(&"restart"):
		get_viewport().set_input_as_handled()
		respawn_requested.emit()
