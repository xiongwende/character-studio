@tool
extends Control

## M3-VI-0：CharacterStudio 面板（纯 GDScript，自包含）。
## 左：角色 / 动作树；中：四向播放 + 单步 + 变速 + 锚点脚圈；右：模板与校验报告。
## 只读 JSON 与已烘焙的精灵表，不改工程文件；出图仍走 rig-gen 命令行（面板只给命令）。

var plugin_dir := "res://addons/character_studio"
var _role_opt: OptionButton
var _action_list: ItemList
var _dir_opt: OptionButton
var _preview: TextureRect
var _overlay: Control
var _info: VBoxContainer
var _speed: HSlider
var _play_btn: Button
var _frame_label: Label

var _template: Dictionary = {}
var _role: Dictionary = {}
var _manifest: Dictionary = {}
var _sheet: Texture2D
var _atlas: AtlasTexture
var _actions: Array = []
var _action_index := 0
var _frame := 0
var _playing := false
var _timer := 0.0
var _scale := 4
var _show_guides := true
var _dir := "down"

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_scan_roles()
	_load_role(0)

func _build_ui() -> void:
	var root := HSplitContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# 左栏
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(240, 0)
	root.add_child(left)
	var title := Label.new()
	title.text = "角色动作工作台"
	title.add_theme_font_size_override("font_size", 20)
	left.add_child(title)
	left.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_child(_mk_label("角色"))
	_role_opt = OptionButton.new()
	_role_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_opt.item_selected.connect(_load_role)
	row.add_child(_role_opt)
	left.add_child(row)
	_action_list = ItemList.new()
	_action_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_action_list.item_selected.connect(_on_action_selected)
	left.add_child(_action_list)

	# 中栏
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	var bar := HBoxContainer.new()
	mid.add_child(bar)
	_dir_opt = OptionButton.new()
	for d in ["down", "up", "left", "right"]:
		_dir_opt.add_item(d)
	_dir_opt.item_selected.connect(func(i): _dir = _dir_opt.get_item_text(i); _reload_sheet(); _apply_frame())
	bar.add_child(_dir_opt)
	_play_btn = Button.new()
	_play_btn.text = "播放"
	_play_btn.toggle_mode = true
	_play_btn.toggled.connect(func(on): _playing = on; _play_btn.text = "暂停" if on else "播放")
	bar.add_child(_play_btn)
	var step := Button.new()
	step.text = "单步"
	step.pressed.connect(func(): _frame += 1; _apply_frame())
	bar.add_child(step)
	bar.add_child(_mk_label("速度"))
	_speed = HSlider.new()
	_speed.min_value = 0.25
	_speed.max_value = 2.0
	_speed.step = 0.25
	_speed.value = 1.0
	_speed.custom_minimum_size = Vector2(120, 0)
	bar.add_child(_speed)
	var guide := CheckBox.new()
	guide.text = "锚点/脚圈"
	guide.button_pressed = true
	guide.toggled.connect(func(on): _show_guides = on; _overlay.queue_redraw())
	bar.add_child(guide)
	_frame_label = _mk_label("")
	bar.add_child(_frame_label)

	var stage := PanelContainer.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(stage)
	var stage_box := Control.new()
	stage_box.custom_minimum_size = Vector2(64 * _scale + 40, 96 * _scale + 56)
	stage_box.clip_contents = true
	stage.add_child(stage_box)
	_preview = TextureRect.new()
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.position = Vector2(20, 28)
	_preview.size = Vector2(64 * _scale, 96 * _scale)
	stage_box.add_child(_preview)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_guides)
	stage_box.add_child(_overlay)
	stage_box.resized.connect(_center_preview.bind(stage_box))

	# 右栏
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(330, 0)
	root.add_child(right)
	var rt := Label.new()
	rt.text = "模板与校验"
	rt.add_theme_font_size_override("font_size", 18)
	right.add_child(rt)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 6)
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_info)
	var cmd := Button.new()
	cmd.text = "复制 rig-gen 命令"
	cmd.pressed.connect(func():
		DisplayServer.clipboard_set("python tools/rig_gen.py all")
		_report(["已复制：python tools/rig_gen.py all"]))
	right.add_child(cmd)
	var refresh := Button.new()
	refresh.text = "重新校验"
	refresh.pressed.connect(_validate_and_report)
	right.add_child(refresh)
	var open_dir := Button.new()
	open_dir.text = "打开模板目录"
	open_dir.pressed.connect(func():
		OS.shell_open(ProjectSettings.globalize_path(plugin_dir.path_join("templates"))))
	right.add_child(open_dir)

func _process(delta: float) -> void:
	if not visible or not _playing or _actions.is_empty():
		return
	var a: Dictionary = _actions[_action_index]
	var fps := float(a.get("fps", 8)) * float(_speed.value)
	_timer += delta
	if _timer >= 1.0 / maxf(fps, 0.1):
		_timer = 0.0
		_frame += 1
		if _frame >= int(a.get("frames", 1)):
			_frame = 0 if bool(a.get("loop", true)) else int(a.get("frames", 1)) - 1
			if not bool(a.get("loop", true)):
				_playing = false
				_play_btn.button_pressed = false
				_play_btn.text = "播放"
		_apply_frame()

## 预览画布在中间栏水平居中，放大倍数 4×（256×384），方便看清锚点/脚圈
func _center_preview(box: Control) -> void:
	if _preview == null:
		return
	var px := maxf(16.0, (box.size.x - 64.0 * _scale) * 0.5)
	_preview.position = Vector2(px, 28.0)
	if _overlay != null:
		_overlay.queue_redraw()

func _mk_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l

func _scan_roles() -> void:
	_role_opt.clear()
	var dir := plugin_dir.path_join("roles")
	var files := DirAccess.get_files_at(dir)
	for f in files:
		if f.ends_with(".json"):
			_role_opt.add_item(f.get_basename())

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var j := JSON.new()
	if j.parse(txt) != OK:
		push_warning("JSON 解析失败：" + path)
		return {}
	return j.data if j.data is Dictionary else {}

func _load_role(index: int) -> void:
	if _role_opt.item_count == 0:
		return
	var id := _role_opt.get_item_text(index)
	_role = _read_json(plugin_dir.path_join("roles").path_join(id + ".json"))
	_template = _read_json(plugin_dir.path_join("templates").path_join(str(_role.get("template", "human_std")) + ".json"))
	_manifest = _read_json("res://build/rig/%s.manifest.json" % id)
	if _manifest.is_empty():
		_manifest = _read_json(plugin_dir.path_join("sheets").path_join("%s.manifest.json" % id))
	_actions = _template.get("actions", [])
	_action_list.clear()
	for a in _actions:
		_action_list.add_item("%s（%d 帧 · %d fps%s）" % [a.get("id", "?"), int(a.get("frames", 0)), int(a.get("fps", 0)), " · 可选" if bool(a.get("optional", false)) else ""])
	_action_index = 0
	_frame = 0
	_action_list.select(0)
	_reload_sheet()
	_apply_frame()
	_validate_and_report()

func _reload_sheet() -> void:
	var role_id := str(_role.get("id", "ahe"))
	var p1 := "res://build/rig/%s_%s.png" % [role_id, _dir]
	var p2 := plugin_dir.path_join("sheets").path_join("%s_%s.png" % [role_id, _dir])
	var path := p1 if FileAccess.file_exists(p1) else p2
	_sheet = _load_png(path)
	if _sheet != null:
		_atlas = AtlasTexture.new()
		_atlas.atlas = _sheet
		_preview.texture = _atlas
	else:
		_preview.texture = null

## 优先导入资源；工程刚打开、PNG 还没导入时直接 Image 读盘（面板不至于空白）。
func _load_png(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	if FileAccess.file_exists(path):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(path)) == OK:
			return ImageTexture.create_from_image(img)
	return null

func _on_action_selected(index: int) -> void:
	_action_index = index
	_frame = 0
	_apply_frame()

func _apply_frame() -> void:
	if _actions.is_empty() or _atlas == null:
		return
	var a: Dictionary = _actions[_action_index]
	var frames := int(a.get("frames", 1))
	_frame = clampi(_frame, 0, frames - 1)
	var w := int(64)
	var h := int(96)
	_atlas.region = Rect2(_frame * w, _action_index * h, w, h)
	_frame_label.text = "%s · %d/%d 帧" % [a.get("id", "?"), _frame + 1, frames]
	_overlay.queue_redraw()

func _draw_guides() -> void:
	if not _show_guides or _atlas == null:
		return
	var base := _preview.position
	var s := _scale
	# 网格
	for i in range(65):
		_overlay.draw_line(base + Vector2(i * s, 0), base + Vector2(i * s, 96 * s), Color(1, 1, 1, 0.06))
	for j in range(97):
		_overlay.draw_line(base + Vector2(0, j * s), base + Vector2(64 * s, j * s), Color(1, 1, 1, 0.06))
	# 锚点（脚底中心）与脚圈
	var anchor := Vector2(int(_template.get("anchor", {}).get("x", 32)), int(_template.get("anchor", {}).get("y", 90)))
	var p := base + anchor * s
	_overlay.draw_line(p + Vector2(-8, 0), p + Vector2(8, 0), Color(1, 0.4, 0.3, 0.9), 2.0)
	_overlay.draw_line(p + Vector2(0, -8), p + Vector2(0, 8), Color(1, 0.4, 0.3, 0.9), 2.0)
	var r := int(_template.get("footRadius", 9)) * s
	_overlay.draw_arc(p + Vector2(0, -2), r, 0, TAU, 48, Color(1, 0.8, 0.3, 0.5), 1.5)

func _validate_and_report() -> void:
	var errs: Array[String] = []
	var acts: Array = _template.get("actions", [])
	if acts.size() < 20:
		errs.append("动作不足 20：%d" % acts.size())
	var total := 0
	for a in acts:
		total += int(a.get("frames", 0))
		if int(a.get("frames", 0)) < 2:
			errs.append("%s 帧数 < 2" % a.get("id", "?"))
		if int(a.get("fps", 0)) <= 0:
			errs.append("%s fps <= 0" % a.get("id", "?"))
		for part in a.get("motion", {}):
			if a["motion"][part].size() != int(a.get("frames", 0)):
				errs.append("%s.%s 关键帧数与 frames 不一致" % [a.get("id", "?"), part])
	if total * 4 < 200:
		errs.append("四向总帧数不足 200：%d" % (total * 4))
	var lines: Array[String] = []
	lines.append("模板　%s · schema v%d" % [_template.get("id", "?"), int(_template.get("schemaVersion", 0))])
	lines.append("角色　%s（%s）" % [_role.get("name", "?"), _role.get("id", "?")])
	lines.append("画布　%d×%d · 锚点 (%d,%d)" % [
		int(_template.get("canvas", {}).get("w", 0)), int(_template.get("canvas", {}).get("h", 0)),
		int(_template.get("anchor", {}).get("x", 0)), int(_template.get("anchor", {}).get("y", 0))])
	lines.append("动作　%d 个 · 每向 %d 帧 · 四向 %d 帧" % [acts.size(), total, total * 4])
	lines.append("精灵表　%s" % ("已载入" if _sheet != null else "未找到（先跑 rig-gen）"))
	lines.append("")
	if errs.is_empty():
		lines.append("校验通过")
	else:
		lines.append("校验失败 %d 项" % errs.size())
		for e in errs:
			lines.append("  - " + e)
	_report(lines)

## 右栏报告：逐行 Label 比 RichText 稳（BBCode 在某些主题下会把首两行叠在一起）。
func _report(lines: Array) -> void:
	for c in _info.get_children():
		c.queue_free()
	for i in range(lines.size()):
		var l := Label.new()
		l.text = str(lines[i])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(310, 0)
		if str(lines[i]).begins_with("校验"):
			l.add_theme_color_override("font_color", Color("#9fc78a") if str(lines[i]).contains("通过") else Color("#e08b7a"))
		_info.add_child(l)
