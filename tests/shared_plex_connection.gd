extends Node

const DISCOVERY := "https://clients.plex.tv/api/v2/resources?includeHttps=1&includeRelay=1&includeIPv6=1"
const LEGACY_DISCOVERY := "https://plex.tv/api/v2/resources?includeHttps=1&includeRelay=1&includeIPv6=1"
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
	plex.requests["https://local.example:32400" + LIBRARIES] = [false, null, 0, HTTPRequest.RESULT_CANT_RESOLVE]
	plex.requests["https://direct.example" + LIBRARIES] = [false, null, 401]
	plex.requests["https://relay.example" + LIBRARIES] = [false, null, 302, HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED]
	plex.requests["https://relay.example" + LIBRARIES + "/"] = [true, {"MediaContainer": {"Directory": [
		{"title": "Shared Movies", "key": "7", "type": "movie"},
		{"title": "Shared TV", "key": "9", "type": "show"},
		{"title": "Music", "key": "10", "type": "artist"}
	]}}, 200]
	var presented: Array = []
	plex.servers_ready.connect(func(servers): presented.assign(servers))
	plex.preferred_server = "shared-test"
	await plex.discover(plex.generation, true)
	assert(presented.size() == 1 and plex.calls.size() == 1 and plex.server_url == "https://previous.example", "Explicit Plex entry must show server choices before probing, even with a saved server")
	assert(plex.servers.size() == 1 and plex.servers[0]["name"] == "Friend's server", "Shared server not discovered")
	var collected: Array = []
	plex.libraries_ready.connect(func(items): collected.append_array(items))
	plex.connected.connect(func(_name): plex.load_libraries())
	await plex.select_server(0)
	assert(plex.server_url == "https://relay.example" and plex.server_token == "fixture-shared-token", "Secure relay fallback failed")
	assert(collected.size() == 3 and collected[0]["key"] == "7" and collected[1]["key"] == "9" and collected[2]["type"] == "artist", "Authorized shared movie, TV and music libraries must load")
	assert(plex.calls == [
		[DISCOVERY, HTTPClient.METHOD_GET, "fixture-account-token"],
		["https://local.example:32400" + LIBRARIES, HTTPClient.METHOD_GET, "fixture-shared-token"],
		["https://direct.example" + LIBRARIES, HTTPClient.METHOD_GET, "fixture-shared-token"],
		["https://relay.example" + LIBRARIES, HTTPClient.METHOD_GET, "fixture-shared-token"],
		["https://relay.example" + LIBRARIES + "/", HTTPClient.METHOD_GET, "fixture-shared-token"]
	], "Probe only advertised secure routes in priority order using the server token, and reuse its response")
	assert(plex.library_sections_path == LIBRARIES + "/", "Later library loads must reuse the successful path")
	var failures: Array = []
	plex.server_connection_failed.connect(func(reason): failures.append(reason))
	plex.requests["https://relay.example" + LIBRARIES + "/"] = [false, null, 0, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR]
	await plex.select_server(0)
	assert(plex.server_url == "https://relay.example" and plex.servers.size() == 1 and collected.size() == 3, "A failed switch must leave the existing server and choices intact")
	assert(failures.size() == 1 and "Local: DNS lookup failed" in failures[0] and "Remote: HTTP 401" in failures[0] and "Relay: TLS check failed" in failures[0], "Connection diagnostics must distinguish DNS, access, and TLS")
	assert(not "fixture-shared-token" in failures[0] and not "direct.example" in failures[0], "Connection diagnostics must omit tokens and addresses")
	plex.servers[0]["token"] = ""
	plex.calls.clear()
	await plex.select_server(0)
	assert(plex.calls.is_empty() and failures.size() == 2 and "access token" in failures[1], "Never substitute the account token for a missing server token")
	plex.servers[0]["token"] = "fixture-shared-token"
	plex.select_server(0)
	plex.cancel_server_selection()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(plex.calls.size() == 2 and failures.size() == 2, "Backing out must cancel pending checks without starting Relay")
	plex.requests[LEGACY_DISCOVERY] = plex.requests[DISCOVERY].duplicate(true)
	plex.requests[LEGACY_DISCOVERY][1][0]["accessToken"] = "rotated-fixture-token"
	plex.requests[DISCOVERY] = [false, null, 503]
	var refreshed: bool = await plex.refresh_server_routes()
	assert(refreshed and plex.servers[0]["token"] == "rotated-fixture-token" and plex.server_token == "fixture-shared-token", "Refreshing routes must retain the active session and use the alternate resource service")
	# A local-only IP that stalls must not block a usable remote route.
	var local := "https://local.example:32400" + LIBRARIES
	var direct := "https://direct.example" + LIBRARIES
	plex.delays[local] = 1.4
	plex.requests[direct] = [true, {"MediaContainer": {"Directory": []}}, 200]
	var started := Time.get_ticks_msec()
	await plex.select_server(0)
	assert(plex.server_url == "https://direct.example" and Time.get_ticks_msec() - started < 1200, "Slow local route blocked secure direct access")
	# If underlying requests never finish before the deadline, fail visibly.
	plex.delays[direct] = 1.4
	plex.delays["https://relay.example" + LIBRARIES] = 1.4
	plex.connection_budget_seconds = 0.20
	started = Time.get_ticks_msec()
	await plex.select_server(0)
	assert(failures.size() == 3 and "Local: timed out" in failures[2] and "Remote: timed out" in failures[2] and Time.get_ticks_msec() - started < 1200, "Selection must finish even if transport callbacks stall")
	# Let canceled fixture requests finish before freeing the fake transport.
	await get_tree().create_timer(1.5).timeout
	assert(failures.size() == 3 and plex.server_url == "https://direct.example", "Late callbacks must not modify the active server")
	plex.queue_free()
	print("RETRO_RENTAL_SHARED_PLEX_OK")
