extends SceneTree

const FullStore = preload("res://scripts/full_store.gd")
const DeviceSettings = preload("res://scripts/device_settings.gd")
const SettingsPanel = preload("res://scripts/settings_panel.gd")

func _initialize() -> void:
	call_deferred("_check")

func _assert_unique_posters(store: Node, expected: int) -> void:
	var identities := {}
	var artwork := {}
	for slot in store.featured_posters:
		if slot["material"].albedo_texture == null:
			continue
		var id: String = store._poster_identity(slot["item"])
		var path: String = slot["item"]["thumb"]
		assert(not identities.has(id) and not artwork.has(path), "A movie poster is repeated")
		identities[id] = true
		artwork[path] = true
	assert(identities.size() == expected)

func _check_sign_rasterization() -> void:
	# Importing an SVG can succeed even when malformed path coordinates make
	# glyphs stretch into the margins. Check Godot's actual decoded pixels.
	var samples := {
		"video_club": [Vector2i(100, 50), Color("222c60")],
		"neighborhood": [Vector2i(115, 55), Color("3e1a73")],
		"movie_night": [Vector2i(110, 145), Color("65236a")],
		"rewind": [Vector2i(115, 210), Color("124959")],
	}
	for name in samples:
		var image := Image.new()
		var asset := FileAccess.get_file_as_bytes("res://assets/entrance_%s.svg" % name)
		assert(image.load_svg_from_buffer(asset) == OK and not image.is_empty(), "Lobby sign failed to decode: " + name)
		var point: Vector2i = samples[name][0]
		var color: Color = samples[name][1]
		assert(image.get_pixelv(point).is_equal_approx(color), "Lobby lettering leaks into the margin: " + name)

func _check() -> void:
	_check_sign_rasterization()
	var settings_path := "user://test_neighborhood_preferences.cfg"
	DirAccess.remove_absolute(settings_path)
	assert(DeviceSettings.load_preferences(settings_path)["departments"] == "genres only")
	var resolution: int = DeviceSettings.load_preferences(settings_path)["cover_resolution"]
	assert(resolution == DeviceSettings.AUTO_SHELF_RESOLUTION)
	for model in ["AFTKA", "aftkm", "AFTGAZL", "AFTHA78451"]:
		assert(DeviceSettings.shelf_resolution(resolution, "Android", model) == 128)
	assert(not DeviceSettings.is_fire_tv_stick("Android", "AFTGAZL"), "Cube should not inherit Stick worker limits")
	assert(DeviceSettings.shelf_resolution(resolution, "Android", "SHIELD Android TV") == 192)
	assert(DeviceSettings.shelf_resolution(resolution, "Android", "Pixel 8") == 192)
	assert(DeviceSettings.shelf_resolution(resolution, "Linux", "AFTKA") == 192)
	assert(DeviceSettings.shelf_resolution(140, "Android", "AFTKA") == 140)
	assert(DeviceSettings.save_preferences({"cover_resolution": 128}, settings_path) == OK)
	assert(DeviceSettings.load_preferences(settings_path)["cover_resolution"] == 128)
	DirAccess.remove_absolute(settings_path)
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
	assert(settings.choices["cover_resolution"].text.begins_with("Device default (%d px)" % DeviceSettings.shelf_resolution(resolution)))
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
	var ticket := preload("res://assets/retro_rentals_ticket.png")
	var ticket_image := ticket.get_image()
	assert(ticket_image.get_pixel(2, ticket_image.get_height() / 2).a == 0.0, "The ticket notch must be transparent")
	for id in ["Entrance", "Checkout", "OverheadLeft", "OverheadRight", "search_front", "search_back", "continue_front", "continue_back"]:
		var logo: MeshInstance3D = store.geometry.get_node("TicketLogo_" + id)
		assert(logo.mesh.material.albedo_texture == ticket)
		assert(is_equal_approx(logo.mesh.size.x / logo.mesh.size.y, 2.5), "The ticket logo must not stretch")
	var left_logo: MeshInstance3D = store.geometry.get_node("TicketLogo_OverheadLeft")
	var right_logo: MeshInstance3D = store.geometry.get_node("TicketLogo_OverheadRight")
	var banner: Label3D = store.rental_banner
	assert(left_logo.position.x < banner.position.x and right_logo.position.x > banner.position.x)
	assert(is_equal_approx((left_logo.position.x + right_logo.position.x) * 0.5, banner.position.x))
	assert(is_equal_approx(left_logo.position.y, banner.position.y) and is_equal_approx(right_logo.position.y, banner.position.y))
	for name in ["Retro Rentals", "Shawn's Video Store", "W".repeat(DeviceSettings.BANNER_LIMIT), ""]:
		store.set_banner_text(name)
		assert(left_logo.visible and right_logo.visible and banner.visible, "Both logos and the center text always show")
		assert(banner.text == DeviceSettings.sanitize_banner(name))
		var font: Font = banner.font if banner.font != null else ThemeDB.fallback_font
		var width := (font.get_string_size(banner.text, HORIZONTAL_ALIGNMENT_LEFT, -1, banner.font_size).x + 2.0 * banner.outline_size) * banner.pixel_size * banner.scale.x
		assert(width * 0.5 < right_logo.position.x - right_logo.mesh.size.x * 0.5, "A long banner name must not overlap the ticket logos")
	assert(store.compact_centers.size() == 1, "The small collection should stay in a wire rack")
	assert(store.pool_keys.size() == fixtures.size(), "The remodel must preserve every cover")
	assert(store.rack_count > 3)
	assert(store.geometry.find_child("NeighborhoodEndcaps", true, false).multimesh.instance_count == store.rack_count * 2)
	assert(store.geometry.find_children("NeighborhoodWarmWallWash*", "MeshInstance3D", true, false).size() == 3)
	var endcaps: Array = store.geometry.find_children("MoviePoster_Endcap_*", "MeshInstance3D", true, false)
	assert(endcaps.size() == store.rack_count * 2, "Both ends of every rack require a frame")
	var front_posters: Array = store.geometry.find_children("MoviePoster_Front_*", "MeshInstance3D", true, false)
	var side_posters: Array = store.geometry.find_children("MoviePoster_Side_*", "MeshInstance3D", true, false)
	assert(front_posters.size() == 4 and side_posters.size() == 2)
	for side_poster in side_posters:
		assert(side_poster.mesh.size == front_posters[0].mesh.size)
		assert(is_equal_approx(side_poster.position.y, front_posters[0].position.y))
	var graphics: Array = store.geometry.find_children("RetroLobbyGraphic_*", "MeshInstance3D", true, false)
	var graphic_textures := {}
	assert(graphics.size() == 4)
	for graphic in graphics:
		graphic_textures[graphic.mesh.material.albedo_texture] = true
	assert(graphic_textures.size() == graphics.size(), "Lobby art should not repeat")
	var fired: Array[String] = []
	store.station_requested.connect(func(station: String): fired.append(station))
	for entry in [["search", store.SEARCH_KIOSK_X], ["continue", store.CONTINUE_KIOSK_X]]:
		var kiosk: MeshInstance3D = store.geometry.get_node("InteractiveKiosk_" + str(entry[0]))
		assert(is_equal_approx(kiosk.position.z - store.KIOSK_BASE_DEPTH * 0.5, store.LOBBY_TILE_EDGE_Z))
		assert(store._blocked(kiosk.position), "Moved kiosk has no collision")
		for side in [-1.0, 1.0]:
			store.camera.position = Vector3(float(entry[1]), 3.4, kiosk.position.z + side * 2.7)
			store.camera.rotation = Vector3(0, 0.0 if side > 0.0 else PI, 0)
			store.camera.force_update_transform()
			assert(not store._blocked(store.camera.position), "Both approaches must be walkable")
			store._inspect()
			assert(fired.pop_back() == entry[0], "Remote did not open the podium")
			var screen := Vector3(float(entry[1]), 2.85, kiosk.position.z + side * 0.45)
			store._tap_case(store.camera.unproject_position(screen))
			assert(fired.pop_back() == entry[0], "Touch did not open the podium")
	var poster_count: int = store.featured_posters.size()
	assert(poster_count == endcaps.size() + 8)
	var image := Image.create(4, 6, false, Image.FORMAT_RGB8)
	image.fill(Color.ORANGE)
	var queued: Array = store.queue_feature_rotation(fixtures, 0)
	for path in queued:
		store.set_feature_cover(path, image)
	_assert_unique_posters(store, poster_count)
	var wall_before: Dictionary = store.featured_posters[0]["item"]
	var endcap_before: Dictionary = store.featured_posters[8]["item"]
	queued = store.queue_feature_rotation(fixtures, 1)
	queued.reverse()
	for path in queued:
		store.set_feature_cover(path, image)
		var filled := 0
		for frame in store.featured_posters:
			filled += 1 if frame["material"].albedo_texture != null else 0
		_assert_unique_posters(store, filled)
	_assert_unique_posters(store, poster_count)
	assert(store.featured_posters[0]["item"] != wall_before and store.featured_posters[8]["item"] != endcap_before,
		"Wall and endcap posters must rotate together")
	var small_library := [fixtures[0], fixtures[1],
		{"ratingKey": "shared~1", "title": "Movie 0", "type": "movie", "thumb": "/other/1"},
		{"ratingKey": "shared~2", "title": "Different title", "type": "movie", "thumb": "/fixture/0"}]
	for path in store.queue_feature_rotation(small_library, 0):
		store.set_feature_cover(path, image)
	_assert_unique_posters(store, 2)
	store.camera.position = Vector3(0, 3.4, 15)
	store.camera.rotation = Vector3.ZERO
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
