extends Node3D
const StorefrontDesign = preload("res://scripts/storefront_design.gd")
const RetroTheme = preload("res://scripts/retro_theme.gd")
const DeviceSettings = preload("res://scripts/device_settings.gd")
const RentalQueue = preload("res://scripts/rental_queue.gd")
const StoreDirectory = preload("res://scripts/store_directory.gd")
const DemoCatalog = preload("res://scripts/demo_catalog.gd")
var demo_mode := false
var demo_button: Button
const DIRECTORY_PAGE_SIZE := 12
var rental_keys: Array[String] = []
var rental_scope := ""
var rental_path := RentalQueue.PATH
var phase3_entry := ""
var phase3_station := ""
var phase3_section := ""
var phase3_query := ""
var phase3_filter := "all"
var phase3_offset := 0
var phase3_keyboard := false
var phase3_search_input: LineEdit
var phase3_continue_request := 0
var settings_panel: CanvasLayer
var store_overview: CanvasLayer
var settings_button: Button
var menu_scrim_gradient: Gradient
var device_preferences: Dictionary = DeviceSettings.DEFAULTS.duplicate()
# AA preview is intentionally session-only; never recovered from disk.
var aa_test_samples := 0
var settings_path := DeviceSettings.PATH
var settings_origin := ""
var store_music: AudioStreamPlayer
var app_in_foreground := true
## Phase 1: native rendering, input and Android packaging baseline.

var full_store: Node3D
var full_logout_button: Button
var beta_continue_button: Button
var beta_manage_button: Button
var beta_items: Dictionary = {}
var beta_neighbors: Dictionary = {}
var beta_libraries: Array = []
var beta_continue_origin := false
const LibrarySelection = preload("res://scripts/library_selection.gd")
var library_modes: Dictionary = {}
var ask_library_selection := false
var library_picker_origin := "setup"
var library_submit: Button
var library_cancel: Button
var library_rows: Array[Button] = []
const BETA_LIBRARY_PATH := "user://retro_rental_libraries.cfg"
var full_sections: Array = []
var store_catalog_items: Array = []
var store_catalog_collections: Array = []
var pending_sections: Array = []
var pending_items: Array = []
var pending_store_update := false
var full_stack: Array = []
var full_queue: Array = []
var full_request_id := -1
var full_request_key := -1
const FULL_POSTER_CONCURRENCY := 50
const DISPLAY_POSTER_CONCURRENCY := 45
const BACKGROUND_POSTER_CONCURRENCY := 8
const MIN_POSTER_CONCURRENCY := 10
const POSTER_RETRY_DELAYS_MS := [1000, 2000, 4000, 8000, 12000]
const PRESSURE_WINDOW_MS := 5000
const RECOVERY_SUCCESS_COUNT := 30
var artwork_concurrency := FULL_POSTER_CONCURRENCY
var retry_queue: Array[Dictionary] = []
var pressure_failures: Array[int] = []
var last_pressure_tick := -PRESSURE_WINDOW_MS
var last_limit_change := -PRESSURE_WINDOW_MS
var network_success_streak := 0
var retry_attempts := 0
var retry_recovered := 0
var artwork_failure_counts: Dictionary = {}
var last_artwork_summary := ""
var full_pump_scheduled := false
var overlay_last_refresh := -1000
var overlay_last_phase := ""
var tv_list_stack: Array[Dictionary] = []
var tv_list_items: Array = []
var tv_list_title := ""
var tv_list_key := ""
var full_workers: Array = []
var full_worker_jobs: Array = []
var full_background: Array[String] = []

# Keep sync and display rotation independent: a slow server should not
# prevent rotating artwork already available in the catalog.
const CATALOG_SYNC_MS := 15 * 60 * 1000
const FEATURE_ROTATE_MS := 8 * 60 * 1000
var catalog_libraries: Array = []
var catalog_sync_at := 0
var catalog_sync_busy := false
var warm_catalog_start := false
var offline_badge: PanelContainer
var offline_probe_at := 0
var offline_probe_busy := false

func _build_offline_badge() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	var positioner := Control.new()
	positioner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(positioner)
	positioner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offline_badge = PanelContainer.new()
	offline_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("241c28")
	style.border_color = Color("cba065")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	offline_badge.add_theme_stylebox_override("panel", style)
	positioner.add_child(offline_badge)
	offline_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offline_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offline_badge.offset_right = -18
	offline_badge.offset_left = -18
	offline_badge.offset_top = 12
	offline_badge.offset_bottom = 12
	var label := Label.new()
	label.text = "Offline"
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color("ffe6bf"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	offline_badge.add_child(label)
	offline_badge.hide()

func _offline_changed(active: bool) -> void:
	offline_badge.visible = active
	_cancel_full_workers()
	if is_instance_valid(resume_button):
		_update_resume_button()
	if is_instance_valid(playback_status):
		playback_status.text = "Reconnect to Plex to play this title." if active else ""
	if not active and full_store_session:
		catalog_sync_at = Time.get_ticks_msec() + 500
		if full_store.active:
			full_store.request_missing_covers()
			_schedule_full_pump()

func _open_offline_store(libraries: Array, items: Array, collections: Array, tv: Array) -> void:
	_reset_catalog_sync()
	beta_libraries = libraries.duplicate(true)
	catalog_libraries = libraries.duplicate(true)
	plex_screen = "store_loading"
	warm_catalog_start = true
	_store_inventory_ready(items, collections, tv)

func _check_store_connection() -> void:
	offline_probe_busy = true
	var run: int = plex.generation
	var state: int = await plex.check_active_connection()
	offline_probe_busy = false
	offline_probe_at = Time.get_ticks_msec() + (15000 if state == -1 else 45000)
	if run != plex.generation or not full_store_session:
		return
	if state == -1 or state == 1:
		plex.set_offline(state == -1)

var fire_tv_stick := DeviceSettings.is_fire_tv_stick(OS.get_name(), OS.get_model_name())
const FIRE_TV_COVER_WORKERS := 4
var staged_catalog: Array = []
var feature_rotate_at := 0
var feature_rotation := 0

var load_phase := ""
var preload_total := 0
var preload_done := 0
var preload_failed: Array[String] = []
var fallback_paths: Dictionary = {}
var loading_bar: ProgressBar
var detail_backdrop: TextureRect
var detail_background_path := ""
var detail_background_request_id := -1
var download_overlay: PanelContainer
var download_progress: ProgressBar
var download_status: Label
var download_stats: Label
var download_cancel: Button
var download_stage_labels: Array[Label] = []
var download_started: int = 0
var download_baseline: int = 0
var download_last_bytes: int = 0
var download_last_tick: int = 0
var download_rate: float = 0.0

func _transfer_total() -> int:
	var total: int = plex.downloaded_bytes()
	for worker in full_workers:
		total += worker.downloaded_bytes()
	return total

func _begin_download_stats() -> void:
	download_started = Time.get_ticks_msec()
	download_last_tick = download_started
	download_baseline = _transfer_total()
	download_last_bytes = 0
	download_rate = 0.0

func _refresh_download_overlay() -> void:
	if download_overlay == null:
		return
	var active := plex_panel.visible and load_phase in ["reconnect", "catalog", "artwork", "building", "display"]
	if not active:
		download_overlay.hide()
		return
	if not download_overlay.visible:
		download_overlay.show()
		download_cancel.grab_focus()
	var now := Time.get_ticks_msec()
	# Reading every worker's counters and rebuilding label layouts every frame
	# competes with decoding and writing artwork on mobile devices.
	if overlay_last_phase == load_phase and now - overlay_last_refresh < 250:
		return
	overlay_last_refresh = now
	overlay_last_phase = load_phase
	var received := maxi(0, _transfer_total() - download_baseline)
	if now - download_last_tick >= 500:
		download_rate = maxf(0.0, float(received - download_last_bytes) * 1000.0 / float(now - download_last_tick))
		download_last_bytes = received
		download_last_tick = now
	var seconds := maxi(0, int(float(now - download_started) / 1000.0))
	download_status.text = plex_text.text.split("\n")[0]
	var stage: int = {"reconnect": 0, "catalog": 1, "artwork": 2, "building": 3, "display": 3}.get(load_phase, 0)
	for i in range(download_stage_labels.size()):
		RetroTheme.ink(download_stage_labels[i], "font_color", RetroTheme.GOLD if i == stage else (RetroTheme.TEAL if i < stage else RetroTheme.MUTED))
	download_progress.indeterminate = load_phase in ["reconnect", "catalog", "building"]
	download_progress.value = loading_bar.value if not download_progress.indeterminate else 0.0
	var count := "Discovering assets…" if load_phase in ["reconnect", "catalog", "building"] else "%d / %d" % [preload_done, preload_total]
	if load_phase == "display":
		count = "%d / %d shelf covers" % [display_done, display_total] if display_geometry_ready else "Artwork loaded"
	download_stats.text = "DOWNLOAD SPEED     %s/s\nASSETS PROCESSED     %s\nDATA DOWNLOADED     %s\nELAPSED TIME     %02d:%02d" % [String.humanize_size(int(download_rate)), count, String.humanize_size(received), int(float(seconds) / 60.0), seconds % 60]
	if load_phase in ["artwork", "display"]:
		download_stats.text += "\nACTIVE WORKERS     %d / %d\nRETRIES     %d started · %d recovered · %d waiting\nUNRESOLVED ASSETS     %d" % [_full_active_count(), _poster_worker_limit(), retry_attempts, retry_recovered, retry_queue.size(), preload_failed.size()]
		if not artwork_failure_counts.is_empty():
			download_stats.text += "\n" + _artwork_failure_summary(3)

func _build_download_overlay(layer: CanvasLayer) -> void:
	download_overlay = PanelContainer.new()
	var style := StyleBoxFlat.new()
	RetroTheme.paint(style, "bg_color", RetroTheme.NAVY)
	download_overlay.add_theme_stylebox_override("panel", style)
	layer.add_child(download_overlay)
	download_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margins := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 48)
	download_overlay.add_child(margins)
	var layout := VBoxContainer.new()
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 11)
	margins.add_child(layout)
	layout.add_child(RetroTheme.logo(64))
	var heading := Label.new()
	heading.text = "Preparing your rental store"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 34)
	heading.add_theme_color_override("font_color", Color(1.0, 0.77, 0.38))
	layout.add_child(heading)
	var stages := HBoxContainer.new()
	stages.alignment = BoxContainer.ALIGNMENT_CENTER
	stages.add_theme_constant_override("separation", 28)
	layout.add_child(stages)
	for title in ["Connect", "Catalog", "Artwork", "Store"]:
		var label := Label.new()
		label.text = title
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_color_override("font_color", RetroTheme.MUTED)
		stages.add_child(label)
		download_stage_labels.append(label)
	download_status = Label.new()
	download_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	download_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	download_status.add_theme_font_size_override("font_size", 24)
	layout.add_child(download_status)
	download_progress = ProgressBar.new()
	download_progress.custom_minimum_size.y = 40
	download_progress.show_percentage = true
	RetroTheme.progress(download_progress)
	layout.add_child(download_progress)
	download_stats = Label.new()
	download_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	download_stats.add_theme_font_size_override("font_size", 19)
	download_stats.add_theme_color_override("font_color", RetroTheme.MUTED)
	download_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(download_stats)
	download_cancel = Button.new()
	download_cancel.text = "Cancel loading"
	download_cancel.custom_minimum_size.y = 56
	_brand_button(download_cancel)
	download_cancel.pressed.connect(_close_plex)
	layout.add_child(download_cancel)
	download_overlay.hide()

var display_total := 0
var display_done := 0
var display_build_token := 0
var display_build_yield_us := 0
var display_build_value := 0.0
var display_geometry_ready := false
var full_store_session := false
var shelf_queue: Array[int] = []
var page_preloading := false
var shelf_slot := -1
var shelf_request_id := -1
var store_room: Node3D
var main_canvas: CanvasLayer
var plex: Node
var plex_panel: PanelContainer
var plex_text: Label
var plex_list: VBoxContainer
var plex_actions: VBoxContainer
var plex_close: Button
var plex_scroll: ScrollContainer
var plex_footer: HBoxContainer
var detail_synopsis_scroll: ScrollContainer
var detail_back_action: Callable
var detail_vhs: SubViewportContainer
var plex_screen := "connect"
var current_library := ""
var current_library_type := ""
var current_sort := ""
var current_title := ""
var current_offset := 0
var page_items: Array = []
var page_total := 0
var browse_children := false
var browse_stack: Array = []
var poster_view: TextureRect
var poster_status: Label
var movie_tagline: Label
var poster_request_id := 0
var smoke_poster_seen := false
var diagnostics: Label
var status: Label
var diagnostics_button: Button
var menu: VBoxContainer
var connect_button: Button
var exit_button: Button
var elapsed: float = 0.0
var diagnostics_visible: bool = false
var last_input: String = "Waiting for input"

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	_build_scene()
	_build_interface()
	_build_plex_interface()
	_build_store()
	store_overview = preload("res://scripts/store_overview.gd").new()
	add_child(store_overview)
	store_overview.dismissed.connect(_close_store_overview)
	store_music = AudioStreamPlayer.new()
	store_music.name = "StoreMusic"
	var music: AudioStreamOggVorbis = preload("res://assets/after_closing.ogg").duplicate()
	music.loop = true
	store_music.stream = music
	add_child(store_music)
	settings_panel = preload("res://scripts/settings_panel.gd").new()
	add_child(settings_panel)
	settings_panel.apply_requested.connect(_save_settings)
	settings_panel.media_libraries_requested.connect(_open_media_libraries_from_settings)
	settings_panel.cancel_requested.connect(_close_settings)
	# Smoke tests must never read or write the actual user's preferences.
	if "--smoke-test" in OS.get_cmdline_user_args() or "--demo-store-test" in OS.get_cmdline_user_args():
		settings_path = "user://retro_rental_settings_smoke.cfg"
	else:
		device_preferences = DeviceSettings.load_preferences(settings_path)
	_show_startup_menu()
	_apply_device_preferences()
	_update_diagnostics()
	# Launch the actual exported pack in CI, without a source checkout available.
	if "--packaged-startup-test" in OS.get_cmdline_user_args():
		await get_tree().process_frame
		if not _startup_menu_ready() or not LibrarySelection.modes_for([{"key": "1", "type": "movie"}], {}).has("1"):
			push_error("Packaged startup did not initialize the title screen and library selector")
			get_tree().quit(1)
			return
		print("RETRO_RENTAL_PACKAGED_STARTUP_OK")
		get_tree().quit(0)
		return
	if "--demo-store-test" in OS.get_cmdline_user_args():
		rental_path = "user://retro_rental_demo_smoke_queue.cfg"
		DirAccess.remove_absolute(rental_path)
		assert(_startup_menu_ready() and demo_button.is_visible_in_tree())
		_open_demo_store()
		var deadline := Time.get_ticks_msec() + 30000
		while (not full_store.active or not load_phase.is_empty() or full_store.shared_cover_textures.is_empty()) and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		assert(demo_mode and full_store.active and load_phase.is_empty(), "Demo failed to open")
		assert(plex.token.is_empty() and plex.server_url.is_empty() and plex.active_sources.is_empty(), "Demo must never use Plex")
		assert(beta_items.size() >= 65 and full_sections.size() >= 6, "Demo catalog too small")
		assert(not full_store.shared_cover_textures.is_empty(), "Local demo covers failed")
		assert(full_sections[0]["title"] == DemoCatalog.WATCH_SHELF and full_sections[0]["items"].size() == 6)
		for item in full_sections[0]["items"]:
			assert(bool(item["_demo_playable"]) and not full_store.find_shelf(str(item["ratingKey"])).is_empty())
		var watch_displays: Array = full_store.lobby_displays.filter(func(slot): return slot["department"] == DemoCatalog.WATCH_SHELF)
		assert(watch_displays.size() >= 6 and watch_displays.all(func(slot): return bool(slot["item"]["_demo_playable"])))
		_refresh_feature_artwork()
		assert(watch_displays.all(func(slot): return bool(slot["item"]["_demo_playable"])), "Watch shelf must not rotate to browse-only")
		_full_inspect(beta_items["900046"])
		assert(watch_button.visible and not watch_button.disabled, "Full film playback is hidden")
		assert(rental_scope == DemoCatalog.scope() and _save_rentals(["900001"]))
		_close_store_overview()
		_full_inspect(beta_items["900001"])
		assert(watch_button.visible and not watch_button.disabled, "Sample playback is hidden")
		_show_details(beta_items["900004"], true)
		assert(not watch_button.visible and playback_status.text.contains("Browse-only"), "Browse title misrepresented")
		_show_continue_watching()
		assert(plex_text.text.contains("Demo Store"))
		_close_plex()
		assert(not demo_mode and _startup_menu_ready() and rental_scope.is_empty())
		assert(RentalQueue.load_queue(DemoCatalog.scope(), rental_path).has("900001"))
		DirAccess.remove_absolute(rental_path)
		print("RETRO_RENTAL_DEMO_STORE_OK")
		get_tree().quit(0)
		return
	if "--smoke-test" in OS.get_cmdline_user_args():
		assert(_startup_menu_ready(), "Cold launch must show the menu without restoring Plex or loading the store")
		_open_settings()
		assert(settings_panel.visible and not plex_panel.visible and not full_store.active, "Graphics settings must be accessible before entering the store")
		var privacy: Button = settings_panel.privacy_policy_button
		var last_setting: Button = settings_panel.choices[settings_panel.choices.keys().back()]
		assert(privacy.is_visible_in_tree() and privacy.text.begins_with("Privacy Policy"), "Privacy policy must be available before Plex sign-in")
		assert(settings_panel.PRIVACY_POLICY_URL == "https://retro-rental.pages.dev/privacy")
		assert(settings_panel.media_library_button.disabled and last_setting.get_node(last_setting.focus_neighbor_bottom) == privacy, "D-pad must skip disabled media library selector to reach privacy")
		assert(privacy.get_node(privacy.focus_neighbor_bottom) == settings_panel.licenses_button)
		assert(settings_panel.licenses_button.get_node(settings_panel.licenses_button.focus_neighbor_bottom) == settings_panel.apply_button)
		settings_panel.licenses_button.pressed.emit()
		assert(settings_panel.licenses_panel.visible and not settings_panel.panel.visible and settings_panel.licenses_text.text.contains("Godot Engine"), "Open-source notices must be available offline")
		assert(settings_panel.close_banner_editor() and not settings_panel.licenses_panel.visible and settings_panel.panel.visible)
		settings_panel.set_media_libraries_available(true)
		assert(last_setting.get_node(last_setting.focus_neighbor_bottom) == settings_panel.media_library_button)
		assert(privacy.get_node(privacy.focus_neighbor_top) == settings_panel.media_library_button)
		settings_panel.set_media_libraries_available(false)
		_close_settings()
		assert(_startup_menu_ready())
		_open_settings()
		settings_panel.choices["aa_test"].pressed.emit()
		settings_panel.apply_button.pressed.emit()
		assert(aa_test_samples == 2 and _startup_menu_ready(), "Selecting AA at the menu must not enable it")
		_open_settings()
		assert(settings_panel.draft["aa_test"] == 2)
		settings_panel._reset()
		settings_panel.apply_button.pressed.emit()
		assert(aa_test_samples == 0 and _startup_menu_ready())
		DirAccess.remove_absolute(settings_path)
		print("RETRO_RENTAL_MENU_FIRST_OK")
		var shared_plex_test = preload("res://tests/shared_plex_connection.gd").new()
		add_child(shared_plex_test)
		await shared_plex_test.run()
		shared_plex_test.queue_free()
		_test_cache()
		var fixture_items: Array = []
		for i in range(400):
			fixture_items.append({"title": "Test Movie " + str(i), "type": "movie", "_library_type": "movie", "ratingKey": str(i), "Genre": [{"tag": "Action"}], "addedAt": i, "originallyAvailableAt": "2024-01-01"})
		var sections: Array = preload("res://scripts/store_catalog.gd").new().build(fixture_items, [{"title": "Test Collection", "items": fixture_items.slice(0, 3)}])
		assert(sections.size() == 2, "Store catalog must contain only collection and genre sections")
		assert(sections[0]["items"].size() == 3 and sections[1]["items"].size() == 397, "Collection titles must not be duplicated in genre shelves")
		full_store.show_catalog(sections)
		_test_server_banner()
		_test_treats_stand()
		assert(full_store.active and full_store.bays.size() > 4, "Full catalog did not create the required racks")
		assert(full_store.rack_count <= full_store.rack_rows * full_store.RACK_COLUMNS, "Rack count is wrong")
		var expected_covers := 0
		for bay_data in full_store.bays:
			expected_covers += bay_data["items"].size()
		var actual_covers := 0
		for key in full_store.pool_keys:
			if key >= 0:
				actual_covers += 1
		assert(actual_covers == expected_covers and full_store.covers.size() == expected_covers, "Resident pool must contain one cover per displayed title")
		_test_visual_polish()
		_test_device_settings()
		_test_theme_preferences()
		_test_store_music()
		_test_beta_features()
		_test_playback_sources()
		_test_playback_bridge()
		await get_tree().process_frame
		await get_tree().process_frame
		_test_store_navigation()
		await _test_touch_selection()
		_test_phase3_features(fixture_items)
		var visible_key: int = full_store.pool_keys[0]
		full_queue = [{"key": -99, "path": "stale"}, {"key": visible_key, "path": "same"}, {"key": visible_key, "path": "same"}]
		var queued_poster := _take_full_poster_request()
		assert(queued_poster.get("path", "") == "same" and queued_poster.get("keys", []).size() == 2 and full_queue.is_empty(), "Visible artwork priority or deduplication failed")
		for bay in [2, 3, 5, 6]:
			var spot: Vector3 = full_store._bay_spot(bay)
			full_store.camera.position = Vector3(spot.x, 3.4, spot.z)
			full_store.camera.rotation = Vector3(0, float(full_store.bays[bay]["yaw"]), 0)
			full_store._inspect()
			assert(full_store.browsing and full_store.selected_bay == bay, "Could not select back or side wall shelving")
			full_store.go_back()
		var later_spot: Vector3 = full_store._bay_spot(5)
		full_store.camera.position = Vector3(later_spot.x, 3.4, later_spot.z)
		full_store.camera.rotation = Vector3(0, float(full_store.bays[5]["yaw"]), 0)
		full_store._inspect()
		assert(full_store.browsing and full_store.selected_bay == 5, "Could not select a later rack")
		full_store.selected_slot = 3
		full_store._horizontal(1)
		assert(full_store.selected_bay == 5 and full_store.selected_slot == 4, "Remote cannot move between cases")
		full_store.selected_slot = mini(9, full_store.bays[5]["items"].size() - 1)
		full_store._horizontal(1)
		assert(full_store.selected_bay == 6, "Remote cannot move between rack sides")
		full_store.go_back()
		assert(not full_store.browsing and full_store.active, "Back did not return to walking in the full store")
		full_store.hide_room()
		_test_lobby_displays()
		full_store.hide_room()
		full_queue.clear()
		plex_screen = "store_loading"
		_store_inventory_preview(fixture_items.slice(0, 20))
		assert(not full_store.active, "Store opened before artwork completed")
		_store_inventory_ready(fixture_items, [], [])
		assert(load_phase == "artwork" and not full_store.active, "Loading screen did not wait for artwork")
		plex_panel.show()
		_refresh_download_overlay()
		assert(download_overlay.visible and download_stage_labels[2].get_theme_color("font_color") == RetroTheme.GOLD, "Artwork loading stage did not highlight")
		_full_next_poster()
		assert(load_phase == "building", "Empty artwork preload did not finish")
		_prepare_store_display()
		_full_next_poster()
		assert(load_phase == "" and full_store.active and full_store.bays.size() > 4, "Store did not open after preload")
		assert(store_overview.visible and not full_store.navigation.enabled, "Store overview must open after loading and capture input")
		store_overview.enter_button.pressed.emit()
		full_store.hide_room()
		full_store_session = false
		full_queue.clear()
		_test_artwork_retries()
		main_canvas.visible = true
		_set_original_scene_visible(true)
		assert(plex._page_sort_query(false, "addedAt:desc") == "&sort=addedAt%3Adesc", "Date added sorting failed")
		assert(plex._page_sort_query(false, "originallyAvailableAt:desc") == "&sort=originallyAvailableAt%3Adesc", "Release sorting failed")
		assert(plex._page_sort_query(true, "addedAt:desc").is_empty() and plex._page_sort_query(false, "invalid").is_empty(), "Invalid sorting was accepted")
		assert(_format_year(1996.0) == "1996", "Year formatting failed")
		assert(_format_year(null) == "Unknown", "Missing year formatting failed")
		plex.cache.directory = "user://plex_cache_smoke"
		plex.cache.configure("poster-test")
		plex.cache.clear_scope()
		plex.poster_ready.connect(_smoke_poster)
		var fixture := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		fixture.fill(Color.WHITE)
		plex._decode_poster_async(fixture.save_png_to_buffer(), "/library/metadata/1/thumb/1", 77, plex.generation, plex.poster_generation)
		for i in range(300):
			if smoke_poster_seen:
				break
			await get_tree().create_timer(0.01).timeout
		assert(smoke_poster_seen, "Poster background decode failed")
		plex.cache.clear_scope()
		assert(not get_tree().quit_on_go_back, "Android Back must not quit automatically")
		assert(menu.get_child_count() == 5 and is_instance_valid(demo_button) and is_instance_valid(settings_button) and is_instance_valid(connect_button) and is_instance_valid(exit_button), "Polished menu actions missing")
		assert(get_node_or_null("Camera3D") != null, "Missing camera")
		assert(plex_panel != null and plex != null, "Plex interface not initialized")
		connect_button.pressed.emit()
		assert(connect_button.text == "Connect Plex" and not main_canvas.visible, "Initial connection must go straight to Plex")
		assert(plex_panel.visible, "Connect Plex did not open the interface")
		assert(plex_text.text == "Requesting a Plex PIN…", "Plex status was not displayed")
		await _test_server_footer()
		_show_libraries([{"key": "1", "title": "Movies", "type": "movie"}])
		assert(plex_list.get_child_count() == 3, "Library choice, refresh, or logout missing")
		current_title = "Movies"
		_show_page([{"title": "Example", "year": 1995, "ratingKey": "42", "thumb": "/library/metadata/42/thumb/1", "Media": [{"Part": [{"file": "raw_file_name.mkv"}]}], "Genre": [{"tag": "Drama"}], "summary": "Test summary"}, {"title": "Second", "ratingKey": "43"}], 0, 21)
		assert(plex_list.get_child_count() == 4, "Shelf, titles, or next page missing")
		assert(page_preloading and shelf_queue == [0], "Current library page was not queued for preload")
		_open_store()
		assert(not page_preloading and store_room.active, "Preloading did not hand off to the store")
		assert(store_room.active and not store_room.near_shelf(), "Store room did not open")
		store_room._inspect()
		assert(store_room.active and not store_room.browsing, "Shelf opened from too far away")
		var start_z: float = store_room.store_camera.position.z
		store_room.walk(1)
		assert(store_room.store_camera.position.z < start_z, "Walking forward failed")
		store_room.turn(1)
		assert(store_room.store_camera.rotation_degrees.y > 0.0, "Turning failed")
		store_room.turn(-1)
		for step in range(3):
			store_room.walk(1)
		assert(store_room.near_shelf(), "Could not walk to the shelf")
		store_room.store_camera.position.x = -12.94
		store_room.store_camera.force_update_transform()
		var shelf_target: Vector2 = store_room.store_camera.unproject_position(store_room.cover_meshes[1].global_position)
		assert(store_room._touch_case(shelf_target) == 1, "Small shelf touch ray selected the wrong cover")
		store_room._tap_case(shelf_target)
		assert(plex_screen == "store_detail" and plex_text.text.contains("Second") and not store_room.browsing, "Small shelf tap did not open the title directly")
		_plex_back()
		assert(store_room.active and not plex_panel.visible and not store_room.browsing, "Back from touched small shelf cover did not restore walking")
		store_room.set_cover(0, fixture)
		var cover_before: Texture2D = (store_room.cover_meshes[0].material_override as StandardMaterial3D).albedo_texture
		store_room._inspect()
		assert(store_room.active and store_room.browsing and store_room.entries.size() == 2, "In-place shelf selection did not start")
		assert(store_room.info.text.contains("Example") and not store_room.info.text.contains("raw_file_name"), "Shelf must use Plex title metadata")
		assert((store_room.cover_meshes[0].material_override as StandardMaterial3D).albedo_texture == cover_before, "Shelf artwork changed during interaction")
		store_room.move_selection(1, 0)
		assert(store_room.selected == 1, "Store selection did not move")
		assert((store_room.cover_meshes[0].material_override as StandardMaterial3D).albedo_texture != null, "Previously loaded cover was cleared")
		var original_entries: Array = store_room.entries.duplicate()
		while store_room.entries.size() < 40:
			store_room.entries.append({"title": "Fixture"})
		store_room.selected = 4
		store_room.move_selection(1, 0)
		assert(store_room.selected == 5, "Remote cannot move between shelf bays")
		store_room.selected = 0
		store_room.move_selection(0, 1)
		assert(store_room.selected == 20, "Remote cannot move between shelf rows")
		store_room.go_back()
		store_room.store_camera.position.x = -3.5
		store_room._inspect()
		assert(store_room.browsing and store_room.selected == 7, "Facing the second rack selected the wrong case")
		store_room.go_back()
		store_room.store_camera.position.x = -10.5
		store_room._inspect()
		assert(store_room.browsing and store_room.selected == 2, "Facing the first rack selected the wrong case")
		store_room.go_back()
		store_room.store_camera.position.x = 3.5
		store_room._inspect()
		assert(store_room.browsing and store_room.selected == 12, "Facing the third rack selected the wrong case")
		store_room.go_back()
		store_room.store_camera.position.x = 10.5
		store_room._inspect()
		assert(store_room.browsing and store_room.selected == 17, "Facing the fourth rack selected the wrong case")
		store_room.go_back()
		store_room.store_camera.position.x = 0.0
		store_room.store_camera.rotation_degrees.y = 180.0
		store_room._inspect()
		assert(not store_room.browsing, "A rack opened while facing away")
		store_room.store_camera.rotation = Vector3.ZERO
		store_room.store_camera.position.x = -11.72
		store_room._inspect()
		assert(store_room.browsing and store_room.selected == 1, "Aiming at a different case did not update selection")
		store_room.entries = original_entries
		store_room.selected = 1
		store_room.move_selection(0, 1)
		assert(store_room.back_selected, "Remote cannot reach Back to walking")
		store_room._inspect()
		assert(store_room.active and not store_room.browsing and not plex_panel.visible, "Selecting Back did not return to walking")
		assert((store_room.cover_meshes[0].material_override as StandardMaterial3D).albedo_texture == cover_before, "Back to walking cleared artwork")
		store_room.go_back()
		assert(not store_room.active and plex_panel.visible, "Back while walking did not return to titles")
		_open_store()
		for step in range(4):
			store_room.walk(1)
		store_room.store_camera.position.x = -12.94
		store_room._inspect()
		store_room.move_selection(1, 0)
		_store_inspect(1)
		assert(plex_screen == "store_detail" and plex_text.text.contains("Second"), "Store detail did not open")
		_plex_back()
		assert(store_room.active and not plex_panel.visible, "Store detail did not return to shelf")
		get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
		assert(store_room.active and not store_room.browsing and not plex_panel.visible, "Android Back did not return to walking")
		get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
		assert(not store_room.active and plex_panel.visible, "Android Back while walking did not return to list")
		_show_details(page_items[0])
		assert(plex_text.text.contains("Example"), "Title details missing")
		_plex_back()
		assert(plex_screen == "page", "Back did not return to titles")
		_show_details({"type": "movie", "ratingKey": 42.0, "title": "Example", "viewOffset": 120000, "duration": 600000})
		assert(resume_button.text == "Resume from 2:00" and not resume_button.disabled and watch_button.text == "Start from beginning", "Separate Resume and restart actions missing")
		assert(plex_list.find_children("*", "Button", true, false).filter(func(button): return "subtitle" in button.text.to_lower()).is_empty(), "Subtitle search must only be in playback")
		assert(resume_button.get_parent() == plex_footer and watch_button.get_parent() == plex_footer, "Playback actions must be in the fixed footer")
		assert(is_instance_valid(detail_vhs) and not poster_view.visible, "Movie details must use the 3D VHS cover")
		_show_details({"type": "show", "ratingKey": "9", "title": "Example show"})
		assert(plex_list.get_child_count() == 1 and is_instance_valid(detail_vhs), "Series VHS title card did not build")
		assert(plex_footer.get_children().any(func(button): return button.text == "Browse seasons"), "Season navigation missing from footer")
		assert(not plex_panel.find_children("*", "Button", true, false).any(func(button): return button.text == "Watch Trailer"), "Trailer action must be removed")
		_test_detail_artwork(fixture)
		await _test_detail_footer_layout(fixture)
		await _test_continue_list_layout()

		browse_stack.append({"key": "1", "title": "Movies", "offset": 0, "items": page_items, "total": page_total, "children": false})
		_back_from_page()
		assert(plex_screen == "page" and current_library == "1", "Parent page restoration failed")
		_close_plex()
		assert(not plex_panel.visible, "Plex interface did not close")
		await _test_compact_wire_racks()
		_test_compact_rack_cutoff()
		_test_compact_rack_spacing()
		await _test_store_entry_and_layout()
		_test_fire_tv_all_shelf_covers()
		print("RETRO_RENTAL_SMOKE_OK")
		get_tree().quit(0)

# The saved Plex session is deliberately not restored here. Cold launch is
# always a menu; only the Connect Plex / Return to store action opens a store.
func _show_startup_menu() -> void:
	full_store.hide_room()
	store_room.hide_room()
	plex_panel.hide()
	settings_panel.hide()
	store_overview.hide()
	main_canvas.show()
	_set_original_scene_visible(true)
	(get_node("Camera3D") as Camera3D).current = true
	connect_button.grab_focus()

func _startup_menu_ready() -> bool:
	return main_canvas.visible and not plex_panel.visible and not settings_panel.visible and not full_store.active and not store_room.active and load_phase.is_empty() and plex.token.is_empty() and plex.server_url.is_empty() and is_instance_valid(connect_button) and is_instance_valid(settings_button) and get_viewport().msaa_3d == Viewport.MSAA_DISABLED

func _test_compact_wire_racks() -> void:
	var fixture: Array = []
	var collections: Array = []
	for group in [["One", 1], ["Rare", 9], ["Set", 14], ["Action", 15]]:
		var members: Array = []
		for slot in range(group[1]):
			var key := "%s-%d" % [group[0], slot]
			var genre: String = {"One": "Comedy", "Rare": "Thriller"}.get(group[0], group[0])
			members.append({"ratingKey": key, "title": key, "type": "movie", "Genre": [{"tag": genre}]})
		fixture.append_array(members)
		if group[0] in ["Set", "Action"]:
			collections.append({"title": group[0], "items": members})
	fixture.append({"type": "show", "title": "One show", "ratingKey": "show"})
	var groups: Array = preload("res://scripts/store_catalog.gd").new().build(fixture, collections)
	full_store.rack_fill = 6 # The rule must use full department size, not a sliced bay.
	full_store.show_catalog(groups)
	await get_tree().process_frame
	full_store.rack_fill = 40
	assert(full_store.compact_centers.size() == 2)
	var checked := 0
	var face_counts := {}
	for i in range(full_store.bays.size()):
		var data: Dictionary = full_store.bays[i]
		if data["compact"]:
			assert(data["title"] in ["THRILLER", "SET"] and not data["wall"])
			var face: int = data["compact_face"]
			assert(full_store._bay_columns(i) == [2, 1, 2, 1][face])
			assert(full_store._blocked(data["origin"]) and not full_store._blocked(full_store._bay_spot(i)))
			face_counts[data["title"]] = int(face_counts.get(data["title"], 0)) + 1
			checked += data["items"].size() - data.get("stock_copies", {}).size()
			assert(data["items"].size() == full_store.COMPACT_TIERS * full_store._bay_columns(i), "Wire rack has empty pockets")
		else:
			assert(data["title"] in ["ACTION", "MORE TO EXPLORE", "TV SHOWS"])
	assert(checked == 23 and face_counts == {"THRILLER": 4, "SET": 4})
	var batch := full_store.geometry.get_node_or_null("CompactWireRacks") as MultiMeshInstance3D
	# Each rack draws the same mesh layout of supports and welded pockets.
	var bars_per_rack: int = full_store._compact_wire_frame().size()
	assert(is_instance_valid(batch) and batch.multimesh.instance_count == bars_per_rack * 2)
	for rack in range(2):
		for face in range(4):
			assert(full_store.geometry.get_node_or_null("WireSign_%d_%d" % [rack, face]) is Label3D)
	for title_index in range(8):
		var target: Dictionary = full_store.find_shelf("Rare-%d" % title_index)
		assert(not target.is_empty() and full_store.guide_to(target), "A case on a turned rack face is unreachable")
		full_store.clear_route()
		var bay := int(target["bay"])
		var slot := int(target["slot"])
		var yaw: float = full_store.bays[bay]["yaw"]
		var basis := Basis(Vector3.UP, yaw)
		var position_value: Vector3 = full_store._case_position(bay, slot)
		full_store.camera.position = full_store._bay_spot(bay) + Vector3.UP * 3.4
		full_store.camera.look_at(position_value)
		full_store.camera.force_update_transform()
		var picked: Dictionary = full_store._touch_target(full_store.camera.unproject_position(position_value + basis * Vector3(0, 0, 0.085)))
		assert(picked.get("bay", -1) == bay and picked.get("slot", -1) == slot, "Touch did not hit the case on a turned face")
		full_store._inspect()
		assert(full_store.browsing and full_store.selected_bay == bay and full_store.selected_slot == slot)
		if title_index == 0:
			full_store._horizontal(1)
			full_store._vertical(1)
			assert(full_store.selected_bay == bay and full_store.selected_slot == 3, "D-pad did not move along slots and down a tier")
			full_store._horizontal(1)
			assert(full_store.bays[full_store.selected_bay]["compact_face"] == 1, "D-pad could not reach the next face")
		full_store.go_back()
	# A compact-only catalog should still build one rack with all four occupied faces.
	full_store.show_catalog([{"title": "SET", "kind": "collection", "items": collections[0]["items"]}])
	assert(full_store.compact_centers.size() == 1 and full_store.bays.size() == 4 and full_store.rack_count == 0)
	assert(full_store.guide_to(full_store.find_department("SET")))
	print("RETRO_RENTAL_COMPACT_WIRE_RACKS_OK")

func _test_compact_rack_cutoff() -> void:
	var sections: Array = []
	for kind in ["genre", "collection"]:
		for count in [14, 15]:
			var title := "%s-%d" % [kind, count]
			var items: Array = []
			for i in range(count):
				var key := "%s-%d" % [title, i]
				items.append({"title": key, "ratingKey": key})
			sections.append({"title": title, "kind": kind, "items": items})
	var saved_fill: int = full_store.rack_fill
	full_store.rack_fill = 6
	full_store.show_catalog(sections)
	full_store.rack_fill = saved_fill
	assert(full_store.compact_centers.size() == 2, "Only the 14-title groups should become wire racks")
	for section in sections:
		var title: String = section["title"]
		var items: Array = section["items"]
		var expect_compact := items.size() < 15
		var last: Dictionary = {}
		for item in items:
			last = full_store.find_shelf(item["ratingKey"])
			assert(not last.is_empty(), "A title was lost when building store shelves")
			assert(full_store.bays[last["bay"]]["compact"] == expect_compact, "The cutoff must use the whole group, not a partial shelf")
		if expect_compact:
			var center: Vector3 = full_store._case_position(last["bay"], last["slot"])
			assert(is_equal_approx(center.y, full_store._compact_row_y(2)), "The third row must hold titles above the old cutoff")
			assert(full_store.guide_to(last), "The third row must remain reachable via shelf directions")
			full_store.clear_route()
	print("RETRO_RENTAL_COMPACT_CUTOFF_OK")

func _test_compact_rack_spacing() -> void:
	# Test sparse displays, even/odd pod sizes, and every aisle at capacity.
	for count in [0, 1, 2, 3, 4, 7, 23, 24, 25, 120]:
		var rows := maxi(2, 1 + ceili(float(count) / 12))
		var positions: Array[Vector3] = full_store._compact_layout(count, rows)
		assert(positions.size() == count)
		for i in range(positions.size()):
			var nearest := INF
			var a := positions[i]
			assert(absf(a.x) > full_store.COMPACT_HALF_FOOTPRINT.x and a.z < 7.0, "Blocked the central lane or lobby")
			for j in range(positions.size()):
				if i != j:
					nearest = minf(nearest, a.distance_to(positions[j]))
			assert(nearest >= 4.5 and (count <= 1 or nearest < 4.6), "Compact racks overlap or are too far from their neighbors")
	var displays: Array = []
	for i in range(25):
		var set_items: Array = [{"title": "Wire movie %d" % i, "ratingKey": "wire-%d" % i}]
		for j in range(1, 9):
			set_items.append({"title": "Wire movie %d/%d" % [i, j], "ratingKey": "wire-%d/%d" % [i, j]})
		displays.append({"title": "Wire set %d" % i, "kind": "collection", "items": set_items})
	var regular: Array = []
	for i in range(1300):
		regular.append({"title": "Regular movie %d" % i, "ratingKey": "regular-%d" % i})
	displays.append({"title": "Full shelves", "kind": "genre", "items": regular})
	full_store.show_catalog(displays)
	assert(full_store.rack_rows >= 3 and full_store.compact_centers.size() == 25)
	var occupied_rows := {}
	var occupied_sides := {}
	for i in range(full_store.compact_centers.size()):
		var center: Vector3 = full_store.compact_centers[i]
		occupied_rows[center.z] = true
		occupied_sides[signf(center.x)] = true
		var destination: Dictionary = full_store.find_shelf("wire-%d" % i)
		assert(full_store._blocked(center) and not full_store._blocked(full_store._bay_spot(i)))
		assert(not full_store._blocked(destination["position"]) and full_store.guide_to(destination), "A wire rack is unreachable")
	for center: Vector3 in full_store.rack_centers:
		for wire: Vector3 in full_store.compact_centers:
			assert(absf(center.z - wire.z) > 1.65 + full_store.COMPACT_HALF_FOOTPRINT.y, "Wire racks overlap full shelves")
	assert(occupied_rows.size() >= 3 and occupied_sides.size() == 2, "Wire racks are not distributed through the store")
	print("RETRO_RENTAL_COMPACT_SPACING_OK")

func _test_store_entry_and_layout() -> void:
	_close_plex()
	device_preferences["departments"] = "collections and genres"
	var first := {"ratingKey": "7001", "title": "Rare cut", "type": "movie", "Genre": [{"tag": "Action"}], "thumb": "/library/metadata/7001/thumb/1"}
	var second := {"ratingKey": "7002", "title": "Another cut", "type": "movie", "Genre": [{"tag": "Action"}], "thumb": "/library/metadata/7002/thumb/1"}
	store_catalog_items = [first, second]
	store_catalog_collections = [{"title": "Rare set", "items": [first]}]
	full_sections = _sections_for_current_layout()
	full_store_session = true
	plex.server_url = "https://fixture.example"
	plex.token = "fixture-login"
	plex.active_server_ids = ["one", "two"]
	connect_button.pressed.emit()
	assert(store_overview.visible and not full_store.navigation.enabled and not settings_panel.visible, "Entry overview did not capture store input")
	assert(get_viewport().gui_get_focus_owner() == store_overview.enter_button, "TV Select must reach Enter store")
	_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(not store_overview.visible and full_store.active and full_store.navigation.enabled)
	var marquee := full_store.geometry.find_child("VideoStore1991Marquee", true, false) as MeshInstance3D
	assert(is_instance_valid(marquee) and marquee.position.y > full_store.camera.position.y, "The new marquee must sit above the aisle")
	assert(full_store.geometry.find_children("RetroLobbyGraphic_*", "MeshInstance3D", true, false).size() == 4, "Lobby graphic missing")
	assert((full_store.geometry.find_child("Finish_carpet", true, false).mesh.material.albedo_texture as ImageTexture).get_width() == 128)
	assert(full_store.case_body_mesh.size.is_equal_approx(Vector3(0.78, 1.10, 0.16)), "DVD case sleeve proportions regressed")
	var target: Vector3 = full_store.SETTINGS_DESK + Vector3(0, 2.25, 0)
	var seat := target + Vector3(-4.0, 1.15, 0)
	full_store.camera.position = seat
	full_store.camera.look_at(target)
	full_store.camera.force_update_transform()
	await get_tree().process_frame
	assert(full_store._touch_target(full_store.camera.unproject_position(target + Vector3.LEFT)).get("station", "") == "settings", "Mobile touch cannot find the corner settings computer")
	assert(full_store._blocked(full_store.SETTINGS_DESK) and not full_store._blocked(seat), "Settings desk must not block its approach")
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	full_store.navigation._input(accept)
	assert(settings_panel.visible and not full_store.navigation.enabled and settings_origin == "full", "TV Select at the computer did not open Settings")
	var cover := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	cover.fill(Color.SKY_BLUE)
	full_store.set_cover(int(full_store.pool_keys[0]), cover)
	# Keep Plex, existing artwork, rental queue, and camera through the rebuild.
	var shared: Texture2D = full_store.shared_cover_textures[first["thumb"]]
	rental_keys.assign(["7001"])
	settings_panel.choices["departments"].pressed.emit()
	settings_panel.apply_button.pressed.emit()
	assert(not settings_panel.visible and not store_overview.visible and full_store.navigation.enabled and full_store.camera.position.is_equal_approx(seat))
	assert(device_preferences["departments"] == "genres only" and full_sections.size() == 1 and full_sections[0]["title"] == "ACTION")
	assert(full_store.geometry.find_children("RetroLobbyGraphic_*", "MeshInstance3D", true, false).size() == 4, "Lobby graphics duplicated or disappeared during the rebuild")
	assert(full_sections[0]["items"].size() == 2 and full_store.find_shelf("7001")["bay"] == 0)
	var key: int = full_store.find_shelf("7001")["slot"]
	var index: int = full_store.pool_keys.find(key)
	assert(full_store.covers[index].material_override.albedo_texture == shared, "Rearranging discarded a decoded cover")
	assert(plex.token == "fixture-login" and plex.active_server_ids == ["one", "two"] and rental_keys == ["7001"], "Rearranging cleared the Plex session or rentals")
	_open_settings()
	settings_panel.choices["departments"].pressed.emit()
	settings_panel.cancel_button.pressed.emit()
	assert(full_sections.size() == 1 and device_preferences["departments"] == "genres only", "Cancel unexpectedly rebuilt the store")
	_open_settings()
	settings_panel.choices["departments"].pressed.emit()
	settings_panel.apply_button.pressed.emit()
	assert(full_sections.size() == 2 and full_sections[0]["title"] == "RARE SET" and not store_overview.visible)
	_return_store()
	assert(not store_overview.visible, "Returning from details must not reopen the overview")
	_close_plex()
	print("RETRO_RENTAL_STORE_ENTRY_AND_LAYOUT_OK")

func _test_fire_tv_all_shelf_covers() -> void:
	for model in ["AFTMM", "aftss", " AFTSSS ", "AFTKA", "AFTKM", "AFTKRT"]:
		assert(DeviceSettings.is_fire_tv_stick("Android", model), "Fire TV Stick model was missed: " + model)
	for model in ["SHIELD Android TV", "AFTKA002", "AFTGAZL", "KFTRWI", "Pixel 9", ""]:
		assert(not DeviceSettings.is_fire_tv_stick("Android", model), "Non-stick model was changed: " + model)
	assert(not DeviceSettings.is_fire_tv_stick("Windows", "AFTKA"))

	# Drive the real cold-start route. The store must open with every shelf
	# cover queued, without adding episode or other bulk artwork to startup.
	fire_tv_stick = true
	var resolution: int = full_store.cover_resolution
	var items: Array = []
	for n in range(720):
		items.append({"ratingKey": str(n + 1), "title": "Movie %04d" % n, "type": "movie",
			"thumb": "/library/metadata/%d/thumb" % (n + 1), "Genre": [{"tag": "Action"}]})
	plex_screen = "store_loading"
	plex_panel.visible = true
	_store_inventory_ready(items, [], [{"ratingKey": "721", "type": "episode", "thumb": "/not-for-startup"}])
	assert(load_phase == "building" and full_background.is_empty())
	# Prepare synchronously before the deferred worker pump consumes the queue.
	_prepare_store_display()
	assert(store_overview.visible and load_phase.is_empty() and full_store.cover_resolution == resolution)
	assert(_poster_worker_limit() == 4)
	assert(full_store.cover_indices.size() >= items.size() and full_queue.size() == full_store.cover_indices.size())
	var entrance: Vector3 = full_store.camera.position
	var far_key := -1
	var far_distance := 0.0
	for key: int in full_store.cover_indices:
		var distance: float = full_store._case_position(key / full_store.SLOTS_PER_BAY, key % full_store.SLOTS_PER_BAY).distance_to(entrance)
		if distance > far_distance:
			far_key = key
			far_distance = distance
	assert(far_distance > 32.0, "Fixture must reach beyond the former loading radius")
	var far_path := str(full_store.bays[far_key / full_store.SLOTS_PER_BAY]["items"][far_key % full_store.SLOTS_PER_BAY]["thumb"])
	assert(full_queue.any(func(request): return request["key"] == far_key), "Distant cover was not queued at the entrance")
	var first_path := str(full_queue[0]["path"])
	var first_request := _take_full_poster_request()
	assert(first_request["path"] == first_path, "Fire Stick must dispatch without proximity sorting")
	var dispatched := {first_path: true}
	for key in first_request["keys"]:
		if key == far_key:
			full_store.set_cover(far_key, Image.create(32, 48, false, Image.FORMAT_RGB8))
	while not full_queue.is_empty():
		var request := _take_full_poster_request()
		assert(not request.is_empty(), "Cover was dropped before dispatch")
		assert(not dispatched.has(request["path"]), "Stock copies must not dispatch extra artwork downloads")
		dispatched[request["path"]] = true
		if request["path"] == far_path:
			for key in request["keys"]:
				full_store.set_cover(key, Image.create(32, 48, false, Image.FORMAT_RGB8))
	assert(dispatched.size() == items.size(), "Artwork requests must match original titles")
	assert(full_store.camera.position == entrance and full_store.shared_cover_textures.has(far_path))
	_close_plex()
	fire_tv_stick = false
	print("RETRO_RENTAL_FIRE_TV_ALL_COVERS_OK")

func _test_device_settings() -> void:
	var nav: Control = full_store.navigation
	var shadow: Node3D = full_store.geometry.find_child("BakedRackContactShadows", true, false)
	var original_position: Vector3 = full_store.camera.position
	var original_rotation: Vector3 = full_store.camera.rotation
	var original_geometry: Node = full_store.geometry.get_child(0)
	assert(DeviceSettings.load_preferences("user://missing_device_settings_smoke.cfg") == DeviceSettings.DEFAULTS, "Missing settings must use safe defaults")
	assert(DeviceSettings.validate({"graphics": "bad", "fps": -1, "walk": 999, "look": "fast"}) == DeviceSettings.DEFAULTS, "Invalid settings were not rejected")
	assert(get_viewport().scaling_3d_scale == 1.0 and Engine.max_fps == 0 and shadow.visible, "Defaults changed the approved appearance")
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	nav._input(start)
	assert(settings_panel.visible and not nav.enabled and full_store.active and not full_store.overlay.visible, "Controller settings must pause movement but preserve the store")
	settings_panel._cycle("graphics", DeviceSettings.GRAPHICS)
	assert(settings_panel.draft["graphics"] == "quality", "Graphics selection did not cycle")
	settings_panel._reset()
	assert(DeviceSettings.validate(settings_panel.draft) == DeviceSettings.DEFAULTS and settings_panel.draft["aa_test"] == 0, "Reset did not restore defaults")
	# Simulate upgrading over a file written by a beta that exposed 2x/4x MSAA.
	var legacy := ConfigFile.new()
	legacy.set_value("device", "msaa", 4)
	legacy.set_value("device", "cover_resolution", 140)
	legacy.set_value("device", "primary_color", "forest")
	assert(legacy.save(settings_path) == OK, "Could not create legacy settings fixture")
	var upgraded := DeviceSettings.load_preferences(settings_path)
	assert(not upgraded.has("msaa") and upgraded["cover_resolution"] == 140 and upgraded["primary_color"] == "forest", "Legacy MSAA should be ignored without losing other settings")
	assert(not settings_panel.choices.has("msaa") and settings_panel.choices.has("aa_test"), "Only the session-only AA experiment should be exposed")
	assert(get_viewport().msaa_3d == Viewport.MSAA_DISABLED, "MSAA must remain disabled during startup")
	var values := {"graphics": "performance", "fps": 30, "walk": 0.65, "look": 1.35, "msaa": 2}
	_save_settings(values)
	assert(DeviceSettings.load_preferences(settings_path) == DeviceSettings.validate(values), "Preferences did not persist")
	legacy.clear()
	assert(legacy.load(settings_path) == OK and not legacy.has_section_key("device", "msaa"), "Saving preferences must not restore legacy MSAA")
	assert(get_viewport().msaa_3d == Viewport.MSAA_DISABLED, "Saving settings must not enable MSAA")
	print("RETRO_RENTAL_MSAA_SAFE_UPGRADE_OK")
	assert(not settings_panel.visible and nav.enabled and full_store.overlay.visible, "Saving did not resume walking")
	assert(not shadow.visible and is_equal_approx(get_viewport().scaling_3d_scale, 0.75) and Engine.max_fps == 30, "Performance preset did not apply")
	assert(full_store.geometry.get_child(0) == original_geometry and full_store.camera.position == original_position, "Settings rebuilt the store or moved the camera")
	assert(is_equal_approx(full_store.walk_multiplier, 0.65) and is_equal_approx(store_room.look_multiplier, 1.35), "Movement preferences did not reach both rooms")
	full_store.camera.rotation = Vector3.ZERO
	full_store._move_camera(Vector2.UP, Vector2.ZERO, 0.05)
	assert(is_equal_approx(full_store.camera.position.distance_to(original_position), 0.195), "Walking speed was not applied")
	full_store._move_camera(Vector2.ZERO, Vector2(10, 0), 0.05)
	assert(is_equal_approx(full_store.camera.rotation_degrees.y, -13.5), "Look sensitivity was not applied")
	full_store.camera.position = original_position
	full_store.camera.rotation = original_rotation
	_open_settings()
	settings_panel._reset()
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(not settings_panel.visible and device_preferences == DeviceSettings.validate(values) and nav.enabled, "Android Back applied unsaved settings or left motion disabled")
	_open_settings()
	_save_settings({"graphics": "quality", "fps": 60, "walk": 1.35, "look": 0.65})
	assert(shadow.visible and is_equal_approx(get_viewport().scaling_3d_scale, 1.25) and Engine.max_fps == 60, "Quality preset did not apply")
	_open_settings()
	_save_settings(DeviceSettings.DEFAULTS)
	assert(device_preferences == DeviceSettings.DEFAULTS and Engine.max_fps == 0 and shadow.visible, "Default settings were not restored")
	# Exercise the preview through the same settings path a TV remote uses.
	_open_settings()
	assert(settings_panel.choices["aa_test"].text.begins_with("Off"))
	settings_panel.choices["aa_test"].pressed.emit()
	assert(settings_panel.draft["aa_test"] == 2 and get_viewport().msaa_3d == Viewport.MSAA_DISABLED)
	settings_panel.draft["graphics"] = "quality"
	settings_panel.apply_button.pressed.emit()
	assert(aa_test_samples == 2 and get_viewport().msaa_3d == Viewport.MSAA_2X and get_viewport().scaling_3d_scale == 1.0)
	_open_settings()
	settings_panel.choices["aa_test"].pressed.emit()
	assert(settings_panel.draft["aa_test"] == 4)
	settings_panel.apply_button.pressed.emit()
	assert(get_viewport().msaa_3d == Viewport.MSAA_4X and get_viewport().scaling_3d_scale == 1.0)
	assert(not DeviceSettings.load_preferences(settings_path).has("aa_test") and not DeviceSettings.load_preferences(settings_path).has("msaa"))
	legacy.clear()
	assert(legacy.load(settings_path) == OK and not legacy.has_section_key("device", "aa_test"))
	_open_settings()
	settings_panel.choices["aa_test"].pressed.emit()
	_close_settings()
	assert(get_viewport().msaa_3d == Viewport.MSAA_4X, "Cancel must not change AA")
	_apply_aa_test("quality")
	assert(aa_test_samples == 4 and get_viewport().msaa_3d == Viewport.MSAA_DISABLED, "Menu rendering must never use MSAA")
	_apply_aa_test("quality", true)
	assert(get_viewport().msaa_3d == Viewport.MSAA_4X)
	_open_settings()
	settings_panel.choices["aa_test"].pressed.emit()
	settings_panel.apply_button.pressed.emit()
	assert(get_viewport().msaa_3d == Viewport.MSAA_DISABLED and get_viewport().scaling_3d_scale == 1.25)
	_open_settings()
	_save_settings(DeviceSettings.DEFAULTS)
	assert(full_store.geometry.get_child(0) == original_geometry)
	print("RETRO_RENTAL_AA_PREVIEW_OK")
	DirAccess.remove_absolute(settings_path)
	print("RETRO_RENTAL_DEVICE_SETTINGS_OK")

func _test_server_banner() -> void:
	var banner: Label3D = full_store.geometry.get_node("ServerRentalsBanner")
	assert(banner.text == "Retro Rentals" and not banner.double_sided and banner.visible, "The default name must appear between the logos, not depend on Plex")
	var reverse: Label3D
	for detail in full_store.geometry.get_children():
		if detail is Label3D and detail.text.contains("CHECKOUT"):
			reverse = detail
	assert(is_instance_valid(reverse) and reverse.text.contains("FEATURED"), "Reverse directions changed")
	var original_reverse := reverse.text
	var geometry_count: int = full_store.geometry.get_child_count()
	full_store.set_banner_text("  Shawn's Video Store  ")
	assert(banner.text == "Shawn's Video Store" and banner.visible and full_store.geometry.get_child_count() == geometry_count, "Custom full text must update the banner in place")
	full_store.set_banner_text("W".repeat(80) + "\nB")
	assert(banner.scale.x < 1.0 and banner.text.length() == DeviceSettings.BANNER_LIMIT, "Long custom text must fit on one line")
	full_store.set_banner_text("\t\n " + String.chr(8238))
	assert(banner.text == "Retro Rentals" and is_equal_approx(banner.scale.x, 1.0), "A blank/control-only banner should use the default")
	assert(DeviceSettings.sanitize_banner("  My\n  " + String.chr(8238) + "Store ") == "My Store", "Normalize whitespace and reject bidi controls")
	_open_settings()
	var banner_choice: Button = settings_panel.choices["store_banner"]
	assert(settings_panel.choices["alternate_color"].get_node(settings_panel.choices["alternate_color"].focus_neighbor_bottom) == banner_choice, "D-pad must reach banner edit")
	banner_choice.pressed.emit()
	assert(settings_panel.banner_editor.visible and get_viewport().gui_get_focus_owner() == settings_panel.banner_keys[0], "Banner keyboard did not take focus")
	settings_panel._use_default_banner()
	settings_panel.banner_keys[0].pressed.emit()
	settings_panel._toggle_banner_case()
	settings_panel.banner_keys[1].pressed.emit()
	settings_panel._finish_banner_editor()
	assert(settings_panel.draft["store_banner"] == "Ab" and banner.text == "Retro Rentals", "Keyboard must edit only the draft")
	assert(get_viewport().gui_get_focus_owner() == banner_choice)
	banner_choice.pressed.emit()
	settings_panel._append_banner_text("X")
	_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(settings_panel.visible and not settings_panel.banner_editor.visible and settings_panel.draft["store_banner"] == "Ab", "Back must cancel only the banner edit")
	settings_panel.apply_button.pressed.emit()
	assert(banner.text == "Ab" and reverse.text == original_reverse, "Saving banner must preserve the reverse sign")
	assert(DeviceSettings.load_preferences(settings_path)["store_banner"] == "Ab")
	_open_settings()
	settings_panel.reset_button.pressed.emit()
	settings_panel.apply_button.pressed.emit()
	assert(banner.text == "Retro Rentals", "Reset defaults did not restore the banner")
	DirAccess.remove_absolute(settings_path)
	print("RETRO_RENTAL_SERVER_BANNER_OK")

func _test_visual_polish() -> void:
	var surfaces = preload("res://scripts/store_surfaces.gd")
	var maple: ImageTexture = surfaces.texture("maple")
	assert(maple.get_width() == 128 and maple == surfaces.texture("maple"), "Store texture was not shared")
	assert(full_store.geometry.find_child("Finish_carpet", true, false) != null, "Carpet finish missing")
	assert(full_store.geometry.find_child("Finish_vinyl", true, false) != null, "Lobby floor finish missing")
	assert(full_store.geometry.find_child("Finish_ceiling", true, false) != null, "Ceiling finish missing")
	if full_store.rack_count > 0:
		var shadows: MultiMeshInstance3D = full_store.geometry.find_child("BakedRackContactShadows", true, false)
		assert(is_instance_valid(shadows) and shadows.multimesh.instance_count >= full_store.rack_count + 5, "Rack and lobby fixture contact shadows are not batched")
	if full_store.rack_count > 0:
		var endcaps: MultiMeshInstance3D = full_store.geometry.find_child("NeighborhoodEndcaps", true, false)
		assert(is_instance_valid(endcaps) and endcaps.multimesh.instance_count == full_store.rack_count * 2, "Each full rack end should use the shared neighborhood finish")
	assert(full_store.cases[0].mesh == full_store.cases[1].mesh and full_store.covers[0].mesh == full_store.covers[1].mesh, "Case meshes are not shared")
	assert(not diagnostics.visible and diagnostics_button.text == "Show diagnostics", "Landing screen should be clean by default")
	_toggle_diagnostics()
	assert(diagnostics.visible and diagnostics_button.text == "Hide diagnostics", "Diagnostics became inaccessible")
	_toggle_diagnostics()
	assert(download_stage_labels.size() == 4, "Loading stage strip missing")
	assert(connect_button.get_theme_color("font_color") == RetroTheme.NAVY, "Primary menu action contrast missing")
	print("RETRO_RENTAL_VISUAL_RESOURCES_OK")

func _test_treats_stand() -> void:
	var counter := full_store.geometry.get_node_or_null("AshleysTreatsCounter") as MeshInstance3D
	var badge := full_store.geometry.get_node_or_null("AshleysTreatsBadge") as Sprite3D
	var sign_label := full_store.geometry.get_node_or_null("SignFront_ashley's_treats") as Label3D
	assert(counter != null and badge != null and badge.texture != null, "Lobby concession artwork is missing")
	assert(sign_label == null and full_store.geometry.get_node_or_null("SignBacking_ashley's_treats") == null and full_store.geometry.get_node_or_null("SignBack_ashley's_treats") == null, "Removed concession sign must not reappear")
	var treats_backing := full_store.geometry.get_node_or_null("AshleysTreatsSubtitleBacking") as MeshInstance3D
	var treats_subtitle := full_store.geometry.get_node_or_null("AshleysTreatsSubtitle") as Label3D
	assert(treats_backing != null and treats_subtitle != null and treats_subtitle.position.z > treats_backing.position.z)
	var queue_backing := full_store.geometry.get_node_or_null("CheckoutQueueBacking") as MeshInstance3D
	var checkout_backing := full_store.geometry.get_node_or_null("SignBacking_checkout") as MeshInstance3D
	assert(queue_backing != null and checkout_backing != null and checkout_backing.position.y > queue_backing.position.y)
	assert(full_store.checkout_count_labels.size() == 2)
	for label in full_store.checkout_count_labels:
		assert(is_equal_approx(label.position.y, queue_backing.position.y) and absf(label.position.z - queue_backing.position.z) < 0.2, "Queue lettering must be mounted on its board")
	var center: Vector3 = full_store.TREATS_POSITION
	assert(full_store._blocked(center), "Player can walk through the stand")
	assert(not full_store._blocked(Vector3(0, 3.4, center.z)), "Concession stand obstructs the entrance aisle")
	full_store._ensure_route_grid()
	assert(full_store.route_grid.is_point_solid(Vector2i(roundi(center.x / full_store.ROUTE_CELL), roundi(center.z / full_store.ROUTE_CELL))), "Shelf directions ignore the stand footprint")
	assert(not full_store.route_grid.is_point_solid(Vector2i(0, roundi(center.z / full_store.ROUTE_CELL))), "Concession stand blocks entrance directions")
	print("RETRO_RENTAL_TREATS_STAND_OK")

func _test_lobby_displays() -> void:
	var items: Array = []
	for i in range(24):
		items.append({"title": "Lobby Movie %02d" % i, "ratingKey": str(i), "type": "movie", "thumb": "/library/metadata/%d/thumb" % i, "addedAt": i, "audienceRating": float(24 - i)})
	full_store.show_catalog([{"title": "DRAMA", "items": items}])
	assert(full_store.lobby_displays.size() == 20, "Promotional stands must show ten picks and ten recent additions")
	var keys: Dictionary = {}
	var counts := {"STAFF PICKS": {1.0: 0, -1.0: 0}, "NEW RELEASES": {1.0: 0, -1.0: 0}}
	for display in full_store.lobby_displays:
		assert(not keys.has(display["key"]), "New and recommended titles unnecessarily overlap")
		keys[display["key"]] = true
		counts[display["department"]][display["side"]] += 1
		if display["department"] == "NEW RELEASES":
			assert(int(display["item"]["addedAt"]) >= 14, "New Releases did not use recently added movies")
		else:
			assert(int(display["item"]["audienceRating"]) >= 15, "Staff Picks did not prioritize ratings")
	for department in counts:
		assert(counts[department][1.0] == 5 and counts[department][-1.0] == 5, "Display needs five titles on each face")
	# Test actual sign geometry, not just the presence of two text strings.
	for id in ["checkout", "staff_picks", "new_releases"]:
		var backing: MeshInstance3D = full_store.geometry.find_child("SignBacking_" + id, true, false)
		var front: Label3D = full_store.geometry.find_child("SignFront_" + id, true, false)
		var back: Label3D = full_store.geometry.find_child("SignBack_" + id, true, false)
		assert(is_instance_valid(backing) and is_instance_valid(front) and is_instance_valid(back), "Missing opaque double-sided sign: " + id)
		var mesh: BoxMesh = backing.mesh
		assert(mesh.size.z > 0.0 and front.position.z > backing.position.z + mesh.size.z * 0.5 and back.position.z < backing.position.z - mesh.size.z * 0.5, "Sign lettering is not separated by backing")
		assert(not front.double_sided and not back.double_sided and not front.no_depth_test and not back.no_depth_test, "Reverse-side text can bleed through")
		assert(is_equal_approx(front.rotation.y, 0.0) and is_equal_approx(absf(back.rotation.y), PI), "Sign does not face both aisles")
		assert(front.text == back.text, "Front and back sign captions differ")
	for id in ["staff_picks", "new_releases"]:
		var base: MeshInstance3D = full_store.geometry.find_child("DisplayBase_" + id, true, false)
		assert(is_instance_valid(base) and (base.mesh as BoxMesh).size.z < 1.5 and (base.mesh as BoxMesh).size.x < 7.0, "Promotional display is too deep or wide")
	# Both faces remain eye-level and select the cover currently in front of the player.
	var image := Image.create(32, 48, false, Image.FORMAT_RGB8)
	image.fill(Color.SALMON)
	var rear_choice: Dictionary = {}
	for featured in full_store.lobby_displays:
		full_store.set_cover(featured["key"], image)
		for material in full_store.featured_materials[featured["key"]]:
			assert(material.albedo_texture != null, "Featured artwork did not reuse shelf cover")
		var position_value: Vector3 = featured["position"]
		var facing: float = featured["side"]
		full_store.camera.position = Vector3(position_value.x, 3.4, position_value.z + facing * 2.5)
		full_store.camera.rotation = Vector3(0, 0.0 if facing > 0.0 else PI, 0)
		assert(full_store._aimed_lobby_display().get("key", -1) == featured["key"], "TV remote cannot aim at a promotional case")
		full_store.camera.force_update_transform()
		var tap_target: Dictionary = full_store._touch_target(full_store.camera.unproject_position(position_value))
		assert(tap_target.get("item", {}).get("ratingKey", "") == featured["item"]["ratingKey"], "Touch ray cannot select a front/rear promotional case")
		full_store._update_info()
		assert(full_store.lobby_highlight.visible, "Aimed lobby case did not highlight")
		assert(is_equal_approx(absf(full_store.lobby_highlight.rotation.y), 0.0 if facing > 0.0 else PI), "Highlight faces the wrong aisle")
		full_store.camera.rotation.y += PI
		assert(full_store._aimed_lobby_display().is_empty(), "Lobby case selected while facing away")
		if facing < 0.0:
			rear_choice = featured
	for x in [full_store.STAFF_DISPLAY_X, full_store.NEW_DISPLAY_X]:
		assert(full_store._blocked(Vector3(x, 3.4, full_store.DISPLAY_Z)), "Walk collision missing at promotional display")
		assert(not full_store._blocked(Vector3(x, 3.4, full_store.DISPLAY_Z + 1.4)), "Old oversized collision blocks front aisle")
		assert(not full_store._blocked(Vector3(x, 3.4, full_store.DISPLAY_Z - 1.4)), "Old oversized collision blocks rear aisle")
	# Select a real rear-facing movie and verify its detail/back navigation.
	assert(not rear_choice.is_empty(), "No rear-facing case available")
	var rear_position: Vector3 = rear_choice["position"]
	var walking_position := Vector3(rear_position.x, 3.4, rear_position.z - 2.5)
	full_store.camera.position = walking_position
	full_store.camera.rotation = Vector3(0, PI, 0)
	full_store_session = true
	full_store._inspect()
	assert(plex_screen == "store_detail" and plex_text.text.contains(rear_choice["item"]["title"]), "Rear lobby case did not open title details")
	_plex_back()
	assert(full_store.active and not plex_panel.visible and full_store.camera.position.is_equal_approx(walking_position), "Back from lobby display did not resume walking at the same position")
	full_store_session = false
	full_store.hide_room()
	# A smaller collection still gets ten titles per stand when possible, without
	# repeating a title on the same stand.
	full_store.show_catalog([{"title": "DRAMA", "items": items.slice(0, 14)}])
	assert(full_store.lobby_displays.size() == 20, "Small collection left avoidable empty promotional slots")
	var per_department := {"STAFF PICKS": {}, "NEW RELEASES": {}}
	for display in full_store.lobby_displays:
		assert(not per_department[display["department"]].has(display["key"]), "Title repeated on the same stand")
		per_department[display["department"]][display["key"]] = true
	var saved_layout: Array = full_store.bays.duplicate(true)
	var new_titles: Array = []
	for n in range(80, 92):
		new_titles.append({"title": "Newly synced %d" % n, "ratingKey": str(n), "type": "movie",
			"thumb": "/library/metadata/%d/thumb" % n, "addedAt": n + 100,
			"originallyAvailableAt": Time.get_date_string_from_system()})
	var paths: Array = full_store.queue_feature_rotation(items + new_titles, 0)
	assert(full_store.featured_posters.size() == 8, "Four additional posters should be mounted away from the entrance")
	var display: Dictionary = full_store.lobby_displays.filter(func(slot): return slot["department"] == "NEW RELEASES")[0]
	assert(paths.has(str(display["pending"]["thumb"])), "Recently released title not queued")
	assert(int(display["item"]["ratingKey"]) < 80, "Promotion changed before the replacement cover was ready")
	for path in paths:
		full_store.set_feature_cover(path, image)
	assert(int(display["item"]["ratingKey"]) >= 80 and display["material"].albedo_texture != null, "Artwork and the selectable title must change together")
	assert(full_store.bays == saved_layout, "Feature rotation must not move any regular shelves")
	print("RETRO_RENTAL_ROTATING_FEATURES_OK")
	# Libraries with no movie artwork do not retain stale stands or collision.
	full_store.show_catalog([{"title": "TV SHOWS", "items": [{"title": "Show", "type": "show"}]}])
	assert(full_store.lobby_displays.is_empty() and full_store.featured_materials.is_empty(), "Catalog rebuild retained stale promotional artwork")
	assert(not full_store._blocked(Vector3(full_store.STAFF_DISPLAY_X, 3.4, full_store.DISPLAY_Z)), "Absent stand left invisible collision")
	print("RETRO_RENTAL_LOBBY_DISPLAYS_OK")

func _test_server_footer() -> void:
	_render_plex_source_choices([{"id": "one", "name": "Sven-A-Plex"}, {"id": "two", "name": "Wolfplex"}], false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(plex_list.get_child_count() == 2 and plex_footer.get_child_count() == 3)
	assert(plex_source_submit.get_parent() == plex_footer)
	var refresh := plex_footer.get_child(2) as Button
	assert(refresh.text == "Refresh server list" and plex_close.position.y == refresh.position.y)
	assert(plex_footer.get_global_rect().position.y >= plex_scroll.get_global_rect().end.y)
	plex_source_checks[0].button_pressed = true
	assert(not plex_source_submit.disabled and plex_source_checks[-1].get_node(plex_source_checks[-1].focus_neighbor_bottom) == plex_source_submit)
	assert(plex_source_submit.get_node(plex_source_submit.focus_neighbor_left) == plex_close)
	for focused in [plex_close, plex_source_submit, refresh, plex_source_checks[0]]:
		focused.grab_focus()
		_assert_footer_focus_highlight()
	print("RETRO_RENTAL_SERVER_FOOTER_OK")

func _assert_footer_focus_highlight() -> void:
	for child in plex_footer.get_children():
		var button := child as Button
		var style := button.get_theme_stylebox("normal") as StyleBoxFlat
		assert(style.bg_color == RetroTheme.color(RetroTheme.GOLD if button.has_focus() and not button.disabled else RetroTheme.PANEL), "Only the focused enabled footer button may use the accent fill")

func _test_detail_footer_layout(image: Image) -> void:
	var key := "912"
	var movie := {"type": "movie", "ratingKey": key, "title": "VHS Details", "tagline": "  A curious journey begins here.  ", "summary": "Long synopsis. ".repeat(220), "viewOffset": 120000, "duration": 600000}
	var previous_items := beta_items.duplicate()
	beta_items[key] = movie
	_show_details(movie, true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(is_instance_valid(movie_tagline) and movie_tagline.visible and movie_tagline.text == "A curious journey begins here.")
	assert(movie_tagline.get_parent() == detail_vhs.get_parent() and movie_tagline.get_global_rect().position.y >= detail_vhs.get_global_rect().end.y, "Tagline belongs beneath the VHS")
	_update_movie_tagline({"tagline": "A very long movie tagline ".repeat(20)})
	await get_tree().process_frame
	await get_tree().process_frame
	assert(movie_tagline.visible and movie_tagline.get_line_count() > 1 and movie_tagline.max_lines_visible == 4)
	assert(plex_close.text == "Back to shelf" and plex_footer.get_child_count() == 4)
	assert(resume_button.get_parent() == plex_footer and watch_button.get_parent() == plex_footer)
	assert(plex_footer.get_child(3).text.contains("rental queue"))
	assert(plex_footer.get_global_rect().end.y <= get_viewport().get_visible_rect().end.y, "Detail footer clipped off screen")
	assert(plex_footer.get_global_rect().position.y >= detail_synopsis_scroll.get_global_rect().end.y, "Footer overlaps synopsis")
	assert(detail_synopsis_scroll.get_v_scroll_bar().max_value > detail_synopsis_scroll.get_v_scroll_bar().page, "Long synopsis must scroll")
	for button in plex_footer.get_children():
		button.grab_focus()
		_assert_footer_focus_highlight()
	resume_button.grab_focus()
	assert(resume_button.get_node(resume_button.focus_neighbor_top) == detail_synopsis_scroll)
	_test_detail_remote_action(&"ui_up")
	assert(get_viewport().gui_get_focus_owner() == detail_synopsis_scroll, "Remote Up must focus the synopsis")
	_assert_footer_focus_highlight()
	_test_detail_remote_action(&"ui_down")
	assert(detail_synopsis_scroll.scroll_vertical > 0, "Remote must be able to scroll synopsis")
	_test_detail_remote_action(&"ui_right")
	assert(get_viewport().gui_get_focus_owner() == plex_footer.get_child(3), "Remote must return from synopsis to the action row")
	_test_detail_remote_action(&"ui_left")
	assert(get_viewport().gui_get_focus_owner() == watch_button, "Remote Left must reach Watch")
	_assert_footer_focus_highlight()
	plex_close.grab_focus()
	_set_resume_display(0)
	assert(resume_button.disabled)
	_assert_footer_focus_highlight()
	_set_resume_display(120000)
	assert(not resume_button.disabled)
	_assert_footer_focus_highlight()
	_poster_ready(poster_request_id, image)
	assert(detail_vhs.cover_material.albedo_texture == poster_view.texture, "VHS must use Plex cover image")
	_update_movie_tagline({"tagline": "   "})
	assert(not movie_tagline.visible, "Empty taglines must not occupy space")
	_update_movie_tagline({"tagline": "Fresh from Plex"})
	assert(movie_tagline.visible and movie_tagline.text == "Fresh from Plex")
	_show_details({"type": "movie", "ratingKey": "914", "title": "No tagline"}, true)
	assert(is_instance_valid(movie_tagline) and not movie_tagline.visible and movie_tagline.text.is_empty(), "Do not reuse another movie's tagline")
	_show_details({"type":"album", "_library_type":"audiobook", "ratingKey":"913", "title":"Test book", "summary":"An audiobook synopsis."}, true)
	await get_tree().process_frame
	assert(is_instance_valid(detail_vhs) and detail_vhs.disc_case and not poster_view.visible, "Audiobooks need a 3D CD case")
	assert(not is_instance_valid(movie_tagline), "Audiobooks must keep the existing case layout")
	print("RETRO_RENTAL_MOVIE_TAGLINE_OK")
	assert(plex_footer.get_children().any(func(button): return button.text == "Browse chapters"))
	for button in plex_footer.get_children():
		if not button.disabled:
			button.grab_focus()
			_assert_footer_focus_highlight()
	_poster_ready(poster_request_id, image)
	assert(detail_vhs.cover_material.albedo_texture == poster_view.texture)
	beta_items = previous_items
	print("RETRO_RENTAL_DETAIL_FOOTER_OK")

func _test_continue_list_layout() -> void:
	var previous_items := beta_items.duplicate()
	var was_offline: bool = plex.offline
	beta_items.clear()
	for i in range(12):
		beta_items[str(i + 1000)] = {"ratingKey": str(i + 1000), "type": "movie", "title": ("Long movie title with many words " if i % 2 == 0 else "Test movie ").repeat(18) + str(i), "viewOffset": 60000, "duration": 600000}
	plex.offline = true
	_show_continue_watching()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(plex_list.get_child_count() == 12 and plex_footer.get_child_count() == 1, "Continue list should have only the fixed Back button")
	var first := plex_list.get_child(0) as Button
	assert(first.clip_text and first.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS)
	assert(plex_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and plex_scroll.scroll_horizontal == 0)
	assert(plex_list.size.x <= plex_scroll.size.x, "Long titles expanded the list")
	assert(get_viewport().gui_get_focus_owner() == first)
	for i in range(9):
		_test_detail_remote_action(&"ui_down")
	await get_tree().process_frame
	assert(plex_scroll.scroll_vertical > 0 and plex_scroll.scroll_horizontal == 0, "Continue list must scroll vertically without losing cover art")
	var focused := get_viewport().gui_get_focus_owner()
	assert(is_instance_valid(focused) and focused.get_global_rect().position.x >= plex_scroll.get_global_rect().position.x - 1.0)
	plex.offline = was_offline
	beta_items = previous_items
	beta_continue_origin = false
	_clear_plex_list()
	assert(plex_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO and plex_scroll.scroll_horizontal == 0)
	print("RETRO_RENTAL_CONTINUE_LIST_OK")

func _test_detail_remote_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)
	event.pressed = false
	get_viewport().push_input(event)

func _test_detail_artwork(image: Image) -> void:
	_show_details({"title": "Cinematic Movie", "type": "movie", "ratingKey": "91", "thumb": "/library/metadata/91/thumb", "art": "/library/metadata/91/art", "duration": 6300000})
	assert(detail_background_path.ends_with("/art"), "Movie background missing from title detail")
	_poster_ready(poster_request_id, image)
	assert(poster_view.texture != null and not poster_status.visible, "Detail cover art did not appear")
	# Deliver a simulated successful background request without accessing Plex.
	poster_request_id += 1
	detail_background_request_id = poster_request_id
	_poster_ready(poster_request_id, image)
	assert(detail_backdrop.visible and detail_backdrop.texture != null, "Cinematic backdrop did not appear")
	var stale := poster_request_id
	_show_details({"title": "Episode", "type": "episode", "ratingKey": "92", "art": "/library/metadata/92/art"})
	assert(detail_background_path.is_empty() and not detail_backdrop.visible, "Episode should use thumbnail only")
	_poster_ready(stale, image)
	assert(not detail_backdrop.visible, "Stale detail artwork leaked across titles")

func _test_store_navigation() -> void:
	var nav: Control = full_store.navigation
	var initial_position: Vector3 = full_store.camera.position
	# A held TV remote key must move continuously and stop on release.
	var up := InputEventKey.new()
	up.keycode = KEY_UP
	up.pressed = true
	nav._input(up)
	for i in range(5):
		nav._process(0.05)
	assert(full_store.camera.position.z < initial_position.z - 1.0, "Held remote Up did not walk continuously")
	up.pressed = false
	nav._input(up)
	var stopped: Vector3 = full_store.camera.position
	nav._process(0.05)
	assert(full_store.camera.position.is_equal_approx(stopped), "Remote release did not stop walking")
	# The same held movement must work for a controller D-pad.
	var dpad := InputEventJoypadButton.new()
	dpad.button_index = JOY_BUTTON_DPAD_RIGHT
	dpad.pressed = true
	nav._input(dpad)
	nav._process(0.05)
	assert(full_store.camera.rotation_degrees.y < -1.0, "Controller D-pad did not turn")
	dpad.pressed = false
	nav._input(dpad)
	full_store.camera.position = initial_position
	full_store.camera.rotation = Vector3.ZERO
	# Headless runs use a small virtual window; exercise gestures at phone dimensions.
	nav.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	nav.size = Vector2(1280, 720)
	assert(nav._deadzone(Vector2(0.1, 0.1)) == Vector2.ZERO, "Stick drift was not filtered")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = nav._joystick_center() + Vector2(0, -nav._radius() * 0.85)
	touch.pressed = true
	assert(nav._touch_event(touch), "Virtual joystick did not capture touch")
	var look_touch := InputEventScreenTouch.new()
	look_touch.index = 1
	look_touch.position = Vector2(900, 350)
	look_touch.pressed = true
	assert(nav._touch_event(look_touch), "Second finger did not capture look gesture")
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = Vector2(940, 365)
	drag.relative = Vector2(40, 15)
	assert(nav._touch_event(drag), "Look drag was not accepted")
	nav._process(0.05)
	assert(full_store.camera.position.distance_to(initial_position) > 0.1 and full_store.camera.rotation_degrees.y < -1.0 and full_store.camera.rotation_degrees.x < -1.0, "Simultaneous touch move/look failed")
	touch.pressed = false
	nav._touch_event(touch)
	look_touch.pressed = false
	look_touch.position = drag.position
	nav._touch_event(look_touch)
	stopped = full_store.camera.position
	nav._process(0.05)
	assert(full_store.camera.position.is_equal_approx(stopped) and nav.joystick == Vector2.ZERO, "Released joystick kept moving")
	if full_store.rack_count > 0:
		var rack: Vector3 = full_store._rack_center(0)
		full_store.camera.position = rack + Vector3(0, 3.4, 1.75)
		full_store.camera.rotation = Vector3.ZERO
		stopped = full_store.camera.position
		full_store._move_camera(Vector2.UP, Vector2.ZERO, 0.05)
		assert(full_store.camera.position.is_equal_approx(stopped), "Continuous movement walked through a rack")
	full_store.camera.position = initial_position
	full_store.camera.rotation = Vector3.ZERO
	full_store.interaction_enabled = false
	assert(not nav.enabled and nav.joystick == Vector2.ZERO, "Loading did not disable navigation")
	full_store.interaction_enabled = true
	nav._set_touch_mode(false)
	nav.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Controller A opens a rack, D-pad moves the selection, and B resumes walking.
	var spot: Vector3 = full_store._bay_spot(2)
	full_store.camera.position = Vector3(spot.x, 3.4, spot.z)
	full_store.camera.rotation = Vector3(0, float(full_store.bays[2]["yaw"]), 0)
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	nav._input(accept)
	assert(full_store.browsing and full_store.selected_bay == 2, "Controller A did not browse rack")
	full_store.selected_slot = 3
	dpad.pressed = true
	nav._input(dpad)
	dpad.pressed = false
	nav._input(dpad)
	assert(full_store.selected_slot == 4, "Quick D-pad tap did not select next case")
	var cancel := InputEventJoypadButton.new()
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	nav._input(cancel)
	assert(not full_store.browsing and full_store.active, "Controller B did not resume walking")
	full_store.camera.position = initial_position
	full_store.camera.rotation = Vector3.ZERO

func _test_touch_selection() -> void:
	var nav: Control = full_store.navigation
	var original_position: Vector3 = full_store.camera.position
	var original_rotation: Vector3 = full_store.camera.rotation
	var spot: Vector3 = full_store._bay_spot(2)
	full_store.camera.position = Vector3(spot.x, 3.4, spot.z)
	full_store.camera.rotation = Vector3(0, float(full_store.bays[2]["yaw"]), 0)
	full_store.camera.force_update_transform()
	nav._set_touch_mode(true)
	await get_tree().process_frame
	# The camera is centered between covers; the left and right taps must
	# identify different actual cases, rather than reusing the crosshair.
	var face := Basis(Vector3.UP, float(full_store.bays[2]["yaw"]))
	var left_world: Vector3 = full_store._case_position(2, 13) + face * Vector3(0, 0, 0.085)
	var right_world: Vector3 = full_store._case_position(2, 16) + face * Vector3(0, 0, 0.085)
	var left: Vector2 = full_store.camera.unproject_position(left_world)
	var right: Vector2 = full_store.camera.unproject_position(right_world)
	assert(full_store._touch_target(left).get("slot", -1) == 13 and full_store._touch_target(right).get("slot", -1) == 16, "Touch selection did not distinguish left and right cases")
	var gap_world: Vector3 = (full_store._case_position(2, 14) + full_store._case_position(2, 15)) * 0.5 + face * Vector3(0, 0, 0.085)
	assert(full_store._touch_target(full_store.camera.unproject_position(gap_world)).is_empty(), "A tap between covers selected an unrelated movie")
	var toolbar: Vector2 = full_store.controls.get_child(4).get_global_rect().get_center()
	assert(nav._touch_over_ui(toolbar), "Touch selection did not protect the Select button")
	var touch := InputEventScreenTouch.new()
	touch.index = 5
	touch.position = left
	touch.pressed = true
	full_store_session = true
	assert(nav._touch_event(touch), "Left cover press was not captured")
	touch.pressed = false
	assert(nav._touch_event(touch), "Left cover release was not captured")
	assert(plex_panel.visible and plex_text.text.contains(str(full_store.bays[2]["items"][13]["title"])) and not full_store.browsing, "Walking tap did not open the touched movie directly")
	_plex_back()
	assert(full_store.active and not full_store.browsing and full_store.camera.position.is_equal_approx(spot + Vector3(0, 3.4, 0)), "Returning from direct touch selection changed walking state")
	# A cancelled gesture must never select a title.
	touch.position = right
	touch.pressed = true
	assert(nav._touch_event(touch), "Right cover press was not captured")
	touch.pressed = false
	touch.canceled = true
	nav._touch_event(touch)
	assert(not plex_panel.visible, "Cancelled touch opened a title")
	touch.canceled = false
	# A remote-style browse focus is optional; tapping another cover still
	# opens the touched movie, not the currently highlighted one.
	full_store._inspect()
	assert(full_store.browsing, "Remote-style selection did not enter browsing")
	var browse_world: Vector3 = full_store._case_position(2, 15) + face * Vector3(0, 0, 0.085)
	full_store.camera.force_update_transform()
	touch.position = full_store.camera.unproject_position(browse_world)
	touch.pressed = true
	assert(nav._touch_event(touch), "Browsing tap was not captured")
	touch.pressed = false
	nav._touch_event(touch)
	assert(plex_panel.visible and plex_text.text.contains(str(full_store.bays[2]["items"][15]["title"])), "Browsing tap opened the focused movie instead of the tapped title")
	_plex_back()
	full_store.go_back()
	full_store_session = false
	nav._set_touch_mode(false)
	full_store.camera.position = original_position
	full_store.camera.rotation = original_rotation
	print("RETRO_RENTAL_DIRECT_TOUCH_OK")

var storefront_geometry: Node3D
var menu_storefront := ""

func _build_scene() -> void:
	# Original, lightweight dusk storefront rendered by the engine—not an
	# unrelated mock-up. The same navy/gold language carries into the store.
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	add_child(camera)
	camera.position = Vector3(0, 3.3, 15)
	camera.look_at(Vector3(0, 2.5, -1.0))
	camera.fov = 52.0
	camera.current = true
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	RetroTheme.paint(environment, "background_color", Color("192b49"))
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("e9e4d7")
	environment.ambient_light_energy = 0.62
	camera.environment = environment
	_rebuild_menu_storefront(str(device_preferences["storefront"]))

func _rebuild_menu_storefront(design: String) -> void:
	if menu_storefront == design:
		return
	var was_visible := true
	if is_instance_valid(storefront_geometry):
		was_visible = storefront_geometry.visible
		remove_child(storefront_geometry)
		storefront_geometry.queue_free()
	menu_storefront = design
	storefront_geometry = Node3D.new()
	storefront_geometry.name = "StorefrontGeometry"
	add_child(storefront_geometry)
	storefront_geometry.visible = was_visible
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-46, -29, 0)
	light.light_color = Color("cbdcf5")
	light.light_energy = 0.82
	light.shadow_enabled = false
	storefront_geometry.add_child(light)
	_box(Vector3(70, 0.2, 40), Vector3(0, -0.15, 0), Color("172335"))
	_box(Vector3(18.5, 0.2, 5.2), Vector3(4.6, 0, 0.4), Color("b7b0a2"))
	_box(Vector3(18.5, 0.24, 0.16), Vector3(4.6, 0.03, 3.02), Color("ded4bd"))
	for x in [-2.0, 3.0, 8.0, 13.0]:
		_box(Vector3(0.10, 0.018, 4.3), Vector3(float(x), -0.027, 6.1), Color("d2b66e"))
	# Recessed window and entry geometry framed with warm facade bands.
	_box(Vector3(18.2, 6.1, 0.4), Vector3(4.6, 3.05, -2.9), Color("26354a"))
	_box(Vector3(18.2, 0.5, 2.0), Vector3(4.6, 6.1, -1.8), Color("101d32"))
	_box(Vector3(18.3, 1.85, 0.45), Vector3(4.6, 5.05, -1.0), Color("19385a"))
	_box(Vector3(18.4, 0.09, 0.53), Vector3(4.6, 5.95, -0.75), RetroTheme.GOLD, true)
	_box(Vector3(18.4, 0.09, 0.53), Vector3(4.6, 4.13, -0.75), RetroTheme.GOLD, true)
	_box(Vector3(18.6, 0.25, 1.2), Vector3(4.6, 4.02, -0.88), Color("101d32"))
	var logo := Sprite3D.new()
	logo.name = "StorefrontTicketLogo"
	logo.texture = RetroTheme.TICKET_LOGO
	logo.pixel_size = 1.48 / float(logo.texture.get_height())
	logo.position = Vector3(4.6, 5.12, -0.70)
	logo.shaded = false
	storefront_geometry.add_child(logo)
	for center in [-1.3, 10.5]:
		var x := float(center)
		_box(Vector3(6.75, 3.55, 0.24), Vector3(x, 1.9, -1.25), Color("172a3c"))
		_box(Vector3(6.48, 3.3, 0.12), Vector3(x, 1.9, -1.08), Color("3c5265"), true)
		_box(Vector3(6.48, 0.11, 0.18), Vector3(x, 3.47, -0.98), Color("fff1cf"), true)
		for frame_x in [-3.35, 0.0, 3.35]:
			_box(Vector3(0.12, 3.65, 0.3), Vector3(x + float(frame_x), 1.92, -0.89), Color("183148"))
		for level in range(3):
			var y := 0.67 + float(level) * 0.94
			_box(Vector3(6.2, 0.10, 0.35), Vector3(x, y, -0.82), Color("b5a17e"))
			for slot in range(12):
				var hue := fmod(float(slot * 11 + level * 7) * 0.071, 1.0)
				_box(Vector3(0.43, 0.64, 0.13), Vector3(x - 2.75 + float(slot) * 0.50, y + 0.37, -0.77), Color.from_hsv(hue, 0.38, 0.65))
		_box(Vector3(6.75, 0.22, 0.38), Vector3(x, 0.22, -0.7), Color("b8aa90"))
	for x in [-4.5, 2.12, 7.08, 13.65]:
		_box(Vector3(0.4, 4.13, 0.8), Vector3(float(x), 2.06, -0.91), Color("e0d1ae"))
		_box(Vector3(0.46, 0.32, 0.86), Vector3(float(x), 0.17, -0.91), Color("24425c"))
	for x in [3.42, 5.78]:
		_box(Vector3(2.26, 3.50, 0.2), Vector3(float(x), 1.84, -0.98), Color("182d43"))
		_box(Vector3(1.97, 2.48, 0.23), Vector3(float(x), 2.22, -0.83), Color("4c7181"), true)
		_box(Vector3(1.97, 0.08, 0.28), Vector3(float(x), 1.42, -0.69), Color("9eb5ba"))
		_box(Vector3(0.64, 0.09, 0.32), Vector3(float(x), 1.52, -0.65), RetroTheme.GOLD)
	_box(Vector3(4.82, 0.14, 0.35), Vector3(4.6, 3.67, -0.8), RetroTheme.GOLD, true)
	_menu_sign("OPEN", Vector3(5.79, 2.82, -0.69), 42, 0.010, Color("d7ebad"))
	for x in [-2.8, 0.6, 4.6, 8.6, 12.0]:
		_box(Vector3(0.78, 0.045, 0.4), Vector3(float(x), 3.86, -0.45), Color("fff1cf"), true)

	# Distinct silhouettes, not only paint swaps. Keep the same camera and logo.
	match menu_storefront:
		"superstore":
			_box(Vector3(18.8, 0.35, 2.65), Vector3(4.6, 4.02, -0.15), Color("e2d4b9"))
			_box(Vector3(18.8, 0.14, 0.16), Vector3(4.6, 3.94, 1.20), Color("e7ba66"), true)
			for x in [-4.3, 13.5]:
				_box(Vector3(0.42, 4.0, 0.42), Vector3(x, 1.95, 1.0), Color("e0d1ae"))
			for x in [0.7, 8.5]:
				_menu_sign("VIDEO", Vector3(x, 5.08, -0.68), 30, 0.012, Color("fff0d4"))
		"retro neon":
			for y in [4.32, 5.76, 6.14]:
				_box(Vector3(18.7, 0.075, 0.16), Vector3(4.6, y, -0.47), Color("ff71b6"), true)
			for x in [-4.25, 13.45]:
				_box(Vector3(0.10, 3.7, 0.13), Vector3(x, 1.97, -0.40), Color("8bd3bf"), true)
			_menu_sign("MOVIE NIGHT", Vector3(10.8, 3.80, -0.60), 31, 0.010, Color("ff9ed4"))
		"millennium":
			_box(Vector3(18.6, 0.38, 0.72), Vector3(4.6, 6.18, -0.65), Color("afc4cc"))
			for x in [-3.5, 0.0, 9.2, 12.7]:
				_box(Vector3(0.06, 3.45, 0.17), Vector3(x, 1.97, -0.48), Color("afc4cc"))
			_box(Vector3(5.15, 0.10, 2.0), Vector3(4.6, 3.82, 0.0), Color("8cb1bc"))
			_menu_sign("MOVIES & MORE", Vector3(10.7, 3.76, -0.56), 27, 0.010, Color("eaf5ff"))

func _menu_sign(caption: String, location: Vector3, font: int, pixels: float, tint: Color) -> void:
	var sign := Label3D.new()
	sign.text = caption
	sign.font_size = font
	sign.pixel_size = pixels
	sign.position = location
	sign.modulate = tint
	sign.outline_size = 5
	storefront_geometry.add_child(sign)

func _box(size: Vector3, location: Vector3, color: Color, unlit: bool = false) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	var architectural_colors := {
		Color("26354a"): "facade", Color("19385a"): "fascia",
		Color("e0d1ae"): "facade", Color("3c5265"): "window", Color("4c7181"): "window",
		Color("101d32"): "band", Color("183148"): "metal", Color("182d43"): "metal",
		Color("b8aa90"): "panel", Color("b5a17e"): "panel"
	}
	if architectural_colors.has(color):
		color = StorefrontDesign.finish(menu_storefront, architectural_colors[color], color)
	RetroTheme.paint(material, "albedo_color", color)
	material.roughness = 0.9
	if unlit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	instance.mesh = mesh
	instance.position = location
	storefront_geometry.add_child(instance)

func _build_interface() -> void:
	var canvas := CanvasLayer.new()
	main_canvas = canvas
	add_child(canvas)
	# Dark-to-clear scrim leaves the 3D shop visible while the left menu
	# remains legible on a TV, including devices with low contrast displays.
	var scrim := TextureRect.new()
	var gradient := Gradient.new()
	menu_scrim_gradient = gradient
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.65, 1.0])
	gradient.colors = PackedColorArray([Color(0.025, 0.045, 0.08, 1), Color(0.025, 0.045, 0.08, 0.94), Color(0.025, 0.045, 0.08, 0.12), Color(0.025, 0.045, 0.08, 0.04)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(1.0, 0.0)
	scrim.texture = texture
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	canvas.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 36)
	var row := HBoxContainer.new()
	margin.add_child(row)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = 440
	layout.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	layout.add_theme_constant_override("separation", 10)
	row.add_child(layout)
	var brand := RetroTheme.logo(100)
	brand.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	layout.add_child(brand)
	status = Label.new()
	status.text = "Connect Plex or explore the demo store without an account."
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 21)
	status.add_theme_color_override("font_color", RetroTheme.MUTED)
	layout.add_child(status)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	menu = VBoxContainer.new()
	menu.add_theme_constant_override("separation", 10)
	layout.add_child(menu)
	connect_button = _button("Connect Plex", _connect_from_menu, true)
	demo_button = _button("Explore Demo Store", _open_demo_store)
	settings_button = _button("Settings", _open_settings)
	diagnostics_button = _button("Show diagnostics", _toggle_diagnostics)
	exit_button = _button("Exit", func(): get_tree().quit())
	diagnostics = Label.new()
	diagnostics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diagnostics.add_theme_font_size_override("font_size", 15)
	diagnostics.add_theme_color_override("font_color", RetroTheme.MUTED)
	layout.add_child(diagnostics)
	diagnostics.visible = diagnostics_visible
	var help := Label.new()
	help.text = "Remote or controller: Select  •  Phone: tap"
	help.add_theme_font_size_override("font_size", 16)
	help.add_theme_color_override("font_color", RetroTheme.MUTED)
	layout.add_child(help)
	connect_button.grab_focus()

func _button(text: String, callback: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(400, 56)
	button.add_theme_font_size_override("font_size", 23)
	RetroTheme.button(button, primary)
	button.pressed.connect(callback)
	menu.add_child(button)
	return button

func _apply_device_preferences() -> void:
	device_preferences = DeviceSettings.validate(device_preferences)
	RetroTheme.use_palette(device_preferences["primary_color"], device_preferences["alternate_color"])
	var tint := RetroTheme.color(Color(0.025, 0.045, 0.08))
	menu_scrim_gradient.colors = PackedColorArray([tint, Color(tint, 0.94), Color(tint, 0.12), Color(tint, 0.04)])
	_rebuild_menu_storefront(str(device_preferences["storefront"]))
	var graphics: String = device_preferences["graphics"]
	full_store.storefront = str(device_preferences["storefront"])
	full_store.fixture_detail = graphics
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_apply_aa_test(graphics, full_store.visible or store_room.visible)
	Engine.max_fps = int(device_preferences["fps"])
	full_store.set_banner_text("DEMO STORE" if demo_mode else str(device_preferences["store_banner"]))
	full_store.set_contact_shadows_enabled(device_preferences["shadows"] == "on" or (device_preferences["shadows"] == "preset" and graphics != "performance"))
	full_store.camera.far = float(device_preferences["distance"])
	full_store.cover_resolution = DeviceSettings.shelf_resolution(int(device_preferences["cover_resolution"]))
	full_store.rack_fill = int(device_preferences["rack_fill"])
	var lighting: float = {"dim": 0.75, "standard": 1.0, "bright": 1.25}[device_preferences["lighting"]]
	full_store.lighting_multiplier = lighting
	if full_store.camera.environment != null:
		full_store.camera.environment.ambient_light_energy = 0.78 * lighting
	store_room.store_camera.environment.ambient_light_energy = 0.75 * lighting
	if is_instance_valid(plex):
		plex.http_timeout = float(device_preferences["timeout"])
		plex.artwork_quality = str(device_preferences["artwork"])
	artwork_concurrency = int(device_preferences["download_workers"])
	for room in [full_store, store_room]:
		room.walk_multiplier = float(device_preferences["walk"])
		room.look_multiplier = float(device_preferences["look"])
		room.invert_y = bool(device_preferences["invert_y"])
	if is_instance_valid(diagnostics):
		_update_diagnostics()

# Keep the MSAA experiment independent of the render scaling path which
# previously produced stretched frames or crashes on some Android devices.
func _apply_aa_test(graphics: String, store_rendering: bool = false) -> void:
	var viewport := get_viewport()
	var requested := Viewport.MSAA_DISABLED
	if store_rendering:
		match aa_test_samples:
			2: requested = Viewport.MSAA_2X
			4: requested = Viewport.MSAA_4X
	var changed := viewport.msaa_3d != requested
	if changed:
		# Disable multisampling before resizing or changing sample count.
		viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.scaling_3d_scale = 1.0 if requested != Viewport.MSAA_DISABLED else float(DeviceSettings.RENDER_SCALE[graphics])
	if changed:
		viewport.msaa_3d = requested
		print("Retro Rental AA test: %s | 3D scale: %.2f | GPU: %s" % [_aa_test_label(), viewport.scaling_3d_scale, RenderingServer.get_video_adapter_name()])

func _aa_test_label() -> String:
	match get_viewport().msaa_3d:
		Viewport.MSAA_2X: return "2x MSAA"
		Viewport.MSAA_4X: return "4x MSAA"
	return "Off"

func _open_settings() -> void:
	if settings_panel.visible or plex_panel.visible or not load_phase.is_empty():
		return
	settings_origin = "menu"
	if full_store.active and full_store.interaction_enabled:
		# Retain the entire store and keep in-flight cover uploads alive, but
		# release movement input while the modal owns focus.
		settings_origin = "full"
		full_store.interaction_enabled = false
		full_store.overlay.visible = false
	elif store_room.active:
		settings_origin = "shelf"
		store_room.pause_room()
	main_canvas.visible = false
	settings_panel.open(device_preferences, aa_test_samples)
	settings_panel.set_media_libraries_available(not demo_mode and not plex.offline and not plex.server_url.is_empty() and not beta_libraries.is_empty())

func _open_media_libraries_from_settings() -> void:
	if demo_mode or plex.offline or beta_libraries.is_empty():
		return
	library_picker_origin = "store" if settings_origin == "full" else "manage"
	settings_panel.hide()
	settings_origin = ""
	if full_store.active:
		full_store.pause_room()
	_cancel_full_workers()
	_read_library_modes()
	_render_library_selection()

func _save_settings(values: Dictionary) -> void:
	if not settings_panel.visible:
		return
	var safe := DeviceSettings.validate(values)
	var result := DeviceSettings.save_preferences(safe, settings_path)
	if result != OK:
		settings_panel.show_error("Could not save device settings. Please try again.")
		return
	var refresh_layout: bool = device_preferences["departments"] != safe["departments"] and full_store_session and not store_catalog_items.is_empty()
	var refresh_appearance: bool = device_preferences["storefront"] != safe["storefront"]
	device_preferences = safe
	var requested_aa = values.get("aa_test", aa_test_samples)
	aa_test_samples = requested_aa if requested_aa is int and requested_aa in [0, 2, 4] else 0
	_apply_device_preferences()
	if refresh_layout:
		_refresh_store_layout()
	elif refresh_appearance:
		_rebuild_visible_store()
	_close_settings()

func _close_settings() -> void:
	if not settings_panel.visible or settings_panel.close_banner_editor():
		return
	settings_panel.visible = false
	get_viewport().gui_release_focus()
	match settings_origin:
		"full":
			full_store.interaction_enabled = true
			full_store.overlay.visible = true
			full_store._update_info()
		"shelf":
			store_room.resume_room()
			_start_shelf_posters()
		_:
			main_canvas.visible = true
			settings_button.grab_focus()
	settings_origin = ""

func _toggle_diagnostics() -> void:
	diagnostics_visible = not diagnostics_visible
	diagnostics.visible = diagnostics_visible
	diagnostics_button.text = "Hide diagnostics" if diagnostics_visible else "Show diagnostics"

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		last_input = "Touch"
	elif event is InputEventKey and event.pressed:
		last_input = "Key: " + OS.get_keycode_string(event.keycode)
	elif event is InputEventJoypadButton and event.pressed:
		last_input = "Remote/controller button: " + str(event.button_index)
	elif event is InputEventMouseButton and event.pressed:
		last_input = "Pointer/touch"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if is_instance_valid(store_overview) and store_overview.visible:
			_close_store_overview()
		elif settings_panel != null and settings_panel.visible:
			_close_settings()
		elif plex_panel != null and plex_panel.visible:
			_plex_back()
		else:
			_focus_exit()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED]:
		app_in_foreground = what == NOTIFICATION_APPLICATION_RESUMED
		_refresh_store_music()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if is_instance_valid(store_overview) and store_overview.visible:
			_close_store_overview()
		elif settings_panel != null and settings_panel.visible:
			_close_settings()
		elif full_store != null and full_store.active and full_store.interaction_enabled:
			full_store.go_back()
		elif store_room != null and store_room.active:
			store_room.go_back()
		elif plex_panel != null and plex_panel.visible:
			_plex_back()
		else:
			_focus_exit()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()

func _focus_exit() -> void:
	exit_button.grab_focus()
	status.text = "Select Exit to close Retro Rental."

func _store_atmosphere_active() -> bool:
	return app_in_foreground and full_store.active and full_store.interaction_enabled and not plex_panel.visible

func _refresh_store_music() -> void:
	if not is_instance_valid(store_music):
		return
	var music_level: String = device_preferences.get("store_music", "off")
	if music_level == "off":
		if store_music.playing or store_music.stream_paused:
			store_music.stop()
			store_music.stream_paused = false
		return
	var walking := _store_atmosphere_active()
	if not walking:
		if store_music.playing and not store_music.stream_paused:
			store_music.stream_paused = true
		return
	store_music.volume_db = -15.0 if music_level == "medium" else -23.0
	if store_music.stream_paused:
		store_music.stream_paused = false
	elif not store_music.playing:
		store_music.play()

func _test_theme_preferences() -> void:
	var blue := RetroTheme.NAVY
	var gold := RetroTheme.GOLD
	var menu_style := connect_button.get_theme_stylebox("normal") as StyleBoxFlat
	assert(menu_style.bg_color == gold, "Blue and Gold must remain the default theme")
	var original_nodes: int = full_store.geometry.get_child_count()
	var primary_material: StandardMaterial3D
	var alternate_material: StandardMaterial3D
	for child in full_store.geometry.get_children():
		if child is MeshInstance3D and child.mesh is PrimitiveMesh and child.mesh.material is StandardMaterial3D:
			var material: StandardMaterial3D = child.mesh.material
			if material.albedo_color == Color("244a80"):
				primary_material = material
			elif material.albedo_color == gold:
				alternate_material = material
	assert(primary_material != null and alternate_material != null, "Can't test real store geometry colors")
	_open_settings()
	var primary_button: Button = settings_panel.choices["primary_color"]
	var alternate_button: Button = settings_panel.choices["alternate_color"]
	assert(get_viewport().gui_get_focus_owner() == primary_button and primary_button.get_node(primary_button.focus_neighbor_bottom) == alternate_button and alternate_button.get_node(alternate_button.focus_neighbor_right) == settings_panel.apply_button, "A remote must reach both color choices")
	primary_button.pressed.emit()
	alternate_button.pressed.emit()
	assert(settings_panel.preview_surface.bg_color == RetroTheme.PRIMARY_COLORS["forest"] and settings_panel.preview_accent.bg_color == RetroTheme.ALTERNATE_COLORS["aqua"], "Draft preview must reflect both color choices")
	assert(menu_style.bg_color == gold and alternate_material.albedo_color == gold, "Unsaved colors leaked into the app")
	settings_panel.cancel_button.pressed.emit()
	assert(not settings_panel.visible and device_preferences["primary_color"] == "blue", "Cancel saved the draft")
	_open_settings()
	primary_button.pressed.emit()
	alternate_button.pressed.emit()
	settings_panel.apply_button.pressed.emit()
	var saved := DeviceSettings.load_preferences(settings_path)
	assert(saved["primary_color"] == "forest" and saved["alternate_color"] == "aqua", "Theme settings did not persist")
	assert(menu_style.bg_color == RetroTheme.ALTERNATE_COLORS["aqua"], "Existing menu controls did not update")
	assert(full_store.geometry.get_child_count() == original_nodes and alternate_material.albedo_color == RetroTheme.ALTERNATE_COLORS["aqua"] and primary_material.albedo_color != Color("244a80"), "Store trim should recolor without rebuilding")
	assert(RetroTheme.color(Color("62f4ce")) == Color("62f4ce"), "The route color should not change")
	for primary in RetroTheme.PRIMARY_OPTIONS:
		for alternate in RetroTheme.ALTERNATE_OPTIONS:
			var base := RetroTheme.palette_color(blue, primary, alternate)
			var raised := RetroTheme.palette_color(RetroTheme.PANEL, primary, alternate)
			var accent := RetroTheme.palette_color(gold, primary, alternate)
			var hover := RetroTheme.palette_color(Color("254b6a"), primary, alternate)
			assert(_theme_contrast(base, accent) >= 4.5 and _theme_contrast(raised, RetroTheme.CREAM) >= 4.5 and _theme_contrast(raised, accent) >= 4.5 and _theme_contrast(hover, RetroTheme.CREAM) >= 4.5,
				"Theme pairing failed contrast: %s and %s" % [primary, alternate])
	_open_settings()
	settings_panel.reset_button.pressed.emit()
	settings_panel.apply_button.pressed.emit()
	assert(menu_style.bg_color == gold and primary_material.albedo_color == Color("244a80"), "Reset did not restore the classic theme")
	assert(DeviceSettings.validate({"primary_color": "invalid", "alternate_color": 5}) == DeviceSettings.DEFAULTS, "Invalid color names must fall back to Blue and Gold")
	print("RETRO_RENTAL_THEME_PALETTE_OK")

func _theme_contrast(a: Color, b: Color) -> float:
	var first := a.srgb_to_linear().get_luminance()
	var second := b.srgb_to_linear().get_luminance()
	return (maxf(first, second) + 0.05) / (minf(first, second) + 0.05)

func _test_store_music() -> void:
	assert(DeviceSettings.validate({"store_music": "invalid"})["store_music"] == "off", "Invalid music preference must default to Off")
	assert(DeviceSettings.validate({"store_music": "medium"})["store_music"] == "medium", "Music level was not retained")
	assert(store_music.stream is AudioStreamOggVorbis and store_music.stream.loop and store_music.stream.get_length() > 10.0, "Original music must be a looping audio asset")
	device_preferences["store_music"] = "low"
	_refresh_store_music()
	assert(store_music.playing and is_equal_approx(store_music.volume_db, -23.0), "Store music did not start at the Low level")
	_open_settings()
	_refresh_store_music()
	assert(store_music.stream_paused, "Music leaked into Settings")
	_close_settings()
	_refresh_store_music()
	assert(not store_music.stream_paused, "Music did not resume after Settings")
	_notification(NOTIFICATION_APPLICATION_PAUSED)
	assert(store_music.stream_paused, "Music leaked into the background")
	_notification(NOTIFICATION_APPLICATION_RESUMED)
	assert(not store_music.stream_paused, "Music did not resume in the foreground")
	full_store.pause_room()
	_refresh_store_music()
	assert(store_music.stream_paused, "Music leaked into Plex screens or native playback")
	full_store.resume_room()
	device_preferences["store_music"] = "off"
	_refresh_store_music()
	assert(not store_music.playing and not store_music.stream_paused, "Turning off music did not clear playback")
	print("RETRO_RENTAL_STORE_MUSIC_OK")

func _process(delta: float) -> void:
	_refresh_store_music()
	_refresh_download_overlay()
	if not retry_queue.is_empty() and _full_active_count() < _poster_worker_limit():
		for request in retry_queue:
			if int(request["due_ms"]) <= Time.get_ticks_msec():
				_schedule_full_pump()
				break
	_tick_catalog_sync()
	if pending_store_update:
		_apply_store_inventory()
	elapsed += delta
	if elapsed >= 0.5:
		elapsed = 0.0
		_update_diagnostics()
		if is_instance_valid(resume_button) and plex_panel.visible:
			_update_resume_button()
			_poll_episode_navigation()

func _update_diagnostics() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if store_room != null and store_room.active:
		store_room.diagnostics_label.text = diagnostics.text if diagnostics_visible else ""
	if full_store != null and full_store.active:
		full_store.diagnostics_label.text = diagnostics.text if diagnostics_visible else ""
	diagnostics.text = "GPU: %s\nRenderer: %s | FPS: %d\nViewport: %d x %d | Window: %s\n%s" % [
		RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_method(),
		Engine.get_frames_per_second(),
		int(viewport_size.x), int(viewport_size.y),
		str(DisplayServer.window_get_size()), last_input]
	diagnostics.text += "\nGraphics: %s | 3D scale: %d%% | FPS limit: %s" % [
		str(device_preferences["graphics"]).capitalize(),
		roundi(get_viewport().scaling_3d_scale * 100.0),
		"Display default" if Engine.max_fps == 0 else str(Engine.max_fps)]
	diagnostics.text += "\nAA test: " + _aa_test_label() + " active | requested: " + ("Off" if aa_test_samples == 0 else "%dx MSAA" % aa_test_samples) + " (session only)"
	if OS.get_name() == "Android":
		var bridge = Engine.get_singleton("RetroRentalVault") if Engine.has_singleton("RetroRentalVault") else null
		diagnostics.text += "\nPlayback bridge: " + _playback_bridge_mode(bridge, "restart").capitalize()
		diagnostics.text += " | Resume lookup: " + ("Ready" if _native_has_method(bridge, &"previewResume") else "Unavailable")
	if fire_tv_stick:
		diagnostics.text += "\nFire TV Stick: all shelf covers load in the background"
	if not last_artwork_summary.is_empty():
		diagnostics.text += "\n" + last_artwork_summary


func _build_plex_interface() -> void:
	plex = preload("res://scripts/plex_service.gd").new()
	add_child(plex)
	plex.message.connect(_plex_message)
	plex.pin_ready.connect(_plex_pin)
	plex.servers_ready.connect(_plex_servers)
	plex.server_connection_failed.connect(_plex_server_connection_failed)
	plex.connected.connect(_plex_connected)
	plex.libraries_ready.connect(_libraries_for_store)
	plex.store_inventory_ready.connect(_store_inventory_ready)
	plex.background_inventory_ready.connect(_background_catalog_ready)
	plex.background_inventory_failed.connect(_background_catalog_failed)
	plex.store_inventory_preview.connect(_store_inventory_preview)
	plex.store_inventory_error.connect(_store_inventory_error)
	plex.store_inventory_progress.connect(_store_inventory_progress)
	plex.store_children_ready.connect(_store_children_ready)
	plex.page_ready.connect(_show_page)
	plex.browse_error.connect(_browse_error)
	plex.poster_ready.connect(_poster_ready)
	plex.poster_failed.connect(_poster_failed)
	plex.restore_started.connect(_restore_started)
	plex.restore_problem.connect(_restore_problem)
	_build_offline_badge()
	plex.offline_changed.connect(_offline_changed)
	plex.offline_store_ready.connect(_open_offline_store)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	plex_panel = PanelContainer.new()
	var plex_background := StyleBoxFlat.new()
	RetroTheme.paint(plex_background, "bg_color", RetroTheme.NAVY)
	plex_panel.add_theme_stylebox_override("panel", plex_background)
	layer.add_child(plex_panel)
	plex_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# A muted backdrop sits behind the entire detail page; it never captures input.
	detail_backdrop = TextureRect.new()
	detail_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	detail_backdrop.modulate = Color(0.35, 0.40, 0.50, 0.58)
	detail_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_backdrop.hide()
	plex_panel.add_child(detail_backdrop)
	var margins := MarginContainer.new()
	plex_panel.add_child(margins)
	for edge in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 48)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margins.add_child(layout)
	plex_text = Label.new()
	plex_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plex_text.add_theme_font_size_override("font_size", 32)
	RetroTheme.ink(plex_text, "font_color", RetroTheme.GOLD)
	layout.add_child(plex_text)
	loading_bar = ProgressBar.new()
	loading_bar.custom_minimum_size.y = 26
	loading_bar.show_percentage = true
	RetroTheme.progress(loading_bar)
	loading_bar.visible = false
	layout.add_child(loading_bar)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	layout.add_child(body)
	var scroll := ScrollContainer.new()
	plex_scroll = scroll
	scroll.follow_focus = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	plex_list = VBoxContainer.new()
	plex_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plex_list.add_theme_constant_override("separation", 8)
	scroll.add_child(plex_list)
	# Only Library Selection uses this fixed, non-scrolling action column.
	plex_actions = VBoxContainer.new()
	plex_actions.custom_minimum_size.x = 350
	plex_actions.add_theme_constant_override("separation", 12)
	body.add_child(plex_actions)
	plex_actions.hide()
	plex_footer = HBoxContainer.new()
	plex_footer.add_theme_constant_override("separation", 8)
	layout.add_child(plex_footer)
	var close := Button.new()
	close.text = "Back"
	close.custom_minimum_size = Vector2(320, 56)
	_brand_button(close)
	close.pressed.connect(_plex_footer_back)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plex_footer.add_child(close)
	plex_close = close
	_build_download_overlay(layer)
	plex_panel.visible = false

func _clear_plex_list() -> void:
	# Restore the ordinary full-width layout whenever a Plex screen is rebuilt.
	plex_actions.hide()
	plex_footer.show()
	plex_close.show()
	plex_close.text = "Back"
	plex_close.custom_minimum_size = Vector2(320, 56)
	plex_close.remove_theme_font_size_override("font_size")
	plex_close.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	plex_close.focus_neighbor_top = NodePath()
	plex_close.focus_neighbor_bottom = NodePath()
	plex_close.focus_neighbor_left = NodePath()
	plex_close.focus_neighbor_right = NodePath()
	var footer_focus_style := _style_footer_focus.bind(plex_close)
	if plex_close.focus_entered.is_connected(footer_focus_style):
		plex_close.focus_entered.disconnect(footer_focus_style)
		plex_close.focus_exited.disconnect(footer_focus_style)
	_brand_button(plex_close)
	for child in plex_footer.get_children():
		if child != plex_close:
			plex_footer.remove_child(child)
			child.queue_free()
	plex_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	plex_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	plex_scroll.scroll_horizontal = 0
	plex_scroll.scroll_vertical = 0
	plex_list.size_flags_vertical = Control.SIZE_FILL
	detail_back_action = Callable()
	detail_synopsis_scroll = null
	detail_vhs = null
	plex_source_submit = null
	library_rows.clear()
	library_cancel = null
	library_submit = null
	for child in plex_actions.get_children():
		plex_actions.remove_child(child)
		child.queue_free()
	playback_status = null
	playback_requesting = false
	resume_button = null
	watch_button = null
	resume_position = 0
	resume_preview = {}
	resume_key = ""
	resume_kind = ""
	tv_thumb_queue.clear()
	tv_thumb_button = null
	page_preloading = false
	shelf_queue.clear()
	shelf_request_id = -1
	poster_request_id += 1
	plex.cancel_poster()
	poster_view = null
	poster_status = null
	movie_tagline = null
	detail_background_path = ""
	detail_background_request_id = -1
	detail_backdrop.hide()
	detail_backdrop.texture = null
	for child in plex_list.get_children():
		plex_list.remove_child(child)
		child.queue_free()

func _connect_from_menu() -> void:
	if demo_mode:
		_close_plex()
	var returning: bool = full_store_session and not full_sections.is_empty() and (plex.offline or not plex.server_url.is_empty())
	_open_plex(not returning)

func _open_demo_store() -> void:
	# Cancel only the live Plex session. Never erase saved credentials or its cache.
	_close_plex()
	demo_mode = true
	offline_badge.hide()
	for button in [full_logout_button, beta_continue_button, beta_manage_button]:
		if is_instance_valid(button):
			button.hide()
	plex_screen = "store_loading"
	main_canvas.hide()
	plex_panel.show()
	full_stack.clear()
	full_sections.clear()
	beta_libraries.clear()
	store_catalog_items = DemoCatalog.items()
	store_catalog_collections = [{"title": DemoCatalog.WATCH_SHELF, "items": store_catalog_items.filter(func(item): return bool(item.get("_demo_playable", false)))}]
	_index_beta_catalog(store_catalog_items, [])
	_sync_rental_scope()
	full_sections = _sections_for_current_layout()
	full_store.set_banner_text("DEMO STORE")
	full_queue.clear()
	full_background.clear()
	fallback_paths.clear()
	preload_failed.clear()
	_reset_artwork_retry_stats()
	feature_rotate_at = Time.get_ticks_msec() + FEATURE_ROTATE_MS
	warm_catalog_start = true
	load_phase = "building"
	_prepare_store_display.call_deferred()

func _open_plex(pick_servers: bool = false) -> void:
	_reset_phase3_navigation()
	beta_continue_origin = false
	if not pick_servers and full_store_session and not full_sections.is_empty() and (plex.offline or not plex.server_url.is_empty()):
		plex_panel.visible = false
		main_canvas.visible = false
		_set_original_scene_visible(false)
		full_request_id = -1
		_adopt_staged_catalog()
		full_store.show_catalog(full_sections)
		_open_store_overview()
		if not ("--smoke-test" in OS.get_cmdline_user_args()):
			_schedule_full_pump()
		return
	main_canvas.hide()
	plex_screen = "connect"
	plex_panel.visible = true
	_clear_plex_list()
	plex.resume_or_signin(pick_servers)

func _close_plex() -> void:
	var leaving_demo := demo_mode
	demo_mode = false
	_reset_catalog_sync()
	store_overview.hide()
	_reset_phase3_navigation()
	beta_continue_origin = false
	tv_list_key = ""
	tv_list_stack.clear()
	tv_list_items.clear()
	load_phase = ""
	if download_overlay:
		download_overlay.hide()
	if loading_bar:
		loading_bar.visible = false
	_cancel_full_workers()
	full_background.clear()
	pending_store_update = false
	pending_sections.clear()
	pending_items.clear()
	if full_store != null and full_store.visible:
		full_store.hide_room()
	full_store_session = false
	store_catalog_items.clear()
	store_catalog_collections.clear()
	full_queue.clear()
	full_request_id = -1
	page_preloading = false
	shelf_queue.clear()
	shelf_request_id = -1
	plex.cancel()
	plex_panel.visible = false
	_apply_aa_test(str(device_preferences["graphics"]))
	main_canvas.visible = true
	_set_original_scene_visible(true)
	(get_node("Camera3D") as Camera3D).current = true
	connect_button.text = "Connect Plex"
	if leaving_demo:
		for button in [full_logout_button, beta_continue_button, beta_manage_button]:
			if is_instance_valid(button):
				button.hide()
		beta_items.clear()
		beta_neighbors.clear()
		beta_libraries.clear()
		full_sections.clear()
		rental_scope = ""
		rental_keys.clear()
		full_store.set_rental_count(0)
		full_store.set_banner_text(str(device_preferences["store_banner"]))
		status.text = "Connect Plex or explore the demo store without an account."
	connect_button.grab_focus()

func _restore_started() -> void:
	plex_screen = "connect"
	plex_panel.visible = true
	load_phase = "reconnect"
	_begin_download_stats()
	plex_text.text = "Reconnecting to Plex…"
	_refresh_download_overlay()

func _restore_problem(text: String) -> void:
	load_phase = ""
	download_overlay.hide()
	plex_text.text = text
	_clear_plex_list()
	_browse_button("Retry saved session", plex.restore_session.bind(true)).grab_focus()
	_browse_button("Clear saved session and sign in", _clear_and_signin)

func _clear_and_signin() -> void:
	if not plex.forget_session():
		_restore_problem("Could not remove the saved session. Please retry.")
		return
	plex.start()

func _logout() -> void:
	_reset_catalog_sync()
	_reset_phase3_navigation()
	load_phase = ""
	if loading_bar:
		loading_bar.visible = false
	pending_store_update = false
	pending_sections.clear()
	pending_items.clear()
	if not plex.forget_session():
		_restore_problem("Could not remove the saved session. Please retry.")
		return
	_cancel_full_workers()
	full_background.clear()
	full_store_session = false
	store_catalog_items.clear()
	store_catalog_collections.clear()
	full_sections.clear()
	full_queue.clear()
	if is_instance_valid(full_logout_button):
		full_logout_button.visible = false
	if is_instance_valid(beta_continue_button):
		beta_continue_button.hide()
		beta_manage_button.hide()
	beta_items.clear()
	beta_neighbors.clear()
	rental_keys.clear()
	rental_scope = ""
	full_store.set_rental_count(0)
	plex_panel.visible = false
	connect_button.text = "Connect Plex"
	_apply_aa_test(str(device_preferences["graphics"]))
	main_canvas.show()
	status.text = "Signed out. Connect Plex to sign in again."
	connect_button.grab_focus()

func _plex_message(text: String) -> void:
	plex_text.text = text
	if text.begins_with("Testing secure connections"):
		if plex_list.get_child_count() > 0:
			_clear_plex_list()
		return
	if load_phase == "reconnect":
		if text.begins_with("Restoring") or text.begins_with("Finding") or text.begins_with("Testing"):
			return
		load_phase = ""
		download_overlay.hide()
	_clear_plex_list()
	if text.begins_with("Requesting a Plex PIN") or text.begins_with("Restoring your Plex session") or text.begins_with("Finding Plex servers"):
		return
	var retry := Button.new()
	retry.text = "Connect Plex / Retry"
	retry.custom_minimum_size.y = 56
	RetroTheme.button(retry, true)
	retry.pressed.connect(_open_plex)
	plex_list.add_child(retry)
	retry.grab_focus()

func _plex_pin(code: String) -> void:
	load_phase = ""
	download_overlay.hide()
	plex_text.text = "On your phone or computer, visit https://plex.tv/link\nEnter this code: " + code + "\nWaiting for authorization…"
	_clear_plex_list()
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.custom_minimum_size.y = 56
	RetroTheme.button(cancel)
	cancel.pressed.connect(_close_plex)
	plex_list.add_child(cancel)
	cancel.grab_focus()

var plex_source_checks: Array[CheckButton] = []

func _plex_servers(items: Array) -> void:
	load_phase = ""
	download_overlay.hide()
	_render_plex_source_choices(items, false)

func _render_plex_source_choices(items: Array, _from_manage: bool) -> void:
	_clear_plex_list()
	plex_source_checks.clear()
	plex_text.text = "Choose one or more Plex servers to populate the store."
	var wanted: Array = plex.active_server_ids if not plex.active_server_ids.is_empty() else plex._saved_source_ids()
	if wanted.is_empty() and not plex.preferred_server.is_empty():
		wanted = [plex.preferred_server]
	for i in range(items.size()):
		var item: Dictionary = items[i]
		var button := CheckButton.new()
		button.text = str(item["name"])
		button.custom_minimum_size.y = 56
		button.button_pressed = str(item.get("id", "")) in wanted or items.size() == 1
		_brand_button(button)
		button.toggled.connect(_refresh_plex_source_submit)
		plex_list.add_child(button)
		plex_source_checks.append(button)
	# Keep the selected-server actions visible below the scrolling server list.
	_compact_footer_button(plex_close)
	plex_source_submit = _footer_button("Use selected servers", _submit_plex_source_choices)
	_footer_button("Refresh server list", _refresh_plex_servers)
	_enable_footer_focus_highlight()
	_refresh_plex_source_submit()
	if not plex_source_checks.is_empty():
		plex_source_checks[0].grab_focus()
	else:
		plex_close.grab_focus()

func _enable_footer_focus_highlight() -> void:
	for child in plex_footer.get_children():
		var footer_button := child as Button
		var update_style := _style_footer_focus.bind(footer_button)
		footer_button.focus_entered.connect(update_style)
		footer_button.focus_exited.connect(update_style)
		_style_footer_focus(footer_button)

func _style_footer_focus(button: Button) -> void:
	RetroTheme.button(button, button.has_focus() and not button.disabled)

var plex_source_submit: Button

func _refresh_plex_source_submit(_pressed: bool = false) -> void:
	if is_instance_valid(plex_source_submit):
		plex_source_submit.disabled = not plex_source_checks.any(func(button): return is_instance_valid(button) and button.button_pressed)
		_style_footer_focus(plex_source_submit)
		if not plex_source_checks.is_empty():
			_wire_footer_navigation(plex_source_checks[-1], plex_source_submit)

func _submit_plex_source_choices() -> void:
	var indices: Array = []
	for index in range(plex_source_checks.size()):
		if is_instance_valid(plex_source_checks[index]) and plex_source_checks[index].button_pressed:
			indices.append(index)
	if not indices.is_empty():
		ask_library_selection = true
		plex.select_servers(indices)

func _refresh_plex_servers() -> void:
	plex.stop_source_selection()
	var from_switch := plex_screen == "beta_servers"
	load_phase = ""
	download_overlay.hide()
	plex_text.text = "Refreshing server routes from Plex…"
	_clear_plex_list()
	var selection: int = plex.selection_generation + 1
	var refreshed: bool = await plex.refresh_server_routes()
	if plex.selection_generation != selection or not plex_panel.visible or plex_screen != ("beta_servers" if from_switch else "connect"):
		return
	if from_switch:
		_show_beta_servers()
	else:
		_plex_servers(plex.servers)
	if not refreshed:
		plex_text.text = "Couldn't refresh server routes. Your existing connection has not changed."
	elif plex.servers.is_empty():
		plex_text.text = "Plex lists no servers for this account."

func _plex_server_connection_failed(reason: String) -> void:
	if plex_screen == "beta_servers":
		_show_beta_servers()
	else:
		_plex_servers(plex.servers)
	plex_text.text = reason

func _plex_connected(_server_name: String) -> void:
	_cancel_full_workers()
	if plex_screen == "beta_servers":
		_reset_phase3_navigation()
		rental_keys.clear()
		rental_scope = ""
		full_store.set_rental_count(0)
		full_store_session = false
		beta_items.clear()
		beta_neighbors.clear()
	_load_libraries()

func _browse_button(text: String, action: Callable, parent: Container = null) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 52
	button.add_theme_font_size_override("font_size", 22)
	_brand_button(button)
	button.pressed.connect(action)
	if parent == null:
		parent = plex_list
	parent.add_child(button)
	return button

func _plex_footer_back() -> void:
	if detail_back_action.is_valid():
		detail_back_action.call()
	else:
		_plex_back()

func _compact_footer_button(button: Button) -> void:
	button.custom_minimum_size = Vector2(0, 48)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 18)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

func _footer_button(caption: String, action: Callable) -> Button:
	var button := _browse_button(caption, action, plex_footer)
	_compact_footer_button(button)
	return button

func _wire_footer_navigation(top: Control, preferred: Button = null) -> void:
	var enabled: Array[Button] = []
	for child in plex_footer.get_children():
		if child is Button and child.visible and not child.disabled:
			enabled.append(child)
	if enabled.is_empty():
		return
	var target := preferred if is_instance_valid(preferred) and enabled.has(preferred) else enabled[0]
	if is_instance_valid(top):
		top.focus_neighbor_bottom = top.get_path_to(target)
		if top == detail_synopsis_scroll:
			top.focus_neighbor_left = top.get_path_to(enabled[0])
			top.focus_neighbor_right = top.get_path_to(enabled[-1])
	for index in range(enabled.size()):
		var button := enabled[index]
		button.focus_neighbor_left = button.get_path_to(enabled[maxi(0, index - 1)])
		button.focus_neighbor_right = button.get_path_to(enabled[mini(enabled.size() - 1, index + 1)])
		if is_instance_valid(top):
			button.focus_neighbor_top = button.get_path_to(top)

func _synopsis_input(event: InputEvent) -> void:
	var scroll := detail_synopsis_scroll
	if not is_instance_valid(scroll) or not scroll.has_focus():
		return
	if event.is_action_pressed("ui_down", true):
		var bar := scroll.get_v_scroll_bar()
		if scroll.scroll_vertical >= int(ceilf(bar.max_value - bar.page)) - 1:
			var next := scroll.get_node_or_null(scroll.focus_neighbor_bottom) as Control
			if is_instance_valid(next):
				next.grab_focus()
		else:
			scroll.scroll_vertical += 76
		scroll.accept_event()
	elif event.is_action_pressed("ui_up", true):
		scroll.scroll_vertical -= 76
		scroll.accept_event()

func _load_libraries() -> void:
	_reset_catalog_sync()
	if not ("--smoke-test" in OS.get_cmdline_user_args()):
		load_phase = "catalog"
		_begin_download_stats()
	plex_screen = "libraries_loading"
	plex_text.text = "Discovering Plex media libraries…"
	_clear_plex_list()
	plex.load_libraries()

func _libraries_for_store(items: Array) -> void:
	if "--smoke-test" in OS.get_cmdline_user_args():
		_show_libraries(items)
		return
	beta_libraries = items.duplicate(true)
	var config := ConfigFile.new()
	config.load(BETA_LIBRARY_PATH)
	var scope := _playback_scope()
	var saved = config.get_value("media_libraries", scope, {})
	var excluded = config.get_value("libraries", scope, [])
	library_modes = LibrarySelection.modes_for(items, saved if saved is Dictionary else {}, excluded if excluded is Array else [])
	var included := LibrarySelection.selected(items, library_modes)
	if ask_library_selection or not config.has_section_key("media_libraries", scope) or included.is_empty():
		ask_library_selection = false
		library_picker_origin = "setup"
		_render_library_selection()
		return
	_begin_library_inventory(included)

func _begin_library_inventory(items: Array) -> void:
	_reset_phase3_navigation()
	tv_list_key = ""
	tv_list_stack.clear()
	tv_list_items.clear()
	full_store_session = false
	full_store.hide_room()
	_cancel_full_workers()
	_reset_catalog_sync()
	plex_screen = "store_loading"
	_clear_plex_list()
	load_phase = "catalog"
	_begin_download_stats()
	loading_bar.visible = false
	plex_text.text = "Loading your Plex libraries and collections…"
	_browse_button("Cancel", _close_plex).grab_focus()
	catalog_libraries = items.duplicate()
	var snapshot: Array = plex.load_inventory_snapshot(catalog_libraries)
	if snapshot.size() == 3 and not snapshot[0].is_empty():
		warm_catalog_start = true
		_store_inventory_ready(snapshot[0], snapshot[1], snapshot[2])
		return
	plex.load_store_inventory(items)

func _reset_catalog_sync() -> void:
	if catalog_sync_busy:
		plex.inventory_generation += 1
	catalog_libraries.clear()
	staged_catalog.clear()
	catalog_sync_at = 0
	feature_rotate_at = 0
	catalog_sync_busy = false
	warm_catalog_start = false

func _tick_catalog_sync() -> void:
	if demo_mode:
		if full_store.active and full_store.interaction_enabled and not plex_panel.visible and feature_rotate_at > 0 and Time.get_ticks_msec() >= feature_rotate_at:
			feature_rotate_at = Time.get_ticks_msec() + FEATURE_ROTATE_MS
			_refresh_feature_artwork()
		return
	var in_store: bool = full_store_session and full_store.active and full_store.interaction_enabled and not plex_panel.visible and load_phase.is_empty() and not main_canvas.visible
	if full_store_session and app_in_foreground and not plex.server_url.is_empty() and not offline_probe_busy and not ("--smoke-test" in OS.get_cmdline_user_args()) and Time.get_ticks_msec() >= offline_probe_at:
		_check_store_connection()
	plex.background_inventory_paused = plex.offline or not in_store or (fire_tv_stick and (not full_queue.is_empty() or _full_active_count() > 0))
	if catalog_libraries.is_empty() or not in_store or plex.offline:
		return
	var now := Time.get_ticks_msec()
	if feature_rotate_at > 0 and now >= feature_rotate_at:
		feature_rotate_at = now + FEATURE_ROTATE_MS
		_refresh_feature_artwork()
	if not catalog_sync_busy and catalog_sync_at > 0 and now >= catalog_sync_at and _full_active_count() == 0 and full_queue.is_empty() and full_background.is_empty():
		catalog_sync_busy = true
		catalog_sync_at = now + CATALOG_SYNC_MS
		plex.load_store_inventory(catalog_libraries, true)

func _background_catalog_failed() -> void:
	catalog_sync_busy = false
	# Keep the usable store and retry quietly rather than interrupt browsing.
	offline_probe_at = 0
	catalog_sync_at = Time.get_ticks_msec() + 60000

func _background_catalog_ready(items: Array, collections: Array, tv: Array) -> void:
	if not catalog_sync_busy or catalog_libraries.is_empty():
		return
	catalog_sync_busy = false
	# Do not replace the scene with an empty catalog while someone browses.
	# Invalidate its old snapshot so a later reconnect can see the empty result.
	plex.save_inventory_snapshot(catalog_libraries, items, collections, tv)
	if not items.is_empty():
		plex.remember_offline_inventory(catalog_libraries)
	if items.is_empty():
		return
	staged_catalog = [items, collections, tv]
	feature_rotate_at = Time.get_ticks_msec() + 50

func _adopt_staged_catalog() -> void:
	if staged_catalog.is_empty():
		return
	store_catalog_items = staged_catalog[0]
	store_catalog_collections = staged_catalog[1]
	_index_beta_catalog(store_catalog_items, staged_catalog[2])
	plex.artwork_profiles = _select_artwork(store_catalog_items, store_catalog_collections, staged_catalog[2])
	full_sections = _sections_for_current_layout()
	staged_catalog.clear()

func _refresh_feature_artwork() -> void:
	var items: Array = store_catalog_items if staged_catalog.is_empty() else staged_catalog[0]
	for path in full_store.queue_feature_rotation(items, feature_rotation):
		if not full_background.has(path):
			full_background.push_front(path)
	feature_rotation += 1
	if not full_background.is_empty():
		_schedule_full_pump()

func _store_inventory_progress(message: String) -> void:
	if plex_screen == "store_loading":
		plex_text.text = message

func _store_inventory_preview(_items: Array) -> void:
	# Wait for the complete catalog and artwork before opening the store.
	pass

func _store_inventory_error(message: String) -> void:
	load_phase = "failed"
	loading_bar.visible = false
	_clear_plex_list()
	plex_text.text = message
	_browse_button("Retry", _load_libraries).grab_focus()
	_browse_button("Cancel", _close_plex)

func _sections_for_current_layout() -> Array:
	var sections: Array = preload("res://scripts/store_catalog.gd").new().build(store_catalog_items, store_catalog_collections if demo_mode or device_preferences["departments"] != "genres only" else [])
	if device_preferences["sort"] != "title":
		var field := "addedAt" if device_preferences["sort"] == "recent" else "rating"
		for section in sections:
			section["items"].sort_custom(func(a, b): return float(a.get(field, 0)) > float(b.get(field, 0)))
	return sections

func _refresh_store_layout() -> void:
	_adopt_staged_catalog()
	var sections := _sections_for_current_layout()
	if sections.is_empty():
		return
	full_sections = sections
	full_stack.clear()
	_rebuild_visible_store()

func _rebuild_visible_store() -> void:
	if full_sections.is_empty() or settings_origin != "full" or not full_store.active:
		return
	# Numeric cover keys belong to the old layout. Stop workers before any
	# slots are remapped, then reuse decoded textures by artwork path.
	_cancel_full_workers()
	full_queue.clear()
	full_background.clear()
	full_request_id = -1
	var position_before: Vector3 = full_store.camera.position
	var rotation_before: Vector3 = full_store.camera.rotation
	full_store.show_catalog(full_sections, true)
	full_store.restore_layout_view(position_before, rotation_before)
	full_store.overlay.hide()
	if not ("--smoke-test" in OS.get_cmdline_user_args()):
		_schedule_full_pump()

func _store_inventory_ready(items: Array, collections: Array, tv_artwork: Array = []) -> void:
	if plex_screen != "store_loading":
		return
	if not warm_catalog_start:
		plex.save_inventory_snapshot(catalog_libraries, items, collections, tv_artwork)
	if not plex.offline:
		plex.remember_offline_inventory(catalog_libraries)
	offline_probe_at = Time.get_ticks_msec() + 45000
	_index_beta_catalog(items, tv_artwork)
	_sync_rental_scope()
	store_catalog_items = items.duplicate()
	store_catalog_collections = collections.duplicate()
	full_sections = _sections_for_current_layout()
	if full_sections.is_empty():
		load_phase = ""
		download_overlay.hide()
		plex_text.text = "No media titles were found in these libraries."
		return
	full_stack.clear()
	full_queue.clear()
	full_background.clear()
	preload_failed.clear()
	_reset_artwork_retry_stats()
	fallback_paths.clear()
	var seen := _select_artwork(items, collections, tv_artwork)
	plex.artwork_profiles = seen
	var now := Time.get_ticks_msec()
	catalog_sync_at = now + (1000 if warm_catalog_start else CATALOG_SYNC_MS)
	feature_rotate_at = now + 100
	if warm_catalog_start or fire_tv_stick:
		load_phase = "building"
		plex_text.text = "Opening your saved rental store…" if warm_catalog_start else "Opening your rental store…"
		_prepare_store_display.call_deferred()
		return
	plex.cache.retain_artwork(seen)
	for path in seen:
		full_background.append(str(path))
	preload_total = full_background.size()
	preload_done = 0
	load_phase = "artwork"
	_clear_plex_list()
	_browse_button("Cancel loading", _close_plex).grab_focus()
	loading_bar.visible = true
	_update_loading_progress()
	_schedule_full_pump()

func _update_loading_progress() -> void:
	if load_phase == "artwork":
		loading_bar.value = 100.0 * float(preload_done) / float(preload_total) if preload_total > 0 else 100.0
		plex_text.text = "Loading artwork… " + str(preload_done) + " / " + str(preload_total)
	elif load_phase == "display":
		loading_bar.value = lerpf(85.0, 100.0, float(display_done) / display_total) if display_total > 0 else 100.0
		plex_text.text = "Preparing your rental store… %d / %d shelf covers" % [display_done, display_total]

func _loading_failed() -> void:
	load_phase = "failed"
	download_overlay.hide()
	loading_bar.visible = false
	_clear_plex_list()
	_save_artwork_summary("Artwork incomplete")
	plex_text.text = "%d artwork assets remain unavailable.\n%s\n%s" % [preload_failed.size(), _artwork_failure_summary(6), _cache_report_text()]
	_browse_button("Retry failed artwork", _retry_failed_artwork).grab_focus()
	_browse_button("Enter with missing-cover placeholders", _enter_with_fallback)
	_browse_button("Cancel", _close_plex)

func _retry_failed_artwork() -> void:
	_cancel_full_workers()
	_begin_download_stats()
	full_queue.clear()
	full_background.clear()
	for path in preload_failed:
		full_background.append(path)
	preload_total = full_background.size()
	preload_done = 0
	preload_failed.clear()
	_reset_artwork_retry_stats()
	load_phase = "artwork"
	_clear_plex_list()
	_browse_button("Cancel loading", _close_plex).grab_focus()
	loading_bar.visible = true
	_update_loading_progress()
	_schedule_full_pump()

func _enter_with_fallback() -> void:
	for path in preload_failed:
		fallback_paths[path] = true
	preload_failed.clear()
	load_phase = "building"
	_prepare_store_display.call_deferred()

# Render on actual build milestones or after a slice of main-thread work.
func _store_build_checkpoint(fraction: float, stage: String, token: int) -> bool:
	if token != display_build_token or load_phase != "display":
		return false
	var now := Time.get_ticks_usec()
	var message := "Preparing your rental store… " + stage
	if now - display_build_yield_us < 50000 and message == plex_text.text:
		return true
	display_build_value = maxf(fraction, display_build_value)
	loading_bar.value = display_build_value * (100.0 if warm_catalog_start or fire_tv_stick else 85.0)
	plex_text.text = message
	# The transfer stats are throttled separately, but show current build progress.
	download_progress.value = loading_bar.value
	download_status.text = message
	await get_tree().process_frame
	display_build_yield_us = Time.get_ticks_usec()
	return token == display_build_token and load_phase == "display"

func _prepare_store_display() -> void:
	if load_phase != "building":
		return
	_clear_plex_list()
	_browse_button("Cancel loading", _close_plex).grab_focus()
	loading_bar.visible = true
	load_phase = "display"
	display_total = 0
	display_done = 0
	display_geometry_ready = false
	display_build_token += 1
	var token := display_build_token
	display_build_value = 0.0
	loading_bar.value = 0.0
	plex_text.text = "Preparing your rental store… Sorting titles"
	if not ("--smoke-test" in OS.get_cmdline_user_args()):
		_refresh_download_overlay()
		await get_tree().process_frame
		await get_tree().process_frame
		if token != display_build_token or load_phase != "display":
			return
	full_queue.clear()
	full_background.clear()
	full_request_id = -1
	full_store_session = true
	main_canvas.visible = false
	_set_original_scene_visible(false)
	full_store.indexing_note = ""
	full_store.interaction_enabled = false
	if "--smoke-test" in OS.get_cmdline_user_args():
		full_store.show_catalog(full_sections)
	else:
		full_store.hide_room()
		display_build_yield_us = Time.get_ticks_usec()
		await full_store.show_catalog(full_sections, false, _store_build_checkpoint.bind(token))
		if token != display_build_token or load_phase != "display":
			return
	display_total = full_queue.size()
	display_geometry_ready = true
	if warm_catalog_start or fire_tv_stick:
		warm_catalog_start = false
		load_phase = ""
		loading_bar.visible = false
		_clear_plex_list()
		plex_screen = "store_active"
		download_overlay.hide()
		plex_panel.visible = false
		_open_store_overview()
	else:
		_update_loading_progress()
	_schedule_full_pump()

func _check_loading_complete() -> void:
	if load_phase not in ["artwork", "display"] or not full_queue.is_empty() or not full_background.is_empty() or not retry_queue.is_empty():
		return
	if load_phase == "display" and not display_geometry_ready:
		return
	for job in full_worker_jobs:
		if not job.is_empty():
			return
	if not preload_failed.is_empty():
		_loading_failed()
		return
	if load_phase == "artwork":
		_save_artwork_summary("Artwork ready")
		load_phase = "building"
		plex_text.text = "Artwork ready. Building your rental store…"
		if not ("--smoke-test" in OS.get_cmdline_user_args()):
			_prepare_store_display.call_deferred()
	else:
		_save_artwork_summary("Store ready")
		load_phase = ""
		loading_bar.visible = false
		_clear_plex_list()
		plex_screen = "store_active"
		download_overlay.hide()
		plex_panel.visible = false
		_open_store_overview()

func _open_store_overview() -> void:
	_apply_aa_test(str(device_preferences["graphics"]), true)
	full_store.interaction_enabled = false
	full_store.overlay.hide()
	store_overview.open()

func _close_store_overview() -> void:
	if not store_overview.visible:
		return
	store_overview.hide()
	get_viewport().gui_release_focus()
	if full_store.active:
		full_store.interaction_enabled = true
		full_store.overlay.show()
		full_store._update_info()

func _apply_store_inventory() -> void:
	# Retained for compatibility with older navigation state.
	pending_store_update = false

func _show_libraries(items: Array) -> void:
	load_phase = ""
	download_overlay.hide()
	plex_screen = "libraries"
	_clear_plex_list()
	plex_text.text = "Choose a media library:"
	if not plex.storage_warning.is_empty():
		plex_text.text += "\n" + plex.storage_warning
	_browse_button("Refresh library and artwork cache", _refresh_library).grab_focus()
	_browse_button("Log out", _logout)
	if items.is_empty():
		plex_text.text = "No supported media libraries were found."
		_browse_button("Retry", _load_libraries).grab_focus()
		return
	for item in items:
		var button := _browse_button(str(item["title"]) + ("  •  Movies" if item["type"] == "movie" else ("  •  TV" if item["type"] == "show" else "  •  Music")), _choose_library.bind(str(item["key"]), str(item["title"]), str(item["type"])))

func _refresh_library() -> void:
	plex.refresh_cache()
	_load_libraries()

func _choose_library(key: String, title: String, library_type: String = "") -> void:
	current_library_type = library_type
	current_sort = ""
	current_library = key
	current_title = title
	browse_children = false
	browse_stack.clear()
	_load_page(0)

func _load_page(offset: int) -> void:
	plex_screen = "page_loading"
	current_offset = offset
	plex_text.text = "Loading " + current_title + "…"
	_clear_plex_list()
	plex.load_page(current_library, current_offset, browse_children, current_sort)

func _show_page(items: Array, offset: int, total: int) -> void:
	plex_screen = "page"
	current_offset = offset
	page_items = items
	page_total = total
	_render_page()

func _choose_sort(sort_key: String) -> void:
	current_sort = sort_key
	_load_page(0)

func _render_page() -> void:
	plex_screen = "page"
	_clear_plex_list()
	var end := current_offset + page_items.size()
	var sort_label := "Recently added" if current_sort == "addedAt:desc" else ("Newest releases" if current_sort == "originallyAvailableAt:desc" else "")
	plex_text.text = current_title + ("  •  " + sort_label if not sort_label.is_empty() and not browse_children else "") + "  •  " + (str(current_offset + 1) + "–" + str(end) + (" of " + str(page_total) if page_total >= 0 else "") if not page_items.is_empty() else "No titles on this page")
	if not page_items.is_empty() and not browse_children:
		_browse_button("Enter the 3D store", _open_store).grab_focus()
	if current_library_type == "movie" and not browse_children:
		_browse_button("All movies", _choose_sort.bind(""))
		_browse_button("Recently added", _choose_sort.bind("addedAt:desc"))
		_browse_button("Newest releases", _choose_sort.bind("originallyAvailableAt:desc"))
	for item in page_items:
		if not item is Dictionary:
			continue
		var year := _format_year(item.get("year", null))
		var label := str(item.get("title", "Untitled"))
		if year != "Unknown":
			label += " (" + year + ")"
		if str(item.get("type", "")) in ["movie", "episode"]:
			label += "  •  " + _watch_status(item)
		var button := _tv_thumbnail_row(label, item, _show_details.bind(item)) if browse_children else _browse_button(label, _show_details.bind(item))
		if plex_list.get_child_count() == 1:
			button.grab_focus()
	if current_offset > 0:
		var previous := _browse_button("← Previous page", _load_page.bind(maxi(0, current_offset - plex.PAGE_SIZE)))
		if plex_list.get_child_count() == 1:
			previous.grab_focus()
	if (page_total < 0 and page_items.size() == plex.PAGE_SIZE) or (page_total >= 0 and end < page_total and not page_items.is_empty()):
		var next := _browse_button("Next page →", _load_page.bind(end))
		if plex_list.get_child_count() == 1:
			next.grab_focus()
	if plex_list.get_child_count() == 0:
		_browse_button("Back to libraries", _load_libraries).grab_focus()
	if not browse_children:
		_start_page_preload()
	else:
		_next_tv_thumb.call_deferred()

func _show_details(item: Dictionary, from_store: bool = false) -> void:
	plex_screen = "store_detail" if from_store else "detail"
	_clear_plex_list()
	var genres := PackedStringArray()
	var values = item.get("Genre", [])
	if values is Array:
		for genre in values:
			if genre is Dictionary and genre.has("tag"):
				genres.append(str(genre["tag"]))
	var year := _format_year(item.get("year", null))
	var kind := str(item.get("type", ""))
	var key := _catalog_rating_key(item.get("ratingKey", ""))
	plex_text.text = str(item.get("title", "Untitled")) + ("  •  " + year if year != "Unknown" else "")
	# One contextual Back button, in the same fixed footer as the actions.
	if beta_continue_origin:
		plex_close.text = "Back to Continue Watching"
		detail_back_action = _show_continue_watching
	elif not phase3_entry.is_empty() and tv_list_key.is_empty():
		plex_close.text = "Back to " + ("checkout" if phase3_section == "checkout" else "directory")
		detail_back_action = _phase3_render
	elif from_store:
		plex_close.text = "Back to tracks" if kind == "track" and not tv_list_key.is_empty() else ("Back to episodes" if not tv_list_key.is_empty() else "Back to shelf")
		detail_back_action = _render_tv_list if not tv_list_key.is_empty() else _return_store
	else:
		plex_close.text = "Back to titles"
		detail_back_action = _render_page
	_compact_footer_button(plex_close)
	plex_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	plex_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# A compact, responsive two-column title card puts the artwork alongside the
	# primary action and synopsis rather than making users scroll past the cover.
	var card := PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	RetroTheme.paint(card_style, "bg_color", Color(0.055, 0.09, 0.16, 0.86))
	RetroTheme.paint(card_style, "border_color", Color("41618c"))
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(14)
	card_style.content_margin_left = 16
	card_style.content_margin_right = 16
	card_style.content_margin_top = 12
	card_style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", card_style)
	plex_list.add_child(card)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	card.add_child(columns)
	var artwork := VBoxContainer.new()
	artwork.add_theme_constant_override("separation", 8)
	columns.add_child(artwork)
	poster_view = TextureRect.new()
	poster_view.custom_minimum_size = Vector2(260, 148) if kind == "episode" else (Vector2(250, 250) if kind in ["album", "track"] else Vector2(214, 316))
	poster_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	poster_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork.add_child(poster_view)
	var placeholder := Image.create(2, 2, false, Image.FORMAT_RGB8)
	placeholder.fill(RetroTheme.color(Color("244a80")))
	poster_view.texture = ImageTexture.create_from_image(placeholder)
	var is_audiobook: bool = kind in ["album", "track"] and item.get("_library_type") == "audiobook"
	if kind in ["movie", "show", "season"] or is_audiobook:
		# The same decoded cover is mapped to a real 3D VHS or jewel case.
		poster_view.hide()
		detail_vhs = preload("res://scripts/detail_vhs.gd").new()
		detail_vhs.disc_case = is_audiobook
		artwork.add_child(detail_vhs)
		detail_vhs.set_cover(poster_view.texture)
	poster_status = Label.new()
	poster_status.text = "Cover unavailable"
	poster_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	poster_status.add_theme_color_override("font_color", Color("a9bbd1"))
	artwork.add_child(poster_status)
	if kind == "movie":
		movie_tagline = Label.new()
		movie_tagline.name = "MovieTagline"
		movie_tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		movie_tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		movie_tagline.max_lines_visible = 4
		movie_tagline.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		movie_tagline.add_theme_font_size_override("font_size", 18)
		var italic := FontVariation.new()
		italic.base_font = ThemeDB.fallback_font
		italic.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.18, 1.0), Vector2.ZERO)
		movie_tagline.add_theme_font_override("font", italic)
		RetroTheme.ink(movie_tagline, "font_color", RetroTheme.CREAM)
		artwork.add_child(movie_tagline)
		_update_movie_tagline(item)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	columns.add_child(content)
	var synopsis_title := Label.new()
	synopsis_title.text = "Synopsis"
	synopsis_title.add_theme_font_size_override("font_size", 20)
	RetroTheme.ink(synopsis_title, "font_color", RetroTheme.GOLD)
	content.add_child(synopsis_title)
	detail_synopsis_scroll = ScrollContainer.new()
	detail_synopsis_scroll.name = "SynopsisScroll"
	detail_synopsis_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_synopsis_scroll.custom_minimum_size.y = 70
	detail_synopsis_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_synopsis_scroll.focus_mode = Control.FOCUS_ALL
	detail_synopsis_scroll.gui_input.connect(_synopsis_input)
	var focus_style := RetroTheme.surface(Color.TRANSPARENT, RetroTheme.GOLD, 8, 4)
	focus_style.draw_center = false
	focus_style.set_border_width_all(2)
	detail_synopsis_scroll.add_theme_stylebox_override("focus", focus_style)
	content.add_child(detail_synopsis_scroll)
	var details := Label.new()
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_font_size_override("font_size", 22)
	details.add_theme_color_override("font_color", Color("f2e6cf"))
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var summary := str(item.get("summary", "")).strip_edges()
	details.text = summary if not summary.is_empty() else "No summary available."
	detail_synopsis_scroll.add_child(details)
	var properties := PackedStringArray()
	if not kind.is_empty():
		properties.append("Audiobook" if item.get("_library_type") == "audiobook" else ("Music album" if kind == "album" else kind.capitalize()))
	if kind in ["album", "track"]:
		var author := str(item.get("grandparentTitle" if kind == "track" else "parentTitle", ""))
		if not author.is_empty():
			properties.append(author)
	var source_name := str(item.get("_source_name", ""))
	if not source_name.is_empty():
		properties.append(source_name)
	if kind in ["movie", "episode", "track"]:
		properties.append(_watch_status(item))
	var certificate := str(item.get("contentRating", ""))
	if not certificate.is_empty():
		properties.append(certificate)
	var duration = item.get("duration", 0)
	if duration is int or duration is float:
		var minutes := int(float(duration) / 60000.0)
		if minutes > 0:
			properties.append("%dh %02dm" % [minutes / 60, minutes % 60] if minutes >= 60 else "%d min" % minutes)
	var metadata := Label.new()
	metadata.text = "  •  ".join(properties)
	metadata.visible = not properties.is_empty()
	metadata.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	metadata.add_theme_font_size_override("font_size", 18)
	RetroTheme.ink(metadata, "font_color", RetroTheme.GOLD)
	content.add_child(metadata)
	if not genres.is_empty():
		var genre_line := Label.new()
		genre_line.text = "  •  ".join(genres)
		genre_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		genre_line.add_theme_font_size_override("font_size", 18)
		genre_line.add_theme_color_override("font_color", Color("a9bbd1"))
		content.add_child(genre_line)
	var primary: Button
	if kind in ["movie", "episode", "track"] and plex.valid_media_key(key):
		resume_button = _footer_button("Resume playback", _play_selected_media.bind(key, "resume"))
		watch_button = _footer_button("Watch movie" if kind == "movie" else ("Listen" if kind == "track" else "Watch episode"), _play_selected_media.bind(key, "restart"))
		primary = watch_button if not plex.offline else null
		playback_status = Label.new()
		playback_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(playback_status)
		resume_preview = item.duplicate()
		resume_key = key
		resume_kind = kind
		_update_resume_button()
		if demo_mode and not bool(item.get("_demo_playable", false)):
			primary = null
		elif not resume_button.disabled:
			primary = resume_button
		if beta_items.has(key) and not _playback_scope().is_empty():
			_sync_rental_scope()
			var rental_button := _footer_button("Remove from rental queue" if rental_keys.has(key) else "Add to rental queue", func(): pass)
			rental_button.pressed.connect(_toggle_rental.bind(key, rental_button, playback_status))
		if not demo_mode and not ("--smoke-test" in OS.get_cmdline_user_args()):
			_refresh_resume_preview.call_deferred(key, playback_status)
	elif kind == "album" and plex.valid_media_key(key):
		var audio := _album_tracks(key)
		var category := str(item.get("_library_type", "music"))
		var entry := _album_resume_track(audio, category == "audiobook")
		if not entry.is_empty():
			var label := "Resume listening" if category == "audiobook" and _watch_status(entry) == "In progress" else ("Listen to book" if category == "audiobook" else "Play album")
			primary = _footer_button(label, _play_album_entry.bind(key, str(item.get("title", "Album")), audio, entry))
			primary.disabled = plex.offline
		_footer_button("Browse chapters" if category == "audiobook" else "Browse tracks", _open_children.bind(key, str(item.get("title", "Album"))))
	elif kind in ["show", "season"] and plex.valid_media_key(key):
		primary = _footer_button("Browse seasons" if kind == "show" else "Browse episodes", _open_children.bind(key, str(item.get("title", "TV"))))
	_enable_footer_focus_highlight()
	_wire_footer_navigation(detail_synopsis_scroll, primary)
	if is_instance_valid(primary) and not primary.disabled:
		primary.grab_focus()
	else:
		plex_close.grab_focus()
	# Episode artwork remains thumbnail-only. Movie, series and season screens
	# can use the existing cached background without changing the preload profile.
	if kind in ["movie", "show", "season"]:
		detail_background_path = str(item.get("art", "")).split("?")[0]
	var poster_path := str(item.get("thumb", "")).split("?")[0]
	if kind == "track" and beta_items.has(_catalog_rating_key(item.get("parentRatingKey", ""))):
		poster_path = str(beta_items[_catalog_rating_key(item.get("parentRatingKey", ""))].get("thumb", ""))
	if not ("--smoke-test" in OS.get_cmdline_user_args()):
		if not poster_path.is_empty():
			poster_status.text = "Loading cover…"
			_load_catalog_poster(poster_path, poster_request_id)
		else:
			_next_detail_background.call_deferred(poster_request_id)

func _album_tracks(key: String) -> Array:
	var tracks: Array = []
	for item in beta_items.values():
		if str(item.get("type", "")) == "track" and _catalog_rating_key(item.get("parentRatingKey", "")) == key:
			tracks.append(item)
	tracks.sort_custom(func(a, b): return int(a.get("parentIndex", 0)) * 100000 + int(a.get("index", 0)) < int(b.get("parentIndex", 0)) * 100000 + int(b.get("index", 0)))
	return tracks

func _album_resume_track(tracks: Array, audiobook: bool) -> Dictionary:
	if tracks.is_empty():
		return {}
	if audiobook:
		var in_progress := {}
		var most_recent := -1
		for track in tracks:
			var recent := int(track.get("lastViewedAt", 0))
			if _watch_status(track) == "In progress" and recent >= most_recent:
				in_progress = track
				most_recent = recent
		if not in_progress.is_empty():
			return in_progress
		for track in tracks:
			if _watch_status(track) not in ["Watched", "Listened"]:
				return track
	return tracks[0]

func _play_album_entry(key: String, title: String, tracks: Array, entry: Dictionary) -> void:
	if plex.offline:
		return
	tv_list_key = key
	tv_list_title = title
	tv_list_items = tracks
	_show_tv_episode(entry)
	_play_selected_media.call_deferred(_catalog_rating_key(entry.get("ratingKey", "")), "auto")

func _next_detail_background(previous_request: int) -> void:
	if previous_request != poster_request_id or plex_screen not in ["detail", "store_detail", "tv_episode"] or detail_background_path.is_empty():
		return
	var path := detail_background_path
	detail_background_path = ""
	poster_request_id += 1
	detail_background_request_id = poster_request_id
	_load_catalog_poster(path, detail_background_request_id)

func _load_catalog_poster(path: String, request_id: int) -> void:
	if demo_mode:
		var image := DemoCatalog.cover(path)
		if image != null:
			_poster_ready.call_deferred(request_id, image)
		else:
			_poster_failed.call_deferred(request_id)
	else:
		plex.load_poster(path, request_id)

func _poster_ready(request_id: int, image: Image) -> void:
	if request_id == detail_background_request_id and request_id == poster_request_id and plex_screen in ["detail", "store_detail", "tv_episode"]:
		detail_background_request_id = -1
		if image != null:
			detail_backdrop.texture = ImageTexture.create_from_image(image)
			detail_backdrop.show()
		return
	if request_id == poster_request_id and is_instance_valid(tv_thumb_button) and plex_screen in ["tv_list", "page", "continue_watching", "phase3_search", "phase3_checkout"]:
		if image != null:
			image.resize(120, 68 if tv_thumb_episode else 180, Image.INTERPOLATE_BILINEAR)
			tv_thumb_button.icon = ImageTexture.create_from_image(image)
		tv_thumb_button = null
		_next_tv_thumb.call_deferred()
		return
	if (store_room.active or page_preloading) and request_id == shelf_request_id:
		if store_room.active:
			store_room.set_cover(shelf_slot, image)
		shelf_request_id = -1
		_next_shelf_poster.call_deferred()
		return
	if request_id == poster_request_id and plex_screen in ["detail", "store_detail", "tv_episode"] and is_instance_valid(poster_view) and image != null:
		poster_view.texture = ImageTexture.create_from_image(image)
		if is_instance_valid(detail_vhs):
			detail_vhs.set_cover(poster_view.texture)
		if is_instance_valid(poster_status):
			poster_status.visible = false
		_next_detail_background.call_deferred(request_id)

func _open_children(key: String, title: String) -> void:
	if full_store_session and (full_store.visible or not phase3_entry.is_empty()):
		if not tv_list_key.is_empty():
			tv_list_stack.append({"key": tv_list_key, "title": tv_list_title, "items": tv_list_items.duplicate()})
		if full_store.visible:
			full_store.pause_room()
		full_request_id = -1
		_load_tv_list(key, title)
		return
	if store_room.visible:
		_hide_store()
	browse_stack.append({"key": current_library, "title": current_title, "offset": current_offset, "items": page_items, "total": page_total, "children": browse_children})
	current_library = key
	current_title = title
	browse_children = true
	_load_page(0)

func _back_from_page() -> void:
	if browse_stack.is_empty():
		_load_libraries()
		return
	var previous: Dictionary = browse_stack.pop_back()
	current_library = previous["key"]
	current_title = previous["title"]
	current_offset = previous["offset"]
	page_items = previous["items"]
	page_total = previous["total"]
	browse_children = previous["children"]
	_render_page()

func _browse_error(text: String) -> void:
	if load_phase in ["reconnect", "catalog"]:
		load_phase = ""
		download_overlay.hide()
	if plex_screen == "store_children_loading":
		_clear_plex_list()
		plex_text.text = text
		_browse_button("Retry", _load_tv_list.bind(tv_list_key, tv_list_title)).grab_focus()
		_browse_button("Back", _tv_list_back)
		return
	var failed_screen := plex_screen
	plex_screen = "error"
	plex_text.text = text
	_clear_plex_list()
	var action: Callable = _load_libraries if failed_screen in ["libraries_loading", "store_loading", "store_children_loading"] else _load_page.bind(current_offset)
	_browse_button("Retry", action).grab_focus()
	_browse_button("Back to libraries", _load_libraries)

func _plex_back() -> void:
	plex.invalidate_browse()
	if plex_screen in ["phase3_hub", "phase3_search", "phase3_checkout"] or (plex_screen == "continue_watching" and not phase3_entry.is_empty()):
		_phase3_back()
		return
	if plex_screen == "beta_servers":
		plex.stop_source_selection()
		_show_beta_manage()
		return
	if plex_screen == "beta_libraries":
		_cancel_library_picker()
		return
	if plex_screen in ["continue_watching", "beta_manage"]:
		_beta_return_menu()
		return
	if beta_continue_origin:
		_show_continue_watching()
		return
	if not phase3_entry.is_empty() and plex_screen in ["store_detail", "detail"] and tv_list_key.is_empty():
		_phase3_render()
		return
	match plex_screen:
		"tv_episode":
			_render_tv_list()
		"tv_list", "store_children_loading":
			_tv_list_back()
		"store_detail":
			_return_store()
		"detail":
			_render_page()
		"page", "page_loading", "error":
			_back_from_page()
		_:
			_close_plex()


func _test_cache() -> void:
	var test_cache = preload("res://scripts/plex_cache.gd").new()
	test_cache.directory = "user://plex_cache_smoke"
	test_cache.poster_directory = "user://plex_cache_smoke_posters"
	test_cache.configure("account-a:server")
	test_cache.clear_scope()
	var data := "cache fixture".to_utf8_buffer()
	test_cache.put_entry("page", "metadata", data)
	assert(test_cache.get_entry("page", "metadata", 300) == data, "Cache read failed")
	assert(test_cache.put_entry("poster", "poster", data), "Persistent artwork write failed")
	var report: Dictionary = test_cache.storage_report()
	assert(report["metadata"] == data.size(), "Metadata storage measurement failed")
	assert(report["artwork"] == data.size(), "Artwork storage measurement failed")
	assert(report["files"] == 2, "Cache file count incorrect")
	test_cache.configure("account-b:server")
	assert(test_cache.get_entry("page", "metadata", 300).is_empty(), "Cache scope isolation failed")
	test_cache.configure("account-a:server")
	assert(test_cache.get_entry("page", "metadata", -1) == data, "Benchmark cache must retain metadata without expiration")
	test_cache.put_entry("page", "metadata", data)
	test_cache.clear_scope()
	assert(test_cache.get_entry("page", "metadata", 300).is_empty(), "Cache refresh did not clear entry")
	assert(test_cache.get_entry("poster", "poster", 300).is_empty(), "Refresh did not clear persistent artwork")
	assert(test_cache.storage_report()["files"] == 0, "Cleared cache still reports files")
	var selected := _select_artwork([{"type": "movie", "thumb": "/movie", "art": "/background"}], [{"thumb": "/collection", "art": "/unused"}], [{"type": "episode", "thumb": "/episode", "art": "/excluded"}, {"type": "season", "thumb": "/season", "art": "/background"}])
	assert(selected.size() == 5 and not selected.has("/excluded") and not selected.has("/unused"), "Selective artwork policy failed")
	test_cache.put_entry("/movie", "poster", data)
	test_cache.put_entry("/excluded", "poster", data)
	assert(test_cache.retain_artwork(selected) == 1, "Obsolete artwork pruning failed")
	assert(test_cache.get_entry("/movie", "poster", 300) == data, "Selected artwork was removed")
	test_cache.clear_scope()
	var filtered: Dictionary = plex._sanitize_container({"Metadata": [{"title": "Example", "tagline": "A new adventure.", "authToken": "secret", "Genre": [{"tag": "Drama"}]}]})
	assert(not filtered["Metadata"][0].has("authToken") and filtered["Metadata"][0]["Genre"][0]["tag"] == "Drama", "Metadata sanitization failed")
	assert(filtered["Metadata"][0]["tagline"] == "A new adventure.", "Retain Plex tagline in sanitized metadata")

func _smoke_poster(request_id: int, image: Image) -> void:
	if request_id == 77 and image != null and image.get_width() == 2 and image.get_height() == 2:
		smoke_poster_seen = true

func _ensure_full_workers() -> void:
	var limit := _poster_worker_limit()
	while full_workers.size() < limit:
		var index := full_workers.size()
		var worker = preload("res://scripts/plex_service.gd").new()
		add_child(worker)
		worker.client_id = plex.client_id
		worker.cache = plex.cache
		worker.poster_ready.connect(_full_worker_ready.bind(index))
		worker.poster_failed.connect(_full_worker_failed.bind(index))
		full_workers.append(worker)
		full_worker_jobs.append({})
	for worker in full_workers:
		worker.set_offline(plex.offline)
		worker.http_timeout = plex.http_timeout
		worker.artwork_quality = plex.artwork_quality
		worker.server_url = plex.server_url
		worker.server_token = plex.server_token
		worker.active_sources = plex.active_sources.duplicate(true)
		worker.artwork_profiles = plex.artwork_profiles

func _cancel_full_workers() -> void:
	retry_queue.clear()
	for i in range(full_workers.size()):
		full_workers[i].cancel_poster()
		full_workers[i].server_token = ""
		full_workers[i].server_url = ""
		full_workers[i].active_sources.clear()
		full_worker_jobs[i] = {}

func _full_cover_requested(key: int, item: Dictionary) -> void:
	var path := str(item.get("thumb", ""))
	if not path.is_empty() and not fallback_paths.has(path):
		if fire_tv_stick and load_phase != "display":
			# Returning to the store may requeue a cover that is still in flight.
			for request in full_worker_jobs:
				if not request.is_empty() and request["path"] == path:
					if not request["keys"].has(key):
						request["keys"].append(key)
					return
			for request in full_queue:
				if request["key"] == key and request["path"] == path:
					return
		full_queue.append({"key": key, "path": path})
		if not ("--smoke-test" in OS.get_cmdline_user_args()):
			_schedule_full_pump()

func _take_full_poster_request() -> Dictionary:
	var best_path := ""
	if fire_tv_stick:
		# Drain all shelves in queue order, independent of player position.
		while not full_queue.is_empty():
			if full_store.cover_indices.has(int(full_queue[0]["key"])):
				best_path = str(full_queue[0]["path"])
				break
			full_queue.pop_front()
	elif not full_queue.is_empty():
		var best_score := INF
		var heading: Vector3 = -full_store.camera.global_transform.basis.z
		for i in range(full_queue.size() - 1, -1, -1):
			var entry: Dictionary = full_queue[i]
			var key := int(entry["key"])
			if not full_store.cover_indices.has(key):
				full_queue.remove_at(i)
				continue
			var bay: int = key / full_store.SLOTS_PER_BAY
			var slot: int = key % full_store.SLOTS_PER_BAY
			if bay < 0 or bay >= full_store.bays.size():
				full_queue.remove_at(i)
				continue
			var position: Vector3 = full_store._case_position(bay, slot)
			var delta: Vector3 = position - full_store.camera.position
			var distance: float = delta.length()
			var facing: float = heading.dot(delta.normalized()) if distance > 0.01 else 1.0
			var score: float = distance + (1.0 - facing) * 20.0
			if score < best_score:
				best_score = score
				best_path = str(entry["path"])
	if not best_path.is_empty():
		var path := best_path
		var keys: Array[int] = []
		for i in range(full_queue.size() - 1, -1, -1):
			if str(full_queue[i]["path"]) == path:
				var key := int(full_queue[i]["key"])
				if full_store.cover_indices.has(key):
					keys.append(key)
				full_queue.remove_at(i)
		return {"path": path, "keys": keys}
	if not full_background.is_empty():
		return {"path": full_background.pop_back(), "keys": []}
	return {}

func _test_artwork_retries() -> void:
	_reset_artwork_retry_stats()
	load_phase = "artwork"
	preload_total = 2
	preload_done = 0
	preload_failed.clear()
	var timeout_failure: Dictionary = plex._poster_http_failure(HTTPRequest.RESULT_TIMEOUT, 0)
	assert(timeout_failure["kind"] == "Request timeout" and timeout_failure["retryable"], "Timeout classification failed")
	assert(plex._poster_http_failure(HTTPRequest.RESULT_SUCCESS, 429)["retryable"], "Rate limiting must be retryable")
	assert(plex._poster_http_failure(HTTPRequest.RESULT_SUCCESS, 503)["pressure"], "Server congestion must reduce concurrency")
	assert(not plex._poster_http_failure(HTTPRequest.RESULT_SUCCESS, 404)["retryable"], "Permanent HTTP errors must not retry")
	var request := {"path": "/library/metadata/1/thumb", "keys": [3, 5]}
	var now := 10000
	for delay in POSTER_RETRY_DELAYS_MS.slice(0, 3):
		_handle_artwork_failure(request, timeout_failure, now)
		assert(preload_done == 0 and preload_failed.is_empty(), "A retry must not count as a completed or failed asset")
		_check_loading_complete()
		assert(load_phase == "artwork", "Store advanced while a retry was pending")
		assert(_take_ready_retry(now + int(delay) - 1).is_empty(), "Retry dispatched before its backoff")
		now += int(delay)
		request = _take_ready_retry(now)
		assert(not request.is_empty() and request["keys"] == [3, 5], "Retry lost the original shelf keys")
	assert(retry_attempts == 3 and artwork_concurrency == int(FULL_POSTER_CONCURRENCY * 0.8), "Retry budget or adaptive reduction failed")
	_handle_artwork_failure(request, timeout_failure, now)
	assert(preload_done == 1 and preload_failed.size() == 1 and retry_queue.is_empty(), "Exhausted retry did not become terminal exactly once")
	var permanent: Dictionary = plex._poster_http_failure(HTTPRequest.RESULT_SUCCESS, 404)
	_handle_artwork_failure({"path": "missing", "keys": []}, permanent, now)
	assert(preload_done == 2 and preload_failed.size() == 2 and retry_queue.is_empty(), "Permanent error was retried")
	now += PRESSURE_WINDOW_MS
	for _i in range(RECOVERY_SUCCESS_COUNT):
		_record_network_success(now)
	assert(artwork_concurrency == int(FULL_POSTER_CONCURRENCY * 0.8) + 5, "Stable downloads did not restore capacity")
	for burst in range(12):
		now += PRESSURE_WINDOW_MS
		for _i in range(3):
			_record_pressure(now)
	assert(artwork_concurrency == MIN_POSTER_CONCURRENCY, "Adaptive worker floor was not preserved")
	_ensure_full_workers()
	assert(full_workers.size() >= MIN_POSTER_CONCURRENCY, "Worker pool failed to allocate")
	# Deliver one retried success through the actual worker callback, then
	# cancel a pending retry to verify it cannot revive a closed session.
	preload_done = 0
	preload_failed.clear()
	full_worker_jobs[0] = {"path": "recovered", "keys": [], "id": 777, "attempt": 1}
	full_workers[0].last_poster_from_cache = true
	_full_worker_ready(777, Image.create(2, 2, false, Image.FORMAT_RGBA8), 0)
	assert(preload_done == 1 and retry_recovered == 1 and retry_queue.is_empty(), "Recovered asset was not counted exactly once")
	_full_worker_ready(777, Image.create(2, 2, false, Image.FORMAT_RGBA8), 0)
	assert(preload_done == 1, "Stale worker completion changed progress")
	_handle_artwork_failure({"path": "cancelled", "keys": []}, timeout_failure, now)
	_cancel_full_workers()
	assert(retry_queue.is_empty() and _full_active_count() == 0, "Cancellation left retry work active")
	load_phase = "display"
	assert(_poster_worker_limit() == DISPLAY_POSTER_CONCURRENCY, "Display concurrency changed")
	display_geometry_ready = false
	_check_loading_complete()
	assert(load_phase == "display", "Store opened before geometry was ready")
	load_phase = ""
	assert(_poster_worker_limit() == BACKGROUND_POSTER_CONCURRENCY, "Background concurrency changed")
	_reset_artwork_retry_stats()
	preload_failed.clear()
	preload_total = 0
	preload_done = 0
	print("RETRO_RENTAL_ARTWORK_RETRY_OK")

func _reset_artwork_retry_stats() -> void:
	artwork_concurrency = int(device_preferences["download_workers"])
	retry_queue.clear()
	pressure_failures.clear()
	last_pressure_tick = -PRESSURE_WINDOW_MS
	last_limit_change = -PRESSURE_WINDOW_MS
	network_success_streak = 0
	retry_attempts = 0
	retry_recovered = 0
	artwork_failure_counts.clear()
	last_artwork_summary = ""

func _artwork_failure_summary(max_kinds: int = 3) -> String:
	var kinds := artwork_failure_counts.keys()
	kinds.sort_custom(func(a, b): return int(artwork_failure_counts[a]) > int(artwork_failure_counts[b]))
	var parts: PackedStringArray = []
	for kind in kinds.slice(0, max_kinds):
		parts.append("%s: %d" % [kind, artwork_failure_counts[kind]])
	if kinds.size() > max_kinds:
		parts.append("+%d other types" % (kinds.size() - max_kinds))
	return " · ".join(parts)

func _save_artwork_summary(label: String) -> void:
	last_artwork_summary = "%s | Retries: %d | Recovered: %d | Unresolved: %d" % [label, retry_attempts, retry_recovered, preload_failed.size() + fallback_paths.size()]
	if not artwork_failure_counts.is_empty():
		last_artwork_summary += "\n" + _artwork_failure_summary(3)
	print("Retro Rental: ", last_artwork_summary, " (artwork worker limit: ", artwork_concurrency, ")")

func _record_pressure(now: int) -> void:
	last_pressure_tick = now
	network_success_streak = 0
	while not pressure_failures.is_empty() and now - pressure_failures[0] > PRESSURE_WINDOW_MS:
		pressure_failures.pop_front()
	pressure_failures.append(now)
	# Reduce by 20% on a burst; let existing requests finish without cancelling.
	if pressure_failures.size() >= 3 and now - last_limit_change >= 2000:
		var new_limit := maxi(MIN_POSTER_CONCURRENCY, int(float(artwork_concurrency) * 0.8))
		if new_limit < artwork_concurrency:
			artwork_concurrency = new_limit
			last_limit_change = now
			print("Retro Rental artwork worker limit reduced to ", artwork_concurrency)
		pressure_failures.clear()

func _record_network_success(now: int) -> void:
	if artwork_concurrency >= int(device_preferences["download_workers"]):
		return
	network_success_streak += 1
	if network_success_streak >= RECOVERY_SUCCESS_COUNT and now - last_pressure_tick >= PRESSURE_WINDOW_MS and now - last_limit_change >= PRESSURE_WINDOW_MS:
		artwork_concurrency = mini(int(device_preferences["download_workers"]), artwork_concurrency + 5)
		network_success_streak = 0
		last_limit_change = now
		print("Retro Rental artwork worker limit restored to ", artwork_concurrency)

func _handle_artwork_failure(request: Dictionary, failure: Dictionary, now: int) -> void:
	var kind := str(failure.get("kind", "Unknown artwork failure"))
	artwork_failure_counts[kind] = int(artwork_failure_counts.get(kind, 0)) + 1
	if load_phase == "artwork" and bool(failure.get("pressure", false)):
		_record_pressure(now)
	var attempt := int(request.get("attempt", 0))
	if bool(failure.get("retryable", false)) and attempt < int(device_preferences["retries"]):
		request["attempt"] = attempt + 1
		request["due_ms"] = now + POSTER_RETRY_DELAYS_MS[attempt]
		retry_queue.append(request)
		return
	var path := str(request["path"])
	if not preload_failed.has(path):
		preload_failed.append(path)
	if load_phase == "artwork":
		preload_done += 1
	elif load_phase == "display":
		display_done += request["keys"].size()
	_update_loading_progress()

func _take_ready_retry(now: int) -> Dictionary:
	for i in range(retry_queue.size()):
		if int(retry_queue[i]["due_ms"]) <= now:
			var request: Dictionary = retry_queue[i]
			retry_queue.remove_at(i)
			retry_attempts += 1
			return request
	return {}

func _full_active_count() -> int:
	var count := 0
	for job in full_worker_jobs:
		if not job.is_empty():
			count += 1
	return count

func _schedule_full_pump() -> void:
	if full_pump_scheduled:
		return
	full_pump_scheduled = true
	_full_next_poster.call_deferred()

func _full_next_poster() -> void:
	full_pump_scheduled = false
	if demo_mode:
		if not full_store.active or load_phase in ["building", "failed"] or (load_phase == "display" and not display_geometry_ready):
			return
		for i in range(4):
			var entry := _take_full_poster_request()
			if entry.is_empty():
				return
			var image := DemoCatalog.cover(str(entry["path"]))
			if image != null:
				full_store.set_feature_cover(str(entry["path"]), image)
				for key in entry["keys"]:
					full_store.set_cover(key, image)
		if not full_queue.is_empty() or not full_background.is_empty():
			_schedule_full_pump()
		return
	if not full_store.active and load_phase != "artwork":
		return
	if load_phase == "display" and not display_geometry_ready:
		return
	if load_phase in ["failed", "building"]:
		return
	if full_queue.is_empty() and full_background.is_empty() and retry_queue.is_empty():
		_check_loading_complete()
		return
	_ensure_full_workers()
	# Count all occupied workers. An adaptive reduction must not start extra
	# requests just because an earlier-index worker is free.
	for i in range(full_workers.size()):
		if _full_active_count() >= _poster_worker_limit():
			return
		if not full_worker_jobs[i].is_empty():
			continue
		var request := _take_ready_retry(Time.get_ticks_msec())
		if request.is_empty():
			request = _take_full_poster_request()
		if request.is_empty():
			_check_loading_complete()
			return
		poster_request_id += 1
		request["id"] = poster_request_id
		full_worker_jobs[i] = request
		full_workers[i].load_poster(str(request["path"]), poster_request_id)

func _full_worker_ready(request_id: int, image: Image, index: int) -> void:
	if index < 0 or index >= full_worker_jobs.size():
		return
	var request: Dictionary = full_worker_jobs[index]
	if request.is_empty() or int(request["id"]) != request_id:
		return
	full_worker_jobs[index] = {}
	if full_store.active:
		full_store.set_feature_cover(str(request["path"]), image)
		for key in request["keys"]:
			full_store.set_cover(key, image)
	if load_phase in ["artwork", "display"] and int(request.get("attempt", 0)) > 0:
		retry_recovered += 1
	if load_phase == "artwork":
		if not full_workers[index].last_poster_from_cache:
			_record_network_success(Time.get_ticks_msec())
		preload_done += 1
		_update_loading_progress()
	elif load_phase == "display":
		display_done += request["keys"].size()
		_update_loading_progress()
	_schedule_full_pump()

func _full_worker_failed(request_id: int, index: int) -> void:
	if index < 0 or index >= full_worker_jobs.size():
		return
	var request: Dictionary = full_worker_jobs[index]
	if request.is_empty() or int(request["id"]) != request_id:
		return
	full_worker_jobs[index] = {}
	if load_phase in ["artwork", "display"]:
		_handle_artwork_failure(request, full_workers[index].last_poster_failure, Time.get_ticks_msec())
	_schedule_full_pump()

func _full_inspect(item: Dictionary) -> void:
	_reset_phase3_navigation()
	beta_continue_origin = false
	_cancel_full_workers()
	full_store.pause_room()
	full_request_id = -1
	plex_panel.visible = true
	_show_details(item, true)

func _load_tv_list(key: String, title: String) -> void:
	tv_list_key = key
	tv_list_title = title
	tv_list_items = []
	plex_screen = "store_children_loading"
	plex_text.text = "Loading " + title + "…"
	_clear_plex_list()
	_browse_button("Back", _tv_list_back).grab_focus()
	if beta_items.has(key) and str(beta_items[key].get("type", "")) == "album":
		_store_children_ready(_album_tracks(key), title)
		return
	if plex.offline:
		var children: Array = []
		for item in beta_items.values():
			var parent := _catalog_rating_key(item.get("parentRatingKey", ""))
			if parent == key:
				children.append(item)
		children.sort_custom(func(a, b): return int(a.get("index", 0)) < int(b.get("index", 0)))
		_store_children_ready(children, title)
		return
	plex.load_store_children(key, title)


func _store_children_ready(items: Array, title: String) -> void:
	if plex_screen != "store_children_loading":
		return
	tv_list_items = items
	if beta_items.has(tv_list_key) and str(beta_items[tv_list_key].get("type", "")) == "album":
		var category := str(beta_items[tv_list_key].get("_library_type", "music"))
		for item in tv_list_items:
			if item is Dictionary:
				item["_library_type"] = category
		tv_list_items.sort_custom(func(a, b): return int(a.get("parentIndex", 0)) * 100000 + int(a.get("index", 0)) < int(b.get("parentIndex", 0)) * 100000 + int(b.get("index", 0)))
	tv_list_title = title
	_render_tv_list()


func _render_tv_list() -> void:
	plex_screen = "tv_list"
	_clear_plex_list()
	plex_text.text = tv_list_title + "  •  " + str(tv_list_items.size()) + " titles"
	_browse_button("Back", _tv_list_back).grab_focus()
	for item in tv_list_items:
		if not item is Dictionary:
			continue
		var kind := str(item.get("type", ""))
		var key := str(item.get("ratingKey", ""))
		var title := str(item.get("title", "Untitled"))
		if kind == "track":
			title = ("Chapter " if item.get("_library_type") == "audiobook" else "Track ") + str(item.get("index", "")) + "  •  " + title + "  •  " + _watch_status(item)
		if kind == "episode":
			title = "Episode " + str(item.get("index", "")) + "  •  " + title + "  •  " + _watch_status(item)
		if kind in ["show", "season"] and plex.valid_media_key(key):
			_tv_thumbnail_row(title, item, _open_children.bind(key, title))
		else:
			_tv_thumbnail_row(title, item, _show_tv_episode.bind(item))
	_next_tv_thumb.call_deferred()
	if tv_list_items.is_empty():
		plex_text.text += "\nNo titles found."


func _show_tv_episode(item: Dictionary) -> void:
	_show_details(item, true)
	plex_screen = "tv_episode"


func _tv_list_back() -> void:
	plex.invalidate_browse()
	if not tv_list_stack.is_empty():
		var previous: Dictionary = tv_list_stack.pop_back()
		tv_list_key = previous["key"]
		tv_list_title = previous["title"]
		tv_list_items = previous["items"]
		_render_tv_list()
	else:
		tv_list_key = ""
		tv_list_items.clear()
		if not phase3_entry.is_empty():
			_phase3_render()
		else:
			_return_store()


func _full_exit() -> void:
	if demo_mode:
		_close_plex()
		return
	_cancel_full_workers()
	plex.cancel_poster()
	full_request_id = -1
	plex_panel.visible = false
	if not full_stack.is_empty():
		var previous: Dictionary = full_stack.pop_back()
		full_sections = previous["sections"]
		full_store.show_catalog(full_sections)
		full_store.camera.position = previous["position"]
		full_store.camera.rotation = previous["rotation"]
		full_store._update_info()
		_schedule_full_pump()
		return
	full_store.hide_room()
	full_queue.clear()
	full_background.clear()
	if int(device_preferences["cache_budget_mb"]) > 0:
		plex.cache.trim_artwork(int(device_preferences["cache_budget_mb"]) * 1048576)
	if not is_instance_valid(full_logout_button):
		full_logout_button = _button("Log out of Plex", _logout)
	full_logout_button.visible = true
	if not is_instance_valid(beta_continue_button):
		beta_continue_button = _button("Browse library & rentals", _open_phase3_menu)
		beta_manage_button = _button("Manage Plex & storage", _show_beta_manage)
		menu.move_child(beta_continue_button, 1)
		menu.move_child(beta_manage_button, 2)
	beta_continue_button.show()
	beta_manage_button.show()
	_set_original_scene_visible(true)
	_apply_aa_test(str(device_preferences["graphics"]))
	main_canvas.visible = true
	(get_node("Camera3D") as Camera3D).current = true
	connect_button.text = "Return to store"
	status.text = "Your store is ready."
	connect_button.grab_focus()

func _build_store() -> void:
	full_store = preload("res://scripts/full_store.gd").new()
	add_child(full_store)
	full_store.cover_requested.connect(_full_cover_requested)
	full_store.inspect_requested.connect(_full_inspect)
	full_store.station_requested.connect(_open_store_station)
	full_store.exit_requested.connect(_full_exit)
	full_store.settings_requested.connect(_open_settings)
	store_room = preload("res://scripts/store_shelf.gd").new()
	add_child(store_room)
	store_room.inspect_requested.connect(_store_inspect)
	store_room.exit_requested.connect(_store_exit)
	store_room.settings_requested.connect(_open_settings)

func _set_original_scene_visible(value: bool) -> void:
	if is_instance_valid(storefront_geometry):
		storefront_geometry.visible = value

func _open_store() -> void:
	if page_items.is_empty():
		return
	_clear_plex_list()
	plex_panel.visible = false
	main_canvas.visible = false
	_set_original_scene_visible(false)
	get_viewport().gui_release_focus()
	store_room.show_room(page_items)
	_apply_aa_test(str(device_preferences["graphics"]), true)
	_start_shelf_posters()

func _start_page_preload() -> void:
	page_preloading = true
	shelf_queue.clear()
	shelf_request_id = -1
	for i in range(mini(page_items.size(), 40)):
		if page_items[i] is Dictionary and not str(page_items[i].get("thumb", "")).is_empty():
			shelf_queue.append(i)
	if not ("--smoke-test" in OS.get_cmdline_user_args()):
		_next_shelf_poster()

func _start_shelf_posters() -> void:
	shelf_queue.clear()
	shelf_request_id = -1
	for i in range(mini(page_items.size(), 40)):
		if page_items[i] is Dictionary and not str(page_items[i].get("thumb", "")).is_empty() and (store_room.cover_meshes[i].material_override as StandardMaterial3D).albedo_texture == null:
			shelf_queue.append(i)
	if not ("--smoke-test" in OS.get_cmdline_user_args()):
		_next_shelf_poster()

func _next_shelf_poster() -> void:
	if (not store_room.active and not page_preloading) or shelf_request_id != -1 or shelf_queue.is_empty():
		return
	shelf_slot = shelf_queue.pop_front()
	poster_request_id += 1
	shelf_request_id = poster_request_id
	plex.load_poster(str(page_items[shelf_slot].get("thumb", "")), shelf_request_id)

func _poster_failed(request_id: int) -> void:
	if request_id == detail_background_request_id:
		detail_background_request_id = -1
		return
	if request_id == poster_request_id and plex_screen in ["detail", "store_detail", "tv_episode"] and is_instance_valid(poster_status):
		poster_status.text = "Cover unavailable"
		_next_detail_background.call_deferred(request_id)
		return
	if request_id == poster_request_id and is_instance_valid(tv_thumb_button):
		tv_thumb_button = null
		_next_tv_thumb.call_deferred()
		return
	if (store_room.active or page_preloading) and request_id == shelf_request_id:
		shelf_request_id = -1
		_next_shelf_poster.call_deferred()

func _store_inspect(index: int) -> void:
	if index < 0 or index >= page_items.size() or not page_items[index] is Dictionary:
		return
	store_room.pause_room()
	shelf_request_id = -1
	shelf_queue.clear()
	plex_panel.visible = true
	_show_details(page_items[index], true)

func _return_store() -> void:
	_clear_plex_list()
	if full_store_session and full_store.visible:
		plex_panel.visible = false
		get_viewport().gui_release_focus()
		full_request_id = -1
		full_store.resume_room()
		_schedule_full_pump()
		return
	plex_panel.visible = false
	get_viewport().gui_release_focus()
	store_room.resume_room()
	_start_shelf_posters()

func _hide_store() -> void:
	shelf_request_id = -1
	shelf_queue.clear()
	plex.cancel_poster()
	store_room.hide_room()
	_set_original_scene_visible(true)
	_apply_aa_test(str(device_preferences["graphics"]))
	main_canvas.visible = true
	(get_node("Camera3D") as Camera3D).current = true

func _store_exit() -> void:
	_hide_store()
	plex_panel.visible = true
	_render_page()

func _format_year(value) -> String:
	if value == null:
		return "Unknown"
	if value is int or value is float:
		return str(int(value)) if int(value) > 0 else "Unknown"
	var year := str(value).strip_edges()
	if year.is_valid_float() and float(year) > 0.0:
		return str(int(float(year)))
	return "Unknown"

func _cache_report_text() -> String:
	var report: Dictionary = plex.cache.storage_report()
	var metadata: int = report.get("metadata", 0)
	var artwork: int = report.get("artwork", 0)
	return "Total cache: %s (%d bytes)\nArtwork: %s | Metadata: %s | Files: %d" % [String.humanize_size(metadata + artwork), metadata + artwork, String.humanize_size(artwork), String.humanize_size(metadata), int(report.get("files", 0))] + _artwork_profile_report()

func _select_artwork(items: Array, collections: Array, tv_artwork: Array) -> Dictionary:
	var selected: Dictionary = {}
	var entries := items.duplicate()
	entries.append_array(tv_artwork)
	for collection in collections:
		if collection is Dictionary:
			var entry: Dictionary = collection.duplicate()
			entry["type"] = "collection"
			entries.append(entry)
			if collection.get("items") is Array:
				entries.append_array(collection["items"])
	for item in entries:
		if not item is Dictionary:
			continue
		var kind := str(item.get("type", item.get("_library_type", "")))
		if kind == "track":
			continue
		var fields := ["thumb"] if kind in ["episode", "collection", "album"] else ["thumb", "art"]
		for field in fields:
			var path := str(item.get(field, "")).split("?")[0]
			if not path.is_empty():
				var profile := "background" if field == "art" else ("episode" if kind == "episode" else "cover")
				if not selected.has(path) or selected[path] == "episode":
					selected[path] = profile
	return selected

func _artwork_profile_report() -> String:
	var counts := {"cover": 0, "background": 0, "episode": 0}
	for profile in plex.artwork_profiles.values():
		if counts.has(profile):
			counts[profile] += 1
	return "\nSelected covers: %d | Backgrounds: %d | Episode thumbnails: %d" % [counts["cover"], counts["background"], counts["episode"]]

var playback_status: Label
var playback_requesting := false
var resume_button: Button
var watch_button: Button
var resume_position := 0
var resume_preview: Dictionary = {}
var resume_key := ""
var resume_kind := ""

func _playback_caption(item: Dictionary, trailer: bool) -> String:
	var title := str(item.get("title", "")).strip_edges()
	if title.is_empty():
		title = "Retro Rental"
	if trailer:
		return title + " — Trailer" if not title.to_lower().contains("trailer") else title
	if str(item.get("type", "")) == "track":
		var album := str(item.get("parentTitle", ""))
		return (album + " — " if not album.is_empty() else "") + title + _source_suffix(item)
	if str(item.get("type", "")) == "episode":
		var series := str(item.get("grandparentTitle", "")).strip_edges()
		if not series.is_empty():
			var season := int(item.get("parentIndex", 0))
			var episode := int(item.get("index", 0))
			var number := "  S%02dE%02d" % [season, episode] if episode > 0 else ""
			return series + number + " — " + title + _source_suffix(item)
	return title + _source_suffix(item)

func _source_suffix(item: Dictionary) -> String:
	var source_name := str(item.get("_source_name", ""))
	return " (" + source_name + ")" if not source_name.is_empty() else ""

func _safe_media_path(path: String, prefix: String) -> bool:
	if not path.begins_with(prefix) or path.length() <= prefix.length():
		return false
	# Plex external subtitle keys are numeric resources; accept no encoded
	# alternate path forms (URI decoding differs across Godot versions).
	if prefix == "/library/streams/":
		var id := path.trim_prefix(prefix)
		return id.is_valid_int() and id.to_int() > 0 and str(id.to_int()) == id
	var lowered := path.to_lower()
	for encoded in ["%2e", "%2f", "%5c", "%3f", "%23", "%0d", "%0a", "%25"]:
		if encoded in lowered:
			return false
	var decoded := path.uri_decode()
	return not (".." in decoded or "?" in decoded or "#" in decoded or "\r" in decoded or "\n" in decoded or "\\" in decoded)

func _playback_milliseconds(value) -> int:
	if value is int or value is float:
		return clampi(int(value), 0, 2147483647)
	if value is String and value.is_valid_int():
		return clampi(int(value), 0, 2147483647)
	return 0

func _plex_rating_key(value) -> String:
	if value is String and value.is_valid_int() and value.to_int() > 0:
		return str(value.to_int())
	if (value is int or value is float) and value > 0 and value == int(value):
		return str(int(value))
	return ""

func _catalog_rating_key(value) -> String:
	var native := _plex_rating_key(value)
	if not native.is_empty():
		return native
	var candidate := str(value)
	return candidate if plex.valid_media_key(candidate) else ""

func _item_playback_scope(key: String) -> String:
	if demo_mode:
		return DemoCatalog.scope()
	var route: Dictionary = plex.source_for_key(key)
	return str(route.get("scope", "")) if "~" in key else _playback_scope()

func _same_plex_route(key: String, server: String, token: String) -> bool:
	var route: Dictionary = plex.source_for_key(key)
	return server == str(route.get("uri", "")) and token == str(route.get("token", ""))

func _item_duration(item: Dictionary, media: Dictionary = {}, part: Dictionary = {}) -> int:
	for value in [item.get("duration", 0), media.get("duration", 0), part.get("duration", 0)]:
		var duration := _playback_milliseconds(value)
		if duration > 0:
			return duration
	return 0

func _resume_descriptor(item: Dictionary, media: Dictionary = {}, part: Dictionary = {}) -> Dictionary:
	return {"resume_ms": _playback_milliseconds(item.get("viewOffset", 0)),
		"duration_ms": _item_duration(item, media, part),
		"view_count": _playback_milliseconds(item.get("viewCount", 0)),
		"viewed_at": _playback_milliseconds(item.get("lastViewedAt", 0))}

func _resume_offset(offset: int, duration: int) -> int:
	return offset if offset >= 1000 and (duration <= 0 or offset < duration) else 0

func _resume_time_label(ms: int) -> String:
	var seconds := int(ms / 1000.0)
	var minutes := int(seconds / 60.0)
	return "%d:%02d:%02d" % [int(minutes / 60.0), minutes % 60, seconds % 60] if minutes >= 60 else "%d:%02d" % [minutes, seconds % 60]

# Java plugin methods are dynamically registered on JNISingleton; Object.has_method
# does not reliably enumerate them. Godot 4.6 exposes has_java_method specifically
# for this purpose. Ordinary Object reflection remains useful for desktop test doubles.
func _native_has_method(bridge, method: StringName) -> bool:
	if not is_instance_valid(bridge):
		return false
	if bridge.is_class("JNISingleton") or bridge.has_method(&"has_java_method"):
		return bridge.has_java_method(method)
	return bridge.has_method(method)

func _playback_bridge_mode(bridge, mode: String) -> String:
	if _native_has_method(bridge, &"playAdvancedMedia"):
		return "advanced"
	# Never silently restart from zero when a user explicitly requests Resume.
	if mode != "resume" and _native_has_method(bridge, &"playMediaWithTitle"):
		return "basic"
	return "unavailable"

# Model the JNI bridge's separate Java method table: these Java methods are
# deliberately absent from the ordinary GDScript method table of this fixture.
class PlaybackBridgeFixture extends RefCounted:
	var java_methods: Array[StringName] = []
	func has_java_method(method: StringName) -> bool:
		return method in java_methods

func _test_playback_bridge() -> void:
	var bridge := PlaybackBridgeFixture.new()
	bridge.java_methods = [&"playAdvancedMedia", &"previewResume", &"playMediaWithTitle"]
	assert(not bridge.has_method(&"playAdvancedMedia"), "Fixture must reproduce the JNI reflection mismatch")
	assert(_native_has_method(bridge, &"playAdvancedMedia") and _native_has_method(bridge, &"previewResume"), "Registered Java methods were not recognized")
	assert(_playback_bridge_mode(bridge, "restart") == "advanced" and _playback_bridge_mode(bridge, "resume") == "advanced", "Advanced playback must not be bypassed")
	bridge.java_methods = [&"playAdvancedMedia"]
	assert(_playback_bridge_mode(bridge, "restart") == "advanced", "Optional resume preview must not block playback")
	bridge.java_methods = [&"playMediaWithTitle"]
	assert(_playback_bridge_mode(bridge, "restart") == "basic", "Basic playback recovery unavailable")
	assert(_playback_bridge_mode(bridge, "resume") == "unavailable", "Resume must not silently restart through basic playback")
	assert(not _native_has_method(null, &"previewResume"), "Missing bridge must be handled")
	print("RETRO_RENTAL_PLAYBACK_BRIDGE_OK")

func _update_resume_button() -> void:
	if not is_instance_valid(resume_button):
		return
	if demo_mode and not bool(resume_preview.get("_demo_playable", false)):
		resume_button.disabled = true
		watch_button.disabled = true
		resume_button.hide()
		watch_button.hide()
		if is_instance_valid(playback_status):
			playback_status.text = "Browse-only classic title. Find full films on the WATCH NOW shelf."
		return
	if is_instance_valid(watch_button):
		watch_button.disabled = plex.offline
		_style_footer_focus(watch_button)
	if plex.offline:
		resume_button.disabled = true
		_style_footer_focus(resume_button)
		if is_instance_valid(playback_status):
			playback_status.text = "Reconnect to Plex to play this title."
		_wire_footer_navigation(detail_synopsis_scroll)
		return
	var descriptor := _resume_descriptor(resume_preview)
	var media = resume_preview.get("Media", [])
	if media is Array and not media.is_empty():
		var has_known_parts := false
		var single_part := false
		for entry in media:
			if not entry is Dictionary:
				continue
			var parts = entry.get("Part", [])
			if not parts is Array or parts.is_empty():
				continue
			has_known_parts = true
			if parts.size() == 1 and parts[0] is Dictionary:
				single_part = true
				descriptor = _resume_descriptor(resume_preview, entry, parts[0])
				break
		if has_known_parts and not single_part:
			_set_resume_display(0)
			return
	var position := _resume_offset(descriptor["resume_ms"], descriptor["duration_ms"])
	if Engine.has_singleton("RetroRentalVault"):
		var vault = Engine.get_singleton("RetroRentalVault")
		if _native_has_method(vault, &"previewResume"):
			position = vault.previewResume(_item_playback_scope(resume_key), plex.native_key(resume_key), JSON.stringify(descriptor))
	_set_resume_display(position)

func _playback_scope() -> String:
	if demo_mode:
		return DemoCatalog.scope()
	if not plex.cache.scope.is_empty():
		return plex.cache.scope
	# Keep the private identity stable even if catalog caching is unavailable.
	if not plex.server_url.is_empty() and not plex.server_token.is_empty():
		return (plex.server_url + ":" + plex.server_token.sha256_text()).sha256_text()
	return ""

func _set_resume_display(position: int) -> void:
	resume_position = position
	var has_progress := position > 0
	resume_button.disabled = not has_progress
	var caption := "Resume from " + _resume_time_label(position) if has_progress else "Resume (no saved position)"
	if resume_button.text != caption:
		resume_button.text = caption
	if is_instance_valid(watch_button):
		var watch_caption := "Start from beginning" if has_progress else ("Listen" if resume_kind == "track" else ("Watch movie" if resume_kind == "movie" else "Watch episode"))
		if watch_button.text != watch_caption:
			watch_button.text = watch_caption
		_style_footer_focus(watch_button)
	_style_footer_focus(resume_button)
	_wire_footer_navigation(detail_synopsis_scroll, resume_button if has_progress else watch_button)

func _detail_request_current(status: Label, server: String, token: String) -> bool:
	return is_instance_valid(status) and status == playback_status and plex_panel.visible and plex_screen in ["detail", "store_detail", "tv_episode"] and _same_plex_route(resume_key, server, token)

# Trailer metadata parsing is retained for compatibility; no trailer UI or
# discovery request is started from title details.
var plex_trailer_path := RegEx.create_from_string("^/services/iva/assets/[0-9]{1,18}/video[.]mp4([?](fmt|bitrate)=[0-9]{1,8}(&(fmt|bitrate)=[0-9]{1,8})?)?$")

func _plex_online_trailer_path(path: String) -> bool:
	var match_value := plex_trailer_path.search(path)
	return match_value != null and match_value.get_string() == path

func _is_trailer_extra(extra) -> bool:
	return extra is Dictionary and (str(extra.get("subtype", "")).to_lower() == "trailer" or str(extra.get("extraType", "")) in ["1", "1.0"])

func _trailer_rating_key(path: String) -> String:
	var key := _plex_rating_key(path.trim_prefix("/library/metadata/"))
	return key if path == "/library/metadata/" + key else ""

func _trailer_candidates(container: Dictionary, key: String, title: String) -> Dictionary:
	var result := {"sources": [], "keys": []}
	var candidates: Array = []
	var entries = container.get("Metadata")
	if not entries is Array:
		return result
	for entry in entries:
		if _is_trailer_extra(entry):
			candidates.append(entry)
		elif entry is Dictionary and _plex_rating_key(entry.get("ratingKey", key)) == key:
			var extras = entry.get("Extras")
			if extras is Dictionary and extras.get("Metadata") is Array:
				candidates.append_array(extras["Metadata"])
			var primary := _trailer_rating_key(str(entry.get("primaryExtraKey", "")))
			if not primary.is_empty() and primary != key:
				result["keys"].append(primary)
	for candidate in candidates:
		if not _is_trailer_extra(candidate):
			continue
		var extra_key := _trailer_rating_key(str(candidate.get("key", "")))
		if not extra_key.is_empty() and extra_key != key and not result["keys"].has(extra_key):
			result["keys"].append(extra_key)
	result["sources"] = _playback_sources({"Metadata": [{"title": title, "Extras": {"Metadata": candidates}}]}, true)
	return result

func _metadata_item(result: Array, key: String) -> Dictionary:
	if not result[0] or not result[1] is Dictionary:
		return {}
	var container = result[1].get("MediaContainer", {})
	if not container is Dictionary:
		return {}
	var entries = container.get("Metadata", [])
	if not entries is Array or entries.is_empty() or not entries[0] is Dictionary:
		return {}
	var item: Dictionary = entries[0]
	if _plex_rating_key(item.get("ratingKey", key)) != key:
		return {}
	return item

func _update_movie_tagline(item: Dictionary) -> void:
	if not is_instance_valid(movie_tagline):
		return
	if item.has("tagline"):
		var raw = item.get("tagline")
		movie_tagline.text = raw.strip_edges() if raw is String else ""
	movie_tagline.visible = not movie_tagline.text.is_empty()
	movie_tagline.tooltip_text = movie_tagline.text

func _refresh_resume_preview(key: String, status: Label) -> void:
	if plex.offline:
		return
	var route_context: Dictionary = plex.source_for_key(key)
	var server: String = str(route_context.get("uri", ""))
	var token: String = str(route_context.get("token", ""))
	var native: String = plex.native_key(key)
	if not _detail_request_current(status, server, token) or server.is_empty():
		return
	var result: Array = await plex._request(server + "/library/metadata/" + native, HTTPClient.METHOD_GET, token)
	if not _detail_request_current(status, server, token):
		return
	var item := _metadata_item(result, native)
	if not item.is_empty():
		resume_preview = item
		_update_movie_tagline(item)
		_update_resume_button()

func _external_subtitle_sources(part: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var streams = part.get("Stream", [])
	if not streams is Array:
		return result
	var seen := {}
	for stream in streams:
		if not stream is Dictionary or str(stream.get("streamType", "")) not in ["3", "3.0"]:
			continue
		var path := str(stream.get("key", ""))
		var codec := str(stream.get("codec", "")).to_lower()
		if not _safe_media_path(path, "/library/streams/") or seen.has(path) or codec not in ["srt", "subrip", "vtt", "webvtt", "ass", "ssa"]:
			continue
		seen[path] = true
		result.append({"path": path, "codec": codec, "language": str(stream.get("languageTag", stream.get("languageCode", ""))), "label": str(stream.get("displayTitle", stream.get("language", ""))),
			"release": str(stream.get("title", "")), "selected": str(stream.get("selected", false)).to_lower() in ["true", "1", "1.0"]})
	return result

func _playback_sources(container: Dictionary, trailer: bool, requested_key: String = "", requested_kind: String = "") -> Array[Dictionary]:
	var entries = container.get("Metadata", [])
	var sources: Array[Dictionary] = []
	if not entries is Array or entries.is_empty() or not entries[0] is Dictionary:
		return sources
	var item: Dictionary = entries[0]
	var candidates: Array = []
	if trailer:
		var extras = item.get("Extras", {})
		if extras is Dictionary and extras.get("Metadata", []) is Array:
			for extra in extras.get("Metadata", []):
				if _is_trailer_extra(extra):
					candidates.append(extra)
	else:
		candidates.append(item)
	var seen := {}
	for candidate in candidates:
		var media_entries = candidate.get("Media", [])
		if not media_entries is Array:
			continue
		for media_index in range(media_entries.size()):
			var media = media_entries[media_index]
			if not media is Dictionary or not media.get("Part") is Array:
				continue
			for part_index in range(media["Part"].size()):
				var part = media["Part"][part_index]
				if not part is Dictionary:
					continue
				var path := str(part.get("key", ""))
				# Keep the existing same-server direct-play allowlist and header-only token.
				if seen.has(path) or not (_safe_media_path(path, "/library/parts/") or (trailer and _plex_online_trailer_path(path))):
					continue
				seen[path] = true
				var caption: String = _playback_caption(candidate, trailer)
				if trailer and str(candidate.get("title", "")).strip_edges().is_empty():
					caption = _playback_caption(item, true)
				# Whole-item progress is valid only for one-part movie/episode sources.
				var kind := str(candidate.get("type", requested_kind))
				var rating_key := _plex_rating_key(candidate.get("ratingKey", requested_key))
				var sync_allowed: bool = not trailer and kind in ["movie", "episode", "track"] and not rating_key.is_empty() and (requested_key.is_empty() or rating_key == requested_key) and media["Part"].size() == 1
				var progress := _resume_descriptor(candidate, media, part)
				sources.append({"path": path, "title": caption, "rating_key": rating_key if sync_allowed else "",
					"duration_ms": progress["duration_ms"], "resume_ms": progress["resume_ms"] if sync_allowed else 0,
					"view_count": progress["view_count"], "viewed_at": progress["viewed_at"],
					"subtitles": [] if kind == "track" else _external_subtitle_sources(part), "is_audio": kind == "track", "media_index": media_index, "part_index": part_index})
	return sources

func _test_playback_sources() -> void:
	var sample := {"Metadata": [{"title": "Example", "type": "movie", "ratingKey": "42", "duration": 600000, "viewOffset": 120000, "Media": [
		{"Part": [{"key": "/library/parts/1/file.mp4"}, {"key": "/library/parts/1/file.mp4"},
			{"key": "https://example.com/video"}, {"key": "/library/parts/../private"}, {"key": "/library/parts/2?token=invalid"}]}],
		"Extras": {"Metadata": [
			{"title": "Behind the scenes", "subtype": "featurette", "Media": [{"Part": [{"key": "/library/parts/3/extra.mp4"}]}]},
			{"title": "Official preview", "subtype": "trailer", "Media": [{"Part": [{"key": "/library/parts/4/trailer.mp4"}]}]}
		]}}]}
	var movies := _playback_sources(sample, false)
	assert(movies.size() == 1 and movies[0]["path"] == "/library/parts/1/file.mp4" and movies[0]["title"] == "Example", "Direct playback source safety or title changed")
	var trailers := _playback_sources(sample, true)
	assert(trailers.size() == 1 and trailers[0]["path"] == "/library/parts/4/trailer.mp4" and trailers[0]["title"] == "Official preview — Trailer", "Trailer caption or selection changed")
	assert(_playback_caption({"title": "Pilot", "type": "episode", "grandparentTitle": "Example Series", "parentIndex": 1, "index": 2}, false) == "Example Series  S01E02 — Pilot", "Episode caption missing")
	assert(_playback_sources({"Metadata": null}, false).is_empty(), "Malformed metadata must not launch playback")
	var single := {"Metadata": [{"type": "episode", "title": "Episode", "ratingKey": "123", "duration": 600000, "viewOffset": 120000, "Media": [
		{"Part": [{"key": "/library/parts/5/file.mkv", "Stream": [
			{"streamType": 3, "key": "/library/streams/5", "codec": "srt", "languageCode": "eng", "displayTitle": "English"},
			{"streamType": 3, "key": "/library/streams/5", "codec": "srt"},
			{"streamType": 3, "key": "/library/streams/%2e%2e/private", "codec": "srt"},
			{"streamType": 3, "key": "/library/streams/6", "codec": "pgs"},
			{"streamType": 3, "key": "https://other.example/stream", "codec": "vtt"},
			{"streamType": 2, "key": "/library/streams/7", "codec": "srt"}
		]}]}]}]}
	var episode := _playback_sources(single, false)
	assert(episode.size() == 1 and episode[0]["rating_key"] == "123" and episode[0]["resume_ms"] == 120000 and episode[0]["duration_ms"] == 600000, "Live Plex resume metadata missing")
	assert(episode[0]["subtitles"].size() == 1 and episode[0]["subtitles"][0]["path"] == "/library/streams/5", "External subtitle safety or deduplication failed")
	assert(movies[0]["rating_key"] == "" and trailers[0]["rating_key"] == "" and trailers[0]["resume_ms"] == 0, "Multi-part sources and trailers must not update whole-title progress")
	assert(_plex_rating_key(123.0) == "123" and _plex_rating_key(1.5) == "", "Numeric Plex keys must be canonical")
	assert(_resume_offset(6000, 0) == 6000 and _resume_offset(590000, 600000) == 590000 and _resume_offset(600000, 600000) == 0, "Resume threshold mismatch")
	assert(_item_duration({"duration": 0}, {"duration": 12000}) == 12000, "Duration fallback missing")
	var omitted := _playback_sources({"Metadata": [{"title": "Example", "Media": [{"Part": [{"key": "/library/parts/12/file.mp4"}]}]}]}, false, "123", "movie")
	assert(omitted.size() == 1 and omitted[0]["rating_key"] == "123", "Requested identity must survive omitted optional fields")
	var mismatched := _playback_sources(single, false, "456", "episode")
	assert(mismatched[0]["rating_key"] == "", "Mismatched title must not record progress")
	var online := {"title": "Series preview", "extraType": 1.0, "ratingKey": "88", "key": "/library/metadata/88",
		"Media": [{"Part": [{"key": "/services/iva/assets/419842/video.mp4?fmt=4&bitrate=2500"},
			{"key": "/services/iva/assets/419842/video.mp4?X-Plex-Token=secret"},
			{"key": "https://untrusted.invalid/video.mp4"}]}, {}]}
	var discovered := _trailer_candidates({"Metadata": [online]}, "9", "Example Series")
	assert(discovered["sources"].size() == 1 and discovered["keys"] == ["88"], "Expected one authenticated Plex-hosted trailer")
	assert(discovered["sources"][0]["rating_key"].is_empty() and discovered["sources"][0]["title"] == "Series preview — Trailer", "Trailer must not write title progress")
	assert(_trailer_candidates({"Metadata": [{"ratingKey": "9", "primaryExtraKey": "/library/metadata/88"}]}, "9", "")["keys"] == ["88"], "Primary extra lookup missing")
	assert(_trailer_candidates({"Metadata": [{"ratingKey": "10", "primaryExtraKey": "/library/metadata/88", "Extras": {"Metadata": [online]}}]}, "9", "")["sources"].is_empty(), "Other title's extras must be ignored")
	assert(_trailer_candidates({"Metadata": [{"subtype": "featurette", "Media": online["Media"]}]}, "9", "")["sources"].is_empty(), "Non-trailers must not be offered")
	assert(_trailer_candidates({}, "9", "")["sources"].is_empty(), "Unavailable extras must not offer playback")
	assert(DeviceSettings.validate({"store_promos": true}).has("store_promos") == false, "Retired lobby animation restores from an old setting")
	print("RETRO_RENTAL_PLAYBACK_SOURCES_OK")

func _play_selected_media(key: String, mode: String = "auto") -> void:
	if demo_mode:
		_play_demo_media(key, mode)
		return
	var status := playback_status
	if playback_requesting or not is_instance_valid(status) or not plex.valid_media_key(key):
		return
	if plex.offline:
		status.text = "Reconnect to Plex to play this title."
		return
	if not Engine.has_singleton("RetroRentalVault"):
		status.text = "Native playback is available in the Android app."
		return
	var requested_position := resume_position
	playback_requesting = true
	status.text = "Preparing playback…"
	var route_context: Dictionary = plex.source_for_key(key)
	var server: String = str(route_context.get("uri", ""))
	var token: String = str(route_context.get("token", ""))
	var native: String = plex.native_key(key)
	var result: Array = await plex._request(server + "/library/metadata/" + native + "?includeMarkers=1", HTTPClient.METHOD_GET, token)
	if not is_instance_valid(status) or status != playback_status:
		return
	playback_requesting = false
	if plex_screen not in ["detail", "store_detail", "tv_episode"] or not _same_plex_route(key, server, token):
		return
	if plex.offline:
		status.text = "Reconnect to Plex to play this title."
		return
	if not result[0] or not result[1] is Dictionary:
		status.text = "Unable to retrieve playback information from Plex."
		return
	var container = result[1].get("MediaContainer", {})
	if not container is Dictionary:
		status.text = "Unable to retrieve playback information from Plex."
		return
	var player = Engine.get_singleton("RetroRentalVault")
	var live_item := _metadata_item(result, native)
	if live_item.is_empty():
		status.text = "Plex did not return the selected title. Please try again."
		return
	if not live_item.is_empty():
		resume_preview = live_item
		_update_resume_button()
	var bridge_mode := _playback_bridge_mode(player, mode)
	if bridge_mode == "unavailable":
		status.text = "Resume is unavailable in the installed playback bridge." if mode == "resume" else "Native playback is unavailable in this installation."
		return
	var sources := _playback_sources(container, false, native, resume_kind)
	# Prefer a complete single-part version with a stable identity if available.
	sources.sort_custom(func(a, b): return not str(a["rating_key"]).is_empty() and str(b["rating_key"]).is_empty())
	for source in sources:
		if mode == "resume" and source["rating_key"] != native:
			continue
		if source["rating_key"] != native:
			source["rating_key"] = ""
			source["resume_ms"] = 0
		source["scope"] = _item_playback_scope(key)
		for option in ["quality", "autoplay", "audio_language", "subtitle_language", "subtitle_size", "subtitle_color", "subtitle_position"]:
			source[option] = device_preferences[option]
		if resume_kind == "track":
			source["quality"] = "direct"
			source["autoplay"] = true
			source["audio_category"] = str(beta_items.get(key, {}).get("_library_type", "music"))
		source["markers"] = live_item.get("Marker", [])
		var neighbors: Dictionary = beta_neighbors.get(key, {})
		source["previous_key"] = plex.native_key(str(neighbors.get("previous", "")))
		source["next_key"] = plex.native_key(str(neighbors.get("next", "")))
		source["resume_mode"] = mode
		source["preview_ms"] = requested_position if mode == "resume" and not source["rating_key"].is_empty() else 0
		var opened: bool = false
		if bridge_mode == "advanced":
			opened = player.playAdvancedMedia(server, token, plex.client_id, JSON.stringify(source))
		else:
			# Only use basic playback if the actual Java method table lacks the
			# advanced entry point, never on a false Object.has_method result.
			opened = player.playMediaWithTitle(server + source["path"], token, source["title"])
		if opened:
			status.text = "" if bridge_mode == "advanced" else "Basic playback only — progress and online subtitles are unavailable."
			return
	status.text = "No compatible media source was found."


func _play_demo_media(key: String, mode: String) -> void:
	if not is_instance_valid(playback_status) or not bool(beta_items.get(key, {}).get("_demo_playable", false)):
		return
	if not Engine.has_singleton("RetroRentalVault"):
		playback_status.text = "Demo playback is available in the Android app."
		return
	var bridge = Engine.get_singleton("RetroRentalVault")
	if not _native_has_method(bridge, &"playDemoMedia"):
		playback_status.text = "Update to the latest demo preview for playback."
		return
	var options := {"rating_key": key, "resume_mode": mode, "preview_ms": resume_position if mode == "resume" else 0}
	for option in ["subtitle_language", "subtitle_size", "subtitle_color", "subtitle_position"]:
		options[option] = device_preferences[option]
	var opened: bool = bridge.playDemoMedia(JSON.stringify(options))
	playback_status.text = "" if opened else "Could not open the bundled film. Try again."

func _poster_worker_limit() -> int:
	if fire_tv_stick and load_phase != "artwork":
		var workers := "display_workers" if load_phase == "display" else "background_workers"
		return mini(FIRE_TV_COVER_WORKERS, int(device_preferences[workers]))
	match load_phase:
		"artwork":
			return artwork_concurrency
		"display":
			return int(device_preferences["display_workers"])
		_:
			return int(device_preferences["background_workers"])

var tv_thumb_queue: Array[Dictionary] = []
var tv_thumb_button: Button
var tv_thumb_episode := false

func _tv_thumbnail_row(title: String, item: Dictionary, action: Callable, parent: Container = null) -> Button:
	var button := _browse_button(title, action, parent)
	var episode := str(item.get("type", "")) == "episode"
	button.custom_minimum_size.y = 84 if episode or str(item.get("type", "")) == "track" else 196
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var placeholder := Image.create(120, 68 if episode else 180, false, Image.FORMAT_RGB8)
	placeholder.fill(Color(0.13, 0.16, 0.22))
	button.icon = ImageTexture.create_from_image(placeholder)
	var path := str(item.get("thumb", ""))
	if not path.is_empty() and str(item.get("type", "")) != "track":
		tv_thumb_queue.append({"button": button, "path": path, "episode": episode})
	return button

func _next_tv_thumb() -> void:
	if plex_screen not in ["tv_list", "page", "continue_watching", "phase3_search", "phase3_checkout"] or is_instance_valid(tv_thumb_button) or "--smoke-test" in OS.get_cmdline_user_args():
		return
	while not tv_thumb_queue.is_empty():
		var entry: Dictionary = tv_thumb_queue.pop_front()
		if not is_instance_valid(entry["button"]):
			continue
		tv_thumb_button = entry["button"]
		tv_thumb_episode = entry["episode"]
		poster_request_id += 1
		_load_catalog_poster(str(entry["path"]), poster_request_id)
		return

func _brand_button(button: Button) -> void:
	RetroTheme.button(button)

func _index_beta_catalog(items: Array, children: Array) -> void:
	beta_items.clear()
	beta_neighbors.clear()
	var shows := {}
	for item in items + children:
		if not item is Dictionary:
			continue
		var key := _catalog_rating_key(item.get("ratingKey", ""))
		if key.is_empty():
			continue
		beta_items[key] = item
		if str(item.get("type", "")) in ["episode", "track"]:
			var show := _catalog_rating_key(item.get("parentRatingKey" if item.get("type") == "track" else "grandparentRatingKey", ""))
			if show.is_empty():
				continue
			if not shows.has(show):
				shows[show] = []
			shows[show].append(item)
	for show in shows:
		var episodes: Array = shows[show]
		episodes.sort_custom(func(a, b): return int(a.get("parentIndex", 0)) * 100000 + int(a.get("index", 0)) < int(b.get("parentIndex", 0)) * 100000 + int(b.get("index", 0)))
		for i in range(episodes.size()):
			var key := _catalog_rating_key(episodes[i].get("ratingKey", ""))
			beta_neighbors[key] = {"previous": _catalog_rating_key(episodes[i-1].get("ratingKey", "")) if i > 0 else "", "next": _catalog_rating_key(episodes[i+1].get("ratingKey", "")) if i + 1 < episodes.size() else ""}

func _watch_status(item: Dictionary) -> String:
	if demo_mode and not bool(item.get("_demo_playable", false)):
		return "Browse only"
	var offset := _resume_offset(_playback_milliseconds(item.get("viewOffset", 0)), _item_duration(item))
	var key := _catalog_rating_key(item.get("ratingKey", ""))
	if not key.is_empty() and Engine.has_singleton("RetroRentalVault"):
		var bridge = Engine.get_singleton("RetroRentalVault")
		if _native_has_method(bridge, &"previewResume"):
			offset = bridge.previewResume(_item_playback_scope(key), plex.native_key(key), JSON.stringify(_resume_descriptor(item)))
	if offset > 0:
		return "In progress"
	if str(item.get("type", "")) == "track":
		return "Listened" if _playback_milliseconds(item.get("viewCount", 0)) > 0 else "Unplayed"
	return "Watched" if _playback_milliseconds(item.get("viewCount", 0)) > 0 else "Unwatched"

func _poll_episode_navigation() -> void:
	if not Engine.has_singleton("RetroRentalVault") or playback_requesting:
		return
	var bridge = Engine.get_singleton("RetroRentalVault")
	if not _native_has_method(bridge, &"takePlaybackNavigation"):
		return
	var action: String = bridge.takePlaybackNavigation()
	var parts := action.split(":")
	if parts.size() != 4 or parts[0] != _item_playback_scope(resume_key) or parts[1] != plex.native_key(resume_key):
		return
	var target: String = plex.qualified_key(parts[2], plex.source_id(resume_key))
	if not beta_items.has(target):
		return
	_show_details(beta_items[target], true)
	if not beta_continue_origin:
		plex_screen = "tv_episode" if not tv_list_key.is_empty() else "store_detail"
	_play_selected_media.call_deferred(target, parts[3])


func _beta_return_menu() -> void:
	_reset_phase3_navigation()
	beta_continue_origin = false
	_clear_plex_list()
	plex_panel.hide()
	_apply_aa_test(str(device_preferences["graphics"]))
	main_canvas.show()
	connect_button.grab_focus()

func _show_continue_watching() -> void:
	beta_continue_origin = true
	main_canvas.hide()
	plex_panel.show()
	plex_screen = "continue_watching"
	_clear_plex_list()
	plex_text.text = "Continue Watching — checking Plex…"
	plex_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	plex_close.text = "Back" if not phase3_entry.is_empty() else "Back to menu"
	plex_close.grab_focus()
	phase3_continue_request += 1
	if demo_mode:
		plex_text.text = "Continue Watching — Demo Store"
		for item in beta_items.values():
			if bool(item.get("_demo_playable", false)) and _watch_status(item) == "In progress":
				_continue_row(item)
		if plex_list.get_child_count() == 0:
			plex_text.text += "\nPlay a film from WATCH NOW to save a position."
		_finish_continue_rows()
		_next_tv_thumb.call_deferred()
		return
	if plex.offline:
		plex_text.text = "Continue Watching — last synced"
		for item in beta_items.values():
			if str(item.get("type", "")) in ["movie", "episode", "track"] and _watch_status(item) == "In progress":
				_continue_row(item)
		_finish_continue_rows()
		_next_tv_thumb.call_deferred()
		return
	var request := phase3_continue_request
	if "--smoke-test" in OS.get_cmdline_user_args():
		plex_text.text = "Continue Watching"
		return
	var found: Dictionary = {}
	var missing := false
	var run: int = plex.generation
	var sources: Array = plex.active_sources.keys() if not plex.active_sources.is_empty() else [""]
	for source_id in sources:
		var route: Dictionary = plex._source_route(str(source_id))
		var reply: Array = await plex._request(str(route["uri"]) + "/hubs/continueWatching?X-Plex-Container-Size=50", HTTPClient.METHOD_GET, str(route["token"]))
		if run != plex.generation or request != phase3_continue_request or not plex_panel.visible or plex_screen != "continue_watching":
			return
		if reply[0] and reply[1] is Dictionary:
			var container = reply[1].get("MediaContainer", {})
			if container is Dictionary:
				var entries = container.get("Metadata", [])
				if entries is Array:
					entries = entries.duplicate()
					var hubs = container.get("Hub", [])
					if hubs is Array:
						for hub in hubs:
							if hub is Dictionary and hub.get("Metadata") is Array:
								entries.append_array(hub["Metadata"])
					for item in entries:
						if item is Dictionary and str(item.get("type", "")) in ["movie", "episode"]:
							var key: String = plex.qualified_key(_plex_rating_key(item.get("ratingKey", "")), str(source_id))
							if beta_items.has(key):
								var row: Dictionary = beta_items[key].duplicate()
								for progress in ["viewOffset", "viewCount", "lastViewedAt"]:
									if item.has(progress):
										row[progress] = item[progress]
								found[key] = row
		else:
			missing = true
		if Engine.has_singleton("RetroRentalVault"):
			var bridge = Engine.get_singleton("RetroRentalVault")
			if _native_has_method(bridge, &"listResume"):
				var local = JSON.parse_string(bridge.listResume(str(route.get("scope", ""))))
				if local is Array:
					for entry in local:
						if not entry is Dictionary:
							continue
						var key: String = plex.qualified_key(str(entry.get("ratingKey", "")), str(source_id))
						if not found.has(key) and beta_items.has(key):
							var item: Dictionary = beta_items[key]
							if _watch_status(item) == "In progress":
								found[key] = item
	for item in beta_items.values():
		if str(item.get("type", "")) == "track" and str(item.get("_library_type", "")) == "audiobook" and _watch_status(item) == "In progress":
			found[str(item["ratingKey"])] = item
	plex_text.text = "Continue Watching / Listening" + (" — some servers unavailable" if missing else "")
	if found.is_empty():
		plex_text.text += "
No saved titles yet. Start a movie, episode or audiobook."
	for key in found:
		var item: Dictionary = found[key]
		_continue_row(item)
	_finish_continue_rows()
	_next_tv_thumb.call_deferred()

func _continue_row(item: Dictionary) -> void:
	var button := _tv_thumbnail_row(_playback_caption(item, false) + "\n" + _watch_status(item), item, _show_continue_detail.bind(item))
	# The longest caption must never set the minimum width of the whole list.
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = _playback_caption(item, false)
	button.focus_neighbor_left = button.get_path_to(button)
	button.focus_neighbor_right = button.get_path_to(button)

func _finish_continue_rows() -> void:
	var rows := plex_list.get_children()
	if rows.is_empty():
		return
	for index in range(rows.size()):
		var row: Button = rows[index]
		row.focus_neighbor_top = row.get_path_to(rows[maxi(0, index - 1)])
		row.focus_neighbor_bottom = row.get_path_to(rows[index + 1] if index + 1 < rows.size() else plex_close)
	plex_close.focus_neighbor_top = plex_close.get_path_to(rows[-1])
	plex_close.focus_neighbor_bottom = plex_close.get_path_to(plex_close)
	rows[0].grab_focus()

func _show_continue_detail(item: Dictionary) -> void:
	beta_continue_origin = true
	_show_details(item, true)

func _show_beta_manage() -> void:
	beta_continue_origin = false
	main_canvas.hide()
	plex_panel.show()
	plex_screen = "beta_manage"
	_clear_plex_list()
	plex_text.text = "Manage Plex & storage
" + _cache_report_text()
	_browse_button("Back to menu", _beta_return_menu).grab_focus()
	if plex.offline:
		_browse_button("Reconnect to Plex", _retry_offline_connection)
		_browse_button("Switch account / sign out", _logout)
		return
	_browse_button("Change libraries", _show_beta_libraries)
	_browse_button("Change servers", _show_beta_servers)
	_browse_button("Switch account / sign out", _logout)
	_browse_button("Reload catalog & apply store layout", _beta_reload)
	_browse_button("Clear metadata cache", _confirm_beta_clear.bind("metadata"))
	_browse_button("Clear artwork cache (re-download required)", _confirm_beta_clear.bind("poster"))

func _retry_offline_connection() -> void:
	full_store_session = false
	full_store.hide_room()
	store_catalog_items.clear()
	store_catalog_collections.clear()
	beta_items.clear()
	beta_neighbors.clear()
	rental_scope = ""
	rental_keys.clear()
	full_sections.clear()
	if is_instance_valid(beta_continue_button):
		beta_continue_button.hide()
	if is_instance_valid(beta_manage_button):
		beta_manage_button.hide()
	_open_plex(false)

func _show_beta_servers() -> void:
	plex_screen = "beta_servers"
	_render_plex_source_choices(plex.servers, true)

func _show_beta_libraries() -> void:
	library_picker_origin = "manage"
	_read_library_modes()
	_render_library_selection()

func _read_library_modes() -> void:
	var config := ConfigFile.new()
	config.load(BETA_LIBRARY_PATH)
	var saved = config.get_value("media_libraries", _playback_scope(), {})
	var excluded = config.get_value("libraries", _playback_scope(), [])
	library_modes = LibrarySelection.modes_for(beta_libraries, saved if saved is Dictionary else {}, excluded if excluded is Array else [])

func _render_library_selection() -> void:
	plex_screen = "beta_libraries"
	load_phase = ""
	download_overlay.hide()
	plex_panel.show()
	main_canvas.hide()
	_clear_plex_list()
	plex_text.text = "Select media libraries for your rental experience. Music libraries can be classified as Music or Audiobooks."
	plex_actions.show()
	plex_close.hide()
	plex_footer.hide()
	library_cancel = _browse_button("Back out without saving", _cancel_library_picker, plex_actions)
	library_submit = _browse_button("Save and Open Store", _save_beta_libraries, plex_actions)
	for kind in ["movie", "show", "artist"]:
		var group := beta_libraries.filter(func(item): return str(item.get("type", "")) == kind)
		if group.is_empty():
			continue
		var heading := Label.new()
		heading.text = {"movie": "MOVIES", "show": "TV SHOWS", "artist": "MUSIC / AUDIOBOOKS"}[kind]
		RetroTheme.ink(heading, "font_color", RetroTheme.GOLD)
		plex_list.add_child(heading)
		for item in group:
			var key: String = str(item["key"])
			if kind == "artist":
				var button := _browse_button(_library_mode_caption(item), func(): pass)
				button.pressed.connect(_cycle_audio_library.bind(item, button))
				_register_library_row(button)
			else:
				var toggle := CheckButton.new()
				toggle.text = str(item["title"])
				toggle.custom_minimum_size.y = 56
				_brand_button(toggle)
				toggle.button_pressed = library_modes.get(key, "off") == kind
				toggle.toggled.connect(_toggle_video_library.bind(key, kind))
				plex_list.add_child(toggle)
				_register_library_row(toggle)
	if library_rows.is_empty():
		plex_text.text = "No supported libraries found on these servers."
		_register_library_row(_browse_button("Scan again", _load_libraries))
	_refresh_library_submit()
	for index in range(library_rows.size()):
		var row := library_rows[index]
		row.focus_neighbor_top = row.get_path_to(library_rows[maxi(0, index - 1)])
		row.focus_neighbor_bottom = row.get_path_to(library_rows[mini(library_rows.size() - 1, index + 1)])
	library_rows[0].grab_focus()

func _register_library_row(row: Button) -> void:
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	library_rows.append(row)
	row.focus_entered.connect(_remember_library_row.bind(row))

func _remember_library_row(row: Button) -> void:
	# Left returns to the last selected row, including one currently scrolled.
	library_cancel.focus_neighbor_left = library_cancel.get_path_to(row)
	library_submit.focus_neighbor_left = library_submit.get_path_to(row)

func _library_mode_caption(item: Dictionary) -> String:
	var mode := str(library_modes.get(str(item["key"]), "off"))
	return str(item["title"]) + "  •  " + {"off": "Off", "music": "Music", "audiobook": "Audiobooks"}.get(mode, "Off")

func _cycle_audio_library(item: Dictionary, button: Button) -> void:
	var key := str(item["key"])
	var index := LibrarySelection.MODES.find(library_modes.get(key, "off"))
	library_modes[key] = LibrarySelection.MODES[(index + 1) % LibrarySelection.MODES.size()]
	button.text = _library_mode_caption(item)
	_refresh_library_submit()

func _toggle_video_library(enabled: bool, key: String, kind: String) -> void:
	library_modes[key] = kind if enabled else "off"
	_refresh_library_submit()

func _refresh_library_submit() -> void:
	if is_instance_valid(library_submit):
		library_submit.disabled = LibrarySelection.selected(beta_libraries, library_modes).is_empty()
		# Right reaches Save directly whenever available, otherwise reaches Back.
		var target := library_cancel if library_submit.disabled else library_submit
		for row in library_rows:
			row.focus_neighbor_right = row.get_path_to(target)
		library_cancel.focus_neighbor_top = library_cancel.get_path_to(library_cancel)
		library_cancel.focus_neighbor_bottom = library_cancel.get_path_to(target)
		library_submit.focus_neighbor_top = library_submit.get_path_to(library_cancel)
		library_submit.focus_neighbor_bottom = library_submit.get_path_to(library_submit)

func _cancel_library_picker() -> void:
	match library_picker_origin:
		"store":
			_return_store()
		"manage":
			_show_beta_manage()
		_:
			plex_screen = "connect"
			_plex_servers(plex.servers)

func _save_beta_libraries() -> void:
	var selected := LibrarySelection.selected(beta_libraries, library_modes)
	if selected.is_empty():
		plex_text.text = "Select at least one library."
		return
	var config := ConfigFile.new()
	config.load(BETA_LIBRARY_PATH)
	config.set_value("media_libraries", _playback_scope(), library_modes)
	# Preserve compatibility with previous versions for movie/TV exclusions.
	var excluded := []
	for key in library_modes:
		if library_modes[key] == "off":
			excluded.append(key)
	config.set_value("libraries", _playback_scope(), excluded)
	if config.save(BETA_LIBRARY_PATH) != OK:
		plex_text.text = "Could not save library selection."
		return
	_begin_library_inventory(selected)

func _beta_reload() -> void:
	full_store_session = false
	_load_libraries()

func _confirm_beta_clear(kind: String) -> void:
	_clear_plex_list()
	plex_text.text = "Clear this server's " + ("artwork" if kind == "poster" else "metadata") + " cache? Your Plex login and playback bookmarks will not be removed."
	_browse_button("Cancel", _show_beta_manage).grab_focus()
	_browse_button("Confirm clear & reload", _beta_clear.bind(kind))

func _beta_clear(kind: String) -> void:
	plex.cache.clear_kind(kind)
	_beta_reload()

func _test_beta_features() -> void:
	var safe := DeviceSettings.validate({"download_workers": 70, "display_workers": 32, "quality": "720p", "invert_y": true, "cache_budget_mb": -1})
	assert(safe["download_workers"] == 70 and safe["display_workers"] == 32 and safe["quality"] == "720p" and safe["invert_y"] and safe["cache_budget_mb"] == 0, "Beta settings validation failed")
	var episodes := [
		{"ratingKey": "4", "type": "episode", "grandparentRatingKey": "99", "parentIndex": 2, "index": 1},
		{"ratingKey": "2", "type": "episode", "grandparentRatingKey": "99", "parentIndex": 1, "index": 2},
		{"ratingKey": "1", "type": "episode", "grandparentRatingKey": "99", "parentIndex": 1, "index": 1},
		{"ratingKey": "6", "type": "episode", "grandparentRatingKey": "100", "parentIndex": 1, "index": 1}]
	_index_beta_catalog([], episodes)
	assert(beta_neighbors["1"]["next"] == "2" and beta_neighbors["2"]["next"] == "4" and beta_neighbors["4"]["next"] == "" and beta_neighbors["6"]["previous"] == "", "Episode ordering crossed a show boundary")
	assert(_watch_status({"viewOffset": 12345, "duration": 60000}) == "In progress" and _watch_status({"viewCount": 1}) == "Watched", "Watch status failed")
	beta_items.clear()
	beta_neighbors.clear()
	var cache = preload("res://scripts/plex_cache.gd").new()
	cache.directory = "user://plex_beta_smoke"
	cache.poster_directory = "user://plex_beta_smoke_posters"
	cache.configure("beta-a")
	cache.clear_scope()
	cache.put_entry("cover", "poster", PackedByteArray([1,2,3]))
	cache.put_entry("page", "metadata", PackedByteArray([1,2,3]))
	assert(cache.trim_artwork(1) == 1 and cache.get_entry("page", "metadata", -1).size() == 3, "Artwork limit touched metadata")
	cache.put_entry("cover", "poster", PackedByteArray([1,2,3]))
	cache.clear_kind("metadata")
	assert(cache.get_entry("cover", "poster", -1).size() == 3 and cache.get_entry("page", "metadata", -1).is_empty(), "Selective clear touched artwork")
	cache.clear_scope()
	print("RETRO_RENTAL_BETA_FEATURES_OK")

func _sync_rental_scope() -> void:
	var scope := _playback_scope()
	if scope != rental_scope:
		rental_scope = scope
		rental_keys = RentalQueue.load_queue(scope, rental_path)
	full_store.set_rental_count(rental_keys.size())

func _save_rentals(values: Array) -> bool:
	if rental_scope != _playback_scope() or RentalQueue.save_queue(rental_scope, values, rental_path) != OK:
		return false
	rental_keys = RentalQueue.normalize(values)
	full_store.set_rental_count(rental_keys.size())
	return true

func _toggle_rental(key: String, button: Button, notice: Label) -> void:
	_sync_rental_scope()
	var values := rental_keys.duplicate()
	if values.has(key):
		values.erase(key)
	elif not beta_items.has(key) or values.size() >= RentalQueue.LIMIT:
		notice.text = "Rental queue is full or the title is unavailable."
		return
	else:
		values.append(key)
	if _save_rentals(values):
		button.text = "Remove from rental queue" if rental_keys.has(key) else "Add to rental queue"
		notice.text = "Saved to your rental queue." if rental_keys.has(key) else "Removed from your rental queue."
	else:
		notice.text = "Could not save the rental queue. Try again."

func _reset_phase3_navigation() -> void:
	phase3_entry = ""
	phase3_station = ""
	phase3_section = ""
	phase3_continue_request += 1
	phase3_keyboard = false

func _phase3_begin(entry: String, section: String) -> void:
	phase3_entry = entry
	phase3_station = section if entry == "store" else ""
	phase3_section = section
	beta_continue_origin = false
	tv_list_key = ""
	tv_list_stack.clear()
	tv_list_items.clear()
	phase3_query = ""
	phase3_filter = "all"
	phase3_offset = 0
	phase3_keyboard = false
	_sync_rental_scope()
	main_canvas.hide()
	plex_panel.show()
	_phase3_render()

func _open_phase3_menu() -> void:
	if full_store_session:
		_phase3_begin("menu", "hub")

func _open_store_station(station: String) -> void:
	if not full_store.active or not full_store.interaction_enabled or not full_store_session:
		return
	if station == "settings":
		_open_settings()
		return
	if station not in ["search", "checkout", "continue"]:
		return
	_cancel_full_workers()
	full_store.pause_room()
	full_request_id = -1
	_phase3_begin("store", station)

func _phase3_back() -> void:
	if phase3_entry == "menu" and phase3_section != "hub":
		phase3_section = "hub"
		_phase3_render()
		return
	if phase3_entry == "store":
		if phase3_station == "checkout" and phase3_section == "search":
			_phase3_choose("checkout")
			return
		_reset_phase3_navigation()
		beta_continue_origin = false
		_return_store()
		return
	_beta_return_menu()

func _phase3_choose(section: String) -> void:
	phase3_section = section
	phase3_offset = 0
	_phase3_render()

func _phase3_render() -> void:
	beta_continue_origin = false
	if phase3_section == "continue":
		_show_continue_watching()
		return
	_clear_plex_list()
	if phase3_section == "search":
		_render_directory()
	elif phase3_section == "checkout":
		_render_checkout()
	else:
		plex_screen = "phase3_hub"
		plex_text.text = "Retro Rental • Library & rentals"
		_browse_button("Back to menu", _phase3_back).grab_focus()
		_browse_button("Search or browse library", _phase3_choose.bind("search"))
		_browse_button("Rental queue (%d)" % rental_keys.size(), _phase3_choose.bind("checkout"))
		_browse_button("Continue Watching", _phase3_choose.bind("continue"))

func _phase3_detail(item: Dictionary) -> void:
	_show_details(item, true)

func _render_directory() -> void:
	plex_screen = "phase3_search"
	plex_text.text = "Find a title • Store directory"
	plex_close.text = "Back to checkout" if phase3_station == "checkout" else "Back"
	var bar := HBoxContainer.new()
	plex_list.add_child(bar)
	phase3_search_input = LineEdit.new()
	phase3_search_input.placeholder_text = "Title, author, artist, genre or year"
	phase3_search_input.text = phase3_query
	phase3_search_input.max_length = 80
	phase3_search_input.custom_minimum_size.y = 54
	phase3_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phase3_search_input.add_theme_font_size_override("font_size", 22)
	phase3_search_input.text_changed.connect(func(value): phase3_query = value)
	phase3_search_input.text_submitted.connect(func(_value): _directory_submit())
	bar.add_child(phase3_search_input)
	_browse_button("Search", _directory_submit, bar).grab_focus()
	_browse_button("Keyboard", _directory_toggle_keyboard, bar)
	if phase3_keyboard:
		var keyboard := GridContainer.new()
		keyboard.columns = 10
		plex_list.add_child(keyboard)
		for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
			var key_button := _browse_button(letter, _directory_type.bind(letter), keyboard)
			key_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_browse_button("Space", _directory_type.bind(" "), keyboard)
		_browse_button("Delete", _directory_type.bind("DELETE"), keyboard)
		_browse_button("Done", _directory_submit, keyboard)
	var filters := HBoxContainer.new()
	plex_list.add_child(filters)
	var available_filters := ["all", "movie", "show", "episode", "recommended"]
	for category in ["music", "audiobook"]:
		if store_catalog_items.any(func(item): return str(item.get("_library_type", "")) == category):
			available_filters.append(category)
	for key in available_filters:
		var caption: String = {"all": "All", "movie": "Movies", "show": "TV shows", "episode": "Episodes", "recommended": "Picks", "music": "Music", "audiobook": "Books"}[key]
		var button := _browse_button(caption, _directory_filter.bind(key), filters)
		RetroTheme.button(button, phase3_filter == key)
	# Walking directions are only launched from a live search at a front desk.
	var can_guide := _front_search_can_guide()
	if can_guide:
		for department in full_store.find_departments(phase3_query):
			_browse_button("Guide to " + str(department) + " section", _guide_to_department.bind(str(department)))
	var results := StoreDirectory.find_titles(beta_items, phase3_query, phase3_filter)
	phase3_offset = clampi(phase3_offset, 0, maxi(0, ((results.size() - 1) / DIRECTORY_PAGE_SIZE) * DIRECTORY_PAGE_SIZE))
	var last := mini(phase3_offset + DIRECTORY_PAGE_SIZE, results.size())
	plex_text.text += "  •  %d result%s" % [results.size(), "" if results.size() == 1 else "s"]
	if results.is_empty():
		plex_text.text += " — no matching titles"
	_directory_pagination(results.size())
	for i in range(phase3_offset, last):
		var item: Dictionary = results[i]
		var row := HBoxContainer.new()
		plex_list.add_child(row)
		var caption := _playback_caption(item, false)
		var year := _format_year(item.get("year", null))
		if year != "Unknown":
			caption += "  •  " + year
		var title := _tv_thumbnail_row(caption, item, _phase3_detail.bind(item), row)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		if can_guide and not full_store.find_shelf(_guide_key(item)).is_empty():
			_browse_button("Guide", _guide_to_item.bind(item), row)
	_next_tv_thumb.call_deferred()

func _directory_filter(key: String) -> void:
	phase3_filter = key
	phase3_offset = 0
	phase3_keyboard = false
	_phase3_render()

func _directory_submit() -> void:
	phase3_offset = 0
	phase3_keyboard = false
	_phase3_render()

func _directory_toggle_keyboard() -> void:
	phase3_keyboard = not phase3_keyboard
	_phase3_render()

func _directory_type(letter: String) -> void:
	if letter == "DELETE":
		phase3_query = phase3_query.substr(0, maxi(0, phase3_query.length() - 1))
	elif phase3_query.length() < 80:
		phase3_query += letter
	if is_instance_valid(phase3_search_input):
		phase3_search_input.text = phase3_query

func _directory_page(offset: int) -> void:
	phase3_offset = offset
	_phase3_render()

func _directory_pagination(total: int) -> void:
	if total <= DIRECTORY_PAGE_SIZE:
		return
	var row := HBoxContainer.new()
	plex_list.add_child(row)
	var previous := _browse_button("Previous", _directory_page.bind(maxi(0, phase3_offset - DIRECTORY_PAGE_SIZE)), row)
	previous.disabled = phase3_offset <= 0
	var page := Label.new()
	page.text = "%d–%d of %d" % [phase3_offset + 1, mini(total, phase3_offset + DIRECTORY_PAGE_SIZE), total]
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(page)
	var next := _browse_button("Next", _directory_page.bind(phase3_offset + DIRECTORY_PAGE_SIZE), row)
	next.disabled = phase3_offset + DIRECTORY_PAGE_SIZE >= total

func _render_checkout() -> void:
	plex_screen = "phase3_checkout"
	plex_text.text = "Checkout • %d title%s in your rental queue" % [rental_keys.size(), "" if rental_keys.size() == 1 else "s"]
	_browse_button("Back", _phase3_back).grab_focus()
	for key in rental_keys:
		if not plex.offline and beta_items.has(key) and (not demo_mode or bool(beta_items[key].get("_demo_playable", false))):
			_browse_button("Play next rental", _play_next_rental.bind(key))
			break
	_browse_button("Find a title", _phase3_choose.bind("search"))
	if rental_keys.is_empty():
		plex_text.text += " — add movies or episodes from their details"
		return
	phase3_offset = clampi(phase3_offset, 0, maxi(0, ((rental_keys.size() - 1) / DIRECTORY_PAGE_SIZE) * DIRECTORY_PAGE_SIZE))
	_directory_pagination(rental_keys.size())
	for i in range(phase3_offset, mini(phase3_offset + DIRECTORY_PAGE_SIZE, rental_keys.size())):
		var key := rental_keys[i]
		var row := HBoxContainer.new()
		plex_list.add_child(row)
		if beta_items.has(key):
			var item: Dictionary = beta_items[key]
			var title := _tv_thumbnail_row("%d. %s" % [i + 1, _playback_caption(item, false)], item, _phase3_detail.bind(item), row)
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title.clip_text = true
		else:
			var missing := Label.new()
			missing.text = "Title unavailable in selected libraries"
			missing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(missing)
		if i > 0:
			_browse_button("Move first", _checkout_edit.bind(key, true), row)
		_browse_button("Remove", _checkout_edit.bind(key, false), row)
	_next_tv_thumb.call_deferred()

func _checkout_edit(key: String, move_first: bool) -> void:
	var values := rental_keys.duplicate()
	values.erase(key)
	if move_first:
		values.push_front(key)
	if _save_rentals(values):
		_phase3_render()
	else:
		plex_text.text = "Unable to save rental queue. Try again."

func _play_next_rental(key: String) -> void:
	if not beta_items.has(key):
		return
	_phase3_detail(beta_items[key])
	_play_selected_media.call_deferred(key, "auto")

func _guide_key(item: Dictionary) -> String:
	return _catalog_rating_key(item.get("grandparentRatingKey", "")) if str(item.get("type", "")) == "episode" else _catalog_rating_key(item.get("ratingKey", ""))

func _front_search_can_guide() -> bool:
	return full_store_session and plex_panel.visible and phase3_entry == "store" and phase3_station in ["search", "checkout"] and plex_screen == "phase3_search" and not phase3_query.strip_edges().is_empty()

func _guide_to_item(item: Dictionary) -> void:
	if not _front_search_can_guide():
		return
	var target: Dictionary = full_store.find_shelf(_guide_key(item))
	if not target.is_empty() and full_store.guide_to(target):
		_resume_guided_store()
	else:
		plex_text.text = "A walkable route to this title could not be found."

func _guide_to_department(department: String) -> void:
	if not _front_search_can_guide():
		return
	var target: Dictionary = full_store.find_department(department)
	if not target.is_empty() and full_store.guide_to(target):
		_resume_guided_store()
	else:
		plex_text.text = "A walkable route to this department could not be found."

func _resume_guided_store() -> void:
	_reset_phase3_navigation()
	beta_continue_origin = false
	tv_list_key = ""
	tv_list_stack.clear()
	tv_list_items.clear()
	_clear_plex_list()
	plex_panel.hide()
	main_canvas.hide()
	_set_original_scene_visible(false)
	get_viewport().gui_release_focus()
	full_store.resume_room()
	_schedule_full_pump()

func _test_button_with_text(caption: String) -> Button:
	for button in plex_list.find_children("*", "Button", true, false):
		if button.text == caption:
			return button
	return null

func _test_phase3_features(fixtures: Array) -> void:
	var original_position: Vector3 = full_store.camera.position
	var original_rotation: Vector3 = full_store.camera.rotation
	var original_scope: String = plex.cache.scope
	var old_path := rental_path
	rental_path = "user://retro_rental_queue_smoke.cfg"
	DirAccess.remove_absolute(rental_path)
	plex.cache.scope = "a".repeat(64)
	_index_beta_catalog(fixtures, [])
	_sync_rental_scope()
	assert(RentalQueue.normalize(["42", "42", "-1", "not-a-title", "43"]) == ["42", "43"], "Rental queue validation failed")
	assert(_save_rentals(["42", "43"]) and RentalQueue.load_queue(plex.cache.scope, rental_path) == ["42", "43"], "Rental queue did not persist in order")
	assert(RentalQueue.load_queue("b".repeat(64), rental_path).is_empty(), "Rental queue leaked across account/server scopes")
	assert(StoreDirectory.find_titles(beta_items, "test movie 42")[0]["ratingKey"] == "42" and not StoreDirectory.find_titles(beta_items, "action").is_empty(), "Local title or genre search failed")
	assert(full_store.find_departments("action").has("ACTION"), "Genre search did not find the store department")
	# Both station-facing controls must use the same actual screen ray.
	full_store_session = true
	for station in full_store.interactive_stations:
		assert(station["station"] in ["search", "checkout", "continue", "settings"], "Unexpected station")
		var position_value: Vector3 = station["position"]
		var yaw: float = station.get("yaw", 0.0 if float(station.get("side", 1.0)) > 0.0 else PI)
		var approach := Vector3(position_value.x, 3.4, position_value.z) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 3.0)
		full_store.camera.position = approach
		full_store.camera.rotation = Vector3(0, yaw, 0)
		full_store.camera.force_update_transform()
		assert(full_store._station_hit(full_store.camera.global_position, -full_store.camera.global_transform.basis.z).get("station", "") == station["station"], "Remote could not aim at station")
		var picked: Dictionary = full_store._touch_target(full_store.camera.unproject_position(position_value))
		assert(picked.get("station", "") == station["station"], "Touch could not pick station")
	# Start at the entrance; all test routes must remain walkable along each
	# segment and reach real title locations on different sides of the store.
	full_store.camera.position = Vector3(0, 3.4, 15)
	full_store.camera.rotation = Vector3.ZERO
	for key in ["42", "82", "175", "399"]:
		var target: Dictionary = full_store.find_shelf(key)
		assert(not target.is_empty(), "Missing destination from catalog")
		assert(full_store.guide_to(target), "Could not route from entrance to movie " + key)
		assert(full_store.route_points.size() > 1 and is_instance_valid(full_store.route_marker), "Route missing path or highlighted destination")
		assert(full_store.route_mesh.mesh.get_surface_count() == 2 and full_store.route_mesh.mesh.get_aabb().position.y > 0.8, "The guide must use raised chevrons")
		assert(is_instance_valid(full_store.route_goal_marker) and full_store.route_goal_marker.position.y > 1.5, "Floating destination marker missing")
		for i in range(full_store.route_points.size() - 1):
			assert(full_store._walkable_segment(full_store.route_points[i], full_store.route_points[i+1]), "Route intersects store fixture")
		var endpoint: Vector3 = full_store.route_points[-1]
		var goal: Vector3 = target["position"]
		assert(Vector2(endpoint.x - goal.x, endpoint.z - goal.z).length() < 1.1, "Route did not reach shelf")
		full_store.clear_route()
	assert(full_store.guide_to(full_store.find_department("ACTION")) and not full_store.route_target.has("slot"), "Department guidance failed")
	full_store.go_back()
	assert(full_store.active and full_store.route_target.is_empty(), "Back did not clear guidance")
	# Open the actual search station, filter, and start a guide from a result.
	_open_store_station("search")
	assert(plex_screen == "phase3_search" and not full_store.active, "Search station did not open")
	assert(_test_button_with_text("Guide") == null, "An empty search should not offer walking directions")
	phase3_query = "action"
	_directory_submit()
	assert(is_instance_valid(_test_button_with_text("Guide to ACTION section")), "Front search lost department directions")
	phase3_query = "test movie 399"
	_directory_submit()
	assert(plex_text.text.contains("1 result"), "Search screen did not show matching result")
	_directory_toggle_keyboard()
	assert(phase3_keyboard, "TV keyboard did not open")
	_directory_type("DELETE")
	assert(phase3_query.ends_with("39"), "TV keyboard delete did not edit search query")
	_directory_type("9")
	_directory_submit()
	_phase3_detail(beta_items["399"])
	assert(_test_button_with_text("Guide to shelf") == null and _test_button_with_text("Compare Plex title") == null, "Unwanted actions remain on movie details")
	_guide_to_item(beta_items["399"])
	_guide_to_department("ACTION")
	assert(full_store.route_target.is_empty() and plex_screen == "store_detail", "Detail screen could launch guidance")
	_plex_back()
	var guide := _test_button_with_text("Guide")
	assert(is_instance_valid(guide), "Front search result lost shelf directions")
	guide.pressed.emit()
	assert(full_store.active and not plex_panel.visible and full_store.route_target.get("title", "") == "Test Movie 399", "Guide action did not resume store at correct destination")
	# Deliberately wander away from the trail and confirm a fresh walkable path.
	var farthest := Vector3.ZERO
	var greatest := 0.0
	for candidate in [Vector3(-40, 3.4, 15), Vector3(40, 3.4, 15)]:
		var nearest := INF
		for point in full_store.route_points:
			nearest = minf(nearest, Vector2(candidate.x - point.x, candidate.z - point.z).length())
		if nearest > greatest:
			farthest = candidate
			greatest = nearest
	assert(greatest > 2.2, "Reroute fixture was not off the trail")
	full_store.camera.position = farthest
	full_store.route_last_recalculate = -1000
	full_store._update_guide()
	assert(Vector2(full_store.route_points[0].x - farthest.x, full_store.route_points[0].z - farthest.z).length() < 0.1, "Route did not recalculate after leaving the trail")
	var marker: Vector3 = full_store.route_goal_marker.position
	var endpoint: Vector3 = full_store.route_points[-1]
	assert(Vector2(marker.x, marker.z).is_equal_approx(Vector2(endpoint.x, endpoint.z)), "Reroute did not move the floating destination")
	full_store.clear_route()
	_open_store_station("checkout")
	assert(plex_screen == "phase3_checkout" and plex_text.text.contains("2 titles"), "Checkout did not display saved queue")
	var find_at_checkout := _test_button_with_text("Find a title")
	assert(is_instance_valid(find_at_checkout), "Checkout with rentals did not offer search")
	find_at_checkout.pressed.emit()
	phase3_query = "test movie 42"
	_directory_submit()
	assert(is_instance_valid(_test_button_with_text("Guide")), "Checkout search lost shelf directions")
	assert(_test_button_with_text("Back to checkout") == null and plex_close.text == "Back to checkout", "Find a Title must use only the fixed Back button")
	_plex_back()
	assert(plex_screen == "phase3_checkout", "Back from checkout search did not return to checkout")
	_phase3_detail(beta_items["42"])
	assert(plex_screen == "store_detail", "Checkout title could not be inspected")
	_plex_back()
	assert(plex_screen == "phase3_checkout", "Back from rental detail did not return to checkout")
	_checkout_edit("43", true)
	assert(rental_keys == ["43", "42"], "Checkout reorder did not persist")
	_checkout_edit("42", false)
	assert(rental_keys == ["43"], "Checkout remove did not persist")
	_phase3_back()
	assert(full_store.active and not plex_panel.visible, "Checkout did not return to store")
	_open_store_station("continue")
	assert(plex_screen == "continue_watching", "Continue Watching terminal did not open")
	_plex_back()
	assert(full_store.active and not plex_panel.visible, "Continue Watching terminal did not return to store")
	_open_phase3_menu()
	_phase3_choose("search")
	phase3_query = "action"
	_directory_submit()
	assert(_test_button_with_text("Guide") == null and _test_button_with_text("Guide to ACTION section") == null, "2D directory should not offer walking directions")
	_guide_to_department("ACTION")
	assert(plex_screen == "phase3_search" and full_store.route_target.is_empty(), "2D search could start a physical route")
	_plex_back()
	_plex_back()
	full_store_session = false
	_reset_phase3_navigation()
	beta_items.clear()
	beta_neighbors.clear()
	rental_keys.clear()
	rental_scope = ""
	full_store.set_rental_count(0)
	plex.cache.scope = original_scope
	DirAccess.remove_absolute(rental_path)
	rental_path = old_path
	full_store.camera.position = original_position
	full_store.camera.rotation = original_rotation
	print("RETRO_RENTAL_PHASE3_GUIDANCE_OK")
