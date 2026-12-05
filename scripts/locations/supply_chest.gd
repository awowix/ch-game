extends Node3D

const Interaction := preload("res://scripts/locations/interaction.gd")
const Effects := preload("res://scripts/combat/frost_effects.gd")

var id := ""
var artifact := ""
var player: CharacterBody3D
var hud: CanvasLayer
var _lid: Node3D

func _ready() -> void:
	_piece(self, Vector3(0, 0.27, 0), Vector3(0.82, 0.50, 0.61), Color("#574033"))
	# Without a body the hero walked through the chest.
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.86, 0.62, 0.66)
	collider.shape = box
	collider.position.y = 0.31
	body.add_child(collider)
	add_child(body)
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.52, -0.28)
	add_child(_lid)
	_piece(_lid, Vector3(0, 0.07, 0.28), Vector3(0.86, 0.16, 0.64), Color("#764a33"))
	for x in [-0.30, 0.30]:
		_piece(self, Vector3(x, 0.27, 0.31), Vector3(0.075, 0.49, 0.04), Color("#b08a54"))
		_piece(_lid, Vector3(x, 0.159, 0.28), Vector3(0.075, 0.027, 0.64), Color("#b08a54"))
	_piece(_lid, Vector3(0, 0.028, 0.61), Vector3(0.18, 0.20, 0.05), Color("#c09655"))
	if Journey.progress.collections.has(id):
		_lid.rotation.x = -1.17
	Interaction.register(self, "OPEN_CHEST", _open, func() -> bool: return not Journey.progress.collections.has(id), 2.3)

func _piece(host: Node3D, at: Vector3, bounds: Vector3, tone: Color) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = bounds
	part.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tone
	material.roughness = 0.66
	part.material_override = material
	host.add_child(part)
	part.position = at

func _open() -> void:
	if not Journey.progress.collect(id, artifact):
		return
	create_tween().tween_property(_lid, "rotation:x", -1.17, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Effects.burst(self, global_position + Vector3.UP * 0.64, 0.75, Effects.CROWN)
	player.set_crown_rank(Journey.progress.shards.size())
	hud.show_power_notice(artifact if not artifact.is_empty() else "CHEST_REWARD")
