extends RefCounted
## Cache contains media data only; paths are hashed and never include tokens.
const MAX_BYTES := 67108864
const MAX_FILES := 256
const MAX_ENTRY := 5242880
var directory := "user://plex_cache_v1"
var poster_directory := "user://plex_posters_v2"
var scope := ""

func configure(identity: String) -> void:
	scope = identity.sha256_text()
	DirAccess.make_dir_recursive_absolute(directory)
	DirAccess.make_dir_recursive_absolute(poster_directory)

func _path(key: String, kind: String) -> String:
	var root := poster_directory if kind == "poster" else directory
	return root + "/" + scope + "_" + (kind + ":" + key).sha256_text() + ".cache"

func get_entry(key: String, kind: String, max_age: int) -> PackedByteArray:
	if scope.is_empty():
		return PackedByteArray()
	var path := _path(key, kind)
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var age := int(Time.get_unix_time_from_system()) - int(FileAccess.get_modified_time(path))
	if age < 0 or age > max_age:
		DirAccess.remove_absolute(path)
		return PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() <= 0 or file.get_length() > MAX_ENTRY:
		return PackedByteArray()
	return file.get_buffer(file.get_length())

func put_entry(key: String, kind: String, data: PackedByteArray) -> bool:
	if scope.is_empty() or data.is_empty() or data.size() > MAX_ENTRY:
		return false
	var path := _path(key, kind)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(data)
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(path)
		return false
	if kind != "poster":
		_trim()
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

func _trim() -> void:
	var entries: Array = []
	var total := 0
	for name in DirAccess.get_files_at(directory):
		if not name.ends_with(".cache"):
			continue
		var path := directory + "/" + name
		var file := FileAccess.open(path, FileAccess.READ)
		if file:
			var size := int(file.get_length())
			total += size
			entries.append({"path": path, "size": size, "time": FileAccess.get_modified_time(path)})
	entries.sort_custom(func(a, b): return a["time"] < b["time"])
	while (total > MAX_BYTES or entries.size() > MAX_FILES) and not entries.is_empty():
		var entry: Dictionary = entries.pop_front()
		if DirAccess.remove_absolute(entry["path"]) == OK:
			total -= entry["size"]
