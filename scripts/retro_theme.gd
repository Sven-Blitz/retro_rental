extends RefCounted
## Shared, high-contrast controls for couch distance and touch input.
const NAVY := Color("101d32")
const PANEL := Color("172b44")
const BORDER := Color("36516d")
const GOLD := Color("efbd56")
const CREAM := Color("f6eddc")
const MUTED := Color("a9bbd1")
const TEAL := Color("79c8ba")

static func surface(fill: Color, border: Color, radius: int = 12, margin: int = 16) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style

static func button(control: Button, primary: bool = false) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var fill := PANEL
		var edge := BORDER
		if primary:
			fill = GOLD if state == "normal" else Color("ffda83")
			edge = GOLD
		elif state in ["hover", "pressed"]:
			fill = Color("254b6a")
			edge = GOLD
		if state == "disabled":
			fill = Color("1a2638")
			edge = Color("26374b")
		var style := surface(fill, edge, 10, 12)
		style.content_margin_left = 18
		style.content_margin_right = 18
		style.content_margin_top = 7
		style.content_margin_bottom = 7
		if state == "focus":
			style.draw_center = false
			style.border_color = Color("fff2cc")
			style.set_border_width_all(3)
		control.add_theme_stylebox_override(state, style)
	var foreground := NAVY if primary else CREAM
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		control.add_theme_color_override(color_name, foreground)
	control.add_theme_color_override("font_disabled_color", MUTED)

static func progress(bar: ProgressBar) -> void:
	var background := surface(Color("213650"), BORDER, 8, 0)
	var fill := surface(GOLD, Color("f9d58c"), 8, 0)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_color_override("font_color", Color.WHITE)
	bar.add_theme_color_override("font_outline_color", NAVY)
	bar.add_theme_constant_override("outline_size", 5)

static func logo(side: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/retro_rental.svg")
	icon.custom_minimum_size = Vector2(side, side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon
