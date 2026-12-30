extends SceneTree

const PlexFixture = preload("res://tests/shared_plex_fixture.gd")
const Selection = preload("res://scripts/library_selection.gd")
const StoreCatalog = preload("res://scripts/store_catalog.gd")
const StoreDirectory = preload("res://scripts/store_directory.gd")
const MAIN = preload("res://scenes/main.tscn")
const PAGE := "X-Plex-Container-Start=0&X-Plex-Container-Size=40"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_movie_departments()
	var layout_sections := _test_audio_shelves()
	var plex = PlexFixture.new()
	root.add_child(plex)
	plex.account_id = "fixture-categories"
	plex.cache.directory = "user://test_categories_metadata"
	plex.cache.poster_directory = "user://test_categories_posters"
	var result := {"libraries": [], "items": [], "groups": [], "children": [], "errors": []}
	plex.libraries_ready.connect(func(items): result["libraries"] = items)
	plex.store_inventory_ready.connect(func(items, groups, children):
		result["items"] = items
		result["groups"] = groups
		result["children"] = children)
	plex.store_inventory_error.connect(func(msg): result["errors"].append(msg))
	for i in range(2):
		var base := "https://media%d.example" % i
		plex.servers.append({"id": "media_%d" % i, "name": "Server %d" % i, "token": "fixture_%d" % i, "connections": [{"uri": base, "rank": 1}]})
		plex.requests[base + "/library/sections"] = _reply("Directory", [{"title": "Movies", "key": 1, "type": "movie"}, {"title": "TV", "key": 2, "type": "show"}, {"title": "Audio", "key": 3, "type": "artist"}, {"title": "Photos", "key": 4, "type": "photo"}])
		plex.requests[base + "/library/sections/1/all?" + PAGE] = _reply("Metadata", [{"title": "Film", "ratingKey": 99, "type": "movie"}])
		plex.requests[base + "/library/sections/1/collections?" + PAGE] = _reply("Metadata", [])
		plex.requests[base + "/library/sections/2/all?" + PAGE] = _reply("Metadata", [])
		plex.requests[base + "/library/sections/3/all?type=9&" + PAGE] = _reply("Metadata", [{"title": "Album %d" % i, "ratingKey": 42, "type": "album", "parentTitle": "Author", "thumb": "/library/metadata/42/thumb/1"}])
		plex.requests[base + "/library/sections/3/all?type=10&" + PAGE] = _reply("Metadata", [
			{"title": "Part 2", "ratingKey": 52, "parentRatingKey": 42, "type": "track", "index": 2, "parentIndex": 1, "viewOffset": 2000, "lastViewedAt": 10, "duration": 60000},
			{"title": "Part 1", "ratingKey": 51, "parentRatingKey": 42, "type": "track", "index": 1, "parentIndex": 1, "viewCount": 1, "duration": 60000}])
	await plex.select_servers([0, 1])
	plex.cache.clear_scope()
	await plex.load_libraries()
	var libs: Array = result["libraries"]
	assert(libs.size() == 6 and len(libs.filter(func(item): return item["type"] == "artist")) == 2)
	var modes := Selection.modes_for(libs, {})
	assert(Selection.selected(libs, modes).size() == 4, "Audio must be off by default")
	var new_lib := {"key": "new", "type": "movie", "title": "New library"}
	assert(Selection.modes_for(libs + [new_lib], modes)["new"] == "off", "New libraries need explicit selection")
	plex.calls.clear()
	await plex.load_store_inventory(Selection.selected(libs, modes))
	assert(result["items"].size() == 2 and result["children"].is_empty())
	assert(not plex.calls.any(func(call): return "/sections/3/" in call[0]), "Deselected library was scanned")
	var audio := libs.filter(func(lib): return lib["type"] == "artist")
	var only_audio := {}
	only_audio[audio[0]["key"]] = "audiobook"
	only_audio[audio[1]["key"]] = "music"
	var chosen := Selection.selected(libs, only_audio)
	assert(chosen.size() == 2)
	await plex.load_store_inventory(chosen)
	assert(result["errors"].is_empty() and result["items"].size() == 2 and result["children"].size() == 4)
	var sections := StoreCatalog.new().build(result["items"], [])
	assert(sections.size() == 2 and sections[0]["kind"] == "music" and sections[1]["kind"] == "audiobook")
	assert(sections[0]["items"][0]["ratingKey"] != sections[1]["items"][0]["ratingKey"])
	assert(result["children"][0]["parentRatingKey"] == sections[1]["items"][0]["ratingKey"])
	plex.save_inventory_snapshot(chosen, result["items"], [], result["children"])
	assert(plex.load_inventory_snapshot(chosen).size() == 3)
	var other := chosen.duplicate(true)
	other[0]["mode"] = "music"
	assert(plex.load_inventory_snapshot(other).is_empty(), "Mode changes must invalidate old snapshot")
	var app = MAIN.instantiate()
	root.add_child(app)
	app.plex.active_sources = plex.active_sources.duplicate(true)
	app.plex.cache.configure("fixture-categories-ui")
	app.beta_libraries = libs
	app.library_modes = modes.duplicate()
	app._render_library_selection()
	assert(app.library_submit != null and not app.library_submit.disabled)
	var button: Button
	for child in app.plex_list.get_children():
		if child is Button and child.text.begins_with(audio[0]["title"]):
			button = child
			break
	assert(is_instance_valid(button))
	button.pressed.emit()
	assert(app.library_modes[audio[0]["key"]] == "music")
	button.pressed.emit()
	assert(app.library_modes[audio[0]["key"]] == "audiobook")
	await _test_library_picker_navigation(app, libs, modes)
	app._index_beta_catalog(result["items"], result["children"])
	var book: Dictionary = sections[1]["items"][0]
	var tracks: Array = app._album_tracks(book["ratingKey"])
	assert(tracks.size() == 2 and tracks[0]["index"] == 1)
	assert(app._album_resume_track(tracks, true)["index"] == 2)
	assert(app.beta_neighbors[tracks[0]["ratingKey"]]["next"] == tracks[1]["ratingKey"])
	assert(app.beta_neighbors[tracks[1]["ratingKey"]]["next"] == "")
	app.store_catalog_items = result["items"]
	app.full_store.show_catalog(sections)
	assert(app.full_store.covers.size() == 2 and app.full_store.covers[0].mesh == app.full_store.audio_cover_mesh)
	app.full_store.show_catalog(layout_sections)
	assert(app.full_store.bays.size() == 3, "One film bay, one music bay, one shared book bay")
	assert(app.full_store.bays[2]["items"].size() == 4 and app.full_store.bays[2]["short_rows"].size() == 3)
	assert(app.full_store.find_departments("Science Fiction").has("BOOKS ON TAPE • SCIENCE FICTION"))
	assert(not app.full_store.find_shelf("b2").is_empty())
	var playback: Array = app._playback_sources({"Metadata": [{"type": "track", "ratingKey": 52, "duration": 60000, "viewOffset": 2000, "Media": [{"Part": [{"key": "/library/parts/52/audio.mp3"}]}]}]}, false, "52", "track")
	assert(playback.size() == 1 and playback[0]["is_audio"] and playback[0]["rating_key"] == "52" and playback[0]["resume_ms"] == 2000)
	assert(app._select_artwork(result["items"], [], result["children"]).size() == 2)
	plex.cache.clear_scope()
	app.queue_free()
	plex.queue_free()
	await process_frame
	print("RETRO_RENTAL_MEDIA_CATEGORIES_OK")
	quit()

func _test_library_picker_navigation(app: Node, libs: Array, modes: Dictionary) -> void:
	# Enough entries to force scrolling, as on a large multi-server library.
	app.beta_libraries = libs.duplicate(true)
	app.library_modes = modes.duplicate()
	for index in range(20):
		app.beta_libraries.append({"key": "extra_%d" % index, "type": "artist", "title": "Audiobooks %d" % index})
	app._render_library_selection()
	await process_frame
	await process_frame
	var scroll: ScrollContainer = app.plex_list.get_parent()
	assert(app.plex_actions.get_parent() == scroll.get_parent() and app.plex_actions.visible and not app.plex_close.visible)
	assert(app.library_cancel.get_parent() == app.plex_actions and app.library_submit.get_parent() == app.plex_actions)
	assert(app.library_submit.get_global_rect().position.x >= scroll.get_global_rect().end.x, "Library actions must be to the right of the scrolling list")
	var save_rect: Rect2 = app.library_submit.get_global_rect()
	assert(root.get_visible_rect().encloses(save_rect), "Save must be fully visible")
	var last: Button = app.library_rows[-1]
	last.grab_focus()
	await process_frame
	await process_frame
	assert(scroll.scroll_vertical > 0, "The focused library must scroll into view")
	assert(app.library_submit.get_global_rect() == save_rect, "Scrolling must not move Save")
	assert(last.get_node(last.focus_neighbor_right) == app.library_submit)
	assert(app.library_submit.get_node(app.library_submit.focus_neighbor_left) == last)
	_press_remote("ui_right")
	assert(root.gui_get_focus_owner() == app.library_submit, "Right from the last library must reach Save")
	_press_remote("ui_up")
	assert(root.gui_get_focus_owner() == app.library_cancel, "Up from Save must reach Back")
	_press_remote("ui_left")
	assert(root.gui_get_focus_owner() == last, "Left must return to the last focused library")
	app.library_modes.clear()
	app._refresh_library_submit()
	assert(app.library_submit.disabled and last.get_node(last.focus_neighbor_right) == app.library_cancel)
	_press_remote("ui_right")
	assert(root.gui_get_focus_owner() == app.library_cancel, "Right must reach Back when Save is disabled")
	app.beta_libraries = []
	app._render_library_selection()
	assert(app.library_rows.size() == 1 and app.library_rows[0].text == "Scan again" and app.library_submit.disabled)
	assert(app.library_rows[0].get_node(app.library_rows[0].focus_neighbor_right) == app.library_cancel)
	app.beta_libraries = libs
	app.library_modes = modes
	app.library_picker_origin = "manage"
	app.library_cancel.pressed.emit()
	assert(app.plex_screen == "beta_manage" and not app.plex_actions.visible and app.plex_close.visible)
	assert(app.plex_actions.get_child_count() == 0, "Other screens must restore the original full-width list")

func _press_remote(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func _reply(kind: String, entries: Array) -> Array:
	return [true, {"MediaContainer": {kind: entries, "totalSize": entries.size()}}, 200]

func _test_audio_shelves() -> Array:
	var catalog := StoreCatalog.new()
	var items := [
		{"type":"album", "_library_type":"audiobook", "title":"The Two Towers", "parentTitle":"Tolkien", "ratingKey":"b1","Genre":[{"tag":"Audiobook"},{"tag":"Fantasy"}]},
		{"type":"album", "_library_type":"audiobook", "title":"We Are Legion", "parentTitle":"Taylor", "ratingKey":"b2","Genre":[{"tag":"Audiobook; Sci-Fi"}]},
		{"type":"album", "_library_type":"audiobook", "title":"The Fellowship of the Ring", "parentTitle":"Tolkien","ratingKey":"b3","Genre":[{"tag":"Speech"},{"tag":"Fantasy"}]},
		{"type":"album", "_library_type":"audiobook", "title":"Other", "parentTitle":"A","ratingKey":"b4","Genre":[{"tag":"Audiobook"}]},
		{"type":"album", "_library_type":"music", "title":"Record", "ratingKey":"m1","Genre":[{"tag":"Rock"}]},
		{"type":"movie","title":"Film","ratingKey":"f1","Genre":[{"tag":"Action"}]},
		{"type":"track","_library_type":"audiobook","title":"Chapter","ratingKey":"t1"}]
	var sections := catalog.build(items, [])
	assert(sections.size() == 5)
	assert(sections[0]["title"] == "ACTION")
	assert(sections[1]["title"] == "MUSIC • ROCK")
	assert(sections[2]["title"] == "BOOKS ON TAPE")
	assert(sections[3]["title"] == "BOOKS ON TAPE • FANTASY")
	assert(sections[3]["items"][0]["ratingKey"] == "b3")
	assert(sections[4]["title"] == "BOOKS ON TAPE • SCIENCE FICTION")
	var plan := StoreCatalog.audio_bay_plan(sections, 40, 8, 4)
	assert(plan.size() == 2)
	assert(plan[0]["items"].size() == 1 and plan[1]["items"].size() == 4)
	assert(plan[1]["short_rows"].size() == 3)
	var dense_sections: Array = []
	for i in range(45):
		dense_sections.append({"kind":"audiobook","title":"BOOKS ON TAPE • %d" % i,"items":[{"ratingKey":str(i)}]})
	var dense := StoreCatalog.audio_bay_plan(dense_sections,40,8,4)
	assert(dense.size() == 2 and dense[0]["items"].size() == 40 and dense[1]["items"].size() == 5)
	assert(not dense[0].has("short_rows") and dense[0]["audio_ranges"].size() == 40)
	assert(dense[0]["first"] and not dense[1]["first"])
	var small := StoreCatalog.audio_bay_plan(dense_sections.slice(0,5),40,8,4)
	assert(small.size() == 1 and small[0]["items"].size() == 5)
	return sections

func _test_movie_departments() -> void:
	var cases := [
		[["Action"], "ACTION"],
		[["Comedy"], "COMEDY"],
		[["Romance"], "ROMANCE"],
		[["Thriller"], "THRILLER"],
		[["Drama"], "DRAMA"],
		[["Science Fiction"], "SCIENCE FICTION"],
		[["Adventure"], "ADVENTURE"],
		[["Family"], "FAMILY"],
		[["Horror"], "HORROR"],
		[["Animation", "Action"], "ACTION"],
		[["Kids", "Family"], "FAMILY"],
		[["Fantasy", "Adventure"], "ADVENTURE"],
		[["Animation"], "FAMILY"],
		[["Kids"], "FAMILY"],
		[["Fantasy"], "ADVENTURE"],
		[["Mystery"], "THRILLER"],
		[["Crime", "Horror"], "HORROR"],
		[["Western"], "ADVENTURE"],
		[["Documentary"], "DRAMA"],
		[["Sci-Fi"], "SCIENCE FICTION"],
		[["Fantasy; sci fi"], "SCIENCE FICTION"],
		[["Action", "Comedy"], "ACTION"],
		[["Unknown tag"], "DRAMA"],
		[[], "DRAMA"]
	]
	var catalog := {}
	var expected := {}
	for i in range(cases.size()):
		var key := str(i)
		var tags: Array = cases[i][0].map(func(tag): return {"tag": tag})
		var item := {"type": "movie", "title": "Movie " + key, "ratingKey": key, "Genre": tags}
		catalog[key] = item
		expected[key] = cases[i][1]
		assert(StoreCatalog.movie_department(item) == expected[key], "Incorrect movie department for " + str(tags))
	var items := catalog.values()
	items.append({"type": "show", "ratingKey": "tv", "Genre": [{"tag": "Animation"}]})
	var sections := StoreCatalog.new().build(items, [])
	var seen := {}
	var movie_sections := 0
	for section in sections:
		if section["title"] == "TV SHOWS":
			assert(section["items"][0]["ratingKey"] == "tv")
			continue
		movie_sections += 1
		assert(section["title"] in StoreCatalog.MOVIE_DEPARTMENTS)
		for item in section["items"]:
			var key: String = item["ratingKey"]
			assert(not seen.has(key) and section["title"] == expected[key])
			seen[key] = true
	assert(movie_sections == 9 and seen.size() == catalog.size())
	assert(StoreDirectory.find_titles(catalog, "Fantasy").has(catalog["14"]))
	assert(StoreDirectory.find_titles(catalog, "Adventure").has(catalog["14"]))
	assert(StoreDirectory.find_titles(catalog, "Family").has(catalog["12"]))
	var collections := StoreCatalog.new().build(items, [{"title": "Custom collection", "items": [catalog["0"]]}])
	assert(collections[0]["title"] == "CUSTOM COLLECTION" and collections[0]["items"].size() == 1)
	assert(collections.filter(func(section): return section["items"].has(catalog["0"])).size() == 1)
	print("RETRO_RENTAL_MOVIE_DEPARTMENTS_OK")
