extends Node3D

const Graphics := preload("res://quest/graphics.gd")
const APP := preload("res://scenes/main.tscn")
const PANEL_LAYER := 1 << 19
const PANEL_PIXELS := Vector2i(1280, 720)
const PANEL_METERS := Vector2(2.8, 1.575)
const WORLD_SCALE := 1.9
const TURN_DEGREES := 30.0
const DEFAULT_TRACKED_EYE_Y := 3.2
const MAX_SPAWN_EYE_Y := 6.6 # Keep comfortable clearance below the 8-unit ceiling.
const POINTER_IDLE := Color(0.55, 0.79, 1.0)
const POINTER_HIT := Color.GOLD

var app: Node3D
var app_view: SubViewport
var origin: XROrigin3D
var head: XRCamera3D
var left: XRController3D
var right: XRController3D
var panel: MeshInstance3D
var panel_hint: Label3D
var dot: MeshInstance3D
var beam: MeshInstance3D
var pointer_ink: StandardMaterial3D
var session: OpenXRInterface
var graphics: Node
var graphics_preset := Graphics.DEFAULT_PRESET
var next_preset := Graphics.DEFAULT_PRESET
var xr_native_scale := false
var diagnostics: Label3D
var diagnostics_enabled := false
var diagnostics_timer := 0.0
var graphics_notice := ""
var notice_timer := 0.0
var store_eye_lift := 0.0
var aligned_store_position := Vector3.INF
var manual_panel := false
var immersive := false
var turn_ready := true
var initial_panel := true
var has_panel_pointer := false
var last_pointer := Vector2.ZERO
var stick_scroll_cooldown := 0.0

func _ready() -> void:
	graphics_preset = Graphics.load_preset()
	next_preset = graphics_preset
	var xr := XRServer.find_interface("OpenXR") as OpenXRInterface
	# The native render target multiplier only works BEFORE XR initialization.
	# Android may initialize XR before this scene; in that case use the viewport's
	# bilinear scale instead, without restarting the running XR session.
	if xr != null and not xr.is_initialized():
		xr.render_target_size_multiplier = float(Graphics.PRESETS[graphics_preset]["scale"])
		xr_native_scale = true
	if xr == null or not (xr.is_initialized() or xr.initialize()):
		# Non-XR fallback also lets the shared start flow be checked headlessly.
		push_warning("No OpenXR session available; opening the standard interface.")
		add_child(APP.instantiate())
		return
	session = xr
	var profile: Dictionary = Graphics.PRESETS[graphics_preset]
	var viewport := get_viewport()
	viewport.msaa_3d = profile["msaa"]
	viewport.anisotropic_filtering_level = profile["aniso"]
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 1.0 if xr_native_scale else float(profile["scale"])
	xr.foveation_level = int(profile["foveation"])
	_build_stage()
	get_viewport().use_xr = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

func _build_stage(connect_plex: bool = true) -> void:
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
	left.button_pressed.connect(_left_button)
	diagnostics = Label3D.new()
	diagnostics.layers = PANEL_LAYER
	diagnostics.position = Vector3(0, -0.62, -2.2)
	diagnostics.pixel_size = 0.003
	diagnostics.font_size = 28
	diagnostics.outline_size = 8
	diagnostics.no_depth_test = true
	head.add_child(diagnostics)
	diagnostics.hide()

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

	pointer_ink = StandardMaterial3D.new()
	pointer_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pointer_ink.albedo_color = POINTER_IDLE

	beam = MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.006
	cylinder.bottom_radius = 0.006
	cylinder.height = 1.0
	cylinder.radial_segments = 6
	cylinder.rings = 0
	beam.mesh = cylinder
	beam.layers = PANEL_LAYER
	beam.material_override = pointer_ink
	beam.rotation.x = -PI * 0.5
	right.add_child(beam)
	beam.hide()

	dot = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.025
	sphere.height = 0.05
	sphere.radial_segments = 12
	sphere.rings = 6
	dot.mesh = sphere
	dot.layers = PANEL_LAYER
	dot.material_override = pointer_ink
	dot.hide()
	add_child(dot)

	app = APP.instantiate()
	app.quest_direct_store = true
	app.quest_fixture_detail = ["performance", "balanced", "quality", "quality"][graphics_preset]
	app_view.add_child(app)
	graphics = Graphics.new()
	add_child(graphics)
	graphics.setup(app)
	_set_panel_hint()
	if connect_plex:
		# Reuse the saved account and selection. First launch still needs Plex setup.
		app._open_plex.call_deferred(false)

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
	var state := session.get_session_state()
	var tracker := XRServer.get_tracker(&"head") as XRPositionalTracker
	var pose := tracker.get_pose(&"default") if tracker != null else null
	var tracking := (state in [OpenXRInterface.SESSION_STATE_VISIBLE, OpenXRInterface.SESSION_STATE_FOCUSED]
		and pose != null and pose.has_tracking_data)
	_sync_view(tracking)
	_update_graphics_hud(delta)
	if immersive:
		_move_in_store(delta)
		graphics.update(delta, head.global_position, graphics_preset)
	else:
		if graphics.layout_id != 0:
			graphics.reset()
		_forward_pointer()
		_forward_scroll(delta)
		_set_panel_hint()

func _sync_view(tracking: bool) -> void:
	if initial_panel and tracking:
		initial_panel = false
		store_eye_lift = eye_lift(head.position.y)
		_place_panel()
	if not _store_available():
		manual_panel = false
		if immersive:
			_show_panel()
	elif tracking and not immersive and not manual_panel:
		_enter_store()

static func eye_lift(tracked_y: float) -> float:
	# Raise the rig, not the headset pose: crouching and hand tracking stay 1:1.
	var base := tracked_y if tracked_y > 0.45 else DEFAULT_TRACKED_EYE_Y
	return minf(base * 2.0, MAX_SPAWN_EYE_Y) - tracked_y

func _set_panel_hint() -> void:
	var hint := "A / right trigger: select  •  B: back"
	if _store_available() and manual_panel and not _panel_has_back():
		hint = "A / right trigger: select  •  B: return to VR store"
	elif not _panel_has_back():
		hint = "A / right trigger: select  •  B: recenter"
	hint += "  •  X: graphics preset  •  Y: diagnostics"
	if panel_hint.text != hint:
		panel_hint.text = hint

func _left_button(button: String) -> void:
	if not left.get_is_active():
		return
	if button == "ax_button":
		next_preset = (next_preset + 1) % Graphics.PRESETS.size()
		if Graphics.save_preset(next_preset):
			graphics_notice = "%s selected — restart app to apply" % Graphics.PRESETS[next_preset]["name"]
		else:
			graphics_notice = "Could not save Quest graphics preset"
		notice_timer = 4.0
	elif button == "by_button":
		diagnostics_enabled = not diagnostics_enabled

func _update_graphics_hud(delta: float) -> void:
	notice_timer = maxf(0.0, notice_timer - delta)
	diagnostics_timer += delta
	if diagnostics_timer < 0.5 and notice_timer <= 0.0:
		return
	diagnostics_timer = 0.0
	diagnostics.visible = diagnostics_enabled or notice_timer > 0.0
	if not diagnostics.visible:
		return
	var fps := Engine.get_frames_per_second()
	var profile: Dictionary = Graphics.PRESETS[graphics_preset]
	var text := "%s | %d FPS | %.1f ms (FPS-derived)\nMSAA %dx | %.2fx requested | %s\n%d upgraded covers | ~%.0f MiB RGBA + mips" % [
		profile["name"], fps, 1000.0 / maxf(1.0, fps), 1 << int(profile["msaa"]),
		profile["scale"], str(session.get_render_target_size()), graphics.resident.size(), graphics.estimated_bytes() / 1048576.0]
	if notice_timer > 0.0:
		text += "\n" + graphics_notice
	diagnostics.text = text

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
	# Align on initial entry or when the shared store has explicitly repositioned.
	# Looking around while a menu is open must not reset the headset's heading.
	if not aligned_store_position.is_finite() or not flat.global_position.is_equal_approx(aligned_store_position):
		origin.rotation.y = flat.global_rotation.y - view_yaw(-head.basis.z, 0.0)
		var offset := origin.global_basis * head.position
		origin.global_position.x = flat.global_position.x - offset.x
		origin.global_position.z = flat.global_position.z - offset.z
	aligned_store_position = flat.global_position
	origin.global_position.y = store_eye_lift
	head.cull_mask = 1 | PANEL_LAYER
	immersive = true
	turn_ready = false
	panel.hide()
	_hide_pointer()
	app_view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _show_panel() -> void:
	immersive = false
	head.cull_mask = PANEL_LAYER
	app_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	panel.show()
	_hide_pointer()
	_place_panel()
	_set_panel_hint()

func _right_controller_active() -> bool:
	return is_instance_valid(right) and right.get_is_active()

func _panel_has_back() -> bool:
	return app != null and (app.store_overview.visible or app.settings_panel.visible or app.plex_panel.visible)

func _right_button(button: String) -> void:
	if not _right_controller_active() or not is_instance_valid(app):
		return
	if button == "by_button":
		# Use the shared app's canonical Back actions, rather than only
		# repositioning the panel or sending a potentially consumed key event.
		# Check modals first, even if the headset view has not switched yet.
		if app.store_overview.visible:
			app._close_store_overview()
		elif app.settings_panel.visible:
			app._close_settings()
		elif app.plex_panel.visible:
			app._plex_back()
		elif immersive and not app.full_store.route_target.is_empty():
			app.full_store.go_back()
		elif immersive:
			manual_panel = true
			_show_panel()
		elif _store_available() and not initial_panel:
			manual_panel = false
			_enter_store()
		else:
			_place_panel()
	elif button in ["trigger_click", "ax_button"]:
		# A and trigger share the same aimed selection in both modes.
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
		_snap_turn(-signf(turn) * TURN_DEGREES)
		turn_ready = false
	# The XR camera uses the runtime's orientation; use its current heading for walking too.
	flat.rotation.y = view_yaw(-head.global_basis.z, flat.rotation.y)
	var move := left.get_vector2(&"primary") if left.get_is_active() else Vector2.ZERO
	if move.length() > 0.24:
		var before := flat.global_position
		app.full_store._move_camera(Vector2(move.x, -move.y).limit_length(), Vector2.ZERO, minf(delta, 0.033) * 0.32)
		var displacement := flat.global_position - before
		origin.global_position += Vector3(displacement.x, 0, displacement.z)
	aligned_store_position = flat.global_position
	if not right.get_is_active():
		_hide_pointer()
		return
	var direction := -right.global_basis.z
	var target: Dictionary = app.full_store.ray_target(right.global_position, direction)
	var has_target := not target.is_empty()
	var distance := float(target["distance"]) if has_target else 1.1
	_draw_pointer(distance, has_target)

static func view_yaw(facing: Vector3, fallback: float) -> float:
	if Vector2(facing.x, facing.z).length_squared() <= 0.01:
		return fallback
	return atan2(-facing.x, -facing.z)

func _snap_turn(degrees: float) -> void:
	var pivot := head.global_position
	origin.rotate_y(deg_to_rad(degrees))
	var correction := pivot - head.global_position
	origin.global_position += Vector3(correction.x, 0.0, correction.z)

func _draw_pointer(distance: float, has_target: bool) -> void:
	var tip := maxf(0.05, distance - 0.035)
	beam.position.z = -tip * 0.5
	beam.scale.y = tip
	pointer_ink.albedo_color = POINTER_HIT if has_target else POINTER_IDLE
	beam.show()
	dot.visible = has_target
	if has_target:
		dot.global_position = right.to_global(Vector3(0.0, 0.0, -tip))

func _hide_pointer() -> void:
	beam.hide()
	dot.hide()

func _controller_panel_hit() -> Dictionary:
	if not _right_controller_active():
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
	return {"pixel": uv * Vector2(PANEL_PIXELS), "distance": distance}

func _forward_pointer() -> void:
	var hit := _controller_panel_hit()
	if not right.get_is_active():
		_hide_pointer()
	elif hit.is_empty():
		_draw_pointer(1.1, false)
	if hit.is_empty():
		if has_panel_pointer:
			_send_hover(Vector2(-1, -1))
		has_panel_pointer = false
		return
	has_panel_pointer = true
	_draw_pointer(float(hit["distance"]), true)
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
