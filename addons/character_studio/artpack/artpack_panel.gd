@tool
extends PanelContainer
class_name ArtPackPanel
## CharacterStudio v2.2.1 · 资源包 · 提示词（ArtPack）页签
## 三个子页共用左侧一棵「一级目录 / 二级目录」树：
## 资源槽（槽位状态 / 平铺与材质球预览 / 导入清空 / 注册入包；显示当前激活包所属目录）、
## 资源包（pack.json 元信息 / 文件清单 / 校验 / 导入导出 .guofengpack.zip / 按目录存放与切换）、
## 提示词库（跟随左侧目录筛选 / 新建默认归入选中目录 / 卡片可归入选中目录 / 编辑 / 变量填充 / 复制与导出）。

signal status_message(text: String, is_error: bool)
signal assets_changed()

const Validate := preload("res://addons/character_studio/artpack/asset_validate.gd")
const Prompts := preload("res://addons/character_studio/artpack/prompt_store.gd")
const Packs := preload("res://addons/character_studio/artpack/pack_store.gd")
const Library := preload("res://addons/character_studio/artpack/library_store.gd")
const TilePreviewScript := preload("res://addons/character_studio/artpack/tile_preview.gd")

const PACK_CURRENT_DIR := "res://build/stage_studio/artpack/current_pack"
const PROMPT_EXPORT_DIR := "res://build/stage_studio/exports"
const SUBTABS: Array[String] = ["资源槽", "资源包", "提示词库"]

var _subtab_bar: HBoxContainer
var _sub_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _active_sub := 0
var _fd: FileDialog
var _fd_kind := ""
var _status_text := "就绪"

# 资源槽页
var _slot_catalog: Array = []
var _slot_list: ItemList
var _slot_selected := 0
var _slot_title: Label
var _slot_state_label: Label
var _slot_meta_label: Label
var _slot_consumer_label: Label
var _slot_spec_label: Label
var _slot_warn_label: Label
var _slot_warn_box: Label
var _slot_preview_1x: TextureRect
var _slot_tile: Control
var _slot_ball_holder: VBoxContainer
var _slot_check_label: Label

# 资源包页
var _pack: Dictionary = {}
var _pack_base_dir := PACK_CURRENT_DIR
var _syncing_pack_ui := false
var _pack_name_edit: LineEdit
var _pack_version_edit: LineEdit
var _pack_author_edit: LineEdit
var _pack_license_edit: LineEdit
var _pack_desc_edit: LineEdit
var _pack_file_list: ItemList
var _pack_slots_label: Label
var _pack_report: Label
# 统一目录侧栏（v2.2.1：三个子页共用；资源包页、提示词库、资源槽联动）
var _library_tree: Tree
var _folder_name_edit: LineEdit
var _library_summary: Label
var _active_library_id := ""
var _sel_l1 := "未分组"
var _sel_l2 := "默认"
var _tree_syncing := false
var _tree_sel_kind := "root"
var _slot_dir_label: Label
var _prompt_dir_label: Label
var _pack_dir_label: Label

# 提示词库页
var _cards: Array = []
var _filtered: Array = []
var _current_card: Dictionary = {}
var _prompt_list: ItemList
var _prompt_type_opt: OptionButton
var _prompt_keyword_edit: LineEdit
var _prompt_fav_check: CheckBox
var _loading_prompt := false
var _var_edits: Dictionary = {}
var _vars_form: GridContainer
var _f_id: LineEdit
var _f_folder1: LineEdit
var _f_folder2: LineEdit
var _f_title: LineEdit
var _f_type: LineEdit
var _f_slot: LineEdit
var _f_tags: LineEdit
var _f_license: LineEdit
var _f_source: LineEdit
var _f_notes: LineEdit
var _f_use: LineEdit
var _f_vars: TextEdit
var _f_pos_zh: TextEdit
var _f_pos_en: TextEdit
var _f_neg_zh: TextEdit
var _f_neg_en: TextEdit
var _f_spec: TextEdit
var _f_ref: LineEdit
var _f_result: LineEdit
var _pv_pos_zh: TextEdit
var _pv_pos_en: TextEdit
var _pv_neg_zh: TextEdit
var _pv_neg_en: TextEdit
var _thumb_ref: TextureRect
var _thumb_result: TextureRect
var _prompt_status: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slot_catalog = Validate.slots_catalog()
	_build_ui()
	_build_file_dialog()
	# 先读提示词卡（目录树计数要用），再恢复资源包库并选中激活包，最后刷新列表
	_load_prompt_cards()
	_ensure_pack_loaded()
	_refresh_slot_list()
	_select_slot(0)
	_update_pack_ui()
	# 启动默认停在「全部目录」：三个子页都看得到全部内容；激活包仍在资源包页/资源槽页标明
	_tree_sel_kind = "root"
	_sel_l1 = Library.DEFAULT_L1
	_sel_l2 = Library.DEFAULT_L2
	_refresh_library_tree("", true)
	_refresh_prompt_list(str(_current_card.get("id", "")))
	_switch_subtab(0)


func _exit_tree() -> void:
	pass


# ── 外壳 ─────────────────────────────────────────────────────

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	var bar := HBoxContainer.new()
	bar.add_child(_mk_title("ArtPack · 资源包与提示词库"))
	var top_sp := Control.new()
	top_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(top_sp)
	var counts := Validate.state_counts()
	var sum := _mk_label("槽位占用：已替换 %d · 兜底 %d · 中模桥 %d · GLB %d / 共 %d" % [int(counts["replaced"]), int(counts["fallback"]), int(counts["partial"]), int(counts["glb"]), int(counts["total"])])
	sum.modulate = Color(1, 1, 1, 0.7)
	sum.name = "SlotSummary"
	bar.add_child(sum)
	root.add_child(bar)
	_subtab_bar = HBoxContainer.new()
	_subtab_bar.add_theme_constant_override("separation", 6)
	root.add_child(_subtab_bar)
	var group := ButtonGroup.new()
	for i in range(SUBTABS.size()):
		var b := Button.new()
		b.text = SUBTABS[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == 0
		b.custom_minimum_size = Vector2(150, 32)
		b.pressed.connect(_switch_subtab.bind(i))
		_subtab_bar.add_child(b)
		_sub_buttons.append(b)
		_apply_subtab_style(b, i == 0)
	var body := HSplitContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	body.add_child(_build_directory_sidebar())
	var page_holder := PanelContainer.new()
	page_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(page_holder)
	_pages.append(_build_slots_page())
	_pages.append(_build_pack_page())
	_pages.append(_build_prompt_page())
	for p in _pages:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page_holder.add_child(p)


## 共用的一级 / 二级目录侧栏（v2.2.1）：资源包页、提示词库、资源槽三页都看得见、跟着联动。
func _build_directory_sidebar() -> Control:
	var lib_col := VBoxContainer.new()
	lib_col.custom_minimum_size = Vector2(280, 0)
	lib_col.add_theme_constant_override("separation", 4)
	lib_col.add_child(_mk_subtitle("统一目录（一级 / 二级）"))
	var lib_tip := _mk_wrap_label("一级 = 游戏/项目；二级 = 场景/角色/版本。三个子页共用：资源包按目录存放/切换，提示词按目录筛选/归入，资源槽显示当前激活包所属目录。", 270)
	lib_tip.add_theme_font_size_override("font_size", 11)
	lib_tip.modulate = Color(1, 1, 1, 0.72)
	lib_col.add_child(lib_tip)
	_library_tree = Tree.new()
	_library_tree.custom_minimum_size = Vector2(270, 360)
	_library_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_library_tree.hide_root = false
	_library_tree.columns = 1
	_library_tree.item_selected.connect(_on_library_tree_selected)
	lib_col.add_child(_library_tree)
	_library_summary = _mk_wrap_label("—", 270)
	_library_summary.add_theme_font_size_override("font_size", 11)
	_library_summary.modulate = Color(1, 1, 1, 0.75)
	lib_col.add_child(_library_summary)
	var row_name := HBoxContainer.new()
	row_name.add_child(_mk_label("新目录名"))
	_folder_name_edit = LineEdit.new()
	_folder_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_folder_name_edit.placeholder_text = "如：一方水土 / 云溪街"
	_folder_name_edit.tooltip_text = "在输入框填名字，再点唯一的一级或二级目录按钮；新建后三个子页立即可用"
	row_name.add_child(_folder_name_edit)
	lib_col.add_child(row_name)
	var fbtns := HFlowContainer.new()
	fbtns.add_theme_constant_override("h_separation", 4)
	fbtns.add_theme_constant_override("v_separation", 3)
	var b_l1 := Button.new()
	b_l1.text = "＋一级目录"
	b_l1.tooltip_text = "新建一级目录（游戏/项目），自动带一个“默认”二级目录"
	b_l1.pressed.connect(_on_add_l1_folder)
	fbtns.add_child(b_l1)
	var b_l2 := Button.new()
	b_l2.text = "＋二级目录"
	b_l2.tooltip_text = "在左侧选中的一级目录下新建二级目录；未选中一级且输入框有名字时，把它当成一级目录并加“默认”二级"
	b_l2.pressed.connect(_on_add_l2_folder)
	fbtns.add_child(b_l2)
	var b_del := Button.new()
	b_del.text = "删空目录"
	b_del.tooltip_text = "只删除没有资源包、也没有提示词卡的空目录（默认“未分组 / 默认”不可删）"
	b_del.pressed.connect(_on_delete_empty_folder)
	fbtns.add_child(b_del)
	lib_col.add_child(fbtns)
	var act_btns := HFlowContainer.new()
	act_btns.add_theme_constant_override("h_separation", 4)
	act_btns.add_theme_constant_override("v_separation", 3)
	var b_new_here := Button.new()
	b_new_here.text = "新建空包到此目录"
	b_new_here.pressed.connect(_on_pack_new)
	act_btns.add_child(b_new_here)
	var b_move := Button.new()
	b_move.text = "移动当前包到此目录"
	b_move.tooltip_text = "把当前激活的资源包移动到左侧选中的一级/二级目录"
	b_move.pressed.connect(_on_move_active_pack)
	act_btns.add_child(b_move)
	lib_col.add_child(act_btns)
	return lib_col


func _build_file_dialog() -> void:
	_fd = FileDialog.new()
	_fd.access = FileDialog.ACCESS_FILESYSTEM
	_fd.use_native_dialog = false
	_fd.size = Vector2i(820, 520)
	_fd.file_selected.connect(_on_file_selected)
	add_child(_fd)


func _switch_subtab(index: int) -> void:
	_active_sub = clampi(index, 0, _pages.size() - 1)
	for i in range(_pages.size()):
		_pages[i].visible = i == _active_sub
		_sub_buttons[i].set_pressed_no_signal(i == _active_sub)
		_apply_subtab_style(_sub_buttons[i], i == _active_sub)
	if _active_sub == 0:
		_refresh_slot_list()
		_select_slot(_slot_selected)
	elif _active_sub == 1:
		_update_pack_ui()
	elif _active_sub == 2:
		_refresh_prompt_list(str(_current_card.get("id", "")))


func _apply_subtab_style(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	sb.bg_color = Color("#c79a4e") if active else Color(0.15, 0.17, 0.20, 0.95)
	sb.border_color = Color("#e6c47a") if active else Color(0.32, 0.34, 0.38, 0.8)
	sb.set_border_width_all(1)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("focus", sb)
	var fg := Color("#1b1509") if active else Color(0.90, 0.88, 0.83)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_focus_color", fg)


func _mk_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _mk_title(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color("#d8c08a"))
	return l


func _mk_subtitle(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color("#d8c08a"))
	return l


func _mk_wrap_label(text: String, min_w: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if min_w > 0.0:
		l.custom_minimum_size = Vector2(min_w, 0)
	return l


func _emit_status(text: String, is_error: bool = false) -> void:
	_status_text = text
	if _prompt_status != null:
		_prompt_status.text = ("✗ " if is_error else "✓ ") + text
		_prompt_status.add_theme_color_override("font_color", Color("#e08b7a") if is_error else Color("#9fc78a"))
	status_message.emit(text, is_error)


func _abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


func _to_res_path(path: String) -> String:
	var p := path.replace("\\", "/")
	var root := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
	if p.begins_with(root):
		return "res://" + p.substr(root.length()).trim_prefix("/")
	return p


func _load_raw_texture(path: String) -> Texture2D:
	if path.strip_edges().is_empty():
		return null
	var abs_path := _abs(path)
	if not FileAccess.file_exists(abs_path):
		return null
	var img := Image.new()
	if img.load(abs_path) != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


# ══════════════ 子页一 · 资源槽 ══════════════

func _build_slots_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	_slot_dir_label = _mk_wrap_label("当前激活资源包：—", 0)
	_slot_dir_label.add_theme_font_size_override("font_size", 12)
	_slot_dir_label.add_theme_color_override("font_color", Color("#d8c08a"))
	page.add_child(_slot_dir_label)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(310, 0)
	split.add_child(left)
	left.add_child(_mk_subtitle("资源槽列表（按类别）"))
	left.add_child(_mk_wrap_label("选中槽位查看占用状态、规格、1×1 与 3×3 平铺、材质球；导入 PNG/GLB 后舞台或角色预览立即刷新。槽位是全局实时槽位，随左侧目录里的激活资源包整体切换。", 290))
	left.get_child(left.get_child_count() - 1).add_theme_font_size_override("font_size", 11)
	_slot_list = ItemList.new()
	_slot_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slot_list.custom_minimum_size = Vector2(300, 420)
	_slot_list.item_selected.connect(_on_slot_selected)
	left.add_child(_slot_list)

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(right_scroll)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	right_scroll.add_child(right)
	_slot_title = _mk_subtitle("—")
	right.add_child(_slot_title)
	_slot_state_label = _mk_wrap_label("—", 600)
	right.add_child(_slot_state_label)
	_slot_meta_label = _mk_wrap_label("", 600)
	_slot_meta_label.add_theme_font_size_override("font_size", 12)
	right.add_child(_slot_meta_label)
	_slot_consumer_label = _mk_wrap_label("", 600)
	_slot_consumer_label.add_theme_font_size_override("font_size", 12)
	right.add_child(_slot_consumer_label)
	_slot_spec_label = _mk_wrap_label("", 600)
	_slot_spec_label.add_theme_font_size_override("font_size", 12)
	_slot_spec_label.modulate = Color(1, 1, 1, 0.8)
	right.add_child(_slot_spec_label)
	_slot_warn_box = _mk_wrap_label("", 600)
	_slot_warn_box.add_theme_color_override("font_color", Color("#e8c46a"))
	_slot_warn_box.add_theme_font_size_override("font_size", 12)
	right.add_child(_slot_warn_box)

	var prev := HBoxContainer.new()
	prev.add_theme_constant_override("separation", 12)
	right.add_child(prev)
	var c1 := VBoxContainer.new()
	c1.add_child(_mk_label("1×1 原图"))
	_slot_preview_1x = TextureRect.new()
	_slot_preview_1x.custom_minimum_size = Vector2(232, 232)
	_slot_preview_1x.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_slot_preview_1x.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	c1.add_child(_slot_preview_1x)
	prev.add_child(c1)
	var c2 := VBoxContainer.new()
	c2.add_child(_mk_label("3×3 平铺预览（看接缝）"))
	_slot_tile = TilePreviewScript.new()
	c2.add_child(_slot_tile)
	prev.add_child(c2)
	_slot_ball_holder = VBoxContainer.new()
	_slot_ball_holder.custom_minimum_size = Vector2(240, 250)
	prev.add_child(_slot_ball_holder)

	_slot_check_label = _mk_wrap_label("", 600)
	_slot_check_label.add_theme_font_size_override("font_size", 12)
	right.add_child(_slot_check_label)

	var btns := HFlowContainer.new()
	btns.add_theme_constant_override("h_separation", 6)
	btns.add_theme_constant_override("v_separation", 4)
	right.add_child(btns)
	var b_import := Button.new()
	b_import.text = "选择 PNG / GLB 替换当前槽位…"
	b_import.pressed.connect(func(): _open_fd("slot_import"))
	btns.add_child(b_import)
	var b_check := Button.new()
	b_check.text = "重新校验当前文件"
	b_check.pressed.connect(func():
		_refresh_slot_detail()
		_emit_status("已重新校验槽位：%s" % _current_slot_key(), false))
	btns.add_child(b_check)
	var b_add := Button.new()
	b_add.text = "把当前槽位登记进资源包"
	b_add.pressed.connect(_on_add_current_slot_to_pack)
	btns.add_child(b_add)
	var b_clear := Button.new()
	b_clear.text = "清空当前槽位（回退兜底）"
	b_clear.pressed.connect(_on_clear_current_slot)
	btns.add_child(b_clear)

	page.add_child(_mk_wrap_label("说明：外部槽（res://assets/art/stage/**）属于工程资产，插件只读不删；资源包槽写入 addons/character_studio/stage/materials/slots/ 与 roles/glb/，可随时清空回退程序化兜底。", 0))
	page.get_child(page.get_child_count() - 1).add_theme_font_size_override("font_size", 11)
	page.get_child(page.get_child_count() - 1).modulate = Color(1, 1, 1, 0.7)
	return page


func _refresh_slot_list() -> void:
	if _slot_list == null:
		return
	_slot_list.clear()
	for s in _slot_catalog:
		var st: Dictionary = Validate.slot_state(s)
		var mark := "●" if bool(st["replaced"]) else ("◐" if not bool(st["fallback"]) else "○")
		var short_state := "已替换"
		if not bool(st["replaced"]):
			if str(st["state"]).find("GLB") >= 0:
				short_state = "GLB 占用"
			elif str(st["state"]).find("中模") >= 0:
				short_state = "中模桥"
			elif str(st["state"]).find("未占用") >= 0:
				short_state = "未占用"
			else:
				short_state = "兜底"
		_slot_list.add_item("%s %s · %s（%s）" % [mark, str(s["label"]), str(s["cat"]), short_state])
		_slot_list.set_item_tooltip(_slot_list.item_count - 1, "key=%s · 类型=%s\n状态：%s\n%s" % [str(s["key"]), str(s["kind"]), str(st["state"]), str(st["hint"])])
	if _slot_selected >= 0 and _slot_selected < _slot_list.item_count:
		_slot_list.select(_slot_selected)
	var counts := Validate.state_counts()
	var summary := get_node_or_null("../") # 占位：摘要标签在 _build_ui 中由名称查找
	for n in get_children():
		if n is VBoxContainer:
			for ch in (n as VBoxContainer).get_children():
				if ch is HBoxContainer and ch.has_node("SlotSummary"):
					var lbl: Label = ch.get_node("SlotSummary")
					lbl.text = "槽位占用：已替换 %d · 兜底 %d · 中模桥 %d · GLB %d / 共 %d" % [int(counts["replaced"]), int(counts["fallback"]), int(counts["partial"]), int(counts["glb"]), int(counts["total"])]


func _on_slot_selected(index: int) -> void:
	_select_slot(index)


func _current_slot_key() -> String:
	if _slot_selected >= 0 and _slot_selected < _slot_catalog.size():
		return str(_slot_catalog[_slot_selected]["key"])
	return ""


func _select_slot(index: int) -> void:
	_slot_selected = clampi(index, 0, maxi(0, _slot_catalog.size() - 1))
	if _slot_list != null and _slot_list.item_count > _slot_selected:
		_slot_list.select(_slot_selected)
	_refresh_slot_detail()


func _refresh_slot_detail() -> void:
	if _slot_title == null or _slot_catalog.is_empty():
		return
	var s: Dictionary = _slot_catalog[_slot_selected]
	var st: Dictionary = Validate.slot_state(s)
	_slot_title.text = "%s · %s（key: %s · 类型: %s）" % [str(s["cat"]), str(s["label"]), str(s["key"]), str(s["kind"])]
	_slot_state_label.text = "占用状态：%s%s" % [str(st["state"]), (" · " + str(st["hint"])) if str(st["hint"]) != "" else ""]
	_slot_state_label.add_theme_color_override("font_color", Color("#9fc78a") if bool(st["replaced"]) else Color("#e8c46a"))
	_slot_consumer_label.text = "消费者：%s" % str(s["consumer"])
	_slot_spec_label.text = "规格建议：%s\n外部槽：%s\n资源包槽：%s" % [str(s["spec"]), Validate.slot_external_path(s), Validate.slot_internal_path(s)]
	var path := str(st["path"])
	var info: Dictionary = {}
	var tex: Texture2D = null
	var kind := str(s["kind"])
	if path != "":
		if path.to_lower().ends_with(".json"):
			info = {"ok": true, "kind": "json", "warnings": [], "errors": []}
		else:
			info = Validate.classify_any(path, "character" if kind == "character" else ("reference" if kind == "reference" else "texture"))
		var low := path.to_lower()
		if low.ends_with(".png") or low.ends_with(".jpg") or low.ends_with(".jpeg"):
			tex = _load_raw_texture(path)
	if path == "":
		# 未替换时，给一张随包兜底贴图做 1×1 / 3×3 预览（角色用示例裁片；GLB 不预览）
		var sample_path := ""
		if kind == "texture":
			sample_path = "res://addons/character_studio/stage/textures/procedural/%s.png" % str(s["key"])
			if not FileAccess.file_exists(sample_path):
				sample_path = "res://addons/character_studio/stage/textures/signs/%s.png" % str(s["key"])
			if not FileAccess.file_exists(sample_path):
				sample_path = ""
		elif kind == "character":
			var short := str(s["key"]).replace("res_", "")
			sample_path = "res://addons/character_studio/stage/textures/characters/char_%s.png" % (short if short == "gu" else str(s["key"]))
			if not FileAccess.file_exists(sample_path):
				sample_path = "res://addons/character_studio/stage/textures/characters/char_%s.png" % short
			if not FileAccess.file_exists(sample_path):
				sample_path = ""
		if sample_path != "":
			tex = _load_raw_texture(sample_path)
			info = Validate.classify_any(sample_path, kind)
			_slot_meta_label.text = "当前为兜底示例预览：%s" % sample_path
		else:
			_slot_meta_label.text = "当前为程序化兜底 / 未占用，无贴图可预览。"
	else:
		if str(info.get("kind", "")) == "json":
			_slot_meta_label.text = "当前由 rig_gen export-mesh 导出的中模 JSON 桥占用：%s\n在角色工坊 3D 预览中实时加载；导入 GLB 到本槽可覆盖，清空 GLB 后自动回到此 JSON。" % path
		else:
			_slot_meta_label.text = "当前文件：%s" % path
			if bool(info.get("ok", false)):
				_slot_meta_label.text += "\n" + Validate.summary_text(info)
	_slot_preview_1x.texture = tex
	_slot_tile.set_preview(tex, 3, "无贴图（%s）" % ("GLB 槽" if kind == "glb" or kind == "role_glb" else "程序化兜底"))
	var warns: Array = info.get("warnings", [])
	var errs: Array = info.get("errors", [])
	var lines: Array[String] = []
	for e in errs:
		lines.append("✗ " + str(e))
	for w in warns:
		lines.append("⚠ " + str(w))
	_slot_warn_box.text = "\n".join(lines) if not lines.is_empty() else ("✓ 校验通过，无警告" if bool(info.get("ok", false)) else "")
	_slot_check_label.text = Validate.summary_text(info) if (not info.is_empty() and str(info.get("kind", "")) != "json") else ("中模 JSON 桥正在被角色工坊使用（非贴图，不参与图片校验）" if str(info.get("kind", "")) == "json" else "尚未校验（槽位为空或仅程序化兜底）")
	_rebuild_material_ball(tex, kind)


func _rebuild_material_ball(tex: Texture2D, kind: String) -> void:
	if _slot_ball_holder == null:
		return
	for c in _slot_ball_holder.get_children():
		c.queue_free()
	if kind == "glb" or kind == "role_glb":
		var l := _mk_wrap_label("GLB 槽位不绘制材质球。\n请在上方看面数 / 包围尺寸 / 材质槽；角色 GLB（ahe_glb/res_gu_glb）可在【角色工坊】3D 预览查看。", 230)
		l.add_theme_font_size_override("font_size", 11)
		_slot_ball_holder.add_child(l)
		return
	if tex == null:
		var l2 := _mk_wrap_label("材质球预览：\n槽位为空时使用程序化兜底，无贴图材质球。", 230)
		l2.add_theme_font_size_override("font_size", 11)
		_slot_ball_holder.add_child(l2)
		return
	_slot_ball_holder.add_child(_mk_label("材质球预览（PBR 受光）"))
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.custom_minimum_size = Vector2(232, 200)
	_slot_ball_holder.add_child(cont)
	var vp := SubViewport.new()
	vp.size = Vector2i(232, 200)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	cont.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.115, 0.125, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.76)
	env.ambient_light_energy = 0.38
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.56
	sm.height = 1.12
	sm.radial_segments = 40
	sm.rings = 20
	sphere.mesh = sm
	vp.add_child(sphere)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.62
	mat.metallic_specular = 0.4
	mat.rim_enabled = true
	mat.rim = 0.22
	mat.rim_tint = 0.5
	sphere.material_override = mat
	var cam := Camera3D.new()
	cam.fov = 32.0
	cam.position = Vector3(0.0, 0.05, 2.35)
	cam.current = true
	vp.add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-34.0, 28.0, 0.0)
	key.light_energy = 1.25
	key.light_color = Color(1.0, 0.95, 0.86)
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-8.0, -58.0, 0.0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.62, 0.74, 1.0)
	vp.add_child(fill)
	var caption := _mk_label("贴图按球面 UV 映射，光照固定；仅用于看色与笔触，不代表舞台最终光照。")
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size = Vector2(232, 0)
	caption.add_theme_font_size_override("font_size", 10)
	caption.modulate = Color(1, 1, 1, 0.65)
	_slot_ball_holder.add_child(caption)


func _on_add_current_slot_to_pack() -> void:
	var s: Dictionary = _slot_catalog[_slot_selected]
	var st: Dictionary = Validate.slot_state(s)
	if not bool(st["replaced"]):
		_emit_status("当前槽位 %s 正在使用兜底，先导入贴图/GLB 再登记入包" % str(s["key"]), true)
		return
	var src_path := str(st["path"])
	var info: Dictionary = Validate.classify_any(src_path, "character" if str(s["kind"]) == "character" else ("reference" if str(s["kind"]) == "reference" else "texture"))
	var res: Dictionary = Packs.add_asset(_pack, _pack_base_dir, str(s["key"]), src_path, info)
	if not bool(res.get("ok", false)):
		_emit_status("登记入包失败：%s" % str(res.get("error", "未知错误")), true)
		return
	_save_pack_manifest()
	_update_pack_ui()
	_emit_status("已登记入包：%s → %s（%s）" % [str(s["key"]), str(res.get("rel", "")), "替换旧条目" if bool(res.get("replaced", false)) else "新增"], false)


func _on_clear_current_slot() -> void:
	var s: Dictionary = _slot_catalog[_slot_selected]
	var ext := Validate.slot_external_path(s)
	var inner := Validate.slot_internal_path(s)
	if FileAccess.file_exists(ext):
		_emit_status("槽位 %s 由外部工程资产占用（%s），插件不自动删除，请手动移除后点“重新校验”" % [str(s["key"]), ext], true)
		return
	if not FileAccess.file_exists(inner):
		_emit_status("槽位 %s 已是兜底状态，无需清空" % str(s["key"]), false)
		return
	var err := DirAccess.remove_absolute(_abs(inner))
	if err != OK:
		_emit_status("清空槽位失败（错误码 %d）：%s" % [err, inner], true)
		return
	# 清理可能存在的 .import 缓存（若有）
	var imp := inner + ".import"
	if FileAccess.file_exists(imp):
		DirAccess.remove_absolute(_abs(imp))
	_refresh_slot_list()
	_refresh_slot_detail()
	assets_changed.emit()
	_emit_status("已清空槽位 %s，舞台/角色预览已刷新并回退程序化兜底" % str(s["key"]), false)


func _import_slot_file(path: String) -> Dictionary:
	var s: Dictionary = _slot_catalog[_slot_selected]
	var kind := str(s["kind"])
	var low := path.to_lower()
	if kind == "glb" or kind == "role_glb":
		if not (low.ends_with(".glb") or low.ends_with(".gltf")):
			_emit_status("该槽位只接受 GLB/GLTF 文件：%s" % path.get_file(), true)
			return {"ok": false}
	else:
		if not (low.ends_with(".png") or low.ends_with(".jpg") or low.ends_with(".jpeg")):
			_emit_status("该槽位只接受 PNG/JPG 贴图：%s" % path.get_file(), true)
			return {"ok": false}
	var check_kind := "character" if kind == "character" else ("reference" if kind == "reference" else "texture")
	var info: Dictionary = Validate.classify_any(path, check_kind)
	if not bool(info.get("ok", false)):
		_slot_warn_box.text = "✗ " + "；".join(info.get("errors", []))
		_emit_status("拒绝加载损坏/不合规文件：%s" % "；".join(info.get("errors", [])), true)
		return {"ok": false}
	var bytes := Packs.read_bytes(path)
	var inner := Validate.slot_internal_path(s)
	if not Packs.write_bytes(inner, bytes):
		_emit_status("写入槽位失败：%s" % inner, true)
		return {"ok": false}
	# 登记进当前资源包（同一份字节）
	var add: Dictionary = Packs.add_asset(_pack, _pack_base_dir, str(s["key"]), path, info)
	if bool(add.get("ok", false)):
		_save_pack_manifest()
	_update_pack_ui()
	_refresh_slot_list()
	_refresh_slot_detail()
	assets_changed.emit()
	var warns: Array = info.get("warnings", [])
	_emit_status("已替换槽位 %s ← %s（%s；已登记入包 %s）%s" % [str(s["key"]), path.get_file(), Validate.summary_text(info).replace("\n", " "), str(add.get("rel", "")), ("；有 %d 项黄色警告" % warns.size()) if not warns.is_empty() else ""], false)
	return {"ok": true, "info": info, "inner": inner, "warnings": warns}


# ══════════════ 子页二 · 资源包 ══════════════

func _build_pack_page() -> Control:
	# v2.2.1：左侧目录树已提升为 ArtPack 共用侧栏；此页只保留右侧资源包清单编辑区
	var right_wrap := VBoxContainer.new()
	right_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_wrap.add_theme_constant_override("separation", 6)
	var top := VBoxContainer.new()
	right_wrap.add_child(top)
	top.add_child(_mk_subtitle("当前资源包清单（pack.json）"))
	_pack_dir_label = _mk_wrap_label("当前资源包：—", 0)
	_pack_dir_label.add_theme_font_size_override("font_size", 12)
	_pack_dir_label.add_theme_color_override("font_color", Color("#d8c08a"))
	top.add_child(_pack_dir_label)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	top.add_child(grid)
	_pack_name_edit = _add_form_field(grid, "包名", 260)
	_pack_version_edit = _add_form_field(grid, "版本", 110)
	_pack_author_edit = _add_form_field(grid, "作者", 220)
	_pack_license_edit = _add_form_field(grid, "许可", 360)
	_pack_desc_edit = _add_form_line(grid, "说明", 760)
	for le in [_pack_name_edit, _pack_version_edit, _pack_author_edit, _pack_license_edit, _pack_desc_edit]:
		le.text_changed.connect(_on_pack_meta_edited)
	var btns := HFlowContainer.new()
	btns.add_theme_constant_override("h_separation", 6)
	btns.add_theme_constant_override("v_separation", 4)
	top.add_child(btns)
	var b_new := Button.new()
	b_new.text = "新建空包"
	b_new.pressed.connect(_on_pack_new)
	btns.add_child(b_new)
	var b_save := Button.new()
	b_save.text = "保存清单"
	b_save.pressed.connect(func():
		_sync_pack_meta_from_ui()
		_save_pack_manifest()
		_emit_status("资源包清单已保存：%s/pack.json（同步回库目录）" % _pack_base_dir, false))
	btns.add_child(b_save)
	var b_val := Button.new()
	b_val.text = "校验包"
	b_val.pressed.connect(_on_pack_validate)
	btns.add_child(b_val)
	var b_exp := Button.new()
	b_exp.text = "导出 .guofengpack.zip…"
	b_exp.pressed.connect(func(): _open_fd("pack_export"))
	btns.add_child(b_exp)
	var b_imp := Button.new()
	b_imp.text = "导入 .guofengpack.zip…"
	b_imp.pressed.connect(func(): _open_fd("pack_import"))
	btns.add_child(b_imp)
	var b_def := Button.new()
	b_def.text = "还原默认（示例包）"
	b_def.pressed.connect(_on_pack_restore_default)
	btns.add_child(b_def)

	top.add_child(_mk_wrap_label("导入顺序：先全量校验（路径安全 / 缺文件 / sha256 / 清单）→ 通过才落盘到当前目录并刷新舞台；坏包不改动任何现有槽位。导入会作为新包放入左侧选中的二级目录（未选则放“未分组 / 默认”）。", 0))
	top.get_child(top.get_child_count() - 1).add_theme_font_size_override("font_size", 11)
	top.get_child(top.get_child_count() - 1).modulate = Color(1, 1, 1, 0.7)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_wrap.add_child(split)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(520, 0)
	split.add_child(left)
	left.add_child(_mk_label("文件列表（清单 files）"))
	_pack_file_list = ItemList.new()
	_pack_file_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pack_file_list.custom_minimum_size = Vector2(500, 260)
	left.add_child(_pack_file_list)
	left.add_child(_mk_label("槽位绑定（slots → 包内文件）"))
	_pack_slots_label = _mk_wrap_label("—", 500)
	_pack_slots_label.add_theme_font_size_override("font_size", 12)
	left.add_child(_pack_slots_label)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	right.add_child(_mk_label("校验报告 / 导入导出反馈"))
	_pack_report = _mk_wrap_label("尚未校验。点“校验包”检查缺文件、路径安全、sha256 与许可提醒。", 520)
	_pack_report.add_theme_font_size_override("font_size", 12)
	_pack_report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_pack_report)
	return right_wrap


func _add_form_field(grid: GridContainer, label: String, width: float) -> LineEdit:
	grid.add_child(_mk_label(label))
	var le := LineEdit.new()
	le.custom_minimum_size = Vector2(width, 0)
	grid.add_child(le)
	return le


func _add_form_line(grid: GridContainer, label: String, width: float) -> LineEdit:
	grid.add_child(_mk_label(label))
	var le := LineEdit.new()
	le.custom_minimum_size = Vector2(width, 0)
	grid.add_child(le)
	return le


func _ensure_pack_loaded() -> void:
	_pack_base_dir = PACK_CURRENT_DIR
	var mf := PACK_CURRENT_DIR.path_join("pack.json")
	if not FileAccess.file_exists(mf):
		if DirAccess.dir_exists_absolute(_abs(Packs.SAMPLE_DIR)):
			_copy_dir(Packs.SAMPLE_DIR, PACK_CURRENT_DIR)
	_pack = _read_pack_manifest(mf)
	if _pack.is_empty():
		_pack = Packs.new_pack()
	# v2.2：首次启动把当前包收进资源包库（未分组 / 示例）；之后按索引里的 active 条目恢复
	var seeded: Dictionary = Library.ensure_seeded(PACK_CURRENT_DIR, _pack)
	var active := str(seeded.get("entry_id", ""))
	if active != "":
		var idx: Dictionary = Library.read_index()
		var loaded: Dictionary = Library.load_entry_to_active(idx, active, PACK_CURRENT_DIR)
		if bool(loaded.get("ok", false)):
			_pack = loaded.get("pack", _pack)
			_active_library_id = active
			var e: Dictionary = Library.find_entry(idx, active)
			_sel_l1 = str(e.get("l1", Library.DEFAULT_L1))
			_sel_l2 = str(e.get("l2", Library.DEFAULT_L2))
	# 启动时保持「全部目录」根节点选中（_tree_sel_kind 初始为 root），避免提示词库被激活包的“示例”目录筛成空
	_refresh_library_tree("", true)


func _pair_key(l1: String, l2: String) -> String:
	return l1 + "\u241f" + l2


func _prompt_counts_by_folder() -> Dictionary:
	var pair: Dictionary = {}
	var l1_totals: Dictionary = {}
	for c in _cards:
		var l1 := str(c.get("folder1", Library.DEFAULT_L1))
		var l2 := str(c.get("folder2", Library.DEFAULT_L2))
		var k := _pair_key(l1, l2)
		pair[k] = int(pair.get(k, 0)) + 1
		l1_totals[l1] = int(l1_totals.get(l1, 0)) + 1
	return {"pair": pair, "l1": l1_totals}


func _folders_with_prompts(idx: Dictionary) -> Dictionary:
	var merged: Dictionary = idx.duplicate(true)
	for c in _cards:
		Library.ensure_folder(merged, str(c.get("folder1", Library.DEFAULT_L1)), str(c.get("folder2", Library.DEFAULT_L2)))
	return merged


func _default_l2_for_l1(l1: String) -> String:
	var idx := Library.read_index()
	var merged := _folders_with_prompts(idx)
	for fv in Library.sorted_folders(merged):
		if typeof(fv) == TYPE_DICTIONARY and str(fv.get("l1", "")) == l1:
			return str(fv.get("l2", Library.DEFAULT_L2))
	return Library.DEFAULT_L2


## 统一目录树：类目为「全部目录 / 一级 / 二级 / 包」；三个子页共用当前选择。
## keep_dir_selection=true 时保持当前选中的目录节点（新建目录/保存提示词后用），否则优先选 select_pack_id 或激活包。
func _refresh_library_tree(select_pack_id: String = "", keep_dir_selection: bool = false) -> void:
	if _library_tree == null:
		return
	_tree_syncing = true
	var idx: Dictionary = Library.read_index()
	var merged := _folders_with_prompts(idx)
	_library_tree.clear()
	var root := _library_tree.create_item()
	var folder_list: Array = Library.sorted_folders(merged)
	var pack_list: Array = idx.get("packs", [])
	var pc: Dictionary = _prompt_counts_by_folder()
	var pair_counts: Dictionary = pc["pair"]
	var l1_card_counts: Dictionary = pc["l1"]
	root.set_text(0, "全部目录（%d包·%d卡·%d目录）" % [pack_list.size(), _cards.size(), folder_list.size()])
	root.set_metadata(0, {"kind": "root"})
	root.set_selectable(0, true)
	root.set_tooltip_text(0, "点此查看全部目录：提示词不过滤目录；新建空包/提示词默认归入“未分组 / 默认”")
	var l1_items: Dictionary = {}
	var l2_items: Dictionary = {}
	var pack_items: Dictionary = {}
	var l1_pack: Dictionary = {}
	for fv in folder_list:
		if typeof(fv) == TYPE_DICTIONARY:
			var k1 := str(fv["l1"])
			l1_pack[k1] = int(l1_pack.get(k1, 0)) + Library.folder_count(idx, k1, str(fv["l2"]))
	for fv in folder_list:
		if typeof(fv) != TYPE_DICTIONARY:
			continue
		var l1 := str(fv["l1"])
		var l2 := str(fv["l2"])
		var l1_item: TreeItem = l1_items.get(l1)
		if l1_item == null:
			l1_item = _library_tree.create_item(root)
			l1_item.set_text(0, "▾ %s（%d包·%d卡）" % [l1, int(l1_pack.get(l1, 0)), int(l1_card_counts.get(l1, 0))])
			l1_item.set_metadata(0, {"kind": "l1", "l1": l1})
			l1_item.set_tooltip_text(0, "一级目录（游戏/项目）：%s\n选中后三个子页按这个一级目录联动；可在其下建二级目录" % l1)
			l1_item.set_custom_color(0, Color("#e6c47a"))
			l1_items[l1] = l1_item
		var ps: Array = Library.packs_in_folder(idx, l1, l2)
		var n_cards := int(pair_counts.get(_pair_key(l1, l2), 0))
		var l2_item := _library_tree.create_item(l1_item)
		l2_item.set_text(0, "  %s（%d包·%d卡）" % [l2, ps.size(), n_cards])
		l2_item.set_metadata(0, {"kind": "l2", "l1": l1, "l2": l2})
		l2_item.set_tooltip_text(0, "二级目录（场景/角色/版本）：%s / %s\n资源包存这里，提示词可筛选和归入这里" % [l1, l2])
		l2_item.set_custom_color(0, Color(0.82, 0.86, 0.90))
		l2_item.collapsed = false
		l2_items[_pair_key(l1, l2)] = l2_item
		for pv in ps:
			var pd: Dictionary = pv
			var pid := str(pd.get("id", ""))
			var is_active := pid == _active_library_id
			var pitem := _library_tree.create_item(l2_item)
			pitem.set_text(0, "    ▣ %s%s" % [str(pd.get("name", "未命名")), "  ← 当前" if is_active else ""])
			pitem.set_metadata(0, {"kind": "pack", "id": pid, "l1": l1, "l2": l2})
			pitem.set_tooltip_text(0, "资源包：%s v%s\n目录：%s / %s · id：%s\n更新时间：%s\n单击切换并应用槽位，同时三个子页联动到该目录" % [str(pd.get("name", "未命名")), str(pd.get("version", "")), l1, l2, pid, str(pd.get("updated", ""))])
			if is_active:
				pitem.set_custom_color(0, Color("#9fc78a"))
			pack_items[pid] = pitem
		l1_item.collapsed = false
	var want_item: TreeItem = null
	if keep_dir_selection:
		match _tree_sel_kind:
			"root":
				want_item = root
			"l1":
				want_item = l1_items.get(_sel_l1)
			"l2":
				want_item = l2_items.get(_pair_key(_sel_l1, _sel_l2))
			"pack":
				if select_pack_id != "" and pack_items.has(select_pack_id):
					want_item = pack_items[select_pack_id]
				elif pack_items.has(_active_library_id):
					want_item = pack_items[_active_library_id]
				if want_item == null:
					want_item = l2_items.get(_pair_key(_sel_l1, _sel_l2))
	else:
		if select_pack_id != "":
			want_item = pack_items.get(select_pack_id)
		if want_item == null:
			want_item = pack_items.get(_active_library_id)
		if want_item == null:
			want_item = l2_items.get(_pair_key(_sel_l1, _sel_l2))
			if want_item == null and not folder_list.is_empty():
				var first_f: Dictionary = folder_list[0]
				want_item = l2_items.get(_pair_key(str(first_f.get("l1", "")), str(first_f.get("l2", ""))))
	if want_item == null:
		want_item = root
	want_item.select(0)
	var md: Variant = want_item.get_metadata(0)
	_tree_sel_kind = str((md as Dictionary).get("kind", "root")) if typeof(md) == TYPE_DICTIONARY else "root"
	_tree_syncing = false
	_update_library_summary()
	_update_directory_context()
	if _prompt_list != null and _prompt_type_opt != null and _prompt_type_opt.item_count > 0:
		_refresh_prompt_list(str(_current_card.get("id", "")))


func _update_library_summary() -> void:
	if _library_summary == null:
		return
	var idx: Dictionary = Library.read_index()
	var n_packs: int = (idx.get("packs", []) as Array).size()
	match _tree_sel_kind:
		"l1":
			_library_summary.text = "选中一级目录：%s · 三个子页已联动（可新建二级目录 / 新建空包 / 新建配方卡）" % _sel_l1
		"l2":
			_library_summary.text = "选中二级目录：%s / %s · 资源包、提示词、资源槽都跟这个目录联动" % [_sel_l1, _sel_l2]
		"pack":
			var e: Dictionary = Library.find_entry(idx, _active_library_id)
			if e.is_empty():
				_library_summary.text = "选中资源包节点（库中未找到条目）"
			else:
				_library_summary.text = "选中资源包：%s v%s · 目录 %s / %s（已切换并应用槽位）" % [str(e.get("name", "")), str(e.get("version", "")), _sel_l1, _sel_l2]
		_:
			_library_summary.text = "选中：全部目录 · 库共 %d 个包 · %d 张配方卡" % [n_packs, _cards.size()]


## 顶部/页内目录提示：资源槽看当前激活包目录，提示词看当前筛选范围
func _update_directory_context() -> void:
	var idx: Dictionary = Library.read_index()
	var e: Dictionary = Library.find_entry(idx, _active_library_id)
	var active_txt := "尚未入库"
	if not e.is_empty():
		active_txt = "《%s》v%s · 目录 %s / %s" % [str(e.get("name", "")), str(e.get("version", "")), str(e.get("l1", "")), str(e.get("l2", ""))]
	if _slot_dir_label != null:
		_slot_dir_label.text = "当前激活资源包：%s · 资源槽是全局实时槽位，随左侧激活包整体切换（点左侧 ▣ 包名切换）" % active_txt
	if _pack_dir_label != null:
		_pack_dir_label.text = "当前资源包：%s · 左侧选中目录决定“新建空包 / 导入包 / 新建配方卡”的默认去向" % active_txt
	if _prompt_dir_label != null:
		var scope_txt := "全部目录"
		if _tree_sel_kind == "l1":
			scope_txt = "%s / 全部二级" % _sel_l1
		elif _tree_sel_kind == "l2" or _tree_sel_kind == "pack":
			scope_txt = "%s / %s" % [_sel_l1, _sel_l2]
		_prompt_dir_label.text = "目录范围：%s" % scope_txt


## 当前提示词目录筛选范围：root=[,”"]；l1=[l1,""]；l2/pack=[l1,l2]
func _prompt_folder_scope() -> Array[String]:
	var a := ""
	var b := ""
	if _tree_sel_kind == "l1":
		a = _sel_l1
	elif _tree_sel_kind == "l2" or _tree_sel_kind == "pack":
		a = _sel_l1
		b = _sel_l2
	var out: Array[String] = [a, b]
	return out


## 新建空包/导入包/新配方卡默认目标目录（root 时用“未分组 / 默认”）
func _current_target_dir() -> Array[String]:
	if _tree_sel_kind == "l1" or _tree_sel_kind == "l2" or _tree_sel_kind == "pack":
		var out: Array[String] = [_sel_l1, _sel_l2]
		return out
	var def: Array[String] = [Library.DEFAULT_L1, Library.DEFAULT_L2]
	return def


func _ensure_dir_in_index(l1: String, l2: String) -> void:
	var idx: Dictionary = Library.read_index()
	if not Library.folder_exists(idx, l1, l2):
		Library.ensure_folder(idx, l1, l2)
		Library.write_index(idx)


func _on_library_tree_selected() -> void:
	if _tree_syncing or _library_tree == null:
		return
	var it: TreeItem = _library_tree.get_selected()
	if it == null:
		return
	var md: Variant = it.get_metadata(0)
	if typeof(md) != TYPE_DICTIONARY:
		return
	var d: Dictionary = md
	var kind := str(d.get("kind", "root"))
	_tree_sel_kind = kind
	if kind == "l1":
		_sel_l1 = str(d.get("l1", Library.DEFAULT_L1))
		_sel_l2 = _default_l2_for_l1(_sel_l1)
	elif kind == "l2":
		_sel_l1 = str(d.get("l1", Library.DEFAULT_L1))
		_sel_l2 = str(d.get("l2", Library.DEFAULT_L2))
	elif kind == "pack":
		_sel_l1 = str(d.get("l1", Library.DEFAULT_L1))
		_sel_l2 = str(d.get("l2", Library.DEFAULT_L2))
		var pid := str(d.get("id", ""))
		if pid != "" and pid != _active_library_id:
			call_deferred("_activate_library_pack", pid)
	elif kind == "root":
		_sel_l1 = Library.DEFAULT_L1
		_sel_l2 = Library.DEFAULT_L2
	_update_library_summary()
	_update_directory_context()
	_refresh_prompt_list(str(_current_card.get("id", "")))


func _on_add_l1_folder() -> void:
	var idx: Dictionary = Library.read_index()
	var res: Dictionary = Library.add_l1(idx, _folder_name_edit.text)
	if not bool(res.get("ok", false)):
		_emit_status("新建一级目录失败：%s" % str(res.get("error", "")), true)
		return
	Library.write_index(idx)
	_sel_l1 = str(res["l1"])
	_sel_l2 = str(res["l2"])
	_tree_sel_kind = "l2"
	_folder_name_edit.text = ""
	_refresh_library_tree("", true)
	_emit_status("已新建一级目录：%s（自动带二级目录“%s”；资源包/提示词/资源槽三个子页共用）" % [_sel_l1, _sel_l2], false)


func _on_add_l2_folder() -> void:
	var idx: Dictionary = Library.read_index()
	var res: Dictionary = {}
	if _tree_sel_kind == "root" and _folder_name_edit.text.strip_edges() != "":
		# 没选中任何一级目录时：把输入当成一级目录（带默认二级）
		res = Library.add_l1(idx, _folder_name_edit.text)
		if bool(res.get("ok", false)):
			Library.write_index(idx)
			_sel_l1 = str(res["l1"])
			_sel_l2 = str(res["l2"])
			_tree_sel_kind = "l2"
			_folder_name_edit.text = ""
			_refresh_library_tree("", true)
			_emit_status("未选中一级目录，已按一级目录新建：%s / %s（三个子页共用）" % [_sel_l1, _sel_l2], false)
			return
	else:
		res = Library.add_l2(idx, _sel_l1, _folder_name_edit.text)
	if not bool(res.get("ok", false)):
		_emit_status("新建二级目录失败：%s（先在左侧点选一个一级目录）" % str(res.get("error", "")), true)
		return
	Library.write_index(idx)
	_sel_l1 = str(res["l1"])
	_sel_l2 = str(res["l2"])
	_tree_sel_kind = "l2"
	_folder_name_edit.text = ""
	_refresh_library_tree("", true)
	_emit_status("已新建二级目录：%s / %s（三个子页共用）" % [_sel_l1, _sel_l2], false)


func _on_delete_empty_folder() -> void:
	var del_l1 := _sel_l1
	var del_l2 := _sel_l2
	# 统一目录：提示词卡也属于目录内容，目录里还有卡就不许删（与资源包计数一致）
	for c in Prompts.load_cards():
		if str(c.get("folder1", Library.DEFAULT_L1)) == del_l1 and str(c.get("folder2", Library.DEFAULT_L2)) == del_l2:
			_emit_status("删除目录失败：%s / %s 里还有提示词卡（先用“归入左侧选中目录”移走或删除卡片）" % [del_l1, del_l2], true)
			return
	var idx: Dictionary = Library.read_index()
	var res: Dictionary = Library.remove_empty_folder(idx, del_l1, del_l2)
	if not bool(res.get("ok", false)):
		_emit_status("删除目录失败：%s" % str(res.get("error", "")), true)
		return
	Library.write_index(idx)
	_sel_l1 = Library.DEFAULT_L1
	_sel_l2 = Library.DEFAULT_L2
	_tree_sel_kind = "root"
	_refresh_library_tree("", true)
	_emit_status("已删除空目录：%s / %s" % [str(res.get("l1", "")), str(res.get("l2", ""))], false)


func _on_move_active_pack() -> void:
	if _active_library_id == "":
		_emit_status("当前包尚未入库，先点“保存清单”登记", true)
		return
	if _tree_sel_kind != "l2" and _tree_sel_kind != "pack" and _tree_sel_kind != "l1":
		_emit_status("请先在左侧统一目录点选一个一级/二级目录，再点“移动当前包到此目录”", true)
		return
	var idx: Dictionary = Library.read_index()
	var res: Dictionary = Library.move_pack(idx, _active_library_id, _sel_l1, _sel_l2)
	if not bool(res.get("ok", false)):
		_emit_status("移动资源包失败：%s" % str(res.get("error", "")), true)
		return
	_refresh_library_tree(_active_library_id)
	_update_pack_ui()
	_emit_status("已把当前资源包移动到：%s / %s" % [_sel_l1, _sel_l2], false)


func _activate_library_pack(entry_id: String) -> Dictionary:
	if entry_id == "" or entry_id == _active_library_id:
		return {"ok": true, "skipped": true}
	var idx: Dictionary = Library.read_index()
	var res: Dictionary = Library.load_entry_to_active(idx, entry_id, PACK_CURRENT_DIR)
	if not bool(res.get("ok", false)):
		_emit_status("切换资源包失败：%s" % str(res.get("error", "")), true)
		return {"ok": false, "error": str(res.get("error", ""))}
	_pack = res.get("pack", Packs.new_pack())
	_pack_base_dir = PACK_CURRENT_DIR
	_active_library_id = entry_id
	var e: Dictionary = res.get("entry", {})
	_sel_l1 = str(e.get("l1", Library.DEFAULT_L1))
	_sel_l2 = str(e.get("l2", Library.DEFAULT_L2))
	_update_pack_ui()
	_refresh_library_tree(entry_id)
	var applied: Array = _apply_pack_to_slots_from_dir(_pack, PACK_CURRENT_DIR)
	_refresh_slot_list()
	_refresh_slot_detail()
	assets_changed.emit()
	_pack_report.text += "\n已切换并应用槽位 %d 个%s" % [applied.size(), ("：" + "、".join(PackedStringArray(applied))) if not applied.is_empty() else "（此包暂无槽位绑定）"]
	_emit_status("已切换资源包：%s / %s ·《%s》v%s · 应用槽位 %d 个" % [_sel_l1, _sel_l2, str(_pack.get("name", "")), str(_pack.get("version", "")), applied.size()], false)
	return {"ok": true, "applied": applied}


func _apply_pack_to_slots_from_dir(pack: Dictionary, base_dir: String) -> Array:
	var applied: Array = []
	var slots: Dictionary = pack.get("slots", {})
	for sk in slots.keys():
		var def: Dictionary = Validate.slot_def(str(sk))
		if def.is_empty():
			continue
		var rel := str(slots[sk])
		var bytes: PackedByteArray = Packs.read_bytes(base_dir.path_join(rel))
		if bytes.is_empty():
			continue
		var inner := Validate.slot_internal_path(def)
		if Packs.write_bytes(inner, bytes):
			applied.append(str(sk))
	return applied


func _read_pack_manifest(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	return j.data


func _copy_dir(src: String, dst: String) -> void:
	var abs_src := _abs(src)
	var abs_dst := _abs(dst)
	DirAccess.make_dir_recursive_absolute(abs_dst)
	var d := DirAccess.open(abs_src)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.copy_absolute(abs_src.path_join(f), abs_dst.path_join(f))
	for sub in d.get_directories():
		_copy_dir(abs_src.path_join(sub), abs_dst.path_join(sub))


func _update_pack_ui() -> void:
	if _pack_file_list == null:
		return
	_syncing_pack_ui = true
	_pack_name_edit.text = str(_pack.get("name", ""))
	_pack_version_edit.text = str(_pack.get("version", ""))
	_pack_author_edit.text = str(_pack.get("author", ""))
	_pack_license_edit.text = str(_pack.get("license", ""))
	_pack_desc_edit.text = str(_pack.get("description", ""))
	_syncing_pack_ui = false
	_pack_file_list.clear()
	for fd in _pack.get("files", []):
		if typeof(fd) != TYPE_DICTIONARY:
			continue
		var extra := ""
		if fd.has("width"):
			extra = "%d×%d" % [int(fd.get("width", 0)), int(fd.get("height", 0))]
		elif fd.has("tris"):
			extra = "%d 三角面" % int(fd.get("tris", 0))
		var line := "%s · %s · %s · %d KB · sha %s" % [str(fd.get("type", "?")), str(fd.get("path", "")), extra, int(fd.get("bytes", 0)) / 1024, str(fd.get("sha256", "")).substr(0, 10)]
		_pack_file_list.add_item(line)
		_pack_file_list.set_item_tooltip(_pack_file_list.item_count - 1, "槽位：%s\n字节：%d\nsha256：%s" % [str(fd.get("slot", "")), int(fd.get("bytes", 0)), str(fd.get("sha256", ""))])
	var slots: Dictionary = _pack.get("slots", {})
	if slots.is_empty():
		_pack_slots_label.text = "（暂无槽位绑定）"
	else:
		var ls: Array[String] = []
		for k in slots.keys():
			ls.append("%s → %s" % [str(k), str(slots[k])])
		_pack_slots_label.text = "\n".join(ls)
	var prompts: Array = _pack.get("prompts", [])
	var idx_now: Dictionary = Library.read_index()
	var entry_now: Dictionary = Library.find_entry(idx_now, _active_library_id)
	var lib_line := "未入库（保存清单后自动入当前目录）"
	if not entry_now.is_empty():
		lib_line = "%s / %s（库 id：%s）" % [str(entry_now.get("l1", "")), str(entry_now.get("l2", "")), _active_library_id]
	_pack_report.text = "目录：%s\n当前包：%s v%s · 文件 %d · 槽位绑定 %d · 附带配方卡 %d\n包目录：%s" % [lib_line, str(_pack.get("name", "")), str(_pack.get("version", "")), (_pack.get("files", []) as Array).size(), slots.size(), prompts.size(), _pack_base_dir]
	_update_directory_context()


func _on_pack_meta_edited(_t: String) -> void:
	if not _syncing_pack_ui:
		_sync_pack_meta_from_ui()


func _sync_pack_meta_from_ui() -> void:
	_pack["name"] = _pack_name_edit.text.strip_edges()
	_pack["version"] = _pack_version_edit.text.strip_edges()
	_pack["author"] = _pack_author_edit.text.strip_edges()
	_pack["license"] = _pack_license_edit.text.strip_edges()
	_pack["description"] = _pack_desc_edit.text.strip_edges()


func _save_pack_manifest() -> void:
	Packs.write_bytes(PACK_CURRENT_DIR.path_join("pack.json"), (JSON.stringify(_pack, "  ", false) + "\n").to_utf8_buffer())
	_pack_base_dir = PACK_CURRENT_DIR
	if _active_library_id != "":
		var idx: Dictionary = Library.read_index()
		var sres: Dictionary = Library.sync_active(idx, _active_library_id, PACK_CURRENT_DIR, _pack)
		if not bool(sres.get("ok", false)):
			_emit_status("资源包库同步失败：%s" % str(sres.get("error", "")), true)
	_refresh_library_tree(_active_library_id)


func _on_pack_new() -> void:
	_sync_pack_meta_from_ui()
	_pack = Packs.new_pack()
	_pack["name"] = _pack_name_edit.text.strip_edges() if _pack_name_edit.text.strip_edges() != "" else "未命名国风资源包"
	_pack["author"] = _pack_author_edit.text.strip_edges()
	_pack["license"] = _pack_license_edit.text.strip_edges()
	# 新建空包：清空 current_pack 的旧文件，只留新的空清单；不改动任何槽位文件
	Packs.extract_pack_to_dir(_pack, {}, {}, PACK_CURRENT_DIR)
	var target_l1 := Library.DEFAULT_L1
	var target_l2 := Library.DEFAULT_L2
	if _tree_sel_kind == "l2" or _tree_sel_kind == "pack" or _tree_sel_kind == "l1":
		target_l1 = _sel_l1
		target_l2 = _sel_l2
	var idx: Dictionary = Library.read_index()
	var reg: Dictionary = Library.register_new_pack(idx, target_l1, target_l2, _pack, PACK_CURRENT_DIR)
	_active_library_id = str(reg.get("entry_id", ""))
	_sel_l1 = target_l1
	_sel_l2 = target_l2
	_update_pack_ui()
	_refresh_library_tree(_active_library_id)
	_emit_status("已新建空资源包：%s（放入目录 %s / %s，库 id %s；槽位未清空，舞台画面保持现状）" % [str(_pack.get("name", "")), _sel_l1, _sel_l2, _active_library_id], false)


func _on_pack_validate() -> void:
	_sync_pack_meta_from_ui()
	_save_pack_manifest()
	var res: Dictionary = Packs.validate_pack(_pack, _pack_base_dir)
	var lines: Array[String] = []
	lines.append("校验时间：%s" % Time.get_datetime_string_from_system())
	lines.append("包：%s v%s · %s" % [str(_pack.get("name", "")), str(_pack.get("version", "")), _pack_base_dir])
	lines.append("结果：%s（检查文件 %d 个，错误 %d，警告 %d）" % ["通过" if bool(res["ok"]) else "失败", int(res.get("checked", 0)), (res.get("errors", []) as Array).size(), (res.get("warnings", []) as Array).size()])
	for e in res.get("errors", []):
		lines.append("  ✗ " + str(e))
	for w in res.get("warnings", []):
		lines.append("  ⚠ " + str(w))
	var report := "\n".join(lines)
	_pack_report.text = report
	# 同步写入校验日志（验收证据）
	Packs.write_bytes("res://build/stage_studio/artpack_pack_validate.log", (report + "\n").to_utf8_buffer())
	_emit_status("资源包校验%s：错误 %d · 警告 %d（日志 build/stage_studio/artpack_pack_validate.log）" % ["通过" if bool(res["ok"]) else "失败", (res.get("errors", []) as Array).size(), (res.get("warnings", []) as Array).size()], not bool(res["ok"]))


func _on_pack_restore_default() -> void:
	if DirAccess.dir_exists_absolute(_abs(Packs.SAMPLE_DIR)):
		Library.copy_dir(Packs.SAMPLE_DIR, PACK_CURRENT_DIR, true)
	_pack = _read_pack_manifest(PACK_CURRENT_DIR.path_join("pack.json"))
	if _pack.is_empty():
		_pack = Packs.new_pack()
	_pack_base_dir = PACK_CURRENT_DIR
	# 还原示例包不覆盖用户原包：在库里新建一个“示例包”条目
	var idx: Dictionary = Library.read_index()
	var reg: Dictionary = Library.register_new_pack(idx, Library.DEFAULT_L1, "示例", _pack, PACK_CURRENT_DIR)
	_active_library_id = str(reg.get("entry_id", ""))
	_sel_l1 = Library.DEFAULT_L1
	_sel_l2 = "示例"
	_update_pack_ui()
	_refresh_library_tree(_active_library_id)
	_emit_status("已还原默认示例包并存入目录 %s / 示例（库 id %s；槽位文件保持不变，如需回退可逐个清空槽位）" % [Library.DEFAULT_L1, _active_library_id], false)


func _export_pack_to(path: String) -> Dictionary:
	_sync_pack_meta_from_ui()
	_save_pack_manifest()
	var res: Dictionary = Packs.export_zip(_pack, _pack_base_dir, path)
	if bool(res.get("ok", false)):
		_pack_report.text = "已导出资源包：%s\n文件 %d 个 · %d KB\n警告：%s" % [path, int(res.get("files", 0)), int(res.get("bytes", 0)) / 1024, ("；".join(res.get("warnings", [])) if not (res.get("warnings", []) as Array).is_empty() else "无")]
		_emit_status("已导出资源包：%s（%d 文件 · %d KB）" % [path, int(res.get("files", 0)), int(res.get("bytes", 0)) / 1024], false)
	else:
		_pack_report.text = "导出失败：" + str(res.get("error", ""))
		_emit_status("资源包导出失败：%s" % str(res.get("error", "未知错误")), true)
	return res


func _import_pack_from(path: String) -> Dictionary:
	var res: Dictionary = Packs.import_zip(path)
	if not bool(res.get("ok", false)):
		var msg := str(res.get("error", "未知错误"))
		_pack_report.text = "导入失败（现有资源包与槽位均未改动）：\n" + msg
		_emit_status("资源包导入失败：%s" % msg, true)
		return {"ok": false, "error": msg}
	var pack: Dictionary = res["pack"]
	var files: Dictionary = res["files"]
	var prompt_files: Dictionary = res.get("prompt_files", {})
	var extracted: Dictionary = Packs.extract_pack_to_dir(pack, files, prompt_files, PACK_CURRENT_DIR)
	if not bool(extracted.get("ok", false)):
		_emit_status("资源包落盘失败：%s" % str(extracted.get("error", "")), true)
		return {"ok": false, "error": str(extracted.get("error", ""))}
	# 导入到左侧选中的二级目录（未选具体二级目录则放“未分组 / 默认”）
	var target_l1 := Library.DEFAULT_L1
	var target_l2 := Library.DEFAULT_L2
	if _tree_sel_kind == "l2" or _tree_sel_kind == "pack" or _tree_sel_kind == "l1":
		target_l1 = _sel_l1
		target_l2 = _sel_l2
	var idx: Dictionary = Library.read_index()
	var reg: Dictionary = Library.register_new_pack(idx, target_l1, target_l2, pack, PACK_CURRENT_DIR)
	_active_library_id = str(reg.get("entry_id", ""))
	_sel_l1 = target_l1
	_sel_l2 = target_l2
	# 应用槽位绑定（只写插件资源包槽；角色 GLB 写 roles/glb）
	var applied: Array[String] = []
	var skipped: Array[String] = []
	var slots: Dictionary = pack.get("slots", {})
	for sk in slots.keys():
		var def: Dictionary = Validate.slot_def(str(sk))
		if def.is_empty():
			skipped.append(str(sk))
			continue
		var rel := str(slots[sk])
		if not files.has(rel):
			skipped.append(str(sk))
			continue
		var inner := Validate.slot_internal_path(def)
		if Packs.write_bytes(inner, files[rel]):
			applied.append(str(sk))
		else:
			skipped.append(str(sk))
	_pack = pack
	_pack_base_dir = PACK_CURRENT_DIR
	_update_pack_ui()
	_refresh_library_tree(_active_library_id)
	_refresh_slot_list()
	_refresh_slot_detail()
	assets_changed.emit()
	var warns: Array = res.get("warnings", [])
	_pack_report.text = "已导入：%s v%s（%s）\n目录：%s / %s · 库 id：%s\n文件 %d · 槽位已应用 %d（%s）%s · 提示词文件 %d\n包目录：%s\n%s" % [str(pack.get("name", "")), str(pack.get("version", "")), path, _sel_l1, _sel_l2, _active_library_id, files.size(), applied.size(), "、".join(applied), (" · 跳过未知槽位 " + "、".join(skipped)) if not skipped.is_empty() else "", prompt_files.size(), PACK_CURRENT_DIR, ("警告：" + "；".join(warns)) if not warns.is_empty() else "校验通过，无警告"]
	_emit_status("资源包导入成功：%s v%s → 目录 %s / %s · 文件 %d · 槽位 %d · 校验通过" % [str(pack.get("name", "")), str(pack.get("version", "")), _sel_l1, _sel_l2, files.size(), applied.size()], false)
	return {"ok": true, "applied": applied, "skipped": skipped, "warnings": warns}


# ══════════════ 子页三 · 提示词库 ══════════════

func _build_prompt_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 4)
	var main_split := HSplitContainer.new()
	main_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(main_split)

	# 左：筛选 + 列表
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(270, 0)
	left.add_theme_constant_override("separation", 4)
	main_split.add_child(left)
	left.add_child(_mk_subtitle("提示词库 · 国风 2.5D 配方卡"))
	_prompt_dir_label = _mk_wrap_label("目录范围：全部目录", 260)
	_prompt_dir_label.add_theme_font_size_override("font_size", 11)
	_prompt_dir_label.add_theme_color_override("font_color", Color("#d8c08a"))
	_prompt_dir_label.tooltip_text = "左侧统一目录树选到哪一级，这里就只显示哪个目录的配方卡；点左侧根节点「全部目录」可清除目录筛选"
	left.add_child(_prompt_dir_label)
	var filt := HBoxContainer.new()
	filt.add_child(_mk_label("类型"))
	_prompt_type_opt = OptionButton.new()
	_prompt_type_opt.custom_minimum_size = Vector2(94, 0)
	_prompt_type_opt.item_selected.connect(func(_i: int): _refresh_prompt_list())
	filt.add_child(_prompt_type_opt)
	_prompt_fav_check = CheckBox.new()
	_prompt_fav_check.text = "收藏"
	_prompt_fav_check.toggled.connect(func(_on: bool): _refresh_prompt_list())
	filt.add_child(_prompt_fav_check)
	left.add_child(filt)
	_prompt_keyword_edit = LineEdit.new()
	_prompt_keyword_edit.placeholder_text = "按标题 / 标签 / 用途关键词筛选…"
	_prompt_keyword_edit.text_changed.connect(func(_t: String): _refresh_prompt_list())
	left.add_child(_prompt_keyword_edit)
	_prompt_list = ItemList.new()
	_prompt_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prompt_list.custom_minimum_size = Vector2(260, 420)
	_prompt_list.item_selected.connect(_on_prompt_selected)
	left.add_child(_prompt_list)
	var lbtns := HBoxContainer.new()
	var b_new := Button.new()
	b_new.text = "新建配方卡"
	b_new.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_new.pressed.connect(_on_prompt_new)
	lbtns.add_child(b_new)
	var b_del := Button.new()
	b_del.text = "还原/移除用户卡"
	b_del.tooltip_text = "用户新建卡会从用户库移除；内置卡会还原成内置版本（下次刷新生效）"
	b_del.pressed.connect(_on_prompt_delete)
	lbtns.add_child(b_del)
	left.add_child(lbtns)

	# 右：编辑列 + 预览列
	var right_split := HSplitContainer.new()
	right_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_split.add_child(right_split)
	# 编辑列 = 可滚动字段区 + 固定底部操作条（保存/收藏/归入目录按钮始终可见）
	var edit_col := VBoxContainer.new()
	edit_col.custom_minimum_size = Vector2(370, 0)
	edit_col.add_theme_constant_override("separation", 4)
	right_split.add_child(edit_col)
	var edit_scroll := ScrollContainer.new()
	edit_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	edit_col.add_child(edit_scroll)
	var edit := VBoxContainer.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_constant_override("separation", 3)
	edit_scroll.add_child(edit)
	edit.add_child(_mk_subtitle("配方卡字段（可编辑）"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 3)
	edit.add_child(g)
	_f_id = _add_edit_field(g, "id", 300)
	_f_folder1 = _add_edit_field(g, "一级目录（游戏/项目）", 300)
	_f_folder2 = _add_edit_field(g, "二级目录（分类/版本）", 300)
	_f_title = _add_edit_field(g, "标题", 300)
	_f_type = _add_edit_field(g, "类型", 300)
	_f_slot = _add_edit_field(g, "目标槽位", 300)
	_f_tags = _add_edit_field(g, "标签（逗号分隔）", 300)
	_f_license = _add_edit_field(g, "许可", 300)
	_f_source = _add_edit_field(g, "来源", 300)
	_f_notes = _add_edit_field(g, "备注", 300)
	_f_use = _add_edit_field(g, "用途说明", 300)
	_f_vars = _add_edit_text(edit, "变量定义 JSON（key → {label, default}）", 92)
	_f_pos_zh = _add_edit_text(edit, "正向提示词（中文）", 68)
	_f_pos_en = _add_edit_text(edit, "正向提示词（English）", 68)
	_f_neg_zh = _add_edit_text(edit, "负向提示词（中文）", 52)
	_f_neg_en = _add_edit_text(edit, "负向提示词（English）", 52)
	_f_spec = _add_edit_text(edit, "技术规格 JSON", 68)
	for te in [_f_vars, _f_spec]:
		te.text_changed.connect(_on_card_field_edited)
	var img_row := HBoxContainer.new()
	img_row.add_child(_mk_label("参考图"))
	_f_ref = LineEdit.new()
	_f_ref.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_f_ref.placeholder_text = "可选：选一张参考图"
	img_row.add_child(_f_ref)
	var bref := Button.new()
	bref.text = "选图…"
	bref.pressed.connect(func(): _open_fd("ref_image"))
	img_row.add_child(bref)
	edit.add_child(img_row)
	var img_row2 := HBoxContainer.new()
	img_row2.add_child(_mk_label("结果图"))
	_f_result = LineEdit.new()
	_f_result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_f_result.placeholder_text = "可选：登记生成结果图"
	img_row2.add_child(_f_result)
	var bres := Button.new()
	bres.text = "选图…"
	bres.pressed.connect(func(): _open_fd("result_image"))
	img_row2.add_child(bres)
	edit.add_child(img_row2)
	var save_row := HFlowContainer.new()
	save_row.add_theme_constant_override("h_separation", 6)
	save_row.add_theme_constant_override("v_separation", 3)
	var b_save := Button.new()
	b_save.text = "保存配方卡"
	b_save.pressed.connect(_on_prompt_save)
	save_row.add_child(b_save)
	var b_fav := Button.new()
	b_fav.text = "收藏 / 取消收藏"
	b_fav.pressed.connect(_on_prompt_toggle_favorite)
	save_row.add_child(b_fav)
	var b_move_dir := Button.new()
	b_move_dir.text = "归入左侧选中目录"
	b_move_dir.tooltip_text = "把当前配方卡保存到左侧统一目录当前选中的一级/二级目录（需先在左侧点选具体目录）"
	b_move_dir.pressed.connect(_on_prompt_move_to_selected_dir)
	save_row.add_child(b_move_dir)
	edit_col.add_child(save_row)
	edit.add_child(_mk_wrap_label("编辑后点“保存配方卡”写入用户覆盖库；变量 JSON 与规格 JSON 必须为合法对象，否则会提示错误并保留原文件。", 420))
	edit.get_child(edit.get_child_count() - 1).add_theme_font_size_override("font_size", 11)
	edit.get_child(edit.get_child_count() - 1).modulate = Color(1, 1, 1, 0.65)

	var pv_col := VBoxContainer.new()
	pv_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv_col.add_theme_constant_override("separation", 4)
	right_split.add_child(pv_col)
	pv_col.add_child(_mk_subtitle("变量填充与提示词预览（即时渲染）"))
	_vars_form = GridContainer.new()
	_vars_form.columns = 4
	_vars_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vars_form.add_theme_constant_override("h_separation", 8)
	_vars_form.add_theme_constant_override("v_separation", 3)
	var vars_scroll := ScrollContainer.new()
	# 预留约 5 行高度：白墙卡 9 个变量（4 列两对/行）可一次看全，更多变量再滚动
	vars_scroll.custom_minimum_size = Vector2(0, 196)
	vars_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vars_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vars_scroll.add_child(_vars_form)
	pv_col.add_child(vars_scroll)
	var cbtns := HFlowContainer.new()
	cbtns.add_theme_constant_override("h_separation", 6)
	cbtns.add_theme_constant_override("v_separation", 3)
	pv_col.add_child(cbtns)
	_cbtns_add(cbtns, "复制中文正向", func(): _copy_rendered("positive_zh", "中文正向提示词"))
	_cbtns_add(cbtns, "复制英文正向", func(): _copy_rendered("positive_en", "英文正向提示词"))
	_cbtns_add(cbtns, "复制中文负向", func(): _copy_rendered("negative_zh", "中文负向提示词"))
	_cbtns_add(cbtns, "复制英文负向", func(): _copy_rendered("negative_en", "英文负向提示词"))
	_cbtns_add(cbtns, "导出 Markdown…", func(): _open_fd("prompt_md"))
	_cbtns_add(cbtns, "导出 JSON…", func(): _open_fd("prompt_json"))
	_pv_pos_zh = _add_preview(pv_col, "渲染结果 · 正向中文")
	_pv_pos_en = _add_preview(pv_col, "渲染结果 · 正向 English")
	_pv_neg_zh = _add_preview(pv_col, "渲染结果 · 负向中文")
	_pv_neg_en = _add_preview(pv_col, "渲染结果 · 负向 English")
	var thumbs := HBoxContainer.new()
	thumbs.add_theme_constant_override("h_separation", 12)
	pv_col.add_child(thumbs)
	var t1 := VBoxContainer.new()
	t1.add_child(_mk_label("参考图"))
	_thumb_ref = TextureRect.new()
	_thumb_ref.custom_minimum_size = Vector2(150, 84)
	_thumb_ref.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb_ref.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t1.add_child(_thumb_ref)
	thumbs.add_child(t1)
	var t2 := VBoxContainer.new()
	t2.add_child(_mk_label("结果图"))
	_thumb_result = TextureRect.new()
	_thumb_result.custom_minimum_size = Vector2(150, 84)
	_thumb_result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb_result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t2.add_child(_thumb_result)
	thumbs.add_child(t2)
	_prompt_status = _mk_wrap_label("", 0)
	_prompt_status.add_theme_font_size_override("font_size", 12)
	pv_col.add_child(_prompt_status)
	return page


func _add_edit_field(grid: GridContainer, label: String, width: float) -> LineEdit:
	grid.add_child(_mk_label(label))
	var le := LineEdit.new()
	le.custom_minimum_size = Vector2(minf(width, 250.0), 0)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(le)
	return le


func _add_edit_text(parent: Control, label: String, height: float) -> TextEdit:
	parent.add_child(_mk_label(label))
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(350, height)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.add_theme_font_size_override("font_size", 12)
	parent.add_child(te)
	return te


func _add_preview(parent: Control, label: String) -> TextEdit:
	parent.add_child(_mk_label(label))
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(340, 74)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.editable = false
	te.add_theme_font_size_override("font_size", 12)
	parent.add_child(te)
	return te


func _cbtns_add(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)


func _load_prompt_cards() -> void:
	_cards = Prompts.load_cards()
	var types := Prompts.card_types(_cards)
	_prompt_type_opt.clear()
	_prompt_type_opt.add_item("全部")
	for t in types:
		_prompt_type_opt.add_item(t)
	_prompt_type_opt.select(0)


func _refresh_prompt_list(select_id: String = "") -> void:
	if _prompt_list == null:
		return
	var tf := "全部"
	if _prompt_type_opt != null and _prompt_type_opt.selected >= 0:
		tf = _prompt_type_opt.get_item_text(_prompt_type_opt.selected)
	var fpair := _prompt_folder_scope()
	_filtered = Prompts.filter_cards(_cards, tf, _prompt_keyword_edit.text, _prompt_fav_check.button_pressed, fpair[0], fpair[1])
	_prompt_list.clear()
	var want_id := select_id if select_id != "" else str(_current_card.get("id", ""))
	var sel := -1
	for i in range(_filtered.size()):
		var c: Dictionary = _filtered[i]
		var star: String = "★ " if bool(c.get("favorite", false)) else ""
		_prompt_list.add_item("%s%s [%s] · %s/%s" % [star, str(c.get("title", "")), str(c.get("type", "")), str(c.get("folder1", "未分组")), str(c.get("folder2", "默认"))])
		_prompt_list.set_item_tooltip(i, "%s · 槽位 %s\n目录：%s / %s\n%s" % [str(c.get("id", "")), str(c.get("slot", "")), str(c.get("folder1", "未分组")), str(c.get("folder2", "默认")), str(c.get("use", ""))])
		if str(c.get("id", "")) == want_id:
			sel = i
	if sel >= 0:
		_prompt_list.select(sel)
		_load_card_into_editor(_filtered[sel])
	elif not _filtered.is_empty():
		_prompt_list.select(0)
		_load_card_into_editor(_filtered[0])
	else:
		_current_card = {}
		_set_preview_texts("", "", "", "")
		_clear_vars_form()
	_update_directory_context()


func _on_prompt_selected(index: int) -> void:
	if index >= 0 and index < _filtered.size():
		_load_card_into_editor(_filtered[index])


func _load_card_into_editor(card: Dictionary) -> void:
	_current_card = card.duplicate(true)
	_loading_prompt = true
	_f_id.text = str(card.get("id", ""))
	_f_folder1.text = str(card.get("folder1", "未分组"))
	_f_folder2.text = str(card.get("folder2", "默认"))
	_f_title.text = str(card.get("title", ""))
	_f_type.text = str(card.get("type", ""))
	_f_slot.text = str(card.get("slot", ""))
	_f_tags.text = ", ".join(card.get("tags", []))
	_f_license.text = str(card.get("license", ""))
	_f_source.text = str(card.get("source", ""))
	_f_notes.text = str(card.get("notes", ""))
	_f_use.text = str(card.get("use", ""))
	_f_vars.text = JSON.stringify(card.get("variables", {}), "  ", false)
	_f_pos_zh.text = str(card.get("positive_zh", ""))
	_f_pos_en.text = str(card.get("positive_en", ""))
	_f_neg_zh.text = str(card.get("negative_zh", ""))
	_f_neg_en.text = str(card.get("negative_en", ""))
	_f_spec.text = JSON.stringify(card.get("spec", {}), "  ", false)
	_f_ref.text = str(card.get("ref_image", ""))
	_f_result.text = str(card.get("result_image", ""))
	_loading_prompt = false
	_rebuild_vars_form(card)
	_update_prompt_preview()
	_thumb_ref.texture = _load_raw_texture(str(card.get("ref_image", "")))
	_thumb_result.texture = _load_raw_texture(str(card.get("result_image", "")))


func _clear_vars_form() -> void:
	_var_edits.clear()
	if _vars_form != null:
		for c in _vars_form.get_children():
			c.queue_free()


func _rebuild_vars_form(card: Dictionary) -> void:
	_clear_vars_form()
	var vars: Dictionary = card.get("variables", {})
	for k in vars.keys():
		var vd: Variant = vars[k]
		var lb := str(vd.get("label", k)) if typeof(vd) == TYPE_DICTIONARY else str(k)
		var dv := str(vd.get("default", "")) if typeof(vd) == TYPE_DICTIONARY else str(vd)
		var vl := _mk_label("{%s} %s" % [str(k), lb])
		vl.custom_minimum_size = Vector2(150, 0)
		_vars_form.add_child(vl)
		var le := LineEdit.new()
		le.text = dv
		le.custom_minimum_size = Vector2(200, 0)
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_changed.connect(func(_t: String): _update_prompt_preview())
		_vars_form.add_child(le)
		_var_edits[str(k)] = le


func _collect_var_values() -> Dictionary:
	var out := {}
	for k in _var_edits.keys():
		out[str(k)] = (_var_edits[k] as LineEdit).text
	return out


func _collect_card_from_editor() -> Dictionary:
	var c: Dictionary = _current_card.duplicate(true)
	c["id"] = _f_id.text.strip_edges()
	c["folder1"] = _f_folder1.text.strip_edges() if _f_folder1.text.strip_edges() != "" else "未分组"
	c["folder2"] = _f_folder2.text.strip_edges() if _f_folder2.text.strip_edges() != "" else "默认"
	c["title"] = _f_title.text.strip_edges()
	c["type"] = _f_type.text.strip_edges()
	c["slot"] = _f_slot.text.strip_edges()
	var tags: Array = []
	for t in _f_tags.text.split(","):
		if t.strip_edges() != "":
			tags.append(t.strip_edges())
	c["tags"] = tags
	c["license"] = _f_license.text.strip_edges()
	c["source"] = _f_source.text.strip_edges()
	c["notes"] = _f_notes.text.strip_edges()
	c["use"] = _f_use.text.strip_edges()
	c["positive_zh"] = _f_pos_zh.text.strip_edges()
	c["positive_en"] = _f_pos_en.text.strip_edges()
	c["negative_zh"] = _f_neg_zh.text.strip_edges()
	c["negative_en"] = _f_neg_en.text.strip_edges()
	c["ref_image"] = _f_ref.text.strip_edges()
	c["result_image"] = _f_result.text.strip_edges()
	if not c.has("version"):
		c["version"] = "1.0.0"
	if not c.has("favorite"):
		c["favorite"] = false
	if not c.has("output"):
		c["output"] = ""
	var vj := JSON.new()
	if vj.parse(_f_vars.text) != OK or typeof(vj.data) != TYPE_DICTIONARY:
		return {"_error": "变量定义 JSON 解析失败（第 %d 行），请改成 { \"key\": {\"label\":\"…\",\"default\":\"…\"} }" % vj.get_error_line()}
	c["variables"] = vj.data
	var sj := JSON.new()
	if sj.parse(_f_spec.text) != OK or typeof(sj.data) != TYPE_DICTIONARY:
		return {"_error": "技术规格 JSON 解析失败（第 %d 行）" % sj.get_error_line()}
	c["spec"] = sj.data
	return c


func _on_card_field_edited() -> void:
	if _loading_prompt:
		return
	# 变量或规格 JSON 被编辑时，实时刷新变量表单/预览（解析失败则保持旧表单，保存时再提示）
	var vj := JSON.new()
	if vj.parse(_f_vars.text) == OK and typeof(vj.data) == TYPE_DICTIONARY:
		var oldvals := _collect_var_values()
		_loading_prompt = true
		_rebuild_vars_form({"variables": vj.data})
		for k in _var_edits.keys():
			if oldvals.has(k):
				(_var_edits[k] as LineEdit).text = str(oldvals[k])
		_loading_prompt = false
		_update_prompt_preview()


func _update_prompt_preview() -> void:
	var c := _current_card
	if c.is_empty():
		return
	var vals := _collect_var_values()
	var rendered := Prompts.render_card(c, vals)
	_set_preview_texts(str(rendered["positive_zh"]), str(rendered["positive_en"]), str(rendered["negative_zh"]), str(rendered["negative_en"]))


func _set_preview_texts(zh: String, en: String, nzh: String, nen: String) -> void:
	if _pv_pos_zh != null:
		_pv_pos_zh.text = zh
		_pv_pos_en.text = en
		_pv_neg_zh.text = nzh
		_pv_neg_en.text = nen


func _copy_rendered(field: String, label: String) -> void:
	if _current_card.is_empty():
		_emit_status("没有选中的配方卡", true)
		return
	var rendered := Prompts.render_card(_current_card, _collect_var_values())
	var txt := str(rendered.get(field, ""))
	DisplayServer.clipboard_set(txt)
	_emit_status("已复制%s（%d 字符）到剪贴板" % [label, txt.length()], false)


func _on_prompt_save() -> void:
	var card := _collect_card_from_editor()
	if card.has("_error"):
		_emit_status("保存配方卡失败：%s" % str(card["_error"]), true)
		return
	var l1 := str(card.get("folder1", Library.DEFAULT_L1))
	var l2 := str(card.get("folder2", Library.DEFAULT_L2))
	var res: Dictionary = Prompts.save_card(card)
	if not bool(res.get("ok", false)):
		_emit_status("保存配方卡失败：%s" % str(res.get("error", "未知错误")), true)
		return
	_ensure_dir_in_index(l1, l2)
	_load_prompt_cards()
	_current_card = card
	# 保存后左侧统一目录跳到这张卡所属目录，三个子页一起联动
	_sel_l1 = l1
	_sel_l2 = l2
	_tree_sel_kind = "l2"
	_refresh_library_tree("", true)
	_refresh_prompt_list(str(card.get("id", "")))
	_emit_status("配方卡已保存：%s（%s · 目录 %s / %s）" % [str(card.get("title", "")), str(card.get("id", "")), l1, l2], false)


func _on_prompt_new() -> void:
	var td := _current_target_dir()
	_load_prompt_cards()
	var c: Dictionary = Prompts.new_card()
	c["folder1"] = td[0]
	c["folder2"] = td[1]
	_current_card = c
	_load_card_into_editor(c)
	_emit_status("已创建新配方卡草稿 %s（默认归入左侧目录 %s / %s）：编辑后点“保存配方卡”写入提示词库" % [str(c.get("id", "")), td[0], td[1]], false)


func _on_prompt_delete() -> void:
	if _current_card.is_empty():
		return
	var cid := str(_current_card.get("id", ""))
	var res: Dictionary = Prompts.delete_user_card(cid)
	if not bool(res.get("ok", false)):
		_emit_status("移除/还原失败：%s" % str(res.get("error", "")), true)
		return
	_load_prompt_cards()
	_current_card = {}
	_refresh_library_tree("", true)
	_refresh_prompt_list("")
	_emit_status("已移除用户卡覆盖/新建卡：%s（内置卡回到内置版本，用户新建卡消失）" % cid, false)


## 把当前编辑的配方卡移到左侧统一目录当前选中的一级/二级目录（v2.2.1）
func _on_prompt_move_to_selected_dir() -> void:
	if _current_card.is_empty():
		_emit_status("没有选中的配方卡", true)
		return
	if _tree_sel_kind != "l1" and _tree_sel_kind != "l2" and _tree_sel_kind != "pack":
		_emit_status("请先在左侧统一目录点选一个一级/二级目录，再点“归入左侧选中目录”", true)
		return
	var card := _collect_card_from_editor()
	if card.has("_error"):
		_emit_status("归入目录失败：%s" % str(card["_error"]), true)
		return
	var td := _current_target_dir()
	var old_dir := "%s / %s" % [str(card.get("folder1", "")), str(card.get("folder2", ""))]
	card["folder1"] = td[0]
	card["folder2"] = td[1]
	var res: Dictionary = Prompts.save_card(card)
	if not bool(res.get("ok", false)):
		_emit_status("归入目录失败：%s" % str(res.get("error", "")), true)
		return
	_ensure_dir_in_index(td[0], td[1])
	_load_prompt_cards()
	_current_card = card
	_sel_l1 = td[0]
	_sel_l2 = td[1]
	_tree_sel_kind = "l2"
	_refresh_library_tree("", true)
	_refresh_prompt_list(str(card.get("id", "")))
	_emit_status("已把配方卡《%s》从 %s 归入目录 %s / %s" % [str(card.get("title", "")), old_dir, td[0], td[1]], false)


func _on_prompt_toggle_favorite() -> void:
	var card := _collect_card_from_editor()
	if card.has("_error"):
		_emit_status("收藏前请先修正 JSON：%s" % str(card["_error"]), true)
		return
	card["favorite"] = not bool(card.get("favorite", false))
	var res: Dictionary = Prompts.save_card(card)
	if not bool(res.get("ok", false)):
		_emit_status("收藏状态保存失败：%s" % str(res.get("error", "")), true)
		return
	_load_prompt_cards()
	_current_card = card
	_refresh_prompt_list(str(card.get("id", "")))
	_emit_status("配方卡《%s》已%s" % [str(card.get("title", "")), "收藏" if bool(card["favorite"]) else "取消收藏"], false)


func _ensure_current_card_from_editor() -> Dictionary:
	if _current_card.is_empty():
		return {}
	var card := _collect_card_from_editor()
	if card.has("_error"):
		_emit_status("当前配方卡 JSON 有误：%s" % str(card["_error"]), true)
		return {}
	return card


func _export_prompts_md(path: String) -> Dictionary:
	var res: Dictionary = Prompts.export_markdown(_cards, path)
	if bool(res.get("ok", false)):
		_emit_status("已导出 Markdown：%s（%d 张配方卡）" % [path, int(res.get("count", 0))], false)
	else:
		_emit_status("导出 Markdown 失败：%s" % str(res.get("error", "")), true)
	return res


func _export_prompts_json(path: String) -> Dictionary:
	var res: Dictionary = Prompts.export_json(_cards, path)
	if bool(res.get("ok", false)):
		_emit_status("已导出 JSON：%s（%d 张配方卡）" % [path, int(res.get("count", 0))], false)
	else:
		_emit_status("导出 JSON 失败：%s" % str(res.get("error", "")), true)
	return res


# ── 文件对话框统一入口 ────────────────────────────────────────

func _open_fd(kind: String) -> void:
	_fd_kind = kind
	_fd.clear_filters()
	_fd.current_dir = ProjectSettings.globalize_path("res://")
	match kind:
		"slot_import":
			var s: Dictionary = _slot_catalog[_slot_selected]
			_fd.title = "选择文件替换槽位：%s（%s）" % [str(s["label"]), str(s["kind"])]
			_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			_fd.current_dir = ProjectSettings.globalize_path("res://addons/character_studio/stage/samples")
			if str(s["kind"]) == "glb" or str(s["kind"]) == "role_glb":
				_fd.add_filter("*.glb,*.gltf", "GLB / glTF 模型")
			else:
				_fd.add_filter("*.png,*.jpg,*.jpeg", "PNG / JPG 贴图")
		"pack_import":
			_fd.title = "导入 .guofengpack.zip"
			_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			_fd.current_dir = ProjectSettings.globalize_path("res://addons/character_studio/stage/samples/packs")
			_fd.add_filter("*.guofengpack.zip,*.zip", "国风资源包")
		"pack_export":
			_fd.title = "导出 .guofengpack.zip"
			_fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			Packs.write_bytes(Packs.EXPORT_DIR.path_join(".keep"), PackedByteArray())
			_fd.current_dir = ProjectSettings.globalize_path(Packs.EXPORT_DIR)
			var slug := str(_pack.get("name", "guofeng_pack")).validate_filename().replace(" ", "_")
			if slug == "":
				slug = "guofeng_pack"
			_fd.current_file = "%s_v%s.guofengpack.zip" % [slug, str(_pack.get("version", "0.1.0")).validate_filename()]
			_fd.add_filter("*.zip", "国风资源包")
		"prompt_md":
			_fd.title = "导出提示词库 Markdown"
			_fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_prompt_export_dir()
			_fd.current_file = "guofeng_prompts.md"
			_fd.add_filter("*.md", "Markdown")
		"prompt_json":
			_fd.title = "导出提示词库 JSON"
			_fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_prompt_export_dir()
			_fd.current_file = "guofeng_prompts.json"
			_fd.add_filter("*.json", "JSON")
		"ref_image":
			_fd.title = "选择参考图（仅登记路径）"
			_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			_fd.add_filter("*.png,*.jpg,*.jpeg", "图片")
		"result_image":
			_fd.title = "选择结果图（仅登记路径）"
			_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			_fd.add_filter("*.png,*.jpg,*.jpeg", "图片")
	_fd.popup_centered()


func _prompt_export_dir() -> void:
	Packs.write_bytes(PROMPT_EXPORT_DIR.path_join(".keep"), PackedByteArray())
	_fd.current_dir = ProjectSettings.globalize_path(PROMPT_EXPORT_DIR)


func _on_file_selected(path: String) -> void:
	var res_path := _to_res_path(path)
	match _fd_kind:
		"slot_import":
			_import_slot_file(res_path)
		"pack_import":
			_import_pack_from(res_path)
		"pack_export":
			if not res_path.to_lower().ends_with(".zip"):
				res_path += ".guofengpack.zip"
			_export_pack_to(res_path)
		"prompt_md":
			if not res_path.to_lower().ends_with(".md"):
				res_path += ".md"
			_export_prompts_md(res_path)
		"prompt_json":
			if not res_path.to_lower().ends_with(".json"):
				res_path += ".json"
			_export_prompts_json(res_path)
		"ref_image":
			_f_ref.text = res_path
			if not _current_card.is_empty():
				_current_card["ref_image"] = res_path
			_thumb_ref.texture = _load_raw_texture(res_path)
			_emit_status("已登记参考图路径：%s（点“保存配方卡”后持久化）" % res_path, false)
		"result_image":
			_f_result.text = res_path
			if not _current_card.is_empty():
				_current_card["result_image"] = res_path
			_thumb_result.texture = _load_raw_texture(res_path)
			_emit_status("已登记结果图路径：%s（点“保存配方卡”后持久化）" % res_path, false)


# ── 供离线测试/截图直接调用的公共方法 ───────────────────────────

func show_subtab(index: int) -> void:
	_switch_subtab(index)


func get_pack() -> Dictionary:
	return _pack


func get_pack_base_dir() -> String:
	return _pack_base_dir


func get_active_library_id() -> String:
	return _active_library_id


func programmatic_add_l1(l1: String) -> Dictionary:
	_folder_name_edit.text = l1
	_tree_sel_kind = "root"
	_on_add_l1_folder()
	var idx: Dictionary = Library.read_index()
	for fv in idx.get("folders", []):
		if typeof(fv) == TYPE_DICTIONARY and str(fv["l1"]) == l1 and str(fv["l2"]) == Library.DEFAULT_L2:
			return {"ok": true, "l1": l1, "l2": Library.DEFAULT_L2}
	return {"ok": false, "error": "未找到新建的一级目录"}


func programmatic_add_l2(l1: String, l2: String) -> Dictionary:
	_sel_l1 = l1
	_tree_sel_kind = "l1"
	_folder_name_edit.text = l2
	_on_add_l2_folder()
	var idx: Dictionary = Library.read_index()
	if Library.folder_exists(idx, l1, l2):
		return {"ok": true, "l1": l1, "l2": l2}
	return {"ok": false, "error": "未找到新建的二级目录"}


func programmatic_move_active_to(l1: String, l2: String) -> Dictionary:
	_sel_l1 = l1
	_sel_l2 = l2
	_tree_sel_kind = "l2"
	_on_move_active_pack()
	var idx: Dictionary = Library.read_index()
	var e: Dictionary = Library.find_entry(idx, _active_library_id)
	return {"ok": not e.is_empty() and str(e.get("l1", "")) == l1 and str(e.get("l2", "")) == l2, "entry": e}


func programmatic_select_library_pack(entry_id: String) -> Dictionary:
	if entry_id == _active_library_id:
		return {"ok": true, "skipped": true}
	return _activate_library_pack(entry_id)


## l1/l2 都为空 = 全部目录；只给 l1 = 筛选一级下全部二级；都给 = 精确二级目录（左侧统一目录树同步选中）
func programmatic_filter_prompt_folder(l1: String, l2: String) -> void:
	if l1 == "" and l2 == "":
		_tree_sel_kind = "root"
		_sel_l1 = Library.DEFAULT_L1
		_sel_l2 = Library.DEFAULT_L2
	elif l2 == "":
		_tree_sel_kind = "l1"
		_sel_l1 = l1
		_sel_l2 = _default_l2_for_l1(l1)
	else:
		_tree_sel_kind = "l2"
		_sel_l1 = l1
		_sel_l2 = l2
	_refresh_library_tree("", true)
	_refresh_prompt_list(str(_current_card.get("id", "")))


func get_directory_state() -> Dictionary:
	var scope := _prompt_folder_scope()
	return {
		"kind": _tree_sel_kind,
		"l1": _sel_l1,
		"l2": _sel_l2,
		"active_library_id": _active_library_id,
		"scope_l1": scope[0],
		"scope_l2": scope[1],
		"visible_prompt_count": _filtered.size(),
		"visible_prompt_ids": get_visible_prompt_ids(),
		"slot_dir_label": _slot_dir_label.text if _slot_dir_label != null else "",
		"prompt_dir_label": _prompt_dir_label.text if _prompt_dir_label != null else "",
	}


func get_visible_prompt_ids() -> Array[String]:
	var out: Array[String] = []
	for c in _filtered:
		out.append(str(c.get("id", "")))
	return out


## 供测试/离线调用：把某张配方卡移到指定目录并刷新统一目录联动（相当于左侧选中目录 + 点“归入左侧选中目录”）
func programmatic_move_card_to_dir(card_id: String, l1: String, l2: String) -> Dictionary:
	var cards: Array = Prompts.load_cards()
	var target: Dictionary = {}
	for c in cards:
		if str(c.get("id", "")) == card_id:
			target = (c as Dictionary).duplicate(true)
			break
	if target.is_empty():
		return {"ok": false, "error": "找不到配方卡：%s" % card_id}
	var old_dir := "%s / %s" % [str(target.get("folder1", "")), str(target.get("folder2", ""))]
	target["folder1"] = l1
	target["folder2"] = l2
	var res: Dictionary = Prompts.save_card(target)
	if not bool(res.get("ok", false)):
		return {"ok": false, "error": str(res.get("error", ""))}
	_ensure_dir_in_index(l1, l2)
	programmatic_filter_prompt_folder(l1, l2)
	_load_prompt_cards()
	_refresh_library_tree("", true)
	_refresh_prompt_list(card_id)
	return {"ok": true, "old_dir": old_dir, "new_dir": "%s / %s" % [l1, l2], "card": target}


func get_cards() -> Array:
	return _cards


func get_slot_catalog() -> Array:
	return _slot_catalog


func select_slot_by_key(key: String) -> bool:
	for i in range(_slot_catalog.size()):
		if str(_slot_catalog[i]["key"]) == key:
			_select_slot(i)
			return true
	return false


func programmatic_import_slot(slot_key: String, path: String) -> Dictionary:
	if not select_slot_by_key(slot_key):
		return {"ok": false, "error": "未知槽位 " + slot_key}
	return _import_slot_file(path)


func programmatic_clear_slot(slot_key: String) -> void:
	if select_slot_by_key(slot_key):
		_on_clear_current_slot()


func programmatic_validate_pack() -> void:
	_on_pack_validate()


func programmatic_export_pack(path: String) -> Dictionary:
	return _export_pack_to(path)


func programmatic_import_pack(path: String) -> Dictionary:
	return _import_pack_from(path)


func programmatic_select_card(card_id: String) -> bool:
	for i in range(_cards.size()):
		if str(_cards[i].get("id", "")) == card_id:
			var tf := "全部"
			if _prompt_type_opt.selected >= 0:
				tf = _prompt_type_opt.get_item_text(_prompt_type_opt.selected)
			var fpair := _prompt_folder_scope()
			_filtered = Prompts.filter_cards(_cards, tf, _prompt_keyword_edit.text, _prompt_fav_check.button_pressed, fpair[0], fpair[1])
			# 若筛选把目标卡过滤掉，清空筛选（含统一目录筛选）
			var found := false
			for c in _filtered:
				if str(c.get("id", "")) == card_id:
					found = true
					break
			if not found:
				_prompt_type_opt.select(0)
				_prompt_keyword_edit.text = ""
				_prompt_fav_check.set_pressed_no_signal(false)
				_tree_sel_kind = "root"
				_sel_l1 = Library.DEFAULT_L1
				_sel_l2 = Library.DEFAULT_L2
				_refresh_library_tree("", true)
			_refresh_prompt_list(card_id)
			return true
	return false


func programmatic_export_prompts_md(path: String) -> Dictionary:
	return _export_prompts_md(path)


func programmatic_export_prompts_json(path: String) -> Dictionary:
	return _export_prompts_json(path)


func programmatic_get_rendered(card_id: String, values: Dictionary = {}) -> Dictionary:
	for c in _cards:
		if str(c.get("id", "")) == card_id:
			var vals: Dictionary = Prompts.default_values(c)
			for k in values.keys():
				vals[k] = values[k]
			return Prompts.render_card(c, vals)
	return {}