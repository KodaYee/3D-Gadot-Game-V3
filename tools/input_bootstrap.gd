@tool
class_name InputBootstrap extends RefCounted
## Default input map. Used at runtime (adds missing actions) and by tools/setup_input_map.gd
## (writes them into Project Settings > Input Map so you can see and edit them).

## Returns [action, key/mouse events, controller events, deadzone] entries
static func defaults() -> Array:
	return [
		[&"move_left", [_key(KEY_A)], [_axis(JOY_AXIS_LEFT_X, -1.0)], 0.15],
		[&"move_right", [_key(KEY_D)], [_axis(JOY_AXIS_LEFT_X, 1.0)], 0.15],
		[&"move_up", [_key(KEY_W)], [_axis(JOY_AXIS_LEFT_Y, -1.0)], 0.15],
		[&"move_down", [_key(KEY_S)], [_axis(JOY_AXIS_LEFT_Y, 1.0)], 0.15],
		[&"walk_modifier", [_key(KEY_CTRL)], [], 0.5],
		[&"look_left", [], [_axis(JOY_AXIS_RIGHT_X, -1.0)], 0.15],
		[&"look_right", [], [_axis(JOY_AXIS_RIGHT_X, 1.0)], 0.15],
		[&"look_up", [], [_axis(JOY_AXIS_RIGHT_Y, -1.0)], 0.15],
		[&"look_down", [], [_axis(JOY_AXIS_RIGHT_Y, 1.0)], 0.15],
		[&"run_flow", [_key(KEY_SHIFT)], [_pad(JOY_BUTTON_LEFT_STICK)], 0.5],
		[&"jump", [_key(KEY_SPACE)], [_pad(JOY_BUTTON_A)], 0.5],
		[&"dash", [_mouse(MOUSE_BUTTON_RIGHT)], [_pad(JOY_BUTTON_RIGHT_SHOULDER), _pad(JOY_BUTTON_B)], 0.5],
		[&"lock_on", [_key(KEY_Q)], [_pad(JOY_BUTTON_RIGHT_STICK)], 0.5],
		[&"lock_prev", [_mouse(MOUSE_BUTTON_WHEEL_UP)], [], 0.5],
		[&"lock_next", [_mouse(MOUSE_BUTTON_WHEEL_DOWN)], [], 0.5],
		[&"blades", [_mouse(MOUSE_BUTTON_MIDDLE)], [_pad(JOY_BUTTON_Y)], 0.5],
		[&"attack", [_mouse(MOUSE_BUTTON_LEFT)], [_pad(JOY_BUTTON_X)], 0.5],
		[&"launcher", [_key(KEY_F)], [_pad(JOY_BUTTON_LEFT_SHOULDER)], 0.5],
		[&"hurt", [_key(KEY_H)], [], 0.5],
		[&"heal", [_key(KEY_J)], [], 0.5],
	]

static func ensure_actions() -> void:
	for entry in defaults():
		_ensure(entry[0], entry[1], entry[2], entry[3])

static func _ensure(action: StringName, key_events: Array, pad_events: Array, deadzone: float) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)
	var has_pad := false
	var has_other := false
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton or e is InputEventJoypadMotion:
			has_pad = true
		else:
			has_other = true
	if not has_other:
		for e in key_events:
			InputMap.action_add_event(action, e)
	if not has_pad:
		for e in pad_events:
			InputMap.action_add_event(action, e)

static func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

static func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e

static func _pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e

static func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e
