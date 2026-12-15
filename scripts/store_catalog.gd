extends RefCounted
## Build store sections from Plex metadata without altering the server.
func build(inventory: Array, collections: Array) -> Array:
	var sections: Array = []
	var movies: Array = []
	var shows: Array = []
	var genres: Dictionary = {}
	for item in inventory:
		if not item is Dictionary:
			continue
		if str(item.get("_library_type", item.get("type", ""))) == "show":
			shows.append(item)
		else:
			movies.append(item)
		for genre in item.get("Genre", []):
			if genre is Dictionary:
				var name := str(genre.get("tag", "")).strip_edges()
				if not name.is_empty():
					if not genres.has(name):
						genres[name] = []
					genres[name].append(item)
	if not movies.is_empty():
		sections.append({"title": "ALL MOVIES", "items": movies})
		var recent := movies.duplicate()
		recent.sort_custom(func(a, b): return int(a.get("addedAt", 0)) > int(b.get("addedAt", 0)))
		sections.append({"title": "RECENTLY ADDED", "items": recent.slice(0, 40)})
		var releases := movies.duplicate()
		releases.sort_custom(func(a, b): return str(a.get("originallyAvailableAt", "")) > str(b.get("originallyAvailableAt", "")))
		sections.append({"title": "NEW RELEASES", "items": releases.slice(0, 40)})
	if not shows.is_empty():
		sections.append({"title": "TV SHOWS", "items": shows})
	var genre_names := genres.keys()
	genre_names.sort()
	for genre in genre_names:
		sections.append({"title": str(genre).to_upper(), "items": genres[genre]})
	var collection_names: Dictionary = {}
	for group in collections:
		if group is Dictionary and group.get("items") is Array and not group["items"].is_empty():
			var name := str(group.get("title", "Collection"))
			collection_names[name.to_lower()] = true
			sections.append({"title": "COLLECTION: " + name, "items": group["items"]})
	var suggestions: Dictionary = {}
	var regex := RegEx.new()
	regex.compile("(?i)^(.*?)(?:\\s*[:\u2013\u2014-]\\s+.+|\\s+(?:[2-9]|[ivx]{2,}))$")
	for item in movies:
		var title := str(item.get("title", "")).strip_edges()
		var found := regex.search(title)
		if found:
			var prefix := found.get_string(1).strip_edges()
			if prefix.length() >= 5:
				var key := prefix.to_lower()
				if not suggestions.has(key):
					suggestions[key] = {"title": prefix, "items": []}
				suggestions[key]["items"].append(item)
	var keys := suggestions.keys()
	keys.sort()
	for key in keys:
		var group: Dictionary = suggestions[key]
		if group["items"].size() >= 2 and not collection_names.has(key):
			sections.append({"title": "SUGGESTED: " + str(group["title"]), "items": group["items"]})
	return sections
