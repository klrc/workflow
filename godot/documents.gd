extends RefCounted

const RECENT := "user://last_markdown.txt"
var path := ""
var draft_name := "未命名.md"
var saved := ""
var recovery := "user://recovery-%d.md" % OS.get_process_id()
var recent := RECENT
var disk_hash := ""
var error := ""


static func supported(file: String) -> bool:
	return file.get_extension().to_lower() in ["md", "markdown"]


static func write_text(file: String, text: String) -> Error:
	OS.set_use_file_access_save_and_swap(true)
	var stream := FileAccess.open(file, FileAccess.WRITE)
	if not stream:
		return FileAccess.get_open_error()
	var ok := stream.store_string(text)
	stream.flush()
	var result := stream.get_error()
	stream.close()
	if not ok or result != OK or FileAccess.get_sha256(file) != text.sha256_text():
		return ERR_FILE_CANT_WRITE
	return OK


func open(file: String) -> bool:
	var stream := FileAccess.open(file, FileAccess.READ)
	if not stream or not supported(file):
		error = "请选择可读取的 .md 或 .markdown 文件。"
		return false
	var bytes := stream.get_buffer(stream.get_length())
	if bytes.size() != stream.get_length():
		error = "读取文件时发生了变化，请重试。"
		return false
	var text := bytes.get_string_from_utf8()
	if bytes.size() >= 3 and bytes[0] == 0xef and bytes[1] == 0xbb and bytes[2] == 0xbf and (text.is_empty() or text.unicode_at(0) != 0xfeff):
		text = String.chr(0xfeff) + text
	if text.to_utf8_buffer() != bytes:
		error = "请先将文件保存为 UTF-8。"
		return false
	path = file
	saved = text
	disk_hash = text.sha256_text()
	return true


func external_change() -> bool:
	return not path.is_empty() and (not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != disk_hash)


func save(file: String, text: String) -> Error:
	if not supported(file):
		return ERR_FILE_UNRECOGNIZED
	if file == path and external_change():
		return ERR_ALREADY_IN_USE
	if path != file or text != saved:
		var result := write_text(file, text)
		if result != OK:
			return result
		path = file
		saved = text
		disk_hash = text.sha256_text()
	write_text(recent, path)
	clear_recovery()
	return OK


func clear_recovery() -> void:
	if FileAccess.file_exists(recovery):
		DirAccess.remove_absolute(recovery)


func backup(text: String) -> Error:
	if text == saved:
		clear_recovery()
		return OK
	return write_text(recovery, text)


static func interrupted_sessions() -> Array[String]:
	var found: Array[String] = []
	for name in DirAccess.get_files_at("user://"):
		if name.begins_with("recovery-") and name.ends_with(".md"):
			var pid := name.get_basename().trim_prefix("recovery-").to_int()
			if pid > 0 and not OS.is_process_running(pid):
				found.append(ProjectSettings.globalize_path("user://" + name))
	return found


# Move only the saved file. The editing buffer and its undo stack stay in memory.
func rename_file(requested: String) -> Error:
	error = ""
	var filename := requested.strip_edges()
	if filename in ["", ".", ".."] or filename.contains("/") or filename.contains("\\") or filename.contains("\n") or filename.contains("\r"):
		error = "请输入文件名，不包含路径。"
		return ERR_INVALID_PARAMETER
	if filename.get_extension().is_empty():
		filename += "." + display_name().get_extension()
	if not supported(filename) or filename.get_basename().strip_edges().is_empty():
		error = "文件名需以 .md 或 .markdown 结尾。"
		return ERR_INVALID_PARAMETER
	if path.is_empty():
		draft_name = filename
		return OK
	var target := path.get_base_dir().path_join(filename)
	if path == target:
		return OK
	if external_change():
		error = "磁盘上的文件有变化，请先核对。"
		return ERR_ALREADY_IN_USE
	var folder := DirAccess.open(path.get_base_dir())
	if not folder:
		error = "无法打开文件所在的目录。"
		return ERR_CANT_OPEN
	if folder.file_exists(filename) or folder.dir_exists(filename) or folder.is_link(filename):
		error = "目录中已存在同名文件或文件夹。"
		return ERR_ALREADY_EXISTS
	var result := folder.rename(path.get_file(), filename)
	if result != OK:
		error = "无法修改文件名。"
		return result
	path = target
	write_text(recent, path)
	return OK


func display_name() -> String:
	return draft_name if path.is_empty() else path.get_file()
