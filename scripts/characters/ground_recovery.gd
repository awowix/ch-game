extends RefCounted

const Geometry := preload("res://scripts/locations/level_navigation.gd")
const FALL_LIMIT := -6.0

var fallback := Vector3.INF
var last_floor := Vector3.INF
var _sample_wait := 0.0
var _embedded_samples := 0

func update(actor: CharacterBody3D, delta: float, radius: float, height: float, nav_layer := 1) -> bool:
	var at := actor.global_position
	if at.y < FALL_LIMIT:
		return _return_to_floor(actor, radius, height, nav_layer)
	_sample_wait -= delta
	if _sample_wait > 0.0:
		return false
	_sample_wait = 0.4
	# A reduced capsule ignores ordinary wall contacts. Only sustained penetration triggers relocation.
	var clear := Geometry.clear_capsule(actor, at, radius * 0.76, height * 0.88)
	_embedded_samples = 0 if clear else _embedded_samples + 1
	if actor.is_on_floor() and clear:
		last_floor = at
	if _embedded_samples >= 3:
		return _return_to_floor(actor, radius, height, nav_layer)
	return false

func _return_to_floor(actor: CharacterBody3D, radius: float, height: float, nav_layer: int) -> bool:
	for point in [last_floor, fallback]:
		if not point.is_finite():
			continue
		var safe := Geometry.safe_point(actor, point, radius, height, nav_layer, point)
		if not safe.is_finite():
			var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.5, point - Vector3.UP * 0.65, Geometry.WORLD_MASK)
			var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty() and hit.normal.y >= 0.65:
				var floor_point: Vector3 = hit.position + Vector3.UP * 0.06
				if Geometry.clear_capsule(actor, floor_point, radius, height):
					safe = floor_point
		if safe.is_finite():
			actor.global_position = safe
			actor.velocity = Vector3.ZERO
			actor.reset_physics_interpolation()
			_embedded_samples = 0
			last_floor = safe
			return true
	return false
