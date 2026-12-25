extends SceneTree

const Doc = preload("res://markdown/document.gd")


func _initialize() -> void:
	quit(1)
	run()


func run() -> void:
	var a := Doc.child("", "图像")
	var b := Doc.child("", "文本")
	var c := Doc.child(a, "编译")
	var d := Doc.child(a, "测试")
	var text := """---
title: 草稿
---
```mermaid
flowchart LR
    A[图像] ---|共用| B[文本]
```

# 图像

```mermaid
graph TD
    %% 保留这条注释
    C(编译) -->|运行包| D{测试};
    D -- 重试 --> C
```

## 编译

```sh
# 测试
- → [不存在](#不存在)
```

## 测试

[同事](https://example.org)

# 文本

~~~mermaid
flowchart LR
    编译-->测试
~~~

## 编译

## 测试

| 1 | 2 |
|---|---|
| x | y |"""
	text = String.chr(0xfeff) + text.replace("\n", "\r\n")
	var doc := Doc.new(text)
	assert(doc.cards.size() == 6 and doc.edges.size() == 4 and doc.warnings.is_empty())
	assert(doc.edges[1].b == d and doc.edges[3].b == Doc.child(b, "测试"))
	assert(doc.edges[2].label == "重试" and doc.edges[0].kind == "—")
	assert(doc.cards[d].links.size() == 1 and doc.cards[a].preview.is_empty())
	assert(doc.edit(c, "编译", doc.body(c)) == text)
	assert(doc.connect_cards(c, b) == text and doc.connect_cards(a, c) == text)
	assert(doc.edit(c, "测试", "") == text)
	var renamed := Doc.new(doc.edit(d, "QA: 检查", doc.body(d)))
	assert(renamed.source == text.replace("D{测试}", 'D{"QA: 检查"}').replace("## 测试\r\n\r\n[同事]", "## QA: 检查\r\n\r\n[同事]"))
	assert(renamed.cards.size() == 6 and renamed.edges.size() == 4)
	var changed := Doc.new(doc.connect_cards(c, d, '送审|"二"#', "—", doc.edges[1].line))
	assert(changed.edges[1].kind == "—" and changed.edges[1].label == '送审|"二"#')
	assert(changed.source.contains('C(编译) ---|"送审#124;#quot;二#quot;#35;"| D{测试};\r\n'))
	var fewer := Doc.new(doc.disconnect_line(doc.edges[1].line))
	assert(fewer.edges.size() == 3 and fewer.warnings.is_empty())
	assert(fewer.source.contains("%% 保留这条注释") and fewer.source.contains("D{测试}"))
	var less := Doc.new(renamed.remove([a]))
	assert(less.cards.size() == 3 and less.edges.size() == 1 and less.warnings.is_empty())
	assert(less.source.ends_with("| x | y |"))
	var plain := "# A\n\n- → [B](#b)\n\n## B\n\n## C\n"
	var fresh := Doc.new(plain)
	assert(fresh.graphs.is_empty() and fresh.edges.is_empty() and fresh.source == plain)
	var group := Doc.child("", "A")
	var left := Doc.child(group, "B")
	var right := Doc.child(group, "C")
	var linked := Doc.new(fresh.connect_cards(left, right))
	assert(linked.edges.size() == 1 and linked.edges[0].label.is_empty())
	assert(linked.source.contains("```mermaid") and not linked.source.contains("```layout"))
	assert(linked.cards[right].preview.is_empty())
	var caption := "**图 1　处理流程**"
	var intro := "# A\n\n概述\n\n```mermaid\nflowchart LR\nB --> C\n```\n\n" + caption + "\n\n补充\n\n## B\n\n## C\n"
	var illustrated := Doc.new(intro)
	assert(illustrated.edges.size() == 1 and illustrated.warnings.is_empty())
	assert(illustrated.cards[group].preview == [["概述", false], ["补充", false]])
	assert(illustrated.body(group).contains(caption))
	assert(illustrated.edit(group, "A", illustrated.body(group)) == intro)
	assert(Doc.new("# A\n" + caption).cards[group].preview.size() == 1)
	assert(Doc.new(intro.replace(caption, "**提示**")).cards[group].preview.size() == 3)
	var added := Doc.new(linked.connect_cards(right, left, "返回"))
	assert(added.graphs.size() == 1 and added.edges.size() == 2)
	assert(added.edit(group, "Study [v1]", added.body(group)) == added.source.replace("# A", "# Study [v1]"))
	var part := Doc.new(added.fragment([left, right]))
	var pasted := Doc.new(added.insert(group, part))
	assert(pasted.cards.size() == 5 and pasted.edges.size() == 4 and pasted.warnings.is_empty())
	assert(pasted.edges[2].b == Doc.child(group, "C 2"))
	var tail := Doc.new(plain + "\n```mermaid\nflowchart LR\nB-->C\n```")
	assert(tail.edges.size() == 1 and tail.warnings.is_empty())
	var bare := Doc.new(tail.edit(left, "B #1", ""))
	assert(bare.edges.size() == 1 and bare.warnings.is_empty())
	assert(bare.source.contains('B["B #35;1"]-->C'))
	var dup := Doc.new("```mermaid\nflowchart LR\nA --> B\n```\n# A\n# A\n# B\n")
	assert(dup.cards.size() == 3 and dup.edges.is_empty() and dup.warnings.size() == 2)
	var skip := "```mermaid\nflowchart LR\n%% disable_workflow\nA --> no\n```\n"
	var other := "```mermaid\nsequenceDiagram\nA->>B: hi\n```\n"
	var fenced := Doc.new("# A\n~~~~markdown\n" + skip + "# B\n~~~~\n" + skip + other)
	assert(fenced.cards.size() == 1 and fenced.graphs.is_empty() and fenced.warnings.is_empty())
	var invalid := "```mermaid\nflowchart TD\nA --> B\nB --> missing\nA -.-> C\n```\n"
	var ok := "```mermaid\ngraph LR\nB --> C\n```\n"
	var roots := "# A\n# B\n# C\n"
	var mix := Doc.new(invalid + ok + skip + other + roots)
	assert(mix.edges.size() == 2 and mix.graphs.size() == 2 and mix.issues.size() == 2)
	assert(mix.issues.has(3) and mix.issues.has(4))
	assert(mix.disconnect_line(2) == mix.source and mix.remove([group]) == mix.source)
	assert(mix.edit(group, "X", "") == mix.source and mix.edit(group, "A", "正文") != mix.source)
	assert(mix.connect_cards(group, Doc.child("", "B"), "条件", "→", 2) == mix.source)
	assert(mix.disconnect_line(mix.edges[1].line) == invalid + skip + other + roots)
	var open := Doc.new(roots + "```mermaid\nflowchart LR\nA --> B")
	assert(open.open_fence and open.edges.size() == 1 and open.issues.has(3))
	assert(open.disconnect_line(5) == open.source)
	var chain := Doc.new("```mermaid\nflowchart LR\nA-->B-->C\n```\n" + roots)
	assert(chain.edges.size() == 2 and chain.issues.has(2) and chain.disconnect_line(2) == chain.source)
	var central := "```mermaid\nflowchart LR\nA --> B\nC --> D\n```\n"
	var nested := "# Caption\n## A\n## B\n### C\n### D\n"
	var metadata := "---\ntitle: 图文排版\n---\n"
	var titled := central.replace("flowchart LR", metadata + "flowchart LR")
	var with_title := Doc.new(nested + titled)
	assert(with_title.issues.is_empty() and with_title.edges.size() == 2)
	assert(with_title.cards.size() == 5 and with_title.cards.values().back().preview.is_empty())
	var e: Dictionary = with_title.edges[0]
	assert(with_title.connect_cards(e.a, e.b, "结果", e.kind, e.line) == (nested + titled).replace("A --> B", 'A -->|"结果"| B'))
	assert(Doc.new(nested + titled.replace("flowchart LR", "flowchart LR\n%% disable_workflow")).graphs.is_empty())
	assert(Doc.new(titled.replace("---\nflowchart", "flowchart")).issues.has(1))
	for raw in [central + nested, nested + central]:
		var chart := Doc.new(raw)
		assert(chart.edges.size() == 2 and chart.issues.is_empty())
		assert(chart.source == raw)
		var copied := Doc.new(chart.fragment([Doc.child("", "Caption")]))
		assert(copied.edges.size() == 2 and copied.issues.is_empty())
	var compact := Doc.new("```mermaid\nflowchart LR; A-->B; B-->C;\n```\n" + roots)
	assert(compact.issues.has(1) and compact.edges.size() == 2)
	var cross := Doc.new(central.replace("C --> D", "B --> C\nC --> D\nD --> A[") + nested)
	assert(cross.edges.size() == 2 and cross.issues.has(3) and cross.issues.has(5))
	assert(cross.disconnect_line(2) == cross.source)
	var root_chart := Doc.new(central + nested)
	var after := Doc.new(root_chart.remove([Doc.child(Doc.child("", "Caption"), "B")]))
	assert(after.issues.is_empty() and after.edges.is_empty() and after.cards.size() == 2)
	var demo := Doc.new("""# 作者校样

```mermaid
flowchart LR
    A["收稿"] -->|文字| B["校对"]
    A -->|插图| C["选图"]
    B --> D["排版"]
    C --> D
    D --> E["审校"]
    E -->|修改| D
    E -->|确认| F["付印"]
```

## 收稿
## 校对
## 选图
## 排版
### 封面
### 正文
### 附录
## 审校
## 付印
""")
	assert(demo.cards.size() == 10 and demo.edges.size() == 7 and demo.warnings.is_empty())
	var map := Doc.new("""# 展厅
```mermaid
flowchart LR
    A["中庭"] ---|回廊| B["东馆"]
    C["北门"] -->|入口| D["大厅"]
    D -->|台阶| A
    B ---|步道| E["花园"]
```

## 中庭
## 东馆
## 北门
## 大厅
## 花园
""")
	assert(map.cards.size() == 6 and map.edges.size() == 4 and map.warnings.is_empty())
	print("Markdown, Mermaid, scoped edits, partial preview, locks and fixtures passed")
	quit(0)
