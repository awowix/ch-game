extends RefCounted

static var _parchment: Texture2D

static func panel() -> StyleBoxTexture:
	if _parchment == null:
		var image := Image.new()
		image.load_svg_from_string("""
<svg xmlns="http://www.w3.org/2000/svg" width="160" height="110" viewBox="0 0 160 110">
 <defs>
  <linearGradient id="wood" x2="0" y2="1"><stop stop-color="#714b36"/><stop offset="1" stop-color="#402c26"/></linearGradient>
  <linearGradient id="paper" x2="0" y2="1"><stop stop-color="#f5e6c4"/><stop offset=".51" stop-color="#ecdbb7"/><stop offset="1" stop-color="#e6c99e"/></linearGradient>
 </defs>
 <path d="M1 8L8 3 26 4 53 2 103 2 135 4 151 2 159 8 157 30 159 82 157 101 150 108 129 106 109 108 52 107 28 108 10 106 3 102 2 80 3 41Z" fill="url(#wood)" stroke="#382823" stroke-width="2"/>
 <path d="M7 11L14 7 21 10 29 7 49 8 85 7 125 7 133 9 150 7 154 12 152 28 154 43 153 66 154 91 152 99 145 103 137 100 130 103 95 102 65 103 37 102 25 103 17 100 10 102 7 96 9 81 7 55 8 25Z" fill="url(#paper)" stroke="#ab8259" stroke-width="1.3"/>
 <path d="M12 12l6 1m-5 4 9-2m-8 78 5 5m124-85 5 1m-8 2 5 1m0 80 5-5" fill="none" stroke="#ab8259" stroke-width="1" opacity=".8"/>
 <path d="M4 21l3-8 3 0 4-5 4 2 7-4 9-2-1 4-11 1-5 4-5-1-5 6m124-13 10 4 10-2 6 7-3 3-4-6-11 2-9-3" fill="#f2e8d7" opacity=".85"/>
</svg>
""")
		_parchment = ImageTexture.create_from_image(image)
	var style := StyleBoxTexture.new()
	style.texture = _parchment
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 26.0)
		style.set_content_margin(side, 17.0)
	style.set_content_margin(SIDE_LEFT, 23)
	style.set_content_margin(SIDE_RIGHT, 23)
	return style

static func skin() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 18
	theme.set_stylebox("panel", "PanelContainer", panel())
	theme.set_color("font_color", "Label", Color("#352820"))
	for state in ["normal", "hover", "pressed", "focus"]:
		var button := StyleBoxFlat.new()
		button.bg_color = Color("#35483f") if state == "normal" else Color("#6d4044")
		button.border_color = Color("#b28854")
		button.set_border_width_all(1)
		button.content_margin_left = 14
		button.content_margin_right = 14
		button.content_margin_top = 6
		button.content_margin_bottom = 6
		theme.set_stylebox(state, "Button", button)
		theme.set_color("font_color" if state == "normal" else "font_" + state + "_color", "Button", Color("#fff2cd"))
	return theme
