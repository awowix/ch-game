extends CanvasLayer

signal respawn_requested
signal guide_toggled(open: bool)

@onready var health_bar: ProgressBar = %HealthBar
@onready var health_readout: Label = %HealthReadout
@onready var objective: Label = %Objective
@onready var guide: Control = %Guide
@onready var guide_button: Button = %GuideButton
@onready var close_guide_button: Button = %CloseGuide
@onready var result: Control = %Result
@onready var result_title: Label = %ResultTitle
@onready var result_message: Label = %ResultMessage
@onready var respawn_button: Button = %Respawn

func _ready() -> void:
	guide_button.pressed.connect(func() -> void: open_guide())
	close_guide_button.pressed.connect(close_guide)
	respawn_button.pressed.connect(func() -> void: respawn_requested.emit())

func set_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_readout.text = "HP  %d / %d" % [current, maximum]

func set_objective(message: String) -> void:
	objective.text = message

func is_guide_open() -> bool:
	return guide.visible

func open_guide(first_visit := false) -> void:
	if guide.visible or result.visible:
		return
	close_guide_button.text = "Начать обучение" if first_visit else "Вернуться в игру"
	guide.show()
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
	respawn_button.grab_focus()

func hide_result() -> void:
	result.hide()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"show_guide") or (guide.visible and event.is_action_pressed(&"ui_cancel")):
		get_viewport().set_input_as_handled()
		if guide.visible:
			close_guide()
		else:
			open_guide()
	elif result.visible and event.is_action_pressed(&"restart"):
		get_viewport().set_input_as_handled()
		respawn_requested.emit()
