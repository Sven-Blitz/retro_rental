extends RefCounted
## Shared original retail fixture meshes. Each face is a real three-dimensional
## open grid and three or four independent wire baskets, not a texture over a solid box.
## Build once per detail level; small spatial batches instance the result.
const HALF_WIDTH := 5.32
const BASE_Y := 0.38
const ROW_STEP := 1.2
const CASE_LEAN := -0.13
const FRONT_DEPTH := 1.13
const REAR_TOP := 0.60
const REAR_SLOPE := 0.075
static var _cache: Dictionary = {}

static func top_height(tiers: int) -> float:
	return 5.18 - float(4 - tiers) * ROW_STEP

static func rear_depth(y: float) -> float:
	return REAR_TOP + (5.18 - y) * REAR_SLOPE

static func front_depth(level: int) -> float:
	return FRONT_DEPTH + float(3 - level) * 0.09

static func wire_source(sides: int, capped: bool = false) -> CylinderMesh:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = sides
	cylinder.rings = 0
	# Wires end inside adjoining welds; hidden cap triangles are unnecessary.
	cylinder.cap_top = capped
	cylinder.cap_bottom = capped
	return cylinder

# Cylinder axis is Y; build a local orthogonal frame, preserving smooth rod
# normals under nonuniform scaling. The material is applied by the instance.
static func rod(builder: SurfaceTool, source: Mesh, a: Vector3, b: Vector3, diameter: float) -> void:
	var axis := b - a
	if axis.length_squared() < 0.000001:
		return
	var y := axis.normalized()
	var helper := Vector3.RIGHT if absf(y.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var x := helper.cross(y).normalized()
	var z := x.cross(y).normalized()
	var basis := Basis(x * diameter, y * axis.length(), z * diameter)
	builder.append_from(source, 0, Transform3D(basis, (a + b) * 0.5))

static func box(builder: SurfaceTool, cube: Mesh, center: Vector3, size: Vector3) -> void:
	builder.append_from(cube, 0, Transform3D(Basis.IDENTITY.scaled(size), center))

static func face(preset: String, tiers: int = 4) -> ArrayMesh:
	var key := "%s_%d" % [preset, tiers]
	if _cache.has(key):
		return _cache[key]
	var top := top_height(tiers)
	var header_z := rear_depth(top)
	var quality := preset == "quality"
	var performance := preset == "performance"
	var wire := wire_source(4 if performance else (8 if quality else 6))
	var structural := wire_source(6 if not quality else 8, true)
	var cube := BoxMesh.new()
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Tubular steel uprights and folded feet anchor the display.
	for x in [-HALF_WIDTH, 0.0, HALF_WIDTH]:
		rod(builder, structural, Vector3(x, 0.06, rear_depth(0.06)), Vector3(x, top, header_z), 0.12)
		if x != 0.0:
			box(builder, cube, Vector3(x, 0.095, 1.0), Vector3(0.22, 0.16, 0.68))
			rod(builder, structural, Vector3(x, 0.12, 1.24), Vector3(x, 0.74, rear_depth(0.74)), 0.095)
	for y in [0.22, top - 0.01]:
		rod(builder, structural, Vector3(-HALF_WIDTH, y, rear_depth(y)), Vector3(HALF_WIDTH, y, rear_depth(y)), 0.11)
	# Full-height welded grid. The openings remain visible between covers.
	var columns := 18 if performance else (36 if quality else 26)
	var levels := roundi(float(8 if performance else (17 if quality else 12)) * tiers / 4.0)
	for i in range(1, columns):
		var x := lerpf(-HALF_WIDTH, HALF_WIDTH, float(i) / columns)
		rod(builder, wire, Vector3(x, 0.22, rear_depth(0.22)), Vector3(x, top - 0.01, rear_depth(top - 0.01)), 0.045)
	for i in range(1, levels):
		var y := lerpf(0.22, top - 0.01, float(i) / levels)
		rod(builder, wire, Vector3(-HALF_WIDTH, y, rear_depth(y)), Vector3(HALF_WIDTH, y, rear_depth(y)), 0.045)
	# Each tier has an open, welded floor, folded front lip and retaining rail.
	# The wire runs beneath the cases; no solid shelves or rear boards exist.
	for level in range(tiers):
		var y := BASE_Y + float(level) * ROW_STEP
		var rear := rear_depth(y)
		var front := front_depth(level)
		for depth_fraction in [0.0, 0.5, 1.0]:
			var z := lerpf(rear, front, depth_fraction)
			rod(builder, wire, Vector3(-HALF_WIDTH, y, z), Vector3(HALF_WIDTH, y, z), 0.063 if depth_fraction == 1.0 else 0.048)
		rod(builder, wire, Vector3(-HALF_WIDTH, y + 0.18, front + 0.035), Vector3(HALF_WIDTH, y + 0.18, front + 0.035), 0.06)
		var floor_divisions := 14 if performance else (32 if quality else 24)
		for i in range(floor_divisions + 1):
			var x := lerpf(-HALF_WIDTH, HALF_WIDTH, float(i) / floor_divisions)
			rod(builder, wire, Vector3(x, y, rear), Vector3(x, y, front), 0.045)
			rod(builder, wire, Vector3(x, y, front), Vector3(x, y + 0.18, front + 0.035), 0.045)
		# Triangular shelf brackets transfer the load to the rear frame.
		for x in [-HALF_WIDTH, 0.0, HALF_WIDTH]:
			rod(builder, structural, Vector3(x, y, front), Vector3(x, y - 0.18, rear_depth(y - 0.18)), 0.078)
	# Slim mounts for genre header boards.
	for x in [-1.6, 1.6]:
		rod(builder, structural, Vector3(x, top - 0.01, header_z), Vector3(x, top + 0.54, 0.84), 0.085)
	var mesh := builder.commit()
	_cache[key] = mesh
	return mesh

static func promotional() -> ArrayMesh:
	if _cache.has("promotional"):
		return _cache["promotional"]
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wire := wire_source(6)
	var width := 3.26
	for x in [-width, 0.0, width]:
		rod(builder, wire, Vector3(x, 0.79, 0.22), Vector3(x, 4.18, 0.22), 0.12)
	for i in range(19):
		var x := lerpf(-width, width, float(i) / 18)
		rod(builder, wire, Vector3(x, 0.79, 0.22), Vector3(x, 3.94, 0.22), 0.045)
	for i in range(9):
		var y := lerpf(0.79, 3.94, float(i) / 8)
		rod(builder, wire, Vector3(-width, y, 0.22), Vector3(width, y, 0.22), 0.05)
	for z in [0.22, 0.43, 0.64]:
		rod(builder, wire, Vector3(-width, 2.61, z), Vector3(width, 2.61, z), 0.055)
	rod(builder, wire, Vector3(-width, 2.77, 0.66), Vector3(width, 2.77, 0.66), 0.055)
	for i in range(16):
		var x := lerpf(-width, width, float(i) / 15)
		rod(builder, wire, Vector3(x, 2.61, 0.22), Vector3(x, 2.61, 0.64), 0.045)
		rod(builder, wire, Vector3(x, 2.61, 0.64), Vector3(x, 2.77, 0.66), 0.045)
	var mesh := builder.commit()
	_cache["promotional"] = mesh
	return mesh
