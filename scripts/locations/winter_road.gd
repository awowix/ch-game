extends Node3D

const Hero := preload("res://scenes/characters/player.tscn")
const Hud := preload("res://scenes/ui/camp_hud.tscn")
const Overlay := preload("res://scripts/ui/journey_overlay.gd")
const Road := preload("res://scripts/locations/road_exit.gd")
const Interaction := preload("res://scripts/locations/interaction.gd")
const Chest := preload("res://scripts/locations/supply_chest.gd")
const Fir := preload("res://scenes/locations/fir.tscn")
const Opponent := preload("res://scenes/characters/guard.tscn")
const Resident := preload("res://scripts/characters/resident.gd")
const World := preload("res://scripts/locations/settlement_world.gd")
const Snow := preload("res://assets/materials/storybook_snow.gdshader")

var edge := 0
var player: CharacterBody3D
var hud: CanvasLayer
var overlay: CanvasLayer
var checkpoint := Vector3.ZERO
var _patrol: CharacterBody3D
var _escorts: Array[CharacterBody3D] = []

func _ready() -> void:
	edge = clampi(Journey.progress.route, 0, 3)
	var landscape := World.new()
	landscape.chapter = edge + 1
	add_child(landscape)
	landscape._lighting([Color("#48615b"), Color("#687c93"), Color("#675c7d"), Color("#82483d")][edge])
	_surface()
	_scenery(landscape)
	_road_boundaries()
	player = Hero.instantiate() as CharacterBody3D
	var entry := Vector3(0, 0, -43.8 if Journey.progress.arrival_from_north else 27.2)
	checkpoint = _ground(entry, 0.10)
	player.position = checkpoint
	add_child(player)
	if Journey.progress.arrival_from_north:
		player.orbit.rotation.y = PI
	hud = Hud.instantiate() as CanvasLayer
	add_child(hud)
	overlay = Overlay.new()
	overlay.player = player
	overlay.chapter = edge
	add_child(overlay)
	player.health.changed.connect(hud.set_health)
	player.health.depleted.connect(func() -> void: hud.show_result("DEFEAT", "Respawn · Вернуться к контрольной точке", "Respawn"))
	hud.respawn_requested.connect(_respawn)
	hud.guide_toggled.connect(func(open: bool) -> void:
		player.set_controls_captured(not open)
		get_tree().paused = open)
	player.set_crown_rank(Journey.progress.shards.size())
	Journey.restore_player(player)
	_exit_gate(edge, 30.0, PI)
	_exit_gate(edge + 1, -47.0, 0.0)
	hud.set_objective("ROAD_FORWARD")
	overlay.set_destination(Vector3(0, 0, -47))
	var chest := Chest.new()
	chest.id = "road_%d" % edge
	chest.player = player
	chest.hud = hud
	chest.position = _ground(Vector3(8.2 if edge % 2 == 0 else -8.2, 0, -16.0))
	add_child(chest)
	if edge == 0:
		_toy()
	elif not Journey.progress.collections.has("patrol_%d" % edge):
		_patrol = Opponent.instantiate()
		_patrol.position = _ground(Vector3(-6.7, 0, -6), 0.05)
		_patrol.target = player
		_patrol.ranged = edge == 2
		if _patrol.ranged:
			_patrol.get_node("Visual/Warrior").carries_sword = false
		_patrol.get_node("Health").maximum = 44 + edge * 4
		_patrol.defeated.connect(func() -> void: Journey.progress.collect("patrol_%d" % edge, "", 0))
		add_child(_patrol)
	for i in Journey.progress.shards.size():
		var resident := Resident.new()
		resident.position = checkpoint + Vector3(float(i - 1) * 1.5, 0.05, 1.5)
		resident.player = player
		resident.role = ["warrior", "mage", "watch"][i]
		resident.display_name = ["Воин Яр", "Маг Лисса", "Дозорный Орех"][i]
		resident.uniform = [Color("#9fa76c"), Color("#769ddf"), Color("#a1adbe")][i]
		resident.allied = true
		resident.army_enabled = true
		resident.formation = Vector3(float(i - 1) * 1.6, 0, 2.3)
		add_child(resident)
		_escorts.append(resident)

func _exit_gate(destination: int, z: float, yaw: float) -> void:
	var road := Road.new()
	road.position = _ground(Vector3(0, 0, z))
	road.rotation.y = yaw
	road.next_chapter = destination
	road.player = player
	add_child(road)
	road.set_open()

func _road_boundaries() -> void:
	for side in [-1.0, 1.0]:
		_boundary(Vector3(side * 20.0, 2.6, -9), Vector3(0.75, 8, 77))
	for z in [-50.0, 32.0]:
		_boundary(Vector3(0, 2.3, z), Vector3(41, 8, 0.55))

func _boundary(at: Vector3, bounds: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bounds
	collision.shape = box
	body.add_child(collision)
	add_child(body)

func _ground(at: Vector3, lift := 0.0) -> Vector3:
	var valley := 3.0 * sin((at.z + 6.0) * 0.12)
	var bank := smoothstep(3.2, 14.8, absf(at.x - valley))
	var ripple := sin(at.z * 0.16 + edge) * cos(at.x * 0.24 - edge) * 0.42
	var hill := 1.1 + 0.68 * sin(at.z * 0.095 + absf(at.x) * 0.27 + edge)
	var blend := smoothstep(0.0, 8.0, minf(30.0 - at.z, at.z + 47.0))
	return Vector3(at.x, (ripple + hill * bank) * blend + lift, at.z)

func _surface() -> void:
	const WIDTH := 45
	const ROWS := 86
	var points := PackedVector3Array()
	for z in ROWS:
		for x in WIDTH:
			points.push_back(_ground(Vector3(x - 22, 0, z - 51)))
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var navigation := NavigationMesh.new()
	navigation.vertices = points
	for z in ROWS - 1:
		for x in WIDTH - 1:
			var a := z * WIDTH + x
			var b := a + 1
			var c := a + WIDTH
			var d := c + 1
			for index in [a, b, d, a, d, c]:
				mesh.add_vertex(points[index])
			if x > 9 and x < 34:
				navigation.add_polygon(PackedInt32Array([a, b, d, c]))
	mesh.generate_normals()
	var surface := MeshInstance3D.new()
	surface.mesh = mesh.commit()
	var snow := ShaderMaterial.new()
	snow.shader = Snow
	snow.set_shader_parameter("snow", [Color("#c7d9dc"), Color("#b5c8db"), Color("#c3d9e4"), Color("#e2d7ca")][edge])
	surface.material_override = snow
	add_child(surface)
	surface.create_trimesh_collision()
	var region := NavigationRegion3D.new()
	region.navigation_mesh = navigation
	add_child(region)

func _scenery(world: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 102 + edge
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#536675")
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color("#cbdbe5")
	var forest: Array[Transform3D] = []
	for side in [-1.0, 1.0]:
		for i in 16:
			var z := 29.0 - i * 5.0
			var x: float = side * rng.randf_range(11.0, 17.5)
			var height := rng.randf_range(0.73, 1.18) if edge != 1 else rng.randf_range(0.46, 0.8)
			var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * height)
			forest.append(Transform3D(basis, _ground(Vector3(x, 0, z))))
			if i % 2 == 0:
				_rock(_ground(Vector3(side * rng.randf_range(16, 20), 0, z), 0.25), Vector3(3.2, 2.6, 3.5) * rng.randf_range(0.7, 1.7), stone)
		for i in 8:
			_rock(Vector3(side * (25.0 + i % 3 * 4.0), 1.2, 40.0 - i * 13.0), Vector3(17, 11 + i % 4 * 4.0, 17), stone)
	_batch_forest(forest)
	var wood: StandardMaterial3D = world._material("#604938")
	for i in 8:
		var plank := _rock(_ground(Vector3(-1.4, 0, -27 + i * 0.57), 0.05), Vector3(4.5, 0.13, 0.56), wood, true)
		plank.rotation.y = 0.035 if i % 2 == 0 else -0.035
	for i in 4:
		_rock(_ground(Vector3(8.5, 0, -16.8 + i * 0.9), 0.19), Vector3(1.0, 0.60, 1.25), snow)

func _batch_forest(transforms: Array[Transform3D]) -> void:
	var fir := Fir.instantiate()
	for section: MeshInstance3D in fir.get_children():
		var forest := MultiMesh.new()
		forest.transform_format = MultiMesh.TRANSFORM_3D
		forest.mesh = section.mesh
		forest.instance_count = transforms.size()
		for i in transforms.size():
			forest.set_instance_transform(i, transforms[i] * section.transform)
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = forest
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
	fir.free()

func _rock(at: Vector3, bounds: Vector3, material: Material, plank := false) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var mesh: PrimitiveMesh = BoxMesh.new() if plank else SphereMesh.new()
	if plank:
		mesh.size = bounds
	else:
		mesh.radial_segments = 7
		mesh.rings = 4
		item.scale = bounds
	item.mesh = mesh
	item.material_override = material
	item.position = at
	add_child(item)
	return item

func _toy() -> void:
	if Journey.progress.collections.has("lost_toy"):
		return
	var toy := _rock(_ground(Vector3(-5.7, 0, -9), 0.32), Vector3(0.37, 0.35, 0.64), _toy_material())
	for side in [-1.0, 1.0]:
		var ear := _rock(toy.position + Vector3(side * 0.13, 0.15, 0.17), Vector3(0.13, 0.16, 0.09), _toy_material())
		ear.reparent(toy)
	Interaction.register(toy, "LOST_TOY", func() -> void:
		if Journey.progress.collect("lost_toy", "", 0):
			toy.hide()
			hud.show_power_notice("TOY_FOUND"), Callable(), 2.4)

func _toy_material() -> StandardMaterial3D:
	var color := StandardMaterial3D.new()
	color.albedo_color = Color("#8c5143")
	return color

func _respawn() -> void:
	hud.hide_result()
	if is_instance_valid(_patrol):
		_patrol.reset_to_home()
	player.respawn_at(checkpoint)
	for i in _escorts.size():
		_escorts[i].reset_formation(checkpoint + Vector3(float(i - 1) * 1.5, 0.05, 1.5))
