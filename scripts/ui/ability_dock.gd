extends Control

const Storybook := preload("res://scripts/ui/storybook.gd")
const BOX := Vector2(73, 73)

var player: CharacterBody3D

func _gui_input(event: InputEvent) -> void:
	if not is_instance_valid(player) or not player.active or not player.controls_captured or not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if not button.pressed:
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		player.select_weapon(false)
		accept_event()
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		player.select_weapon(true)
		accept_event()
		return
	if button.button_index != MOUSE_BUTTON_LEFT:
		return
	for index in range(3):
		var slot := Rect2(Vector2(21 + index * 86, 0), BOX)
		if not slot.has_point(button.position):
			continue
		match index:
			0: player.select_weapon(false)
			1: player.select_weapon(true)
			2: player.request_frost_wave()
		accept_event()
		return
func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(player):
		return
	var keys := ["UI_WHEEL_UP", "UI_WHEEL_DOWN", "Q"]
	var kind: Array[int] = [Storybook.Icon.SWORD if player.crown_rank > 0 else Storybook.Icon.FIST, Storybook.Icon.STAFF, Storybook.Icon.WAVE]
	for i in 3:
		var point := Vector2(21 + i * 86, 0)
		var locked: bool = i == 2 and player.crown_rank < 2
		var chosen: bool = i < 2 and (i == 1) == player.magic_selected
		draw_texture_rect(Storybook.SLOT, Rect2(point, BOX), false)
		draw_texture_rect(Storybook.icon(kind[i]), Rect2(point + Vector2(4, 1), Vector2(65, 65)), false, Color("#84959e") if locked else Color.WHITE)
		if chosen:
			var frame := PackedVector2Array([Vector2(12, 6), Vector2(58, 4), Vector2(68, 13), Vector2(69, 57), Vector2(61, 67), Vector2(13, 69), Vector2(5, 60), Vector2(5, 16), Vector2(12,6)])
			for n in frame.size():
				frame[n] += point
			draw_polyline(frame, Color("#f9cc68"), 2.8, true)
		if i == 2:
			_cooldown(point + BOX * 0.5, player.wave_cooldown / player.FROST_WAVE_COOLDOWN)
		elif chosen:
			var duration: float = player.MAGIC_COOLDOWN if i == 1 else (player.SWORD_COOLDOWN if player.crown_rank > 0 else player.MELEE_COOLDOWN)
			_cooldown(point + BOX * 0.5, player.attack_cooldown / duration)
		var caption := tr(keys[i])
		if locked:
			caption += " · " + tr("UI_LOCKED_SHORT")
		var width := Storybook.LETTERS.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var base := point + Vector2((BOX.x - width) * 0.5, 90)
		draw_string_outline(Storybook.LETTERS, base, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color("#191c27"))
		draw_string(Storybook.LETTERS, base, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("#ffe7ad") if chosen else Color("#e8eced"))

func _cooldown(center: Vector2, remaining: float) -> void:
	if remaining <= 0.0:
		return
	var shape := PackedVector2Array([center])
	for segment in 29:
		var angle := -PI * 0.5 + TAU * remaining * segment / 28.0
		shape.append(center + Vector2.from_angle(angle) * 28.0)
	draw_colored_polygon(shape, Color("#101629af"))
