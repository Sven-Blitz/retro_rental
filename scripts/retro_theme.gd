extends RefCounted
## Shared, high-contrast controls for couch distance and touch input.
const NAVY := Color("101d32")
const PANEL := Color("172b44")
const BORDER := Color("36516d")
const GOLD := Color("efbd56")
const CREAM := Color("f6eddc")
const MUTED := Color("a9bbd1")
const TEAL := Color("79c8ba")

const PRIMARY_OPTIONS := ["blue", "forest", "plum", "burgundy", "slate", "espresso"]
const ALTERNATE_OPTIONS := ["gold", "aqua", "coral", "lavender", "lime", "ice blue", "rose", "silver"]
const PRIMARY_COLORS := {"blue": NAVY, "forest": Color("112d23"), "plum": Color("2c193a"),
	"burgundy": Color("351b27"), "slate": Color("242a33"), "espresso": Color("2d2119")}
const ALTERNATE_COLORS := {"gold": GOLD, "aqua": Color("71eadb"), "coral": Color("ffae94"),
	"lavender": Color("d5b9ff"), "lime": Color("d8ee83"), "ice blue": Color("9ddaff"),
	"rose": Color("ffb5d3"), "silver": Color("dde5ee")}
# Only brand paint is recolored. Artwork, safety/error colors, route arrows,
# lighting, and distinct department markers stay unchanged.
const PRIMARY_PAINT := {
	NAVY: true, PANEL: true, BORDER: true, Color("213650"): true, Color("254b6a"): true,
	Color("1a2638"): true, Color("26374b"): true, Color("192b49"): true, Color("172335"): true,
	Color("26354a"): true, Color("19385a"): true, Color("172a3c"): true, Color("183148"): true,
	Color("24425c"): true, Color("182d43"): true, Color("244a80"): true, Color("193b89"): true,
	Color("142541"): true, Color("19304f"): true, Color("263d78"): true, Color("41618c"): true,
	Color(0.025, 0.045, 0.08): true, Color(0.035, 0.075, 0.13): true, Color(0.055, 0.09, 0.16): true}
const ALTERNATE_PAINT := {GOLD: true, Color("ffda83"): true, Color("f9d58c"): true,
	Color("fff2cc"): true, Color("ffda74"): true, Color("d2b66e"): true, Color(0.94, 0.74, 0.34): true}

static var _primary: String = "blue"
static var _alternate: String = "gold"
static var _resolved := {}
# Existing styles and shared GPU materials update in place; do not rebuild the store.
static var _bindings := {}
static var _writes_since_cleanup := 0

static func color(reference: Color) -> Color:
	if not _resolved.has(reference):
		_resolved[reference] = palette_color(reference, _primary, _alternate)
	return _resolved[reference]

static func palette_color(reference: Color, primary_name: String, alternate_name: String) -> Color:
	var opaque := Color(reference, 1.0)
	if PRIMARY_PAINT.has(opaque) and primary_name != "blue":
		var primary: Color = PRIMARY_COLORS.get(primary_name, NAVY)
		# Preserve the lightness steps between the backdrop, controls and trim.
		var saturation := clampf(primary.s * opaque.s / NAVY.s, 0.0, 1.0)
		if primary_name == "slate":
			saturation = minf(saturation, 0.20)
		return Color.from_hsv(primary.h, saturation, clampf(primary.v + opaque.v - NAVY.v, 0.0, 1.0), reference.a)
	if ALTERNATE_PAINT.has(opaque) and alternate_name != "gold":
		var accent: Color = ALTERNATE_COLORS.get(alternate_name, GOLD)
		# Gold's brighter variants become lighter tints of the chosen accent.
		var tint := clampf((GOLD.s - opaque.s) / GOLD.s, 0.0, 0.75)
		return Color(accent.lightened(tint), reference.a)
	return reference

static func use_palette(primary: String, alternate: String) -> void:
	primary = primary if PRIMARY_COLORS.has(primary) else "blue"
	alternate = alternate if ALTERNATE_COLORS.has(alternate) else "gold"
	if _primary == primary and _alternate == alternate:
		return
	_primary = primary
	_alternate = alternate
	_resolved.clear()
	_clean_bindings()
	for binding in _bindings.values():
		var object: Object = binding[0].get_ref()
		for property in binding[1]:
			_write_color(object, property, color(binding[1][property]))

static func _clean_bindings() -> void:
	for id in _bindings.keys():
		if _bindings[id][0].get_ref() == null:
			_bindings.erase(id)
	_writes_since_cleanup = 0

static func _write_color(object: Object, property: String, value: Color) -> void:
	if property.begins_with("@"):
		object.add_theme_color_override(property.substr(1), value)
	else:
		object.set(property, value)

static func paint(object: Object, property: String, reference: Color) -> void:
	var opaque := Color(reference, 1.0)
	if PRIMARY_PAINT.has(opaque) or ALTERNATE_PAINT.has(opaque):
		_write_color(object, property, color(reference))
		var id := object.get_instance_id()
		if not _bindings.has(id):
			_bindings[id] = [weakref(object), {}]
			_writes_since_cleanup += 1
			if _writes_since_cleanup >= 256:
				_clean_bindings()
		_bindings[id][1][property] = reference
	else:
		var id := object.get_instance_id()
		if _bindings.has(id):
			_bindings[id][1].erase(property)
		_write_color(object, property, reference)

static func ink(control: Control, property: String, reference: Color) -> void:
	paint(control, "@" + property, reference)

static func surface(fill: Color, border: Color, radius: int = 12, margin: int = 16) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	paint(style, "bg_color", fill)
	paint(style, "border_color", border)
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
			paint(style, "border_color", Color("fff2cc"))
			style.set_border_width_all(3)
		control.add_theme_stylebox_override(state, style)
	var foreground := NAVY if primary else CREAM
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		ink(control, color_name, foreground)
	control.add_theme_color_override("font_disabled_color", MUTED)

static func progress(bar: ProgressBar) -> void:
	var background := surface(Color("213650"), BORDER, 8, 0)
	var fill := surface(GOLD, Color("f9d58c"), 8, 0)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_color_override("font_color", Color.WHITE)
	ink(bar, "font_outline_color", NAVY)
	bar.add_theme_constant_override("outline_size", 5)

const TICKET_LOGO = preload("res://assets/retro_rentals_ticket.png")

static func logo(height: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = TICKET_LOGO
	icon.custom_minimum_size = Vector2(height * float(TICKET_LOGO.get_width()) / TICKET_LOGO.get_height(), height)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon
