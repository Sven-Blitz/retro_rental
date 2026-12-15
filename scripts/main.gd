extends Node3D
## Phase 1: native rendering, input and Android packaging baseline.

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
	_update_diagnostics()
	if "--smoke-test" in OS.get_cmdline_user_args():
		assert(menu.get_child_count() == 3, "Expected three menu buttons")
		assert(get_node_or_null("Camera3D") != null, "Missing camera")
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
	heading.text = "RETRO RENTAL  |  Phase 1"
	heading.add_theme_font_size_override("font_size", 32)
	layout.add_child(heading)
	status = Label.new()
	status.text = "Native Godot startup test. Plex arrives in Phase 2."
	status.add_theme_font_size_override("font_size", 22)
	layout.add_child(status)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	menu = VBoxContainer.new()
	menu.add_theme_constant_override("separation", 12)
	layout.add_child(menu)
	var test := _button("Test selection", _test_selection)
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
		_focus_exit()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_focus_exit()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()

func _focus_exit() -> void:
	(menu.get_child(2) as Button).grab_focus()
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

