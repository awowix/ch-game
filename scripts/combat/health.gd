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
func heal(amount: int) -> bool:
	if current <= 0 or current >= maximum or amount <= 0:
		return false
	current = mini(maximum, current + amount)
	changed.emit(current, maximum)
	return true

func restore() -> void:
	current = maximum
	changed.emit(current, maximum)
func set_maximum(value: int) -> void:
	var previous := maximum
	maximum = maxi(1, value)
	if current > 0:
		current = clampi(current + maximum - previous, 1, maximum)
	changed.emit(current, maximum)
