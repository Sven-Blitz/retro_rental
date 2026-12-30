extends RefCounted
## Small cached original textures and single-pass materials for Android/TV/XR.
## No per-frame texture updates, screen-space reflections or dynamic shadows.
const WEEKEND_ART = preload("res://assets/decor_weekend.svg")
const RETURN_ART = preload("res://assets/decor_returns.svg")
const MOVIE_NIGHT_ART = preload("res://assets/decor_movie_night.svg")
const DISCOVER_ART = preload("res://assets/decor_discover.svg")
static var textures: Dictionary = {}

static func floor_stamp(center: Vector3, size: Vector2, yaw: float, height: float) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)
	return Transform3D(basis.scaled_local(Vector3(size.x, size.y, 1.0)), Vector3(center.x, height, center.z))

static func _texture(kind: String) -> ImageTexture:
	if textures.has(kind):
		return textures[kind]
	var image := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(128):
			var u := float(x) / 127.0
			var v := float(y) / 63.0
			var dx := absf(u * 2.0 - 1.0)
			var dy := absf(v * 2.0 - 1.0)
			var color := Color.WHITE
			match kind:
				"contact":
					# Dense contact at the feet, a wider feathered penumbra.
					var a := (1.0 - smoothstep(0.78, 1.0, dx)) * (1.0 - smoothstep(0.30, 1.0, dy))
					var core := (1.0 - smoothstep(0.62, 0.91, dx)) * (1.0 - smoothstep(0.23, 0.80, dy))
					color = Color(0.045, 0.033, 0.043, a * 0.33 + core * 0.31)
				"pool":
					var r := Vector2(dx, dy).length()
					color = Color(1.0, 1.0, 1.0, (1.0 - smoothstep(0.10, 1.0, r)) * 0.075)
				"diffuser":
					# Three frosted luminous tubes in a recessed louvered troffer.
					var lane := fposmod(v * 3.0, 1.0)
					var tube := sin(lane * PI)
					var edge := smoothstep(0.0, 0.06, u) * smoothstep(0.0, 0.06, 1.0 - u)
					var l := (0.72 + 0.28 * pow(tube, 0.7)) * (0.78 + edge * 0.22)
					if lane < 0.035 or lane > 0.965:
						l = 0.47
					l *= 0.99 + 0.01 * sin(TAU * u * 12.0) * sin(TAU * v * 9.0)
					color = Color(l, l, l)
				"laminate_mask":
					# Only the cover perimeter has a faint reflected edge. Art
					# pixels and cache identity remain entirely untouched.
					var edge := 0.5 * (1.0 - smoothstep(0.008, 0.065, u)) + 0.5 * (1.0 - smoothstep(0.008, 0.05, v))
					color = Color(edge * 0.12, edge * 0.12, edge * 0.12, 1.0)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	var result := ImageTexture.create_from_image(image)
	textures[kind] = result
	return result

static func _stamp_material(kind: String, tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _texture(kind)
	mat.albedo_color = tint
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# Draw shadow after light pools; opaque geometry still depth-tests it.
	mat.render_priority = -1 if kind == "contact" else -2
	return mat

static func shadow_material() -> StandardMaterial3D:
	return _stamp_material("contact", Color.WHITE)

static func pool_material(tint: Color) -> StandardMaterial3D:
	return _stamp_material("pool", tint)

static func diffuser_material(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	mat.albedo_texture = _texture("diffuser")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat

static func gloss_plastic(mat: StandardMaterial3D) -> void:
	mat.roughness = 0.30
	mat.metallic = 0.0
	mat.metallic_specular = 0.46

static func laminate_cover(mat: StandardMaterial3D) -> void:
	mat.detail_enabled = true
	mat.detail_albedo = _texture("laminate")
	mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.detail_mask = _texture("laminate_mask")
