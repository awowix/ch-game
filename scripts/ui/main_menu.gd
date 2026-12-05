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
	settings.add_theme_stylebox_override("panel", Storybook.panel())
	var crest := $Home/Crest
	for side in [-1, 1]:
		var ear := Polygon2D.new()
		ear.color = Color("#c99b61")
		var x: float = 22 + side * 13
		ear.polygon = PackedVector2Array([Vector2(x - 6, 34), Vector2(x - 8, 27), Vector2(x - 4, 23), Vector2(x + 3, 23), Vector2(x + 7, 27), Vector2(x + 5, 35)])
		crest.add_child(ear)
	var snout := Polygon2D.new()
	snout.color = Color("#ffddb1")
	snout.polygon = PackedVector2Array([Vector2(7, 31), Vector2(16, 27), Vector2(28, 27), Vector2(38, 31), Vector2(22, 44)])
	crest.add_child(snout)
	_add_language(settings.get_node("Content"))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	volume.set_value_no_signal(GameSettings.volume * 100.0)
	sensitivity.set_value_no_signal(GameSettings.mouse_sensitivity)
	_set_volume_readout(volume.value)
	_set_sensitivity_readout(sensitivity.value)
	window_mode.select(1 if GameSettings.fullscreen else 0)
	quality.select(GameSettings.quality)
	window_mode.get_popup().theme = theme
	quality.get_popup().theme = theme

	start_button.text = "NEW_GAME"
	start_button.pressed.connect(_request_new_game)
	var resume := Button.new()
	_menu_button(resume)
	resume.text = "CONTINUE"
	resume.visible = Journey.progress.valid
	resume.pressed.connect(_start)
	home.add_child(resume)
	home.move_child(resume, start_button.get_index() + 1)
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

func _menu_button(button: Button) -> void:
	button.custom_minimum_size = Vector2(312, 44)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT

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

func _request_new_game() -> void:
	if not Journey.has_save_file():
		_new_game()
		return
	var dialog := ConfirmationDialog.new()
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
	if Journey.new_game() != OK:
		status.text = "SAVE_ERROR"

func _credits() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "CREDITS"
	dialog.dialog_text = "CREDITS_BODY"
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(430, 145))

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
