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

const Bridge := preload("res://addons/character_studio/sculta/sculta_bridge.gd")
const BakerScript := preload("res://addons/character_studio/bake3d/sprite_baker.gd")
const ROLE_CHOICES: Array = [["ahe", "阿禾"], ["res_gu", "顾婶"]]

var _subtab := 0
var _subtab_buttons: Array[Button] = []
var _sub_pages: Array[Control] = []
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
	for i in range(2):
		var b := Button.new()
		b.text = "① Sculta 建模（.sculta → GLB + PNG）" if i == 0 else "② 3D→2D 烘焙（行走图 / 序列帧 / 静帧）"
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(300, 30)
		b.pressed.connect(_on_subtab_pressed.bind(i))
		bar.add_child(b)
		_subtab_buttons.append(b)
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
	for p in _sub_pages:
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stack.add_child(p)
	_on_subtab_pressed(0)


func _build_model_page() -> Control:
	var page := HSplitContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left_wrap := PanelContainer.new()
	left_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_wrap.custom_minimum_size = Vector2(760, 0)
	page.add_child(left_wrap)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 5)
	left_wrap.add_child(left)

	var row_t := HBoxContainer.new()
	var tl := Label.new()
	tl.text = "模板"
	tl.custom_minimum_size = Vector2(44, 0)
	row_t.add_child(tl)
	_template_opt = OptionButton.new()
	_template_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(Bridge.TEMPLATES.size()):
		_template_opt.add_item(str(Bridge.TEMPLATES[i]["label"]), i)
	_template_opt.item_selected.connect(_on_template_selected)
	row_t.add_child(_template_opt)
	var ol := Label.new()
	ol.text = "输出名"
	row_t.add_child(ol)
	_out_name_edit = LineEdit.new()
	_out_name_edit.custom_minimum_size = Vector2(170, 0)
	_out_name_edit.text = "jiangnan_shop"
	_out_name_edit.tooltip_text = "输出到 build/stage_studio/sculta/exports/<输出名>.glb 与 .png"
	row_t.add_child(_out_name_edit)
	left.add_child(row_t)

	var edit_label := Label.new()
	edit_label.text = "Sculta-Pipe 脚本（可编辑；语法：name = source | op | op，Z 向上，1 单位 = 1m；--strict 要求每个具名部件水密）"
	edit_label.add_theme_font_size_override("font_size", 11)
	edit_label.modulate = Color(1, 1, 1, 0.68)
	left.add_child(edit_label)
	_script_edit = TextEdit.new()
	_script_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_script_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_script_edit.custom_minimum_size = Vector2(0, 380)
	_script_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	_script_edit.add_theme_font_size_override("font_size", 12)
	left.add_child(_script_edit)

	var btns := HFlowContainer.new()
	btns.add_theme_constant_override("h_separation", 5)
	btns.add_theme_constant_override("v_separation", 4)
	left.add_child(btns)
	_btn_generate = Button.new()
	_btn_generate.text = "校验并生成 GLB + 预览 PNG"
	_btn_generate.pressed.connect(_on_generate_pressed)
	btns.add_child(_btn_generate)
	_btn_views = Button.new()
	_btn_views.text = "四视图（front/right/top/iso）"
	_btn_views.pressed.connect(_on_views_pressed)
	btns.add_child(_btn_views)
	_hull_btn = Button.new()
	_hull_btn.text = "Hullyeah：网格整理 + 碰撞壳 .tscn"
	_hull_btn.tooltip_text = "焊接/修法线/减面到 3000 三角/UV 打包/每构件凸包 → _ready.glb + _collision.tscn（Godot StaticBody3D）+ 预览 PNG"
	_hull_btn.pressed.connect(_on_hullyeah_pressed)
	btns.add_child(_hull_btn)
	_install_btn = Button.new()
	_install_btn.text = "写入舞台模型槽"
	_install_btn.tooltip_text = "铺面写入 assets/art/stage/models/model_shop.glb 并更新 manifest；其余模板写入 models/<名字>.glb"
	_install_btn.pressed.connect(_on_install_pressed)
	btns.add_child(_install_btn)

	# v2.2 WP6：模型槽历史对比与回退
	var row_hist := HBoxContainer.new()
	row_hist.add_theme_constant_override("separation", 6)
	_model_history_label = Label.new()
	_model_history_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_model_history_label.add_theme_font_size_override("font_size", 11)
	_model_history_label.modulate = Color(1, 1, 1, 0.78)
	_model_history_label.text = "模型槽历史：尚无记录"
	row_hist.add_child(_model_history_label)
	_btn_model_revert = Button.new()
	_btn_model_revert.text = "回退上一版模型槽"
	_btn_model_revert.disabled = true
	_btn_model_revert.tooltip_text = "把上一份覆盖前自动备份的 GLB 恢复到舞台模型槽（回退前会先快照当前版本）"
	_btn_model_revert.pressed.connect(_on_model_revert_pressed)
	row_hist.add_child(_btn_model_revert)
	left.add_child(row_hist)

	var out_hint := Label.new()
	out_hint.text = "产出目录：build/stage_studio/sculta/exports/ ｜ 工具：tools/sculta（Sculta 0.4.7 npm/WASM，Node 运行）· tools/ecosystem/hullyeah（0.4.0，原生 exe）"
	out_hint.add_theme_font_size_override("font_size", 11)
	out_hint.modulate = Color(1, 1, 1, 0.58)
	out_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(out_hint)

	var right_wrap := PanelContainer.new()
	right_wrap.custom_minimum_size = Vector2(560, 0)
	right_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(right_wrap)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 5)
	right_wrap.add_child(right)
	var ph := Label.new()
	ph.text = "Sculta 实拍预览（Sculta 自带零 GPU 渲染器）"
	ph.add_theme_font_size_override("font_size", 14)
	ph.add_theme_color_override("font_color", Color("#d8c08a"))
	right.add_child(ph)
	_model_preview = TextureRect.new()
	_model_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_model_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_model_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_model_preview.custom_minimum_size = Vector2(480, 360)
	right.add_child(_model_preview)
	_model_summary = Label.new()
	_model_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_model_summary.add_theme_font_size_override("font_size", 12)
	_model_summary.text = "选一个模板，点【校验并生成 GLB + 预览 PNG】。"
	right.add_child(_model_summary)
	_model_log = TextEdit.new()
	_model_log.editable = false
	_model_log.custom_minimum_size = Vector2(0, 130)
	_model_log.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_model_log.add_theme_font_size_override("font_size", 11)
	right.add_child(_model_log)
	return page


func _build_bake_page() -> Control:
	var page := HSplitContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left_wrap := PanelContainer.new()
	left_wrap.custom_minimum_size = Vector2(640, 0)
	left_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(left_wrap)
	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_wrap.add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 5)
	left_scroll.add_child(left)
	var h := Label.new()
	h.text = "v2.2 · 3D 模型 → 2D 序列帧（真骨骼 / 静态程序化 · 透明底正交实拍）"
	h.add_theme_font_size_override("font_size", 15)
	h.add_theme_color_override("font_color", Color("#d8c08a"))
	left.add_child(h)

	# ── 角色与真骨骼绑定 ──
	var row_r := HBoxContainer.new()
	row_r.add_theme_constant_override("separation", 6)
	var rl := Label.new()
	rl.text = "角色"
	rl.custom_minimum_size = Vector2(44, 0)
	row_r.add_child(rl)
	_bake_role_opt = OptionButton.new()
	_bake_role_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(ROLE_CHOICES.size()):
		_bake_role_opt.add_item(str(ROLE_CHOICES[i][1]), i)
	_bake_role_opt.item_selected.connect(func(_i: int): _refresh_bake_history_ui())
	row_r.add_child(_bake_role_opt)
	_btn_rig = Button.new()
	_btn_rig.text = "真骨骼绑定（BoneDry）"
	_btn_rig.tooltip_text = "中模 JSON → 源 GLB → BoneDry biped_rig + bind_skin（CoR）+ idle/walk/run 三段骨骼动画 → <role>_rigged.godot.glb（20 骨骼 + AnimationPlayer）。约 1–2 秒。"
	_btn_rig.pressed.connect(_on_rig_pressed)
	row_r.add_child(_btn_rig)
	left.add_child(row_r)
	_bake_source_label = Label.new()
	_bake_source_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bake_source_label.add_theme_font_size_override("font_size", 11)
	_bake_source_label.modulate = Color(1, 1, 1, 0.72)
	_bake_source_label.text = "真骨骼源：未检测"
	left.add_child(_bake_source_label)

	# ── 烘焙参数 ──
	var prow1 := HFlowContainer.new()
	prow1.add_theme_constant_override("h_separation", 8)
	prow1.add_theme_constant_override("v_separation", 4)
	left.add_child(prow1)
	var l_cell := Label.new(); l_cell.text = "单格"; prow1.add_child(l_cell)
	_bake_cell_opt = OptionButton.new()
	_bake_cell_opt.add_item("小 128×192", 0)
	_bake_cell_opt.add_item("标准 192×288（默认）", 1)
	_bake_cell_opt.add_item("大 256×384", 2)
	_bake_cell_opt.add_item("超大 384×576", 3)
	_bake_cell_opt.add_item("特大 512×768", 4)
	_bake_cell_opt.add_item("自定义…", 5)
	_bake_cell_opt.select(1)
	_bake_cell_opt.tooltip_text = "单格像素尺寸（列×行）；标准 192×288 与 assets/art/npc3d 序列帧同规格；自定义范围 64–512 × 64–768"
	_bake_cell_opt.item_selected.connect(func(_i: int): _on_bake_cell_changed())
	prow1.add_child(_bake_cell_opt)
	var l_dir := Label.new(); l_dir.text = "方向"; prow1.add_child(l_dir)
	_bake_dirs_opt = OptionButton.new()
	_bake_dirs_opt.add_item("4 向（down/left/right/up）", 0)
	_bake_dirs_opt.add_item("8 向（含对角）", 1)
	_bake_dirs_opt.item_selected.connect(func(_i: int): _update_bake_cell_hint())
	prow1.add_child(_bake_dirs_opt)
	var l_style := Label.new(); l_style.text = "风格"; prow1.add_child(l_style)
	_bake_style_opt = OptionButton.new()
	_bake_style_opt.add_item("厚涂 painted（默认）", 0)
	_bake_style_opt.add_item("像素 pixel（低清+最近邻）", 1)
	_bake_style_opt.tooltip_text = "像素风=按 1/6 分辨率渲染后最近邻放大并关抗锯齿（思路借鉴 Godot Pixel Renderer MIT，未复制代码）"
	prow1.add_child(_bake_style_opt)

	# 自定义单格宽高（只有“自定义…”选中时显示）
	_bake_custom_row = HBoxContainer.new()
	_bake_custom_row.add_theme_constant_override("separation", 6)
	_bake_custom_row.visible = false
	left.add_child(_bake_custom_row)
	var l_cw := Label.new(); l_cw.text = "自定义宽"; _bake_custom_row.add_child(l_cw)
	_bake_custom_w_spin = _mk_spin(64, 512, 1, 192)
	_bake_custom_w_spin.custom_minimum_size = Vector2(70, 0)
	_bake_custom_w_spin.value_changed.connect(func(_v): _update_bake_cell_hint())
	_bake_custom_row.add_child(_bake_custom_w_spin)
	var l_x := Label.new(); l_x.text = "× 高"; _bake_custom_row.add_child(l_x)
	_bake_custom_h_spin = _mk_spin(64, 768, 1, 288)
	_bake_custom_h_spin.custom_minimum_size = Vector2(70, 0)
	_bake_custom_h_spin.value_changed.connect(func(_v): _update_bake_cell_hint())
	_bake_custom_row.add_child(_bake_custom_h_spin)
	var l_px := Label.new(); l_px.text = "px（64–512 × 64–768）"; _bake_custom_row.add_child(l_px)

	_bake_cell_hint = Label.new()
	_bake_cell_hint.text = "图集预估：—"
	_bake_cell_hint.add_theme_font_size_override("font_size", 11)
	_bake_cell_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_bake_cell_hint)

	var prow2 := HFlowContainer.new()
	prow2.add_theme_constant_override("h_separation", 8)
	prow2.add_theme_constant_override("v_separation", 4)
	left.add_child(prow2)
	_bake_use_rig_chk = CheckBox.new()
	_bake_use_rig_chk.text = "使用真骨骼绑定（有 rig 时逐帧 seek 骨骼动画）"
	_bake_use_rig_chk.button_pressed = true
	_bake_use_rig_chk.tooltip_text = "关掉则强制走静态中模程序化起伏摆动（兜底路线）"
	prow2.add_child(_bake_use_rig_chk)
	_bake_autofit_chk = CheckBox.new()
	_bake_autofit_chk.text = "Auto-fit（触边自动缩小重拍）"
	_bake_autofit_chk.button_pressed = true
	prow2.add_child(_bake_autofit_chk)

	# ── 高级参数折叠（默认收起，控件与功能全部保留）──
	_bake_advanced_btn = Button.new()
	_bake_advanced_btn.text = "▸ 高级参数（边距 / 超采样 / 相机与灯光 / 逐动作帧数 / 规格说明）"
	_bake_advanced_btn.toggle_mode = true
	_bake_advanced_btn.button_pressed = false
	_bake_advanced_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_bake_advanced_btn.tooltip_text = "展开后是原有全部高级烘焙参数；默认收起只为减少常用区干扰，不删除任何功能"
	_bake_advanced_btn.toggled.connect(_on_bake_advanced_toggled)
	left.add_child(_bake_advanced_btn)
	_bake_advanced_box = VBoxContainer.new()
	_bake_advanced_box.visible = false
	_bake_advanced_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_advanced_box.add_theme_constant_override("separation", 5)
	left.add_child(_bake_advanced_box)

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

	# ── 动作与逐动作帧数 / fps ──
	var row_a := HBoxContainer.new()
	row_a.add_theme_constant_override("separation", 6)
	_bake_advanced_box.add_child(row_a)
	for a in BakerScript.ACTIONS:
		var aid := str(a["id"])
		var cb := CheckBox.new()
		cb.text = "%s" % str(a["label"])
		cb.button_pressed = true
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

	var spec := Label.new()
	spec.text = "默认规格：单格 192×288 · 4 向 · 厚涂 · 待机4帧/6fps、行走6帧/8fps、小跑6帧/12fps，3× 超采样后降采样、透明底；可选 384×576、512×768 或自定义 64–512 × 64–768；图集宽高超过 8192px 时拒绝并提示减小单格/帧数/方向。"
	spec.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spec.add_theme_font_size_override("font_size", 11)
	spec.modulate = Color(1, 1, 1, 0.72)
	_bake_advanced_box.add_child(spec)
	var spec2 := Label.new()
	spec2.text = "每个角色产出：build/stage_studio/sprite_bake/<role>/（图集、横条、逐帧 PNG、still、walk_preview、manifest.json、<role>.tres、<role>_preview.tscn、frames_meta.json）+ assets/art/character_studio_bake/<role>/（Godot 可直接 ResourceLoader.load 的图集 + SpriteFrames + 预览场景）。"
	spec2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spec2.add_theme_font_size_override("font_size", 11)
	spec2.modulate = Color(1, 1, 1, 0.72)
	_bake_advanced_box.add_child(spec2)

	var row_b := HFlowContainer.new()
	row_b.add_theme_constant_override("h_separation", 6)
	row_b.add_theme_constant_override("v_separation", 4)
	left.add_child(row_b)
	_btn_bake = Button.new()
	_btn_bake.text = "烘焙当前角色（按上方参数）"
	_btn_bake.pressed.connect(_on_bake_pressed)
	row_b.add_child(_btn_bake)
	_btn_bake_revert = Button.new()
	_btn_bake_revert.text = "回退上一版烘焙"
	_btn_bake_revert.disabled = true
	_btn_bake_revert.tooltip_text = "恢复最近一次烘焙前快照（build 与 godot 资源两目录，并重写 ctex）"
	_btn_bake_revert.pressed.connect(_on_bake_revert_pressed)
	row_b.add_child(_btn_bake_revert)
	_btn_open_dir = Button.new()
	_btn_open_dir.text = "打开输出目录"
	_btn_open_dir.pressed.connect(func():
		var d := ProjectSettings.globalize_path(BakerScript.DEFAULT_OUT_DIR)
		DirAccess.make_dir_recursive_absolute(d)
		OS.shell_open(d))
	row_b.add_child(_btn_open_dir)
	_btn_bonedry = Button.new()
	_btn_bonedry.text = "BoneDry 骨骼样张（实验）"
	_btn_bonedry.tooltip_text = "调用 BoneDry 0.2.0 内置 biped 样张脚本：8 帧连环 PNG + 带 clip 的 GLB（参数化双足人偶，不是当前角色）。"
	_btn_bonedry.pressed.connect(_on_bonedry_pressed)
	row_b.add_child(_btn_bonedry)

	_bake_result = Label.new()
	_bake_result.text = "尚未烘焙。"
	_bake_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bake_result.add_theme_font_size_override("font_size", 12)
	left.add_child(_bake_result)

	# ── 批量与历史折叠（默认收起；队列/说明/历史/回退全部保留）──
	_bake_more_btn = Button.new()
	_bake_more_btn.text = "▸ 批量队列 / 运行说明 / 烘焙历史（展开）"
	_bake_more_btn.toggle_mode = true
	_bake_more_btn.button_pressed = false
	_bake_more_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_bake_more_btn.toggled.connect(_on_bake_more_toggled)
	left.add_child(_bake_more_btn)
	_bake_more_box = VBoxContainer.new()
	_bake_more_box.visible = false
	_bake_more_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_more_box.add_theme_constant_override("separation", 5)
	left.add_child(_bake_more_box)
	# ── 批量队列 ──
	_bake_more_box.add_child(HSeparator.new())
	var qh := Label.new()
	qh.text = "批量队列（串行 · 失败隔离 · 报告落盘 build/stage_studio/jobs/）"
	qh.add_theme_font_size_override("font_size", 13)
	qh.add_theme_color_override("font_color", Color("#d8c08a"))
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
	_queue_label.modulate = Color(0.82, 0.90, 0.82)
	_queue_label.text = "队列空闲。"
	_bake_more_box.add_child(_queue_label)

	_bake_more_box.add_child(HSeparator.new())
	_bake_note = Label.new()
	_bake_note.text = "源路线说明：检测到 <role>_rigged.godot.glb 时走真骨骼逐帧 seek（BoneDry 20 骨骼 + idle/walk/run clip），否则退回静态中模程序化起伏。manifest 的 motion_mode/source 会如实记录实际路线；自动蒙皮在裙摆/靴口可能有穿插，属于 BoneDry 标准骨架 + CoR 权重的已知边界。"
	_bake_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bake_note.add_theme_font_size_override("font_size", 11)
	_bake_note.add_theme_color_override("font_color", Color("#e6c47a"))
	_bake_more_box.add_child(_bake_note)

	_bake_history_label = Label.new()
	_bake_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bake_history_label.add_theme_font_size_override("font_size", 11)
	_bake_history_label.modulate = Color(1, 1, 1, 0.78)
	_bake_history_label.text = "烘焙历史：尚无记录"
	_bake_more_box.add_child(_bake_history_label)

	var right_wrap := PanelContainer.new()
	right_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(right_wrap)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right_wrap.add_child(right)
	var ph := Label.new()
	ph.text = "烘焙预览（当前方向/风格预览图；BoneDry 样张会临时替换）"
	ph.add_theme_font_size_override("font_size", 14)
	ph.add_theme_color_override("font_color", Color("#d8c08a"))
	right.add_child(ph)
	_bake_preview = TextureRect.new()
	_bake_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bake_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bake_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bake_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bake_preview.custom_minimum_size = Vector2(480, 360)
	right.add_child(_bake_preview)
	var tip := Label.new()
	tip.text = "Godot 即用：图集 PNG + 同目录 .import/.ctex 已写好，<role>.tres（SpriteFrames）里每个方向一个 AtlasTexture，动画名 <动作>_<方向>（如 walk_down）；<role>_preview.tscn 是挂好 AnimatedSprite2D 的预览场景。"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 11)
	tip.modulate = Color(1, 1, 1, 0.62)
	right.add_child(tip)
	_baker = BakerScript.new()
	_baker.name = "SpriteBaker"
	add_child(_baker)
	_on_bake_cell_changed()
	_refresh_bake_source_label()
	return page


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
		_subtab_buttons[i].set_pressed_no_signal(i == _subtab)
		_style_subtab_button(_subtab_buttons[i], i == _subtab)
	if _subtab == 0:
		_ensure_template_loaded()
		status_message.emit("建模·烘焙：Sculta 模板可编辑 → 校验生成 GLB + PNG；Hullyeah 可出碰撞壳", false)
	else:
		status_message.emit("3D→2D 烘焙：选角色/动作 → 四向行走图、序列帧图集、2D 静帧与 manifest", false)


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
	var existing_png := Bridge.EXPORT_DIR.path_join(template_id + ".png")
	if FileAccess.file_exists(ProjectSettings.globalize_path(existing_png)):
		_show_model_image(existing_png)
		_model_summary.text = "已载入模板 %s 的上次产出预览；点【校验并生成】可重新实跑。" % template_id
	else:
		if _model_preview != null:
			_model_preview.texture = null
		if _model_summary != null:
			_model_summary.text = "模板：%s（%d 字符）。点【校验并生成 GLB + 预览 PNG】。" % [template_id, txt.length()]
	_refresh_model_history_ui()


func _show_model_image(res_path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return
	var img := Image.load_from_file(abs_path)
	if img != null:
		_model_preview.texture = ImageTexture.create_from_image(img)


func _show_bake_image(res_path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return
	var img := Image.load_from_file(abs_path)
	if img != null:
		_bake_preview.texture = ImageTexture.create_from_image(img)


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
	return str(ROLE_CHOICES[_bake_role_opt.selected][0])


func select_bake_role(role_id: String) -> void:
	if _bake_role_opt == null:
		return
	for i in range(ROLE_CHOICES.size()):
		if str(ROLE_CHOICES[i][0]) == role_id:
			_bake_role_opt.select(i)
			break
	_refresh_bake_source_label()
	_refresh_bake_history_ui()


## v2.4：从角色工坊「去建模·烘焙继续制作」跳转过来，定位到烘焙子页并选中角色。
func open_for_role(role_id: String) -> void:
	_ensure_built()
	show_subtab(1)
	select_bake_role(role_id)
	status_message.emit("已定位到角色 %s：可继续调整 3D→2D 烘焙参数（常用/高级参数）" % role_id, false)


## v2.4：重新扫描烘焙产物与旧版模板，写角色成品汇总 index.json。
func refresh_character_summary() -> Dictionary:
	return CsCharacterSummary.rebuild()


func _collect_bake_options() -> Dictionary:
	var acts := _selected_actions()
	var frames := {}
	var fps := {}
	for aid in _bake_frames.keys():
		frames[str(aid)] = int((_bake_frames[aid] as SpinBox).value)
	for aid in _bake_fps.keys():
		fps[str(aid)] = int((_bake_fps[aid] as SpinBox).value)
	return {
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
	}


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
		_show_bake_image(str(res.get("walk_preview", "")))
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
		_show_bake_image(prev_dir.path_join("walk_preview.png"))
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
		if prev != "":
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