extends Node3D

const Effects := preload("res://scripts/combat/frost_effects.gd")
const MAX_RADIUS := 7.0
var damage := 28
var source: CharacterBody3D
var _radius := 0.12
var _hit: Dictionary[int, bool] = {}
var _ring: MeshInstance3D

func _ready() -> void:
	_ring = Effects.halo()
	add_child(_ring)
	Effects.burst(get_parent(), global_position, 0.9)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(source) or not source.active:
		queue_free()
		return
	_radius += delta * 12.0
	_ring.scale = Vector3(_radius, 0.8, _radius)
	for target: Node3D in get_tree().get_nodes_in_group("opponents"):
		var id := target.get_instance_id()
		var offset := target.global_position - global_position
		if _hit.has(id) or absf(offset.y) > 2.0 or Vector2(offset.x, offset.z).length() > _radius:
			continue
		_hit[id] = true
		var height := Vector3.UP * 0.82
		var ray := PhysicsRayQueryParameters3D.create(global_position + height, target.global_position + height, 1)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty() and target.receive_hit(damage, 2.3, &"wave"):
			Effects.burst(get_parent(), target.global_position + height, 0.55)
	if _radius >= MAX_RADIUS:
		queue_free()
