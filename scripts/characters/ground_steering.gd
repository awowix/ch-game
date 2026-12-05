extends RefCounted

var _requested := Vector3.INF
var _refresh := 0.0
var _blocked := 0.0
var _detour_time := 0.0
var _detour := Vector3.INF
var _last_position := Vector3.INF
var _path := PackedVector3Array()
var _waypoint := 0

func direction(body: CharacterBody3D, agent: NavigationAgent3D, destination: Vector3, delta: float) -> Vector3:
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) == 0:
		return Vector3.ZERO
	_refresh -= delta
	_detour_time -= delta
	if _refresh <= 0.0 or not _requested.is_finite() or _requested.distance_squared_to(destination) > 1.0:
		_requested = destination
		_refresh = 0.28
		agent.target_position = _detour if _detour_time > 0.0 else destination
	agent.get_next_path_position()
	var latest_path := agent.get_current_navigation_path()
	if latest_path != _path:
		_path = latest_path
		_waypoint = 0
	if _path.is_empty():
		return Vector3.ZERO
	var offset := _horizontal_offset(body, _path[_waypoint])
	# Baked voxel heights can differ from the capsule's physical floor. Advance
	# ground waypoints by planar distance so the first point cannot pin an actor.
	while offset.length_squared() < 0.18 * 0.18 and _waypoint < _path.size() - 1:
		_waypoint += 1
		offset = _horizontal_offset(body, _path[_waypoint])
	var moved := (_last_position - body.global_position) * Vector3(1, 0, 1)
	_last_position = body.global_position
	if offset.length_squared() < 0.18 * 0.18:
		_blocked = 0.0
		return Vector3.ZERO
	if moved.is_finite() and moved.length() < delta * 0.35:
		_blocked += delta
	else:
		_blocked = maxf(0.0, _blocked - delta * 2.0)
	if _blocked > 0.42:
		_blocked = 0.0
		_refresh = 0.0
		_try_detour(body, agent, offset.normalized())
	return offset.normalized()

func _horizontal_offset(body: CharacterBody3D, point: Vector3) -> Vector3:
	var offset := point - body.global_position
	offset.y = 0.0
	return offset

func _try_detour(body: CharacterBody3D, agent: NavigationAgent3D, forward: Vector3) -> void:
	_detour_time = 0.0
	var map := agent.get_navigation_map()
	for angle in [PI * 0.5, -PI * 0.5, PI * 0.78, -PI * 0.78]:
		var sidestep := forward.rotated(Vector3.UP, angle) * maxf(0.85, agent.radius * 1.2)
		var path := NavigationServer3D.map_get_path(map, body.global_position, body.global_position + sidestep, true, agent.navigation_layers)
		if path.size() < 2 or path[path.size() - 1].distance_to(body.global_position + sidestep) > 0.46:
			continue
		if not body.test_move(body.global_transform, sidestep):
			_detour = path[path.size() - 1]
			_detour_time = 0.58
			return
