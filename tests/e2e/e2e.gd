extends Node
## End-to-end run of RAT KING in a real window: menu, intro, the whole camp tutorial, a guard fight,
## a village with followers, and a look at every location. It presses the game's own keys and mouse
## buttons, checks the results and saves a screenshot at each step.
##
##   godot --path . --resolution 1280x720 res://tests/e2e/e2e.tscn -- --out=C:/some/folder
##
## It starts a new campaign, which overwrites the save in user://. Back the save up first.

const Driver := preload("res://tests/e2e/e2e_driver.gd")

func _ready() -> void:
	var driver := Driver.new()
	driver.name = "E2EDriver"
	get_tree().root.add_child.call_deferred(driver)
