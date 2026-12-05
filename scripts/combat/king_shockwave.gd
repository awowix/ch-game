extends Node3D

const Effects := preload("res://scripts/combat/frost_effects.gd")
var target: CharacterBody3D
var maximum := 6.8
var _radius := 0.15
var _tested := false
var _ring: MeshInstance3D

func _ready() -> void:
	_ring = Effects.halo()
	(_ring.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.27, 0.13, 0.83)
	add_child(_ring)

func _physics_process(delta: float) -> void:
	var previous := _radius
	_radius += delta * 10.2
	_ring.scale = Vector3(_radius, 1.1, _radius)
	if not _tested and is_instance_valid(target) and target.active:
		var gap := target.global_position - global_position
		var distance := Vector2(gap.x, gap.z).length()
		if distance <= _radius + 0.35 and distance >= previous - 0.6:
			_tested = true
			if gap.y < 0.56:
				target.receive_hit(44)
	if _radius >= maximum:
		queue_free()
