extends Control

var player: CharacterBody3D
var destination := Vector3.ZERO
var has_destination := false
var chapter := 0
var world_map := false

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if world_map:
		_draw_world()
	elif is_instance_valid(player):
		_draw_area()

func _draw_area() -> void:
	var frame := Rect2(Vector2.ZERO, size)
	draw_rect(frame, Color("#152737e8"))
	draw_rect(frame, Color("#7b9eb5"), false, 1.0)
	for x in [0.25, 0.5, 0.75]:
		draw_line(Vector2(size.x * x, 4), Vector2(size.x * x, size.y - 4), Color("#476577"), 1)
	for z in [0.25, 0.5, 0.75]:
		draw_line(Vector2(4, size.y * z), Vector2(size.x - 4, size.y * z), Color("#476577"), 1)
	for group in ["residents", "allies", "opponents"]:
		var tone := {"residents":Color("#c3dcfb"), "allies":Color("#84e0b1"), "opponents":Color("#e98775")}[group] as Color
		for actor: Node3D in get_tree().get_nodes_in_group(group):
			if actor.visible:
				draw_circle(_area_point(actor.global_position), 2.9, tone)
	for gate: Node3D in get_tree().get_nodes_in_group("roads"):
		var point := _area_point(gate.global_position)
		draw_rect(Rect2(point - Vector2(3.5, 2.5), Vector2(7, 5)), Color("#f5d18b"))
	var entrance := _area_point(Vector3(0,0,19))
	draw_rect(Rect2(entrance - Vector2(3.5, 2.5), Vector2(7, 5)), Color("#91a7b3"), false, 1.5)
	if has_destination:
		var point := _area_point(destination)
		draw_colored_polygon(PackedVector2Array([point+Vector2(0,-5),point+Vector2(4,0),point+Vector2(0,5),point+Vector2(-4,0)]), Color("#ffe19a"))
	var forward := Vector2(player.velocity.x, player.velocity.z)
	if forward.length() < 0.2:
		var basis: Basis = player.get_node("CameraYaw").global_basis
		forward = Vector2(-basis.z.x, -basis.z.z)
	forward = forward.normalized()
	var side := forward.orthogonal()
	var anchor := _area_point(player.global_position)
	draw_colored_polygon(PackedVector2Array([anchor+forward*7,anchor-forward*4+side*4,anchor-forward*4-side*4]), Color.WHITE)

func _area_point(point: Vector3) -> Vector2:
	return Vector2(clampf(point.x / 40.0 + 0.5, 0.06, 0.94), clampf((point.z + 34.0) / 55.0, 0.06, 0.94)) * size

func _draw_world() -> void:
	var points := [Vector2(0.12,0.73),Vector2(0.31,0.48),Vector2(0.50,0.69),Vector2(0.70,0.42),Vector2(0.88,0.21)]
	var font := ThemeDB.fallback_font
	for i in points.size() - 1:
		draw_dashed_line(points[i] * size, points[i + 1] * size, Color("#869dae"), 2, 9)
	for i in points.size():
		var point: Vector2 = points[i] * size
		var complete: bool = Journey.progress.story[i] == 3
		var tone := Color("#a5e3c4") if complete else (Color("#f1c97a") if i == chapter else Color("#8494a4"))
		draw_circle(point, 11, tone)
		draw_circle(point, 6, Color("#152737"))
		var label: String = Journey.NAMES[i]
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_string(font, Vector2(clampf(point.x - width * 0.5, 0.0, maxf(0.0, size.x - width)), point.y + 33), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, tone)
		var status := "Пройдено" if complete else ("Ты здесь" if i == chapter else "Впереди")
		width = font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, Vector2(clampf(point.x - width * 0.5, 0.0, maxf(0.0, size.x - width)), point.y + 55), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tone)
