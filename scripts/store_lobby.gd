extends Node3D
## A small walkable room leading to the existing Plex shelf.
signal shelf_requested
signal exit_requested
const WALK_STEP := 0.7
const TURN_STEP := 15.0
const SHELF_DISTANCE := 3.4
var active := false
var camera: Camera3D
var overlay: CanvasLayer
var hint: Label
var diagnostics_label: Label

func _ready() -> void:
	camera = Camera3D.new()
	add_child(camera)
	camera.fov = 65.0
	_box(Vector3(10, 0.2, 12), Vector3(0, -0.1, 3), Color("29233c"))
	_box(Vector3(10, 5, 0.2), Vector3(0, 2.5, -2.9), Color("382e4b"))
	_box(Vector3(0.2, 5, 12), Vector3(-5, 2.5, 3), Color("282541"))
	_box(Vector3(0.2, 5, 12), Vector3(5, 2.5, 3), Color("282541"))
	_box(Vector3(7, 3.4, 0.65), Vector3(0, 1.7, -2.45), Color("6c4b42"))
	for shelf in range(3):
		_box(Vector3(6.8, 0.10, 0.85), Vector3(0, 0.55 + shelf * 0.85, -1.95), Color("b58358"))
		for slot in range(9):
			_box(Vector3(0.42, 0.66, 0.15), Vector3(-2.8 + slot * 0.7, 0.95 + shelf * 0.85, -1.47), Color.from_hsv(float(slot) / 9.0, 0.46, 0.75))
	var sign := Label3D.new()
	sign.text = "PLEX SHELF"
	sign.font_size = 64
	sign.pixel_size = 0.008
	sign.position = Vector3(0, 4.0, -2.7)
	sign.modulate = Color("6fffe4")
	add_child(sign)
	overlay = CanvasLayer.new()
	overlay.layer = 1
	add_child(overlay)
	var margin := MarginContainer.new()
	overlay.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 24)
	var layout := VBoxContainer.new()
	margin.add_child(layout)
	hint = Label.new()
	hint.add_theme_font_size_override("font_size", 24)
	hint.add_theme_constant_override("outline_size", 5)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	layout.add_child(hint)
	diagnostics_label = Label.new()
	diagnostics_label.add_theme_font_size_override("font_size", 14)
	diagnostics_label.add_theme_constant_override("outline_size", 4)
	diagnostics_label.add_theme_color_override("font_outline_color", Color.BLACK)
	layout.add_child(diagnostics_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	layout.add_child(controls)
	_button(controls, "Turn left", func(): turn(1))
	_button(controls, "Forward", func(): walk(1))
	_button(controls, "Back", func(): walk(-1))
	_button(controls, "Turn right", func(): turn(-1))
	_button(controls, "Open shelf", _interact)
	_button(controls, "Titles", func(): exit_requested.emit())
	hide_room()

func _box(dimensions: Vector3, location: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	mesh_instance.mesh = mesh
	mesh_instance.position = location
	add_child(mesh_instance)

func _button(parent: HBoxContainer, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 52
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)

func show_room() -> void:
	active = true
	visible = true
	overlay.visible = true
	camera.position = Vector3(0, 1.7, 3.0)
	camera.rotation = Vector3.ZERO
	camera.current = true
	_update_hint()

func hide_room() -> void:
	active = false
	visible = false
	if overlay:
		overlay.visible = false

func turn(direction: int) -> void:
	if not active:
		return
	camera.rotation_degrees.y += direction * TURN_STEP
	_update_hint()

func walk(direction: int) -> void:
	if not active:
		return
	var heading := -camera.global_transform.basis.z
	var next := camera.position + Vector3(heading.x, 0, heading.z).normalized() * WALK_STEP * direction
	camera.position.x = clampf(next.x, -4.3, 4.3)
	camera.position.z = clampf(next.z, -0.4, 8.4)
	_update_hint()

func near_shelf() -> bool:
	return camera.position.z <= 0.7 and absf(camera.position.x) <= 3.8

func _update_hint() -> void:
	hint.text = "Select: open Plex shelf   •   Back: titles" if near_shelf() else "Up/Down: walk   •   Left/Right: turn\nWalk to the shelf, then press Select. Back: titles"

func _interact() -> void:
	if active and near_shelf():
		shelf_requested.emit()

func _input(event: InputEvent) -> void:
	if not active or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_up"):
		walk(1)
	elif event.is_action_pressed("ui_down"):
		walk(-1)
	elif event.is_action_pressed("ui_left"):
		turn(1)
	elif event.is_action_pressed("ui_right"):
		turn(-1)
	elif event.is_action_pressed("ui_accept"):
		_interact()
	elif event.is_action_pressed("ui_cancel"):
		exit_requested.emit()
	else:
		return
	get_viewport().set_input_as_handled()
