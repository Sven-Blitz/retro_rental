extends Node3D
const RetroTheme = preload("res://scripts/retro_theme.gd")
const StoreSurfaces = preload("res://scripts/store_surfaces.gd")
## A walkable rental store with double-sided racks and resident cover art.
signal cover_requested(slot: int, item: Dictionary)
signal inspect_requested(item: Dictionary)
signal exit_requested
signal settings_requested
var walk_multiplier := 1.0
var look_multiplier := 1.0
var invert_y := false
var contact_shadows_enabled := true
const SLOTS_PER_BAY := 40
var cover_resolution := 128
var rack_fill := 40
var lighting_multiplier := 1.0
const WINDOW_BAYS := 4
const WALK_STEP := 0.7
const WALK_SPEED := 6.0
const TURN_STEP := 15.0
const RACK_X := 16.0
const RACK_Z := 13.0
const RACK_COLUMNS := 5
const ROOM_HALF_WIDTH := 44.0
const FRONT_Z := 19.0
const RACK_START_Z := -4.0
var shared_cover_textures: Dictionary = {}
var active := false
var interaction_enabled := true:
	set(value):
		interaction_enabled = value
		_sync_navigation()
var navigation: Control
var controls: HBoxContainer
var direction_buttons: Array[Button] = []
var highlighted_case := -1
var browsing := false
var indexing_note := ""
var back_selected := false
var walking_rotation := Vector3.ZERO
var bays: Array = []
var rack_count := 12
var rack_rows := 4
var selected_bay := 0
var selected_slot := 0
var nearby_bays: Array = []
var pool_start := -1
var pool_keys: Array[int] = []
var cases: Array[MeshInstance3D] = []
var covers: Array[MeshInstance3D] = []
var case_body_mesh: BoxMesh
var case_cover_mesh: QuadMesh
var contact_shadow_texture: ImageTexture
var camera: Camera3D
var overlay: CanvasLayer
var info: Label
var info_hint: Label
var info_panel: PanelContainer
var diagnostics_label: Label
var geometry: Node3D
var lobby_displays: Array[Dictionary] = []
var lobby_highlight: Node3D
const STAFF_DISPLAY_X := -19.0
const NEW_DISPLAY_X := -30.0
const DISPLAY_Z := 12.0
const DISPLAY_WIDTH := 6.8
const DISPLAY_DEPTH := 1.42
const DISPLAY_SIDE_TITLES := 5
const DISPLAY_TITLE_LIMIT := DISPLAY_SIDE_TITLES * 2
const DISPLAY_CASE_Z := 0.42
const DISPLAY_COVER_Z := DISPLAY_CASE_Z + 0.10

func _ready() -> void:
	camera = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 3.4, 15.0)
	camera.fov = 68.0
	camera.far = 220.0
	geometry = Node3D.new()
	add_child(geometry)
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
	info_panel = PanelContainer.new()
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var panel_style := RetroTheme.surface(Color(0.035, 0.075, 0.13, 0.89), Color(0.94, 0.74, 0.34, 0.7), 10, 9)
	info_panel.add_theme_stylebox_override("panel", panel_style)
	layout.add_child(info_panel)
	var info_lines := VBoxContainer.new()
	info_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_lines.add_theme_constant_override("separation", 3)
	info_panel.add_child(info_lines)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 23)
	info.add_theme_color_override("font_color", RetroTheme.CREAM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 510
	info_lines.add_child(info)
	info_hint = Label.new()
	info_hint.add_theme_font_size_override("font_size", 16)
	info_hint.add_theme_color_override("font_color", RetroTheme.MUTED)
	info_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lines.add_child(info_hint)
	diagnostics_label = Label.new()
	diagnostics_label.add_theme_font_size_override("font_size", 14)
	diagnostics_label.add_theme_constant_override("outline_size", 4)
	layout.add_child(diagnostics_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	controls = HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_END
	controls.add_theme_constant_override("separation", 7)
	layout.add_child(controls)
	direction_buttons.append(_button(controls, "←", func(): _horizontal(-1)))
	direction_buttons.append(_button(controls, "→", func(): _horizontal(1)))
	direction_buttons.append(_button(controls, "↑", func(): _vertical(-1)))
	direction_buttons.append(_button(controls, "↓", func(): _vertical(1)))
	_button(controls, "Select", _inspect)
	_button(controls, "Previous", func(): jump_rack(-1))
	_button(controls, "Next", func(): jump_rack(1))
	_button(controls, "Settings", func(): settings_requested.emit())
	_button(controls, "Back", go_back)
	navigation = preload("res://scripts/store_navigation.gd").new()
	overlay.add_child(navigation)
	navigation.motion_requested.connect(_move_camera)
	navigation.browse_requested.connect(_browse_direction)
	navigation.select_requested.connect(_inspect)
	navigation.case_tapped.connect(_tap_case)
	navigation.touch_ui.append(info_panel)
	navigation.touch_ui.append(diagnostics_label)
	for button in controls.get_children():
		navigation.touch_ui.append(button)
	navigation.back_requested.connect(go_back)
	navigation.settings_requested.connect(func(): settings_requested.emit())
	navigation.jump_requested.connect(jump_rack)
	navigation.touch_mode_changed.connect(func(_value): _update_info())
	hide_room()

func _sync_navigation() -> void:
	if not is_instance_valid(navigation):
		return
	navigation.set_enabled(active and interaction_enabled)
	navigation.set_browsing(browsing)
	controls.visible = navigation.enabled and navigation.touch_mode
	for button in direction_buttons:
		button.visible = browsing

func _button(parent: HBoxContainer, title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(80, 52)
	button.focus_mode = Control.FOCUS_NONE
	RetroTheme.button(button, title == "Select")
	button.pressed.connect(func():
		if active and interaction_enabled:
			callback.call())
	parent.add_child(button)
	return button

func _box(size: Vector3, position_value: Vector3, color: Color, unlit: bool = false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if unlit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	instance.mesh = mesh
	instance.position = position_value
	geometry.add_child(instance)
	return instance

var rack_centers: Array[Vector3] = []

func _rack_center(rack: int) -> Vector3:
	return rack_centers[rack]

func _rack_meshes() -> void:
	for part in range(2):
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		var mesh := BoxMesh.new()
		mesh.size = Vector3(10.7, 5.1, 0.12) if part == 0 else Vector3(10.8, 0.12, 0.68)
		mesh.material = StoreSurfaces.material("maple", Vector2(3.8, 2.0) if part == 0 else Vector2(3.8, 0.65), Color.WHITE if part == 0 else Color("fff0d4"))
		multi.mesh = mesh
		multi.instance_count = rack_count * (2 if part == 0 else 8)
		for rack in range(rack_count):
			var center := _rack_center(rack)
			for side_index in range(2):
				var side := 1.0 if side_index == 0 else -1.0
				if part == 0:
					var panel_basis := Basis(Vector3.RIGHT, -side * 0.085)
					multi.set_instance_transform(rack * 2 + side_index, Transform3D(panel_basis, center + Vector3(0, 2.55, side * 0.62)))
				else:
					for level in range(4):
						var y := 0.38 + float(level) * 1.2
						var z := side * (0.87 + float(3 - level) * 0.09)
						multi.set_instance_transform(rack * 8 + side_index * 4 + level, Transform3D(Basis.IDENTITY, center + Vector3(0, y, z)))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		geometry.add_child(instance)

func _add_bay(title: String, items: Array, first: bool, wall: bool) -> void:
	bays.append({"title": title, "items": items, "first": first, "wall": wall})

func show_catalog(sections: Array) -> void:
	bays.clear()
	lobby_highlight = null
	for child in geometry.get_children():
		geometry.remove_child(child)
		child.queue_free()
	# Allocate actual catalog bays to perimeter shelves before adding central racks.
	for section in sections:
		if not section is Dictionary or not section.get("items") is Array:
			continue
		var items: Array = section["items"]
		for offset in range(0, items.size(), rack_fill):
			_add_bay(str(section.get("title", "TITLES")), items.slice(offset, offset + rack_fill), offset == 0, false)
	if bays.is_empty():
		return
	rack_rows = 2
	while RACK_COLUMNS + rack_rows * 2 + rack_rows * RACK_COLUMNS * 2 < bays.size():
		rack_rows += 1
	var back_z := RACK_START_Z - float(rack_rows - 1) * RACK_Z - 10.0
	# Allocate each department to a compact cluster of nearby shelf faces.
	var locations: Array[Dictionary] = []
	rack_centers.clear()
	for column in range(RACK_COLUMNS):
		locations.append({"origin": Vector3(float(column - 2) * RACK_X, 0, back_z + 0.2), "yaw": 0.0, "wall": true})
	for row in range(rack_rows):
		var z: float = RACK_START_Z - float(row) * RACK_Z
		for facing in [1.0, -1.0]:
			locations.append({"origin": Vector3(-float(facing) * (ROOM_HALF_WIDTH - 0.2), 0, z), "yaw": float(facing) * PI / 2.0, "wall": true})
		for column in range(RACK_COLUMNS):
			var center := Vector3(float(column - 2) * RACK_X, 0, z)
			locations.append({"origin": center, "yaw": 0.0, "wall": false})
			locations.append({"origin": center, "yaw": PI, "wall": false})
	var start := 0
	while start < bays.size():
		var finish: int = start + 1
		while finish < bays.size() and not bool(bays[finish]["first"]):
			finish += 1
		# Prefer a perimeter seed, then expand around the same local area.
		var seed: Dictionary = locations[0]
		for candidate in locations:
			if bool(candidate["wall"]):
				seed = candidate
				break
		var anchor: Vector3 = seed["origin"]
		var department_positions: Array[Vector3] = []
		for i in range(start, finish):
			var best_index := 0
			var best_score := INF
			for j in range(locations.size()):
				var candidate: Dictionary = locations[j]
				var pos: Vector3 = candidate["origin"]
				var score: float = pos.distance_squared_to(anchor)
				if not department_positions.is_empty():
					var nearest := INF
					for placed in department_positions:
						nearest = minf(nearest, pos.distance_squared_to(placed))
					score = score * 0.65 + nearest * 0.35
				if score < best_score:
					best_score = score
					best_index = j
			var location: Dictionary = locations.pop_at(best_index)
			var origin: Vector3 = location["origin"]
			department_positions.append(origin)
			bays[i]["wall"] = location["wall"]
			bays[i]["origin"] = origin
			bays[i]["yaw"] = location["yaw"]
			bays[i]["side"] = -1.0 if is_equal_approx(float(location["yaw"]), PI) else 1.0
			if not bool(location["wall"]) and not rack_centers.has(origin):
				rack_centers.append(origin)
		start = finish
	rack_count = rack_centers.size()
	var depth := FRONT_Z - back_z
	var center_z := (back_z + FRONT_Z) * 0.5
	_surface_floor(Vector3(ROOM_HALF_WIDTH * 2.0, 0.2, depth), Vector3(0, -0.1, center_z))
	# A distinct vinyl entry lobby gives way to the carpeted browsing aisles.
	_surface_plane("vinyl", Vector2(ROOM_HALF_WIDTH * 2.0 - 0.2, 12.0), Vector3(0, 0.003, FRONT_Z - 6.0), false, Vector2(ROOM_HALF_WIDTH / 2.0, 3.0))
	_box(Vector3(ROOM_HALF_WIDTH * 2.0 - 0.5, 0.014, 0.12), Vector3(0, 0.014, FRONT_Z - 12.0), Color("c8a461"))
	_box(Vector3(ROOM_HALF_WIDTH * 2.0, 8.2, 0.2), Vector3(0, 4.1, back_z), Color("eee4d1"))
	_box(Vector3(0.2, 8.2, depth), Vector3(-ROOM_HALF_WIDTH, 4.1, center_z), Color("e1e6ee"))
	_box(Vector3(0.2, 8.2, depth), Vector3(ROOM_HALF_WIDTH, 4.1, center_z), Color("e1e6ee"))
	_surface_plane("ceiling", Vector2(ROOM_HALF_WIDTH * 2.0, depth), Vector3(0, 8.12, center_z), true, Vector2(ROOM_HALF_WIDTH / 2.0, depth / 4.0))
	# Blue wall bands and luminous ceiling panels establish the store interior.
	_box(Vector3(ROOM_HALF_WIDTH * 2.0 - 0.2, 0.42, 0.24), Vector3(0, 6.8, back_z + 0.16), Color("244a80"))
	_box(Vector3(0.24, 0.42, depth), Vector3(-ROOM_HALF_WIDTH + 0.12, 6.8, center_z), Color("244a80"))
	_box(Vector3(0.24, 0.42, depth), Vector3(ROOM_HALF_WIDTH - 0.12, 6.8, center_z), Color("244a80"))
	var light_panels: Array[Vector3] = []
	for row in range(rack_rows + 1):
		for x in [-32.0, -16.0, 0.0, 16.0, 32.0]:
			light_panels.append(Vector3(x, 8.065, 5.0 - float(row) * RACK_Z))
	_repeat_fixture(Vector3(4.8, 0.06, 2.2), light_panels, Color("fff5dc"), true)
	# A simple checkout counter near the entrance.
	_box(Vector3(6.5, 2.0, 2.2), Vector3(19.0, 1.0, 12.0), Color("edf1f7"))
	_box(Vector3(6.7, 0.18, 2.4), Vector3(19.0, 2.05, 12.0), Color("193b89"))
	_box(Vector3(6.5, 0.48, 0.12), Vector3(19.0, 1.3, 10.85), Color("244a80"))
	# Front lobby, entrance portal, checkout and promotional display.
	_box(Vector3(40, 0.18, 0.25), Vector3(-24, 4.5, FRONT_Z), Color("193b89"))
	_box(Vector3(40, 0.18, 0.25), Vector3(24, 4.5, FRONT_Z), Color("193b89"))
	_box(Vector3(40, 4.5, 0.2), Vector3(-24, 2.25, FRONT_Z), Color("eee4d1"))
	_box(Vector3(40, 4.5, 0.2), Vector3(24, 2.25, FRONT_Z), Color("eee4d1"))
	_box(Vector3(8, 3.7, 0.2), Vector3(0, 6.35, FRONT_Z), Color("193b89"))
	_store_sign("RETRO RENTAL", Vector3(0, 6.4, FRONT_Z - 0.16), PI, 64)
	_store_sign("MOVIE COLLECTION", Vector3(0, 7.65, back_z + 0.35), 0.0, 56)
	# Warm gold trim, carpet runner and branded checkout fixtures.
	_box(Vector3(ROOM_HALF_WIDTH * 2.0 - 0.2, 0.12, 0.25), Vector3(0, 6.49, back_z + 0.17), Color("efbd56"))
	for side in [-1.0, 1.0]:
		_box(Vector3(0.25, 0.12, depth), Vector3(side * (ROOM_HALF_WIDTH - 0.12), 6.49, center_z), Color("efbd56"))
		_box(Vector3(0.22, 0.3, depth), Vector3(side * (ROOM_HALF_WIDTH - 0.12), 0.15, center_z), Color("142541"))
	_box(Vector3(7.0, 0.015, 12.0), Vector3(0, 0.012, 10), Color("19304f"))
	_box(Vector3(0.10, 0.018, 12.0), Vector3(-3.5, 0.016, 10), Color("efbd56"))
	_box(Vector3(0.10, 0.018, 12.0), Vector3(3.5, 0.016, 10), Color("efbd56"))
	_box(Vector3(6.5, 0.12, 0.14), Vector3(19, 1.62, 10.83), Color("efbd56"))
	_box(Vector3(0.8, 0.15, 0.65), Vector3(18, 2.2, 12), Color("30343b"))
	_box(Vector3(0.72, 0.62, 0.48), Vector3(18, 2.55, 12), Color("30343b"))
	_box(Vector3(0.57, 0.44, 0.025), Vector3(18, 2.55, 12.25), Color("244a80"), true)
	var emblem := Sprite3D.new()
	emblem.texture = preload("res://assets/retro_rental.svg")
	emblem.pixel_size = 0.004
	emblem.position = Vector3(19, 0.95, 10.72)
	emblem.scale = Vector3(0.65, 0.65, 0.65)
	emblem.rotation.y = PI
	geometry.add_child(emblem)
	_build_store_finish(back_z, depth, center_z)
	_add_contact_shadows()
	_add_lobby_details()
	_add_store_lighting()
	_add_shelf_details()
	_add_retail_finishes()
	_add_architectural_surfaces(back_z, depth)
	_add_entrance_finish()
	_build_featured_posters()
	_build_lobby_displays()
	_add_wayfinding()
	if rack_count > 0:
		_rack_meshes()
	# Blue end panels on both ends of every freestanding rack.
	var endcaps := MultiMesh.new()
	endcaps.transform_format = MultiMesh.TRANSFORM_3D
	var end_mesh := _tapered_endcap()
	var end_material := StandardMaterial3D.new()
	end_material.albedo_color = Color("244a80")
	end_mesh.surface_set_material(0, end_material)
	endcaps.mesh = end_mesh
	endcaps.instance_count = rack_count * 2
	for rack in range(rack_count):
		for end in range(2):
			var center := _rack_center(rack)
			var offset := -5.48 if end == 0 else 5.48
			endcaps.set_instance_transform(rack * 2 + end, Transform3D(Basis.IDENTITY, center + Vector3(offset, 0.15, 0)))
	var endcaps_instance := MultiMeshInstance3D.new()
	endcaps_instance.multimesh = endcaps
	geometry.add_child(endcaps_instance)
	for wall in range(bays.size()):
		if not bays[wall]["wall"]:
			continue
		var origin: Vector3 = bays[wall]["origin"]
		var yaw: float = bays[wall]["yaw"]
		var basis := Basis(Vector3.UP, yaw)
		for level in range(4):
			_wall_fixture(Vector3(10.8, 0.12, 0.68), origin + basis * Vector3(0, 0.38 + float(level) * 1.2, 1.05), yaw, Color("eee5d4"))
		_wall_fixture(Vector3(10.8, 5.1, 0.12), origin + basis * Vector3(0, 2.55, 0.45), yaw, Color("c8c1b1"))
	for i in range(bays.size()):
		var origin: Vector3 = bays[i]["origin"]
		var yaw: float = bays[i]["yaw"]
		var basis := Basis(Vector3.UP, yaw)
		var accent := _department_accent(str(bays[i]["title"]))
		_wall_fixture(Vector3(10.5, 0.62, 0.12), origin + basis * Vector3(0, 5.95, 0.72), yaw, Color("244a80"))
		_wall_fixture(Vector3(10.5, 0.065, 0.16), origin + basis * Vector3(0, 6.29, 0.74), yaw, accent)
		_wall_fixture(Vector3(10.5, 0.065, 0.16), origin + basis * Vector3(0, 5.61, 0.74), yaw, accent)
		var caption: String = str(bays[i]["title"])
		var font: int = clampi(int(850.0 / maxf(1.0, float(caption.length()))), 14, 42)
		_store_sign(caption, origin + basis * Vector3(0, 5.95, 0.82), yaw, font)
	camera.position = Vector3(0, 3.4, 15.0)
	camera.rotation = Vector3.ZERO
	browsing = false
	back_selected = false
	_ensure_cover_slots(bays.size() * SLOTS_PER_BAY)
	shared_cover_textures.clear()
	nearby_bays.clear()
	pool_start = -1
	for n in range(pool_keys.size()):
		pool_keys[n] = -1
		(covers[n].material_override as StandardMaterial3D).albedo_texture = null
	active = true
	visible = true
	overlay.visible = true
	camera.current = true
	_refresh_window()
	_update_info()

func pause_room() -> void:
	active = false
	_sync_navigation()
	overlay.visible = false

func resume_room() -> void:
	active = true
	visible = true
	overlay.visible = true
	camera.current = true
	nearby_bays.clear()
	pool_start = -1
	_refresh_window()
	_update_info()

func hide_room() -> void:
	active = false
	_sync_navigation()
	visible = false
	if overlay:
		overlay.visible = false

func _bay_spot(bay: int) -> Vector3:
	var origin: Vector3 = bays[bay]["origin"]
	return origin + Basis(Vector3.UP, float(bays[bay]["yaw"])) * Vector3(0, 0, 3.0)

func _nearest_bay() -> int:
	var best := INF
	var closest := 0
	for i in range(bays.size()):
		var spot := _bay_spot(i)
		var d := Vector2(camera.position.x - spot.x, camera.position.z - spot.z).length_squared()
		if d < best:
			best = d
			closest = i
	return closest

func _case_position(bay: int, slot: int) -> Vector3:
	var origin: Vector3 = bays[bay]["origin"]
	var row := slot / 10
	var x := (float(slot % 10) - 4.5) * 1.05
	var y := 4.55 - float(row) * 1.2
	var z := 0.82 + float(row) * 0.09
	return origin + Basis(Vector3.UP, float(bays[bay]["yaw"])) * Vector3(x, y, z)

func _refresh_window() -> void:
	if bays.is_empty():
		return
	var wanted: Array = range(bays.size())
	if wanted == nearby_bays:
		return
	var retained: Dictionary = {}
	for n in range(pool_keys.size()):
		var old_material: StandardMaterial3D = covers[n].material_override
		if pool_keys[n] >= 0 and old_material.albedo_texture != null:
			retained[pool_keys[n]] = old_material.albedo_texture
	nearby_bays = wanted
	for n in range(cases.size()):
		var pool_bay := n / SLOTS_PER_BAY
		var slot := n % SLOTS_PER_BAY
		var valid: bool = pool_bay < wanted.size() and slot < bays[wanted[pool_bay]]["items"].size()
		cases[n].visible = valid
		covers[n].visible = valid
		var bay: int = wanted[pool_bay] if pool_bay < wanted.size() else 0
		pool_keys[n] = bay * SLOTS_PER_BAY + slot if valid else -1
		var material: StandardMaterial3D = covers[n].material_override
		material.albedo_texture = null
		material.albedo_color = Color("b9c5dc")
		if valid:
			var pos := _case_position(bay, slot)
			var yaw: float = bays[bay]["yaw"]
			cases[n].position = pos
			cases[n].rotation.y = yaw
			covers[n].position = pos + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.085)
			covers[n].rotation.y = yaw
			if retained.has(pool_keys[n]):
				material.albedo_texture = retained[pool_keys[n]]
				material.albedo_color = Color.WHITE
			else:
				cover_requested.emit(pool_keys[n], bays[bay]["items"][slot])

func set_cover(key: int, image: Image) -> void:
	if not active or image == null:
		return
	var n := pool_keys.find(key)
	if n < 0:
		return
	var path := str(bays[key / SLOTS_PER_BAY]["items"][key % SLOTS_PER_BAY].get("thumb", ""))
	if featured_materials.has(key):
		var featured_surfaces: Array = featured_materials[key]
		if not featured_surfaces.is_empty() and featured_surfaces[0].albedo_texture == null:
			var featured_texture := ImageTexture.create_from_image(image)
			for surface in featured_surfaces:
				surface.albedo_texture = featured_texture
				surface.albedo_color = Color.WHITE
	var material: StandardMaterial3D = covers[n].material_override
	if shared_cover_textures.has(path):
		material.albedo_texture = shared_cover_textures[path]
		material.albedo_color = Color.WHITE
		return
	var longest := maxi(image.get_width(), image.get_height())
	if longest > cover_resolution:
		var factor := float(cover_resolution) / longest
		image.resize(maxi(1, int(image.get_width() * factor)), maxi(1, int(image.get_height() * factor)), Image.INTERPOLATE_BILINEAR)
	if not image.has_mipmaps():
		image.generate_mipmaps()
	material.albedo_texture = ImageTexture.create_from_image(image)
	shared_cover_textures[path] = material.albedo_texture
	material.albedo_color = Color.WHITE

func _aimed() -> Vector2i:
	if bays.is_empty():
		return Vector2i(-1, -1)
	var direction := -camera.global_transform.basis.z
	var closest_bay := -1
	var closest_slot := -1
	var best_distance := INF
	for bay in range(bays.size()):
		var origin: Vector3 = bays[bay]["origin"]
		var basis := Basis(Vector3.UP, float(bays[bay]["yaw"]))
		var local_direction: Vector3 = basis.inverse() * direction
		var local_camera: Vector3 = basis.inverse() * (camera.position - origin)
		if local_direction.z >= -0.1:
			continue
		var distance := (1.0 - local_camera.z) / local_direction.z
		if distance <= 0.0 or distance > 7.0 or distance >= best_distance:
			continue
		var hit: Vector3 = camera.position + direction * distance
		var local_hit: Vector3 = basis.inverse() * (hit - origin)
		if absf(local_hit.x) > 5.5 or local_hit.y < 0.25 or local_hit.y > 7.0:
			continue
		var best_score := INF
		var items: Array = bays[bay]["items"]
		for slot in range(items.size()):
			var pos := _case_position(bay, slot)
			var score := hit.distance_squared_to(pos)
			if score < best_score:
				best_score = score
				closest_slot = slot
		if closest_slot >= 0:
			closest_bay = bay
			best_distance = distance
	return Vector2i(closest_bay, closest_slot)

func _horizontal(direction: int) -> void:
	if browsing:
		if back_selected:
			return
		var target := selected_slot + direction
		if target >= 0 and target < bays[selected_bay]["items"].size() and target / 10 == selected_slot / 10:
			selected_slot = target
		elif (direction > 0 and (selected_slot % 10 == 9 or target >= bays[selected_bay]["items"].size())) or (direction < 0 and selected_slot % 10 == 0):
			var next_bay := selected_bay + direction
			if next_bay >= 0 and next_bay < bays.size():
				selected_bay = next_bay
				selected_slot = 0 if direction > 0 else mini(9, bays[next_bay]["items"].size() - 1)
				var spot := _bay_spot(next_bay)
				camera.position = Vector3(spot.x, 3.4, spot.z)
				walking_rotation = Vector3(0, float(bays[next_bay]["yaw"]), 0)
				camera.look_at(_case_position(selected_bay, selected_slot))
				_refresh_window()
	else:
		_move_camera(Vector2.ZERO, Vector2(direction * TURN_STEP, 0), 0.0)
		return
	_update_info()

func _vertical(direction: int) -> void:
	if browsing:
		if back_selected:
			if direction < 0:
				back_selected = false
		elif direction > 0:
			var target := selected_slot + 10
			if target < bays[selected_bay]["items"].size():
				selected_slot = target
			else:
				back_selected = true
		elif selected_slot >= 10:
			selected_slot -= 10
	else:
		_move_camera(Vector2(0, direction), Vector2.ZERO, WALK_STEP / WALK_SPEED)
		return
	_update_info()

func _browse_direction(direction: Vector2i) -> void:
	if direction.x != 0:
		_horizontal(direction.x)
	elif direction.y != 0:
		_vertical(direction.y)

func _blocked(destination: Vector3) -> bool:
	if absf(destination.x - 19.0) < 3.7 and absf(destination.z - 12.0) < 1.6:
		return true
	if not lobby_displays.is_empty() and absf(destination.z - DISPLAY_Z) < DISPLAY_DEPTH * 0.5 + 0.40:
		for x in [STAFF_DISPLAY_X, NEW_DISPLAY_X]:
			if absf(destination.x - float(x)) < DISPLAY_WIDTH * 0.5 + 0.40:
				return true
	for rack in range(rack_count):
		var center := _rack_center(rack)
		if absf(destination.x - center.x) < 5.8 and absf(destination.z - center.z) < 1.65:
			return true
	return false

func _move_camera(move: Vector2, look_degrees: Vector2, delta: float) -> void:
	if not active or not interaction_enabled or browsing:
		return
	camera.rotation_degrees.y -= look_degrees.x * look_multiplier
	camera.rotation_degrees.x = clampf(camera.rotation_degrees.x - look_degrees.y * look_multiplier * (-1.0 if invert_y else 1.0), -50.0, 50.0)
	var displacement := Basis(Vector3.UP, camera.rotation.y) * Vector3(move.x, 0, move.y) * WALK_SPEED * walk_multiplier * delta
	# Resolve each axis separately so you can slide around shelf corners.
	var destination := camera.position
	destination.x = clampf(destination.x + displacement.x, -ROOM_HALF_WIDTH + 2.0, ROOM_HALF_WIDTH - 2.0)
	if not _blocked(destination):
		camera.position.x = destination.x
	destination = camera.position
	destination.z = clampf(destination.z + displacement.z, RACK_START_Z - float(rack_rows - 1) * RACK_Z - 8.2, FRONT_Z - 1.5)
	if not _blocked(destination):
		camera.position.z = destination.z
	_update_info()

func jump_rack(direction: int) -> void:
	if not active or not interaction_enabled or bays.is_empty():
		return
	var target := clampi(_nearest_bay() + direction, 0, bays.size() - 1)
	var spot := _bay_spot(target)
	camera.position = Vector3(spot.x, 3.4, spot.z)
	camera.rotation = Vector3(0, float(bays[target]["yaw"]), 0)
	browsing = false
	back_selected = false
	_refresh_window()
	_update_info()

func _update_info() -> void:
	_sync_navigation()
	# Continuous walking must not repaint every case in a large library every frame.
	var desired := pool_keys.find(selected_bay * SLOTS_PER_BAY + selected_slot) if browsing and not back_selected else -1
	if highlighted_case != desired:
		if highlighted_case >= 0 and highlighted_case < cases.size():
			(cases[highlighted_case].material_override as StandardMaterial3D).albedo_color = Color("263d78")
			cases[highlighted_case].scale = Vector3.ONE
		highlighted_case = desired
		if highlighted_case >= 0:
			(cases[highlighted_case].material_override as StandardMaterial3D).albedo_color = Color("efbd56")
			cases[highlighted_case].scale = Vector3(1.08, 1.08, 1)
	if is_instance_valid(lobby_highlight):
		lobby_highlight.hide()
	if bays.is_empty():
		return
	var bay := selected_bay if browsing else _nearest_bay()
	if browsing:
		var item: Dictionary = bays[bay]["items"][selected_slot]
		info.text = "Return to walking" if back_selected else str(bays[bay]["title"]) + "  •  " + str(item.get("title", "Untitled")) + _watch_badge(item)
		info_hint.text = "Select to confirm" if back_selected else ("Tap a cover: details  •  Back: walk" if navigation.touch_mode else "Select: details  •  Back: walk  •  Arrows: cases")
	else:
		var lobby_target := _aimed_lobby_display()
		if not lobby_target.is_empty():
			if is_instance_valid(lobby_highlight):
				lobby_highlight.position = lobby_target["position"]
				lobby_highlight.rotation.y = 0.0 if float(lobby_target["side"]) > 0.0 else PI
				lobby_highlight.show()
			var title: String = str(lobby_target["item"].get("title", "Untitled"))
			info.text = str(lobby_target["department"]) + "  •  " + title
			info_hint.text = "Tap or Select: title details" if navigation.touch_mode else "Select/A: title details"
			return
		info_hint.text = "Joystick: move • Drag: look • Tap a cover: details" if navigation.touch_mode else "D-pad: move/turn • Sticks: move/look • Select/A: browse"
		info.text = ("Store entrance" if camera.position.z > FRONT_Z - 12.0 else str(bays[bay]["title"])) + ("  •  " + indexing_note if not indexing_note.is_empty() else "")

# Pick the visible case intersected by the touch ray. Each row has its
# own depth on an A-frame rack. Empty slots/gaps do not select another title.
func _touch_target(point: Vector2) -> Dictionary:
	var world_origin := camera.project_ray_origin(point)
	var direction := camera.project_ray_normal(point)
	var nearest := 7.0
	var target: Dictionary = {}
	for bay in range(bays.size()):
		var inverse := Basis(Vector3.UP, float(bays[bay]["yaw"])).inverse()
		var origin: Vector3 = inverse * (world_origin - Vector3(bays[bay]["origin"]))
		var ray := inverse * direction
		if ray.z >= -0.1:
			continue
		var items: Array = bays[bay]["items"]
		for row in range(4):
			var distance := (0.905 + float(row) * 0.09 - origin.z) / ray.z
			if distance <= 0.0 or distance >= nearest:
				continue
			var hit := origin + ray * distance
			var center_y := 4.55 - float(row) * 1.2
			if absf(hit.x) > 5.5 or absf(hit.y - center_y) > 0.6:
				continue
			# A closer shelf surface occludes a more distant case, even
			# when the tap is between covers or on an unoccupied slot.
			nearest = distance
			target = {}
			var col := roundi(hit.x / 1.05 + 4.5)
			var slot := row * 10 + col
			if col >= 0 and col < 10 and slot < items.size() and absf(hit.x - (float(col) - 4.5) * 1.05) <= 0.46 and absf(hit.y - center_y) <= 0.55:
				target = {"item": items[slot], "bay": bay, "slot": slot}
	# The promotional shelves have front and rear cases. Compare their
	# actual intersection distances with rack hits, rather than prioritizing
	# a stand that might be behind the selected rack.
	if not lobby_displays.is_empty() and absf(direction.z) >= 0.1:
		var side := 1.0 if direction.z < 0.0 else -1.0
		var distance := (DISPLAY_Z + side * DISPLAY_COVER_Z - world_origin.z) / direction.z
		if distance > 0.0 and distance < nearest:
			var hit := world_origin + direction * distance
			if hit.y >= 0.0 and hit.y <= 4.1 and (absf(hit.x - STAFF_DISPLAY_X) <= DISPLAY_WIDTH * 0.5 or absf(hit.x - NEW_DISPLAY_X) <= DISPLAY_WIDTH * 0.5):
				target = {}
				for display in lobby_displays:
					var center: Vector3 = display["position"]
					if float(display["side"]) == side and absf(hit.x - center.x) <= 0.53 and absf(hit.y - center.y) <= 0.61:
						target = {"item": display["item"]}
						break
	return target

func _tap_case(point: Vector2) -> void:
	if not active or not interaction_enabled:
		return
	var target := _touch_target(point)
	if target.is_empty():
		return
	if browsing and target.has("bay"):
		selected_bay = int(target["bay"])
		selected_slot = int(target["slot"])
		back_selected = false
	inspect_requested.emit(target["item"])

func _inspect() -> void:
	if not active or not interaction_enabled:
		return
	if not browsing:
		var lobby_target := _aimed_lobby_display()
		if not lobby_target.is_empty():
			inspect_requested.emit(lobby_target["item"])
			return
		var target := _aimed()
		if target.x >= 0 and target.y >= 0:
			selected_bay = target.x
			selected_slot = target.y
			walking_rotation = camera.rotation
			browsing = true
			back_selected = false
			camera.look_at(_case_position(selected_bay, selected_slot))
	elif back_selected:
		go_back()
	else:
		inspect_requested.emit(bays[selected_bay]["items"][selected_slot])
	_update_info()

func go_back() -> void:
	if not active or not interaction_enabled:
		return
	if browsing:
		browsing = false
		back_selected = false
		camera.rotation = walking_rotation
		_update_info()
	else:
		exit_requested.emit()

func _ensure_cover_slots(count: int) -> void:
	if case_body_mesh == null:
		case_body_mesh = BoxMesh.new()
		case_body_mesh.size = Vector3(0.91, 1.10, 0.14)
		case_cover_mesh = QuadMesh.new()
		case_cover_mesh.size = Vector2(0.70, 1.05)
	while cases.size() < count:
		var body := MeshInstance3D.new()
		body.mesh = case_body_mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("263d78")
		body.material_override = mat
		add_child(body)
		cases.append(body)
		var front := MeshInstance3D.new()
		front.mesh = case_cover_mesh
		var front_mat := StandardMaterial3D.new()
		front_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		front_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		front_mat.albedo_color = Color("b9c5dc")
		front.material_override = front_mat
		add_child(front)
		covers.append(front)
		pool_keys.append(-1)

func _store_sign(caption: String, location: Vector3, yaw: float, font: int, outline: int = 8) -> Label3D:
	var sign_label := Label3D.new()
	sign_label.text = caption
	sign_label.font_size = font
	sign_label.pixel_size = 0.012
	sign_label.modulate = Color("fff1cf")
	sign_label.outline_size = outline
	# Never draw mirrored letters through the reverse side of a sign.
	sign_label.double_sided = false
	sign_label.no_depth_test = false
	sign_label.position = location
	sign_label.rotation.y = yaw
	geometry.add_child(sign_label)
	return sign_label

func _double_sided_sign(caption: String, location: Vector3, width: float, height: float, font: int, subtitle: String = "") -> void:
	var sign_id := caption.to_lower().replace(" ", "_")
	var backing := _box(Vector3(width, height, 0.22), location, Color("142541"))
	backing.name = "SignBacking_" + sign_id
	for y in [-1.0, 1.0]:
		_box(Vector3(width + 0.08, 0.06, 0.27), location + Vector3(0, float(y) * (height * 0.5), 0), RetroTheme.GOLD)
	for side in [1.0, -1.0]:
		var yaw := 0.0 if side > 0.0 else PI
		var face := location + Vector3(0, 0.13 if not subtitle.is_empty() else 0.0, float(side) * 0.15)
		var label := _store_sign(caption, face, yaw, font, 4)
		label.name = ("SignFront_" if side > 0.0 else "SignBack_") + sign_id
		if not subtitle.is_empty():
			var sublabel := _store_sign(subtitle, location + Vector3(0, -0.25, float(side) * 0.15), yaw, 21, 3)
			sublabel.name = ("SignSubtitleFront_" if side > 0.0 else "SignSubtitleBack_") + sign_id

# Shared meshes keep repeated architectural details inexpensive on mobile GPUs.
func _repeat_fixture(size: Vector3, positions: Array[Vector3], color: Color, unlit: bool = false) -> void:
	if positions.is_empty():
		return
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	if unlit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = positions.size()
	for i in range(positions.size()):
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	geometry.add_child(instance)

func _build_store_finish(back_z: float, depth: float, center_z: float) -> void:
	# Suspended ceiling grid and recessed fluorescent fixture housings.
	var crossbars: Array[Vector3] = []
	var longbars: Array[Vector3] = []
	var housings: Array[Vector3] = []
	var louvers: Array[Vector3] = []
	for i in range(int(depth / 4.0) + 1):
		crossbars.append(Vector3(0, 8.095, back_z + float(i) * 4.0))
	for i in range(23):
		longbars.append(Vector3(-ROOM_HALF_WIDTH + float(i) * 4.0, 8.095, center_z))
	for row in range(rack_rows + 1):
		for x in [-32.0, -16.0, 0.0, 16.0, 32.0]:
			housings.append(Vector3(x, 8.14, 5.0 - float(row) * RACK_Z))
			for offset in [-0.68, 0.0, 0.68]:
				louvers.append(Vector3(x, 8.028, 5.0 - float(row) * RACK_Z + float(offset)))
	_repeat_fixture(Vector3(ROOM_HALF_WIDTH * 2.0 - 0.2, 0.045, 0.055), crossbars, Color("aeb5bf"))
	_repeat_fixture(Vector3(0.055, 0.045, depth), longbars, Color("aeb5bf"))
	_repeat_fixture(Vector3(5.0, 0.10, 2.4), housings, Color("a6afbd"))
	_repeat_fixture(Vector3(4.8, 0.035, 0.045), louvers, Color("c4c8bd"))
	# Gold shelf lips, navy kickplates and matching rack crowns.
	var lips: Array[Vector3] = []
	var bases: Array[Vector3] = []
	var crowns: Array[Vector3] = []
	for rack in range(rack_count):
		var center := _rack_center(rack)
		bases.append(center + Vector3(0, 0.16, 0))
		crowns.append(center + Vector3(0, 5.25, 0))
		for side in [-1.0, 1.0]:
			for level in range(4):
				lips.append(center + Vector3(0, 0.38 + float(level) * 1.2, side * (1.22 + float(3 - level) * 0.09)))
	_repeat_fixture(Vector3(10.8, 0.065, 0.055), lips, Color("efbd56"))
	_repeat_fixture(Vector3(10.8, 0.30, 2.1), bases, Color("142541"))
	_repeat_fixture(Vector3(10.9, 0.20, 1.6), crowns, Color("244a80"))
	# A single opaque sign board with independent outward-facing text.
	_double_sided_sign("CHECKOUT", Vector3(19, 4.10, 12), 6.50, 0.92, 48)
	for x in [16.05, 21.95]:
		_box(Vector3(0.14, 1.50, 0.18), Vector3(float(x), 2.90, 12), Color("244a80"))

# Quad UVs map one continuous tiling across the floor or ceiling.
func _surface_floor(size: Vector3, location: Vector3) -> void:
	_surface_plane("carpet", Vector2(size.x, size.z), location + Vector3(0, size.y * 0.5, 0), false, Vector2(size.x / 4.0, size.z / 4.0))

func _surface_plane(kind: String, size: Vector2, location: Vector3, ceiling: bool, repeats: Vector2) -> void:
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = StoreSurfaces.material(kind, repeats)
	var instance := MeshInstance3D.new()
	instance.name = "Finish_" + kind
	instance.mesh = mesh
	instance.rotation.x = PI / 2.0 if ceiling else -PI / 2.0
	instance.position = location
	geometry.add_child(instance)

func _add_lobby_details() -> void:
	# Framed entrance glazing and branded door headers.
	for x in [-3.8, 0.0, 3.8]:
		_box(Vector3(0.16, 4.5, 0.22), Vector3(x, 2.25, FRONT_Z), Color("30343b"))
	_box(Vector3(8.0, 0.16, 0.24), Vector3(0, 4.5, FRONT_Z), Color("30343b"))
	for x in [-2.0, 2.0]:
		_box(Vector3(0.8, 0.10, 0.14), Vector3(x, 2.1, FRONT_Z - 0.18), Color("efbd56"))
	# Decorative counter cabinetry and return slot.
	for x in [16.8, 19.0, 21.2]:
		_box(Vector3(1.9, 0.72, 0.07), Vector3(x, 0.62, 10.86), Color("d2d9e2"))
		_box(Vector3(0.45, 0.065, 0.10), Vector3(x, 0.86, 10.79), Color("30343b"))
	_box(Vector3(1.8, 0.25, 0.09), Vector3(20.9, 1.65, 10.77), Color("30343b"))
	_store_sign("RETURNS", Vector3(20.9, 1.95, 10.7), PI, 20)
	# Framed wall advertising panels with original store branding.
	for side in [-1.0, 1.0]:
		var x: float = float(side) * (ROOM_HALF_WIDTH - 0.18)
		for z in [10.0]:
			_box(Vector3(0.14, 3.6, 4.6), Vector3(x, 3.8, z), Color("efbd56"))
			_box(Vector3(0.16, 3.38, 4.38), Vector3(x - side * 0.09, 3.8, z), Color("142541"))
			_store_sign("RETRO RENTAL", Vector3(x - side * 0.21, 4.25, z), -side * PI / 2.0, 36)
			_store_sign("MOVIE NIGHT STARTS HERE", Vector3(x - side * 0.21, 3.45, z), -side * PI / 2.0, 22)

# Camera-local environment avoids changing the main menu lighting.
func _add_store_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("142541")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("fff1dc")
	environment.ambient_light_energy = 0.78 * lighting_multiplier
	camera.environment = environment
	# Broad fill without expensive real-time shadows or per-rack lights.
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("dce8ff")
	fill.light_energy = 0.70
	fill.rotation_degrees = Vector3(-65, -35, 0)
	fill.shadow_enabled = false
	geometry.add_child(fill)

func _add_shelf_details() -> void:
	var uprights: Array[Vector3] = []
	var rails: Array[Vector3] = []
	var panels: Array[Vector3] = []
	for rack in range(rack_count):
		var center: Vector3 = _rack_center(rack)
		for side in [-1.0, 1.0]:
			var facing: float = float(side)
			for x in [-5.3, 5.3]:
				uprights.append(center + Vector3(float(x), 2.65, facing * 1.0))
			for level in range(4):
				var y: float = 0.47 + float(level) * 1.2
				rails.append(center + Vector3(0, y, facing * (1.24 + float(3 - level) * 0.09)))
			panels.append(center + Vector3(0, 5.23, facing * 0.86))
	_repeat_fixture(Vector3(0.12, 4.95, 0.13), uprights, Color("30343b"))
	_repeat_fixture(Vector3(10.5, 0.055, 0.035), rails, Color("c8c1b1"))
	_repeat_fixture(Vector3(10.5, 0.09, 0.08), panels, Color("efbd56"))
	# A retro CRT display and keyboard on the existing checkout counter.
	_box(Vector3(0.92, 0.76, 0.64), Vector3(20.2, 2.54, 12.0), Color("bcb6a7"))
	_box(Vector3(0.72, 0.54, 0.035), Vector3(20.2, 2.56, 12.34), Color("142541"), true)
	_store_sign("RENTAL", Vector3(20.2, 2.56, 12.37), 0.0, 18)
	# An unlit phosphor screen and scanlines evoke a rental POS, without a
	# screen-wide postprocess or additional lights.
	_box(Vector3(0.72, 0.54, 0.035), Vector3(20.2, 2.56, 11.66), Color("102e25"), true)
	for line in range(7):
		_box(Vector3(0.67, 0.012, 0.02), Vector3(20.2, 2.34 + float(line) * 0.07, 11.63), Color("234b35"), true)
	_store_sign("RETRO POS", Vector3(20.2, 2.65, 11.59), PI, 12)
	_store_sign("READY", Vector3(20.2, 2.46, 11.59), PI, 12)
	_box(Vector3(0.06, 0.04, 0.03), Vector3(20.57, 2.22, 11.65), Color("72ca8c"), true)
	_box(Vector3(0.85, 0.06, 0.32), Vector3(20.2, 2.18, 12.65), Color("bcb6a7"))

func _wall_fixture(size: Vector3, location: Vector3, yaw: float, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if color == Color("c8c1b1") or color == Color("eee5d4"):
		material = StoreSurfaces.material("maple", Vector2(3.8, 2.0) if size.y > 1.0 else Vector2(3.8, 0.65))
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = location
	instance.rotation.y = yaw
	geometry.add_child(instance)

# Low-cost retail detailing, with shared geometry for repeated fixtures.
func _add_retail_finishes() -> void:
	var feet: Array[Vector3] = []
	var end_trim: Array[Vector3] = []
	for rack in range(rack_count):
		var center: Vector3 = _rack_center(rack)
		for x in [-5.1, 5.1]:
			for z in [-0.85, 0.85]:
				feet.append(center + Vector3(float(x), 0.07, float(z)))
		for x in [-5.61, 5.61]:
			end_trim.append(center + Vector3(float(x), 2.5, 0))
	_repeat_fixture(Vector3(0.38, 0.14, 0.38), feet, Color("30343b"))
	_repeat_fixture(Vector3(0.045, 4.5, 0.12), end_trim, Color("efbd56"))
	# Branded checkout lane and entrance welcome mat.
	_box(Vector3(5.8, 0.025, 2.5), Vector3(0, 0.035, 16.5), Color("142541"))
	_box(Vector3(5.8, 0.028, 0.08), Vector3(0, 0.04, 15.3), Color("efbd56"))
	_box(Vector3(5.8, 0.028, 0.08), Vector3(0, 0.04, 17.7), Color("efbd56"))
	_box(Vector3(6.4, 0.12, 0.14), Vector3(19, 1.9, 10.79), Color("efbd56"))
	_box(Vector3(0.9, 0.12, 0.65), Vector3(17.1, 2.2, 12.0), Color("30343b"))
	_box(Vector3(0.72, 0.08, 0.42), Vector3(17.1, 2.3, 12.0), Color("bcb6a7"))
	_store_sign("WELCOME TO RETRO RENTAL", Vector3(0, 5.35, FRONT_Z - 0.18), PI, 36)

var featured_materials: Dictionary = {}

func _build_featured_posters() -> void:
	featured_materials.clear()
	var candidates: Array[Dictionary] = []
	for bay in range(bays.size()):
		var items: Array = bays[bay]["items"]
		for slot in range(items.size()):
			var item: Dictionary = items[slot]
			if str(item.get("type", "")) == "movie" and not str(item.get("thumb", "")).is_empty():
				candidates.append({"key": bay * SLOTS_PER_BAY + slot, "item": item})
	candidates.sort_custom(func(a, b): return int(a["item"].get("addedAt", 0)) > int(b["item"].get("addedAt", 0)))
	for i in range(mini(4, candidates.size())):
		var x: float = [-16.0, -8.0, 8.0, 16.0][i]
		var location := Vector3(x, 2.8, FRONT_Z - 0.28)
		_box(Vector3(2.6, 3.7, 0.16), location, Color("efbd56"))
		_box(Vector3(2.42, 3.52, 0.18), location + Vector3(0, 0, -0.07), Color("142541"))
		var mesh := QuadMesh.new()
		mesh.size = Vector2(2.2, 3.3)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("244a80")
		var poster := MeshInstance3D.new()
		poster.mesh = mesh
		poster.material_override = material
		poster.position = location + Vector3(0, 0, -0.18)
		poster.rotation.y = PI
		geometry.add_child(poster)
		_register_featured_material(int(candidates[i]["key"]), material)
		_box(Vector3(2.75, 0.12, 0.28), location + Vector3(0, 1.92, -0.12), Color("efbd56"), true)
		_store_sign("FEATURED", location + Vector3(0, 2.04, -0.2), PI, 28)

func _add_architectural_surfaces(back_z: float, depth: float) -> void:
	# Repeated ceiling tile seams and wall pilasters use shared meshes.
	var seams_x: Array[Vector3] = []
	var seams_z: Array[Vector3] = []
	var pilasters: Array[Vector3] = []
	var kickplates: Array[Vector3] = []
	for x in range(-42, 43, 4):
		seams_x.append(Vector3(float(x), 8.105, (FRONT_Z + back_z) * 0.5))
	for row in range(int(depth / 4.0)):
		var z: float = back_z + 2.0 + float(row) * 4.0
		seams_z.append(Vector3(0, 8.105, z))
	for row in range(int(depth / 8.0)):
		var z: float = back_z + 4.0 + float(row) * 8.0
		for side in [-1.0, 1.0]:
			pilasters.append(Vector3(float(side) * (ROOM_HALF_WIDTH - 0.16), 4.1, z))
			kickplates.append(Vector3(float(side) * (ROOM_HALF_WIDTH - 0.18), 0.24, z))
	_repeat_fixture(Vector3(0.045, 0.025, depth), seams_x, Color("b5bdc8"))
	_repeat_fixture(Vector3(ROOM_HALF_WIDTH * 2.0, 0.025, 0.045), seams_z, Color("b5bdc8"))
	_repeat_fixture(Vector3(0.12, 8.0, 0.14), pilasters, Color("c9d1dc"))
	_repeat_fixture(Vector3(0.16, 0.35, 0.22), kickplates, Color("30343b"))

func _add_entrance_finish() -> void:
	# Keep the entire eight-unit doorway clear of advertising.
	for x in [-3.85, 0.0, 3.85]:
		_box(Vector3(0.14, 4.4, 0.16), Vector3(float(x), 2.2, FRONT_Z - 0.22), Color("b8c4d0"))
	for x in [-1.95, 1.95]:
		var center := Vector3(float(x), 2.65, FRONT_Z - 0.19)
		_box(Vector3(3.55, 2.65, 0.08), center, Color("303f53"))
		_box(Vector3(3.38, 2.48, 0.09), center + Vector3(0, 0, -0.06), Color("506b85"))
		_box(Vector3(3.38, 0.045, 0.10), center + Vector3(0, 0.92, -0.12), Color("a7bacb"))
		_box(Vector3(3.38, 0.045, 0.10), center + Vector3(0, -0.92, -0.12), Color("a7bacb"))
		_box(Vector3(3.55, 0.17, 0.16), Vector3(float(x), 0.18, FRONT_Z - 0.24), Color("b8c4d0"))
		_box(Vector3(3.38, 0.56, 0.12), Vector3(float(x), 0.62, FRONT_Z - 0.28), Color("8295a1"))
		_box(Vector3(3.38, 0.06, 0.15), Vector3(float(x), 1.04, FRONT_Z - 0.32), Color("b8c4d0"))
		_box(Vector3(0.055, 2.4, 0.02), center + Vector3(-0.85, 0, -0.14), Color("7993a6"))
		_box(Vector3(0.10, 2.4, 0.02), center + Vector3(-0.64, 0, -0.14), Color("69869a"))
	_box(Vector3(8.15, 0.12, 0.24), Vector3(0, 4.48, FRONT_Z - 0.23), Color("efbd56"))
	_box(Vector3(8.15, 0.07, 0.28), Vector3(0, 4.59, FRONT_Z - 0.23), Color("fff1cf"), true)
	_box(Vector3(1.43, 0.37, 0.12), Vector3(0, 4.1, FRONT_Z - 0.32), Color("2f604a"), true)
	_store_sign("EXIT", Vector3(0, 4.1, FRONT_Z - 0.40), PI, 23)
	# Framed storefront wall panels, outside the poster and door areas.
	for x in [-29.0, 29.0]:
		_box(Vector3(10.0, 3.8, 0.14), Vector3(float(x), 2.5, FRONT_Z - 0.15), Color("244a80"))
		_box(Vector3(9.7, 3.5, 0.16), Vector3(float(x), 2.5, FRONT_Z - 0.24), Color("142541"))
		_store_sign("YOUR NEIGHBORHOOD VIDEO STORE", Vector3(float(x), 2.75, FRONT_Z - 0.36), PI, 24)
		_store_sign("MOVIES  •  TV  •  COLLECTIONS", Vector3(float(x), 2.05, FRONT_Z - 0.36), PI, 20)

# Promotional cases reuse a real catalog slot and its artwork. No extra HTTP
# requests, new cache entries, or duplicate genre/collection rack assignments.
func _register_featured_material(key: int, material: StandardMaterial3D) -> void:
	if not featured_materials.has(key):
		featured_materials[key] = []
	featured_materials[key].append(material)

func _build_lobby_displays() -> void:
	lobby_displays.clear()
	var candidates: Array[Dictionary] = []
	for bay in range(bays.size()):
		var items: Array = bays[bay]["items"]
		for slot in range(items.size()):
			var item: Dictionary = items[slot]
			if str(item.get("type", "")) == "movie" and not str(item.get("thumb", "")).is_empty():
				candidates.append({"key": bay * SLOTS_PER_BAY + slot, "item": item})
	if candidates.is_empty():
		return
	var latest := candidates.duplicate()
	# Date added describes new additions to the user's library, not theatrical releases.
	latest.sort_custom(func(a, b):
		var date_a := int(a["item"].get("addedAt", 0))
		var date_b := int(b["item"].get("addedAt", 0))
		if date_a != date_b:
			return date_a > date_b
		return str(a["item"].get("title", "")).naturalnocasecmp_to(str(b["item"].get("title", ""))) < 0)
	var recent := latest.slice(0, mini(DISPLAY_TITLE_LIMIT, latest.size()))
	var picked := candidates.duplicate()
	picked.sort_custom(func(a, b):
		var score_a := _recommendation_score(a["item"])
		var score_b := _recommendation_score(b["item"])
		if not is_equal_approx(score_a, score_b):
			return score_a > score_b
		return str(a["item"].get("title", "")).naturalnocasecmp_to(str(b["item"].get("title", ""))) < 0)
	var recent_keys: Dictionary = {}
	for entry in recent:
		recent_keys[entry["key"]] = true
	var staff: Array = []
	var staff_keys: Dictionary = {}
	for entry in picked:
		if not recent_keys.has(entry["key"]):
			staff.append(entry)
			staff_keys[entry["key"]] = true
			if staff.size() >= DISPLAY_TITLE_LIMIT:
				break
	# Fill the stand even in libraries with fewer than 20 eligible movies.
	# Prefer non-overlap; only share titles between stands when necessary.
	for entry in picked:
		if staff.size() >= DISPLAY_TITLE_LIMIT:
			break
		if not staff_keys.has(entry["key"]):
			staff.append(entry)
			staff_keys[entry["key"]] = true
	_build_display_cases(STAFF_DISPLAY_X, staff, "STAFF PICKS")
	_build_display_cases(NEW_DISPLAY_X, recent, "NEW RELEASES")
	_build_lobby_highlight()

func _recommendation_score(item: Dictionary) -> float:
	var rating = item.get("audienceRating", item.get("rating", 0))
	return float(rating) if rating is float or rating is int or (rating is String and rating.is_valid_float()) else 0.0

func _build_display_cases(x: float, entries: Array, department: String) -> void:
	# A slim two-sided display: five titles face each aisle in a full stand.
	# All centers remain at eye level for a TV remote with no pitch controls.
	var stem := Vector3(x, 0, DISPLAY_Z)
	var base := _box(Vector3(DISPLAY_WIDTH, 0.72, DISPLAY_DEPTH), stem + Vector3(0, 0.36, 0), Color("193b89"))
	base.name = "DisplayBase_" + department.to_lower().replace(" ", "_")
	_box(Vector3(DISPLAY_WIDTH, 0.10, DISPLAY_DEPTH), stem + Vector3(0, 0.77, 0), RetroTheme.GOLD)
	_box(Vector3(DISPLAY_WIDTH - 0.18, 3.10, 0.22), stem + Vector3(0, 2.35, 0), Color("142541"))
	_box(Vector3(DISPLAY_WIDTH, 0.16, DISPLAY_DEPTH - 0.08), stem + Vector3(0, 2.52, 0), Color("244a80"))
	_box(Vector3(DISPLAY_WIDTH, 0.12, DISPLAY_DEPTH - 0.08), stem + Vector3(0, 3.92, 0), Color("244a80"))
	for offset in [-3.26, 3.26]:
		_box(Vector3(0.14, 3.11, DISPLAY_DEPTH - 0.14), stem + Vector3(float(offset), 2.35, 0), Color("244a80"))
		_box(Vector3(0.12, 0.23, 0.18), stem + Vector3(float(offset), 4.08, 0), Color("244a80"))
	_double_sided_sign(department, stem + Vector3(0, 4.62, 0), DISPLAY_WIDTH - 0.10, 0.96, 42, "RECENTLY ADDED" if department == "NEW RELEASES" else "")
	var front_count := mini(DISPLAY_SIDE_TITLES, (entries.size() + 1) / 2)
	var back_count := entries.size() - front_count
	for side in [1.0, -1.0]:
		var facing := float(side)
		_box(Vector3(DISPLAY_WIDTH, 0.075, 0.10), stem + Vector3(0, 2.61, facing * (DISPLAY_DEPTH * 0.5 - 0.05)), RetroTheme.GOLD)
		_box(Vector3(DISPLAY_WIDTH, 0.055, 0.10), stem + Vector3(0, 3.83, facing * (DISPLAY_DEPTH * 0.5 - 0.05)), Color("fff1cf"), true)
		var count := front_count if side > 0 else back_count
		var offset := 0 if side > 0 else front_count
		var yaw := 0.0 if side > 0 else PI
		for i in range(count):
			var entry: Dictionary = entries[offset + i]
			var location := stem + Vector3(facing * (float(i) - float(count - 1) * 0.5) * 1.23, 3.22, facing * DISPLAY_CASE_Z)
			_box(Vector3(1.06, 1.22, 0.18), location, Color("142541"))
			var quad := QuadMesh.new()
			quad.size = Vector2(0.85, 1.12)
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color("b9c5dc")
			var poster := MeshInstance3D.new()
			poster.mesh = quad
			poster.material_override = material
			poster.position = location + Vector3(0, 0, facing * 0.10)
			poster.rotation.y = yaw
			geometry.add_child(poster)
			_register_featured_material(int(entry["key"]), material)
			lobby_displays.append({"item": entry["item"], "key": entry["key"], "department": department, "position": poster.position, "side": facing})

func _aimed_lobby_display() -> Dictionary:
	if lobby_displays.is_empty():
		return {}
	var direction := -camera.global_transform.basis.z
	if absf(direction.z) < 0.1:
		return {}
	var selected: Dictionary = {}
	var nearest := 7.0
	for display in lobby_displays:
		var facing: float = display["side"]
		# Only the outward-facing near side can be selected, never cases
		# hidden behind the central panel or facing away from the player.
		if direction.z * facing >= -0.1:
			continue
		var center: Vector3 = display["position"]
		var distance := (center.z - camera.position.z) / direction.z
		if distance <= 0.0 or distance > nearest:
			continue
		var hit := camera.position + direction * distance
		if absf(hit.x - center.x) <= 0.53 and absf(hit.y - center.y) <= 0.61:
			nearest = distance
			selected = display
	return selected

func _build_lobby_highlight() -> void:
	lobby_highlight = Node3D.new()
	geometry.add_child(lobby_highlight)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffda74")
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for edge in range(4):
		var bar := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		if edge < 2:
			mesh.size = Vector3(1.09, 0.035, 0.025)
			bar.position = Vector3(0, -0.625 if edge == 0 else 0.625, 0.02)
		else:
			mesh.size = Vector3(0.035, 1.25, 0.025)
			bar.position = Vector3(-0.54 if edge == 2 else 0.54, 0, 0.02)
		mesh.material = gold
		bar.mesh = mesh
		lobby_highlight.add_child(bar)
	lobby_highlight.hide()

# Department colors are accents, not replacements for the readable text signs.
func _department_accent(title: String) -> Color:
	var type := title.to_upper()
	if "COMEDY" in type or "FAMILY" in type:
		return Color("7cc4b0")
	if "HORROR" in type or "THRILLER" in type:
		return Color("cd8583")
	if "SCI" in type or "FANTASY" in type:
		return Color("a4a7e3")
	if "DRAMA" in type or "ROMANCE" in type:
		return Color("d7a589")
	if "TV" in type or "ANIMATION" in type:
		return Color("7cb6d9")
	return RetroTheme.GOLD

func _tapered_endcap() -> ArrayMesh:
	# A prism, narrow at the crown and wide at the foot. Same physical rack
	# bounds as before; no change to collision, cover slots or selection.
	var v := PackedVector3Array([
		Vector3(-0.11, 0, -1.36), Vector3(-0.11, 0, 1.36),
		Vector3(-0.11, 4.90, 0.76), Vector3(-0.11, 4.90, -0.76),
		Vector3(0.11, 0, -1.36), Vector3(0.11, 0, 1.36),
		Vector3(0.11, 4.90, 0.76), Vector3(0.11, 4.90, -0.76)])
	var faces := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [3, 7, 6, 2], [0, 4, 7, 3], [1, 2, 6, 5]]
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in faces:
		for index in [face[0], face[1], face[2], face[0], face[2], face[3]]:
			builder.add_vertex(v[index])
	builder.generate_normals()
	return builder.commit()

func _add_wayfinding() -> void:
	# Front lobby overhead wayfinding, entirely above walking/selection height.
	_box(Vector3(14.0, 0.86, 0.26), Vector3(0, 7.28, 5.2), Color("142541"))
	_box(Vector3(14.1, 0.06, 0.32), Vector3(0, 7.76, 5.2), RetroTheme.GOLD)
	_box(Vector3(14.1, 0.06, 0.32), Vector3(0, 6.82, 5.2), RetroTheme.GOLD)
	_store_sign("GENRES & COLLECTIONS", Vector3(0, 7.29, 5.37), 0, 43)
	_store_sign("←  CHECKOUT     •     FEATURED  →", Vector3(0, 7.29, 5.03), PI, 32)
	for x in [-6.2, 6.2]:
		_box(Vector3(0.11, 0.34, 0.11), Vector3(float(x), 7.95, 5.2), Color("30343b"))
	# Original shop branding at both customer-facing lobby wall ends.
	for x in [-29.0, 29.0]:
		var badge := Sprite3D.new()
		badge.texture = preload("res://assets/retro_rental.svg")
		badge.pixel_size = 0.0026
		badge.position = Vector3(float(x), 3.6, FRONT_Z - 0.42)
		badge.rotation.y = PI
		badge.shaded = false
		geometry.add_child(badge)

# One batched, baked contact-shadow plane per rack. Provides grounding without
# real-time shadow maps, SSAO, screen-space effects or per-rack lights.
func set_contact_shadows_enabled(value: bool) -> void:
	contact_shadows_enabled = value
	var shadows := geometry.find_child("BakedRackContactShadows", true, false) as MultiMeshInstance3D
	if is_instance_valid(shadows):
		shadows.visible = value

func _add_contact_shadows() -> void:
	if rack_count == 0:
		return
	if contact_shadow_texture == null:
		var image := Image.create(64, 32, false, Image.FORMAT_RGBA8)
		for y in range(32):
			for x in range(64):
				var dx := absf(float(x) / 63.0 * 2.0 - 1.0)
				var dy := absf(float(y) / 31.0 * 2.0 - 1.0)
				var strength := (1.0 - smoothstep(0.68, 1.0, dx)) * (1.0 - smoothstep(0.36, 1.0, dy))
				image.set_pixel(x, y, Color(0.025, 0.038, 0.065, strength * 0.48))
		image.generate_mipmaps()
		contact_shadow_texture = ImageTexture.create_from_image(image)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = contact_shadow_texture
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var quad := QuadMesh.new()
	quad.size = Vector2(12.7, 3.7)
	quad.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = quad
	multi.instance_count = rack_count
	for i in range(rack_count):
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), _rack_center(i) + Vector3(0, 0.008, 0)))
	var instance := MultiMeshInstance3D.new()
	instance.name = "BakedRackContactShadows"
	instance.visible = contact_shadows_enabled
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(instance)

func _watch_badge(item: Dictionary) -> String:
	if str(item.get("type", "")) not in ["movie", "episode"]:
		return ""
	if int(item.get("viewOffset", 0)) >= 1000:
		return "  •  In progress"
	return "  •  Watched" if int(item.get("viewCount", 0)) > 0 else "  •  Unwatched"
