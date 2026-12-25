extends SceneTree

const App = preload("res://main.gd")
const Doc = App.Doc
const Canvas = App.Canvas
var app := App.new()
var view := app.canvas


func _initialize() -> void:
	run.call_deferred()


func mouse(p: Vector2, down: bool, double := false, shift := false, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = p + view.position
	event.button_index = button
	event.double_click = double
	event.pressed = down
	event.shift_pressed = shift
	root.push_input(event, true)


func drag(p: Vector2, q: Vector2, shift := false) -> void:
	mouse(p, true, false, shift)
	var motion := InputEventMouseMotion.new()
	motion.position = q + view.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	mouse(q, false, false, shift)


func center(k: String) -> Vector2:
	return view.origin + view.board.boxes[k].get_center() * view.zoom


func add(at: Vector2, name_text: String, body := "") -> void:
	mouse(at, true, true)
	mouse(at, false)
	assert(app.editor.visible)
	app.editor.title.text = name_text
	app.editor.body.text = body
	app.editor.commit()
	assert(not app.editor.visible)


func check_expanded_layout() -> void:
	var source := "# 流程\n```mermaid\nflowchart LR\n开发 --> 测试\n测试 -->|修正| 开发\n测试 -->|通过| 交付\n```\n"
	source += "## 开发\n### 模块甲\n### 模块乙\n## 测试\n## 交付\n"
	view.display(Doc.new(source), true)
	var root_key := Doc.child("", "流程")
	var a := Doc.child(root_key, "开发")
	var b := Doc.child(root_key, "测试")
	var c := Doc.child(root_key, "交付")
	var original := view.board.boxes.duplicate()
	for manual in [false, true]:
		if manual:
			view.positions.merge(view.board.local)
		var before := view.positions.duplicate()
		view.toggle(a)
		var first: Rect2 = view.board.boxes[a]
		var middle: Rect2 = view.board.boxes[b]
		var last: Rect2 = view.board.boxes[c]
		assert(first.position.y == middle.position.y and last.position.y == middle.position.y)
		assert(middle.position.x - first.end.x == Canvas.Board.GAP.x)
		assert(last.position.x - middle.end.x == Canvas.Board.GAP.x)
		assert(not view.board.routes[1].sides[0] and view.board.routes[2].sides[0])
		view.toggle(a)
		assert(view.board.boxes == original and view.positions == before and view.doc.source == source)
	view.display(Doc.new(source + "## D\n### X\n### Y\n### Z\n## E\n"), true)
	var d := Doc.child(root_key, "D")
	var e := Doc.child(root_key, "E")
	view.toggle(d)
	var wide: Rect2 = view.board.boxes[d]
	assert(wide.position.y == view.board.boxes[b].end.y + Canvas.Board.GAP.y)
	assert(wide.position.x - view.board.boxes[e].end.x == Canvas.Board.GAP.x)
	assert(wide.end.x == view.board.boxes[c].end.x)
	view.positions[b] = Vector2.ZERO
	view.rebuild()
	assert(view.board.local[b] == Vector2.ZERO)
	for k in view.doc.children[root_key]:
		assert(view.board.boxes[root_key].encloses(view.board.boxes[k]))
		for other in view.doc.children[root_key]:
			assert(k == other or not view.board.boxes[k].intersects(view.board.boxes[other]))


func run() -> void:
	if "--blank" not in OS.get_cmdline_user_args():
		quit(1)
		return
	create_timer(6).timeout.connect(func(): quit(1))
	root.gui_embed_subwindows = true
	app.document.recovery = "user://test-editor-%d.md" % OS.get_process_id()
	root.add_child(app)
	root.size = Vector2i(1180, 760)
	await process_frame
	await process_frame
	add(Vector2(250, 310), "草稿", "这里写说明。")
	add(Vector2(790, 310), "评审")
	var a := Doc.child("", "草稿")
	var b := Doc.child("", "评审")
	assert(view.doc.cards.size() == 2 and view.positions.size() == 2)
	assert(center(a).distance_to(Vector2(250, 310)) < 2)
	drag(view.origin + view.board.pin(a, true) * view.zoom, center(b))
	assert(app.editor.visible and app.editor.mode == App.Editor.Mode.WIRE)
	app.editor.title.text = "提交"
	app.editor.commit()
	assert(view.doc.edges.size() == 1 and view.doc.edges[0].label == "提交")
	var saved := view.doc.source
	mouse(center(b), true, true)
	mouse(center(b), false)
	assert(not app.editor.visible)
	mouse(center(b), true, false, false, MOUSE_BUTTON_RIGHT)
	mouse(center(b), false, false, false, MOUSE_BUTTON_RIGHT)
	assert(app.context.visible)
	var edit: Vector2 = app.context.position + app.context.rect(0).get_center() - view.position
	mouse(edit, true)
	mouse(edit, false)
	assert(app.editor.visible)
	app.editor.title.text = "审核"
	app.editor.commit()
	assert(view.doc.source.contains('n1["草稿"] -->|"提交"| n2["审核"]'))
	assert(view.positions.has(Doc.child("", "审核")))
	app.action(App.Action.UNDO)
	assert(view.doc.source == saved)
	app.action(App.Action.REDO)
	app.action(App.Action.UNDO)
	assert(view.doc.source == saved)
	var undo_size := app.history.size()
	var p := center(a)
	drag(p, p + Vector2(20, 80))
	assert(center(a) == p + Vector2(20, 80))
	assert(saved == view.doc.source and app.history.size() == undo_size)
	drag(Vector2(45, 50), Vector2(933, 545))
	assert(view.selected.size() == 2)
	app.action(App.Action.COPY)
	app.action(App.Action.PASTE)
	assert(view.doc.cards.size() == 4 and view.doc.edges.size() == 2)
	assert(view.doc.source.contains('["评审 2"]'))
	app.action(App.Action.UNDO)
	view.selected = [a]
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab, true)
	assert(app.editor.visible and app.editor.mode == App.Editor.Mode.ADD)
	app.editor.title.text = "待确认"
	app.editor.commit()
	assert(view.doc.children[a].size() == 1)
	assert(view.doc.siblings(a, b))
	view.toggle(a)
	assert(view.board.boxes.size() == 2)
	view.toggle(a)
	assert(view.board.boxes.size() == 3)
	app.action(App.Action.SOURCE)
	assert(app.source.opened and app.source.code.text == view.doc.source)
	assert(not app.editor.visible)
	app.action(App.Action.SOURCE)
	view.fit()
	var output: Dictionary = view.board.routes[0]
	assert(view.board.boxes[a].encloses(output.label))
	assert(is_equal_approx(output.label.get_center().y, output.points[0].y))
	var pos: Vector2 = view.board.routes[0].label.get_center() * view.zoom + view.origin
	mouse(pos, true)
	mouse(pos, false)
	assert(view.selected_line >= 0)
	app.action(App.Action.DELETE)
	assert(view.doc.edges.is_empty())
	drag(view.origin + view.board.pin(b, false) * view.zoom, view.origin + (view.board.boxes[a].position + Vector2(100, 25)) * view.zoom, true)
	assert(app.editor.visible and app.editor.kind.selected == 1)
	app.editor.commit()
	assert(view.doc.edges.size() == 1 and view.doc.edges[0].kind == "—")
	app.request_close()
	assert(app.confirm.visible)
	app.confirm.hide()
	app.example()
	assert(view.doc.cards.size() == 7 and view.doc.edges.size() == 4)
	var section_card := Doc.child(Doc.child("", "从 Markdown 到画布"), "卡片")
	var connection_card := Doc.child(Doc.child("", "从 Markdown 到画布"), "连线")
	var previous: Rect2 = view.board.boxes[connection_card]
	var demo := view.doc.source
	view.toggle(section_card)
	assert(not view.board.boxes[connection_card].intersects(view.board.boxes[section_card]))
	view.toggle(section_card)
	assert(previous == view.board.boxes[connection_card] and demo == view.doc.source)
	assert(view.positions.is_empty())
	app.action(App.Action.SOURCE)
	view._finish_motion()
	drag(view.origin + view.board.pin(section_card, true) * view.zoom, center(connection_card))
	assert(app.editor.visible and app.editor.mode == App.Editor.Mode.WIRE)
	app.editor.submit.pressed.emit()
	assert(view.doc.edges.size() == 5 and view.doc.warnings.is_empty())
	assert(app.source.code.text == demo.replace("    C --> D\n", "    C --> D\n    B --> C\n"))
	app.action(App.Action.UNDO)
	assert(view.doc.source == demo and app.source.code.text == demo)
	app.action(App.Action.SOURCE)
	var both := "```mermaid\nflowchart LR\n    检查 -->|修改| 开始\n    检查 -->|通过| 完成\n```\n# 开始\n\n# 检查\n\n# 完成\n"
	view.display(Doc.new(both), true)
	var middle := Doc.child("", "检查")
	var output_left: Dictionary = view.board.routes[0]
	var output_right: Dictionary = view.board.routes[1]
	var box: Rect2 = view.board.boxes[middle]
	assert(not output_left.sides[0] and output_right.sides[0])
	assert(output_left.label.get_center().x < box.get_center().x and output_right.label.get_center().x > box.get_center().x)
	assert(not output_left.label.intersects(output_right.label))
	for route in view.board.routes:
		assert(box.encloses(route.label) and is_equal_approx(route.label.get_center().y, route.points[0].y))
		assert(view.board.output_at(route.label.get_center()) == route.edge)
	pos = view.origin + output_left.label.get_center() * view.zoom
	mouse(pos, true, false, false, MOUSE_BUTTON_RIGHT)
	mouse(pos, false, false, false, MOUSE_BUTTON_RIGHT)
	assert(app.context.visible)
	edit = app.context.position + app.context.rect(0).get_center() - view.position
	mouse(edit, true)
	mouse(edit, false)
	assert(app.editor.visible and app.editor.mode == App.Editor.Mode.WIRE)
	assert(app.editor.title.text == "修改")
	app.editor.title.text = "重试"
	app.editor.commit()
	assert(view.doc.source.contains('检查 -->|"重试"| 开始'))
	var broken := both.replace("完成\n```", "缺失\n```")
	app.apply(broken)
	assert(app.notice.visible and view.doc.edges.size() == 1)
	app._open_wire(view.doc.edges[0])
	assert(not app.editor.visible and app.source.opened)
	assert(app.source.code.get_caret_line() == 3 and app.source.code.get_line_background_color(3).a > 0)
	assert(view.doc.source == broken)
	app.source.code.set_line(3, "    检查 -->|通过| 完成")
	await process_frame
	await process_frame
	assert(not app.notice.visible and view.doc.edges.size() == 2)
	assert(app.source.code.get_line_background_color(3).a == 0)
	app._open_wire(view.doc.edges[0])
	assert(app.editor.visible)
	app.editor.close()
	var last := view.doc.source
	app.action(App.Action.AUTO)
	assert(view.positions.is_empty() and view.doc.source == last)
	check_expanded_layout()
	app.document.clear_recovery()
	print("Markdown window input, edit, connect, selection, clipboard and undo passed")
	quit()
