extends Node3D

const Effects := preload("res://scripts/combat/frost_effects.gd")
const SPEED := 18.0

var direction := Vector3.FORWARD
var source: CharacterBody3D
var seek_point: Node3D
var collision_layers := 5
var maximum_distance := INF
var lifetime := 1.35
var damage := 22
var slow_duration := 2.0
var strength := 1.0
var _crystal: MeshInstance3D

func _ready() -> void:
	look_at(global_position + direction, Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.98 else Vector3.UP)
	_crystal = Effects.crystal(Effects.ICE, strength)
	_crystal.rotation.x = PI * 0.5
	_crystal.scale = Vector3(0.26, 0.51, 0.26) * strength
	add_child(_crystal)
	var trail := Effects.particles(int(23 * strength), 0.26, Effects.ICE, 0.55, 0.13 * strength, 0.061 * strength)
	add_child(trail)
	trail.emitting = true

func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or (source.is_in_group("hero") and not source.active):
		queue_free()
		return
	if is_instance_valid(seek_point):
		var to_target := seek_point.global_position - global_position
		if not to_target.is_zero_approx():
			direction = to_target.normalized()
			look_at(global_position + direction, Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.98 else Vector3.UP)
	var distance := minf(maximum_distance, SPEED * minf(strength, 1.25) * delta)
	var destination := global_position + direction * distance
	var query := PhysicsRayQueryParameters3D.create(global_position, destination, collision_layers)
	query.hit_from_inside = true
	query.exclude = [source.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var target := hit.collider as Node3D
		var applied := false
		if target != null and target.has_method("receive_hit"):
			applied = target.receive_hit(damage, slow_duration, &"snow", source) if target.is_in_group("hero") else target.receive_hit(damage, slow_duration, &"snow")
		if applied:
			if source.has_signal(&"landed_hit"):
				source.landed_hit.emit(&"snow", target)
		Effects.burst(get_parent(), hit.position, strength, Effects.ICE, hit.normal)
		queue_free()
		return
	global_position = destination
	_crystal.rotate_object_local(Vector3.UP, delta * 9.0)
	lifetime -= delta
	maximum_distance -= distance
	if lifetime <= 0.0 or maximum_distance <= 0.001:
		queue_free()
