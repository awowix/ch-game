extends Node

const Progress := preload("res://scripts/locations/camp_progress.gd")
const SCENES := [
	"res://scenes/locations/camp.tscn",
	"res://scenes/locations/warrior_village.tscn",
	"res://scenes/locations/mage_village.tscn",
	"res://scenes/locations/watch_village.tscn",
	"res://scenes/locations/kingdom.tscn",
]
const NAMES := ["Снежный Порог", "Поселение воинов", "Поселение магов", "Поселение стражей", "Королевство Щелкунчика"]
const FACTIONS := ["Воины", "Маги", "Стражи"]

var progress := Progress.new()
var traveling := false

func _ready() -> void:
	progress.load_progress()

func continue_game() -> Error:
	return get_tree().change_scene_to_file(SCENES[progress.chapter])

func cross_road(chapter: int, player: CharacterBody3D) -> void:
	if traveling or chapter != progress.chapter + 1 or chapter >= SCENES.size():
		return
	if not ResourceLoader.exists(SCENES[chapter]) or not progress.enter_chapter(chapter):
		return
	traveling = true
	player.set_controls_captured(false)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var veil := ColorRect.new()
	veil.color = Color(0.035, 0.06, 0.10, 0.0)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(veil)
	await veil.create_tween().tween_property(veil, "color:a", 1.0, 0.25).finished
	var error := get_tree().change_scene_to_file(SCENES[chapter])
	if error == OK:
		await get_tree().scene_changed
	else:
		progress.enter_chapter(chapter - 1)
		if is_instance_valid(player):
			player.set_controls_captured(true)
	await veil.create_tween().tween_property(veil, "color:a", 0.0, 0.35).finished
	layer.queue_free()
	traveling = false
