extends SceneTree

class InventoryFixture extends "res://tests/shared_plex_fixture.gd":
	var active := 0
	var peak := 0
	var throttles := 0
	var retry_at := -1
	var requests_before_retry := 0
	var access_denied := false

	func _request(url: String, method: HTTPClient.Method, auth: String = "", _timeout: float = 0.0) -> Array:
		calls.append([url, method, auth])
		if retry_at >= 0 and Time.get_ticks_msec() < retry_at:
			requests_before_retry += 1
		active += 1
		peak = maxi(peak, active)
		await get_tree().create_timer(0.20).timeout
		active -= 1
		if "metadata/1020/children" in url and throttles == 0:
			throttles += 1
			retry_at = Time.get_ticks_msec() + 1000
			return [false, null, 429, HTTPRequest.RESULT_SUCCESS, 1]
		if access_denied:
			return [false, null, 403, HTTPRequest.RESULT_SUCCESS]
		return requests.get(url, [false, null, 404, HTTPRequest.RESULT_SUCCESS])

const BASE := "https://fixture.example"
const QUERY := "?X-Plex-Container-Start=%d&X-Plex-Container-Size=40"
const SHOWS := 360

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var plex := InventoryFixture.new()
	root.add_child(plex)
	plex.server_url = BASE
	plex.cache.directory = "user://test_inventory_workers"
	plex.cache.configure("inventory-workers-fixture")
	plex.cache.clear_scope()
	var response := {"ready": 0, "errors": 0, "items": [], "groups": [], "tv": []}
	plex.store_inventory_ready.connect(func(items, groups, tv):
		response["ready"] += 1
		response["items"] = items
		response["groups"] = groups
		response["tv"] = tv)
	plex.store_inventory_error.connect(func(msg):
		response["errors"] += 1
		response["error"] = msg)
	for offset in range(0, SHOWS, 40):
		var page: Array = []
		for i in range(offset, mini(offset + 40, SHOWS)):
			page.append({"ratingKey": 1000 + i, "title": "Show %d" % i, "type": "show"})
			plex.requests[BASE + "/library/metadata/%d/children" % (1000 + i) + QUERY % 0] = _response([{"ratingKey": 2000 + i, "type": "season"}], 1)
			plex.requests[BASE + "/library/metadata/%d/children" % (2000 + i) + QUERY % 0] = _response([{"ratingKey": 3000 + i, "type": "episode"}], 1)
		plex.requests[BASE + "/library/sections/2/all" + QUERY % offset] = _response(page, SHOWS)
	plex.requests[BASE + "/library/sections/1/all" + QUERY % 0] = _response([{"ratingKey": 5000, "type": "movie"}], 1)
	plex.requests[BASE + "/library/sections/1/collections" + QUERY % 0] = _response([{"ratingKey": 5001, "title": "Collection"}], 1)
	plex.requests[BASE + "/library/collections/5001/items" + QUERY % 0] = _response([{"ratingKey": 5000, "type": "movie"}], 1)
	var libs := [{"key": "1", "type": "movie"}, {"key": "2", "type": "show"}]
	await plex.load_store_inventory(libs)
	assert(response["errors"] == 0 and response["ready"] == 1, str(response.get("error", "")))
	assert(plex.peak == 70, "A large healthy workload should use, but never exceed, all 70 slots; peak = %d" % plex.peak)
	assert(plex.throttles == 1 and plex.requests_before_retry == 0)
	var retries := plex.calls.filter(func(call): return "metadata/1020/children" in call[0])
	assert(retries.size() == 2)
	assert(response["items"].size() == SHOWS + 1 and response["groups"].size() == 1)
	assert(response["tv"].size() == SHOWS * 2)
	for i in range(SHOWS):
		assert(int(response["items"][i + 1]["ratingKey"]) == 1000 + i)
		assert(int(response["tv"][i * 2]["ratingKey"]) == 2000 + i)
		assert(int(response["tv"][i * 2 + 1]["ratingKey"]) == 3000 + i)

	plex.calls.clear()
	await plex.load_store_inventory(libs)
	assert(response["ready"] == 2 and plex.calls.is_empty(), "Warm cached pages should avoid HTTP")
	plex.save_inventory_snapshot(libs, response["items"], response["groups"], response["tv"])
	var snapshot: Array = plex.load_inventory_snapshot(libs)
	assert(snapshot.size() == 3 and snapshot[0] == response["items"] and snapshot[2] == response["tv"])
	assert(plex.load_inventory_snapshot(libs.slice(0, 1)).is_empty(), "A snapshot cannot mix library selections")

	var refreshed := {"count": 0, "first_title": ""}
	plex.background_inventory_ready.connect(func(items, _groups, _tv):
		refreshed["count"] += 1
		refreshed["first_title"] = items[0]["title"])
	plex.requests[BASE + "/library/sections/1/all" + QUERY % 0] = _response([{"title": "Updated", "ratingKey": 5000, "type": "movie"}], 1)
	plex.peak = 0
	plex.background_inventory_paused = true
	plex.load_store_inventory(libs, true)
	await create_timer(0.10).timeout
	assert(plex.calls.is_empty(), "Do not start background pages while playback or a modal is in front")
	plex.background_inventory_paused = false
	await plex.background_inventory_ready
	assert(plex.peak == 32 and refreshed["count"] == 1 and refreshed["first_title"] == "Updated" and response["ready"] == 2)
	plex.calls.clear()
	plex.cache.clear_scope()
	plex.load_store_inventory(libs)
	plex.cancel()
	await create_timer(0.30).timeout
	assert(response["ready"] == 2 and response["errors"] == 0 and plex._inventory_inflight == 0)
	assert(plex.calls.size() == 2, "Cancellation must not launch any additional pages")

	plex.server_url = BASE
	plex.calls.clear()
	plex.access_denied = true
	await plex.load_store_inventory([libs[0]])
	assert(response["ready"] == 2 and response["errors"] == 1 and plex.calls.size() == 1, "Authorization errors must not retry")
	var state := {"limit": 70, "good": 0, "slow": 0, "hold": 0, "reduce_after": 0}
	plex._inventory_feedback(state, 0, true, 1000)
	assert(state["limit"] == 49)
	plex._inventory_feedback(state, 0, true, 1100)
	assert(state["limit"] == 49, "One burst must not apply multiple reductions")
	for i in range(25):
		plex._inventory_feedback(state, 0, true, 2000 + i * 1000)
	assert(state["limit"] == 2)
	plex.cache.clear_scope()
	plex.queue_free()
	await process_frame
	print("RETRO_RENTAL_PLEX_INVENTORY_WORKERS_OK")
	quit()

func _response(items: Array, total: int) -> Array:
	return [true, {"MediaContainer": {"Metadata": items, "totalSize": total}}, 200]
