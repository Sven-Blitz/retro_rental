extends Node
## Development adapter for Jellyfin and Emby. The live UI still uses Plex.
## One instance belongs to one server/account. It does not persist credentials.

const PAGE_SIZE := 80
const MAX_BODY_BYTES := 4 * 1024 * 1024
const ITEM_KINDS := {
	"movie": "movie", "series": "show", "season": "season", "episode": "episode",
}
const ALLOWED_VIEWS := ["movies", "tvshows", "mixed", ""]

var _provider := ""
var _origin := ""
var _user_id := ""
var _token := ""
var _device_id := ""
var _generation := 0
var _requests: Array[HTTPRequest] = []


func configure(provider: String, address: String, device_id: String) -> bool:
	reset()
	_provider = ""
	_origin = ""
	_device_id = ""
	if provider not in ["jellyfin", "emby"] or not _safe_id(device_id):
		return false
	var cleaned := clean_base_url(address)
	if cleaned.is_empty():
		return false
	_provider = provider
	_origin = cleaned
	_device_id = device_id
	return true


func reset() -> void:
	_generation += 1
	_user_id = ""
	_token = ""
	var pending := _requests.duplicate()
	_requests.clear()
	for http: HTTPRequest in pending:
		if is_instance_valid(http):
			# Complete the awaiting request with a safe, stale response on cancel.
			http.cancel_request()
			http.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())


static func clean_base_url(address: String) -> String:
	var url := address.strip_edges().trim_suffix("/")
	var pattern := RegEx.new()
	pattern.compile("^https://(\\[[0-9A-Fa-f:]+\\]|[a-zA-Z0-9.-]+)(?::([0-9]{1,5}))?((?:/[A-Za-z0-9._~-]+)*)$")
	var result := pattern.search(url)
	if result == null:
		return ""
	var port := result.get_string(2)
	if not port.is_empty() and (port.to_int() < 1 or port.to_int() > 65535):
		return ""
	for part in result.get_string(3).split("/", false):
		if part in [".", ".."]:
			return ""
	return url


static func _safe_id(value: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^[A-Za-z0-9_-]{1,160}$")
	return pattern.search(value) != null


func sign_in(username: String, password: String) -> Dictionary:
	reset()
	if _origin.is_empty() or username.strip_edges().is_empty():
		return _failure("configuration")
	var run := _generation
	var body := JSON.stringify({"Username": username, "Pw": password})
	var response := await _request_json("/Users/AuthenticateByName", HTTPClient.METHOD_POST, body)
	if run != _generation:
		return _failure("cancelled")
	if not response["ok"]:
		return response
	var data: Dictionary = response["data"]
	var user = data.get("User")
	var token := _string(data.get("AccessToken"))
	if not (user is Dictionary) or not _safe_id(token):
		return _failure("invalid_response")
	var id := _string(user.get("Id"))
	if not _safe_id(id):
		return _failure("invalid_response")
	_user_id = id
	_token = token
	return {"ok": true, "user_id": id, "display_name": _string(user.get("Name"))}


func load_libraries() -> Dictionary:
	if _token.is_empty():
		return _failure("sign_in_required")
	var path := "/UserViews?UserId=%s" % _user_id if _provider == "jellyfin" else "/Users/%s/Views" % _user_id
	var response := await _request_json(path)
	if not response["ok"]:
		return response
	var raw = (response["data"] as Dictionary).get("Items")
	if not (raw is Array):
		return _failure("invalid_response")
	var items: Array[Dictionary] = []
	for row in raw:
		if not (row is Dictionary):
			continue
		var id := _string(row.get("Id"))
		var name := _string(row.get("Name"))
		var kind := _string(row.get("CollectionType")).to_lower()
		if not _safe_id(id) or name.is_empty() or kind not in ALLOWED_VIEWS:
			continue
		items.append({"key": id, "title": name, "kind": kind})
	return {"ok": true, "items": items}


func load_items(parent: String, offset: int = 0, include: String = "Movie,Series", recursive: bool = true) -> Dictionary:
	if _token.is_empty():
		return _failure("sign_in_required")
	if not _safe_id(parent) or offset < 0 or include not in ["Movie,Series", "Season", "Episode"]:
		return _failure("bad_request")
	var route := "/Items?UserId=%s&" % _user_id if _provider == "jellyfin" else "/Users/%s/Items?" % _user_id
	var path := route + "ParentId=%s&Recursive=%s&IncludeItemTypes=%s&StartIndex=%d&Limit=%d&Fields=Overview,Genres&EnableTotalRecordCount=true" % [
		parent, "true" if recursive else "false", include, offset, PAGE_SIZE,
	]
	var response := await _request_json(path)
	if not response["ok"]:
		return response
	return normalize_items(response["data"])


static func normalize_items(data: Dictionary) -> Dictionary:
	var rows = data.get("Items")
	if not (rows is Array):
		return _failure("invalid_response")
	var items: Array[Dictionary] = []
	for row in rows:
		if not (row is Dictionary):
			continue
		var id := _string(row.get("Id"))
		var title := _string(row.get("Name"))
		var kind := _string(row.get("Type")).to_lower()
		if not _safe_id(id) or title.is_empty() or not ITEM_KINDS.has(kind):
			continue
		var year = row.get("ProductionYear", 0)
		var genres: Array[Dictionary] = []
		var raw_genres = row.get("Genres", [])
		if raw_genres is Array:
			for value in raw_genres:
				if value is String and not value.is_empty():
					genres.append({"tag": value})
		var images = row.get("ImageTags", {})
		# A relative, same-server artwork endpoint. Never copy remote URLs into
		# the store or place the user's token in a cache key.
		var cover := "/Items/%s/Images/Primary" % id if images is Dictionary and not _string(images.get("Primary")).is_empty() else ""
		items.append({
			"ratingKey": id, "title": title, "type": ITEM_KINDS[kind],
			"summary": _string(row.get("Overview")),
			"year": int(year) if year is int or year is float else 0,
			"Genre": genres, "thumb": cover,
		})
	var total = data.get("TotalRecordCount", -1)
	# Keep raw rows consumed separately so filtering does not affect paging.
	return {"ok": true, "items": items, "received": rows.size(), "total": int(total) if total is int or total is float else -1}


func _headers() -> PackedStringArray:
	var scheme := "MediaBrowser" if _provider == "jellyfin" else "Emby"
	var auth := '%s Client="Retro Rental", Device="Android", DeviceId="%s", Version="0.4"' % [scheme, _device_id]
	var headers := PackedStringArray(["Accept: application/json", "Content-Type: application/json"])
	if _provider == "jellyfin":
		if not _token.is_empty():
			auth += ', Token="%s"' % _token
		headers.append("Authorization: " + auth)
	else:
		if not _user_id.is_empty():
			auth += ', UserId="%s"' % _user_id
		headers.append("X-Emby-Authorization: " + auth)
		if not _token.is_empty():
			headers.append("X-Emby-Token: " + _token)
	return headers


func _request_json(path: String, method: HTTPClient.Method = HTTPClient.METHOD_GET, payload: String = "") -> Dictionary:
	if not is_inside_tree() or _origin.is_empty() or not path.begins_with("/") or path.begins_with("//"):
		return _failure("configuration")
	var run := _generation
	var http := HTTPRequest.new()
	http.timeout = 10.0
	# Do not forward credentials to redirect targets, including HTTPS -> HTTP.
	http.max_redirects = 0
	http.body_size_limit = MAX_BODY_BYTES
	add_child(http)
	_requests.append(http)
	var err := http.request(_origin + path, _headers(), method, payload)
	if err != OK:
		_requests.erase(http)
		http.queue_free()
		return _failure("connection")
	var reply: Array = await http.request_completed
	_requests.erase(http)
	http.queue_free()
	if run != _generation:
		return _failure("cancelled")
	if reply[0] != HTTPRequest.RESULT_SUCCESS:
		return _failure("connection")
	var status := int(reply[1])
	if status in [401, 403]:
		return _failure("authentication")
	if status < 200 or status >= 300:
		return _failure("http_error")
	var bytes: PackedByteArray = reply[3]
	var decoded = JSON.parse_string(bytes.get_string_from_utf8())
	if not decoded is Dictionary:
		return _failure("invalid_response")
	return {"ok": true, "data": decoded}


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}


static func _string(value: Variant) -> String:
	return value.strip_edges() if value is String else ""


func _exit_tree() -> void:
	reset()


func account_scope() -> String:
	if _user_id.is_empty():
		return ""
	return (_provider + ":" + _origin + ":" + _user_id).sha256_text()


func play_direct(item: Dictionary) -> bool:
	if _token.is_empty() or not OS.has_feature("android") or not Engine.has_singleton("RetroRentalVault"):
		return false
	var id := _string(item.get("ratingKey"))
	var kind := _string(item.get("type"))
	if not _safe_id(id) or kind not in ["movie", "episode"]:
		return false
	var bridge = Engine.get_singleton("RetroRentalVault")
	if bridge == null or not bridge.has_method("playProviderMedia"):
		return false
	# The native bridge owns request headers, URI construction, and redirects.
	var payload := JSON.stringify({"item_id": id, "title": _string(item.get("title")), "resume_mode": "restart"})
	return bool(bridge.playProviderMedia(_provider, _origin, _token, _device_id, payload))
