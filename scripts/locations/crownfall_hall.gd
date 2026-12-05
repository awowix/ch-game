extends Node3D

const ENTRANCE := Vector3(0, 0, -29.0)
const THRESHOLD := Vector3(0, 0, -48.8)
const BOSS_START := Vector3(0, 0.07, -61.2)
const SAFE_SPAWN := Vector3(0, 0.06, -47.0)
const THRONE_STEP := Vector3(-0.04, 1.66, -64.55)
const THRONE_SEAT := Vector3(-0.04, 1.68, -66.38)
const THRONE_INTERACT := Vector3(-0.04, 1.66, -65.31)

var _gate: StaticBody3D
var _gate_bounds: CollisionShape3D
var _leaves: Array[Node3D] = []

func build() -> void:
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
				if label.begins_with("Throne"):
					var pivot := Vector3(0, 1.66, -66.78)
					var pose := mesh.global_transform
					pose.origin = pivot + (pose.origin - pivot) * 0.49
					pose.basis = pose.basis.scaled(Vector3.ONE * 0.49)
					mesh.global_transform = pose
				if label.begins_with("BaseGround"):
					_floor_collision(mesh)
				elif label.begins_with("Wall_Base") or label.begins_with("Wall_Beam") or label.begins_with("Table_Dinner") or label.begins_with("Chair") or label.begins_with("Effigy") or label.begins_with("Throne"):
					mesh.create_trimesh_collision()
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
	for side in [-1, 1]:
		var frame := Node3D.new()
		frame.position = Vector3(side * 9.12, 0, 0)
		_gate.add_child(frame)
		_leaves.append(frame)
		var wood := Color("#502d2a")
		var brass := Color("#b28750")
		for i in 12:
			var x: float = -side * (i * 0.76 + 0.38)
			_plank(frame, Vector3(x, 0, 0), Vector3(0.74, 6.0, 0.21), wood.lightened(float(i % 3) * 0.06))
		for y in [-2.55, -1.50, 1.50, 2.55]:
			_plank(frame, Vector3(-side * 4.55, y, 0.12), Vector3(9.10, 0.16, 0.16), brass)
		frame.rotation.y = side * PI / 2.0
	for side in [-1.0, 1.0]:
		_lamp(Vector3(side * 6.3, 3.20, -36), Color("#aabcdf"), 10.5, 3.6)
		_lamp(Vector3(side * 6.1, 2.90, -48), Color("#ffb46e"), 11.5, 4.0)
		_lamp(Vector3(side * 6.9, 3.4, -59), Color("#ffbd75"), 12.5, 4.8)
	_lamp(Vector3(0, 6.8, -64.1), Color("#ffd490"), 12.5, 4.4)
	_stair_ramp()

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
		var on_stairs := minf(a.z, minf(b.z, c.z)) < -60.05 and maxf(a.z, maxf(b.z, c.z)) > -65.0
		if reaches_carpet and on_stairs and highest > 0.055 and lowest < 1.60:
			continue
		filtered.append_array(PackedVector3Array([a,b,c]))
	_static_floor("ImportedHallFloor", filtered)

func _stair_ramp() -> void:
	var edges := [Vector2(0.017, -60.2), Vector2(0.51, -62.12), Vector2(1.39, -63.78), Vector2(1.66, -64.90), Vector2(1.66, -67.2)]
	var list := PackedVector3Array()
	for i in edges.size() - 1:
		var low: Vector2 = edges[i]
		var high: Vector2 = edges[i + 1]
		var a := Vector3(-1.46, low.x, low.y)
		var b := Vector3(1.46, low.x, low.y)
		var c := Vector3(-1.46, high.x, high.y)
		var d := Vector3(1.46, high.x, high.y)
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

func _plank(host: Node3D, at: Vector3, size: Vector3, tone: Color) -> void:
	var item := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	item.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = tone
	material.roughness = 0.77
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
