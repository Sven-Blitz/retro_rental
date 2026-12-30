extends RefCounted
## Per-device, non-account preferences. No Plex credentials or cache data.
const RetroTheme = preload("res://scripts/retro_theme.gd")
const StorefrontDesign = preload("res://scripts/storefront_design.gd")
const PATH := "user://retro_rental_settings.cfg"
const DEFAULT_BANNER := "Retro Rentals"
const BANNER_LIMIT := 40
const FIRE_TV_SHELF_RESOLUTION := 128
const STANDARD_SHELF_RESOLUTION := 192
const AUTO_SHELF_RESOLUTION := 0
const DEFAULTS := {"graphics": "balanced", "fps": 0, "walk": 1.0, "look": 1.0,
	"invert_y": false, "cover_resolution": AUTO_SHELF_RESOLUTION, "distance": 220, "shadows": "preset",
	"lighting": "standard", "cache_budget_mb": 0, "download_workers": 50, "display_workers": 45, "background_workers": 8,
	"retries": 3, "timeout": 10, "artwork": "standard", "rack_fill": 40, "sort": "title",
	"departments": "genres only", "store_music": "off", "quality": "auto", "autoplay": true,
	"audio_language": "automatic", "subtitle_language": "off", "subtitle_size": "normal",
	"subtitle_color": "white", "subtitle_position": "lower", "primary_color": "blue", "alternate_color": "gold", "store_banner": DEFAULT_BANNER, "storefront": "neighborhood"}
const GROUPS := {
	"Appearance": ["primary_color", "alternate_color", "store_banner", "storefront"],
	"Graphics & performance": ["graphics", "fps", "cover_resolution", "distance", "shadows", "lighting"],
	"Navigation": ["walk", "look", "invert_y"],
	"Network & artwork": ["download_workers", "display_workers", "background_workers", "retries", "timeout", "artwork", "cache_budget_mb"],
	"Store layout": ["rack_fill", "sort", "departments"],
	"Store atmosphere": ["store_music"],
	"Playback": ["quality", "autoplay", "audio_language", "subtitle_language", "subtitle_size", "subtitle_color", "subtitle_position"]}
const OPTIONS := {
	"storefront": StorefrontDesign.OPTIONS, "primary_color": RetroTheme.PRIMARY_OPTIONS, "alternate_color": RetroTheme.ALTERNATE_OPTIONS,
	"graphics": ["performance", "balanced", "quality"], "fps": [0, 30, 60, 120],
	"walk": [0.65, 1.0, 1.35], "look": [0.65, 1.0, 1.35], "invert_y": [false, true],
	"cover_resolution": [AUTO_SHELF_RESOLUTION, 96, 128, 140, 192], "distance": [60, 120, 220],
	"shadows": ["preset", "on", "off"], "lighting": ["dim", "standard", "bright"],
	"cache_budget_mb": [0, 512, 1024, 2048, 4096],
	"download_workers": [20, 30, 50, 70, 100], "display_workers": [16, 32, 45, 60],
	"background_workers": [4, 8, 12], "retries": [1, 3, 5], "timeout": [10, 20, 30],
	"artwork": ["compact", "standard", "high"], "rack_fill": [20, 30, 40],
	"sort": ["title", "recent", "rating"], "departments": ["genres only", "collections and genres"],
	"store_music": ["off", "low", "medium"],
	"quality": ["auto", "direct", "1080p", "720p", "480p"], "autoplay": [false, true],
	"audio_language": ["automatic", "en", "es", "fr", "de", "ja"],
	"subtitle_language": ["off", "automatic", "en", "es", "fr", "de", "ja"],
	"subtitle_size": ["small", "normal", "large"], "subtitle_color": ["white", "yellow"],
	"subtitle_position": ["lower", "raised"]}
const LABELS := {"storefront": "Storefront design", "store_banner": "Store banner text", "primary_color": "Primary color", "alternate_color": "Alternate color", "graphics": "Graphics preset", "fps": "Frame rate limit", "walk": "Walking speed", "look": "Look sensitivity",
	"invert_y": "Invert vertical look", "cover_resolution": "Shelf texture resolution (next load)", "distance": "View distance",
	"shadows": "Fixture contact shadows", "lighting": "Store lighting",
	"cache_budget_mb": "Artwork cache limit (trim on exit)", "download_workers": "Artwork download maximum",
	"display_workers": "Store preparation workers", "background_workers": "Background workers", "retries": "Artwork retries",
	"timeout": "Network timeout", "artwork": "Quality of new artwork downloads", "rack_fill": "Titles per face (30 max on freestanding racks)",
	"sort": "Title ordering (next load)", "departments": "Departments", "store_music": "Store music", "quality": "Video quality (beta)", "autoplay": "Auto-play next episode",
	"audio_language": "Preferred audio language", "subtitle_language": "Preferred subtitles", "subtitle_size": "Subtitle size",
	"subtitle_color": "Subtitle color", "subtitle_position": "Subtitle position"}
const GRAPHICS := ["performance", "balanced", "quality"]
const FPS := [0, 30, 60, 120]
const SPEEDS := [0.65, 1.0, 1.35]
const LOOK_SPEEDS := [0.65, 1.0, 1.35]
const RENDER_SCALE := {"performance": 0.75, "balanced": 1.0, "quality": 1.25}

# Android-based Stick models (not Fire TV Cubes, televisions, tablets, or
# Vega OS models). Exact matches avoid catching Amazon TV model families
# that share a prefix. Source: Amazon Fire TV device identification.
const FIRE_TV_STICK_MODELS := ["AFTMM", "AFTSS", "AFTSSS", "AFTKA", "AFTKM", "AFTKRT"]

static func is_fire_tv_stick(platform: String, model: String) -> bool:
	return platform == "Android" and model.strip_edges().to_upper() in FIRE_TV_STICK_MODELS

# The texture default applies to Fire OS Sticks, Cubes and built-in TVs.
# Keep this broader model detection separate from the Stick-only worker cap.
# Model prefix documented by Amazon: developer.amazon.com/docs/device-specs/identify-fire-tv-devices
static func is_fire_tv(platform: String, model: String) -> bool:
	return platform == "Android" and model.strip_edges().to_upper().begins_with("AFT")

static func shelf_resolution(preference: int, platform: String = OS.get_name(), model: String = OS.get_model_name()) -> int:
	if preference != AUTO_SHELF_RESOLUTION and preference in OPTIONS["cover_resolution"]:
		return preference
	return FIRE_TV_SHELF_RESOLUTION if is_fire_tv(platform, model) else STANDARD_SHELF_RESOLUTION

## One line, short enough for a lobby sign; strip formatting/bidi controls.
static func sanitize_banner(value: Variant) -> String:
	if not value is String:
		return DEFAULT_BANNER
	var safe := ""
	for i in range(value.length()):
		var code: int = value.unicode_at(i)
		if code in [9, 10, 11, 12, 13, 32, 133, 160, 5760, 8232, 8233, 8239, 8287, 12288] or (code >= 8192 and code <= 8202):
			if not safe.is_empty() and not safe.ends_with(" "):
				safe += " "
		elif code >= 32 and not (code >= 127 and code <= 159) and not (code >= 8203 and code <= 8207) and not (code >= 8234 and code <= 8238) and not (code >= 8288 and code <= 8303) and code not in [173, 1564, 65279]:
			safe += value.substr(i, 1)
		if safe.length() >= BANNER_LIMIT:
			break
	safe = safe.strip_edges()
	return DEFAULT_BANNER if safe.is_empty() else safe

static func validate(values: Dictionary) -> Dictionary:
	var result := DEFAULTS.duplicate()
	for key in DEFAULTS:
		var value = values.get(key, DEFAULTS[key])
		if key == "store_banner":
			result[key] = sanitize_banner(value)
			continue
		if typeof(value) == typeof(DEFAULTS[key]) and value in OPTIONS[key]:
			result[key] = value
		elif DEFAULTS[key] is float and value is int and float(value) in OPTIONS[key]:
			result[key] = float(value)
	return result

# Read only supported keys. Legacy MSAA values are deliberately ignored,
# including on the first launch after an in-place upgrade.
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
