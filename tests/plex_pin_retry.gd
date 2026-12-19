extends SceneTree

class PlexLinkFixture extends "res://scripts/plex_service.gd":
	var poll_replies: Array = []
	var calls: Array[String] = []
	var waits: Array[float] = []
	var reject_token := false
	var cancel_next_wait := false

	func _ready() -> void:
		client_id = "fixture"

	func _wait_for_pin_poll(seconds: float) -> void:
		waits.append(seconds)
		await get_tree().process_frame
		if cancel_next_wait:
			cancel()

	func _request(url: String, method: HTTPClient.Method, auth: String = "", _timeout_override: float = 0.0) -> Array:
		calls.append(url)
		await get_tree().process_frame
		if url == PIN_ENDPOINT and method == HTTPClient.METHOD_POST:
			assert(auth.is_empty())
			return [true, JSON.parse_string('{"id": 564964751, "code": "TEST", "expiresIn": 60}'), 201]
		if url == PIN_ENDPOINT + "/564964751":
			assert(auth.is_empty() and not poll_replies.is_empty())
			return poll_replies.pop_front()
		if url == "https://plex.tv/api/v2/user":
			assert(auth == "fixture-token")
			return [false, null, 401] if reject_token else [true, {"id": "fixture-account"}, 200]
		assert(url.begins_with("https://clients.plex.tv/api/v2/resources") and auth == "fixture-token")
		return [true, [{"provides": "server", "clientIdentifier": "fixture-server", "name": "Test server", "connections": []}], 200]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var link := PlexLinkFixture.new()
	root.add_child(link)
	assert(link._pin_id("564964751") == "564964751")
	assert(link._pin_id(123.5).is_empty() and link._pin_id("101/extra").is_empty())
	var messages: Array[String] = []
	var codes: Array[String] = []
	var servers: Array = []
	link.message.connect(func(value: String): messages.append(value))
	link.pin_ready.connect(func(value: String): codes.append(value))
	link.servers_ready.connect(func(value: Array): servers.assign(value))
	link.poll_replies = [
		[false, null, 0, HTTPRequest.RESULT_TIMEOUT],
		[false, null, 429, HTTPRequest.RESULT_SUCCESS, 25],
		[true, {"authToken": null}, 200],
		[false, null, 503, HTTPRequest.RESULT_SUCCESS, 0],
		[true, {"authToken": "fixture-token"}, 200],
	]
	await link.start()
	assert(codes == ["TEST"] and link.calls.count(link.PIN_ENDPOINT) == 1 and link.calls.count(link.PIN_ENDPOINT + "/564964751") == 5)
	assert(link.waits == [2.0, 4.0, 25.0, 2.0, 4.0], "Backoff or retry of the existing PIN changed")
	assert(link.account_id == "fixture-account" and servers.size() == 1)

	link.poll_replies = [[false, null, 404, HTTPRequest.RESULT_SUCCESS]]
	await link.start()
	assert(messages.back() == "Plex link code expired. Select Retry for a new code." and link.token.is_empty())

	link.poll_replies = [[false, null, 0, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR]]
	await link.start()
	assert("TLS check failed" in messages.back() and link.token.is_empty())

	link.poll_replies = [[false, null, 403, HTTPRequest.RESULT_SUCCESS]]
	await link.start()
	assert("HTTP 403" in messages.back() and link.token.is_empty())

	link.reject_token = true
	link.poll_replies = [[true, {"authToken": "fixture-token"}, 200]]
	await link.start()
	assert("Plex rejected the new session" in messages.back() and link.token.is_empty())

	link.cancel_next_wait = true
	var previous_polls := link.calls.count(link.PIN_ENDPOINT + "/564964751")
	await link.start()
	assert(link.calls.count(link.PIN_ENDPOINT + "/564964751") == previous_polls and link.token.is_empty())

	link.queue_free()
	print("RETRO_RENTAL_PLEX_PIN_RETRY_OK")
	quit(0)
