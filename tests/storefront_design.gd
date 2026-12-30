extends SceneTree

const DeviceSettings = preload("res://scripts/device_settings.gd")
const WireRackMesh = preload("res://scripts/wire_rack_mesh.gd")
const Designs = preload("res://scripts/storefront_design.gd")
const GuideVisual = preload("res://scripts/guide_visual.gd")
const StorePolish = preload("res://scripts/store_polish.gd")

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var path := "user://storefront-test.cfg"
	DirAccess.remove_absolute(path)
	assert(DeviceSettings.load_preferences(path)["storefront"] == "neighborhood")
	assert(DeviceSettings.validate({"storefront": "unknown"})["storefront"] == "neighborhood")
	var legacy := ConfigFile.new()
	legacy.set_value("device", "graphics", "performance")
	assert(legacy.save(path) == OK)
	assert(DeviceSettings.load_preferences(path)["storefront"] == "neighborhood")
	var app = load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	app.settings_path = path
	app.device_preferences = DeviceSettings.DEFAULTS.duplicate()
	app._apply_device_preferences()
	var menu_camera: Camera3D = app.get_node("Camera3D")
	var menu_geometry: Node3D = app.storefront_geometry
	app._open_settings()
	var choice: Button = app.settings_panel.choices["storefront"]
	choice.grab_focus()
	assert(choice.get_node(choice.focus_neighbor_right) == app.settings_panel.apply_button)
	choice.pressed.emit()
	assert(choice.text.begins_with("Video Superstore"))
	assert(app.menu_storefront == "neighborhood" and app.storefront_geometry == menu_geometry)
	app.settings_panel.cancel_button.pressed.emit()
	assert(app.device_preferences["storefront"] == "neighborhood")
	app._open_settings()
	choice.pressed.emit()
	app.settings_panel.apply_button.pressed.emit()
	assert(app.menu_storefront == "superstore" and app.get_node("Camera3D") == menu_camera)
	assert(app.storefront_geometry != menu_geometry and app.storefront_geometry.visible)
	assert(DeviceSettings.load_preferences(path)["storefront"] == "superstore")
	var items: Array = []
	for i in range(950):
		items.append({"title": "Movie %03d" % i, "ratingKey": str(i), "type": "movie", "thumb": "/fixture/%d" % i})
	var shows: Array = []
	for i in range(43):
		shows.append({"title": "Show %d" % i, "ratingKey": "show-%d" % i, "type": "show"})
	var books: Array = []
	for i in range(44):
		books.append({"title": "Book %d" % i, "ratingKey": "book-%d" % i, "type": "album", "_library_type": "audiobook"})
	var compact: Array = []
	for i in range(11):
		compact.append({"title": "Compact %d" % i, "ratingKey": "compact-%d" % i, "type": "movie"})
	app.full_sections = [
		{"title": "DRAMA", "kind": "genre", "items": items},
		{"title": "TV SHOWS", "items": shows},
		{"title": "BOOKS ON TAPE • FANTASY", "kind": "audiobook", "items": books},
		{"title": "COMPACT SET", "kind": "collection", "items": compact},
	]
	var expected := items + shows + books + compact
	app.full_store_session = true
	app.main_canvas.hide()
	app._set_original_scene_visible(false)
	var store = app.full_store
	store.show_catalog(app.full_sections)
	assert(store.rack_count > 0)
	_assert_compact_layout(store, expected, true)
	var count: int = store.cover_indices.size()
	var camera_pos := Vector3(0, 3.4, 14)
	store.camera.position = camera_pos
	var texture := Image.create(8, 8, false, Image.FORMAT_RGB8)
	texture.fill(Color.RED)
	store.set_cover(0, texture)
	var cached: Texture2D = store.shared_cover_textures.get("/fixture/0")
	assert(cached != null)
	for design in ["retro neon", "millennium", "neighborhood", "superstore"]:
		app._open_settings()
		choice.pressed.emit()
		assert(app.settings_panel.draft["storefront"] == design)
		app.settings_panel.apply_button.pressed.emit()
		assert(app.menu_storefront == design and store.storefront == design)
		assert(not app.storefront_geometry.visible and store.visible)
		assert(store.camera.position == camera_pos and store.cover_indices.size() == count)
		assert(store.shared_cover_textures.get("/fixture/0") == cached)
		assert(store.geometry.get_node_or_null("SignBacking_ashley's_treats") == null)
		assert(store.geometry.get_node_or_null("SignFront_ashley's_treats") == null)
		assert(store.geometry.get_node_or_null("SignBack_ashley's_treats") == null)
		assert(store.geometry.get_node_or_null("AshleysTreatsCounter") != null)
		assert(store.geometry.get_node_or_null("AshleysTreatsSubtitle") != null)
		assert(not store._blocked(camera_pos) and store._blocked(store.TREATS_POSITION))
		var carpet: String = Designs.finish(design, "carpet", "carpet")
		assert(store.geometry.get_node_or_null("Finish_" + carpet) != null)
		assert(not store.rack_face_batches.is_empty(), "Every theme requires real wire rack geometry")
		assert(store.geometry.find_children("V2Glazing*", "MeshInstance3D", true, false).is_empty(), "Fake front windows must be removed")
		_assert_wire_faces(store)
		_assert_compact_layout(store, expected, false)
		_assert_mixed_podiums_and_guide(store)
		_assert_store_polish(store)
		assert(store.geometry.find_children("PromotionalWireRack*", "MeshInstance3D", true, false).size() == 4)
		assert(absf(store.cases[0].basis.y.dot(Vector3.UP) - cos(WireRackMesh.CASE_LEAN)) < 0.001)
		assert(store.covers[0].basis.is_equal_approx(store.cases[0].basis))
		assert(store.covers[0].position.is_equal_approx(store.cases[0].position + store.cases[0].basis.z * 0.085))
		assert(DeviceSettings.load_preferences(path)["storefront"] == design)
	var first_batch: MultiMeshInstance3D = store.rack_face_batches[0]
	var balanced_count := _triangles(first_batch.multimesh.mesh)
	var balanced_instances := first_batch.multimesh.instance_count
	app._open_settings()
	app.settings_panel.choices["graphics"].pressed.emit()
	app.settings_panel.apply_button.pressed.emit()
	assert(store.fixture_detail == "quality")
	assert(store.rack_face_batches[0] == first_batch and first_batch.multimesh.instance_count == balanced_instances)
	assert(_triangles(first_batch.multimesh.mesh) > balanced_count)
	assert(store.camera.position == camera_pos and store.shared_cover_textures.get("/fixture/0") == cached)
	app._open_settings()
	app.settings_panel.choices["graphics"].pressed.emit()
	app.settings_panel.apply_button.pressed.emit()
	assert(store.fixture_detail == "performance")
	assert(not store.geometry.get_node("BakedFluorescentPools").visible)
	assert(not store.geometry.get_node("BakedRackContactShadows").visible)
	assert(store.rack_face_batches[0] == first_batch and _triangles(first_batch.multimesh.mesh) < balanced_count)
	assert(_triangles(first_batch.multimesh.mesh) > 500, "Performance must still have physical grid and basket geometry")
	_assert_wire_faces(store)
	app._open_settings()
	app.settings_panel.reset_button.pressed.emit()
	app.settings_panel.apply_button.pressed.emit()
	assert(app.device_preferences["storefront"] == "neighborhood")
	DirAccess.remove_absolute(path)
	app.queue_free()
	await process_frame
	print("RETRO_RENTAL_STOREFRONT_DESIGN_OK")
	quit()


func _triangles(mesh: Mesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	return indices.size() / 3 if not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size() / 3

func _assert_wire_faces(store: Node) -> void:
	var faces := 0
	for batch in store.rack_face_batches:
		assert(batch.multimesh.mesh is ArrayMesh)
		var tiers := int(batch.get_meta("tiers"))
		assert(tiers in [store.FREESTANDING_TIERS, store.WALL_TIERS])
		assert(batch.multimesh.mesh == WireRackMesh.face(store.fixture_detail, tiers))
		assert(batch.multimesh.instance_count <= 12)
		faces += batch.multimesh.instance_count
	var walls := 0
	for bay in store.bays:
		if bay["wall"] and not bay["compact"]:
			walls += 1
	assert(faces == store.rack_count * 2 + walls, "Every wall and freestanding face must be built")
	for tiers in [store.FREESTANDING_TIERS, store.WALL_TIERS]:
		var mesh := WireRackMesh.face(store.fixture_detail, tiers)
		var bounds := mesh.get_aabb()
		assert(bounds.position.y >= -0.01 and bounds.end.z < 1.65 and bounds.size.x < 11.0, "Rack exceeds reserved collision footprint")
		assert(absf(bounds.end.y - (WireRackMesh.top_height(tiers) + 0.54)) < 0.1)
		# Check there is actual air between wires at the upper remaining level.
		var faces_array := mesh.get_faces()
		var holes := 0
		var hits := 0
		var y := WireRackMesh.top_height(tiers) - 0.53
		for sample in range(25):
			var px := -2.3 + float(sample) * 0.19
			var hit := false
			for i in range(0, faces_array.size(), 3):
				if Geometry3D.segment_intersects_triangle(Vector3(px, y, 0.0), Vector3(px, y, 1.5), faces_array[i], faces_array[i + 1], faces_array[i + 2]) != null:
					hit = true
					break
			if hit:
				hits += 1
			else:
				holes += 1
		assert(holes > 12 and hits > 0, "Grid needs visible openings and real rod surfaces")


func _assert_compact_layout(store: Node, expected: Array, routes: bool) -> void:
	var rows: Array[float] = []
	for center in store.rack_centers:
		if not rows.has(center.z):
			rows.append(center.z)
	rows.sort()
	assert(rows.size() >= 3, "Fixture must exercise several freestanding rows")
	assert(is_equal_approx(rows[-1], store.RACK_START_Z), "First physical rack row must be at the new front anchor")
	for i in range(1, rows.size()):
		assert(is_equal_approx(rows[i] - rows[i - 1], store.RACK_Z), "Longitudinal pitch changed")
		assert(is_equal_approx(rows[i] - rows[i - 1] - 2.0 * store.RACK_HALF_DEPTH, store.AISLE_CLEAR))
	assert(is_equal_approx(store.AISLE_CLEAR * 2.0, store.OLD_RACK_Z - 2.0 * store.RACK_HALF_DEPTH))
	assert(is_equal_approx(rows[0] - store.RACK_HALF_DEPTH - (store._room_back_z() + store.WALL_RACK_PROJECTION), store.AISLE_CLEAR))
	var lobby_gap: float = store.LOBBY_TILE_EDGE_Z - rows[-1] - store.RACK_HALF_DEPTH
	assert(lobby_gap > 4.0 and lobby_gap < 5.0)
	# X coordinates must be identical to the original five-lane layout.
	for center in store.rack_centers:
		assert(is_zero_approx(center.x) or is_equal_approx(absf(center.x), store.RACK_X) or is_equal_approx(absf(center.x), store.PERIMETER_RACK_X))
	var endcaps := store.geometry.get_node("NeighborhoodEndcaps") as MultiMeshInstance3D
	assert(is_equal_approx(endcaps.multimesh.mesh.size.y, 3.82))
	var originals := {}
	var wall_bays: Array = []
	var free_count := 0
	var wall_count := 0
	var test_bays := {}
	for index in range(store.bays.size()):
		var bay: Dictionary = store.bays[index]
		var tiers: int = store._bay_tiers(bay)
		assert(tiers == (4 if bay["wall"] else 3))
		var capacity: int = tiers * store._bay_columns(index) if not bay.has("short_rows") else tiers * store.SHARED_ROW_LIMIT
		assert(bay["items"].size() <= capacity, "Case placed above lowered shelf")
		if bay["wall"]:
			wall_count += 1
			wall_bays.append(bay)
		elif not bay["compact"]:
			free_count += 1
		if not bay["compact"]:
			var label: Label3D = store.geometry.get_node("NeighborhoodDepartmentSign_%d" % index)
			assert(is_equal_approx(label.position.y, 5.62 if bay["wall"] else 4.33))
			if not test_bays.has(tiers) and bay["items"].size() == tiers * 10:
				test_bays[tiers] = index
		for slot in range(bay["items"].size()):
			if not store._is_stock_copy(index, slot):
				var key: String = bay["items"][slot]["ratingKey"]
				assert(not originals.has(key), "A catalog title was assigned twice")
				originals[key] = true
			if not bay["compact"]:
				var position: Vector3 = store._case_position(index, slot)
				assert(position.y + 0.55 <= WireRackMesh.top_height(tiers), "Case protrudes above its rack")
		var spot: Vector3 = store._bay_spot(index)
		assert(not store._blocked(spot), "Tighter aisles obstruct a shelf approach")
		if routes:
			var route: PackedVector3Array = store._calculate_route(spot)
			assert(not route.is_empty() and route[-1].distance_to(Vector3(spot.x, 0.065, spot.z)) < 0.01, "No route to a shelf in the compact layout")
	assert(free_count > 0 and wall_count > 0)
	assert(test_bays.size() == 2)
	if routes:
		var old_position: Vector3 = store.camera.position
		var old_rotation: Vector3 = store.camera.rotation
		for index in test_bays.values():
			for slot in [0, store.bays[index]["items"].size() - 1]:
				var key: int = index * store.SLOTS_PER_BAY + slot
				var artwork: MeshInstance3D = store.covers[store.cover_indices[key]]
				store.camera.position = store._bay_spot(index) + Vector3.UP * 3.4
				store.camera.look_at(artwork.position)
				store.camera.force_update_transform()
				var hit: Dictionary = store._touch_target(store.camera.unproject_position(artwork.position))
				assert(hit.get("bay", -1) == index and hit.get("slot", -1) == slot, "Tap misses case on the shorter or taller rack")
		store.camera.position = old_position
		store.camera.rotation = old_rotation
		store.camera.force_update_transform()
	assert(originals.size() == expected.size(), "Lowering rack capacity lost media items")
	for item in expected:
		assert(originals.has(item["ratingKey"]))
	# Wall racks must not intersect one another despite shortened floor aisles.
	for a in range(wall_bays.size()):
		for b in range(a + 1, wall_bays.size()):
			var first: Dictionary = wall_bays[a]
			var second: Dictionary = wall_bays[b]
			if is_equal_approx(first["yaw"], second["yaw"]) and not is_zero_approx(first["yaw"]):
				assert(absf(first["origin"].z - second["origin"].z) >= store.SIDE_WALL_PITCH - 0.001)


func _assert_mixed_podiums_and_guide(store: Node) -> void:
	for pair in [["search", "find_a_title"], ["continue", "watch_listen"]]:
		var counter: MeshInstance3D = store.geometry.get_node("InteractiveKioskCounter_" + pair[0])
		var backing: MeshInstance3D = store.geometry.get_node("SignBacking_" + pair[1])
		var trim: MeshInstance3D = store.geometry.get_node("SignTrimTop_" + pair[1])
		assert(is_equal_approx(counter.mesh.get_aabb().size.x, trim.mesh.get_aabb().size.x))
		for side in ["Front", "Back"]:
			var label: Label3D = store.geometry.get_node("Sign" + side + "_" + pair[1])
			var width := (ThemeDB.fallback_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x + 2.0 * label.outline_size) * label.pixel_size * label.scale.x
			assert(width <= backing.mesh.get_aabb().size.x - 0.15)
	assert(store.guide_to(store.find_shelf("0")))
	var trail: ArrayMesh = store.route_mesh.mesh
	assert(trail.get_surface_count() == 2)
	var bounds := trail.get_aabb()
	assert(bounds.position.y > 0.8 and bounds.end.y < 1.5, "Guide must float, not touch the floor")
	assert(is_equal_approx(store.route_goal_marker.position.y, GuideVisual.GOAL_HEIGHT))
	assert(is_instance_valid(store.route_marker))
	store.clear_route()
	assert(store.route_mesh == null and store.route_goal_marker == null and store.route_marker == null)
	# A corner and a very short route must both produce valid, separated arrows.
	var corner := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, -3), Vector3(3, 0, -3)])
	var samples := GuideVisual.samples(corner)
	assert(samples.size() == 4 and samples[0]["forward"].is_equal_approx(Vector3.FORWARD) and samples[-1]["forward"].is_equal_approx(Vector3.RIGHT))
	assert(GuideVisual.trail(PackedVector3Array([Vector3.ZERO]), Vector3.FORWARD).get_surface_count() == 2)

func _assert_store_polish(store: Node) -> void:
	var shadows: MultiMeshInstance3D = store.geometry.get_node("BakedRackContactShadows")
	var expected: int = store.rack_count + store.compact_centers.size() + 5
	for bay in store.bays:
		if bay["wall"] and not bay["compact"]:
			expected += 1
	if not store.lobby_displays.is_empty():
		expected += 2
	assert(shadows.multimesh.instance_count == expected, "Every fixture needs grounding, including podiums and wall racks")
	var shadow_texture: Texture2D = shadows.multimesh.mesh.material.albedo_texture
	var shadow_image := shadow_texture.get_image()
	assert(shadow_image.get_pixel(64, 32).a > 0.5 and shadow_image.get_pixel(0, 0).a < 0.02)
	# The dummy headless renderer does not retain uploaded instance transforms.
	# Check the transform math itself; counts above verify all stamps are batched.
	var stamp := StorePolish.floor_stamp(Vector3(8.3, 0, 7.475), Vector2(3.02, 1.78), PI / 2.0, 0.020)
	assert(stamp.origin.is_equal_approx(Vector3(8.3, 0.020, 7.475)))
	assert(stamp.basis.z.normalized().is_equal_approx(Vector3.UP))
	assert(is_equal_approx(stamp.basis.x.length(), 3.02) and is_equal_approx(stamp.basis.y.length(), 1.78))
	var old: bool = store.contact_shadows_enabled
	store.set_contact_shadows_enabled(false)
	assert(not shadows.visible)
	store.set_contact_shadows_enabled(true)
	assert(shadows.visible)
	store.set_contact_shadows_enabled(old)
	var lamps: MultiMeshInstance3D = store.geometry.get_node("RecessedFluorescentDiffusers")
	var pools: MultiMeshInstance3D = store.geometry.get_node("BakedFluorescentPools")
	assert(lamps.multimesh.instance_count == pools.multimesh.instance_count and lamps.multimesh.instance_count >= 10)
	assert(lamps.multimesh.mesh.material.albedo_texture != null)
	assert(lamps.multimesh.mesh.material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	# Preserve a bounded number of real lights even for huge stores.
	assert(store.geometry.find_children("*", "Light3D", true, false).size() == 1)
	assert(store.geometry.find_children("PaintedWallFinish*", "MeshInstance3D", true, false).size() == 5)
	var art: Array = store.geometry.find_children("PeriodDecor_*", "MeshInstance3D", true, false)
	assert(art.size() == 4)
	assert(store.geometry.find_children("ReturnedTapeProp_*", "MeshInstance3D", true, false).size() == 3)
	var distinct := {}
	for sign in art:
		distinct[sign.mesh.material.albedo_texture] = true
	assert(distinct.size() == 4)
	var body: StandardMaterial3D = store.cases[0].material_override
	var cover: StandardMaterial3D = store.covers[0].material_override
	assert(body.roughness < 0.4 and body.metallic == 0.0)
	assert(cover.detail_enabled and cover.detail_mask != null)
	assert(cover.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	assert(cover.detail_mask == store.covers[1].material_override.detail_mask, "Cover finish must use a shared texture")
	var mask := cover.detail_mask.get_image()
	assert(mask.get_pixel(64, 32).r < 0.01 and mask.get_pixel(0, 0).r < 0.15)
