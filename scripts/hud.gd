extends CanvasLayer
## On-screen UI: objective, controls, talk prompt, dialogue box, crosshair,
## toasts and the opening title card.

var _objective: Label
var _prompt: Label
var _panel: PanelContainer
var _speaker: Label
var _text: Label
var _crosshair: ColorRect
var _toast: Label
var _title: Label

var _lines: Array = []
var _index := 0
var _on_done: Callable
var _open := false
var _type_tween: Tween


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Objective, top left
	var obj_panel := PanelContainer.new()
	obj_panel.add_theme_stylebox_override("panel", _box(Color(0.08, 0.06, 0.05, 0.62)))
	obj_panel.position = Vector2(28, 24)
	root.add_child(obj_panel)
	var v := VBoxContainer.new()
	obj_panel.add_child(v)
	v.add_child(_label("OBJECTIVE", 14, Color(0.95, 0.78, 0.45)))
	_objective = _label("", 22, Color(0.98, 0.95, 0.88))
	v.add_child(_objective)

	# Controls, top right
	var controls := _label(
		"Move: left stick / WASD     Look: right stick / mouse\n" +
		"Stomp up a stone, then throw: RT / left click     Aim: LT / right click\n" +
		"Stone armor: RB / Q     Light: X / F     Heavy: Y / R\n" +
		"Jump: A / Space     Talk: A / E (next to someone)", 15, Color(1, 1, 1, 0.8))
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	controls.anchor_left = 1.0
	controls.anchor_right = 1.0
	controls.offset_left = -620
	controls.offset_right = -24
	controls.offset_top = 24
	root.add_child(controls)

	# Crosshair
	_crosshair = ColorRect.new()
	_crosshair.color = Color(1.0, 0.92, 0.7, 0.9)
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.offset_left = -4
	_crosshair.offset_right = 4
	_crosshair.offset_top = -4
	_crosshair.offset_bottom = 4
	_crosshair.visible = false
	root.add_child(_crosshair)

	# Talk prompt
	_prompt = _label("", 20, Color(1, 1, 1))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_bottom(_prompt, -250, -210, 400)
	_prompt.visible = false
	root.add_child(_prompt)

	# Dialogue box
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _box(Color(0.1, 0.07, 0.05, 0.85)))
	_center_bottom(_panel, -200, -40, 440)
	_panel.visible = false
	root.add_child(_panel)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	_panel.add_child(dv)
	_speaker = _label("", 18, Color(0.95, 0.78, 0.45))
	dv.add_child(_speaker)
	_text = _label("", 24, Color(0.98, 0.95, 0.88))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(_text)
	var hint := _label("Continue  [A / Cross / E]", 14, Color(1, 1, 1, 0.6))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dv.add_child(hint)

	# Toast
	_toast = _label("", 34, Color(1.0, 0.9, 0.6))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.offset_left = -400
	_toast.offset_right = 400
	_toast.offset_top = 120
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	_toast.modulate.a = 0.0
	root.add_child(_toast)

	# Title card
	_title = _label("", 56, Color(1.0, 0.95, 0.85))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.add_theme_constant_override("outline_size", 12)
	_title.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05))
	_title.modulate.a = 0.0
	root.add_child(_title)


# --- public -----------------------------------------------------------------

func set_objective(text: String) -> void:
	_objective.text = text
	_objective.modulate = Color(1.0, 0.85, 0.5)
	create_tween().tween_property(_objective, "modulate", Color.WHITE, 0.8)


func show_prompt(text: String) -> void:
	_prompt.text = text
	_prompt.visible = true


func hide_prompt() -> void:
	_prompt.visible = false


func show_crosshair(on: bool) -> void:
	_crosshair.visible = on


func toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.8)
	Sfx.play("blip", 1.5, -6.0)


func title_card(text: String) -> void:
	_title.text = text
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 1.0, 1.0)
	tw.tween_interval(2.0)
	tw.tween_property(_title, "modulate:a", 0.0, 1.2)


func is_dialogue_open() -> bool:
	return _open


func open_dialogue(speaker: String, lines: Array, on_done: Callable = Callable()) -> void:
	if lines.is_empty():
		return
	_lines = lines
	_index = 0
	_on_done = on_done
	_open = true
	_speaker.text = speaker
	_panel.visible = true
	hide_prompt()
	_show_line()


func advance_dialogue() -> void:
	if not _open:
		return
	if _type_tween and _type_tween.is_running():
		_type_tween.kill()
		_text.visible_ratio = 1.0
		return
	_index += 1
	if _index >= _lines.size():
		_open = false
		_panel.visible = false
		if _on_done.is_valid():
			_on_done.call()
		return
	_show_line()


# --- internals ----------------------------------------------------------------

func _show_line() -> void:
	var line: String = _lines[_index]
	_text.text = line
	_text.visible_ratio = 0.0
	if _type_tween:
		_type_tween.kill()
	_type_tween = create_tween()
	_type_tween.tween_property(_text, "visible_ratio", 1.0, maxf(0.2, line.length() * 0.022))
	Sfx.play("blip")


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _center_bottom(c: Control, top: float, bottom: float, half_width: float) -> void:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = -half_width
	c.offset_right = half_width
	c.offset_top = top
	c.offset_bottom = bottom
