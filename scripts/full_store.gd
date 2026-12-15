extends Node3D
## Physical rack geometry covers every catalog section; nearby posters are pooled.
signal cover_requested(slot: int, item: Dictionary)
signal inspect_requested(item: Dictionary)
signal exit_requested
const BAY_WIDTH := 7.0
const WINDOW_BAYS := 6
const WALK_STEP := 0.7
const TURN_STEP := 15.0
var active := false
var browsing := false
var indexing_note := ""
var back_selected := false
var walking_rotation := Vector3.ZERO
var bays: Array = []
var selected_bay := 0
var selected_slot := 0
var pool_start := -1
var pool_keys: Array[int] = []
var cases: Array[MeshInstance3D] = []
var covers: Array[MeshInstance3D] = []
var camera: Camera3D
var overlay: CanvasLayer
var info: Label
var diagnostics_label: Label
var geometry: Node3D

func _ready() -> void:
	camera = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 3.4, 10.8)
	camera.fov = 68.0
	camera.far = 200.0
	geometry = Node3D.new()
	add_child(geometry)
	for i in range(WINDOW_BAYS * 10):
		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.04, 1.24, 0.14)
		body.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("463850")
		body.material_override = mat
		add_child(body)
		cases.append(body)
		var front := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.92, 1.12)
		front.mesh = quad
		var front_mat := StandardMaterial3D.new()
		front_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		front_mat.albedo_color = Color("725b80")
		front.material_override = front_mat
		add_child(front)
		covers.append(front)
		pool_keys.append(-1)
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
	info.add_theme_font_size_override("font_size", 23)
	info.add_theme_constant_override("outline_size", 5)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	layout.add_child(info)
	diagnostics_label = Label.new()
	diagnostics_label.add_theme_font_size_override("font_size", 14)
	diagnostics_label.add_theme_constant_override("outline_size", 4)
	layout.add_child(diagnostics_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	var row := HBoxContainer.new()
	layout.add_child(row)
	_button(row, "←", func(): _horizontal(-1))
	_button(row, "→", func(): _horizontal(1))
	_button(row, "↑", func(): _vertical(-1))
	_button(row, "↓", func(): _vertical(1))
	_button(row, "Select", _inspect)
	_button(row, "Previous rack", func(): jump_rack(-1))
	_button(row, "Next rack", func(): jump_rack(1))
	_button(row, "Back", go_back)
	hide_room()

func _button(parent: HBoxContainer, title: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(80, 52)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	parent.add_child(button)

func _box(size: Vector3, position_value: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	instance.mesh = mesh
	instance.position = position_value
	geometry.add_child(instance)

func _rack_meshes() -> void:
	var count := bays.size()
	for part in range(2):
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		var mesh := BoxMesh.new()
		mesh.size = Vector3(6.3, 3.7, 0.12) if part == 0 else Vector3(6.4, 0.12, 0.7)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("513f4c") if part == 0 else Color("a46c4c")
		mesh.material = material
		multi.mesh = mesh
		multi.instance_count = count if part == 0 else count * 2
		for bay in range(count):
			var x := float(bay) * BAY_WIDTH
			if part == 0:
				multi.set_instance_transform(bay, Transform3D(Basis.IDENTITY, Vector3(x, 2.25, -0.16)))
			else:
				for level in range(2):
					multi.set_instance_transform(bay * 2 + level, Transform3D(Basis.IDENTITY, Vector3(x, 0.52 + level * 1.65, 0)))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		geometry.add_child(instance)

func show_catalog(sections: Array) -> void:
	bays.clear()
	for child in geometry.get_children():
		geometry.remove_child(child)
		child.queue_free()
	for section in sections:
		if not section is Dictionary or not section.get("items") is Array:
			continue
		var items: Array = section["items"]
		var start := 0
		while start < items.size():
			bays.append({"title": str(section.get("title", "TITLES")), "items": items.slice(start, start + 10), "first": start == 0})
			start += 10
	if bays.is_empty():
		return
	var width := float(bays.size()) * BAY_WIDTH + 4.0
	var center := (float(bays.size()) - 1.0) * BAY_WIDTH * 0.5
	_box(Vector3(width, 0.2, 14), Vector3(center, -0.1, 5), Color("29233c"))
	_box(Vector3(width, 7, 0.2), Vector3(center, 3.5, -0.4), Color("30243e"))
	_box(Vector3(width, 0.16, 14), Vector3(center, 7, 5), Color("211d30"))
	_box(Vector3(0.2, 7, 14), Vector3(-4.5, 3.5, 5), Color("282541"))
	_box(Vector3(0.2, 7, 14), Vector3((bays.size() - 1) * BAY_WIDTH + 4.5, 3.5, 5), Color("282541"))
	_rack_meshes()
	for i in range(bays.size()):
		if not bays[i]["first"]:
			continue
		var label := Label3D.new()
		label.text = str(bays[i]["title"])
		label.font_size = 48
		label.pixel_size = 0.007
		label.position = Vector3(float(i) * BAY_WIDTH, 4.35, -0.2)
		label.modulate = Color("6fffe4")
		geometry.add_child(label)
	camera.position = Vector3(0, 3.4, 10.8)
	camera.rotation = Vector3.ZERO
	browsing = false
	back_selected = false
	pool_start = -1
	active = true
	visible = true
	overlay.visible = true
	camera.current = true
	_refresh_window()
	_update_info()

func pause_room() -> void:
	active = false
	overlay.visible = false

func resume_room() -> void:
	active = true
	visible = true
	overlay.visible = true
	camera.current = true
	pool_start = -1
	_refresh_window()
	_update_info()

func hide_room() -> void:
	active = false
	visible = false
	if overlay:
		overlay.visible = false

func _bay_for_x(x: float) -> int:
	return clampi(int(floor((x + BAY_WIDTH * 0.5) / BAY_WIDTH)), 0, maxi(0, bays.size() - 1))

func _refresh_window() -> void:
	if bays.is_empty():
		return
	var start := clampi(_bay_for_x(camera.position.x) - 2, 0, maxi(0, bays.size() - WINDOW_BAYS))
	if start == pool_start:
		return
	pool_start = start
	for n in range(cases.size()):
		var bay_index := start + n / 10
		var slot := n % 10
		var valid: bool = bay_index < bays.size() and slot < bays[bay_index]["items"].size()
		cases[n].visible = valid
		covers[n].visible = valid
		pool_keys[n] = bay_index * 10 + slot if valid else -1
		var material: StandardMaterial3D = covers[n].material_override
		material.albedo_texture = null
		material.albedo_color = Color("725b80")
		if valid:
			var x := float(bay_index) * BAY_WIDTH + float(slot % 5 - 2) * 1.22
			var y := 2.8 if slot < 5 else 1.15
			cases[n].position = Vector3(x, y, 0)
			covers[n].position = Vector3(x, y, 0.085)
			cover_requested.emit(pool_keys[n], bays[bay_index]["items"][slot])

func set_cover(key: int, image: Image) -> void:
	if not active or image == null:
		return
	var n := pool_keys.find(key)
	if n < 0:
		return
	var longest := maxi(image.get_width(), image.get_height())
	if longest > 256:
		var factor := 256.0 / longest
		image.resize(maxi(1, int(image.get_width() * factor)), maxi(1, int(image.get_height() * factor)), Image.INTERPOLATE_BILINEAR)
	var material: StandardMaterial3D = covers[n].material_override
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.albedo_color = Color.WHITE

func _aimed() -> Vector2i:
	if camera.position.z > 8.1 or bays.is_empty():
		return Vector2i(-1, -1)
	var direction := -camera.global_transform.basis.z
	if direction.z >= -0.1:
		return Vector2i(-1, -1)
	var distance := (0.085 - camera.global_position.z) / direction.z
	var hit: Vector3 = camera.global_position + direction * distance
	var bay := _bay_for_x(hit.x)
	if absf(hit.x - float(bay) * BAY_WIDTH) > 3.3:
		return Vector2i(-1, -1)
	var items: Array = bays[bay]["items"]
	var closest := -1
	var best := INF
	for i in range(items.size()):
		var x := float(bay) * BAY_WIDTH + float(i % 5 - 2) * 1.22
		var y := 2.8 if i < 5 else 1.15
		var score := Vector2(hit.x - x, hit.y - y).length_squared()
		if score < best:
			best = score
			closest = i
	return Vector2i(bay, closest)

func _horizontal(direction: int) -> void:
	if browsing:
		if back_selected:
			return
		var target := selected_slot + direction
		if target >= 0 and target < bays[selected_bay]["items"].size() and target / 5 == selected_slot / 5:
			selected_slot = target
		elif (direction > 0 and selected_slot % 5 == 4) or (direction < 0 and selected_slot % 5 == 0):
			var next_bay := selected_bay + direction
			if next_bay >= 0 and next_bay < bays.size():
				var row_start := (selected_slot / 5) * 5
				var next_slot := row_start if direction > 0 else row_start + 4
				if next_slot >= bays[next_bay]["items"].size():
					next_slot = bays[next_bay]["items"].size() - 1
				selected_bay = next_bay
				selected_slot = next_slot
				camera.position.x = float(next_bay) * BAY_WIDTH
				walking_rotation = Vector3.ZERO
				camera.look_at(Vector3(float(selected_bay) * BAY_WIDTH + float(selected_slot % 5 - 2) * 1.22, 2.8 if selected_slot < 5 else 1.15, 0.085))
				_refresh_window()
	else:
		camera.rotation_degrees.y -= direction * TURN_STEP
	_update_info()

func _vertical(direction: int) -> void:
	if browsing:
		if back_selected:
			if direction < 0:
				back_selected = false
		elif direction > 0:
			var target := selected_slot + 5
			if target < bays[selected_bay]["items"].size():
				selected_slot = target
			else:
				back_selected = true
		elif selected_slot >= 5:
			selected_slot -= 5
	else:
		var heading := -camera.global_transform.basis.z
		var next := camera.position - Vector3(heading.x, 0, heading.z).normalized() * WALK_STEP * direction
		camera.position.x = clampf(next.x, -3.5, float(bays.size() - 1) * BAY_WIDTH + 3.5)
		camera.position.z = clampf(next.z, 5.8, 11.5)
		_refresh_window()
	_update_info()

func jump_rack(direction: int) -> void:
	if not active or bays.is_empty():
		return
	var target := clampi(_bay_for_x(camera.position.x) + direction, 0, bays.size() - 1)
	camera.position.x = float(target) * BAY_WIDTH
	camera.rotation = Vector3.ZERO
	browsing = false
	back_selected = false
	_refresh_window()
	_update_info()

func _update_info() -> void:
	for n in range(cases.size()):
		var key := selected_bay * 10 + selected_slot
		var selected_now := browsing and not back_selected and pool_keys[n] == key
		var mat: StandardMaterial3D = cases[n].material_override
		mat.albedo_color = Color("4cd3bf") if selected_now else Color("463850")
		cases[n].scale = Vector3(1.08, 1.08, 1) if selected_now else Vector3.ONE
	if bays.is_empty():
		return
	var bay := selected_bay if browsing else _bay_for_x(camera.position.x)
	if browsing:
		var item: Dictionary = bays[bay]["items"][selected_slot]
		info.text = "BACK TO WALKING — press Select" if back_selected else str(bays[bay]["title"]) + "  •  " + str(item.get("title", "Untitled")) + "\nSelect: details  •  Back: walk  •  Left/Right: cases"
	else:
		info.text = str(bays[bay]["title"]) + "  •  Rack " + str(bay + 1) + "/" + str(bays.size()) + ("  •  " + indexing_note if not indexing_note.is_empty() else "") + "\nUp/Down: walk  •  Left/Right: turn  •  Face a rack and press Select"

func _inspect() -> void:
	if not active:
		return
	if not browsing:
		var target := _aimed()
		if target.x >= 0 and target.y >= 0:
			selected_bay = target.x
			selected_slot = target.y
			walking_rotation = camera.rotation
			browsing = true
			back_selected = false
			camera.look_at(Vector3(float(selected_bay) * BAY_WIDTH + float(selected_slot % 5 - 2) * 1.22, 2.8 if selected_slot < 5 else 1.15, 0.085))
	elif back_selected:
		go_back()
	else:
		inspect_requested.emit(bays[selected_bay]["items"][selected_slot])
	_update_info()

func go_back() -> void:
	if not active:
		return
	if browsing:
		browsing = false
		back_selected = false
		camera.rotation = walking_rotation
		_update_info()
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
	elif event.is_action_pressed("ui_page_down"):
		jump_rack(1)
	elif event.is_action_pressed("ui_page_up"):
		jump_rack(-1)
	else:
		return
	get_viewport().set_input_as_handled()
