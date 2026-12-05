extends CanvasLayer

const MainMenu := preload("res://scripts/ui/main_menu.gd")
const Storybook := preload("res://scripts/ui/storybook.gd")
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
var _scrim: ColorRect
var _summary: Label
var _weapon_frames: Array[TextureRect] = []
var _last_magic_selected := false
var _inventory_bar: PanelContainer
var _crosshair: Label
var _hint: Label
var _hud: CanvasLayer
var _ceremony_title: Label
var _resume_seat := Callable()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 9
	_hud = player.get_parent().get_node_or_null("HUD")
	if _hud == null:
		_hud = player.get_parent().get("hud")
	if is_instance_valid(_hud):
		_hud.bind_hero(player, Journey.NAMES[chapter])
	Storybook.cursor()
	_make_status()
	mini = Map.new()
	mini.player = player
	mini.chapter = chapter
	add_child(mini)
	mini.hide()
	mini.set_process(false)
	mini.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mini.position = get_viewport().get_visible_rect().size * Vector2(1.0, 0) + Vector2(-167, 76)
	mini.size = Vector2(140, 108)
	mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_align_mini)

func _make_status() -> void:
	var top := PanelContainer.new()
	top.theme = Storybook.skin()
	add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	top.offset_left = 22
	top.offset_right = 256
	top.offset_top = 82
	_summary = Label.new()
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_summary.add_theme_font_size_override("font_size", 15)
	top.add_child(_summary)
	var bottom := PanelContainer.new()
	_inventory_bar = bottom
	bottom.name = "WeaponInventory"
	bottom.theme = Storybook.skin()
	bottom.add_theme_stylebox_override("panel", Storybook.inventory_bar())
	bottom.custom_minimum_size = Vector2(254, 116)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.offset_left = -127
	bottom.offset_right = 127
	bottom.offset_top = -130
	bottom.offset_bottom = -10
	add_child(bottom)
	var inventory_row := HBoxContainer.new()
	inventory_row.alignment = BoxContainer.ALIGNMENT_CENTER
	inventory_row.add_theme_constant_override("separation", 12)
	bottom.add_child(inventory_row)
	_weapon_frames.clear()
	inventory_row.add_child(_inventory_slot("res://assets/ui/icon_sword.svg", "SWORD", false))
	inventory_row.add_child(_inventory_slot("res://assets/ui/icon_snow_staff.svg", "SNOW_STAFF", true))
	_crosshair = Label.new()
	_crosshair.name = "Crosshair"
	_crosshair.text = "+"
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Storybook.ink(_crosshair, 26, Color.WHITE, 4)
	add_child(_crosshair)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Storybook.ink(_hint, 21, Color("#ffe1a5"))
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_left = -200
	_hint.offset_right = 200
	_hint.offset_top = 44
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim = ColorRect.new()
	_scrim.color = Color("#1017249c")
	add_child(_scrim)
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.hide()

func _process(_delta: float) -> void:
	var interactive: bool = player.active and player.controls_captured and not get_tree().paused and not Journey.traveling
	var can_point := interactive and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and get_viewport().gui_get_hovered_control() == null
	var cursor_mode := 0
	if can_point:
		if player.magic_selected and is_instance_valid(player.hovered_enemy):
			cursor_mode = 2
		elif player.points_at_interaction():
			cursor_mode = 1
	Storybook.cursor(cursor_mode)
	_summary.text = "%s   ◆ %d/3" % [tr(Journey.NAMES[chapter]), Journey.progress.shards.size()]
	_update_weapon_inventory()
	_crosshair.visible = interactive
	_crosshair.modulate = Color("#f2b573") if is_instance_valid(player.hovered_enemy) else Color("#fff1cb")
	_hint.text = "E  ·  " + tr(player.nearby_interaction.prompt) if interactive and is_instance_valid(player.nearby_interaction) else ("E  ·  " + tr("STAND_UP") if _resume_seat.is_valid() else "")

func _select_inventory_weapon(magic: bool) -> void:
	player.select_weapon(magic)
	_update_weapon_inventory()

## A clickable weapon slot: a frame that lights up for the selected weapon, with the weapon's icon.
func _inventory_slot(icon_path: String, title: String, magic: bool) -> Control:
	var slot := Button.new()
	slot.flat = true
	slot.focus_mode = Control.FOCUS_NONE
	slot.tooltip_text = title
	slot.custom_minimum_size = Vector2(92, 92)
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slot.pressed.connect(_select_inventory_weapon.bind(magic))
	var frame := TextureRect.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.texture = load("res://assets/ui/inventory_slot_active.svg" if magic == player.magic_selected else "res://assets/ui/inventory_slot.svg")
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slot.add_child(frame)
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = load(icon_path)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 18
	icon.offset_top = 18
	icon.offset_right = -18
	icon.offset_bottom = -18
	frame.add_child(icon)
	_weapon_frames.append(frame)
	_last_magic_selected = player.magic_selected
	return slot

func _update_weapon_inventory() -> void:
	if _weapon_frames.size() != 2:
		return
	var magic_selected: bool = player.magic_selected
	if _last_magic_selected == magic_selected:
		return
	_last_magic_selected = magic_selected
	_weapon_frames[0].texture = load("res://assets/ui/inventory_slot.svg") if magic_selected else load("res://assets/ui/inventory_slot_active.svg")
	_weapon_frames[1].texture = load("res://assets/ui/inventory_slot_active.svg") if magic_selected else load("res://assets/ui/inventory_slot.svg")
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
	_panel(Vector2(704, 240), Vector2(0.5, 0.76))
	_label(title, 24, true)
	_caption = _label(lines[0], 19)
	_button("UI_DIALOGUE_NEXT", _next_line)
	_pause_world()

func _next_line() -> void:
	_page += 1
	if _page >= _lines.size():
		_close()
	else:
		_caption.text = _lines[_page]

func _pause_menu() -> void:
	_mode = &"pause"
	_panel(Vector2(560, 620), Vector2(0.5, 0.5))
	_label("PAUSED", 29, true)
	_button("RESUME", _close)
	_button("SETTINGS", func() -> void: _switch(_settings))
	_button("CONTROLS", func() -> void:
		_close()
		if is_instance_valid(_hud):
			_hud.open_guide())
	_button("WORLD_MAP", func() -> void: _switch(_world_map))
	_button("RESTART_CAMPAIGN", func() -> void: _confirm(false))
	_button("MAIN_MENU", Journey.main_menu)
	_button("EXIT_GAME", func() -> void: _confirm(true))
	_pause_world()

func _switch(next: Callable) -> void:
	_card.hide()
	_card.queue_free()
	next.call()

func _settings() -> void:
	_mode = &"settings"
	_panel(Vector2(500, 420), Vector2(0.5, 0.5))
	_label("SETTINGS", 26, true)
	MainMenu._add_language(_column)
	_slider("VOLUME", GameSettings.volume, 0.0, 1.0, GameSettings.set_volume)
	_slider("SENSITIVITY", GameSettings.mouse_sensitivity, 0.25, 2.0, GameSettings.set_mouse_sensitivity)
	var fullscreen := CheckButton.new()
	fullscreen.text = "FULLSCREEN"
	fullscreen.button_pressed = GameSettings.fullscreen
	fullscreen.toggled.connect(GameSettings.set_fullscreen)
	_column.add_child(fullscreen)
	_label("Качество графики", 17)
	var select := OptionButton.new()
	for level in ["LOW", "MEDIUM", "HIGH"]:
		select.add_item(level)
	select.select(GameSettings.quality)
	select.item_selected.connect(GameSettings.set_quality)
	_column.add_child(select)
	_button("BACK", func() -> void: _switch(_pause_menu))
	_pause_world()

func _slider(copy: String, value: float, low: float, high: float, change: Callable) -> void:
	_label(copy, 17)
	var range_control := HSlider.new()
	range_control.min_value = low
	range_control.max_value = high
	range_control.step = 0.01
	range_control.value = value
	range_control.value_changed.connect(change)
	_column.add_child(range_control)

func _confirm(exiting: bool) -> void:
	_switch(func() -> void:
		_mode = &"confirm"
		_panel(Vector2(470, 210), Vector2(0.5, 0.5))
		_label("EXIT_GAME" if exiting else "RESTART_CAMPAIGN", 26, true)
		_label("EXIT_CONFIRM" if exiting else "REPLACE_SAVE", 18)
		_button("CONFIRM", func() -> void:
			if exiting:
				Journey.save_current()
				GameSettings.flush()
				get_tree().quit()
			elif Journey.new_game() != OK:
				_label("SAVE_ERROR", 17))
		_button("CANCEL", func() -> void: _switch(_pause_menu)).grab_focus())

func _inventory() -> void:
	_mode = &"inventory"
	_panel(Vector2(550, 390), Vector2(0.5, 0.5))
	_label("INVENTORY", 27, true)
	_label(tr("SHARDS") % Journey.progress.shards.size(), 19)
	var kit := HBoxContainer.new()
	kit.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_child(kit)
	for icon in [Storybook.Icon.SWORD if player.crown_rank > 0 else Storybook.Icon.FIST, Storybook.Icon.STAFF, Storybook.Icon.WAVE]:
		var item := Storybook.image(Storybook.icon(icon), Vector2(46, 46))
		item.modulate = Color("#8c9aab") if icon == Storybook.Icon.WAVE and player.crown_rank < 2 else Color.WHITE
		kit.add_child(item)
	_label(tr("SWORD" if player.crown_rank > 0 else "UNARMED") + "   ·   " + tr("ICE_MAGIC"), 20)
	_label("HP %d / %d" % [player.health.current, player.health.maximum], 18)
	_label(tr("STATS") % [player.melee_power(), player.magic_power()], 18)
	if player.crown_rank == 3:
		_label("RESTORED_CROWN", 18)
	for id in Journey.progress.artifacts:
		_label(id, 17)
	_button("CLOSE", _close)
	_pause_world()

func _world_map() -> void:
	_mode = &"map"
	_panel(Vector2(840, 464), Vector2(0.5, 0.47))
	_label("WORLD_MAP", 26, true)
	_label(tr("SHARDS") % Journey.progress.shards.size(), 19)
	var map := Map.new()
	map.world_map = true
	map.chapter = chapter
	map.custom_minimum_size.y = 267
	map.destination_selected.connect(_travel_from_map)
	_column.add_child(map)
	_button("UI_MAP_CLOSE", _close)
	_pause_world()

func _travel_from_map(destination: int) -> void:
	if _mode == &"map" and Journey.is_unlocked(destination) and not Journey.traveling:
		_close()
		Journey.travel_to(destination, player)

func show_crown_title() -> void:
	_ceremony_title = Label.new()
	_ceremony_title.text = "CROWN_RECLAIMED"
	_ceremony_title.add_theme_font_override("font", Storybook.LETTERS)
	_ceremony_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ceremony_title.add_theme_color_override("font_color", Color("#fff0c2"))
	_ceremony_title.add_theme_color_override("font_outline_color", Color("#523023"))
	_ceremony_title.add_theme_constant_override("outline_size", 12)
	_ceremony_title.add_theme_font_size_override("font_size", 34)
	add_child(_ceremony_title)
	_ceremony_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_ceremony_title.offset_left = -500
	_ceremony_title.offset_right = 500
	_ceremony_title.offset_top = -142
	_ceremony_title.modulate.a = 0.0
	create_tween().tween_property(_ceremony_title, "modulate:a", 1.0, 0.65)

func seat_prompt(stand: Callable) -> void:
	_resume_seat = stand
	_hint.text = "E  ·  " + tr("STAND_UP")

func victory(after := Callable()) -> void:
	_after = after
	if is_instance_valid(_ceremony_title):
		_ceremony_title.queue_free()
	_mode = &"victory"
	_panel(Vector2(590, 422), Vector2(0.5, 0.5))
	_column.add_child(Storybook.image(Storybook.icon(Storybook.Icon.CROWN), Vector2(64, 58)))
	_label("VICTORY", 40, true)
	_label("CAMPAIGN_COMPLETE", 18)
	var elapsed := int(Journey.progress.seconds)
	_label(tr("RESULT_STATS") % [floori(elapsed / 60.0), elapsed % 60, Journey.progress.shards.size(), Journey.progress.artifacts.size()], 18)
	_button("EXPLORE", _close)
	_button("NEW_GAME", func() -> void: _confirm(false))
	_button("MAIN_MENU", Journey.main_menu)
	_button("EXIT_GAME", func() -> void: _confirm(true))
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
		_boss_title.add_theme_font_override("font", Storybook.LETTERS)
		_boss_title.add_theme_color_override("font_color", Color("#ffe2ad"))
		_boss_title.add_theme_color_override("font_outline_color", Color("#3d2925"))
		_boss_title.add_theme_constant_override("outline_size", 6)
		layout.add_child(_boss_title)
		_boss_bar = ProgressBar.new()
		_boss_bar.show_percentage = false
		_boss_bar.custom_minimum_size.y = 13
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#a23750")
		style.set_corner_radius_all(5)
		_boss_bar.add_theme_stylebox_override("fill", style)
		layout.add_child(_boss_bar)
	_boss_title.text = tr(title)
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
	var viewport_size := get_viewport().get_visible_rect().size
	var width := minf(dimensions.x, viewport_size.x - 36)
	_card.offset_left = -width * 0.5
	_card.offset_right = width * 0.5
	_card.offset_top = -dimensions.y / 2
	_card.offset_bottom = dimensions.y / 2
	var paper := _mode in [&"dialogue", &"map"]
	_card.theme = Storybook.skin(paper)
	_scrim.show()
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
		label.add_theme_color_override("font_color", Color("#713a35") if _mode in [&"dialogue", &"map"] else Color("#fad394"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(label)
	return label

func _button(copy: String, action: Callable) -> Button:
	var first := not _column.get_children().any(func(child: Node) -> bool: return child is Button)
	var button := Button.new()
	button.text = copy
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(320, 52)
	button.add_theme_font_size_override("font_size", 23)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_column.add_child(button)
	button.pressed.connect(action)
	if first:
		button.grab_focus()
	return button

func _pause_world() -> void:
	if is_instance_valid(_inventory_bar):
		_inventory_bar.hide()
	player.set_controls_captured(false)
	get_tree().paused = true

func _close() -> void:
	if is_instance_valid(_inventory_bar):
		_inventory_bar.show()
	var callback := _after
	_after = Callable()
	_mode = &""
	_scrim.hide()
	_card.hide()
	_card.queue_free()
	get_tree().paused = false
	if is_instance_valid(player) and player.active:
		player.set_controls_captured(true)
	if callback.is_valid():
		callback.call()

func _unhandled_input(event: InputEvent) -> void:
	if _resume_seat.is_valid() and (event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_cancel")):
		get_viewport().set_input_as_handled()
		var stand := _resume_seat
		_resume_seat = Callable()
		stand.call()
	elif _mode == &"dialogue" and event.is_action_pressed(&"interact"):
		get_viewport().set_input_as_handled()
		_next_line()
	elif (_mode == &"map" and event.is_action_pressed(&"world_map")) or (_mode == &"inventory" and event.is_action_pressed(&"inventory")):
		get_viewport().set_input_as_handled()
		_close()
	elif not _mode.is_empty() and _mode != &"dialogue" and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
	elif _mode.is_empty() and not get_tree().paused and player.active and not player.cinematic and not Journey.traveling:
		if event.is_action_pressed(&"world_map"):
			get_viewport().set_input_as_handled()
			_world_map()
		elif event.is_action_pressed(&"inventory"):
			get_viewport().set_input_as_handled()
			_inventory()
		elif event.is_action_pressed(&"ui_cancel"):
			get_viewport().set_input_as_handled()
			_pause_menu()

func _exit_tree() -> void:
	Storybook.clear_cursor()
	_after = Callable()
	if not _mode.is_empty():
		get_tree().paused = false
