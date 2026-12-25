extends RefCounted

# Use world coordinates throughout so zooming never changes the chosen route.
const CLEARANCE := 8.0
const BEND := 32.0
const QUARTER_CIRCLE := 0.55228475


static func between(a: Vector2, b: Vector2, right_output: bool, right_input: bool,
		free_curve: bool, obstacles: Array[Rect2]) -> PackedVector2Array:
	if free_curve:
		return capability_path(a, b, right_output, right_input)
	return path(a, b, obstacles, right_input, right_output)


# Capability links only depend on their terminals. Reflect left-facing sources
# so both sides use the same tangents and outward turns.
static func capability_path(a: Vector2, b: Vector2, right_output: bool, right_input: bool) -> PackedVector2Array:
	if not right_output:
		var mirror := Transform2D.FLIP_X
		return mirror * capability_path(mirror * a, mirror * b, true, not right_input)
	var gap := b.x - a.x
	if right_input and gap < 0:
		var reversed := capability_path(b, a, true, true)
		reversed.reverse()
		return reversed
	if not right_input and gap > 0 and is_equal_approx(a.y, b.y):
		return PackedVector2Array([a, b])
	var lead := minf(12, a.distance_to(b) * 0.2) if not right_input else 12.0
	var start := a + Vector2.RIGHT * lead
	var end := b + (Vector2.RIGHT if right_input else Vector2.LEFT) * lead
	var curve := Curve2D.new()
	if right_input:
		_side_turn(curve, start, end)
	elif gap > 0 or absf(b.y - a.y) >= 96:
		# A vertical span lets a single S connect even back-facing pins.
		# Keep enough horizontal reach as the endpoints pass each other.
		var reach := maxf(absf(end.x - start.x) * 0.48, minf(140, absf(b.y - a.y) * 0.4))
		_s_curve(curve, start, end, reach)
	else:
		# Back-to-back pins need room to turn even when they share a row.
		var lane := minf(a.y, b.y) - clampf(64 - gap * 0.12, 64, 132)
		_half_ellipse(curve, start, Vector2(start.x, lane), 1)
		_half_ellipse(curve, Vector2(end.x, lane), end, -1)
	var points := curve.tessellate(7, 3.0)
	points.insert(0, a)
	points.append(b)
	return points


static func _s_curve(curve: Curve2D, a: Vector2, b: Vector2, width: float) -> void:
	var reach := Vector2.RIGHT * width
	curve.add_point(a, Vector2.ZERO, reach)
	curve.add_point(b, -reach)


static func _side_turn(curve: Curve2D, a: Vector2, b: Vector2) -> void:
	# Join the farther-out pin with a half ellipse. Offset the approach
	# when the pins are nearly level so the return never doubles back.
	var shoulder := Vector2(b.x, a.y)
	var rise := minf(96, (b.x - a.x) * 0.5)
	if absf(a.y - b.y) < rise:
		shoulder.y = b.y + (rise if a.y > b.y else -rise)
	if a.x != b.x:
		_s_curve(curve, a, shoulder, (b.x - a.x) * 0.48)
	_half_ellipse(curve, shoulder, b, 1)


static func _half_ellipse(curve: Curve2D, a: Vector2, b: Vector2, side: float) -> void:
	var height := (b.y - a.y) * 0.5
	# Keep short turns round. Longer spans still nest outside shorter ones,
	# but their extra reach tapers off instead of growing with the stack.
	var rise := absf(height)
	var width := side * (18.0 + 72.0 * rise / (100.0 + rise))
	var horizontal := Vector2.RIGHT * width * QUARTER_CIRCLE
	var vertical := Vector2.DOWN * height * QUARTER_CIRCLE
	if curve.point_count > 0 and curve.get_point_position(curve.point_count - 1) == a:
		curve.set_point_out(curve.point_count - 1, horizontal)
	else:
		curve.add_point(a, Vector2.ZERO, horizontal)
	curve.add_point(a + Vector2(width, height), -vertical, vertical)
	curve.add_point(b, horizontal)


static func path(a: Vector2, b: Vector2, obstacles: Array[Rect2] = [],
		right_input := false, right_output := true) -> PackedVector2Array:
	if right_output:
		return _from_right(a, b, obstacles, right_input)
	# Reflect the entire scene so left outputs use the same clearance and bend rules.
	var mirror := Transform2D.FLIP_X
	var reflected: Array[Rect2] = []
	for box in obstacles:
		reflected.append(mirror * box)
	return mirror * _from_right(mirror * a, mirror * b, reflected, not right_input)


static func _from_right(a: Vector2, b: Vector2, obstacles: Array[Rect2], right_input: bool) -> PackedVector2Array:
	if right_input:
		return _right_return(a, b, obstacles)
	var gap := b.x - a.x
	if gap > 0:
		var direct := _forward(a, b)
		var bounds := Rect2(a, Vector2.ZERO).expand(b)
		var blocked := false
		for box in obstacles:
			var padded := box.grow(CLEARANCE)
			if bounds.intersects(padded, true) and _crosses(direct, padded):
				blocked = true
				break
		if not blocked:
			return direct
	return _detour(a, b, obstacles)


static func _right_return(a: Vector2, b: Vector2, obstacles: Array[Rect2]) -> PackedVector2Array:
	# Longer links take a wider arc so nested links on a stack remain distinct.
	var edge := maxf(a.x, b.x)
	var preferred := edge + clampf(30 + absf(a.y - b.y) * 0.16, 36, 120)
	var lanes: Array[float] = [preferred]
	for box in obstacles:
		if box.end.x > edge:
			lanes.append(box.position.x - 24)
			if box.position.x - CLEARANCE > edge:
				lanes.append(lerpf(edge, box.position.x - CLEARANCE, 0.75))
			lanes.append(box.end.x + 32)
	lanes.append(edge + 18)
	if not is_equal_approx(a.y, b.y):
		for x in lanes:
			if x <= edge + 2:
				continue
			var points := _round_corners(PackedVector2Array([
				a, Vector2(x, a.y), Vector2(x, b.y), b,
			]))
			var blocked := false
			for box in obstacles:
				if _crosses(points, box.grow(CLEARANCE)):
					blocked = true
					break
			if not blocked:
				return points
	return _detour(a, b, obstacles, true)


static func _forward(a: Vector2, b: Vector2) -> PackedVector2Array:
	if is_equal_approx(a.y, b.y):
		return PackedVector2Array([a, b])
	# Even in a narrow vertical channel, leave a horizontal landing for the arrow.
	var gap := b.x - a.x
	var landing := minf(15, gap * 0.26) * clampf(absf(b.y - a.y) / gap, 0, 1)
	var end := b - Vector2(landing, 0)
	var reach := Vector2(gap * 0.47, 0)
	var curve := Curve2D.new()
	curve.add_point(a, Vector2.ZERO, reach)
	curve.add_point(end, -reach)
	var points := curve.tessellate(6, 4.0)
	points.append(b)
	return points


static func _crosses(points: PackedVector2Array, box: Rect2) -> bool:
	# Segment bounds are exact for the straight legs and conservative on short arcs.
	for i in range(1, points.size()):
		var span := Rect2(points[i - 1], Vector2.ZERO).expand(points[i])
		if box.intersects(span, true):
			return true
	return false


static func _detour(a: Vector2, b: Vector2, obstacles: Array[Rect2], right_input := false) -> PackedVector2Array:
	# Leave each pin horizontally. Shorten the lead if another chip is close.
	var spread := 0.0
	for box in obstacles:
		# Give parallel return links separate lanes according to their pin positions.
		if box.has_point(a - Vector2(15, 0)):
			spread += (a.y - box.get_center().y) * 0.15
		if box.has_point(b + Vector2(-15 if right_input else 15, 0)):
			spread += (b.y - box.get_center().y) * 0.15
	spread = clampf(spread, -12, 12)
	var right := a.x + 46 + spread
	var landing := b.x + 74 + spread if right_input else b.x - 46 - spread
	if b.x > a.x and not right_input:
		var lead := minf(46, (b.x - a.x) * 0.3)
		right = a.x + lead
		landing = b.x - lead
	for box in obstacles:
		var padded := box.grow(CLEARANCE)
		if a.y >= padded.position.y and a.y <= padded.end.y and padded.position.x > a.x:
			right = minf(right, lerpf(a.x, padded.position.x, 0.6))
		if b.y >= padded.position.y and b.y <= padded.end.y:
			if right_input and padded.position.x > b.x:
				landing = minf(landing, lerpf(b.x, padded.position.x, 0.6))
			elif not right_input and padded.end.x < b.x:
				landing = maxf(landing, lerpf(b.x, padded.end.x, 0.6))

	# Route through the gap between rows, or around the nearest exposed stack edge.
	var middle := (a.y + b.y) / 2
	var lanes := {minf(a.y, b.y) - 52: 0.0, maxf(a.y, b.y) + 52: 0.0}
	if absf(a.y - b.y) >= 64:
		lanes[middle + spread] = 0.0
	var nearby: Array[Rect2] = []
	var min_x := minf(a.x, minf(landing, b.x))
	var max_x := maxf(right, maxf(landing, b.x))
	for box in obstacles:
		var padded := box.grow(CLEARANCE)
		if padded.end.x < min_x or padded.position.x > max_x:
			continue
		nearby.append(padded)
		lanes[box.position.y - BEND + spread] = 0.0
		lanes[box.end.y + BEND + spread] = 0.0
		# Narrow gaps between adjacent rows can still carry a return link.
		lanes[box.position.y - 16 + spread * 0.25] = BEND
		lanes[box.end.y + 16 + spread * 0.25] = BEND

	var best_cost := INF
	var best := PackedVector2Array()
	for y: float in lanes:
		var cost: float = absf(y - middle) + lanes[y]
		if cost >= best_cost or absf(y - a.y) < 1 or absf(y - b.y) < 1:
			continue
		var route := PackedVector2Array([
			a, Vector2(right, a.y), Vector2(right, y),
			Vector2(landing, y), Vector2(landing, b.y), b,
		])
		for box in nearby:
			if _crosses(route, box):
				cost += 1000000
				if cost >= best_cost:
					break
		if cost < best_cost:
			best_cost = cost
			best = route
	if best.is_empty():
		return PackedVector2Array([a, b])
	return _round_corners(best)


static func _round_corners(route: PackedVector2Array) -> PackedVector2Array:
	var curve := Curve2D.new()
	curve.add_point(route[0])
	for i in range(1, route.size() - 1):
		var corner := route[i]
		var incoming := corner - route[i - 1]
		var outgoing := route[i + 1] - corner
		var radius := minf(BEND, minf(incoming.length(), outgoing.length()) * 0.48)
		var before := incoming.normalized() * radius
		var after := outgoing.normalized() * radius
		# Cubic approximation of a quarter circle.
		curve.add_point(corner - before, Vector2.ZERO, before * QUARTER_CIRCLE)
		curve.add_point(corner + after, -after * QUARTER_CIRCLE)
	curve.add_point(route[route.size() - 1])
	return curve.tessellate(5, 5.0)
