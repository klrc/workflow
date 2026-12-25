extends RefCounted

const Board = preload("res://markdown/board.gd")

# Keep hit testing on the final board. Only this drawing frame is interpolated.
var frame := Board.new()
var start: Board
var end: Board
var cover: String
var entering := {}
var amount := 0.0
var _from := {}
var _paths := []


# Match bends by their distance along the old and new routes.
class Path:
	var points: PackedVector2Array
	var lengths := PackedFloat32Array([0.0])

	func _init(route: PackedVector2Array) -> void:
		points = route
		for i in range(1, route.size()):
			lengths.append(lengths[-1] + route[i - 1].distance_to(route[i]))
		var total := maxf(0.001, lengths[-1])
		for i in lengths.size():
			lengths[i] /= total

	func at(t: float) -> Vector2:
		var i := lengths.bsearch(t)
		if i == 0:
			return points[0]
		if i >= points.size():
			return points[-1]
		return points[i - 1].lerp(points[i], inverse_lerp(lengths[i - 1], lengths[i], t))


func _init(key: String, closed: Board, opened: Board) -> void:
	start = closed
	end = opened
	cover = key
	frame.doc = end.doc
	frame.folded = end.folded
	frame.reading = end.reading
	frame.bodies = end.bodies
	frame.previews = end.previews
	frame.titles = end.titles
	frame.order = end.order
	frame.outputs = end.outputs
	frame.header_end = end.header_end
	var center: Vector2 = start.boxes[cover].get_center()
	for k in end.order:
		if not start.boxes.has(k):
			entering[k] = true
		var r: Rect2 = end.boxes[k]
		_from[k] = start.boxes.get(k, Rect2(center - r.size * 0.5, r.size))
	var previous := {}
	for route in start.routes:
		previous[route.edge.line] = route
	for route in end.routes:
		var a := PackedVector2Array()
		var b := PackedVector2Array()
		var now := Path.new(route.points)
		if previous.has(route.edge.line):
			var old := Path.new(previous[route.edge.line].points)
			var times := {}
			for t in old.lengths + now.lengths:
				times[t] = true
			var sorted := times.keys()
			sorted.sort()
			for t in sorted:
				a.append(old.at(t))
				b.append(now.at(t))
		else:
			var left: String = route.edge.a
			var right: String = route.edge.b
			var first: Vector2 = route.points[0] + _from[left].position - end.boxes[left].position
			var last: Vector2 = route.points[-1] + _from[right].position - end.boxes[right].position
			for t in now.lengths:
				a.append(first.lerp(last, smoothstep(0.1, 0.9, t)))
			b = route.points
		_paths.append([a, b])
		frame.routes.append(route.duplicate())


func sample(progress: float) -> void:
	amount = progress
	for k in end.order:
		var a: Rect2 = _from[k]
		var b: Rect2 = end.boxes[k]
		frame.boxes[k] = Rect2(a.position.lerp(b.position, progress), a.size.lerp(b.size, progress))
		frame.pin_top[k] = lerpf(start.pin_top.get(k, end.pin_top[k]), end.pin_top[k], progress)
	for i in _paths.size():
		var route: Dictionary = frame.routes[i]
		var a: PackedVector2Array = _paths[i][0]
		var b: PackedVector2Array = _paths[i][1]
		var points := PackedVector2Array()
		points.resize(a.size())
		for j in a.size():
			points[j] = a[j].lerp(b[j], progress)
		route.points = points
		route.label = end.routes[i].label
		route.label.position += points[0] - end.routes[i].points[0]


func opacity(key: String) -> float:
	return smoothstep(0.25, 0.96, amount) if entering.has(key) else 1.0
