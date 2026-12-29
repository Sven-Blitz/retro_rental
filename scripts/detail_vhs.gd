extends SubViewportContainer
## A static 3D VHS slipcase or CD jewel case preview. The same decoded Plex cover is mapped to
## its front face; the isolated viewport renders only when its artwork/size changes.

var preview: SubViewport
var cover_material: StandardMaterial3D
var disc_case := false

func _ready() -> void:
	custom_minimum_size = Vector2(236, 250) if disc_case else Vector2(236, 290)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	preview = SubViewport.new()
	preview.name = "VHSPreviewViewport"
	preview.size = Vector2i(custom_minimum_size)
	preview.transparent_bg = true
	preview.own_world_3d = true
	preview.gui_disable_input = true
	preview.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(preview)
	var scene := Node3D.new()
	preview.add_child(scene)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.38 if disc_case else 2.80
	camera.position = Vector3(0, 0, 5)
	scene.add_child(camera)
	camera.current = true
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("b9cae5")
	environment.environment.ambient_light_energy = 0.65
	scene.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-32, 25, 0)
	light.light_energy = 0.9
	light.shadow_enabled = false
	scene.add_child(light)
	var case_model := Node3D.new()
	case_model.name = "CDJewelCase" if disc_case else "VHSCase"
	case_model.rotation_degrees = Vector3(8, -22, -3)
	scene.add_child(case_model)
	if disc_case:
		# Clear jewel-case frame, dark tray and a narrow ridged hinge/spine.
		_box(case_model, Vector3(1.92, 1.70, 0.14), Vector3.ZERO, Color("707985"))
		_box(case_model, Vector3(1.85, 1.63, 0.10), Vector3(0, 0, -0.055), Color("212630"))
		_box(case_model, Vector3(0.23, 1.65, 0.15), Vector3(-0.835, 0, 0.01), Color("252b34"))
		for n in range(15):
			_box(case_model, Vector3(0.18, 0.012, 0.012), Vector3(-0.835, -0.75 + float(n) * 0.107, 0.092), Color("69707a"))
		_box(case_model, Vector3(1.9, 0.028, 0.16), Vector3(0, 0.83, 0), Color("c1c9d4"))
		_box(case_model, Vector3(1.9, 0.028, 0.16), Vector3(0, -0.83, 0), Color("9199a5"))
	else:
		# The black cassette edge and thicker cardboard sleeve have real depth.
		_box(case_model, Vector3(1.52, 2.29, 0.31), Vector3(0.08, 0, -0.07), Color("20252d"))
		_box(case_model, Vector3(1.56, 2.34, 0.27), Vector3.ZERO, Color("444c59"))
		_box(case_model, Vector3(1.52, 0.035, 0.29), Vector3(0, 1.155, 0), Color("78808c"))
		_box(case_model, Vector3(1.52, 0.035, 0.29), Vector3(0, -1.155, 0), Color("222932"))
	var face := MeshInstance3D.new()
	face.name = "CoverArtwork"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.60, 1.60) if disc_case else Vector2(1.49, 2.24)
	face.mesh = quad
	face.position = Vector3(0.105, 0, 0.078) if disc_case else Vector3(0, 0, 0.138)
	cover_material = StandardMaterial3D.new()
	cover_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cover_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	cover_material.albedo_color = Color("244a80")
	face.material_override = cover_material
	case_model.add_child(face)
	preview.size_changed.connect(_refresh)
	visibility_changed.connect(_refresh)

func _box(parent: Node3D, dimensions: Vector3, location: Vector3, color: Color) -> void:
	var model := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	model.mesh = mesh
	model.position = location
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	model.material_override = material
	parent.add_child(model)

func set_cover(texture: Texture2D) -> void:
	if not is_instance_valid(cover_material):
		return
	cover_material.albedo_texture = texture
	cover_material.albedo_color = Color.WHITE if texture else Color("244a80")
	_refresh()

func _refresh() -> void:
	if is_instance_valid(preview):
		preview.render_target_update_mode = SubViewport.UPDATE_ONCE
