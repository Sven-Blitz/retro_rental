extends CanvasLayer
const RetroTheme = preload("res://scripts/retro_theme.gd")
const DeviceSettings = preload("res://scripts/device_settings.gd")

signal apply_requested(values: Dictionary)
signal cancel_requested
signal media_libraries_requested
var media_library_button: Button
var privacy_policy_button: Button
var licenses_button: Button
var licenses_panel: PanelContainer
var licenses_text: TextEdit
var licenses_close: Button
const PRIVACY_POLICY_URL := "https://retro-rental.pages.dev/privacy"

const AA_TEST_OPTIONS := [0, 2, 4]
var draft: Dictionary = {}
var choices: Dictionary = {}
var storefront_description: Label
var description: Label
var error_label: Label
var apply_button: Button
var reset_button: Button
var cancel_button: Button
var panel: PanelContainer
var preview_surface: StyleBoxFlat
var preview_accent: StyleBoxFlat
var preview_label: Label
var banner_editor: PanelContainer
var banner_input: LineEdit
var banner_keys: Array[Button] = []
var banner_uppercase := true
const BANNER_KEYS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-'&."
const BANNER_COLUMNS := 10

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
	hint.text = "Select to cycle a choice or edit the banner. Press Right on a color or storefront to jump to Save."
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
			_add_choice(rows, key, DeviceSettings.LABELS[key], DeviceSettings.OPTIONS.get(key, []))
			if key == "storefront":
				storefront_description = Label.new()
				storefront_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				storefront_description.add_theme_font_size_override("font_size", 16)
				storefront_description.add_theme_color_override("font_color", RetroTheme.MUTED)
				rows.add_child(storefront_description)
			if key == "graphics":
				description = Label.new()
				description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				description.add_theme_font_size_override("font_size", 16)
				description.add_theme_color_override("font_color", RetroTheme.MUTED)
				rows.add_child(description)
				_add_choice(rows, "aa_test", "Anti-aliasing (session test)", AA_TEST_OPTIONS)
				var aa_warning := Label.new()
				aa_warning.text = "MSAA activates only inside the store, at 100% 3D scale. Start with 2x. Restarting returns to the menu with AA Off."
				aa_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				aa_warning.add_theme_font_size_override("font_size", 16)
				aa_warning.add_theme_color_override("font_color", RetroTheme.MUTED)
				rows.add_child(aa_warning)
		if group == "Appearance":
			_add_color_preview(rows)
	error_label = Label.new()
	error_label.add_theme_color_override("font_color", Color("ffb08c"))
	error_label.add_theme_font_size_override("font_size", 17)
	error_label.hide()
	content.add_child(error_label)
	media_library_button = _button("Media libraries • Choose movies, TV, music and audiobooks", func(): media_libraries_requested.emit())
	rows.add_child(media_library_button)
	var privacy_heading := Label.new()
	privacy_heading.text = "Privacy & support"
	RetroTheme.ink(privacy_heading, "font_color", RetroTheme.GOLD)
	rows.add_child(privacy_heading)
	privacy_policy_button = _button("Privacy Policy • Open website", _open_privacy_policy)
	rows.add_child(privacy_policy_button)
	var privacy_hint := Label.new()
	privacy_hint.text = "retro-rental.pages.dev/privacy — On TVs without a browser, open this address on another device. Manage saved Plex data with sign-out and Android app storage settings."
	privacy_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	privacy_hint.add_theme_font_size_override("font_size", 16)
	privacy_hint.add_theme_color_override("font_color", RetroTheme.MUTED)
	rows.add_child(privacy_hint)
	licenses_button = _button("Open-source licenses", _open_licenses)
	rows.add_child(licenses_button)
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
	apply_button = _button("Save & return", func(): apply_requested.emit(draft.duplicate()))
	footer.add_child(apply_button)
	# Explicit vertical navigation for TV remotes, with horizontal movement in footer.
	var ordered: Array[Button] = []
	for key in choices:
		ordered.append(choices[key])
	ordered.append(media_library_button)
	ordered.append(privacy_policy_button)
	ordered.append(licenses_button)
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
	for key in ["primary_color", "alternate_color", "storefront"]:
		var button: Button = choices[key]
		button.focus_neighbor_right = button.get_path_to(apply_button)
	_build_banner_editor(center)
	_build_licenses_panel(center)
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

func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 21)
	RetroTheme.button(button)
	var update_style := _style_button_focus.bind(button)
	button.focus_entered.connect(update_style)
	button.focus_exited.connect(update_style)
	button.pressed.connect(action)
	return button

func _style_button_focus(button: Button) -> void:
	RetroTheme.button(button, button.has_focus() and not button.disabled)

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
	var action: Callable = _open_banner_editor if key == "store_banner" else func(): _cycle(key, options)
	var button := _button("", action)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size.x = 250
	row.add_child(button)
	choices[key] = button

func open(values: Dictionary, aa_samples: int = 0) -> void:
	banner_editor.hide()
	licenses_panel.hide()
	panel.show()
	draft = DeviceSettings.validate(values)
	draft["aa_test"] = aa_samples if aa_samples in AA_TEST_OPTIONS else 0
	error_label.hide()
	_refresh()
	visible = true
	choices["primary_color"].grab_focus()

func _build_banner_editor(center: CenterContainer) -> void:
	banner_editor = PanelContainer.new()
	banner_editor.custom_minimum_size = Vector2(850, 410)
	banner_editor.add_theme_stylebox_override("panel", RetroTheme.surface(RetroTheme.NAVY, RetroTheme.BORDER, 14, 24))
	center.add_child(banner_editor)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	banner_editor.add_child(rows)
	var title := Label.new()
	title.text = "Store banner text"
	title.add_theme_font_size_override("font_size", 30)
	rows.add_child(title)
	var hint := Label.new()
	hint.text = "%d characters maximum. Use the remote keyboard or tap the text field." % DeviceSettings.BANNER_LIMIT
	rows.add_child(hint)
	banner_input = LineEdit.new()
	banner_input.placeholder_text = DeviceSettings.DEFAULT_BANNER
	banner_input.max_length = DeviceSettings.BANNER_LIMIT
	banner_input.focus_mode = Control.FOCUS_CLICK
	banner_input.custom_minimum_size.y = 50
	banner_input.add_theme_font_size_override("font_size", 24)
	banner_input.text_submitted.connect(func(_text): _finish_banner_editor())
	rows.add_child(banner_input)

	var keyboard := GridContainer.new()
	keyboard.columns = BANNER_COLUMNS
	rows.add_child(keyboard)
	for index in range(BANNER_KEYS.length()):
		var letter := BANNER_KEYS.substr(index, 1)
		var key := _button(letter, _enter_banner_key.bind(index))
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		keyboard.add_child(key)
		banner_keys.append(key)
	var actions := HBoxContainer.new()
	rows.add_child(actions)
	var action_buttons: Array[Button] = [
		_button("Aa", _toggle_banner_case),
		_button("Space", _append_banner_text.bind(" ")),
		_button("Delete", _delete_banner_character),
		_button("Use default", _use_default_banner),
		_button("Cancel", func(): close_banner_editor()),
		_button("Done", _finish_banner_editor),
	]
	for control in action_buttons:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(control)
	for i in range(banner_keys.size()):
		var key := banner_keys[i]
		var col := i % BANNER_COLUMNS
		var first := i - col
		key.focus_neighbor_left = key.get_path_to(banner_keys[maxi(first, i - 1)])
		key.focus_neighbor_right = key.get_path_to(banner_keys[mini(first + BANNER_COLUMNS - 1, i + 1)])
		key.focus_neighbor_top = key.get_path_to(banner_keys[maxi(col, i - BANNER_COLUMNS)])
		var below: Button = banner_keys[i + BANNER_COLUMNS] if i + BANNER_COLUMNS < banner_keys.size() else action_buttons[mini(col * action_buttons.size() / BANNER_COLUMNS, action_buttons.size() - 1)]
		key.focus_neighbor_bottom = key.get_path_to(below)
	for index in range(action_buttons.size()):
		var action := action_buttons[index]
		var col := index * BANNER_COLUMNS / action_buttons.size()
		action.focus_neighbor_top = action.get_path_to(banner_keys[banner_keys.size() - BANNER_COLUMNS + col])
		action.focus_neighbor_bottom = action.get_path_to(action)
		action.focus_neighbor_left = action.get_path_to(action_buttons[maxi(0, index - 1)])
		action.focus_neighbor_right = action.get_path_to(action_buttons[mini(action_buttons.size() - 1, index + 1)])
	banner_editor.hide()

func _open_banner_editor() -> void:
	banner_input.text = str(draft["store_banner"])
	banner_input.caret_column = banner_input.text.length()
	banner_uppercase = true
	_refresh_banner_keys()
	panel.hide()
	banner_editor.show()
	banner_keys[0].grab_focus()

func close_banner_editor() -> bool:
	if licenses_panel.visible:
		_close_licenses()
		return true
	if not banner_editor.visible:
		return false
	banner_editor.hide()
	panel.show()
	choices["store_banner"].grab_focus()
	return true

func _finish_banner_editor() -> void:
	if not banner_editor.visible:
		return
	draft["store_banner"] = DeviceSettings.sanitize_banner(banner_input.text)
	_refresh()
	close_banner_editor()

func _toggle_banner_case() -> void:
	banner_uppercase = not banner_uppercase
	_refresh_banner_keys()

func _refresh_banner_keys() -> void:
	for i in range(banner_keys.size()):
		var letter := BANNER_KEYS.substr(i, 1)
		banner_keys[i].text = letter if banner_uppercase else letter.to_lower()

func _enter_banner_key(index: int) -> void:
	_append_banner_text(banner_keys[index].text)

func _append_banner_text(value: String) -> void:
	if banner_input.text.length() < DeviceSettings.BANNER_LIMIT:
		banner_input.text += value
		banner_input.caret_column = banner_input.text.length()

func _delete_banner_character() -> void:
	banner_input.text = banner_input.text.left(maxi(0, banner_input.text.length() - 1))
	banner_input.caret_column = banner_input.text.length()

func _use_default_banner() -> void:
	banner_input.clear()

func _cycle(key: String, options: Array) -> void:
	var index := options.find(draft[key])
	draft[key] = options[(index + 1) % options.size()]
	error_label.hide()
	_refresh()

func _reset() -> void:
	draft = DeviceSettings.DEFAULTS.duplicate()
	draft["aa_test"] = 0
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
	storefront_description.text = DeviceSettings.StorefrontDesign.DESCRIPTIONS[draft["storefront"]]
	choices["graphics"].text = str(draft["graphics"]).capitalize() + "  ›"
	match draft["graphics"]:
		"performance":
			description.text = "75% 3D resolution; rack contact shadows off. Open racks with a wider wire grid."
		"balanced":
			description.text = "100% 3D resolution and contact shadows. Detailed open wire baskets."
		"quality":
			description.text = "125% 3D resolution and contact shadows. Sharper edges and a finer welded grid."
	choices["fps"].text = ("Display default" if int(draft["fps"]) == 0 else "%d FPS" % draft["fps"]) + "  ›"
	choices["walk"].text = _speed_label(float(draft["walk"])) + "  ›"
	choices["look"].text = _speed_label(float(draft["look"])) + "  ›"
	for key in choices:
		if key in ["graphics", "fps", "walk", "look"]:
			continue
		var value = draft[key]
		var caption := ("On" if value else "Off") if value is bool else str(value).capitalize()
		if key == "aa_test":
			caption = "Off" if value == 0 else "%dx MSAA" % value
		if key == "departments":
			caption = "Genres" if value == "genres only" else "Genres & Collections"
		if key == "storefront":
			caption = DeviceSettings.StorefrontDesign.TITLES[value]
		if key == "store_banner":
			caption = str(value)
		elif key == "timeout":
			caption += " sec"
		elif key == "cover_resolution":
			if value == DeviceSettings.AUTO_SHELF_RESOLUTION:
				caption = "Device default (%d px)" % DeviceSettings.shelf_resolution(value)
			else:
				caption += " px"
			if value == 140:
				caption += " (slightly sharper)"
		elif key == "cache_budget_mb":
			caption = "Unlimited" if value == 0 else "%d MB" % value
		elif key in ["audio_language", "subtitle_language"]:
			caption = {"en": "English", "es": "Spanish", "fr": "French", "de": "German", "ja": "Japanese"}.get(value, caption)
		choices[key].text = caption + "  ›"

func _open_privacy_policy() -> void:
	var result := OS.shell_open(PRIVACY_POLICY_URL)
	if result != OK:
		show_error("Open " + PRIVACY_POLICY_URL + " on a phone or computer.")

func set_media_libraries_available(available: bool) -> void:
	media_library_button.disabled = not available
	_style_button_focus(media_library_button)
	# Skip the disabled media selector on cold launch; keep privacy reachable by D-pad.
	var last_choice: Button = choices[choices.keys().back()]
	last_choice.focus_neighbor_bottom = last_choice.get_path_to(media_library_button if available else privacy_policy_button)
	privacy_policy_button.focus_neighbor_top = privacy_policy_button.get_path_to(media_library_button if available else last_choice)


func _build_licenses_panel(center: CenterContainer) -> void:
	licenses_panel = PanelContainer.new()
	licenses_panel.custom_minimum_size = Vector2(960, 600)
	licenses_panel.add_theme_stylebox_override("panel", RetroTheme.surface(RetroTheme.NAVY, RetroTheme.BORDER, 14, 24))
	center.add_child(licenses_panel)
	var content := VBoxContainer.new()
	licenses_panel.add_child(content)
	var heading := Label.new()
	heading.text = "Open-source licenses"
	heading.add_theme_font_size_override("font_size", 30)
	content.add_child(heading)
	licenses_text = TextEdit.new()
	licenses_text.editable = false
	licenses_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	licenses_text.focus_mode = Control.FOCUS_NONE
	licenses_text.custom_minimum_size.y = 440
	licenses_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	licenses_text.add_theme_font_size_override("font_size", 16)
	content.add_child(licenses_text)
	var controls := HBoxContainer.new()
	content.add_child(controls)
	var prev := _button("Previous page", func(): licenses_text.scroll_vertical = maxf(0.0, licenses_text.scroll_vertical - licenses_text.get_visible_line_count()))
	var next := _button("Next page", func(): licenses_text.scroll_vertical += licenses_text.get_visible_line_count())
	licenses_close = _button("Back to settings", _close_licenses)
	var buttons: Array[Button] = [prev, next, licenses_close]
	for i in range(buttons.size()):
		var button: Button = buttons[i]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		controls.add_child(button)
	for i in range(buttons.size()):
		var button: Button = buttons[i]
		button.focus_neighbor_left = button.get_path_to(buttons[maxi(i - 1, 0)])
		button.focus_neighbor_right = button.get_path_to(buttons[mini(i + 1, buttons.size() - 1)])
		button.focus_neighbor_top = button.get_path_to(button)
		button.focus_neighbor_bottom = button.get_path_to(button)
	licenses_panel.hide()

func _open_licenses() -> void:
	if licenses_text.text.is_empty():
		var lines := PackedStringArray([
			"Retro Rentals — Blitz Media Productions",
			"Godot Engine: https://godotengine.org/license/",
			Engine.get_license_text(),
			"AndroidX Media3 (ExoPlayer, UI, HLS and OkHttp datasource): Android Open Source Project, Apache License 2.0. https://github.com/androidx/media",
			"OkHttp: Square, Inc. and contributors, Apache License 2.0. https://github.com/square/okhttp",
			"Logo and entrance graphics: original designs; outlined lettering uses Oswald, Caveat and DM Mono (SIL Open Font License).",
			"Godot engine component copyright notices:",
		])
		for component in Engine.get_copyright_info():
			lines.append(str(component.get("name", "")))
			for part in component.get("parts", []):
				for notice in part.get("copyright", []):
					lines.append(str(notice))
				lines.append("License: " + str(part.get("license", "")))
		var texts := Engine.get_license_info()
		for name in texts:
			lines.append("\n" + str(name) + "\n" + str(texts[name]))
		licenses_text.text = "\n\n".join(lines)
	panel.hide()
	licenses_panel.show()
	licenses_text.scroll_vertical = 0.0
	licenses_close.grab_focus()

func _close_licenses() -> void:
	licenses_panel.hide()
	panel.show()
	licenses_button.grab_focus()
