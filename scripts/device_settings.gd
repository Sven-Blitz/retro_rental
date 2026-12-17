extends RefCounted
## Per-device, non-account preferences. No Plex credentials or cache data.
const PATH := "user://retro_rental_settings.cfg"
const DEFAULTS := {"graphics": "balanced", "fps": 0, "walk": 1.0, "look": 1.0}
const GRAPHICS := ["performance", "balanced", "quality"]
const FPS := [0, 30, 60, 120]
const SPEEDS := [0.65, 1.0, 1.35]
const LOOK_SPEEDS := [0.65, 1.0, 1.35]
const RENDER_SCALE := {"performance": 0.75, "balanced": 1.0, "quality": 1.25}

static func validate(values: Dictionary) -> Dictionary:
	var result := DEFAULTS.duplicate()
	for key in DEFAULTS:
		var value = values.get(key, DEFAULTS[key])
		if key == "graphics" and value is String and value in GRAPHICS:
			result[key] = value
		elif key == "fps" and value is int and value in FPS:
			result[key] = value
		elif key == "walk" and (value is float or value is int) and float(value) in SPEEDS:
			result[key] = float(value)
		elif key == "look" and (value is float or value is int) and float(value) in LOOK_SPEEDS:
			result[key] = float(value)
	return result

static func load_preferences(path: String = PATH) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return DEFAULTS.duplicate()
	var values := {}
	for key in DEFAULTS:
		values[key] = config.get_value("device", key, DEFAULTS[key])
	return validate(values)

static func save_preferences(values: Dictionary, path: String = PATH) -> Error:
	var config := ConfigFile.new()
	var safe := validate(values)
	for key in safe:
		config.set_value("device", key, safe[key])
	return config.save(path)
