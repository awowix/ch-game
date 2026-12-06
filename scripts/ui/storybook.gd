extends RefCounted

const FONT: FontFile = preload("res://assets/fonts/kurale/Kurale-Regular.ttf")
const LETTERS: FontFile = preload("res://assets/ui/main_menu/Alegreya.ttf")
const PARCHMENT: Texture2D = preload("res://assets/ui/parchment_scroll.svg")
const BUTTON_WOOD: Texture2D = preload("res://assets/ui/menu_button.svg")
const BUTTON_HOVER: Texture2D = preload("res://assets/ui/menu_button_hover.svg")
const INVENTORY_BAR: Texture2D = preload("res://assets/ui/inventory_ribbon.svg")
const NIGHT: Texture2D = preload("res://assets/ui/storybook/dark-card.svg")
const SLOT: Texture2D = preload("res://assets/ui/inventory_slot.svg")
enum Icon { HEART, SHARD, EMPTY_SHARD, FIST, SWORD, ICE, WAVE, SCROLL, CROWN, STAFF }
const SLOT_ACTIVE: Texture2D = preload("res://assets/ui/inventory_slot_active.svg")
const CROSSHAIR: Texture2D = preload("res://assets/ui/crosshair.svg")
## One drawing per weapon, shared by the ability dock, the inventory and the controls book.
const WEAPON_ICONS := {
	Icon.FIST: preload("res://assets/ui/icon_fist.svg"),
	Icon.SWORD: preload("res://assets/ui/icon_sword.svg"),
	Icon.STAFF: preload("res://assets/ui/icon_snow_staff.svg"),
	Icon.WAVE: preload("res://assets/ui/icon_frost_wave.svg"),
}
const BOOK := preload("res://assets/ui/storybook/book.png")
const ICONS := preload("res://assets/ui/storybook/icons.png")
const MOVES := preload("res://assets/ui/storybook/movement.png")
const CURSOR: Texture2D = preload("res://assets/ui/storybook/cursor.svg")

static var _panel_paper: StyleBoxTexture
static var _panel_dark: StyleBoxTexture
static var _button_style: StyleBoxTexture
static var _button_hover_style: StyleBoxTexture
static var _icons: Dictionary[int, AtlasTexture] = {}
static var _moves: Dictionary[int, AtlasTexture] = {}
static var _cursor_set := false

static func _texture_box(texture: Texture2D, edge: float, pad_x: float, pad_y: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, edge)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style

static func panel(paper := true) -> StyleBoxTexture:
	if paper:
		if _panel_paper == null:
			_panel_paper = _texture_box(PARCHMENT, 46, 58, 48)
		return _panel_paper
	if _panel_dark == null:
		_panel_dark = _texture_box(NIGHT, 25, 28, 22)
	return _panel_dark

static func inventory_bar() -> StyleBoxTexture:
	return _texture_box(INVENTORY_BAR, 30, 16, 12)

static func skin(paper := false) -> Theme:
	var theme := Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 20
	theme.set_stylebox("panel", "PanelContainer", panel(paper))
	theme.set_stylebox("panel", "PopupMenu", panel(false))
	theme.set_stylebox("panel", "AcceptDialog", panel(false))
	var ink := Color("#39261c") if paper else Color("#f5ebd4")
	theme.set_color("font_color", "Label", ink)
	theme.set_color("font_color", "Button", Color("#4b3223"))
	theme.set_color("font_hover_color", "Button", Color("#39291f"))
	theme.set_color("font_pressed_color", "Button", Color("#70432c"))
	theme.set_color("font_focus_color", "Button", Color("#39291f"))
	theme.set_color("font_color", "PopupMenu", Color("#f5ebd4"))
	theme.set_color("font_hover_color", "PopupMenu", Color("#f2c879"))
	if _button_style == null:
		_button_style = _texture_box(BUTTON_WOOD, 24, 22, 9)
	if _button_hover_style == null:
		_button_hover_style = _texture_box(BUTTON_HOVER, 24, 22, 9)
	for state in ["normal", "hover", "pressed", "focus"]:
		theme.set_stylebox(state, "Button", _button_style if state == "normal" else _button_hover_style)
	theme.set_stylebox("normal", "OptionButton", _button_style)
	theme.set_stylebox("hover", "OptionButton", _button_hover_style)
	theme.set_stylebox("pressed", "OptionButton", _button_style)
	theme.set_stylebox("focus", "OptionButton", _button_hover_style)
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#847263")
	track.set_corner_radius_all(5)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#bd8742")
	fill.set_corner_radius_all(5)
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return theme

static func icon(index: int) -> Texture2D:
	if WEAPON_ICONS.has(index):
		return WEAPON_ICONS[index]
	if not _icons.has(index):
		var atlas := AtlasTexture.new()
		atlas.atlas = ICONS
		var cell := ICONS.get_size() / 3.0
		atlas.region = Rect2(Vector2(index % 3, floori(index / 3.0)) * cell, cell)
		atlas.filter_clip = true
		_icons[index] = atlas
	return _icons[index]

static func move(index: int) -> Texture2D:
	if not _moves.has(index):
		var atlas := AtlasTexture.new()
		atlas.atlas = MOVES
		var cell := MOVES.get_size() / Vector2(3, 2)
		atlas.region = Rect2(Vector2(index % 3, floori(index / 3.0)) * cell, cell)
		atlas.filter_clip = true
		_moves[index] = atlas
	return _moves[index]

static func clear_cursor() -> void:
	_cursor_set = false
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(null, shape)

## The quill pointer for menus. In play the pointer is captured and the crosshair aims instead.
static func cursor() -> void:
	if _cursor_set:
		return
	_cursor_set = true
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(CURSOR, shape, Vector2(5, 3))

static func ink(label: Label, font_size: int, tone := Color("#f5ebd4"), outline := 5) -> void:
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tone)
	label.add_theme_color_override("font_outline_color", Color("#18202d"))
	label.add_theme_constant_override("outline_size", outline)

static func image(texture: Texture2D, minimum := Vector2.ZERO) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = minimum
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
