extends RefCounted

const WORLD_MASK := 1
const WALK_LAYER := 1
const BERSERK_LAYER := 2
static var _bakes: Dictionary[String, NavigationMesh] = {}

static func build(world: Node3D, id: String, bounds: AABB, large := false) -> void:
	if not large:
		_region(world, "WalkableGround", WALK_LAYER, _mesh(world, id, bounds, 0.75, 2.0))
		return
	var approach := AABB(Vector3(-18.2,-2,-41.9), Vector3(36.4,11,63.9))
	var inside := AABB(Vector3(-9.6,-1.2,-73.1), Vector3(19.2,8,29.7))
	_region(world, "CourtyardAndGallery", WALK_LAYER, _mesh(world, id, approach, 0.75, 2.0))
	_region(world, "ThroneArena", WALK_LAYER, _mesh(world, id + "_arena", inside, 0.75, 2.0))
	_region(world, "BerserkArena", BERSERK_LAYER, _mesh(world, id + "_berserk", inside, 1.50, 4.75))
	var link := NavigationLink3D.new()
	link.name = "ArenaDoorLink"
	link.start_position = Vector3(0,0.25,-40.7)
	link.end_position = Vector3(0,0.25,-44.2)
	world.add_child(link)

static func _mesh(world: Node3D, id: String, bounds: AABB, radius: float, height: float) -> NavigationMesh:
	if _bakes.has(id):
		return _bakes[id]
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = WORLD_MASK
	mesh.filter_baking_aabb = bounds
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = radius
	mesh.agent_height = height
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 43.0
	mesh.filter_walkable_low_height_spans = true
	mesh.region_min_size = 2.0
	mesh.edge_max_error = 1.0
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, world)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	if mesh.get_polygon_count() > 0:
		_bakes[id] = mesh
	else:
		push_error("No collision-backed navigation surface for " + id)
	return mesh

static func _region(world: Node3D, label: String, layers: int, mesh: NavigationMesh) -> void:
	var region := NavigationRegion3D.new()
	region.name = label
	region.navigation_layers = layers
	region.navigation_mesh = mesh
	world.add_child(region)

# Trimesh collision that also blocks from behind. Several imported models have faces wound
# inwards, and one-sided collision let characters walk straight into them.
static func solidify(view: MeshInstance3D) -> void:
	view.create_trimesh_collision()
	var body := view.get_child(view.get_child_count() - 1)
	for collider: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
		if collider.shape is ConcavePolygonShape3D:
			collider.shape.backface_collision = true

static func clear_capsule(actor: CollisionObject3D, at: Vector3, radius: float, height: float, mask := WORLD_MASK) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform.origin = at + Vector3.UP * (height * 0.5 + 0.06)
	query.collision_mask = mask
	query.exclude = [actor.get_rid()]
	return actor.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

static func safe_point(actor: CollisionObject3D, preferred: Vector3, radius: float, height: float, layer := WALK_LAYER, anchor := Vector3.INF, occupied := false) -> Vector3:
	var map := actor.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return Vector3.INF
	var reference := preferred if not anchor.is_finite() else anchor
	var mask := 7 if occupied else WORLD_MASK
	for ring in 5:
		for i in (1 if ring == 0 else 12):
			var angle: float = i * TAU / 12.0
			var probe := preferred + Vector3(cos(angle), 0, sin(angle)) * ring * 0.8
			var route := NavigationServer3D.map_get_path(map, reference, probe, true, layer)
			if route.is_empty():
				continue
			var candidate := route[route.size() - 1]
			var horizontal := Vector2(candidate.x - probe.x, candidate.z - probe.z)
			if horizontal.length() > 1.1 or absf(candidate.y - preferred.y) > 1.6:
				continue
			var terrain := actor.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(candidate + Vector3.UP * 0.48, candidate - Vector3.UP * 0.58, WORLD_MASK))
			if terrain.is_empty() or terrain.normal.y < 0.68:
				continue
			var physical: Vector3 = terrain.position + Vector3.UP * 0.035
			if clear_capsule(actor, physical, radius, height, mask):
				return physical
	return Vector3.INF
