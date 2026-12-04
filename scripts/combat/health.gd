extends Node

signal changed(current: int, maximum: int)
signal depleted

@export var maximum := 100
@onready var current := maximum

func damage(amount: int) -> bool:
	if current <= 0 or amount <= 0:
		return false
	current = maxi(0, current - amount)
	changed.emit(current, maximum)
	if current == 0:
		depleted.emit()
	return true
func restore() -> void:
	current = maximum
	changed.emit(current, maximum)
