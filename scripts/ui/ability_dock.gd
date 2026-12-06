extends Control
## The weapon bar at the bottom of the screen: 1 fists or sword, 2 ice staff, Q frost wave.
## Shows which weapon is in hand, the cooldowns, and lights up the wave when it unlocks.

const Storybook := preload("res://scripts/ui/storybook.gd")
const SLOT := 78.0
const GAP := 12.0
const PAD := Vector2(30, 13)
const KEYS := ["1", "2", "Q"]
const SIZE := Vector2(PAD.x * 2 + SLOT * 3 + GAP * 2, PAD.y * 2 + SLOT)

var player: CharacterBody3D
var _ribbon := Storybook.inventory_bar()
var _frame := _outline()
var _wave_open := false
var _unlock_glow := 0.0
var _time := 0.0

static func _outline() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.shadow_color = Color(0.98, 0.8, 0.4, 0.45)
	style.shadow_size = 6
	return style

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_time += delta
	if is_instance_valid(player):
		var open: bool = player.crown_rank >= 2
		# Light the wave up when it unlocks during play, not when a save already has it.
		if open and not _wave_open and _time > 0.5:
			_unlock_glow = 3.0
		_wave_open = open
	_unlock_glow = maxf(0.0, _unlock_glow - delta)
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(player):
		return
	draw_style_box(_ribbon, Rect2(Vector2.ZERO, SIZE))
	var kinds: Array[int] = [Storybook.Icon.SWORD if player.crown_rank > 0 else Storybook.Icon.FIST, Storybook.Icon.STAFF, Storybook.Icon.WAVE]
	for i in 3:
		var corner := PAD + Vector2(i * (SLOT + GAP), 0)
		var box := Rect2(corner, Vector2(SLOT, SLOT))
		var locked: bool = i == 2 and not _wave_open
		var chosen: bool = i < 2 and (i == 1) == player.magic_selected
		if i == 2 and _unlock_glow > 0.0:
			var pulse := 0.5 + 0.5 * sin(_time * 9.0)
			draw_circle(box.get_center(), SLOT * 0.62, Color(0.6, 0.88, 1.0, 0.45 * pulse * minf(_unlock_glow, 1.0)))
		draw_texture_rect(Storybook.SLOT_ACTIVE if chosen else Storybook.INVENTORY_SLOT, box, false)
		if chosen:
			_frame.border_color = Color("#f9cc68")
			draw_style_box(_frame, box.grow(-3))
		var art := box.grow(-15)
		draw_texture_rect(Storybook.icon(kinds[i]), art, false, Color(0.45, 0.5, 0.55, 0.85) if locked else Color.WHITE)
		if locked:
			_padlock(box.get_center() + Vector2(0, 2))
		elif i == 2:
			_cooldown(box.get_center(), player.wave_cooldown / player.FROST_WAVE_COOLDOWN)
		elif chosen:
			var duration: float = player.MAGIC_COOLDOWN if i == 1 else (player.SWORD_COOLDOWN if player.crown_rank > 0 else player.MELEE_COOLDOWN)
			_cooldown(box.get_center(), player.attack_cooldown / duration)
		_key_badge(Vector2(box.get_center().x, box.end.y - 2), KEYS[i], chosen or (i == 2 and not locked))

## A small dark keycap on the slot's lower edge.
func _key_badge(center: Vector2, key: String, lit: bool) -> void:
	var font := Storybook.LETTERS
	var width := maxf(26.0, font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 14.0)
	var cap := Rect2(center - Vector2(width * 0.5, 13), Vector2(width, 24))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1b2130")
	style.border_color = Color("#f2c66d") if lit else Color("#8d96a3")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	draw_style_box(style, cap)
	var text_width := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(font, Vector2(center.x - text_width * 0.5, cap.end.y - 6), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#ffe7ad") if lit else Color("#dfe5ea"))

func _padlock(center: Vector2) -> void:
	draw_arc(center + Vector2(0, -6), 8.0, PI, TAU, 14, Color("#1b2130"), 6.0, true)
	draw_arc(center + Vector2(0, -6), 8.0, PI, TAU, 14, Color("#c9d2da"), 2.6, true)
	var body := Rect2(center + Vector2(-12, -6), Vector2(24, 19))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#c9d2da")
	style.border_color = Color("#1b2130")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	draw_style_box(style, body)
	draw_circle(body.get_center() + Vector2(0, -1), 2.6, Color("#1b2130"))

func _cooldown(center: Vector2, remaining: float) -> void:
	if remaining <= 0.0:
		return
	var shape := PackedVector2Array([center])
	for segment in 29:
		var angle := -PI * 0.5 + TAU * remaining * segment / 28.0
		shape.append(center + Vector2.from_angle(angle) * 30.0)
	draw_colored_polygon(shape, Color("#101629af"))
