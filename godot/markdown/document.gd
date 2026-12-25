extends RefCounted

const Mermaid = preload("res://markdown/mermaid.gd")
const SEP := "\u001f"
const ROOT := ""

var source := ""
var newline := "\n"
var lines: Array[String] = []
var cards := {}
var children := {ROOT: []}
var edges: Array[Dictionary] = []
var graphs := {}
var _captions := {}
var issues := {}
var warnings: Array[String] = []
var front := ""
var open_fence := false
var error := ""

static var heading := RegEx.create_from_string("^ {0,3}(#{1,6})(?:[ \\t]+(.*)|$)")
static var closing := RegEx.create_from_string("[ \\t]+#+[ \\t]*$")
static var fence := RegEx.create_from_string("^ {0,3}(`{3,}|~{3,})(.*)$")
static var link := RegEx.create_from_string("(?<!!)\\[([^\\]]+)\\]\\(([^)]+)\\)")
static var slug_chars := RegEx.create_from_string("[^\\p{L}\\p{M}\\p{N}_ -]")
static var figure_caption := RegEx.create_from_string(r"^\*\*(?:图|Fig\.?|Figure)[ \t　]*[0-9]+(?:[ \t　.:：、-].*)?\*\*$")


static func anchor(title: String) -> String:
	return slug_chars.sub(title.to_lower(), "", true).replace(" ", "-")


func _init(text := "") -> void:
	source = text
	# A standalone BOM literal can be stripped by the script exporter.
	if not text.is_empty() and text.unicode_at(0) == 0xfeff:
		front = text.left(1)
		text = text.substr(1)
	if text.contains("\r\n"):
		newline = "\r\n"
	var p := 0
	while p < text.length():
		var end := text.find("\n", p) + 1
		if end == 0:
			end = text.length()
		lines.append(text.substr(p, end - p))
		p = end
	_parse()


static func child(parent: String, title: String) -> String:
	return parent + SEP + title


func warn(row: int, reason: String) -> void:
	issues[row] = reason
	warnings.append("第 %d 行 · %s" % [row + 1, reason])


func _diagram(first: int, stop: int, owner: String, closed: bool, preview_size: int) -> void:
	var graph := Mermaid.new(first, stop, owner)
	if graph.read(lines, closed):
		graphs[first] = graph
		if owner != ROOT:
			cards[owner].preview.resize(preview_size)


func _parse() -> void:
	var stack: Array[String] = []
	var marker := ""
	var first := -1
	var owner := ROOT
	var preview_size := 0
	var after_diagram := false
	var comment := false
	var meta_end := -1
	if not lines.is_empty() and lines[0].strip_edges() == "---":
		for i in range(1, lines.size()):
			if lines[i].rstrip("\r\n") in ["---", "..."]:
				meta_end = i
				break
	for i in range(meta_end + 1, lines.size()):
		var line := lines[i].rstrip("\r\n")
		var clean := line.strip_edges()
		if not marker.is_empty():
			if line.length() - line.lstrip(" ").length() < 4 and clean.begins_with(marker) and clean.lstrip(marker[0]).is_empty():
				marker = ""
				if first >= 0:
					_diagram(first, i, owner, true, preview_size)
					after_diagram = graphs.has(first)
					first = -1
			elif not stack.is_empty():
				_preview(cards[stack.back()], line, true)
			continue
		# A figure caption belongs to the diagram, not the card excerpt.
		if after_diagram and not clean.is_empty():
			after_diagram = false
			if figure_caption.search(line.rstrip(" \t")):
				_captions[i] = true
				continue
		if comment or clean.begins_with("<!--"):
			comment = not line.contains("-->")
			continue
		var block := fence.search(line)
		if block and not (block.get_string(1)[0] == "`" and block.get_string(2).contains("`")):
			marker = block.get_string(1)
			if block.get_string(2).strip_edges().to_lower() == "mermaid":
				first = i
				owner = ROOT if stack.is_empty() else stack.back()
				preview_size = 0 if owner == ROOT else cards[owner].preview.size()
			continue
		var h := heading.search(line)
		if h:
			if not stack.is_empty():
				_end_body(stack.back(), i)
			var level := h.get_string(1).length()
			var title := closing.sub(h.get_string(2), "").strip_edges()
			while not stack.is_empty() and cards[stack.back()].level >= level:
				cards[stack.pop_back()].end = i
			var parent: String = ROOT if stack.is_empty() else stack.back()
			var key := child(parent, title)
			var ambiguous := title.is_empty() or cards.has(key)
			if ambiguous:
				if cards.has(key):
					cards[key].ambiguous = true
				warn(i, "标题为空或同组重名，请改名。")
				key += "\u001e" + str(i)
			cards[key] = {"title": title, "level": level, "parent": parent, "start": i,
					"stop": -1, "end": -1, "ambiguous": ambiguous, "preview": [], "links": []}
			children[parent].append(key)
			children[key] = []
			stack.append(key)
			continue
		if stack.is_empty() or clean.is_empty():
			continue
		var key: String = stack.back()
		var code := line.begins_with("    ") or line.begins_with("\t")
		if not code:
			for ref in link.search_all(line):
				if line.left(ref.get_start()).count("`") % 2 == 0:
					cards[key].links.append([ref.get_string(1), ref.get_string(2)])
		_preview(cards[key], line, code)
	open_fence = not marker.is_empty() or comment
	if first >= 0:
		_diagram(first, lines.size(), owner, false, preview_size)
	while not stack.is_empty():
		var key: String = stack.pop_back()
		_end_body(key, lines.size())
		cards[key].end = lines.size()
	var by_title := {}
	for key in cards:
		by_title.get_or_add(cards[key].title, []).append(key)
	for graph in graphs.values():
		graph.resolve(self, by_title)


func _end_body(key: String, index: int) -> void:
	if cards[key].stop < 0:
		cards[key].stop = index
		cards[key].content = _reading_text(key)


func _preview(card: Dictionary, text: String, code: bool) -> void:
	if card.preview.size() >= 7 or text.strip_edges().is_empty():
		return
	if code:
		card.preview.append([text, true])
		return
	text = link.sub(text.strip_edges(), "$1", true).replace("**", "").replace("`", "")
	if text.begins_with("- "):
		text = "• " + text.substr(2)
	card.preview.append([text, false])


func siblings(a: String, b: String) -> bool:
	return cards.has(a) and cards.has(b) and not cards[a].ambiguous and not cards[b].ambiguous \
		and cards[a].parent == cards[b].parent and cards[a].level == cards[b].level


func body(key: String) -> String:
	var card: Dictionary = cards[key]
	return "".join(lines.slice(card.start + 1, card.stop)).replace("\r\n", "\n").strip_edges(false, true).lstrip("\n")


# The editor keeps the original fence. On the canvas its edges are already drawn.
func can_expand(key: String) -> bool:
	return not children[key].is_empty() or not cards[key].content.is_empty()


func _reading_text(key: String) -> String:
	var card: Dictionary = cards[key]
	var parts := PackedStringArray()
	var i: int = card.start + 1
	while i < card.stop:
		if graphs.has(i):
			i = graphs[i].stop + 1
			continue
		if not _captions.has(i):
			parts.append(lines[i])
		i += 1
	return "".join(parts).replace("\r\n", "\n").strip_edges(false, true).lstrip("\n")


func _reject(why: String) -> String:
	error = why
	return source


func _prefix(data: Array) -> String:
	var text := "".join(data)
	if not text.is_empty() and not text.ends_with("\n"):
		text += newline
	if not text.is_empty() and not text.ends_with(newline + newline):
		text += newline
	return text


func _ending(line: String) -> String:
	return line.substr(line.rstrip("\r\n").length())


func _check_title(parent: String, title: String, old := "") -> bool:
	if title.is_empty() or title.contains("\n") or title.contains(SEP) or closing.search(title):
		error = "请输入标题，末尾不要以空格和 # 结尾。"
		return false
	var key := child(parent, title)
	if key != old and cards.has(key):
		error = "同一组里已经有「%s」了。" % title
		return false
	return true


func _locked(graph: Mermaid) -> String:
	return _reject("此图只读，请在 Markdown 第 %d 行检查。" % (graph.issues.keys()[0] + 1))


func edit(key: String, title: String, value: String) -> String:
	var c: Dictionary = cards[key]
	title = title.strip_edges()
	if not _check_title(c.parent, title, key):
		return source
	var data := lines.duplicate()
	if title != c.title:
		data[c.start] = "#".repeat(c.level) + " " + title + _ending(lines[c.start])
		for graph in graphs.values():
			if graph.ids.has(key):
				if not graph.issues.is_empty():
					return _locked(graph)
				graph.rename(data, key, title)
	if value != body(key):
		for graph in graphs.values():
			if graph.start > c.start and graph.start < c.stop:
				var block := "".join(lines.slice(graph.start, graph.stop + 1)).replace("\r\n", "\n").trim_suffix("\n")
				if not value.contains(block):
					return _reject("请在右侧 Markdown 中修改图表。")
				if title != c.title and graph.ids.has(key):
					value = value.replace(block, "".join(data.slice(graph.start, graph.stop + 1)).replace("\r\n", "\n").trim_suffix("\n"))
		var end := c.stop as int
		while end > c.start + 1 and lines[end - 1].strip_edges().is_empty():
			end -= 1
		var head := data.slice(0, c.start + 1)
		var content := value.strip_edges(false, true).lstrip("\n")
		if not content.is_empty():
			head = [_prefix(head), content.replace("\n", newline) + newline]
		data = head + data.slice(end)
	return front + "".join(data)


func add(parent: String, title: String, value: String, level := 0) -> String:
	var base := 0 if parent == ROOT else int(cards[parent].level)
	if level == 0:
		level = base + 1
	if level > 6 or level <= base:
		return _reject("Markdown 标题最多六级。")
	title = title.strip_edges()
	if not _check_title(parent, title):
		return source
	var at := lines.size() if parent == ROOT else int(cards[parent].end)
	# A deeper heading after a shallower sibling would become its child.
	for other in children[parent]:
		if cards[other].level < level:
			at = cards[other].start
			break
	if at == lines.size() and open_fence:
		return _reject("请在源码中先闭合文末的代码块或注释。")
	var section := "#".repeat(level) + " " + title + newline
	if not value.strip_edges().is_empty():
		section += newline + value.replace("\n", newline) + newline
	var data := [_prefix(lines.slice(0, at)), section + newline] + lines.slice(at, lines.size())
	return front + "".join(data)


# Editing an existing edge addresses its own fence. For a new connection,
# prefer the writable diagram that already contains its endpoints.
func graph_for(a: String, b: String, row := -1) -> Mermaid:
	var best: Mermaid
	var score := -1
	for graph in graphs.values():
		if row >= 0:
			if row > graph.start and row < graph.stop:
				return graph
		elif graph.groups.has(cards[a].parent):
			var weight := 4 * int(graph.issues.is_empty()) + int(graph.ids.has(a)) + int(graph.ids.has(b))
			if weight > score:
				best = graph
				score = weight
	return best


func _fence(statements: String) -> String:
	return "```mermaid" + newline + "flowchart LR" + newline + statements + "```" + newline + newline


func _before_children(parent: String) -> int:
	if parent != ROOT:
		return cards[parent].stop
	return lines.size() if children[ROOT].is_empty() else cards[children[ROOT][0]].start


func connect_cards(a: String, b: String, label := "", kind := "→", row := -1) -> String:
	if not siblings(a, b) or a == b:
		return _reject("只能连接同一父章节下的两张同级卡片。")
	if label.contains("\n") or not kind in ["→", "—"]:
		return _reject("请用一行文字描述关系。")
	var graph := graph_for(a, b, row)
	if graph and not graph.issues.is_empty():
		return _locked(graph)
	label = label.strip_edges()
	var current := {}
	for e in edges:
		if e.line == row and e.a == a and e.b == b:
			current = e
		elif e.kind == kind and e.label == label and ((e.a == a and e.b == b) or (kind == "—" and e.a == b and e.b == a)):
			return _reject("这条连线已经存在。")
	var op := Mermaid.connector(label, kind)
	var data := lines.duplicate()
	if row >= 0:
		if current.is_empty():
			return _reject("找不到这条连线。")
		if current.kind != kind or current.label != label:
			data[row] = data[row].left(current.left.end) + op + data[row].substr(current.right.pos)
	elif graph:
		var writer: Mermaid = graph.writer()
		var statement := writer.endpoint(a, cards[a].title) + op + writer.endpoint(b, cards[b].title)
		data.insert(graph.stop, graph.indent + statement + newline)
	else:
		var writer := Mermaid.new(0, 0, ROOT)
		var statement := writer.endpoint(a, cards[a].title) + op + writer.endpoint(b, cards[b].title)
		var at := _before_children(cards[a].parent)
		return front + _prefix(data.slice(0, at)) + _fence("    " + statement + newline) + "".join(data.slice(at))
	return front + "".join(data)


func disconnect_line(index: int) -> String:
	for e in edges:
		if e.line != index:
			continue
		var graph: Mermaid = graphs[e.graph]
		if not graph.issues.is_empty():
			return _locked(graph)
		var data := lines.duplicate()
		graph.erase_rows(data, {index: true}, newline)
		return front + "".join(data)
	return _reject("找不到这条连线。")


func top(keys: Array) -> Array:
	var result := []
	for key in cards:
		if not keys.has(key):
			continue
		var parent: String = cards[key].parent
		while parent != ROOT and not keys.has(parent):
			parent = cards[parent].parent
		if parent == ROOT:
			result.append(key)
	return result


func remove(keys: Array) -> String:
	var data := lines.duplicate()
	var roots := top(keys)
	for graph in graphs.values():
		var rows := {}
		var inside := false
		for k in roots:
			var card: Dictionary = cards[k]
			if graph.start > card.start and graph.start < card.end:
				if not graph.issues.is_empty():
					return _locked(graph)
				inside = true
		for key: String in graph.ids:
			if roots.any(func(k): return key == k or key.begins_with(k + SEP)):
				if not graph.issues.is_empty():
					return _locked(graph)
				for token in graph.nodes[graph.ids[key]]:
					rows[token.row] = true
			elif inside:
				return _reject("此章节还包含其他章节的连线，请在 Markdown 中删除。")
		if not rows.is_empty():
			graph.erase_rows(data, rows, newline)
	for key in roots:
		var c: Dictionary = cards[key]
		for row in range(c.start, c.end):
			data[row] = ""
	return front + "".join(data)


# Move one whole section without deleting or silently changing diagram links.
func move_into(key: String, parent: String) -> String:
	if not cards.has(key) or not cards.has(parent) or key == parent or parent.begins_with(key + SEP):
		return _reject("不能将章节移入自身或它的子章节。")
	var card: Dictionary = cards[key]
	if cards[parent].ambiguous or card.ambiguous:
		return _reject("请先解决重名标题，再移动章节。")
	if card.parent == parent:
		return source
	if cards.has(child(parent, card.title)):
		return _reject("目标章节中已有同名标题。")
	var level_delta: int = cards[parent].level + 1 - card.level
	for k: String in cards:
		if k == key or k.begins_with(key + SEP):
			if cards[k].ambiguous or cards[k].level + level_delta > 6:
				return _reject("请检查移动的章节是否重名或超过六级。")
	for graph in graphs.values():
		var inside: bool = graph.start > card.start and graph.start < card.end
		for k: String in graph.ids:
			var moved := k == key or k.begins_with(key + SEP)
			if moved != inside:
				return _reject("移动会改变现有连线，请先断开相关连线。")
	var block := lines.slice(card.start, card.end)
	for k: String in cards:
		if k == key or k.begins_with(key + SEP):
			var row: int = cards[k].start - card.start
			var match_heading := heading.search(block[row])
			block[row] = block[row].left(match_heading.get_start(1)) + "#".repeat(cards[k].level + level_delta) + block[row].substr(match_heading.get_end(1))
	var remaining := lines.slice(0, card.start) + lines.slice(card.end)
	var at: int = cards[parent].end
	if at >= card.end:
		at -= card.end - card.start
	var moved_text := "".join(block)
	if not moved_text.ends_with("\n") and at < remaining.size():
		moved_text += newline
	return front + _prefix(remaining.slice(0, at)) + moved_text + "".join(remaining.slice(at))


# Include edges stored outside the copied sections, grouped by their parent.
func _connections(names: Dictionary, included := {}) -> String:
	var writer := Mermaid.new(0, 0, ROOT)
	var result := ""
	for e in edges:
		if not included.has(e.graph) and names.has(e.a) and names.has(e.b):
			result += "    " + writer.endpoint(e.a, names[e.a]) + Mermaid.connector(e.label, e.kind) + writer.endpoint(e.b, names[e.b]) + newline
	return "" if result.is_empty() else _fence(result)


func fragment(keys: Array) -> String:
	var roots := top(keys)
	var result := ""
	var included := {}
	var skip := {}
	var headings := {}
	var groups := {}
	for k in roots:
		var c: Dictionary = cards[k]
		for sub: String in cards:
			if k == sub or sub.begins_with(k + SEP):
				var h: Dictionary = cards[sub]
				headings[h.start] = "#".repeat(h.level - c.level + 1) + " " + h.title + newline
				groups.get_or_add(ROOT if k == sub else h.parent, {})[sub] = h.title
		for g in graphs.values():
			if g.start > c.start and g.start < c.end:
				if not g.issues.is_empty() or g.groups.keys().all(func(group): return group == k or group.begins_with(k + SEP)):
					included[g.start] = true
				else:
					for row in range(g.start, g.stop + 1):
						skip[row] = true
	var additions := {}
	for parent in groups:
		var block := _connections(groups[parent], included)
		if not block.is_empty():
			if parent == ROOT:
				result += block
			else:
				additions[_before_children(parent)] = newline + block
	for k in roots:
		var c: Dictionary = cards[k]
		for i in range(c.start, c.end):
			if not skip.has(i):
				result += additions.get(i, "") + headings.get(i, lines[i])
		if not result.ends_with("\n"):
			result += newline
	return result


func insert(parent: String, part) -> String:
	if part.cards.is_empty() or part.open_fence:
		return _reject("请复制完整的 Markdown 章节。")
	var base := 0 if parent == ROOT else int(cards[parent].level)
	var data: Array = part.lines.duplicate()
	var names := {}
	var used: Array = children[parent].duplicate()
	for k in part.children[ROOT]:
		var title: String = part.cards[k].title
		var name := title
		var index := 2
		while used.has(child(parent, name)):
			name = "%s %d" % [title, index]
			index += 1
		names[k] = name
		used.append(child(parent, name))
	for k in part.cards:
		var c: Dictionary = part.cards[k]
		if c.ambiguous or base + c.level > 6:
			return _reject("请检查标题是否重名或超过六级。")
		var label: String = names.get(k, c.title)
		data[c.start] = "#".repeat(base + c.level) + " " + label + newline
	var at := lines.size() if parent == ROOT else int(cards[parent].end)
	if open_fence and at == lines.size():
		return _reject("请先闭合文末的代码块。")
	var first: int = part._before_children(ROOT)
	var preface := "".join(data.slice(0, first))
	if names.keys().any(func(k): return part.cards[k].title != names[k]):
		for graph in part.graphs.values():
			if graph.start < first:
				if not graph.issues.is_empty():
					return _locked(graph)
				for row in range(graph.start, graph.stop + 1):
					data[row] = ""
		preface = "".join(data.slice(0, first)) + part._connections(names)
	var content := _prefix(["".join(data.slice(first)).replace("\r\n", "\n").replace("\n", newline)])
	var head := _prefix(lines.slice(0, at))
	if not preface.is_empty():
		var pos := _before_children(parent)
		head = _prefix(lines.slice(0, pos)) + _prefix([preface.replace("\r\n", "\n").replace("\n", newline)]) + _prefix(lines.slice(pos, at))
	return front + head + content + "".join(lines.slice(at))
