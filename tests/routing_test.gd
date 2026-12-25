extends SceneTree

const Routing = preload("res://routing.gd")


func check_path(a: Vector2, b: Vector2, boxes: Array[Rect2],
		right_input := false, right_output := true) -> PackedVector2Array:
	var points := Routing.path(a, b, boxes, right_input, right_output)
	assert(points.size() >= 2)
	assert(points[0] == a and points[-1] == b)
	assert((points[1].x > a.x) if right_output else (points[1].x < a.x))
	assert((points[-2].x > b.x) if right_input else (points[-2].x < b.x))
	assert(points[-2].y == b.y)
	for i in range(1, points.size()):
		assert(points[i].is_finite())
		assert(not points[i].is_equal_approx(points[i - 1]))
		for box in boxes:
			# Cover straight sections between sampled curve vertices as well.
			var segment := Rect2(points[i - 1], Vector2.ZERO).expand(points[i])
			assert(not segment.intersects(box, true))
	return points


func check_capability_curves() -> void:
	# The two left-facing links in a repository stack must bow left, with
	# the longer link wrapping around the shorter one.
	var outer := Routing.capability_path(Vector2(0, 0), Vector2(0, 286), false, false)
	var inner := Routing.capability_path(Vector2(0, 37), Vector2(0, 167), false, false)
	var leftmost := 0.0
	for point in outer:
		assert(point.x <= 0 and point.y >= 0 and point.y <= 286)
		leftmost = minf(leftmost, point.x)
	assert(leftmost < -60 and leftmost > -80)
	# A tall stack keeps a curved flank within half a card's width.
	var tall := Routing.capability_path(Vector2.ZERO, Vector2(0, 1200), false, false)
	var bounds := Rect2(Vector2.ZERO, Vector2.ZERO)
	for point in tall:
		bounds = bounds.expand(point)
	assert(bounds.position.x < leftmost and bounds.position.x > -124)
	# The bow continues widening through the middle, even on a long link.
	for point in tall:
		if point.y < 300 or point.y > 900:
			assert(point.x > bounds.position.x + 5)
	for point in inner:
		assert(point.x > leftmost and point.x <= 0)
	assert(Transform2D.FLIP_X * outer == Routing.capability_path(Vector2.ZERO, Vector2(0, 286), true, true))

	for right_output in [true, false]:
		for right_input in [true, false]:
			for target in [Vector2(240, 0), Vector2(-240, 1), Vector2(0, -95), Vector2(220, 310)]:
				var points := Routing.capability_path(Vector2.ZERO, target, right_output, right_input)
				assert(points[0] == Vector2.ZERO and points[-1] == target)
				assert(points[1].y == 0 and (points[1].x > 0) == right_output)
				assert(points[-2].y == target.y and (points[-2].x > target.x) == right_input)
				for i in range(1, points.size()):
					assert(points[i].is_finite() and points[i] != points[i - 1])
					if i > 1:
						var before := points[i - 1] - points[i - 2]
						var after := points[i] - points[i - 1]
						assert(before.dot(after) > 0)


func _initialize() -> void:
	quit(1)
	check_capability_curves()
	var host := Rect2(0, 0, 248, 208)
	var output := Vector2(262, 133)
	var input := Vector2(-14, 133)

	# Crossing the old 40-unit cutoff must not send a forward link above the row.
	for gap in [10, 39, 40, 41, 160]:
		var target := Vector2(output.x + gap, 161)
		var other := Rect2(target.x + 14, 0, 248, 208)
		for point in check_path(output, target, [host, other]):
			assert(point.y >= output.y and point.y <= target.y)

	check_path(output, output, [])
	var upper := check_path(output - Vector2(0, 16), input - Vector2(0, 16), [host])
	var lower := check_path(output, input, [host])
	assert(upper[upper.size() / 2].y != lower[lower.size() / 2].y)
	check_path(output, input, [Rect2(0, -416, 248, 832)])
	check_path(output, Vector2(-394, 133), [host, Rect2(-380, 0, 248, 208)])
	check_path(output, Vector2(-14, 433), [host, Rect2(0, 300, 248, 208)])
	check_path(output, Vector2(746, 133), [host, Rect2(380, 0, 248, 208), Rect2(760, 0, 248, 208)])
	check_path(output, Vector2(746, 270), [host, Rect2(380, 80, 248, 208), Rect2(760, 150, 248, 208)])
	# Internal Zoo submissions rise outside the right edge and land pointing left.
	var stack := Rect2(0, 0, 248, 464)
	var bottom := Vector2(262, 424)
	var top := Vector2(262, 110)
	var upward := check_path(bottom, top, [stack], true)
	for point in upward:
		assert(point.x >= bottom.x and point.y >= top.y and point.y <= bottom.y)
	check_path(bottom, top, [stack, Rect2(308, 0, 248, 464)], true)
	check_path(bottom, top, [stack, Rect2(280, 0, 248, 464)], true)
	check_path(bottom, top, [stack, Rect2(275, 180, 140, 110)], true)
	check_path(output, Vector2(642, 133), [host, Rect2(380, 0, 248, 208)], true)
	# A rounded turn must leave enough room for the chip at the inside corner.
	var dense: Array[Rect2] = []
	for x in 3:
		for y in 3:
			dense.append(Rect2(x * 312, y * 240, 248, 208))
	for source in dense:
		for target in dense:
			check_path(source.position + output, target.position + input, dense)
			check_path(source.position + output, target.position + output - Vector2(0, 32), dense, true)
			check_path(source.position + input, target.position + output, dense, true, false)
			check_path(source.position + input, target.position + input - Vector2(0, 32), dense, false, false)
	print("Routing tests passed")
	quit(0)
