extends CanvasLayer
const RetroTheme = preload("res://scripts/retro_theme.gd")
const DeviceSettings = preload("res://scripts/device_settings.gd")

signal apply_requested(values: Dictionary)
signal cancel_requested

var draft: Dictionary = {}
var choices: Dictionary = {}
var description: Label
var error_label: Label
var apply_button: Button
var reset_button: Button
var cancel_button: Button
var panel: PanelContainer
var preview_surface: StyleBoxFlat
var preview_accent: StyleBoxFlat
var preview_label: Label

func _ready() -> void:
	layer = 4
	var background := ColorRect.new()
	RetroTheme.paint(background, "color", Color(0.025, 0.045, 0.08, 0.94))
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(960, 600)
	panel.add_theme_stylebox_override("panel", RetroTheme.surface(RetroTheme.NAVY, RetroTheme.BORDER, 14, 24))
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var header := HBoxContainer.new()
	header.add_child(RetroTheme.logo(56))
	var heading := Label.new()
	heading.text = "Device settings"
	heading.add_theme_font_size_override("font_size", 32)
	heading.add_theme_color_override("font_color", RetroTheme.CREAM)
	header.add_child(heading)
	content.add_child(header)
	var hint := Label.new()
	hint.text = "Select to cycle. On either color choice, press Right to jump to Save & return."
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", RetroTheme.MUTED)
	content.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 390
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	for group in DeviceSettings.GROUPS:
		var group_label := Label.new()
		group_label.text = group
		RetroTheme.ink(group_label, "font_color", RetroTheme.GOLD)
		rows.add_child(group_label)
		for key in DeviceSettings.GROUPS[group]:
			_add_choice(rows, key, DeviceSettings.LABELS[key], DeviceSettings.OPTIONS[key])
			if key == "graphics":
				description = Label.new()
				description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				description.add_theme_font_size_override("font_size", 16)
				description.add_theme_color_override("font_color", RetroTheme.MUTED)
				rows.add_child(description)
		if group == "Appearance":
			_add_color_preview(rows)
	error_label = Label.new()
	error_label.add_theme_color_override("font_color", Color("ffb08c"))
	error_label.add_theme_font_size_override("font_size", 17)
	error_label.hide()
	content.add_child(error_label)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	content.add_child(footer)
	reset_button = _button("Reset defaults", _reset)
	footer.add_child(reset_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	cancel_button = _button("Cancel", func(): cancel_requested.emit())
	footer.add_child(cancel_button)
	apply_button = _button("Save & return", func(): apply_requested.emit(draft.duplicate()), true)
	footer.add_child(apply_button)
	# Explicit vertical navigation for TV remotes, with horizontal movement in footer.
	var ordered: Array[Button] = []
	for key in choices:
		ordered.append(choices[key])
	ordered.append(apply_button)
	for i in range(ordered.size()):
		ordered[i].focus_neighbor_top = ordered[i].get_path_to(ordered[maxi(i - 1, 0)])
		ordered[i].focus_neighbor_bottom = ordered[i].get_path_to(ordered[mini(i + 1, ordered.size() - 1)])
	for button in [reset_button, cancel_button]:
		button.focus_neighbor_top = button.get_path_to(choices["subtitle_position"])
		button.focus_neighbor_bottom = button.get_path_to(button)
	reset_button.focus_neighbor_right = reset_button.get_path_to(cancel_button)
	cancel_button.focus_neighbor_left = cancel_button.get_path_to(reset_button)
	cancel_button.focus_neighbor_right = cancel_button.get_path_to(apply_button)
	apply_button.focus_neighbor_left = apply_button.get_path_to(cancel_button)
	for key in ["primary_color", "alternate_color"]:
		var button: Button = choices[key]
		button.focus_neighbor_right = button.get_path_to(apply_button)
	visible = false

func _add_color_preview(parent: VBoxContainer) -> void:
	var preview := PanelContainer.new()
	preview_surface = StyleBoxFlat.new()
	preview_surface.set_corner_radius_all(8)
	preview_surface.set_border_width_all(2)
	preview_surface.content_margin_left = 16
	preview_surface.content_margin_right = 16
	preview_surface.content_margin_top = 7
	preview_surface.content_margin_bottom = 7
	preview.add_theme_stylebox_override("panel", preview_surface)
	parent.add_child(preview)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	preview.add_child(row)
	var caption := Label.new()
	caption.text = "Color preview"
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_theme_color_override("font_color", RetroTheme.CREAM)
	row.add_child(caption)
	var chip := PanelContainer.new()
	chip.custom_minimum_size.x = 190
	preview_accent = StyleBoxFlat.new()
	preview_accent.set_corner_radius_all(6)
	chip.add_theme_stylebox_override("panel", preview_accent)
	row.add_child(chip)
	preview_label = Label.new()
	preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(preview_label)

func _button(caption: String, action: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 21)
	RetroTheme.button(button, primary)
	button.pressed.connect(action)
	return button

func _add_choice(parent: VBoxContainer, key: String, caption: String, options: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", RetroTheme.CREAM)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var button := _button("", func(): _cycle(key, options))
	button.custom_minimum_size.x = 250
	row.add_child(button)
	choices[key] = button

func open(values: Dictionary) -> void:
	draft = DeviceSettings.validate(values)
	error_label.hide()
	_refresh()
	visible = true
	choices["primary_color"].grab_focus()

func _cycle(key: String, options: Array) -> void:
	var index := options.find(draft[key])
	draft[key] = options[(index + 1) % options.size()]
	error_label.hide()
	_refresh()

func _reset() -> void:
	draft = DeviceSettings.DEFAULTS.duplicate()
	error_label.hide()
	_refresh()

func show_error(message: String) -> void:
	error_label.text = message
	error_label.show()

func _speed_label(value: float) -> String:
	if is_equal_approx(value, 0.65):
		return "Slow"
	if is_equal_approx(value, 1.35):
		return "Fast"
	return "Normal"

func _refresh() -> void:
	var primary: Color = RetroTheme.PRIMARY_COLORS[draft["primary_color"]]
	var alternate: Color = RetroTheme.ALTERNATE_COLORS[draft["alternate_color"]]
	preview_surface.bg_color = primary
	preview_surface.border_color = alternate
	preview_accent.bg_color = alternate
	preview_label.text = str(draft["alternate_color"]).capitalize()
	preview_label.add_theme_color_override("font_color", primary)
	choices["graphics"].text = str(draft["graphics"]).capitalize() + "  ›"
	match draft["graphics"]:
		"performance":
			description.text = "75% 3D resolution; rack contact shadows off. Reduces GPU workload."
		"balanced":
			description.text = "100% 3D resolution and contact shadows. Original store appearance."
		"quality":
			description.text = "125% 3D resolution and contact shadows. Sharper edges; more GPU work."
	choices["fps"].text = ("Display default" if int(draft["fps"]) == 0 else "%d FPS" % draft["fps"]) + "  ›"
	choices["walk"].text = _speed_label(float(draft["walk"])) + "  ›"
	choices["look"].text = _speed_label(float(draft["look"])) + "  ›"
	for key in choices:
		if key in ["graphics", "fps", "walk", "look"]:
			continue
		var value = draft[key]
		var caption := ("On" if value else "Off") if value is bool else str(value).capitalize()
		if key == "timeout":
			caption += " sec"
		elif key == "cover_resolution":
			caption += " px"
			if value == 140:
				caption += " (slightly sharper)"
		elif key == "cache_budget_mb":
			caption = "Unlimited" if value == 0 else "%d MB" % value
		elif key == "msaa":
			caption = "Off" if value == 0 else "%dx" % value
		elif key in ["audio_language", "subtitle_language"]:
			caption = {"en": "English", "es": "Spanish", "fr": "French", "de": "German", "ja": "Japanese"}.get(value, caption)
		choices[key].text = caption + "  ›"
