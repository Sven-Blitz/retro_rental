extends Node3D
## One walkable room and in-place Plex shelf for the current library page.
signal cover_requested(index: int)
signal inspect_requested(index: int)
signal exit_requested
var active := false
var browsing := false
const WALK_STEP := 0.7
const TURN_STEP := 15.0
var entries: Array = []
var selected := 0
var cover_meshes: Array[MeshInstance3D] = []
var case_meshes: Array[MeshInstance3D] = []
var info: Label
var overlay: CanvasLayer
var store_camera: Camera3D
var diagnostics_label: Label
var back_button: Button
var back_selected := false
var walking_rotation := Vector3.ZERO

func _ready() -> void:
	store_camera = Camera3D.new()
	add_child(store_camera)
	store_camera.position = Vector3(0, 3.4, 10.8)
	store_camera.rotation = Vector3.ZERO
	store_camera.fov = 68.0
	_box(Vector3(30, 0.2, 14), Vector3(0, -0.1, 5), Color("29233c"))
	_box(Vector3(0.2, 7, 14), Vector3(-15, 3.5, 5), Color("282541"))
	_box(Vector3(0.2, 7, 14), Vector3(15, 3.5, 5), Color("282541"))
	_box(Vector3(30, 7, 0.2), Vector3(0, 3.5, -0.4), Color("30243e"))
	_box(Vector3(30, 0.16, 14), Vector3(0, 7, 5), Color("211d30"))
	_box(Vector3(29.8, 0.12, 0.18), Vector3(0, 5.1, -0.22), Color("b47762"))
	for tile_x in range(-11, 12):
		for tile_z in range(3, 11, 2):
			if (tile_x + tile_z / 2) % 2 == 0:
				_box(Vector3(1.25, 0.015, 1.25), Vector3(tile_x * 1.25, 0.01, tile_z), Color("373047"))
	for bay in range(4):
		var bay_x := -10.5 + float(bay) * 7.0
		_box(Vector3(6.3, 3.7, 0.12), Vector3(bay_x, 2.25, -0.16), Color("513f4c"))
		for level in range(2):
			_box(Vector3(6.4, 0.12, 0.7), Vector3(bay_x, 0.52 + level * 1.65, 0), Color("a46c4c"))
		var sign := Label3D.new()
		sign.text = "MOVIES  %d" % (bay + 1)
		sign.font_size = 48
		sign.pixel_size = 0.007
		sign.position = Vector3(bay_x, 4.35, -0.2)
		sign.modulate = Color("6fffe4")
		add_child(sign)
	for row in range(2):
		for col in range(20):
			var bay_x := -10.5 + float(col / 5) * 7.0
			var x := bay_x + float(col % 5 - 2) * 1.22
			var y := 1.15 + float(1 - row) * 1.65
			var body := _box(Vector3(1.04, 1.24, 0.14), Vector3(x, y, 0.0), Color("463850"))
			case_meshes.append(body)
			var front := MeshInstance3D.new()
			front.mesh = QuadMesh.new()
			(front.mesh as QuadMesh).size = Vector2(0.92, 1.12)
			front.position = Vector3(x, y, 0.085)
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color("725b80")
			front.material_override = material
			add_child(front)
			cover_meshes.append(front)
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
	info = Label.new()
	info.add_theme_font_size_override("font_size", 25)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 5)
	layout.add_child(info)
	diagnostics_label = Label.new()
	diagnostics_label.add_theme_font_size_override("font_size", 14)
	diagnostics_label.add_theme_color_override("font_outline_color", Color.BLACK)
	diagnostics_label.add_theme_constant_override("outline_size", 4)
	layout.add_child(diagnostics_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	layout.add_child(row)
	_button(row, "←", func(): _horizontal(-1))
	_button(row, "→", func(): _horizontal(1))
	_button(row, "↑", func(): _vertical(-1))
	_button(row, "↓", func(): _vertical(1))
	_button(row, "Select", _inspect)
	back_button = _button(row, "Back to titles", go_back)
	hide_room()

func _box(size: Vector3, position_value: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	instance.mesh = mesh
	instance.position = position_value
	add_child(instance)
	return instance

func _button(parent: HBoxContainer, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(85, 52)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func show_room(items: Array) -> void:
	entries = items.slice(0, 40)
	selected = 0
	browsing = false
	back_selected = false
	store_camera.position = Vector3(0, 3.4, 10.8)
	store_camera.rotation = Vector3.ZERO
	for mesh in cover_meshes:
		var material: StandardMaterial3D = mesh.material_override
		material.albedo_texture = null
	visible = true
	overlay.visible = true
	active = true
	store_camera.current = true
	_update_selection()

func resume_room() -> void:
	overlay.visible = true
	active = true
	store_camera.current = true
	_update_selection()

func pause_room() -> void:
	active = false
	overlay.visible = false

func hide_room() -> void:
	active = false
	visible = false
	if overlay:
		overlay.visible = false

func move_selection(dx: int, dy: int) -> void:
	if not active or not browsing or entries.is_empty():
		return
	if back_selected:
		if dy < 0:
			back_selected = false
			_update_selection()
		return
	var col := selected % 20
	var row := selected / 20
	var new_col := clampi(col + dx, 0, 19)
	var new_row := clampi(row + dy, 0, 1)
	var target := new_row * 20 + new_col
	if dy > 0 and (row == 1 or target >= entries.size()):
		back_selected = true
		_update_selection()
		return
	if target < entries.size() and target != selected:
		selected = target
		_update_selection()

func near_shelf() -> bool:
	return store_camera.position.z <= 8.1 and absf(store_camera.position.x) <= 14.0

func aimed_case() -> int:
	if not near_shelf() or entries.is_empty():
		return -1
	var heading := -store_camera.global_transform.basis.z
	if heading.z >= -0.1:
		return -1
	var distance := (0.085 - store_camera.global_position.z) / heading.z
	if distance <= 0.0:
		return -1
	var hit: Vector3 = store_camera.global_position + heading * distance
	if absf(hit.x) > 13.7:
		return -1
	var aimed_bay := clampi(int(floor((hit.x + 14.0) / 7.0)), 0, 3)
	var closest := -1
	var best_distance := INF
	for i in range(entries.size()):
		if (i % 20) / 5 != aimed_bay:
			continue
		var case_position: Vector3 = cover_meshes[i].global_position
		var distance_sq := Vector2(hit.x - case_position.x, hit.y - case_position.y).length_squared()
		if distance_sq < best_distance:
			closest = i
			best_distance = distance_sq
	return closest

func walk(direction: int) -> void:
	if not active or browsing:
		return
	var heading := -store_camera.global_transform.basis.z
	var destination := store_camera.position + Vector3(heading.x, 0.0, heading.z).normalized() * WALK_STEP * direction
	store_camera.position.x = clampf(destination.x, -14.2, 14.2)
	store_camera.position.z = clampf(destination.z, 5.8, 11.5)
	_update_selection()

func turn(direction: int) -> void:
	if not active or browsing:
		return
	store_camera.rotation_degrees.y += direction * TURN_STEP
	_update_selection()

func _horizontal(direction: int) -> void:
	if browsing:
		move_selection(direction, 0)
	else:
		turn(-direction)

func _vertical(direction: int) -> void:
	if browsing:
		move_selection(0, direction)
	else:
		walk(-direction)

func _update_selection() -> void:
	for i in range(case_meshes.size()):
		case_meshes[i].visible = i < entries.size()
		cover_meshes[i].visible = i < entries.size()
		var mat: StandardMaterial3D = cover_meshes[i].material_override
		mat.albedo_color = Color.WHITE if mat.albedo_texture != null else Color("725b80")
		var body_material: StandardMaterial3D = case_meshes[i].get_active_material(0)
		body_material.albedo_color = Color("4cd3bf") if browsing and i == selected and not back_selected else Color("463850")
		if i < entries.size():
			case_meshes[i].scale = Vector3(1.08, 1.08, 1.0) if browsing and i == selected else Vector3.ONE
	back_button.text = "Back to walking" if browsing else "Back to titles"
	if entries.is_empty():
		info.text = "This page has no titles."
		return
	if not browsing:
		info.text = "Select: browse this rack  •  Back: titles" if aimed_case() >= 0 else ("Face a rack with titles and press Select.  •  Back: titles" if near_shelf() else "Up/Down: walk  •  Left/Right: turn\nApproach a rack and press Select. Back: titles")
		back_button.modulate = Color.WHITE
		return
	var item: Dictionary = entries[selected]
	info.text = "BACK TO WALKING — press Select" if back_selected else "SHELF  %d / %d    %s\nSelect: details  •  Back: walk  •  Down past cases: Back to walking" % [selected + 1, entries.size(), str(item.get("title", "Untitled"))]
	back_button.modulate = Color("4cd3bf") if back_selected else Color.WHITE

func set_cover(index: int, image: Image) -> void:
	if not active or index < 0 or index >= entries.size() or image == null:
		return
	var longest := maxi(image.get_width(), image.get_height())
	if longest > 256:
		var factor := 256.0 / longest
		image.resize(maxi(1, int(image.get_width() * factor)), maxi(1, int(image.get_height() * factor)), Image.INTERPOLATE_BILINEAR)
	var material: StandardMaterial3D = cover_meshes[index].material_override
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.albedo_color = Color.WHITE

func _inspect() -> void:
	if active and not browsing:
		var target := aimed_case()
		if target >= 0:
			walking_rotation = store_camera.rotation
			selected = target
			back_selected = false
			browsing = true
			store_camera.look_at(cover_meshes[selected].global_position)
			_update_selection()
		return
	if active and back_selected:
		go_back()
	elif active and not entries.is_empty():
		inspect_requested.emit(selected)

func go_back() -> void:
	if not active:
		return
	if browsing:
		browsing = false
		back_selected = false
		store_camera.rotation = walking_rotation
		_update_selection()
	else:
		exit_requested.emit()

func _input(event: InputEvent) -> void:
	if not active or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_left"):
		_horizontal(-1)
	elif event.is_action_pressed("ui_right"):
		_horizontal(1)
	elif event.is_action_pressed("ui_up"):
		_vertical(-1)
	elif event.is_action_pressed("ui_down"):
		_vertical(1)
	elif event.is_action_pressed("ui_accept"):
		_inspect()
	elif event.is_action_pressed("ui_cancel"):
		go_back()
	else:
		return
	get_viewport().set_input_as_handled()
