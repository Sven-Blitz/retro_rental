extends RefCounted
## Plex exposes audiobooks as music sections. Classification belongs to the user.
const MODES := ["off", "music", "audiobook"]

static func modes_for(libraries: Array, saved: Dictionary, excluded: Array = []) -> Dictionary:
	var result := {}
	for library in libraries:
		var key := str(library.get("key", ""))
		var kind := str(library.get("type", ""))
		if kind in ["movie", "show"]:
			var mode := str(saved.get(key, "off" if not saved.is_empty() or key in excluded else kind))
			result[key] = kind if mode == kind else "off"
		elif kind == "artist":
			var mode := str(saved.get(key, "off"))
			result[key] = mode if mode in MODES else "off"
	return result

static func selected(libraries: Array, modes: Dictionary) -> Array:
	var result: Array = []
	for library in libraries:
		var kind := str(library.get("type", ""))
		var mode := str(modes.get(str(library.get("key", "")), "off"))
		if (kind in ["movie", "show"] and mode == kind) or (kind == "artist" and mode in ["music", "audiobook"]):
			var copy: Dictionary = library.duplicate(true)
			copy["mode"] = mode
			result.append(copy)
	return result
