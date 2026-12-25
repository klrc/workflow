extends SceneTree

const Canvas = preload("res://canvas.gd")
const Doc = preload("res://markdown/document.gd")
var canvas := Canvas.new()
var links: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func move(point: Vector2, pressed := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(event, true)


func button(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


func click(point: Vector2) -> void:
	move(point)
	button(point, true)
	button(point, false)


func settle() -> void:
	canvas._finish_motion()
	await process_frame
	await process_frame


func run() -> void:
	create_timer(8).timeout.connect(func(): quit(1))
	assert(ClassDB.class_exists(&"WorkflowMarkdown"))
	root.size = Vector2i(1180, 760)
	root.add_child(canvas)
	canvas.size = Vector2(root.size)
	canvas.open_link.connect(func(url): links.append(url))
	var text := """# 放映计划
只显示导语。

```mermaid
flowchart LR
A["片单"] --> B["排期"]
```
**图 1 放映顺序**

## 片单

[查看影片](movie.md) 以及 **配置**。

- `config.yml`
- 准备
  - [x] 字幕

```text
# 代码中的标题
if a < b: a += 1
```

| 项目 | 数量 |
| --- | ---: |
| 座位 | 64 |

原样显示 [b] 和 <kbd>。

最后一行。
## 排期
周六晚场。
# 下一章
文末。""".replace("\n", "\r\n")
	var doc := Doc.new(text)
	var group := Doc.child("", "放映计划")
	var program := Doc.child(group, "片单")
	var schedule := Doc.child(group, "排期")
	assert(doc.cards.size() == 4 and doc.edges.size() == 1)
	assert(doc.cards[group].content == "只显示导语。")
	assert(doc.cards[program].content.ends_with("最后一行。"))
	assert(doc.cards[schedule].content == "周六晚场。")
	assert(doc.cards[Doc.child("", "下一章")].content == "文末。")
	canvas.display(doc, true)
	await settle()
	assert(canvas._bodies[group].get_parsed_text() == "只显示导语。")
	assert(not canvas.board.expanded(program))
	var card: Rect2 = canvas.board.boxes[program]
	click(canvas.origin + card.get_center() * canvas.zoom)
	await settle()
	assert(canvas.board.expanded(program) and not canvas.board.expanded(schedule))
	var body: RichTextLabel = canvas._bodies[program]
	var shown := body.get_parsed_text()
	for part in ["查看影片", "配置", "config.yml", "☑", "# 代码中的标题", "a < b", "座位", "64", "[b]", "<kbd>", "最后一行。"]:
		assert(shown.contains(part), part)
	assert(not shown.contains("周六晚场") and not shown.contains("**"))
	assert(body.visible and body.size.y >= body.get_content_height())
	canvas.size.x = 720
	canvas.fit(true)
	await settle()
	assert(canvas.zoom >= 0.95 and body.get_global_rect().position.x > 0)
	assert(body.get_global_rect().end.x <= canvas.size.x)
	canvas.size.x = 1180
	canvas.fit(true)
	await settle()
	var expanded: Rect2 = canvas.board.boxes[program]
	assert(expanded.encloses(Rect2(expanded.position + canvas.board.bodies[program].position, body.size)))
	assert(not expanded.intersects(canvas.board.boxes[schedule]))
	assert(canvas.board.boxes[group].encloses(expanded))
	click(body.global_position + Vector2(10, 11) * canvas.zoom)
	await settle()
	assert(links == ["movie.md"] and canvas.board.expanded(program))
	var point := body.global_position + Vector2(80, 50) * canvas.zoom
	click(point)
	await settle()
	assert(not canvas.board.expanded(program) and not body.visible)
	canvas.toggle(program)
	await settle()
	canvas.toggle(group)
	await settle()
	assert(not body.visible and not canvas.board.boxes.has(program))
	canvas.toggle(group)
	await settle()
	assert(body.visible)
	point = body.global_position + Vector2(80, 50) * canvas.zoom
	move(point)
	button(point, true)
	move(point + Vector2(24, 10), true)
	button(point + Vector2(24, 10), false)
	await settle()
	assert(canvas.board.expanded(program) and canvas.positions.has(program))
	canvas.toggle_all(true)
	await settle()
	assert(canvas.board.bodies.is_empty())
	canvas.toggle_all(false)
	await settle()
	assert(canvas.board.bodies.size() == 4)
	assert(canvas.doc.source == text)
	var empty := Doc.child("", "无正文")
	canvas.display(Doc.new("# 无正文\n# 原文\n" + "段落。\n\n".repeat(100) + "末行。"), true)
	canvas.toggle(empty)
	assert(not canvas.board.expanded(empty))
	canvas.toggle_all(false)
	await settle()
	assert(not canvas.board.expanded(empty))
	var long_body: RichTextLabel = canvas._bodies[Doc.child("", "原文")]
	assert(long_body.get_parsed_text().ends_with("末行。"))
	assert(long_body.size.y > canvas.size.y and long_body.size.y >= long_body.get_content_height())
	canvas.display(Doc.new("# 原文\n\n已替换。"))
	await settle()
	assert(long_body.get_parsed_text() == "已替换。")
	canvas.display(Doc.new("# 原文\n"))
	await settle()
	assert(not long_body.visible)
	print("Markdown card scope, rich text, links and folding passed")
	quit()
