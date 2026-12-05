extends CanvasLayer

const Storybook := preload("res://scripts/ui/storybook.gd")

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
	$Screen.theme = Storybook.skin()
	for node: PanelContainer in [guide.get_node("Card"), result.get_node("Card"), objective.get_parent(), health_bar.get_parent().get_parent()]:
		node.add_theme_stylebox_override("panel", Storybook.panel())
	var main := Button.new()
	main.text = "MAIN_MENU"
	respawn_button.get_parent().add_child(main)
	main.pressed.connect(Journey.main_menu)
	var defense := Label.new()
	defense.text = "BLOCK_GUIDE"
	defense.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var guide_content := close_guide_button.get_parent()
	guide_content.add_child(defense)
	guide_content.move_child(defense, close_guide_button.get_index())
	guide_button.pressed.connect(func() -> void: open_guide())
	close_guide_button.pressed.connect(close_guide)
	respawn_button.pressed.connect(func() -> void: respawn_requested.emit())

func set_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_readout.text = "HP  %d / %d" % [current, maximum]

func set_objective(message: String) -> void:
	objective.text = message

func show_power_notice(message: String) -> void:
	var screen: Control = $Screen
	var existing := screen.get_node_or_null("PowerNotice")
	if existing != null:
		existing.queue_free()
	var box := PanelContainer.new()
	box.name = "PowerNotice"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := objective.get_parent() as PanelContainer
	box.add_theme_stylebox_override("panel", style.get_theme_stylebox("panel"))
	var text := Label.new()
	text.text = message
	text.add_theme_color_override("font_color", Color("#633d32"))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	screen.add_child(box)
	box.anchor_left = 0.15
	box.anchor_right = 0.85
	box.anchor_top = 0.84
	box.anchor_bottom = 0.84
	var fade := box.create_tween()
	fade.tween_interval(3.1)
	fade.tween_property(box, "modulate:a", 0.0, 0.45)
	fade.tween_callback(box.queue_free)

func is_guide_open() -> bool:
	return guide.visible

func open_guide(first_visit := false) -> void:
	if guide.visible or result.visible or get_tree().paused:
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
	elif result.visible and event.is_action_pressed(&"restart"):
		get_viewport().set_input_as_handled()
		respawn_requested.emit()
