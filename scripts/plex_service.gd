extends Node
## Phase 2A. Credentials are deliberately kept in memory only.
signal message(text: String)
signal pin_ready(code: String)
signal servers_ready(servers: Array)
signal connected(name: String)
signal libraries_ready(items: Array)
signal page_ready(items: Array, offset: int, total: int)
signal browse_error(text: String)
signal poster_ready(request_id: int, image: Image)
var client_id := ""
var token := ""
var servers: Array = []
var generation := 0
var browse_generation := 0
var server_url := ""
var server_token := ""
var poster_request: HTTPRequest
const PAGE_SIZE := 20

func _ready() -> void:
	var file := FileAccess.open("user://plex_client_id.txt", FileAccess.READ)
	if file:
		client_id = file.get_as_text().strip_edges()
	if client_id.length() != 32:
		client_id = Crypto.new().generate_random_bytes(16).hex_encode()
		file = FileAccess.open("user://plex_client_id.txt", FileAccess.WRITE)
		if file:
			file.store_string(client_id)

func cancel() -> void:
	generation += 1
	token = ""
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

func _request(url: String, method: HTTPClient.Method, auth: String = "") -> Array:
	var req := HTTPRequest.new()
	req.timeout = 10.0
	req.max_redirects = 0
	add_child(req)
	var err := req.request(url, _headers(auth), method)
	if err != OK:
		req.queue_free()
		return [false, null]
	var result: Array = await req.request_completed
	req.queue_free()
	if result[0] != HTTPRequest.RESULT_SUCCESS or result[1] < 200 or result[1] >= 300:
		return [false, null]
	return [true, JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())]

func start() -> void:
	cancel()
	var run := generation
	message.emit("Requesting a Plex PIN…")
	if "--smoke-test" in OS.get_cmdline_user_args():
		return
	var reply := await _request("https://plex.tv/api/v2/pins", HTTPClient.METHOD_POST)
	if run != generation:
		return
	if not reply[0] or not reply[1] is Dictionary or not reply[1].has("id") or not reply[1].has("code"):
		message.emit("Could not obtain a PIN. Check your network and retry.")
		return
	var pin: Dictionary = reply[1]
	pin_ready.emit(str(pin["code"]))
	var seconds: int = clampi(int(pin.get("expiresIn", 300)), 1, 900)
	var end := Time.get_ticks_msec() + seconds * 1000
	while Time.get_ticks_msec() < end:
		await get_tree().create_timer(2.0).timeout
		if run != generation:
			return
		reply = await _request("https://plex.tv/api/v2/pins/" + str(pin["id"]), HTTPClient.METHOD_GET)
		if run != generation:
			return
		if not reply[0] or not reply[1] is Dictionary:
			message.emit("Authorization check failed. Check your network and retry.")
			return
		var value = reply[1].get("authToken")
		if value is String and not value.is_empty():
			token = value
			await discover(run)
			return
	message.emit("PIN expired. Select Connect Plex to retry.")

func discover(run: int) -> void:
	message.emit("Finding Plex servers…")
	var reply := await _request("https://plex.tv/api/v2/resources?includeHttps=1&includeRelay=1", HTTPClient.METHOD_GET, token)
	if run != generation:
		return
	if not reply[0] or not reply[1] is Array:
		message.emit("Could not discover servers. Check your connection and retry.")
		return
	servers.clear()
	for resource in reply[1]:
		if not resource is Dictionary or not "server" in str(resource.get("provides", "")).split(","):
			continue
		var candidates: Array = []
		for connection in resource.get("connections", []):
			if connection is Dictionary and str(connection.get("uri", "")).begins_with("https://"):
				candidates.append(connection)
		candidates.sort_custom(func(a, b): return _rank(a) < _rank(b))
		servers.append({"name": str(resource.get("name", "Plex server")), "token": str(resource.get("accessToken", "")), "connections": candidates})
	if servers.is_empty():
		message.emit("No Plex servers found. Connect Plex to retry.")
	else:
		servers_ready.emit(servers)

func _rank(connection: Dictionary) -> int:
	if bool(connection.get("relay", false)):
		return 2
	return 0 if bool(connection.get("local", false)) else 1

func select_server(index: int) -> void:
	if index < 0 or index >= servers.size():
		return
	var run := generation
	var server: Dictionary = servers[index]
	message.emit("Testing secure connections to " + server["name"] + "…")
	for connection in server["connections"]:
		var reply := await _request(str(connection["uri"]).trim_suffix("/") + "/", HTTPClient.METHOD_GET, server["token"])
		if run != generation:
			return
		if reply[0]:
			server_url = str(connection["uri"]).trim_suffix("/")
			server_token = str(server["token"])
			connected.emit(server["name"])
			return
	message.emit("No secure connection succeeded. Check server and network, then retry.")

func invalidate_browse() -> void:
	browse_generation += 1

func load_libraries() -> void:
	browse_generation += 1
	var request_id := browse_generation
	var run := generation
	if server_url.is_empty():
		browse_error.emit("No server is connected. Reconnect Plex.")
		return
	var reply := await _request(server_url + "/library/sections", HTTPClient.METHOD_GET, server_token)
	if run != generation or request_id != browse_generation:
		return
	if not reply[0] or not reply[1] is Dictionary or not reply[1].get("MediaContainer") is Dictionary:
		browse_error.emit("Could not load libraries. Check the server connection and retry.")
		return
	var result: Array = []
	var directories = reply[1]["MediaContainer"].get("Directory", [])
	if directories is Array:
		for item in directories:
			if item is Dictionary and str(item.get("type", "")) in ["movie", "show"] and str(item.get("key", "")).is_valid_int():
				result.append({"key": str(item["key"]), "title": str(item.get("title", "Library")), "type": str(item["type"])})
	libraries_ready.emit(result)

func load_page(key: String, offset: int, children: bool = false) -> void:
	browse_generation += 1
	var request_id := browse_generation
	var run := generation
	if server_url.is_empty() or not key.is_valid_int() or offset < 0:
		browse_error.emit("Library is unavailable. Reconnect Plex.")
		return
	var path := ("/library/metadata/" + key + "/children") if children else ("/library/sections/" + key + "/all")
	var url := server_url + path + "?X-Plex-Container-Start=" + str(offset) + "&X-Plex-Container-Size=" + str(PAGE_SIZE)
	var reply := await _request(url, HTTPClient.METHOD_GET, server_token)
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
	if is_instance_valid(poster_request):
		poster_request.cancel_request()
		poster_request.queue_free()
		poster_request = null

func load_poster(path: String, request_id: int) -> void:
	cancel_poster()
	if server_url.is_empty() or not path.begins_with("/library/metadata/") or ".." in path or "\r" in path or "\n" in path:
		return
	var run := generation
	var req := HTTPRequest.new()
	poster_request = req
	req.timeout = 10.0
	req.max_redirects = 0
	req.body_size_limit = 5242880
	add_child(req)
	var error := req.request(server_url + path, _headers(server_token), HTTPClient.METHOD_GET)
	if error != OK:
		cancel_poster()
		return
	var result: Array = await req.request_completed
	if not is_instance_valid(req) or req != poster_request or run != generation:
		return
	poster_request = null
	req.queue_free()
	if result[0] != HTTPRequest.RESULT_SUCCESS or result[1] < 200 or result[1] >= 300:
		return
	var bytes: PackedByteArray = result[3]
	var image := Image.new()
	var decoded := image.load_jpg_from_buffer(bytes)
	if decoded != OK:
		decoded = image.load_png_from_buffer(bytes)
	if decoded != OK or image.get_width() > 4096 or image.get_height() > 4096:
		return
	if image.get_width() > 600:
		image.resize(600, maxi(1, int(600.0 * image.get_height() / image.get_width())), Image.INTERPOLATE_BILINEAR)
	poster_ready.emit(request_id, image)
