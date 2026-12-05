extends Node3D

const ENTRANCE := Vector3(0, 0, -29.0)
const THRESHOLD := Vector3(0, 0, -42.5)
const BOSS_START := Vector3(0, 0.07, -61.2)
const SAFE_SPAWN := Vector3(0, 0.06, -40.5)
const THRONE_STEP := Vector3(-0.04, 1.66, -64.55)
const THRONE_SEAT := Vector3(-0.04, 1.68, -66.38)
const THRONE_INTERACT := Vector3(-0.04, 1.66, -65.31)
# Half-width of the carpet ramp laid over the throne stairs.
const CARPET := 1.46

const LevelNavigation := preload("res://scripts/locations/level_navigation.gd")
const PAVERS := preload("res://assets/materials/crownfall_pavers.gdshader")
const TIMBER := preload("res://assets/materials/storybook_timber.gdshader")

var _gate: StaticBody3D
var _gate_bounds: CollisionShape3D
var _leaves: Array[Node3D] = []

func build() -> void:
	add_to_group(&"stone_steps")
	var entrance := "res://assets/models/crownfall_throne_room.glb"
	if ResourceLoader.exists(entrance):
		var source := load(entrance) as PackedScene
		if source != null:
			var model := source.instantiate() as Node3D
			model.name = "ThroneRoomModel"
			model.position = ENTRANCE
			add_child(model)
			for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				var label := String(mesh.name)
				var center := (mesh.global_transform * mesh.get_aabb()).get_center()
				# The tableware travels with the tables; left behind, it floated mid-air in the arena.
				var tableware := label.begins_with("Candle") or label.begins_with("Cup") or label.begins_with("Wine")
				if label.begins_with("Table_Dinner") or tableware or (label.begins_with("Chair") and center.z > -51.0 and center.z < -37.0):
					mesh.global_position.z += 6.8
				if label.begins_with("Throne"):
					var pivot := Vector3(0, 1.66, -66.78)
					var pose := mesh.global_transform
					pose.origin = pivot + (pose.origin - pivot) * 0.49
					pose.basis = pose.basis.scaled(Vector3.ONE * 0.49)
					mesh.global_transform = pose
				if label.begins_with("BaseGround"):
					_floor_collision(mesh)
				elif label.begins_with("Wall_Base") or label.begins_with("Wall_Beam") or label.begins_with("Table_Dinner") or label.begins_with("Chair") or label.begins_with("Effigy") or label.begins_with("Throne") or label.begins_with("Doors"):
					LevelNavigation.solidify(mesh)
				if label.begins_with("Windows"):
					for surface in mesh.mesh.get_surface_count():
						var source_material := mesh.get_active_material(surface) as StandardMaterial3D
						if source_material != null and source_material.emission_enabled:
							var glass := source_material.duplicate() as StandardMaterial3D
							glass.emission_energy_multiplier *= 0.28
							glass.albedo_color = glass.albedo_color * Color(0.60, 0.66, 0.76, 1.0)
							mesh.set_surface_override_material(surface, glass)
				if not label.begins_with("Wall") and not label.begins_with("Throne"):
					mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gate = StaticBody3D.new()
	_gate.name = "BattleDoors"
	_gate.position = THRESHOLD + Vector3.UP * 3.0
	add_child(_gate)
	_gate_bounds = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(18.2, 6.0, 0.26)
	_gate_bounds.shape = box
	_gate_bounds.disabled = true
	_gate.add_child(_gate_bounds)
	var timber: Array[Material] = []
	for i in 3:
		var board := ShaderMaterial.new()
		board.shader = TIMBER
		board.set_shader_parameter("wood_tone", Color("#502d2a").lightened(float(i) * 0.06))
		timber.append(board)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("#b28750")
	brass.roughness = 0.77
	for side in [-1, 1]:
		var frame := Node3D.new()
		frame.position = Vector3(side * 9.12, 0, 0)
		_gate.add_child(frame)
		_leaves.append(frame)
		for i in 12:
			var x: float = -side * (i * 0.76 + 0.38)
			_plank(frame, Vector3(x, 0, 0), Vector3(0.74, 6.0, 0.21), timber[i % 3])
		for y in [-2.55, -1.50, 1.50, 2.55]:
			_plank(frame, Vector3(-side * 4.55, y, 0.12), Vector3(9.10, 0.16, 0.16), brass)
		frame.rotation.y = side * PI / 2.0
	for side in [-1.0, 1.0]:
		_lamp(Vector3(side * 6.3, 3.20, -36), Color("#aabcdf"), 10.5, 3.6)
		_lamp(Vector3(side * 6.1, 2.90, -48), Color("#ffb46e"), 11.5, 4.0)
		_lamp(Vector3(side * 6.9, 3.4, -59), Color("#ffbd75"), 12.5, 3.2)
	_lamp(Vector3(0, 6.8, -64.1), Color("#ffd490"), 12.5, 3.5)
	_stair_ramp()
	_extend_arena()

func _extend_arena() -> void:
	var stone := ShaderMaterial.new()
	stone.shader = PAVERS
	for side in [-1.0, 1.0]:
		_platform("ArenaAisle", Vector3(5.35 * side, -0.151, -48.4), Vector3(6.65, 0.30, 12.25), stone)
		_lamp(Vector3(side * 7.85, 3.8, -51.0), Color("#b0d6fa"), 11.0, 1.65)
	# The original apse has a cutout in the floor mesh immediately behind the throne.
	# Add a walkable stone terrace beneath the furnishings, with a solid return at its rear edge.
	_platform("RearThroneTerrace", Vector3(0, 1.495, -69.62), Vector3(10.8, 0.28, 5.38), stone)
	_platform("ApseBalustrade", Vector3(0, 2.26, -72.25), Vector3(11.0, 1.26, 0.34), stone)
	for side in [-1.0, 1.0]:
		_platform("ApseReturn", Vector3(side * 5.42, 2.16, -70.55), Vector3(0.29, 1.06, 3.45), stone)
		_lamp(Vector3(side * 3.8, 3.2, -70.25), Color("#b9cfea"), 7.4, 1.6)

func _platform(label: String, at: Vector3, span: Vector3, material: Material) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = at
	add_child(body, true)
	var bounds := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = span
	bounds.shape = shape
	body.add_child(bounds)
	var surface := MeshInstance3D.new()
	var brick := BoxMesh.new()
	brick.size = span
	surface.mesh = brick
	surface.material_override = material
	body.add_child(surface)

func _floor_collision(ground: MeshInstance3D) -> void:
	var raw := ground.mesh.get_faces()
	var filtered := PackedVector3Array()
	for i in range(0, raw.size(), 3):
		var a := ground.to_global(raw[i])
		var b := ground.to_global(raw[i + 1])
		var c := ground.to_global(raw[i + 2])
		var highest := maxf(a.y, maxf(b.y, c.y))
		var lowest := minf(a.y, minf(b.y, c.y))
		var reaches_carpet := minf(a.x, minf(b.x, c.x)) < 1.5 and maxf(a.x, maxf(b.x, c.x)) > -1.5
		var on_stairs := minf(a.z, minf(b.z, c.z)) < -60.05 and maxf(a.z, maxf(b.z, c.z)) > -65.0 and minf(a.z, minf(b.z, c.z)) >= -66.0
		if reaches_carpet and on_stairs and highest > 0.055 and lowest < 1.60:
			# The ramp replaces the steps under the carpet only. Dropping whole triangles also
			# removed the steps beside it, leaving holes through which the hero fell out of the hall.
			var triangle: Array[Vector3] = [a, b, c]
			for side in [-1.0, 1.0]:
				var piece := _beyond_carpet(triangle, side)
				for k in range(1, piece.size() - 1):
					filtered.append_array(PackedVector3Array([piece[0], piece[k], piece[k + 1]]))
			continue
		filtered.append_array(PackedVector3Array([a,b,c]))
	_static_floor("ImportedHallFloor", filtered)

# The part of a polygon on one side of the carpet (x * side >= CARPET).
static func _beyond_carpet(points: Array[Vector3], side: float) -> Array[Vector3]:
	var kept: Array[Vector3] = []
	for i in points.size():
		var p := points[i]
		var q := points[(i + 1) % points.size()]
		var dp := p.x * side - CARPET
		var dq := q.x * side - CARPET
		if dp >= 0.0:
			kept.append(p)
		if (dp >= 0.0) != (dq >= 0.0):
			kept.append(p.lerp(q, dp / (dp - dq)))
	return kept

func _stair_ramp() -> void:
	var edges := [Vector2(0.017, -60.2), Vector2(0.51, -62.12), Vector2(1.39, -63.78), Vector2(1.66, -64.90), Vector2(1.66, -67.2)]
	var list := PackedVector3Array()
	for i in edges.size() - 1:
		var low: Vector2 = edges[i]
		var high: Vector2 = edges[i + 1]
		var a := Vector3(-CARPET, low.x, low.y)
		var b := Vector3(CARPET, low.x, low.y)
		var c := Vector3(-CARPET, high.x, high.y)
		var d := Vector3(CARPET, high.x, high.y)
		list.append_array(PackedVector3Array([a, c, b, b, c, d]))
	_static_floor("CarpetStairRamp", list)

func _static_floor(label: String, points: PackedVector3Array) -> void:
	var body := StaticBody3D.new()
	body.name = label
	var collider := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(points)
	shape.backface_collision = true
	collider.shape = shape
	body.add_child(collider)
	add_child(body)

func set_sealed(sealed: bool, instant := false) -> void:
	_gate_bounds.set_deferred("disabled", not sealed)
	var link := get_parent().get_node_or_null("ArenaDoorLink") as NavigationLink3D
	if link != null:
		link.enabled = not sealed
	for i in _leaves.size():
		var target := 0.0 if sealed else (-PI * 0.5 if i == 0 else PI * 0.5)
		if instant:
			_leaves[i].rotation.y = target
		else:
			create_tween().tween_property(_leaves[i], "rotation:y", target, 0.42).set_trans(Tween.TRANS_SINE)

func _plank(host: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var item := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	item.mesh = shape
	item.material_override = material
	item.position = at
	host.add_child(item)

func _lamp(at: Vector3, tone: Color, size: float, energy: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tone
	light.omni_range = size
	light.light_energy = energy
	add_child(light)
