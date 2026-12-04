extends Control

const CAMP_PATH := "res://scenes/locations/camp.tscn"
const UI_TICK_RATE := 22050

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
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sound.stream = _make_menu_tick()
	volume.set_value_no_signal(GameSettings.volume * 100.0)
	sensitivity.set_value_no_signal(GameSettings.mouse_sensitivity)
	_set_volume_readout(volume.value)
	_set_sensitivity_readout(sensitivity.value)
	window_mode.select(1 if GameSettings.fullscreen else 0)
	quality.select(GameSettings.quality)
	window_mode.get_popup().theme = theme
	quality.get_popup().theme = theme

	start_button.pressed.connect(_start)
	settings_button.pressed.connect(_open_settings)
	quit_button.pressed.connect(_quit)
	back_button.pressed.connect(_close_settings)
	volume.value_changed.connect(_on_volume_changed)
	sensitivity.value_changed.connect(_on_sensitivity_changed)
	volume.drag_ended.connect(_on_volume_drag_ended)
	window_mode.item_selected.connect(_on_window_mode_selected)
	quality.item_selected.connect(_on_quality_selected)
	GameSettings.save_finished.connect(_on_settings_saved)

	for button: Button in [start_button, settings_button, quit_button, back_button]:
		button.mouse_entered.connect(_refresh_button.bind(button, true))
		button.mouse_exited.connect(_refresh_button.bind(button, false))
	start_button.grab_focus()
	_fade_in(home)

func _unhandled_input(event: InputEvent) -> void:
	if settings.visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_settings()

func _start() -> void:
	GameSettings.flush()
	var result := get_tree().change_scene_to_file(CAMP_PATH)
	if result != OK:
		status.text = "Не удалось открыть Снежный Порог."
		push_error("Unable to open RAT KING starting scene: %s" % error_string(result))

func _quit() -> void:
	GameSettings.flush()
	get_tree().quit()

func _open_settings() -> void:
	_play_tick()
	home.hide()
	settings.show()
	volume.grab_focus()
	_fade_in(settings)

func _close_settings() -> void:
	GameSettings.flush()
	_play_tick()
	settings.hide()
	home.show()
	settings_button.grab_focus()
	_fade_in(home)

func _on_volume_changed(value: float) -> void:
	_set_volume_readout(value)
	GameSettings.set_volume(value / 100.0)
	if volume.has_focus() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_play_tick()

func _on_volume_drag_ended(changed: bool) -> void:
	if changed:
		_play_tick()

func _on_sensitivity_changed(value: float) -> void:
	_set_sensitivity_readout(value)
	GameSettings.set_mouse_sensitivity(value)

func _on_window_mode_selected(index: int) -> void:
	GameSettings.set_fullscreen(index == 1)
	_play_tick()

func _on_quality_selected(index: int) -> void:
	GameSettings.set_quality(index)
	_play_tick()

func _on_settings_saved(success: bool) -> void:
	status.text = "" if success else "Не удалось сохранить настройки."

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

func _play_tick() -> void:
	sound.play()

func _make_menu_tick() -> AudioStreamWAV:
	# The chime previews the current master volume.
	var frames := int(UI_TICK_RATE * 0.18)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var time := float(i) / UI_TICK_RATE
		var envelope := minf(time / 0.007, 1.0) * exp(-time * 32.0)
		var wave := sin(TAU * 540.0 * time) + sin(TAU * 810.0 * time) * 0.35
		data.encode_s16(i * 2, int(wave * envelope * 3100.0))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = UI_TICK_RATE
	sample.data = data
	return sample
