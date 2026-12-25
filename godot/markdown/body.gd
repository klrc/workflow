extends RichTextLabel

# Only MD4C's generated XHTML crosses this boundary. Neither the user's raw
# HTML nor BBCode is interpreted as a Godot resource or executable markup.
const Style = preload("res://style.gd")
const TEXT := Color("#29353b")
const ACCENT := Color("#006965")
const CODE := Color("#154961")
var _source := ""
var _base := ""
var _requested := 0.0


func _ready() -> void:
	hide()
	scroll_active = false
	context_menu_enabled = false
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = MOUSE_FILTER_PASS
	focus_mode = FOCUS_NONE
	auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	add_theme_color_override("default_color", TEXT)
	add_theme_constant_override("line_separation", 4)
	add_theme_constant_override("paragraph_separation", 7)
	add_theme_constant_override("table_h_separation", 1)
	add_theme_constant_override("table_v_separation", 1)
	add_theme_constant_override("text_highlight_h_padding", 2)
	add_theme_constant_override("text_highlight_v_padding", 1)
	for key: String in ["normal", "bold", "italics", "bold_italics", "mono"]:
		var face := Style.Face.TITLE if key.contains("bold") else Style.Face.CAPTION
		var font := Style.font(self, Style.Face.KIND if key == "mono" else face)
		if key.contains("italics"):
			var slant := FontVariation.new()
			slant.base_font = font
			slant.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.2, 1), Vector2.ZERO)
			font = slant
		add_theme_font_override(key + "_font", font)
		add_theme_font_size_override(key + "_font_size", 15 if key == "mono" else 16)


func measure(markdown: String, width: float, base_dir: String) -> Vector2:
	if _source == markdown and _requested == width and _base == base_dir:
		return size
	_source = markdown
	_requested = width
	_base = base_dir
	clear()
	size = Vector2(width, 1)
	var html := ""
	if ClassDB.class_exists(&"WorkflowMarkdown"):
		html = ClassDB.class_call_static(&"WorkflowMarkdown", &"render", markdown)
	if html.is_empty() or not _render(html):
		clear()
		add_text(markdown)
	size.x = maxf(width, get_content_width())
	size.y = get_content_height() + 2
	return size


func _image(source: String, alt: String) -> void:
	var file := source.uri_decode()
	# Reading a document must not cause network requests or load resources
	# through Godot's scene loader. Treat local pictures as image data.
	if not _base.is_empty() and file.is_relative_path() and not file.contains("://"):
		var path := _base.path_join(file).simplify_path()
		if path.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "bmp", "svg"] and FileAccess.file_exists(path):
			var img := Image.new()
			if img.load(path) == OK:
				var factor := minf(1, (size.x - 8) / img.get_width())
				add_image(ImageTexture.create_from_image(img), img.get_width() * factor, img.get_height() * factor)
				return
	push_italics()
	add_text(alt if not alt.is_empty() else file)
	pop()


func _cell(header: bool, code: bool, align: String) -> void:
	push_cell()
	var color := Color("#dde6e9") if header else Color("#f5f7f8")
	if code:
		color = Color("#e1eaee")
	set_cell_row_background_color(color, color)
	set_cell_padding(Rect2(9, 6, 9, 6))
	push_context()
	if align in ["center", "right"]:
		push_paragraph(HORIZONTAL_ALIGNMENT_CENTER if align == "center" else HORIZONTAL_ALIGNMENT_RIGHT)
	if header:
		push_bold()


func _render(html: String) -> bool:
	var xml := XMLParser.new()
	# XMLParser drops one-character whitespace nodes between inline tags.
	if xml.open_buffer(html.replace("> <", ">&#32;<").to_utf8_buffer()) != OK:
		return false
	var table_start := 0
	var pre := false
	var lists: Array[int] = []
	var separate := false
	var result := xml.read()
	while result == OK:
		var type := xml.get_node_type()
		if type == XMLParser.NODE_TEXT:
			var value := xml.get_node_data()
			if pre:
				add_text(value.trim_suffix("\n"))
			elif value != "\n":
				add_text(value.trim_prefix("\n").replace("\n", " "))
		elif type == XMLParser.NODE_ELEMENT:
			var tag := xml.get_node_name()
			if separate and tag in ["p", "pre", "li", "table", "hr", "blockquote", "h1", "h2", "h3", "h4", "h5", "h6"]:
				newline()
				separate = false
			match tag:
				"strong", "h1", "h2", "h3", "h4", "h5", "h6":
					push_bold()
				"em":
					push_italics()
				"del":
					push_strikethrough()
				"a":
					push_meta(xml.get_named_attribute_value_safe("href"))
					push_color(ACCENT)
				"img":
					_image(xml.get_named_attribute_value_safe("src"), xml.get_named_attribute_value_safe("alt"))
				"br":
					newline()
				"hr":
					add_hr(100, 1, Color("#9eacb2"), HORIZONTAL_ALIGNMENT_CENTER, true)
					separate = true
				"blockquote":
					push_indent(1)
					push_color(Color("#516770"))
				"ul", "ol":
					if not lists.is_empty():
						separate = true
					var start := xml.get_named_attribute_value_safe("start")
					lists.append(-1 if tag == "ul" else (1 if start.is_empty() else start.to_int()))
				"li":
					push_indent(1)
					if xml.get_named_attribute_value_safe("class") != "task-list-item":
						if lists[-1] < 0:
							add_text("•  ")
						else:
							add_text(str(lists[-1]) + ".  ")
							lists[-1] += 1
				"input":
					add_text("☑  " if xml.has_attribute("checked") else "☐  ")
				"table":
					table_start = html.find("<thead>", table_start)
					var end := html.find("</thead>", table_start)
					if table_start < 0 or end < 0:
						return false
					var cols := html.count("</th>", table_start, end)
					if cols < 1:
						return false
					table_start = end
					push_table(cols)
					for i in cols:
						set_table_column_expand(i, true, 1)
				"th", "td":
					_cell(tag == "th", false, xml.get_named_attribute_value_safe("align"))
				"pre":
					pre = true
					push_table(1)
					set_table_column_expand(0, true, 1)
					_cell(false, true, "")
				"code":
					push_mono()
					push_color(CODE)
					if not pre:
						push_bgcolor(Color("#d5e1e6"))
		elif type == XMLParser.NODE_ELEMENT_END:
			var tag := xml.get_node_name()
			match tag:
				"strong", "em", "del", "li", "table", "h1", "h2", "h3", "h4", "h5", "h6":
					pop()
				"ol", "ul":
					lists.pop_back()
				"a", "blockquote":
					pop()
					pop()
				"code":
					if not pre:
						pop()
					pop()
					pop()
				"th", "td", "pre":
					pop_context()
					pop()
					if tag == "pre":
						pop()
						pre = false
			if tag in ["p", "li", "blockquote", "table", "pre", "h1", "h2", "h3", "h4", "h5", "h6"]:
				separate = true
		result = xml.read()
	return result == ERR_FILE_EOF
