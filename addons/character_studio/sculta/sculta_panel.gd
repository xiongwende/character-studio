@tool
extends Control
const CsJobQueue := preload("res://addons/character_studio/core/job_queue.gd")
const CsModelHistory := preload("res://addons/character_studio/core/model_history.gd")
const CsCharacterSummary := preload("res://addons/character_studio/core/character_summary.gd")
const RoleRigBridge := preload("res://addons/character_studio/rig3d/role_rig_bridge.gd")
## CharacterStudio v2.1 · 建模·烘焙工坊面板
## 两个子页：
##  1) Sculta 建模：模板脚本（可改）→ Sculta 严格校验 → GLB + 预览 PNG → 四视图 / Hullyeah 网格处理+碰撞壳 / 写入舞台模型槽；
##  2) 3D→2D 烘焙：选角色与动作 → 正交透明底逐帧实拍 → 192×288 四向序列帧、图集、静帧与 manifest；附 BoneDry 骨骼行走样张。

signal status_message(text: String, is_error: bool)
signal assets_changed
signal full_mode_changed(on: bool)
signal request_open_ai(context: Dictionary)

const Bridge := preload("res://addons/character_studio/sculta/sculta_bridge.gd")
const BakerScript := preload("res://addons/character_studio/bake3d/sprite_baker.gd")
const VectorPanelScript := preload("res://addons/character_studio/vector3d/vector_panel.gd")
const UiKit := preload("res://addons/character_studio/ui/cs_ui_kit.gd")
const ROLE_CHOICES: Array = [["ahe", "阿禾"], ["res_gu", "顾婶"]]
const RoleLibrary := preload("res://addons/character_studio/bake3d/role_library.gd")
const ToonPreset := preload("res://addons/character_studio/bake3d/toon_preset.gd")

var _subtab := 0
var _subtab_buttons: Array[Button] = []
var _subtab_button_pages: Array[int] = []
var _sub_pages: Array[Control] = []
var vector_panel = null
var _template_opt: OptionButton
var _script_edit: TextEdit
var _out_name_edit: LineEdit
var _model_preview: TextureRect
var _model_summary: Label
var _model_log: TextEdit
var _install_btn: Button
var _hull_btn: Button
var _btn_generate: Button
var _btn_views: Button
var _bake_role_opt: OptionButton
var _action_checks: Dictionary = {}
var _bake_preview: TextureRect
var _bake_result: Label
var _bake_note: Label
var _btn_bake: Button
var _btn_bonedry: Button
var _btn_open_dir: Button
var _baker = null
# v2.2：烘焙参数 / 真骨骼 / 队列 / 历史回退
var _bake_cell_opt: OptionButton
var _bake_custom_row: HBoxContainer
var _bake_custom_w_spin: SpinBox
var _bake_custom_h_spin: SpinBox
var _bake_cell_hint: Label
var _bake_advanced_btn: Button
var _bake_advanced_box: VBoxContainer
var _bake_more_btn: Button
var _bake_more_box: VBoxContainer
var _bake_dirs_opt: OptionButton
var _bake_style_opt: OptionButton
var _bake_toon_opt: OptionButton
var _bake_assembly_path := ""
var _bake_assembly_edit: LineEdit
var _bake_role_ids: Array[String] = ["ahe", "res_gu"]
var _bake_role_row: HBoxContainer
var _bake_role_invalid_label: Label
var _bake_role_scan: Dictionary = {}
var _bake_use_rig_chk: CheckBox
var _bake_autofit_chk: CheckBox
var _bake_frames: Dictionary = {}
var _bake_fps: Dictionary = {}
var _bake_margin_spin: SpinBox
var _bake_ss_spin: SpinBox
var _bake_pitch_spin: SpinBox
var _bake_light_yaw_spin: SpinBox
var _bake_light_pitch_spin: SpinBox
var _btn_rig: Button
var _btn_queue_add: Button
var _btn_queue_start: Button
var _btn_queue_cancel: Button
var _btn_queue_preset: Button
var _q_chk_bake: CheckBox
var _q_chk_rig: CheckBox
var _q_chk_models: CheckBox
var _queue_label: Label
var _queue = null
var _bake_history_label: Label
var _btn_bake_revert: Button
var _bake_source_label: Label
var _model_history_label: Label
var _btn_model_revert: Button

var _current_template_id := "jiangnan_shop"
var _last_sculta: Dictionary = {}
var _last_hullyeah: Dictionary = {}
var _last_bonedry: Dictionary = {}
var _last_bake: Dictionary = {}
var _built := false

# v2.5：分级界面 / 模板卡片 / 烘焙预览播放
var _full_on := false
var _model_inspector: ScrollContainer
var _bake_inspector: ScrollContainer
var _model_full_btn: Button
var _bake_full_btn: Button
var _template_cards: Dictionary = {}
var _role_cards: Dictionary = {}
var _bake_role_status_label: Label
var _model_preview_box: PanelContainer
var _bake_preview_box: PanelContainer
var _bake_empty_hint: Label
var _bake_view_opt: OptionButton
var _bake_view_dir_opt: OptionButton
var _bake_play_btn: Button
var _bake_play_info: Label
var _syncing_preview_opts := false
var _preview_playing := true
var _preview_action := "overview"
var _preview_dir := "down"
var _preview_frames := 6
var _preview_fps := 8.0
var _preview_frame_idx := 0
var _preview_timer := 0.0
var _preview_atlas: AtlasTexture
var _preview_cell := Vector2i(192, 288)
var _preview_row := 1
var _preview_action_label := "行走"
var _preview_dir_label := "朝下"
var _bake_manifest_cache: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ensure_built()
	_ensure_queue()
	_refresh_bake_history_ui()
	_refresh_model_history_ui()


func _ensure_queue() -> void:
	if _queue != null and is_instance_valid(_queue):
		return
	_queue = CsJobQueue.new()
	_queue.name = "JobQueue"
	add_child(_queue)
	_queue.job_started.connect(_on_queue_job_started)
	_queue.job_progress.connect(_on_queue_job_progress)
	_queue.job_finished.connect(_on_queue_job_finished)
	_queue.queue_finished.connect(_on_queue_finished)
	_queue.status_changed.connect(_on_queue_status_changed)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	root.add_child(bar)
	var title := Label.new()
	title.text = "建模·烘焙工坊"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("#d8c08a"))
	bar.add_child(title)
	var group := ButtonGroup.new()
	# 视觉顺序：① 3D 建模（page 0）→ ② 3D→2D 烘焙（page 1）→ ③ 矢量设定（可选，page 2）；
	# 默认就在 3D 建模，矢量设定是可选前置步骤而不是必做步骤；保留旧 page 索引兼容既有跳转与测试。
	var sub_defs := [
		[0, "① 3D 建模", "① 主流程：Sculta 建模（.sculta → GLB + PNG），不用矢量稿也能直接做"],
		[1, "② 3D→2D 烘焙", "② 主流程：3D→2D 烘焙（行走图 / 序列帧 / 静帧），不用矢量稿也能直接做"],
		[2, "③ 矢量设定（可选）", "③ 可选前置：有干净的四格 SVG 矢量稿更好；导出 3D 输入图 → 导入 GLB / 本地模拟图生 3D。不做也不影响主流程"],
	]
	for sd in sub_defs:
		var b := Button.new()
		b.text = str(sd[1])
		b.tooltip_text = str(sd[2])
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 30)
		b.pressed.connect(_on_subtab_pressed.bind(int(sd[0])))
		bar.add_child(b)
		_subtab_buttons.append(b)
		_subtab_button_pages.append(int(sd[0]))
	var st := Bridge.tool_status()
	var st_label := Label.new()
	st_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	st_label.add_theme_font_size_override("font_size", 11)
	st_label.modulate = Color(1, 1, 1, 0.65)
	st_label.text = "Sculta:%s  Hullyeah:%s  BoneDry:%s" % ["✓" if st["sculta"] else "✗", "✓" if st["hullyeah"] else "✗", "✓" if st["bonedry"] else "✗"]
	bar.add_child(st_label)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(stack)
	_sub_pages.append(_build_model_page())
	_sub_pages.append(_build_bake_page())
	vector_panel = VectorPanelScript.new()
	vector_panel.name = "Vector3DPanel"
	vector_panel.status_message.connect(func(text: String, is_err: bool): status_message.emit(text, is_err))
	vector_panel.assets_changed.connect(func(): assets_changed.emit())
	vector_panel.request_open_bake.connect(_on_vector_open_bake)
	vector_panel.request_open_ai.connect(func(ctx: Dictionary): request_open_ai.emit(ctx))
	_sub_pages.append(vector_panel)
	for p in _sub_pages:
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stack.add_child(p)
	show_subtab(0)


func _build_model_page() -> Control:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	page.add_child(head)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	head.add_child(title_box)
	title_box.add_child(UiKit.make_label("3D 建模 · 选模板就能出模型", 17, UiKit.C_GOLD))
	title_box.add_child(UiKit.make_hint("看中左边哪个模板，点卡片下面的按钮选中 → 点右上角【生成模型 + 预览图】。想改脚本、出四视图或做碰撞壳，再展开【完整检查器】。", 12))
	_model_full_btn = UiKit.make_toggle_btn("完整检查器 ▸", 32)
	_model_full_btn.tooltip_text = "展开模板脚本编辑器、四视图、Hullyeah 碰撞壳、写入舞台模型槽、历史回退与日志"
	_model_full_btn.toggled.connect(_on_model_full_btn_toggled)
	_model_full_btn.visible = false  # 统一由主壳顶部栏的【完整检查器】控制
	head.add_child(_model_full_btn)
	_btn_generate = UiKit.make_primary_btn("生成模型 + 预览图", 34)
	_btn_generate.tooltip_text = "校验当前模板脚本并生成 GLB + 预览 PNG（旧按钮文案：校验并生成 GLB + 预览 PNG）"
	_btn_generate.pressed.connect(_on_generate_pressed)
	head.add_child(_btn_generate)

	var body := HBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	page.add_child(body)

	# 左栏：模板卡片画廊
	var left_scroll := ScrollContainer.new()
	left_scroll.custom_minimum_size = Vector2(258, 0)
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 7)
	left_scroll.add_child(left)
	left.add_child(UiKit.make_section("① 选模板"))
	for t in Bridge.TEMPLATES:
		var tid := str(t["id"])
		var tlabel := str(t["label"])
		var card := UiKit.make_card(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 10, 8.0)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)
		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(226, 112)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		cv.add_child(thumb)
		cv.add_child(UiKit.make_label(tlabel, 14, UiKit.C_TEXT_HI))
		cv.add_child(UiKit.make_hint(_template_plain_desc(tid), 11))
		var pick := UiKit.make_btn("选这个模板", 30)
		pick.pressed.connect(_on_template_card_pressed.bind(tid))
		cv.add_child(pick)
		left.add_child(card)
		_template_cards[tid] = {"btn": pick, "thumb": thumb, "panel": card, "label": tlabel}

	var out_card := UiKit.make_card(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 8, 8.0)
	left.add_child(out_card)
	var out_box := VBoxContainer.new()
	out_box.add_theme_constant_override("separation", 5)
	out_card.add_child(out_box)
	out_box.add_child(UiKit.make_section("② 输出名字"))
	_out_name_edit = LineEdit.new()
	_out_name_edit.text = "jiangnan_shop"
	_out_name_edit.placeholder_text = "输出文件名字（英文/数字/下划线）"
	_out_name_edit.tooltip_text = "输出到 build/stage_studio/sculta/exports/<输出名>.glb 与 .png"
	out_box.add_child(_out_name_edit)
	out_box.add_child(UiKit.make_hint("生成后会得到：GLB 模型 + 预览 PNG，放在 build/stage_studio/sculta/exports/。", 11))

	# 中栏：模型预览 + 摘要
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 5)
	body.add_child(mid)
	_model_preview_box = PanelContainer.new()
	_model_preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_preview_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_model_preview_box.custom_minimum_size = Vector2(320, 240)
	_model_preview_box.add_theme_stylebox_override("panel", UiKit.sb(Color("#0f1315"), UiKit.C_BORDER, 8, 2.0, 2.0))
	mid.add_child(_model_preview_box)
	_model_preview = TextureRect.new()
	UiKit.configure_preview_bg(_model_preview)
	_model_preview.custom_minimum_size = Vector2(300, 220)
	_model_preview_box.add_child(_model_preview)
	_model_summary = UiKit.make_hint("选一个模板，点【生成模型 + 预览图】。已有预览会直接显示在这里。", 12, UiKit.C_TEXT)
	_model_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(_model_summary)

	# 右栏：完整检查器（默认收起）
	_model_inspector = ScrollContainer.new()
	_model_inspector.custom_minimum_size = Vector2(348, 0)
	_model_inspector.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_model_inspector.visible = false
	body.add_child(_model_inspector)
	var insp := VBoxContainer.new()
	insp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp.add_theme_constant_override("separation", 6)
	_model_inspector.add_child(insp)

	insp.add_child(UiKit.make_section("完整检查器 · 模板脚本（高级）"))
	var row_t := HBoxContainer.new()
	row_t.add_child(UiKit.make_label("模板", 12, UiKit.C_MUTED))
	_template_opt = OptionButton.new()
	_template_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(Bridge.TEMPLATES.size()):
		_template_opt.add_item(str(Bridge.TEMPLATES[i]["label"]), i)
	_template_opt.item_selected.connect(_on_template_selected)
	row_t.add_child(_template_opt)
	insp.add_child(row_t)
	insp.add_child(UiKit.make_hint("Sculta-Pipe 脚本可编辑；语法：name = source | op | op，Z 向上，1 单位 = 1 米；--strict 要求每个具名部件水密。", 11))
	_script_edit = TextEdit.new()
	_script_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_script_edit.custom_minimum_size = Vector2(0, 230)
	_script_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	_script_edit.add_theme_font_size_override("font_size", 12)
	insp.add_child(_script_edit)

	insp.add_child(UiKit.make_sep())
	insp.add_child(UiKit.make_section("更多建模操作（旧功能全保留）"))
	_btn_views = UiKit.make_btn("四视图（front / right / top / iso）", 30)
	_btn_views.pressed.connect(_on_views_pressed)
	insp.add_child(_btn_views)
	_hull_btn = UiKit.make_btn("Hullyeah：网格整理 + 碰撞壳 .tscn", 30)
	_hull_btn.tooltip_text = "焊接/修法线/减面到 3000 三角/UV 打包/每构件凸包 → _ready.glb + _collision.tscn（Godot StaticBody3D）+ 预览 PNG"
	_hull_btn.pressed.connect(_on_hullyeah_pressed)
	insp.add_child(_hull_btn)
	_install_btn = UiKit.make_btn("写入舞台模型槽", 30)
	_install_btn.tooltip_text = "铺面写入 assets/art/stage/models/model_shop.glb 并更新 manifest；其余模板写入 models/<名字>.glb"
	_install_btn.pressed.connect(_on_install_pressed)
	insp.add_child(_install_btn)

	_model_history_label = Label.new()
	_model_history_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_model_history_label.add_theme_font_size_override("font_size", 11)
	_model_history_label.add_theme_color_override("font_color", UiKit.C_MUTED)
	_model_history_label.text = "模型槽历史：尚无记录"
	insp.add_child(_model_history_label)
	_btn_model_revert = UiKit.make_btn("回退上一版模型槽", 28)
	_btn_model_revert.disabled = true
	_btn_model_revert.tooltip_text = "把上一份覆盖前自动备份的 GLB 恢复到舞台模型槽（回退前会先快照当前版本）"
	_btn_model_revert.pressed.connect(_on_model_revert_pressed)
	insp.add_child(_btn_model_revert)

	_model_log = TextEdit.new()
	_model_log.editable = false
	_model_log.custom_minimum_size = Vector2(0, 110)
	_model_log.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_model_log.add_theme_font_size_override("font_size", 11)
	insp.add_child(_model_log)
	insp.add_child(UiKit.make_hint("产出目录：build/stage_studio/sculta/exports/ ｜ 工具：tools/sculta（Sculta 0.4.7 npm/WASM，Node 运行）· tools/ecosystem/hullyeah（0.4.0，原生 exe）", 11))

	_refresh_template_thumbs()
	return page


func _template_plain_desc(tid: String) -> String:
	match tid:
		"jiangnan_shop":
			return "江南小店：白墙黛瓦的临街铺面，带屋檐和匾额。"
		"festival_lantern":
			return "节日灯笼：红灯笼挂饰，适合街边和节庆布置。"
		"stone_archway":
			return "青石牌坊：街口牌坊，带石柱和横梁。"
		"tea_stand":
			return "路边茶摊：小摊位，带桌案和棚顶。"
	return "Sculta 参数化模板，可生成 GLB 与预览图。"


func _load_tex_into(tr: TextureRect, res_path: String) -> bool:
	if tr == null:
		return false
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return false
	var img := Image.load_from_file(abs_path)
	if img == null:
		return false
	tr.texture = ImageTexture.create_from_image(img)
	return true


func _refresh_template_thumbs() -> void:
	for tid in _template_cards.keys():
		var d: Dictionary = _template_cards[tid]
		var thumb: TextureRect = d["thumb"] as TextureRect
		var png := Bridge.EXPORT_DIR.path_join(str(tid) + ".png")
		_load_tex_into(thumb, png)


func _refresh_template_card_styles(active_id: String) -> void:
	for tid in _template_cards.keys():
		var d: Dictionary = _template_cards[tid]
		var b: Button = d["btn"] as Button
		var is_on := str(tid) == active_id
		b.text = "✓ 已选中这个模板" if is_on else "选这个模板"
		UiKit.apply_btn(b, false, is_on)


func _on_template_card_pressed(tid: String) -> void:
	select_template(tid)
	status_message.emit("已选模板：%s（点右上角【生成模型 + 预览图】开始）" % _template_plain_label(tid), false)


func _template_plain_label(tid: String) -> String:
	for t in Bridge.TEMPLATES:
		if str(t["id"]) == tid:
			return str(t["label"])
	return tid


func _on_model_full_btn_toggled(on: bool) -> void:
	set_full_mode(on)
	full_mode_changed.emit(_full_on)


func set_full_mode(on: bool) -> void:
	_full_on = on
	_sync_full_controls()


func is_full_mode() -> bool:
	return _full_on


func _sync_full_controls() -> void:
	if _model_inspector != null:
		_model_inspector.visible = _full_on and _subtab == 0
	if _bake_inspector != null:
		_bake_inspector.visible = _full_on and _subtab == 1
	for pair in [[_model_full_btn, "建模"], [_bake_full_btn, "烘焙"]]:
		var b: Button = pair[0] as Button
		if b == null:
			continue
		b.set_pressed_no_signal(_full_on)
		b.text = "收起完整检查器 ▾" if _full_on else "完整检查器 ▸"
		UiKit.apply_toggle(b, _full_on)

func _build_bake_page() -> Control:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	page.add_child(head)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	head.add_child(title_box)
	title_box.add_child(UiKit.make_label("3D → 2D 行走图", 17, UiKit.C_GOLD))
	title_box.add_child(UiKit.make_hint("三步：① 选角色 → ② 选清晰度/画风 → ③ 点【一键生成行走图】。进入这页就会先显示已有成品，右边可以直接播放待机/行走/小跑和四个方向。", 12))
	_bake_full_btn = UiKit.make_toggle_btn("完整检查器 ▸", 32)
	_bake_full_btn.tooltip_text = "展开真骨骼绑定、高级参数、批量队列、历史回退和运行说明（旧功能全部保留）"
	_bake_full_btn.toggled.connect(_on_bake_full_btn_toggled)
	_bake_full_btn.visible = false  # 统一由主壳顶部栏的【完整检查器】控制
	head.add_child(_bake_full_btn)

	var body := HBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	page.add_child(body)

	# 左栏：三步卡
	var left_scroll := ScrollContainer.new()
	left_scroll.custom_minimum_size = Vector2(282, 0)
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	left_scroll.add_child(left)

	left.add_child(UiKit.make_section("① 选角色"))
	var role_row := HBoxContainer.new()
	role_row.add_theme_constant_override("separation", 6)
	left.add_child(role_row)
	_bake_role_row = role_row
	_bake_role_ids = ["ahe", "res_gu"]
	_rebuild_role_cards()
	_bake_role_status_label = UiKit.make_hint("进入本页会先读取已有行走图成品。", 11, UiKit.C_BLUE)
	left.add_child(_bake_role_status_label)
	var refresh_row := HBoxContainer.new()
	refresh_row.add_theme_constant_override("separation", 6)
	left.add_child(refresh_row)
	var btn_refresh_roles := UiKit.make_btn("刷新角色库", 26)
	btn_refresh_roles.tooltip_text = "重新扫描 res://characters 与插件 characters 目录，刷新外部角色卡并显示未通过校验的原因"
	btn_refresh_roles.pressed.connect(_on_refresh_roles_pressed)
	refresh_row.add_child(btn_refresh_roles)
	_bake_role_invalid_label = UiKit.make_hint("", 11, UiKit.C_RED)
	_bake_role_invalid_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bake_role_invalid_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_row.add_child(_bake_role_invalid_label)
	_update_invalid_role_hint()

	var q_card := UiKit.make_card(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 8, 8.0)
	left.add_child(q_card)
	var q_box := VBoxContainer.new()
	q_box.add_theme_constant_override("separation", 5)
	q_card.add_child(q_box)
	q_box.add_child(UiKit.make_section("② 选清晰度 / 画风"))
	var cell_row := HBoxContainer.new()
	cell_row.add_theme_constant_override("separation", 6)
	cell_row.add_child(UiKit.make_label("清晰度", 12, UiKit.C_MUTED))
	_bake_cell_opt = OptionButton.new()
	_bake_cell_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_cell_opt.add_item("小 128×192", 0)
	_bake_cell_opt.add_item("标准 192×288（默认）", 1)
	_bake_cell_opt.add_item("大 256×384", 2)
	_bake_cell_opt.add_item("超大 384×576", 3)
	_bake_cell_opt.add_item("特大 512×768", 4)
	_bake_cell_opt.add_item("自定义…", 5)
	_bake_cell_opt.select(1)
	_bake_cell_opt.tooltip_text = "单格像素尺寸（列×行）；标准 192×288 与 assets/art/npc3d 序列帧同规格；自定义范围 64–512 × 64–768"
	_bake_cell_opt.item_selected.connect(func(_i: int): _on_bake_cell_changed())
	cell_row.add_child(_bake_cell_opt)
	q_box.add_child(cell_row)
	_bake_custom_row = HBoxContainer.new()
	_bake_custom_row.add_theme_constant_override("separation", 6)
	_bake_custom_row.visible = false
	q_box.add_child(_bake_custom_row)
	var l_cw := UiKit.make_label("宽", 12, UiKit.C_MUTED); _bake_custom_row.add_child(l_cw)
	_bake_custom_w_spin = _mk_spin(64, 512, 1, 192)
	_bake_custom_w_spin.custom_minimum_size = Vector2(70, 0)
	_bake_custom_w_spin.value_changed.connect(func(_v): _update_bake_cell_hint())
	_bake_custom_row.add_child(_bake_custom_w_spin)
	var l_x := UiKit.make_label("× 高", 12, UiKit.C_MUTED); _bake_custom_row.add_child(l_x)
	_bake_custom_h_spin = _mk_spin(64, 768, 1, 288)
	_bake_custom_h_spin.custom_minimum_size = Vector2(70, 0)
	_bake_custom_h_spin.value_changed.connect(func(_v): _update_bake_cell_hint())
	_bake_custom_row.add_child(_bake_custom_h_spin)
	_bake_custom_row.add_child(UiKit.make_hint("px（64–512 × 64–768）", 11))

	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 6)
	style_row.add_child(UiKit.make_label("画风", 12, UiKit.C_MUTED))
	_bake_style_opt = OptionButton.new()
	_bake_style_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_style_opt.add_item("厚涂 painted（默认）", 0)
	_bake_style_opt.add_item("像素 pixel（低清+最近邻）", 1)
	_bake_style_opt.tooltip_text = "像素风=按 1/6 分辨率渲染后最近邻放大并关抗锯齿（思路借鉴 Godot Pixel Renderer MIT，未复制代码）"
	style_row.add_child(_bake_style_opt)
	q_box.add_child(style_row)
	# v2.9 三渲二预设（默认 pbr = 不改旧烘焙材质；外部角色/新烘焙可选国风平涂等）
	var toon_row := HBoxContainer.new()
	toon_row.add_theme_constant_override("separation", 6)
	toon_row.add_child(UiKit.make_label("三渲二", 12, UiKit.C_MUTED))
	_bake_toon_opt = OptionButton.new()
	_bake_toon_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for tp_id in ToonPreset.preset_ids():
		var tpp: Dictionary = ToonPreset.get_preset(String(tp_id))
		_bake_toon_opt.add_item(String(tpp.get("label", tp_id)))
		_bake_toon_opt.set_item_metadata(_bake_toon_opt.item_count - 1, String(tp_id))
	_bake_toon_opt.tooltip_text = "三渲二：分阶卡通光照 + 反壳描边。默认保留原材质（旧烘焙输出不变）；对 3D 模型未换贴图有效，换色/换装后不必重烘"
	q_box.add_child(toon_row)
	toon_row.add_child(_bake_toon_opt)
	var dir_row := HBoxContainer.new()
	dir_row.add_theme_constant_override("separation", 6)
	dir_row.add_child(UiKit.make_label("朝向", 12, UiKit.C_MUTED))
	_bake_dirs_opt = OptionButton.new()
	_bake_dirs_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_dirs_opt.add_item("4 向（前后左右）", 0)
	_bake_dirs_opt.add_item("8 向（含四个斜角）", 1)
	_bake_dirs_opt.item_selected.connect(func(_i: int): _update_bake_cell_hint())
	dir_row.add_child(_bake_dirs_opt)
	q_box.add_child(dir_row)

	_bake_cell_hint = Label.new()
	_bake_cell_hint.text = "图集预估：—"
	_bake_cell_hint.add_theme_font_size_override("font_size", 11)
	_bake_cell_hint.add_theme_color_override("font_color", UiKit.C_MUTED)
	_bake_cell_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q_box.add_child(_bake_cell_hint)

	var gen_card := UiKit.make_card(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 8, 8.0)
	left.add_child(gen_card)
	var gen_box := VBoxContainer.new()
	gen_box.add_theme_constant_override("separation", 5)
	gen_card.add_child(gen_box)
	gen_box.add_child(UiKit.make_section("③ 生成行走图"))
	_btn_bake = UiKit.make_primary_btn("一键生成行走图", 40)
	_btn_bake.tooltip_text = "按当前角色与上方清晰度/画风烘焙：4 或 8 向行走图、序列帧与 SpriteFrames"
	_btn_bake.pressed.connect(_on_bake_pressed)
	gen_box.add_child(_btn_bake)
	_btn_open_dir = UiKit.make_btn("打开输出目录", 30)
	_btn_open_dir.pressed.connect(func():
		var d := ProjectSettings.globalize_path(BakerScript.DEFAULT_OUT_DIR)
		DirAccess.make_dir_recursive_absolute(d)
		OS.shell_open(d))
	gen_box.add_child(_btn_open_dir)
	_bake_result = Label.new()
	_bake_result.text = "尚未烘焙：选好角色和清晰度后，点【一键生成行走图】。已有成品的角色进入页面就会显示右侧预览。"
	_bake_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bake_result.add_theme_font_size_override("font_size", 12)
	_bake_result.add_theme_color_override("font_color", UiKit.C_TEXT)
	gen_box.add_child(_bake_result)
	gen_box.add_child(UiKit.make_hint("生成后会同时得到：行走预览图、每个方向的图集、静帧、manifest，以及 Godot 可直接用的 SpriteFrames（<角色>.tres）与预览场景。", 11))

	# 中栏：可播放预览台
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 5)
	body.add_child(mid)
	var ctrl_row := HFlowContainer.new()
	ctrl_row.add_theme_constant_override("h_separation", 6)
	ctrl_row.add_theme_constant_override("v_separation", 4)
	mid.add_child(ctrl_row)
	ctrl_row.add_child(UiKit.make_label("预览", 12, UiKit.C_MUTED))
	_bake_view_opt = OptionButton.new()
	_bake_view_opt.add_item("四向总览", 0)
	_bake_view_opt.add_item("待机", 1)
	_bake_view_opt.add_item("行走", 2)
	_bake_view_opt.add_item("小跑", 3)
	_bake_view_opt.select(0)
	_bake_view_opt.tooltip_text = "四向总览=静态预览图；待机/行走/小跑=按图集逐帧播放"
	_bake_view_opt.item_selected.connect(_on_bake_view_selected)
	ctrl_row.add_child(_bake_view_opt)
	_bake_view_dir_opt = OptionButton.new()
	_bake_view_dir_opt.add_item("朝下", 0)
	_bake_view_dir_opt.add_item("朝左", 1)
	_bake_view_dir_opt.add_item("朝右", 2)
	_bake_view_dir_opt.add_item("朝上", 3)
	_bake_view_dir_opt.select(0)
	_bake_view_dir_opt.tooltip_text = "选择播放朝向（左/右/上/下）"
	_bake_view_dir_opt.item_selected.connect(_on_bake_view_dir_selected)
	ctrl_row.add_child(_bake_view_dir_opt)
	_bake_play_btn = UiKit.make_btn("暂停", 28)
	_bake_play_btn.tooltip_text = "播放/暂停逐帧动画（四向总览为静态图）"
	_bake_play_btn.pressed.connect(_on_bake_play_pressed)
	ctrl_row.add_child(_bake_play_btn)
	_bake_play_info = UiKit.make_label("静态总览", 11, UiKit.C_MUTED)
	ctrl_row.add_child(_bake_play_info)

	_bake_preview_box = PanelContainer.new()
	_bake_preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_preview_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bake_preview_box.custom_minimum_size = Vector2(320, 240)
	_bake_preview_box.add_theme_stylebox_override("panel", UiKit.sb(Color("#0f1315"), UiKit.C_BORDER, 8, 2.0, 2.0))
	mid.add_child(_bake_preview_box)
	var pv_host := Control.new()
	pv_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv_host.custom_minimum_size = Vector2(300, 220)
	pv_host.clip_contents = true
	_bake_preview_box.add_child(pv_host)
	_bake_preview = TextureRect.new()
	UiKit.configure_preview_bg(_bake_preview)
	pv_host.add_child(_bake_preview)
	_bake_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var empty_center := CenterContainer.new()
	empty_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv_host.add_child(empty_center)
	empty_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bake_empty_hint = UiKit.make_label("正在读取已有成品预览…", 13, UiKit.C_MUTED, true)
	_bake_empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bake_empty_hint.custom_minimum_size = Vector2(260, 0)
	empty_center.add_child(_bake_empty_hint)
	mid.add_child(UiKit.make_hint("提示：直接点【四向总览 / 待机 / 行走 / 小跑】和【朝下/左/右/上】就能切预览；重新生成后预览会自动刷新为新版。", 11))

	# 右栏：完整检查器（默认收起）
	_bake_inspector = ScrollContainer.new()
	_bake_inspector.custom_minimum_size = Vector2(572, 0)
	_bake_inspector.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_bake_inspector.visible = false
	body.add_child(_bake_inspector)
	var insp := VBoxContainer.new()
	insp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp.add_theme_constant_override("separation", 6)
	_bake_inspector.add_child(insp)

	insp.add_child(UiKit.make_section("完整检查器 · 源与绑定"))
	var row_r := HBoxContainer.new()
	row_r.add_theme_constant_override("separation", 6)
	row_r.add_child(UiKit.make_label("角色（旧下拉）", 12, UiKit.C_MUTED))
	_bake_role_opt = OptionButton.new()
	_bake_role_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rebuild_role_opt()
	_bake_role_opt.item_selected.connect(func(i: int): select_bake_role(_bake_role_ids[clampi(i, 0, _bake_role_ids.size() - 1)]))
	row_r.add_child(_bake_role_opt)
	insp.add_child(row_r)
	_bake_source_label = UiKit.make_hint("真骨骼源：未检测", 11)
	insp.add_child(_bake_source_label)
	var row_asm := HBoxContainer.new()
	row_asm.add_theme_constant_override("separation", 6)
	row_asm.add_child(UiKit.make_label("组装清单（可选）", 12, UiKit.C_MUTED))
	_bake_assembly_edit = LineEdit.new()
	_bake_assembly_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_assembly_edit.placeholder_text = "留空=自动发现外部角色目录下 assembly.json；也可填绝对/ res:// 路径"
	_bake_assembly_edit.tooltip_text = "3D 组装清单 assembly.json（底模+发/衣/鞋/配饰）；缺失部件会拦截整份清单并回退纯底模，详情写入 manifest.assembly"
	_bake_assembly_edit.text = _bake_assembly_path
	_bake_assembly_edit.text_changed.connect(func(t: String): _bake_assembly_path = t.strip_edges())
	row_asm.add_child(_bake_assembly_edit)
	insp.add_child(row_asm)
	_btn_rig = UiKit.make_btn("真骨骼绑定（BoneDry）", 30)
	_btn_rig.tooltip_text = "中模 JSON → 源 GLB → BoneDry biped_rig + bind_skin（CoR）+ idle/walk/run 三段骨骼动画 → <role>_rigged.godot.glb（20 骨骼 + AnimationPlayer）。约 1–2 秒。"
	_btn_rig.pressed.connect(_on_rig_pressed)
	insp.add_child(_btn_rig)
	_bake_use_rig_chk = CheckBox.new()
	_bake_use_rig_chk.text = "使用真骨骼绑定（有 rig 时逐帧 seek 骨骼动画）"
	_bake_use_rig_chk.button_pressed = true
	_bake_use_rig_chk.tooltip_text = "关掉则强制走静态中模程序化起伏摆动（兜底路线）"
	insp.add_child(_bake_use_rig_chk)
	_bake_autofit_chk = CheckBox.new()
	_bake_autofit_chk.text = "Auto-fit（触边自动缩小重拍）"
	_bake_autofit_chk.button_pressed = true
	insp.add_child(_bake_autofit_chk)

	insp.add_child(UiKit.make_sep())
	insp.add_child(UiKit.make_section("更多操作（旧功能全保留）"))
	_btn_bake_revert = UiKit.make_btn("回退上一版烘焙", 30)
	_btn_bake_revert.disabled = true
	_btn_bake_revert.tooltip_text = "恢复最近一次烘焙前快照（build 与 godot 资源两目录，并重写 ctex）"
	_btn_bake_revert.pressed.connect(_on_bake_revert_pressed)
	insp.add_child(_btn_bake_revert)
	_btn_bonedry = UiKit.make_btn("BoneDry 骨骼样张（实验）", 30)
	_btn_bonedry.tooltip_text = "调用 BoneDry 0.2.0 内置 biped 样张脚本：8 帧连环 PNG + 带 clip 的 GLB（参数化双足人偶，不是当前角色）。"
	_btn_bonedry.pressed.connect(_on_bonedry_pressed)
	insp.add_child(_btn_bonedry)

	_bake_advanced_btn = Button.new()
	_bake_advanced_btn.text = "▸ 高级参数（边距 / 超采样 / 相机与灯光 / 逐动作帧数 / 规格说明）"
	_bake_advanced_btn.toggle_mode = true
	_bake_advanced_btn.button_pressed = false
	_bake_advanced_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_bake_advanced_btn.tooltip_text = "展开后是原有全部高级烘焙参数；默认收起只为减少常用区干扰，不删除任何功能"
	_bake_advanced_btn.toggled.connect(_on_bake_advanced_toggled)
	insp.add_child(_bake_advanced_btn)
	_bake_advanced_box = VBoxContainer.new()
	_bake_advanced_box.visible = false
	_bake_advanced_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_advanced_box.add_theme_constant_override("separation", 5)
	insp.add_child(_bake_advanced_box)

	var prow3 := HFlowContainer.new()
	prow3.add_theme_constant_override("h_separation", 8)
	prow3.add_theme_constant_override("v_separation", 4)
	_bake_advanced_box.add_child(prow3)
	var l_m := Label.new(); l_m.text = "边距%"; prow3.add_child(l_m)
	_bake_margin_spin = _mk_spin(0.0, 0.3, 0.01, 0.10)
	prow3.add_child(_bake_margin_spin)
	var l_ss := Label.new(); l_ss.text = "超采样"; prow3.add_child(l_ss)
	_bake_ss_spin = _mk_spin(1, 4, 1, 3)
	prow3.add_child(_bake_ss_spin)
	var l_pi := Label.new(); l_pi.text = "相机俯角°"; prow3.add_child(l_pi)
	_bake_pitch_spin = _mk_spin(-20, 45, 1, 3)
	prow3.add_child(_bake_pitch_spin)
	var l_ly := Label.new(); l_ly.text = "主光方位°"; prow3.add_child(l_ly)
	_bake_light_yaw_spin = _mk_spin(-180, 180, 1, 28)
	prow3.add_child(_bake_light_yaw_spin)
	var l_lp := Label.new(); l_lp.text = "主光高度°"; prow3.add_child(l_lp)
	_bake_light_pitch_spin = _mk_spin(-85, -5, 1, -38)
	prow3.add_child(_bake_light_pitch_spin)

	var row_a := HFlowContainer.new()
	row_a.add_theme_constant_override("h_separation", 6)
	row_a.add_theme_constant_override("v_separation", 4)
	_bake_advanced_box.add_child(row_a)
	for a in BakerScript.ACTIONS:
		var aid := str(a["id"])
		var cb := CheckBox.new()
		cb.text = "%s" % str(a["label"])
		# v3.0 扩展动作（跛行/捂伤/负重/拄拐/抬手）默认不勾，保持旧版默认图集/耗时/产物不变；需要时手动勾选
		cb.button_pressed = aid in ["idle", "walk", "run"]
		cb.toggled.connect(func(_on: bool): _update_bake_cell_hint())
		row_a.add_child(cb)
		_action_checks[aid] = cb
		var fl := Label.new(); fl.text = "帧"; row_a.add_child(fl)
		var fsb := _mk_spin(1, 24, 1, int(a["frames"]))
		fsb.custom_minimum_size = Vector2(54, 0)
		fsb.value_changed.connect(func(_v: float): _update_bake_cell_hint())
		row_a.add_child(fsb)
		_bake_frames[aid] = fsb
		var pl := Label.new(); pl.text = "fps"; row_a.add_child(pl)
		var psb := _mk_spin(1, 60, 1, int(a["fps"]))
		psb.custom_minimum_size = Vector2(54, 0)
		row_a.add_child(psb)
		_bake_fps[aid] = psb

	var spec := UiKit.make_hint("默认规格：单格 192×288 · 4 向 · 厚涂 · 待机4帧/6fps、行走6帧/8fps、小跑6帧/12fps，3× 超采样后降采样、透明底；可选 384×576、512×768 或自定义 64–512 × 64–768；图集宽高超过 8192px 时拒绝并提示减小单格/帧数/方向。", 11)
	_bake_advanced_box.add_child(spec)
	var spec2 := UiKit.make_hint("每个角色产出：build/stage_studio/sprite_bake/<role>/（图集、横条、逐帧 PNG、still、walk_preview、manifest.json、<role>.tres、<role>_preview.tscn、frames_meta.json）+ assets/art/character_studio_bake/<role>/（Godot 可直接 ResourceLoader.load 的图集 + SpriteFrames + 预览场景）。", 11)
	_bake_advanced_box.add_child(spec2)

	_bake_more_btn = Button.new()
	_bake_more_btn.text = "▸ 批量队列 / 运行说明 / 烘焙历史（展开）"
	_bake_more_btn.toggle_mode = true
	_bake_more_btn.button_pressed = false
	_bake_more_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_bake_more_btn.toggled.connect(_on_bake_more_toggled)
	insp.add_child(_bake_more_btn)
	_bake_more_box = VBoxContainer.new()
	_bake_more_box.visible = false
	_bake_more_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_more_box.add_theme_constant_override("separation", 5)
	insp.add_child(_bake_more_box)

	_bake_more_box.add_child(UiKit.make_sep())
	var qh := Label.new()
	qh.text = "批量队列（串行 · 失败隔离 · 报告落盘 build/stage_studio/jobs/）"
	qh.add_theme_font_size_override("font_size", 13)
	qh.add_theme_color_override("font_color", UiKit.C_GOLD)
	_bake_more_box.add_child(qh)
	var qrow := HFlowContainer.new()
	qrow.add_theme_constant_override("h_separation", 6)
	qrow.add_theme_constant_override("v_separation", 4)
	_bake_more_box.add_child(qrow)
	_q_chk_rig = CheckBox.new(); _q_chk_rig.text = "当前角色真骨骼绑定"; _q_chk_rig.button_pressed = false
	qrow.add_child(_q_chk_rig)
	_q_chk_bake = CheckBox.new(); _q_chk_bake.text = "当前角色烘焙"; _q_chk_bake.button_pressed = true
	qrow.add_child(_q_chk_bake)
	_q_chk_models = CheckBox.new(); _q_chk_models.text = "4 模板建模+Hullyeah+安装"; _q_chk_models.button_pressed = false
	qrow.add_child(_q_chk_models)
	var qrow2 := HFlowContainer.new()
	qrow2.add_theme_constant_override("h_separation", 6)
	qrow2.add_theme_constant_override("v_separation", 4)
	_bake_more_box.add_child(qrow2)
	_btn_queue_add = Button.new()
	_btn_queue_add.text = "按勾选加入队列"
	_btn_queue_add.pressed.connect(_on_queue_add_pressed)
	qrow2.add_child(_btn_queue_add)
	_btn_queue_preset = Button.new()
	_btn_queue_preset.text = "添加整套批量（4 模板 + 2 角色绑定 + 2 角色烘焙）"
	_btn_queue_preset.pressed.connect(_on_queue_preset_pressed)
	qrow2.add_child(_btn_queue_preset)
	_btn_queue_start = Button.new()
	_btn_queue_start.text = "开始队列"
	_btn_queue_start.pressed.connect(_on_queue_start_pressed)
	qrow2.add_child(_btn_queue_start)
	_btn_queue_cancel = Button.new()
	_btn_queue_cancel.text = "取消排队（当前项跑完即停）"
	_btn_queue_cancel.pressed.connect(_on_queue_cancel_pressed)
	qrow2.add_child(_btn_queue_cancel)
	_queue_label = Label.new()
	_queue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_queue_label.add_theme_font_size_override("font_size", 11)
	_queue_label.add_theme_color_override("font_color", UiKit.C_GREEN)
	_queue_label.text = "队列空闲。"
	_bake_more_box.add_child(_queue_label)

	_bake_more_box.add_child(UiKit.make_sep())
	_bake_note = UiKit.make_hint("源路线说明：检测到 <role>_rigged.godot.glb 时走真骨骼逐帧 seek（BoneDry 20 骨骼 + idle/walk/run clip），否则退回静态中模程序化起伏。manifest 的 motion_mode/source 会如实记录实际路线；自动蒙皮在裙摆/靴口可能有穿插，属于 BoneDry 标准骨架 + CoR 权重的已知边界。", 11, UiKit.C_GOLD_HI)
	_bake_more_box.add_child(_bake_note)
	_bake_history_label = Label.new()
	_bake_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bake_history_label.add_theme_font_size_override("font_size", 11)
	_bake_history_label.add_theme_color_override("font_color", UiKit.C_MUTED)
	_bake_history_label.text = "烘焙历史：尚无记录"
	_bake_more_box.add_child(_bake_history_label)

	var tip := UiKit.make_hint("Godot 即用：图集 PNG + 同目录 .import/.ctex 已写好，<role>.tres（SpriteFrames）里每个方向一个 AtlasTexture，动画名 <动作>_<方向>（如 walk_down）；<role>_preview.tscn 是挂好 AnimatedSprite2D 的预览场景。", 11)
	insp.add_child(tip)

	_baker = BakerScript.new()
	_baker.name = "SpriteBaker"
	add_child(_baker)
	_on_bake_cell_changed()
	_refresh_bake_source_label()
	_refresh_role_cards("ahe")
	_refresh_bake_view_for_role("ahe")
	return page


func _has_bake_output(role_id: String) -> bool:
	var d := BakerScript.DEFAULT_OUT_DIR.path_join(role_id)
	for fn in ["walk_preview.png", "still.png", "down.png"]:
		if FileAccess.file_exists(ProjectSettings.globalize_path(d.path_join(fn))):
			return true
	return false


func _role_display_name(rid: String) -> String:
	for rc in ROLE_CHOICES:
		if str(rc[0]) == rid:
			return str(rc[1])
	var er: Dictionary = (_bake_role_scan.get("roles", {}) as Dictionary).get(rid, {}) if _bake_role_scan.get("roles", {}) is Dictionary else {}
	if er is Dictionary and not (er as Dictionary).is_empty():
		return String((er as Dictionary).get("name", rid))
	return rid


func _rebuild_role_opt() -> void:
	if _bake_role_opt == null:
		return
	_bake_role_opt.clear()
	for i in range(_bake_role_ids.size()):
		_bake_role_opt.add_item(_role_display_name(_bake_role_ids[i]), i)


func _rebuild_role_cards() -> void:
	## 重新扫描外部角色库并重建角色卡；内置阿禾/顾婶永远保留在前。
	if _bake_role_row == null:
		return
	for c in _bake_role_row.get_children():
		_bake_role_row.remove_child(c)
		c.queue_free()
	_role_cards.clear()
	_bake_role_ids = ["ahe", "res_gu"]
	for rc in ROLE_CHOICES:
		var rid := str(rc[0])
		var rb := Button.new()
		rb.toggle_mode = true
		rb.custom_minimum_size = Vector2(0, 54)
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.text = "%s\n%s" % [str(rc[1]), "已有成品" if _has_bake_output(rid) else "暂无成品"]
		rb.tooltip_text = "选中 %s 作为烘焙角色；已有成品会立即显示在右侧预览" % str(rc[1])
		rb.pressed.connect(_on_role_card_pressed.bind(rid))
		_bake_role_row.add_child(rb)
		_role_cards[rid] = rb
	_bake_role_scan = RoleLibrary.scan([])
	var ext_roles: Dictionary = _bake_role_scan.get("roles", {}) if _bake_role_scan.get("roles", {}) is Dictionary else {}
	for ex_id_v in ext_roles.keys():
		var ex_id := String(ex_id_v)
		if ex_id in _bake_role_ids:
			continue
		_bake_role_ids.append(ex_id)
		var ex_role: Dictionary = ext_roles[ex_id_v] as Dictionary
		var eb := Button.new()
		eb.toggle_mode = true
		eb.custom_minimum_size = Vector2(0, 54)
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.text = "%s\n外部角色" % String(ex_role.get("name", ex_id))
		var w0: Array = ex_role.get("warnings", []) if ex_role.get("warnings", []) is Array else []
		eb.tooltip_text = "外部角色库：%s（%s，高度 %.2f m，许可 %s）%s" % [ex_id, String(ex_role.get("rig_type", "")), float(ex_role.get("height_m", 1.74)), String((ex_role.get("license", {}) as Dictionary).get("license", "local_only")), ("\n注意：" + String(w0[0])) if not w0.is_empty() else ""]
		eb.pressed.connect(_on_role_card_pressed.bind(ex_id))
		_bake_role_row.add_child(eb)
		_role_cards[ex_id] = eb
	var cur := _selected_role() if _bake_role_opt != null else "ahe"
	if not (cur in _bake_role_ids):
		cur = "ahe"
	_rebuild_role_opt()
	select_bake_role(cur)
	_update_invalid_role_hint()


func _on_refresh_roles_pressed() -> void:
	_rebuild_role_cards()
	var n_ext := maxi(0, _bake_role_ids.size() - 2)
	var n_inv := (_bake_role_scan.get("invalid", []) as Array).size() if _bake_role_scan.get("invalid", []) is Array else 0
	status_message.emit("已刷新角色库：内置 2 个，外部有效 %d 个，未通过校验 %d 个" % [n_ext, n_inv], n_inv > 0)


func _update_invalid_role_hint() -> void:
	if _bake_role_invalid_label == null:
		return
	var inv: Array = _bake_role_scan.get("invalid", []) if _bake_role_scan.get("invalid", []) is Array else []
	if inv.is_empty():
		_bake_role_invalid_label.text = ""
		_bake_role_invalid_label.visible = false
		return
	var parts: Array = []
	for it in inv:
		if it is Dictionary:
			var idir := String((it as Dictionary).get("dir", ""))
			var blk: Array = (it as Dictionary).get("blocks", []) if (it as Dictionary).get("blocks", []) is Array else []
			parts.append("%s：%s" % [idir.get_file(), "；".join(blk.slice(0, 2))])
	_bake_role_invalid_label.text = "未通过校验：" + " ｜ ".join(parts)
	_bake_role_invalid_label.visible = true


func _on_role_card_pressed(role_id: String) -> void:
	select_bake_role(role_id)
	status_message.emit("已选角色：%s；右边可直接看已有成品" % role_id, false)


func _refresh_role_cards(active_id: String) -> void:
	for rid_v in _role_cards.keys():
		var rid := String(rid_v)
		var b: Button = _role_cards.get(rid_v) as Button
		if b == null:
			continue
		var is_on := rid == active_id
		b.set_pressed_no_signal(is_on)
		if rid in ["ahe", "res_gu"]:
			for rc in ROLE_CHOICES:
				if str(rc[0]) == rid:
					b.text = "%s\n%s" % [str(rc[1]), "已有成品" if _has_bake_output(rid) else "暂无成品"]
					break
		UiKit.apply_toggle(b, is_on)
	if _bake_role_status_label != null:
		var has_out := _has_bake_output(active_id)
		var rb := _role_display_name(active_id)
		if active_id in ["ahe", "res_gu"]:
			_bake_role_status_label.text = ("%s：已有行走图成品，进入页面即可看右边预览；想更新就重新生成。" % rb) if has_out else ("%s：还没有行走图成品，选好清晰度后点下面【一键生成行走图】。" % rb)
		else:
			_bake_role_status_label.text = "外部角色 %s：确认右侧完整检查器里已加载正确；点【一键生成行走图】开始烘焙。%s" % [rb, ("已有成品。" if has_out else "暂无成品。")]


func _on_bake_full_btn_toggled(on: bool) -> void:
	set_full_mode(on)
	full_mode_changed.emit(_full_on)


func _load_bake_manifest(role_id: String) -> Dictionary:
	if _bake_manifest_cache.has(role_id):
		return _bake_manifest_cache[role_id] as Dictionary
	var p := BakerScript.DEFAULT_OUT_DIR.path_join(role_id).path_join("manifest.json")
	var abs_p := ProjectSettings.globalize_path(p)
	var d: Dictionary = {}
	if FileAccess.file_exists(abs_p):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(abs_p))
		if typeof(parsed) == TYPE_DICTIONARY:
			d = parsed
	_bake_manifest_cache[role_id] = d
	return d


func _refresh_bake_view_for_role(role_id: String) -> void:
	if _bake_preview == null:
		return
	_syncing_preview_opts = true
	_preview_action = "overview"
	_preview_dir = "down"
	_preview_playing = true
	if _bake_view_opt != null:
		_bake_view_opt.select(0)
	if _bake_view_dir_opt != null:
		_bake_view_dir_opt.select(0)
	if _bake_play_btn != null:
		_bake_play_btn.text = "暂停"
	_syncing_preview_opts = false
	_preview_atlas = null
	var dir_path := BakerScript.DEFAULT_OUT_DIR.path_join(role_id)
	var shown := false
	for fn in ["walk_preview.png", "still.png", "down.png"]:
		var p := dir_path.path_join(fn)
		if FileAccess.file_exists(ProjectSettings.globalize_path(p)):
			if _show_overview_image(p):
				shown = true
				break
	if not shown:
		_bake_preview.texture = null
		if _bake_empty_hint != null:
			var rb := role_id
			for rc in ROLE_CHOICES:
				if str(rc[0]) == role_id:
					rb = str(rc[1])
			_bake_empty_hint.text = "%s 还没有行走图成品。\n选好清晰度后，点左边【一键生成行走图】。" % rb
			_bake_empty_hint.visible = true
		if _bake_play_info != null:
			_bake_play_info.text = "尚无成品"
	else:
		if _bake_play_info != null:
			_bake_play_info.text = "四向总览（静态）"
	_refresh_role_cards(role_id)


func _show_overview_image(res_path: String) -> bool:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return false
	var img := Image.load_from_file(abs_path)
	if img == null:
		return false
	_bake_preview.texture = ImageTexture.create_from_image(img)
	_preview_atlas = null
	if _bake_empty_hint != null:
		_bake_empty_hint.visible = false
	return true


func _on_bake_view_selected(idx: int) -> void:
	if _syncing_preview_opts:
		return
	var keys := ["overview", "idle", "walk", "run"]
	_preview_action = keys[clampi(idx, 0, keys.size() - 1)]
	if _preview_action == "overview":
		_preview_playing = true
		if _bake_play_btn != null:
			_bake_play_btn.text = "暂停"
		var role := _selected_role()
		var dir_path := BakerScript.DEFAULT_OUT_DIR.path_join(role)
		var ok := false
		for fn in ["walk_preview.png", "still.png", "down.png"]:
			var p := dir_path.path_join(fn)
			if FileAccess.file_exists(ProjectSettings.globalize_path(p)):
				if _show_overview_image(p):
					ok = true
					break
		if _bake_play_info != null:
			_bake_play_info.text = "四向总览（静态）" if ok else "尚无成品"
	else:
		_start_preview_action()


func _on_bake_view_dir_selected(idx: int) -> void:
	if _syncing_preview_opts:
		return
	var dirs := ["down", "left", "right", "up"]
	_preview_dir = dirs[clampi(idx, 0, dirs.size() - 1)]
	if _preview_action != "overview":
		_start_preview_action()


func _on_bake_play_pressed() -> void:
	if _preview_action == "overview":
		status_message.emit("四向总览是静态图；先在上面选【待机/行走/小跑】再播放或暂停", false)
		return
	_preview_playing = not _preview_playing
	_bake_play_btn.text = "暂停" if _preview_playing else "播放"
	_update_preview_info()


func _start_preview_action() -> void:
	var role := _selected_role()
	var man := _load_bake_manifest(role)
	var cell_v: Array = []
	if man.get("cell", []) is Array:
		cell_v = man.get("cell", []) as Array
	var cell := Vector2i(192, 288)
	if cell_v.size() >= 2:
		cell = Vector2i(int(cell_v[0]), int(cell_v[1]))
	var acts: Dictionary = man.get("actions", {}) if man.get("actions", {}) is Dictionary else {}
	var act_info: Dictionary = acts.get(_preview_action, {}) if acts.get(_preview_action, {}) is Dictionary else {}
	var row_map := {"idle": 0, "walk": 1, "run": 2}
	var label_map := {"idle": "待机", "walk": "行走", "run": "小跑"}
	var dir_map := {"down": "朝下", "left": "朝左", "right": "朝右", "up": "朝上"}
	_preview_row = int(row_map.get(_preview_action, 1))
	_preview_frames = int(act_info.get("frames", {"idle": 4, "walk": 6, "run": 6}.get(_preview_action, 6)))
	_preview_fps = float(act_info.get("fps", {"idle": 6, "walk": 8, "run": 12}.get(_preview_action, 8)))
	_preview_cell = cell
	_preview_action_label = str(label_map.get(_preview_action, "行走"))
	_preview_dir_label = str(dir_map.get(_preview_dir, "朝下"))
	var candidates: Array[String] = [
		BakerScript.DEFAULT_OUT_DIR.path_join(role).path_join(_preview_dir + ".png"),
		"res://assets/art/character_studio_bake".path_join(role).path_join(_preview_dir + ".png"),
	]
	var tex: Texture2D = null
	for p in candidates:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			var img := Image.load_from_file(abs_p)
			if img != null:
				tex = ImageTexture.create_from_image(img)
				break
	if tex == null:
		_preview_action = "overview"
		_syncing_preview_opts = true
		if _bake_view_opt != null:
			_bake_view_opt.select(0)
		_syncing_preview_opts = false
		if _bake_play_info != null:
			_bake_play_info.text = "缺少 %s 图集，已回到总览" % _preview_dir
		return
	_preview_atlas = AtlasTexture.new()
	_preview_atlas.atlas = tex
	_preview_frame_idx = 0
	_preview_timer = 0.0
	_update_preview_region()
	_bake_preview.texture = _preview_atlas
	if _bake_empty_hint != null:
		_bake_empty_hint.visible = false


func _update_preview_region() -> void:
	if _preview_atlas == null:
		return
	_preview_atlas.region = Rect2(_preview_frame_idx * _preview_cell.x, _preview_row * _preview_cell.y, _preview_cell.x, _preview_cell.y)
	_update_preview_info()


func _update_preview_info() -> void:
	if _bake_play_info == null:
		return
	if _preview_action == "overview":
		return
	var state_txt := "播放中" if _preview_playing else "已暂停"
	_bake_play_info.text = "%s · %s · %d/%d 帧 · %d fps · %s" % [
		_preview_action_label, _preview_dir_label, _preview_frame_idx + 1, maxi(1, _preview_frames), int(round(_preview_fps)), state_txt]


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _subtab != 1:
		return
	if _preview_action == "overview" or not _preview_playing or _preview_atlas == null:
		return
	_preview_timer += delta
	var step := 1.0 / maxf(1.0, _preview_fps)
	if _preview_timer >= step:
		_preview_timer = fmod(_preview_timer, step)
		_preview_frame_idx = (_preview_frame_idx + 1) % maxi(1, _preview_frames)
		_update_preview_region()

func _on_bake_advanced_toggled(on: bool) -> void:
	if _bake_advanced_box != null:
		_bake_advanced_box.visible = on
	if _bake_advanced_btn != null:
		_bake_advanced_btn.text = ("▾ " if on else "▸ ") + "高级参数（边距 / 超采样 / 相机与灯光 / 逐动作帧数 / 规格说明）"


func _on_bake_more_toggled(on: bool) -> void:
	if _bake_more_box != null:
		_bake_more_box.visible = on
	if _bake_more_btn != null:
		_bake_more_btn.text = ("▾ " if on else "▸ ") + "批量队列 / 运行说明 / 烘焙历史（" + ("收起" if on else "展开") + "）"


const BAKE_CELL_KEYS: Array[String] = ["small", "standard", "high", "xl", "xxl"]


## 当前“单格”下拉对应值：预设返回 key（small/standard/high/xl/xxl），自定义返回 Vector2i。
func _selected_cell_value() -> Variant:
	if _bake_cell_opt == null:
		return "standard"
	var idx := _bake_cell_opt.selected
	if idx >= 0 and idx < BAKE_CELL_KEYS.size():
		return BAKE_CELL_KEYS[idx]
	var w := 192
	var h := 288
	if _bake_custom_w_spin != null:
		w = clampi(int(_bake_custom_w_spin.value), 64, 512)
	if _bake_custom_h_spin != null:
		h = clampi(int(_bake_custom_h_spin.value), 64, 768)
	return Vector2i(w, h)


func _selected_cell_size() -> Vector2i:
	var v: Variant = _selected_cell_value()
	if v is Vector2i:
		var vi: Vector2i = v
		return Vector2i(clampi(vi.x, 64, 512), clampi(vi.y, 64, 768))
	var key := str(v)
	if BakerScript.CELL_PRESETS.has(key):
		var preset: Vector2i = BakerScript.CELL_PRESETS[key]
		return preset
	return Vector2i(192, 288)


func _on_bake_cell_changed() -> void:
	if _bake_custom_row != null:
		_bake_custom_row.visible = _bake_cell_opt != null and _bake_cell_opt.selected == BAKE_CELL_KEYS.size()
	_update_bake_cell_hint()


func _selected_bake_action_ids() -> Array[String]:
	var out: Array[String] = []
	for a in BakerScript.ACTIONS:
		var aid := str(a["id"])
		var cb: CheckBox = _action_checks.get(aid) as CheckBox
		if cb == null or cb.button_pressed:
			out.append(aid)
	return out


## 与烘焙器一致的图集尺寸预估（每方向一张：宽=单格宽×最多帧数，高=单格高×动作数）。
func _estimate_bake_atlas() -> Dictionary:
	var cell := _selected_cell_size()
	var dirs := 8 if (_bake_dirs_opt != null and _bake_dirs_opt.selected == 1) else 4
	var actions := _selected_bake_action_ids()
	var max_frames := 0
	var total_frames := 0
	for aid in actions:
		var fsb: SpinBox = _bake_frames.get(aid) as SpinBox
		var f := int(fsb.value) if fsb != null else 6
		max_frames = maxi(max_frames, f)
		total_frames += f
	var w := cell.x * max_frames
	var h := cell.y * maxi(1, actions.size())
	var limit := int(BakerScript.MAX_SHEET_EDGE)
	var over := actions.is_empty() or w > limit or h > limit
	return {"cell": cell, "dirs": dirs, "actions": actions, "max_frames": max_frames, "total_frames": total_frames,
		"width": w, "height": h, "limit": limit, "over_limit": over}


func _update_bake_cell_hint() -> void:
	if _bake_cell_hint == null:
		return
	var est := _estimate_bake_atlas()
	var cell: Vector2i = est["cell"]
	var acts: Array = est["actions"]
	var limit := int(est["limit"])
	var over := bool(est["over_limit"])
	var txt := ""
	if acts.is_empty():
		txt = "图集预估：未勾选任何动作（烘焙会被拒绝）；当前单格 %d×%d。" % [cell.x, cell.y]
	else:
		txt = "图集预估（每向）：%d×%d px ｜ 单格 %d×%d · 最多 %d 帧/动作 × %d 个动作 · %d 向共 %d 张 ｜ 上限 %dpx" % [
			int(est["width"]), int(est["height"]), cell.x, cell.y, int(est["max_frames"]), acts.size(),
			int(est["dirs"]), int(est["dirs"]), limit]
		if over:
			txt += " ｜ 超限：请减小单格尺寸、减少动作帧数或取消勾选动作。"
	_bake_cell_hint.text = txt
	_bake_cell_hint.add_theme_color_override("font_color", Color("#e08b7a") if over else Color("#d8e6c8"))


func _mk_spin(min_v: float, max_v: float, step_v: float, val: float) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = min_v
	sb.max_value = max_v
	sb.step = step_v
	sb.value = val
	return sb


func _mk_theme_style() -> void:
	pass


# ── 子页切换 ────────────────────────────────────────────────────

func _on_subtab_pressed(index: int) -> void:
	show_subtab(index)


func show_subtab(index: int) -> void:
	_subtab = clampi(index, 0, _sub_pages.size() - 1)
	for i in range(_sub_pages.size()):
		_sub_pages[i].visible = i == _subtab
	for bi in range(_subtab_buttons.size()):
		var page_idx := _subtab_button_pages[bi] if bi < _subtab_button_pages.size() else bi
		_subtab_buttons[bi].set_pressed_no_signal(page_idx == _subtab)
		_style_subtab_button(_subtab_buttons[bi], page_idx == _subtab)
	_sync_full_controls()
	if _subtab == 0:
		_ensure_template_loaded()
		status_message.emit("建模·烘焙：Sculta 模板可编辑 → 校验生成 GLB + PNG；Hullyeah 可出碰撞壳", false)
	elif _subtab == 1:
		status_message.emit("3D→2D 烘焙：选角色/动作 → 四向行走图、序列帧图集、2D 静帧与 manifest", false)
	else:
		status_message.emit("矢量设定（可选）：标准四格模板 → 导出 3D 输入图 → 导入 GLB 或本地模拟图生 3D → 回检后接回烘焙；不做也不影响主流程", false)


func _on_vector_open_bake(model_path: String) -> void:
	show_subtab(1)
	if _bake_result != null:
		_bake_result.text = "来自矢量设定的 3D 模型：%s\n说明：当前自动烘焙仍使用内置角色（阿禾 / 顾婶）的模型与绑定源；外部 GLB 可先在完整检查器/外部工具检查，或放入绑定源后再烘焙。矢量资产清单保留此模型路径与来源链。" % model_path
	status_message.emit("已切到 3D→2D 烘焙页；矢量设定模型：%s（自动烘焙仍使用内置角色，模型清单已保留路径）" % model_path, false)


func _style_subtab_button(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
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


# ── Sculta 建模页逻辑 ─────────────────────────────────────────

func _ensure_template_loaded() -> void:
	if _script_edit != null and _script_edit.text.strip_edges() == "":
		select_template(_current_template_id)


func _on_template_selected(index: int) -> void:
	if index < 0 or index >= Bridge.TEMPLATES.size():
		return
	select_template(str(Bridge.TEMPLATES[index]["id"]))


func select_template(template_id: String) -> void:
	_current_template_id = template_id
	var txt := Bridge.load_template(template_id)
	if _script_edit != null:
		_script_edit.text = txt
	if _out_name_edit != null:
		_out_name_edit.text = template_id
	if _template_opt != null:
		for i in range(Bridge.TEMPLATES.size()):
			if str(Bridge.TEMPLATES[i]["id"]) == template_id:
				_template_opt.select(i)
				break
	_refresh_template_card_styles(template_id)
	var existing_png := Bridge.EXPORT_DIR.path_join(template_id + ".png")
	if FileAccess.file_exists(ProjectSettings.globalize_path(existing_png)):
		_show_model_image(existing_png)
		_model_summary.text = "已载入模板 %s 的上次产出预览；点【生成模型 + 预览图】可重新实跑。" % _template_plain_label(template_id)
	else:
		if _model_preview != null:
			_model_preview.texture = null
		if _model_summary != null:
			_model_summary.text = "模板：%s（%d 字符）。点右上角【生成模型 + 预览图】。" % [_template_plain_label(template_id), txt.length()]
	_refresh_model_history_ui()


func _show_model_image(res_path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return
	var img := Image.load_from_file(abs_path)
	if img != null:
		var tex := ImageTexture.create_from_image(img)
		_model_preview.texture = tex
		if _template_cards.has(_current_template_id):
			var d: Dictionary = _template_cards[_current_template_id]
			var thumb: TextureRect = d.get("thumb") as TextureRect
			if thumb != null:
				thumb.texture = tex


func _show_bake_image(res_path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return
	var img := Image.load_from_file(abs_path)
	if img != null:
		_bake_preview.texture = ImageTexture.create_from_image(img)
		_preview_atlas = null
		_preview_action = "overview"
		_preview_playing = true
		if _bake_empty_hint != null:
			_bake_empty_hint.visible = false
		if _bake_play_info != null:
			_bake_play_info.text = "静态图（重新选择待机/行走/小跑可播放）"


func _set_log(text: String) -> void:
	if _model_log == null:
		return
	var lines := text.split("\n")
	if lines.size() > 14:
		_model_log.text = "\n".join(lines.slice(0, 12)) + "\n…（共 %d 行，详见 build 日志）" % lines.size()
	else:
		_model_log.text = text


func get_current_template_id() -> String:
	return _out_name_edit.text.strip_edges() if _out_name_edit != null and _out_name_edit.text.strip_edges() != "" else _current_template_id


func set_script_text(text: String) -> void:
	if _script_edit != null:
		_script_edit.text = text


func get_script_text() -> String:
	return _script_edit.text if _script_edit != null else ""


func generate_current() -> Dictionary:
	var out_name := get_current_template_id()
	var script_text := get_script_text()
	var res: Dictionary = Bridge.run_sculta_script(script_text, out_name, Bridge.EXPORT_DIR, "iso", 768, true)
	_last_sculta = res
	if bool(res.get("ok", false)):
		var sm: Dictionary = res.get("summary", {})
		var lg: Dictionary = res.get("log", {})
		_show_model_image(str(res["png"]))
		var bmin: Array = sm.get("bounds_min", [])
		var bmax: Array = sm.get("bounds_max", [])
		var bb := "—"
		if bmin.size() >= 3 and bmax.size() >= 3:
			bb = "%.2f × %.2f × %.2f m" % [float(bmax[0]) - float(bmin[0]), float(bmax[1]) - float(bmin[1]), float(bmax[2]) - float(bmin[2])]
		_model_summary.text = "OK ｜ 部件 %d ｜ 水密全过 %s ｜ 流形 NM=0 %s ｜ 三角面 %d ｜ 顶点 %d ｜ 材质槽 %d ｜ 包围盒 %s ｜ GLB %d 字节 ｜ 预览 %s" % [
			int(lg.get("parts", 0)), "是" if bool(lg.get("watertight_all", false)) else "否", "是" if bool(lg.get("non_manifold_zero", false)) else "否",
			int(sm.get("tris", 0)), int(sm.get("verts", 0)), int(sm.get("materials", 0)), bb, int(sm.get("bytes", 0)), str(res.get("png", ""))]
		_set_log(str(res.get("output", "")))
		status_message.emit("Sculta 生成成功：%s（%d 部件 / %d 三角面）" % [str(res["glb"]), int(lg.get("parts", 0)), int(sm.get("tris", 0))], false)
	else:
		_model_summary.text = "失败：%s" % str(res.get("error", "未知错误"))
		_set_log(str(res.get("output", "")) + "\n" + str(res.get("error", "")))
		status_message.emit("Sculta 生成失败：%s" % str(res.get("error", "未知错误")), true)
	return res


func _on_generate_pressed() -> void:
	generate_current()


func render_four_views() -> Dictionary:
	var out_name := get_current_template_id()
	var res: Dictionary = Bridge.render_four_views(get_script_text(), out_name, Bridge.EXPORT_DIR, 512)
	if bool(res.get("ok", false)):
		var files: Array = res.get("files", [])
		status_message.emit("四视图完成：%s_<view>.png（front/side/top/iso）" % out_name, false)
		_model_summary.text = "四视图已生成：%s_{front,right,top,iso}.png → %s" % [out_name, Bridge.EXPORT_DIR]
		_set_log(str((res.get("last", {}) as Dictionary).get("output", "")))
	else:
		status_message.emit("四视图失败：%s" % str(res.get("error", "未知错误")), true)
		_model_summary.text = "四视图失败：%s" % str(res.get("error", "未知错误"))
	return res


func _on_views_pressed() -> void:
	render_four_views()


func process_mesh() -> Dictionary:
	var out_name := get_current_template_id()
	var src_glb := str(_last_sculta.get("glb", ""))
	if src_glb == "" or not FileAccess.file_exists(ProjectSettings.globalize_path(src_glb)):
		var gen := generate_current()
		if not bool(gen.get("ok", false)):
			return gen
		src_glb = str(gen.get("glb", ""))
	var base := Bridge.EXPORT_DIR.path_join(out_name)
	var res: Dictionary = Bridge.run_hullyeah(src_glb, base)
	_last_hullyeah = res
	if bool(res.get("ok", false)):
		var js: Dictionary = res.get("json", {})
		_show_model_image(str(res["png"]))
		var hulls := int((js.get("hulls", {}) as Dictionary).get("count", 0))
		_model_summary.text = "Hullyeah 完成 ｜ 三角面 %d ｜ 水密 %s ｜ 部件 %d ｜ 凸包 %d ｜ UV 覆盖 %.0f%% ｜ 碰撞场景 %s（Godot StaticBody3D + ConvexPolygonShape3D）" % [
			int(js.get("tris", 0)), "是" if bool(js.get("watertight", false)) else "否", int(js.get("components", 0)), hulls, float((js.get("uv", {}) as Dictionary).get("coverage", 0.0)) * 100.0, str(res.get("tscn", ""))]
		_set_log(str(res.get("output", "")))
		status_message.emit("Hullyeah 网格处理+碰撞壳完成：%s" % str(res.get("tscn", "")), false)
	else:
		_model_summary.text = "Hullyeah 失败：%s" % str(res.get("error", "未知错误"))
		_set_log(str(res.get("output", "")) + "\n" + str(res.get("error", "")))
		status_message.emit("Hullyeah 失败：%s" % str(res.get("error", "未知错误")), true)
	return res


func _on_hullyeah_pressed() -> void:
	process_mesh()


func install_to_stage() -> Dictionary:
	var out_name := get_current_template_id()
	var src := str(_last_sculta.get("glb", ""))
	if src == "" or not FileAccess.file_exists(ProjectSettings.globalize_path(src)):
		var gen := generate_current()
		if not bool(gen.get("ok", false)):
			return gen
		src = str(gen.get("glb", ""))
	var res: Dictionary = Bridge.install_stage_model(_current_template_id, src)
	if bool(res.get("ok", false)):
		var sm: Dictionary = res.get("summary", {})
		_model_summary.text = "已写入舞台模型槽：%s ｜ %d 部件 / %d 三角面 / %d 字节 ｜ sha256 %s" % [str(res["dst"]), int(sm.get("parts", 0)), int(sm.get("tris", 0)), int(res.get("bytes", 0)), str(res.get("sha256", ""))]
		_refresh_model_history_ui()
		assets_changed.emit()
		status_message.emit("已写入模型槽：%s（舞台资源校验已刷新）" % str(res["dst"]), false)
	else:
		_model_summary.text = "写入失败：%s" % str(res.get("error", "未知错误"))
		status_message.emit("写入模型槽失败：%s" % str(res.get("error", "未知错误")), true)
	return res


func _on_install_pressed() -> void:
	install_to_stage()


# ── 3D→2D 烘焙页逻辑 ─────────────────────────────────────────

func _selected_actions() -> Array:
	var arr: Array = []
	for k in _action_checks.keys():
		if (_action_checks[k] as CheckBox).button_pressed:
			arr.append(str(k))
	return arr


func _selected_role() -> String:
	if _bake_role_opt == null or _bake_role_opt.selected < 0:
		return "ahe"
	var ridx := clampi(_bake_role_opt.selected, 0, _bake_role_ids.size() - 1)
	return _bake_role_ids[ridx]


func select_bake_role(role_id: String) -> void:
	if _bake_role_opt == null:
		return
	for i in range(_bake_role_ids.size()):
		if _bake_role_ids[i] == role_id:
			_bake_role_opt.select(i)
			break
	_refresh_bake_source_label()
	_refresh_bake_history_ui()
	_refresh_bake_view_for_role(role_id)


## v2.4：从角色工坊「去建模·烘焙继续制作」跳转过来，定位到烘焙子页并选中角色。
func open_for_role(role_id: String) -> void:
	_ensure_built()
	show_subtab(1)
	select_bake_role(role_id)
	status_message.emit("已定位到角色 %s：可继续调整 3D→2D 烘焙参数（常用/高级参数）" % role_id, false)


## v2.4：重新扫描烘焙产物与旧版模板，写角色成品汇总 index.json。
func refresh_character_summary() -> Dictionary:
	return CsCharacterSummary.rebuild()


func set_bake_options(patch: Dictionary) -> void:
	## 供脚本/测试设置烘焙附加选项（目前支持 assembly_path；空串=自动发现外部角色目录 assembly.json）。
	if patch.has("assembly_path"):
		_bake_assembly_path = String(patch["assembly_path"]).strip_edges()
		if _bake_assembly_edit != null:
			_bake_assembly_edit.text = _bake_assembly_path


func _collect_bake_options() -> Dictionary:
	var acts := _selected_actions()
	var frames := {}
	var fps := {}
	for aid in _bake_frames.keys():
		frames[str(aid)] = int((_bake_frames[aid] as SpinBox).value)
	for aid in _bake_fps.keys():
		fps[str(aid)] = int((_bake_fps[aid] as SpinBox).value)
	var opts := {
		"actions": acts,
		"cell": _selected_cell_value(),
		"directions": 8 if (_bake_dirs_opt != null and _bake_dirs_opt.selected == 1) else 4,
		"style": "pixel" if (_bake_style_opt != null and _bake_style_opt.selected == 1) else "painted",
		"frames": frames,
		"fps": fps,
		"margin_pct": float(_bake_margin_spin.value) if _bake_margin_spin != null else 0.10,
		"supersample": int(_bake_ss_spin.value) if _bake_ss_spin != null else 3,
		"camera_pitch_deg": float(_bake_pitch_spin.value) if _bake_pitch_spin != null else 3.0,
		"light_yaw_deg": float(_bake_light_yaw_spin.value) if _bake_light_yaw_spin != null else 28.0,
		"light_pitch_deg": float(_bake_light_pitch_spin.value) if _bake_light_pitch_spin != null else -38.0,
		"auto_fit": _bake_autofit_chk.button_pressed if _bake_autofit_chk != null else true,
		"use_rigged": _bake_use_rig_chk.button_pressed if _bake_use_rig_chk != null else true,
		"toon_preset": String(_bake_toon_opt.get_item_metadata(_bake_toon_opt.selected)) if (_bake_toon_opt != null and _bake_toon_opt.selected >= 0) else "pbr",
	}
	if _bake_assembly_path != "":
		opts["assembly_path"] = _bake_assembly_path
	return opts


func run_bake() -> Dictionary:
	if _baker == null:
		_baker = BakerScript.new()
		add_child(_baker)
	var role := _selected_role()
	var opts := _collect_bake_options()
	var acts: Array = opts.get("actions", [])
	if acts.is_empty():
		_bake_result.text = "请至少勾选一个动作。"
		status_message.emit("3D→2D 烘焙：未选择动作", true)
		return {"ok": false, "error": "未选择动作"}
	var est := _estimate_bake_atlas()
	if bool(est.get("over_limit", false)):
		var err_msg := "图集预计 %d×%d px，超过上限 %dpx，已拒绝烘焙：请减小单格尺寸、减少动作帧数或取消勾选动作。" % [int(est["width"]), int(est["height"]), int(est["limit"])]
		_bake_result.text = err_msg
		status_message.emit(err_msg, true)
		return {"ok": false, "error": "atlas over limit: %dx%d > %d" % [int(est["width"]), int(est["height"]), int(est["limit"])]}
	_btn_bake.disabled = true
	_bake_result.text = "烘焙中：%s 正在逐帧实拍（%s / %d 向 / %s / 真骨骼=%s）…" % [role, str(opts["cell"]), int(opts["directions"]), str(opts["style"]), "开" if bool(opts["use_rigged"]) else "关"]
	status_message.emit("3D→2D 烘焙中：%s（%s，%d 向，%s）…" % [role, ",".join(PackedStringArray(acts)), int(opts["directions"]), str(opts["style"])], false)
	# 烘焙前快照上一版（WP6）
	var snap := CsModelHistory.snapshot_bake(role)
	var res: Dictionary = await _baker.bake(role, BakerScript.DEFAULT_OUT_DIR, opts)
	_btn_bake.disabled = false
	_last_bake = res
	if bool(res.get("ok", false)):
		CsModelHistory.record_bake(role, res)
		_bake_manifest_cache.erase(role)
		_refresh_bake_view_for_role(role)
		var info: Dictionary = res.get("source", {})
		var ap: Dictionary = res.get("alpha_probe", {})
		var mode_text := "真骨骼逐帧 seek" if str(res.get("motion_mode", "")) == "rigged_skeletal_clips" else "静态程序化起伏"
		_bake_result.text = "烘焙完成：%s ｜ 路线 %s（源 %s，%d 三角面）｜ 动画 %d 个 ｜ 单格 %s ｜ %s ｜ %d 向 ｜ 产出 %d 文件 ｜ 用时 %.1fs ｜ 透明采样 %d / 不透明采样 %d ｜ SpriteFrames %s ｜ 目录 %s" % [
			role, mode_text, str(info.get("source", "")), int(info.get("triCount", 0)), int((res.get("animations", {}) as Dictionary).size()),
			_cell_text(res.get("cell", "")), str(res.get("style", "painted")), int((res.get("directions", []) as Array).size()),
			int(res.get("frames", 0)), float(res.get("elapsed_ms", 0)) / 1000.0, int(ap.get("transparent_samples", 0)), int(ap.get("opaque_samples", 0)),
			str(res.get("sprite_frames", "")), str(res.get("dir", ""))]
		_refresh_bake_source_label()
		_refresh_bake_history_ui()
		refresh_character_summary()
		status_message.emit("3D→2D 烘焙完成：%s → %s（%d 文件，%.1fs，%s）" % [role, str(res.get("dir", "")), int(res.get("frames", 0)), float(res.get("elapsed_ms", 0)) / 1000.0, mode_text], false)
	else:
		_bake_result.text = "烘焙失败：%s" % str(res.get("error", "未知错误"))
		if not bool(snap.get("skipped", true)):
			_bake_result.text += "（上一版快照已保留，可点【回退上一版烘焙】）"
		_refresh_bake_history_ui()
		status_message.emit("3D→2D 烘焙失败：%s" % str(res.get("error", "未知错误")), true)
	return res


func _cell_text(v: Variant) -> String:
	if v is Vector2i:
		return "%d×%d" % [(v as Vector2i).x, (v as Vector2i).y]
	if v is Array and (v as Array).size() >= 2:
		return "%s×%s" % [str(v[0]), str(v[1])]
	return str(v)


func _on_bake_pressed() -> void:
	await run_bake()


func _on_rig_pressed() -> void:
	run_role_rig()


## 真骨骼绑定（同步约 1–2 秒）：写 build/stage_studio/rig/<role>/<role>_rigged.godot.glb + rig_manifest.json
func run_role_rig() -> Dictionary:
	var role := _selected_role()
	if _btn_rig != null:
		_btn_rig.disabled = true
	_bake_result.text = "真骨骼绑定中：%s（BoneDry biped_rig + bind_skin + idle/walk/run）…" % role
	status_message.emit("真骨骼绑定中：%s（BoneDry 独立进程）…" % role, false)
	var res: Dictionary = RoleRigBridge.build_role_rig(role, {})
	if _btn_rig != null:
		_btn_rig.disabled = false
	if bool(res.get("ok", false)):
		_bake_result.text = "真骨骼绑定完成：%s ｜ %s（%.2fs）｜ 骨骼 20 · clip idle/walk/run ｜ 下一步点【烘焙当前角色】即可按真骨骼逐帧实拍（可先关掉模板人台自动隐藏由烘焙器处理）。" % [role, str(res.get("rig_glb", "")), float(res.get("elapsed_ms", 0)) / 1000.0]
		refresh_character_summary()
		status_message.emit("真骨骼绑定完成：%s → %s" % [role, str(res.get("rig_glb", ""))], false)
	else:
		_bake_result.text = "真骨骼绑定失败：%s" % str(res.get("error", "未知错误"))
		status_message.emit("真骨骼绑定失败：%s" % str(res.get("error", "未知错误")), true)
	_refresh_bake_source_label()
	return res


func _refresh_bake_source_label() -> void:
	if _bake_source_label == null:
		return
	var role := _selected_role()
	var rig_res := RoleRigBridge.rigged_glb_res(role)
	if FileAccess.file_exists(ProjectSettings.globalize_path(rig_res)):
		var sz := FileAccess.get_file_as_bytes(ProjectSettings.globalize_path(rig_res)).size()
		_bake_source_label.text = "真骨骼源：已找到 %s（%d 字节）→ 烘焙默认走真骨骼逐帧 seek；取消勾选可强制静态程序化。" % [rig_res, sz]
		_bake_source_label.modulate = Color(0.78, 0.92, 0.74)
	else:
		_bake_source_label.text = "真骨骼源：未找到 %s（先点【真骨骼绑定】）→ 当前烘焙会走静态中模 + 程序化起伏。" % rig_res
		_bake_source_label.modulate = Color(0.95, 0.82, 0.62)


func _refresh_bake_history_ui() -> void:
	if _bake_history_label == null:
		return
	var role := _selected_role()
	var cmp := CsModelHistory.bake_compare(role)
	var cur: Dictionary = cmp.get("current", {})
	var prev: Dictionary = cmp.get("previous", {})
	if cur.is_empty() or str(cur.get("source", "")) == "":
		_bake_history_label.text = "烘焙历史（%s）：当前尚无 manifest；历史记录 %d 条" % [role, int(cmp.get("history_count", 0))]
	else:
		var cur_txt := "当前：%s / %s / %s / %s 向 / %s ｜ manifest sha %s" % [
			str(cur.get("source", "")), str(cur.get("motion_mode", "")), str(cur.get("style", "")),
			str((cur.get("directions", []) as Array).size()), str(cur.get("frames", {})), str(cur.get("manifest_sha256", "")).substr(0, 12)]
		var prev_txt := "无上一版快照"
		if not prev.is_empty():
			prev_txt = "上一版：%s / %s / %s / %s 向 / %s ｜ manifest sha %s" % [
				str(prev.get("source", "")), str(prev.get("motion_mode", "")), str(prev.get("style", "")),
				str((prev.get("directions", []) as Array).size()), str(prev.get("frames", {})), str(prev.get("manifest_sha256", "")).substr(0, 12)]
		_bake_history_label.text = "烘焙历史（%s，共 %d 条）：\n%s\n%s" % [role, int(cmp.get("history_count", 0)), cur_txt, prev_txt]
	if _btn_bake_revert != null:
		_btn_bake_revert.disabled = not bool(cmp.get("can_revert", false))


func _on_bake_revert_pressed() -> void:
	var role := _selected_role()
	var r := CsModelHistory.revert_bake(role)
	if bool(r.get("ok", false)):
		var prev_dir := BakerScript.DEFAULT_OUT_DIR.path_join(role)
		_bake_manifest_cache.erase(role)
		_refresh_bake_view_for_role(role)
		_bake_result.text = "已回退上一版烘焙：%s ｜ 恢复 %d 个文件 ｜ 重写 ctex %d 个 ｜ 来源快照 %s（回退前已快照当前版，可再回退）" % [
			role, int(r.get("restored_files", 0)), int(r.get("ctex_rewritten", 0)), str(r.get("restored_from", ""))]
		_refresh_bake_history_ui()
		refresh_character_summary()
		status_message.emit("烘焙已回退上一版：%s" % role, false)
	else:
		_bake_result.text = "回退失败：%s" % str(r.get("error", "未知错误"))
		status_message.emit("烘焙回退失败：%s" % str(r.get("error", "未知错误")), true)


# ── 批量队列回调 ────────────────────────────────────────────────

func _build_model_jobs() -> Array:
	var arr: Array = []
	for t in Bridge.TEMPLATES:
		var tid := str(t["id"])
		arr.append({"kind": "model", "params": {"template_id": tid, "out_name": tid, "script_text": Bridge.load_template(tid), "process_mesh": true, "install": true, "render": true}, "label": "建模+Hullyeah+安装 " + tid})
	return arr


func _on_queue_add_pressed() -> void:
	_ensure_queue()
	if _queue.is_running():
		status_message.emit("队列正在运行：等当前批次结束后再加入（或先取消排队）", true)
		return
	var role := _selected_role()
	var n := 0
	var opts := _collect_bake_options()
	if _q_chk_models != null and _q_chk_models.button_pressed:
		for it in _build_model_jobs():
			_queue.add_job(str(it["kind"]), it["params"], str(it["label"]))
			n += 1
	if _q_chk_rig != null and _q_chk_rig.button_pressed:
		_queue.add_job("rig", {"role_id": role}, "真骨骼绑定 " + role); n += 1
	if _q_chk_bake != null and _q_chk_bake.button_pressed:
		if (opts.get("actions", []) as Array).is_empty():
			status_message.emit("队列：烘焙需要至少勾选一个动作", true)
		else:
			_queue.add_job("bake", {"role_id": role, "options": opts}, "烘焙 %s（%s/%d向/%s）" % [role, str(opts["cell"]), int(opts["directions"]), str(opts["style"])]); n += 1
	_refresh_queue_label()
	status_message.emit("队列新增 %d 项，共 %d 项待执行" % [n, int(_queue.get_progress_summary().get("queued", 0))], false)


func _on_queue_preset_pressed() -> void:
	_ensure_queue()
	if _queue.is_running():
		status_message.emit("队列正在运行：等当前批次结束（或先取消排队）", true)
		return
	for it in _build_model_jobs():
		_queue.add_job(str(it["kind"]), it["params"], str(it["label"]))
	for rc in ROLE_CHOICES:
		_queue.add_job("rig", {"role_id": str(rc[0])}, "真骨骼绑定 " + str(rc[0]))
	var base_opts := _collect_bake_options()
	for rc in ROLE_CHOICES:
		var o := base_opts.duplicate(true)
		_queue.add_job("bake", {"role_id": str(rc[0]), "options": o}, "烘焙 %s（默认参数）" % str(rc[0]))
	_refresh_queue_label()
	status_message.emit("已加入整套批量：4 模板建模 + 2 角色绑定 + 2 角色烘焙（共 %d 项），点【开始队列】运行" % _queue.jobs.size(), false)


func _on_queue_start_pressed() -> void:
	_ensure_queue()
	if not _queue.start():
		status_message.emit("队列为空或正在运行", true)


func _on_queue_cancel_pressed() -> void:
	_ensure_queue()
	_queue.cancel()
	_refresh_queue_label()


func _on_queue_status_changed(text: String) -> void:
	if _queue_label != null:
		_queue_label.text = text + "\n" + _queue_lines()


func _queue_lines() -> String:
	if _queue == null:
		return ""
	var lines: Array[String] = []
	var jobs: Array = _queue.jobs
	for i in range(jobs.size()):
		var j: Dictionary = jobs[i]
		var mark := {"queued": "…", "running": "▶", "done": "✓", "failed": "✗", "cancelled": "—"}.get(str(j.get("status", "")), "?")
		var ms := int(j.get("elapsed_ms", 0))
		lines.append("%s [%d] %s ｜ %s%s" % [mark, i + 1, str(j.get("label", "")), str(j.get("message", "")), (" ｜ %.2fs" % (ms / 1000.0)) if ms > 0 else ""])
	if lines.size() > 12:
		lines = lines.slice(lines.size() - 12)
	return "\n".join(lines)


func _refresh_queue_label() -> void:
	if _queue_label == null or _queue == null:
		return
	var sm: Dictionary = _queue.get_progress_summary()
	_queue_label.text = "队列：总 %d · 排队 %d · 完成 %d · 失败 %d · 取消 %d\n%s" % [
		int(sm.get("total", 0)), int(sm.get("queued", 0)), int(sm.get("done", 0)), int(sm.get("failed", 0)), int(sm.get("cancelled", 0)), _queue_lines()]


func _on_queue_job_started(index: int, _job: Dictionary) -> void:
	_refresh_queue_label()
	status_message.emit("队列开始第 %d 项…" % (index + 1), false)


func _on_queue_job_progress(index: int, _job: Dictionary, message: String) -> void:
	if _queue_label != null:
		_queue_label.text = "[%d] %s\n%s" % [index + 1, message, _queue_lines()]


func _on_queue_job_finished(index: int, job: Dictionary, res: Dictionary) -> void:
	_refresh_queue_label()
	if not bool(res.get("ok", false)):
		return
	var kind := str(job.get("kind", ""))
	if kind == "bake":
		var prev := str(res.get("walk_preview", ""))
		var baked_role := str((job.get("params", {}) as Dictionary).get("role_id", _selected_role()))
		_bake_manifest_cache.erase(baked_role)
		if baked_role == _selected_role():
			_refresh_bake_view_for_role(baked_role)
		elif prev != "":
			_show_bake_image(prev)
		_last_bake = res
		_bake_result.text = "队列烘焙完成 [%d] %s ｜ 源 %s ｜ %s ｜ %s" % [index + 1, str(job.get("label", "")), str((res.get("source", {}) as Dictionary).get("source", "")), str(res.get("motion_mode", "")), str(res.get("sprite_frames", ""))]
		_refresh_bake_history_ui()
		_refresh_bake_source_label()
	elif kind == "rig":
		_bake_result.text = "队列真骨骼绑定完成 [%d]：%s" % [index + 1, str(res.get("rig_glb", ""))]
		_refresh_bake_source_label()
	elif kind == "model":
		_model_summary.text = "队列建模完成 [%d]：%s → %s ｜ 三角面 %d ｜ 碰撞壳 %s" % [index + 1, str(res.get("out_name", "")), str(res.get("glb", "")), int(res.get("tris", 0)), str(res.get("collision", ""))]
		_refresh_model_history_ui()


func _on_queue_finished(report: Dictionary) -> void:
	_refresh_queue_label()
	var ok_all := bool(report.get("ok", false))
	_queue_label.text = "队列结束：成功 %d / 失败 %d / 取消 %d ｜ 用时 %.1fs ｜ 报告 %s\n%s" % [
		int(report.get("ok_count", 0)), int(report.get("failed_count", 0)), int(report.get("cancelled_count", 0)),
		float(report.get("elapsed_ms", 0)) / 1000.0, str(report.get("report_path", "")), _queue_lines()]
	_refresh_bake_history_ui()
	_refresh_model_history_ui()
	if int(report.get("ok_count", 0)) > 0:
		refresh_character_summary()
		assets_changed.emit()
	status_message.emit("批量队列结束：成功 %d / 失败 %d / 取消 %d ｜ 报告 %s" % [int(report.get("ok_count", 0)), int(report.get("failed_count", 0)), int(report.get("cancelled_count", 0)), str(report.get("report_path", ""))], not ok_all)


# ── 模型槽历史回退（WP6） ──────────────────────────────────────

func _current_stage_history_name() -> String:
	var res := Bridge.stage_model_path(_current_template_id)
	return res.get_file().get_basename()


func _refresh_model_history_ui() -> void:
	if _model_history_label == null:
		return
	var name := _current_stage_history_name()
	var cmp := CsModelHistory.stage_compare(name)
	var cur: Dictionary = cmp.get("current", {})
	var prev: Dictionary = cmp.get("previous", {})
	if cur.is_empty():
		_model_history_label.text = "模型槽历史（%s）：尚无记录（每次写入模型槽前会自动备份旧 GLB）" % name
	else:
		_model_history_label.text = "模型槽历史（%s，共 %d 条）：当前 %d 三角面/%d 字节/sha %s ｜ 上一版备份 %s（%d 三角面/%d 字节/sha %s）" % [
			name, int(cmp.get("history_count", 0)), int(cur.get("tris", 0)), int(cur.get("bytes", 0)), str(cur.get("sha256", "")).substr(0, 10),
			("有" if not prev.is_empty() else "无"), int(prev.get("tris", 0)), int(prev.get("bytes", 0)), str(prev.get("sha256", "")).substr(0, 10)]
	if _btn_model_revert != null:
		_btn_model_revert.disabled = not bool(cmp.get("can_revert", false))


func _on_model_revert_pressed() -> void:
	var name := _current_stage_history_name()
	var r := CsModelHistory.revert_stage_model(name)
	if bool(r.get("ok", false)):
		_model_history_label.text = "已回退模型槽 %s：恢复 %s ｜ 新 sha256 %s（回退前的当前版已快照，可再回退）" % [name, str(r.get("restored_from", "")), str(r.get("sha256", "")).substr(0, 16)]
		assets_changed.emit()
		status_message.emit("模型槽已回退上一版：%s → %s" % [name, str(r.get("dst", ""))], false)
	else:
		status_message.emit("模型槽回退失败：%s" % str(r.get("error", "未知错误")), true)
	_refresh_model_history_ui()


func get_job_queue():
	_ensure_queue()
	return _queue


func run_bone_dry_sample() -> Dictionary:
	var script_text := Bridge._read(Bridge.TEMPLATE_DIR.path_join("biped_walk.bd"))
	var res: Dictionary = Bridge.run_bonedry_sample(script_text, "biped_walk", "res://build/stage_studio/bone_dry")
	_last_bonedry = res
	if bool(res.get("ok", false)):
		_show_bake_image(str(res["png"]))
		var sm: Dictionary = res.get("glb_summary", {})
		_bake_result.text = "BoneDry 样张完成：%s（8 帧连环图）｜ GLB %s（%d 三角面）｜ 说明：BoneDry 自带参数化双足骨架 + walk_cycle，不是当前角色自动蒙皮。" % [str(res["png"]), str(res["glb"]), int(sm.get("tris", 0))]
		status_message.emit("BoneDry 骨骼行走样张完成：%s + %s" % [str(res["png"]), str(res["glb"])], false)
	else:
		_bake_result.text = "BoneDry 样张失败：%s" % str(res.get("error", "未知错误"))
		status_message.emit("BoneDry 样张失败：%s" % str(res.get("error", "未知错误")), true)
	return res


func _on_bonedry_pressed() -> void:
	run_bone_dry_sample()


func get_baker():
	return _baker


func get_vector_panel():
	return vector_panel


## 通用 3D 回填入口：由主壳接给 AI 窗口的 model_backfill_handler；AI 模块不直接依赖 vector3d。
func backfill_vector_model(context: Dictionary, result: Dictionary, task_id: String = "") -> Dictionary:
	if vector_panel == null or not is_instance_valid(vector_panel):
		return {"ok": false, "error": "矢量设定面板尚未就绪"}
	return vector_panel.call("backfill_vector_model", context, result, task_id)


func show_model_exports_for_screenshot(template_id: String = "jiangnan_shop") -> void:
	select_template(template_id)
	show_subtab(0)
	var png := Bridge.EXPORT_DIR.path_join(template_id + ".png")
	if FileAccess.file_exists(ProjectSettings.globalize_path(png)):
		_show_model_image(png)


func show_bake_preview_for_screenshot(role_id: String = "ahe") -> void:
	show_subtab(1)
	select_bake_role(role_id)
	var p := BakerScript.DEFAULT_OUT_DIR.path_join(role_id).path_join("walk_preview.png")
	if FileAccess.file_exists(ProjectSettings.globalize_path(p)):
		_show_bake_image(p)