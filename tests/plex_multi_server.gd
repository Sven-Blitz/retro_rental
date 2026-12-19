extends SceneTree

const PlexFixture = preload("res://tests/shared_plex_fixture.gd")
const RentalQueue = preload("res://scripts/rental_queue.gd")
const QUERY := "?X-Plex-Container-Start=0&X-Plex-Container-Size=40"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var plex = PlexFixture.new()
	root.add_child(plex)
	plex.account_id = "fixture-multi-plex"
	plex.cache.directory = "user://test_multi_plex_metadata"
	plex.cache.poster_directory = "user://test_multi_plex_posters"
	var captures := {"libraries": [], "items": [], "collections": [], "episodes": [], "error": ""}
	plex.libraries_ready.connect(func(items): captures["libraries"] = items)
	plex.store_inventory_ready.connect(func(items, collections, episodes):
		captures["items"] = items
		captures["collections"] = collections
		captures["episodes"] = episodes)
	plex.server_connection_failed.connect(func(error): captures["error"] = error)
	for i in range(2):
		var base := "https://server%d.example" % i
		var color: String = ["Blue", "Gold"][i]
		plex.servers.append({"id": "machine_%d" % i, "name": color, "token": "token_%d" % i, "connections": [{"uri": base, "rank": 1}]})
		plex.requests[base + "/library/sections"] = _container("Directory", [{"title": "Movies", "key": 7, "type": "movie"}])
		plex.requests[base + "/library/sections/7/all" + QUERY] = _container("Metadata", [{"title": "Example", "ratingKey": 42, "type": "movie", "thumb": "/library/metadata/42/thumb/10"}])
		plex.requests[base + "/library/sections/7/collections" + QUERY] = _container("Metadata", [{"title": color + " set", "ratingKey": 77, "type": "collection"}])
		plex.requests[base + "/library/collections/77/items" + QUERY] = _container("Metadata", [{"title": "Example", "ratingKey": 42, "type": "movie"}])
	await plex.select_servers([0, 1])
	plex.cache.clear_scope()
	await plex.load_libraries()
	var libraries: Array = captures["libraries"]
	assert(libraries.size() == 2 and libraries[0]["key"] != libraries[1]["key"])
	assert(libraries[0]["title"] == "Movies (Blue)" and libraries[1]["title"] == "Movies (Gold)")
	assert(plex.calls.size() == 2, "Reuse each authenticated libraries probe")
	await plex.load_store_inventory(libraries)
	var items: Array = captures["items"]
	var groups: Array = captures["collections"]
	assert(items.size() == 2 and groups.size() == 2)
	assert(items[0]["ratingKey"] != items[1]["ratingKey"] and items[0]["thumb"] != items[1]["thumb"])
	assert(items[1]["_source_name"] == "Gold")
	for i in range(2):
		var key: String = items[i]["ratingKey"]
		var route: Dictionary = plex.source_for_key(key)
		assert(plex.valid_media_key(key) and plex.native_key(key) == "42")
		assert(key == groups[i]["items"][0]["ratingKey"])
		assert(route["uri"] == "https://server%d.example" % i and route["token"] == "token_%d" % i)
	assert(RentalQueue.normalize([items[0]["ratingKey"], items[1]["ratingKey"]]).size() == 2)
	assert(not plex.valid_media_key("42") and not plex.valid_media_key("f".repeat(64) + "~42"))
	var saved_route: Dictionary = plex.source_for_key(items[1]["ratingKey"])
	var aggregate_scope: String = plex.cache.scope
	plex.requests["https://server1.example/library/sections"] = [false, null, 403]
	await plex.select_servers([0, 1])
	assert(plex.cache.scope == aggregate_scope and plex.source_for_key(items[1]["ratingKey"]) == saved_route)
	assert("Gold" in captures["error"] and not "token_" in captures["error"])
	plex.calls.clear()
	await plex.load_store_inventory(libraries)
	assert(captures["items"] == items and plex.calls.is_empty())
	plex.cache.clear_scope()
	plex.queue_free()
	print("RETRO_RENTAL_MULTI_PLEX_OK")
	quit(0)

func _container(type: String, items: Array) -> Array:
	return [true, {"MediaContainer": {type: items, "totalSize": items.size()}}, 200]
