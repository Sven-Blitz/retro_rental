extends SceneTree

const Stage := preload("res://quest/launch.gd")
const Graphics := preload("res://quest/graphics.gd")
const Plex := preload("res://scripts/plex_service.gd")
const FullStore := preload("res://scripts/full_store.gd")

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var centered := Stage.panel_hit(Transform3D.IDENTITY, Vector3(0, 0, 2), Vector3.FORWARD)
	assert(centered.get("pixel") == Vector2(640, 360), "Controller misses center of the shared app")
	var angled := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5, 2, -3))
	var world := angled * Vector3(0.7, 0.39375, 3.0)
	var hit := Stage.panel_hit(angled, world, -angled.basis.z)
	assert(Vector2(hit.get("pixel", Vector2.ZERO)).is_equal_approx(Vector2(960, 180)), "Rotated panel coordinates are incorrect")
	assert(Stage.panel_hit(Transform3D.IDENTITY, Vector3(0, 0, -2), Vector3.BACK).is_empty(), "Do not click the panel through the back")
	assert(Stage.panel_hit(Transform3D.IDENTITY, Vector3(4, 0, 2), Vector3.FORWARD).is_empty(), "Do not click outside app bounds")

	assert(is_equal_approx(Stage.eye_lift(3.15) + 3.15, 6.30), "Eye height should roughly double")
	assert(is_equal_approx(Stage.eye_lift(3.9) + 3.9, Stage.MAX_SPAWN_EYE_Y), "Tall players need ceiling clearance")
	assert(is_equal_approx(Stage.eye_lift(0.0), 6.4), "A local tracking origin still needs a usable eye level")
	assert(is_equal_approx(Stage.view_yaw(Vector3.LEFT, 0.0), PI * 0.5), "Walking must follow the headset yaw")
	assert(is_equal_approx(Stage.view_yaw(Vector3.UP, 0.5), 0.5), "Looking straight up should not disrupt walking heading")

	var store = FullStore.new()
	root.add_child(store)
	var movie := {"ratingKey": "quest-test", "title": "Quest Test", "type": "movie"}
	store.show_catalog([{"title": "Test", "items": [movie]}])
	var slot: Vector3 = store._case_position(0, 0)
	var outward := Basis(Vector3.UP, float(store.bays[0]["yaw"])).z
	var picked: Dictionary = store.ray_target(slot + outward * 2.0, -outward)
	assert(picked.get("item", {}).get("ratingKey") == "quest-test", "Controller ray must use the shared store's title metadata")
	var emitted: Array = []
	store.inspect_requested.connect(func(item: Dictionary): emitted.append(item))
	store.select_ray(slot + outward * 2.0, -outward)
	assert(emitted == [movie], "Controller selection did not use the shared detail signal")
	assert(store._is_stock_copy(0, 1), "The case next to the original must be a stock copy")
	var copy_slot: Vector3 = store._case_position(0, 1)
	var copy_hit: Dictionary = store.ray_target(copy_slot + outward * 2.0, -outward)
	assert(copy_hit.get("slot") == 1 and copy_hit.get("item", {}) == movie, "Controller ray must target the neighboring duplicate")
	store.select_ray(copy_slot + outward * 2.0, -outward)
	assert(emitted == [movie, movie], "A duplicate must use the original movie detail signal")
	var book := {"ratingKey": "quest-book", "title": "Quest Book", "type": "album", "_library_type":"audiobook"}
	store.show_catalog([{"title": "BOOKS ON TAPE", "items": [book], "kind":"audiobook"}])
	var book_slot: Vector3 = store._case_position(0, 0)
	var book_ray := Basis(Vector3.UP, float(store.bays[0]["yaw"])).z
	assert(store.ray_target(book_slot + book_ray * 2.0, -book_ray).get("item", {}) == book, "Controller must target the square audiobook cases")
	store.queue_free()
	_check_direct_entry(movie)
	await _check_graphics()
	print("RETRO_RENTAL_QUEST_SMOKE_OK")
	quit()


func _check_direct_entry(movie: Dictionary) -> void:
	# Exercise the same scene/script and shared store UI; inject only the pose and
	# catalog, which normally require a headset and a linked Plex account.
	var stage := SimulatedStage.new()
	root.add_child(stage)
	assert(stage.app.quest_direct_store and stage.panel.visible)
	stage.head.position = Vector3(0.22, 3.15, 0.08)
	stage._sync_view(true)
	assert(not stage.immersive and stage.panel.visible, "Setup and loading should stay on the panel")
	stage.app.beta_libraries = [{"key":"1", "title":"Movies", "type":"movie"}, {"key":"2", "title":"Books", "type":"artist"}]
	stage.app.library_modes = {"1":"movie", "2":"audiobook"}
	stage.app._render_library_selection()
	assert(stage.app.plex_actions.visible and stage.app.library_submit.visible and not stage.app.library_submit.disabled)
	assert(stage.app.library_rows.size() == 2 and stage.app.library_rows[0].get_node(stage.app.library_rows[0].focus_neighbor_right) == stage.app.library_submit)
	stage._sync_view(true)
	assert(stage.panel.visible and not stage.immersive, "Library selection stays on the Quest panel")
	stage.simulate_right_active = true
	stage.app.library_picker_origin = "manage"
	stage._right_button("by_button")
	assert(stage.app.plex_screen == "beta_manage" and stage.app.plex_panel.visible, "B must navigate back from library selection")
	stage.simulate_right_active = false
	stage.app.plex_panel.hide()
	stage.app._clear_plex_list()
	var shared_store: Node3D = stage.app.full_store
	shared_store.show_catalog([{"title": "Test", "items": [movie]}])
	stage.app._open_store_overview()
	assert(not stage.app.store_overview.visible and shared_store.interaction_enabled, "Quest must skip the welcome step")
	stage._sync_view(false)
	assert(not stage.immersive, "Do not switch views while the runtime is not visible")
	stage._sync_view(true)
	assert(stage.immersive and not stage.panel.visible, "Ready store should enter VR without a button")
	assert(is_equal_approx(stage.head.global_position.y, 6.3), "The standing height was not raised")
	var pivot: Vector3 = stage.head.global_position
	stage._snap_turn(30.0)
	assert(pivot.is_equal_approx(stage.head.global_position), "Snap turning must not move the player's head")
	var snap_yaw: float = stage.origin.rotation.y
	stage.head.rotation.y += 0.3
	stage._move_in_store(0.0)
	assert(is_equal_approx(shared_store.camera.rotation.y, Stage.view_yaw(-stage.head.global_basis.z, 0.0)))
	assert(is_equal_approx(stage.origin.rotation.y, snap_yaw), "Head tracking must not write back to the rig")
	stage._draw_pointer(2.0, true)
	assert(stage.beam.visible and stage.dot.visible and stage.pointer_ink.albedo_color == Stage.POINTER_HIT)
	assert(stage.dot.global_position.is_equal_approx(stage.right.to_global(Vector3(0, 0, -1.965))))
	stage._draw_pointer(1.1, false)
	assert(stage.beam.visible and not stage.dot.visible and stage.pointer_ink.albedo_color == Stage.POINTER_IDLE)
	shared_store.pause_room()
	stage._sync_view(true)
	assert(not stage.immersive and stage.panel.visible, "Details need the shared app panel")
	shared_store.resume_room()
	stage._sync_view(true)
	assert(stage.immersive and is_equal_approx(stage.origin.rotation.y, snap_yaw), "Closing details must return to walking without resetting the view")
	# Exercise production button handling with a simulated active controller.
	stage.simulate_right_active = true
	stage.app.full_store_session = true
	var case_pos: Vector3 = shared_store._case_position(0, 0)
	var facing := Basis(Vector3.UP, float(shared_store.bays[0]["yaw"])).z
	stage.right.global_position = case_pos + facing * 2.0
	stage.right.look_at(case_pos)
	for action in ["ax_button", "trigger_click"]:
		stage._right_button(action)
		assert(stage.app.plex_panel.visible and stage.app.plex_screen == "store_detail", "A and trigger must both select the aimed case")
		stage._sync_view(true)
		assert(stage.panel.visible and not stage.immersive)
		stage._right_button("by_button")
		assert(not stage.app.plex_panel.visible and shared_store.active, "B must leave title details and return to the store")
		stage._sync_view(true)
		assert(stage.immersive and is_equal_approx(stage.origin.rotation.y, snap_yaw))
	stage.app._open_settings()
	stage._sync_view(true)
	assert(stage.app.settings_panel.visible and not stage.immersive)
	stage._right_button("by_button")
	assert(not stage.app.settings_panel.visible and shared_store.interaction_enabled, "B must close settings")
	stage._sync_view(true)
	assert(stage.immersive)
	# Use the headset's actual shared menu and preserve its separate graphics
	# configuration while changing all four storefronts.
	stage.app.settings_path = "user://quest-storefront-smoke.cfg"
	stage.app.full_sections = [{"title": "Test", "items": [movie]}]
	assert(shared_store.fixture_detail == "quality")
	var old_revision: int = shared_store.catalog_revision
	for design in ["superstore", "retro neon", "millennium", "neighborhood"]:
		stage.app._open_settings()
		stage._sync_view(true)
		assert(stage.app.settings_panel.visible and not stage.immersive)
		stage.app.settings_panel.draft["storefront"] = design
		stage.app.settings_panel.apply_button.pressed.emit()
		stage._sync_view(true)
		assert(stage.immersive and shared_store.storefront == design and shared_store.fixture_detail == "quality")
		assert(shared_store.catalog_revision > old_revision)
		old_revision = shared_store.catalog_revision
	DirAccess.remove_absolute(stage.app.settings_path)
	assert(shared_store.guide_to(shared_store.find_shelf(str(movie["ratingKey"]))))
	assert(shared_store.route_mesh.mesh.get_surface_count() == 2 and shared_store.route_mesh.mesh.get_aabb().position.y > 0.8)
	assert(shared_store.route_goal_marker.position.y > 1.5)
	stage._right_button("by_button")
	assert(stage.immersive and shared_store.route_target.is_empty(), "B must clear a floating route before opening the panel")
	stage._right_button("by_button")
	assert(stage.manual_panel and stage.panel.visible and not stage.immersive, "B must still open the panel when walking")
	stage.right.global_position = stage.panel.global_position + stage.panel.global_basis.z * 2.0
	stage.right.look_at(stage.panel.global_position)
	stage._right_button("ax_button")
	stage._right_button("trigger_click")
	assert(stage.panel_clicks.size() == 2 and stage.panel_clicks[0].is_equal_approx(Vector2(640, 360)) and stage.panel_clicks[1].is_equal_approx(stage.panel_clicks[0]), "A and trigger must click the same panel pixel")
	stage._right_button("by_button")
	assert(stage.immersive and not stage.panel.visible, "B must return from the manually opened panel")
	# Exercise the new actual Quest geometry with enough movies for multiple
	# interior rows, not just the previous single wall-only headset fixture.
	var large_catalog: Array = []
	for i in range(650):
		large_catalog.append({"title": "Quest Movie %d" % i, "ratingKey": "large-%d" % i, "type": "movie"})
	shared_store.show_catalog([{"title": "DRAMA", "kind": "genre", "items": large_catalog}])
	assert(shared_store.quest_graphics and shared_store.rack_rows >= 2 and shared_store.rack_count > 0)
	var rows: Array[float] = []
	for center in shared_store.rack_centers:
		if not rows.has(center.z):
			rows.append(center.z)
	rows.sort()
	assert(rows.size() >= 2 and is_equal_approx(rows[-1], shared_store.RACK_START_Z))
	for index in range(1, rows.size()):
		assert(is_equal_approx(rows[index] - rows[index - 1], shared_store.RACK_Z))
	var tiers := {}
	for batch in shared_store.rack_face_batches:
		tiers[int(batch.get_meta("tiers"))] = true
	assert(tiers.has(3) and tiers.has(4))
	assert(shared_store.guide_to(shared_store.find_shelf("large-649")))
	assert(shared_store.route_mesh.mesh.get_surface_count() == 2)
	stage.queue_free()

func _check_graphics() -> void:
	assert(Graphics.PRESETS[Graphics.DEFAULT_PRESET]["msaa"] == Viewport.MSAA_4X)
	assert(is_equal_approx(Graphics.PRESETS[Graphics.DEFAULT_PRESET]["scale"], 1.2))
	assert(Graphics.PRESETS[Graphics.DEFAULT_PRESET]["aniso"] == Viewport.ANISOTROPY_16X)
	var chamfer := FullStore._chamfer_box(Vector3(10.8, 0.12, 0.68), 0.025)
	assert(chamfer.get_aabb().size.is_equal_approx(Vector3(10.8, 0.12, 0.68)))
	var vertices: PackedVector3Array = chamfer.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = chamfer.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	assert(vertices.size() == 132 and normals.size() == 132)
	for n in range(0, vertices.size(), 3):
		assert((vertices[n+1]-vertices[n]).cross(vertices[n+2]-vertices[n]).dot(normals[n]) < 0.0)
	var stage := SimulatedStage.new()
	root.add_child(stage)
	var store: Node = stage.app.full_store
	var plex: Node = stage.app.plex
	assert(store.quest_graphics and plex.quest_artwork and plex.cache.quest_artwork)
	# Isolate cache files and ensure old artwork can coexist with new tiers.
	plex.cache.directory = "user://quest_graphics_test_metadata"
	plex.cache.poster_directory = "user://quest_graphics_test_posters"
	plex.cache.configure("quest_graphics_test")
	plex.cache.clear_scope()
	plex.set_offline(true)
	var path := "/library/metadata/72/thumb/1"
	var movie := {"ratingKey":"72","title":"Graphics test","type":"movie","thumb":path}
	var old := Image.create(128, 192, false, Image.FORMAT_RGB8)
	var base := Image.create(512, 768, false, Image.FORMAT_RGB8)
	var close := Image.create(768, 1152, false, Image.FORMAT_RGB8)
	var detail := Image.create(1024, 1536, false, Image.FORMAT_RGB8)
	for size in [[0, old], [512, base], [768, close], [1024, detail]]:
		var key: String = path if size[0] == 0 else Plex.quest_poster_key(path, size[0])
		assert(plex.cache.put_entry(key, "poster", size[1].save_png_to_buffer()))
	assert(plex.cache.retain_artwork({path: "cover"}) == 0)
	store.show_catalog([{"title":"Test", "items":[movie]}])
	store.set_cover(0, base)
	store.set_cover(1, base)
	var mat: StandardMaterial3D = store.covers[store.cover_indices[0]].material_override
	var duplicate_mat: StandardMaterial3D = store.covers[store.cover_indices[1]].material_override
	var far_texture := mat.albedo_texture
	assert(duplicate_mat.albedo_texture == far_texture, "Stock copies must share the fallback texture")
	assert(far_texture.get_height() == 192)
	var eye: Vector3 = store.covers[store.cover_indices[0]].global_position + Vector3(0, 0, 2)
	stage.graphics.update(1.0, eye, Graphics.DEFAULT_PRESET)
	for step in range(200):
		await process_frame
		if stage.graphics.pending_path.is_empty():
			stage.graphics.update(1.0, eye, Graphics.DEFAULT_PRESET)
		if mat.albedo_texture.get_height() >= 1152:
			break
		OS.delay_msec(5)
	assert(mat.albedo_texture.get_width() == 768 and mat.albedo_texture.get_height() == 1152, "Close artwork must bypass old 600px decode cap")
	assert(stage.graphics.resident.size() <= 32)
	assert(duplicate_mat.albedo_texture == mat.albedo_texture, "Adjacent copies must share the streamed high-resolution texture")
	stage.graphics.update(1.0, eye + Vector3(50, 0, 0), Graphics.DEFAULT_PRESET)
	assert(mat.albedo_texture == far_texture and duplicate_mat.albedo_texture == far_texture and stage.graphics.resident.is_empty(), "Distant stock copies must release upgraded GPU texture")
	var decoded: Array = []
	plex.poster_ready.connect(func(_id, image): decoded.append(image))
	plex.load_poster(path, 100, 1024)
	for step in range(200):
		await process_frame
		if not decoded.is_empty(): break
		OS.delay_msec(5)
	assert(not decoded.is_empty() and decoded[0].get_width() == 1024 and decoded[0].get_height() == 1536)
	plex.cache.clear_scope()
	stage.queue_free()


class SimulatedStage extends "res://quest/launch.gd":
	var simulate_right_active := false
	var panel_clicks: Array[Vector2] = []

	func _right_controller_active() -> bool:
		return simulate_right_active

	func _click_panel(pixel: Vector2, _mouse_button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
		panel_clicks.append(pixel)

	func _ready() -> void:
		_build_stage(false)
		set_process(false)
