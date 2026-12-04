extends Node3D

const SPEED := 18.0
var direction := Vector3.FORWARD
var source: CharacterBody3D
var lifetime := 1.35

func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or not source.active:
		queue_free()
		return
	var destination := global_position + direction * SPEED * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, destination, 5)
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var target := hit.collider as Node3D
		if target != null and target.has_method("receive_hit") and target.receive_hit(22, 2.0, &"snow"):
			source.landed_hit.emit(&"snow", target)
		queue_free()
		return
	global_position = destination
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

