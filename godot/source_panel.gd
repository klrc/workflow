extends Control

const Style = preload("res://style.gd")
const Doc = preload("res://markdown/document.gd")
const BG := Color("#202123")
const HEADER := 64
signal rename_requested(filename: String)
signal toggle_requested
signal edited
signal width_requested(value: float)

var filename := LineEdit.new()
var directory := Label.new()
var _saved_name := ""
var code := CodeEdit.new()
var toggle := Button.new()
var opened := false
var _bar := Control.new()
var _resize_start := Vector2.ZERO
var _resizing := false
var _writing := false


class MarkdownColors extends SyntaxHighlighter:
	func _get_line_syntax_highlighting(line: int) -> Dictionary:
		var text := get_text_edit().get_line(line)
		if Doc.heading.search(text):
			return {0: {"color": Style.MINT}}
		if Doc.fence.search(text):
			return {0: {"color": Style.COPPER}}
		var colors := {}
		for link in Doc.link.search_all(text):
			colors[link.get_start()] = {"color": Color("#92c6ff")}
			colors[link.get_end()] = {"color": Color("#dedfe1")}
		return colors


func _ready() -> void:
	add_child(filename)
	filename.flat = true
	filename.add_theme_font_override("font", Style.font(self, Style.Face.TITLE))
	filename.add_theme_font_size_override("font_size", 15)
	filename.add_theme_color_override("font_color", Color("#eeeeef"))
	filename.add_theme_color_override("caret_color", Style.MINT)
	filename.add_theme_stylebox_override("normal", Style.box(Color.TRANSPARENT, 5))
	filename.add_theme_stylebox_override("focus", Style.box(Color("#34363a"), 5, Color("#6293bd"), 1))
	filename.tooltip_text = "单击修改文件名，回车确认"
	filename.focus_entered.connect(func(): _select_name.call_deferred())
	filename.focus_exited.connect(_reset_name)
	filename.text_submitted.connect(func(value): rename_requested.emit(value))
	add_child(directory)
	directory.add_theme_color_override("font_color", Color("#a6a8ac"))
	directory.add_theme_font_size_override("font_size", 12)
	directory.clip_text = true
	directory.mouse_filter = MOUSE_FILTER_STOP
	add_child(code)
	code.gutters_draw_line_numbers = true
	code.highlight_current_line = true
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	code.indent_use_spaces = true
	code.indent_size = 2
	code.scroll_past_end_of_file = false
	code.placeholder_text = "# 标题"
	code.syntax_highlighter = MarkdownColors.new()
	code.add_theme_font_override("font", Style.font(self, Style.Face.KIND))
	code.add_theme_font_size_override("font_size", 14)
	code.add_theme_constant_override("line_spacing", 5)
	for key in ["normal", "focus", "read_only"]:
		code.add_theme_stylebox_override(key, Style.box(BG, 0))
	code.add_theme_color_override("font_color", Color("#dedfe1"))
	code.add_theme_color_override("line_number_color", Color("#81848b"))
	code.add_theme_color_override("current_line_color", Color("#ffffff0a"))
	code.add_theme_color_override("selection_color", Color("#3e638f"))
	code.text_changed.connect(func():
		if not _writing and opened:
			edited.emit()
	)
	add_child(_bar)
	_bar.mouse_default_cursor_shape = CURSOR_HSIZE
	_bar.gui_input.connect(_resize_input)
	get_window().focus_exited.connect(func(): _resizing = false)
	add_child(toggle)
	toggle.focus_mode = FOCUS_NONE
	toggle.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	toggle.size = Vector2(34, 32)
	toggle.pressed.connect(toggle_requested.emit)
	toggle.draw.connect(_icon)
	toggle.add_theme_stylebox_override("hover", Style.box(Color("#46494d"), 8))
	toggle.add_theme_stylebox_override("pressed", Style.box(Color("#575a5e"), 8))
	resized.connect(_layout)
	set_open(false)


func set_open(value: bool) -> void:
	opened = value
	_resizing = false
	filename.visible = opened
	directory.visible = opened
	code.visible = opened
	_bar.visible = opened
	var shortcut := "⌘E" if OS.get_name() == "macOS" else "Ctrl+E"
	toggle.tooltip_text = ("收起" if opened else "编辑") + " Markdown   " + shortcut
	toggle.add_theme_stylebox_override("normal", Style.box(Color.TRANSPARENT if opened else Color("#242527ef"), 8))
	_layout()


func _layout() -> void:
	toggle.position = Vector2(size.x - 44, 7) if opened else Vector2.ZERO
	if opened:
		filename.position = Vector2(16, 6)
		filename.size = Vector2(maxf(0, size.x - 64), 26)
		directory.position = Vector2(16, 32)
		directory.size = Vector2(maxf(0, size.x - 32), 22)
		_path_label()
		_bar.size = Vector2(6, size.y)
		code.position = Vector2(9, HEADER + 9)
		code.size = (size - Vector2(19, HEADER + 17)).max(Vector2.ZERO)
	queue_redraw()


func _resize_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_resizing = event.pressed
		_resize_start = Vector2(event.global_position.x, size.x)
	elif _resizing and event is InputEventMouseMotion:
		width_requested.emit(_resize_start.y + _resize_start.x - event.global_position.x)


func _icon() -> void:
	var line := Color("#e4e6e9")
	toggle.draw_style_box(Style.box(Color.TRANSPARENT, 3, line, 1), Rect2(8, 9, 18, 14))
	toggle.draw_line(Vector2(19.5, 10), Vector2(19.5, 22), line, 1.25, true)
	if opened:
		toggle.draw_rect(Rect2(21, 11, 3, 10), line)


func _draw() -> void:
	if opened:
		draw_rect(Rect2(Vector2.ZERO, size), BG)
		draw_line(Vector2(0, HEADER), Vector2(size.x, HEADER), Color("#393a3d"))


# Canvas edits replace the buffer, but typing should never reset the caret or IME.
func sync(doc: Doc) -> void:
	if not opened:
		return
	var value := doc.source.trim_prefix(doc.front).replace("\r\n", "\n")
	if code.text != value:
		_replace(value)
	for i in code.get_line_count():
		code.set_line_background_color(i, Color("#d764483b") if doc.issues.has(i) else Color.TRANSPARENT)


func _replace(value: String) -> void:
	var row := code.get_caret_line()
	var col := code.get_caret_column()
	var scroll := code.scroll_vertical
	_writing = true
	code.text = value
	code.clear_undo_history()
	code.set_caret_line(mini(row, code.get_line_count() - 1), false)
	code.set_caret_column(mini(col, code.get_line(code.get_caret_line()).length()), false)
	code.scroll_vertical = scroll
	_writing = false


func locate(line: int) -> void:
	if not opened:
		return
	code.deselect()
	code.set_caret_line(line)
	code.set_caret_column(0)
	code.adjust_viewport_to_caret()


func markdown(doc: Doc) -> String:
	return doc.front + code.text.replace("\n", doc.newline)


func set_file(label: String, path: String) -> void:
	if label != _saved_name:
		_saved_name = label
		_reset_name()
	directory.tooltip_text = ProjectSettings.globalize_path(path) if path != "" else ""
	_path_label()


func _path_label() -> void:
	var folder := directory.tooltip_text.get_base_dir()
	if folder.is_empty():
		directory.text = "尚未保存"
		return
	var font := directory.get_theme_font("font")
	var tail := folder
	while tail.length() > 1 and font.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > directory.size.x:
		tail = "…" + tail.substr(2)
	directory.text = tail


func _reset_name() -> void:
	filename.text = _saved_name
	filename.deselect()
	filename.caret_column = 0


func _select_name() -> void:
	if filename.has_focus():
		filename.select(0, filename.text.get_basename().length())
