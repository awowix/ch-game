extends Node3D

const Interaction := preload("res://scripts/locations/interaction.gd")

var next_chapter: int
var player: CharacterBody3D
var passage_open := false
var _door: StaticBody3D
var _sign: Label3D

func _ready() -> void:
	add_to_group("roads")
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#5d4131")
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#475968")
	for x in [-2.7, 2.7]:
		_create_piece(Vector3(x, 1.65, 0), Vector3(0.56, 3.3, 0.66), stone, true)
	_create_piece(Vector3(0, 3.28, 0), Vector3(6.0, 0.51, 0.77), wood, false)
	_door = _create_piece(Vector3(0, 1.32, 0), Vector3(4.96, 2.64, 0.39), wood, true) as StaticBody3D
	for i in 8:
		var piece := _create_piece(Vector3(0.3 + i * 0.56 - 2.3, 0, 0.22), Vector3(0.06, 2.55, 0.04), stone, false)
		piece.reparent(_door)
		piece.position.y = 0.0
	_sign = Label3D.new()
	_sign.position = Vector3(0, 3.81, 0)
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.font_size = 39
	_sign.outline_size = 12
	_sign.pixel_size = 0.008
	add_child(_sign)
	_update_sign()
	Interaction.register(self, "OPEN_GATE", func() -> void: Journey.cross_road(next_chapter, player), func() -> bool: return passage_open, 2.4)

func set_open() -> void:
	passage_open = true
	_update_sign()

func _update_sign() -> void:
	if _door == null:
		return
	_door.visible = not passage_open
	_door.get_node("Shape").set_deferred("disabled", passage_open)
	_sign.text = tr(Journey.NAMES[next_chapter]) + ("  →" if passage_open else " · " + tr("LOCKED"))
	_sign.modulate = Color("#f1d299") if passage_open else Color("#b7c2cc")

func _physics_process(_delta: float) -> void:
	if not passage_open or not is_instance_valid(player) or not player.active:
		return
	var local := to_local(player.global_position)
	if absf(local.x) <= 2.25 and local.z <= -0.75 and local.z > -2.9 and local.y < 2.0:
		Journey.cross_road(next_chapter, player)

func _create_piece(at: Vector3, size: Vector3, material: StandardMaterial3D, solid: bool) -> Node3D:
	var node: Node3D = StaticBody3D.new() if solid else Node3D.new()
	node.position = at
	add_child(node)
	var geometry := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	geometry.mesh = box
	geometry.material_override = material
	node.add_child(geometry)
	if solid:
		var shape := CollisionShape3D.new()
		shape.name = "Shape"
		var bounds := BoxShape3D.new()
		bounds.size = size
		shape.shape = bounds
		node.add_child(shape)
	return node
