extends "res://scripts/plex_service.gd"
## Feed server replies through the real discovery, selection, and load flow.
var calls: Array = []
var requests: Dictionary = {}
var delays: Dictionary = {}

func _request(url: String, method: HTTPClient.Method, auth: String = "", _timeout_override: float = 0.0) -> Array:
	calls.append([url, method, auth])
	if delays.has(url):
		await get_tree().create_timer(delays[url]).timeout
	else:
		await get_tree().process_frame
	return requests.get(url, [false, null, 0])

func _vault():
	return null
