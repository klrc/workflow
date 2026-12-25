extends Control

const Style = preload("res://style.gd")
const MARGIN := 16.0
const HEIGHT := 36.0
const PADDING := 10.0
const GAP := 16.0
const FONT_SIZE := 11

var _mode := "idle"
var _grid := false
var _strip := Rect2()
var _faded := false
var _fade: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	get_window().mouse_exited.connect(_set_faded.bind(false))


static func panel_style() -> StyleBoxFlat:
	var panel := Style.box(Color("#222427eb"), 10, Color("#ffffff24"), 1)
	panel.shadow_color = Color("#00000026")
	panel.shadow_offset = Vector2(0, 2)
	panel.shadow_size = 5
	return panel


func set_context(mode: String, grid: bool) -> void:
	if mode == _mode and grid == _grid:
		return
	_mode = mode
	_grid = grid
	queue_redraw()


func _commands() -> Array:
	var mac := OS.get_name() == "macOS"
	var primary := "⌘" if mac else "Ctrl+"
	var remove := ["⌫" if mac else "Del", "删除"]
	var grid := [primary + "G", "网格吸附", _grid]
	var copy := [primary + "C", "复制"]
	var paste := [primary + "V", "粘贴"]
	var undo := [primary + "Z", "撤销"]
	var save := [primary + "S", "保存"]
	var cancel := ["Esc", "取消"]
	var pan := ["空格拖动 / 中键", "平移"]
	match _mode:
		"marquee": return [["松开", "完成框选"], ["Shift", "追加选择"], cancel]
		"selection": return [["拖动", "整体移动"], ["Shift", "追加选择"], remove, copy, paste, cancel]
		"node": return [remove, ["右键", "编辑"], ["Tab", "添加子章节"], copy, paste, grid, undo, save]
		"wire": return [remove, ["右键", "编辑"], ["Esc", "取消选择"], undo, save]
		"move": return [["松开", "放置"], cancel]
		"build": return [["松开", "放置"], ["拖到上级标题", "添加子章节"], cancel]
		"connect": return [["松开", "完成连接"], ["Shift", "无向连线"], cancel]
		"pan": return [["松开", "结束平移"], [primary + "0", "全图"]]
	return [["单击", "展开或收起"], ["右键", "编辑"], ["空白处拖动", "框选"], ["Shift", "追加选择"], ["滚轮", "缩放"], pan, grid, ["F", "全图"], undo, save, [primary + "T", "添加卡片"]]


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_faded(_strip.grow(5).has_point(get_local_mouse_position()))


func _set_faded(value: bool) -> void:
	if value == _faded:
		return
	_faded = value
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "self_modulate:a", 0.16 if value else 1.0, 0.12)


func reserved_height() -> float:
	return MARGIN + HEIGHT


func _draw() -> void:
	var labels := Style.font(self)
	var items := _commands()
	var widths: Array[float] = []
	var width := PADDING * 2
	var available := size.x - MARGIN * 2
	var y := floorf(size.y - reserved_height())
	# Keep complete key/action pairs in priority order as the window narrows.
	for item in items:
		var cap := Style.key_width(self, item[0])
		var label := ceilf(labels.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
		var next := width + cap + 6 + label + (0.0 if widths.is_empty() else GAP)
		if next > available:
			break
		widths.append(cap)
		width = next
	if widths.is_empty():
		_strip = Rect2()
		return
	_strip = Rect2(MARGIN, y, width, HEIGHT)
	draw_style_box(panel_style(), _strip)
	var x := _strip.position.x + PADDING
	var baseline := _strip.position.y + 22
	for i in widths.size():
		var item: Array = items[i]
		var active: bool = item.size() > 2 and item[2]
		var ink := Style.MINT if active else Color("#f5f6f7")
		var cap := Rect2(x, _strip.position.y + 8, widths[i], 20)
		Style.draw_key(self, item[0], cap, ink)
		x += widths[i] + 6
		var label_color := Style.MINT if active else Color("#e0e1e3")
		draw_string(labels, Vector2(x, baseline), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, label_color)
		x += ceilf(labels.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x) + GAP
