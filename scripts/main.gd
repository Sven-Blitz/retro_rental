extends Node3D
## Phase 1: native rendering, input and Android packaging baseline.

var plex: Node
var plex_panel: PanelContainer
var plex_text: Label
var plex_list: VBoxContainer
var diagnostics: Label
var status: Label
var diagnostics_button: Button
var menu: VBoxContainer
var elapsed: float = 0.0
var diagnostics_visible: bool = true
var last_input: String = "Waiting for input"

func _ready() -> void:
	get_tree().auto_accept_quit = false
	_build_scene()
	_build_interface()
	_build_plex_interface()
	_update_diagnostics()
	if "--smoke-test" in OS.get_cmdline_user_args():
		assert(menu.get_child_count() == 4, "Expected four menu buttons")
		assert(get_node_or_null("Camera3D") != null, "Missing camera")
		assert(plex_panel != null and plex != null, "Plex interface not initialized")
		(menu.get_child(1) as Button).pressed.emit()
		assert(plex_panel.visible, "Connect Plex did not open the interface")
		assert(plex_text.text == "Requesting a Plex PIN…", "Plex status was not displayed")
		_close_plex()
		assert(not plex_panel.visible, "Plex interface did not close")
		print("RETRO_RENTAL_SMOKE_OK")
		get_tree().quit(0)

func _build_scene() -> void:
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	add_child(camera)
	camera.position = Vector3(0, 3.4, 9)
	camera.look_at(Vector3(0, 1, 0))
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -30, 0)
	light.shadow_enabled = false
	add_child(light)
	_box(Vector3(14, 0.2, 12), Vector3(0, -0.1, 0), Color("20243b"))
	_box(Vector3(14, 5, 0.2), Vector3(0, 2.5, -5), Color("35335b"))
	for side in [-1.0, 1.0]:
		for level in range(3):
			_box(Vector3(2.8, 0.12, 0.9), Vector3(side * 4.0, 0.6 + level * 0.8, -1), Color("b17a59"))
			for slot in range(7):
				var hue: float = float(slot) / 7.0
				_box(Vector3(0.28, 0.58, 0.22), Vector3(side * 4.0 - 1.1 + slot * 0.36, 0.95 + level * 0.8, -1), Color.from_hsv(hue, 0.65, 0.85))
	var sign := Label3D.new()
	sign.text = "RETRO RENTAL"
	sign.font_size = 100
	sign.pixel_size = 0.006
	sign.position = Vector3(0, 3.5, -4.8)
	sign.modulate = Color("6fffe4")
	add_child(sign)

func _box(size: Vector3, location: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material = material
	instance.mesh = mesh
	instance.position = location
	add_child(instance)

func _build_interface() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var margin := MarginContainer.new()
	canvas.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 40)
	var layout := VBoxContainer.new()
	margin.add_child(layout)
	var heading := Label.new()
	heading.text = "RETRO RENTAL  |  Phase 2A"
	heading.add_theme_font_size_override("font_size", 32)
	layout.add_child(heading)
	status = Label.new()
	status.text = "Connect Plex to authorize and select your server."
	status.add_theme_font_size_override("font_size", 22)
	layout.add_child(status)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	menu = VBoxContainer.new()
	menu.add_theme_constant_override("separation", 12)
	layout.add_child(menu)
	var test := _button("Test selection", _test_selection)
	_button("Connect Plex", _open_plex)
	diagnostics_button = _button("Hide diagnostics", _toggle_diagnostics)
	_button("Exit", func() -> void: get_tree().quit())
	diagnostics = Label.new()
	diagnostics.add_theme_font_size_override("font_size", 20)
	layout.add_child(diagnostics)
	var help := Label.new()
	help.text = "Remote: Up/Down + Select | Phone: tap | Back/Esc: focus Exit"
	help.add_theme_font_size_override("font_size", 20)
	layout.add_child(help)
	test.grab_focus()

func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(400, 56)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(callback)
	menu.add_child(button)
	return button

func _test_selection() -> void:
	status.text = "Selection works! " + last_input

func _toggle_diagnostics() -> void:
	diagnostics_visible = not diagnostics_visible
	diagnostics.visible = diagnostics_visible
	diagnostics_button.text = "Hide diagnostics" if diagnostics_visible else "Show diagnostics"

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		last_input = "Touch"
	elif event is InputEventKey and event.pressed:
		last_input = "Key: " + OS.get_keycode_string(event.keycode)
	elif event is InputEventJoypadButton and event.pressed:
		last_input = "Remote/controller button: " + str(event.button_index)
	elif event is InputEventMouseButton and event.pressed:
		last_input = "Pointer/touch"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if plex_panel != null and plex_panel.visible:
			_close_plex()
		else:
			_focus_exit()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if plex_panel != null and plex_panel.visible:
			_close_plex()
		else:
			_focus_exit()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()

func _focus_exit() -> void:
	(menu.get_child(3) as Button).grab_focus()
	status.text = "Select Exit to close Retro Rental."

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= 0.5:
		elapsed = 0.0
		_update_diagnostics()

func _update_diagnostics() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	diagnostics.text = "GPU: %s\nRenderer: %s | FPS: %d\nViewport: %d x %d | Window: %s\n%s" % [
		RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_method(),
		Engine.get_frames_per_second(),
		int(viewport_size.x), int(viewport_size.y),
		str(DisplayServer.window_get_size()), last_input]


func _build_plex_interface() -> void:
	plex = preload("res://scripts/plex_service.gd").new()
	add_child(plex)
	plex.message.connect(_plex_message)
	plex.pin_ready.connect(_plex_pin)
	plex.servers_ready.connect(_plex_servers)
	plex.connected.connect(_plex_connected)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	plex_panel = PanelContainer.new()
	var plex_background := StyleBoxFlat.new()
	plex_background.bg_color = Color(0.045, 0.055, 0.09, 1.0)
	plex_panel.add_theme_stylebox_override("panel", plex_background)
	layer.add_child(plex_panel)
	plex_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margins := MarginContainer.new()
	plex_panel.add_child(margins)
	for edge in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 48)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margins.add_child(layout)
	plex_text = Label.new()
	plex_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plex_text.add_theme_font_size_override("font_size", 28)
	layout.add_child(plex_text)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	plex_list = VBoxContainer.new()
	plex_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(plex_list)
	var close := Button.new()
	close.text = "Cancel / Back"
	close.custom_minimum_size = Vector2(320, 56)
	close.pressed.connect(_close_plex)
	layout.add_child(close)
	plex_panel.visible = false

func _clear_plex_list() -> void:
	for child in plex_list.get_children():
		child.queue_free()

func _open_plex() -> void:
	plex_panel.visible = true
	_clear_plex_list()
	plex.start()

func _close_plex() -> void:
	plex.cancel()
	plex_panel.visible = false
	(menu.get_child(1) as Button).grab_focus()

func _plex_message(text: String) -> void:
	plex_text.text = text
	_clear_plex_list()
	var retry := Button.new()
	retry.text = "Connect Plex / Retry"
	retry.custom_minimum_size.y = 56
	retry.pressed.connect(_open_plex)
	plex_list.add_child(retry)
	retry.grab_focus()

func _plex_pin(code: String) -> void:
	plex_text.text = "On your phone or computer, visit https://plex.tv/link\nEnter this code: " + code + "\nWaiting for authorization…"
	_clear_plex_list()
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.custom_minimum_size.y = 56
	cancel.pressed.connect(_close_plex)
	plex_list.add_child(cancel)
	cancel.grab_focus()

func _plex_servers(items: Array) -> void:
	plex_text.text = "Choose a Plex server:"
	_clear_plex_list()
	for i in range(items.size()):
		var button := Button.new()
		button.text = str(items[i]["name"])
		button.custom_minimum_size.y = 56
		button.pressed.connect(plex.select_server.bind(i))
		plex_list.add_child(button)
		if i == 0:
			button.grab_focus()

func _plex_connected(server_name: String) -> void:
	_plex_message("Connected securely to " + server_name + ". Library browsing comes in Phase 2B.")
