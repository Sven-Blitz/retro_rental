extends RefCounted
## Organize physical shelves by Plex collections and nine movie departments.
const MOVIE_DEPARTMENTS := ["ACTION", "COMEDY", "ROMANCE", "THRILLER", "DRAMA", "SCIENCE FICTION", "ADVENTURE", "FAMILY", "HORROR"]
const DIRECT_GENRE_ALIASES := {
	"SCI-FI": "SCIENCE FICTION", "SCI FI": "SCIENCE FICTION", "SCIFI": "SCIENCE FICTION",
	"SCIENCE-FICTION": "SCIENCE FICTION"
}
const SECONDARY_GENRES := {
	"KIDS": "FAMILY", "CHILDREN": "FAMILY", "CHILDREN'S": "FAMILY", "ANIMATION": "FAMILY",
	"ANIMATED": "FAMILY", "FAMILY AND KIDS": "FAMILY", "FAMILY & KIDS": "FAMILY",
	"FANTASY": "ADVENTURE", "WESTERN": "ADVENTURE", "SWASHBUCKLER": "ADVENTURE",
	"MYSTERY": "THRILLER", "CRIME": "THRILLER", "SUSPENSE": "THRILLER",
	"FILM NOIR": "THRILLER", "FILM-NOIR": "THRILLER", "NOIR": "THRILLER", "PSYCHOLOGICAL": "THRILLER",
	"MARTIAL ARTS": "ACTION", "SUPERHERO": "ACTION", "WAR": "ACTION",
	"ROMANTIC": "ROMANCE", "ROMANTIC COMEDY": "ROMANCE", "SATIRE": "COMEDY", "PARODY": "COMEDY",
	"BIOGRAPHY": "DRAMA", "BIOGRAPHICAL": "DRAMA", "HISTORY": "DRAMA", "HISTORICAL": "DRAMA",
	"DOCUMENTARY": "DRAMA", "SPORT": "DRAMA", "SPORTS": "DRAMA", "MUSICAL": "DRAMA", "MUSIC": "DRAMA"
}

## Prefer the first supported genre anywhere in the original Plex tag list;
## only infer a department from secondary genres if none of the nine matches.
## Keep untagged/unrecognized movies in Drama rather than creating an extra aisle.
static func movie_department(item: Dictionary) -> String:
	var fallback := ""
	var entries = item.get("Genre", [])
	if not entries is Array:
		return "DRAMA"
	for entry in entries:
		if not entry is Dictionary:
			continue
		var raw := str(entry.get("tag", "")).to_upper().replace("|", ";").replace("/", ";").replace(",", ";").replace("\\", ";")
		for part in raw.split(";", false):
			var tag := part.strip_edges()
			tag = str(DIRECT_GENRE_ALIASES.get(tag, tag))
			if tag in MOVIE_DEPARTMENTS:
				return tag
			if fallback.is_empty() and SECONDARY_GENRES.has(tag):
				fallback = SECONDARY_GENRES[tag]
	return fallback if not fallback.is_empty() else "DRAMA"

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
		var name := movie_department(item)
		if not genres.has(name):
			genres[name] = []
		genres[name].append(item)
	var genre_names := genres.keys()
	genre_names.sort()
	for genre in genre_names:
		sections.append({"title": genre, "items": genres[genre], "kind": "genre"})
	if not shows.is_empty():
		sections.append({"title": "TV SHOWS", "items": shows})
	for category in ["music", "audiobook"]:
		var by_genre := {}
		var label := "MUSIC" if category == "music" else "BOOKS ON TAPE"
		for item in audio[category]:
			var genre := _audio_genre(item, category)
			var name: String = label + (" • " + genre if not genre.is_empty() else "")
			by_genre.get_or_add(name, []).append(item)
		var names := by_genre.keys()
		names.sort()
		for name in names:
			var members: Array = by_genre[name]
			if category == "audiobook":
				members.sort_custom(func(a, b):
					var author_a := str(a.get("parentTitle", ""))
					var author_b := str(b.get("parentTitle", ""))
					var author_order := author_a.naturalnocasecmp_to(author_b)
					if author_order != 0:
						return author_order < 0
					return str(a.get("title", "")).naturalnocasecmp_to(str(b.get("title", ""))) < 0)
			sections.append({"title": name, "kind": category, "items": members})
	return sections


## Plex may deliver distinct Genre entries or a semicolon-delimited legacy tag.
## Media classification is already explicit in _library_type. Ignore generic
## audiobook format markers when selecting its subject genre.
static func _audio_genre(item: Dictionary, category: String) -> String:
	for entry in item.get("Genre", []):
		if not entry is Dictionary:
			continue
		var raw := str(entry.get("tag", "")).replace("\\", ";").replace("|", ";")
		for part in raw.split(";", false):
			var tag := part.strip_edges().to_upper()
			if tag.is_empty():
				continue
			if category == "audiobook" and tag in ["AUDIOBOOK", "AUDIOBOOKS", "AUDIO BOOK", "AUDIO BOOKS", "SPEECH", "SPOKEN WORD", "BOOKS ON TAPE"]:
				continue
			if category == "audiobook" and tag in ["SCI-FI", "SCI FI", "SCIFI"]:
				return "SCIENCE FICTION"
			return tag
	return ""

## Pack adjacent genre groups consecutively, using one bay until capacity is
## reached. Audio categories never mix with movie/TV or with each other.
## Ranges retain searchable genre labels even when the physical shelf needs
## the ordinary dense arrangement instead of four dedicated labeled rows.
static func audio_bay_plan(sections: Array, capacity: int, row_limit: int, row_count: int) -> Array:
	var plan: Array = []
	capacity = maxi(1, capacity)
	for category in ["music", "audiobook"]:
		var label := "MUSIC" if category == "music" else "BOOKS ON TAPE"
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
	return plan

static func _finish_audio_bay(bay: Dictionary, row_limit: int, row_count: int) -> void:
	var ranges: Array = bay["audio_ranges"]
	if ranges.size() == 1:
		bay["title"] = ranges[0]["title"]
	elif ranges.size() <= row_count and ranges.all(func(group): return int(group["count"]) <= row_limit):
		# Each compact genre has its own labeled row, all within one shelf.
		bay["short_rows"] = ranges
