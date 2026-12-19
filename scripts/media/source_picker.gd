extends CanvasLayer
## Separate alternate-provider browser while alternate playback is direct-only.
## Does not mutate or sign out of the parent Plex store or its saved session.

signal plex_selected
signal closed

const Adapter = preload("res://scripts/media/alternate_server.gd")
const ThemeStyle = preload("res://scripts/retro_theme.gd")
const MAX_CONNECTED_SOURCES := 8

var _screen := "providers"
var _generation := 0
var _profiles: Dictionary = {}
var _session_candidate: Node
var _device_id := ""
var _selected: Dictionary = {}
var _profile_type := ""
var _active_provider := ""
var _keyboard_target: LineEdit
var _keyboard: GridContainer
var _keyboard_upper := false
var _form_fields: Array[LineEdit] = []
var _pager: Array[Dictionary] = []
var _browse_back: Array[Dictionary] = []
var _page_step := 0
var _pending_nav := ""
var _heading: Label
var _body: VBoxContainer
var _panel: PanelContainer
var _back: Button


func _ready() -> void:
	layer = 8
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := StyleBoxFlat.new()
	ThemeStyle.paint(background, "bg_color", ThemeStyle.NAVY)
	_panel.add_theme_stylebox_override("panel", background)
	add_child(_panel)
	var margins := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 36)
	_panel.add_child(margins)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	margins.add_child(stack)
	_heading = Label.new()
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_heading.add_theme_font_size_override("font_size", 26)
	ThemeStyle.ink(_heading, "font_color", ThemeStyle.GOLD)
	stack.add_child(_heading)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_back = Button.new()
	_back.text = "Back"
	_back.custom_minimum_size.y = 50
	ThemeStyle.button(_back)
	_back.pressed.connect(go_back)
	stack.add_child(_back)
	hide()


func open(device_id: String) -> void:
	_device_id = device_id
	show()
	_show_providers()


func go_back() -> void:
	match _screen:
		"providers":
			hide()
			closed.emit()
		"sources":
			_show_providers()
		"form", "signing_in":
			_cancel_signin()
			if _provider_ids().is_empty():
				_show_providers()
			else:
				_show_sources()
		"library", "loading_sources":
			_show_sources()
		"children":
			_return_to_library()
		_:
			_show_providers()


func _exit_tree() -> void:
	_cancel_signin()


func _discard_inputs() -> void:
	for field in _form_fields:
		if is_instance_valid(field):
			field.clear()
	_form_fields.clear()
	_keyboard_target = null
	_keyboard = null


func _body_reset(which: String, title: String) -> void:
	_screen = which
	_heading.text = title
	_back.disabled = false
	_discard_inputs()
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()


func _button(title: String, action: Callable, parent: Control = null) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 53
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_font_size_override("font_size", 21)
	ThemeStyle.button(button)
	button.pressed.connect(action)
	if parent == null:
		parent = _body
	parent.add_child(button)
	return button


func _note(message: String) -> void:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 18)
	_body.add_child(label)


func _show_providers() -> void:
	_generation += 1
	_active_provider = ""
	_body_reset("providers", "What type of server would you like to connect to?")
	_button("Plex", _open_plex).grab_focus()
	_button("Jellyfin", _choose_provider.bind("jellyfin"))
	_button("Emby", _choose_provider.bind("emby"))
	_note("Choose one provider. After connecting, select one or more of its servers.")


func _provider_ids() -> Array:
	if _active_provider not in ["jellyfin", "emby"]:
		return []
	return _profiles.keys().filter(func(id): return _profiles[id]["provider"] == _active_provider)


func _choose_provider(provider: String) -> void:
	if provider not in ["jellyfin", "emby"]:
		return
	_active_provider = provider
	if _provider_ids().is_empty():
		_show_form(provider)
	else:
		_show_sources()


func _show_sources(status: String = "") -> void:
	_generation += 1
	if _active_provider not in ["jellyfin", "emby"]:
		_show_providers()
		return
	var provider := _active_provider.capitalize()
	var ids := _provider_ids()
	_body_reset("sources", "Choose one or more " + provider + " servers")
	var add := _button("Add " + provider + " server", _show_form.bind(_active_provider))
	add.disabled = ids.size() >= MAX_CONNECTED_SOURCES
	var first: Control
	for id in ids:
		var rec: Dictionary = _profiles[id]
		var group := HBoxContainer.new()
		_body.add_child(group)
		var option := CheckButton.new()
		option.text = str(rec["label"])
		option.custom_minimum_size.y = 57
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.set_pressed_no_signal(bool(_selected.get(id, false)))
		option.toggled.connect(func(active: bool): _selected[id] = active)
		group.add_child(option)
		if first == null:
			first = option
		_button("Remove", _remove.bind(id), group)
	if not ids.is_empty():
		_button("Use selected " + provider + " servers", _browse_sources)
	if not status.is_empty():
		_note(status)
	if first != null:
		first.grab_focus()
	else:
		add.grab_focus()


func _open_plex() -> void:
	_active_provider = ""
	hide()
	plex_selected.emit()


func _remove(id: String) -> void:
	var profile: Dictionary = _profiles.get(id, {})
	var adapter = profile.get("adapter")
	_profiles.erase(id)
	_selected.erase(id)
	if is_instance_valid(adapter):
		adapter.reset()
		adapter.queue_free()
	_show_sources()


func _show_form(provider: String, status: String = "", remembered_base: String = "", remembered_name: String = "") -> void:
	if provider != _active_provider or provider not in ["jellyfin", "emby"]:
		return
	_profile_type = provider
	_body_reset("form", "Connect to " + provider.capitalize())
	_note("Use a server reachable over HTTPS with a trusted certificate. Server connections in this preview last until you close Retro Rental.")
	_field("Server URL", "https://media.example.com", remembered_base, false)
	_field("Username", "Server account name", remembered_name, false)
	_field("Password", "Server account password", "", true)
	_button("Sign in", _sign_in)
	_keyboard = GridContainer.new()
	_keyboard.columns = 12
	_body.add_child(_keyboard)
	_keyboard.hide()
	_form_fields[0].grab_focus()
	if not status.is_empty():
		_note(status)


func _field(title: String, placeholder: String, value: String, secret: bool) -> void:
	var label := Label.new()
	label.text = title
	_body.add_child(label)
	var row := HBoxContainer.new()
	_body.add_child(row)
	var field := LineEdit.new()
	field.text = value
	field.placeholder_text = placeholder
	field.secret = secret
	field.context_menu_enabled = not secret
	field.virtual_keyboard_enabled = true
	field.custom_minimum_size.y = 50
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.max_length = 400 if not secret else 300
	row.add_child(field)
	_form_fields.append(field)
	_button("Remote keyboard", _show_keyboard.bind(field), row)


func _show_keyboard(target: LineEdit) -> void:
	_keyboard_target = target
	_keyboard_upper = false
	_render_keyboard()


func _render_keyboard() -> void:
	if not is_instance_valid(_keyboard):
		return
	for child in _keyboard.get_children():
		_keyboard.remove_child(child)
		child.queue_free()
	var letters := "abcdefghijklmnopqrstuvwxyz"
	if _keyboard_upper:
		letters = letters.to_upper()
	var characters := letters + "0123456789:/.-_@!#$%&()+=?~*;,[]{}|^'"
	var first: Button
	for i in characters.length():
		var value := characters.substr(i, 1)
		var button := _button(value, _type_key.bind(value), _keyboard)
		button.custom_minimum_size = Vector2(56, 47)
		if first == null:
			first = button
	for action in ["Shift", "Space", "Delete", "Done"]:
		_button(action, _type_key.bind(action), _keyboard)
	_keyboard.show()
	if first != null:
		first.grab_focus()


func _type_key(value: String) -> void:
	if not is_instance_valid(_keyboard_target):
		return
	var target := _keyboard_target
	match value:
		"Shift":
			_keyboard_upper = not _keyboard_upper
			_render_keyboard()
		"Space":
			target.text += " "
		"Delete":
			target.text = target.text.left(maxi(0, target.text.length() - 1))
		"Done":
			_keyboard.hide()
			target.grab_focus()
		_:
			target.text += value
	target.caret_column = target.text.length()


func _cancel_signin() -> void:
	_generation += 1
	if is_instance_valid(_session_candidate):
		var candidate = _session_candidate
		_session_candidate = null
		candidate.reset()
		candidate.queue_free()


func _sign_in() -> void:
	if _screen != "form" or _form_fields.size() != 3:
		return
	var address := _form_fields[0].text
	var username := _form_fields[1].text.strip_edges()
	var password := _form_fields[2].text
	var provider := _profile_type
	var adapter := Adapter.new()
	if username.is_empty() or not adapter.configure(provider, address, _device_id):
		adapter.free()
		_show_form(provider, "Enter a valid HTTPS address and server username.", address, username)
		return
	_cancel_signin()
	add_child(adapter)
	_session_candidate = adapter
	var run := _generation
	_body_reset("signing_in", "Signing in to " + provider.capitalize() + "…")
	_back.grab_focus()
	var result := await adapter.sign_in(username, password)
	password = ""
	if run != _generation or not is_instance_valid(adapter):
		return
	if not result["ok"]:
		_cancel_signin()
		_show_form(provider, _error_text(str(result["error"])), address, username)
		return
	var libraries := await adapter.load_libraries()
	if run != _generation or not is_instance_valid(adapter):
		return
	if not libraries["ok"]:
		_cancel_signin()
		_show_form(provider, "Signed in, but couldn’t read your libraries.", address, username)
		return
	var key := adapter.account_scope()
	if _profiles.has(key):
		var old: Node = _profiles[key]["adapter"]
		old.reset()
		old.queue_free()
	_profiles[key] = {
		"adapter": adapter, "provider": provider,
		"label": address.trim_prefix("https://").trim_suffix("/"),
		"libraries": libraries["items"],
	}
	_selected[key] = true
	_session_candidate = null
	_show_sources(provider.capitalize() + " connected.")


func _browse_sources() -> void:
	_pager.clear()
	_browse_back.clear()
	_page_step = 0
	for id in _provider_ids():
		if not bool(_selected.get(id, false)):
			continue
		var rec: Dictionary = _profiles[id]
		for library in rec["libraries"]:
			_pager.append({"id": id, "library": library, "offset": 0, "done": false})
	if _pager.is_empty():
		_show_sources("Select at least one connected server with a movie or TV library.")
		return
	await _load_page()


func _load_page() -> void:
	_generation += 1
	var run := _generation
	var rows: Array[Dictionary] = []
	var problems := 0
	_body_reset("loading_sources", "Loading selected libraries…")
	_back.grab_focus()
	for state in _pager:
		if state["done"]:
			continue
		var rec: Dictionary = _profiles[state["id"]]
		var reply: Dictionary = await rec["adapter"].load_items(state["library"]["key"], state["offset"])
		if run != _generation:
			return
		if not reply["ok"]:
			problems += 1
			continue
		state["offset"] += reply["received"]
		state["done"] = reply["received"] == 0 or reply["total"] >= 0 and state["offset"] >= reply["total"]
		for item in reply["items"]:
			rows.append({"item": item, "source": state["id"]})
	rows.sort_custom(func(a: Dictionary, b: Dictionary): return str(a["item"]["title"]).nocasecmp_to(str(b["item"]["title"])) < 0)
	var title := "Selected " + _active_provider.capitalize() + " servers"
	if problems > 0:
		title += "  ·  Some libraries couldn’t load"
	_page_step += 1
	_body_reset("library", title + "  ·  Page %d" % _page_step)
	if rows.is_empty():
		_note("No titles were returned on this page.")
	_display_items(rows)
	if _pager.any(func(state: Dictionary): return not state["done"]):
		_button("Next page / retry unavailable libraries", _load_page)
	if _body.get_child_count() > 0:
		var focus := _body.get_child(0) as Control
		if focus != null and focus.focus_mode != Control.FOCUS_NONE:
			focus.grab_focus()
		else:
			_back.grab_focus()


func _display_items(rows: Array[Dictionary]) -> void:
	for row in rows:
		var item: Dictionary = row["item"]
		var rec: Dictionary = _profiles[row["source"]]
		var label := "%s  ·  %s" % [item["title"], rec["label"]]
		_button(label, _open_item.bind(row))


func _open_item(row: Dictionary) -> void:
	var item: Dictionary = row["item"]
	var rec: Dictionary = _profiles[row["source"]]
	match str(item["type"]):
		"movie", "episode":
			var started: bool = rec["adapter"].play_direct(item)
			if not started:
				_heading.text = "Couldn’t start direct playback. This is an Android-only preview."
		"show", "season":
			_browse_back.append(row)
			await _load_children(row)


func _load_children(row: Dictionary) -> void:
	_generation += 1
	var run := _generation
	var item: Dictionary = row["item"]
	var rec: Dictionary = _profiles[row["source"]]
	var kind := "Season" if item["type"] == "show" else "Episode"
	_body_reset("children", "Loading " + str(item["title"]) + "…")
	_back.grab_focus()
	var reply: Dictionary = await rec["adapter"].load_items(item["ratingKey"], 0, kind, false)
	if run != _generation:
		return
	_body_reset("children", str(item["title"]))
	if not reply["ok"]:
		_note("Couldn’t load the episodes or seasons.")
		_button("Retry", _load_children.bind(row)).grab_focus()
		return
	var rows: Array[Dictionary] = []
	for child in reply["items"]:
		rows.append({"item": child, "source": row["source"]})
	_display_items(rows)
	if not rows.is_empty():
		(_body.get_child(0) as Control).grab_focus()
	else:
		_note("No titles were returned.")


func _return_to_library() -> void:
	_generation += 1
	if not _browse_back.is_empty():
		_browse_back.pop_back()
	if not _browse_back.is_empty():
		await _load_children(_browse_back[-1])
	else:
		await _browse_sources()


func _error_text(code: String) -> String:
	match code:
		"authentication":
			return "The server rejected the username or password."
		"connection":
			return "Couldn’t reach the server. Check the address, network, and certificate."
		"http_error":
			return "The server returned an error. Check the HTTPS address, including any reverse-proxy path."
		_:
			return "Couldn’t sign in to this media server."
