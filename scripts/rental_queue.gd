extends RefCounted
## Local, account/server-scoped ordered rental list. It never mutates Plex
## watch history, deletes media, or stores a session token.
const PATH := "user://retro_rental_queue.cfg"
const LIMIT := 100

static func valid_scope(scope: String) -> bool:
	return scope.length() == 64 and scope.is_valid_hex_number(false)

static func normalize(values) -> Array[String]:
	var result: Array[String] = []
	if not values is Array:
		return result
	for value in values:
		var key := str(value)
		if key.is_valid_int() and key.to_int() > 0 and key == str(key.to_int()) and not result.has(key):
			result.append(key)
			if result.size() >= LIMIT:
				break
	return result

static func load_queue(scope: String, path: String = PATH) -> Array[String]:
	if not valid_scope(scope):
		return []
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return []
	return normalize(config.get_value("rentals", scope, []))

static func save_queue(scope: String, values: Array, path: String = PATH) -> Error:
	if not valid_scope(scope):
		return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	var loaded := config.load(path)
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND:
		return loaded
	config.set_value("rentals", scope, normalize(values))
	return config.save(path)
