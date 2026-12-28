extends SceneTree
# Run without --smoke-test to exercise the same frame-yielding path as the app.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var app = preload("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	var titles: Array = []
	for i in range(360):
		titles.append({"title": "Fixture " + str(i), "ratingKey": str(i), "type": "movie"})
	app.full_sections = [{"title": "DRAMA", "kind": "genre", "items": titles}]
	app.plex_panel.show()
	app.load_phase = "building"
	app.warm_catalog_start = true
	app._prepare_store_display()
	var observed := {}
	var previous := 0.0
	for frame in range(240):
		await process_frame
		if app.load_phase != "display":
			break
		var value: float = app.download_progress.value
		assert(not app.download_progress.indeterminate)
		assert(value >= previous, "Progress moved backward")
		previous = value
		observed[value] = true
	assert(observed.size() >= 5 and previous >= 85.0, "Store progress did not visibly advance during preparation")
	assert(app.full_store.active and app.plex_screen == "store_active" and app.full_store.cover_indices.size() >= 360)
	var originals := 0
	for bay in app.full_store.bays:
		originals += bay["items"].size() - bay.get("stock_copies", {}).size()
	assert(originals == 360)
	app.plex_panel.show()
	app.load_phase = "building"
	app._prepare_store_display()
	for frame in range(20):
		await process_frame
		if app.display_build_value > 0.0:
			break
	assert(app.display_build_value > 0.0)
	app._close_plex()
	for frame in range(10):
		await process_frame
	assert(not app.full_store.active and not app.full_store.visible and app.load_phase.is_empty(), "Canceled preparation opened the store")
	print("Store preparation progress and cancellation passed")
	quit()

