extends SceneTree

const Adapter = preload("res://scripts/media/alternate_server.gd")

class FixtureAdapter extends Adapter:
	var calls: Array[Dictionary] = []
	var scheduled_failure := ""

	func _request_json(path: String, method: HTTPClient.Method = HTTPClient.METHOD_GET, payload: String = "") -> Dictionary:
		calls.append({"route": path, "method": method, "headers": _headers(), "body": payload})
		if not scheduled_failure.is_empty():
			return {"ok": false, "error": scheduled_failure}
		if path == "/Users/AuthenticateByName":
			return {"ok": true, "data": {"User": {"Id": "user_1", "Name": "Test User"}, "AccessToken": "fixture_token"}}
		if path.ends_with("/Views") or path.begins_with("/UserViews?"):
			return {"ok": true, "data": {"Items": [
				{"Id": "l1", "Name": "My Movies", "CollectionType": "movies"},
				{"Id": "l2", "Name": "Music", "CollectionType": "music"},
			]}}
		return {"ok": true, "data": {"TotalRecordCount": 100, "Items": [
			{"Id": "m1", "Name": "Example", "Type": "Movie", "Genres": ["Action"], "ImageTags": {"Primary": "image"}, "ProductionYear": 2025},
			{"Id": "s1", "Name": "Sample series", "Type": "Series"},
			{"Id": "../m2", "Name": "Malformed ID", "Type": "Movie"},
		]}}

	func last_call() -> Dictionary:
		return calls[-1]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	assert(Adapter.clean_base_url(" https://media.example.test:8920/jellyfin/ ") == "https://media.example.test:8920/jellyfin")
	for forbidden in ["http://media.example.test", "https://me:pw@media.example.test", "https://media.example.test/../elsewhere",
			"https://media.example.test/%2e%2e", "https://media.example.test/#fragment", "https://media.example.test:99999",
			"https://media.example.test?token=sample", "https://media.example.test//extra", "https://media.example.test\r\n"]:
		if forbidden.ends_with("\r\n"):
			# Trailing whitespace is deliberately normalized; embedded controls are rejected.
			assert(Adapter.clean_base_url("https://med\nia.example.test").is_empty())
		else:
			assert(Adapter.clean_base_url(forbidden).is_empty(), "Accepted invalid URL")
	assert(not Adapter.normalize_items({"Message": "unauthorized"})["ok"])
	assert(Adapter.normalize_items({"Items": [], "TotalRecordCount": 0})["ok"])

	var svc := FixtureAdapter.new()
	root.add_child(svc)
	for provider in ["jellyfin", "emby"]:
		assert(svc.configure(provider, "https://media.example.test/prefix", "device_1"))
		assert(not (await svc.load_libraries())["ok"])
		var auth: Dictionary = await svc.sign_in("Demo", "fixture_password")
		assert(auth["ok"] and auth["user_id"] == "user_1" and not auth.has("token"))
		var request := svc.last_call()
		assert(request["method"] == HTTPClient.METHOD_POST and request["route"] == "/Users/AuthenticateByName")
		assert(JSON.parse_string(request["body"]) == {"Username": "Demo", "Pw": "fixture_password"})
		assert(not str(request["headers"]).contains("fixture_token"))
		var libraries: Dictionary = await svc.load_libraries()
		assert(libraries["ok"] and libraries["items"].size() == 1)
		request = svc.last_call()
		if provider == "jellyfin":
			assert(request["route"] == "/UserViews?UserId=user_1")
			assert(str(request["headers"]).contains("Authorization: MediaBrowser"))
		else:
			assert(request["route"] == "/Users/user_1/Views")
			assert("X-Emby-Token: fixture_token" in request["headers"])
		assert(str(request["headers"]).contains("fixture_token"))
		var page: Dictionary = await svc.load_items("l1", 80)
		assert(page["ok"] and page["received"] == 3 and page["items"].size() == 2 and page["total"] == 100)
		assert(page["items"][0]["thumb"] == "/Items/m1/Images/Primary" and page["items"][0]["Genre"] == [{"tag": "Action"}])
		assert(page["items"][1]["type"] == "show")
		assert("StartIndex=80" in svc.last_call()["route"] and "fixture_token" not in svc.last_call()["route"])
		assert(not (await svc.load_items("../l1"))["ok"])
		svc.scheduled_failure = "authentication"
		assert(not (await svc.sign_in("Demo", "bad"))["ok"])
		assert(not (await svc.load_libraries())["ok"])
		assert("fixture_token" not in str(svc._headers()))
		svc.scheduled_failure = ""
	svc.queue_free()
	print("RETRO_RENTAL_PROVIDER_FIXTURES_OK")
	quit(0)
