extends Node
var http_timeout := 10.0
var artwork_quality := "standard"
var quest_artwork := false
## Session secrets are kept in memory and optionally in Android Keystore.
signal message(text: String)
signal pin_ready(code: String)
signal servers_ready(servers: Array)
signal connected(name: String)
signal server_connection_failed(text: String)
signal libraries_ready(items: Array)
signal store_inventory_ready(items: Array, collections: Array, tv_artwork: Array)
signal background_inventory_ready(items: Array, collections: Array, tv_artwork: Array)
signal background_inventory_failed
signal store_inventory_preview(items: Array)
signal store_inventory_error(text: String)
signal store_inventory_progress(text: String)
signal store_children_ready(items: Array, title: String)
signal page_ready(items: Array, offset: int, total: int)
signal browse_error(text: String)
signal poster_ready(request_id: int, image: Image)
signal poster_failed(request_id: int)
signal restore_started
signal restore_problem(text: String)
signal offline_store_ready(libraries: Array, items: Array, collections: Array, tv: Array)
signal offline_changed(active: bool)
var offline := false
var saved_primary := ""
var offline_pointer_directory := "user://retro_rental_offline"
var _resources_unreachable := false

func set_offline(active: bool) -> void:
	if offline == active:
		return
	offline = active
	cancel_poster()
	offline_changed.emit(active)

func _connection_unavailable(reply: Array) -> bool:
	return reply.size() >= 4 and (int(reply[2]) in [408, 502, 503, 504] or (int(reply[2]) == 0 and _pin_poll_retryable(reply)))

func _offline_pointer_path(auth: String, server_id: String) -> String:
	if auth.is_empty() or server_id.is_empty():
		return ""
	return offline_pointer_directory + "/" + ("offline-v1:" + auth.sha256_text() + ":" + server_id).sha256_text() + ".json"

func remember_offline_inventory(libraries: Array) -> void:
	var path := _offline_pointer_path(token, saved_primary)
	if path.is_empty() or offline or not storage_warning.is_empty() or not FileAccess.file_exists(_snapshot_path(libraries)):
		return
	if DirAccess.make_dir_recursive_absolute(offline_pointer_directory) != OK:
		return
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return
	var selected: Array = []
	for library in libraries:
		selected.append({"key": str(library["key"]), "title": str(library.get("title", "")), "type": str(library.get("type", "")), "mode": str(library.get("mode", library.get("type", "")))})
	file.store_string(JSON.stringify({"scope": cache.scope, "libraries": selected,
		"source_keys": active_sources.keys()}))
	var result := file.get_error()
	file.close()
	if result != OK or DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)

func _discard_offline_pointer(auth: String, server_id: String) -> void:
	var path := _offline_pointer_path(auth, server_id)
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

func _open_offline_inventory(auth: String, server_id: String, expected_server_ids: Array = []) -> bool:
	var path := _offline_pointer_path(auth, server_id)
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 262144:
		return false
	var reference = JSON.parse_string(file.get_as_text())
	if not reference is Dictionary or not reference.get("libraries") is Array or not reference.get("source_keys") is Array:
		return false
	if not expected_server_ids.is_empty():
		var wanted: Array = [] if expected_server_ids.size() == 1 else expected_server_ids.map(func(id): return str(id).sha256_text())
		var found: Array = reference["source_keys"].duplicate()
		wanted.sort()
		found.sort()
		if wanted != found or not server_id in expected_server_ids:
			return false
	var scope := str(reference.get("scope", ""))
	if not _offline_hash(scope):
		return false
	var routes := {}
	for key in reference["source_keys"]:
		if not key is String or not _offline_hash(key):
			return false
		# Cache-only routes validate qualified media IDs; never authorize a request.
		routes[key] = {}
	var previous_scope: String = cache.scope
	var previous_routes := active_sources
	cache.scope = scope
	active_sources = routes
	var libraries: Array = reference["libraries"]
	if libraries.any(func(item): return not item is Dictionary or not item.has("key")):
		cache.scope = previous_scope
		active_sources = previous_routes
		return false
	var snapshot := load_inventory_snapshot(libraries)
	if snapshot.size() != 3 or snapshot[0].is_empty():
		cache.scope = previous_scope
		active_sources = previous_routes
		return false
	set_offline(true)
	offline_store_ready.emit(libraries, snapshot[0], snapshot[1], snapshot[2])
	return true

func _offline_hash(value: String) -> bool:
	return value.length() == 64 and value == value.to_lower() and value.is_valid_hex_number(false)

func check_active_connection() -> int:
	# Use the same HTTPS library route that was authenticated at connect time.
	# A 401/403 or TLS error is not mistaken for an offline network.
	var routes: Array = active_sources.values() if not active_sources.is_empty() else [_source_route("")]
	var usable := false
	for route in routes:
		var uri := str(route.get("uri", ""))
		if uri.is_empty():
			continue
		usable = true
		var reply := await _request(uri + str(route.get("path", "/library/sections")), HTTPClient.METHOD_GET, str(route.get("token", "")), 3.0)
		if _is_library_reply(reply):
			return 1
		if not _connection_unavailable(reply):
			return 0
	return -1 if usable else 0

var client_id := ""
var token := ""
var servers: Array = []
var generation := 0
var browse_generation := 0
var inventory_generation := 0
var server_url := ""
var server_token := ""
var poster_request: HTTPRequest
var poster_generation := 0
# Per-request diagnostics are safe to expose: no URLs, tokens, or file paths.
var last_poster_failure: Dictionary = {}
var last_poster_from_cache := false
var decode_active := false
var decode_thread: Thread
var pending_poster: Dictionary = {}
var transfer_bytes: int = 0
var metadata_requests: Array[HTTPRequest] = []

func downloaded_bytes() -> int:
	var total := transfer_bytes
	for req in metadata_requests:
		if is_instance_valid(req):
			total += req.get_downloaded_bytes()
	if is_instance_valid(poster_request):
		total += poster_request.get_downloaded_bytes()
	return total

var cache = preload("res://scripts/plex_cache.gd").new()
var account_id := ""
var preferred_server := ""
var selection_generation := 0
var connection_budget_seconds := 12.0
var pending_library_probe: Array = []
var library_sections_path := "/library/sections"
var storage_warning := ""
const PAGE_SIZE := 40
const PIN_ENDPOINT := "https://plex.tv/api/v2/pins"
const PIN_POLL_SECONDS := 2.0
const PIN_BACKOFF_MAX_SECONDS := 16.0
const RESOURCE_PATH := "/api/v2/resources?includeHttps=1&includeRelay=1&includeIPv6=1"
const REDIRECT_CODES := [301, 302, 303, 307, 308]

func _ready() -> void:
	var file := FileAccess.open("user://plex_client_id.txt", FileAccess.READ)
	if file:
		client_id = file.get_as_text().strip_edges()
	if client_id.length() != 32:
		client_id = Crypto.new().generate_random_bytes(16).hex_encode()
		file = FileAccess.open("user://plex_client_id.txt", FileAccess.WRITE)
		if file:
			file.store_string(client_id)

const SERVER_SELECTION_PATH := "user://retro_rental_plex_sources.cfg"
var active_sources: Dictionary = {}
var active_server_ids: Array = []
var _pending_sources: Dictionary = {}
var _batch_generation := 0
var _batch_selecting := false
var _batch_probe: Dictionary = {}
var _last_probe_error := ""
var _last_probe_unreachable := false

func native_key(key: String) -> String:
	return key.get_slice("~", 1) if "~" in key else key

func source_id(key: String) -> String:
	return key.get_slice("~", 0) if "~" in key else ""

func qualified_key(key: String, source: String) -> String:
	return source + "~" + key if not source.is_empty() and key.is_valid_int() and key.to_int() > 0 else key

func valid_media_key(key: String) -> bool:
	var raw := native_key(key)
	if not raw.is_valid_int() or raw.to_int() <= 0 or str(raw.to_int()) != raw:
		return false
	return ("~" not in key and active_sources.is_empty()) if source_id(key).is_empty() else (key == qualified_key(raw, source_id(key)) and active_sources.has(source_id(key)))

func source_for_key(key: String) -> Dictionary:
	return _source_route(source_id(key))

func _source_route(source: String) -> Dictionary:
	if not source.is_empty():
		return active_sources.get(source, {})
	return {"uri": server_url, "token": server_token, "scope": cache.scope, "path": library_sections_path}

func _source_identity() -> String:
	return account_id if not account_id.is_empty() else token.sha256_text()

func _saved_source_ids() -> Array:
	var config := ConfigFile.new()
	if token.is_empty() or config.load(SERVER_SELECTION_PATH) != OK:
		return []
	var saved = config.get_value("selected", _source_identity().sha256_text(), [])
	return saved if saved is Array else []

func _save_source_ids() -> void:
	if token.is_empty():
		return
	var config := ConfigFile.new()
	var loaded := config.load(SERVER_SELECTION_PATH)
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND:
		return
	config.set_value("selected", _source_identity().sha256_text(), active_server_ids)
	config.save(SERVER_SELECTION_PATH)

func _source_context(server: Dictionary, probe: Dictionary) -> Dictionary:
	var ident := str(server["id"])
	return {"id": ident, "name": str(server["name"]), "uri": probe["uri"], "token": server["token"],
		"path": probe["path"], "reply": probe["reply"], "scope": (_source_identity() + ":" + ident).sha256_text()}

func stop_source_selection() -> void:
	_batch_generation += 1
	_batch_selecting = false
	_batch_probe.clear()
	_pending_sources.clear()
	cancel_server_selection()

func select_servers(indices: Array) -> void:
	if indices.is_empty():
		return
	stop_source_selection()
	var batch := _batch_generation
	var run := generation
	_batch_selecting = true
	var selected: Array = []
	var first_server: Dictionary = {}
	var first_probe: Dictionary = {}
	var names: PackedStringArray = []
	var requested_ids: Array = []
	var saved_id := preferred_server
	for idx in indices:
		if idx is int and idx >= 0 and idx < servers.size():
			var requested_id := str(servers[idx].get("id", ""))
			if not requested_id.is_empty() and not requested_id in requested_ids:
				requested_ids.append(requested_id)
	for index in indices:
		if not index is int or index < 0 or index >= servers.size():
			continue
		var server: Dictionary = servers[index]
		var ident := str(server.get("id", ""))
		if ident.is_empty() or ident in selected:
			continue
		_batch_probe = {}
		_last_probe_error = ""
		_last_probe_unreachable = false
		await select_server(index)
		if batch != _batch_generation or run != generation:
			return
		if _batch_probe.is_empty():
			stop_source_selection()
			if server_url.is_empty() and _last_probe_unreachable and _open_offline_inventory(token, saved_id, requested_ids):
				return
			server_connection_failed.emit(_last_probe_error if not _last_probe_error.is_empty() else "Couldn't connect to all selected Plex servers.")
			return
		if first_server.is_empty():
			first_server = server
			first_probe = _batch_probe.duplicate(true)
		_pending_sources[ident.sha256_text()] = _source_context(server, _batch_probe)
		selected.append(ident)
		names.append(str(server["name"]))
	if selected.is_empty():
		stop_source_selection()
		server_connection_failed.emit("No valid Plex servers selected.")
		return
	var routes := _pending_sources.duplicate(true)
	stop_source_selection()
	active_server_ids = selected
	active_sources = routes if selected.size() > 1 else {}
	_commit_server(first_server, first_probe, " + ".join(names), true)

func _qualified_metadata(container: Dictionary, source: String) -> Dictionary:
	if source.is_empty():
		return container
	var copy := container.duplicate(true)
	var name := str(active_sources.get(source, {}).get("name", ""))
	for key in ["Directory", "Metadata"]:
		for item in copy.get(key, []):
			if not item is Dictionary:
				continue
			item["_source_name"] = name
			for field in ["ratingKey", "parentRatingKey", "grandparentRatingKey", "key"]:
				if item.has(field) and str(item[field]).is_valid_int():
					item[field] = qualified_key(str(item[field]), source)
			for field in ["thumb", "art"]:
				var path := str(item.get(field, ""))
				if path.begins_with("/library/metadata/"):
					item[field] = "/source/" + source + path
	return copy

func cancel() -> void:
	set_offline(false)
	saved_primary = ""
	stop_source_selection()
	active_sources.clear()
	active_server_ids.clear()
	pending_library_probe.clear()
	library_sections_path = "/library/sections"
	inventory_generation += 1
	generation += 1
	token = ""
	account_id = ""
	preferred_server = ""
	server_url = ""
	server_token = ""
	cancel_poster()
	browse_generation += 1
	servers.clear()

func _headers(auth: String = "") -> PackedStringArray:
	var h := PackedStringArray(["Accept: application/json", "X-Plex-Product: Retro Rental", "X-Plex-Client-Identifier: " + client_id])
	if not auth.is_empty():
		h.append("X-Plex-Token: " + auth)
	return h

func _request(url: String, method: HTTPClient.Method, auth: String = "", timeout_override: float = 0.0) -> Array:
	var req := HTTPRequest.new()
	req.timeout = timeout_override if timeout_override > 0.0 else http_timeout
	req.max_redirects = 0
	add_child(req)
	var err := req.request(url, _headers(auth), method)
	if err != OK:
		req.queue_free()
		return [false, null, 0, HTTPRequest.RESULT_CANT_CONNECT if err == ERR_CANT_CONNECT else -1]
	metadata_requests.append(req)
	var result: Array = await req.request_completed
	transfer_bytes += (result[3] as PackedByteArray).size()
	metadata_requests.erase(req)
	req.queue_free()
	var status: int = result[1]
	if result[0] != HTTPRequest.RESULT_SUCCESS or status < 200 or status >= 300:
		var retry_after := 0
		if status == 429 or status == 503:
			for header: String in result[2]:
				var pair := header.split(":", true, 1)
				if pair.size() == 2 and pair[0].strip_edges().to_lower() == "retry-after":
					var seconds := pair[1].strip_edges()
					# Accept numeric Retry-After; fall back to bounded backoff
					# if the server supplies a date or an unrecognized value.
					if seconds.is_valid_int():
						retry_after = clampi(seconds.to_int(), 0, 900)
					break
		return [false, null, status, int(result[0]), retry_after]
	var body := (result[3] as PackedByteArray).get_string_from_utf8()
	var parsed := JSON.new()
	return [true, parsed.data if not body.strip_edges().is_empty() and parsed.parse(body) == OK else null, status, HTTPRequest.RESULT_SUCCESS]

func _vault():
	if OS.get_name() == "Android" and Engine.has_singleton("RetroRentalVault"):
		return Engine.get_singleton("RetroRentalVault")
	return null

func resume_or_signin(pick_servers: bool = false) -> void:
	var vault = _vault()
	if vault == null:
		start()
		return
	var saved = JSON.parse_string(str(vault.loadSession()))
	if saved is Dictionary and saved.get("state") == "ok":
		restore_session(pick_servers)
	elif saved is Dictionary and saved.get("state") == "missing":
		start()
	else:
		restore_started.emit()
		restore_problem.emit("Stored session cannot be unlocked. Clear it and sign in again.")

func restore_session(pick_servers: bool = false) -> void:
	var vault = _vault()
	if vault == null:
		return
	var saved = JSON.parse_string(str(vault.loadSession()))
	if saved is Dictionary and saved.get("state") == "missing":
		return
	restore_started.emit()
	if not saved is Dictionary or saved.get("state") != "ok":
		restore_problem.emit("Stored session cannot be unlocked. Clear it and sign in again.")
		return
	cancel()
	token = str(saved.get("token", ""))
	preferred_server = str(saved.get("serverId", ""))
	if token.is_empty() or preferred_server.is_empty():
		restore_problem.emit("Stored session is incomplete. Clear it and sign in again.")
		return
	var run := generation
	message.emit("Restoring your Plex session…")
	var has_pointer := FileAccess.file_exists(_offline_pointer_path(token, preferred_server))
	var reply := await _request("https://plex.tv/api/v2/user", HTTPClient.METHOD_GET, token, 4.0 if has_pointer else 0.0)
	if run != generation:
		return
	if not reply[0]:
		if reply.size() > 2 and reply[2] in [401, 403]:
			_discard_offline_pointer(token, preferred_server)
			if vault.clearSession():
				token = ""
				preferred_server = ""
				restore_problem.emit("Plex rejected the saved session. Sign in again.")
			else:
				restore_problem.emit("Plex rejected the saved session, but the device could not remove it.")
		elif _connection_unavailable(reply) and _open_offline_inventory(token, preferred_server):
			return
		else:
			restore_problem.emit("Cannot reach Plex. Your saved session is retained; retry when connected.")
		return
	if reply[1] is Dictionary:
		account_id = str(reply[1].get("id", ""))
	await discover(run, pick_servers)

func forget_session() -> bool:
	var vault = _vault()
	if vault != null:
		var saved = JSON.parse_string(str(vault.loadSession()))
		if not vault.clearSession():
			return false
		if saved is Dictionary and saved.get("state") == "ok":
			_discard_offline_pointer(str(saved.get("token", "")), str(saved.get("serverId", "")))
	cache.clear_scope()
	cancel()
	return true

func _pin_id(value: Variant) -> String:
	# Godot parses JSON numbers as floats (e.g. 101.0). Plex expects
	# an integer in the URL; never append ".0" or scientific notation.
	if value is float:
		if not is_finite(value) or value < 1.0 or value >= 9007199254740992.0 or value != floorf(value):
			return ""
		return str(int(value))
	if value is int:
		return str(value) if value > 0 else ""
	if value is String and value.is_valid_int() and value.to_int() > 0 and str(value.to_int()) == value:
		return value
	return ""

func _wait_for_pin_poll(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _pin_poll_retryable(reply: Array) -> bool:
	var status: int = reply[2]
	if status in [408, 429, 500, 502, 503, 504]:
		return true
	if status != 0 or reply.size() < 4:
		return false
	return reply[3] in [
		HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE,
		HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE,
		HTTPRequest.RESULT_TIMEOUT, HTTPRequest.RESULT_REQUEST_FAILED,
	]

func start() -> void:
	cancel()
	var run := generation
	message.emit("Requesting a Plex PIN…")
	if "--smoke-test" in OS.get_cmdline_user_args():
		return
	var reply := await _request(PIN_ENDPOINT, HTTPClient.METHOD_POST)
	if run != generation:
		return
	var pin := {}
	if reply[0] and reply[1] is Dictionary:
		pin = reply[1]
	var id := _pin_id(pin.get("id"))
	var code := str(pin.get("code", ""))
	if id.is_empty() or code.is_empty():
		message.emit("Could not obtain a Plex PIN (%s). Select Retry for a new code." % _route_failure(reply))
		return
	var ttl: int = clampi(int(pin.get("expiresIn", 300)), 1, 900)
	var expires := Time.get_ticks_msec() + ttl * 1000
	var poll_delay := PIN_POLL_SECONDS
	var backoff := PIN_POLL_SECONDS
	var last_temporary_error := ""
	pin_ready.emit(code)
	while run == generation and Time.get_ticks_msec() < expires:
		var remaining := float(expires - Time.get_ticks_msec()) / 1000.0
		await _wait_for_pin_poll(minf(poll_delay, remaining))
		if run != generation:
			return
		remaining = float(expires - Time.get_ticks_msec()) / 1000.0
		if remaining <= 0.0:
			break
		reply = await _request(PIN_ENDPOINT + "/" + id, HTTPClient.METHOD_GET, "", minf(http_timeout, remaining))
		if run != generation:
			return
		if not reply[0]:
			if reply[2] in [404, 410]:
				break
			if _pin_poll_retryable(reply):
				last_temporary_error = _route_failure(reply)
				backoff = minf(backoff * 2.0, PIN_BACKOFF_MAX_SECONDS)
				var retry_after := float(reply[4]) if reply.size() > 4 else 0.0
				var minimum := 15.0 if reply[2] == 429 else 0.0
				poll_delay = maxf(maxf(backoff, retry_after), minimum)
				continue
			message.emit("Plex could not verify the link code (%s). Select Retry for a new code." % _route_failure(reply))
			return
		if not reply[1] is Dictionary:
			message.emit("Plex returned an unexpected link response. Select Retry for a new code.")
			return
		last_temporary_error = ""
		backoff = PIN_POLL_SECONDS
		poll_delay = PIN_POLL_SECONDS
		var value = reply[1].get("authToken")
		if value is String and not value.is_empty():
			token = value
			var user_reply := await _request("https://plex.tv/api/v2/user", HTTPClient.METHOD_GET, token)
			if run != generation:
				return
			if not user_reply[0] and user_reply[2] == 401:
				token = ""
				message.emit("Plex rejected the new session. Select Retry to link again.")
				return
			if user_reply[0] and user_reply[1] is Dictionary:
				account_id = str(user_reply[1].get("id", ""))
			await discover(run)
			return
	if run != generation:
		return
	if last_temporary_error.is_empty():
		message.emit("Plex link code expired. Select Retry for a new code.")
	else:
		message.emit("Plex could not confirm the link before the code expired (%s). Select Retry for a new code." % last_temporary_error)

func discover(run: int, pick_servers: bool = false) -> void:
	message.emit("Finding Plex servers…")
	var updated = await _fetch_resources(run)
	if run != generation:
		return
	if updated == null:
		if _resources_unreachable and _open_offline_inventory(token, preferred_server):
			return
		message.emit("Could not discover servers. Check your connection and retry.")
		return
	servers = updated
	if servers.is_empty():
		message.emit("No Plex servers found. Connect Plex to retry.")
	else:
		if pick_servers:
			servers_ready.emit(servers)
			return
		if not preferred_server.is_empty():
			var saved := _saved_source_ids()
			if saved.is_empty() and servers.size() > 1:
				servers_ready.emit(servers)
				return
			if saved.size() > 1 and preferred_server in saved:
				var indices: Array = []
				for id in saved:
					for index in range(servers.size()):
						if str(servers[index]["id"]) == str(id):
							indices.append(index)
							break
				if indices.size() == saved.size():
					select_servers(indices)
					return
				servers_ready.emit(servers)
				return
			for i in range(servers.size()):
				if str(servers[i]["id"]) == preferred_server:
					select_server(i)
					return
		servers_ready.emit(servers)

func _fetch_resources(run: int):
	# Use Plex's documented resource service; retain the original host as a fallback.
	_resources_unreachable = true
	for host in ["https://clients.plex.tv", "https://plex.tv"]:
		var reply := await _request(host + RESOURCE_PATH, HTTPClient.METHOD_GET, token)
		if run != generation:
			return null
		if not _connection_unavailable(reply):
			_resources_unreachable = false
		if not reply[0] or not reply[1] is Array:
			continue
		var found: Array = []
		for resource in reply[1]:
			if not resource is Dictionary or not "server" in str(resource.get("provides", "")).split(","):
				continue
			var server_access = resource.get("accessToken")
			found.append({"id": str(resource.get("clientIdentifier", "")), "name": str(resource.get("name", "Plex server")), "token": server_access.strip_edges() if server_access is String else "", "connections": _secure_connections(resource.get("connections", []))})
		return found
	return null

func refresh_server_routes() -> bool:
	cancel_server_selection()
	if token.is_empty():
		return false
	var selection := selection_generation
	var run := generation
	var updated = await _fetch_resources(run)
	if run != generation or selection != selection_generation or updated == null:
		return false
	servers = updated
	return true

func _route_failure(reply: Array) -> String:
	var status: int = reply[2]
	var result: int = reply[3] if reply.size() > 3 else -1
	if status in REDIRECT_CODES or result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
		return "redirect blocked"
	if result not in [HTTPRequest.RESULT_SUCCESS, -1]:
		match result:
			HTTPRequest.RESULT_CANT_RESOLVE: return "DNS lookup failed"
			HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: return "TLS check failed"
			HTTPRequest.RESULT_TIMEOUT: return "timed out"
			HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE:
				return "unreachable"
			_: return "network error"
	if not reply[0]:
		return "HTTP %d" % status if status > 0 else "no response"
	return "invalid library response"

func _secure_connections(connections) -> Array:
	var candidates: Array = []
	if not connections is Array:
		return candidates
	for connection in connections:
		if not connection is Dictionary:
			continue
		var uri := str(connection.get("uri", "")).strip_edges().trim_suffix("/")
		if not uri.begins_with("https://") or uri.length() <= 8 or uri.contains("@") or uri.contains("?") or uri.contains("#"):
			continue
		candidates.append({"uri": uri, "rank": 2 if connection.get("relay") == true else (0 if connection.get("local") == true else 1)})
	candidates.sort_custom(func(a, b): return a["rank"] < b["rank"])
	var seen := {}
	return candidates.filter(func(candidate):
		var uri: String = candidate["uri"]
		if seen.has(uri):
			return false
		seen[uri] = true
		return true)

func cancel_server_selection() -> void:
	selection_generation += 1

func _selection_current(run: int, selection: int) -> bool:
	return run == generation and selection == selection_generation

func _probe_library(state: Dictionary, access: String, run: int, selection: int, deadline: int) -> void:
	var base: String = state["uri"]
	var path := "/library/sections"
	var allowance := clampf(float(deadline - Time.get_ticks_msec()) / 1000.0, 0.1, 8.0)
	var reply := await _request(base + path, HTTPClient.METHOD_GET, access, allowance)
	if not _selection_current(run, selection):
		return
	var redirected: bool = reply[2] in REDIRECT_CODES or (reply.size() > 3 and reply[3] == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED)
	var remaining := float(deadline - Time.get_ticks_msec()) / 1000.0
	if redirected and remaining >= 0.15:
		# Retry the known path on the same secure origin, not the Location header.
		path += "/"
		reply = await _request(base + path, HTTPClient.METHOD_GET, access, minf(remaining, 8.0))
		if not _selection_current(run, selection):
			return
	state["path"] = path
	state["reply"] = reply
	state["finished_at"] = Time.get_ticks_msec()

func _is_library_reply(reply: Array) -> bool:
	return not reply.is_empty() and reply[0] and reply[1] is Dictionary and reply[1].get("MediaContainer") is Dictionary

func _activate_server(server: Dictionary, probe: Dictionary) -> void:
	if _batch_selecting:
		_batch_probe = probe
		return
	active_sources.clear()
	active_server_ids = [str(server["id"])]
	_commit_server(server, probe, str(server["name"]), true)

func _commit_server(server: Dictionary, probe: Dictionary, label: String, store_selection: bool) -> void:
	generation += 1
	browse_generation += 1
	inventory_generation += 1
	cancel_poster()
	server_url = probe["uri"]
	server_token = server["token"]
	library_sections_path = probe["path"]
	var account_scope := account_id if not account_id.is_empty() else token.sha256_text()
	var server_scope := str(server["id"]) if not str(server["id"]).is_empty() else server_url
	if active_server_ids.size() > 1:
		var sorted := active_server_ids.duplicate()
		sorted.sort()
		cache.configure(account_scope + ":multi:" + JSON.stringify(sorted))
	else:
		cache.configure(account_scope + ":" + server_scope)
	var vault = _vault()
	storage_warning = ""
	if vault == null or str(server["id"]).is_empty() or not vault.saveSession(token, str(server["id"])):
		storage_warning = "Could not save this session securely; a previously saved session may be restored next time."
	saved_primary = str(server["id"])
	set_offline(false)
	preferred_server = ""
	pending_library_probe = probe["reply"]
	if store_selection:
		_save_source_ids()
	connected.emit(label)

func select_server(index: int) -> void:
	if index < 0 or index >= servers.size():
		return
	cancel_server_selection()
	var selection := selection_generation
	var run := generation
	var server: Dictionary = servers[index]
	var access: String = server["token"]
	var started := Time.get_ticks_msec()
	var deadline := started + int(connection_budget_seconds * 1000.0)
	var probes: Array[Dictionary] = []
	var count_by_rank := [0, 0, 0]
	if not access.is_empty():
		for connection in server["connections"]:
			var rank: int = connection["rank"]
			if count_by_rank[rank] >= 4:
				continue
			count_by_rank[rank] += 1
			probes.append({"uri": connection["uri"], "rank": rank, "reply": [], "finished_at": 0, "launched": false})
	message.emit("Testing secure connections to " + server["name"] + "…")
	var last_finished := -1
	while not probes.is_empty():
		var now := Time.get_ticks_msec()
		var finished := 0
		var best: Dictionary = {}
		var pending_rank := 3
		for probe in probes:
			# Hedge with Relay only if the direct checks have not succeeded yet.
			if not probe["launched"] and (probe["rank"] != 2 or (best.is_empty() and (now - started >= 800 or finished == count_by_rank[0] + count_by_rank[1]))) and now < deadline:
				probe["launched"] = true
				_probe_library(probe, access, run, selection, deadline)
			var reply: Array = probe["reply"]
			if reply.is_empty():
				pending_rank = mini(pending_rank, probe["rank"])
				continue
			finished += 1
			if best.is_empty() and _is_library_reply(reply):
				best = probe
		if not best.is_empty():
			var grace := 750 if best["rank"] == 2 else 250
			if pending_rank >= best["rank"] or now - int(best["finished_at"]) >= grace or now >= deadline:
				cancel_server_selection()
				_activate_server(server, best)
				return
		if finished == probes.size() or now >= deadline:
			break
		if finished != last_finished:
			last_finished = finished
			message.emit("Testing secure connections to %s…\n%d of %d routes checked. Up to %d seconds." % [server["name"], finished, probes.size(), ceili(connection_budget_seconds)])
		await get_tree().process_frame
		if not _selection_current(run, selection):
			return
	cancel_server_selection()
	var saved_id := preferred_server
	preferred_server = ""
	_last_probe_unreachable = not probes.is_empty() and probes.all(func(probe): return (probe["reply"] as Array).is_empty() or _connection_unavailable(probe["reply"]))
	var reason := ""
	if access.is_empty():
		reason = "Plex didn't give Retro Rental a server access token."
	elif probes.is_empty():
		reason = "Plex didn't advertise an HTTPS route for this server."
	else:
		var route_errors := {}
		var route_names := ["Local", "Remote", "Relay"]
		for probe in probes:
			var route: String = route_names[probe["rank"]]
			var reply: Array = probe["reply"]
			var failure := "timed out" if reply.is_empty() else _route_failure(reply)
			var errors: Array = route_errors.get(route, [])
			if not failure in errors:
				errors.append(failure)
			route_errors[route] = errors
		var summary := PackedStringArray()
		for route in route_names:
			if route_errors.has(route):
				summary.append(route + ": " + ", ".join(PackedStringArray(route_errors[route].slice(0, 3))))
		reason = "\n".join(summary)
	_last_probe_error = "Couldn't open " + server["name"] + " securely.\n" + reason
	if not _batch_selecting:
		if server_url.is_empty() and _last_probe_unreachable and _open_offline_inventory(token, saved_id, [server["id"]]):
			return
		server_connection_failed.emit(_last_probe_error)

func invalidate_browse() -> void:
	browse_generation += 1

func load_libraries() -> void:
	browse_generation += 1
	var request_id := browse_generation
	var run := generation
	if server_url.is_empty():
		browse_error.emit("No server is connected. Reconnect Plex.")
		return
	if not active_sources.is_empty():
		var combined: Array = []
		for source in active_sources:
			var route: Dictionary = active_sources[source]
			var source_reply: Array = route.get("reply", [])
			route.erase("reply")
			if _is_library_reply(source_reply):
				source_reply = [true, {"MediaContainer": _qualified_metadata(_sanitize_container(source_reply[1]["MediaContainer"]), str(source))}]
			else:
				source_reply = await _cached_metadata(str(route["path"]), str(source))
			if run != generation or request_id != browse_generation:
				return
			if not _is_library_reply(source_reply):
				browse_error.emit("Could not load libraries from " + str(route["name"]) + ". Check its connection and retry.")
				return
			for item in source_reply[1]["MediaContainer"].get("Directory", []):
				if item is Dictionary and str(item.get("type", "")) in ["movie", "show", "artist"] and valid_media_key(str(item.get("key", ""))):
					combined.append({"key": str(item["key"]), "title": str(item.get("title", "Library")) + " (" + str(route["name"]) + ")", "type": str(item["type"])})
		libraries_ready.emit(combined)
		return
	var reply := pending_library_probe
	pending_library_probe = []
	if reply.is_empty():
		reply = await _cached_metadata(library_sections_path)
	if run != generation or request_id != browse_generation:
		return
	if not reply[0] or not reply[1] is Dictionary or not reply[1].get("MediaContainer") is Dictionary:
		browse_error.emit("Could not load libraries. Check the server connection and retry.")
		return
	var result: Array = []
	var directories = reply[1]["MediaContainer"].get("Directory", [])
	if directories is Array:
		for item in directories:
			if item is Dictionary and str(item.get("type", "")) in ["movie", "show", "artist"] and str(item.get("key", "")).is_valid_int():
				result.append({"key": str(item["key"]), "title": str(item.get("title", "Library")), "type": str(item["type"])})
	libraries_ready.emit(result)

func _store_cached_metadata(path: String, source: String = "", fresh: bool = false) -> Array:
	var cache_key := "v2:" + source + (":" if not source.is_empty() else "") + path
	var cached := PackedByteArray() if fresh else cache.get_entry(cache_key, "metadata", 300)
	if not cached.is_empty():
		var saved = JSON.parse_string(cached.get_string_from_utf8())
		if saved is Dictionary and saved.get("MediaContainer") is Dictionary:
			return [true, saved]
	var run := generation
	var request_id := inventory_generation
	var route := _source_route(source)
	if route.is_empty():
		return [false, null, 0]
	var reply := await _request(str(route["uri"]) + path, HTTPClient.METHOD_GET, str(route["token"]))
	if run != generation or request_id != inventory_generation:
		return [false, null]
	if reply[0] and reply[1] is Dictionary and reply[1].get("MediaContainer") is Dictionary:
		var sanitized := _qualified_metadata(_sanitize_container(reply[1]["MediaContainer"]), source)
		if not cache.put_entry(cache_key, "metadata", JSON.stringify({"MediaContainer": sanitized}).to_utf8_buffer()):
			return [false, null, 0]
		return [true, {"MediaContainer": sanitized}, reply[2] if reply.size() > 2 else 0]
	return reply

const INVENTORY_START := 8
const INVENTORY_MIN := 2
const INVENTORY_MAX := 70
const BACKGROUND_INVENTORY_MAX := 32
const SNAPSHOT_MAX_BYTES := 64 * 1024 * 1024
const INVENTORY_ATTEMPTS := 3
# Includes pages still draining from a cancelled load.
var _inventory_inflight := 0
var background_inventory_paused := false

func _inventory_current(state: Dictionary) -> bool:
	return state["run"] == generation and state["id"] == inventory_generation

func _inventory_job(key: String, path: String, data: Dictionary = {}) -> Dictionary:
	return {"source": source_id(key), "path": path, "data": data, "items": [], "offset": 0, "attempts": 0}

func _inventory_feedback(state: Dictionary, elapsed: int, retryable: bool, now: int) -> void:
	if not retryable and elapsed <= 1500:
		state["slow"] = 0
		if now < int(state["hold"]):
			return
		state["good"] += 1
		if int(state["good"]) >= 12:
			state["limit"] = mini(int(state.get("ceiling", INVENTORY_MAX)), int(state["limit"]) + 5)
			state["good"] = 0
		return
	state["good"] = 0
	state["slow"] += 1
	if retryable or int(state["slow"]) >= 3:
		# A burst of timeouts counts as one reduction, not one per request.
		if now >= int(state["reduce_after"]):
			state["limit"] = maxi(INVENTORY_MIN, int(float(state["limit"]) * 0.7))
			state["reduce_after"] = now + 750
		state["hold"] = now + 2000
		state["slow"] = 0

func _inventory_page(state: Dictionary, stage: Dictionary, job: Dictionary) -> void:
	_inventory_inflight += 1
	stage["active"] += 1
	var started := Time.get_ticks_msec()
	var path := str(job["path"]) + ("&" if "?" in str(job["path"]) else "?") + "X-Plex-Container-Start=%d&X-Plex-Container-Size=%d" % [job["offset"], PAGE_SIZE]
	var reply := await _store_cached_metadata(path, str(job["source"]), bool(state["background"]))
	_inventory_inflight -= 1
	stage["active"] -= 1
	if not _inventory_current(state) or stage["failed"]:
		return
	var now := Time.get_ticks_msec()
	var status := int(reply[2]) if reply.size() > 2 else 0
	if not reply[0]:
		var result := int(reply[3]) if reply.size() > 3 else HTTPRequest.RESULT_SUCCESS
		var retryable := bool(_poster_http_failure(result, status)["retryable"])
		if retryable:
			_inventory_feedback(state, now - started, true, now)
			job["attempts"] += 1
			var retry_after := int(reply[4]) if reply.size() > 4 else 0
			if int(job["attempts"]) < INVENTORY_ATTEMPTS and retry_after <= 10:
				# Wait before issuing any more pages against a busy server.
				state["resume_at"] = maxi(int(state["resume_at"]), now + maxi(retry_after * 1000, 500 * int(job["attempts"])))
				stage["queue"].append(job)
				return
		stage["failed"] = true
		return
	if not reply[1] is Dictionary or not reply[1].get("MediaContainer") is Dictionary:
		stage["failed"] = true
		return
	var container: Dictionary = reply[1]["MediaContainer"]
	var batch = container.get("Metadata", [])
	if not batch is Array:
		stage["failed"] = true
		return
	# Cached pages have no HTTP status and do not justify higher concurrency.
	if status >= 200 and status < 300:
		_inventory_feedback(state, now - started, false, now)
	job["attempts"] = 0
	job["items"].append_array(batch)
	if stage["preview"] and not state["preview_sent"] and not batch.is_empty():
		state["preview_sent"] = true
		var preview: Array = []
		for item in batch:
			if item is Dictionary:
				var copy: Dictionary = item.duplicate()
				copy["_library_type"] = str(job["data"].get("type", ""))
				preview.append(copy)
		store_inventory_preview.emit(preview)
	job["offset"] += batch.size()
	var total := int(container.get("totalSize", -1))
	if not batch.is_empty() and (int(job["offset"]) < total or (total < 0 and batch.size() >= PAGE_SIZE)):
		stage["queue"].append(job)
	else:
		stage["done"] += 1

func _load_inventory_stage(state: Dictionary, jobs: Array, label: String, preview: bool = false) -> bool:
	if jobs.is_empty():
		return _inventory_current(state)
	var stage := {"queue": jobs.duplicate(), "active": 0, "done": 0, "failed": false, "preview": preview}
	var index := 0
	var previous := ""
	while _inventory_current(state) and not stage["failed"]:
		var paused := Time.get_ticks_msec() < int(state["resume_at"])
		var progress := "%s… %d/%d • %d/%d workers" % [label, stage["done"], jobs.size(), stage["active"], state["limit"]]
		if paused:
			progress += " • Waiting to retry"
		if not state["background"] and progress != previous:
			previous = progress
			store_inventory_progress.emit(progress)
		# Limit even cache hits per frame. Never wait on a single slow page to
		# schedule unrelated pages, but keep each endpoint's offsets sequential.
		for slot in range(8):
			if state["background"] and background_inventory_paused:
				break
			if not _inventory_current(state) or stage["failed"] or index >= stage["queue"].size() or _inventory_inflight >= int(state["limit"]) or Time.get_ticks_msec() < int(state["resume_at"]):
				break
			var job: Dictionary = stage["queue"][index]
			index += 1
			_inventory_page(state, stage, job)
		if index == stage["queue"].size() and int(stage["active"]) == 0:
			break
		# Drop processed queue references without shifting on every page.
		if index >= 256:
			stage["queue"] = stage["queue"].slice(index)
			index = 0
		await get_tree().process_frame
	if not _inventory_current(state):
		return false
	if stage["failed"]:
		if state["background"]:
			background_inventory_failed.emit()
		else:
			store_inventory_error.emit("Could not finish %s. Check the Plex server connection and retry." % label.to_lower())
		return false
	return true

func load_store_inventory(libraries: Array, background: bool = false) -> void:
	inventory_generation += 1
	var state := {"run": generation, "id": inventory_generation, "limit": INVENTORY_START,
		"good": 0, "slow": 0, "hold": 0, "reduce_after": 0, "resume_at": 0, "preview_sent": false,
		"background": background, "ceiling": BACKGROUND_INVENTORY_MAX if background else INVENTORY_MAX}
	var library_jobs: Array = []
	var collection_lists: Array = []
	var audio_tracks: Array = []
	for library in libraries:
		if not library is Dictionary or not valid_media_key(str(library.get("key", ""))):
			continue
		var key := str(library["key"])
		var prefix := "/library/sections/" + native_key(key)
		if str(library.get("type", "")) == "artist":
			if str(library.get("mode", "")) not in ["music", "audiobook"]:
				continue
			library_jobs.append(_inventory_job(key, prefix + "/all?type=9", library))
			audio_tracks.append(_inventory_job(key, prefix + "/all?type=10", library))
		else:
			library_jobs.append(_inventory_job(key, prefix + "/all", library))
		if str(library.get("type", "")) == "movie":
			collection_lists.append(_inventory_job(key, prefix + "/collections", library))
	if not await _load_inventory_stage(state, library_jobs, "Loading library titles", not background):
		return
	var inventory: Array = []
	var show_jobs: Array = []
	for job in library_jobs:
		var library_type := str(job["data"].get("mode", job["data"].get("type", "")))
		for item in job["items"]:
			if not item is Dictionary:
				continue
			if library_type in ["music", "audiobook"] and str(item.get("type", "")) != "album":
				continue
			item["_library_type"] = library_type
			inventory.append(item)
			var key := str(item.get("ratingKey", ""))
			if library_type == "show" and valid_media_key(key):
				show_jobs.append(_inventory_job(key, "/library/metadata/" + native_key(key) + "/children"))
	if not await _load_inventory_stage(state, collection_lists + show_jobs + audio_tracks, "Loading collections, seasons and audio tracks"):
		return
	var collection_jobs: Array = []
	var season_jobs: Array = []
	for list_job in collection_lists:
		for collection in list_job["items"]:
			if not collection is Dictionary or not valid_media_key(str(collection.get("ratingKey", ""))):
				continue
			var key := str(collection["ratingKey"])
			collection_jobs.append(_inventory_job(key, "/library/collections/" + native_key(key) + "/items", collection))
	for show_job in show_jobs:
		for season in show_job["items"]:
			if not season is Dictionary or str(season.get("type", "")) != "season" or not valid_media_key(str(season.get("ratingKey", ""))):
				continue
			var key := str(season["ratingKey"])
			var job := _inventory_job(key, "/library/metadata/" + native_key(key) + "/children")
			season_jobs.append(job)
			show_job.get_or_add("seasons", []).append(job)
	if not await _load_inventory_stage(state, collection_jobs + season_jobs, "Loading collection titles and TV episodes"):
		return
	var collections: Array = []
	for job in collection_jobs:
		if not job["items"].is_empty():
			var collection: Dictionary = job["data"]
			collections.append({"title": str(collection.get("title", "Collection")), "items": job["items"], "thumb": collection.get("thumb", ""), "art": collection.get("art", "")})
	var tv_artwork: Array = []
	for show_job in show_jobs:
		tv_artwork.append_array(show_job["items"].filter(func(item): return item is Dictionary))
		for season_job in show_job.get("seasons", []):
			tv_artwork.append_array(season_job["items"].filter(func(item): return item is Dictionary))
	# Store child metadata for offline chapter lists and exact per-track progress.
	var album_keys := {}
	for item in inventory:
		if str(item.get("type", "")) == "album":
			album_keys[str(item.get("ratingKey", ""))] = true
	for job in audio_tracks:
		for item in job["items"]:
			if item is Dictionary and str(item.get("type", "")) == "track" and album_keys.has(str(item.get("parentRatingKey", ""))):
				item["_library_type"] = str(job["data"]["mode"])
				tv_artwork.append(item)
	if background:
		background_inventory_ready.emit(inventory, collections, tv_artwork)
	else:
		store_inventory_ready.emit(inventory, collections, tv_artwork)

func _snapshot_path(libraries: Array) -> String:
	if cache.scope.is_empty() or libraries.is_empty():
		return ""
	for library in libraries:
		if not valid_media_key(str(library.get("key", ""))):
			return ""
	# One saved selection per account/server scope. The library fingerprint
	# inside the file prevents displaying a different selection's titles.
	return cache.directory + "/" + cache.scope + "_inventory.cache"

func _snapshot_signature(libraries: Array) -> String:
	var keys: Array[String] = []
	for library in libraries:
		var key := str(library["key"])
		# Preserve old movie/TV snapshot fingerprints while isolating audio modes.
		if str(library.get("type", "")) == "artist":
			key += ":" + str(library.get("mode", ""))
		keys.append(key)
	keys.sort()
	return JSON.stringify(keys).sha256_text()

func load_inventory_snapshot(libraries: Array) -> Array:
	var path := _snapshot_path(libraries)
	if path.is_empty() or not FileAccess.file_exists(path):
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > SNAPSHOT_MAX_BYTES:
		return []
	var raw := file.get_buffer(file.get_length()).decompress_dynamic(SNAPSHOT_MAX_BYTES, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		return []
	var snapshot = bytes_to_var(raw)
	if not snapshot is Array or snapshot.size() != 4 or snapshot[0] != _snapshot_signature(libraries):
		return []
	for index in range(1, 4):
		if not snapshot[index] is Array:
			return []
	return snapshot.slice(1)

func save_inventory_snapshot(libraries: Array, items: Array, collections: Array, tv: Array) -> void:
	var path := _snapshot_path(libraries)
	if path.is_empty():
		return
	if items.is_empty():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return
	var raw := var_to_bytes([_snapshot_signature(libraries), items, collections, tv])
	if raw.size() > SNAPSHOT_MAX_BYTES:
		return
	var compressed := raw.compress(FileAccess.COMPRESSION_GZIP)
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if not file:
		return
	file.store_buffer(compressed)
	var result := file.get_error()
	file.close()
	if result != OK or DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)

func load_store_children(key: String, title: String) -> void:
	browse_generation += 1
	var request_id := browse_generation
	var run := generation
	if server_url.is_empty() or not valid_media_key(key):
		browse_error.emit("This TV title is unavailable.")
		return
	var items: Array = []
	var offset := 0
	while true:
		var path := "/library/metadata/" + native_key(key) + "/children?X-Plex-Container-Start=" + str(offset) + "&X-Plex-Container-Size=" + str(PAGE_SIZE)
		var reply := await _cached_metadata(path, source_id(key))
		if run != generation or request_id != browse_generation:
			return
		if not reply[0] or not reply[1] is Dictionary or not reply[1].get("MediaContainer") is Dictionary:
			browse_error.emit("Could not load seasons or episodes. Check the connection and retry.")
			return
		var container: Dictionary = reply[1]["MediaContainer"]
		var batch = container.get("Metadata", [])
		if not batch is Array:
			browse_error.emit("Plex returned invalid TV metadata.")
			return
		items.append_array(batch)
		offset += batch.size()
		var total := int(container.get("totalSize", -1))
		if batch.is_empty() or (total >= 0 and offset >= total) or (total < 0 and batch.size() < PAGE_SIZE):
			break
	store_children_ready.emit(items, title)

func _page_sort_query(children: bool, sort_key: String) -> String:
	if not children and sort_key in ["addedAt:desc", "originallyAvailableAt:desc"]:
		return "&sort=" + sort_key.uri_encode()
	return ""

func load_page(key: String, offset: int, children: bool = false, sort_key: String = "") -> void:
	browse_generation += 1
	var request_id := browse_generation
	var run := generation
	if server_url.is_empty() or not valid_media_key(key) or offset < 0:
		browse_error.emit("Library is unavailable. Reconnect Plex.")
		return
	var path := ("/library/metadata/" + native_key(key) + "/children") if children else ("/library/sections/" + native_key(key) + "/all")
	var sort_query := _page_sort_query(children, sort_key)
	var url := server_url + path + "?X-Plex-Container-Start=" + str(offset) + "&X-Plex-Container-Size=" + str(PAGE_SIZE) + sort_query
	var reply := await _cached_metadata(url.trim_prefix(server_url), source_id(key))
	if run != generation or request_id != browse_generation:
		return
	if not reply[0] or not reply[1] is Dictionary or not reply[1].get("MediaContainer") is Dictionary:
		browse_error.emit("Could not load titles. Check the server connection and retry.")
		return
	var container: Dictionary = reply[1]["MediaContainer"]
	var items = container.get("Metadata", [])
	if not items is Array:
		browse_error.emit("The server returned an invalid library response.")
		return
	var total := int(container.get("totalSize", -1))
	page_ready.emit(items, offset, total)

func cancel_poster() -> void:
	poster_generation += 1
	pending_poster.clear()
	if is_instance_valid(poster_request):
		poster_request.cancel_request()
		poster_request.queue_free()
		poster_request = null

var artwork_profiles: Dictionary = {}

func _poster_http_failure(result: int, status: int) -> Dictionary:
	if result == HTTPRequest.RESULT_TIMEOUT:
		return {"kind": "Request timeout", "retryable": true, "pressure": true}
	if result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
		return {"kind": "Response too large", "retryable": false, "pressure": false}
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"kind": "Network/HTTP error %d" % result, "retryable": true, "pressure": true}
	var transient := status == 408 or status == 429 or status >= 500
	return {"kind": "HTTP %d" % status, "retryable": transient, "pressure": transient}

func _fail_poster(request_id: int, kind: String, retryable: bool, pressure: bool = false) -> void:
	last_poster_failure = {"kind": kind, "retryable": retryable, "pressure": pressure}
	poster_failed.emit(request_id)

# Quest cover widths are actual source request widths, not longest-edge limits.
static func quest_poster_key(path: String, width: int) -> String:
	return "quest-cover-v1:%d:%s" % [width, path]

func _quest_cached_fallback(path: String, width: int) -> Dictionary:
	for fallback in [1024, 768, 512, 0]:
		if fallback == width:
			continue
		var key := quest_poster_key(path, fallback) if fallback > 0 else path
		var bytes := cache.get_entry(key, "poster", 2147483647)
		if not bytes.is_empty():
			return {"key": key, "bytes": bytes}
	return {}

func load_poster(path: String, request_id: int, requested_width: int = 0) -> void:
	cancel_poster()
	last_poster_failure.clear()
	last_poster_from_cache = false
	var raw_path := path
	var source := ""
	if path.begins_with("/source/"):
		source = path.get_slice("/", 2)
		raw_path = path.trim_prefix("/source/" + source)
	var route := _source_route(source)
	if not raw_path.begins_with("/library/metadata/") or ".." in raw_path or "\r" in raw_path or "\n" in raw_path:
		_fail_poster(request_id, "Invalid artwork request", false)
		return
	var run := generation
	var poster_run := poster_generation
	var profile := str(artwork_profiles.get(path, "cover"))
	var is_cover := profile not in ["background", "episode"] and (artwork_profiles.has(path) or "/art" not in path)
	var width := clampi(requested_width if requested_width > 0 else 512, 512, 1024) if quest_artwork and is_cover else 0
	var cache_key := quest_poster_key(path, width) if width > 0 else path
	var cached := cache.get_entry(cache_key, "poster", 2147483647)
	# Offline sessions keep working with existing cache files or a lower tier.
	if cached.is_empty() and width > 0 and (offline or route.is_empty() or str(route.get("uri", "")).is_empty()):
		var fallback := _quest_cached_fallback(path, width)
		if not fallback.is_empty():
			cache_key = fallback["key"]
			cached = fallback["bytes"]
	if not cached.is_empty():
		last_poster_from_cache = true
		_decode_poster_async(cached, cache_key, request_id, run, poster_run, false, width * 3 / 2 if width > 0 else 600)
		return
	if offline or route.is_empty() or str(route.get("uri", "")).is_empty():
		_fail_poster(request_id, "Artwork not cached", false)
		return
	var req := HTTPRequest.new()
	req.use_threads = true
	poster_request = req
	req.timeout = http_timeout
	req.max_redirects = 0
	req.body_size_limit = 8388608
	add_child(req)
	var dimensions := Vector2i(400, 600)
	if profile == "background" or (not artwork_profiles.has(path) and "/art" in path):
		dimensions = Vector2i(1280, 720)
	elif profile == "episode":
		dimensions = Vector2i(320, 180)
	var quality_scale := 0.65 if artwork_quality == "compact" else (1.25 if artwork_quality == "high" else 1.0)
	dimensions = Vector2i(width, width * 3 / 2) if width > 0 else Vector2i(Vector2(dimensions) * quality_scale)
	var resized_path := "/photo/:/transcode?width=%d&height=%d&minSize=0&upscale=0&url=%s" % [dimensions.x, dimensions.y, raw_path.uri_encode()]
	var error := req.request(str(route["uri"]) + resized_path, _headers(str(route["token"])), HTTPClient.METHOD_GET)
	if error != OK:
		cancel_poster()
		_fail_poster(request_id, "Request start error %d" % error, true, true)
		return
	var result: Array = await req.request_completed
	if not is_instance_valid(req) or req != poster_request or run != generation:
		return
	transfer_bytes += (result[3] as PackedByteArray).size()
	poster_request = null
	req.queue_free()
	if result[0] != HTTPRequest.RESULT_SUCCESS or result[1] < 200 or result[1] >= 300:
		if width > 0:
			var fallback := _quest_cached_fallback(path, width)
			if not fallback.is_empty():
				last_poster_from_cache = true
				_decode_poster_async(fallback["bytes"], fallback["key"], request_id, run, poster_run, false, width * 3 / 2)
				return
		var failure := _poster_http_failure(int(result[0]), int(result[1]))
		_fail_poster(request_id, failure["kind"], failure["retryable"], failure["pressure"])
		return
	var bytes: PackedByteArray = result[3]
	_decode_poster_async(bytes, cache_key, request_id, run, poster_run, true, width * 3 / 2 if width > 0 else 600)

func _decode_poster_async(bytes: PackedByteArray, path: String, request_id: int, run: int, poster_run: int, persist: bool = true, max_edge: int = 600) -> void:
	if decode_active:
		pending_poster = {"bytes": bytes, "path": path, "request_id": request_id, "run": run, "poster_run": poster_run, "persist": persist, "max_edge": max_edge}
		return
	decode_active = true
	var thread := Thread.new()
	decode_thread = thread
	var result := thread.start(_decode_poster.bind(bytes, path, request_id, run, poster_run, thread, persist, max_edge))
	if result != OK:
		decode_active = false
		decode_thread = null
		_fail_poster(request_id, "Image decoder start error %d" % result, true)

func _decode_poster(bytes: PackedByteArray, path: String, request_id: int, run: int, poster_run: int, thread: Thread, persist: bool, max_edge: int) -> void:
	var image := Image.new()
	var decoded := image.load_png_from_buffer(bytes) if bytes.size() >= 8 and bytes[0] == 137 and bytes[1] == 80 else image.load_jpg_from_buffer(bytes)
	if decoded == OK and image.get_width() <= 4096 and image.get_height() <= 4096:
		var largest := maxi(image.get_width(), image.get_height())
		if largest > max_edge:
			var scale_factor := float(max_edge) / largest
			image.resize(maxi(1, int(image.get_width() * scale_factor)), maxi(1, int(image.get_height() * scale_factor)), Image.INTERPOLATE_BILINEAR)
		_finish_poster.call_deferred(request_id, run, poster_run, image, bytes, path, thread, persist)
	else:
		_finish_poster.call_deferred(request_id, run, poster_run, null, bytes, path, thread, persist)

func _finish_poster(request_id: int, run: int, poster_run: int, image: Image, bytes: PackedByteArray, path: String, thread: Thread, persist: bool) -> void:
	if thread.is_started():
		thread.wait_to_finish()
	decode_thread = null
	decode_active = false
	if run == generation and poster_run == poster_generation:
		if image != null:
			if persist and not cache.put_entry(path, "poster", bytes):
				_fail_poster(request_id, "Cache write failed", false)
			else:
				poster_ready.emit(request_id, image)
		else:
			cache.remove_entry(path, "poster")
			_fail_poster(request_id, "Image decode failed", true)
	if not pending_poster.is_empty():
		var next := pending_poster.duplicate()
		pending_poster.clear()
		if next["run"] == generation and next["poster_run"] == poster_generation:
			_decode_poster_async(next["bytes"], next["path"], next["request_id"], next["run"], next["poster_run"], next["persist"], next["max_edge"])

func _exit_tree() -> void:
	cancel_poster()
	if is_instance_valid(decode_thread) and decode_thread.is_started():
		decode_thread.wait_to_finish()

func refresh_cache() -> void:
	invalidate_browse()
	cancel_poster()
	cache.clear_scope()

func _cached_metadata(path: String, source: String = "") -> Array:
	var cache_key := "v2:" + source + (":" if not source.is_empty() else "") + path
	var cached := cache.get_entry(cache_key, "metadata", 300)
	if not cached.is_empty():
		var saved = JSON.parse_string(cached.get_string_from_utf8())
		if saved is Dictionary and saved.get("MediaContainer") is Dictionary:
			return [true, saved]
	var run := generation
	var request_id := browse_generation
	var route := _source_route(source)
	if route.is_empty():
		return [false, null, 0]
	var reply := await _request(str(route["uri"]) + path, HTTPClient.METHOD_GET, str(route["token"]))
	if run != generation or request_id != browse_generation:
		return [false, null]
	if reply[0] and reply[1] is Dictionary and reply[1].get("MediaContainer") is Dictionary:
		var sanitized := _qualified_metadata(_sanitize_container(reply[1]["MediaContainer"]), source)
		cache.put_entry(cache_key, "metadata", JSON.stringify({"MediaContainer": sanitized}).to_utf8_buffer())
		return [true, {"MediaContainer": sanitized}]
	return reply

func _sanitize_container(source: Dictionary) -> Dictionary:
	var clean := {}
	for key in ["size", "totalSize", "offset"]:
		if source.has(key):
			clean[key] = source[key]
	for collection in ["Directory", "Metadata"]:
		if not source.get(collection) is Array:
			continue
		var items: Array = []
		for item in source[collection]:
			if not item is Dictionary:
				continue
			var filtered := {}
			for key in ["key", "title", "type", "ratingKey", "year", "summary", "tagline", "thumb", "art", "rating", "audienceRating", "contentRating", "duration", "parentRatingKey", "grandparentRatingKey", "index", "parentIndex", "parentTitle", "grandparentTitle", "addedAt", "originallyAvailableAt", "viewOffset", "viewCount", "lastViewedAt"]:
				if item.has(key):
					filtered[key] = str(item[key]).split("?")[0] if key in ["thumb", "art"] else item[key]
			var genres: Array = []
			if item.get("Genre") is Array:
				for genre in item["Genre"]:
					if genre is Dictionary and genre.has("tag"):
						genres.append({"tag": str(genre["tag"])})
			filtered["Genre"] = genres
			items.append(filtered)
		clean[collection] = items
	return clean
