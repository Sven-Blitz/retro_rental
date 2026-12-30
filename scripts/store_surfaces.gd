extends RefCounted
## Small, original tileable textures; generated once and reused throughout the
## store. No external image requests or render-time texture generation.
static var textures: Dictionary = {}

static func texture(kind: String) -> ImageTexture:
	if textures.has(kind):
		return textures[kind]
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1991 + kind.hash()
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
				"walnut":
					# Small repeatable vertical veneer for the aisle endcaps.
					var fiber := sin(TAU * (u * 19.0 + 0.17 * sin(TAU * v)))
					var stripe := sin(TAU * (u * 6.0 + 0.08 * cos(TAU * v * 2.0)))
					color = Color("8c6f56").lightened(0.07 + fiber * 0.045 + stripe * 0.022)
				"vinyl":
					# Checkerboard linoleum and a soft terrazzo fleck in the lobby.
					var light_tile := (x / 64 == y / 64)
					color = Color("e3cbae") if light_tile else Color("6a344b")
					if rng.randf() < 0.13:
						noise += 0.058
					if x % 64 < 1 or y % 64 < 1:
						color = Color("593c4a")
				"plaster":
					# Soft painted stipple, kept neutral so each storefront retains its wall tint.
					var d := 0.96 + sin(TAU * (u * 9.0 + v * 5.0)) * 0.008
					color = Color(d, d, d)
				"ceiling":
					color = Color("e7decf")
					if rng.randf() < 0.09:
						noise -= 0.055
				"carpet_blue", "carpet_neon", "carpet_slate":
					var base: Color = {"carpet_blue": Color("264b78"), "carpet_neon": Color("332742"), "carpet_slate": Color("485963")}[kind]
					var fiber := sin(TAU * (u * 31.0 + v * 17.0)) * 0.009
					color = base.lightened(maxf(0.0, fiber)).darkened(maxf(0.0, -fiber))
					if kind == "carpet_blue" and (x + y * 3) % 29 == 0:
						color = color.lightened(0.10)
					elif kind == "carpet_neon" and (x - 32) * (x - 32) + (y - 32) * (y - 32) < 12:
						color = Color("a66394")
					elif kind == "carpet_slate" and (x % 64 == 0 or y % 64 == 0):
						color = color.darkened(0.11)
				"carpet":
					# Low-contrast Memphis shapes on plum carpet; legible covers
					# stay the focus. Tile motifs are sparse to limit TV shimmer.
					color = Color("352e31")
					if x >= 9 and x <= 28 and absf(float(y - 23) - sin(float(x - 9) * 0.33) * 4.0) < 1.7:
						color = Color("566d63")
					elif y >= 43 and y <= 57 and abs(x - 86) <= (y - 43) / 2:
						if y >= 55 or abs(x - 86) >= (y - 43) / 2 - 1:
							color = Color("795764")
					elif Vector2(x - 44, y - 100).length_squared() <= 15.0:
						color = Color("8b7655")
					elif x >= 101 and x <= 113 and absi(y - 100 - (x - 101) / 2) <= 1:
						color = Color("5d6876")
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
