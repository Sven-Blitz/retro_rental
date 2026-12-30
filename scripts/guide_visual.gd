extends RefCounted
## Original, world-space floating chevrons. The navigation grid stays on the
## floor; only the visual trail is raised, so walking and rerouting are unchanged.
const HOVER_HEIGHT := 1.12
const GOAL_HEIGHT := 1.86
const SPACING := 1.35
const FIRST_DISTANCE := 0.85
const CLEARANCE_AT_GOAL := 0.62
const FILL_COLOR := Color(0.23, 0.90, 0.85, 0.52)
const EDGE_COLOR := Color("8af8ec")
const CHEVRON := [
	Vector2(0, 0.38), Vector2(-0.34, -0.24), Vector2(-0.34, -0.40),
	Vector2(0, -0.06), Vector2(0.34, -0.40), Vector2(0.34, -0.24),
]

static func material(color: Color, billboard: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return mat

static func samples(path: PackedVector3Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if path.size() < 2:
		return result
	var total := 0.0
	for i in range(path.size() - 1):
		total += Vector2(path[i + 1].x - path[i].x, path[i + 1].z - path[i].z).length()
	var distance := FIRST_DISTANCE
	var traversed := 0.0
	for i in range(path.size() - 1):
		var a := path[i]
		var b := path[i + 1]
		var delta := Vector3(b.x - a.x, 0, b.z - a.z)
		var length := delta.length()
		if length < 0.0001:
			continue
		var forward := delta / length
		while distance <= traversed + length and distance <= total - CLEARANCE_AT_GOAL:
			var center := a + forward * (distance - traversed)
			center.y = HOVER_HEIGHT
			result.append({"center": center, "forward": forward})
			distance += SPACING
		traversed += length
	return result

static func _quad(vertices: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	vertices.append_array(PackedVector3Array([a, b, c, a, c, d]))

static func _chevron(fill: PackedVector3Array, edges: PackedVector3Array, center: Vector3, forward: Vector3) -> void:
	var side := Vector3(-forward.z, 0, forward.x)
	# A 30-degree pitch presents the floating chevrons to a viewer approaching
	# from behind. They are genuine world-space meshes, not screen-space UI.
	var slope := forward * 0.8660254 + Vector3.UP * 0.5
	var normal := side.cross(slope).normalized()
	var points := PackedVector3Array()
	for point in CHEVRON:
		points.append(center + side * point.x + slope * point.y)
	_quad(fill, points[0], points[1], points[2], points[3])
	_quad(fill, points[0], points[3], points[4], points[5])
	for i in range(points.size()):
		var a := points[i] + normal * 0.006
		var b := points[(i + 1) % points.size()] + normal * 0.006
		var thickness := (b - a).normalized().cross(normal) * 0.013
		_quad(edges, a - thickness, b - thickness, b + thickness, a + thickness)

static func _surface(mesh: ArrayMesh, vertices: PackedVector3Array, mat: Material) -> void:
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

static func trail(path: PackedVector3Array, toward: Vector3) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if path.is_empty():
		return mesh
	var fill := PackedVector3Array()
	var edges := PackedVector3Array()
	for sample in samples(path):
		_chevron(fill, edges, sample["center"], sample["forward"])
	# The final hovering arrow faces the selected rack, including when the
	# player is already standing at the destination.
	var goal := path[-1]
	goal.y = HOVER_HEIGHT
	var direction := Vector3(toward.x, 0, toward.z).normalized()
	if direction.is_zero_approx():
		direction = Vector3.FORWARD
	_chevron(fill, edges, goal, direction)
	_surface(mesh, fill, material(FILL_COLOR))
	_surface(mesh, edges, material(EDGE_COLOR))
	return mesh

static func diamond() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var points := [Vector3(0, 0.32, 0), Vector3(0.32, 0, 0), Vector3(0, -0.32, 0), Vector3(-0.32, 0, 0)]
	for i in range(4):
		var a: Vector3 = points[i]
		var b: Vector3 = points[(i + 1) % 4]
		_quad(vertices, a, b, b * 0.81, a * 0.81)
	_surface(mesh, vertices, material(EDGE_COLOR, true))
	return mesh
