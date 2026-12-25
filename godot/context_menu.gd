extends Control

const Style = preload("res://style.gd")
enum Action { ADD, EDIT, REMOVE, COPY, PASTE, FIT, EXPAND_ALL, COLLAPSE_ALL, LINK, SOURCE }
const WIDTH := 224
const ROW := 32
const PAD := 6
const TEXT := Color("#f1f2f2")
const MUTED := Color("#afb4b6")
const DANGER := Color("#ff9389")

var items := []
var _active := -1
var _pressed := -1
var _height := PAD
var _scroll := 0


func _ready() -> void:
	hide()
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	get_window().focus_exited.connect(hide)
	get_viewport().size_changed.connect(hide)
	mouse_exited.connect(_highlight.bind(-1))


func clear() -> void:
	items.clear()
	_height = PAD
	_active = -1
	_pressed = -1
	_scroll = 0


func add_item(action: Action, title: String, callback: Callable, key := "") -> void:
	items.append({"action": action, "label": title, "call": callback, "key": key, "top": _height})
	_height += ROW


func add_separator() -> void:
	_height += 9


func open_at(point: Vector2) -> void:
	var screen := get_viewport_rect().size
	size = Vector2(WIDTH, minf(screen.y - 22, _height + PAD))
	var anchor := point + Vector2(3, 3)
	if anchor.y + size.y > screen.y - 8:
		anchor.y = point.y - size.y - 3
	position = anchor.clamp(Vector2(8, 8), screen - size - Vector2(8, 8)).floor()
	show()
	grab_focus()
	queue_redraw()


func _highlight(index: int) -> void:
	if index != _active:
		_active = index
		if index >= 0:
			var y: int = items[index].top
			_scroll = clampi(_scroll, y + ROW + PAD - int(size.y), y - PAD)
		queue_redraw()


func choose(index: int) -> void:
	var callback: Callable = items[index].call
	hide()
	callback.call()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed and not get_global_rect().has_point(event.position):
		hide()
		if event.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_ESCAPE: hide()
			KEY_UP, KEY_DOWN:
				var step := 1 if event.keycode == KEY_DOWN else -1
				var start := _active if _active >= 0 else (-1 if step > 0 else 0)
				_highlight(wrapi(start + step, 0, items.size()))
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _active >= 0 or items[0].action == Action.EDIT:
					choose(maxi(0, _active))
			_: return
		get_viewport().set_input_as_handled()


func rect(index: int) -> Rect2:
	return Rect2(PAD, items[index].top - _scroll, WIDTH - PAD * 2, ROW)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var index := -1
	for i in items.size():
		if rect(i).has_point(event.position):
			index = i
			break
	if event is InputEventMouseMotion:
		_highlight(index)
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP] and event.pressed:
			_scroll = clampi(_scroll + (ROW if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -ROW), 0, maxi(0, _height + PAD - int(size.y)))
			queue_redraw()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed = index
			elif index >= 0 and _pressed == index:
				choose(index)
	accept_event()


func _draw() -> void:
	var panel := Style.box(Color("#222426"), 12, Color("#454749"), 1)
	panel.shadow_color = Color(0, 0, 0, 0.22)
	panel.shadow_size = 12
	panel.shadow_offset = Vector2(0, 4)
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	for i in items.size():
		var item: Dictionary = items[i]
		var area := rect(i)
		if area.position.y < 0 or area.end.y > size.y:
			continue
		var center := area.get_center().y
		var danger: bool = item.action == Action.REMOVE
		if i and item.top - items[i - 1].top > ROW and area.position.y >= PAD + 8:
			draw_rect(Rect2(16, area.position.y - 5, WIDTH - 32, 1), Color("#404346"))
		if i == _active:
			draw_style_box(Style.box(Color(DANGER if danger else Style.MINT, 0.13), 7), area)
		var accent := Style.MINT if i == _active else MUTED
		_icon(item.action, Vector2(25, center), DANGER if danger else accent)
		var right := WIDTH - 16.0
		if not item.key.is_empty():
			var width := Style.key_width(self, item.key)
			var cap := Rect2(right - width, center - 10, width, 20)
			Style.draw_key(self, item.key, cap, TEXT if i == _active else MUTED)
			right -= width + 5
		draw_string(Style.font(self), Vector2(44, center + 5), item.label, HORIZONTAL_ALIGNMENT_LEFT, right - 44, 13, DANGER if danger else TEXT)


func _icon(action: Action, center: Vector2, ink: Color) -> void:
	draw_set_transform(center, 0, Vector2.ONE)
	match action:
		Action.SOURCE:
			draw_rect(Rect2(-7, -5, 14, 10), ink, false, 1.4, true)
			draw_line(Vector2(2, -5), Vector2(2, 5), ink, 1.4, true)
		Action.LINK:
			draw_line(Vector2(-5, 5), Vector2(5, -5), ink, 1.4, true)
			draw_polyline([Vector2(-3, -5), Vector2(5, -5), Vector2(5, 3)], ink, 1.4, true)
		Action.EXPAND_ALL, Action.COLLAPSE_ALL:
			if action == Action.COLLAPSE_ALL:
				draw_set_transform(center, PI, Vector2.ONE)
			for y in [-4, 1]:
				draw_polyline([Vector2(-5, y), Vector2(0, y + 4), Vector2(5, y)], ink, 1.5, true)
		Action.COPY:
			draw_polyline([Vector2(-4, 2), Vector2(-6, 2), Vector2(-6, -6),
					Vector2(2, -6), Vector2(2, -4)], ink, 1.4, true)
			draw_rect(Rect2(-2, -2, 8, 8), ink, false, 1.4, true)
		Action.PASTE:
			draw_polyline([Vector2(-2, -5), Vector2(-5, -5), Vector2(-5, 6),
					Vector2(5, 6), Vector2(5, -5), Vector2(2, -5)], ink, 1.4, true)
			draw_rect(Rect2(-2, -7, 4, 4), ink, false, 1.4, true)
			draw_line(Vector2(-2, 0), Vector2(2, 0), ink, 1.4, true)
			draw_line(Vector2(-2, 3), Vector2(1, 3), ink, 1.4, true)
		Action.ADD:
			draw_line(Vector2(-6, 0), Vector2(6, 0), ink, 1.6, true)
			draw_line(Vector2(0, -6), Vector2(0, 6), ink, 1.6, true)
		Action.EDIT:
			draw_polyline([Vector2(-6, 6), Vector2(-5, 2), Vector2(3, -6),
					Vector2(6, -3), Vector2(-2, 5), Vector2(-6, 6)], ink, 1.4, true)
			draw_line(Vector2(1, -4), Vector2(4, -1), ink, 1.4, true)
		Action.REMOVE:
			draw_polyline([Vector2(-4.5, -2), Vector2(-4, 6), Vector2(4, 6), Vector2(4.5, -2)], ink, 1.4, true)
			draw_line(Vector2(-6, -4), Vector2(6, -4), ink, 1.4, true)
			draw_line(Vector2(-2, -6), Vector2(2, -6), ink, 1.4, true)
		Action.FIT:
			for x in [-1, 1]:
				for y in [-1, 1]:
					draw_polyline([Vector2(2 * x, 6 * y), Vector2(6 * x, 6 * y), Vector2(6 * x, 2 * y)], ink, 1.4, true)
	draw_set_transform(Vector2.ZERO)
