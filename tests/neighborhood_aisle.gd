extends SceneTree

const FullStore = preload("res://scripts/full_store.gd")
const DeviceSettings = preload("res://scripts/device_settings.gd")
const SettingsPanel = preload("res://scripts/settings_panel.gd")
const RetroTheme = preload("res://scripts/retro_theme.gd")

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

func _assert_settings_focus(settings: Node) -> void:
	for child in settings.find_children("*", "Button", true, false):
		var button := child as Button
		var style := button.get_theme_stylebox("normal") as StyleBoxFlat
		assert(style.bg_color == RetroTheme.color(RetroTheme.GOLD if button.has_focus() and not button.disabled else RetroTheme.PANEL), "Settings button has incorrect focus color: " + button.text)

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
	# All settings and banner keyboard buttons follow actual input focus.
	for focused in [settings.choices["primary_color"], settings.choices["subtitle_position"], settings.apply_button, settings.cancel_button, settings.reset_button, settings.media_library_button]:
		focused.grab_focus()
		_assert_settings_focus(settings)
	settings.set_media_libraries_available(false)
	settings.cancel_button.grab_focus()
	_assert_settings_focus(settings)
	settings.choices["store_banner"].pressed.emit()
	_assert_settings_focus(settings)
	settings.banner_keys[1].grab_focus()
	_assert_settings_focus(settings)
	settings.close_banner_editor()
	_assert_settings_focus(settings)
	print("RETRO_RENTAL_SETTINGS_FOCUS_OK")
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
	var original_count := 0
	for bay in store.bays:
		original_count += bay["items"].size() - bay.get("stock_copies", {}).size()
	assert(original_count == fixtures.size(), "The remodel must preserve every original title")
	assert(store.pool_keys.size() > fixtures.size(), "Empty shelf slots should be stocked")
	assert(store.rack_count > 3)
	assert(store.geometry.find_child("NeighborhoodEndcaps", true, false).multimesh.instance_count == store.rack_count * 2)
	assert(store.geometry.find_children("NeighborhoodWarmWallWash*", "MeshInstance3D", true, false).size() == 3)
	var endcaps: Array = store.geometry.find_children("MoviePoster_Endcap_*", "MeshInstance3D", true, false)
	assert(endcaps.size() == store.rack_count * 2, "Both ends of every rack require a frame")
	var front_posters: Array = store.geometry.find_children("MoviePoster_Front_*", "MeshInstance3D", true, false)
	var side_posters: Array = store.geometry.find_children("MoviePoster_Side_*", "MeshInstance3D", true, false)
	assert(front_posters.size() == 4 and side_posters.size() == 2)
	var rear_posters: Array = store.geometry.find_children("MoviePoster_Rear_*", "MeshInstance3D", true, false)
	assert(rear_posters.size() == 2)
	for rear_poster in rear_posters:
		assert(rear_poster.mesh.size == front_posters[0].mesh.size)
		assert(is_equal_approx(rear_poster.position.y, front_posters[0].position.y))
		assert(is_equal_approx(absf(rear_poster.position.x), store.RACK_X * 1.5))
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
	_assert_podium_sign(store, "search", "find_a_movie")
	_assert_podium_sign(store, "continue", "continue_watching")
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
	assert(store.bays.size() == 2 and store.bays[0]["short_rows"].size() == 4 and store.bays[1]["short_rows"].size() == 4)
	assert(store.bays[1]["items"].size() == 32 and store.bays[1]["stock_copies"].size() == 31)
	assert(store.geometry.find_child("NeighborhoodEndcaps", true, false) == null)
	_check_stocked_shelves(store)
	store.queue_free()
	await process_frame
	print("RETRO_RENTAL_NEIGHBORHOOD_AISLE_OK")
	quit()

func _check_stocked_shelves(store: Node) -> void:
	# One open slot goes to the most highly rated movie (not the first).
	var lineup: Array = [
		{"ratingKey": "a", "title": "A", "audienceRating": 3.0},
		{"ratingKey": "b", "title": "B", "audienceRating": 9.0},
		{"ratingKey": "c", "title": "C", "audienceRating": 5.0}]
	var stock: Dictionary = store._grouped_stock(lineup, lineup, 4, 4)
	assert(stock["items"] == [lineup[0], lineup[1], lineup[1], lineup[2]])
	assert(stock["stock_copies"] == {2: true})
	# Five slots for two movies produce a pair and a triple.
	stock = store._grouped_stock(lineup.slice(0, 2), lineup, 5, 5)
	assert(stock["items"] == [lineup[0], lineup[0], lineup[1], lineup[1], lineup[1]])
	# Exercise every possible occupancy in all three physical shelf layouts,
	# including unused reverse faces (zero original cases).
	var pool: Array = []
	for i in range(40):
		pool.append({"title": "Movie %02d" % i, "ratingKey": str(i), "audienceRating": float(i)})
	for dimensions in [[40, 10], [8, 4], [6, 2], [3, 3]]:
		var capacity: int = dimensions[0]
		var span: int = dimensions[1]
		for count in range(capacity + 1):
			var originals := pool.slice(0, count)
			stock = store._grouped_stock(originals, pool, capacity, span)
			var displayed: Array = stock["items"]
			assert(displayed.size() == capacity)
			var actual_originals: Array = []
			for slot in range(capacity):
				if not stock["stock_copies"].has(slot):
					actual_originals.append(displayed[slot])
					continue
				var start: int = (slot / span) * span
				assert((slot > start and displayed[slot - 1] == displayed[slot]) or
					(slot + 1 < mini(start + span, capacity) and displayed[slot + 1] == displayed[slot]),
					"A duplicate must have a matching adjacent case")
			assert(actual_originals == originals, "Original order or stock tracking changed")

	var sections: Array = []
	var expected := {}
	for entry in [["Drama", 421], ["Rare", 9], ["Noir", 3], ["Cult", 2]]:
		var items: Array = []
		for n in range(entry[1]):
			var key := "%s-%d" % [entry[0], n]
			var item := {"title": key, "ratingKey": key, "thumb": "/stock/" + key}
			items.append(item)
			expected[key] = entry[0]
		sections.append({"title": entry[0], "kind": "genre", "items": items})
	# Without movie type these use exactly the same planner but do not fill.
	store.show_catalog(sections)
	var baseline_racks: Array = store.rack_centers.duplicate()
	var baseline_compact: Array = store.compact_centers.duplicate()
	var baseline_rows: int = store.rack_rows
	var baseline_walls: int = store.bays.filter(func(bay): return bay["wall"]).size()
	for section in sections:
		for item in section["items"]:
			item["type"] = "movie"
	store.show_catalog(sections)
	assert(store.rack_centers == baseline_racks and store.compact_centers == baseline_compact and store.rack_rows == baseline_rows)
	assert(store.bays.filter(func(bay): return bay["wall"]).size() == baseline_walls, "Stocking added physical shelves")
	var real_keys := {}
	var stock_keys := {}
	var faces := {}
	var shared_copies := 0
	for bay_index in range(store.bays.size()):
		var bay: Dictionary = store.bays[bay_index]
		var capacity: int = store.COMPACT_TIERS * store._bay_columns(bay_index) if bay["compact"] else store._bay_capacity(bay)
		assert(bay["items"].size() == capacity, "Unstocked movie shelf")
		if not bay["wall"] and not bay["compact"]:
			faces[bay["origin"]] = int(faces.get(bay["origin"], 0)) + 1
		for slot in range(capacity):
			var item: Dictionary = bay["items"][slot]
			var key: String = item["ratingKey"]
			assert(expected[key] == store._department_for_slot(bay_index, slot), "Movie crossed department boundary")
			var display_key: int = bay_index * store.SLOTS_PER_BAY + slot
			assert(store.cover_indices.has(display_key))
			if store._is_stock_copy(bay_index, slot):
				var columns: int = store._bay_columns(bay_index)
				var span: int = store.COMPACT_TIERS if bay["compact"] and columns == 1 else columns
				if bay.has("short_rows"):
					span = store.SHARED_ROW_LIMIT / 2
				var segment_start: int = (slot / span) * span
				var neighbor := false
				for adjacent in [slot - 1, slot + 1]:
					if adjacent >= segment_start and adjacent < segment_start + span and adjacent < capacity:
						if bay["items"][adjacent]["ratingKey"] == key:
							neighbor = true
				assert(neighbor, "Stock copy has no adjacent matching case")
				stock_keys[key] = display_key
				if bay.has("short_rows"):
					shared_copies += 1
			else:
				assert(not real_keys.has(key))
				real_keys[key] = display_key
	assert(real_keys.size() == expected.size() and shared_copies > 0 and not stock_keys.is_empty())
	for origin in baseline_racks:
		assert(faces[origin] == 2, "Existing rack has an unstocked reverse face")
	for key in stock_keys:
		var target: Dictionary = store.find_shelf(key)
		assert(target["bay"] * store.SLOTS_PER_BAY + target["slot"] == real_keys[key], "Guide to selected a stock copy instead of original")
	# Every copy opens the same underlying movie and shares the decoded texture.
	var key: String = stock_keys.keys()[0]
	var original_key: int = real_keys[key]
	var copy_key: int = stock_keys[key]
	var image := Image.create(16, 24, false, Image.FORMAT_RGB8)
	image.fill(Color.SALMON)
	store.set_cover(original_key, image)
	store.set_cover(copy_key, image)
	assert(store.covers[store.cover_indices[original_key]].material_override.albedo_texture == store.covers[store.cover_indices[copy_key]].material_override.albedo_texture)
	var inspected: Array = []
	var on_inspect := func(item): inspected.append(item)
	store.inspect_requested.connect(on_inspect)
	var bay_index: int = copy_key / store.SLOTS_PER_BAY
	var slot: int = copy_key % store.SLOTS_PER_BAY
	var pos: Vector3 = store._case_position(bay_index, slot)
	var basis := Basis(Vector3.UP, float(store.bays[bay_index]["yaw"]))
	store.camera.position = pos + basis.z * 2.5
	store.camera.look_at(pos)
	store.camera.force_update_transform()
	store._tap_case(store.camera.unproject_position(pos + basis.z * 0.085))
	assert(inspected.size() == 1 and inspected[0]["ratingKey"] == key, "Touch did not open duplicate movie")
	store.browsing = true
	store.selected_bay = bay_index
	store.selected_slot = slot
	store._inspect()
	assert(inspected.size() == 2 and inspected[1]["ratingKey"] == key, "Remote did not open duplicate movie")
	store.inspect_requested.disconnect(on_inspect)
	store.go_back()
	for section in sections:
		assert(section["items"].size() in [421, 9, 3, 2], "Source catalog was changed")
	print("RETRO_RENTAL_FULL_MOVIE_SHELVES_OK")


func _assert_podium_sign(store: Node, station: String, id: String) -> void:
	var counter: MeshInstance3D = store.geometry.get_node("InteractiveKioskCounter_" + station)
	var backing: MeshInstance3D = store.geometry.get_node("SignBacking_" + id)
	assert(is_equal_approx(backing.position.x, counter.position.x))
	assert(backing.mesh.get_aabb().size.x < counter.mesh.get_aabb().size.x)
	for edge in ["Top", "Bottom"]:
		var trim: MeshInstance3D = store.geometry.get_node("SignTrim" + edge + "_" + id)
		assert(is_equal_approx(trim.mesh.get_aabb().size.x, counter.mesh.get_aabb().size.x), "Sign overhangs podium")
	for side in ["Front", "Back"]:
		var label: Label3D = store.geometry.get_node("Sign" + side + "_" + id)
		var width := (ThemeDB.fallback_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x + 2.0 * label.outline_size) * label.pixel_size * label.scale.x
		assert(width <= backing.mesh.get_aabb().size.x - 0.15, "Podium text clips its sign")
