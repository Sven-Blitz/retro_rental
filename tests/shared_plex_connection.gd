extends Node

const DISCOVERY := "https://plex.tv/api/v2/resources?includeHttps=1&includeRelay=1&includeIPv6=1"
const LIBRARIES := "/library/sections"

func run() -> void:
	var plex = preload("res://tests/shared_plex_fixture.gd").new()
	add_child(plex)
	plex.token = "fixture-account-token"
	plex.account_id = "fixture-shared-access"
	plex.server_url = "https://previous.example"
	plex.server_token = "previous-fixture-token"
	plex.requests[DISCOVERY] = [true, [{
		"clientIdentifier": "shared-test",
		"name": "Friend's server",
		"provides": "server",
		"owned": false,
		"accessToken": "fixture-shared-token",
		"connections": [
			{"uri": "https://relay.example", "relay": true},
			{"uri": "http://insecure.example"},
			{"uri": "https://direct.example"},
			{"uri": "https://local.example:32400", "local": true},
			{"uri": "https://direct.example/"},
			{"uri": "https://user:password@untrusted.example/"}
		]
	}], 200]
	# This host's landing page fails for shared viewers, but its libraries respond.
	plex.requests["https://relay.example/"] = [false, null, 403]
	plex.requests["https://local.example:32400" + LIBRARIES] = [false, null, 0]
	plex.requests["https://direct.example" + LIBRARIES] = [false, null, 401]
	plex.requests["https://relay.example" + LIBRARIES] = [true, {"MediaContainer": {"Directory": [
		{"title": "Shared Movies", "key": "7", "type": "movie"},
		{"title": "Shared TV", "key": "9", "type": "show"},
		{"title": "Music", "key": "10", "type": "artist"}
	]}}, 200]
	await plex.discover(plex.generation)
	assert(plex.servers.size() == 1 and plex.servers[0]["name"] == "Friend's server", "Shared server not discovered")
	var collected: Array = []
	plex.libraries_ready.connect(func(items): collected.append_array(items))
	plex.connected.connect(func(_name): plex.load_libraries())
	await plex.select_server(0)
	assert(plex.server_url == "https://relay.example" and plex.server_token == "fixture-shared-token", "Secure relay fallback failed")
	assert(collected.size() == 2 and collected[0]["key"] == "7" and collected[1]["key"] == "9", "Authorized shared movie and TV libraries must load")
	assert(plex.calls == [
		[DISCOVERY, HTTPClient.METHOD_GET, "fixture-account-token"],
		["https://local.example:32400" + LIBRARIES, HTTPClient.METHOD_GET, "fixture-shared-token"],
		["https://direct.example" + LIBRARIES, HTTPClient.METHOD_GET, "fixture-shared-token"],
		["https://relay.example" + LIBRARIES, HTTPClient.METHOD_GET, "fixture-shared-token"]
	], "Probe only advertised secure routes in priority order using the server token, and reuse its response")
	var failures: Array = []
	plex.server_connection_failed.connect(func(reason): failures.append(reason))
	plex.requests["https://relay.example" + LIBRARIES] = [true, {"unexpected": "web login page"}, 200]
	await plex.select_server(0)
	assert(plex.server_url == "https://relay.example" and plex.servers.size() == 1 and collected.size() == 2, "A failed switch must leave the existing server and choices intact")
	assert(failures.size() == 1 and "401 or 403" in failures[0] and not "fixture-shared-token" in failures[0], "Connection failures must be actionable and not include credentials")
	plex.servers[0]["token"] = ""
	plex.calls.clear()
	await plex.select_server(0)
	assert(plex.calls.is_empty() and failures.size() == 2 and "access token" in failures[1], "Never substitute the account token for a missing server token")
	plex.servers[0]["token"] = "fixture-shared-token"
	plex.select_server(0)
	plex.cancel_server_selection()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(plex.calls.size() == 1 and failures.size() == 2, "Backing out must cancel the pending selection")
	plex.queue_free()
	print("RETRO_RENTAL_SHARED_PLEX_OK")
