@tool
extends Control
class_name CsVector3DPanel
## CharacterStudio v2.6 · 矢量设定子页（vector_panel.gd）
## 流程：① 新建人物/物件并生成空白四格 SVG 模板（外部矢量软件作画）→ 导入 SVG 检查
##       → ② 一键导出 3D 输入图（PNG，白底/统一比例/去辅助线）
##       → ③ 导入外部 GLB 或用本地模拟器图生 3D → ④ 对照检查并接回 3D→2D 烘焙。

signal status_message(text: String, is_error: bool)
signal assets_changed()
signal request_open_bake(model_path: String)
signal request_open_ai(context: Dictionary)

const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const VectorStore := preload("res://addons/character_studio/vector3d/vector_store.gd")
const VectorTemplate := preload("res://addons/character_studio/vector3d/vector_template.gd")
const VectorCheck := preload("res://addons/character_studio/vector3d/vector_check.gd")
const ViewExporter := preload("res://addons/character_studio/vector3d/view_exporter.gd")
const ModelViewScript := preload("res://addons/character_studio/vector3d/vector_model_view.gd")
const AiBridgeScript := preload("res://addons/character_studio/ai/ai_bridge.gd")
const UiKit := preload("res://addons/character_studio/ui/cs_ui_kit.gd")

const PREVIEW_TABS: Array[String] = ["sheet", "front", "side", "back", "top", "model"]
const PREVIEW_LABELS := {"sheet": "设定稿", "front": "正面", "side": "侧面", "back": "背面", "top": "顶面", "model": "3D 模型"}

var store: RefCounted
var bridge: RefCounted
var current_asset_id := ""
var _assets: Array = []
var _preview_tab := "sheet"
var _built := false
var _fd: FileDialog
var _fd_target := ""

# 控件
var _asset_opt: OptionButton
var _name_edit: LineEdit
var _btn_rename: Button
var _btn_delete: Button
var _confirm_del: ConfirmationDialog
var _asset_meta: Label
var _svg_state: Label
var _export_state: Label
var _model_state: Label
var _chain_label: Label
var _summary_label: Label
var _btn_template: Button
var _btn_import_svg: Button
var _btn_export: Button
var _btn_import_glb: Button
var _btn_ai3d: Button
var _btn_ai_window: Button
var _btn_next_bake: Button
var _btn_open_dir: Button
var _preview_buttons: Dictionary = {}
var _preview_img: TextureRect
var _model_view: SubViewportContainer
var _empty_label: Label
var _preview_title: Label
var _last_ai_task_id := ""
var _ai3d_running := false
var _last_import_failed_asset_id := ""
var _last_import_errors: Array = []
var _last_import_preserved := false
var _last_import_preserved_exports := false


func _init() -> void:
	store = VectorStore.new()
	bridge = AiBridgeScript.new()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_ensure_built()
	_refresh_assets()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# 页头
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	root.add_child(head)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	head.add_child(title_box)
	title_box.add_child(UiKit.make_label("矢量设定（可选） · 矢量稿 → 3D 输入图 → 模型", 17, UiKit.C_GOLD))
	title_box.add_child(UiKit.make_hint("这是可选的前置步骤：有干净的四格矢量稿更好，没有也能直接用「3D 建模」或「3D→2D 烘焙」。想用就按下面走：新建/导入 SVG → 检查通过 → 导出 3D 输入图（PNG）→ 导入 GLB 或用本地模拟器图生 3D → 回检并接回 3D→2D 烘焙。矢量稿不是最终美术成品，越干净越好。", 12))
	var chip := UiKit.make_chip("可选 · 矢量 → 3D", "info")
	chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(chip)

	var body := HBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	root.add_child(body)

	# 左列：四步操作
	var left_scroll := ScrollContainer.new()
	left_scroll.custom_minimum_size = Vector2(368, 0)
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	left_scroll.add_child(left)

	# 资产卡
	var c_asset := _add_card(left, "资产", "")
	var asset_row := HBoxContainer.new()
	asset_row.add_theme_constant_override("separation", 5)
	c_asset.add_child(asset_row)
	_asset_opt = OptionButton.new()
	_asset_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_asset_opt.custom_minimum_size = Vector2(0, 30)
	_asset_opt.fit_to_longest_item = false
	_asset_opt.clip_text = true
	_asset_opt.tooltip_text = "当前矢量设定资产（人物或物件）；每个资产一个独立目录，含 SVG、输入图、GLB 和 manifest.json"
	_asset_opt.item_selected.connect(_on_asset_selected)
	asset_row.add_child(_asset_opt)
	var btn_new_char := UiKit.make_btn("＋人物", 30)
	btn_new_char.custom_minimum_size = Vector2(62, 30)
	btn_new_char.tooltip_text = "新建一个人物资产：自动生成空白四格模板（正/侧/背必画，顶面可选），默认目标 3D→2D 行走图"
	btn_new_char.pressed.connect(func(): programmatic_new_asset("character"))
	asset_row.add_child(btn_new_char)
	var btn_new_obj := UiKit.make_btn("＋物件", 30)
	btn_new_obj.custom_minimum_size = Vector2(62, 30)
	btn_new_obj.tooltip_text = "新建一个物件资产：自动生成空白四格模板（正/侧/顶必画，背面可选），默认目标真 3D 模型"
	btn_new_obj.pressed.connect(func(): programmatic_new_asset("object"))
	asset_row.add_child(btn_new_obj)
	var manage_row := HBoxContainer.new()
	manage_row.add_theme_constant_override("separation", 5)
	c_asset.add_child(manage_row)
	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.custom_minimum_size = Vector2(0, 28)
	_name_edit.placeholder_text = "资产名称（可改名）"
	_name_edit.tooltip_text = "给当前资产起一个好记的名字；只改显示名，资产目录 id 不变"
	_name_edit.text_submitted.connect(func(_t: String): programmatic_rename_asset(_name_edit.text))
	manage_row.add_child(_name_edit)
	_btn_rename = UiKit.make_btn("改名", 28)
	_btn_rename.custom_minimum_size = Vector2(52, 28)
	_btn_rename.tooltip_text = "保存当前资产的新名称（最多 40 个字）"
	_btn_rename.pressed.connect(func(): programmatic_rename_asset(_name_edit.text))
	manage_row.add_child(_btn_rename)
	_btn_delete = UiKit.make_btn("删除", 28)
	_btn_delete.custom_minimum_size = Vector2(52, 28)
	_btn_delete.tooltip_text = "删除当前资产（会二次确认）：只删这个资产的 SVG / 输入图 / 模型，不影响其它资产"
	_btn_delete.pressed.connect(_on_delete_pressed)
	manage_row.add_child(_btn_delete)
	_asset_meta = UiKit.make_hint("还没有资产：先点【＋人物】或【＋物件】。", 11)
	c_asset.add_child(_asset_meta)

	# ① 矢量稿
	var c_svg := _add_card(left, "① 矢量设定稿（SVG）", "插件发模板 → 用 Inkscape / Figma / Illustrator 作画 → 导回插件检查（插件预览不显示 SVG 内文字，打开模板文件能看到说明）。")
	var svg_row := HBoxContainer.new()
	svg_row.add_theme_constant_override("separation", 5)
	c_svg.add_child(svg_row)
	_btn_template = UiKit.make_btn("生成空白模板", 30)
	_btn_template.tooltip_text = "在 source/ 写入 1600×800 标准四格模板（已有 sheet.svg 时不会覆盖画稿，只另存 blank_template.svg）"
	_btn_template.pressed.connect(func(): programmatic_install_template())
	svg_row.add_child(_btn_template)
	_btn_import_svg = UiKit.make_btn("导入我的 SVG", 30)
	_btn_import_svg.tooltip_text = "导入完成后由插件检查：画布 1600×800、四格 view_* 分组、必画视角非空、不能嵌位图、文字必须转曲"
	_btn_import_svg.pressed.connect(_on_import_svg_pressed)
	svg_row.add_child(_btn_import_svg)
	_svg_state = UiKit.make_hint("尚未选择资产。", 11)
	c_svg.add_child(_svg_state)

	# ② 导出输入图
	var c_exp := _add_card(left, "② 3D 输入图（PNG）", "人物导出正/侧/背；物件导出正/侧/顶。自动隐藏 guide 辅助线，统一白底、统一比例、每格 800×1600。")
	_btn_export = UiKit.make_primary_btn("检查并导出 3D 输入图", 32)
	_btn_export.tooltip_text = "重新检查 SVG，然后按四格裁出各视角 PNG 到 views/，并生成 clean_sheet.png 与 manifest 清单"
	_btn_export.pressed.connect(func(): programmatic_export_views())
	c_exp.add_child(_btn_export)
	_export_state = UiKit.make_hint("尚未导出。", 11)
	c_exp.add_child(_export_state)

	# ③ 3D 模型
	var c_model := _add_card(left, "③ 3D 模型（GLB）", "三条路：① 导入外部图生 3D 工具出的 GLB；② 本地模拟器生成占位方块跑通流程（不联网）；③ 在 AI 窗口提交（带入 3D 输入图，完成后模型自动登记回本资产）。真实厂商图生 3D 需另接适配器。")
	_btn_import_glb = UiKit.make_btn("导入外部 GLB 模型", 30)
	_btn_import_glb.tooltip_text = "选择外部图生 3D 工具导出的 .glb 文件；插件真正解析校验后复制到 model/model.glb 并做 3D 预览与来源记录"
	_btn_import_glb.pressed.connect(_on_import_glb_pressed)
	c_model.add_child(_btn_import_glb)
	_btn_ai3d = UiKit.make_btn("AI 图生 3D（本地模拟器）", 30)
	_btn_ai3d.tooltip_text = "固定使用本地模拟器：把已导出的 3D 输入图交给 image_to_3d 任务，产出占位方块 GLB 并标明 simulated=true。不联网、不花钱；真实厂商图生 3D 需另行接入适配器。"
	_btn_ai3d.pressed.connect(_on_ai3d_pressed)
	c_model.add_child(_btn_ai3d)
	_btn_ai_window = UiKit.make_btn("在 AI 窗口生成 3D…（可选）", 28)
	_btn_ai_window.tooltip_text = "打开 AI 通用窗口并带入当前资产的 3D 输入图：可查看任务历史、切换服务商（当前 image_to_3d 仅本地模拟器支持）；任务完成后模型会自动登记回本资产"
	_btn_ai_window.pressed.connect(_on_ai_window_pressed)
	c_model.add_child(_btn_ai_window)
	_model_state = UiKit.make_hint("尚未导入模型。", 11)
	c_model.add_child(_model_state)

	# 下一步
	var c_next := _add_card(left, "④ 回检与下一步", "")
	_btn_next_bake = UiKit.make_btn("带这个模型去 3D→2D 烘焙 →", 30)
	_btn_next_bake.tooltip_text = "跳回本工坊的「3D→2D 烘焙」子页；模型清单里会保留矢量来源路径，可继续走现有角色绑定/烘焙流程"
	_btn_next_bake.pressed.connect(_on_next_bake_pressed)
	c_next.add_child(_btn_next_bake)
	_btn_open_dir = UiKit.make_btn("打开资产输出目录", 28)
	_btn_open_dir.tooltip_text = "在文件管理器打开 build/stage_studio/vector3d/<asset_id>/（source / views / model / manifest.json）"
	_btn_open_dir.pressed.connect(_on_open_dir_pressed)
	c_next.add_child(_btn_open_dir)
	_chain_label = UiKit.make_hint("来源链：尚无资产", 11)
	c_next.add_child(_chain_label)

	# 右列：预览
	var right_panel := UiKit.make_panel(UiKit.C_PANEL2, UiKit.C_BORDER, 10, 8.0)
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right_panel)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 5)
	right_panel.add_child(right)

	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 4)
	right.add_child(tool_row)
	tool_row.add_child(UiKit.make_label("预览", 12, UiKit.C_MUTED))
	var pgroup := ButtonGroup.new()
	for tab in PREVIEW_TABS:
		var pb := UiKit.make_toggle_btn(str(PREVIEW_LABELS[tab]), 28)
		pb.toggle_mode = true
		pb.button_group = pgroup
		pb.custom_minimum_size = Vector2(64, 28)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.tooltip_text = "切换到「%s」预览" % str(PREVIEW_LABELS[tab])
		pb.pressed.connect(_on_preview_tab_pressed.bind(tab))
		tool_row.add_child(pb)
		_preview_buttons[tab] = pb
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tool_row.add_child(sp)
	_preview_title = UiKit.make_hint("", 11)
	_preview_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_preview_title.clip_text = true
	_preview_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	right.add_child(_preview_title)

	var slot_panel := PanelContainer.new()
	slot_panel.add_theme_stylebox_override("panel", UiKit.sb(UiKit.C_INPUT, UiKit.C_BORDER_SOFT, 8, 4.0, 4.0))
	slot_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(slot_panel)
	var stage := Control.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	slot_panel.add_child(stage)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	stage.add_child(margin)
	_preview_img = TextureRect.new()
	_preview_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_img.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_preview_img)
	_model_view = ModelViewScript.new()
	_model_view.visible = false
	_model_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_model_view)
	_empty_label = UiKit.make_label("先新建一个人物或物件资产，左边会生成空白四格 SVG 模板。", 14, UiKit.C_MUTED, true)
	_empty_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_empty_label)

	_summary_label = UiKit.make_hint("还没有资产。", 11)
	right.add_child(_summary_label)

	_fd = FileDialog.new()
	_fd.title = "选择文件"
	_fd.access = FileDialog.ACCESS_FILESYSTEM
	_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_fd.size = Vector2i(760, 520)
	_fd.visible = false
	_fd.file_selected.connect(_on_fd_file_selected)
	add_child(_fd)

	_confirm_del = ConfirmationDialog.new()
	_confirm_del.title = "删除矢量资产"
	_confirm_del.ok_button_text = "确认删除"
	_confirm_del.cancel_button_text = "取消"
	_confirm_del.confirmed.connect(_on_delete_confirmed)
	add_child(_confirm_del)

	_refresh_ui()


func _add_card(parent: Control, title: String, hint: String = "") -> VBoxContainer:
	var card := UiKit.make_card(UiKit.C_PANEL2, UiKit.C_BORDER, 8, 8.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	v.add_child(UiKit.make_section(title, 13))
	if hint != "":
		v.add_child(UiKit.make_hint(hint, 11))
	return v


# ── 资产列表与选择 ─────────────────────────────────────────────

func _refresh_assets(select_id: String = "") -> void:
	_ensure_built()
	_assets = store.list_assets()
	_asset_opt.clear()
	var idx_sel := -1
	for i in range(_assets.size()):
		var m: Dictionary = _assets[i]
		var aid := str(m.get("asset_id", ""))
		var at := "人物" if str(m.get("asset_type", "")) == "character" else "物件"
		var mark := ""
		if bool(m.get("export_ok", false)):
			mark += " · 已出图"
		if str((m.get("model", {}) as Dictionary).get("path", "")) != "":
			mark += " · 有模型"
		_asset_opt.add_item("%s（%s）%s" % [str(m.get("name", aid)), at, mark])
		_asset_opt.set_item_metadata(i, aid)
		if aid == select_id:
			idx_sel = i
	if idx_sel < 0 and _assets.size() > 0:
		var want := current_asset_id if current_asset_id != "" else select_id
		for i in range(_assets.size()):
			if str(_asset_opt.get_item_metadata(i)) == want:
				idx_sel = i
				break
	if idx_sel < 0 and _assets.size() > 0:
		idx_sel = 0
	if idx_sel >= 0:
		_asset_opt.select(idx_sel)
		current_asset_id = str(_asset_opt.get_item_metadata(idx_sel))
	else:
		current_asset_id = ""
	_refresh_ui()
	_refresh_preview()


func _clear_import_error() -> void:
	_last_import_failed_asset_id = ""
	_last_import_errors = []
	_last_import_preserved = false
	_last_import_preserved_exports = false


func _on_asset_selected(idx: int) -> void:
	if idx < 0 or idx >= _asset_opt.item_count:
		return
	current_asset_id = str(_asset_opt.get_item_metadata(idx))
	_clear_import_error()
	_preview_tab = "sheet"
	_refresh_ui()
	_refresh_preview()


func _current_asset() -> Dictionary:
	if current_asset_id == "":
		return {}
	return store.load_asset(current_asset_id)


# ── 操作：新建 / 模板 / 导入 / 导出 / 模型 ─────────────────────

func programmatic_new_asset(asset_type: String = "character", p_name: String = "", p_target: String = "", p_source: Dictionary = {}, forced_id: String = "") -> Dictionary:
	_ensure_built()
	var r: Dictionary = store.create_asset(asset_type, p_name, p_target, p_source, forced_id)
	if not bool(r.get("ok", false)):
		_set_status(str(r.get("error", "新建资产失败")), true)
		return r
	_clear_import_error()
	var aid := str(r.get("asset_id", ""))
	var at := str((r.get("asset", {}) as Dictionary).get("asset_type", asset_type))
	store.write_template(aid, false)
	var entry_label := "新建资产"
	var src: Dictionary = (r.get("asset", {}) as Dictionary).get("source", {})
	if str(src.get("kind", "")) == "prompt_card" and str(src.get("card_id", "")) != "":
		entry_label = "提示词卡《%s》" % str(src.get("card_title", src.get("card_id", "")))
	store.append_chain(aid, {"kind": "asset", "label": entry_label})
	current_asset_id = aid
	_preview_tab = "sheet"
	_refresh_assets(aid)
	_set_status("已新建%s资产《%s》（%s）：空白四格模板已生成。下一步：到 source/sheet.svg 作画，再点【导入我的 SVG】。" % ["人物" if at == "character" else "物件", str((r.get("asset", {}) as Dictionary).get("name", aid)), aid], false)
	assets_changed.emit()
	return {"ok": true, "asset_id": aid, "asset": store.load_asset(aid), "template_path": store.svg_path(aid)}


func programmatic_select_asset(asset_id: String) -> Dictionary:
	_ensure_built()
	for i in range(_asset_opt.item_count):
		if str(_asset_opt.get_item_metadata(i)) == asset_id:
			_asset_opt.select(i)
			current_asset_id = asset_id
			_clear_import_error()
			_preview_tab = "sheet"
			_refresh_ui()
			_refresh_preview()
			return {"ok": true, "asset_id": asset_id, "asset": _current_asset()}
	return {"ok": false, "error": "找不到资产：%s" % asset_id}


func programmatic_rename_asset(new_name: String) -> Dictionary:
	if current_asset_id == "":
		return {"ok": false, "error": "请先选择或新建资产"}
	var aid := current_asset_id
	var old_name := str(_current_asset().get("name", aid))
	var r: Dictionary = store.rename_asset(aid, new_name)
	if not bool(r.get("ok", false)):
		_set_status("改名失败：%s" % str(r.get("error", "未知错误")), true)
		return r
	if _name_edit != null and _name_edit.has_focus():
		_name_edit.release_focus()
	_refresh_assets(aid)
	if bool(r.get("unchanged", false)):
		_set_status("资产名称没有变化：《%s》" % str(r.get("name", "")), false)
	else:
		_set_status("已把资产《%s》改名为《%s》（目录 id 仍是 %s，路径不受影响）" % [old_name, str(r.get("name", "")), aid], false)
	assets_changed.emit()
	return r


func programmatic_delete_asset(asset_id: String) -> Dictionary:
	if asset_id == "":
		return {"ok": false, "error": "没有可删除的资产"}
	var m: Dictionary = store.load_asset(asset_id)
	if m.is_empty():
		return {"ok": false, "error": "找不到资产：%s" % asset_id}
	var nm := str(m.get("name", asset_id))
	var was_current := asset_id == current_asset_id
	var removed: bool = store.remove_asset(asset_id)
	if not removed:
		_set_status("删除资产失败：%s（文件可能被占用，请关闭预览后重试）" % asset_id, true)
		return {"ok": false, "error": "删除失败：%s" % asset_id}
	if was_current:
		current_asset_id = ""
		_preview_tab = "sheet"
	_clear_import_error()
	_refresh_assets("")
	if was_current:
		_set_status("已删除矢量资产《%s》（%s）；其余资产未受影响。" % [nm, asset_id], false)
	assets_changed.emit()
	return {"ok": true, "asset_id": asset_id, "name": nm, "was_current": was_current}


func _on_delete_pressed() -> void:
	var asset := _current_asset()
	if asset.is_empty():
		_set_status("请先选择要删除的资产", true)
		return
	_confirm_del.dialog_text = "确定删除矢量资产《%s》（%s）吗？\n\n会删除它的 SVG、导出的输入图和模型，不能恢复；其它资产不受影响。" % [str(asset.get("name", current_asset_id)), current_asset_id]
	_confirm_del.popup_centered(Vector2i(420, 150))


func _on_delete_confirmed() -> void:
	if current_asset_id != "":
		programmatic_delete_asset(current_asset_id)


func programmatic_install_template(overwrite: bool = false) -> Dictionary:
	if current_asset_id == "":
		return {"ok": false, "error": "请先选择或新建资产"}
	var r: Dictionary = store.write_template(current_asset_id, overwrite)
	if bool(r.get("ok", false)) and bool(r.get("created", false)):
		_clear_import_error()
		store.append_chain(current_asset_id, {"kind": "template", "label": "空白模板"})
		_preview_tab = "sheet"
		_refresh_assets(current_asset_id)
		_set_status(str(r.get("message", "已生成空白模板")), false)
		assets_changed.emit()
	else:
		_set_status(str(r.get("message", r.get("error", "模板生成失败"))), not bool(r.get("ok", false)))
	return r


func programmatic_import_svg(src_path: String) -> Dictionary:
	if current_asset_id == "":
		return {"ok": false, "error": "请先选择或新建资产"}
	var aid := current_asset_id
	var r: Dictionary = store.import_svg(aid, src_path)
	var ok := bool(r.get("ok", false))
	if ok:
		_clear_import_error()
		store.append_chain(aid, {"kind": "vector_sheet", "label": "矢量设定稿"})
		_preview_tab = "sheet"
		_set_status("SVG 检查通过：%s。下一步：点【检查并导出 3D 输入图】。" % str(r.get("summary", "")), false)
	else:
		_last_import_failed_asset_id = aid
		_last_import_errors = (r.get("errors", []) as Array).duplicate()
		_last_import_preserved = bool(r.get("preserved", false))
		_last_import_preserved_exports = bool(r.get("preserved_exports", false))
		_set_status("SVG 没通过：%s（本次未覆盖原文件）" % str(r.get("error", r.get("summary", "检查失败"))), true)
	_refresh_assets(aid)
	_emit_check_detail(r)
	assets_changed.emit()
	return r


func _emit_check_detail(r: Dictionary) -> void:
	var errs: Array = r.get("errors", [])
	for i in range(mini(errs.size(), 3)):
		_set_status("检查问题 %d：%s" % [i + 1, str(errs[i])], true)


func programmatic_export_views(scale: float = 2.0) -> Dictionary:
	if current_asset_id == "":
		return {"ok": false, "error": "请先选择或新建资产"}
	var asset := _current_asset()
	if asset.is_empty():
		return {"ok": false, "error": "找不到当前资产"}
	var svg_res: String = str(store.svg_path(current_asset_id))
	var abs_svg := CsPaths.abs_path(svg_res)
	if not FileAccess.file_exists(abs_svg):
		var e := "还没有设定稿：请先生成模板并作画导入，或直接导入 SVG。"
		_set_status(e, true)
		return {"ok": false, "error": e}
	var txt := FileAccess.get_file_as_string(abs_svg)
	var res: Dictionary = ViewExporter.export_views(txt, str(asset.get("asset_type", "character")), store.views_dir(current_asset_id), {"scale": scale})
	if bool(res.get("ok", false)):
		_clear_import_error()
		store.record_export(current_asset_id, res)
		var written: Array = res.get("written", [])
		store.append_chain(current_asset_id, {"kind": "input_views", "label": "3D 输入图（%d 张）" % written.size()})
		_preview_tab = "front"
		_set_status(str(res.get("summary", "已导出 3D 输入图")), false)
	else:
		_set_status("导出失败：%s" % str(res.get("error", "未知错误")), true)
	_refresh_assets(current_asset_id)
	assets_changed.emit()
	return res


func _model_source_label(info: Dictionary) -> String:
	var src_kind := str(info.get("source", "manual_import"))
	if src_kind == "ai_mock":
		return "AI 图生 3D（本地模拟占位）"
	if src_kind == "ai_provider":
		return "AI 图生 3D（%s）" % str(info.get("provider", ""))
	return "手动导入 GLB"


func programmatic_import_model(glb_path: String, info: Dictionary = {}) -> Dictionary:
	if current_asset_id == "":
		return {"ok": false, "error": "请先选择或新建资产"}
	return _register_model_for_asset(current_asset_id, glb_path, info, true, true)


## 把一个 GLB 登记到指定矢量资产（复制到 model/model.glb、记来源链、刷新列表和 3D 预览）。
func _register_model_for_asset(asset_id: String, glb_path: String, info: Dictionary, select_asset: bool = true, announce: bool = true) -> Dictionary:
	var r: Dictionary = store.register_model(asset_id, glb_path, info)
	if not bool(r.get("ok", false)):
		if announce:
			_set_status("导入 3D 模型失败：%s" % str(r.get("error", "未知错误")), true)
		return r
	var label := _model_source_label(info)
	store.append_chain(asset_id, {"kind": "model", "label": label})
	var load_res: Dictionary = _model_view.call("load_glb", CsPaths.abs_path(str(r.get("path", ""))))
	if select_asset:
		current_asset_id = asset_id
		_preview_tab = "model"
	_refresh_assets(asset_id if select_asset else current_asset_id)
	if announce:
		if not bool(load_res.get("ok", false)):
			_set_status("模型已保存，但预览失败：%s" % str(load_res.get("error", "")), true)
		else:
			_set_status("已导入 3D 模型：%s（%d 字节，来源：%s）。下一步：看 3D 模型预览，确认轮廓后点【带这个模型去 3D→2D 烘焙】或复制路径给外部流程。" % [str(r.get("path", "")), int(r.get("bytes", 0)), label], false)
	assets_changed.emit()
	return r


## 通用 3D 回填钩子（由主壳注入 AI 窗口）：把 AI 窗口产出的 GLB 自动登记回上下文里的矢量资产。
func backfill_vector_model(context: Dictionary, result: Dictionary, task_id: String = "") -> Dictionary:
	if str(context.get("source", "")) != "vector3d":
		return {"ok": false, "skipped": true, "error": "任务上下文不是矢量设定资产"}
	var aid := str(context.get("asset_id", ""))
	if aid == "":
		return {"ok": false, "error": "任务上下文没有 asset_id"}
	var existing: Dictionary = store.load_asset(aid)
	if existing.is_empty():
		return {"ok": false, "error": "矢量资产 %s 不存在（可能已被删除）" % aid}
	var mp := str(result.get("model_path", "")).strip_edges()
	if mp == "":
		return {"ok": false, "error": "AI 结果没有 model_path"}
	var is_mock := bool(result.get("simulated", false)) or str(result.get("provider", "")) == "mock"
	var info := {
		"source": "ai_mock" if is_mock else "ai_provider",
		"simulated": bool(result.get("simulated", false)),
		"task_id": task_id if task_id != "" else str(result.get("task_id", "")),
		"provider": str(result.get("provider", "")),
		"model": str(result.get("model", "")),
	}
	var reg := _register_model_for_asset(aid, mp, info, true, false)
	if not bool(reg.get("ok", false)):
		return {"ok": false, "asset_id": aid, "error": str(reg.get("error", "登记失败"))}
	_last_ai_task_id = str(info["task_id"])
	var asset_name := str(existing.get("name", aid))
	return {"ok": true, "asset_id": aid, "asset_name": asset_name, "path": str(reg.get("path", "")), "message": "已登记到矢量资产《%s》（%s）" % [asset_name, aid]}


func _export_refs_for_asset(asset: Dictionary) -> Array:
	var refs: Array = []
	var exports: Dictionary = asset.get("exports", {})
	for v in ["front", "side", "back", "top"]:
		var p := str(exports.get(v, ""))
		if p != "" and FileAccess.file_exists(CsPaths.abs_path(p)):
			refs.append(p)
	return refs


## 组装交给 AI 通用窗口的 image_to_3d 上下文（真实入口：按钮【在 AI 窗口生成 3D…】调用）。
func programmatic_build_ai_context() -> Dictionary:
	if current_asset_id == "":
		return {"ok": false, "error": "请先选择或新建资产"}
	var asset := _current_asset()
	var refs := _export_refs_for_asset(asset)
	if refs.is_empty():
		return {"ok": false, "error": "还没有 3D 输入图：请先点【检查并导出 3D 输入图】，再点【在 AI 窗口生成 3D…】。"}
	var aid := current_asset_id
	var aname := str(asset.get("name", aid))
	return {"ok": true, "context": {
		"task_type": "image_to_3d",
		"prompt": "%s · 图生 3D" % aname,
		"reference_images": refs,
		"target": str(asset.get("target", "model")),
		"asset_id": aid,
		"source": "vector3d",
		"asset_name": aname,
	}}


func _on_ai_window_pressed() -> void:
	var built: Dictionary = programmatic_build_ai_context()
	if not bool(built.get("ok", false)):
		_set_status(str(built.get("error", "无法打开 AI 窗口")), true)
		return
	var ctx: Dictionary = built.get("context", {})
	request_open_ai.emit(ctx)
	_set_status("已把当前资产的 %d 张 3D 输入图带入 AI 通用窗口：提交 image_to_3d 后，模型会自动登记回《%s》。" % [(ctx.get("reference_images", []) as Array).size(), str(ctx.get("asset_name", current_asset_id))], false)


## 用已导出的 3D 输入图跑 AI 图生 3D（B1 调用层）。第一版仅本地模拟器支持；返回协程结果。
## provider_override 留空时默认用 mock（不联网），不会误用 AI 窗口里已保存的其它服务商。
func programmatic_run_ai_3d(provider_override: String = "", wait_sec: float = 8.0) -> Dictionary:
	if _ai3d_running:
		return {"ok": false, "error": "已有图生 3D 任务正在运行，请稍候完成后再试。"}
	if current_asset_id == "":
		return {"ok": false, "error": "请先选择或新建资产"}
	var asset := _current_asset()
	var refs := _export_refs_for_asset(asset)
	if refs.is_empty():
		var e := "还没有 3D 输入图：请先点【检查并导出 3D 输入图】，再点【AI 图生 3D】。"
		_set_status(e, true)
		return {"ok": false, "error": e}
	var aid := current_asset_id
	var req: Dictionary = bridge.make_request("image_to_3d", str(asset.get("name", aid)), "", refs, {"target": str(asset.get("target", "model")), "asset_id": aid}, {"source": "vector3d", "asset_id": aid, "asset_name": str(asset.get("name", aid))})
	var provider := provider_override.strip_edges()
	if provider == "":
		provider = "mock"
	req["provider"] = provider
	if provider == "mock":
		req["model"] = "mock-3d-v1"
	_ai3d_running = true
	_refresh_ui()
	var sub: Dictionary = bridge.submit(req, self)
	if not bool(sub.get("ok", false)):
		_ai3d_running = false
		_refresh_ui()
		_set_status("提交图生 3D 失败：%s" % str(sub.get("error", "未知错误")), true)
		return sub
	var tid := str(sub.get("task_id", ""))
	_last_ai_task_id = tid
	_set_status("图生 3D 任务 %s 已提交（%s）：正在生成占位模型…" % [tid, bridge.display_name(provider)], false)
	var t0 := Time.get_ticks_msec()
	var task: Dictionary = {}
	while Time.get_ticks_msec() - t0 < int(wait_sec * 1000.0):
		task = bridge.get_task(tid)
		var st := str(task.get("state", ""))
		if st in ["succeeded", "failed", "cancelled"]:
			break
		if not is_inside_tree() or get_tree() == null:
			break
		await get_tree().create_timer(0.05).timeout
	task = bridge.get_task(tid)
	var state := str(task.get("state", ""))
	if state != "succeeded":
		_ai3d_running = false
		_refresh_ui()
		var emsg := str((task.get("error", {}) as Dictionary).get("message", ""))
		if emsg == "":
			emsg = "任务状态：%s（可稍后重试）" % str(task.get("state_label", state))
		_set_status("图生 3D 未完成：%s" % emsg, true)
		return {"ok": false, "task_id": tid, "state": state, "error": emsg, "task": task}
	var result: Dictionary = task.get("result", {})
	var model_path := str(result.get("model_path", ""))
	if model_path == "":
		_ai3d_running = false
		_refresh_ui()
		var e2 := "任务完成但没有返回模型文件路径。"
		_set_status("图生 3D 失败：%s" % e2, true)
		return {"ok": false, "task_id": tid, "state": state, "error": e2}
	var simulated := bool(result.get("simulated", false))
	var is_mock := simulated or str(task.get("provider", "")) == "mock"
	_ai3d_running = false
	var imp: Dictionary = programmatic_import_model(model_path, {
		"source": "ai_mock" if is_mock else "ai_provider",
		"simulated": simulated,
		"task_id": tid,
		"provider": str(task.get("provider", "")),
		"model": str(task.get("model", "")),
	})
	return {"ok": bool(imp.get("ok", false)), "task_id": tid, "state": state, "result": result, "model": imp, "simulated": simulated}


func _on_ai3d_pressed() -> void:
	if _ai3d_running:
		return
	await programmatic_run_ai_3d("mock", 12.0)


func _on_import_svg_pressed() -> void:
	if current_asset_id == "":
		_set_status("请先新建或选择资产", true)
		return
	_fd_target = "svg"
	_fd.title = "选择矢量设定稿 SVG（1600×800 模板画布）"
	_fd.filters = PackedStringArray(["*.svg ; SVG 矢量设定稿"])
	_fd.popup_centered_ratio(0.55)


func _on_import_glb_pressed() -> void:
	if current_asset_id == "":
		_set_status("请先新建或选择资产", true)
		return
	_fd_target = "glb"
	_fd.title = "选择 3D 模型 GLB（外部图生 3D 结果）"
	_fd.filters = PackedStringArray(["*.glb ; GLB 3D 模型"])
	_fd.popup_centered_ratio(0.55)


func _on_fd_file_selected(path: String) -> void:
	if _fd_target == "svg":
		programmatic_import_svg(path)
	elif _fd_target == "glb":
		programmatic_import_model(path, {"source": "manual_import", "simulated": false})


func _on_next_bake_pressed() -> void:
	var asset := _current_asset()
	var mp := str((asset.get("model", {}) as Dictionary).get("path", ""))
	if mp == "":
		_set_status("还没有 3D 模型：先导入 GLB 或跑一次模拟图生 3D。", true)
		return
	_set_status("已把模型路径带给 3D→2D 烘焙页：%s" % mp, false)
	request_open_bake.emit(mp)


func _on_open_dir_pressed() -> void:
	if current_asset_id == "":
		return
	var abs_dir := CsPaths.abs_path(store.asset_dir(current_asset_id))
	DirAccess.make_dir_recursive_absolute(abs_dir)
	OS.shell_open(abs_dir)


# ── 预览与状态刷新 ─────────────────────────────────────────────

func _on_preview_tab_pressed(tab: String) -> void:
	_preview_tab = tab
	_refresh_preview()


func _refresh_ui() -> void:
	if not _built:
		return
	var asset := _current_asset()
	var has_asset := not asset.is_empty()
	for b in [_btn_template, _btn_import_svg, _btn_import_glb, _btn_open_dir]:
		b.disabled = not has_asset
	if _btn_rename != null:
		_btn_rename.disabled = not has_asset
	if _btn_delete != null:
		_btn_delete.disabled = not has_asset
	if _name_edit != null:
		_name_edit.editable = has_asset
	if not has_asset:
		if _name_edit != null:
			_name_edit.text = ""
		_asset_meta.text = "还没有资产：先点【＋人物】或【＋物件】。"
		_svg_state.text = "尚未选择资产。"
		_svg_state.add_theme_color_override("font_color", UiKit.C_MUTED)
		_export_state.text = "尚未导出。"
		_model_state.text = "尚未导入模型。"
		_chain_label.text = "来源链：尚无资产"
		_summary_label.text = "还没有资产。此模块可选；不做矢量稿也可以直接用上方「3D 建模」或「3D→2D 烘焙」。"
		_btn_export.disabled = true
		_btn_ai3d.disabled = true
		if _btn_ai_window != null:
			_btn_ai_window.disabled = true
		_btn_next_bake.disabled = true
		for tab in _preview_buttons.keys():
			UiKit.apply_toggle(_preview_buttons[tab], tab == _preview_tab)
		return
	var at := str(asset.get("asset_type", "character"))
	var target := str(asset.get("target", "sprite"))
	var type_txt := "人物" if at == "character" else "物件"
	var target_txt := "3D→2D 行走图" if target == "sprite" else "真 3D 模型"
	var src: Dictionary = asset.get("source", {})
	var src_txt := ""
	if str(src.get("kind", "")) == "prompt_card" and str(src.get("card_id", "")) != "":
		src_txt = " ｜ 来自提示词卡《%s》" % str(src.get("card_title", src.get("card_id", "")))
	_asset_meta.text = "%s ｜ 目标：%s ｜ id：%s%s" % [type_txt, target_txt, current_asset_id, src_txt]
	if _name_edit != null and not _name_edit.has_focus():
		_name_edit.text = str(asset.get("name", ""))
	# SVG 状态
	var svg_info: Dictionary = asset.get("svg", {})
	var svg_res := str(svg_info.get("path", ""))
	var svg_exists := svg_res != "" and FileAccess.file_exists(CsPaths.abs_path(svg_res))
	var svg_ok := bool(svg_info.get("valid", false))
	var template_only := bool(svg_info.get("template_only", false))
	var last_fail_here := _last_import_failed_asset_id == current_asset_id and not _last_import_errors.is_empty()
	if last_fail_here:
		var e0_fail := str(_last_import_errors[0])
		var keep_txt := "原文件保持不变"
		if _last_import_preserved_exports:
			keep_txt = "原画稿和已导出的输入图保持原样，未被覆盖"
		elif _last_import_preserved:
			keep_txt = "原画稿保持原样，未被覆盖"
		_svg_state.text = "✗ 本次导入未通过（%d 个问题）：%s ｜ %s" % [_last_import_errors.size(), e0_fail, keep_txt]
		_svg_state.add_theme_color_override("font_color", UiKit.C_RED)
	elif not svg_exists:
		_svg_state.text = "尚未有设定稿：点【生成空白模板】，或直接【导入我的 SVG】。"
		_svg_state.add_theme_color_override("font_color", UiKit.C_MUTED)
	elif template_only:
		_svg_state.text = "空白模板已就绪：用矢量软件画完四格后，导出 SVG 再点【导入我的 SVG】。"
		_svg_state.add_theme_color_override("font_color", UiKit.C_GOLD_HI)
	elif svg_ok:
		var vc := int(svg_info.get("views", {}).size())
		var warn_n := (svg_info.get("warnings", []) as Array).size()
		_svg_state.text = "✓ 检查通过：%d 个视角分组，%d 条提醒。" % [vc, warn_n]
		_svg_state.add_theme_color_override("font_color", UiKit.C_GREEN)
	else:
		var errs: Array = svg_info.get("errors", [])
		var e0 := str(errs[0]) if not errs.is_empty() else "请重新导入检查"
		_svg_state.text = "✗ 未通过（%d 个问题）：%s" % [errs.size(), e0]
		_svg_state.add_theme_color_override("font_color", UiKit.C_RED)
	# 导出状态
	var exports: Dictionary = asset.get("exports", {})
	if bool(asset.get("export_ok", false)) and not exports.is_empty():
		var names: Array[String] = []
		for k in exports.keys():
			names.append(str(PREVIEW_LABELS.get(str(k), str(k))))
		_export_state.text = "✓ 已导出 %d 张：%s（每张 800×1600 白底 PNG，另有 clean_sheet.png）" % [exports.size(), "、".join(names)]
		_export_state.add_theme_color_override("font_color", UiKit.C_GREEN)
	else:
		_export_state.text = "尚未导出 3D 输入图。"
		_export_state.add_theme_color_override("font_color", UiKit.C_MUTED)
	# 模型状态
	var minfo: Dictionary = asset.get("model", {})
	var mpath := str(minfo.get("path", ""))
	if mpath != "" and FileAccess.file_exists(CsPaths.abs_path(mpath)):
		var msrc := str(minfo.get("source", "manual_import"))
		var mlabel := "手动导入 GLB"
		if msrc == "ai_mock":
			mlabel = "AI 图生 3D · 本地模拟占位方块（simulated=true，不冒充真实模型）"
		elif msrc == "ai_provider":
			mlabel = "AI 图生 3D · %s / %s" % [str(minfo.get("provider", "")), str(minfo.get("model", ""))]
		_model_state.text = "✓ 已有模型：%s（%d 字节）" % [mlabel, int(minfo.get("size_bytes", 0))]
		_model_state.add_theme_color_override("font_color", UiKit.C_GOLD_HI if bool(minfo.get("simulated", false)) else UiKit.C_GREEN)
	else:
		_model_state.text = "尚未导入模型。可点【导入外部 GLB 模型】或【AI 图生 3D（本地模拟器）】。"
		_model_state.add_theme_color_override("font_color", UiKit.C_MUTED)
	# 按钮开关
	_btn_export.disabled = not (svg_exists and svg_ok)
	var exports_ready := false
	for v in ["front", "side", "back", "top"]:
		var vp := str(exports.get(v, ""))
		if vp != "" and FileAccess.file_exists(CsPaths.abs_path(vp)):
			exports_ready = true
			break
	_btn_ai3d.disabled = (not exports_ready) or _ai3d_running
	if _btn_ai_window != null:
		_btn_ai_window.disabled = not exports_ready
	if _btn_ai3d != null and _ai3d_running:
		_btn_ai3d.text = "图生 3D 运行中…"
	elif _btn_ai3d != null:
		_btn_ai3d.text = "AI 图生 3D（本地模拟器）"
	_btn_next_bake.disabled = not (mpath != "" and FileAccess.file_exists(CsPaths.abs_path(mpath)))
	_chain_label.text = "来源链：" + store.chain_text(asset)
	_summary_label.text = "当前资产：%s（%s） ｜ 清单与文件：%s ｜ 可选流程：矢量稿 → 输入图 → 3D 模型 → 烘焙/入库" % [str(asset.get("name", current_asset_id)), current_asset_id, store.asset_dir(current_asset_id)]
	# 按钮状态刷新完毕
	if _btn_export.disabled and svg_exists and not template_only and not svg_ok:
		_export_state.text = "先修正 SVG 的检查问题，通过后才能导出 3D 输入图。"
		_export_state.add_theme_color_override("font_color", UiKit.C_MUTED)
	for tab in _preview_buttons.keys():
		UiKit.apply_toggle(_preview_buttons[tab], str(tab) == _preview_tab)


func _refresh_preview() -> void:
	if not _built:
		return
	for tab in _preview_buttons.keys():
		UiKit.apply_toggle(_preview_buttons[tab], str(tab) == _preview_tab)
	var asset := _current_asset()
	if asset.is_empty():
		_preview_img.texture = null
		_preview_img.visible = false
		_model_view.visible = false
		_empty_label.visible = true
		_empty_label.text = "先新建一个人物或物件资产，左边会生成空白四格 SVG 模板。\n此模块可选：不做矢量稿也能直接用「3D 建模」或「3D→2D 烘焙」。"
		_preview_title.text = ""
		return
	_preview_img.visible = false
	_model_view.visible = false
	_preview_img.texture = null
	_empty_label.visible = false
	var tab := _preview_tab
	if tab == "model":
		var mp := str((asset.get("model", {}) as Dictionary).get("path", ""))
		if mp != "" and FileAccess.file_exists(CsPaths.abs_path(mp)):
			_model_view.visible = true
			if str(_model_view.call("programmatic_get_state").get("path", "")) != CsPaths.abs_path(mp):
				var lr: Dictionary = _model_view.call("load_glb", CsPaths.abs_path(mp))
				if not bool(lr.get("ok", false)):
					_model_view.visible = false
					_empty_label.visible = true
					_empty_label.text = str(lr.get("error", "模型预览失败"))
					_preview_title.text = "3D 模型预览失败"
					return
			_preview_title.text = "3D 模型预览 · %s" % mp.get_file()
		else:
			_empty_label.visible = true
			_empty_label.text = "还没有 3D 模型。\n先导出 3D 输入图，再点左侧【导入外部 GLB 模型】或【AI 图生 3D（本地模拟器）】。"
			_preview_title.text = "3D 模型（空）"
		return
	if tab == "sheet":
		var svg_res: String = str(store.svg_path(current_asset_id))
		var abs_svg := CsPaths.abs_path(svg_res)
		if FileAccess.file_exists(abs_svg):
			var txt := FileAccess.get_file_as_string(abs_svg)
			var tex := _svg_texture(txt)
			if tex != null:
				_preview_img.texture = tex
				_preview_img.visible = true
				var order_txt := "左→右：①正面 ②侧面 ③背面 ④顶面（可选）" if str(asset.get("asset_type", "character")) == "character" else "左→右：①正面 ②侧面 ③背面（可选） ④顶面"
				_preview_title.text = "设定稿 · sheet.svg ｜ %s（1600×800 画布）" % order_txt
				return
		_preview_img.visible = false
		_empty_label.visible = true
		_empty_label.text = "还没有设定稿。\n点左侧【生成空白模板】或【导入我的 SVG】。"
		_preview_title.text = "设定稿（空）"
		return
	# 单视角输入图
	var p := str((asset.get("exports", {}) as Dictionary).get(tab, ""))
	if p != "" and FileAccess.file_exists(CsPaths.abs_path(p)):
		var img := Image.new()
		if img.load(CsPaths.abs_path(p)) == OK and not img.is_empty():
			_preview_img.texture = ImageTexture.create_from_image(img)
			_preview_img.visible = true
			_preview_title.text = "%s · %s（%d×%d）" % [str(PREVIEW_LABELS.get(tab, tab)), p.get_file(), img.get_width(), img.get_height()]
			return
	_preview_img.visible = false
	_empty_label.visible = true
	_empty_label.text = "还没有导出「%s」3D 输入图。\n点左侧【检查并导出 3D 输入图】。" % str(PREVIEW_LABELS.get(tab, tab))
	_preview_title.text = "%s（空）" % str(PREVIEW_LABELS.get(tab, tab))


func _svg_texture(svg_text: String) -> Texture2D:
	var img := Image.new()
	if img.load_svg_from_buffer(svg_text.to_utf8_buffer(), 1.0) != OK or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	var bg := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	bg.fill(Color(1, 1, 1, 1))
	bg.blend_rect(img, Rect2i(0, 0, img.get_width(), img.get_height()), Vector2i.ZERO)
	return ImageTexture.create_from_image(bg)


func _set_status(text: String, is_error: bool) -> void:
	status_message.emit("矢量设定：" + text, is_error)


# ── 验收辅助接口 ───────────────────────────────────────────────

func programmatic_set_preview(tab: String) -> void:
	_preview_tab = tab if PREVIEW_TABS.has(tab) else "sheet"
	_refresh_preview()
	_refresh_ui()


func programmatic_get_state() -> Dictionary:
	var asset := _current_asset()
	return {
		"asset_id": current_asset_id,
		"asset": asset,
		"preview_tab": _preview_tab,
		"asset_count": _assets.size(),
		"model_view": _model_view.call("programmatic_get_state"),
		"last_ai_task_id": _last_ai_task_id,
		"ai3d_running": _ai3d_running,
		"import_error_active": _last_import_failed_asset_id == current_asset_id and not _last_import_errors.is_empty(),
		"import_error_preserved": _last_import_preserved,
		"import_error_preserved_exports": _last_import_preserved_exports,
		"name_edit": _name_edit.text if _name_edit != null else "",
		"buttons": {
			"export_disabled": _btn_export.disabled if _btn_export != null else true,
			"ai3d_disabled": _btn_ai3d.disabled if _btn_ai3d != null else true,
			"ai_window_disabled": _btn_ai_window.disabled if _btn_ai_window != null else true,
			"next_bake_disabled": _btn_next_bake.disabled if _btn_next_bake != null else true,
		},
	}