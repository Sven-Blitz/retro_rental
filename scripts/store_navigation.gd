extends Control
## Shared first-person input for the native store. Only enabled while a room owns input.
signal motion_requested(move: Vector2, look_degrees: Vector2, delta: float)
signal browse_requested(direction: Vector2i)
signal select_requested
## A phone tap uses the actual screen coordinate, not the remote crosshair.
signal case_tapped(point: Vector2)
signal back_requested
signal jump_requested(direction: int)
signal settings_requested
signal touch_mode_changed(enabled: bool)

const STICK_DEADZONE := 0.20
const TURN_SPEED := 105.0
const TOUCH_SENSITIVITY := 0.17
const TAP_DISTANCE := 12.0
const TAP_DURATION_MS := 350
const BROWSE_DELAY := 0.32
const BROWSE_REPEAT := 0.13

var enabled := false
var browsing := false
var touch_mode := false
var digital: Dictionary = {}
var move_finger := -1
var look_finger := -1
var joystick := Vector2.ZERO
var swipe := Vector2.ZERO
var look_start := Vector2.ZERO
var look_travel := 0.0
var look_started := 0
var touch_ui: Array[Control] = []
var last_browse := Vector2i.ZERO
var browse_wait := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_mode = DisplayServer.is_touchscreen_available()
	resized.connect(_reset_input)
	Input.joy_connection_changed.connect(_joy_connection_changed)
	visible = false

func set_enabled(value: bool) -> void:
	if enabled != value:
		_reset_input()
	enabled = value
	visible = value
	queue_redraw()

func set_browsing(value: bool) -> void:
	if browsing == value:
		return
	browsing = value
	_reset_input()
	queue_redraw()

func _reset_input() -> void:
	digital.clear()
	move_finger = -1
	look_finger = -1
	look_travel = 0.0
	joystick = Vector2.ZERO
	swipe = Vector2.ZERO
	last_browse = Vector2i.ZERO
	browse_wait = 0.0
	queue_redraw()

func _joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected:
		_reset_input()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset_input()

func _set_touch_mode(value: bool) -> void:
	if touch_mode == value:
		return
	touch_mode = value
	_reset_input()
	touch_mode_changed.emit(value)
	queue_redraw()

func _radius() -> float:
	return clampf(minf(size.x, size.y) * 0.12, 44.0, 84.0)

func _joystick_center() -> Vector2:
	var radius := _radius()
	return Vector2(radius + 32.0, size.y - radius - 110.0)

func _update_joystick(point: Vector2) -> void:
	joystick = ((point - _joystick_center()) / _radius()).limit_length()
	queue_redraw()

func _deadzone(value: Vector2) -> Vector2:
	var magnitude := value.length()
	if magnitude <= STICK_DEADZONE:
		return Vector2.ZERO
	return value.normalized() * clampf((magnitude - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)

func _draw() -> void:
	if not enabled or browsing:
		return
	var center := size * 0.5
	draw_line(center - Vector2(7, 0), center + Vector2(7, 0), Color(1, 1, 1, 0.85), 2.0, true)
	draw_line(center - Vector2(0, 7), center + Vector2(0, 7), Color(1, 1, 1, 0.85), 2.0, true)
	if not touch_mode:
		return
	var origin := _joystick_center()
	var radius := _radius()
	draw_circle(origin, radius, Color(0.04, 0.07, 0.13, 0.56), true, -1.0, true)
	draw_arc(origin, radius, 0.0, TAU, 48, Color(0.85, 0.92, 1, 0.72), 2.0, true)
	draw_circle(origin + joystick * radius * 0.65, radius * 0.35, Color(0.5, 0.84, 0.95, 0.80), true, -1.0, true)
	var font := ThemeDB.fallback_font
	draw_string(font, origin + Vector2(-radius, -radius - 10), "MOVE", HORIZONTAL_ALIGNMENT_CENTER, radius * 2, 18, Color.WHITE)
	draw_string(font, Vector2(size.x * 0.5, size.y - 112), "DRAG TO LOOK  /  TAP A COVER", HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.47, 18, Color(1, 1, 1, 0.8))

# Leave actual toolbar buttons and information panels to their normal UI input.
# The rest of the viewport, including the left half, supports tapping covers.
func _touch_over_ui(point: Vector2) -> bool:
	for control in touch_ui:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(point):
			return true
	return false

func _touch_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed:
			_set_touch_mode(true)
			var point: Vector2 = event.position
			if _touch_over_ui(point):
				return false
			if not browsing and move_finger == -1 and point.distance_to(_joystick_center()) <= _radius() * 1.25:
				move_finger = event.index
				_update_joystick(point)
				return true
			if look_finger == -1:
				look_finger = event.index
				look_start = point
				look_travel = 0.0
				look_started = Time.get_ticks_msec()
				return true
		else:
			if event.index == move_finger:
				move_finger = -1
				joystick = Vector2.ZERO
				queue_redraw()
				return true
			if event.index == look_finger:
				look_finger = -1
				if not event.canceled and look_travel < TAP_DISTANCE and event.position.distance_to(look_start) < TAP_DISTANCE and Time.get_ticks_msec() - look_started < TAP_DURATION_MS and not _touch_over_ui(event.position):
					case_tapped.emit(event.position)
				return true
	elif event is InputEventScreenDrag:
		if event.index == move_finger:
			_update_joystick(event.position)
			return true
		if event.index == look_finger:
			var was_dragging := look_travel >= TAP_DISTANCE
			look_travel += event.relative.length()
			# Do not rotate for small finger jitter while tapping, or move
			# the camera while a remote-style shelf selection is active.
			if not browsing and look_travel >= TAP_DISTANCE:
				var delta: Vector2 = event.relative if was_dragging else event.position - look_start
				swipe += delta * TOUCH_SENSITIVITY * 1280.0 / maxf(size.x, 1.0)
			return true
	return false

func _digital_direction(event: InputEvent) -> Vector2i:
	if event is InputEventJoypadButton:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: return Vector2i.LEFT
			JOY_BUTTON_DPAD_RIGHT: return Vector2i.RIGHT
			JOY_BUTTON_DPAD_UP: return Vector2i.UP
			JOY_BUTTON_DPAD_DOWN: return Vector2i.DOWN
	if event.is_action("ui_left"):
		return Vector2i.LEFT
	if event.is_action("ui_right"):
		return Vector2i.RIGHT
	if event.is_action("ui_up"):
		return Vector2i.UP
	if event.is_action("ui_down"):
		return Vector2i.DOWN
	return Vector2i.ZERO

func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if _touch_event(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion:
		if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
			if absf(event.axis_value) > STICK_DEADZONE:
				_set_touch_mode(false)
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if event.is_pressed() and not event.is_echo():
		_set_touch_mode(false)
	var direction := _digital_direction(event)
	if direction != Vector2i.ZERO:
		var token := "key:%s:%s" % [event.device, event.keycode] if event is InputEventKey else "joy:%s:%s" % [event.device, event.button_index]
		if event.is_pressed() and not event.is_echo():
			digital[token] = direction
			# Make a brief tap responsive, even if press and release arrive in one frame.
			if browsing:
				last_browse = direction
				browse_wait = BROWSE_DELAY
				browse_requested.emit(direction)
			else:
				motion_requested.emit(Vector2(0, direction.y), Vector2(direction.x * 5.0, 0), 0.045)
		elif not event.is_pressed():
			digital.erase(token)
	elif event.is_pressed() and not event.is_echo():
		if (event is InputEventKey and event.keycode == KEY_MENU) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START):
			settings_requested.emit()
		elif event.is_action_pressed("ui_accept") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A):
			select_requested.emit()
		elif event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B):
			back_requested.emit()
		elif event.is_action_pressed("ui_page_down") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_RIGHT_SHOULDER):
			jump_requested.emit(1)
		elif event.is_action_pressed("ui_page_up") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_LEFT_SHOULDER):
			jump_requested.emit(-1)
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()

func _sticks() -> Array[Vector2]:
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	for device in Input.get_connected_joypads():
		var candidate_left := _deadzone(Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)))
		var candidate_right := _deadzone(Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)))
		if candidate_left.length_squared() > left.length_squared():
			left = candidate_left
		if candidate_right.length_squared() > right.length_squared():
			right = candidate_right
	return [left, right]

func _process(delta: float) -> void:
	if not enabled:
		return
	var dt := minf(delta, 0.05)
	var arrows := Vector2.ZERO
	for direction in digital.values():
		arrows += Vector2(direction)
	arrows = arrows.clamp(Vector2(-1, -1), Vector2.ONE)
	var sticks := _sticks()
	if browsing:
		var navigation := arrows + sticks[0]
		var direction := Vector2i.ZERO
		if navigation.length() > 0.55:
			if absf(navigation.x) >= absf(navigation.y):
				direction.x = 1 if navigation.x > 0.0 else -1
			else:
				direction.y = 1 if navigation.y > 0.0 else -1
		if direction != last_browse:
			last_browse = direction
			browse_wait = BROWSE_DELAY
			if direction != Vector2i.ZERO:
				browse_requested.emit(direction)
		elif direction != Vector2i.ZERO:
			browse_wait -= dt
			if browse_wait <= 0.0:
				browse_wait = BROWSE_REPEAT
				browse_requested.emit(direction)
		return
	var movement := (Vector2(0, arrows.y) + sticks[0] + _deadzone(joystick)).limit_length()
	var look := (Vector2(arrows.x, 0) + sticks[1]).limit_length() * TURN_SPEED * dt + swipe
	swipe = Vector2.ZERO
	if movement != Vector2.ZERO or look != Vector2.ZERO:
		motion_requested.emit(movement, look, dt)
