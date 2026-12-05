extends RefCounted
## Королевская корона героя: золотой обод с зубцами-лилиями, жемчужинами и камнями.
## Ось короны — локальная +Y, перёд — +Z.

const POINTS := 5
const RADIUS := 0.088
const FLARE := 0.22
const BAND := 0.034
const TIP := 0.058
const WALL := 0.008
const SEGMENTS := 120

static func build() -> Node3D:
	var crown := Node3D.new()
	crown.name = "RoyalCrown"
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#ffcf5a")
	gold.metallic = 0.75
	gold.roughness = 0.32
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	var band := MeshInstance3D.new()
	band.name = "Band"
	band.mesh = _band_mesh()
	band.material_override = gold
	crown.add_child(band)

	var pearl := StandardMaterial3D.new()
	pearl.albedo_color = Color("#fff4e2")
	pearl.roughness = 0.18
	pearl.metallic = 0.1
	var ruby := StandardMaterial3D.new()
	ruby.albedo_color = Color("#c0182d")
	ruby.roughness = 0.08
	ruby.metallic = 0.2
	ruby.emission_enabled = true
	ruby.emission = Color("#5a0610")
	var sapphire := ruby.duplicate() as StandardMaterial3D
	sapphire.albedo_color = Color("#2050c8")
	sapphire.emission = Color("#06143a")

	for i in POINTS:
		var angle := TAU * i / POINTS
		var tip_radius := _radius(BAND + TIP) + WALL * 0.5
		var tip := _sphere(0.0085, pearl)
		tip.position = Vector3(sin(angle) * tip_radius, BAND + TIP + 0.006, cos(angle) * tip_radius)
		crown.add_child(tip)
		var gem := _sphere(0.0105 if i == 0 else 0.0085, ruby if i % 2 == 0 else sapphire)
		var gem_radius := _radius(BAND * 0.5) + WALL * 0.9
		var outward := Vector3(sin(angle), 0, cos(angle))
		gem.transform = Transform3D(Basis.looking_at(outward).scaled_local(Vector3(1.0, 1.0, 0.55)), outward * gem_radius + Vector3.UP * BAND * 0.5)
		crown.add_child(gem)
	return crown

static func _radius(height: float) -> float:
	return RADIUS + FLARE * height

## Высота верхней кромки: зубцы на углах 0, 72, 144...; между ними — малые зубцы.
static func _top(angle: float) -> float:
	var phase := fposmod(angle / TAU * POINTS, 1.0)
	var to_tip := minf(phase, 1.0 - phase) * 2.0
	var main := pow(1.0 - to_tip, 2.2) * TIP
	var minor := pow(maxf(0.0, 1.0 - absf(to_tip - 1.0) * 4.0), 1.5) * TIP * 0.32
	return BAND + maxf(main, minor)

static func _band_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	var rows := 6
	for s in SEGMENTS:
		var a0 := TAU * s / SEGMENTS
		var a1 := TAU * (s + 1) / SEGMENTS
		var top0 := _top(a0)
		var top1 := _top(a1)
		for r in rows:
			var y00 := top0 * r / rows
			var y01 := top0 * (r + 1) / rows
			var y10 := top1 * r / rows
			var y11 := top1 * (r + 1) / rows
			# Наружная и внутренняя стенки.
			for inner in [false, true]:
				var off := -WALL if inner else 0.0
				var p00 := _ring(a0, y00, off)
				var p01 := _ring(a0, y01, off)
				var p10 := _ring(a1, y10, off)
				var p11 := _ring(a1, y11, off)
				if inner:
					_quad(tool, p10, p00, p01, p11)
				else:
					_quad(tool, p00, p10, p11, p01)
		# Верхняя и нижняя кромки.
		_quad(tool, _ring(a0, top0, 0.0), _ring(a1, top1, 0.0), _ring(a1, top1, -WALL), _ring(a0, top0, -WALL))
		_quad(tool, _ring(a1, 0.0, 0.0), _ring(a0, 0.0, 0.0), _ring(a0, 0.0, -WALL), _ring(a1, 0.0, -WALL))
		# Выпуклые пояски по низу и верху обода.
		for y in [0.004, BAND - 0.004]:
			var lip := 0.0035
			_quad(tool, _ring(a0, y - 0.004, 0.0), _ring(a1, y - 0.004, 0.0), _ring(a1, y, lip), _ring(a0, y, lip))
			_quad(tool, _ring(a0, y, lip), _ring(a1, y, lip), _ring(a1, y + 0.004, 0.0), _ring(a0, y + 0.004, 0.0))
	tool.generate_normals()
	return tool.commit()

static func _ring(angle: float, y: float, offset: float) -> Vector3:
	var r := _radius(y) + offset
	return Vector3(sin(angle) * r, y, cos(angle) * r)

static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a, b, c, a, c, d]:
		tool.add_vertex(p)

static func _sphere(radius: float, material: Material) -> MeshInstance3D:
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	ball.mesh = mesh
	ball.material_override = material
	return ball
