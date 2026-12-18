extends Node
## Sets up every input action in code, so controller and keyboard/mouse
## both work without touching the Input Map editor.
##
## Controller layout (Xbox / PlayStation):
##   Left stick ........ move
##   Right stick ....... look
##   RT / R2 ........... ranged: stomp up a stone, then throw it
##   LT / L2 ........... aim (camera pulls in over the shoulder)
##   RB / R1 ........... stone armor on / off
##   X / Square ........ light attack (3-hit combo)
##   Y / Triangle ...... heavy attack
##   A / Cross ......... jump, or talk when next to someone


func _ready() -> void:
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)

	_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)
	_key("look_left", KEY_LEFT)
	_key("look_right", KEY_RIGHT)
	_key("look_up", KEY_UP)
	_key("look_down", KEY_DOWN)

	_axis("bend", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_mouse("bend", MOUSE_BUTTON_LEFT)

	_axis("aim", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_mouse("aim", MOUSE_BUTTON_RIGHT)

	_button("armor", JOY_BUTTON_RIGHT_SHOULDER)
	_key("armor", KEY_Q)

	_button("light", JOY_BUTTON_X)
	_key("light", KEY_F)

	_button("heavy", JOY_BUTTON_Y)
	_key("heavy", KEY_R)

	_button("interact", JOY_BUTTON_A)
	_key("interact", KEY_E)

	_button("jump", JOY_BUTTON_A)
	_key("jump", KEY_SPACE)

	_button("release_mouse", JOY_BUTTON_START)
	_key("release_mouse", KEY_ESCAPE)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.25)


func _key(action: String, key: Key) -> void:
	_ensure(action)
	var e := InputEventKey.new()
	e.physical_keycode = key
	InputMap.action_add_event(action, e)


func _button(action: String, button: JoyButton) -> void:
	_ensure(action)
	var e := InputEventJoypadButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


func _axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	InputMap.action_add_event(action, e)


func _mouse(action: String, button: MouseButton) -> void:
	_ensure(action)
	var e := InputEventMouseButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)
