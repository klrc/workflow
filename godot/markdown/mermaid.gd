extends RefCounted

# One fenced diagram. IDs are local to this block. Only a complete match makes
# the diagram writable. Unsupported statements never need to be regenerated.
var start: int
var stop: int
var parent: String
var issues := {}
var edges: Array[Dictionary] = []
var nodes := {}
var keys := {}
var ids := {}
var indent := "    "
var groups := {}
var header := -1
var declarations := {}

static var head := RegEx.create_from_string(r"^(?:flowchart|graph)(?:\s+(LR|RL|TD|TB|BT))?\s*;?$")
static var identifier := RegEx.create_from_string(r"^[\p{L}\p{M}\p{N}_]+(?:-[\p{L}\p{M}\p{N}_]+)*")
static var shape := RegEx.create_from_string(r'^\s*(?:\[(?:"([^"]*)"|([^\[\]"]+))\]|\((?:"([^"]*)"|([^()"]+))\)|\{(?:"([^"]*)"|([^{}"]+))\})')
static var arrow := RegEx.create_from_string(r'^\s*(?:(-->|---)(?:\s*\|(?:"([^"]*)"|([^|"]+))\|)?|--\s+(.+?)\s+(-->|---))\s*')
static var disabled := RegEx.create_from_string(r"^%%\s*disable_workflow\s*$")


func _init(first: int, last: int, owner: String) -> void:
	start = first
	stop = last
	parent = owner


func _issue(row: int, reason: String) -> void:
	if not issues.has(row):
		issues[row] = reason


func read(lines: Array, closed: bool) -> bool:
	# Keep Mermaid front matter verbatim. The canvas only reads the graph.
	var first := start + 1
	if first < stop and lines[first].strip_edges() == "---":
		first += 1
		while first < stop and lines[first].strip_edges() != "---":
			first += 1
		if first == stop:
			_issue(start + 1, "图头缺少结束标记 ---")
			return true
		first += 1
	for row in range(first, stop):
		var s: String = lines[row].strip_edges()
		if disabled.search(s):
			return false
		if header < 0 and not s.is_empty() and not s.begins_with("%%"):
			header = row
	if header < 0:
		if not closed:
			_issue(start, "Mermaid 代码块未闭合")
			return true
		return false
	var title: String = lines[header].strip_edges()
	if not head.search(title):
		indent = ""
		var semi := title.find(";")
		if semi >= 0 and head.search(title.left(semi)):
			_issue(header, "请把连线写在流程图声明的下一行")
			_statement(title.substr(semi + 1).strip_edges(), header)
		elif title.begins_with("flowchart") or title.begins_with("graph "):
			_issue(header, "请单独一行写 flowchart LR、TD、TB、RL 或 BT")
		elif title.contains("-->") or title.contains("---"):
			_issue(header, "请在连线前另起一行写 flowchart LR")
			_statement(title, header)
		else:
			return false
	if not closed:
		_issue(start, "Mermaid 代码块未闭合")
	for row in range(header + 1, stop):
		var line: String = lines[row].rstrip("\r\n")
		if line.strip_edges().is_empty() or line.strip_edges().begins_with("%%"):
			continue
		indent = line.left(line.length() - line.lstrip(" \t").length())
		_statement(line, row)
	return true


func _node(text: String, row: int, pos: int) -> Dictionary:
	var id_match := identifier.search(text.substr(pos))
	if not id_match:
		_issue(row, "请检查节点名称或连线的终点")
		return {}
	var id := id_match.get_string()
	if id in ["style", "classDef", "class", "linkStyle", "click", "subgraph", "end", "direction"]:
		_issue(row, "画布暂不支持 %s 语句" % id)
		return {}
	var token := {"id": id, "row": row, "pos": pos, "end": pos + id.length(), "name": ""}
	var tail := text.substr(token.end)
	var m := shape.search(tail)
	if not m and tail.strip_edges().left(1) in ["[", "(", "{"]:
		_issue(row, "请检查节点 %s 的括号和引号" % id)
		return {}
	if m:
		token.end += m.get_end()
		for i in range(1, 7):
			if m.get_start(i) >= 0:
				token.name = decode(m.get_string(i))
				token.from = pos + id.length() + m.get_start(i)
				token.to = pos + id.length() + m.get_end(i)
				break
		if token.name.is_empty():
			_issue(row, "节点标题不能为空")
		if declarations.has(id) and declarations[id].name != token.name:
			_issue(row, "节点 %s 有多个不同的标题" % id)
		declarations[id] = token
	nodes.get_or_add(id, []).append(token)
	return token


func _statement(text: String, row: int) -> void:
	var left := _node(text, row, indent.length())
	var count := 0
	while not left.is_empty():
		var rest := text.substr(left.end)
		if rest.strip_edges() in ["", ";"]:
			return
		if rest.strip_edges().begins_with(";"):
			_issue(row, "请将多条语句拆成多行")
			var next := rest.substr(rest.find(";") + 1).lstrip(" \t")
			left = _node(text, row, text.length() - next.length())
			continue
		var op := arrow.search(rest)
		if not op:
			_issue(row, "无法识别「%s」，请检查节点括号或用 -->、--- 连接" % rest.strip_edges().left(32))
			return
		var right := _node(text, row, left.end + op.get_end())
		if right.is_empty():
			return
		var kind := "→" if (op.get_string(1) + op.get_string(5)) == "-->" else "—"
		var label := decode(op.get_string(2) + op.get_string(3) + op.get_string(4))
		edges.append({"left": left, "right": right, "kind": kind, "label": label, "line": row})
		count += 1
		if count > 1:
			_issue(row, "连续连线可预览，编辑前请拆成每行一条")
		left = right


# Prefer the nearest enclosing group, then a unique title anywhere in
# the document. A single diagram can describe several sibling groups.
func resolve(doc, by_title: Dictionary) -> void:
	for id: String in nodes:
		var def: Dictionary = declarations.get(id, nodes[id][0])
		var name: String = def.name if not def.name.is_empty() else id
		var candidates: Array = by_title.get(name, [])
		if candidates.is_empty():
			_issue(def.row, "找不到标题「%s」" % name)
			continue
		var scope := parent
		var key: String = doc.child(scope, name)
		while not doc.cards.has(key) and scope != "":
			scope = doc.cards[scope].parent
			key = doc.child(scope, name)
		if not doc.cards.has(key):
			if candidates.size() > 1:
				_issue(def.row, "有多个「%s」，请把图放到对应的父章节下" % name)
				continue
			key = candidates[0]
		if doc.cards[key].ambiguous:
			_issue(def.row, "本组有多个「%s」，无法确定连线" % name)
			continue
		keys[id] = key
		groups[doc.cards[key].parent] = true
		if ids.has(key):
			_issue(def.row, "多个节点指向「%s」" % name)
		ids[key] = id
	if groups.is_empty():
		groups[parent] = true
	for e in edges:
		if not keys.has(e.left.id) or not keys.has(e.right.id):
			continue
		e.a = keys[e.left.id]
		e.b = keys[e.right.id]
		if e.a == e.b:
			_issue(e.line, "不能连接到自身")
		elif not doc.siblings(e.a, e.b):
			_issue(e.line, "只能连接同一父章节下的同级标题")
		else:
			e.graph = start
			doc.edges.append(e)
	for row in issues:
		doc.warn(row, "Mermaid · %s。此图在画布中只读。" % issues[row])


static func encode(text: String) -> String:
	return text.replace("#", "#35;").replace('"', "#quot;").replace("|", "#124;").replace("<", "#60;").replace(">", "#62;")


static func decode(text: String) -> String:
	return text.replace("#62;", ">").replace("#60;", "<").replace("#124;", "|").replace("#quot;", '"').replace("#35;", "#")


static func connector(label: String, kind: String) -> String:
	var op := "-->" if kind == "→" else "---"
	if not label.is_empty():
		op += '|"' + encode(label) + '"|'
	return " " + op + " "


# Patch title spans from right to left, preserving existing node IDs and shape.
func rename(data: Array, key: String, title: String) -> void:
	var id: String = ids[key]
	var tokens: Array = nodes[id].duplicate()
	tokens.reverse()
	if not declarations.has(id):
		var first: Dictionary = nodes[id][0]
		var line: String = data[first.row]
		data[first.row] = line.insert(first.end, '["' + encode(title) + '"]')
		return
	for t in tokens:
		if t.name.is_empty():
			continue
		var line: String = data[t.row]
		var a: int = t.from
		var b: int = t.to
		if line[a - 1] == '"':
			a -= 1
			b += 1
		data[t.row] = line.left(a) + '"' + encode(title) + '"' + line.substr(b)


func writer():
	var copy = get_script().new(start, stop, parent)
	copy.nodes = nodes.duplicate()
	copy.ids = ids.duplicate()
	return copy


func endpoint(key: String, title: String) -> String:
	if ids.has(key):
		return ids[key]
	var n := 1
	while nodes.has("n%d" % n):
		n += 1
	var id := "n%d" % n
	nodes[id] = []
	ids[key] = id
	return id + '["' + encode(title) + '"]'


# Keep an inline declaration if another row still refers to its ID.
func erase_rows(data: Array, rows: Dictionary, newline: String) -> void:
	var keep := {}
	for id in declarations:
		var def: Dictionary = declarations[id]
		if not rows.has(def.row):
			continue
		var used := false
		var defined := false
		for t in nodes[id]:
			if not rows.has(t.row):
				used = true
				defined = defined or not t.name.is_empty()
		if used and not defined:
			var line: String = data[def.row]
			keep.get_or_add(def.row, []).append(indent + line.substr(def.pos, def.end - def.pos) + newline)
	for row in rows:
		data[row] = "".join(keep.get(row, []))

	# Drop an empty scaffold, but keep comments and explicit declarations.
	for i in range(start + 1, stop):
		if i != header and not data[i].strip_edges().is_empty():
			return
	for i in range(start, stop + 1):
		data[i] = ""
