extends Node3D
const RetroTheme = preload("res://scripts/retro_theme.gd")
## One walkable room and in-place Plex shelf for the current library page.
signal cover_requested(index: int)
signal inspect_requested(index: int)
signal exit_requested
signal settings_requested
var walk_multiplier := 1.0
var look_multiplier := 1.0
var invert_y := false
var active := false
var browsing := false
const WALK_STEP := 0.7
const WALK_SPEED := 6.0
var navigation: Control
var controls: HBoxContainer
var direction_buttons: Array[Button] = []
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
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	RetroTheme.paint(environment, "background_color", RetroTheme.NAVY)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("fff1dc")
	environment.ambient_light_energy = 0.75
	store_camera.environment = environment
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	light.shadow_enabled = false
	light.light_energy = 0.65
	add_child(light)
	_box(Vector3(30, 0.2, 14), Vector3(0, -0.1, 5), Color("263951"))
	_box(Vector3(0.2, 7, 14), Vector3(-15, 3.5, 5), Color("20364d"))
	_box(Vector3(0.2, 7, 14), Vector3(15, 3.5, 5), Color("20364d"))
	_box(Vector3(30, 7, 0.2), Vector3(0, 3.5, -0.4), Color("24425a"))
	_box(Vector3(30, 0.16, 14), Vector3(0, 7, 5), Color("b0b5b3"))
	_box(Vector3(29.8, 0.12, 0.18), Vector3(0, 5.1, -0.22), RetroTheme.GOLD)
	for tile_x in range(-11, 12):
		for tile_z in range(3, 11, 2):
			if (tile_x + tile_z / 2) % 2 == 0:
				_box(Vector3(1.25, 0.015, 1.25), Vector3(tile_x * 1.25, 0.01, tile_z), Color("373047"))
	for bay in range(4):
		var bay_x := -10.5 + float(bay) * 7.0
		_box(Vector3(6.3, 3.7, 0.12), Vector3(bay_x, 2.25, -0.16), Color("b5a17e"))
		for level in range(2):
			_box(Vector3(6.4, 0.12, 0.7), Vector3(bay_x, 0.52 + level * 1.65, 0), Color("e0d1ae"))
		var sign := Label3D.new()
		sign.text = "MOVIES  %d" % (bay + 1)
		sign.font_size = 48
		sign.pixel_size = 0.007
		sign.position = Vector3(bay_x, 4.35, -0.2)
		sign.modulate = RetroTheme.CREAM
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
	controls = HBoxContainer.new()
	var row := controls
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	layout.add_child(row)
	direction_buttons.append(_button(row, "←", func(): _horizontal(-1)))
	direction_buttons.append(_button(row, "→", func(): _horizontal(1)))
	direction_buttons.append(_button(row, "↑", func(): _vertical(-1)))
	direction_buttons.append(_button(row, "↓", func(): _vertical(1)))
	_button(row, "Select", _inspect)
	_button(row, "Settings", func(): settings_requested.emit())
	back_button = _button(row, "Back to titles", go_back)
	navigation = preload("res://scripts/store_navigation.gd").new()
	overlay.add_child(navigation)
	navigation.motion_requested.connect(_move_camera)
	navigation.browse_requested.connect(func(direction): move_selection(direction.x, direction.y))
	navigation.select_requested.connect(_inspect)
	navigation.case_tapped.connect(_tap_case)
	navigation.touch_ui.append(info)
	navigation.touch_ui.append(diagnostics_label)
	for button in controls.get_children():
		navigation.touch_ui.append(button)
	navigation.back_requested.connect(go_back)
	navigation.settings_requested.connect(func(): settings_requested.emit())
	navigation.touch_mode_changed.connect(func(_value): _update_selection())
	hide_room()

func _sync_navigation() -> void:
	if not is_instance_valid(navigation):
		return
	navigation.set_enabled(active)
	navigation.set_browsing(browsing)
	controls.visible = active and navigation.touch_mode
	for button in direction_buttons:
		button.visible = browsing

func _move_camera(move: Vector2, look_degrees: Vector2, delta: float) -> void:
	if not active or browsing:
		return
	store_camera.rotation_degrees.y -= look_degrees.x * look_multiplier
	store_camera.rotation_degrees.x = clampf(store_camera.rotation_degrees.x - look_degrees.y * look_multiplier * (-1.0 if invert_y else 1.0), -50.0, 50.0)
	var destination := store_camera.position + Basis(Vector3.UP, store_camera.rotation.y) * Vector3(move.x, 0, move.y) * WALK_SPEED * walk_multiplier * delta
	store_camera.position.x = clampf(destination.x, -14.2, 14.2)
	store_camera.position.z = clampf(destination.z, 5.8, 11.5)
	_update_selection()

func _box(size: Vector3, position_value: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	RetroTheme.paint(material, "albedo_color", color)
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
	RetroTheme.button(button, label == "Select")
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
	_sync_navigation()
	overlay.visible = false

func hide_room() -> void:
	active = false
	_sync_navigation()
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
	_sync_navigation()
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
		var hint := "Joystick: walk/strafe  •  Drag: look  •  Tap a cover: details" if navigation.touch_mode else "D-pad: walk/turn  •  Controller: left stick move, right stick look"
		info.text = ("Tap a movie cover" if navigation.touch_mode else ("Select: browse this rack" if aimed_case() >= 0 else "Approach and face a rack, then Select")) + "  •  Back: titles\n" + hint
		back_button.modulate = Color.WHITE
		return
	var item: Dictionary = entries[selected]
	info.text = "BACK TO WALKING — press Select" if back_selected else ("SHELF  %d / %d    %s\n%s" % [selected + 1, entries.size(), str(item.get("title", "Untitled")), "Tap a cover: details  •  Back: walk" if navigation.touch_mode else "Select: details  •  Back: walk  •  Down past cases: Back to walking"])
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

func _touch_case(point: Vector2) -> int:
	if entries.is_empty():
		return -1
	var origin := store_camera.project_ray_origin(point)
	var heading := store_camera.project_ray_normal(point)
	if heading.z >= -0.1:
		return -1
	var distance := (0.085 - origin.z) / heading.z
	if distance <= 0.0 or distance > 10.0:
		return -1
	var hit := origin + heading * distance
	for i in range(entries.size()):
		var position_value: Vector3 = cover_meshes[i].global_position
		if absf(hit.x - position_value.x) <= 0.52 and absf(hit.y - position_value.y) <= 0.62:
			return i
	return -1

func _tap_case(point: Vector2) -> void:
	if not active:
		return
	var target := _touch_case(point)
	if target >= 0:
		if browsing:
			selected = target
			back_selected = false
		inspect_requested.emit(target)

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
