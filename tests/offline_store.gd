extends SceneTree

const Main = preload("res://scenes/main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var app = Main.instantiate()
	root.add_child(app)
	var plex = app.plex
	plex.cache.directory = "user://test_offline_metadata"
	plex.cache.poster_directory = "user://test_offline_posters"
	plex.offline_pointer_directory = "user://test_offline_pointers"
	app.rental_path = "user://test_offline_rentals.cfg"
	var auth := "fixture-session-not-a-live-credential"
	var primary := "fixture-primary"
	var source := primary.sha256_text()
	var second := "fixture-secondary".sha256_text()
	var key_prefix := source + "~"
	plex.cache.configure("fixture-aggregate")
	plex.cache.clear_scope()
	plex.token = auth
	plex.saved_primary = primary
	plex.active_sources = {source: {}, second: {}}
	var libs := [{"key": key_prefix + "7", "title": "Test movies", "type": "movie"}]
	var movie := {"title": "Saved movie", "ratingKey": key_prefix + "42", "type": "movie", "summary": "Saved synopsis.", "thumb": "/source/" + source + "/library/metadata/42/thumb/1", "Genre": [{"tag": "Drama"}]}
	var show := {"title": "Saved show", "ratingKey": key_prefix + "91", "type": "show", "Genre": [{"tag": "Drama"}]}
	var season := {"title": "Season 1", "ratingKey": key_prefix + "92", "parentRatingKey": show["ratingKey"], "type": "season", "index": 1}
	var episode := {"title": "Saved episode", "ratingKey": key_prefix + "93", "parentRatingKey": season["ratingKey"], "grandparentRatingKey": show["ratingKey"], "type": "episode", "index": 2}
	var scope: String = plex.cache.scope
	plex.save_inventory_snapshot(libs, [movie, show], [], [season, episode])
	plex.remember_offline_inventory(libs)
	var pointer: String = plex._offline_pointer_path(auth, primary)
	assert(FileAccess.file_exists(pointer), "Pointer must register an existing sync")
	assert(not FileAccess.get_file_as_string(pointer).contains(auth), "Pointer must not persist the session secret")
	var cover := Image.create(2, 2, false, Image.FORMAT_RGB8)
	cover.fill(Color.ORANGE)
	assert(plex.cache.put_entry(movie["thumb"], "poster", cover.save_png_to_buffer()))
	plex.cancel()
	plex.cache.scope = ""
	assert(not plex._open_offline_inventory("another-account", primary))
	assert(not plex._open_offline_inventory(auth, "another-server"))
	assert(not plex._open_offline_inventory(auth, primary, [primary]), "A single source must not inherit a multi-source snapshot")
	assert(not plex._connection_unavailable([false, null, 403, HTTPRequest.RESULT_SUCCESS]))
	assert(not plex._connection_unavailable([false, null, 401, HTTPRequest.RESULT_SUCCESS]))
	assert(not plex._connection_unavailable([false, null, 0, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR]))
	assert(plex._connection_unavailable([false, null, 0, HTTPRequest.RESULT_CANT_RESOLVE]))
	assert(plex._open_offline_inventory(auth, primary, [primary, "fixture-secondary"]))
	assert(plex.offline and app.offline_badge.visible and plex.cache.scope == scope)
	# Store preparation yields frames while the loading overlay is active.
	for i in range(240):
		if app.full_store.active:
			break
		await process_frame
	assert(app.full_store_session and app.full_store.active and app.full_sections.size() > 0)
	assert(app.beta_items.has(episode["ratingKey"]) and not plex.valid_media_key("42"))
	assert(app._save_rentals([movie["ratingKey"]]) and app.rental_keys == [movie["ratingKey"]])
	app._close_store_overview()
	app._full_inspect(movie)
	assert(app.plex_text.text.contains("Saved movie") and app.watch_button.disabled and app.resume_button.disabled)
	assert(app.playback_status.text.contains("Reconnect"))
	assert(not app.plex_panel.find_children("*", "Button", true, false).any(func(button): return button.text == "Watch Trailer"), "Trailer action must not appear offline")
	var image_ready := [false]
	plex.poster_ready.connect(func(id, image): if id == 999: image_ready[0] = image.get_width() == 2)
	plex.load_poster(movie["thumb"], 999)
	for i in range(60):
		if image_ready[0]:
			break
		await process_frame
	assert(image_ready[0] and not is_instance_valid(plex.poster_request), "Offline artwork must read the existing disk cache")
	plex.load_poster("/library/metadata/2/thumb/1", 1000)
	assert(not is_instance_valid(plex.poster_request), "A cache miss must not start a network request")
	app._load_tv_list(show["ratingKey"], show["title"])
	assert(app.tv_list_items == [season])
	app._load_tv_list(season["ratingKey"], season["title"])
	assert(app.tv_list_items == [episode])
	assert(plex.metadata_requests.is_empty())
	plex._discard_offline_pointer(auth, primary)
	assert(not plex._open_offline_inventory(auth, primary))
	plex.cache.clear_scope()
	if FileAccess.file_exists(app.rental_path):
		DirAccess.remove_absolute(app.rental_path)
	app.queue_free()
	await process_frame
	print("RETRO_RENTAL_OFFLINE_STORE_OK")
	quit(0)
