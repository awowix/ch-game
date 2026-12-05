extends CanvasLayer

const Map := preload("res://scripts/ui/journey_map.gd")
var player: CharacterBody3D
var chapter := 0
var mini: Control
var _card: PanelContainer
var _column: VBoxContainer
var _mode: StringName
var _after := Callable()
var _page := 0
var _lines := PackedStringArray()
var _caption: Label
var _boss_bar: ProgressBar
var _boss_title: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 9
	mini = Map.new()
	mini.player = player
	mini.chapter = chapter
	add_child(mini)
	mini.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mini.position = get_viewport().get_visible_rect().size * Vector2(1.0, 0) + Vector2(-167, 76)
	mini.size = Vector2(140, 108)
	mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_align_mini)

func _align_mini() -> void:
	mini.position = Vector2(get_viewport().get_visible_rect().size.x - 167, 76)

func set_destination(point: Vector3, visible_goal := true) -> void:
	mini.destination = point
	mini.has_destination = visible_goal

func open_dialogue(title: String, lines: PackedStringArray, after: Callable = Callable()) -> void:
	if not _mode.is_empty() or lines.is_empty():
		return
	_mode = &"dialogue"
	_after = after
	_page = 0
	_lines = lines
	_panel(Vector2(704, 174), Vector2(0.5, 0.77))
	_label(title, 24, true)
	_caption = _label(lines[0], 19)
	_button("E · Дальше", _next_line)
	_pause_world()

func _next_line() -> void:
	_page += 1
	if _page >= _lines.size():
		_close()
	else:
		_caption.text = _lines[_page]

func _world_map() -> void:
	_mode = &"map"
	_panel(Vector2(790, 398), Vector2(0.5, 0.5))
	_label("Дорога к короне", 26, true)
	var map := Map.new()
	map.world_map = true
	map.chapter = chapter
	map.custom_minimum_size.y = 267
	_column.add_child(map)
	_button("M · Закрыть", _close)
	_pause_world()

func ending(after: Callable = Callable()) -> void:
	open_dialogue("Возвращение короны", PackedStringArray([
		"Щелкунчик рухнул у подножия трона. Впервые за долгую зиму городские ворота открылись изнутри.",
		"Воины, маги и стражи стояли рядом. Наследник вернул трон и оставил ворота открытыми для тех, кто верил в него.",
		"RAT KING · Конец",
	]), after)

func show_boss(title: String, current: int, maximum: int) -> void:
	if not is_instance_valid(_boss_bar):
		var layout := VBoxContainer.new()
		layout.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		layout.offset_left = -244
		layout.offset_right = 244
		layout.offset_top = 75
		add_child(layout)
		_boss_title = Label.new()
		_boss_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_boss_title.add_theme_color_override("font_color", Color("#ffe2ad"))
		layout.add_child(_boss_title)
		_boss_bar = ProgressBar.new()
		_boss_bar.show_percentage = false
		_boss_bar.custom_minimum_size.y = 13
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#bd5360")
		_boss_bar.add_theme_stylebox_override("fill", style)
		layout.add_child(_boss_bar)
	_boss_title.text = title
	_boss_bar.max_value = maximum
	_boss_bar.value = current
	_boss_bar.get_parent().show()

func hide_boss() -> void:
	if is_instance_valid(_boss_bar):
		_boss_bar.get_parent().hide()

func _panel(dimensions: Vector2, anchor: Vector2) -> void:
	_card = PanelContainer.new()
	_card.anchor_left = anchor.x
	_card.anchor_right = anchor.x
	_card.anchor_top = anchor.y
	_card.anchor_bottom = anchor.y
	_card.offset_left = -dimensions.x / 2
	_card.offset_right = dimensions.x / 2
	_card.offset_top = -dimensions.y / 2
	_card.offset_bottom = dimensions.y / 2
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#142637f9")
	style.border_color = Color("#987b54")
	style.set_border_width_all(2)
	style.set_corner_radius_all(7)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 17
	style.content_margin_bottom = 15
	_card.add_theme_stylebox_override("panel", style)
	add_child(_card)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 12)
	_card.add_child(_column)

func _label(copy: String, font_size: int, gold := false) -> Label:
	var label := Label.new()
	label.text = copy
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	if gold:
		label.add_theme_color_override("font_color", Color("#f2d191"))
	_column.add_child(label)
	return label

func _button(copy: String, action: Callable) -> void:
	var button := Button.new()
	button.text = copy
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_column.add_child(button)
	button.pressed.connect(action)
	button.grab_focus()

func _pause_world() -> void:
	player.set_controls_captured(false)
	get_tree().paused = true

func _close() -> void:
	var callback := _after
	_after = Callable()
	_mode = &""
	_card.queue_free()
	get_tree().paused = false
	if is_instance_valid(player) and player.active:
		player.set_controls_captured(true)
	if callback.is_valid():
		callback.call()

func _unhandled_input(event: InputEvent) -> void:
	if _mode == &"dialogue" and event.is_action_pressed(&"interact"):
		get_viewport().set_input_as_handled()
		_next_line()
	elif _mode == &"map" and (event.is_action_pressed(&"world_map") or event.is_action_pressed(&"ui_cancel")):
		get_viewport().set_input_as_handled()
		_close()
	elif _mode.is_empty() and event.is_action_pressed(&"world_map") and not get_tree().paused and player.active and not Journey.traveling:
		get_viewport().set_input_as_handled()
		_world_map()

func _exit_tree() -> void:
	_after = Callable()
	if not _mode.is_empty():
		get_tree().paused = false
