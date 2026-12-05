extends RefCounted

## Invisible walls around a play area. They sit on their own physics layer ("Bounds"),
## so characters collide with them while the camera arm, navigation baking and spells,
## which only look at the terrain layer, ignore them.

const LAYER := 8
const BOTTOM := -12.0
const TOP := 30.0
const THICKNESS := 1.2

## outline: the floor plan (x, z) of the area, as a closed polygon in either winding.
## Each wall's inner face lies exactly on its edge, so neighbouring walls meet at every corner.
static func enclose(host: Node3D, outline: PackedVector2Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "PlayBounds"
	body.collision_layer = LAYER
	body.collision_mask = 0
	var area := 0.0
	for i in outline.size():
		area += outline[i].cross(outline[(i + 1) % outline.size()])
	var turn := 1.0 if area > 0.0 else -1.0
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var along := b - a
		var outward := Vector2(along.y, -along.x).normalized() * turn
		var center := (a + b) * 0.5 + outward * THICKNESS * 0.5
		var box := BoxShape3D.new()
		box.size = Vector3(along.length(), TOP - BOTTOM, THICKNESS)
		var collider := CollisionShape3D.new()
		collider.shape = box
		collider.position = Vector3(center.x, (TOP + BOTTOM) * 0.5, center.y)
		collider.rotation.y = -along.angle()
		body.add_child(collider)
	host.add_child(body)
	return body
