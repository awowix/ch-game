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
var _crosshair: TextureRect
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
	# Below the row of crown shards in the HUD (it ends at y 99), not over it.
	top.offset_top = 108
	_summary = Label.new()
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_summary.add_theme_font_size_override("font_size", 15)
	top.add_child(_summary)
	# The only aiming mark: blows and frost bolts go where it points (player.crosshair()).
	_crosshair = TextureRect.new()
	_crosshair.name = "Crosshair"
	_crosshair.texture = Storybook.CROSSHAIR
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair)
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -16
	_crosshair.offset_top = -16
	_crosshair.offset_right = 16
	_crosshair.offset_bottom = 16
	_crosshair.pivot_offset = Vector2(16, 16)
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
	var interactive: bool = player.active and player.controls_captured and not player.cinematic and not get_tree().paused and not Journey.traveling
	_summary.text = "%s   ◆ %d/3" % [tr(Journey.NAMES[chapter]), Journey.progress.shards.size()]
	# The controls book lives on the HUD layer below; keep the plate off its pages.
	_summary.get_parent().visible = not (is_instance_valid(_hud) and _hud.is_guide_open())
	_crosshair.visible = interactive
	# Red and a little larger over an enemy, ice blue with the staff, warm white otherwise.
	var on_enemy := is_instance_valid(player.hovered_enemy)
	_crosshair.modulate = Color("#ff8a6b") if on_enemy else (Color("#bfeaff") if player.magic_selected else Color("#fff1cb"))
	_crosshair.scale = Vector2.ONE * (1.2 if on_enemy else 1.0)
	_hint.text = "E  ·  " + tr(player.nearby_interaction.prompt) if interactive and is_instance_valid(player.nearby_interaction) else ("E  ·  " + tr("STAND_UP") if _resume_seat.is_valid() else "")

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
	var skip: bool = is_instance_valid(_hud) and _hud.has_method("can_skip") and _hud.can_skip()
	_panel(Vector2(460, 510 if skip else 460), Vector2(0.5, 0.5))
	_label("PAUSED", 29, true)
	_button("RESUME", _close)
	if skip:
		_button("SKIP_TRAINING", func() -> void:
			_close()
			_hud.skip_requested.emit())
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
	_panel(Vector2(500, 470), Vector2(0.5, 0.5))
	_label("SETTINGS", 26, true)
	MainMenu._add_difficulty(_column, _card.theme)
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
	_panel(Vector2(660, 512), Vector2(0.5, 0.5))
	_column.add_theme_constant_override("separation", 10)
	_column.add_child(_glowing_crown())
	var title := _label("VICTORY", 46, true)
	title.add_theme_color_override("font_outline_color", Color("#3a2110"))
	title.add_theme_constant_override("outline_size", 6)
	_column.add_child(_divider())
	var line := _label("CAMPAIGN_COMPLETE", 19)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override("font_color", Color("#e9dcc2"))
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 12)
	var elapsed := int(Journey.progress.seconds)
	_stat_tile(stats, "%02d:%02d" % [floori(elapsed / 60.0), elapsed % 60], "STAT_TIME")
	_stat_tile(stats, "%d / 3" % Journey.progress.shards.size(), "STAT_SHARDS")
	_stat_tile(stats, str(Journey.progress.artifacts.size()), "STAT_ARTIFACTS")
	_column.add_child(stats)
	_column.add_child(_spacer(4))
	var explore := _button("EXPLORE", _close)
	explore.custom_minimum_size = Vector2(380, 50)
	explore.add_theme_font_size_override("font_size", 23)
	var more := HBoxContainer.new()
	more.alignment = BoxContainer.ALIGNMENT_CENTER
	more.add_theme_constant_override("separation", 6)
	_column.add_child(more)
	for entry: Array in [["NEW_GAME", func() -> void: _confirm(false)], ["MAIN_MENU", Journey.main_menu], ["EXIT_GAME", func() -> void: _confirm(true)]]:
		var button := _button(entry[0], entry[1], more)
		button.custom_minimum_size.x = 0
		button.add_theme_font_size_override("font_size", 19)
		button.add_theme_color_override("font_color", Color("#cfd6dc"))
	_pause_world()
	# Rise into place.
	_card.modulate.a = 0.0
	var rise := _card.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rise.tween_property(_card, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	rise.tween_property(_card, "offset_top", _card.offset_top, 0.55).from(_card.offset_top + 26.0)
	rise.tween_property(_card, "offset_bottom", _card.offset_bottom, 0.55).from(_card.offset_bottom + 26.0)

## The crown over a soft, breathing golden glow.
func _glowing_crown() -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 96)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 0.82, 0.45, 0.5))
	gradient.set_color(1, Color(1.0, 0.82, 0.45, 0.0))
	var light := GradientTexture2D.new()
	light.gradient = gradient
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5, 0.5)
	light.fill_to = Vector2(1.0, 0.5)
	var glow := Storybook.image(light)
	var crown := Storybook.image(Storybook.icon(Storybook.Icon.CROWN))
	for piece: Control in [glow, crown]:
		var half: Vector2 = Vector2(130, 62) if piece == glow else Vector2(46, 42)
		piece.anchor_left = 0.5
		piece.anchor_right = 0.5
		piece.anchor_top = 0.5
		piece.anchor_bottom = 0.5
		piece.offset_left = -half.x
		piece.offset_right = half.x
		piece.offset_top = -half.y
		piece.offset_bottom = half.y
		holder.add_child(piece)
	var breathe := glow.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	breathe.tween_property(glow, "modulate:a", 0.55, 1.4)
	breathe.tween_property(glow, "modulate:a", 1.0, 1.4)
	return holder

## A thin gold rule with a diamond in the middle.
func _divider() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for part in 3:
		if part == 1:
			var gem := Label.new()
			gem.text = "◆"
			gem.add_theme_font_size_override("font_size", 16)
			gem.add_theme_color_override("font_color", Color("#e9bd6c"))
			row.add_child(gem)
		else:
			var rule := ColorRect.new()
			rule.custom_minimum_size = Vector2(150, 1)
			rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			rule.color = Color(0.92, 0.74, 0.43, 0.6)
			row.add_child(rule)
	return row

## One result: a big gold value over a small caption, on a dark rounded tile.
func _stat_tile(parent: Container, value: String, caption: String) -> void:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.05, 0.09, 0.55)
	box.border_color = Color(0.95, 0.78, 0.5, 0.38)
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	box.set_content_margin_all(8)
	tile.add_theme_stylebox_override("panel", box)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	var number := Label.new()
	number.text = value
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Storybook.ink(number, 30, Color("#fad394"), 4)
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color("#aeb9c4"))
	stack.add_child(number)
	stack.add_child(label)
	tile.add_child(stack)
	parent.add_child(tile)

func _spacer(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap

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

func _button(copy: String, action: Callable, parent: Container = null) -> Button:
	var first := parent == null and not _column.get_children().any(func(child: Node) -> bool: return child is Button)
	var button := Button.new()
	button.text = copy
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size.x = 215
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	(parent if parent != null else _column).add_child(button)
	button.pressed.connect(action)
	if first:
		button.grab_focus()
	return button

func _pause_world() -> void:
	player.set_controls_captured(false)
	get_tree().paused = true

func _close() -> void:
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
