extends SceneTree

const App = preload("res://main.gd")
var app := App.new()
var canvas := app.canvas
var panel := app.source
var palette := app.palette
var base := "user://wf-sidebar-%d" % OS.get_process_id()


func _initialize() -> void:
	run.call_deferred()


func mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


func move_mouse(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func key(code: Key, cmd := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.command_or_control_autoremap = cmd
	root.push_input(event, true)


func click(point: Vector2) -> void:
	mouse(point, true)
	mouse(point, false)


func drag(p: Vector2, q: Vector2) -> void:
	mouse(p, true)
	move_mouse(q)
	mouse(q, false)


func item(k: int) -> Vector2:
	return palette.global_position + palette.row(k).get_center()


func center(k: String) -> Vector2:
	return canvas.global_position + canvas.origin + canvas.board.boxes[k].get_center() * canvas.zoom


func run() -> void:
	if not "--blank" in OS.get_cmdline_user_args():
		quit(2)
		return
	create_timer(8).timeout.connect(func(): quit(1))
	root.gui_embed_subwindows = true
	app.document.recent = base + "-recent.txt"
	app.document.recovery = base + "-recovery.md"
	root.add_child(app)
	root.size = Vector2i(1180, 760)
	await process_frame
	await process_frame
	assert(not panel.opened and palette.visible and app.hints.visible)
	var first := canvas.global_position + Vector2(190, 210)
	var second := canvas.global_position + Vector2(570, 210)
	mouse(item(1), true)
	move_mouse(first)
	assert(canvas.drop_box.has_area())
	key(KEY_ESCAPE)
	mouse(first, false)
	assert(canvas.doc.source.is_empty() and not canvas.drop_box.has_area())
	drag(item(1), first)
	assert(canvas.doc.cards.size() == 1)
	var a: String = canvas.selected[0]
	assert(center(a).distance_to(first) < 2)
	drag(item(1), second)
	assert(canvas.doc.cards.size() == 2 and not app.editor.visible)
	var b: String = canvas.selected[0]
	assert(a != b and canvas.doc.cards[b].level == 1)
	assert(center(b).distance_to(second) < 2)
	app.apply(canvas.doc.edit(b, "预览", ""))
	b = App.Doc.child("", "预览")
	assert(not canvas.doc.source.contains("style:"))
	var parent := a
	for level in range(2, 7):
		drag(item(level), center(parent))
		assert(canvas.doc.children[parent].size() == 1)
		parent = canvas.selected[0]
		assert(canvas.doc.cards[parent].level == level)
		canvas.fit()
	for i in 5:
		app.action(App.Action.UNDO)
	assert(canvas.doc.children[a].is_empty())
	canvas.fit()
	drag(item(2), center(a))
	assert(canvas.doc.cards.size() == 3)
	canvas.fit()
	var header: Vector2 = canvas.global_position + canvas.origin + (canvas.board.boxes[a].position + Vector2(76, 24)) * canvas.zoom
	click(header)
	assert(not canvas.board.expanded(a) and canvas._motion_frame)
	await create_timer(0.32).timeout
	assert(not canvas._motion_frame)
	var previous := center(a)
	drag(previous, previous + Vector2(15, 18))
	assert(not canvas.board.expanded(a))
	assert(center(a).distance_to(previous + Vector2(15, 18)) < 2)
	canvas.fit()
	click(center(a))
	assert(canvas.board.expanded(a))
	await create_timer(0.32).timeout
	canvas.fit()
	assert(canvas.auto_fit)
	var before := canvas.doc.source
	click(panel.toggle.get_global_rect().get_center())
	await process_frame
	assert(panel.opened and panel.code.has_focus() and panel.code.text == before)
	assert(canvas.get_global_rect().end.x == panel.position.x)
	drag(item(4), panel.code.get_global_rect().get_center())
	assert(canvas.doc.source == before)
	assert(panel.code.get_caret_line() == canvas.doc.cards[canvas.selected[0]].start)
	panel.code.set_caret_line(0)
	panel.code.insert_text_at_caret("# 引言\n\n")
	await process_frame
	await process_frame
	assert(canvas.doc.cards.size() == 4 and canvas.doc.source == panel.code.text)
	assert(not app.editor.visible and panel.code.has_focus())
	key(KEY_TAB)
	await process_frame
	assert(not app.editor.visible)
	key(KEY_Z, true)
	await process_frame
	assert(canvas.doc.source == before and panel.code.text == before)
	app.action(App.Action.REDO)
	assert(canvas.doc.cards.size() == 4 and panel.code.text == canvas.doc.source)
	app.action(App.Action.UNDO)
	canvas.fit()
	var p := center(b)
	drag(p, p + Vector2(0, 40))
	assert(panel.code.text == canvas.doc.source and canvas.doc.source == before)
	var saved := canvas.doc.source
	app.write_file(base + ".md")
	assert(FileAccess.get_file_as_string(base + ".md") == saved)
	drag(panel._bar.get_global_rect().get_center(), panel._bar.get_global_rect().get_center() - Vector2(32, 0))
	assert(panel.size.x > 400)
	assert(panel.directory.tooltip_text == ProjectSettings.globalize_path(base + ".md"))
	app.apply("# 新章节\n\n" + saved)
	var dirty := canvas.doc.source
	click(panel.filename.get_global_rect().get_center())
	await process_frame
	assert(panel.filename.has_focus())
	panel.filename.text = base.get_file() + "-renamed"
	key(KEY_ENTER)
	await process_frame
	var renamed := base + "-renamed.md"
	assert(app.document.path == renamed)
	assert(not FileAccess.file_exists(base + ".md") and FileAccess.get_file_as_string(renamed) == saved)
	assert(panel.directory.tooltip_text == ProjectSettings.globalize_path(renamed))
	assert(panel.filename.text == renamed.get_file() and FileAccess.get_file_as_string(app.document.recent) == renamed)
	assert(not app.document.external_change())
	assert(canvas.doc.source == dirty and app.document.saved == saved)
	app.save()
	assert(FileAccess.get_file_as_string(renamed) == dirty)
	assert(App.Documents.write_text(base + ".md", "held") == OK)
	assert(app.document.rename_file(base.get_file()) == ERR_ALREADY_EXISTS)
	assert(app.document.rename_file("../elsewhere") == ERR_INVALID_PARAMETER)
	assert(app.document.path == renamed and FileAccess.get_file_as_string(base + ".md") == "held")
	click(panel.filename.get_global_rect().get_center())
	panel.filename.text = "aborted.md"
	key(KEY_ESCAPE)
	assert(app.document.path == renamed and panel.filename.text == renamed.get_file())
	var bom := String.chr(0xfeff)
	app.apply(bom + "# 甲\r\n")
	panel.code.set_caret_line(1)
	panel.code.insert_text_at_caret("# 乙\n")
	await process_frame
	await process_frame
	assert(canvas.doc.source == bom + "# 甲\r\n# 乙\r\n")
	click(panel.toggle.get_global_rect().get_center())
	assert(not panel.opened and canvas.has_focus())
	app.document.clear_recovery()
	for tmp in [base + ".md", app.document.recent, renamed]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	print("H1-H6 drops, single click folding, live Markdown, undo, resize, file rename and BOM/CRLF passed")
	quit(0)
