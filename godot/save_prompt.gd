extends ColorRect

signal save_requested
signal discard_requested
signal canceled

const Style = preload("res://style.gd")
const PANEL_SIZE := Vector2(400, 164)
const TEXT := Color("#f4f5f5")
const MUTED := Color("#b9bec2")
const RED := Color("#ff9790")

var _panel := Control.new()
var _name := Label.new()
var _save: Button
var _cancel: Button
var _discard: Button


func _ready() -> void:
	hide()
	mouse_force_pass_scroll_events = false
	z_index = 4096
	color = Color(0.03, 0.04, 0.05, 0.42)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_panel)
	_panel.size = PANEL_SIZE
	_panel.set_anchors_and_offsets_preset(PRESET_CENTER, PRESET_MODE_KEEP_SIZE)
	_panel.draw.connect(_draw_panel)

	_panel.add_child(_name)
	_name.position = Vector2(84, 51)
	_name.size = Vector2(292, 24)
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.add_theme_font_override("font", Style.font(self))
	_name.add_theme_font_size_override("font_size", 13)
	_name.add_theme_color_override("font_color", MUTED)

	_discard = _button("不保存", 20, 80, RED, Color.TRANSPARENT, Color("#443031"))
	_cancel = _button("取消", 194, 80, TEXT, Color("#35383b"), Color("#42464a"))
	_save = _button("保存", 284, 92, Color("#102a25"), Style.MINT, Color("#92ecda"))
	_discard.pressed.connect(_finish.bind(discard_requested))
	_cancel.pressed.connect(_finish.bind(canceled))
	_save.pressed.connect(_finish.bind(save_requested))

	var buttons := [_discard, _cancel, _save]
	for i in buttons.size():
		var button: Button = buttons[i]
		button.focus_previous = button.get_path_to(buttons[i - 1])
		button.focus_next = button.get_path_to(buttons[(i + 1) % buttons.size()])
		button.focus_neighbor_left = button.focus_previous
		button.focus_neighbor_right = button.focus_next
		button.focus_neighbor_top = NodePath(".")
		button.focus_neighbor_bottom = NodePath(".")


func _button(label: String, x: int, width: int, ink: Color, fill: Color, hover: Color) -> Button:
	var button := Button.new()
	_panel.add_child(button)
	button.text = label
	button.position = Vector2(x, 104)
	button.size = Vector2(width, 36)
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_override("font", Style.font(self, Style.Face.PIN))
	button.add_theme_font_size_override("font_size", 13)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, ink)
	button.add_theme_stylebox_override("normal", Style.box(fill, 8))
	button.add_theme_stylebox_override("hover", Style.box(hover, 8))
	button.add_theme_stylebox_override("pressed", Style.box(hover.darkened(0.14), 8))
	var focus := Style.box(Color.TRANSPARENT, 10, Color(ink if ink == RED else TEXT, 0.62), 1)
	focus.set_expand_margin_all(2)
	button.add_theme_stylebox_override("focus", focus)
	return button


func _draw_panel() -> void:
	var panel := Style.box(Color("#222426"), 15, Color("#474b4d"), 1)
	panel.shadow_color = Color(0, 0, 0, 0.3)
	panel.shadow_size = 22
	panel.shadow_offset = Vector2(0, 7)
	_panel.draw_style_box(panel, Rect2(Vector2.ZERO, PANEL_SIZE))
	_panel.draw_style_box(Style.box(Color("#29413d"), 11), Rect2(24, 26, 44, 44))
	_panel.draw_polyline([Vector2(36, 38), Vector2(51, 38), Vector2(56, 43),
			Vector2(56, 58), Vector2(36, 58), Vector2(36, 38)], Style.MINT, 1.7, true)
	_panel.draw_polyline([Vector2(41, 38), Vector2(41, 44), Vector2(50, 44),
			Vector2(50, 38)], Style.MINT, 1.5, true)
	_panel.draw_polyline([Vector2(41, 58), Vector2(41, 50), Vector2(51, 50),
			Vector2(51, 58)], Style.MINT, 1.5, true)
	_panel.draw_string(Style.font(self, Style.Face.TITLE), Vector2(84, 44),
			"关闭前保存修改？", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TEXT)


func ask(filename: String) -> void:
	_name.text = filename
	_name.tooltip_text = filename
	show()
	_save.grab_focus()


func _finish(choice: Signal) -> void:
	hide()
	choice.emit()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish(canceled)
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		if _discard.has_focus():
			_finish(discard_requested)
		elif _cancel.has_focus():
			_finish(canceled)
		else:
			_finish(save_requested)
