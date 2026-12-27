extends RefCounted
## Cache contains media data only; paths are hashed and never include tokens.
const MAX_BYTES := 67108864
const MAX_FILES := 256
const MAX_ENTRY := 5242880
var directory := "user://plex_cache_v1"
var poster_directory := "user://plex_posters_v3"
var scope := ""
var quest_artwork := false

func configure(identity: String) -> void:
	scope = identity.sha256_text()
	DirAccess.make_dir_recursive_absolute(directory)
	DirAccess.make_dir_recursive_absolute(poster_directory)
	if poster_directory == "user://plex_posters_v3" and DirAccess.dir_exists_absolute("user://plex_posters_v2"):
		for name in DirAccess.get_files_at("user://plex_posters_v2"):
			if name.begins_with(scope + "_") and name.ends_with(".cache"):
				DirAccess.remove_absolute("user://plex_posters_v2/" + name)

func _path(key: String, kind: String) -> String:
	var root := poster_directory if kind == "poster" else directory
	return root + "/" + scope + "_" + (kind + ":" + key).sha256_text() + ".cache"

func get_entry(key: String, kind: String, _max_age: int) -> PackedByteArray:
	if scope.is_empty():
		return PackedByteArray()
	var path := _path(key, kind)
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var age := int(Time.get_unix_time_from_system()) - int(FileAccess.get_modified_time(path))
	if age < 0:
		DirAccess.remove_absolute(path)
		return PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() <= 0:
		return PackedByteArray()
	return file.get_buffer(file.get_length())

func put_entry(key: String, kind: String, data: PackedByteArray) -> bool:
	if scope.is_empty() or data.is_empty():
		return false
	var path := _path(key, kind)
	var disk := DirAccess.open(directory)
	if disk == null or disk.get_space_left() < data.size() + 536870912:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(data)
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(path)
		return false
	return true

func remove_entry(key: String, kind: String) -> void:
	if not scope.is_empty():
		DirAccess.remove_absolute(_path(key, kind))

func clear_scope() -> void:
	if scope.is_empty():
		return
	for root in [directory, poster_directory]:
		for name in DirAccess.get_files_at(root):
			if name.begins_with(scope + "_") and name.ends_with(".cache"):
				DirAccess.remove_absolute(root + "/" + name)

func storage_report() -> Dictionary:
	var result := {"metadata": 0, "artwork": 0, "files": 0}
	if scope.is_empty():
		return result
	for root in [directory, poster_directory]:
		for name in DirAccess.get_files_at(root):
			if not name.begins_with(scope + "_") or not name.ends_with(".cache"):
				continue
			var file := FileAccess.open(root + "/" + name, FileAccess.READ)
			if file:
				var kind := "artwork" if root == poster_directory else "metadata"
				result[kind] += file.get_length()
				result["files"] += 1
				file.close()
	return result

func retain_artwork(paths: Dictionary) -> int:
	if scope.is_empty():
		return 0
	var keep: Dictionary = {}
	for path in paths:
		keep[_path(str(path), "poster").get_file()] = true
		if quest_artwork:
			for width in [512, 768, 1024]:
				keep[_path("quest-cover-v1:%d:%s" % [width, path], "poster").get_file()] = true
	var removed := 0
	for name in DirAccess.get_files_at(poster_directory):
		if name.begins_with(scope + "_") and name.ends_with(".cache") and not keep.has(name):
			if DirAccess.remove_absolute(poster_directory + "/" + name) == OK:
				removed += 1
	return removed

func clear_kind(kind: String) -> void:
	if scope.is_empty():
		return
	var root := poster_directory if kind == "poster" else directory
	for name in DirAccess.get_files_at(root):
		if name.begins_with(scope + "_") and name.ends_with(".cache"):
			DirAccess.remove_absolute(root + "/" + name)

# Apply only after shelf preparation and worker cancellation; never evict while
# downloading a full catalog. A subsequent store load may need missing covers.
func trim_artwork(limit_bytes: int) -> int:
	if scope.is_empty() or limit_bytes <= 0:
		return 0
	var entries: Array = []
	var total := 0
	for name in DirAccess.get_files_at(poster_directory):
		if not name.begins_with(scope + "_") or not name.ends_with(".cache"):
			continue
		var path := poster_directory + "/" + name
		var file := FileAccess.open(path, FileAccess.READ)
		if file:
			var size := file.get_length()
			file.close()
			total += size
			entries.append({"path": path, "size": size, "time": FileAccess.get_modified_time(path)})
	entries.sort_custom(func(a, b): return int(a["time"]) < int(b["time"]))
	var removed := 0
	for entry in entries:
		if total <= limit_bytes:
			break
		if DirAccess.remove_absolute(entry["path"]) == OK:
			total -= int(entry["size"])
			removed += 1
	return removed
