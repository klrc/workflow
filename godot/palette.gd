extends Control

signal dragging(level: int, at: Vector2, released: bool)
signal canceled

const Style = preload("res://style.gd")
const WIDTH := 168
const ROW := 44
const TOP := 12
const NAMES := ["一级标题", "二级标题", "三级标题", "四级标题", "五级标题", "六级标题"]

var _hover := 0
var _drag := 0


func _ready() -> void:
	mouse_exited.connect(_hover_level.bind(0))
	visibility_changed.connect(cancel_drag)
	get_window().focus_exited.connect(cancel_drag)


func is_dragging() -> bool:
	return _drag != 0


func cancel_drag() -> void:
	if is_dragging():
		_drag = 0
		canceled.emit()
	_hover_level(0)


func row(level: int) -> Rect2:
	return Rect2(7, TOP + (level - 1) * ROW, size.x - 14, ROW)


func _hover_level(level: int) -> void:
	_hover = level
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if level else CURSOR_ARROW
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):
		return
	var point: Vector2 = event.position
	var level := floori((point.y - TOP) / ROW) + 1
	_hover_level(level if level in range(1, 7) and row(level).has_point(point) else 0)
	if event is InputEventMouseMotion:
		if is_dragging():
			dragging.emit(_drag, get_global_transform() * point, false)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag = _hover
		elif is_dragging():
			var chosen := _drag
			_drag = 0
			dragging.emit(chosen, get_global_transform() * point, true)
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#242527"))
	for level in range(1, 7):
		var rect := row(level)
		if level == _hover or level == _drag:
			draw_style_box(Style.box(Color("#404246" if level == _drag else "#36383b"), 7), rect.grow(-1))
		var y := rect.get_center().y
		var size_px := 20 - level
		var mark := "H" + str(level)
		var ink := Style.MINT if level == _drag else Color("#c5c9ce")
		draw_string(Style.font(self, Style.Face.KIND), Vector2(14, y + size_px * 0.35), mark, HORIZONTAL_ALIGNMENT_CENTER, 34, size_px, ink)
		draw_string(Style.font(self, Style.Face.PIN), Vector2(57, y + 5), NAMES[level - 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#eeeeee"))
