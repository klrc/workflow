extends SceneTree

# Run with the editor executable and --main-pack …/Workflow.pck, so the
# tested application scripts are exactly the ones in the exported app.
const App = preload("res://main.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if not "--blank" in OS.get_cmdline_user_args():
		quit(1)
		return
	create_timer(8).timeout.connect(func(): quit(1))
	var app := App.new()
	var base := "user://package-test-%d" % OS.get_process_id()
	var file := base + ".md"
	app.document.recovery = base + "-recovery.md"
	app.document.recent = base + "-recent.txt"
	root.add_child(app)
	root.size = Vector2i(1180, 760)
	await process_frame
	await process_frame
	assert(app.sample_button.visible)
	assert(app.canvas.get_theme_default_font() == preload("res://font.tres"))
	assert(app.sample_button.get_theme_default_font() == preload("res://font.tres"))
	app.sample_button.pressed.emit()
	var sample := app.canvas.doc
	assert(sample.cards.size() == 7 and sample.edges.size() == 4)
	assert(sample.cards.values()[0].title == "从 Markdown 到画布" and sample.graphs.size() == 1)
	var canvas_key := App.Doc.child(sample.children[""][0], "画布")
	app.editor.edit_card(sample, canvas_key)
	app.editor.title.text = "视图"
	app.editor.commit()
	app.write_file(file)
	app.load_path(file)
	var result := app.canvas.doc
	assert(result.source.begins_with("# 从 Markdown 到画布"))
	assert(result.source.contains('B --> D["视图"]'))
	assert(not result.source.contains("```layout") and app.canvas.positions.is_empty())
	assert(result.edges.size() == 4 and result.warnings.is_empty())
	var bom := String.chr(0xfeff) + "# 标题\r\n\r\n正文"
	assert(App.Documents.write_text(file, bom) == OK)
	app.load_path(file)
	assert(app.canvas.doc.cards.size() == 1 and app.canvas.doc.source == bom)
	app.document.clear_recovery()
	for tmp in [file, app.document.recent]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	print("Packaged sample, rename, Mermaid edges and UTF-8 save/reopen passed")
	quit(0)
