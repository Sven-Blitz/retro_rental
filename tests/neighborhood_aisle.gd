extends SceneTree

const FullStore = preload("res://scripts/full_store.gd")

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var store = FullStore.new()
	root.add_child(store)
	var fixtures: Array = []
	for i in range(103):
		fixtures.append({"title": "Movie %d" % i, "ratingKey": str(i), "type": "movie"})
	store.show_catalog([
		{"title": "Drama", "kind": "genre", "items": fixtures.slice(0, 100)},
		{"title": "Staff Favorites", "kind": "collection", "items": fixtures.slice(100)},
	])
	assert(store.bays[0]["origin"] == store.NEIGHBORHOOD_RACK)
	assert(store.bays[1]["wall"] and store._neighborhood_wall(store.bays[1]["origin"]))
	assert(store.geometry.find_children("NeighborhoodEndcap*", "MeshInstance3D", true, false).size() == 2)
	assert(store.geometry.find_children("NeighborhoodWarmWallWash*", "MeshInstance3D", true, false).size() == 1)
	assert(store.compact_centers.size() == 1, "The small collection should stay in a wire rack")
	assert(store.pool_keys.size() == fixtures.size(), "The preview must preserve every cover")
	var aisle := Vector3(-39.3, 0.0, store.RACK_START_Z)
	assert(not store._blocked(aisle))
	assert(store._blocked(store.NEIGHBORHOOD_RACK))
	assert(store._walkable_segment(aisle - Vector3(0, 0, 4), aisle + Vector3(0, 0, 4)))
	for bay in [0, 1]:
		var spot: Vector3 = store._bay_spot(bay)
		assert(not store._blocked(spot))
		assert(not store._calculate_route(spot).is_empty(), "Shelf guidance must reach the remodeled aisle")
		store.camera.position = Vector3(spot.x, 3.4, spot.z)
		store.camera.rotation = Vector3(0.0, float(store.bays[bay]["yaw"]), 0.0)
		store._inspect()
		assert(store.browsing and store.selected_bay == bay, "Remote must select the styled shelf")
		store.go_back()
	store.show_catalog([{"title": "Tiny Collection", "kind": "collection", "items": fixtures.slice(100)}])
	assert(store.geometry.find_children("NeighborhoodEndcap*", "MeshInstance3D", true, false).is_empty())
	assert(store.compact_centers.size() == 1)
	store.queue_free()
	await process_frame
	print("RETRO_RENTAL_NEIGHBORHOOD_AISLE_OK")
	quit()
