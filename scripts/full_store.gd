extends Node3D
const BannerSettings = preload("res://scripts/device_settings.gd")
const RetroTheme = preload("res://scripts/retro_theme.gd")
const WireRackMesh = preload("res://scripts/wire_rack_mesh.gd")
const GuideVisual = preload("res://scripts/guide_visual.gd")
const StorefrontDesign = preload("res://scripts/storefront_design.gd")
const StoreSurfaces = preload("res://scripts/store_surfaces.gd")
const StorePolish = preload("res://scripts/store_polish.gd")
const StoreCatalog = preload("res://scripts/store_catalog.gd")
const ERA_TEAL := Color("23696a")
const ERA_BURGUNDY := Color("663249")
const ERA_PLUM := Color("382638")
const ERA_MINT := Color("8bd3bf")
const ERA_ROSE := Color("e99eb0")
const ERA_CREAM := Color("f6e4c9")
const ERA_GOLD := Color("f3c88a")
const LOBBY_GRAPHICS = [
	preload("res://assets/entrance_neighborhood.svg"),
	preload("res://assets/entrance_video_club.svg"),
	preload("res://assets/entrance_movie_night.svg"),
	preload("res://assets/entrance_rewind.svg"),
]
var staff_lettering: FontVariation
## A walkable rental store with double-sided racks and resident cover art.
signal cover_requested(slot: int, item: Dictionary)
signal inspect_requested(item: Dictionary)
signal exit_requested
signal settings_requested
signal station_requested(station: String)
var walk_multiplier := 1.0
var look_multiplier := 1.0
var invert_y := false
var contact_shadows_enabled := true
var quest_graphics := false
var catalog_revision := 0
var quest_display_bevel := false
const SLOTS_PER_BAY := 40
const SHARED_ROW_LIMIT := 8
const WALL_TIERS := 4
const FREESTANDING_TIERS := 3
const COMPACT_LIMIT := 14
const COMPACT_FACE_COLUMNS := [2, 1, 2, 1]
const COMPACT_TIERS := 3
const COMPACT_STEP := 1.16
const COMPACT_DEPTH := 1.12
const COMPACT_HALF_FOOTPRINT := Vector2(1.35, 1.35)
const COMPACT_VIEW_DISTANCE := 2.27
const COMPACT_POD_X := [-24.0, 24.0, -8.0, 8.0]
const COMPACT_POD_SIZE := 3
const COMPACT_POD_SPACING := 4.55
const COMPACT_NARROW_VIEW_DISTANCE := 1.80
var cover_resolution := BannerSettings.shelf_resolution(BannerSettings.AUTO_SHELF_RESOLUTION)
var rack_fill := 40
var lighting_multiplier := 1.0
var storefront := "neighborhood"
var rack_face_batches: Array[MultiMeshInstance3D] = []
var fixture_detail := "balanced":
	set(value):
		if fixture_detail == value:
			return
		fixture_detail = value
		# Swap the shared mesh without resetting the catalog, player, routes or art.
		for batch in rack_face_batches:
			if is_instance_valid(batch):
				batch.multimesh.mesh = WireRackMesh.face(value, int(batch.get_meta("tiers", WALL_TIERS)))
		if is_instance_valid(geometry):
			var pools := geometry.get_node_or_null("BakedFluorescentPools") as MultiMeshInstance3D
			if is_instance_valid(pools):
				pools.visible = value != "performance"

func _finish(key: String, fallback: Variant) -> Variant:
	return StorefrontDesign.finish(storefront, key, fallback)

const WALK_STEP := 0.7
const WALK_SPEED := 6.0
const TURN_STEP := 15.0
const RACK_X := 16.0
# Keep the original side-to-side layout; halve the usable gap between
# the 2.83-unit-deep freestanding racks, not their center-to-center pitch.
const RACK_HALF_DEPTH := 1.415
const RACK_COLLISION_HALF_DEPTH := 1.65
const OLD_RACK_Z := 12.0
const AISLE_CLEAR := (OLD_RACK_Z - 2.0 * RACK_HALF_DEPTH) * 0.5
const RACK_Z := 2.0 * RACK_HALF_DEPTH + AISLE_CLEAR
const SIDE_WALL_PITCH := 12.0
const WALL_RACK_PROJECTION := 1.66
const ROUTE_CELL := 0.5
const RACK_COLUMNS := 5
const ROOM_HALF_WIDTH := 44.0
const FRONT_Z := 19.0
const RENTAL_BANNER_TICKET_X := 6.83
const RENTAL_BANNER_TICKET_WIDTH := 2.4
const RENTAL_BANNER_TICKET_GAP := 0.34
const RENTAL_BANNER_TEXT_WIDTH := 2.0 * (RENTAL_BANNER_TICKET_X - RENTAL_BANNER_TICKET_WIDTH * 0.5 - RENTAL_BANNER_TICKET_GAP)
const RACK_START_Z := 1.0
# Keep an open center path but flank both perimeter aisles a bit more closely.
const PERIMETER_RACK_X := 33.15
const NEIGHBORHOOD_TRIM := Color("29272d")
const NEIGHBORHOOD_GLOW = preload("res://assets/aisle_warm_wash.svg")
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
var cover_indices: Dictionary = {}
var pool_keys: Array[int] = []
var cases: Array[MeshInstance3D] = []
var covers: Array[MeshInstance3D] = []
var case_body_mesh: BoxMesh
var case_cover_mesh: QuadMesh
var audio_body_mesh: BoxMesh
var audio_cover_mesh: QuadMesh
var camera: Camera3D
var overlay: CanvasLayer
var info: Label
var info_hint: Label
var info_panel: PanelContainer
var diagnostics_label: Label
var geometry: Node3D
var rental_banner: Label3D
var rental_banner_text := BannerSettings.DEFAULT_BANNER
var lobby_displays: Array[Dictionary] = []
var lobby_highlight: Node3D
var interactive_stations: Array[Dictionary] = []
var checkout_count_labels: Array[Label3D] = []
var rental_count := 0
var route_grid: AStarGrid2D
var route_target: Dictionary = {}
var route_points: PackedVector3Array = []
var route_mesh: MeshInstance3D
var route_marker: Node3D
var route_goal_marker: MeshInstance3D
var route_clear_button: Button
var route_last_recalculate := 0
const ROUTE_COLOR := Color("62f4ce")
const TREATS_POSITION := Vector3(-8.6, 0.0, 9.2)
const TREATS_HALF_FOOTPRINT := Vector2(2.62, 1.37)
const LOBBY_TILE_DEPTH := 12.0
const LOBBY_TILE_EDGE_Z := FRONT_Z - LOBBY_TILE_DEPTH
const KIOSK_BASE_DEPTH := 0.95
const KIOSK_COUNTER_WIDTH := 2.20
const KIOSK_SIGN_TRIM := 0.08
const KIOSK_Z := LOBBY_TILE_EDGE_Z + KIOSK_BASE_DEPTH * 0.5
const WALL_POSTER_HEIGHT := 2.8
const WALL_POSTER_SIZE := Vector2(2.2, 3.3)
const FEATURE_TEXTURE_LIMIT := 320
const SEARCH_KIOSK_X := 8.3
const CONTINUE_KIOSK_X := 12.4
const STAFF_DISPLAY_X := -19.0
const NEW_DISPLAY_X := -30.0
const DISPLAY_Z := 12.0
const SETTINGS_DESK := Vector3(37.0, 0.0, 14.2)
const SETTINGS_DESK_YAW := -PI / 2.0
const SETTINGS_DESK_HALF := Vector2(1.18, 1.83)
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
	route_clear_button = _button(controls, "Clear route", func(): clear_route(); _update_info())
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
	route_clear_button.visible = not route_target.is_empty()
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

# Single-segment chamfer: six flat faces, twelve edge strips and eight corners.
# Exact outer dimensions are preserved; no extra materials or draw calls.
static func _chamfer_box(size: Vector3, radius: float) -> ArrayMesh:
	var h := size * 0.5
	var r := minf(radius, minf(h.x, minf(h.y, h.z)) * 0.45)
	var core := h - Vector3.ONE * r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in range(3):
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for sign_value in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = sign_value
			var points: Array[Vector3] = []
			for corner in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
				var p := Vector3.ZERO
				p[axis] = h[axis] * sign_value
				p[u] = core[u] * corner.x
				p[v] = core[v] * corner.y
				points.append(p)
			_chamfer_face(st, points, normal, h)
		for a in [-1.0, 1.0]:
			for b in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[u] = a
				n[v] = b
				var pts: Array[Vector3] = []
				for end in [-1.0, 1.0]:
					var p := Vector3.ZERO
					p[axis] = core[axis] * end
					p[u] = h[u] * a
					p[v] = core[v] * b
					var q := p
					q[u] = core[u] * a
					q[v] = h[v] * b
					if end < 0:
						pts.append(p)
						pts.append(q)
					else:
						pts.append(q)
						pts.append(p)
				_chamfer_face(st, pts, n.normalized(), h)
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var n := Vector3(x,y,z)
				var base := core * n
				_chamfer_face(st, [base + Vector3(x*r,0,0), base + Vector3(0,y*r,0), base + Vector3(0,0,z*r)], n.normalized(), h)
	return st.commit()

static func _chamfer_face(st: SurfaceTool, pts: Array[Vector3], normal: Vector3, h: Vector3) -> void:
	# Godot uses clockwise front-facing winding.
	var reverse := (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(normal) > 0.0
	var axis := normal.abs().max_axis_index()
	var u := (axis + 1) % 3
	var v := (axis + 2) % 3
	for i in range(1, pts.size() - 1):
		for index in ([0, i+1, i] if reverse else [0, i, i+1]):
			var p := pts[index]
			st.set_normal(normal)
			st.set_uv(Vector2(p[u] / (2.0*h[u]) + 0.5, 0.5 - p[v] / (2.0*h[v])))
			st.add_vertex(p)

func _box(size: Vector3, position_value: Vector3, color: Color, unlit: bool = false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	RetroTheme.paint(material, "albedo_color", color)
	if unlit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	if quest_graphics and quest_display_bevel and not unlit:
		instance.mesh = _chamfer_box(size, 0.035)
		instance.material_override = material
	else:
		instance.mesh = mesh
	instance.position = position_value
	geometry.add_child(instance)
	return instance

var rack_centers: Array[Vector3] = []
var compact_centers: Array[Vector3] = []

func _rack_center(rack: int) -> Vector3:
	return rack_centers[rack]

# Real open-wire fixture faces. Small spatial batches retain useful culling
# in large stores; even the lowest preset has functional grid and baskets.
func _rack_metal() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = _finish("metal", Color("292d32"))
	material.roughness = 0.58
	material.metallic = 0.18
	return material

func _rack_meshes() -> void:
	var free_faces: Array[Transform3D] = []
	var wall_faces: Array[Transform3D] = []
	var ordered := rack_centers.duplicate()
	ordered.sort_custom(func(a: Vector3, b: Vector3): return a.x < b.x if is_equal_approx(a.z, b.z) else a.z < b.z)
	for center in ordered:
		for yaw in [0.0, PI]:
			free_faces.append(Transform3D(Basis(Vector3.UP, yaw), center))
	for bay in bays:
		if bay["wall"] and not bay["compact"]:
			wall_faces.append(Transform3D(Basis(Vector3.UP, float(bay["yaw"])), bay["origin"]))
	var metal := _rack_metal()
	_batch_rack_faces(free_faces, FREESTANDING_TIERS, metal)
	_batch_rack_faces(wall_faces, WALL_TIERS, metal)

func _batch_rack_faces(placements: Array[Transform3D], tiers: int, metal: Material) -> void:
	if placements.is_empty():
		return
	var mesh := WireRackMesh.face(fixture_detail, tiers)
	for offset in range(0, placements.size(), 12):
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = mini(12, placements.size() - offset)
		for i in range(multi.instance_count):
			multi.set_instance_transform(i, placements[offset + i])
		var instance := MultiMeshInstance3D.new()
		instance.name = "OpenWireRackFaces_%d_%d" % [tiers, offset / 12]
		instance.set_meta("tiers", tiers)
		instance.multimesh = multi
		instance.material_override = metal
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.add_child(instance)
		rack_face_batches.append(instance)

func _bay_tiers(bay: Dictionary) -> int:
	return COMPACT_TIERS if bay["compact"] else (WALL_TIERS if bay["wall"] else FREESTANDING_TIERS)

func _tier_case_y(bay: Dictionary, row: int) -> float:
	return 4.55 - float(row + WALL_TIERS - _bay_tiers(bay)) * WireRackMesh.ROW_STEP

func _tier_case_depth(bay: Dictionary, row: int) -> float:
	return 0.82 + float(row + WALL_TIERS - _bay_tiers(bay)) * 0.09

func _bay_capacity(bay: Dictionary) -> int:
	return _bay_tiers(bay) * (SHARED_ROW_LIMIT if bay.has("short_rows") else 10)

func _add_bay(title: String, items: Array, first: bool, compact: bool) -> void:
	bays.append({"title": title, "items": items, "first": first, "wall": false, "compact": compact})

# Stocking is a display-only operation. Keep the original item dictionaries and
# track filler slots separately so search guidance and promotions prefer real stock.
func _movie_stock(items: Array) -> bool:
	return not items.is_empty() and items.all(func(item): return item is Dictionary and item.get("type") == "movie")

# Keep repeat cases together within a physical row (or within a single
# column on narrow wire racks). Titles keep their relative catalog order.
# Plex audience rating is a useful preference when spare slots are scarce;
# unrated/equally rated titles use alphabetical order for stock priority.
func _stock_priority(a: Dictionary, b: Dictionary) -> bool:
	var a_score := _recommendation_score(a)
	var b_score := _recommendation_score(b)
	if not is_equal_approx(a_score, b_score):
		return a_score > b_score
	return str(a.get("title", "")).naturalnocasecmp_to(str(b.get("title", ""))) < 0

func _grouped_stock(originals: Array, source: Array, capacity: int, span: int) -> Dictionary:
	if originals.size() >= capacity:
		return {"items": originals.duplicate(), "stock_copies": {}}
	var items: Array = []
	var copies := {}
	var ranked: Array = []
	var cursor := 0
	var original_index := 0
	var segments := ceili(float(capacity) / span)
	for segment in range(segments):
		var width := mini(span, capacity - items.size())
		var count := mini(width, ceili(float(originals.size() - original_index) / (segments - segment)))
		var groups: Array = []
		for i in range(count):
			groups.append({"item": originals[original_index + i], "count": 1, "original": true})
		original_index += count
		var priority := groups.duplicate()
		priority.sort_custom(func(a, b): return _stock_priority(a["item"], b["item"]))
		var free := width - count
		# Give the higher-rated originals a second copy, then a third.
		# Do not leave a single spare slot for an isolated filler title.
		for group in priority:
			if free == 0:
				break
			group["count"] += 1
			free -= 1
		var triples := mini(free, priority.size())
		if free - triples == 1 and triples > 0:
			triples -= 1
		for i in range(triples):
			priority[i]["count"] += 1
			free -= 1
		# When there are still open slots, borrow pairs/triples of other
		# movies from the same department, not lone cases from distant racks.
		while free > 0:
			if free == 1 and not groups.is_empty():
				groups[-1]["count"] += 1
				free -= 1
				continue
			if ranked.is_empty():
				ranked = source.duplicate()
				ranked.sort_custom(_stock_priority)
			var item: Dictionary = ranked[cursor % ranked.size()]
			for attempt in range(ranked.size()):
				item = ranked[cursor % ranked.size()]
				cursor += 1
				if not groups.any(func(group): return group["item"] == item):
					break
			var quantity := 3 if free % 2 == 1 else 2
			groups.append({"item": item, "count": quantity, "original": false})
			free -= quantity
		for group in groups:
			for index in range(group["count"]):
				if not group["original"] or index > 0:
					copies[items.size()] = true
				items.append(group["item"])
	return {"items": items, "stock_copies": copies}

func _stock_shared_rows(bay: Dictionary) -> void:
	var original: Array = bay["items"]
	var original_rows: Array = bay["short_rows"]
	var items: Array = []
	var rows: Array = []
	var copies := {}
	for row_index in range(_bay_tiers(bay)):
		var group: Dictionary = original_rows[row_index % original_rows.size()]
		var source: Array = original.slice(int(group["first"]), int(group["first"]) + int(group["count"]))
		var originals := source if row_index < original_rows.size() else []
		# The center sign splits this row into two four-case spans.
		var stock := _grouped_stock(originals, source, SHARED_ROW_LIMIT, SHARED_ROW_LIMIT / 2)
		var row_items: Array = stock["items"]
		rows.append({"title": group["title"], "first": items.size(), "count": row_items.size()})
		for slot in stock["stock_copies"]:
			copies[items.size() + slot] = true
		items.append_array(row_items)
	bay["items"] = items
	bay["short_rows"] = rows
	bay["stock_copies"] = copies

func _stock_movie_shelves() -> void:
	# Called only after rack locations are assigned; no copies can cause a
	# department to grow, create a new rack, or change the room dimensions.
	var occupied := {}
	for bay in bays:
		if not bay["compact"] and not bay["wall"]:
			var side: int = 1 if is_zero_approx(float(bay["yaw"])) else 2
			occupied[bay["origin"]] = int(occupied.get(bay["origin"], 0)) | side
	var original_bay_count := bays.size()
	for index in range(original_bay_count):
		var bay: Dictionary = bays[index]
		var source: Array = bay.get("stock_pool", [])
		bay.erase("stock_pool")
		if not _movie_stock(bay["items"]):
			continue
		if bay.has("short_rows"):
			_stock_shared_rows(bay)
		else:
			var originals: Array = bay["items"]
			var columns := _bay_columns(index)
			var capacity := COMPACT_TIERS * columns if bay["compact"] else _bay_capacity(bay)
			var span := COMPACT_TIERS if bay["compact"] and columns == 1 else columns
			var stock := _grouped_stock(originals, source if not source.is_empty() else originals, capacity, span)
			bay["items"] = stock["items"]
			bay["stock_copies"] = stock["stock_copies"]
		# A freestanding A-frame already has shelves on both sides. Stock an
		# unused reverse face only when it has not been assigned another group.
		if not bay["compact"] and not bay["wall"] and int(occupied[bay["origin"]]) != 3:
			var reverse := bay.duplicate()
			reverse["yaw"] = PI if is_zero_approx(float(bay["yaw"])) else 0.0
			reverse["side"] = -float(bay["side"])
			reverse["first"] = false
			if bay.has("short_rows"):
				# Reuse each row's existing department, grouping its copies.
				var rows: Array = bay["short_rows"]
				var reverse_items: Array = []
				for group in rows:
					var row_source: Array = []
					for item in bay["items"].slice(int(group["first"]), int(group["first"]) + int(group["count"])):
						if not row_source.has(item):
							row_source.append(item)
					var stock := _grouped_stock([], row_source, SHARED_ROW_LIMIT, SHARED_ROW_LIMIT / 2)
					reverse_items.append_array(stock["items"])
				reverse["items"] = reverse_items
			else:
				var reverse_source: Array = []
				for item in bay["items"]:
					if not reverse_source.has(item):
						reverse_source.append(item)
				var stock := _grouped_stock([], reverse_source, _bay_capacity(bay), 10)
				reverse["items"] = stock["items"]
			var copies := {}
			for slot in range(reverse["items"].size()):
				copies[slot] = true
			reverse["stock_copies"] = copies
			bays.append(reverse)
			occupied[bay["origin"]] = 3

func _is_stock_copy(bay: int, slot: int) -> bool:
	return bays[bay].get("stock_copies", {}).has(slot)

func _bay_columns(bay: int) -> int:
	return COMPACT_FACE_COLUMNS[bays[bay]["compact_face"]] if bays[bay]["compact"] else 10

func _compact_row_y(row: int) -> float:
	return 3.40 - float(row) * COMPACT_STEP

func _compact_slot_x(column: int, columns: int) -> float:
	return (float(column) - float(columns - 1) * 0.5) * COMPACT_STEP

func _add_compact_faces(title: String, items: Array, rack: int) -> int:
	var faces: Array[Array] = [[], [], [], []]
	var item_index := 0
	# Fill the top level around the rack first, then the levels below.
	for _row in range(COMPACT_TIERS):
		for face in range(COMPACT_FACE_COLUMNS.size()):
			for _column in range(COMPACT_FACE_COLUMNS[face]):
				if item_index >= items.size():
					break
				faces[face].append(items[item_index])
				item_index += 1
	var count := 0
	for face in range(faces.size()):
		if faces[face].is_empty():
			continue
		_add_bay(title, faces[face], true, true)
		bays[-1]["compact_rack"] = rack
		bays[-1]["compact_face"] = face
		bays[-1]["stock_pool"] = items
		count += 1
	return count

# Place wire racks in groups of two or three, spread left/right along the
# browsing aisles. Fill aisle rows before putting another group in the same row.
func _compact_layout(count: int, rows: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if count == 0:
		return result
	var pod_count := ceili(float(count) / COMPACT_POD_SIZE)
	var aisle_count := maxi(1, rows - 1)
	var rows_used := mini(aisle_count, pod_count)
	for pod in range(pod_count):
		var ordinal := pod % rows_used
		var row := roundi(float(ordinal * (aisle_count - 1)) / maxi(1, rows_used - 1))
		var lane := pod / rows_used
		var pod_x: float = COMPACT_POD_X[lane]
		if ordinal % 2 == 1:
			pod_x = -pod_x
		var pod_z := RACK_START_Z - (float(row) + 0.5) * RACK_Z
		# Split the remainder across the first groups so four racks means
		# two pairs, not a group of three plus an isolated stand.
		var size := count / pod_count + (1 if pod < count % pod_count else 0)
		for index in range(size):
			var x := pod_x + (float(index) - float(size - 1) * 0.5) * COMPACT_POD_SPACING
			result.append(Vector3(x, 0.0, pod_z))
	return result

func _room_back_z() -> float:
	# Equal usable rear aisle, measured to the front of the rear wall fixtures.
	return RACK_START_Z - float(rack_rows - 1) * RACK_Z - RACK_HALF_DEPTH - AISLE_CLEAR - WALL_RACK_PROJECTION

func _walk_back_z() -> float:
	return _room_back_z() + 1.8

func _shelf_locations() -> Array[Dictionary]:
	var locations: Array[Dictionary] = []
	var back_z := _room_back_z()
	for column in range(RACK_COLUMNS):
		locations.append({"origin": Vector3(float(column - 2) * RACK_X, 0, back_z + 0.2), "yaw": 0.0, "wall": true})
	# Wall shelves run longitudinally, so using the tighter aisle pitch here
	# would intersect their 10.64-unit-wide frames and the rear corner.
	var wall_z := RACK_START_Z
	while wall_z - WireRackMesh.HALF_WIDTH > back_z + WALL_RACK_PROJECTION:
		for facing in [1.0, -1.0]:
			locations.append({"origin": Vector3(-float(facing) * (ROOM_HALF_WIDTH - 0.2), 0, wall_z), "yaw": float(facing) * PI / 2.0, "wall": true})
		wall_z -= SIDE_WALL_PITCH
	for row in range(rack_rows):
		var z: float = RACK_START_Z - float(row) * RACK_Z
		for column in range(RACK_COLUMNS):
			var lane := column - 2
			var x := signf(float(lane)) * PERIMETER_RACK_X if absi(lane) == 2 else float(lane) * RACK_X
			var center := Vector3(x, 0, z)
			locations.append({"origin": center, "yaw": 0.0, "wall": false})
			locations.append({"origin": center, "yaw": PI, "wall": false})
	return locations

# Assign the full department in one pass, splitting only after a real wall
# or freestanding face is selected. No titles are discarded to lower a rack.
func _arrange_bays(plans: Array, compact_count: int) -> Array:
	var result: Array = []
	var locations := _shelf_locations()
	var towers := _compact_layout(compact_count, rack_rows)
	for plan in plans:
		if plan["compact"]:
			var compact: Dictionary = plan.duplicate()
			compact["origin"] = towers[plan["compact_rack"]]
			compact["yaw"] = float(plan["compact_face"]) * PI * 0.5
			result.append(compact)
			continue
		if locations.is_empty():
			return []
		var seed: Dictionary = locations[0]
		for candidate in locations:
			if bool(candidate["wall"]):
				seed = candidate
				break
		var anchor: Vector3 = seed["origin"]
		var nearest_by_origin := {}
		var items: Array = plan["items"]
		var offset := 0
		var row_offset := 0
		var shared: bool = plan.has("short_rows") and not plan.has("audio_ranges")
		while offset < items.size():
			if locations.is_empty():
				return []
			var best_index := 0
			var best_score := INF
			var prefer_wall := shared and locations.any(func(candidate): return bool(candidate["wall"]))
			for j in range(locations.size()):
				if prefer_wall and not locations[j]["wall"]:
					continue
				var pos: Vector3 = locations[j]["origin"]
				var score := pos.distance_squared_to(anchor)
				if not nearest_by_origin.is_empty():
					score = score * 0.65 + float(nearest_by_origin[pos]) * 0.35
				if score < best_score:
					best_score = score
					best_index = j
			var location: Dictionary = locations.pop_at(best_index)
			var origin: Vector3 = location["origin"]
			for remaining in locations:
				var pos: Vector3 = remaining["origin"]
				nearest_by_origin[pos] = minf(float(nearest_by_origin.get(pos, INF)), pos.distance_squared_to(origin))
			var bay: Dictionary = plan.duplicate()
			bay.erase("short_rows")
			bay.merge(location, true)
			bay["first"] = offset == 0
			bay["side"] = -1.0 if is_equal_approx(float(location["yaw"]), PI) else 1.0
			var tiers := _bay_tiers(bay)
			var take := mini(items.size() - offset, clampi(rack_fill, 1, tiers * 10))
			if shared:
				var rows: Array = []
				var end := mini(plan["short_rows"].size(), row_offset + tiers)
				take = 0
				for index in range(row_offset, end):
					var group: Dictionary = plan["short_rows"][index].duplicate()
					group["first"] = take
					take += int(group["count"])
					rows.append(group)
				bay["short_rows"] = rows
				row_offset = end
			if plan.has("audio_ranges"):
				var ranges: Array = []
				for group in plan["audio_ranges"]:
					var begin := maxi(offset, int(group["first"]))
					var end := mini(offset + take, int(group["first"]) + int(group["count"]))
					if begin < end:
						ranges.append({"title": group["title"], "first": begin - offset, "count": end - begin})
				bay["audio_ranges"] = ranges
				bay["title"] = "MUSIC" if str(plan["title"]).begins_with("MUSIC") else "BOOKS ON TAPE"
				StoreCatalog._finish_audio_bay(bay, SHARED_ROW_LIMIT, tiers)
			bay["items"] = items.slice(offset, offset + take)
			result.append(bay)
			offset += take
	return result

func show_catalog(sections: Array, reuse_cover_textures: bool = false, progress := Callable()) -> void:
	catalog_revision += 1
	clear_route()
	route_grid = null
	bays.clear()
	highlighted_case = -1
	interactive_stations.clear()
	checkout_count_labels.clear()
	lobby_highlight = null
	rental_banner = null
	for child in geometry.get_children():
		geometry.remove_child(child)
		child.queue_free()
	rack_face_batches.clear()
	rack_centers.clear()
	compact_centers.clear()
	if progress.is_valid() and not await progress.call(0.02, "Sorting titles"):
		return
	var compact_count := 0
	var shared_bay: Dictionary = {}
	var audio_count := 0
	for section in sections:
		if not section is Dictionary or not section.get("items") is Array:
			continue
		var items: Array = section["items"]
		if items.is_empty():
			continue
		if section.get("kind") in ["music", "audiobook"]:
			audio_count += items.size()
			continue
		var grouped: bool = section.get("kind") in ["genre", "collection"]
		var caption := str(section.get("title", "TITLES"))
		if grouped and items.size() <= SHARED_ROW_LIMIT:
			if shared_bay.is_empty():
				_add_bay("MORE TO EXPLORE", [], true, false)
				shared_bay = bays[-1]
				shared_bay["short_rows"] = []
			shared_bay["short_rows"].append({"title": caption, "first": shared_bay["items"].size(), "count": items.size()})
			shared_bay["items"].append_array(items)
		elif grouped and items.size() <= COMPACT_LIMIT:
			_add_compact_faces(caption, items, compact_count)
			compact_count += 1
		else:
			_add_bay(caption, items, true, false)
			bays[-1]["stock_pool"] = items
	for audio_bay in StoreCatalog.audio_bay_plan(sections, maxi(1, audio_count), SHARED_ROW_LIMIT, WALL_TIERS):
		_add_bay(audio_bay["title"], audio_bay["items"], true, false)
		bays[-1]["audio_ranges"] = audio_bay["audio_ranges"]
	if bays.is_empty():
		return
	var plans := bays.duplicate()
	# Start from a conservative lower bound and grow only when mixed
	# three/four-tier face capacity or compact aisle pods actually require it.
	var minimum_faces := 0
	for plan in plans:
		if not plan["compact"]:
			minimum_faces += ceili(float(plan["short_rows"].size()) / WALL_TIERS) if plan.has("short_rows") else ceili(float(plan["items"].size()) / clampi(rack_fill, 1, SLOTS_PER_BAY))
	rack_rows = maxi(1, 1 + ceili(float(compact_count) / (COMPACT_POD_X.size() * COMPACT_POD_SIZE)))
	rack_rows = maxi(rack_rows, ceili(float(maxi(0, minimum_faces - RACK_COLUMNS)) / (2 + RACK_COLUMNS * 2)))
	if progress.is_valid() and not await progress.call(0.08, "Arranging shelves"):
		return
	var arranged := _arrange_bays(plans, compact_count)
	while arranged.is_empty():
		rack_rows += 1
		if progress.is_valid() and not await progress.call(0.14, "Arranging shelves"):
			return
		arranged = _arrange_bays(plans, compact_count)
	bays = arranged
	compact_centers = _compact_layout(compact_count, rack_rows)
	for bay in bays:
		if not bay["compact"] and not bay["wall"] and not rack_centers.has(bay["origin"]):
			rack_centers.append(bay["origin"])
	var back_z := _room_back_z()
	if progress.is_valid() and not await progress.call(0.30, "Building the storefront"):
		return
	rack_count = rack_centers.size()
	_stock_movie_shelves()
	var depth := FRONT_Z - back_z
	var center_z := (back_z + FRONT_Z) * 0.5
	_surface_floor(Vector3(ROOM_HALF_WIDTH * 2.0, 0.2, depth), Vector3(0, -0.1, center_z))
	# A distinct vinyl entry lobby gives way to the carpeted browsing aisles.
	_surface_plane("vinyl", Vector2(ROOM_HALF_WIDTH * 2.0 - 0.2, LOBBY_TILE_DEPTH), Vector3(0, 0.003, FRONT_Z - LOBBY_TILE_DEPTH * 0.5), false, Vector2(ROOM_HALF_WIDTH / 2.0, 3.0))
	_box(Vector3(ROOM_HALF_WIDTH * 2.0 - 0.5, 0.014, 0.12), Vector3(0, 0.014, LOBBY_TILE_EDGE_Z), Color("c8a461"))
	_box(Vector3(ROOM_HALF_WIDTH * 2.0, 8.2, 0.2), Vector3(0, 4.1, back_z), _finish("wall", Color("eee4d1")))
	_box(Vector3(0.2, 8.2, depth), Vector3(-ROOM_HALF_WIDTH, 4.1, center_z), _finish("wall", Color("e1e6ee")))
	_box(Vector3(0.2, 8.2, depth), Vector3(ROOM_HALF_WIDTH, 4.1, center_z), _finish("wall", Color("e1e6ee")))
	_surface_plane("ceiling", Vector2(ROOM_HALF_WIDTH * 2.0, depth), Vector3(0, 8.12, center_z), true, Vector2(ROOM_HALF_WIDTH / 2.0, depth / 4.0))
	_add_neighborhood_wall_finish(back_z, depth, center_z)
	# A simple checkout counter near the entrance.
	_box(Vector3(6.5, 2.0, 2.2), Vector3(19.0, 1.0, 12.0), _finish("panel", Color("edf1f7")))
	_box(Vector3(6.7, 0.18, 2.4), Vector3(19.0, 2.05, 12.0), _finish("band", ERA_TEAL))
	_box(Vector3(6.5, 0.48, 0.12), Vector3(19.0, 1.3, 10.85), ERA_BURGUNDY)
	# Front lobby, entrance portal, checkout and promotional display.
	_box(Vector3(40, 0.18, 0.25), Vector3(-24, 4.5, FRONT_Z), Color("193b89"))
	_box(Vector3(40, 0.18, 0.25), Vector3(24, 4.5, FRONT_Z), Color("193b89"))
	_box(Vector3(40, 4.5, 0.2), Vector3(-24, 2.25, FRONT_Z), Color("eee4d1"))
	_box(Vector3(40, 4.5, 0.2), Vector3(24, 2.25, FRONT_Z), Color("eee4d1"))
	_box(Vector3(8, 3.7, 0.2), Vector3(0, 6.35, FRONT_Z), ERA_PLUM)
	_ticket_sign("Entrance", Vector3(0, 6.4, FRONT_Z - 0.16), PI, 5.9)
	_store_sign("MOVIE COLLECTION", Vector3(0, 7.65, back_z + 0.35), 0.0, 56)
	# Plum runner and vintage checkout fixtures.
	_box(Vector3(7.0, 0.015, 12.0), Vector3(0, 0.012, 10), _finish("band", ERA_PLUM))
	_box(Vector3(0.10, 0.018, 12.0), Vector3(-3.5, 0.016, 10), ERA_MINT)
	_box(Vector3(0.10, 0.018, 12.0), Vector3(3.5, 0.016, 10), ERA_ROSE)
	_box(Vector3(6.5, 0.12, 0.14), Vector3(19, 1.62, 10.83), Color("efbd56"))
	_box(Vector3(0.8, 0.15, 0.65), Vector3(18, 2.2, 12), Color("30343b"))
	_box(Vector3(0.72, 0.62, 0.48), Vector3(18, 2.55, 12), Color("30343b"))
	_box(Vector3(0.57, 0.44, 0.025), Vector3(18, 2.55, 12.25), Color("244a80"), true)
	_ticket_sign("Checkout", Vector3(19, 0.95, 10.72), PI, 2.15)
	_build_store_finish(back_z, depth, center_z)
	if progress.is_valid() and not await progress.call(0.40, "Building the lobby"):
		return
	_add_lobby_details()
	_build_interactive_stations()
	_build_treats_stand()
	_add_store_lighting()
	_add_shelf_details()
	_add_retail_finishes()
	_add_architectural_surfaces(back_z, depth)
	_add_entrance_finish()
	_build_featured_posters(back_z)
	_build_lobby_displays()
	_add_contact_shadows()
	_add_period_decor(back_z)
	_add_wayfinding()
	_rack_meshes()
	if progress.is_valid() and not await progress.call(0.50, "Adding signs and fixtures"):
		return
	_add_neighborhood_endcaps()
	_seed_movie_posters()
	_build_compact_racks()
	_add_neighborhood_department_signs()
	_add_shared_row_signs()
	camera.position = Vector3(0, 3.4, 15.0)
	camera.rotation = Vector3.ZERO
	browsing = false
	back_selected = false
	if progress.is_valid() and not await progress.call(0.63, "Preparing media cases"):
		return
	var cover_count := 0
	for bay in bays:
		cover_count += bay["items"].size()
	if progress.is_valid():
		await _ensure_cover_slots(cover_count, progress)
		if progress.is_valid() and not await progress.call(0.81, "Placing media cases"):
			return
	else:
		_ensure_cover_slots(cover_count)
	if not reuse_cover_textures:
		shared_cover_textures.clear()
	for n in range(pool_keys.size()):
		pool_keys[n] = -1
		cases[n].hide()
		covers[n].hide()
		(covers[n].material_override as StandardMaterial3D).albedo_texture = null
	if progress.is_valid():
		await _place_covers(progress)
		if progress.is_valid() and not await progress.call(1.0, "Store layout ready"):
			return
	else:
		_place_covers()
	active = true
	visible = true
	overlay.visible = true
	camera.current = true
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
	request_missing_covers()
	_update_info()

func hide_room() -> void:
	active = false
	_sync_navigation()
	visible = false
	if overlay:
		overlay.visible = false

func _bay_spot(bay: int) -> Vector3:
	var origin: Vector3 = bays[bay]["origin"]
	var distance := 3.0
	if bays[bay]["compact"]:
		distance = COMPACT_NARROW_VIEW_DISTANCE if int(bays[bay]["compact_face"]) % 2 == 0 else COMPACT_VIEW_DISTANCE
	return origin + Basis(Vector3.UP, float(bays[bay]["yaw"])) * Vector3(0, 0, distance)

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

func _short_row_for_slot(bay: int, slot: int) -> int:
	var rows: Array = bays[bay]["short_rows"]
	for row in range(rows.size()):
		if slot < int(rows[row]["first"]) + int(rows[row]["count"]):
			return row
	return rows.size() - 1

func _short_case_x(index: int, count: int) -> float:
	# Reserve the same 2.38-unit center gap even for an eight-title row.
	var left := (count + 1) / 2
	return -(1.65 + float(left - index - 1)) if index < left else 1.65 + float(index - left)

func _department_for_slot(bay: int, slot: int) -> String:
	if bays[bay].has("short_rows"):
		return str(bays[bay]["short_rows"][_short_row_for_slot(bay, slot)]["title"])
	for group in bays[bay].get("audio_ranges", []):
		if slot >= int(group["first"]) and slot < int(group["first"]) + int(group["count"]):
			return str(group["title"])
	return str(bays[bay]["title"])

func _case_position(bay: int, slot: int) -> Vector3:
	var origin: Vector3 = bays[bay]["origin"]
	if bays[bay]["compact"]:
		var columns := _bay_columns(bay)
		var offset := Vector3(_compact_slot_x(slot % columns, columns), _compact_row_y(slot / columns), COMPACT_DEPTH)
		return origin + Basis(Vector3.UP, float(bays[bay]["yaw"])) * offset
	var row := slot / 10
	var x := (float(slot % 10) - 4.5) * 1.05
	if bays[bay].has("short_rows"):
		row = _short_row_for_slot(bay, slot)
		var group: Dictionary = bays[bay]["short_rows"][row]
		x = _short_case_x(slot - int(group["first"]), int(group["count"]))
	var y := _tier_case_y(bays[bay], row)
	var z := _tier_case_depth(bays[bay], row)
	return origin + Basis(Vector3.UP, float(bays[bay]["yaw"])) * Vector3(x, y, z)

func _case_stock_color(item: Dictionary) -> Color:
	# Stable, generic plastic colors (not claims about media formats).
	var palette := [Color("25272a"), Color("25272a"), Color("263d78"), Color("39444c"), Color("532e38")]
	var identity := str(item.get("ratingKey", item.get("title", "")))
	return palette[posmod(identity.hash(), palette.size())]

func _place_covers(progress := Callable()) -> void:
	cover_indices.clear()
	var n := 0
	for bay in range(bays.size()):
		var yaw: float = bays[bay]["yaw"]
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.0 if bays[bay]["compact"] else WireRackMesh.CASE_LEAN)
		for slot in range(bays[bay]["items"].size()):
			if progress.is_valid() and not await progress.call(lerpf(0.81, 0.99, float(n) / cases.size()), "Placing media cases"):
				return
			var pos := _case_position(bay, slot)
			var key := bay * SLOTS_PER_BAY + slot
			pool_keys[n] = key
			cover_indices[key] = n
			cases[n].show()
			cases[n].position = pos
			cases[n].basis = basis
			cases[n].scale = Vector3.ONE
			covers[n].show()
			covers[n].position = pos + basis * Vector3(0, 0, 0.085)
			covers[n].basis = basis
			var material: StandardMaterial3D = covers[n].material_override
			var item: Dictionary = bays[bay]["items"][slot]
			var audio_case := str(item.get("type", "")) == "album"
			RetroTheme.paint(cases[n].material_override, "albedo_color", _case_stock_color(item))
			cases[n].mesh = audio_body_mesh if audio_case else case_body_mesh
			covers[n].mesh = audio_cover_mesh if audio_case else case_cover_mesh
			var path := str(item.get("thumb", ""))
			material.albedo_texture = shared_cover_textures.get(path) if not path.is_empty() else null
			material.albedo_color = Color.WHITE if material.albedo_texture else Color("b9c5dc")
			if material.albedo_texture == null:
				cover_requested.emit(key, item)
			else:
				for featured_surface in featured_materials.get(key, []):
					if featured_surface.albedo_texture == null:
						featured_surface.albedo_texture = material.albedo_texture
						featured_surface.albedo_color = Color.WHITE
			n += 1
	for i in range(n, cases.size()):
		cases[i].hide()
		covers[i].hide()
		pool_keys[i] = -1
		(covers[i].material_override as StandardMaterial3D).albedo_texture = null

# Pending requests can be cancelled when a title opens or the network changes.
func request_missing_covers() -> void:
	for key: int in cover_indices:
		var material: StandardMaterial3D = covers[cover_indices[key]].material_override
		if material.albedo_texture == null:
			cover_requested.emit(key, bays[key / SLOTS_PER_BAY]["items"][key % SLOTS_PER_BAY])

func set_cover(key: int, image: Image) -> void:
	if not active or image == null:
		return
	var n := int(cover_indices.get(key, -1))
	if n < 0:
		return
	var path := str(bays[key / SLOTS_PER_BAY]["items"][key % SLOTS_PER_BAY].get("thumb", ""))
	var featured_texture: Texture2D
	for surface in featured_materials.get(key, []):
		if surface.albedo_texture != null:
			continue
		if featured_texture == null:
			featured_texture = _feature_texture(image)
		surface.albedo_texture = featured_texture
		surface.albedo_color = Color.WHITE
	var material: StandardMaterial3D = covers[n].material_override
	if shared_cover_textures.has(path):
		material.albedo_texture = shared_cover_textures[path]
		material.albedo_color = Color.WHITE
		return
	if quest_graphics:
		image = image.duplicate() as Image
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
		var compact: bool = bays[bay]["compact"]
		var distance := ((COMPACT_DEPTH + 0.085 if compact else 1.0) - local_camera.z) / local_direction.z
		if distance <= 0.0 or distance > 7.0 or distance >= best_distance:
			continue
		var hit: Vector3 = camera.position + direction * distance
		var local_hit: Vector3 = basis.inverse() * (hit - origin)
		if compact:
			if absf(local_hit.x) > COMPACT_HALF_FOOTPRINT.x or local_hit.y < _compact_row_y(COMPACT_TIERS - 1) - 0.57 or local_hit.y > _compact_row_y(0) + 0.57:
				continue
		elif absf(local_hit.x) > 5.5 or local_hit.y < 0.25 or local_hit.y > WireRackMesh.top_height(_bay_tiers(bays[bay])):
			continue
		var best_score := INF
		var candidate_slot := -1
		var items: Array = bays[bay]["items"]
		for slot in range(items.size()):
			var pos := _case_position(bay, slot)
			if compact:
				var delta := basis.inverse() * (hit - pos)
				if absf(delta.x) > 0.46 or absf(delta.y) > 0.55:
					continue
			var score := hit.distance_squared_to(pos)
			if score < best_score:
				best_score = score
				candidate_slot = slot
		if candidate_slot >= 0:
			closest_slot = candidate_slot
			closest_bay = bay
			best_distance = distance
	return Vector2i(closest_bay, closest_slot)

func _horizontal(direction: int) -> void:
	if browsing:
		if back_selected:
			return
		var columns := _bay_columns(selected_bay)
		var target := selected_slot + direction
		var count: int = bays[selected_bay]["items"].size()
		var start := (selected_slot / columns) * columns
		var end := mini(start + columns, count)
		if bays[selected_bay].has("short_rows"):
			var row: Dictionary = bays[selected_bay]["short_rows"][_short_row_for_slot(selected_bay, selected_slot)]
			start = int(row["first"])
			end = start + int(row["count"])
		if target >= start and target < end:
			selected_slot = target
			if bays[selected_bay]["compact"] or bays[selected_bay].has("short_rows"):
				camera.look_at(_case_position(selected_bay, selected_slot))
		else:
			var next_bay := selected_bay + direction
			if next_bay >= 0 and next_bay < bays.size():
				selected_bay = next_bay
				var first_row_count := mini(_bay_columns(next_bay), bays[next_bay]["items"].size())
				if bays[next_bay].has("short_rows"):
					first_row_count = int(bays[next_bay]["short_rows"][0]["count"])
				selected_slot = 0 if direction > 0 else first_row_count - 1
				var spot := _bay_spot(next_bay)
				camera.position = Vector3(spot.x, 3.4, spot.z)
				walking_rotation = Vector3(0, float(bays[next_bay]["yaw"]), 0)
				camera.look_at(_case_position(selected_bay, selected_slot))
	else:
		_move_camera(Vector2.ZERO, Vector2(direction * TURN_STEP, 0), 0.0)
		return
	_update_info()

func _vertical(direction: int) -> void:
	if browsing:
		if back_selected:
			if direction < 0:
				back_selected = false
		else:
			var columns := _bay_columns(selected_bay)
			var target := selected_slot + direction * columns
			var count: int = bays[selected_bay]["items"].size()
			if bays[selected_bay].has("short_rows"):
				var rows: Array = bays[selected_bay]["short_rows"]
				var new_row := _short_row_for_slot(selected_bay, selected_slot) + direction
				target = -1
				if new_row >= 0 and new_row < rows.size():
					var closest := INF
					var old_position := _case_position(selected_bay, selected_slot)
					for slot in range(int(rows[new_row]["first"]), int(rows[new_row]["first"]) + int(rows[new_row]["count"])):
						var score := old_position.distance_squared_to(_case_position(selected_bay, slot))
						if score < closest:
							closest = score
							target = slot
			# A compact face can end with an unoccupied slot.
			if bays[selected_bay]["compact"] and direction > 0 and target >= count and (target / columns) * columns < count:
				target = count - 1
			if target >= 0 and target < count:
				selected_slot = target
				if bays[selected_bay]["compact"] or bays[selected_bay].has("short_rows"):
					camera.look_at(_case_position(selected_bay, selected_slot))
			elif direction > 0:
				back_selected = true
	else:
		_move_camera(Vector2(0, direction), Vector2.ZERO, WALK_STEP / WALK_SPEED)
		return
	_update_info()

func _browse_direction(direction: Vector2i) -> void:
	if direction.x != 0:
		_horizontal(direction.x)
	elif direction.y != 0:
		_vertical(direction.y)

func restore_layout_view(previous_position: Vector3, previous_rotation: Vector3) -> void:
	var back := _walk_back_z()
	if previous_position.z >= back and previous_position.z <= FRONT_Z - 1.5 and not _blocked(previous_position):
		camera.position = previous_position
		camera.rotation = previous_rotation
		camera.force_update_transform()
	_update_info()

func _blocked(destination: Vector3) -> bool:
	if not interactive_stations.is_empty() and absf(destination.x - SETTINGS_DESK.x) < SETTINGS_DESK_HALF.x and absf(destination.z - SETTINGS_DESK.z) < SETTINGS_DESK_HALF.y:
		return true
	if absf(destination.x - TREATS_POSITION.x) < TREATS_HALF_FOOTPRINT.x and absf(destination.z - TREATS_POSITION.z) < TREATS_HALF_FOOTPRINT.y:
		return true
	if not interactive_stations.is_empty() and absf(destination.z - KIOSK_Z) < 0.9:
		for x in [SEARCH_KIOSK_X, CONTINUE_KIOSK_X]:
			if absf(destination.x - float(x)) < 1.35:
				return true
	if absf(destination.x - 19.0) < 3.7 and absf(destination.z - 12.0) < 1.6:
		return true
	if not lobby_displays.is_empty() and absf(destination.z - DISPLAY_Z) < DISPLAY_DEPTH * 0.5 + 0.40:
		for x in [STAFF_DISPLAY_X, NEW_DISPLAY_X]:
			if absf(destination.x - float(x)) < DISPLAY_WIDTH * 0.5 + 0.40:
				return true
	for center in compact_centers:
		if absf(destination.x - center.x) < COMPACT_HALF_FOOTPRINT.x and absf(destination.z - center.z) < COMPACT_HALF_FOOTPRINT.y:
			return true
	for rack in range(rack_count):
		var center := _rack_center(rack)
		if absf(destination.x - center.x) < 5.8 and absf(destination.z - center.z) < RACK_COLLISION_HALF_DEPTH:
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
	destination.z = clampf(destination.z + displacement.z, _walk_back_z(), FRONT_Z - 1.5)
	if not _blocked(destination):
		camera.position.z = destination.z
	_update_guide()
	_update_info()

func jump_rack(direction: int) -> void:
	if not active or not interaction_enabled or bays.is_empty():
		return
	clear_route()
	var target := clampi(_nearest_bay() + direction, 0, bays.size() - 1)
	var spot := _bay_spot(target)
	camera.position = Vector3(spot.x, 3.4, spot.z)
	camera.rotation = Vector3(0, float(bays[target]["yaw"]), 0)
	browsing = false
	back_selected = false
	_update_info()

func _update_info() -> void:
	_sync_navigation()
	# Continuous walking must not repaint every case in a large library every frame.
	var desired := int(cover_indices.get(selected_bay * SLOTS_PER_BAY + selected_slot, -1)) if browsing and not back_selected else -1
	if highlighted_case != desired:
		if highlighted_case >= 0 and highlighted_case < cases.size():
			var old_key := pool_keys[highlighted_case]
			if old_key >= 0 and old_key / SLOTS_PER_BAY < bays.size() and old_key % SLOTS_PER_BAY < bays[old_key / SLOTS_PER_BAY]["items"].size():
				RetroTheme.paint(cases[highlighted_case].material_override, "albedo_color", _case_stock_color(bays[old_key / SLOTS_PER_BAY]["items"][old_key % SLOTS_PER_BAY]))
			cases[highlighted_case].scale = Vector3.ONE
		highlighted_case = desired
		if highlighted_case >= 0:
			RetroTheme.paint(cases[highlighted_case].material_override, "albedo_color", RetroTheme.GOLD)
			cases[highlighted_case].scale = Vector3(1.08, 1.08, 1)
	if is_instance_valid(lobby_highlight):
		lobby_highlight.hide()
	if bays.is_empty():
		return
	var bay := selected_bay if browsing else _nearest_bay()
	if browsing:
		var item: Dictionary = bays[bay]["items"][selected_slot]
		info.text = "Return to walking" if back_selected else _department_for_slot(bay, selected_slot) + "  •  " + str(item.get("title", "Untitled")) + _watch_badge(item)
		info_hint.text = "Select to confirm" if back_selected else ("Tap a cover: details  •  Back: walk" if navigation.touch_mode else "Select: details  •  Back: walk  •  Arrows: cases")
	else:
		if not route_target.is_empty():
			var goal: Vector3 = route_target["position"]
			var remaining := Vector2(camera.position.x - goal.x, camera.position.z - goal.z).length()
			info.text = ("Arrived: " if remaining < 1.6 else "Finding: ") + str(route_target["title"])
			info_hint.text = ("Face the rack and select the highlighted cover" if route_target.has("slot") else "You are in the department") if remaining < 1.6 else "Follow floating arrows  •  Back: clear route"
			return
		var station := _station_hit(camera.global_position, -camera.global_transform.basis.z)
		if not station.is_empty():
			info.text = str(station["title"])
			info_hint.text = "Tap station: open" if navigation.touch_mode else "Select/A: open station"
			return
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
	return ray_target(camera.project_ray_origin(point), camera.project_ray_normal(point))

func ray_target(world_origin: Vector3, direction: Vector3) -> Dictionary:
	var nearest := 7.0
	var target: Dictionary = {}
	for bay in range(bays.size()):
		var inverse := Basis(Vector3.UP, float(bays[bay]["yaw"])).inverse()
		var origin: Vector3 = inverse * (world_origin - Vector3(bays[bay]["origin"]))
		var ray := inverse * direction
		if ray.z >= -0.1:
			continue
		var items: Array = bays[bay]["items"]
		if bays[bay]["compact"]:
			var distance := (COMPACT_DEPTH + 0.085 - origin.z) / ray.z
			if distance > 0.0 and distance < nearest:
				var hit := origin + ray * distance
				for slot in range(items.size()):
					var center := inverse * (_case_position(bay, slot) - Vector3(bays[bay]["origin"]))
					if absf(hit.x - center.x) <= 0.46 and absf(hit.y - center.y) <= 0.55:
						nearest = distance
						target = {"item": items[slot], "bay": bay, "slot": slot, "distance": distance}
						break
			continue
		var tilt := Basis(Vector3.RIGHT, WireRackMesh.CASE_LEAN)
		var normal := tilt.z
		var denominator := ray.dot(normal)
		if denominator >= -0.1:
			continue
		for row in range(_bay_tiers(bays[bay])):
			var center_y := _tier_case_y(bays[bay], row)
			var plane_center := Vector3(0.0, center_y, _tier_case_depth(bays[bay], row)) + normal * 0.085
			var distance := (plane_center - origin).dot(normal) / denominator
			if distance <= 0.0 or distance >= nearest:
				continue
			var hit := origin + ray * distance
			var hit_height := (hit - plane_center).dot(tilt.y)
			if absf(hit.x) > 5.5 or absf(hit_height) > 0.6:
				continue
			# A closer shelf surface occludes a more distant case, even
			# when the tap is between covers or on an unoccupied slot.
			nearest = distance
			target = {}
			if bays[bay].has("short_rows"):
				var rows: Array = bays[bay]["short_rows"]
				if row < rows.size() and absf(hit_height) <= 0.55:
					var group: Dictionary = rows[row]
					for i in range(int(group["count"])):
						if absf(hit.x - _short_case_x(i, int(group["count"]))) <= 0.46:
							var slot := int(group["first"]) + i
							target = {"item": items[slot], "bay": bay, "slot": slot, "distance": distance}
							break
				continue
			var col := roundi(hit.x / 1.05 + 4.5)
			var slot := row * 10 + col
			if col >= 0 and col < 10 and slot < items.size() and absf(hit.x - (float(col) - 4.5) * 1.05) <= 0.46 and absf(hit_height) <= 0.55:
				target = {"item": items[slot], "bay": bay, "slot": slot, "distance": distance}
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
						target = {"item": display["item"], "distance": distance}
						nearest = distance
						break
	if not browsing:
		var station := _station_hit(world_origin, direction)
		if not station.is_empty() and float(station["distance"]) < nearest:
			return station
	return target

func _tap_case(point: Vector2) -> void:
	select_ray(camera.project_ray_origin(point), camera.project_ray_normal(point))

func select_ray(origin: Vector3, direction: Vector3) -> void:
	if not active or not interaction_enabled:
		return
	var target := ray_target(origin, direction)
	if target.is_empty():
		return
	if target.has("station"):
		station_requested.emit(str(target["station"]))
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
		var station := _station_hit(camera.global_position, -camera.global_transform.basis.z)
		if not station.is_empty():
			station_requested.emit(str(station["station"]))
			return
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
	elif not route_target.is_empty():
		clear_route()
		_update_info()
	else:
		exit_requested.emit()

func _ensure_cover_slots(count: int, progress := Callable()) -> void:
	if case_body_mesh == null:
		case_body_mesh = BoxMesh.new()
		case_body_mesh.size = Vector3(0.78, 1.10, 0.16)
		case_cover_mesh = QuadMesh.new()
		case_cover_mesh.size = Vector2(0.73, 1.05)
		audio_body_mesh = BoxMesh.new()
		audio_body_mesh.size = Vector3(0.91, 0.91, 0.14)
		audio_cover_mesh = QuadMesh.new()
		audio_cover_mesh.size = Vector2(0.83, 0.83)
	while cases.size() < count:
		if progress.is_valid() and not await progress.call(lerpf(0.63, 0.81, float(cases.size()) / count), "Preparing media cases"):
			return
		var body := MeshInstance3D.new()
		body.mesh = case_body_mesh
		var mat := StandardMaterial3D.new()
		RetroTheme.paint(mat, "albedo_color", Color("263d78"))
		StorePolish.gloss_plastic(mat)
		body.material_override = mat
		add_child(body)
		cases.append(body)
		var front := MeshInstance3D.new()
		front.mesh = case_cover_mesh
		var front_mat := StandardMaterial3D.new()
		front_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		front_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if quest_graphics else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		front_mat.albedo_color = Color("b9c5dc")
		StorePolish.laminate_cover(front_mat)
		front.material_override = front_mat
		add_child(front)
		covers.append(front)
		pool_keys.append(-1)

func _store_sign(caption: String, location: Vector3, yaw: float, font: int, outline: int = 8) -> Label3D:
	var sign_label := Label3D.new()
	sign_label.text = caption
	sign_label.font_size = font
	sign_label.pixel_size = 0.012
	sign_label.modulate = ERA_CREAM
	sign_label.outline_size = outline
	# Never draw mirrored letters through the reverse side of a sign.
	sign_label.double_sided = false
	sign_label.no_depth_test = false
	sign_label.position = location
	sign_label.rotation.y = yaw
	geometry.add_child(sign_label)
	return sign_label

func _era_sign_color(caption: String) -> Color:
	if caption == "STAFF PICKS":
		return ERA_BURGUNDY
	if caption in ["CHECKOUT", "NEW RELEASES"]:
		return ERA_TEAL
	return ERA_PLUM

func _double_sided_sign(caption: String, location: Vector3, width: float, height: float, font: int, subtitle: String = "", fit_to_width: bool = false) -> void:
	var sign_id := caption.to_lower().replace(" / ", "_").replace(" ", "_").replace("/", "_")
	var backing := _box(Vector3(width, height, 0.22), location, _era_sign_color(caption))
	backing.name = "SignBacking_" + sign_id
	for y in [-1.0, 1.0]:
		var trim := _box(Vector3(width + KIOSK_SIGN_TRIM, 0.06, 0.27), location + Vector3(0, float(y) * (height * 0.5), 0), ERA_ROSE if y < 0 else ERA_MINT)
		trim.name = ("SignTrimTop_" if y > 0 else "SignTrimBottom_") + sign_id
	for side in [1.0, -1.0]:
		var yaw := 0.0 if side > 0.0 else PI
		var face := location + Vector3(0, 0.13 if not subtitle.is_empty() else 0.0, float(side) * 0.15)
		var label := _store_sign(caption, face, yaw, font, 4)
		if caption == "STAFF PICKS":
			if staff_lettering == null:
				staff_lettering = FontVariation.new()
				staff_lettering.base_font = ThemeDB.fallback_font
				staff_lettering.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.22, 1.0), Vector2.ZERO)
			label.font = staff_lettering
			label.modulate = ERA_GOLD
		if fit_to_width:
			var measured := (ThemeDB.fallback_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font).x + 2.0 * label.outline_size) * label.pixel_size
			label.scale = Vector3.ONE * minf(1.0, (width - 0.16) / maxf(measured, 0.001))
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
	RetroTheme.paint(material, "albedo_color", color)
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
	# A single suspended grid, plus recessed metal housings and textured
	# diffusers. The ceiling grid is not drawn twice.
	var crossbars: Array[Vector3] = []
	var longbars: Array[Vector3] = []
	var housings: Array[Vector3] = []
	var lenses: Array[Transform3D] = []
	var pools: Array[Transform3D] = []
	for i in range(int(depth / 2.0) + 1):
		crossbars.append(Vector3(0, 8.095, back_z + float(i) * 2.0))
	for i in range(45):
		longbars.append(Vector3(-ROOM_HALF_WIDTH + float(i) * 2.0, 8.095, center_z))
	var light_rows: Array[float] = [14.0]
	for row in range(rack_rows + 1):
		light_rows.append(RACK_START_Z + RACK_Z * 0.5 - float(row) * RACK_Z)
	for z in light_rows:
		if z - 1.25 < back_z:
			continue
		for x in [-32.0, -16.0, 0.0, 16.0, 32.0]:
			housings.append(Vector3(x, 8.035, z))
			lenses.append(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 7.966, z)))
			# Keep the pool inside the rear wall even in very small stores.
			var pool_depth := minf(6.6, 2.0 * minf(z - back_z, FRONT_Z - z))
			pools.append(StorePolish.floor_stamp(Vector3(x, 0, z), Vector2(12.0, pool_depth), 0.0, 0.006))
	_repeat_fixture(Vector3(ROOM_HALF_WIDTH * 2.0 - 0.2, 0.045, 0.055), crossbars, Color("aeb5bf"))
	_repeat_fixture(Vector3(0.055, 0.045, depth), longbars, Color("aeb5bf"))
	_repeat_fixture(Vector3(5.02, 0.13, 2.38), housings, Color("81858a"))
	var diffuser := QuadMesh.new()
	var lens_mat := StorePolish.diffuser_material(_finish("fixture", Color("fff5dc")))
	diffuser.size = Vector2(4.82, 2.18)
	_neighborhood_batch("RecessedFluorescentDiffusers", diffuser, lens_mat, lenses)
	var pool := QuadMesh.new()
	pool.size = Vector2.ONE
	_neighborhood_batch("BakedFluorescentPools", pool, StorePolish.pool_material(_finish("fixture", Color("fff5dc"))), pools)
	geometry.get_node("BakedFluorescentPools").visible = fixture_detail != "performance"
	# A single opaque sign board with independent outward-facing text.
	_double_sided_sign("CHECKOUT", Vector3(19, 4.45, 12), 6.50, 0.92, 48)
	var queue_backing := _box(Vector3(6.50, 0.49, 0.22), Vector3(19, 3.75, 12), ERA_TEAL)
	queue_backing.name = "CheckoutQueueBacking"
	for x in [16.05, 21.95]:
		_box(Vector3(0.14, 1.84, 0.18), Vector3(float(x), 3.08, 12), Color("244a80"))

# Quad UVs map one continuous tiling across the floor or ceiling.
func _surface_floor(size: Vector3, location: Vector3) -> void:
	_surface_plane(_finish("carpet", "carpet"), Vector2(size.x, size.z), location + Vector3(0, size.y * 0.5, 0), false, Vector2(size.x / 4.0, size.z / 4.0))

func _surface_plane(kind: String, size: Vector2, location: Vector3, ceiling: bool, repeats: Vector2) -> void:
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = StoreSurfaces.material(kind, repeats)
	if quest_graphics:
		mesh.material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
	# Two different advertisements, distinct from the movie poster rotation.
	for side in [-1.0, 1.0]:
		_lobby_graphic(Vector3(side * (ROOM_HALF_WIDTH - 0.32), 3.8, 10.0), -side * PI / 2.0,
			Vector2(4.45, 2.70), 2 if side < 0.0 else 3)

func _lobby_graphic(center: Vector3, yaw: float, size: Vector2, style: int) -> void:
	var outward := Basis(Vector3.UP, yaw).z
	var trim := Color("39e5dc") if style % 2 == 0 else Color("ff5b9e")
	var backing := _box(Vector3(size.x + 0.22, size.y + 0.22, 0.18), center, trim, true)
	backing.rotation.y = yaw
	var panel := _neighborhood_quad(LOBBY_GRAPHICS[style], size, center + outward * 0.105, yaw)
	panel.name = "RetroLobbyGraphic_%d" % style

func _ticket_sign(id: String, location: Vector3, yaw: float, width: float) -> MeshInstance3D:
	var ratio := float(RetroTheme.TICKET_LOGO.get_height()) / RetroTheme.TICKET_LOGO.get_width()
	var sign := _neighborhood_quad(RetroTheme.TICKET_LOGO, Vector2(width, width * ratio), location, yaw)
	sign.name = "TicketLogo_" + id
	return sign

func _add_neighborhood_wall_finish(back_z: float, depth: float, center_z: float) -> void:
	# Three shared warm textures evoke cove lighting; there is no extra light.
	var wall_color: Color = _finish("upper", Color("a77645"))
	_box(Vector3(ROOM_HALF_WIDTH * 2.0 - 0.24, 2.66, 0.12), Vector3(0, 6.78, back_z + 0.16), wall_color)
	if storefront == "neighborhood":
		_neighborhood_quad(NEIGHBORHOOD_GLOW, Vector2(ROOM_HALF_WIDTH * 2.0 - 0.32, 2.72), Vector3(0, 6.80, back_z + 0.23), 0.0)
	_box(Vector3(ROOM_HALF_WIDTH * 2.0 - 0.24, 0.08, 0.15), Vector3(0, 5.47, back_z + 0.23), _finish("accent", RetroTheme.GOLD))
	for side in [-1.0, 1.0]:
		var x := float(side) * (ROOM_HALF_WIDTH - 0.15)
		_box(Vector3(0.12, 2.66, depth - 0.2), Vector3(x, 6.78, center_z), wall_color)
		if storefront == "neighborhood":
			_neighborhood_quad(NEIGHBORHOOD_GLOW, Vector2(depth - 0.24, 2.72), Vector3(x - float(side) * 0.07, 6.80, center_z), -float(side) * PI * 0.5)
		_box(Vector3(0.15, 0.08, depth - 0.2), Vector3(x - float(side) * 0.07, 5.47, center_z), _finish("accent", RetroTheme.GOLD))

# Camera-local environment avoids changing the main menu lighting.
func _add_store_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	RetroTheme.paint(environment, "background_color", Color("142541"))
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("fff1dc")
	environment.ambient_light_energy = 0.78 * lighting_multiplier
	camera.environment = environment
	# Broad fill without expensive real-time shadows or per-rack lights.
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("f5eddf")
	fill.light_energy = 0.70
	fill.rotation_degrees = Vector3(-75, -20, 0)
	fill.shadow_enabled = false
	geometry.add_child(fill)

func _add_shelf_details() -> void:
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

# Compact, open-wire displays inspired by countertop video-store towers.
# All wire struts share a single batch, with no textures or real-time lights.
func _compact_wire_frame() -> Array[Transform3D]:
	var bars: Array[Transform3D] = []
	var header_y := _compact_row_y(0) + 0.88
	var thickness := 0.042
	_wire_bar(bars, Vector3(0, 0.10, 0), Vector3(0, header_y, 0), 0.12)
	for x in [-1.13, 1.13]:
		for z in [-1.13, 1.13]:
			var foot := Vector3(x, 0.05, z)
			_wire_bar(bars, Vector3(0, 0.16, 0), foot, 0.064)
			_wire_bar(bars, foot, Vector3(x, header_y - 0.23, z), 0.06)
	for face in range(COMPACT_FACE_COLUMNS.size()):
		var columns: int = COMPACT_FACE_COLUMNS[face]
		var basis := Basis(Vector3.UP, float(face) * PI * 0.5)
		for row in range(COMPACT_TIERS):
			var bottom := _compact_row_y(row) - 0.54
			# Both rails span the frame; the pocket divisions only change by face.
			_wire_bar(bars, basis * Vector3(-1.13, bottom, 0.92), basis * Vector3(1.13, bottom, 0.92), thickness)
			_wire_bar(bars, basis * Vector3(-1.13, bottom + 0.59, 0.96), basis * Vector3(1.13, bottom + 0.59, 0.96), thickness)
			for column in range(columns):
				var x := _compact_slot_x(column, columns)
				for side in [-1.0, 1.0]:
					var edge := x + float(side) * 0.48
					var front := basis * Vector3(edge, bottom + 0.15, 1.27)
					_wire_bar(bars, basis * Vector3(edge, bottom, 0.92), front, thickness)
				_wire_bar(bars, basis * Vector3(x - 0.48, bottom + 0.15, 1.27), basis * Vector3(x + 0.48, bottom + 0.15, 1.27), thickness)
				for cross in [-0.24, 0.0, 0.24]:
					var xx := x + float(cross)
					_wire_bar(bars, basis * Vector3(xx, bottom, 0.92), basis * Vector3(xx, bottom, 1.27), 0.038)
					_wire_bar(bars, basis * Vector3(xx, bottom, 0.92), basis * Vector3(xx, bottom + 0.59, 0.96), 0.038)
					_wire_bar(bars, basis * Vector3(xx, bottom, 1.27), basis * Vector3(xx, bottom + 0.15, 1.27), 0.038)

	return bars

func _build_compact_racks() -> void:
	if compact_centers.is_empty():
		return
	var bars := _compact_wire_frame()
	for bay in range(bays.size()):
		if not bays[bay]["compact"] or bays[bay]["compact_face"] != 0:
			continue
		var p: Vector3 = bays[bay]["origin"]
		var header_y := _compact_row_y(0) + 0.88
		var caption := str(bays[bay]["title"])
		_box(Vector3(2.43, 0.46, 2.43), p + Vector3(0, header_y, 0), RetroTheme.NAVY)
		_box(Vector3(2.49, 0.06, 2.49), p + Vector3(0, header_y + 0.23, 0), RetroTheme.GOLD)
		_box(Vector3(2.49, 0.06, 2.49), p + Vector3(0, header_y - 0.23, 0), RetroTheme.GOLD)
		var font_size := clampi(floori(285.0 / maxf(1.0, float(caption.length()))), 8, 27)
		for face in range(COMPACT_FACE_COLUMNS.size()):
			var yaw := float(face) * PI * 0.5
			var basis := Basis(Vector3.UP, yaw)
			var label := _store_sign(caption, p + basis * Vector3(0, header_y, 1.23), yaw, font_size, 4)
			RetroTheme.paint(label, "modulate", RetroTheme.GOLD)
			label.name = "WireSign_%d_%d" % [int(bays[bay]["compact_rack"]), face]
	var mesh := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("292d34")
	mat.roughness = 0.55
	mesh.material = mat
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = bars.size() * compact_centers.size()
	for rack in range(compact_centers.size()):
		for i in range(bars.size()):
			multi.set_instance_transform(rack * bars.size() + i, bars[i].translated(compact_centers[rack]))
	var instance := MultiMeshInstance3D.new()
	instance.name = "CompactWireRacks"
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(instance)

func _wire_bar(bars: Array[Transform3D], from: Vector3, to: Vector3, width: float) -> void:
	var axis := to - from
	var forward := axis.normalized()
	var up := Vector3.RIGHT if absf(forward.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var basis := Basis.looking_at(forward, up).scaled_local(Vector3(width, width, axis.length()))
	bars.append(Transform3D(basis, (from + to) * 0.5))

func _neighborhood_quad(texture: Texture2D, size: Vector2, location: Vector3, yaw: float) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	var wash := MeshInstance3D.new()
	wash.name = "NeighborhoodWarmWallWash_%d" % roundi(rad_to_deg(yaw))
	wash.mesh = mesh
	wash.position = location
	wash.rotation.y = yaw
	wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(wash)
	return wash

func _neighborhood_batch(id: String, mesh: Mesh, material: Material, placements: Array[Transform3D]) -> void:
	if placements.is_empty():
		return
	if quest_graphics and material is StandardMaterial3D and material.albedo_texture != null:
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mesh.surface_set_material(0, material)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = placements.size()
	for i in range(placements.size()):
		batch.set_instance_transform(i, placements[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = id
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(instance)

func _neighborhood_plate(id: String, placements: Array[Transform3D], color: Color, flat: bool = false, mesh_size := Vector3.ONE) -> void:
	var material := StandardMaterial3D.new()
	RetroTheme.paint(material, "albedo_color", color)
	if flat:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := BoxMesh.new()
	mesh.size = mesh_size
	if quest_graphics and id == "NeighborhoodEndcaps":
		_neighborhood_batch(id, _chamfer_box(mesh_size, 0.025), material, placements)
	else:
		_neighborhood_batch(id, mesh, material, placements)

func _add_neighborhood_endcaps() -> void:
	var reduction := (WALL_TIERS - FREESTANDING_TIERS) * WireRackMesh.ROW_STEP
	var panel_height := 5.02 - reduction
	if rack_centers.is_empty():
		return
	var panels: Array[Transform3D] = []
	var veneer: Array[Transform3D] = []
	var edge_bands: Array[Transform3D] = []
	var frames: Array[Transform3D] = []
	for center in rack_centers:
		for side in [-1.0, 1.0]:
			var end: Vector3 = center + Vector3(float(side) * 5.49, 2.58 - reduction * 0.5, 0)
			var yaw := float(side) * PI * 0.5
			var basis := Basis(Vector3.UP, yaw)
			var outward := basis.z
			panels.append(Transform3D(basis, end))
			veneer.append(Transform3D(basis.scaled_local(Vector3(2.76, panel_height - 0.07, 0.012)), end + outward * 0.078))
			for edge in [-1.0, 1.0]:
				edge_bands.append(Transform3D(basis.scaled_local(Vector3(0.048, panel_height, 0.155)), end + basis.x * float(edge) * 1.39))
				edge_bands.append(Transform3D(basis.scaled_local(Vector3(2.83, 0.045, 0.155)), end + Vector3.UP * float(edge) * (panel_height * 0.5 - 0.02)))
			var poster_center := end + outward * 0.096 + Vector3.DOWN * 0.12
			frames.append(Transform3D(basis.scaled_local(Vector3(1.90, 2.76, 0.044)), poster_center))
			_add_movie_poster("Endcap", poster_center + outward * 0.030, yaw, Vector2(1.78, 2.62))
	_neighborhood_plate("NeighborhoodEndcaps", panels, _finish("panel", Color("cbb899")), false, Vector3(2.83, panel_height, 0.14))
	if storefront == "neighborhood" or storefront == "superstore":
		var tint := Color.WHITE if storefront == "neighborhood" else Color("fff5e0")
		_neighborhood_batch("WireRackLaminate", BoxMesh.new(), StoreSurfaces.material("maple", Vector2(1.0, 1.7), tint), veneer)
	else:
		_neighborhood_plate("WireRackLaminate", veneer, _finish("panel", Color.WHITE))
	_neighborhood_plate("WireRackEdgeBanding", edge_bands, _finish("metal", Color("343437")))
	_neighborhood_plate("NeighborhoodEndcapFrames", frames, NEIGHBORHOOD_TRIM)

func _add_neighborhood_department_signs() -> void:
	var trims: Array[Transform3D] = []
	var boards: Array[Transform3D] = []
	for index in range(bays.size()):
		var bay: Dictionary = bays[index]
		if bay["compact"]:
			continue
		var origin: Vector3 = bay["origin"]
		var yaw: float = bay["yaw"]
		var basis := Basis(Vector3.UP, yaw)
		var caption: String = str(bay["title"])
		var height := 5.62 if bay["wall"] else 5.53 - (WALL_TIERS - FREESTANDING_TIERS) * WireRackMesh.ROW_STEP
		var width := clampf(float(caption.length()) * 0.33 + 1.35, 4.5, 9.8)
		trims.append(Transform3D(basis.scaled_local(Vector3(width + 0.12, 0.64, 0.12)), origin + basis * Vector3(0, height, 0.78)))
		boards.append(Transform3D(basis.scaled_local(Vector3(width, 0.54, 0.05)), origin + basis * Vector3(0, height, 0.885)))
		var font := clampi(int(870.0 / maxf(1.0, float(caption.length()))), 12, 44)
		var label := _store_sign(caption, origin + basis * Vector3(0, height, 0.93), yaw, font, 4)
		label.name = "NeighborhoodDepartmentSign_%d" % index
		RetroTheme.paint(label, "modulate", RetroTheme.GOLD)
		var label_width := (ThemeDB.fallback_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font).x + 8.0) * label.pixel_size
		label.scale = Vector3.ONE * minf(1.0, (width - 0.28) / maxf(label_width, 0.001))
	_neighborhood_plate("NeighborhoodDepartmentTrim", trims, _finish("accent", RetroTheme.GOLD), true)
	_neighborhood_plate("NeighborhoodDepartmentBoards", boards, _finish("band", RetroTheme.NAVY), true)

func _add_shared_row_signs() -> void:
	var plates: Array[Transform3D] = []
	for index in range(bays.size()):
		var bay: Dictionary = bays[index]
		if not bay.has("short_rows"):
			continue
		var basis := Basis(Vector3.UP, float(bay["yaw"]))
		var origin: Vector3 = bay["origin"]
		var rows: Array = bay["short_rows"]
		for row in range(rows.size()):
			var center := origin + basis * Vector3(0.0, _tier_case_y(bay, row), _tier_case_depth(bay, row) + 0.08)
			plates.append(Transform3D(basis.scaled_local(Vector3(2.25, 0.60, 0.065)), center))
			var caption: String = rows[row]["title"]
			var label := _store_sign(caption, center + basis.z * 0.05, bay["yaw"], 38, 3)
			label.name = "SharedRowSign_%d_%d" % [index, row]
			RetroTheme.paint(label, "modulate", RetroTheme.GOLD)
			var width := (ThemeDB.fallback_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x + 6.0) * label.pixel_size
			label.scale = Vector3.ONE * minf(1.0, 2.11 / maxf(width, 0.001))
	_neighborhood_plate("SharedRowSignBackings", plates, RetroTheme.NAVY, true)

func _wall_fixture(size: Vector3, location: Vector3, yaw: float, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	RetroTheme.paint(material, "albedo_color", color)
	if color == Color("c8c1b1") or color == Color("eee5d4"):
		material = StoreSurfaces.material("maple", Vector2(3.8, 2.0) if size.y > 1.0 else Vector2(3.8, 0.65))
	mesh.material = material
	var instance := MeshInstance3D.new()
	if quest_graphics and (color == Color("c8c1b1") or color == Color("eee5d4")):
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		instance.mesh = _chamfer_box(size, 0.025)
		instance.material_override = material
	else:
		instance.mesh = mesh
	instance.position = location
	instance.rotation.y = yaw
	geometry.add_child(instance)

func _add_retail_finishes() -> void:
	# Branded checkout lane and entrance welcome mat.
	_box(Vector3(5.8, 0.025, 2.5), Vector3(0, 0.035, 16.5), Color("142541"))
	_box(Vector3(5.8, 0.028, 0.08), Vector3(0, 0.04, 15.3), Color("efbd56"))
	_box(Vector3(5.8, 0.028, 0.08), Vector3(0, 0.04, 17.7), Color("efbd56"))
	_box(Vector3(6.4, 0.12, 0.14), Vector3(19, 1.9, 10.79), Color("efbd56"))
	_box(Vector3(0.9, 0.12, 0.65), Vector3(17.1, 2.2, 12.0), Color("30343b"))
	_box(Vector3(0.72, 0.08, 0.42), Vector3(17.1, 2.3, 12.0), Color("bcb6a7"))
	_store_sign("WELCOME IN", Vector3(0, 4.91, FRONT_Z - 0.18), PI, 27)

var featured_materials: Dictionary = {}
var featured_posters: Array[Dictionary] = []
var pending_movie_posters: Dictionary = {}
var movie_poster_meshes: Dictionary = {}

func _add_movie_poster(location_name: String, center: Vector3, yaw: float, size: Vector2) -> void:
	if not movie_poster_meshes.has(size):
		var mesh := QuadMesh.new()
		mesh.size = size
		movie_poster_meshes[size] = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = NEIGHBORHOOD_TRIM
	var poster := MeshInstance3D.new()
	poster.name = "MoviePoster_%s_%d" % [location_name, featured_posters.size()]
	poster.mesh = movie_poster_meshes[size]
	poster.material_override = material
	poster.position = center
	poster.rotation.y = yaw
	poster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(poster)
	if quest_graphics:
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	featured_posters.append({"item": {}, "material": material, "position": center})

func _add_wall_poster(location_name: String, center: Vector3, yaw: float, size: Vector2) -> void:
	var outward := Basis(Vector3.UP, yaw).z
	var frame := _box(Vector3(size.x + 0.4, size.y + 0.4, 0.12), center, Color("efbd56"))
	frame.rotation.y = yaw
	_add_movie_poster(location_name, center + outward * 0.075, yaw, size)

func _build_featured_posters(back_z: float) -> void:
	featured_materials.clear()
	featured_posters.clear()
	pending_movie_posters.clear()
	for x in [-16.0, -8.0, 8.0, 16.0]:
		var location := Vector3(x, WALL_POSTER_HEIGHT, FRONT_Z - 0.28)
		_add_wall_poster("Front", location, PI, WALL_POSTER_SIZE)
		_store_sign("FEATURED", location + Vector3.UP * 2.04 + Vector3.FORWARD * 0.19, PI, 28)
	for side in [-1.0, 1.0]:
		# Clear of the side lobby graphics and the wall shelving beyond the carpet.
		_add_wall_poster("Side", Vector3(side * (ROOM_HALF_WIDTH - 0.28), WALL_POSTER_HEIGHT, 15.25), -side * PI * 0.5, WALL_POSTER_SIZE)
		# Rear posters fill the gaps between the outer wall shelves.
		_add_wall_poster("Rear", Vector3(side * RACK_X * 1.5, WALL_POSTER_HEIGHT, back_z + 0.28), 0.0, WALL_POSTER_SIZE)

func _poster_identity(item: Dictionary) -> String:
	# Plex keys are server-local. Treat copies of the same release across
	# selected servers as one poster, but allow same-title remakes.
	var title := str(item.get("title", "")).strip_edges().to_lower()
	var year := str(item.get("year", ""))
	return title + "|" + year if not title.is_empty() else str(item.get("ratingKey", ""))

func _choose_movie_posters(items: Array, offset: int) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	var seen_titles := {}
	var seen_artwork := {}
	if featured_posters.is_empty():
		return selected
	for i in range(items.size()):
		var item: Dictionary = items[(i + offset) % items.size()]
		var identity := _poster_identity(item)
		var path := str(item.get("thumb", ""))
		if path.is_empty() or seen_titles.has(identity) or seen_artwork.has(path):
			continue
		selected.append(item)
		seen_titles[identity] = true
		seen_artwork[path] = true
		if selected.size() == featured_posters.size():
			break
	return selected

func _seed_movie_posters() -> void:
	var items: Array[Dictionary] = []
	var shelf_keys := {}
	for bay in range(bays.size()):
		for slot in range(bays[bay]["items"].size()):
			if _is_stock_copy(bay, slot):
				continue
			var item: Dictionary = bays[bay]["items"][slot]
			var path := str(item.get("thumb", ""))
			if item.get("type") != "movie" or path.is_empty() or shelf_keys.has(path):
				continue
			items.append(item)
			shelf_keys[path] = bay * SLOTS_PER_BAY + slot
	items.sort_custom(func(a, b): return int(a.get("addedAt", 0)) > int(b.get("addedAt", 0)))
	var selections := _choose_movie_posters(items, 0)
	for i in range(selections.size()):
		var item := selections[i]
		var poster := featured_posters[i]
		poster["item"] = item
		_register_featured_material(int(shelf_keys[str(item["thumb"])]), poster["material"])

func _clear_movie_poster(slot: Dictionary) -> void:
	slot["item"] = {}
	slot["material"].albedo_texture = null
	slot["material"].albedo_color = NEIGHBORHOOD_TRIM

func _queue_movie_posters(titles: Array[Dictionary], queued: Array[String]) -> void:
	pending_movie_posters.clear()
	var planned_titles := {}
	var planned_paths := {}
	for i in range(titles.size()):
		planned_titles[_poster_identity(titles[i])] = i
		planned_paths[str(titles[i]["thumb"])] = i
	for i in range(featured_posters.size()):
		var slot := featured_posters[i]
		var previous: Dictionary = slot["item"]
		slot.erase("pending")
		if i >= titles.size():
			_clear_movie_poster(slot)
			continue
		var item := titles[i]
		var path := str(item["thumb"])
		var previous_path := str(previous.get("thumb", ""))
		if path == previous_path and slot["material"].albedo_texture != null:
			slot["item"] = item
			continue
		# Keep unrelated old art until its replacement arrives, but clear
		# anything moving to another frame before any response can land.
		if int(planned_titles.get(_poster_identity(previous), i)) != i or int(planned_paths.get(previous_path, i)) != i:
			_clear_movie_poster(slot)
		slot["pending"] = item
		pending_movie_posters[path] = slot
		if not queued.has(path):
			queued.append(path)

func _choose_feature(items: Array, offset: int, used: Dictionary, count: int) -> Array:
	var found: Array = []
	if items.is_empty():
		return found
	for i in range(items.size()):
		var item: Dictionary = items[(offset + i) % items.size()]
		var key := str(item["ratingKey"])
		if used.has(key):
			continue
		used[key] = true
		found.append(item)
		if found.size() == count:
			break
	return found

func queue_feature_rotation(items: Array, rotation: int) -> Array[String]:
	var candidates: Array = []
	var seen := {}
	for item in items:
		if not item is Dictionary or str(item.get("type", "")) != "movie" or str(item.get("thumb", "")).is_empty():
			continue
		var key := str(item.get("ratingKey", ""))
		if key.is_empty() or seen.has(key):
			continue
		seen[key] = true
		candidates.append(item)
	if candidates.is_empty():
		_queue_movie_posters([], [])
		featured_materials.clear()
		return []
	var added := candidates.duplicate()
	added.sort_custom(func(a, b): return int(a.get("addedAt", 0)) > int(b.get("addedAt", 0)))
	var year_ago := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - 365 * 86400)
	var today := Time.get_date_string_from_system()
	var releases := candidates.filter(func(item):
		var date := str(item.get("originallyAvailableAt", ""))
		return date >= year_ago and date <= today)
	releases.sort_custom(func(a, b): return str(a.get("originallyAvailableAt", "")) > str(b.get("originallyAvailableAt", "")))
	var staff := candidates.duplicate()
	staff.sort_custom(func(a, b): return _recommendation_score(a) > _recommendation_score(b))
	staff = staff.slice(0, 60)
	added = added.slice(0, 40)
	releases = releases.slice(0, 40)
	var recent_slots := lobby_displays.filter(func(slot): return slot["department"] == "NEW RELEASES")
	var staff_slots := lobby_displays.filter(func(slot): return slot["department"] == "STAFF PICKS")
	# Alternate fresh additions and actual recent releases on the featured stand.
	var category: Array = releases if rotation % 2 == 0 and releases.size() >= recent_slots.size() else added
	var used := {}
	var recent_items := _choose_feature(category, posmod(rotation * 7, maxi(1, category.size() - recent_slots.size() + 1)), used, recent_slots.size()) if not recent_slots.is_empty() else []
	var staff_items := _choose_feature(staff, posmod(rotation * 9, maxi(1, staff.size())), used, staff_slots.size()) if not staff_slots.is_empty() else []
	if staff_items.size() < staff_slots.size():
		var staff_used := {}
		for item in staff_items:
			staff_used[str(item["ratingKey"])] = true
		staff_items.append_array(_choose_feature(staff, 0, staff_used, staff_slots.size() - staff_items.size()))
	# Keep the featured pool rotating, with the rest of the library as a
	# unique fallback when the number of frames exceeds that curated pool.
	var poster_pool := added + releases + staff
	var pool := _choose_feature(poster_pool + candidates, posmod(rotation * 5, maxi(1, poster_pool.size())), {}, candidates.size())
	var posters := _choose_movie_posters(pool, 0)
	var queued: Array[String] = []
	featured_materials.clear()
	_queue_feature_slots(recent_slots, recent_items, queued)
	_queue_feature_slots(staff_slots, staff_items, queued)
	_queue_movie_posters(posters, queued)
	return queued

func _queue_feature_slots(slots: Array, titles: Array, queued: Array[String]) -> void:
	for i in range(slots.size()):
		var slot: Dictionary = slots[i]
		slot.erase("pending")
		var item: Dictionary = titles[i] if i < titles.size() else slot["item"]
		var path := str(item.get("thumb", ""))
		if path.is_empty():
			continue
		if path == str(slot["item"].get("thumb", "")) and slot["material"].albedo_texture != null:
			continue
		slot["pending"] = item
		if not queued.has(path):
			queued.append(path)

# The number of posters can grow with the store. Bound the texture memory
# without resizing the original image that the shelf cover still needs.
func _feature_texture(image: Image) -> ImageTexture:
	var longest := maxi(image.get_width(), image.get_height())
	if quest_graphics:
		var preview := image.duplicate() as Image
		if longest > 384:
			var factor := 384.0 / longest
			preview.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_BILINEAR)
		preview.generate_mipmaps()
		return ImageTexture.create_from_image(preview)
	if longest <= FEATURE_TEXTURE_LIMIT:
		return ImageTexture.create_from_image(image)
	var scaled := image.duplicate() as Image
	var factor := float(FEATURE_TEXTURE_LIMIT) / float(longest)
	scaled.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(scaled)

func set_feature_cover(path: String, image: Image) -> void:
	var texture: ImageTexture
	var slots := lobby_displays.duplicate()
	if pending_movie_posters.has(path):
		slots.append(pending_movie_posters[path])
		pending_movie_posters.erase(path)
	for slot in slots:
		if not slot.has("pending") or str(slot["pending"].get("thumb", "")) != path:
			continue
		if texture == null:
			texture = _feature_texture(image)
		slot["material"].albedo_texture = texture
		slot["material"].albedo_color = Color.WHITE
		slot["item"] = slot["pending"]
		slot.erase("pending")

func _add_architectural_surfaces(back_z: float, depth: float) -> void:
	var center_z := (FRONT_Z + back_z) * 0.5
	var wall: Color = _finish("wall", Color("eee4d1"))
	var trim: Color = _finish("metal", Color("413d3a"))
	var band: Color = wall.darkened(0.10)
	# Every face is an opaque painted surface. Keep the entrance opening
	# clear, and respect the existing upper band, posters and wall racks.
	_finish_wall(Vector3(0, 0, back_z + 0.115), 0.0, ROOM_HALF_WIDTH * 2.0 - 0.24, 5.42, wall, band, trim)
	for side in [-1.0, 1.0]:
		_finish_wall(Vector3(side * (ROOM_HALF_WIDTH - 0.115), 0, center_z), -side * PI * 0.5, depth - 0.24, 5.42, wall, band, trim)
		_finish_wall(Vector3(side * 24.0, 0, FRONT_Z - 0.115), PI, 39.76, 4.46, wall, band, trim)
	var pilasters: Array[Vector3] = []
	for row in range(int(depth / 8.0)):
		var z: float = back_z + 4.0 + float(row) * 8.0
		for side in [-1.0, 1.0]:
			pilasters.append(Vector3(side * (ROOM_HALF_WIDTH - 0.16), 4.1, z))
	_repeat_fixture(Vector3(0.12, 8.0, 0.14), pilasters, wall.darkened(0.12))

func _finish_wall(origin: Vector3, yaw: float, width: float, height: float, wall: Color, band: Color, trim: Color) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(width, height)
	mesh.material = StoreSurfaces.material("plaster", Vector2(width / 3.0, height / 3.0), wall)
	var face := MeshInstance3D.new()
	face.name = "PaintedWallFinish_%d_%d" % [roundi(rad_to_deg(yaw)), roundi(origin.x)]
	face.mesh = mesh
	face.position = origin + Vector3.UP * height * 0.5
	face.rotation.y = yaw
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(face)
	# A durable recessed lower wall and continuous rubber baseboard.
	var lower := _box(Vector3(width, 0.84, 0.025), origin + Vector3.UP * 0.42 + basis.z * 0.016, band)
	lower.rotation.y = yaw
	var rail := _box(Vector3(width, 0.055, 0.055), origin + Vector3.UP * 0.865 + basis.z * 0.035, wall.darkened(0.19))
	rail.rotation.y = yaw
	var base := _box(Vector3(width, 0.26, 0.14), origin + Vector3.UP * 0.13 + basis.z * 0.065, trim)
	base.rotation.y = yaw

func _add_period_decor(back_z: float) -> void:
	# Original shop graphics, not movie/brand replicas. Small and out of
	# the way of interactive screens, existing posters and genre labels.
	var signs := [
		["WEEKEND PICKS", StorePolish.WEEKEND_ART, Vector3(-21.0, 3.40, FRONT_Z - 0.25), PI, Vector2(3.3, 1.65)],
		["RETURN REMINDER", StorePolish.RETURN_ART, Vector3(21.0, 3.40, FRONT_Z - 0.25), PI, Vector2(3.3, 1.65)],
		["MOVIE NIGHT", StorePolish.MOVIE_NIGHT_ART, Vector3(-8.0, 3.15, back_z + 0.30), 0.0, Vector2(4.1, 1.62)],
		["DISCOVER MORE", StorePolish.DISCOVER_ART, Vector3(8.0, 3.15, back_z + 0.30), 0.0, Vector2(4.1, 1.62)]
	]
	for entry in signs:
		var center: Vector3 = entry[2]
		var yaw: float = entry[3]
		var size: Vector2 = entry[4]
		var outward := Basis(Vector3.UP, yaw).z
		var frame := _box(Vector3(size.x + 0.15, size.y + 0.15, 0.10), center, _finish("metal", Color("413d3a")))
		frame.rotation.y = yaw
		var graphic := _neighborhood_quad(entry[1], size, center + outward * 0.061, yaw)
		graphic.name = "PeriodDecor_" + str(entry[0]).to_lower().replace(" ", "_")
		# Opaque print, not a glowing transparent label.
		var material: StandardMaterial3D = graphic.mesh.material
		material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	# A small stack of returned cassette cases lives on the checkout surface,
	# rather than occupying navigable floor space or pretending to be Plex titles.
	for i in range(3):
		var center := Vector3(21.55 + float(i) * 0.045, 2.22 + float(i) * 0.15, 12.15)
		var yaw := float(i - 1) * 0.075
		var cassette := _box(Vector3(1.03, 0.15, 0.73), center, Color("32343b"))
		cassette.name = "ReturnedTapeProp_%d" % i
		cassette.rotation.y = yaw
		var label := _box(Vector3(0.63, 0.009, 0.38), center + Vector3.UP * 0.08, [Color("e5d5ae"), Color("b26368"), Color("80aba6")][i])
		label.rotation.y = yaw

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
	# Separate graphics on either side leave the doorway and posters unobstructed.
	for x in [-29.0, 29.0]:
		_lobby_graphic(Vector3(x, 2.65, FRONT_Z - 0.24), PI, Vector2(9.65, 3.45), 0 if x < 0.0 else 1)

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
			if _is_stock_copy(bay, slot):
				continue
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
	quest_display_bevel = quest_graphics
	var base := _box(Vector3(DISPLAY_WIDTH, 0.72, DISPLAY_DEPTH), stem + Vector3(0, 0.36, 0), _era_sign_color(department))
	base.name = "DisplayBase_" + department.to_lower().replace(" ", "_")
	_box(Vector3(DISPLAY_WIDTH, 0.10, DISPLAY_DEPTH), stem + Vector3(0, 0.77, 0), RetroTheme.GOLD)
	for yaw in [0.0, PI]:
		var frame := MeshInstance3D.new()
		frame.name = "PromotionalWireRack_%d_%d" % [int(x), roundi(yaw)]
		frame.mesh = WireRackMesh.promotional()
		frame.material_override = _rack_metal()
		frame.position = stem
		frame.rotation.y = yaw
		frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.add_child(frame)
	_double_sided_sign(department, stem + Vector3(0, 4.62, 0), DISPLAY_WIDTH - 0.10, 0.96, 42, "RECENTLY ADDED" if department == "NEW RELEASES" else "")
	var front_count := mini(DISPLAY_SIDE_TITLES, (entries.size() + 1) / 2)
	var back_count := entries.size() - front_count
	for side in [1.0, -1.0]:
		var facing := float(side)
		var count := front_count if side > 0 else back_count
		var offset := 0 if side > 0 else front_count
		var yaw := 0.0 if side > 0 else PI
		for i in range(count):
			var entry: Dictionary = entries[offset + i]
			var location := stem + Vector3(facing * (float(i) - float(count - 1) * 0.5) * 1.23, 3.22, facing * DISPLAY_CASE_Z)
			var body := _box(Vector3(0.91, 1.22, 0.18), location, _case_stock_color(entry["item"]))
			StorePolish.gloss_plastic(body.get_active_material(0) as StandardMaterial3D)
			var quad := QuadMesh.new()
			quad.size = Vector2(0.85, 1.12)
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color("b9c5dc")
			StorePolish.laminate_cover(material)
			var poster := MeshInstance3D.new()
			poster.mesh = quad
			poster.material_override = material
			poster.position = location + Vector3(0, 0, facing * 0.10)
			poster.rotation.y = yaw
			geometry.add_child(poster)
			_register_featured_material(int(entry["key"]), material)
			if quest_graphics:
				material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			lobby_displays.append({"item": entry["item"], "key": entry["key"], "department": department, "position": poster.position, "side": facing, "material": material})
	quest_display_bevel = false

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
	RetroTheme.paint(gold, "albedo_color", Color("ffda74"))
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

func set_banner_text(text: String) -> void:
	rental_banner_text = BannerSettings.sanitize_banner(text)
	_update_rental_banner()

func _update_rental_banner() -> void:
	if not is_instance_valid(rental_banner):
		return
	rental_banner.text = rental_banner_text
	var sign_font: Font = rental_banner.font if rental_banner.font != null else ThemeDB.fallback_font
	var width := sign_font.get_string_size(rental_banner.text, HORIZONTAL_ALIGNMENT_LEFT, -1, rental_banner.font_size).x
	width = (width + 2.0 * rental_banner.outline_size) * rental_banner.pixel_size
	rental_banner.scale = Vector3.ONE * minf(1.0, RENTAL_BANNER_TEXT_WIDTH / maxf(width, 0.001))

func _add_wayfinding() -> void:
	# Front lobby overhead wayfinding, entirely above walking/selection height.
	var banner_center := Vector3(0, 7.19, 5.2)
	var header := _box(Vector3(16.8, 1.10, 0.26), banner_center, ERA_PLUM, true)
	header.name = "VideoStore1991Marquee"
	for side in [-1.0, 1.0]:
		_box(Vector3(16.85, 0.075, 0.32), banner_center + Vector3(0, float(side) * 0.58, 0), ERA_MINT if side > 0 else ERA_ROSE, true)
	_ticket_sign("OverheadLeft", banner_center + Vector3(-RENTAL_BANNER_TICKET_X, 0, 0.16), 0.0, RENTAL_BANNER_TICKET_WIDTH)
	_ticket_sign("OverheadRight", banner_center + Vector3(RENTAL_BANNER_TICKET_X, 0, 0.16), 0.0, RENTAL_BANNER_TICKET_WIDTH)
	rental_banner = _store_sign("", banner_center + Vector3(0, 0, 0.17), 0, 62, 4)
	rental_banner.name = "ServerRentalsBanner"
	_update_rental_banner()
	_store_sign("←  CHECKOUT     •     FEATURED  →", banner_center - Vector3(0, 0, 0.17), PI, 32)
	for x in [-6.2, 6.2]:
		_box(Vector3(0.11, 0.34, 0.11), Vector3(float(x), 7.95, 5.2), Color("30343b"))

# Baked grounding for all retail fixtures; no shadow maps or per-fixture lights.
func set_contact_shadows_enabled(value: bool) -> void:
	contact_shadows_enabled = value
	if not is_instance_valid(geometry):
		return
	var shadows := geometry.get_node_or_null("BakedRackContactShadows") as MultiMeshInstance3D
	if is_instance_valid(shadows):
		shadows.visible = value

func _add_contact_shadows() -> void:
	var stamps: Array[Transform3D] = []
	for center in rack_centers:
		stamps.append(StorePolish.floor_stamp(center, Vector2(12.3, 4.15), 0.0, 0.020))
	for center in compact_centers:
		stamps.append(StorePolish.floor_stamp(center, Vector2(3.50, 3.50), 0.0, 0.020))
	for bay in bays:
		if bay["wall"] and not bay["compact"]:
			var yaw: float = bay["yaw"]
			var center: Vector3 = bay["origin"] + Basis(Vector3.UP, yaw).z * 0.88
			stamps.append(StorePolish.floor_stamp(center, Vector2(11.95, 2.60), yaw, 0.020))
	# Lobby cabinets, including podiums straddling the carpet/vinyl boundary.
	for x in [SEARCH_KIOSK_X, CONTINUE_KIOSK_X]:
		stamps.append(StorePolish.floor_stamp(Vector3(x, 0, KIOSK_Z), Vector2(3.02, 1.78), 0.0, 0.020))
	stamps.append(StorePolish.floor_stamp(Vector3(19, 0, 12), Vector2(7.55, 3.18), 0.0, 0.020))
	stamps.append(StorePolish.floor_stamp(TREATS_POSITION, Vector2(5.65, 2.75), 0.0, 0.020))
	stamps.append(StorePolish.floor_stamp(SETTINGS_DESK, Vector2(4.15, 2.40), SETTINGS_DESK_YAW, 0.020))
	if not lobby_displays.is_empty():
		for x in [STAFF_DISPLAY_X, NEW_DISPLAY_X]:
			stamps.append(StorePolish.floor_stamp(Vector3(x, 0, DISPLAY_Z), Vector2(DISPLAY_WIDTH + 1.0, DISPLAY_DEPTH + 0.96), 0.0, 0.020))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_neighborhood_batch("BakedRackContactShadows", quad, StorePolish.shadow_material(), stamps)
	set_contact_shadows_enabled(contact_shadows_enabled)

func _watch_badge(item: Dictionary) -> String:
	if str(item.get("type", "")) not in ["movie", "episode"]:
		return ""
	if int(item.get("viewOffset", 0)) >= 1000:
		return "  •  In progress"
	return "  •  Watched" if int(item.get("viewCount", 0)) > 0 else "  •  Unwatched"

# Decorative, native geometry only: no plex art, lights, physics bodies or
# interactive purchase flow. The floating guide uses the same floor footprint as walking.
func _build_treats_stand() -> void:
	var p := TREATS_POSITION
	var berry := Color("8c2940")
	var cream := Color("fff0cf")
	var trim := Color("eab15e")
	var counter := _box(Vector3(4.65, 1.94, 1.72), p + Vector3(0, 0.97, 0), berry)
	counter.name = "AshleysTreatsCounter"
	_box(Vector3(4.84, 0.18, 1.88), p + Vector3(0, 2.0, 0), cream)
	_box(Vector3(4.70, 0.16, 1.76), p + Vector3(0, 0.13, 0), Color("521d31"))
	_box(Vector3(4.45, 0.055, 0.04), p + Vector3(0, 1.72, 0.88), trim)
	_repeat_fixture(Vector3(0.135, 2.12, 0.135), [p + Vector3(-2.13, 3.10, -0.62), p + Vector3(2.13, 3.10, -0.62)], berry)
	_box(Vector3(4.83, 0.15, 1.86), p + Vector3(0, 4.10, -0.08), cream)
	var awning_stripes: Array[Vector3] = []
	for i in range(6):
		awning_stripes.append(p + Vector3(-2.0 + i * 0.8, 4.11, -0.055))
	_repeat_fixture(Vector3(0.39, 0.21, 1.92), awning_stripes, berry)
	var subtitle_backing := _box(Vector3(4.45, 0.50, 0.16), p + Vector3(0, 3.78, 0.64), berry)
	subtitle_backing.name = "AshleysTreatsSubtitleBacking"
	var subtitle := _store_sign("CANDY  •  POPCORN", p + Vector3(0, 3.78, 0.74), 0.0, 24, 4)
	subtitle.name = "AshleysTreatsSubtitle"
	var badge := Sprite3D.new()
	badge.name = "AshleysTreatsBadge"
	badge.texture = preload("res://assets/treats_badge.svg")
	badge.pixel_size = 0.009
	badge.position = p + Vector3(0, 0.99, 0.89)
	badge.shaded = false
	badge.no_depth_test = false
	geometry.add_child(badge)
	# Cream tubs with red vertical stripes and a single batched popcorn topping.
	var tubs: Array[Vector3] = []
	var stripes: Array[Vector3] = []
	var rim: Array[Vector3] = []
	var kernels: Array[Vector3] = []
	for x in [-1.62, -0.99, -0.36]:
		var tub := p + Vector3(float(x), 2.40, 0.10)
		tubs.append(tub)
		rim.append(tub + Vector3(0, 0.28, 0))
		for offset in [-0.15, 0.0, 0.15]:
			stripes.append(tub + Vector3(float(offset), 0, 0.241))
		for i in range(7):
			var angle := float(i) * TAU / 7.0
			kernels.append(tub + Vector3(cos(angle) * 0.16, 0.32 + float(i % 3) * 0.025, sin(angle) * 0.16))
		kernels.append(tub + Vector3(0, 0.40, 0))
	_repeat_fixture(Vector3(0.48, 0.61, 0.48), tubs, cream)
	_repeat_fixture(Vector3(0.061, 0.53, 0.018), stripes, berry)
	_repeat_fixture(Vector3(0.52, 0.07, 0.52), rim, Color("dd5264"))
	_treats_popcorn(kernels)
	var wrappers: Array[Color] = [Color("0a847e"), Color("cf6531"), Color("9b3c80")]
	var labels: Array[Vector3] = []
	for i in range(wrappers.size()):
		var box_pos := p + Vector3(0.45 + 0.59 * i, 2.42, 0.27)
		_box(Vector3(0.48, 0.66, 0.19), box_pos, wrappers[i])
		labels.append(box_pos + Vector3(0, 0.02, 0.098))
	_repeat_fixture(Vector3(0.34, 0.185, 0.016), labels, cream)

func _treats_popcorn(centers: Array[Vector3]) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.112
	mesh.height = 0.19
	mesh.radial_segments = 6
	mesh.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ffe49d")
	mesh.material = material
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.mesh = mesh
	pieces.instance_count = centers.size()
	for i in range(centers.size()):
		pieces.set_instance_transform(i, Transform3D(Basis.IDENTITY, centers[i]))
	var toppings := MultiMeshInstance3D.new()
	toppings.name = "AshleysTreatsPopcorn"
	toppings.multimesh = pieces
	toppings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(toppings)

# These props use the same touch/remote interaction and low-cost primitive
# geometry as the store.
func _build_interactive_stations() -> void:
	for side in [-1.0, 1.0]:
		var facing := float(side)
		interactive_stations.append({"station": "checkout", "title": "Checkout • Rental queue", "position": Vector3(19, 2.6, 12.0 + facing * 1.24), "side": facing, "half": Vector2(3.35, 2.0)})
		var label := _store_sign("", Vector3(19.0, 3.75, 12.0 + facing * 0.15), 0.0 if facing > 0.0 else PI, 23, 4)
		checkout_count_labels.append(label)
	set_rental_count(rental_count)
	var has_audio := bays.any(func(bay): return bay["items"].any(func(item): return str(item.get("type", "")) == "album"))
	_build_kiosk(SEARCH_KIOSK_X, "FIND A TITLE" if has_audio else "FIND A MOVIE", "Search & browse", "search")
	_build_kiosk(CONTINUE_KIOSK_X, "WATCH / LISTEN" if has_audio else "CONTINUE WATCHING", "Resume your rentals", "continue")
	_build_settings_desk()

func _build_settings_desk() -> void:
	var yaw := SETTINGS_DESK_YAW
	var basis := Basis(Vector3.UP, yaw)
	# A small corner workstation: a desk, beige CRT, and keyboard.
	_wall_fixture(Vector3(3.15, 1.52, 1.38), SETTINGS_DESK + basis * Vector3(0, 0.78, 0), yaw, Color("244a80"))
	_wall_fixture(Vector3(3.27, 0.14, 1.50), SETTINGS_DESK + basis * Vector3(0, 1.60, 0), yaw, Color("eee5d4"))
	_wall_fixture(Vector3(1.64, 1.14, 0.78), SETTINGS_DESK + basis * Vector3(0, 2.29, -0.12), yaw, Color("bcb6a7"))
	_wall_fixture(Vector3(1.40, 0.88, 0.05), SETTINGS_DESK + basis * Vector3(0, 2.30, 0.29), yaw, Color("102e25"))
	_wall_fixture(Vector3(1.43, 0.09, 0.40), SETTINGS_DESK + basis * Vector3(0, 1.73, 0.48), yaw, Color("bcb6a7"))
	_wall_fixture(Vector3(3.28, 0.59, 0.16), SETTINGS_DESK + basis * Vector3(0, 3.37, 0.06), yaw, Color("142541"))
	_store_sign("SETTINGS", SETTINGS_DESK + basis * Vector3(0, 3.37, 0.18), yaw, 29, 4)
	_store_sign("SELECT", SETTINGS_DESK + basis * Vector3(0, 2.30, 0.33), yaw, 23, 3)
	interactive_stations.append({"station": "settings", "title": "Settings computer", "position": SETTINGS_DESK + basis * Vector3(0, 2.0, 0.78), "yaw": yaw, "half": Vector2(1.64, 1.68)})

func _build_kiosk(x: float, title: String, subtitle: String, station: String) -> void:
	var pos := Vector3(x, 0, KIOSK_Z)
	var cabinet := _box(Vector3(2.1, 2.0, 0.85), pos + Vector3(0, 1.0, 0), Color("193b89"))
	cabinet.name = "InteractiveKiosk_" + station
	_box(Vector3(2.22, 0.12, KIOSK_BASE_DEPTH), pos + Vector3(0, 0.17, 0), Color("142541"))
	var counter := _box(Vector3(KIOSK_COUNTER_WIDTH, 0.12, 0.94), pos + Vector3(0, 2.06, 0), RetroTheme.GOLD)
	counter.name = "InteractiveKioskCounter_" + station
	_box(Vector3(1.98, 1.55, 0.70), pos + Vector3(0, 2.85, 0), Color("bcb6a7"))
	for side in [-1.0, 1.0]:
		var yaw := 0.0 if side > 0.0 else PI
		_box(Vector3(1.76, 1.28, 0.045), pos + Vector3(0, 2.85, side * 0.38), Color("102e25"), true)
		for i in range(8):
			_box(Vector3(1.67, 0.018, 0.012), pos + Vector3(0, 2.30 + i * 0.155, side * 0.42), Color("234b35"), true)
		_ticket_sign(station + ("_front" if side > 0.0 else "_back"), pos + Vector3(0, 3.23, side * 0.45), yaw, 0.98)
		_store_sign("SELECT", pos + Vector3(0, 2.83, side * 0.45), yaw, 22, 3)
		_store_sign(subtitle.to_upper(), pos + Vector3(0, 2.51, side * 0.45), yaw, 10, 2)
		interactive_stations.append({"station": station, "title": title, "position": pos + Vector3(0, 2.58, side * 0.45), "side": side, "half": Vector2(1.1, 1.62)})
	_double_sided_sign(title, pos + Vector3(0, 3.93, 0), KIOSK_COUNTER_WIDTH - KIOSK_SIGN_TRIM, 0.56, 24, "", true)

func set_rental_count(count: int) -> void:
	rental_count = maxi(0, count)
	for label in checkout_count_labels:
		if is_instance_valid(label):
			label.text = "%d TITLE%s IN QUEUE" % [rental_count, "" if rental_count == 1 else "S"]

func _station_hit(origin: Vector3, direction: Vector3) -> Dictionary:
	var nearest := 7.0
	var result: Dictionary = {}
	for station in interactive_stations:
		# Existing front/rear stations use a side; the corner computer faces inward.
		var yaw: float = station.get("yaw", 0.0 if float(station.get("side", 1.0)) > 0.0 else PI)
		var inverse := Basis(Vector3.UP, yaw).inverse()
		var local_origin := inverse * (origin - Vector3(station["position"]))
		var local_direction := inverse * direction
		if local_direction.z >= -0.1:
			continue
		var distance := -local_origin.z / local_direction.z
		if distance <= 0.0 or distance >= nearest:
			continue
		var hit := local_origin + local_direction * distance
		var half: Vector2 = station["half"]
		if absf(hit.x) <= half.x and absf(hit.y) <= half.y:
			nearest = distance
			result = {"station": station["station"], "title": station["title"], "distance": distance}
	return result

func find_shelf(key: String) -> Dictionary:
	if key.is_empty():
		return {}
	for bay in range(bays.size()):
		var items: Array = bays[bay]["items"]
		for slot in range(items.size()):
			if _is_stock_copy(bay, slot):
				continue
			var rating_key = items[slot].get("ratingKey", "")
			if str(rating_key) == key or ((rating_key is float or rating_key is int) and rating_key == int(rating_key) and str(int(rating_key)) == key):
				var center := _case_position(bay, slot)
				var basis := Basis(Vector3.UP, float(bays[bay]["yaw"]))
				var position_value := _bay_spot(bay) if bays[bay]["compact"] else center + basis * Vector3(0, 0, 2.0)
				position_value.y = 0.0
				return {"bay": bay, "slot": slot, "position": position_value, "title": str(items[slot].get("title", "Title"))}
	return {}

func find_departments(query: String) -> Array[String]:
	var needle := query.strip_edges().to_lower()
	var result: Array[String] = []
	if needle.is_empty():
		return result
	for bay in bays:
		var departments: Array = bay.get("audio_ranges", bay.get("short_rows", [bay]))
		for group in departments:
			var title := str(group["title"])
			if title.to_lower().contains(needle) and not result.has(title):
				result.append(title)
	return result

func find_department(title: String) -> Dictionary:
	var result: Dictionary = {}
	var best := INF
	for bay in range(bays.size()):
		var groups: Array = bays[bay].get("audio_ranges", bays[bay].get("short_rows", [bays[bay]]))
		for group in groups:
			if str(group["title"]) != title:
				continue
			var spot := _bay_spot(bay)
			var distance := Vector2(spot.x - camera.position.x, spot.z - camera.position.z).length_squared()
			if distance < best:
				best = distance
				result = {"bay": bay, "title": title, "position": spot}
	return result

func _ensure_route_grid() -> void:
	if route_grid != null:
		return
	var left := ceili((-ROOM_HALF_WIDTH + 2.0) / ROUTE_CELL)
	var right := floori((ROOM_HALF_WIDTH - 2.0) / ROUTE_CELL)
	var back := ceili(_walk_back_z() / ROUTE_CELL)
	var front := floori((FRONT_Z - 1.5) / ROUTE_CELL)
	route_grid = AStarGrid2D.new()
	route_grid.region = Rect2i(left, back, right - left + 1, front - back + 1)
	route_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	route_grid.update()
	for z in range(back, front + 1):
		for x in range(left, right + 1):
			if _blocked(Vector3(x * ROUTE_CELL, 3.4, z * ROUTE_CELL)):
				route_grid.set_point_solid(Vector2i(x, z))

func _nearest_walkable(point: Vector3) -> Vector2i:
	var rounded := Vector2i(roundi(point.x / ROUTE_CELL), roundi(point.z / ROUTE_CELL))
	var best := Vector2i(2147483647, 2147483647)
	var distance := INF
	for z in range(-4, 5):
		for x in range(-4, 5):
			var candidate := rounded + Vector2i(x, z)
			if not route_grid.region.has_point(candidate) or route_grid.is_point_solid(candidate):
				continue
			var score := Vector2(point.x - candidate.x * ROUTE_CELL, point.z - candidate.y * ROUTE_CELL).length_squared()
			if score < distance and _walkable_segment(Vector3(point.x, 0.065, point.z), Vector3(candidate.x * ROUTE_CELL, 0.065, candidate.y * ROUTE_CELL)):
				distance = score
				best = candidate
	return best

func _walkable_segment(a: Vector3, b: Vector3) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) * 4.0))
	for i in range(steps + 1):
		var point := a.lerp(b, float(i) / float(steps))
		if _blocked(Vector3(point.x, 3.4, point.z)):
			return false
	return true

func _calculate_route(goal: Vector3) -> PackedVector3Array:
	_ensure_route_grid()
	var start := _nearest_walkable(camera.position)
	var finish := _nearest_walkable(goal)
	if not route_grid.region.has_point(start) or not route_grid.region.has_point(finish):
		return PackedVector3Array()
	var ids := route_grid.get_id_path(start, finish)
	if ids.is_empty():
		return PackedVector3Array()
	var points := PackedVector3Array()
	var start_pos := Vector3(camera.position.x, 0.065, camera.position.z)
	var end_pos := Vector3(goal.x, 0.065, goal.z)
	var first := Vector3(ids[0].x * ROUTE_CELL, 0.065, ids[0].y * ROUTE_CELL)
	if not _walkable_segment(start_pos, first):
		return PackedVector3Array()
	points.append(start_pos)
	for id in ids:
		var point := Vector3(id.x * ROUTE_CELL, 0.065, id.y * ROUTE_CELL)
		if not points[-1].is_equal_approx(point):
			if not _walkable_segment(points[-1], point):
				return PackedVector3Array()
			points.append(point)
	if _walkable_segment(points[-1], end_pos) and not points[-1].is_equal_approx(end_pos):
		points.append(end_pos)
	return points

func guide_to(target: Dictionary) -> bool:
	if not target.has("position") or not target.has("bay"):
		return false
	var points := _calculate_route(target["position"])
	if points.is_empty():
		return false
	clear_route()
	route_target = target.duplicate()
	route_points = points
	if browsing:
		browsing = false
		back_selected = false
		camera.rotation = walking_rotation
	_draw_route()
	_draw_route_marker()
	_update_info()
	return true

func clear_route() -> void:
	route_target.clear()
	route_points.clear()
	if is_instance_valid(route_mesh):
		route_mesh.hide()
		route_mesh.queue_free()
	route_mesh = null
	if is_instance_valid(route_marker):
		route_marker.hide()
		route_marker.queue_free()
	route_marker = null
	if is_instance_valid(route_goal_marker):
		route_goal_marker.hide()
		route_goal_marker.queue_free()
	route_goal_marker = null
	if is_instance_valid(route_clear_button):
		route_clear_button.hide()

func _route_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = ROUTE_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _draw_route() -> void:
	if route_points.is_empty():
		return
	if not is_instance_valid(route_mesh):
		route_mesh = MeshInstance3D.new()
		route_mesh.name = "AisleRoute"
		route_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.add_child(route_mesh)
	var bay := int(route_target["bay"])
	var toward := Basis(Vector3.UP, float(bays[bay]["yaw"])) * Vector3.FORWARD
	route_mesh.mesh = GuideVisual.trail(route_points, toward)
	if not is_instance_valid(route_goal_marker):
		route_goal_marker = MeshInstance3D.new()
		route_goal_marker.name = "FloatingGuideDestination"
		route_goal_marker.mesh = GuideVisual.diamond()
		route_goal_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.add_child(route_goal_marker)
	var goal := route_points[-1]
	goal.y = GuideVisual.GOAL_HEIGHT
	route_goal_marker.position = goal

func _draw_route_marker() -> void:
	if not route_target.has("slot"):
		return
	var bay := int(route_target["bay"])
	var slot := int(route_target["slot"])
	var yaw := float(bays[bay]["yaw"])
	route_marker = Node3D.new()
	route_marker.name = "DestinationCover"
	geometry.add_child(route_marker)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.0 if bays[bay]["compact"] else WireRackMesh.CASE_LEAN)
	route_marker.position = _case_position(bay, slot) + basis * Vector3(0, 0, 0.12)
	route_marker.basis = basis
	var material := _route_material()
	for edge in range(4):
		var mesh := BoxMesh.new()
		var instance := MeshInstance3D.new()
		if edge < 2:
			mesh.size = Vector3(0.99, 0.06, 0.03)
			instance.position.y = -0.58 if edge == 0 else 0.58
		else:
			mesh.size = Vector3(0.06, 1.16, 0.03)
			instance.position.x = -0.48 if edge == 2 else 0.48
		mesh.material = material
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		route_marker.add_child(instance)

func _update_guide() -> void:
	if route_target.is_empty() or route_points.is_empty() or Time.get_ticks_msec() - route_last_recalculate < 500:
		return
	var closest := INF
	for point in route_points:
		closest = minf(closest, Vector2(camera.position.x - point.x, camera.position.z - point.z).length())
	if closest < 2.2:
		return
	route_last_recalculate = Time.get_ticks_msec()
	var fresh := _calculate_route(route_target["position"])
	if not fresh.is_empty():
		route_points = fresh
		_draw_route()
