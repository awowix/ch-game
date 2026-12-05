extends Node3D

const SNOW_SHADER := preload("res://assets/materials/storybook_snow.gdshader")
const COTTAGE := preload("res://scenes/locations/cottage.tscn")
const FIR := preload("res://scenes/locations/fir.tscn")
const LANTERN := preload("res://scenes/locations/lantern.tscn")

var chapter := 1
var gate_name := ""
var obstacles: Array[Rect2] = []
var materials: Dictionary[String, StandardMaterial3D] = {}

func build(map_index: int) -> void:
	chapter = map_index
	var snow: String = ["#b5cbdc", "#aecfe5", "#a3bcca", "#b0c0d2"][chapter - 1]
	var accent: String = ["#964b32", "#416dbc", "#454e66", "#7b2035"][chapter - 1]
	materials["snow"] = _material(snow)
	materials["path"] = _material("#8fa9bb")
	materials["stone"] = _material(["#576572", "#516585", "#465460", "#454c61"][chapter - 1])
	materials["wood"] = _material("#574136")
	materials["trim"] = _material("#c3a16a")
	materials["accent"] = _material(accent)
	materials["pine"] = _material("#36534a")
	materials["ribbon"] = _material("#983e47")
	materials["fire"] = _material("#ffae56", true)
	materials["ice"] = _material("#76cbff", true)
	_lighting(Color(accent))
	_terrain()
	_winter_sky()
	for side in [-1.0, 1.0]:
		for z in [13.0, 3.0, -6.5]:
			_house(Vector3(side * 12.1, 0, z), -side * (1.30 + z * 0.012))
			_prop(LANTERN, Vector3(side * 6.8, 0, z + 1.35))
		for z in [-29.0, -18.0, 6.5, 16.4]:
			_prop(LANTERN, Vector3(side * 4.4, 0, z))
		wall(Vector3(side * 17.6, 1.15, -6), Vector3(0.9, 2.3, 55.8))
		wall(Vector3(side * 10.0, 1.0, 20.0), Vector3(15.3, 2.0, 0.8))
		wall(Vector3(side * 10.0, 1.2, -33.0), Vector3(15.3, 2.4, 0.85))
		for k in 5:
			var fir := _prop(FIR, Vector3(side * (19.4 + (k % 2) * 3.9), 0, 17.0 - k * 10.7))
			fir.rotation.y = k * 0.8
		_pylon(Vector3(side * 3.05, 0, 19.0), 2.9)
		_banner(Vector3(side * 4.4, 2.3, -25.5))
	box(Vector3(0, 3.0, 19.0), Vector3(6.7, 0.34, 0.65), "wood", true, false)

	match chapter:
		1:
			_market(Vector3(-7.9, 0, 6.2))
			_market(Vector3(8.6, 0, 7.2))
			_forge(Vector3(-9.9, 0, -4.3))
			_well(Vector3(8.3, 0, -2.0))
			_fire(Vector3(-7.7, 0, -0.7))
			_house(Vector3(12.6, 0, -13.5), -1.3)
		2:
			_altar(Vector3(0, 0, -22.5), "ice")
			for v in [Vector3(-6.8,0,-2), Vector3(8,0,-3), Vector3(-7,0,-21), Vector3(7,0,-24), Vector3(9,0,10)]:
				_crystal(v)
			_marker_arch(Vector3(0,0,-11), "ice")
		3:
			for v in [Vector3(-13,0,-23),Vector3(13,0,-23),Vector3(-14,0,16),Vector3(14,0,16)]:
				_tower(v, 5.3)
			_house(Vector3(-12.3, 0, -17), 1.33)
			_house(Vector3(12.3, 0, -17), -1.33)
			_rack(Vector3(8, 0, -9))
			_fire(Vector3(-7, 0, -9))
			_altar(Vector3(0, 0, -22.5), "trim")
		4:
			wall(Vector3(0,1.25,-33), Vector3(6.0,2.5,0.85))
			for v in [Vector3(-13,0,-22),Vector3(13,0,-22),Vector3(-7.1,0,-30),Vector3(7.1,0,-30)]:
				_tower(v, 7.0)
			_marker_arch(Vector3(0,0,-15.0), "accent")
			box(Vector3(0, 0.035, -24), Vector3(3.6, 0.06, 17.7), "accent")
			_throne_hall()
			for x in [-8.0, 8.0]:
				_banner(Vector3(x, 3.85, -29))
				_banner(Vector3(x, 2.35, -18))
	_build_navigation()

func _terrain_height(x: float, z: float) -> float:
	var bank := smoothstep(5.6, 17.0, absf(x))
	var corners := smoothstep(15.0, 26.0, absf(x))
	return (sin(x * 0.53 + z * 0.24) * 0.25 + sin(z * 0.46 - x * 0.19) * 0.20) * bank + corners * (0.65 + sin(z * 0.29) * 0.36)

func _terrain() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-40, 40):
		for z in range(-45, 30):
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
	surface.material_override = snow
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
		var backdrop := _mesh(hills, Vector3(-37 + i * 10.7, -4.0, -55 - (i % 3) * 5.0), "stone")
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
	sun.light_energy = 0.96
	add_child(sun)

func box(at: Vector3, size: Vector3, material: String, solid := false, nav_block := true) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var root: Node3D = StaticBody3D.new() if solid else Node3D.new()
	root.position = at
	add_child(root)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = materials[material]
	if not solid:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)
	if solid:
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		root.add_child(collider)
		if nav_block:
			obstacles.append(Rect2(Vector2(at.x - size.x * 0.5, at.z - size.z * 0.5), Vector2(size.x, size.z)).grow(0.55))
	return root

func wall(at: Vector3, size: Vector3) -> void:
	box(at, size, "stone", true)
	box(Vector3(at.x, at.y + size.y * 0.5, at.z), Vector3(size.x + 0.13, 0.16, size.z + 0.13), "snow")

func _prop(asset: PackedScene, at: Vector3) -> Node3D:
	var item := asset.instantiate() as Node3D
	item.position = at
	add_child(item)
	return item

func _house(at: Vector3, yaw: float) -> void:
	var h := _prop(COTTAGE, at + Vector3.UP * _terrain_height(at.x, at.z))
	h.rotation.y = yaw
	var variant := "frosthaven_roof_module" if chapter == 2 else "ironwood_roof_module"
	var roof := _optional_model(variant, h)
	if is_instance_valid(roof):
		roof.position = Vector3(0, 2.86, 0)
		roof.scale = Vector3(2.64, 2.38, 5.35)
	var bay := _optional_model("storybook_window_module", h)
	if is_instance_valid(bay):
		bay.position = Vector3(1.30 if at.z > 0 else -1.22, 1.05, 1.75)
		bay.rotation.y = -PI * 0.5
		bay.scale = Vector3.ONE * 1.45
	var wreath := MeshInstance3D.new()
	var needles := TorusMesh.new()
	needles.inner_radius = 0.21
	needles.outer_radius = 0.31
	needles.rings = 12
	needles.ring_segments = 8
	wreath.mesh = needles
	wreath.material_override = materials["pine"]
	wreath.position = Vector3(0, 1.96, 1.80)
	wreath.rotation.x = PI * 0.5
	wreath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(wreath)
	var bow := MeshInstance3D.new()
	var knot := BoxMesh.new()
	knot.size = Vector3(0.23, 0.075, 0.051)
	bow.mesh = knot
	bow.material_override = materials["ribbon"]
	bow.position = wreath.position + Vector3(0, -0.22, 0.03)
	bow.rotation.z = 0.21
	bow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(bow)
	var chimney := box(at + Vector3(0.85, 3.68, -0.60), Vector3(0.54, 1.18, 0.58), "stone")
	chimney.rotation.y = yaw
	_chimney_smoke(chimney)
	for x in [-0.82, 0.0, 0.82]:
		var sparkle := _mesh(SphereMesh.new(), at + Vector3(x, 1.84 + absf(x) * 0.11, 1.76), "fire")
		sparkle.scale = Vector3.ONE * 0.075
	obstacles.append(Rect2(Vector2(at.x, at.z) - Vector2(3.1, 3.1), Vector2(6.2, 6.2)))

func _optional_model(name: String, host: Node3D) -> Node3D:
	var path := "res://assets/models/%s.glb" % name
	if not ResourceLoader.exists(path):
		return null
	var asset := load(path) as PackedScene
	if asset == null:
		return null
	var item := asset.instantiate() as Node3D
	host.add_child(item)
	return item

func _chimney_smoke(host: Node3D) -> void:
	var smoke := CPUParticles3D.new()
	smoke.amount = 5
	smoke.lifetime = 3.2
	smoke.position.y = 0.66
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.direction = Vector3(0.26, 1, 0)
	smoke.initial_velocity_min = 0.58
	smoke.initial_velocity_max = 0.83
	smoke.gravity = Vector3(0.10, 0.04, 0)
	smoke.color_ramp = Gradient.new()
	smoke.color_ramp.colors = PackedColorArray([Color(0.79, 0.79, 0.81, 0.35), Color(0.81, 0.83, 0.86, 0.0)])
	var puff := SphereMesh.new()
	puff.radius = 0.17
	puff.height = 0.29
	puff.radial_segments = 7
	puff.rings = 4
	var white := StandardMaterial3D.new()
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.vertex_color_use_as_albedo = true
	puff.material = white
	smoke.mesh = puff
	host.add_child(smoke)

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
	for x in [-0.76, 0.76]:
		box(at + Vector3(x, 0.99, 0), Vector3(0.1, 1.96, 0.12), "wood")
	box(at + Vector3.UP * 1.85, Vector3(1.97, 0.16, 1.1), "wood")

func _fire(at: Vector3) -> void:
	var root := _mesh(TorusMesh.new(), at + Vector3.UP * 0.14, "stone")
	root.scale = Vector3(0.87, 0.45, 0.87)
	var flame := _mesh(SphereMesh.new(), at + Vector3.UP * 0.29, "fire")
	flame.scale = Vector3(0.41, 0.63, 0.40)
	_light(at + Vector3.UP * 0.4, Color("#ffac63"), 4.5)

func _altar(at: Vector3, tone: String) -> void:
	wall(at + Vector3.UP * 0.29, Vector3(3.0, 0.58, 1.6))
	box(at + Vector3.UP * 0.63, Vector3(1.0, 0.18, 0.95), tone)

func _crystal(at: Vector3) -> void:
	var form := PrismMesh.new()
	form.size = Vector3(0.9, 2.65, 0.7)
	var crystal := _mesh(form, at + Vector3.UP * 1.15, "ice")
	crystal.rotation.z = 0.17
	_light(at + Vector3.UP, Color("#67bafb"), 5.0)

func _throne_hall() -> void:
	var throne := Vector3(0, 0, -31)
	box(throne + Vector3.UP * 0.17, Vector3(6.0,0.34,1.85), "stone", true)
	box(throne + Vector3(0,0.60,-0.25), Vector3(1.65,0.54,0.92), "accent")
	box(throne + Vector3(0,1.43,-0.71), Vector3(1.94,2.10,0.38), "wood")
	box(throne + Vector3(0,1.57,-0.49), Vector3(1.49,1.69,0.13), "accent")
	box(throne + Vector3(0,2.49,-0.72), Vector3(1.93,0.13,0.46), "trim")
	for side in [-1.0, 1.0]:
		box(throne + Vector3(side * 0.86,0.86,-0.23), Vector3(0.22,0.48,0.94), "trim")
		for z in [-21.0,-27.0,-31.1]:
			wall(Vector3(side * 9.7, 3.25, z), Vector3(0.82,6.5,0.82))
		box(Vector3(side * 9.4,6.47,-26.2), Vector3(1.3,0.45,12.6), "wood")
	for z in [-21.0,-26.9,-31.0]:
		box(Vector3(0,6.58,z), Vector3(20.5,0.43,0.69), "wood")

	for side in [-1.0, 1.0]:
		for z in [-23.0, -27.5, -31.8]:
			var shelf := Vector3(side * 7.2, 1.25, z)
			box(shelf, Vector3(0.70, 0.16, 0.61), "trim")
			for i in 3:
				var candle := shelf + Vector3(-0.20 + 0.2 * i, 0.23 + 0.12 * (i % 2), 0)
				box(candle, Vector3(0.095, 0.34 + 0.08 * (i % 2), 0.10), "snow")
				var flame := _mesh(SphereMesh.new(), candle + Vector3.UP * 0.23, "fire")
				flame.scale = Vector3(0.070, 0.13, 0.07)
		box(Vector3(side * 5.2, 3.05, -32.56), Vector3(1.15, 3.1, 0.14), "ice")
		for y in [2.1, 3.0, 3.95]:
			box(Vector3(side * 5.2, y, -32.44), Vector3(1.2, 0.08, 0.11), "trim")
	_light(Vector3(0, 4.0, -30.4), Color("#ffbd72"), 9.5)
	var brass := TorusMesh.new()
	brass.inner_radius = 0.74
	brass.outer_radius = 0.83
	_mesh(brass, Vector3(0, 4.65, -25.8), "trim")
	for i in 6:
		var spoke := Vector3(cos(i * TAU / 6.0), 0, sin(i * TAU / 6.0))
		box(Vector3(0, 4.82, -25.8) + spoke * 0.78, Vector3(0.08, 0.37, 0.08), "fire")

func _marker_arch(at: Vector3, tone: String) -> void:
	for x in [-5.1, 5.1]:
		wall(at + Vector3(x, 2.45, 0), Vector3(0.9, 4.9, 0.9))
	box(at + Vector3.UP * 4.95, Vector3(11.5, 0.5, 0.83), tone)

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

func _build_navigation() -> void:
	var region := NavigationRegion3D.new()
	region.name = "RoadNavigation"
	var surface := NavigationMesh.new()
	var vertices := PackedVector3Array()
	const WIDTH := 33
	const ROWS := 52
	for j in ROWS:
		for i in WIDTH:
			vertices.append(Vector3(i - 16, _terrain_height(i - 16, j - 32), j - 32))
	surface.vertices = vertices
	for j in ROWS - 1:
		for i in WIDTH - 1:
			var center := Vector2(i - 15.5, j - 31.5)
			var blocked := false
			for obstacle in obstacles:
				if obstacle.has_point(center):
					blocked = true
					break
			if not blocked:
				var v := j * WIDTH + i
				surface.add_polygon(PackedInt32Array([v, v + 1, v + WIDTH + 1, v + WIDTH]))
	region.navigation_mesh = surface
	add_child(region)
