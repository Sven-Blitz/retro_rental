extends SceneTree

const FullStore = preload("res://scripts/full_store.gd")
const DeviceSettings = preload("res://scripts/device_settings.gd")
const SettingsPanel = preload("res://scripts/settings_panel.gd")

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var settings_path := "user://test_neighborhood_preferences.cfg"
	DirAccess.remove_absolute(settings_path)
	assert(DeviceSettings.load_preferences(settings_path)["departments"] == "genres only")
	var legacy := ConfigFile.new()
	legacy.set_value("device", "graphics", "performance")
	assert(legacy.save(settings_path) == OK)
	assert(DeviceSettings.load_preferences(settings_path)["departments"] == "genres only")
	legacy.set_value("device", "departments", "collections and genres")
	assert(legacy.save(settings_path) == OK)
	assert(DeviceSettings.load_preferences(settings_path)["departments"] == "collections and genres")
	var settings := SettingsPanel.new()
	root.add_child(settings)
	settings.open(DeviceSettings.DEFAULTS)
	assert(settings.choices["departments"].text.begins_with("Genres  "))
	settings.choices["departments"].pressed.emit()
	assert(settings.choices["departments"].text.begins_with("Genres & Collections  "))
	settings.queue_free()
	DirAccess.remove_absolute(settings_path)
	var store = FullStore.new()
	root.add_child(store)
	var fixtures: Array = []
	for i in range(744):
		fixtures.append({"title": "Movie %d" % i, "ratingKey": str(i), "type": "movie", "thumb": "/fixture/%d" % i, "addedAt": i})
	store.show_catalog([
		{"title": "Drama", "kind": "genre", "items": fixtures.slice(0, 400)},
		{"title": "Action", "kind": "genre", "items": fixtures.slice(400, 720)},
		{"title": "Staff Favorites", "kind": "collection", "items": fixtures.slice(720, 728)},
		{"title": "Noir", "kind": "genre", "items": fixtures.slice(728, 732)},
		{"title": "Cult", "kind": "collection", "items": fixtures.slice(732, 741)},
		{"title": "Singles", "kind": "genre", "items": fixtures.slice(741, 742)},
		{"title": "Double Feature", "kind": "collection", "items": fixtures.slice(742)},
	])
	assert(store.compact_centers.size() == 1, "The small collection should stay in a wire rack")
	assert(store.pool_keys.size() == fixtures.size(), "The remodel must preserve every cover")
	assert(store.rack_count > 3)
	assert(store.geometry.find_child("NeighborhoodEndcaps", true, false).multimesh.instance_count == store.rack_count * 2)
	assert(store.geometry.find_children("NeighborhoodWarmWallWash*", "MeshInstance3D", true, false).size() == 3)
	var batches: Array = store.geometry.find_children("NeighborhoodEndcapPosters_*", "MultiMeshInstance3D", true, false)
	var poster_count := 0
	assert(batches.size() <= store.featured_posters.size())
	for batch in batches:
		poster_count += batch.multimesh.instance_count
		var slot: int = int(str(batch.name).get_slice("_", 1))
		assert(batch.multimesh.mesh.surface_get_material(0) == store.featured_posters[slot]["material"], "Endcaps must share the exact rotating wall material")
	assert(poster_count == store.rack_count * 2, "Both ends of every rack require a poster")
	var original_texture: Texture2D = store.featured_posters[0]["material"].albedo_texture
	var queued: Array = store.queue_feature_rotation(fixtures, 0)
	assert(queued.size() <= store.featured_posters.size() + store.lobby_displays.size(), "Endcaps must not add downloads")
	for path in queued:
		var image := Image.create(4, 6, false, Image.FORMAT_RGB8)
		image.fill(Color.ORANGE)
		store.set_feature_cover(path, image)
	var first_rotation: Texture2D = store.featured_posters[0]["material"].albedo_texture
	assert(first_rotation != original_texture)
	for path in store.queue_feature_rotation(fixtures, 1):
		var image := Image.create(4, 6, false, Image.FORMAT_RGB8)
		image.fill(Color.BLUE)
		store.set_feature_cover(path, image)
	assert(store.featured_posters[0]["material"].albedo_texture != first_rotation, "The next wall rotation must update endcap art too")
	var wall_checked := false
	var rack_checked := false
	for bay in range(store.bays.size()):
		var data: Dictionary = store.bays[bay]
		if data["compact"] or (wall_checked and data["wall"]) or (rack_checked and not data["wall"]):
			continue
		var spot: Vector3 = store._bay_spot(bay)
		assert(not store._blocked(spot))
		assert(not store._calculate_route(spot).is_empty(), "Shelf guidance must reach the remodeled aisle")
		store.camera.position = Vector3(spot.x, 3.4, spot.z)
		store.camera.rotation = Vector3(0.0, float(data["yaw"]), 0.0)
		store._inspect()
		assert(store.browsing and store.selected_bay == bay, "Remote must select the styled shelf")
		store.go_back()
		wall_checked = wall_checked or data["wall"]
		rack_checked = rack_checked or not data["wall"]
	assert(wall_checked and rack_checked)
	var shared := int(store.find_shelf("720")["bay"])
	assert(int(store.find_shelf("728")["bay"]) == shared)
	assert(int(store.find_shelf("741")["bay"]) == shared and int(store.find_shelf("742")["bay"]) == shared)
	assert(store.bays[shared]["short_rows"].size() == 4)
	var origin: Vector3 = store.bays[shared]["origin"]
	var yaw: float = store.bays[shared]["yaw"]
	var basis := Basis(Vector3.UP, yaw)
	for row in range(4):
		var label: Label3D = store.geometry.get_node("SharedRowSign_%d_%d" % [shared, row])
		var label_local := basis.inverse() * (label.position - origin)
		assert(is_zero_approx(label_local.x), "Every group label must be centered")
	assert(store.find_departments("noir") == ["Noir"])
	assert(store.guide_to(store.find_department("Noir")), "Search should guide to the shared shelf")
	store.clear_route()
	store.camera.position = store._bay_spot(shared) + Vector3.UP * 3.4
	var target: Vector3 = store._case_position(shared, 3)
	store.camera.look_at(target)
	store.camera.force_update_transform()
	var touch: Dictionary = store._touch_target(store.camera.unproject_position(target + basis.z * 0.085))
	assert(touch.get("bay") == shared and touch.get("slot") == 3)
	var label_point := origin + basis * Vector3(0, target.y, 0.95)
	assert(store._touch_target(store.camera.unproject_position(label_point)).is_empty(), "A centered sign must not act like a case")
	store._inspect()
	assert(store.browsing and store.selected_bay == shared and store.selected_slot == 3)
	store._horizontal(1)
	assert(store.selected_slot == 4, "Remote must cross the label to the next case")
	store._vertical(1)
	assert(store._department_for_slot(shared, store.selected_slot) == "Noir")
	store.go_back()
	var overflow: Array = []
	for group in range(5):
		overflow.append({"title": "Tiny %d" % group, "kind": "collection", "items": [fixtures[group]]})
	store.show_catalog(overflow)
	assert(store.compact_centers.is_empty())
	assert(store.bays.size() == 2 and store.bays[0]["short_rows"].size() == 4 and store.bays[1]["short_rows"].size() == 1)
	assert(store.geometry.find_child("NeighborhoodEndcaps", true, false) == null)
	store.queue_free()
	await process_frame
	print("RETRO_RENTAL_NEIGHBORHOOD_AISLE_OK")
	quit()
