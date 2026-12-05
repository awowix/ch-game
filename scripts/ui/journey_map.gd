extends Control

const Storybook := preload("res://scripts/ui/storybook.gd")

signal destination_selected(chapter: int)

const POINTS := [Vector2(0.12,0.73),Vector2(0.31,0.48),Vector2(0.50,0.69),Vector2(0.70,0.42),Vector2(0.88,0.21)]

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
	var font := Storybook.LETTERS
	var ink := Color("#9d755c")
	draw_rect(Rect2(4, 4, size.x - 8, size.y - 8), Color("#b08a67"), false, 1)
	for i in POINTS.size() - 1:
		var a: Vector2 = POINTS[i] * size
		var b: Vector2 = POINTS[i + 1] * size
		var bend := (a + b) * 0.5 + Vector2(3, 18 if i % 2 == 0 else -18)
		draw_dashed_line(a, bend, ink, 2, 7)
		draw_dashed_line(bend, b, ink, 2, 7)
	var compass := Vector2(size.x * 0.13, size.y * 0.25)
	draw_arc(compass, 21, 0, TAU, 32, ink, 1.0, true)
	draw_colored_polygon(PackedVector2Array([compass + Vector2(0, -25), compass + Vector2(5, 0), compass + Vector2(0, 23), compass + Vector2(-5, 0)]), Color("#884d4e"))
	for i in 7:
		var foot := Vector2(size.x * (0.31 + i * 0.059), size.y * (0.26 + cos(i * 1.2) * 0.065))
		draw_polyline(PackedVector2Array([foot + Vector2(-14, 6), foot + Vector2(0, -12), foot + Vector2(15, 6)]), ink, 1.2, true)
	for i in POINTS.size():
		var point: Vector2 = POINTS[i] * size
		var complete: bool = Journey.progress.story[i] == 3
		var unlocked: bool = Journey.is_unlocked(i)
		var tone := Color("#93601f") if i == chapter else (Color("#385747") if complete else Color("#6c605c"))
		draw_circle(point, 11, tone)
		draw_circle(point, 7, Color("#e8d5a9"))
		if complete:
			draw_polyline(PackedVector2Array([point+Vector2(-4,0),point+Vector2(-1,3),point+Vector2(5,-4)]), tone, 2.2, true)
		elif not unlocked:
			draw_arc(point+Vector2(0,-1), 3.6, PI, TAU, 12, tone, 1.2, true)
			draw_rect(Rect2(point+Vector2(-4,-1),Vector2(8,6)), tone)
		elif i == chapter:
			draw_circle(point, 5, Color("#d59f44"))
		var label := tr(Journey.NAMES[i])
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_string(font, Vector2(clampf(point.x - width * 0.5, 0.0, maxf(0.0, size.x - width)), point.y + 33), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, tone)
		var status := tr("CURRENT" if i == chapter else ("COMPLETED" if complete else ("OPEN" if unlocked else "LOCKED")))
		width = font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, Vector2(clampf(point.x - width * 0.5, 0.0, maxf(0.0, size.x - width)), point.y + 55), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tone)

func _gui_input(event: InputEvent) -> void:
	if not world_map or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for index in POINTS.size():
		var point: Vector2 = POINTS[index] * size
		var label_length := Storybook.LETTERS.get_string_size(tr(Journey.NAMES[index]), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var hit_area := Rect2(point - Vector2(maxf(24.0, label_length * 0.5), 20.0), Vector2(maxf(48.0, label_length), 78.0))
		if hit_area.has_point(event.position):
			accept_event()
			if index != chapter and Journey.is_unlocked(index):
				destination_selected.emit(index)
			return
