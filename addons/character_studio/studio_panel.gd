@tool
extends Control

## M3-VI-0 / v2.4：CharacterStudio 角色工坊（纯 GDScript，自包含）。
## 左：角色目录（成品汇总 / 旧版 2D 模板）+ 动作树；中：四向预览 + 播放/单步/变速/锚点脚圈 + 动态画布缩放；
## 右：规格摘要与校验 + 去建模·烘焙继续制作 + 旧版 rig-gen 命令。
## 成品汇总读取 core/character_summary.gd 生成的 index.json；旧版 64×96 模板与旧操作全部保留。

signal request_bake_workshop(role_id: String)

const CsCharacterSummary := preload("res://addons/character_studio/core/character_summary.gd")
const LEGACY_DIRS: Array[String] = ["down", "up", "left", "right"]
const FIT_MAX_SCALE := 4.0
const ZOOM_MIN := 0.1
const ZOOM_MAX := 8.0

var plugin_dir := "res://addons/character_studio"
var _right_title: Label
var _dir_tree: Tree
var _summary_label: Label
var _dir_opt: OptionButton
var _action_list: ItemList
var _preview: TextureRect
var _overlay: Control
var _stage_box: Control
var _info: VBoxContainer
var _speed: HSlider
var _play_btn: Button
var _frame_label: Label
var _zoom_label: Label
var _fit_btn: Button
var _cmd_btn: Button
var _goto_bake_btn: Button
var _open_dir_btn: Button
var _refresh_btn: Button

var _template: Dictionary = {}
var _role: Dictionary = {}
var _manifest: Dictionary = {}
var _sheet: Texture2D
var _atlas: AtlasTexture
var _sheet_path := ""
var _actions: Array = []
var _action_index := 0
var _frame := 0
var _playing := false
var _timer := 0.0
var _scale := 4.0
var _manual_zoom := 1.0
var _fit_mode := true
var _show_guides := true
var _dir := "down"
var _directions: Array[String] = ["down", "up", "left", "right"]
var _cell := Vector2i(64, 96)
var _anchor := Vector2i(32, 90)
var _foot_radius := 9

# 汇总目录状态
var _summary_index: Dictionary = {}
var _entries: Dictionary = {}
var _entry_kind := "legacy"
var _entry_id := ""
var _entry: Dictionary = {}
var _baked_ids: Array[String] = []
var _legacy_ids: Array[String] = []
var _suppress_tree_signal := false
var _suppress_dir_signal := false
var _built := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_built = true
	refresh_summary(false)


func _build_ui() -> void:
	var root := HSplitContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# 左栏：成品汇总 / 旧版 2D 模板目录 + 动作树
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(255, 0)
	root.add_child(left)
	var title := Label.new()
	title.text = "角色工坊"
	title.add_theme_font_size_override("font_size", 20)
	left.add_child(title)
	left.add_child(HSeparator.new())
	_summary_label = Label.new()
	_summary_label.text = "成品汇总：读取中…"
	_summary_label.add_theme_font_size_override("font_size", 11)
	_summary_label.modulate = Color(1, 1, 1, 0.72)
	_summary_label.clip_text = true
	_summary_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	left.add_child(_summary_label)
	_dir_tree = Tree.new()
	_dir_tree.columns = 1
	_dir_tree.hide_root = true
	_dir_tree.custom_minimum_size = Vector2(0, 172)
	_dir_tree.size_flags_vertical = Control.SIZE_FILL
	_dir_tree.item_selected.connect(_on_tree_item_selected)
	left.add_child(_dir_tree)
	var act_h := Label.new()
	act_h.text = "动作（选中角色后查看）"
	act_h.add_theme_font_size_override("font_size", 12)
	act_h.modulate = Color(1, 1, 1, 0.65)
	left.add_child(act_h)
	_action_list = ItemList.new()
	_action_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_action_list.item_selected.connect(_on_action_selected)
	left.add_child(_action_list)

	# 中栏：播放条 + 动态预览画布
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	var bar := HBoxContainer.new()
	mid.add_child(bar)
	_dir_opt = OptionButton.new()
	for d in ["down", "up", "left", "right"]:
		_dir_opt.add_item(d)
	_dir_opt.item_selected.connect(_on_dir_selected)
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
	_speed.custom_minimum_size = Vector2(96, 0)
	bar.add_child(_speed)
	var guide := CheckBox.new()
	guide.text = "锚点/脚圈"
	guide.button_pressed = true
	guide.toggled.connect(func(on): _show_guides = on; _overlay.queue_redraw())
	bar.add_child(guide)
	_frame_label = _mk_label("")
	bar.add_child(_frame_label)

	var zoom_row := HBoxContainer.new()
	mid.add_child(zoom_row)
	_fit_btn = Button.new()
	_fit_btn.text = "适应窗口"
	_fit_btn.tooltip_text = "按当前单格尺寸自动缩放并居中（旧版 64×96 最大 4×）"
	_fit_btn.pressed.connect(_on_fit_pressed)
	zoom_row.add_child(_fit_btn)
	var z100 := Button.new()
	z100.text = "100%"
	z100.tooltip_text = "按单格实际像素 1:1 显示"
	z100.pressed.connect(_on_zoom_100)
	zoom_row.add_child(z100)
	var zout := Button.new()
	zout.text = "−"
	zout.tooltip_text = "缩小一档"
	zout.pressed.connect(_on_zoom_out)
	zoom_row.add_child(zout)
	var zin := Button.new()
	zin.text = "＋"
	zin.tooltip_text = "放大一档"
	zin.pressed.connect(_on_zoom_in)
	zoom_row.add_child(zin)
	_zoom_label = _mk_label("400%")
	_zoom_label.custom_minimum_size = Vector2(56, 0)
	zoom_row.add_child(_zoom_label)
	var ztip := Label.new()
	ztip.text = "画布尺寸随数据源自动变化"
	ztip.add_theme_font_size_override("font_size", 11)
	ztip.modulate = Color(1, 1, 1, 0.6)
	zoom_row.add_child(ztip)

	var stage := PanelContainer.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(stage)
	_stage_box = Control.new()
	_stage_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_box.custom_minimum_size = Vector2(64 * 4 + 40, 96 * 4 + 56)
	_stage_box.clip_contents = true
	stage.add_child(_stage_box)
	_preview = TextureRect.new()
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.position = Vector2(20, 28)
	_preview.size = Vector2(64 * 4, 96 * 4)
	_stage_box.add_child(_preview)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_guides)
	_stage_box.add_child(_overlay)
	_stage_box.resized.connect(_on_stage_resized)

	# 右栏：规格与校验 + 操作
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(330, 0)
	root.add_child(right)
	_right_title = Label.new()
	_right_title.text = "模板与校验"
	_right_title.add_theme_font_size_override("font_size", 18)
	right.add_child(_right_title)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 5)
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_info)
	_goto_bake_btn = Button.new()
	_goto_bake_btn.text = "去建模·烘焙继续制作 →"
	_goto_bake_btn.tooltip_text = "带着当前角色跳到建模·烘焙页的 3D→2D 烘焙子页（所有高级参数仍在那里）"
	_goto_bake_btn.pressed.connect(func():
		if _entry_id != "":
			request_bake_workshop.emit(_entry_id))
	right.add_child(_goto_bake_btn)
	_cmd_btn = Button.new()
	_cmd_btn.text = "复制 rig-gen 命令"
	_cmd_btn.pressed.connect(func():
		DisplayServer.clipboard_set("python tools/rig_gen.py all")
		_report(["已复制：python tools/rig_gen.py all"]))
	right.add_child(_cmd_btn)
	_refresh_btn = Button.new()
	_refresh_btn.text = "刷新汇总并重新校验"
	_refresh_btn.tooltip_text = "重新扫描 3D 烘焙产物与旧版模板，更新汇总目录并校验当前角色"
	_refresh_btn.pressed.connect(func():
		refresh_summary(true)
		_validate_and_report())
	right.add_child(_refresh_btn)
	_open_dir_btn = Button.new()
	_open_dir_btn.text = "打开模板目录"
	_open_dir_btn.pressed.connect(_on_open_dir_pressed)
	right.add_child(_open_dir_btn)


func _mk_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


# ── 汇总加载与目录树 ──────────────────────────────────────────

## 重新载入汇总；force_rebuild=true 时强制重新扫描并重写 index.json。
func refresh_summary(force_rebuild: bool = false) -> void:
	if force_rebuild:
		_summary_index = CsCharacterSummary.rebuild()
	else:
		_summary_index = CsCharacterSummary.load_or_build()
	_entries.clear()
	_baked_ids.clear()
	_legacy_ids.clear()
	for r in _summary_index.get("roles", []):
		if r is Dictionary:
			var rd: Dictionary = r
			var rid := str(rd.get("id", ""))
			if rid != "":
				_baked_ids.append(rid)
				_entries["baked:" + rid] = rd
	for lr in _summary_index.get("legacy_roles", []):
		if lr is Dictionary:
			var ld: Dictionary = lr
			var lid := str(ld.get("id", ""))
			if lid != "":
				_legacy_ids.append(lid)
				_entries["legacy:" + lid] = ld
	_rebuild_tree()
	# 恢复原选中；否则优先第一个烘焙成品，再回退旧版 2D 模板
	var target_key := ""
	if _entry_kind != "" and _entry_id != "" and _entries.has(_entry_kind + ":" + _entry_id):
		target_key = _entry_kind + ":" + _entry_id
	elif not _baked_ids.is_empty():
		target_key = "baked:" + _baked_ids[0]
	elif not _legacy_ids.is_empty():
		target_key = "legacy:" + _legacy_ids[0]
	if target_key != "":
		var parts := target_key.split(":", true, 1)
		_select_tree_key(target_key)
		_load_entry(parts[0], parts[1])
	else:
		_show_empty()


func get_summary_index() -> Dictionary:
	return _summary_index


func _rebuild_tree() -> void:
	_dir_tree.clear()
	var root_item := _dir_tree.create_item()
	var baked_folder := _dir_tree.create_item(root_item)
	baked_folder.set_text(0, "▣ 成品汇总（%d）" % _baked_ids.size())
	baked_folder.set_metadata(0, {"kind": "folder", "id": "baked"})
	baked_folder.collapsed = false
	for rid in _baked_ids:
		var rd: Dictionary = _entries["baked:" + rid]
		var item := _dir_tree.create_item(baked_folder)
		var cell := _entry_cell(rd)
		var bad := not bool((rd.get("validation", {}) as Dictionary).get("ok", false))
		item.set_text(0, "%s · 3D烘焙 · %d×%d%s" % [str(rd.get("name", rid)), cell.x, cell.y, " · 异常" if bad else ""])
		item.set_tooltip_text(0, "%s（%s）\n单格 %d×%d · %s · %s" % [str(rd.get("name", rid)), rid, cell.x, cell.y, str(rd.get("source", "")), str(rd.get("motion_mode", ""))])
		item.set_metadata(0, {"kind": "baked", "id": rid})
	var legacy_folder := _dir_tree.create_item(root_item)
	legacy_folder.set_text(0, "▣ 旧版 2D 模板（%d）" % _legacy_ids.size())
	legacy_folder.set_metadata(0, {"kind": "folder", "id": "legacy"})
	legacy_folder.collapsed = false
	for lid in _legacy_ids:
		var ld: Dictionary = _entries["legacy:" + lid]
		var lcell := _entry_cell(ld)
		var item2 := _dir_tree.create_item(legacy_folder)
		item2.set_text(0, "%s · %d×%d" % [str(ld.get("name", lid)), lcell.x, lcell.y])
		item2.set_tooltip_text(0, "%s（%s）\n旧版 2D 模板：%s" % [str(ld.get("name", lid)), lid, str(ld.get("template", "human_std"))])
		item2.set_metadata(0, {"kind": "legacy", "id": lid})
	_summary_label.text = CsCharacterSummary.summary_text(_summary_index)
	_summary_label.tooltip_text = _summary_label.text


func _select_tree_key(key: String) -> void:
	_suppress_tree_signal = true
	var root_item := _dir_tree.get_root()
	if root_item != null:
		var folder := root_item.get_first_child()
		while folder != null:
			var child := folder.get_first_child()
			while child != null:
				var meta: Variant = child.get_metadata(0)
				if meta is Dictionary and str((meta as Dictionary).get("kind", "")) + ":" + str((meta as Dictionary).get("id", "")) == key:
					child.select(0)
					_dir_tree.scroll_to_item(child)
					_suppress_tree_signal = false
					return
				child = child.get_next()
			folder = folder.get_next()
	_suppress_tree_signal = false


func _on_tree_item_selected() -> void:
	if _suppress_tree_signal:
		return
	var item := _dir_tree.get_selected()
	if item == null:
		return
	var meta: Variant = item.get_metadata(0)
	if not (meta is Dictionary):
		return
	var md: Dictionary = meta
	var kind := str(md.get("kind", ""))
	if kind == "folder":
		item.collapsed = not item.collapsed
		return
	var rid := str(md.get("id", ""))
	if rid != "":
		_load_entry(kind, rid)


## 供测试/外部调用：切到指定条目（kind = "baked" | "legacy"）
func select_entry(kind: String, role_id: String) -> bool:
	if not _entries.has(kind + ":" + role_id):
		return false
	_select_tree_key(kind + ":" + role_id)
	_load_entry(kind, role_id)
	return true


func _entry_cell(entry: Dictionary) -> Vector2i:
	var c: Variant = entry.get("cell", [64, 96])
	if c is Array and (c as Array).size() >= 2:
		return Vector2i(int((c as Array)[0]), int((c as Array)[1]))
	return Vector2i(64, 96)


func _entry_pair(entry: Dictionary, key: String, fallback: Vector2i) -> Vector2i:
	var c: Variant = entry.get(key, [fallback.x, fallback.y])
	if c is Array and (c as Array).size() >= 2:
		return Vector2i(int((c as Array)[0]), int((c as Array)[1]))
	return fallback


func _load_entry(kind: String, role_id: String) -> void:
	var key := kind + ":" + role_id
	if not _entries.has(key):
		return
	_entry_kind = kind
	_entry_id = role_id
	_entry = _entries[key]
	_playing = false
	if _play_btn != null:
		_play_btn.set_pressed_no_signal(false)
		_play_btn.text = "播放"
	_action_index = 0
	_frame = 0
	_role = {"id": role_id, "name": str(_entry.get("name", role_id))}
	if kind == "baked":
		_template = {}
		_manifest = _entry
		_cell = _entry_cell(_entry)
		_anchor = _entry_pair(_entry, "anchor", Vector2i(_cell.x / 2, int(round(float(_cell.y) * 0.9375))))
		_foot_radius = 0
		_actions = (_entry.get("actions", []) as Array).duplicate(true) if _entry.get("actions") is Array else []
		_set_directions(_str_dirs(_entry.get("directions", [])))
		_right_title.text = "成品规格与校验"
		_cmd_btn.disabled = true
		_cmd_btn.tooltip_text = "旧版 2D 模板专用命令（成品汇总模式不需要）"
		_open_dir_btn.text = "打开产物目录"
	else:
		_template = _read_json(str(_entry.get("template_path", "")))
		if _template.is_empty():
			_template = _read_json(plugin_dir.path_join("templates").path_join(str(_entry.get("template", "human_std")) + ".json"))
		_manifest = {}
		_role["template"] = str(_entry.get("template", "human_std"))
		_cell = _entry_cell(_entry)
		_anchor = _entry_pair(_entry, "anchor", Vector2i(32, 90))
		_foot_radius = int(_entry.get("foot_radius", 9))
		_actions = (_entry.get("actions", []) as Array).duplicate(true) if _entry.get("actions") is Array else []
		_set_directions(LEGACY_DIRS)
		_right_title.text = "模板与校验（旧版 2D）"
		_cmd_btn.disabled = false
		_cmd_btn.tooltip_text = "复制旧版 2D 纸片人出图命令"
		_open_dir_btn.text = "打开模板目录"
	# 默认方向：有 down 用 down，否则第一个方向
	if _directions.is_empty():
		_directions = LEGACY_DIRS.duplicate()
	if not _directions.has(_dir):
		_dir = "down" if _directions.has("down") else _directions[0]
	_select_direction_ui()
	_populate_actions()
	_reload_sheet()
	_apply_frame()
	_validate_and_report()


func _str_dirs(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for d in (v as Array):
			var s := str(d)
			if s != "":
				out.append(s)
	return out


func _set_directions(dirs: Array[String]) -> void:
	if dirs.is_empty():
		dirs = LEGACY_DIRS.duplicate()
	_directions = dirs.duplicate()
	_suppress_dir_signal = true
	_dir_opt.clear()
	for d in _directions:
		_dir_opt.add_item(d)
	_suppress_dir_signal = false


func _select_direction_ui() -> void:
	_suppress_dir_signal = true
	for i in range(_dir_opt.item_count):
		if _dir_opt.get_item_text(i) == _dir:
			_dir_opt.select(i)
			break
	_suppress_dir_signal = false


func _on_dir_selected(i: int) -> void:
	if _suppress_dir_signal:
		return
	_dir = _dir_opt.get_item_text(i)
	_frame = 0
	_reload_sheet()
	_apply_frame()


func _populate_actions() -> void:
	_action_list.clear()
	for a in _actions:
		if not (a is Dictionary):
			continue
		var ad: Dictionary = a
		_action_list.add_item("%s（%d 帧 · %d fps%s）" % [
			str(ad.get("label", ad.get("id", "?"))), int(ad.get("frames", 0)), int(ad.get("fps", 0)),
			" · 循环" if bool(ad.get("loop", true)) else ""])
	if _action_list.item_count > 0:
		_action_list.select(0)


## 旧测试/旧调用兼容：按旧模板角色序号切换
func _load_role(index: int) -> void:
	if _legacy_ids.is_empty():
		return
	var i := clampi(index, 0, _legacy_ids.size() - 1)
	select_entry("legacy", _legacy_ids[i])


func _on_action_selected(index: int) -> void:
	_action_index = index
	_frame = 0
	_apply_frame()


func _process(delta: float) -> void:
	if not visible or not _playing or _actions.is_empty():
		return
	if _action_index < 0 or _action_index >= _actions.size():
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
				_play_btn.set_pressed_no_signal(false)
				_play_btn.text = "播放"
		_apply_frame()


# ── 图集加载与动态画布 ────────────────────────────────────────

func _reload_sheet() -> void:
	var path := ""
	if _entry_kind == "baked":
		var roots: Array[String] = []
		for k in ["atlas_root", "build_dir", "asset_dir"]:
			var p := str(_entry.get(k, ""))
			if p != "" and not roots.has(p):
				roots.append(p)
		for root in roots:
			var cand := root.path_join(_dir + ".png")
			if _file_exists(cand):
				path = cand
				break
	else:
		var p1 := "res://build/rig/%s_%s.png" % [_entry_id, _dir]
		var p2 := plugin_dir.path_join("sheets").path_join("%s_%s.png" % [_entry_id, _dir])
		path = p1 if _file_exists(p1) else (p2 if _file_exists(p2) else "")
	_sheet_path = path
	_sheet = _load_png(path) if path != "" else null
	if _sheet != null:
		_atlas = AtlasTexture.new()
		_atlas.atlas = _sheet
		_preview.texture = _atlas
	else:
		_atlas = null
		_preview.texture = null
	_layout_preview()


func _file_exists(path: String) -> bool:
	if path == "":
		return false
	var abs_p := ProjectSettings.globalize_path(path) if (path.begins_with("res://") or path.begins_with("user://")) else path
	return FileAccess.file_exists(abs_p)


## 优先导入资源；工程刚打开、PNG 还没导入时直接 Image 读盘（面板不至于空白）。
func _load_png(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	if _file_exists(path):
		var abs_p := ProjectSettings.globalize_path(path) if (path.begins_with("res://") or path.begins_with("user://")) else path
		var img := Image.new()
		if img.load(abs_p) == OK:
			return ImageTexture.create_from_image(img)
	return null


func _apply_frame() -> void:
	if _actions.is_empty():
		if _frame_label != null:
			_frame_label.text = ""
		_layout_preview()
		_overlay.queue_redraw()
		return
	_action_index = clampi(_action_index, 0, _actions.size() - 1)
	var a: Dictionary = _actions[_action_index]
	var frames := maxi(1, int(a.get("frames", 1)))
	_frame = clampi(_frame, 0, frames - 1)
	if _atlas != null and _cell.x > 0 and _cell.y > 0:
		var row := int(a.get("row", _action_index))
		_atlas.region = Rect2(_frame * _cell.x, row * _cell.y, _cell.x, _cell.y)
	if _frame_label != null:
		_frame_label.text = "%s · %d/%d 帧" % [str(a.get("label", a.get("id", "?"))), _frame + 1, frames]
	_layout_preview()
	_overlay.queue_redraw()


func _on_stage_resized() -> void:
	_layout_preview()


func _compute_scale(box: Vector2) -> float:
	if _fit_mode:
		var aw := maxf(32.0, box.x - 40.0)
		var ah := maxf(32.0, box.y - 56.0)
		var s := minf(aw / float(maxi(_cell.x, 1)), ah / float(maxi(_cell.y, 1)))
		return clampf(s, ZOOM_MIN, FIT_MAX_SCALE)
	return clampf(_manual_zoom, ZOOM_MIN, ZOOM_MAX)


## 动态画布：按当前单格实际尺寸与画布可用空间计算缩放/位置（旧 64×96 默认仍约 4×，高清烘焙自动缩小到可见范围）。
func _layout_preview() -> void:
	if _preview == null or _stage_box == null:
		return
	var box := _stage_box.size
	if box.x < 16.0 or box.y < 16.0:
		box = _stage_box.custom_minimum_size
	_scale = _compute_scale(box)
	var disp := Vector2(float(_cell.x), float(_cell.y)) * _scale
	_preview.size = disp
	_preview.position = Vector2(maxf(16.0, (box.x - disp.x) * 0.5), 28.0)
	if _zoom_label != null:
		_zoom_label.text = "%d%%" % int(round(_scale * 100.0))
	if _overlay != null:
		_overlay.queue_redraw()


func _on_fit_pressed() -> void:
	_fit_mode = true
	_layout_preview()


func _on_zoom_100() -> void:
	_fit_mode = false
	_manual_zoom = 1.0
	_layout_preview()


func _on_zoom_in() -> void:
	_fit_mode = false
	_manual_zoom = clampf(_scale * 1.25, ZOOM_MIN, ZOOM_MAX)
	_layout_preview()


func _on_zoom_out() -> void:
	_fit_mode = false
	_manual_zoom = clampf(_scale / 1.25, ZOOM_MIN, ZOOM_MAX)
	_layout_preview()


## 旧接口名保留
func _center_preview(_box: Control) -> void:
	_layout_preview()


func _draw_guides() -> void:
	if not _show_guides or _atlas == null:
		return
	var base := _preview.position
	var s := _scale
	var w := _cell.x
	var h := _cell.y
	if w <= 0 or h <= 0 or s <= 0.0:
		return
	# 大画布网格按 16px 抽稀，旧 64×96 保持 1px 网格
	var step := 1
	var m := maxi(w, h)
	if m >= 256:
		step = 16
	elif m >= 120:
		step = 8
	var col := Color(1, 1, 1, 0.06)
	var i := 0
	while i <= w:
		_overlay.draw_line(base + Vector2(i * s, 0), base + Vector2(i * s, h * s), col)
		i += step
	var j := 0
	while j <= h:
		_overlay.draw_line(base + Vector2(0, j * s), base + Vector2(w * s, j * s), col)
		j += step
	# 锚点（脚底中心）与脚圈（旧模板有 footRadius；3D 烘焙只画锚点）
	var p := base + Vector2(float(_anchor.x), float(_anchor.y)) * s
	_overlay.draw_line(p + Vector2(-8, 0), p + Vector2(8, 0), Color(1, 0.4, 0.3, 0.9), 2.0)
	_overlay.draw_line(p + Vector2(0, -8), p + Vector2(0, 8), Color(1, 0.4, 0.3, 0.9), 2.0)
	if _foot_radius > 0:
		_overlay.draw_arc(p + Vector2(0, -2 * s), float(_foot_radius) * s, 0, TAU, 48, Color(1, 0.8, 0.3, 0.5), 1.5)


# ── 右栏报告与操作 ────────────────────────────────────────────

func _validate_and_report() -> void:
	var lines: Array[String] = []
	if _entry.is_empty():
		lines.append("尚未选择角色。")
		_report(lines)
		return
	if _entry_kind == "baked":
		lines = _baked_report_lines()
	else:
		lines = _legacy_report_lines()
	_report(lines)


func _baked_report_lines() -> Array[String]:
	var lines: Array[String] = []
	var v: Dictionary = _entry.get("validation", {}) if _entry.get("validation") is Dictionary else {}
	var issues: Array = (v.get("issues", []) as Array).duplicate() if v.get("issues") is Array else []
	var warnings: Array = (v.get("warnings", []) as Array).duplicate() if v.get("warnings") is Array else []
	if _sheet == null:
		issues.append("当前方向图集未载入：%s.png" % _dir)
	var total := 0
	for a in _actions:
		total += int((a as Dictionary).get("frames", 0))
	var src_txt := "%s / %s" % [str(_entry.get("source", "?")), str(_entry.get("motion_mode", "?"))]
	lines.append("角色　%s（%s） · 3D 烘焙成品" % [str(_entry.get("name", _entry_id)), _entry_id])
	lines.append("画布　%d×%d · 锚点 (%d,%d)" % [_cell.x, _cell.y, _anchor.x, _anchor.y])
	lines.append("动作　%d 个 · 每向 %d 帧 · %d 向 %d 帧" % [_actions.size(), total, _directions.size(), total * _directions.size()])
	lines.append("来源　%s · 风格 %s" % [src_txt, str(_entry.get("style", "painted"))])
	lines.append("烘焙　%s" % (str(_entry.get("date", "")) if str(_entry.get("date", "")) != "" else "未记录"))
	var has: Dictionary = _entry.get("has", {}) if _entry.get("has") is Dictionary else {}
	lines.append("产物　manifest %s · frames_meta %s" % [_yn(bool(has.get("manifest", false))), _yn(bool(has.get("frames_meta", false)))])
	lines.append("　　　SpriteFrames %s · 预览场景 %s" % [_yn(bool(has.get("sprite_frames", false))), _yn(bool(has.get("preview_scene", false)))])
	lines.append("精灵表　%s" % ("已载入（%s）" % _sheet_path if _sheet != null else "未找到（%s.png）" % _dir))
	lines.append("")
	if issues.is_empty():
		lines.append("校验通过")
	else:
		lines.append("校验失败 %d 项" % issues.size())
		for e in issues:
			lines.append("  - " + str(e))
	for wn in warnings:
		lines.append("提示：" + str(wn))
	return lines


func _legacy_report_lines() -> Array[String]:
	var errs: Array[String] = []
	var acts: Array = _template.get("actions", []) if _template.get("actions") is Array else []
	if acts.size() < 20:
		errs.append("动作不足 20：%d" % acts.size())
	var total := 0
	for a in acts:
		if not (a is Dictionary):
			continue
		var ad: Dictionary = a
		total += int(ad.get("frames", 0))
		if int(ad.get("frames", 0)) < 2:
			errs.append("%s 帧数 < 2" % str(ad.get("id", "?")))
		if int(ad.get("fps", 0)) <= 0:
			errs.append("%s fps <= 0" % str(ad.get("id", "?")))
		var motion: Dictionary = ad.get("motion", {}) if ad.get("motion") is Dictionary else {}
		for part in motion.keys():
			if motion[part] is Array and (motion[part] as Array).size() != int(ad.get("frames", 0)):
				errs.append("%s.%s 关键帧数与 frames 不一致" % [str(ad.get("id", "?")), str(part)])
	if total * 4 < 200:
		errs.append("四向总帧数不足 200：%d" % (total * 4))
	var lines: Array[String] = []
	lines.append("模板　%s · schema v%d" % [str(_template.get("id", "?")), int(_template.get("schemaVersion", 0))])
	lines.append("角色　%s（%s） · 旧版 2D 模板" % [str(_role.get("name", "?")), str(_role.get("id", "?"))])
	lines.append("画布　%d×%d · 锚点 (%d,%d)" % [_cell.x, _cell.y, _anchor.x, _anchor.y])
	lines.append("动作　%d 个 · 每向 %d 帧 · 四向 %d 帧" % [acts.size(), total, total * 4])
	lines.append("精灵表　%s" % ("已载入" if _sheet != null else "未找到（先跑 rig-gen）"))
	lines.append("")
	if errs.is_empty():
		lines.append("校验通过")
	else:
		lines.append("校验失败 %d 项" % errs.size())
		for e in errs:
			lines.append("  - " + e)
	return lines


func _yn(v: bool) -> String:
	return "✓" if v else "✗"


func _show_empty() -> void:
	_entry_kind = ""
	_entry_id = ""
	_entry = {}
	_actions = []
	_sheet = null
	_atlas = null
	_preview.texture = null
	_action_list.clear()
	_frame_label.text = ""
	_report(["尚未发现可预览的角色成品。", "请到「建模·烘焙」烘焙一个角色，或运行旧版 rig-gen。"])
	_layout_preview()


func _on_open_dir_pressed() -> void:
	var target := "res://addons/character_studio/templates"
	if _entry_kind == "baked":
		target = str(_entry.get("build_dir", ""))
		if target == "" or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(target)):
			target = str(_entry.get("asset_dir", "res://assets/art/character_studio_bake"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target))
	OS.shell_open(ProjectSettings.globalize_path(target))


func _read_json(path: String) -> Dictionary:
	if path == "":
		return {}
	var abs_p := ProjectSettings.globalize_path(path) if (path.begins_with("res://") or path.begins_with("user://")) else path
	if not FileAccess.file_exists(abs_p):
		return {}
	var txt := FileAccess.get_file_as_string(abs_p)
	if txt == "":
		return {}
	var j := JSON.new()
	if j.parse(txt) != OK:
		return {}
	return j.data if j.data is Dictionary else {}


## 右栏报告：逐行 Label 比 RichText 稳（BBCode 在某些主题下会把首两行叠在一起）。
func _report(lines: Array) -> void:
	for c in _info.get_children():
		c.queue_free()
	for i in range(lines.size()):
		var l := Label.new()
		l.text = str(lines[i])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(310, 0)
		l.add_theme_font_size_override("font_size", 12)
		if str(lines[i]).begins_with("校验"):
			l.add_theme_color_override("font_color", Color("#9fc78a") if str(lines[i]).contains("通过") else Color("#e08b7a"))
		elif str(lines[i]).begins_with("提示："):
			l.add_theme_color_override("font_color", Color("#e6c47a"))
		_info.add_child(l)


# ── 供离线测试/截图调用 ──────────────────────────────────────

func get_view_spec() -> Dictionary:
	return {
		"kind": _entry_kind,
		"id": _entry_id,
		"name": str(_entry.get("name", "")),
		"cell": [_cell.x, _cell.y],
		"anchor": [_anchor.x, _anchor.y],
		"directions": _directions,
		"actions": _actions.duplicate(true),
		"sheet_loaded": _sheet != null,
		"sheet_path": _sheet_path,
		"scale": _scale,
		"preview_size": [_preview.size.x, _preview.size.y] if _preview != null else [0, 0],
		"fit_mode": _fit_mode,
		"baked_ids": _baked_ids.duplicate(),
		"legacy_ids": _legacy_ids.duplicate(),
	}


func get_tree_texts() -> Array[String]:
	var out: Array[String] = []
	var root_item := _dir_tree.get_root()
	if root_item == null:
		return out
	var folder := root_item.get_first_child()
	while folder != null:
		out.append(folder.get_text(0))
		var ch := folder.get_first_child()
		while ch != null:
			out.append(ch.get_text(0))
			ch = ch.get_next()
		folder = folder.get_next()
	return out