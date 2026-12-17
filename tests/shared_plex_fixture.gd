extends "res://scripts/plex_service.gd"
## Feed server replies through the real discovery, selection, and load flow.
var calls: Array = []
var requests: Dictionary = {}

func _request(url: String, method: HTTPClient.Method, auth: String = "") -> Array:
	calls.append([url, method, auth])
	await get_tree().process_frame
	return requests.get(url, [false, null, 0])

func _vault():
	return null
