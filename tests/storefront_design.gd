extends SceneTree

const DeviceSettings = preload("res://scripts/device_settings.gd")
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
		assert((store.geometry.get_node_or_null("V2ShelfBasketRails") != null) == (design != "neighborhood"))
		assert((store.geometry.get_node_or_null("V2Glazing_12") != null) == (design != "neighborhood"))
		assert(DeviceSettings.load_preferences(path)["storefront"] == design)
	var balanced: MultiMeshInstance3D = store.geometry.get_node("V2ShelfBasketWires")
	var balanced_count := balanced.multimesh.instance_count
	app._open_settings()
	app.settings_panel.choices["graphics"].pressed.emit()
	app.settings_panel.apply_button.pressed.emit()
	assert(store.fixture_detail == "quality")
	assert(store.geometry.get_node("V2ShelfBasketWires").multimesh.instance_count > balanced_count)
	app._open_settings()
	app.settings_panel.choices["graphics"].pressed.emit()
	app.settings_panel.apply_button.pressed.emit()
	assert(store.fixture_detail == "performance")
	assert(store.geometry.get_node_or_null("V2ShelfBasketWires") == null)
	assert(store.geometry.get_node_or_null("V2ShelfBasketRails") != null)
	app._open_settings()
	app.settings_panel.reset_button.pressed.emit()
	app.settings_panel.apply_button.pressed.emit()
	assert(app.device_preferences["storefront"] == "neighborhood")
	DirAccess.remove_absolute(path)
	app.queue_free()
	await process_frame
	print("RETRO_RENTAL_STOREFRONT_DESIGN_OK")
	quit()
