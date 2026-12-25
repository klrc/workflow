extends Node

const ContextMenu = preload("res://context_menu.gd")
const Item = ContextMenu.Action
const Doc = preload("res://markdown/document.gd")
const Documents = preload("res://documents.gd")
const Canvas = preload("res://canvas.gd")
const Editor = preload("res://editor.gd")
const Style = preload("res://style.gd")
const SavePrompt = preload("res://save_prompt.gd")
const Hints = preload("res://hints.gd")
const Palette = preload("res://palette.gd")
const SourcePanel = preload("res://source_panel.gd")
const EXAMPLE := "res://sample.md"
enum Action { NEW, OPEN, SAMPLE, SAVE, AS, RELOAD, CLOSE, UNDO, REDO, COPY, PASTE, ADD, CHILD, EDIT, DELETE, SOURCE, FIT, IN, OUT, EXPAND, COLLAPSE, GRID, AUTO, HELP, LICENSE, UPGRADE, PALETTE }

var document := Documents.new()
var canvas := Canvas.new()
var editor := Editor.new()
var confirm := SavePrompt.new()
var chooser := FileDialog.new()
var menu := MenuBar.new()
var context := ContextMenu.new()
var alert := AcceptDialog.new()
var reload_prompt := ConfirmationDialog.new()
var hint := Label.new()
var notice := Button.new()
var _issue_index := 0
var sample_button := Button.new()
var palette := Palette.new()
var hints := Hints.new()
var source := SourcePanel.new()
var _source_width := 0.0
var _hide_palette := false
var _last_input := -1
var backup_timer := Timer.new()
var history: Array[String] = []
var future: Array[String] = []
var close_after_save := false
var choosing := false
var conflict := false
var _view_menu: PopupMenu
var _toast := 0
var _local_clipboard := ""
var _switching := false


func _ready() -> void:
	get_tree().auto_accept_quit = false
	var win := get_window()
	# Project fonts load before the first editor import has produced font data.
	ThemeDB.get_default_theme().default_font = preload("res://font.tres")
	win.close_requested.connect(request_close)
	win.files_dropped.connect(open_files)
	win.dpi_changed.connect(update_scale)
	update_scale()
	if DisplayServer.get_name() != "headless":
		var area := DisplayServer.screen_get_usable_rect(win.current_screen)
		win.size = Vector2i(Vector2(1180, 760) * win.content_scale_factor).min(area.size)
		win.position = area.position + (area.size - win.size) / 2
	add_child(canvas)
	canvas.change.connect(apply)
	canvas.create.connect(create_card)
	canvas.relation.connect(_open_wire)
	canvas.context.connect(show_context)
	canvas.open_link.connect(open_link)
	canvas.hint.connect(toast)
	build_menus()
	build_tools()
	add_child(context)
	context.hidden.connect(canvas.grab_focus)
	add_child(editor)
	editor.applied.connect(_edited)
	editor.dismissed.connect(canvas.grab_focus)
	add_child(confirm)
	confirm.save_requested.connect(save.bind(false, true))
	confirm.discard_requested.connect(finish_close)
	confirm.canceled.connect(canvas.grab_focus)
	for popup in [chooser, alert, reload_prompt]:
		add_child(popup)
		popup.transient = true
		popup.exclusive = true
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.use_native_dialog = true
	chooser.file_selected.connect(_chosen)
	chooser.canceled.connect(func():
		choosing = false
		close_after_save = false
		canvas.grab_focus()
	)
	reload_prompt.title = "重新载入磁盘版本？"
	reload_prompt.dialog_text = "本地修改可以通过撤销找回。也可以取消后先另存一份。"
	reload_prompt.ok_button_text = "重新载入"
	reload_prompt.cancel_button_text = "取消"
	reload_prompt.confirmed.connect(reload_document)
	backup_timer.one_shot = true
	backup_timer.wait_time = 0.8
	backup_timer.timeout.connect(backup)
	add_child(backup_timer)
	var watcher := Timer.new()
	watcher.wait_time = 1.0
	watcher.timeout.connect(check_disk)
	add_child(watcher)
	watcher.start()
	win.size_changed.connect(layout)
	start.call_deferred()


func update_scale() -> void:
	var win := get_window()
	var scale := DisplayServer.screen_get_scale(win.current_screen)
	if OS.get_name() == "Windows":
		scale = DisplayServer.screen_get_dpi(win.current_screen) / 96.0
	win.content_scale_factor = maxf(1, scale)
	win.min_size = Vector2i(Vector2(520, 368) * win.content_scale_factor)


func build_tools() -> void:
	add_child(palette)
	palette.dragging.connect(_drag_item)
	palette.canceled.connect(canvas.clear_drop)
	canvas.card_picked.connect(func(k): source.locate(canvas.doc.cards[k].start))
	canvas.draw.connect(_update_hints)
	add_child(hints)
	add_child(source)
	source.toggle_requested.connect(action.bind(Action.SOURCE))
	source.edited.connect(_source_edit)
	source.rename_requested.connect(_rename_document)
	source.width_requested.connect(func(width):
		_source_width = width
		layout()
	)
	add_child(hint)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color("#4f585f"))
	add_child(sample_button)
	sample_button.flat = true
	sample_button.text = "打开示例  ·  从 Markdown 到画布"
	sample_button.add_theme_color_override("font_color", Color("#195f68"))
	sample_button.add_theme_color_override("font_hover_color", Color("#125188"))
	sample_button.add_theme_font_size_override("font_size", 14)
	sample_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sample_button.pressed.connect(action.bind(Action.SAMPLE))
	sample_button.hide()
	add_child(notice)
	notice.add_theme_font_size_override("font_size", 13)
	var style := Style.box(Color("#34393d"), 8)
	style.set_content_margin_all(9)
	notice.add_theme_stylebox_override("normal", style)
	notice.add_theme_color_override("font_color", Style.COPPER)
	notice.pressed.connect(status_detail)
	notice.hide()


func layout() -> void:
	var s := get_viewport().get_visible_rect().size
	var offset := 0.0
	if not menu.is_native_menu():
		offset = menu.get_combined_minimum_size().y
		menu.size = Vector2(s.x, offset)
	var height := s.y - offset
	var left := float(Palette.WIDTH) if not _hide_palette and (not source.opened or s.x >= 824) else 0.0
	var right := 0.0
	if source.opened:
		right = clampf(_source_width if _source_width > 0 else roundf(s.x * 0.33), 250, maxf(250, s.x - left - 328))
		source.position = Vector2(s.x - right, offset)
		source.size = Vector2(right, height)
	else:
		source.position = Vector2(s.x - 48, offset + 13)
		source.size = source.toggle.size
	palette.visible = left > 0
	palette.position = Vector2(0, offset)
	palette.size = Vector2(left, height)
	canvas.position = Vector2(left, offset)
	var original := canvas.size
	var space := Vector2(s.x - left - right, height)
	if space != original:
		canvas.size = space
		if canvas.auto_fit:
			canvas.fit(true)
		else:
			canvas.origin += (space - original) * 0.5
			canvas.queue_redraw()
	hints.position = canvas.position
	hints.size = canvas.size
	hint.position = Vector2(left + 20, s.y - hints.reserved_height() - 32)
	hint.size = Vector2(maxf(0, space.x - 40), 24)
	hint.clip_text = true
	sample_button.reset_size()
	sample_button.position = canvas.position + (space - sample_button.size) * 0.5 + Vector2(0, 57)
	notice.reset_size()
	notice.position = Vector2(left + (space.x - notice.size.x) / 2, 14 + offset)


func _update_hints() -> void:
	var state := "idle"
	if palette.is_dragging():
		state = "build"
	elif canvas.gesture != Canvas.Gesture.NONE:
		state = ["idle", "pan", "move", "connect", "marquee"][canvas.gesture]
	elif canvas.selected_line >= 0:
		state = "wire"
	elif not canvas.selected.is_empty():
		state = "node" if canvas.selected.size() == 1 else "selection"
	hints.set_context(state, canvas.grid)


func _drag_item(level: int, at: Vector2, released: bool) -> void:
	canvas.clear_drop()
	if not canvas.get_global_rect().has_point(at):
		return
	var doc := canvas.doc
	var world := canvas.world(at - canvas.global_position)
	var hit := canvas.board.hit(world, true)
	var group := hit
	while group != "" and doc.cards[group].level >= level:
		group = doc.cards[group].parent
	var label: String = Palette.NAMES[level - 1]
	var title := label
	var index := 2
	while doc.cards.has(Doc.child(group, title)):
		title = "%s %d" % [label, index]
		index += 1
	var offset: Vector2 = canvas.board.offsets.get(group, world)
	var point := world - offset - Canvas.Board.CARD * 0.5
	if hit != group:
		# Dropping on a peer adds a sibling beside it.
		var peer := hit
		while doc.cards[peer].parent != group:
			peer = doc.cards[peer].parent
		var box: Rect2 = canvas.board.boxes[peer]
		point = Vector2(box.end.x + Canvas.Board.GAP.x, box.position.y) - offset
	if group != "":
		point = point.max(Vector2.ZERO)
	if canvas.grid:
		point = point.snapped(Vector2(20, 20))
	var corner := offset + point if canvas.board.offsets.has(group) else world - Canvas.Board.CARD * 0.5
	if hit != group:
		for _attempt in doc.children[group].size():
			var rect := Rect2(corner, Canvas.Board.CARD)
			if not doc.children[group].any(func(k): return canvas.board.boxes[k].intersects(rect)):
				break
			corner.y += Canvas.Board.CARD.y + Canvas.Board.GAP.y
		point = corner - offset
	if not released:
		canvas.preview_drop(group, corner, title, level)
		return
	canvas.grab_focus()
	var key := Doc.child(group, title)
	var text := doc.add(group, title, "", level)
	if text != doc.source:
		canvas.folded.erase(group)
		canvas.positions[key] = point.round()
	apply(text)
	if canvas.board.boxes.has(key):
		canvas.selected = [key]
		source.locate(canvas.doc.cards[key].start)
		if not Rect2(Vector2.ZERO, canvas.size).has_point(canvas.origin + canvas.board.boxes[key].get_center() * canvas.zoom):
			canvas.reveal(key)
		canvas.queue_redraw()


func _toggle_source() -> void:
	source.set_open(not source.opened)
	layout()
	if source.opened:
		source.sync(canvas.doc)
		if canvas.selected.size() == 1:
			source.locate(canvas.doc.cards[canvas.selected[0]].start)
		source.code.grab_focus()
	else:
		canvas.grab_focus()
	_last_input = -1


func _source_edit() -> void:
	var content := source.markdown(canvas.doc)
	if content == canvas.doc.source:
		return
	var previous := canvas.board.bounds
	apply(content, true)
	if canvas.auto_fit and previous != canvas.board.bounds:
		canvas.fit(true)


func toast(text: String) -> void:
	_toast += 1
	var current := _toast
	hint.text = text
	await get_tree().create_timer(4).timeout
	if _toast == current:
		_toast = 0
		hint.text = ""


func make_menu(label: String) -> PopupMenu:
	var popup := PopupMenu.new()
	popup.name = label
	menu.add_child(popup)
	popup.id_pressed.connect(action)
	return popup


func build_menus() -> void:
	menu.prefer_global_menu = true
	add_child(menu)
	var cmd := KEY_MASK_META if OS.get_name() == "macOS" else KEY_MASK_CTRL
	var file := make_menu("文件")
	file.add_item("新建 Markdown", Action.NEW, cmd | KEY_N)
	file.add_item("打开…", Action.OPEN, cmd | KEY_O)
	file.add_item("打开示例副本", Action.SAMPLE)
	file.add_separator()
	file.add_item("保存", Action.SAVE, cmd | KEY_S)
	file.add_item("另存为…", Action.AS, cmd | KEY_MASK_SHIFT | KEY_S)
	file.add_item("重新载入", Action.RELOAD, cmd | KEY_R)
	file.add_item("关闭窗口", Action.CLOSE, cmd | KEY_W)
	var edit := make_menu("编辑")
	edit.add_item("撤销", Action.UNDO, cmd | KEY_Z)
	edit.add_item("重做", Action.REDO, cmd | KEY_MASK_SHIFT | KEY_Z)
	edit.add_separator()
	edit.add_item("复制", Action.COPY, cmd | KEY_C)
	edit.add_item("粘贴", Action.PASTE, cmd | KEY_V)
	edit.add_item("新建章节", Action.ADD, cmd | KEY_T)
	edit.add_item("添加子章节", Action.CHILD, cmd | KEY_MASK_SHIFT | KEY_T)
	edit.add_item("编辑章节", Action.EDIT)
	edit.add_item("删除所选", Action.DELETE)
	_view_menu = make_menu("显示")
	_view_menu.add_check_item("显示组件栏", Action.PALETTE, cmd | KEY_BACKSLASH)
	_view_menu.set_item_checked(_view_menu.get_item_index(Action.PALETTE), true)
	_view_menu.add_check_item("显示 Markdown 编辑栏", Action.SOURCE, cmd | KEY_E)
	_view_menu.add_separator()
	_view_menu.add_item("显示全图", Action.FIT, cmd | KEY_0)
	_view_menu.add_item("放大", Action.IN, cmd | KEY_EQUAL)
	_view_menu.add_item("缩小", Action.OUT, cmd | KEY_MINUS)
	_view_menu.add_separator()
	_view_menu.add_item("全部展开", Action.EXPAND)
	_view_menu.add_item("全部折叠", Action.COLLAPSE)
	_view_menu.add_check_item("网格吸附", Action.GRID, cmd | KEY_G)
	_view_menu.add_item("恢复自动排列", Action.AUTO)
	var prefs := ConfigFile.new()
	prefs.load("user://view.cfg")
	canvas.grid = prefs.get_value("view", "grid", false)
	_view_menu.set_item_checked(_view_menu.get_item_index(Action.GRID), canvas.grid)
	var help := make_menu("帮助")
	help.add_item("画布操作指南", Action.HELP)
	help.add_item("切换到已安装的新版", Action.UPGRADE)
	help.add_item("Godot 引擎许可", Action.LICENSE)


func show_context(key: String, edge: Dictionary, at: Vector2) -> void:
	context.clear()
	var mod := "⌘" if OS.get_name() == "macOS" else "Ctrl+"
	var remove := "⌫" if OS.get_name() == "macOS" else "Del"
	if not edge.is_empty():
		if canvas.doc.graphs[edge.graph].issues.is_empty():
			context.add_item(Item.EDIT, "编辑输出条件", _open_wire.bind(edge), "Enter")
			context.add_separator()
			context.add_item(Item.REMOVE, "断开连线", func(): apply(canvas.doc.disconnect_line(edge.line)), remove)
		else:
			context.add_item(Item.SOURCE, "在 Markdown 中查看问题", _open_wire.bind(edge), "Enter")
	elif key != "":
		var card: Dictionary = canvas.doc.cards[key]
		context.add_item(Item.EDIT, "编辑章节", editor.edit_card.bind(canvas.doc, key), "Enter")
		if canvas.doc.can_expand(key):
			var open := canvas.board.expanded(key)
			context.add_item(Item.COLLAPSE_ALL if open else Item.EXPAND_ALL, "收起" if open else "展开", canvas.toggle.bind(key))
		for ref in card.links:
			context.add_item(Item.LINK, ref[0], open_link.bind(ref[1]))
		context.add_separator()
		context.add_item(Item.ADD, "添加同级章节", create_card.bind(card.parent, Vector2.INF, card.level))
		if card.level < 6:
			context.add_item(Item.ADD, "添加子章节", create_card.bind(key, Vector2.INF), "Tab")
		context.add_item(Item.COPY, "复制章节", copy_cards, mod + "C")
		if card.level < 6:
			context.add_item(Item.PASTE, "粘贴为子章节", paste_cards.bind(key))
		context.add_separator()
		context.add_item(Item.REMOVE, "删除所选章节" if canvas.selected.size() > 1 else "删除章节", canvas.remove, remove)
	else:
		var parent := canvas.board.hit(at, true)
		context.add_item(Item.ADD, "新建章节" if parent.is_empty() else "添加子章节", create_card.bind(parent, at))
		context.add_item(Item.PASTE, "粘贴章节", paste_cards.bind(parent))
		context.add_separator()
		context.add_item(Item.EXPAND_ALL, "全部展开", action.bind(Action.EXPAND))
		context.add_item(Item.COLLAPSE_ALL, "全部收起", action.bind(Action.COLLAPSE))
		context.add_item(Item.FIT, "显示全图", canvas.fit, "F")
		context.add_item(Item.SOURCE, "收起 Markdown" if source.opened else "显示 Markdown", action.bind(Action.SOURCE), mod + "E")
	context.open_at(canvas.global_position + canvas.origin + at * canvas.zoom)


func busy() -> bool:
	return palette.is_dragging() or editor.visible or context.visible or confirm.visible or choosing or chooser.visible or alert.visible or reload_prompt.visible or canvas.gesture != Canvas.Gesture.NONE


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and palette.is_dragging():
			palette.cancel_drag()
			get_viewport().set_input_as_handled()
		elif source.filename.has_focus():
			if event.keycode == KEY_ESCAPE:
				source.code.grab_focus()
				get_viewport().set_input_as_handled()
			return
		elif source.code.has_focus() and not busy():
			if event.is_command_or_control_pressed() and event.keycode == KEY_Z:
				action(Action.REDO if event.shift_pressed else Action.UNDO)
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_ESCAPE and not source.code.has_selection():
				action(Action.SOURCE)
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and canvas.gesture != Canvas.Gesture.NONE:
			canvas.cancel()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_TAB and not busy() and not event.is_command_or_control_pressed():
			action(Action.CHILD)
			get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if source.filename.has_focus() or source.code.has_focus() or not event is InputEventKey or not event.pressed or event.echo or busy() or event.is_command_or_control_pressed():
		return
	match event.keycode:
		KEY_DELETE, KEY_BACKSPACE: action(Action.DELETE)
		KEY_F: action(Action.FIT)
		KEY_ENTER, KEY_KP_ENTER: action(Action.EDIT)
		KEY_ESCAPE:
			canvas.selected.clear()
			canvas.selected_line = -1
			canvas.queue_redraw()
		_: return
	get_viewport().set_input_as_handled()


func action(id: int) -> void:
	if editor.visible:
		var field := get_viewport().gui_get_focus_owner()
		if id == Action.SAVE:
			editor.commit()
			if not editor.visible:
				save()
		elif field is LineEdit or field is TextEdit:
			match id:
				Action.UNDO: field.undo()
				Action.REDO: field.redo()
				Action.COPY: field.menu_option(LineEdit.MENU_COPY if field is LineEdit else TextEdit.MENU_COPY)
				Action.PASTE: field.menu_option(LineEdit.MENU_PASTE if field is LineEdit else TextEdit.MENU_PASTE)
		return
	if busy():
		return
	if source.filename.has_focus():
		match id:
			Action.UNDO: source.filename.undo()
			Action.REDO: source.filename.redo()
			Action.COPY: source.filename.menu_option(LineEdit.MENU_COPY)
			Action.PASTE: source.filename.menu_option(LineEdit.MENU_PASTE)
			Action.SAVE:
				if _rename_document(source.filename.text):
					save()
			_: source.code.grab_focus()
		if id in [Action.UNDO, Action.REDO, Action.COPY, Action.PASTE, Action.SAVE, Action.EDIT, Action.DELETE]:
			return
	if source.code.has_focus() and id in [Action.COPY, Action.PASTE]:
		source.code.menu_option(TextEdit.MENU_COPY if id == Action.COPY else TextEdit.MENU_PASTE)
		return
	var key := "" if canvas.selected.is_empty() else str(canvas.selected.back())
	match id:
		Action.NEW: spawn(["--blank"])
		Action.OPEN: choose(false)
		Action.SAMPLE:
			if document.path.is_empty() and canvas.doc.source.is_empty():
				example()
			else:
				spawn(["--sample"])
		Action.SAVE: save()
		Action.AS: save(true)
		Action.RELOAD:
			if document.path.is_empty():
				toast("请先保存文档。")
			elif canvas.doc.source == document.saved:
				reload_document()
			else:
				reload_prompt.content_scale_factor = get_window().content_scale_factor
				reload_prompt.popup_centered()
		Action.CLOSE: request_close()
		Action.UNDO: travel(history, future)
		Action.REDO: travel(future, history)
		Action.COPY: copy_cards()
		Action.PASTE: paste_cards(canvas.doc.cards[key].parent if key != "" else "")
		Action.ADD: create_card("", Vector2.INF)
		Action.CHILD:
			if key != "":
				create_card(key, Vector2.INF)
			else:
				toast("先选中父章节。")
		Action.EDIT:
			if key != "":
				editor.edit_card(canvas.doc, key)
			elif canvas.selected_line != -1:
				for e in canvas.doc.edges:
					if e.line == canvas.selected_line:
						_open_wire(e)
		Action.DELETE: canvas.remove()
		Action.PALETTE:
			_hide_palette = not _hide_palette
			_view_menu.set_item_checked(_view_menu.get_item_index(Action.PALETTE), not _hide_palette)
			layout()
		Action.SOURCE:
			_toggle_source()
			_view_menu.set_item_checked(_view_menu.get_item_index(Action.SOURCE), source.opened)
		Action.FIT: canvas.fit()
		Action.IN: canvas.zoom_at(canvas.size / 2, 1.18)
		Action.OUT: canvas.zoom_at(canvas.size / 2, 1.0 / 1.18)
		Action.EXPAND, Action.COLLAPSE: canvas.toggle_all(id == Action.COLLAPSE)
		Action.GRID:
			canvas.grid = not canvas.grid
			_view_menu.set_item_checked(_view_menu.get_item_index(Action.GRID), canvas.grid)
			var prefs := ConfigFile.new()
			prefs.load("user://view.cfg")
			prefs.set_value("view", "grid", canvas.grid)
			prefs.save("user://view.cfg")
			canvas.queue_redraw()
		Action.AUTO:
			canvas.positions.clear()
			canvas.rebuild()
			canvas.fit()
		Action.LICENSE: OS.shell_open("https://godotengine.org/license/")
		Action.UPGRADE: switch_version()
		Action.HELP:
			message("在画布上编写 Markdown", "\n\n".join([
				"单击卡片展开或收起正文和子章节。右键选择「编辑章节」。选中卡片按 Tab 添加子章节。",
				"将卡片边缘的圆点拖到同组的另一张卡片上。输出条件显示在起点卡片内。右键点击条件或连线可以编辑或断开。",
				"空白处拖动框选，Shift 追加选择。滚轮缩放，空格拖动或触控板双指平移。按 F 显示全图。",
				"把左栏标题拖到画布上，或拖到上级标题里。点击右上角图标或按 ⌘ / Ctrl + E 展开 Markdown 编辑栏。"
			]))


func create_card(group: String, at: Vector2, level := 0) -> void:
	if group != "" and canvas.doc.cards[group].level >= 6:
		toast("Markdown 标题最多六级。")
		return
	var point := Vector2.INF
	if at.is_finite():
		point = at - canvas.board.offsets[group] - Canvas.Board.CARD / 2
		if group != "":
			point = point.max(Vector2.ZERO)
	editor.new_card(canvas.doc, group, point, level)


func _edited(text: String, focus: String) -> void:
	if editor.mode == Editor.Mode.CARD and focus != editor.key:
		for state in [canvas.folded, canvas.reading, canvas.positions]:
			for k: String in state.keys():
				if k == editor.key or k.begins_with(editor.key + Doc.SEP):
					state[focus + k.substr(editor.key.length())] = state[k]
					state.erase(k)
	if editor.mode == Editor.Mode.ADD:
		canvas.folded.erase(editor.parent)
		if editor.point.is_finite():
			canvas.positions[focus] = editor.point.round()
	var was_blank := canvas.doc.cards.is_empty()
	apply(text)
	if focus != "" and canvas.board.boxes.has(focus):
		canvas.selected = [focus]
		if not Rect2(Vector2.ZERO, canvas.size).has_point(canvas.origin + canvas.board.boxes[focus].get_center() * canvas.zoom):
			canvas.reveal(focus)
		canvas.queue_redraw()
	elif was_blank:
		canvas.fit()


func copy_cards() -> void:
	if canvas.selected.is_empty():
		return
	_local_clipboard = canvas.doc.fragment(canvas.selected)
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(_local_clipboard)
	toast("已复制为 Markdown。")


func paste_cards(parent: String) -> void:
	var text := DisplayServer.clipboard_get() if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) else _local_clipboard
	var old := canvas.doc
	apply(old.insert(parent, Doc.new(text)))
	for k in canvas.doc.children[parent]:
		if not old.cards.has(k):
			canvas.reveal(k)
			break


func apply(text: String, typing := false) -> void:
	if text == canvas.doc.source:
		if not canvas.doc.error.is_empty():
			toast(canvas.doc.error)
			canvas.doc.error = ""
		return
	var now := Time.get_ticks_msec()
	if not typing or _last_input < 0 or now - _last_input > 650 or canvas.doc.source == document.saved:
		history.append(canvas.doc.source)
	_last_input = now if typing else -1
	future.clear()
	canvas.display(Doc.new(text))
	refresh()


func travel(from: Array[String], to: Array[String]) -> void:
	if from.is_empty():
		return
	_last_input = -1
	to.append(canvas.doc.source)
	canvas.display(Doc.new(from.pop_back()))
	refresh()


func refresh() -> void:
	source.sync(canvas.doc)
	var label := document.display_name()
	source.set_file(label, document.path)
	get_window().title = label + (" *" if canvas.doc.source != document.saved else "") + " — Workflow"
	sample_button.visible = document.path.is_empty() and canvas.doc.source.is_empty()
	notice.visible = conflict or not canvas.doc.warnings.is_empty()
	_issue_index = 0
	notice.text = "磁盘上有变化 · 查看" if conflict else "%d 处需要检查 · 定位" % canvas.doc.issues.size()
	notice.tooltip_text = "" if conflict else "\n".join(canvas.doc.warnings.slice(0, 10))
	layout()
	backup_timer.start()


func status_detail() -> void:
	if conflict:
		message("磁盘版本有变化", "本地修改仍在画布上。可以用「文件 → 另存为」保留副本，或在「文件 → 重新载入」后撤销以查看本地版本。")
	elif not canvas.doc.issues.is_empty():
		var rows := canvas.doc.issues.keys()
		rows.sort()
		_show_issue(rows[_issue_index])
		_issue_index = (_issue_index + 1) % rows.size()


func _open_wire(edge: Dictionary) -> void:
	var graph := canvas.doc.graph_for(edge.a, edge.b, edge.line)
	if graph and not graph.issues.is_empty():
		_show_issue(graph.issues.keys()[0])
	else:
		editor.edit_wire(canvas.doc, edge)


func _show_issue(row: int) -> void:
	if not source.opened:
		action(Action.SOURCE)
	source.code.grab_focus()
	source.locate(row)
	toast("第 %d 行 · %s" % [row + 1, canvas.doc.issues[row]])


func message(label: String, text: String) -> void:
	alert.title = label
	alert.dialog_text = text
	alert.content_scale_factor = get_window().content_scale_factor
	alert.popup_centered()


func example() -> void:
	canvas.display(Doc.new(FileAccess.get_file_as_string(EXAMPLE)), true)
	refresh()


func start() -> void:
	layout()
	var args := OS.get_cmdline_user_args()
	var paths := PackedStringArray()
	for arg in OS.get_cmdline_args() + args:
		if Documents.supported(arg) and FileAccess.file_exists(arg) and not paths.has(arg):
			paths.append(arg)
	if not paths.is_empty():
		if "--recover" in args:
			restore(paths[0])
		else:
			load_path(paths[0])
		for i in range(1, paths.size()):
			spawn([paths[i]])
	elif "--sample" in args:
		example()
	elif "--blank" not in args:
		var interrupted := Documents.interrupted_sessions()
		if not interrupted.is_empty():
			restore(interrupted[0])
			for i in range(1, interrupted.size()):
				spawn(["--recover", interrupted[i]])
		elif FileAccess.file_exists(document.recent):
			var recent := FileAccess.get_file_as_string(document.recent)
			if Documents.supported(recent) and FileAccess.file_exists(recent):
				load_path(recent)
	if canvas.doc.source.is_empty():
		canvas.display(Doc.new(), true)
	canvas.grab_focus()
	refresh()
	if "--anchor" in args and args.find("--anchor") + 1 < args.size():
		open_link("#" + args[args.find("--anchor") + 1])
	if "--resume-view" in args and not document.path.is_empty():
		var index := args.find("--resume-view") + 1
		if index < args.size():
			resume_view(args[index])


func load_path(file: String) -> void:
	if not document.open(file):
		message("无法打开文件", document.error + "\n" + file)
		return
	_last_input = -1
	history.clear()
	future.clear()
	conflict = false
	Documents.write_text(document.recent, file)
	canvas.directory = document.path.get_base_dir()
	canvas.display(Doc.new(document.saved), true)
	refresh()


func restore(file: String) -> void:
	var copy := Documents.new()
	if not copy.open(file):
		message("无法打开恢复副本", file)
		return
	canvas.display(Doc.new(copy.saved), true)
	if not copy.saved.is_empty() and document.backup(copy.saved) == OK and file.get_base_dir() == ProjectSettings.globalize_path("user://").trim_suffix("/") and file.get_file().begins_with("recovery-"):
		DirAccess.remove_absolute(file)
	toast("已恢复上次未保存的内容。请另存为 Markdown。")


func open_files(paths: PackedStringArray) -> void:
	for file in paths:
		if not Documents.supported(file):
			toast("请选择 Markdown 文件。")
		elif file == document.path:
			get_window().grab_focus()
		elif document.path.is_empty() and canvas.doc.source.is_empty() and history.is_empty() and not busy():
			load_path(file)
		else:
			spawn([file])


func open_link(url: String) -> void:
	if url.begins_with("https://") or url.begins_with("http://"):
		OS.shell_open(url)
		return
	var file := url.get_slice("#", 0).uri_decode()
	var slug := url.get_slice("#", 1).uri_decode()
	if not file.is_empty():
		if not file.is_absolute_path() and document.path.is_empty():
			message("请先保存文档", "保存后才可以确定相对路径。")
			return
		if not file.is_absolute_path():
			file = document.path.get_base_dir().path_join(file).simplify_path()
		if not Documents.supported(file) or not FileAccess.file_exists(file):
			message("找不到 Markdown 文档", file)
			return
		spawn([file, "--anchor", slug] if not slug.is_empty() else [file])
		return
	for k in canvas.doc.cards:
		if Doc.anchor(canvas.doc.cards[k].title) == slug:
			canvas.reveal(k)
			return
	toast("找不到链接指向的章节。")


func backup() -> void:
	if document.backup(canvas.doc.source) != OK:
		toast("恢复副本写入失败，请保存文档。")


func check_disk() -> void:
	if document.path.is_empty() or busy() or _switching:
		return
	var changed := document.external_change()
	if changed and canvas.doc.source == document.saved and FileAccess.file_exists(document.path):
		reload_document(false)
	elif conflict != changed:
		conflict = changed
		refresh()


func reload_document(manual := true) -> void:
	if not document.open(document.path):
		if manual:
			message("无法重新载入", document.error)
		conflict = true
		refresh()
		return
	conflict = false
	if canvas.doc.source != document.saved:
		apply(document.saved)
	else:
		refresh()


func choose(saving: bool) -> void:
	choosing = true
	chooser.content_scale_factor = get_window().content_scale_factor
	chooser.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	chooser.title = "另存为" if saving else "打开 Markdown"
	chooser.filters = PackedStringArray(["*.md,*.markdown ; Markdown"])
	if document.path.is_absolute_path():
		chooser.current_dir = document.path.get_base_dir()
	chooser.current_file = (document.display_name()) if saving else ""
	chooser.popup_centered_ratio(0.7)


func _chosen(file: String) -> void:
	choosing = false
	if chooser.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		if file.get_extension().is_empty() and FileAccess.file_exists(file + ".md"):
			close_after_save = false
			message("文件已经存在", "请重新选择文件名，或选择要替换的 .md 文件。")
			return
		write_file(file + ".md" if file.get_extension().is_empty() else file)
	else:
		open_files([file])


func save(as_copy := false, then_close := false) -> void:
	close_after_save = then_close
	if as_copy or document.path.is_empty():
		choose(true)
	else:
		write_file(document.path)


func _rename_document(filename: String) -> bool:
	var result := document.rename_file(filename)
	source.code.grab_focus()
	if result != OK:
		message("无法改名", document.error)
		return false
	refresh()
	return true


func write_file(file: String) -> void:
	var result := document.save(file, canvas.doc.source)
	if result != OK:
		close_after_save = false
		if result == ERR_ALREADY_IN_USE:
			conflict = true
			refresh()
			message("磁盘版本有变化", "已保留本地修改。请另存为其他文件，或先重新载入。")
		else:
			message("无法保存 Markdown", file + "\n" + error_string(result))
	elif close_after_save:
		finish_close()
	else:
		conflict = false
		if canvas.directory != document.path.get_base_dir():
			canvas.directory = document.path.get_base_dir()
			canvas.rebuild()
		refresh()
		toast("已保存  " + file.get_file())


func request_close() -> void:
	if busy():
		return
	if canvas.doc.source == document.saved:
		finish_close()
	else:
		confirm.ask(document.display_name())


func finish_close() -> void:
	document.clear_recovery()
	get_tree().quit()


func _args(args: PackedStringArray) -> PackedStringArray:
	var options := PackedStringArray()
	if OS.has_feature("editor"):
		options.append_array(["--path", ProjectSettings.globalize_path("res://")])
	if DisplayServer.get_name() == "headless":
		options.append("--headless")
	options.append("--")
	options.append_array(args)
	return options


func spawn(args: PackedStringArray) -> void:
	if OS.create_instance(_args(args)) < 0:
		message("无法打开新窗口", "请重新启动 Workflow。")


func switch_version() -> void:
	if _switching or busy():
		return
	if document.path.is_empty() or canvas.doc.source != document.saved:
		message("请先保存文档", "新版会接续当前视角和展开状态。")
		return
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	var ready := "user://switch-" + token
	var win := get_window()
	var state := {
		"token": token, "folded": canvas.folded.keys(), "reading": canvas.reading.keys(), "selected": canvas.selected,
		"auto_fit": canvas.auto_fit, "zoom": canvas.zoom, "x": canvas.origin.x, "y": canvas.origin.y,
		"left": win.position.x, "top": win.position.y, "width": win.size.x, "height": win.size.y,
	}
	var file := document.path
	var args := _args([file, "--resume-view", Marshalls.utf8_to_base64(JSON.stringify(state))])
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid < 0:
		message("无法启动新版", OS.get_executable_path())
		return
	_switching = true
	for attempt in 100:
		await get_tree().create_timer(0.15).timeout
		if FileAccess.file_exists(ready):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(ready))
			_switching = false
			if document.path == file and canvas.doc.source == document.saved and not busy():
				finish_close()
			return
		if not OS.is_process_running(pid):
			break
	_switching = false
	message("尚未切换版本", "新版未确认打开文档，当前窗口已保留。")


func resume_view(encoded: String) -> void:
	var state = JSON.parse_string(Marshalls.base64_to_utf8(encoded))
	if not state is Dictionary:
		return
	var token: String = state.get("token", "")
	if token.length() != 32 or not token.is_valid_hex_number(false):
		return
	get_window().size = Vector2i(state.width, state.height)
	get_window().position = Vector2i(state.left, state.top)
	canvas.selected = state.selected
	canvas.folded.clear()
	for k in state.folded:
		canvas.folded[k] = true
	canvas.reading.clear()
	for k in state.get("reading", []):
		canvas.reading[k] = true
	canvas.rebuild()
	if state.get("auto_fit", true):
		canvas.fit()
	else:
		canvas.auto_fit = false
		canvas.zoom = state.zoom
		canvas.origin = Vector2(state.x, state.y)
	Documents.write_text("user://switch-" + token, "ready")
