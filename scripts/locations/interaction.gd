extends Node3D

var prompt := "TALK"
var action := Callable()
var available := Callable()
var reach := 3.0

func _ready() -> void:
	add_to_group("interactions")

static func register(anchor: Node3D, label: String, callback: Callable, condition := Callable(), distance := 3.0) -> Node3D:
	var entry: Node3D = load("res://scripts/locations/interaction.gd").new()
	entry.prompt = label
	entry.action = callback
	entry.available = condition
	entry.reach = distance
	entry.position.y = 0.8
	anchor.add_child(entry)
	return entry

static func choose(hero: CharacterBody3D) -> Node3D:
	var best: Node3D
	var score := INF
	var eye := hero.global_position + Vector3.UP * 0.9
	var forward: Vector3 = -hero.get_node("CameraYaw").global_basis.z
	for entry: Node3D in hero.get_tree().get_nodes_in_group("interactions"):
		if not entry.is_visible_in_tree() or not entry.action.is_valid():
			continue
		if entry.available.is_valid() and not entry.available.call():
			continue
		var offset := entry.global_position - eye
		var distance := offset.length()
		if distance > entry.reach:
			continue
		var alignment := forward.dot(offset.normalized())
		if alignment < -0.18 and distance > 0.95:
			continue
		var rank := distance - alignment * 1.2
		if rank >= score:
			continue
		var ray := PhysicsRayQueryParameters3D.create(eye, entry.global_position, 1)
		if not hero.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		score = rank
		best = entry
	return best
