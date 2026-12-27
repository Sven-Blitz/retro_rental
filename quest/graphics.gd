extends Node
## Quest-only artwork streamer. One decode/request at a time; keep at most 32
## upgraded paths while distant cases retain the existing inexpensive texture.
const PlexService = preload("res://scripts/plex_service.gd")
const PRESETS := [
	{"name": "Performance", "msaa": Viewport.MSAA_2X, "scale": 1.0, "aniso": Viewport.ANISOTROPY_4X, "foveation": 2, "near": 16, "close": 0},
	{"name": "Balanced", "msaa": Viewport.MSAA_4X, "scale": 1.0, "aniso": Viewport.ANISOTROPY_8X, "foveation": 1, "near": 24, "close": 4},
	{"name": "High", "msaa": Viewport.MSAA_4X, "scale": 1.2, "aniso": Viewport.ANISOTROPY_16X, "foveation": 1, "near": 32, "close": 8},
	{"name": "Ultra", "msaa": Viewport.MSAA_4X, "scale": 1.3, "aniso": Viewport.ANISOTROPY_16X, "foveation": 0, "near": 32, "close": 12},
]
const SETTINGS := "user://quest_graphics.cfg"
const DEFAULT_PRESET := 2
const NEAR_DISTANCE := 10.0
const CLOSE_DISTANCE := 4.6
var worker: Node
var app: Node
var scope := ""
var layout_id := 0
var desired: Dictionary = {}
var resident: Dictionary = {}
var applied: Dictionary = {}
var failed_until: Dictionary = {}
var pending_path := ""
var pending_width := 0
var request_id := 0
var tick := 0.0

static func load_preset() -> int:
	var config := ConfigFile.new()
	if config.load(SETTINGS) != OK:
		return DEFAULT_PRESET
	return clampi(int(config.get_value("graphics", "preset", DEFAULT_PRESET)), 0, PRESETS.size()-1)

static func save_preset(value: int) -> bool:
	var config := ConfigFile.new()
	config.set_value("graphics", "preset", clampi(value, 0, PRESETS.size()-1))
	return config.save(SETTINGS) == OK

func setup(shared_app: Node) -> void:
	app = shared_app
	worker = PlexService.new()
	worker.quest_artwork = true
	add_child(worker)
	worker.poster_ready.connect(_ready_image)
	worker.poster_failed.connect(_failed_image)

func _restore(id: int) -> void:
	var record: Dictionary = applied[id]
	var mat: StandardMaterial3D = record["mat"]
	if is_instance_valid(mat) and mat.albedo_texture == record["texture"]:
		mat.albedo_texture = record["base"]
		mat.albedo_color = Color.WHITE if mat.albedo_texture else Color("b9c5dc")
	applied.erase(id)

func reset() -> void:
	if is_instance_valid(worker):
		worker.cancel_poster()
		worker.server_token = ""
		worker.active_sources.clear()
	for id in applied.keys():
		_restore(id)
	desired.clear()
	resident.clear()
	failed_until.clear()
	pending_path = ""
	layout_id = 0
	scope = ""
	tick = 0.0

func _candidate(candidates: Dictionary, path: String, mat: StandardMaterial3D, pos: Vector3, eye: Vector3) -> void:
	if path.is_empty() or mat == null or mat.albedo_texture == null:
		return
	var distance := eye.distance_squared_to(pos)
	if distance > NEAR_DISTANCE * NEAR_DISTANCE:
		return
	if not candidates.has(path):
		candidates[path] = {"distance": distance, "materials": []}
	var candidate: Dictionary = candidates[path]
	candidate["distance"] = minf(float(candidate["distance"]), distance)
	if not candidate["materials"].has(mat):
		candidate["materials"].append(mat)

func update(delta: float, eye: Vector3, preset: int) -> void:
	if not is_instance_valid(app) or not is_instance_valid(app.full_store) or not app.full_store.active or not app.load_phase.is_empty():
		if layout_id != 0:
			reset()
		return
	var store: Node = app.full_store
	var plex: Node = app.plex
	if plex.cache.scope.is_empty():
		return
	var new_layout: int = store.catalog_revision
	if layout_id != new_layout or scope != plex.cache.scope or worker.offline != plex.offline:
		reset()
		layout_id = new_layout
		scope = plex.cache.scope
		worker.cache = plex.cache
		worker.set_offline(plex.offline)
	tick += delta
	if tick < 0.35:
		return
	tick = 0.0
	var candidates := {}
	for key in store.cover_indices:
		var n: int = store.cover_indices[key]
		var cover: MeshInstance3D = store.covers[n]
		if not cover.visible:
			continue
		var item: Dictionary = store.bays[key / store.SLOTS_PER_BAY]["items"][key % store.SLOTS_PER_BAY]
		_candidate(candidates, str(item.get("thumb", "")), cover.material_override, cover.global_position, eye)
	for slot in store.lobby_displays + store.featured_posters:
		if slot.has("position") and not slot.has("pending"):
			_candidate(candidates, str(slot["item"].get("thumb", "")), slot["material"], slot["position"], eye)
	var sorted := candidates.keys()
	sorted.sort_custom(func(a, b): return float(candidates[a]["distance"]) < float(candidates[b]["distance"]))
	var profile: Dictionary = PRESETS[preset]
	desired.clear()
	var close_count := 0
	for i in range(mini(int(profile["near"]), sorted.size())):
		var path: String = sorted[i]
		var entry: Dictionary = candidates[path]
		var close := float(entry["distance"]) < CLOSE_DISTANCE*CLOSE_DISTANCE and close_count < int(profile["close"])
		if close:
			close_count += 1
		entry["width"] = 768 if close else 512
		desired[path] = entry
	# Restore the exact fallback on materials that have left the streaming window.
	var wanted := {}
	for path in desired:
		for mat in desired[path]["materials"]:
			wanted[mat.get_instance_id()] = path
	for id in applied.keys():
		if not wanted.has(id) or wanted[id] != applied[id]["path"]:
			_restore(id)
	for path in resident.keys():
		if not desired.has(path) or int(resident[path]["width"]) > int(desired[path]["width"]):
			for id in applied.keys():
				if applied[id]["path"] == path:
					_restore(id)
			resident.erase(path)
	for path in failed_until.keys():
		if not desired.has(path):
			failed_until.erase(path)
	for path in desired:
		if resident.has(path):
			_apply(path)
	# Do not steal bandwidth from catalog preparation or details.
	if not pending_path.is_empty():
		if desired.has(pending_path) and pending_width <= int(desired[pending_path]["width"]):
			return
		worker.cancel_poster()
		pending_path = ""
	for path in desired:
		var width := int(desired[path]["width"])
		var current := int(resident.get(path, {}).get("width", 0))
		# Load the cached base tier before upgrading to close-up quality.
		var next_width := 512 if current == 0 else width
		if current >= width or Time.get_ticks_msec() < int(failed_until.get(path, 0)):
			continue
		worker.server_url = plex.server_url
		worker.server_token = plex.server_token
		worker.client_id = plex.client_id
		worker.http_timeout = plex.http_timeout
		worker.active_sources = plex.active_sources.duplicate(true)
		worker.artwork_profiles = plex.artwork_profiles
		pending_path = path
		pending_width = next_width
		request_id += 1
		worker.load_poster(path, request_id, next_width)
		break

func _apply(path: String) -> void:
	var texture: Texture2D = resident[path]["texture"]
	for mat: StandardMaterial3D in desired[path]["materials"]:
		var id := mat.get_instance_id()
		if not applied.has(id) or mat.albedo_texture != applied[id]["texture"]:
			applied[id] = {"base": mat.albedo_texture, "mat": mat, "texture": texture, "path": path}
		else:
			applied[id]["texture"] = texture
		mat.albedo_texture = texture
		mat.albedo_color = Color.WHITE
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

func _ready_image(id: int, image: Image) -> void:
	if id != request_id or pending_path.is_empty():
		return
	var path := pending_path
	var width := pending_width
	pending_path = ""
	if not desired.has(path) or image == null or width > int(desired[path]["width"]):
		return
	if not image.has_mipmaps():
		image.generate_mipmaps()
	resident[path] = {"width": width, "texture": ImageTexture.create_from_image(image)}
	_apply(path)

func _failed_image(id: int) -> void:
	if id == request_id and not pending_path.is_empty():
		failed_until[pending_path] = Time.get_ticks_msec() + 30000
		pending_path = ""

func estimated_bytes() -> int:
	var total := 0
	for entry in resident.values():
		var texture: Texture2D = entry["texture"]
		total += int(float(texture.get_width() * texture.get_height() * 4) * 4.0/3.0)
	return total
