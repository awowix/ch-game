extends Control

const Storybook := preload("res://scripts/ui/storybook.gd")
const DESIGN_SIZE := Vector2(1280, 720)

@onready var background: TextureRect = %Background
@onready var composition: Control = %Composition
@onready var title: TextureRect = %Title
@onready var home_frame: TextureRect = %HomeFrame
@onready var selection: TextureRect = %Selection
@onready var resume_button: Button = %Continue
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

var _panel_tween: Tween
var _hovered_button: Button

func _ready() -> void:
	settings.theme = Storybook.skin()
	_add_language(settings.get_node("Content"))
	settings.get_node("Content").move_child(_add_difficulty(settings.get_node("Content"), settings.theme), 2)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Storybook.cursor()

	volume.set_value_no_signal(GameSettings.volume * 100.0)
	sensitivity.set_value_no_signal(GameSettings.mouse_sensitivity)
	_set_volume_readout(volume.value)
	_set_sensitivity_readout(sensitivity.value)
	window_mode.select(1 if GameSettings.fullscreen else 0)
	quality.select(GameSettings.quality)
	window_mode.get_popup().theme = settings.theme
	quality.get_popup().theme = settings.theme

	resume_button.disabled = not Journey.progress.valid
	resume_button.pressed.connect(_start)
	start_button.pressed.connect(_request_new_game)
	settings_button.pressed.connect(_open_settings)
	quit_button.pressed.connect(_quit)
	back_button.pressed.connect(_close_settings)
	volume.value_changed.connect(_on_volume_changed)
	sensitivity.value_changed.connect(_on_sensitivity_changed)
	window_mode.item_selected.connect(_on_window_mode_selected)
	quality.item_selected.connect(_on_quality_selected)
	GameSettings.save_finished.connect(_on_settings_saved)

	for button: Button in [resume_button, start_button, settings_button, quit_button]:
		button.mouse_entered.connect(_set_hover.bind(button, true))
		button.mouse_exited.connect(_set_hover.bind(button, false))
		button.focus_entered.connect(_refresh_selection)
		button.focus_exited.connect(_refresh_selection.call_deferred)
	resized.connect(_fit_art)
	_fit_art()
	var initial := start_button if resume_button.disabled else resume_button
	initial.grab_focus()
	_refresh_selection.call_deferred()
	_fade_in(home_frame)

func _fit_art() -> void:
	var cover := background.texture.get_size()
	cover *= maxf(size.x / cover.x, size.y / cover.y)
	background.size = cover
	var horizontal_anchor := lerpf(0.14, 0.5, smoothstep(0.85, 1.7, size.aspect()))
	background.position = (size - cover) * Vector2(horizontal_anchor, 0.5)
	var fit := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	composition.scale = Vector2.ONE * fit
	composition.position = (size - DESIGN_SIZE * fit) * 0.5

func _set_hover(button: Button, hovered: bool) -> void:
	if hovered and not button.disabled:
		_hovered_button = button
	elif _hovered_button == button:
		_hovered_button = null
	_refresh_selection()

func _refresh_selection() -> void:
	if not is_inside_tree():
		return
	var chosen := _hovered_button
	if chosen == null:
		chosen = get_viewport().gui_get_focus_owner() as Button
	selection.visible = home_frame.visible and chosen != null and chosen.get_parent() == home
	if selection.visible:
		selection.position.y = home.position.y + chosen.position.y + (chosen.size.y - selection.size.y) * 0.5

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
	if parent.get_child_count() > 3:
		parent.move_child(row, parent.get_child_count() - 3)

## Difficulty picker, shared with the pause menu's settings. Takes effect at once, even mid-fight.
static func _add_difficulty(parent: Container, popup_theme: Theme) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "DifficultyRow"
	row.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = "DIFFICULTY"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var options := OptionButton.new()
	options.name = "Difficulty"
	options.custom_minimum_size = Vector2(240, 46)
	options.add_theme_font_size_override("font_size", 19)
	options.fit_to_longest_item = false
	for level in GameSettings.DIFFICULTY_NAMES:
		options.add_item(level)
	options.select(GameSettings.difficulty)
	options.get_popup().theme = popup_theme
	options.item_selected.connect(GameSettings.set_difficulty)
	row.add_child(options)
	parent.add_child(row)
	return row

func _request_new_game() -> void:
	if not Journey.has_save_file():
		_new_game()
		return
	var dialog := ConfirmationDialog.new()
	dialog.theme = Storybook.skin()
	dialog.title = "NEW_GAME"
	dialog.dialog_text = "REPLACE_SAVE"
	dialog.ok_button_text = "NEW_GAME"
	dialog.cancel_button_text = "CANCEL"
	add_child(dialog)
	dialog.confirmed.connect(_new_game)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(460, 170))

func _new_game() -> void:
	GameSettings.flush()
	# The intro starts the game itself (Journey.new_game) when it ends or is skipped.
	if get_tree().change_scene_to_file("res://scenes/ui/intro.tscn") == OK:
		return
	if Journey.new_game() != OK:
		status.text = "SAVE_ERROR"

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
	_hovered_button = null
	home_frame.hide()
	title.hide()
	settings.show()
	volume.grab_focus()
	_fade_in(settings)

func _close_settings() -> void:
	GameSettings.flush()
	settings.hide()
	title.show()
	home_frame.show()
	settings_button.grab_focus()
	_refresh_selection.call_deferred()
	_fade_in(home_frame)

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

func _fade_in(panel: Control) -> void:
	if _panel_tween != null:
		_panel_tween.kill()
	panel.modulate.a = 0.0
	_panel_tween = create_tween()
	_panel_tween.tween_property(panel, "modulate:a", 1.0, 0.2)

func _exit_tree() -> void:
	Storybook.clear_cursor()
