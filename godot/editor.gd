extends ColorRect

const Style = preload("res://style.gd")
const Doc = preload("res://markdown/document.gd")
enum Mode { CARD, ADD, WIRE }
signal applied(text: String, focus: String)
signal dismissed

var mode := Mode.CARD
var doc: Doc
var key := ""
var parent := ""
var add_level := 0
var point := Vector2.INF
var edge := {}
var panel := PanelContainer.new()
var caption := Label.new()
var title := LineEdit.new()
var body := TextEdit.new()
var kind := OptionButton.new()
var error := Label.new()
var submit := Button.new()
var cancel := Button.new()


func _ready() -> void:
	hide()
	color = Color("#13191f82")
	mouse_force_pass_scroll_events = false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	var bg := Style.box(Color("#242629"), 15, Color("#494c50"), 1)
	bg.set_content_margin_all(20)
	bg.shadow_size = 16
	bg.shadow_color = Color("#11141640")
	panel.add_theme_stylebox_override("panel", bg)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.add_theme_constant_override("separation", 12)
	column.add_child(caption)
	caption.add_theme_color_override("font_color", Style.MINT)
	caption.add_theme_font_size_override("font_size", 14)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(kind)
	kind.add_item("→    有向连线")
	kind.add_item("—    无向连线")
	for field: Control in [title, body]:
		column.add_child(field)
		var normal := Style.box(Color("#303336"), 7)
		normal.set_content_margin_all(10)
		field.add_theme_stylebox_override("normal", normal)
		field.add_theme_stylebox_override("focus", Style.box(Color.TRANSPARENT, 7, Color("#689bcb"), 1))
		field.add_theme_font_override("font", Style.font(self, Style.Face.TITLE if field == title else Style.Face.CAPTION))
		field.add_theme_font_size_override("font_size", 20 if field == title else 15)
		field.add_theme_color_override("font_color", Color("#f5f6f7"))
		field.add_theme_color_override("caret_color", Style.MINT)
	title.text_submitted.connect(func(_value): commit())
	body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bottom := HBoxContainer.new()
	column.add_child(bottom)
	bottom.add_child(error)
	error.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	error.add_theme_font_size_override("font_size", 13)
	error.add_theme_color_override("font_color", Color("#ffa994"))
	error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for button: Button in [cancel, submit]:
		bottom.add_child(button)
		button.custom_minimum_size = Vector2(76, 33)
		button.add_theme_font_size_override("font_size", 14)
		var fill := Style.MINT if button == submit else Color("#393c3e")
		button.add_theme_stylebox_override("normal", Style.box(fill, 7))
		button.add_theme_stylebox_override("hover", Style.box(fill.lightened(0.18), 7))
		button.add_theme_stylebox_override("pressed", Style.box(fill.darkened(0.12), 7))
		if button == submit:
			for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				button.add_theme_color_override(state, Color("#152622"))
	cancel.text = "取消"
	cancel.pressed.connect(close)
	submit.pressed.connect(commit)
	resized.connect(_layout)


func _layout() -> void:
	var desired := Vector2(610, 410)
	if mode == Mode.WIRE:
		desired = Vector2(440, 206)
	panel.size = desired.min(size - Vector2(36, 36))
	panel.position = ((size - panel.size) * 0.5).floor()


func _open(document: Doc, operation: int, heading: String, name_text: String, content: String) -> void:
	doc = document
	mode = operation
	error.text = ""
	submit.text = "添加" if mode == Mode.ADD else "完成"
	caption.text = heading
	title.placeholder_text = "输出条件（可选）" if mode == Mode.WIRE else "标题"
	title.text = name_text
	kind.visible = mode == Mode.WIRE
	body.visible = mode != Mode.WIRE
	body.placeholder_text = "Markdown 正文"
	body.text = content
	body.clear_undo_history()
	body.scroll_vertical = 0
	show()
	_layout()
	title.grab_focus()
	title.select_all()


func edit_card(document: Doc, id: String) -> void:
	key = id
	parent = document.cards[id].parent
	_open(document, Mode.CARD, "H%d    编辑章节" % document.cards[id].level, document.cards[id].title, document.body(id))


func new_card(document: Doc, group: String, pos: Vector2, level := 0) -> void:
	add_level = level
	parent = group
	point = pos
	_open(document, Mode.ADD, "新建 H%d 章节" % maxi(1, level) if group == "" else "在「%s」中添加子章节" % document.cards[group].title, "", "")


func edit_wire(document: Doc, value: Dictionary) -> void:
	edge = value
	_open(document, Mode.WIRE, "%s    %s    %s" % [document.cards[edge.a].title, edge.kind, document.cards[edge.b].title], edge.label, "")
	kind.select(0 if edge.kind == "→" else 1)


func commit() -> void:
	doc.error = ""
	var text := doc.source
	var focus := ""
	var name_text := title.text.strip_edges()
	match mode:
		Mode.WIRE:
			text = doc.connect_cards(edge.a, edge.b, title.text, "→" if kind.selected == 0 else "—", edge.line)
		Mode.ADD, Mode.CARD:
			focus = Doc.child(parent, name_text)
			if mode == Mode.ADD:
				text = doc.add(parent, name_text, body.text, add_level)
			else:
				text = doc.edit(key, name_text, body.text)
			if doc.error.is_empty() and text != doc.source:
				var check := Doc.new(text)
				var expected := doc.cards.size() + (1 if mode == Mode.ADD else 0)
				if not check.cards.has(focus) or check.cards.size() != expected or (check.open_fence and not doc.open_fence):
					doc.error = "请检查代码块。要编辑多个章节，请打开 Markdown 编辑栏。"
	if not doc.error.is_empty():
		error.text = doc.error
		return
	applied.emit(text, focus)
	close()


func close() -> void:
	hide()
	dismissed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
	elif event.is_command_or_control_pressed() and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		commit()
