extends Node3D

## The outside of Crownfall palace. The throne-hall model is an interior with an open end,
## so from the courtyard the kingdom looked like an arch in front of a bare vault. This
## builds a gatehouse façade that closes that end, a gate tower with a spire, round towers
## with conical roofs, curtain walls, banners and lit windows.

const STONE := preload("res://assets/materials/castle_stone.gdshader")
const GLASS := preload("res://assets/materials/stained_glass.gdshader")
const LevelNavigation := preload("res://scripts/locations/level_navigation.gd")

# The façade stands just in front of the hall model, whose open end is at z = -28.41.
const FRONT := -27.3
const BACK := -28.5
# Tall enough to hide the hall's barrel vault (27.2 m) from anywhere in the courtyard.
const TOP := 28.0
const HALF := 9.8
# The gate: a round arch over an upright opening, in line with the hall's carpet.
const GATE_HALF := 3.2
const GATE_SPRING := 5.2

var _stone: ShaderMaterial
var _trim: ShaderMaterial
var _roof: ShaderMaterial
var _towers: Dictionary[float, ShaderMaterial] = {}
var _gold: StandardMaterial3D
var _cloth: StandardMaterial3D
var _glow: StandardMaterial3D
var _rose: ShaderMaterial
var _slit: StandardMaterial3D
var _flame: StandardMaterial3D

## Height of the gate's opening at x; used for the palace doors as well.
static func arch_height(x: float) -> float:
	return GATE_SPRING + sqrt(maxf(GATE_HALF * GATE_HALF - x * x, 0.0))

func build(accent: Color) -> void:
	_materials(accent)
	_facade()
	_gate_frame()
	_gate_tower()
	_rose_window(Vector3(0, 16.4, FRONT))
	for side in [-1.0, 1.0]:
		_buttress(side * (GATE_HALF + 1.25))
		_lancet(Vector3(side * 6.7, 15.6, FRONT))
		_banner(Vector3(side * 6.7, 10.6, FRONT))
		_sconce(Vector3(side * (GATE_HALF + 1.25), 3.7, FRONT + 0.8))
		_tower(Vector3(side * 12.0, 0, -27.6), 2.9, 31.0, 9.8)
		_curtain(side, 14.4, 21.4, 12.5)
		_tower(Vector3(side * 22.4, -1.0, -27.6), 2.3, 18.0, 7.0)

func _materials(accent: Color) -> void:
	_stone = _masonry(Color("#97958f"), Color("#64656b"), Color("#3c3c42"), 1.15, 0.58)
	_trim = _masonry(Color("#cbbfa6"), Color("#9c907c"), Color("#615a4f"), 0.72, 0.46)
	_roof = _masonry(accent.darkened(0.12), accent.darkened(0.45), accent.darkened(0.72), 0.52, 0.30)
	_roof.set_shader_parameter("snow_cover", 0.0)
	_gold = StandardMaterial3D.new()
	_gold.albedo_color = Color("#d9a64a")
	_gold.metallic = 0.75
	_gold.roughness = 0.34
	_cloth = StandardMaterial3D.new()
	_cloth.albedo_color = accent
	_cloth.roughness = 0.95
	_glow = StandardMaterial3D.new()
	_glow.albedo_color = Color("#ffcf86")
	_glow.emission_enabled = true
	_glow.emission = Color("#ff9e45")
	_glow.emission_energy_multiplier = 1.5
	_rose = ShaderMaterial.new()
	_rose.shader = GLASS
	_slit = StandardMaterial3D.new()
	_slit.albedo_color = Color("#15131a")
	_slit.roughness = 1.0
	_flame = StandardMaterial3D.new()
	_flame.albedo_color = Color("#ffc46b")
	_flame.emission_enabled = true
	_flame.emission = Color("#ff8a2e")
	_flame.emission_energy_multiplier = 3.2
	_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _masonry(light: Color, dark: Color, joint: Color, width: float, height: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = STONE
	material.set_shader_parameter("stone_light", light)
	material.set_shader_parameter("stone_dark", dark)
	material.set_shader_parameter("mortar", joint)
	material.set_shader_parameter("block_width", width)
	material.set_shader_parameter("block_height", height)
	return material

func _tower_stone(radius: float) -> ShaderMaterial:
	if not _towers.has(radius):
		var material := _stone.duplicate() as ShaderMaterial
		material.set_shader_parameter("tower_radius", radius)
		_towers[radius] = material
	return _towers[radius]

# --- Façade -------------------------------------------------------------------------

func _facade() -> void:
	var depth := FRONT - BACK
	var middle := (FRONT + BACK) * 0.5
	for side in [-1.0, 1.0]:
		var width := HALF - GATE_HALF
		_block(Vector3(side * (GATE_HALF + width * 0.5), TOP * 0.5, middle), Vector3(width, TOP, depth), _stone, true)
		# Plinth along the foot of the wall.
		_block(Vector3(side * (GATE_HALF + 3.6), 0.5, middle + 0.2), Vector3(7.2, 1.0, depth + 0.4), _trim, true)
	_arch_infill()
	# String courses and the corbelled parapet at the top.
	for y in [12.0, 21.6]:
		_block(Vector3(0, y, FRONT + 0.12), Vector3(HALF * 2.0 + 0.3, 0.36, 0.5), _trim)
	_block(Vector3(0, TOP + 0.15, middle + 0.25), Vector3(HALF * 2.0 + 0.6, 0.6, depth + 0.9), _trim)
	_merlons(Vector3(-HALF, TOP + 0.45, FRONT + 0.3), HALF * 2.0, 0.9)

func _arch_infill() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 28
	for i in steps:
		var a := PI - PI * i / steps
		var b := PI - PI * (i + 1) / steps
		var p := Vector2(cos(a) * GATE_HALF, GATE_SPRING + sin(a) * GATE_HALF)
		var q := Vector2(cos(b) * GATE_HALF, GATE_SPRING + sin(b) * GATE_HALF)
		_quad(tool, Vector3(p.x, p.y, FRONT), Vector3(q.x, q.y, FRONT), Vector3(q.x, TOP, FRONT), Vector3(p.x, TOP, FRONT), Vector3.BACK)
		_quad(tool, Vector3(q.x, q.y, BACK), Vector3(p.x, p.y, BACK), Vector3(p.x, TOP, BACK), Vector3(q.x, TOP, BACK), Vector3.FORWARD)
		var inward := Vector3(-(p.x + q.x) * 0.5, GATE_SPRING - (p.y + q.y) * 0.5, 0).normalized()
		_quad(tool, Vector3(p.x, p.y, BACK), Vector3(q.x, q.y, BACK), Vector3(q.x, q.y, FRONT), Vector3(p.x, p.y, FRONT), inward)
	var infill := MeshInstance3D.new()
	infill.name = "GateArch"
	infill.mesh = tool.commit()
	infill.material_override = _stone
	add_child(infill)
	LevelNavigation.solidify(infill)

## Appends a quad whose front side faces along `facing`.
func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3) -> void:
	var corners := [a, b, c, d]
	# Godot treats clockwise triangles as front-facing.
	if (b - a).cross(c - a).dot(facing) > 0.0:
		corners = [a, d, c, b]
	for index in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(facing)
		tool.add_vertex(corners[index])

func _gate_frame() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := GATE_HALF
	var outer := GATE_HALF + 0.75
	var face := FRONT + 0.32
	var steps := 28
	for i in steps:
		var a := PI - PI * i / steps
		var b := PI - PI * (i + 1) / steps
		var da := Vector3(cos(a), sin(a), 0)
		var db := Vector3(cos(b), sin(b), 0)
		var spring := Vector3(0, GATE_SPRING, 0)
		_quad(tool, spring + da * inner + Vector3(0, 0, face), spring + db * inner + Vector3(0, 0, face), spring + db * outer + Vector3(0, 0, face), spring + da * outer + Vector3(0, 0, face), Vector3.BACK)
		_quad(tool, spring + da * outer + Vector3(0, 0, FRONT), spring + db * outer + Vector3(0, 0, FRONT), spring + db * outer + Vector3(0, 0, face), spring + da * outer + Vector3(0, 0, face), ((da + db) * 0.5).normalized())
		_quad(tool, spring + db * inner + Vector3(0, 0, FRONT), spring + da * inner + Vector3(0, 0, FRONT), spring + da * inner + Vector3(0, 0, face), spring + db * inner + Vector3(0, 0, face), -((da + db) * 0.5).normalized())
	var ring := MeshInstance3D.new()
	ring.name = "Archivolt"
	ring.mesh = tool.commit()
	ring.material_override = _trim
	add_child(ring)
	for side in [-1.0, 1.0]:
		_block(Vector3(side * (GATE_HALF + 0.375), GATE_SPRING * 0.5, FRONT + 0.16), Vector3(0.75, GATE_SPRING, 0.32), _trim, true)
	_block(Vector3(0, GATE_SPRING + GATE_HALF + 0.42, FRONT + 0.36), Vector3(0.95, 1.35, 0.5), _trim)
	_crest(Vector3(0, 10.55, FRONT + 0.45), 0.78)

func _buttress(x: float) -> void:
	var height := TOP + 3.2
	_block(Vector3(x, height * 0.5, FRONT + 0.4), Vector3(1.1, height, 0.8), _stone, true)
	_block(Vector3(x, 1.0, FRONT + 0.55), Vector3(1.4, 2.0, 1.1), _trim, true)
	_spike(Vector3(x, height, FRONT + 0.4), 0.85, 2.6, _roof)
	_spike(Vector3(x, height + 2.6, FRONT + 0.4), 0.14, 0.4, _gold)

func _gate_tower() -> void:
	var half := 3.7
	var base := TOP - 0.3
	var height := 9.6
	var depth := half * 2.0
	var z := FRONT + 0.1 - half
	_block(Vector3(0, base + height * 0.5, z), Vector3(half * 2.0, height, depth), _stone)
	_block(Vector3(0, base + height + 0.2, z), Vector3(half * 2.0 + 0.6, 0.55, depth + 0.6), _trim)
	_merlons(Vector3(-half, base + height + 0.47, FRONT + 0.1), half * 2.0, 0.8)
	# A four-sided spire, turned so its faces line up with the walls.
	var spire := _spike(Vector3(0, base + height + 0.45, z), (half + 0.2) * sqrt(2.0), 11.5, _roof, 4)
	spire.rotation.y = PI * 0.25
	_flag(Vector3(0, base + height + 11.9, z), 2.2)
	_crest(Vector3(0, base + height * 0.52, FRONT + 0.18), 1.6)
	for side in [-1.0, 1.0]:
		_window(Vector3(side * 2.1, base + 5.4, FRONT + 0.12), Vector2(0.55, 1.9), true)

# --- Towers and walls ---------------------------------------------------------------

func _tower(at: Vector3, radius: float, height: float, roof: float) -> void:
	var body := CylinderMesh.new()
	body.top_radius = radius
	body.bottom_radius = radius * 1.04
	body.height = height
	body.radial_segments = 24
	var shaft := _mesh(body, at + Vector3.UP * height * 0.5, _tower_stone(radius))
	var solid := StaticBody3D.new()
	solid.position = shaft.position
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius * 1.04
	shape.height = height
	collider.shape = shape
	solid.add_child(collider)
	add_child(solid)
	# Corbelled ring under an overhanging conical roof.
	var ring := CylinderMesh.new()
	ring.top_radius = radius + 0.45
	ring.bottom_radius = radius
	ring.height = 1.1
	ring.radial_segments = 24
	_mesh(ring, at + Vector3.UP * (height + 0.5), _trim)
	var crown_y := at.y + height + 1.05
	var cone := _spike(Vector3(at.x, crown_y + 0.1, at.z), radius + 0.62, roof, _roof, 24)
	cone.name = "Roof"
	_flag(Vector3(at.x, crown_y + roof + 0.1, at.z), 1.6)
	# Arrow slits facing the courtyard; a few are lit from inside.
	var lit := 0
	var y := 6.0
	while y < height - 2.5:
		for offset in [-0.55, 0.0, 0.55]:
			if offset != 0.0 and y < height - 8.0:
				continue
			var angle: float = PI * 0.5 + offset
			var spot := at + Vector3(cos(angle) * radius * 1.01, y, sin(angle) * radius * 1.01)
			var slit := _window(spot, Vector2(0.34, 1.35), (lit % 3) != 1)
			slit.rotation.y = -angle + PI * 0.5
			lit += 1
		y += 6.5

func _curtain(side: float, from: float, to: float, height: float) -> void:
	var width := to - from
	var x := side * (from + width * 0.5)
	var middle := (FRONT + BACK) * 0.5
	_block(Vector3(x, height * 0.5 - 1.0, middle), Vector3(width, height + 2.0, FRONT - BACK), _stone, true)
	_block(Vector3(x, height + 0.15, middle + 0.2), Vector3(width, 0.5, FRONT - BACK + 0.6), _trim)
	_merlons(Vector3(side * from if side > 0 else -to, height + 0.4, FRONT + 0.2), width, 0.8)

func _merlons(start: Vector3, length: float, depth: float) -> void:
	var count := int(length / 1.9)
	var spacing := length / count
	for i in count:
		_block(start + Vector3(spacing * (i + 0.5), 0.7, -depth * 0.5), Vector3(spacing * 0.55, 1.4, depth), _stone)

# --- Ornament -----------------------------------------------------------------------

func _rose_window(at: Vector3) -> void:
	var glass := CylinderMesh.new()
	glass.top_radius = 2.35
	glass.bottom_radius = 2.35
	glass.height = 0.1
	glass.radial_segments = 32
	_mesh(glass, at + Vector3.BACK * 0.04, _rose).rotation.x = PI * 0.5
	var frame := TorusMesh.new()
	frame.inner_radius = 2.3
	frame.outer_radius = 2.85
	frame.rings = 32
	frame.ring_segments = 8
	_mesh(frame, at + Vector3.BACK * 0.12, _trim).rotation.x = PI * 0.5
	var hub := TorusMesh.new()
	hub.inner_radius = 0.42
	hub.outer_radius = 0.62
	_mesh(hub, at + Vector3.BACK * 0.12, _trim).rotation.x = PI * 0.5
	for i in 8:
		var spoke := _block(at + Vector3.BACK * 0.12, Vector3(0.14, 4.7, 0.16), _trim)
		spoke.rotation.z = PI * i / 8.0

func _lancet(at: Vector3) -> void:
	_window(at, Vector2(1.3, 4.2), true)
	var cap := _block(at + Vector3(0, 2.1, 0.02), Vector3(0.92, 0.92, 0.12), _glow)
	cap.rotation.z = PI * 0.25
	for side in [-1.0, 1.0]:
		_block(at + Vector3(side * 0.78, 0, 0.12), Vector3(0.28, 4.6, 0.3), _trim)
	_block(at + Vector3(0, -2.25, 0.18), Vector3(1.9, 0.3, 0.42), _trim)
	_block(at + Vector3(0, 0, 0.08), Vector3(0.1, 4.2, 0.12), _trim)

func _window(at: Vector3, size: Vector2, lit: bool) -> MeshInstance3D:
	return _block(at, Vector3(size.x, size.y, 0.1), _glow if lit else _slit)

func _banner(top: Vector3) -> void:
	var length := 7.0
	var cloth := top + Vector3(0, -length * 0.5, 0.1)
	_block(cloth, Vector3(2.1, length, 0.06), _cloth)
	_block(top + Vector3(0, 0.05, 0.18), Vector3(2.6, 0.16, 0.16), _gold)
	for y in [-0.45, -length + 0.5]:
		_block(top + Vector3(0, y, 0.14), Vector3(2.1, 0.12, 0.04), _gold)
	# Swallowtail end.
	for side in [-1.0, 1.0]:
		var tail := _block(top + Vector3(side * 0.53, -length - 0.35, 0.1), Vector3(1.05, 0.9, 0.06), _cloth)
		tail.rotation.z = side * 0.32
	_crown(top + Vector3(0, -2.0, 0.15), 0.62)

func _crest(at: Vector3, size: float) -> void:
	_block(at, Vector3(1.5, 1.7, 0.12) * size, _cloth)
	_block(at + Vector3(0, 0, -0.02), Vector3(1.72, 1.92, 0.08) * size, _gold)
	var point := _block(at + Vector3(0, -0.85 * size, 0), Vector3(1.06, 1.06, 0.12) * size, _cloth)
	point.rotation.z = PI * 0.25
	_crown(at + Vector3(0, 0.12 * size, 0.08), 0.75 * size)

func _crown(at: Vector3, size: float) -> void:
	_block(at, Vector3(1.0, 0.24, 0.06) * size, _gold)
	for x in [-0.42, 0.0, 0.42]:
		var tip := _spike(at + Vector3(x * size, 0.12 * size, 0), 0.13 * size, (0.5 if x == 0.0 else 0.36) * size, _gold, 4)
		tip.rotation.y = PI * 0.25

func _sconce(at: Vector3) -> void:
	_block(at + Vector3(0, -0.3, -0.18), Vector3(0.22, 0.55, 0.36), _slit)
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.26
	bowl.bottom_radius = 0.12
	bowl.height = 0.22
	_mesh(bowl, at, _gold)
	var fire := SphereMesh.new()
	fire.radius = 0.17
	fire.height = 0.46
	_mesh(fire, at + Vector3.UP * 0.25, _flame).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, 0.4, 0.5)
	light.light_color = Color("#ffaa5e")
	light.omni_range = 9.0
	light.light_energy = 2.2
	add_child(light)

func _flag(foot: Vector3, size: float) -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.05
	pole.bottom_radius = 0.07
	pole.height = size * 1.7
	_mesh(pole, foot + Vector3.UP * size * 0.85, _gold)
	var pennant := PrismMesh.new()
	pennant.size = Vector3(size * 0.62, size * 1.25, 0.05)
	var cloth := _mesh(pennant, foot + Vector3(size * 0.62, size * 1.32, 0), _cloth)
	cloth.rotation.z = -PI * 0.5

# --- Primitives ---------------------------------------------------------------------

func _block(at: Vector3, size: Vector3, material: Material, solid := false) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var view := _mesh(shape, at, material)
	if solid:
		var body := StaticBody3D.new()
		body.position = at
		var collider := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = size
		collider.shape = bounds
		body.add_child(collider)
		add_child(body)
	return view

func _spike(base: Vector3, radius: float, height: float, material: Material, sides := 12) -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = radius
	cone.height = height
	cone.radial_segments = sides
	cone.rings = 1
	return _mesh(cone, base + Vector3.UP * height * 0.5, material)

func _mesh(geometry: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = geometry
	view.material_override = material
	view.position = at
	add_child(view)
	return view
