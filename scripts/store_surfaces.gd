extends RefCounted
## Small, original tileable textures; generated once and reused throughout the
## store. No external image requests or render-time texture generation.
static var textures: Dictionary = {}

static func texture(kind: String) -> ImageTexture:
	if textures.has(kind):
		return textures[kind]
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1995 + kind.hash()
	for y in range(128):
		for x in range(128):
			var u := float(x) / 128.0
			var v := float(y) / 128.0
			var noise := rng.randf_range(-0.014, 0.014)
			var color := Color("e6ddc8")
			match kind:
				"maple":
					# Seamless laminated wood grain running across the shelf.
					var wave := sin(TAU * (v * 18.0 + sin(TAU * u * 2.0) * 0.14))
					var grain := wave * 0.027 + sin(TAU * (v * 43.0 + u * 3.0)) * 0.012
					color = Color("d2bb96").lightened(maxf(0.0, grain))
					color = color.darkened(maxf(0.0, -grain))
				"vinyl":
					# Commercial cream/blue-gray vinyl tiles and narrow seams.
					var quadrant := (x / 64 + y / 64) % 2
					color = Color("c7c2aa") if quadrant == 0 else Color("a6b6bf")
					var fleck := sin(TAU * (u * 7.0 + v * 5.0)) * sin(TAU * (u * 4.0 - v * 9.0))
					noise += fleck * 0.025
					if x % 64 < 1 or y % 64 < 1:
						color = Color("71808a")
				"ceiling":
					color = Color("dfded4")
					if rng.randf() < 0.09:
						noise -= 0.055
				"carpet":
					color = Color("263951")
					# Discrete flecks and a sparse repeating zig-zag in the original
					# navy, teal and gold palette rather than a noisy photo pattern.
					var dx := posmod(x + (y / 32) * 16, 32) - 16
					var dy := posmod(y, 32) - 16
					if abs(dx) + abs(dy) < 3:
						color = Color("ac925c")
					elif abs(dx) + abs(dy) < 6:
						color = Color("3d6472")
					noise += (0.006 if (x + y) % 2 == 0 else -0.006)
			image.set_pixel(x, y, Color(clampf(color.r + noise, 0, 1), clampf(color.g + noise, 0, 1), clampf(color.b + noise, 0, 1)))
	image.generate_mipmaps()
	var result := ImageTexture.create_from_image(image)
	textures[kind] = result
	return result

static func material(kind: String, repeats: Vector2, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = tint
	result.albedo_texture = texture(kind)
	result.uv1_scale = Vector3(repeats.x, repeats.y, 1)
	result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	result.roughness = 0.92 if kind != "vinyl" else 0.78
	return result
