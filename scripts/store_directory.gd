extends RefCounted
## Local catalog discovery: no new Plex requests for text matching or ranking.
const StoreCatalog = preload("res://scripts/store_catalog.gd")
static func genres(item: Dictionary) -> Array[String]:
	var tags: Array[String] = []
	for genre in item.get("Genre", []):
		if genre is Dictionary and not str(genre.get("tag", "")).is_empty():
			tags.append(str(genre["tag"]).to_lower())
	return tags

static func find_titles(catalog: Dictionary, query: String, filter: String = "all") -> Array:
	var result: Array = []
	var needle := query.to_lower().strip_edges()
	var terms := needle.split(" ", false)
	var affinity := {}
	if filter == "recommended":
		for item in catalog.values():
			if item is Dictionary and str(item.get("type", "")) == "movie" and (number(item.get("viewCount", 0)) > 0 or number(item.get("viewOffset", 0)) > 0):
				for tag in genres(item):
					affinity[tag] = int(affinity.get(tag, 0)) + 1
	for item in catalog.values():
		if not item is Dictionary:
			continue
		var kind := str(item.get("type", ""))
		if filter == "all" and kind not in ["movie", "show", "album"]:
			continue
		if filter in ["movie", "show", "episode"] and kind != filter:
			continue
		if filter in ["music", "audiobook"] and (kind != "album" or str(item.get("_library_type", "")) != filter):
			continue
		if filter == "recommended" and (kind != "movie" or number(item.get("viewCount", 0)) > 0 or number(item.get("viewOffset", 0)) > 0):
			continue
		var haystack := (str(item.get("title", "")) + " " + str(item.get("grandparentTitle", "")) + " " + str(item.get("parentTitle", "")) + " " + str(item.get("year", "")) + " " + " ".join(genres(item))).to_lower()
		if kind == "album" and item.get("_library_type") == "audiobook" and StoreCatalog.book_author(item).is_empty():
			haystack += " unknown author"
		var matches := true
		for term in terms:
			if not haystack.contains(term):
				matches = false
				break
		if matches:
			result.append(item)
	if filter == "recommended":
		result.sort_custom(func(a, b):
			var score_a := recommendation_score(a, affinity)
			var score_b := recommendation_score(b, affinity)
			if not is_equal_approx(score_a, score_b):
				return score_a > score_b
			return str(a.get("title", "")).naturalnocasecmp_to(str(b.get("title", ""))) < 0)
	else:
		result.sort_custom(func(a, b):
			var a_title := str(a.get("title", ""))
			var b_title := str(b.get("title", ""))
			if not needle.is_empty():
				var a_rank := 0 if a_title.to_lower() == needle else (1 if a_title.to_lower().begins_with(needle) else 2)
				var b_rank := 0 if b_title.to_lower() == needle else (1 if b_title.to_lower().begins_with(needle) else 2)
				if a_rank != b_rank:
					return a_rank < b_rank
			if filter == "audiobook" and needle.is_empty():
				var author_a := StoreCatalog.book_author(a)
				var author_b := StoreCatalog.book_author(b)
				if author_a.is_empty() != author_b.is_empty():
					return not author_a.is_empty()
				var author_order := author_a.naturalnocasecmp_to(author_b)
				if author_order != 0:
					return author_order < 0
			var order := a_title.naturalnocasecmp_to(b_title)
			if order == 0:
				return str(a.get("ratingKey", "")) < str(b.get("ratingKey", ""))
			return order < 0)
	return result

static func recommendation_score(item: Dictionary, affinity: Dictionary) -> float:
	var score := number(item.get("audienceRating", item.get("rating", 0)))
	for tag in genres(item):
		score += minf(5.0, float(affinity.get(tag, 0))) * 2.0
	return score

static func number(value) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and value.is_valid_float():
		return value.to_float()
	return 0.0
