extends Node

const Progress := preload("res://scripts/locations/camp_progress.gd")
const SCENES := [
	"res://scenes/locations/camp.tscn",
	"res://scenes/locations/warrior_village.tscn",
	"res://scenes/locations/mage_village.tscn",
	"res://scenes/locations/watch_village.tscn",
	"res://scenes/locations/kingdom.tscn",
]
const ROUTE_SCENE := "res://scenes/locations/winter_road.tscn"
const ROUTES := ["FOREST_ROAD", "MOUNTAIN_ROAD", "VALLEY_ROAD", "ROYAL_ROAD"]
const NAMES := ["Снежный Порог", "Поселение воинов", "Поселение магов", "Поселение стражей", "Королевство Щелкунчика"]
const FACTIONS := ["Воины", "Маги", "Стражи"]

var progress := Progress.new()
var traveling := false
var _autosave := 0.0

func _ready() -> void:
	progress.load_progress()

func has_save_file() -> bool:
	return FileAccess.file_exists(Progress.SAVE_PATH)

func new_game() -> Error:
	var fresh := Progress.new()
	if not fresh.save():
		return ERR_CANT_CREATE
	progress = fresh
	get_tree().paused = false
	return get_tree().change_scene_to_file(SCENES[0])

func main_menu() -> void:
	GameSettings.flush()
	save_current()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")

func continue_game() -> Error:
	return get_tree().change_scene_to_file(ROUTE_SCENE if progress.route >= 0 else SCENES[progress.chapter]) if progress.valid else ERR_FILE_NOT_FOUND

func cross_road(chapter: int, player: CharacterBody3D) -> void:
	if traveling or chapter < 0 or chapter >= SCENES.size():
		return
	if progress.route >= 0:
		var edge := progress.route
		if chapter not in [edge, edge + 1]:
			return
		_cross(SCENES[chapter], chapter, -1, chapter == edge, player)
	elif absi(chapter - progress.chapter) == 1:
		_cross(ROUTE_SCENE, progress.chapter, mini(chapter, progress.chapter), chapter < progress.chapter, player)

func _cross(scene: String, chapter: int, route: int, north: bool, player: CharacterBody3D) -> void:
	if not ResourceLoader.exists(scene):
		return
	var old_chapter := progress.chapter
	var old_route := progress.route
	var old_north := progress.arrival_from_north
	var hp: int = player.health.current
	if not progress.enter_chapter(chapter, route, north):
		return
	progress.saved_hp = hp
	progress.save()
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
	var error := get_tree().change_scene_to_file(scene)
	if error == OK:
		await get_tree().scene_changed
	else:
		progress.enter_chapter(old_chapter, old_route, old_north)
		if is_instance_valid(player):
			player.set_controls_captured(true)
	await veil.create_tween().tween_property(veil, "color:a", 0.0, 0.35).finished
	layer.queue_free()
	traveling = false

func _process(delta: float) -> void:
	if traveling or get_tree().get_first_node_in_group("hero") == null:
		return
	if not progress.throne_claimed:
		progress.seconds += delta
	_autosave += delta
	if _autosave >= 8.0:
		_autosave = 0.0
		save_current()

func save_current() -> void:
	if not progress.valid or traveling:
		return
	var hero := get_tree().get_first_node_in_group("hero") as CharacterBody3D
	if is_instance_valid(hero) and hero.active and hero.is_on_floor():
		progress.saved_position = hero.global_position
		progress.saved_hp = hero.health.current
	progress.save()

func restore_player(hero: CharacterBody3D) -> void:
	if progress.saved_position.is_finite():
		hero.global_position = progress.saved_position
		hero.reset_physics_interpolation()
	if progress.saved_hp > 0:
		hero.health.current = clampi(progress.saved_hp, 1, hero.health.maximum)
		hero.health.changed.emit(hero.health.current, hero.health.maximum)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_current()
