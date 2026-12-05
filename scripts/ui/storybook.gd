extends RefCounted

const LETTERS := preload("res://assets/ui/main_menu/Alegreya.ttf")
const PAPER := preload("res://assets/ui/main_menu/parchment.png")
const NIGHT := preload("res://assets/ui/storybook/dark-card.svg")
const SLOT := preload("res://assets/ui/storybook/slot.svg")
const BRUSH := preload("res://assets/ui/main_menu/selection.png")
const STAFF_ICON := preload("res://assets/ui/storybook/frostwood_staff.svg")
const ICONS := preload("res://assets/ui/storybook/icons.png")
const MOVES := preload("res://assets/ui/storybook/movement.png")
const BOOK := preload("res://assets/ui/storybook/book.png")
const CURSORS := [
	preload("res://assets/ui/storybook/cursor.svg"),
	preload("res://assets/ui/storybook/interact.svg"),
	preload("res://assets/ui/storybook/magic_cursor.svg"),
]

enum Icon { HEART, SHARD, EMPTY_SHARD, FIST, SWORD, ICE, WAVE, SCROLL, CROWN, STAFF }
static var _icons: Dictionary[int, AtlasTexture] = {}
static var _cursor := -1
static var _moves: Dictionary[int, AtlasTexture] = {}

static func icon(index: int) -> Texture2D:
	if index == Icon.STAFF:
		return STAFF_ICON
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
	_cursor = -1
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(null, shape)

static func cursor(mode := 0) -> void:
	if _cursor == mode:
		return
	_cursor = mode
	var tip := Vector2(20, 20) if mode == 2 else Vector2(5, 3)
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(CURSORS[mode], shape, tip)

static func panel(paper := false) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = _panel_art() if paper else NIGHT
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 42 if paper else 25)
		var horizontal: bool = side in [SIDE_LEFT, SIDE_RIGHT]
		style.set_content_margin(side, (43 if horizontal else 44) if paper else (28 if horizontal else 22))
	return style

static var _small_paper: ImageTexture

static func _panel_art() -> Texture2D:
	if _small_paper == null:
		var image := PAPER.get_image()
		image.resize(480, 288, Image.INTERPOLATE_LANCZOS)
		_small_paper = ImageTexture.create_from_image(image)
	return _small_paper

static func ink(label: Label, font_size: int, tone := Color("#f5ebd4"), outline := 5) -> void:
	label.add_theme_font_override("font", LETTERS)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tone)
	label.add_theme_color_override("font_outline_color", Color("#18202d"))
	label.add_theme_constant_override("outline_size", outline)

static func skin(paper := false) -> Theme:
	var theme := Theme.new()
	theme.default_font = LETTERS
	theme.default_font_size = 21
	theme.set_stylebox("panel", "PanelContainer", panel(paper))
	theme.set_stylebox("panel", "PopupMenu", panel(false))
	theme.set_stylebox("panel", "AcceptDialog", panel(false))
	theme.set_stylebox("embedded_border", "Window", panel(false))
	theme.set_stylebox("embedded_unfocused_border", "Window", panel(false))
	theme.set_color("title_color", "Window", Color("#f4d393"))
	var color := Color("#39261c") if paper else Color("#faebcc")
	theme.set_color("font_color", "Label", color)
	theme.set_color("font_color", "CheckButton", color)
	theme.set_color("font_color", "PopupMenu", Color("#faebcc"))
	theme.set_color("font_hover_color", "PopupMenu", Color("#2f1c17"))
	theme.set_constant("v_separation", "PopupMenu", 9)

	var wash := AtlasTexture.new()
	wash.atlas = BRUSH
	wash.region = Rect2(392, 177, 1768, 314)
	wash.filter_clip = true
	var paint := StyleBoxTexture.new()
	paint.texture = wash
	var idle := StyleBoxEmpty.new()
	for style: StyleBox in [paint, idle]:
		style.set_content_margin(SIDE_LEFT, 16)
		style.set_content_margin(SIDE_RIGHT, 16)
		style.set_content_margin(SIDE_TOP, 5)
		style.set_content_margin(SIDE_BOTTOM, 5)
	for control in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", control, idle)
		theme.set_stylebox("hover", control, paint)
		theme.set_stylebox("pressed", control, paint)
		theme.set_stylebox("focus", control, paint)
		theme.set_color("font_color", control, color)
		theme.set_color("font_hover_color", control, Color("#321d13"))
		theme.set_color("font_focus_color", control, Color("#321d13"))
		theme.set_color("font_pressed_color", control, Color("#321d13"))
	theme.set_stylebox("hover", "PopupMenu", paint)

	var track := StyleBoxLine.new()
	track.color = Color("#46636f")
	track.thickness = 4
	var fill := track.duplicate() as StyleBoxLine
	fill.color = Color("#cba365")
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return theme

static func image(texture: Texture2D, minimum := Vector2.ZERO) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = minimum
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
