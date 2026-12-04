extends CanvasLayer

signal restart_requested

@onready var health_bar: ProgressBar = %HealthBar
@onready var health_readout: Label = %HealthReadout
@onready var objective: Label = %Objective
@onready var task: Label = %Task
@onready var result: Control = %Result
@onready var result_title: Label = %ResultTitle
@onready var result_message: Label = %ResultMessage
@onready var restart: Button = %Restart

func _ready() -> void:
	restart.pressed.connect(func() -> void: restart_requested.emit())

func set_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_readout.text = "ЗДОРОВЬЕ  %d / %d" % [current, maximum]

func set_objective(title: String, message: String) -> void:
	objective.text = title
	task.text = message

func show_result(title: String, message: String) -> void:
	result_title.text = title
	result_message.text = message
	result.show()
	restart.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if result.visible and event.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()
		restart_requested.emit()
