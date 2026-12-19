extends Node3D

const APP := preload("res://scenes/main.tscn")
const PANEL_LAYER := 1 << 19
const PANEL_PIXELS := Vector2i(1280, 720)
const PANEL_METERS := Vector2(2.8, 1.575)
const WORLD_SCALE := 1.9
const TURN_DEGREES := 30.0

var app: Node3D
var app_view: SubViewport
var origin: XROrigin3D
var head: XRCamera3D
var left: XRController3D
var right: XRController3D
var panel: MeshInstance3D
var panel_hint: Label3D
var dot: MeshInstance3D
var immersive := false
var turn_ready := true
var initial_panel := true
var has_panel_pointer := false
var last_pointer := Vector2.ZERO
var stick_scroll_cooldown := 0.0

func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr == null or not (xr.is_initialized() or xr.initialize()):
		# Non-XR fallback also lets the shared start flow be checked headlessly.
		push_warning("No OpenXR session available; opening the standard interface.")
		add_child(APP.instantiate())
		return
	_build_stage()
	get_viewport().use_xr = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

func _build_stage() -> void:
	XRServer.world_scale = WORLD_SCALE
	origin = XROrigin3D.new()
	add_child(origin)
	head = XRCamera3D.new()
	head.near = 0.06
	head.far = 220.0
	head.cull_mask = PANEL_LAYER
	origin.add_child(head)
	head.current = true
	left = _controller(&"left_hand")
	right = _controller(&"right_hand")
	right.button_pressed.connect(_right_button)

	app_view = SubViewport.new()
	app_view.size = PANEL_PIXELS
	app_view.world_3d = get_viewport().find_world_3d()
	app_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	app_view.handle_input_locally = true
	add_child(app_view)
	panel = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = PANEL_METERS
	panel.mesh = quad
	panel.layers = PANEL_LAYER
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = app_view.get_texture()
	panel.material_override = material
	add_child(panel)
	panel.global_position = Vector3(0, 3.0, -3.5)
	panel_hint = Label3D.new()
	panel_hint.layers = PANEL_LAYER
	panel_hint.position.y = -0.91
	panel_hint.font_size = 38
	panel_hint.pixel_size = 0.0045
	panel.add_child(panel_hint)

	dot = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.014
	sphere.height = 0.028
	var color := StandardMaterial3D.new()
	color.albedo_color = Color.GOLD
	color.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material = color
	dot.mesh = sphere
	dot.layers = PANEL_LAYER
	dot.hide()
	add_child(dot)

	app = APP.instantiate()
	app_view.add_child(app)
	_set_panel_hint()

func _controller(hand: StringName) -> XRController3D:
	var controller := XRController3D.new()
	controller.tracker = hand
	controller.pose = &"aim"
	origin.add_child(controller)
	return controller

func _store_available() -> bool:
	return app != null and is_instance_valid(app.full_store) and app.full_store.active and app.full_store.interaction_enabled

func _process(delta: float) -> void:
	if not is_instance_valid(app_view):
		return
	var flat_camera := app_view.get_camera_3d()
	if flat_camera != null and flat_camera.cull_mask & PANEL_LAYER:
		flat_camera.cull_mask &= ~PANEL_LAYER
	if initial_panel and head.position.length_squared() > 0.05:
		initial_panel = false
		_place_panel()
	if immersive and not _store_available():
		_show_panel()
	if immersive:
		_move_in_store(delta)
	else:
		_forward_pointer()
		_forward_scroll(delta)
		_set_panel_hint()

func _set_panel_hint() -> void:
	var hint := "Point and pull right trigger  •  B: recenter"
	if _store_available():
		hint = "B: enter the VR store  •  Right trigger: select"
	if panel_hint.text != hint:
		panel_hint.text = hint

func _place_panel() -> void:
	var facing := -head.global_basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.01:
		facing = Vector3.FORWARD
	facing = facing.normalized()
	panel.global_position = head.global_position + facing * 3.15
	panel.look_at(panel.global_position - facing, Vector3.UP, true)

func _enter_store() -> void:
	if not _store_available():
		return
	var flat: Camera3D = app.full_store.camera
	if app.full_store.browsing:
		app.full_store.go_back()
	origin.rotation = Vector3(0.0, flat.rotation.y - head.rotation.y, 0.0)
	var offset := head.global_position - origin.global_position
	origin.global_position = Vector3(flat.global_position.x - offset.x, 0, flat.global_position.z - offset.z)
	head.cull_mask = 1 | PANEL_LAYER
	immersive = true
	turn_ready = false
	panel.hide()
	dot.hide()
	app_view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _show_panel() -> void:
	immersive = false
	head.cull_mask = PANEL_LAYER
	app_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	panel.show()
	_place_panel()
	_set_panel_hint()

func _right_button(button: String) -> void:
	if not right.get_is_active():
		return
	if button == "by_button":
		if immersive:
			_show_panel()
		elif _store_available():
			_enter_store()
		else:
			_place_panel()
	elif button == "trigger_click":
		if immersive and _store_available():
			app.full_store.select_ray(right.global_position, -right.global_basis.z)
		elif not immersive:
			var hit := _controller_panel_hit()
			if not hit.is_empty():
				_click_panel(hit["pixel"])

func _move_in_store(delta: float) -> void:
	var flat: Camera3D = app.full_store.camera
	var turn := right.get_vector2(&"primary").x if right.get_is_active() else 0.0
	if absf(turn) < 0.28:
		turn_ready = true
	elif absf(turn) > 0.68 and turn_ready:
		var pivot := head.global_position
		origin.rotate_y(deg_to_rad(-signf(turn) * TURN_DEGREES))
		var correction := pivot - head.global_position
		origin.global_position += Vector3(correction.x, 0, correction.z)
		turn_ready = false
	var facing := -head.global_basis.z
	if Vector2(facing.x, facing.z).length_squared() > 0.01:
		flat.rotation.y = atan2(-facing.x, -facing.z)
	var move := left.get_vector2(&"primary") if left.get_is_active() else Vector2.ZERO
	if move.length() > 0.24:
		var before := flat.global_position
		app.full_store._move_camera(Vector2(move.x, -move.y).limit_length(), Vector2.ZERO, minf(delta, 0.033) * 0.32)
		var displacement := flat.global_position - before
		origin.global_position += Vector3(displacement.x, 0, displacement.z)
	# A small pointer dot gives depth feedback without drawing through a rack.
	dot.hide()
	if right.get_is_active():
		var target: Dictionary = app.full_store.ray_target(right.global_position, -right.global_basis.z)
		if not target.is_empty():
			dot.global_position = right.global_position - right.global_basis.z * maxf(0.07, float(target["distance"]) - 0.025)
			dot.show()

func _controller_panel_hit() -> Dictionary:
	if not right.get_is_active():
		return {}
	return panel_hit(panel.global_transform, right.global_position, -right.global_basis.z)

static func panel_hit(plane: Transform3D, ray_start: Vector3, direction: Vector3) -> Dictionary:
	var inverse := plane.affine_inverse()
	var local_origin := inverse * ray_start
	var local_direction := inverse.basis * direction
	if local_direction.z >= -0.001:
		return {}
	var distance := -local_origin.z / local_direction.z
	if distance <= 0.0 or distance > 16.0:
		return {}
	var hit := local_origin + local_direction * distance
	var uv := Vector2(hit.x / PANEL_METERS.x + 0.5, 0.5 - hit.y / PANEL_METERS.y)
	if not Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv):
		return {}
	return {"pixel": uv * Vector2(PANEL_PIXELS), "world": plane * Vector3(hit.x, hit.y, 0.02)}

func _forward_pointer() -> void:
	var hit := _controller_panel_hit()
	dot.visible = not hit.is_empty()
	if hit.is_empty():
		if has_panel_pointer:
			_send_hover(Vector2(-1, -1))
		has_panel_pointer = false
		return
	has_panel_pointer = true
	dot.global_position = hit["world"]
	var pixel: Vector2 = hit["pixel"]
	if pixel.distance_squared_to(last_pointer) >= 1.0:
		_send_hover(pixel)

func _send_hover(pixel: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pixel
	event.global_position = pixel
	event.relative = pixel - last_pointer
	last_pointer = pixel
	app_view.push_input(event, true)

func _click_panel(pixel: Vector2, mouse_button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pixel
		event.global_position = pixel
		event.button_index = mouse_button
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed and mouse_button == MOUSE_BUTTON_LEFT else 0
		app_view.push_input(event, true)

func _forward_scroll(delta: float) -> void:
	stick_scroll_cooldown = maxf(0.0, stick_scroll_cooldown - delta)
	if not has_panel_pointer or not right.get_is_active() or stick_scroll_cooldown > 0.0:
		return
	var scroll := right.get_vector2(&"primary").y
	if absf(scroll) > 0.60:
		_click_panel(last_pointer, MOUSE_BUTTON_WHEEL_UP if scroll > 0.0 else MOUSE_BUTTON_WHEEL_DOWN)
		stick_scroll_cooldown = 0.11
