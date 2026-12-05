extends Control

const Storybook := preload("res://scripts/ui/storybook.gd")



@onready var home: VBoxContainer = %Home
@onready var settings: PanelContainer = %Settings
@onready var start_button: Button = %Start
@onready var settings_button: Button = %OpenSettings
@onready var quit_button: Button = %Quit
@onready var back_button: Button = %Back
@onready var volume: HSlider = %Volume
@onready var sensitivity: HSlider = %Sensitivity
@onready var volume_value: Label = %VolumeValue
@onready var sensitivity_value: Label = %SensitivityValue
@onready var window_mode: OptionButton = %WindowMode
@onready var quality: OptionButton = %Quality
@onready var status: Label = %Status
@onready var sound: AudioStreamPlayer = %MenuSound

var _panel_tween: Tween
var _button_tweens: Dictionary[Button, Tween] = {}

func _ready() -> void:
	theme = Storybook.skin()
	home.add_theme_constant_override("separation", 8)
	settings.add_theme_stylebox_override("panel", Storybook.panel())
	_add_menu_art()
	_add_language(settings.get_node("Content"))
	_polish_settings_readability()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	volume.set_value_no_signal(GameSettings.volume * 100.0)
	sensitivity.set_value_no_signal(GameSettings.mouse_sensitivity)
	_set_volume_readout(volume.value)
	_set_sensitivity_readout(sensitivity.value)
	window_mode.select(1 if GameSettings.fullscreen else 0)
	quality.select(GameSettings.quality)
	window_mode.get_popup().theme = theme
	quality.get_popup().theme = theme

	for button: Button in [start_button, settings_button, quit_button, back_button]:
		_menu_button(button)

	start_button.text = "NEW_GAME"
	start_button.pressed.connect(_request_new_game)
	var resume := Button.new()
	_menu_button(resume)
	resume.text = "CONTINUE"
	resume.visible = Journey.progress.valid
	resume.pressed.connect(_start)
	home.add_child(resume)
	home.move_child(resume, start_button.get_index())
	var credits := Button.new()
	_menu_button(credits)
	credits.text = "CREDITS"
	credits.pressed.connect(_credits)
	home.add_child(credits)
	home.move_child(credits, quit_button.get_index())
	settings_button.pressed.connect(_open_settings)
	quit_button.pressed.connect(_quit)
	back_button.pressed.connect(_close_settings)
	volume.value_changed.connect(_on_volume_changed)
	sensitivity.value_changed.connect(_on_sensitivity_changed)
	window_mode.item_selected.connect(_on_window_mode_selected)
	quality.item_selected.connect(_on_quality_selected)
	GameSettings.save_finished.connect(_on_settings_saved)

	for button: Button in [start_button, settings_button, quit_button, back_button]:
		button.mouse_entered.connect(_refresh_button.bind(button, true))
		button.mouse_exited.connect(_refresh_button.bind(button, false))
	start_button.grab_focus()
	_fade_in(home)

func _add_menu_art() -> void:
	var parchment := TextureRect.new()
	parchment.name = "MenuScroll"
	parchment.texture = load("res://assets/ui/parchment_scroll.svg")
	parchment.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	parchment.stretch_mode = TextureRect.STRETCH_SCALE
	parchment.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parchment.anchor_left = 0.5
	parchment.anchor_right = 0.5
	parchment.anchor_top = 0.5
	parchment.anchor_bottom = 0.5
	parchment.offset_left = -258
	parchment.offset_right = 258
	parchment.offset_top = -64
	parchment.offset_bottom = 356
	add_child(parchment)
	move_child(parchment, 2)
	var logo := TextureRect.new()
	logo.name = "RatKingHandLettering"
	logo.texture = load("res://assets/ui/rat_king_logo.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.anchor_left = 0.5
	logo.anchor_right = 0.5
	logo.anchor_top = 0.04
	logo.anchor_bottom = 0.04
	logo.offset_left = -210
	logo.offset_right = 210
	logo.offset_top = 0
	logo.offset_bottom = 230
	add_child(logo)
	move_child(logo, 3)
	$Home/Crest.hide()
	$Home/Title.hide()
	$Home/Rule.hide()
	$Home/Gap.hide()

func _menu_button(button: Button) -> void:
	button.custom_minimum_size = Vector2(390, 52)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 27)
	button.add_theme_color_override("font_shadow_color", Color("#8a613b"))
	button.add_theme_constant_override("outline_size", 2)
	button.add_theme_constant_override("shadow_offset_x", 1)
	button.add_theme_constant_override("shadow_offset_y", 2)
	var marker := TextureRect.new()
	marker.texture = load("res://assets/ui/acorn_crown.svg" )
	marker.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	marker.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.modulate.a = 0.0
	marker.position = Vector2(17, 5)
	marker.size = Vector2(34, 34)
	button.add_child(marker)
	button.mouse_entered.connect(func() -> void: marker.modulate.a = 1.0)
	button.mouse_exited.connect(func() -> void: marker.modulate.a = 0.0)
func _polish_settings_readability() -> void:
	var label_paths := [
		"Content/VolumeRow/Caption/Name",
		"Content/SensitivityRow/Caption/Name",
		"Content/WindowModeRow/Name",
		"Content/QualityRow/Name",
	]
	for node_path: String in label_paths:
		var label := settings.get_node(node_path) as Label
		label.custom_minimum_size.x = 244
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_color", Color("#38251e"))
		label.add_theme_color_override("font_outline_color", Color("#fff1d4"))
		label.add_theme_constant_override("outline_size", 1)
func _unhandled_input(event: InputEvent) -> void:
	if settings.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_settings()

static func _add_language(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "LANGUAGE"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var options := OptionButton.new()
	for name in ["English", "Русский", "Қазақша"]:
		options.add_item(name)
	options.select(GameSettings.LANGUAGES.find(GameSettings.language))
	options.item_selected.connect(func(index: int) -> void: GameSettings.set_language(GameSettings.LANGUAGES[index]))
	row.add_child(options)
	parent.add_child(row)
	parent.move_child(row, maxi(0, parent.get_child_count() - 3))

func _show_book_dialog(title_key: String, body_key: String, action_key: String, action: Callable, cancel_key := "") -> void:
	var card := PanelContainer.new()
	card.name = "BookDialog"
	card.theme = Storybook.skin()
	card.add_theme_stylebox_override("panel", Storybook.panel())
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -245
	card.offset_right = 245
	card.offset_top = -132
	card.offset_bottom = 132
	card.z_index = 10
	add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	card.add_child(content)
	var heading := Label.new()
	heading.text = tr(title_key)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 32)
	content.add_child(heading)
	var message := Label.new()
	message.text = tr(body_key)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size", 20)
	content.add_child(message)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	content.add_child(row)
	var accept := Button.new()
	accept.text = tr(action_key)
	accept.custom_minimum_size = Vector2(170, 44)
	row.add_child(accept)
	accept.pressed.connect(func() -> void:
		card.queue_free()
		action.call())
	if not cancel_key.is_empty():
		var cancel := Button.new()
		cancel.text = tr(cancel_key)
		cancel.custom_minimum_size = Vector2(150, 44)
		row.add_child(cancel)
		cancel.pressed.connect(card.queue_free)
	accept.grab_focus()

func _request_new_game() -> void:
	if not Journey.has_save_file():
		_new_game()
		return
	_show_book_dialog("NEW_GAME", "REPLACE_SAVE", "NEW_GAME", _new_game, "CANCEL")

func _new_game() -> void:
	GameSettings.flush()
	# The intro starts the game itself (Journey.new_game) when it ends or is skipped.
	if get_tree().change_scene_to_file("res://scenes/ui/intro.tscn") == OK:
		return
	if Journey.new_game() != OK:
		status.text = "SAVE_ERROR"

func _credits() -> void:
	_show_book_dialog("CREDITS", "CREDITS_BODY", "CLOSE", func() -> void: pass)

func _start() -> void:
	GameSettings.flush()
	var result := Journey.continue_game()
	if result != OK:
		status.text = "LOAD_ERROR"
		push_error("Unable to open RAT KING starting scene: %s" % error_string(result))

func _quit() -> void:
	GameSettings.flush()
	get_tree().quit()

func _open_settings() -> void:
	home.hide()
	settings.show()
	volume.grab_focus()
	_fade_in(settings)

func _close_settings() -> void:
	GameSettings.flush()
	settings.hide()
	home.show()
	settings_button.grab_focus()
	_fade_in(home)

func _on_volume_changed(value: float) -> void:
	_set_volume_readout(value)
	GameSettings.set_volume(value / 100.0)


func _on_sensitivity_changed(value: float) -> void:
	_set_sensitivity_readout(value)
	GameSettings.set_mouse_sensitivity(value)

func _on_window_mode_selected(index: int) -> void:
	GameSettings.set_fullscreen(index == 1)

func _on_quality_selected(index: int) -> void:
	GameSettings.set_quality(index)

func _on_settings_saved(success: bool) -> void:
	status.text = "" if success else "SETTINGS_ERROR"

func _set_volume_readout(value: float) -> void:
	volume_value.text = "%d%%" % int(value)

func _set_sensitivity_readout(value: float) -> void:
	sensitivity_value.text = ("%.2f" % value).replace(".", ",") + "×"

func _refresh_button(button: Button, hovered: bool) -> void:
	if _button_tweens.has(button):
		_button_tweens[button].kill()
	button.pivot_offset = Vector2(0.0, button.size.y * 0.5)
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_button_tweens[button] = tween
	tween.tween_property(button, "scale", Vector2(1.025, 1.025) if hovered else Vector2.ONE, 0.17)

func _fade_in(panel: Control) -> void:
	if _panel_tween != null:
		_panel_tween.kill()
	panel.modulate.a = 0.0
	_panel_tween = create_tween()
	_panel_tween.tween_property(panel, "modulate:a", 1.0, 0.2)
