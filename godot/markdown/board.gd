extends RefCounted

const Doc = preload("res://markdown/document.gd")
const Routing = preload("res://routing.gd")
const Style = preload("res://style.gd")
const CARD := Vector2(290, 162)
const PIN_STEP := 30.0
const TITLE_STEP := 25.0
const GAP := Vector2(134, 82)
const PAD := Vector2(66, 38)
const ROW_LIMIT := 3
const MAX_CARD_WIDTH := 380.0

var doc: Doc
var folded: Dictionary
var reading := {}
var bodies := {}
var _measure: Callable
var positions: Dictionary
var boxes := {}
var offsets := {"": Vector2.ZERO}
var local := {}
var sizes := {}
var order := []
var previews := {}
var titles := {}
var outputs := {}
var pin_top := {}
var header_end := {}
var _named := {}
var routes := []
var occupied := {}
var bounds := Rect2()
var _inset := {}
var _font: Font
var _mono: Font
var _title_font: Font


func build(view: Control, document: Doc, folds: Dictionary, points: Dictionary, opened: Dictionary, measure: Callable) -> void:
	positions = points
	doc = document
	folded = folds.duplicate()
	reading = opened.duplicate()
	bodies.clear()
	_measure = measure
	_font = Style.font(view)
	_mono = Style.font(view, Style.Face.KIND)
	_title_font = Style.font(view, Style.Face.TITLE)
	boxes.clear()
	offsets = {"": Vector2.ZERO}
	local.clear()
	sizes.clear()
	order.clear()
	previews.clear()
	titles.clear()
	_inset.clear()
	_named.clear()
	pin_top.clear()
	header_end.clear()
	for edge in doc.edges:
		if not edge.label.is_empty():
			_named[edge.a] = _named.get(edge.a, 0) + 1
	_group("")
	_measure = Callable()
	_place("")
	route()


func expanded(key: String) -> bool:
	return (reading.has(key) and doc.can_expand(key)) if doc.children[key].is_empty() else not folded.has(key)


func _lines(text: String, font: Font, size: int, width: float) -> Array:
	var para := TextParagraph.new()
	para.width = maxf(1, width)
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.add_string(text, font, size)
	var result := []
	for i in para.get_line_count():
		var span := para.get_line_range(i)
		result.append(text.substr(span.x, span.y - span.x))
	return result


func _title_lines(text: String, size: int, first_width: float, rest_width: float) -> Array:
	var first := _lines(text, _title_font, size, first_width)
	if first.size() <= 1:
		return first
	var head: String = first[0]
	return [head] + _lines(text.substr(head.length()), _title_font, size, rest_width)


func _wrap(key: String, width: float, limit: int) -> Array:
	var result := []
	for entry in doc.cards[key].preview:
		var code: bool = entry[1]
		var text: String = entry[0]
		for line in _lines(text, _mono if code else _font, 13 if code else 14, width):
			if result.size() >= limit:
				var last: String = result[-1][0]
				result[-1][0] = last.left(maxi(last.length() - 1, 1)).rstrip(" ，。") + "…"
				return result
			result.append([line, code])
	return result


# Measure from the leaves up. All stored positions are relative to a parent's
# content area, so neither folding nor changing the header rewrites descendants.
func _group(parent: String) -> Rect2:
	var keys: Array = doc.children[parent]
	for k: String in keys:
		var s := CARD
		var pins: int = _named.get(k, 0)
		var pin_height := pins * PIN_STEP + 14.0 if pins else 0.0
		if expanded(k):
			var leaf: bool = doc.children[k].is_empty()
			var extent := Rect2() if leaf else _group(k)
			# Leave a lane for the turn between rows, clear of the frame.
			var margin := PAD.x + 20 if doc.children[k].size() > ROW_LIMIT else PAD.x
			s.x = maxf(560, extent.size.x + margin * 2)
			var body_size: Vector2 = _measure.call(k, minf(s.x - 44, 920))
			s.x = maxf(s.x, body_size.x + 44)
			titles[k] = _title_lines(doc.cards[k].title if not doc.cards[k].title.is_empty() else "未命名", 22 - doc.cards[k].level, s.x - 108, s.x - 58)
			var top: float = 54 + (titles[k].size() - 1) * TITLE_STEP
			if body_size.y > 0:
				bodies[k] = Rect2(Vector2(22, top), body_size)
			previews[k] = []
			pin_top[k] = top + body_size.y + (18 if body_size.y > 0 else 0)
			var header: float = pin_top[k] + pin_height
			header_end[k] = header
			if leaf:
				s.y = maxf(CARD.y, header)
			else:
				_inset[k] = Vector2(margin, header + PAD.y) - extent.position.min(Vector2.ZERO)
				s.y = _inset[k].y + extent.end.y + PAD.y
				s.x = maxf(s.x, _inset[k].x + extent.end.x + margin)
		else:
			var inset := 22.0
			var title: String = doc.cards[k].title if not doc.cards[k].title.is_empty() else "未命名"
			s.x = maxf(s.x, minf(MAX_CARD_WIDTH, ceilf(_title_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22 - doc.cards[k].level).x) + inset + 86))
			titles[k] = _title_lines(title, 22 - doc.cards[k].level, s.x - inset - 86, s.x - inset - 36)
			previews[k] = _wrap(k, s.x - 36, 4)
			var footer := 29 if not doc.children[k].is_empty() or not doc.cards[k].links.is_empty() else 0
			s.y = maxf(s.y, 62 + (titles[k].size() - 1) * TITLE_STEP + previews[k].size() * 21 + pin_height + footer)
			pin_top[k] = s.y - footer - pin_height
		sizes[k] = s
	return _arrange(keys)


func _avoid_pins(rect: Rect2, pins: Array[Rect2], direction: int) -> Rect2:
	# Each move clears one obstacle. Recheck earlier pins, since manual
	# placement doesn't follow the row order.
	while true:
		var before := rect.position
		for pin_rect in pins:
			if not rect.grow(26 if direction else 0).intersects(pin_rect):
				continue
			if direction < 0:
				rect.position.x = pin_rect.position.x - GAP.x - rect.size.x
			elif direction > 0 or rect.position.y == pin_rect.position.y:
				rect.position.x = pin_rect.end.x + GAP.x
			else:
				rect.position.y = pin_rect.end.y + GAP.y
		if rect.position == before:
			break
	return rect


func _arrange(keys: Array) -> Rect2:
	# Dragged positions are hints for this view. Never write temporary
	# displacements caused by expanding a neighbour back to positions.
	var placed: Array[Rect2] = []
	var pinned := keys.filter(func(k): return positions.has(k))
	pinned.sort_custom(func(a, b):
		if positions[a].y == positions[b].y:
			return positions[a].x < positions[b].x
		return positions[a].y < positions[b].y)
	for k in pinned:
		var rect := _avoid_pins(Rect2(positions[k], sizes[k]), placed, 0)
		local[k] = rect.position
		placed.append(rect)
	# Keep the winding reading order. A wide section leaves room for its
	# neighbours, without widening every other column or stretching every row.
	var automatic := keys.filter(func(k): return not positions.has(k))
	var widest := CARD.x
	for k in automatic:
		widest = maxf(widest, sizes[k].x)
	var limit := widest + (ROW_LIMIT - 1) * (MAX_CARD_WIDTH + GAP.x)
	var rows := []
	var widths: Array[float] = []
	var span := 0.0
	for k in automatic:
		if rows.is_empty() or rows[-1].size() == ROW_LIMIT or widths[-1] + GAP.x + sizes[k].x > limit:
			rows.append([])
			widths.append(0.0)
		else:
			widths[-1] += GAP.x
		rows[-1].append(k)
		widths[-1] += sizes[k].x
		span = maxf(span, widths[-1])
	var y := 0.0
	for i in rows.size():
		var reverse := i % 2 == 1
		var x := span if reverse else 0.0
		var gap := GAP.x
		if rows[i].size() == ROW_LIMIT:
			gap += (span - widths[i]) / (ROW_LIMIT - 1)
		var height := 0.0
		for k in rows[i]:
			var r := Rect2(Vector2(x - sizes[k].x if reverse else x, y), sizes[k])
			r = _avoid_pins(r, placed, -1 if reverse else 1)
			local[k] = r.position
			x = r.position.x - gap if reverse else r.end.x + gap
			height = maxf(height, r.size.y)
		y += height + GAP.y
	var area := Rect2()
	for k in keys:
		var r := Rect2(local[k], sizes[k])
		area = area.merge(r) if area.has_area() else r
	return area


func _place(parent: String) -> void:
	for k in doc.children[parent]:
		var box := Rect2(offsets[parent] + local[k], sizes[k])
		boxes[k] = box
		order.append(k)
		if _inset.has(k):
			offsets[k] = box.position + _inset[k]
			_place(k)


func pin(key: String, right: bool) -> Vector2:
	var r: Rect2 = boxes[key]
	return Vector2(r.end.x + 12 if right else r.position.x - 12, r.position.y + 32 if expanded(key) or _named.has(key) else r.get_center().y)


func hit(point: Vector2, allow_background := false) -> String:
	for i in range(order.size() - 1, -1, -1):
		var k: String = order[i]
		var r: Rect2 = boxes[k]
		if r.has_point(point) and (allow_background or not offsets.has(k) or point.y < offsets[k].y - 12):
			return k
	return ""


func socket(point: Vector2, radius: float) -> String:
	for i in range(order.size() - 1, -1, -1):
		var k: String = order[i]
		if pin(k, true).distance_to(point) < radius or pin(k, false).distance_to(point) < radius:
			return k
	return ""


func route() -> void:
	routes.clear()
	occupied.clear()
	outputs.clear()
	bounds = Rect2()
	for r: Rect2 in boxes.values():
		bounds = bounds.merge(r) if bounds.has_area() else r
	var slots := {}
	for edge in doc.edges:
		if not boxes.has(edge.a) or not boxes.has(edge.b):
			continue
		var left: Rect2 = boxes[edge.a]
		var right: Rect2 = boxes[edge.b]
		var forwards := left.get_center().x <= right.get_center().x
		var same_side := left.end.x + 35 > right.position.x and right.end.x + 35 > left.position.x
		var side_a := forwards
		var side_b := not forwards
		if same_side:
			side_a = left.get_center().x >= bounds.get_center().x
			side_b = side_a
		var a := pin(edge.a, side_a)
		var b := pin(edge.b, side_b)
		if edge.label.is_empty():
			slots.get_or_add(a, []).append([b.y, routes.size(), 0])
		else:
			outputs.get_or_add(edge.a, []).append(routes.size())
		slots.get_or_add(b, []).append([a.y, routes.size(), 1])
		routes.append({"edge": edge, "terminals": [a, b], "sides": [side_a, side_b]})
	for key in outputs:
		var indices: Array = outputs[key]
		indices.sort_custom(func(a, b): return routes[a].terminals[1].y < routes[b].terminals[1].y)
		for i in indices.size():
			routes[indices[i]].terminals[0].y = boxes[key].position.y + pin_top[key] + 17 + PIN_STEP * i
	for pin_at in slots:
		var list: Array = slots[pin_at]
		list.sort_custom(func(x, y): return x[0] < y[0])
		var sample: Array = list[0]
		var edge: Dictionary = routes[sample[1]].edge
		var owner: String = edge.a if sample[2] == 0 else edge.b
		var limit := 38.0 if _named.has(owner) or expanded(owner) else 96.0
		for j in list.size():
			var slot: Array = list[j]
			routes[slot[1]].terminals[slot[2]].y += (j - (list.size() - 1) * 0.5) * minf(21, limit / list.size())
	for item in routes:
		var edge: Dictionary = item.edge
		var obstacles: Array[Rect2] = []
		for other in doc.children[doc.cards[edge.a].parent]:
			obstacles.append(boxes[other])
		var a: Vector2 = item.terminals[0]
		var b: Vector2 = item.terminals[1]
		occupied[a] = true
		occupied[b] = true
		var points := Routing.path(a, b, obstacles, item.sides[1], item.sides[0])
		item.points = points
		item.label = Rect2()
		if not edge.label.is_empty():
			var r: Rect2 = boxes[edge.a]
			var w := minf(r.size.x - 36, ceilf(_font.get_string_size(edge.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x) + 9)
			var x := r.end.x - w - 14 if item.sides[0] else r.position.x + 14
			item.label = Rect2(x, a.y - 11, w, 22)
		for p in points:
			bounds = bounds.expand(p)


func output_at(point: Vector2) -> Dictionary:
	for item in routes:
		if item.label.has_point(point):
			return item.edge
	return {}


func wire_at(point: Vector2, radius: float) -> Dictionary:
	for item in routes:
		if item.label.has_point(point):
			return item.edge
		var points: PackedVector2Array = item.points
		for i in range(1, points.size()):
			if Geometry2D.get_closest_point_to_segment(point, points[i - 1], points[i]).distance_to(point) <= radius:
				return item.edge
	return {}
