extends SceneTree

const DeviceSettings = preload("res://scripts/device_settings.gd")
const WireRackMesh = preload("res://scripts/wire_rack_mesh.gd")
const Designs = preload("res://scripts/storefront_design.gd")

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
	for i in range(320):
		items.append({"title": "Movie %03d" % i, "ratingKey": str(i), "type": "movie", "thumb": "/fixture/%d" % i})
	app.full_sections = [{"title": "DRAMA", "kind": "genre", "items": items}]
	app.full_store_session = true
	app.main_canvas.hide()
	app._set_original_scene_visible(false)
	var store = app.full_store
	store.show_catalog(app.full_sections)
	assert(store.rack_count > 0)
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
		assert(batch.multimesh.mesh == WireRackMesh.face(store.fixture_detail))
		assert(batch.multimesh.instance_count <= 12)
		faces += batch.multimesh.instance_count
	var walls := 0
	for bay in store.bays:
		if bay["wall"] and not bay["compact"]:
			walls += 1
	assert(faces == store.rack_count * 2 + walls, "Every wall and freestanding face must be built")
	var bounds := WireRackMesh.face(store.fixture_detail).get_aabb()
	assert(bounds.position.y >= -0.01 and bounds.end.z < 1.65 and bounds.size.x < 11.0, "Rack exceeds reserved collision footprint")
	# Check there is real air between wires by intersecting the actual mesh
	# at a point in a grid cell, away from a basket. No continuous rear board.
	var mesh := WireRackMesh.face(store.fixture_detail)
	var faces_array := mesh.get_faces()
	var holes := 0
	var hits := 0
	for sample in range(25):
		var px := -2.3 + float(sample) * 0.19
		var hit := false
		for i in range(0, faces_array.size(), 3):
			if Geometry3D.segment_intersects_triangle(Vector3(px, 4.65, 0.0), Vector3(px, 4.65, 1.5), faces_array[i], faces_array[i + 1], faces_array[i + 2]) != null:
				hit = true
				break
		if hit:
			hits += 1
		else:
			holes += 1
	assert(holes > 12 and hits > 0, "Grid needs visible openings and real rod surfaces")
