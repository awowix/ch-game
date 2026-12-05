@tool
extends StaticBody3D

# Both the visible terrain and its collision use this grid.
const WEST := -50
const NORTH := -66
const COLUMNS := 101
const ROWS := 109
const CABIN_PATHS := [12.0, 4.9, -2.2]
const SNOW_LIGHT := Color(0.73, 0.82, 0.89)
const SNOW_SHADE := Color(0.56, 0.68, 0.77)
const PACKED_SNOW := Color(0.54, 0.65, 0.71)
const SURFACE_SHADER := preload("res://assets/materials/storybook_snow.gdshader")

var _cabins: Array[Transform3D] = []
var _fir_drifts: Array[Vector2] = []

func _ready() -> void:
	_cache_prop_positions()
	var surface := _build_surface()
	$Mesh.mesh = surface
	$Shape.shape = surface.create_trimesh_shape()

func surface_point(world_point: Vector3, lift: float = 0.0) -> Vector3:
	var point := to_local(world_point)
	var x := floorf(point.x)
	var z := floorf(point.z)
	var u := point.x - x
	var v := point.z - z
	var ne := _height(x + 1.0, z)
	var sw := _height(x, z + 1.0)
	# Match the two triangles in the mesh, including the diagonal across the cell.
	if u + v <= 1.0:
		point.y = _height(x, z) * (1.0 - u - v) + ne * u + sw * v
	else:
		point.y = _height(x + 1.0, z + 1.0) * (u + v - 1.0) + ne * (1.0 - v) + sw * (1.0 - u)
	point.y += lift
	return to_global(point)

func _cache_prop_positions() -> void:
	_cabins.clear()
	_fir_drifts.clear()
	for prop in get_parent().get_children():
		if prop is not Node3D:
			continue
		if prop.scene_file_path.ends_with("/cottage.tscn") or prop.scene_file_path.get_file().begins_with("medieval_house_"):
			_cabins.append((transform.affine_inverse() * prop.transform).affine_inverse())
		elif prop.scene_file_path.ends_with("/fir.tscn"):
			var p: Vector3 = transform.affine_inverse() * prop.position
			if absf(p.x) < 23.0:
				_fir_drifts.append(Vector2(p.x, p.z))

func _build_surface() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS:
		var z := float(NORTH + row)
		for col in COLUMNS:
			var x := float(WEST + col)
			var path := _path_strength(x, z)
			var tone := clampf(0.23 + sin(x * 0.81 + z * 1.14) * 0.16 + cos(z * 0.62 - x * 0.24) * 0.13, 0.0, 0.6)
			var fresh := SNOW_LIGHT.lerp(SNOW_SHADE, tone)
			tool.set_color(fresh.lerp(PACKED_SNOW, path * 0.87))
			tool.add_vertex(Vector3(x, _height(x, z, path), z))
	for row in ROWS - 1:
		for col in COLUMNS - 1:
			var nw := row * COLUMNS + col
			var ne := nw + 1
			var sw := nw + COLUMNS
			var se := sw + 1
			for index in [nw, ne, sw, ne, se, sw]:
				tool.add_index(index)
	tool.generate_normals()
	var snow := ShaderMaterial.new()
	snow.shader = SURFACE_SHADER
	snow.set_shader_parameter("vertex_tint", 1.0)
	snow.set_shader_parameter("lane_width", 1.46)
	snow.set_shader_parameter("winding", 0.75)
	tool.set_material(snow)
	return tool.commit()

func _height(x: float, z: float, path: float = -1.0) -> float:
	if path < 0.0:
		path = _path_strength(x, z)
	var base := 0.12 + 0.08 * sin(z * 0.24 + x * 0.34) + 0.075 * cos(z * 0.32 - x * 0.46)
	var terrain := base + 0.09 * (0.5 + 0.5 * sin(z * 0.67 - x * 0.60))
	var bank := 0.43 + 0.19 * sin(z * 0.57 + x * 0.31)
	terrain += _mound((absf(x) - 12.45) / 2.0, 0.0) * bank * (1.0 - smoothstep(22.0, 30.0, absf(z + 4.0)))
	terrain += 0.35 * _mound((z + 25.75) / 1.9, x / 21.0)
	terrain += 0.29 * _mound((z - 17.7) / 2.1, x / 18.0)
	terrain += 0.35 * _mound((z + 9.15) / 1.65, (absf(x) - 8.9) / 4.2)
	terrain += 0.48 * _mound((absf(x + 0.4) - 7.4) / 2.5, (z + 19.8 + 0.25 * x) / 4.9)
	terrain += 0.44 * _mound((x + 4.7) / 2.9, (z - 6.15) / 2.7)
	terrain += 0.34 * _mound((x - 4.6) / 2.0, (z - 2.2) / 2.75)
	for fir in _fir_drifts:
		terrain += 0.19 * _mound((x - fir.x) / 1.65, (z - fir.y) / 1.65)
	for cabin in _cabins:
		var local := cabin * Vector3(x, 0.0, z)
		var edge := maxf(absf(local.x), absf(local.z))
		terrain += 0.32 * _mound((edge - 2.85) / 1.24, (local.z + 0.8) / 4.6)
		terrain = lerpf(0.025, terrain, smoothstep(1.72, 3.1, edge))
	# Keep the traveled routes and the altar approach broad and fightable.
	terrain = lerpf(terrain, base * 0.6 + 0.035, path * 0.86)
	terrain = lerpf(0.035, terrain, smoothstep(0.50, 1.55, Vector2(x, z + 24.0).length()))
	return clampf(terrain, 0.015, 0.9)

func _path_strength(x: float, z: float) -> float:
	var center := 0.78 * sin((z + 10.7) * 0.23) + 0.26 * sin((z + 10.7) * 0.59)
	var edge := 0.24 * sin(z * 1.32 + x) + 0.13 * sin(z * 2.18)
	var width := 1.27 + 0.28 * sin(z * 0.43)
	var main := (1.0 - smoothstep(width - 0.27, width + 0.8, absf(x - center) + edge))
	main *= smoothstep(-25.15, -23.15, z) * (1.0 - smoothstep(15.0, 19.2, z))
	for index in CABIN_PATHS.size():
		var approach_z: float = CABIN_PATHS[index] + 0.62 * sin(x * 0.40 + index)
		var side_path := (1.0 - smoothstep(0.23, 1.20, absf(z - approach_z) + edge)) * (1.0 - smoothstep(5.4, 8.3, absf(x)))
		main = maxf(main, side_path * 0.68)
	var courtyard := _mound((x + 0.2) / 4.8, (z - 7.2) / 4.1) * 0.43
	var arena := _mound((x - 0.2) / 6.1, (z + 18.0) / 6.8) * 0.53
	return maxf(main, maxf(courtyard, arena))

func _mound(x: float, z: float) -> float:
	var radius_squared := x * x + z * z
	if radius_squared >= 1.0:
		return 0.0
	var height := 1.0 - radius_squared
	return height * height
