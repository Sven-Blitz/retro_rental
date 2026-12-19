extends RefCounted
## Organize physical shelves by Plex collections and primary genre.
func build(inventory: Array, collections: Array) -> Array:
	var sections: Array = []
	var movies: Array = []
	var shows: Array = []
	var genres: Dictionary = {}
	var assigned: Dictionary = {}
	for item in inventory:
		if not item is Dictionary:
			continue
		if str(item.get("_library_type", item.get("type", ""))) == "show":
			shows.append(item)
		else:
			movies.append(item)
	# Explicit Plex collections take precedence over genre shelves.
	var groups: Array = collections.duplicate()
	groups.sort_custom(func(a, b): return str(a.get("title", "")).naturalnocasecmp_to(str(b.get("title", ""))) < 0)
	var movie_keys: Dictionary = {}
	for item in movies:
		movie_keys[str(item.get("ratingKey", ""))] = item
	for group in groups:
		if not group is Dictionary or not group.get("items") is Array:
			continue
		var members: Array = []
		for item in group["items"]:
			if not item is Dictionary:
				continue
			var key := str(item.get("ratingKey", ""))
			if not key.is_empty() and movie_keys.has(key) and not assigned.has(key):
				members.append(movie_keys[key])
				assigned[key] = true
		if not members.is_empty():
			sections.append({"title": str(group.get("title", "Collection")).to_upper(), "items": members, "kind": "collection"})
	for item in movies:
		if assigned.has(str(item.get("ratingKey", ""))):
			continue
		var name := "OTHER MOVIES"
		for genre in item.get("Genre", []):
			if genre is Dictionary:
				var tag := str(genre.get("tag", "")).strip_edges()
				if not tag.is_empty():
					name = tag.to_upper()
					break
		if not genres.has(name):
			genres[name] = []
		genres[name].append(item)
	var genre_names := genres.keys()
	genre_names.sort()
	for genre in genre_names:
		sections.append({"title": genre, "items": genres[genre], "kind": "genre" if genre != "OTHER MOVIES" else "other"})
	if not shows.is_empty():
		sections.append({"title": "TV SHOWS", "items": shows})
	return sections
