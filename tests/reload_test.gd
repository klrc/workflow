extends SceneTree

const App = preload("res://main.gd")
const Documents = App.Documents


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if "--blank" not in OS.get_cmdline_user_args():
		quit(1)
		return
	create_timer(10).timeout.connect(func(): quit(1))
	root.gui_embed_subwindows = true
	var app := App.new()
	var base := "user://markdown-test-%d" % OS.get_process_id()
	var file := base + ".md"
	var alt := base + "-copy.markdown"
	var doc := app.document
	doc.recent = base + "-recent.txt"
	doc.recovery = base + "-recovery.md"
	root.add_child(app)
	root.size = Vector2i(1180, 760)
	await process_frame
	await process_frame
	var original := "\ufeff# 文档\r\n\r\n## 测试\r\n\r\n第一段。  \r\n第二段。"
	var external := original.replace("第一段", "来自同事")
	var local := external + "\r\n来自画布"
	assert(Documents.supported(file.to_upper()) and Documents.supported(alt))
	assert(not Documents.supported("legacy.workgraph"))
	assert(Documents.write_text(file, original) == OK)
	app.load_path(file)
	assert(doc.saved == original)
	app.save()
	assert(FileAccess.get_sha256(file) == original.sha256_text())
	var view := app.canvas
	view.selected = [view.doc.cards.keys()[-1]]
	view.origin = Vector2(95, 125)
	view.zoom = 1.5
	assert(Documents.write_text(file, external) == OK)
	await create_timer(1.3).timeout
	assert(view.doc.source == external)
	assert(view.selected == [view.doc.cards.keys()[-1]] and view.zoom == 1.5 and view.origin == Vector2(95, 125))
	app.action(App.Action.EDIT)
	assert(app.editor.visible)
	assert(Documents.write_text(file, original) == OK)
	app.check_disk()
	assert(view.doc.source == external)
	app.editor.body.text += "\n来自画布"
	app.editor.commit()
	assert(view.doc.source.contains("来自画布"))
	app.check_disk()
	assert(app.conflict and app.notice.visible)
	assert(doc.save(file, view.doc.source) == ERR_ALREADY_IN_USE)
	app.backup()
	assert(FileAccess.get_sha256(doc.recovery) == view.doc.source.sha256_text())
	assert(FileAccess.get_sha256(file) == original.sha256_text())
	app.action(App.Action.RELOAD)
	assert(app.reload_prompt.visible)
	app.reload_prompt.hide()
	app.reload_document()
	assert(view.doc.source == original and not app.conflict)
	app.action(App.Action.UNDO)
	assert(view.doc.source.contains("来自画布"))
	app.write_file(alt)
	assert(not FileAccess.file_exists(doc.recovery))
	assert(FileAccess.get_sha256(file) == original.sha256_text())
	var check := Documents.new()
	assert(check.open(alt) and check.saved == view.doc.source)
	assert(Documents.write_text(alt, "") == OK)
	app.check_disk()
	assert(view.doc.source == "")
	app.apply(local)
	app.save()
	assert(check.open(alt) and check.saved == local)
	for tmp in [file, alt, doc.recent]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	print("File save, BOM/CRLF, live reload, conflict, recovery and save-as passed")
	quit()
