extends Node3D

const LevelNavigation := preload("res://scripts/locations/level_navigation.gd")
const SNOW_SHADER := preload("res://assets/materials/storybook_snow.gdshader")
const TIMBER_SHADER := preload("res://assets/materials/storybook_timber.gdshader")
const CrownfallHall := preload("res://scripts/locations/crownfall_hall.gd")
const CrownfallCastle := preload("res://scripts/locations/crownfall_castle.gd")
const PlayBounds := preload("res://scripts/locations/play_bounds.gd")
const TIMBER_HOUSE := preload("res://scenes/locations/medieval_house_ochre.tscn")
const SLATE_HOUSE := preload("res://scenes/locations/medieval_house_slate.tscn")
const RUIN_KIT := preload("res://assets/models/forgotten_depths_modules.glb")
const SPRUCE := preload("res://assets/models/frostwood_spruce.glb")
const WINTER_FORTRESS := preload("res://assets/models/crownfall_fortress.glb")
const FIR := preload("res://scenes/locations/fir.tscn")
const LANTERN := preload("res://scenes/locations/lantern.tscn")
# frostwood_spruce.glb lost its colours on export: every material is Blender's default 0.8 grey.
const SPRUCE_COLORS := {
	"Spruce bark": Color("#4b3527"),
	"Deep spruce": Color("#1e3a31"),
	"Spruce tips": Color("#2f5845"),
	"Powder blue shadow": Color("#a3bccf"),
	"Fresh snow": Color("#eef4fa"),
}

var chapter := 1
var hall: Node3D
var ruin_meshes: Dictionary[String, Mesh] = {}
var materials: Dictionary[String, StandardMaterial3D] = {}
var timber_upright: ShaderMaterial
var timber_crossbeam: ShaderMaterial
var _spruce_materials: Dictionary[String, StandardMaterial3D] = {}

func build(map_index: int) -> void:
	chapter = map_index
	var snow: String = ["#b5cbdc", "#aecfe5", "#a0b7bf", "#a4b4c4"][chapter - 1]
	var accent: String = ["#964b32", "#416dbc", "#454e66", "#7b2035"][chapter - 1]
	materials["snow"] = _material(snow)
	materials["path"] = _material("#8fa9bb")
	materials["stone"] = _material(["#576572", "#516585", "#465460", "#454c61"][chapter - 1])
	materials["wood"] = _material("#574136")
	timber_upright = ShaderMaterial.new()
	timber_upright.shader = TIMBER_SHADER
	timber_upright.set_shader_parameter("wood_tone", materials["wood"].albedo_color)
	timber_crossbeam = timber_upright.duplicate() as ShaderMaterial
	timber_crossbeam.set_shader_parameter("grain_direction", Vector3.RIGHT)
	materials["trim"] = _material("#c3a16a")
	materials["accent"] = _material(accent)
	materials["pine"] = _material("#36534a")
	materials["ribbon"] = _material("#983e47")
	materials["fire"] = _material("#ffae56", true)
	materials["ice"] = _material("#76cbff", true)
	_lighting(Color(accent))
	_terrain()
	if chapter in [2, 3]:
		_load_ruin_kit()
	if chapter != 2:
		_winter_sky()
	for side in [-1.0, 1.0]:
		if chapter in [1, 4]:
			for z in [13.0, 3.0, -6.5]:
				_house(Vector3(side * 12.1, 0, z), -side * (1.30 + z * 0.012))
				_prop(LANTERN, Vector3(side * 6.8, 0, z + 1.35))
		for z in [-29.0, -18.0, 6.5, 16.4]:
			_prop(LANTERN, Vector3(side * 4.4, 0, z))
		wall(Vector3(side * 17.6, 1.15, -6), Vector3(0.9, 2.3, 55.8))
		wall(Vector3(side * 10.0, 1.0, 20.0), Vector3(15.3, 2.0, 0.8))
		if chapter != 4:
			wall(Vector3(side * 10.0, 1.2, -33.0), Vector3(15.3, 2.4, 0.85))
		for k in 5:
			var fir := _prop(FIR, Vector3(side * (19.4 + (k % 2) * 3.9), 0, 17.0 - k * 10.7))
			fir.rotation.y = k * 0.8
		_pylon(Vector3(side * 3.05, 0, 19.0), 2.9)
		if chapter != 4:
			_banner(Vector3(side * 4.4, 2.3, -25.5))
	box(Vector3(0, 3.0, 19.0), Vector3(6.7, 0.34, 0.65), "wood", true)
	if chapter in [1, 3]:
		wall(Vector3(0, 1.2, -33.0), Vector3(5.3, 2.4, 0.85))
		wall(Vector3(0, 1.0, 20.0), Vector3(5.3, 2.0, 0.8))

	match chapter:
		1:
			_market(Vector3(-7.9, 0, 6.2))
			_market(Vector3(8.6, 0, 7.2))
			_forge(Vector3(-9.9, 0, -4.3))
			_well(Vector3(8.3, 0, -2.0))
			_fire(Vector3(-7.7, 0, -0.7))
			_house(Vector3(12.6, 0, -13.5), -1.3)
			_ironwood_furnishings()
		2:
			_forgotten_depths()
		3:
			_frostwood()
		4:
			_fortress_approach()
			hall = CrownfallHall.new()
			hall.name = "CrownfallHall"
			add_child(hall)
			hall.build()
	_enclose()
	LevelNavigation.build(self, "settlement_%d" % chapter, AABB(Vector3(-18.2,-2,-72 if chapter == 4 else -35), Vector3(36.4,11,94 if chapter == 4 else 57)), chapter == 4)

# Seal the village along the inner faces of its walls, which also keeps the hero off the wall
# tops. The south gateway of chapters 2 and 4 and the gaps beside the kingdom's palace led
# onto terrain that ends in a drop off the map.
func _enclose() -> void:
	const SIDE := 17.15
	const SOUTH := 19.6
	if chapter != 4:
		PlayBounds.enclose(self, PackedVector2Array([Vector2(-SIDE, SOUTH), Vector2(SIDE, SOUTH), Vector2(SIDE, -32.57), Vector2(-SIDE, -32.57)]))
		return
	# The courtyard ends at the palace front (z = -29); the throne hall model is 18.34 m wide.
	const FRONT := -29.0
	const HALL := 9.2
	const APSE := -79.3
	PlayBounds.enclose(self, PackedVector2Array([
		Vector2(-SIDE, SOUTH), Vector2(SIDE, SOUTH), Vector2(SIDE, FRONT), Vector2(HALL, FRONT),
		Vector2(HALL, APSE), Vector2(-HALL, APSE), Vector2(-HALL, FRONT), Vector2(-SIDE, FRONT)]))

func _terrain_height(x: float, z: float) -> float:
	if chapter == 2:
		return 0.0
	var bank := smoothstep(5.6, 17.0, absf(x))
	var corners := smoothstep(15.0, 26.0, absf(x))
	var wind := sin(z * 0.37 + x * 0.54) * 0.22 + sin(z * 0.82 - x * 0.57) * 0.10
	var snowbank := pow(0.5 + 0.5 * sin(z * 0.32 + absf(x) * 0.20), 2.0) * 0.37
	return (wind + snowbank) * bank + corners * (0.65 + sin(z * 0.29) * 0.36)

func _terrain() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-40, 40):
		for z in range(-29 if chapter == 4 else -45, 30):
			for v in [Vector2i(x,z), Vector2i(x+1,z), Vector2i(x+1,z+1), Vector2i(x,z), Vector2i(x+1,z+1), Vector2i(x,z+1)]:
				tool.add_vertex(Vector3(v.x, _terrain_height(v.x, v.y), v.y))
	tool.generate_normals()
	var surface := MeshInstance3D.new()
	surface.mesh = tool.commit()
	var snow := ShaderMaterial.new()
	snow.shader = SNOW_SHADER
	snow.set_shader_parameter("snow", materials["snow"].albedo_color)
	snow.set_shader_parameter("winding", 0.67)
	snow.set_shader_parameter("lane_width", 3.05)
	surface.material_override = materials["stone"] if chapter == 2 else snow
	add_child(surface)
	surface.create_trimesh_collision()

func _winter_sky() -> void:
	var hills := SphereMesh.new()
	hills.radial_segments = 9
	hills.rings = 4
	for side in [-1.0, 1.0]:
		for i in 6:
			var ridge := _mesh(hills, Vector3(side * (30 + 3 * (i % 3)), -2, 22.0 - i * 13.0), "snow")
			ridge.scale = Vector3(17, 11 + (i % 3) * 4, 22)
			ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 8:
		var x := -37.0 + i * 10.7
		if chapter == 4 and absf(x) < 23.0:
			continue
		var backdrop := _mesh(hills, Vector3(x, -4.0, -55 - (i % 3) * 5.0), "stone")
		backdrop.scale = Vector3(16, 18 + (i % 3) * 5, 14)
		backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var snowflakes := CPUParticles3D.new()
	snowflakes.amount = 64
	snowflakes.lifetime = 6.0
	snowflakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	snowflakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snowflakes.emission_box_extents = Vector3(22, 3, 26)
	snowflakes.gravity = Vector3(0.36, -0.38, 0.06)
	snowflakes.direction = Vector3(0.3, -1, 0)
	snowflakes.initial_velocity_min = 0.18
	snowflakes.initial_velocity_max = 0.49
	var flake := QuadMesh.new()
	flake.size = Vector2(0.047, 0.047)
	var pale := StandardMaterial3D.new()
	pale.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.albedo_color = Color("#e6edf7")
	flake.material = pale
	snowflakes.mesh = flake
	snowflakes.position = Vector3(0, 6.0, -6.0)
	add_child(snowflakes)

func _material(html: String, emission := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(html)
	mat.roughness = 0.86
	if emission:
		mat.emission_enabled = true
		mat.emission = Color(html)
		mat.emission_energy_multiplier = 0.45
	return mat

func _lighting(accent: Color) -> void:
	var node := WorldEnvironment.new()
	var env := Environment.new()
	var horizon := Color("#a7b6cb").lerp(accent, 0.14)
	var painted_sky := ProceduralSkyMaterial.new()
	painted_sky.sky_top_color = Color("#697d9d")
	painted_sky.sky_horizon_color = horizon
	painted_sky.ground_horizon_color = horizon
	painted_sky.ground_bottom_color = Color("#758598")
	painted_sky.sun_angle_max = 0.0
	env.sky = Sky.new()
	env.sky.sky_material = painted_sky
	env.background_mode = Environment.BG_SKY
	env.background_color = horizon
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a9c5e6")
	env.ambient_light_energy = 0.53
	env.fog_enabled = true
	env.fog_light_color = env.background_color
	env.fog_density = 0.008
	node.environment = env
	add_child(node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-49, -32 + chapter * 13, 0)
	sun.light_color = Color("#ffe3c6") if chapter == 1 else Color("#d8eaff")
	sun.shadow_enabled = GameSettings.quality > 0
	sun.directional_shadow_max_distance = 36.0
	sun.light_energy = [0.83, 0.26, 0.72, 0.67][chapter - 1]
	if chapter == 2:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("#1f2233")
		env.ambient_light_energy = 0.34
		env.fog_light_color = Color("#31394d")
		env.fog_density = 0.015
	add_child(sun)

func box(at: Vector3, size: Vector3, material: String, solid := false) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var root: Node3D = StaticBody3D.new() if solid else Node3D.new()
	root.position = at
	add_child(root)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = materials[material]
	if material == "wood":
		view.material_override = timber_upright if size.y > size.x else timber_crossbeam
	if not solid:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)
	if solid:
		if material == "stone":
			root.add_to_group(&"stone_steps")
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		root.add_child(collider)
	return root

func wall(at: Vector3, size: Vector3) -> void:
	box(at, size, "stone", true)
	box(Vector3(at.x, at.y + size.y * 0.5, at.z), Vector3(size.x + 0.13, 0.16, size.z + 0.13), "snow")

func _prop(asset: PackedScene, at: Vector3) -> Node3D:
	var item := asset.instantiate() as Node3D
	item.position = at
	add_child(item, true)
	return item

func _house(at: Vector3, yaw: float) -> void:
	var use_slate := chapter == 3 or (chapter == 1 and (at.x < 0) == (at.z < 9))
	var house := _prop(SLATE_HOUSE if use_slate else TIMBER_HOUSE, at + Vector3.UP * _terrain_height(at.x, at.z))
	house.rotation.y = yaw

func _load_ruin_kit() -> void:
	var library := RUIN_KIT.instantiate()
	for module: MeshInstance3D in library.find_children("*", "MeshInstance3D", true, false):
		ruin_meshes[module.name] = module.mesh
	library.free()

func _ruin(module: String, at: Vector3, yaw := 0.0, size := Vector3.ONE, solid := false) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = module
	part.mesh = ruin_meshes[module]
	part.position = at
	part.rotation.y = yaw
	part.scale = size
	add_child(part, true)
	if solid:
		LevelNavigation.solidify(part)
	return part

func _pylon(at: Vector3, height: float) -> void:
	wall(at + Vector3.UP * height * 0.5, Vector3(0.55, height, 0.7))

func _banner(at: Vector3) -> void:
	box(at, Vector3(0.98, 1.63, 0.08), "accent")
	box(at + Vector3.DOWN * 0.70, Vector3(0.85, 0.09, 0.1), "trim")
	box(at + Vector3.UP * 0.84, Vector3(1.23, 0.09, 0.13), "wood")

func _tower(at: Vector3, height: float) -> void:
	wall(at + Vector3.UP * height * 0.5, Vector3(3.1, height, 3.1))
	wall(at + Vector3.UP * height, Vector3(3.6, 0.55, 3.6))
	for x in [-1.24, 0.0, 1.24]:
		for z in [-1.55, 1.55]:
			box(at + Vector3(x, height + 0.48, z), Vector3(0.68, 0.61, 0.54), "stone")
	_banner(at + Vector3(0, height * 0.58, 1.59))

func _market(at: Vector3) -> void:
	box(at + Vector3.UP * 0.46, Vector3(2.5, 0.92, 1.17), "wood", true)
	for x in [-1.06, 1.06]:
		box(at + Vector3(x, 1.28, 0.01), Vector3(0.12, 2.56, 0.15), "wood")
	box(at + Vector3.UP * 2.35, Vector3(2.78, 0.12, 1.88), "accent")
	for x in [-0.92, 0.0, 0.92]:
		box(at + Vector3(x, 0.99, 0), Vector3(0.36, 0.14, 0.34), "trim")

func _forge(at: Vector3) -> void:
	wall(at + Vector3.UP * 0.6, Vector3(2.5, 1.2, 1.8))
	box(at + Vector3(0, 0.73, 0.922), Vector3(1.32, 0.46, 0.09), "fire")
	box(at + Vector3(0.75, 1.82, -0.31), Vector3(0.62, 1.28, 0.64), "stone")
	box(at + Vector3(-1.8, 0.48, 0.2), Vector3(0.85, 0.22, 0.45), "stone", true)

func _well(at: Vector3) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.86
	cylinder.bottom_radius = 0.9
	cylinder.height = 0.7
	_mesh(cylinder, at + Vector3.UP * 0.35, "stone")
	# Up to the roof beam: standing on the rim put the hero's head through the roof.
	_static_bounds(at + Vector3.UP * 0.96, Vector3(1.55,1.92,1.55))
	for x in [-0.76, 0.76]:
		box(at + Vector3(x, 0.99, 0), Vector3(0.1, 1.96, 0.12), "wood")
	box(at + Vector3.UP * 1.85, Vector3(1.97, 0.16, 1.1), "wood")

func _fire(at: Vector3) -> void:
	var root := _mesh(TorusMesh.new(), at + Vector3.UP * 0.14, "stone")
	root.scale = Vector3(0.87, 0.45, 0.87)
	_static_bounds(at + Vector3.UP * 0.3, Vector3(1.3, 0.6, 1.3))
	var flame := _mesh(SphereMesh.new(), at + Vector3.UP * 0.29, "fire")
	flame.scale = Vector3(0.41, 0.63, 0.40)
	_light(at + Vector3.UP * 0.4, Color("#ffac63"), 4.5)

func _altar(at: Vector3, tone: String) -> void:
	wall(at + Vector3.UP * 0.29, Vector3(3.0, 0.58, 1.6))
	box(at + Vector3.UP * 0.63, Vector3(1.0, 0.18, 0.95), tone)

func _crystal(at: Vector3) -> void:
	_static_bounds(at + Vector3.UP * 0.37, Vector3(0.65,0.75,0.65))
	var form := PrismMesh.new()
	form.size = Vector3(0.9, 2.65, 0.7)
	var crystal := _mesh(form, at + Vector3.UP * 1.15, "ice")
	crystal.rotation.z = 0.17
	_light(at + Vector3.UP, Color("#67bafb"), 5.0)

func _ironwood_furnishings() -> void:
	for side in [-1.0, 1.0]:
		for z in [11.0, -9.0]:
			var x: float = side * 10.9
			for i in 4:
				box(Vector3(x + i * 0.65 - 0.97, 0.52, z), Vector3(0.12,1.08,0.16), "wood")
			box(Vector3(x,0.37,z), Vector3(2.20,0.11,0.22), "trim", true)
			box(Vector3(x,0.75,z), Vector3(2.20,0.14,0.18), "wood", true)
	for p in [Vector3(-9.7,0,8.9),Vector3(9.5,0,5.1),Vector3(-11.4,0,-14.2),Vector3(10.1,0,-16.7)]:
		var vessel := CylinderMesh.new()
		vessel.top_radius = 0.35
		vessel.bottom_radius = 0.39
		vessel.radial_segments = 12
		vessel.height = 0.78
		_mesh(vessel, p + Vector3.UP * 0.39, "wood")
		for y in [0.16,0.62]:
			var band := CylinderMesh.new()
			band.top_radius = 0.399
			band.bottom_radius = 0.399
			band.radial_segments = 12
			band.height = 0.055
			_mesh(band, p + Vector3.UP * y, "stone")
		_static_bounds(p + Vector3.UP * 0.4, Vector3(0.67,0.8,0.67))
		box(p + Vector3(0.83,0.23,0.22), Vector3(0.57,0.48,0.58), "trim", true)

func _forgotten_depths() -> void:
	materials["stone"].albedo_color = Color("#353544")
	for z in range(-29, 19, 3):
		for column in range(-4, 5):
			var module := "CarvedTile" if column == 0 and z % 2 == 0 else ("CornerTile" if abs(column) == 4 else "StoneTile")
			_ruin(module, Vector3(column * 3.0, -0.23, z))
		for column in range(-4, 5):
			_ruin("StoneTile", Vector3(column * 3.0, 6.3, z))
	for side in [-1.0, 1.0]:
		var yaw: float = side * -PI * 0.5
		for z in range(-29, 20, 3):
			_ruin("WallPanel", Vector3(side * 13.85, 0, z), yaw, Vector3(1.0, 1.98, 1.02), true)
		for z in [12.3, 6.4, -1.8, -10.1, -16.5, -25.7]:
			var pier := Vector3(side * 5.5, -0.03, z)
			_ruin("CarvedPier", pier, 0.0, Vector3(1.22, 1.58, 1.22), true)
			_ruin("Cornice", pier + Vector3.UP * 4.9, 0.0, Vector3(1.35, 1, 1.22))
			_ruin("Brazier", pier + Vector3(-side * 0.55, 2.55, 0.48))
			_light(pier + Vector3(-side * 1.0, 2.58, 0.50), Color("#f2a66b"), 8.1)
			_ruin("FloorBorder", Vector3(side * 4.0, -0.215, z))
		for z in [-22.5, -13.2, 4.4]:
			_ruin("WallBase", Vector3(side * 10.8, -0.15, z), yaw, Vector3(1.4, 0.75, 1.60), true)
			_crystal(Vector3(side * 10.7, 0, z + 1.5))
		_ruin("StairJamb", Vector3(side * 3.2, 0.0, -26.8), 0.0, Vector3(1.0, 2.4, 1.65), true)
		_ruin("Rail", Vector3(side * 7.4, 0.0, -27.2), PI * 0.5, Vector3(1.2, 1.55, 1.2), true)
	for x in range(-12, 13, 3):
		_ruin("WallPanel", Vector3(x, 0, -31.4), 0.0, Vector3(1.0, 1.98, 1.10), true)
	var altar := Vector3(0, 0, -27.15)
	_ruin("InsigniaDisk", altar + Vector3.DOWN * 0.04, 0.0, Vector3(1.68, 0.55, 1.68))
	_ruin("FloorMedallion", altar + Vector3.UP * 0.17, 0.0, Vector3.ONE * 2.0)
	_ruin("StoneBase", altar + Vector3(0, 0, -1.55), 0.0, Vector3(1.8, 0.72, 1.25), true)
	_ruin("DoorTrim", altar + Vector3(0, 3.5, -2.7), PI, Vector3(1.9, 2.6, 0.65)).rotation.x = PI * 0.5
	_ruin("Pendant", altar + Vector3(0, 4.28, 0.45), 0.0, Vector3.ONE * 1.3)
	for link in 5:
		_ruin("ChainLink", altar + Vector3(0, 5.21 + link * 0.17, 0.45), link * PI * 0.5)
	_ruin("Stair", altar + Vector3(0, 0.0, -2.55), PI, Vector3(1.25, 0.36, 0.62), true)
	for side in [-1.0, 1.0]:
		_ruin("InsigniaStud", altar + Vector3(side * 2.75, 0.0, 1.60))
	_altar(altar, "ice")
	for i in 7:
		var trap := box(Vector3(-2.4 + i * 0.8, 0.067, -11.7), Vector3(0.68, 0.045, 0.88), "ice")
		trap.rotation.y = PI * 0.25
	_light(Vector3(0, 1.4, -11.7), Color("#6dbbcf"), 6.1)

func _frostwood() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 18641
	for side in [-1.0, 1.0]:
		var lodges := [Vector3(side * 11.8, 0, 10.6), Vector3(side * 12.1, 0, -8.4), Vector3(side * 13.4, 0, -20.4)]
		for i in lodges.size():
			var at: Vector3 = lodges[i]
			at.z += side * (1.9 if i % 2 == 0 else -1.4)
			_house(at, -side * (1.20 + i * 0.17))
			_prop(LANTERN, Vector3(side * 8.4, 0, at.z + 1.35))
		for z in [15.2, 0.4, -14.7, -29.2]:
			var root := Vector3(side * 13.0, _terrain_height(side * 13.0, z), z)
			var spruce := _spruce(root)
			spruce.scale = Vector3.ONE * 1.7
			_solid_trunk(root, 1.7)
		for i in 20:
			var z := 22.0 - i * 2.95
			var x: float = side * rng.randf_range(16.0, 25.6)
			var root := Vector3(x, _terrain_height(x,z), z)
			var tree := _spruce(root)
			tree.scale = Vector3.ONE * rng.randf_range(1.15, 1.94)
			tree.rotation.y = rng.randf_range(0,TAU)
			_solid_trunk(root, tree.scale.y)
			if i % 3 == 0:
				var rock := SphereMesh.new()
				rock.radial_segments = 6
				rock.rings = 4
				var boulder := _mesh(rock, root + Vector3(0,0.27,1.45), "stone")
				boulder.scale = Vector3(2.9,2.0,1.9)
				_solid_hull(boulder)
		for z in [-21.8, -12.5, 3.5]:
			_crystal(Vector3(side * 4.6,0,z))
		_ruin("CarvedPier", Vector3(side * 3.9, 0, -23.7), side * 0.13, Vector3(1.1, 1.30, 1.10), true)
		_ruin("Cornice", Vector3(side * 3.9, 4.15, -23.7), 0.0, Vector3.ONE * 1.23)
	_ruin("WallBase", Vector3(0, 4.39, -23.7), 0.0, Vector3(2.99, 0.76, 1.35), true)
	for z in [-7.0, -4.0]:
		_ruin("StoneTile", Vector3(0, -0.21, z), 0.0, Vector3(1.80, 1.0, 1.0))
	_ruin("InsigniaDisk", Vector3(0, -0.05, -24.25), 0.0, Vector3(1.25, 0.36, 1.25))
	_altar(Vector3(0, 0, -23.6), "ice")

func _spruce(at: Vector3) -> Node3D:
	var tree := _prop(SPRUCE, at)
	for piece: MeshInstance3D in tree.find_children("*", "MeshInstance3D", true, false):
		for surface in piece.mesh.get_surface_count():
			var source := piece.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null or not SPRUCE_COLORS.has(source.resource_name):
				continue
			if not _spruce_materials.has(source.resource_name):
				var painted := source.duplicate() as StandardMaterial3D
				painted.albedo_color = SPRUCE_COLORS[source.resource_name]
				painted.roughness = 0.9
				_spruce_materials[source.resource_name] = painted
			piece.set_surface_override_material(surface, _spruce_materials[source.resource_name])
	return tree

func _static_bounds(at: Vector3, span: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var collider := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = span
	collider.shape = bounds
	body.add_child(collider)
	add_child(body)

# Convex collision that follows a (non-uniformly scaled) primitive such as a boulder.
func _solid_hull(view: MeshInstance3D) -> void:
	var hull := view.mesh.create_convex_shape(true, false) as ConvexPolygonShape3D
	var points := hull.points
	for i in points.size():
		points[i] = view.basis * points[i]
	hull.points = points
	var body := StaticBody3D.new()
	body.position = view.position
	var collider := CollisionShape3D.new()
	collider.shape = hull
	body.add_child(collider)
	add_child(body)

# Covers the lower branches, not just the trunk: the canopy spreads 1.2-1.4 m (unscaled)
# from 0.5 m up, and a trunk-sized collider let the hero walk deep inside the tree.
func _solid_trunk(at: Vector3, scale_factor: float) -> void:
	var body := StaticBody3D.new()
	body.position = at + Vector3.UP * 1.2 * scale_factor
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.0 * scale_factor
	shape.height = 2.4 * scale_factor
	collider.shape = shape
	body.add_child(collider)
	add_child(body)

func _fortress_approach() -> void:
	var fortress := _prop(WINTER_FORTRESS, Vector3(0, -4.50, 22.0))
	fortress.name = "WinterFortress"
	fortress.scale = Vector3.ONE * 3.4
	for section: MeshInstance3D in fortress.find_children("*", "MeshInstance3D", true, false):
		# The stone mesh is painted with vertex colours, which the glTF import leaves disabled,
		# so the whole fortress rendered plain white. The snow mesh's vertex colours are black.
		if String(section.name).begins_with("FortressStone"):
			for surface in section.mesh.get_surface_count():
				var source := section.mesh.surface_get_material(surface) as StandardMaterial3D
				if source != null:
					var painted := source.duplicate() as StandardMaterial3D
					painted.vertex_color_use_as_albedo = true
					section.set_surface_override_material(surface, painted)
		LevelNavigation.solidify(section)
	# The palace front: a gatehouse façade with towers that closes the open end of the hall.
	var castle := CrownfallCastle.new()
	castle.name = "CrownfallCastle"
	add_child(castle)
	castle.build(materials["accent"].albedo_color)
	box(Vector3(0,-0.14,-27.9), Vector3(18,0.28,3.5), "stone", true)

func _rack(at: Vector3) -> void:
	box(at + Vector3.UP * 0.45, Vector3(2.8, 0.9, 0.4), "wood")
	for x in [-0.85, 0.0, 0.85]:
		box(at + Vector3(x, 1.15, 0.24), Vector3(0.41, 0.62, 0.12), "trim")

func _mesh(geometry: Mesh, at: Vector3, tone: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	instance.material_override = materials[tone]
	instance.position = at
	add_child(instance)
	return instance

func _light(at: Vector3, tone: Color, span: float) -> void:
	var node := OmniLight3D.new()
	node.position = at
	node.light_color = tone
	node.omni_range = span
	node.light_energy = 1.3
	add_child(node)
