extends Control

const FoldMotion = preload("res://fold_motion.gd")
const Doc = preload("res://markdown/document.gd")
const Board = preload("res://markdown/board.gd")
const Body = preload("res://markdown/body.gd")
const Style = preload("res://style.gd")
const Routing = preload("res://routing.gd")
const INK := Color("#282b2e")
const MUTED := Color("#c7cbcd")
const FRAME := Color("#e5e9ec")
const ACTIVE := Color("#1366ca")

signal change(text: String)
signal create(parent: String, point: Vector2)
signal relation(edge: Dictionary)
signal context(key: String, edge: Dictionary, point: Vector2)
signal open_link(url: String)
signal hint(text: String)
signal card_picked(key: String)

enum Gesture { NONE, PAN, MOVE, LINK, BOX }
var doc := Doc.new()
var board := Board.new()
var selected := []
var selected_line := -1
var folded := {}
var reading := {}
var directory := ""
var _bodies := {}
var origin := Vector2.ZERO
var zoom := 1.0
var auto_fit := true
var _reading_focus := ""
var grid := false
var gesture := Gesture.NONE
var drop_box := Rect2()
var drop_text := ""
var drop_level := 1
var _tween: Tween
var _motion_frame: FoldMotion
var _draw_origin: Vector2
var _draw_zoom: float
var _alpha := 1.0
var _picked := ""
var _last_was_card := false
var _start: Vector2
var _cursor := Vector2.INF
var _last: Vector2
var _moving := {}
var _wire := ""
var _right := true
var _target := ""
var _prior := []
var _hover := ""
var _links := {}
var positions := {}
var _drag_delta := Vector2.ZERO


func _ready() -> void:
	focus_mode = FOCUS_CLICK
	clip_contents = true
	mouse_exited.connect(func():
		_hover = ""
		queue_redraw()
	)


func display(document: Doc, first := false) -> void:
	cancel()
	doc = document
	if first:
		folded.clear()
		reading.clear()
		positions.clear()
		for k in doc.cards:
			if doc.cards[k].level > 1 and not doc.children[k].is_empty():
				folded[k] = true
		selected.clear()
	for k in _bodies.keys():
		if first or not doc.cards.has(k):
			_bodies[k].queue_free()
			_bodies.erase(k)
	selected_line = -1
	rebuild()
	if first:
		fit()


func rebuild() -> void:
	_finish_motion()
	board.build(self, doc, folded, positions, reading, _measure_body)
	selected = selected.filter(func(k): return board.boxes.has(k))
	queue_redraw()


func _measure_body(key: String, width: float) -> Vector2:
	var value: String = doc.cards[key].content
	if value.is_empty():
		return Vector2.ZERO
	if not _bodies.has(key):
		var label := Body.new()
		add_child(label)
		label.meta_clicked.connect(_follow_link)
		_bodies[key] = label
	return _bodies[key].measure(value, width, directory)


func _follow_link(url: String) -> void:
	# RichTextLabel notifies us before the click bubbles up to the card.
	if gesture == Gesture.MOVE and _drag_delta.length() * zoom < 3:
		cancel()
		open_link.emit(url)


func _focus_body(box: Rect2, magnification: float) -> void:
	# Fit the width. Long sections stay readable by panning vertically.
	zoom = clampf((size.x - 90) / box.size.x, 0.1, maxf(1.0, magnification))
	var corner := (size - Vector2(0, 44) - box.size * zoom) / 2
	corner.y = maxf(34, corner.y)
	origin = corner - box.position * zoom


func fit(keep_reader := false) -> void:
	_finish_motion()
	auto_fit = true
	if keep_reader and board.boxes.has(_reading_focus) and board.expanded(_reading_focus):
		_focus_body(board.boxes[_reading_focus], zoom)
		return
	_reading_focus = ""
	var r := board.bounds
	if r.has_area():
		var ratio := (size - Vector2(88, 132)) / r.size
		zoom = clampf(minf(ratio.x, ratio.y), 0.025, 1.05)
		origin = (size - Vector2(0, 44)) / 2 - r.get_center() * zoom
	else:
		zoom = 1.0
		origin = size / 2
	queue_redraw()


func world(point: Vector2) -> Vector2:
	return (point - origin) / zoom


func zoom_at(point: Vector2, factor: float) -> void:
	_finish_motion()
	auto_fit = false
	var anchor := world(point)
	zoom = clampf(zoom * factor, 0.025, 4.0)
	origin = point - anchor * zoom
	queue_redraw()


func reveal(key: String) -> void:
	if not doc.cards.has(key):
		return
	var parent: String = doc.cards[key].parent
	while parent != "":
		folded.erase(parent)
		parent = doc.cards[parent].parent
	rebuild()
	selected = [key]
	auto_fit = false
	origin = (size - Vector2(0, 44)) / 2 - board.boxes[key].get_center() * zoom
	queue_redraw()


func toggle(key: String) -> void:
	if not board.boxes.has(key) or not doc.can_expand(key):
		return
	var previous := board
	var old_origin := origin
	var old_zoom := zoom
	var before: Vector2 = board.boxes[key].position
	board = Board.new()
	var leaf: bool = doc.children[key].is_empty()
	var state := reading if leaf else folded
	if not state.erase(key):
		state[key] = true
	rebuild()
	origin += (before - board.boxes[key].position) * zoom
	var box: Rect2 = board.boxes[key]
	var shown := Rect2(origin + box.position * zoom, box.size * zoom)
	if auto_fit:
		fit()
	if leaf and board.expanded(key) and (zoom < 0.95 or not auto_fit):
		_reading_focus = key
		_focus_body(box, old_zoom)
	elif not auto_fit and board.expanded(key) and not Rect2(Vector2.ZERO, size).encloses(shown):
		var ratio := (size - Vector2(120, 160)) / box.size
		zoom = clampf(minf(zoom, minf(ratio.x, ratio.y)), 0.025, 4)
		origin = (size - Vector2(0, 44)) / 2 - box.get_center() * zoom
	_animate(key, previous, old_origin, old_zoom)


func toggle_all(collapse: bool) -> void:
	folded.clear()
	reading.clear()
	for k in doc.cards:
		if doc.children[k].is_empty():
			if not collapse and doc.can_expand(k):
				reading[k] = true
		elif collapse:
			folded[k] = true
	rebuild()
	fit()


func _text(text: String, at: Vector2, px: int, ink: Color, width := -1.0, face := Style.Face.CAPTION) -> void:
	draw_string(Style.font(self, face), at, text, HORIZONTAL_ALIGNMENT_LEFT, width, px, Color(ink, _alpha))


func _finish_motion() -> void:
	if _tween:
		_tween.kill()
		_tween = null
	_motion_frame = null
	queue_redraw()


func _animate(key: String, from_board: Board, old_origin: Vector2, old_zoom: float) -> void:
	var opening := board.expanded(key)
	_motion_frame = FoldMotion.new(key, from_board if opening else board, board if opening else from_board)
	var update := func(t: float):
		_draw_origin = old_origin.lerp(origin, t)
		_draw_zoom = lerpf(old_zoom, zoom, t)
		_motion_frame.sample(t if opening else 1.0 - t)
		queue_redraw()
	update.call(0.0)
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(update, 0.0, 1.0, 0.25)
	_tween.tween_callback(_finish_motion)


func _draw() -> void:
	if not _motion_frame:
		_draw_board(board, origin, zoom)
	else:
		_draw_board(_motion_frame.frame, _draw_origin, _draw_zoom)


func _draw_board(scene: Board, pan: Vector2, scale_factor: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.BOARD)
	for k in _bodies:
		var label: Body = _bodies[k]
		label.visible = scene.bodies.has(k)
		if not label.visible:
			continue
		var body: Rect2 = scene.bodies[k]
		var card: Rect2 = scene.boxes[k]
		var amount := 1.0
		if _motion_frame:
			amount = _motion_frame.opacity(k)
			if k == _motion_frame.cover:
				amount = smoothstep(0.68, 1.0, _motion_frame.amount)
		label.modulate.a = amount
		label.position = pan + (card.position + body.position) * scale_factor
		label.scale = Vector2.ONE * scale_factor
		label.mouse_filter = MOUSE_FILTER_IGNORE if _motion_frame else MOUSE_FILTER_PASS
	if grid and scale_factor > 0.4:
		var step := 20.0 * scale_factor
		var x := fposmod(pan.x, step)
		while x < size.x:
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color("#32435212"))
			x += step
		var y := fposmod(pan.y, step)
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), Color("#32435212"))
			y += step
	if doc.cards.is_empty():
		var center := size * 0.5
		var empty := doc.source.strip_edges().is_empty()
		draw_string(Style.font(self, Style.Face.TITLE), Vector2(0, center.y - 10), "拖入标题，或双击画布新建" if empty else "文档中还没有 Markdown 标题", HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, Color("#51595e"))
		draw_string(Style.font(self), Vector2(0, center.y + 22), "也可以把 Markdown 文件拖到这里" if empty else "在右侧编辑 Markdown，或双击添加章节", HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color("#666e73"))
	draw_set_transform(pan, 0, Vector2.ONE * scale_factor)
	_links.clear()
	for k in scene.order:
		if scene.expanded(k):
			_draw_card(k, scene)
	for item in scene.routes:
		_draw_wire(item, scene)
	for k in scene.order:
		if not scene.expanded(k):
			_draw_card(k, scene)
	_alpha = 1.0
	if gesture == Gesture.MOVE and not _motion_frame and scene.boxes.has(_target):
		var area: Rect2 = scene.boxes[_target].grow(-8)
		draw_style_box(Style.box(Color(ACTIVE, 0.12), 9, ACTIVE, 2), area)
		_text("松开移入", area.position + Vector2(12, area.size.y - 10), 13, ACTIVE, -1, Style.Face.PIN)
	for k in scene.order:
		if not _motion_frame and (k == _hover or k in selected or gesture == Gesture.LINK):
			for side in [false, true]:
				var handle := scene.pin(k, side)
				if not scene.occupied.has(handle):
					_dot(k, handle, side, Style.MINT)
	if gesture == Gesture.LINK:
		var p := scene.pin(_wire, _right)
		var q := _cursor if _target == "" else scene.pin(_target, scene.boxes[_target].get_center().x < p.x)
		draw_polyline(Routing.capability_path(p, q, _right, q.x < p.x), ACTIVE, 2.6, true)
	elif gesture == Gesture.BOX:
		var rect := Rect2(_start, _cursor - _start).abs()
		draw_rect(rect, Color(ACTIVE, 0.09))
		draw_rect(rect, ACTIVE, false, 1.1 / scale_factor)
	if drop_box.has_area():
		draw_style_box(Style.box(Color(Style.INK, 0.86), 13, ACTIVE, 2), drop_box)
		_draw_heading(drop_box, drop_level, drop_text, 0, Color.WHITE, MUTED)
	draw_set_transform(Vector2.ZERO)


func _draw_heading(r: Rect2, level: int, title: String, inset: float, ink: Color, minor: Color, lines := []) -> void:
	if lines.is_empty():
		lines = [title]
	for i in lines.size():
		_text(lines[i], r.position + Vector2(18 + inset, 36 + i * Board.TITLE_STEP), 22 - level, ink, -1, Style.Face.TITLE)
	_text("H" + str(level), r.position + Vector2(r.size.x - 41, 34), 13, minor, 36, Style.Face.KIND)


func clear_drop() -> void:
	drop_box = Rect2()
	_target = ""
	queue_redraw()


func preview_drop(parent: String, corner: Vector2, label: String, level: int) -> void:
	drop_text = label
	drop_level = level
	_target = parent
	drop_box = Rect2(corner, Board.CARD)
	queue_redraw()


func _draw_card(k: String, scene: Board) -> void:
	_alpha = _motion_frame.opacity(k) if _motion_frame else 1.0
	var r: Rect2 = scene.boxes[k]
	var c: Dictionary = doc.cards[k]
	var group := scene.expanded(k)
	var active: bool = k in selected or k == _target
	var progress := 1.0 if group else 0.0
	if _motion_frame and _motion_frame.cover == k:
		progress = _motion_frame.amount
	var contrast := smoothstep(0.38, 0.52, progress)
	var fg := Color("#f5f6f6").lerp(INK, contrast)
	var minor := MUTED.lerp(Color("#505a60"), contrast)
	var border := ACTIVE if active else (Color("#959da1") if group else Color("#484d50"))
	if c.ambiguous:
		border = Color("#dc805d")
	var paper := Color.WHITE if doc.children[k].is_empty() else FRAME.lightened(0.14 * (c.level - 1))
	var fill := Style.INK.lerp(paper, progress)
	var panel := Style.box(Color(fill, _alpha), 13, Color(border, _alpha), 3 if active else 1)
	if not group:
		panel.shadow_size = 6
		panel.shadow_color = Color(Color("#14191e"), 0.16 * _alpha)
		panel.shadow_offset = Vector2(0, 3)
	draw_style_box(panel, r)
	var offset := r.position + Vector2(18, 0)
	var x := 0.0
	if doc.can_expand(k):
		var p := offset + Vector2(6, 29)
		var vec := Vector2.DOWN if group else Vector2.RIGHT
		draw_polyline([p - vec * 3 - vec.orthogonal() * 5, p + vec * 3, p - vec * 3 + vec.orthogonal() * 5], Color(fg, _alpha), 2, true)
		x = 22
	var title: String = c.title if not c.title.is_empty() else "未命名"
	_draw_heading(r, c.level, title, x, fg, minor, scene.titles[k])
	var y: float = 64 + (scene.titles[k].size() - 1) * Board.TITLE_STEP
	for row in scene.previews[k]:
		_text(row[0], offset + Vector2(0, y), 13 if row[1] else 14, minor if not row[1] else (Color("#184e54") if group else Style.MINT), -1, Style.Face.KIND if row[1] else Style.Face.CAPTION)
		y += 21
	if scene.outputs.has(k):
		var divider: float = r.position.y + scene.pin_top[k]
		draw_line(Vector2(r.position.x + 16, divider), Vector2(r.end.x - 16, divider), Color(fg, 0.20 * _alpha))
		for index in scene.outputs[k]:
			var item: Dictionary = scene.routes[index]
			var area: Rect2 = item.label
			var right: bool = item.sides[0]
			var color := fg if item.edge.line != selected_line else (ACTIVE if group else Style.MINT)
			var align := HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
			draw_string(Style.font(self, Style.Face.PIN), area.position + Vector2(0, 16), item.edge.label, align, area.size.x, 14, Color(color, _alpha))
	if group and not doc.children[k].is_empty():
		var h: float = r.position.y + scene.header_end[k]
		draw_line(Vector2(r.position.x + 18, h), Vector2(r.end.x - 18, h), Color(Color("#384149"), 0.2 * _alpha), 1)
	elif not group and not doc.children[k].is_empty():
		_text("%d 个子章节" % doc.children[k].size(), Vector2(r.position.x + 18, r.end.y - 13), 12, Style.MINT)
	if not group and not c.links.is_empty():
		var link_pos := Vector2(r.end.x - 84, r.end.y - 31)
		var area := Rect2(link_pos, Vector2(64, 22))
		_links[k] = area
		_text("链接 " + str(c.links.size()) + " ↗", link_pos + Vector2(6, 16), 12, Style.MINT, 63, Style.Face.PIN)


func _dot(key: String, p: Vector2, right: bool, color: Color, scene := board) -> void:
	var x: float = scene.boxes[key].end.x if right else scene.boxes[key].position.x
	draw_line(Vector2(x, p.y), p, Color(INK, _alpha), 2.6, true)
	draw_circle(p, 6, Color(INK, _alpha), true, -1, true)
	draw_circle(p, 4, Color(color, _alpha), true, -1, true)


func _draw_wire(item: Dictionary, scene: Board) -> void:
	_alpha = _motion_frame.opacity(item.edge.a) if _motion_frame else 1.0
	var e: Dictionary = item.edge
	var points: PackedVector2Array = item.points
	var active: bool = e.line == selected_line
	var directed: bool = e.kind == "→"
	var ink := ACTIVE if active else (Color("#444b4f") if directed else Color("#456880"))
	ink.a = _alpha
	draw_polyline(points, ink, 3.5 if active else 2.3, true)
	if directed:
		var end := points[-1]
		var back := Vector2.RIGHT if item.sides[1] else Vector2.LEFT
		var base := end + back * 18
		draw_colored_polygon([end + back * 6, base + Vector2(0, 5), base - Vector2(0, 5)], ink)
	_dot(e.a, points[0], item.sides[0], Style.MINT, scene)
	_dot(e.b, points[-1], item.sides[1], Style.COPPER if directed else Style.MINT, scene)


func _get_tooltip(at_position: Vector2) -> String:
	var edge := board.output_at(world(at_position))
	if edge.is_empty():
		return ""
	return edge.label + "  " + edge.kind + "  " + doc.cards[edge.b].title


func _gui_input(event: InputEvent) -> void:
	if _motion_frame and not event is InputEventMouseMotion:
		_finish_motion()
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed and gesture == Gesture.NONE:
				zoom_at(event.position, 1.13 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.13)
		elif event.pressed:
			_press(event)
		else:
			_release(event)
	elif event is InputEventMouseMotion:
		_motion(event.position)
	elif event is InputEventMagnifyGesture and gesture == Gesture.NONE:
		zoom_at(event.position, event.factor)
	elif event is InputEventPanGesture and gesture == Gesture.NONE:
		if event.is_command_or_control_pressed():
			zoom_at(event.position, exp(-event.delta.y * 0.08))
		else:
			auto_fit = false
			origin -= event.delta * 10
			queue_redraw()


func _press(event: InputEventMouseButton) -> void:
	cancel()
	grab_focus()
	_start = world(event.position)
	_cursor = _start
	_last = event.position
	if event.button_index == MOUSE_BUTTON_MIDDLE or Input.is_key_pressed(KEY_SPACE):
		gesture = Gesture.PAN
		return
	var key := board.hit(_start)
	var edge := board.wire_at(_start, maxf(6, 6 / zoom)) if key == "" else board.output_at(_start)
	_picked = ""
	if event.button_index == MOUSE_BUTTON_RIGHT:
		selected_line = edge.get("line", -1)
		if not edge.is_empty():
			selected.clear()
		elif key != "" and not selected.has(key):
			selected = [key]
		queue_redraw()
		context.emit(key, edge, _start)
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.double_click and _last_was_card:
		return
	_last_was_card = key != "" or not edge.is_empty()
	selected_line = -1
	var socket := board.socket(_start, maxf(11, minf(17, 10 / zoom)))
	if socket != "":
		_wire = socket
		_right = _start.x > board.boxes[socket].get_center().x
		gesture = Gesture.LINK
	elif not edge.is_empty():
		selected.clear()
		selected_line = edge.line
	elif key == "":
		_prior = selected.duplicate() if event.shift_pressed else []
		selected = _prior.duplicate()
		if event.double_click:
			create.emit(board.hit(_start, true), _start)
		else:
			gesture = Gesture.BOX
	elif _links.has(key) and _links[key].has_point(_start):
		if doc.cards[key].links.size() == 1:
			open_link.emit(doc.cards[key].links[0][1])
		else:
			context.emit(key, {}, _start)
	else:
		if not event.shift_pressed and not event.double_click:
			_picked = key
		if event.shift_pressed and selected.has(key):
			selected.erase(key)
		else:
			if not selected.has(key):
				if not event.shift_pressed:
					selected.clear()
				selected.append(key)
			gesture = Gesture.MOVE
			_drag_delta = Vector2.ZERO
			_moving.clear()
			for k in doc.top(selected):
				for child: String in board.order:
					if child == k or child.begins_with(k + Doc.SEP):
						_moving[child] = board.boxes[child]
	queue_redraw()


func _motion(point: Vector2) -> void:
	_cursor = world(point)
	_hover = board.hit(_cursor)
	if _hover == "":
		_hover = board.socket(_cursor, 19)
	match gesture:
		Gesture.PAN:
			auto_fit = false
			origin += point - _last
		Gesture.BOX:
			var area := Rect2(_start, _cursor - _start).abs()
			selected = _prior.duplicate()
			for k in board.order:
				var box: Rect2 = board.boxes[k]
				if not selected.has(k) and (area.encloses(box) if board.expanded(k) else area.intersects(box)):
					selected.append(k)
		Gesture.MOVE:
			_drag_delta = _cursor - _start
			if grid and _drag_delta.length() * zoom >= 3 and not _moving.is_empty():
				var first: Vector2 = board.local[_moving.keys()[0]]
				_drag_delta = (first + _drag_delta).snapped(Vector2(20, 20)) - first
			for k in _moving:
				var r: Rect2 = _moving[k]
				board.boxes[k] = Rect2(r.position + _drag_delta, r.size)
			_target = ""
			if _drag_delta.length() * zoom >= 3 and doc.top(selected).size() == 1:
				var moving: String = doc.top(selected)[0]
				for i in range(board.order.size() - 1, -1, -1):
					var candidate: String = board.order[i]
					if not _moving.has(candidate) and board.boxes[candidate].has_point(_cursor):
						if candidate != doc.cards[moving].parent and board.boxes[candidate].grow(-12).has_point(_cursor):
							_target = candidate
						break
			board.route()
		Gesture.LINK:
			_target = board.hit(_cursor, true)
			var pin := board.socket(_cursor, 16)
			if pin != "":
				_target = pin
			if _target == _wire or not doc.siblings(_wire, _target):
				_target = ""
	mouse_default_cursor_shape = CURSOR_CROSS if gesture == Gesture.LINK else (CURSOR_POINTING_HAND if _hover != "" else CURSOR_ARROW)
	_last = point
	queue_redraw()


func _release(event: InputEventMouseButton) -> void:
	if gesture == Gesture.NONE:
		return
	_motion(event.position)
	var mode := gesture
	gesture = Gesture.NONE
	if mode == Gesture.MOVE:
		if not Rect2(Vector2.ZERO, size).has_point(event.position):
			rebuild()
			cancel()
			return
		if _target != "" and doc.top(selected).size() == 1:
			var moving: String = doc.top(selected)[0]
			var destination := _target
			var new_key := Doc.child(destination, doc.cards[moving].title)
			var text := doc.move_into(moving, destination)
			if text != doc.source:
				var local_point: Vector2 = (_cursor - board.offsets.get(destination, _cursor)).max(Vector2.ZERO)
				for state in [folded, reading, positions]:
					for k: String in state.keys():
						if k == moving or k.begins_with(moving + Doc.SEP):
							state[new_key + k.substr(moving.length())] = state[k]
							state.erase(k)
				positions[new_key] = local_point
				folded.erase(destination)
				change.emit(text)
				selected = [new_key] if board.boxes.has(new_key) else []
			else:
				rebuild()
				change.emit(text)
			_moving.clear()
			_target = ""
			queue_redraw()
			return
		var changes := {}
		if _drag_delta.length() * zoom >= 3:
			for k in doc.top(selected):
				changes[k] = board.local[k] + _drag_delta
		if not changes.is_empty():
			auto_fit = false
			positions.merge(board.local)
			positions.merge(changes, true)
		rebuild()
		if changes.is_empty() and selected.size() == 1:
			card_picked.emit(selected[0])
			if _picked == selected[0]:
				toggle(_picked)
	elif mode == Gesture.LINK:
		if _target != "":
			relation.emit({"a": _wire, "b": _target, "kind": "—" if event.shift_pressed else "→", "label": "", "line": -1})
		elif _start.distance_to(_cursor) * zoom > 8:
			hint.emit("拖到同一父章节下的另一张同级卡片上。")
	_moving.clear()
	_target = ""
	queue_redraw()


func remove() -> void:
	if selected_line >= 0:
		change.emit(doc.disconnect_line(selected_line))
	elif not selected.is_empty():
		change.emit(doc.remove(selected))


func cancel() -> void:
	if gesture == Gesture.MOVE:
		rebuild()
	gesture = Gesture.NONE
	_target = ""
	_moving.clear()
	queue_redraw()
