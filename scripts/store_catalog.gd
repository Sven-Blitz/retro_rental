extends RefCounted
## Organize video shelves by collection/genre, music by genre and books by author.
func build(inventory: Array, collections: Array) -> Array:
	var sections: Array = []
	var movies: Array = []
	var shows: Array = []
	var audio := {"music": [], "audiobook": []}
	var genres: Dictionary = {}
	var assigned: Dictionary = {}
	for item in inventory:
		if not item is Dictionary:
			continue
		var category := str(item.get("_library_type", item.get("type", "")))
		if category in audio:
			if str(item.get("type", "")) == "album":
				audio[category].append(item)
		elif category == "show":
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
	var by_genre := {}
	for item in audio["music"]:
		var genre := _music_genre(item)
		var name := "MUSIC" + (" • " + genre if not genre.is_empty() else "")
		by_genre.get_or_add(name, []).append(item)
	var names := by_genre.keys()
	names.sort()
	for name in names:
		sections.append({"title": name, "kind": "music", "items": by_genre[name]})
	var by_author := {}
	for item in audio["audiobook"]:
		var author := book_author(item)
		var author_key := author.to_lower()
		by_author.get_or_add(author_key, {"author": author, "items": []})["items"].append(item)
	var author_keys := by_author.keys()
	author_keys.sort_custom(func(a, b):
		# Missing artist metadata is kept visible, after named authors.
		if str(a).is_empty() != str(b).is_empty():
			return not str(a).is_empty()
		return str(a).naturalnocasecmp_to(str(b)) < 0)
	for key in author_keys:
		var group: Dictionary = by_author[key]
		var members: Array = group["items"]
		members.sort_custom(func(a, b):
			var order := str(a.get("title", "")).naturalnocasecmp_to(str(b.get("title", "")))
			if order == 0:
				return str(a.get("ratingKey", "")) < str(b.get("ratingKey", ""))
			return order < 0)
		var caption := str(group["author"]).to_upper() if not str(key).is_empty() else "UNKNOWN AUTHOR"
		sections.append({"title": "BOOKS ON TAPE • " + caption, "caption": caption, "kind": "audiobook", "items": members})
	return sections


## A Plex Music library represents book authors as album parent artists.
## Do not derive author names from title, genre, or narrator data.
static func book_author(item: Dictionary) -> String:
	var value = item.get("parentTitle", "")
	return str(value).strip_edges() if value is String else ""


## Plex may deliver distinct Genre entries or a semicolon-delimited legacy tag.
static func _music_genre(item: Dictionary) -> String:
	for entry in item.get("Genre", []):
		if not entry is Dictionary:
			continue
		var raw := str(entry.get("tag", "")).replace("\\", ";").replace("|", ";")
		for part in raw.split(";", false):
			var tag := part.strip_edges().to_upper()
			if not tag.is_empty():
				return tag
	return ""

## Pack music by genre as before. Give each book author a visible label:
## small author groups share labeled rows; larger authors get their own bays.
## Audio categories never mix with video or with each other.
static func audio_bay_plan(sections: Array, capacity: int, row_limit: int, row_count: int) -> Array:
	var plan: Array = []
	capacity = maxi(1, capacity)
	for category in ["music"]:
		var label := "MUSIC"
		var bay: Dictionary = {}
		var first := true
		for section in sections:
			if not section is Dictionary or section.get("kind") != category or not section.get("items") is Array:
				continue
			var items: Array = section["items"]
			var offset := 0
			while offset < items.size():
				if bay.is_empty():
					bay = {"title": label, "items": [], "first": first, "audio_ranges": []}
					first = false
				var take := mini(items.size() - offset, capacity - bay["items"].size())
				bay["audio_ranges"].append({"title": str(section.get("title", label)), "first": bay["items"].size(), "count": take})
				bay["items"].append_array(items.slice(offset, offset + take))
				offset += take
				if bay["items"].size() == capacity:
					_finish_audio_bay(bay, row_limit, row_count)
					plan.append(bay)
					bay = {}
		if not bay.is_empty():
			_finish_audio_bay(bay, row_limit, row_count)
			plan.append(bay)
	plan.append_array(_author_bay_plan(sections, capacity, maxi(1, row_limit), maxi(1, row_count)))
	return plan


static func _author_bay_plan(sections: Array, capacity: int, row_limit: int, row_count: int) -> Array:
	var plan: Array = []
	var shared: Dictionary = {}
	var label := "BOOKS ON TAPE"
	for section in sections:
		if not section is Dictionary or section.get("kind") != "audiobook" or not section.get("items") is Array:
			continue
		var items: Array = section["items"]
		if items.is_empty():
			continue
		var title := str(section.get("title", label))
		var caption := str(section.get("caption", title))
		if items.size() <= mini(row_limit, capacity):
			if not shared.is_empty() and (shared["audio_ranges"].size() >= row_count or shared["items"].size() + items.size() > capacity):
				_finish_audio_bay(shared, row_limit, row_count)
				plan.append(shared)
				shared = {}
			if shared.is_empty():
				shared = {"title": label, "items": [], "first": plan.is_empty(), "audio_ranges": []}
			shared["audio_ranges"].append({"title": title, "caption": caption, "first": shared["items"].size(), "count": items.size()})
			shared["items"].append_array(items)
		else:
			if not shared.is_empty():
				_finish_audio_bay(shared, row_limit, row_count)
				plan.append(shared)
				shared = {}
			for offset in range(0, items.size(), capacity):
				var chunk := items.slice(offset, offset + capacity)
				plan.append({"title": title, "items": chunk, "first": plan.is_empty(),
					"audio_ranges": [{"title": title, "caption": caption, "first": 0, "count": chunk.size()}]})
	if not shared.is_empty():
		_finish_audio_bay(shared, row_limit, row_count)
		plan.append(shared)
	return plan


static func _finish_audio_bay(bay: Dictionary, row_limit: int, row_count: int) -> void:
	var ranges: Array = bay["audio_ranges"]
	if ranges.size() == 1:
		bay["title"] = ranges[0]["title"]
	elif ranges.size() <= row_count and ranges.all(func(group): return int(group["count"]) <= row_limit):
		# Each compact genre has its own labeled row, all within one shelf.
		bay["short_rows"] = ranges
