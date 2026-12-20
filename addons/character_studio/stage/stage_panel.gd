@tool
extends PanelContainer
class_name StagePanel
## CharacterStudio v2.0 · 舞台工坊面板
## 左：预设/种子/生成/显示开关/文件操作；中：SubViewport 实时预览（拖拽旋转、滚轮缩放）；
## 右：光照与氛围参数、相机参数；底部：性能读数与状态提示（同时向主壳状态栏发信号）。

signal status_message(text: String, is_error: bool)

const WorldScript := preload("res://addons/character_studio/stage/stage_world.gd")
const Store := preload("res://addons/character_studio/stage/preset_store.gd")
const UiKit := preload("res://addons/character_studio/ui/cs_ui_kit.gd")
signal full_mode_changed(on: bool)

const PRESET_ITEMS: Array = [["morning", "晨雾"], ["dusk", "黄昏"], ["rain_night", "雨夜"]]
const SHOW_ITEMS: Array = [
	["ground", "地面 / 街道"], ["buildings", "建筑 / 桥"], ["water", "溪水"], ["trees", "植被 / 石"],
	["characters", "纸片人"], ["backdrop", "远山 / 云雾"], ["foreground", "前景遮挡"], ["particles", "粒子"],
	["modules", "舞台模块（GLB）"],
]
const EXPORT_SHOTS_DIR := "res://build/stage_studio/exports/stage"
const EXPORT_EXPORTS_DIR := "res://build/stage_studio/exports/stage"
const EXPORT_PRESETS_DIR := "res://build/stage_studio/presets"

var world: Node3D
var preview_vp: SubViewport
var preview_container: SubViewportContainer

var _left_preset_opt: OptionButton
var _right_preset_opt: OptionButton
var _seed_spin: SpinBox
var _show_checks: Dictionary = {}
var _modules_box: VBoxContainer = null
var _ortho_row: Dictionary
var _yaw_row: Dictionary
var _pitch_row: Dictionary
var _sun_yaw_row: Dictionary
var _sun_pitch_row: Dictionary
var _sun_energy_row: Dictionary
var _sun_color_btn: ColorPickerButton
var _fog_row: Dictionary
var _glow_row: Dictionary
var _exposure_row: Dictionary
var _bright_row: Dictionary
var _contrast_row: Dictionary
var _saturation_row: Dictionary
var _dof_check: CheckBox
var _stats_label: Label
var _status_label: Label
var _file_dialog: FileDialog
var _dialog_kind := ""
var _updating_ui := false
var _dragging := false
var _fps_timer := 0.0
var _fps_frames := 0
var _fps_value := 0.0
var _perf_draw_calls := 0
var _perf_objects := 0
var _last_status := "就绪：云溪主街默认晨雾预设已生成"
# v2.5 分级入口：新手区 / 完整检查器
var _preset_cards: Dictionary = {}
var _right_scroll: ScrollContainer
var _full_box: VBoxContainer
var _full_btn: Button
var _full_on := false
var _preview_box: PanelContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	_build_world()
	_refresh_module_ui()
	_load_preset_into_ui("morning")
	visibility_changed.connect(_on_visibility_changed)
	set_process(true)
	_set_status(_last_status, false)


func _exit_tree() -> void:
	if preview_vp != null and is_instance_valid(preview_vp):
		preview_vp.queue_free()


# ── UI 构建 ──────────────────────────────────────────────────

func _build_ui() -> void:
	var root_v := VBoxContainer.new()
	root_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_v.add_theme_constant_override("separation", 8)
	add_child(root_v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	root_v.add_child(head)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 1)
	head.add_child(title_box)
	title_box.add_child(UiKit.make_label("舞台工坊 · 云溪主街出图机", 17, UiKit.C_GOLD))
	title_box.add_child(UiKit.make_hint("三步：① 选一个气氛 → ② 看中间大图 → ③ 导出 1920×1080 PNG。这里不是关卡编辑器，只给现成的云溪主街换气氛、出图。", 12))

	_full_btn = UiKit.make_toggle_btn("完整检查器 ▸", 32)
	_full_btn.tooltip_text = "展开灯光、镜头、显示开关、模块库、预设文件、性能读数；旧参数全部保留"
	_full_btn.toggled.connect(_on_full_btn_toggled)
	_full_btn.visible = false  # 统一由主壳顶部栏的【完整检查器】控制，避免出现两个同名按钮
	head.add_child(_full_btn)

	var export_top := UiKit.make_primary_btn("导出 PNG（1920×1080）", 34)
	export_top.tooltip_text = "导出一张 1920×1080 的当前场景静帧"
	export_top.pressed.connect(func(): _open_dialog("export_png"))
	head.add_child(export_top)

	var main := HBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 8)
	root_v.add_child(main)

	# 左栏：选气氛 / 微调 / 导出
	var left_scroll := ScrollContainer.new()
	left_scroll.custom_minimum_size = Vector2(252, 0)
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main.add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	left_scroll.add_child(left)

	left.add_child(UiKit.make_section("① 选气氛（点一下就切换）"))
	for it in PRESET_ITEMS:
		var pid := str(it[0])
		var b := Button.new()
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 52)
		b.text = "%s
%s" % [str(it[1]), _preset_plain_desc(pid)]
		b.tooltip_text = "切换到%s预设，并保留当前种子重排细部" % str(it[1])
		b.pressed.connect(_on_preset_selected.bind(pid, true))
		left.add_child(b)
		_preset_cards[pid] = b

	var quick_card := UiKit.make_card(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 8, 8.0)
	left.add_child(quick_card)
	var quick := VBoxContainer.new()
	quick.add_theme_constant_override("separation", 5)
	quick_card.add_child(quick)
	quick.add_child(UiKit.make_section("② 微调（可选）"))
	var row_ls := HBoxContainer.new()
	row_ls.add_child(UiKit.make_label("种子", 12, UiKit.C_MUTED))
	_seed_spin = SpinBox.new()
	_seed_spin.min_value = 0
	_seed_spin.max_value = 99999999
	_seed_spin.step = 1
	_seed_spin.value = 20261219
	_seed_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_spin.tooltip_text = "同一种子可复现主街摊位/树石/角色摆动；换种子会重排细部"
	row_ls.add_child(_seed_spin)
	quick.add_child(row_ls)
	var row_gen := HBoxContainer.new()
	var reseed_btn := UiKit.make_btn("换一组细节", 30)
	reseed_btn.tooltip_text = "种子 +1 并重排细部（可复现）"
	reseed_btn.pressed.connect(func():
		_seed_spin.value = int(_seed_spin.value) + 1
		_on_regenerate(true))
	row_gen.add_child(reseed_btn)
	var reset_cam_quick := UiKit.make_btn("重置镜头", 30)
	reset_cam_quick.pressed.connect(_on_reset_camera)
	row_gen.add_child(reset_cam_quick)
	quick.add_child(row_gen)
	quick.add_child(UiKit.make_hint("种子只影响摊位货品、竹柳摆动、灯笼呼吸和角色站姿微差；主街结构不变。", 11))

	var exp_card := UiKit.make_card(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 8, 8.0)
	left.add_child(exp_card)
	var exp_box := VBoxContainer.new()
	exp_box.add_theme_constant_override("separation", 5)
	exp_card.add_child(exp_box)
	exp_box.add_child(UiKit.make_section("③ 导出成品"))
	var export_png := UiKit.make_primary_btn("导出 PNG（1920×1080）", 38)
	export_png.pressed.connect(func(): _open_dialog("export_png"))
	exp_box.add_child(export_png)
	var open_dir_quick := UiKit.make_btn("打开导出目录", 30)
	open_dir_quick.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path("res://build/stage_studio")))
	exp_box.add_child(open_dir_quick)
	exp_box.add_child(UiKit.make_hint("导出目录：build/stage_studio/shots/ ；需要 .tscn 或预设 JSON 请展开完整检查器。", 11))
	left.add_child(UiKit.make_hint("想看灯光、镜头、图层开关和性能读数：点右上角【完整检查器】。", 11, UiKit.C_GOLD))

	# 中栏：实时预览
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	main.add_child(mid)
	_preview_box = PanelContainer.new()
	_preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_box.custom_minimum_size = Vector2(380, 240)
	_preview_box.add_theme_stylebox_override("panel", UiKit.sb(Color("#0d1113"), UiKit.C_BORDER, 8, 2.0, 2.0))
	mid.add_child(_preview_box)
	preview_container = SubViewportContainer.new()
	preview_container.stretch = true
	preview_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_container.custom_minimum_size = Vector2(380, 240)
	preview_container.mouse_filter = Control.MOUSE_FILTER_STOP
	preview_container.tooltip_text = "左键拖拽：绕舞台旋转；滚轮：缩放；右键：重置镜头"
	preview_container.gui_input.connect(_on_viewport_gui_input)
	_preview_box.add_child(preview_container)
	var mid_hint := UiKit.make_hint("左键拖拽旋转 · 滚轮缩放 · 右键重置镜头 ｜ 预览单独渲染，切到别的工坊会自动暂停。", 11)
	mid.add_child(mid_hint)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", UiKit.C_GREEN)
	mid.add_child(_status_label)

	# 右栏：完整检查器（默认收起，旧控件全部保留）
	_right_scroll = ScrollContainer.new()
	_right_scroll.custom_minimum_size = Vector2(316, 0)
	_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_scroll.visible = false
	main.add_child(_right_scroll)
	_full_box = VBoxContainer.new()
	_full_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_box.add_theme_constant_override("separation", 5)
	_right_scroll.add_child(_full_box)

	_full_box.add_child(UiKit.make_section("完整检查器 · 灯光与氛围"))
	var row_rp := HBoxContainer.new()
	row_rp.add_child(UiKit.make_label("预设（旧下拉）", 12, UiKit.C_MUTED))
	_left_preset_opt = OptionButton.new()
	_left_preset_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in PRESET_ITEMS:
		_left_preset_opt.add_item(it[1])
	_left_preset_opt.item_selected.connect(func(i: int): _on_preset_selected(str(PRESET_ITEMS[i][0])))
	row_rp.add_child(_left_preset_opt)
	_right_preset_opt = _left_preset_opt
	_full_box.add_child(row_rp)
	_sun_yaw_row = _add_slider(_full_box, "太阳方位", -180.0, 180.0, 1.0, -45.0, _on_light_param_changed)
	_sun_pitch_row = _add_slider(_full_box, "太阳高度", -80.0, -8.0, 1.0, -35.0, _on_light_param_changed)
	_sun_energy_row = _add_slider(_full_box, "太阳强度", 0.0, 4.0, 0.02, 1.0, _on_light_param_changed)
	var row_sc := HBoxContainer.new()
	row_sc.add_child(UiKit.make_label("太阳颜色", 12, UiKit.C_TEXT))
	_sun_color_btn = ColorPickerButton.new()
	_sun_color_btn.custom_minimum_size = Vector2(120, 26)
	_sun_color_btn.edit_alpha = false
	_sun_color_btn.color_changed.connect(func(_c: Color): _on_light_param_changed(0.0))
	row_sc.add_child(_sun_color_btn)
	_full_box.add_child(row_sc)
	_fog_row = _add_slider(_full_box, "雾浓度", 0.0, 0.04, 0.0005, 0.004, _on_light_param_changed)
	_glow_row = _add_slider(_full_box, "Glow 强度", 0.0, 2.0, 0.01, 0.5, _on_light_param_changed)
	_exposure_row = _add_slider(_full_box, "曝光", 0.5, 2.0, 0.01, 1.0, _on_light_param_changed)
	_bright_row = _add_slider(_full_box, "亮度", 0.7, 1.3, 0.01, 1.0, _on_light_param_changed)
	_contrast_row = _add_slider(_full_box, "对比", 0.7, 1.4, 0.01, 1.05, _on_light_param_changed)
	_saturation_row = _add_slider(_full_box, "饱和", 0.5, 1.6, 0.01, 1.05, _on_light_param_changed)
	_dof_check = CheckBox.new()
	_dof_check.text = "景深 DOF（远景虚化）"
	_dof_check.button_pressed = true
	_dof_check.toggled.connect(_on_dof_toggled)
	_full_box.add_child(_dof_check)

	_full_box.add_child(UiKit.make_sep())
	_full_box.add_child(UiKit.make_section("内容显示开关"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	_full_box.add_child(grid)
	for it in SHOW_ITEMS:
		var cb := CheckBox.new()
		cb.text = it[1]
		cb.button_pressed = true
		cb.toggled.connect(_on_show_toggled.bind(str(it[0])))
		grid.add_child(cb)
		_show_checks[str(it[0])] = cb

	_full_box.add_child(UiKit.make_sep())
	_full_box.add_child(UiKit.make_section("舞台模块库（GLB · 可关回退程序化舞台）"))
	_modules_box = VBoxContainer.new()
	_modules_box.add_theme_constant_override("separation", 2)
	_full_box.add_child(_modules_box)
	var row_mod := HBoxContainer.new()
	var reload_mod := UiKit.make_btn("重载模块 GLB", 30)
	reload_mod.tooltip_text = "重新读取 assets/art/stage/models/*.glb 与 modules_default.json；缺失文件跳过并提示"
	reload_mod.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reload_mod.pressed.connect(_on_reload_modules)
	row_mod.add_child(reload_mod)
	_full_box.add_child(row_mod)

	_full_box.add_child(UiKit.make_sep())
	_full_box.add_child(UiKit.make_section("相机参数（正交斜俯视）"))
	_ortho_row = _add_slider(_full_box, "正交尺寸", 8.0, 18.0, 0.1, 13.6, _on_camera_param_changed)
	_yaw_row = _add_slider(_full_box, "偏航角", -180.0, 180.0, 1.0, 45.0, _on_camera_param_changed)
	_pitch_row = _add_slider(_full_box, "俯角", 15.0, 65.0, 1.0, 35.0, _on_camera_param_changed)
	_full_box.add_child(UiKit.make_hint("正交尺寸越小画面越近；偏航 0° 为正对街面，±45° 为斜俯视；俯角越小越接近平视。", 11))

	_full_box.add_child(UiKit.make_sep())
	_full_box.add_child(UiKit.make_section("文件与预设（旧操作全保留）"))
	var reset_cam := UiKit.make_btn("重置镜头（13.6 / 45° / 35°）", 30)
	reset_cam.pressed.connect(_on_reset_camera)
	_full_box.add_child(reset_cam)
	var save_preset := UiKit.make_btn("保存预设 JSON…", 30)
	save_preset.pressed.connect(func(): _open_dialog("save_preset"))
	_full_box.add_child(save_preset)
	var load_preset := UiKit.make_btn("加载预设 JSON…", 30)
	load_preset.pressed.connect(func(): _open_dialog("load_preset"))
	_full_box.add_child(load_preset)
	var save_tscn := UiKit.make_btn("保存舞台 .tscn…", 30)
	save_tscn.pressed.connect(func(): _open_dialog("save_tscn"))
	_full_box.add_child(save_tscn)
	var open_dir := UiKit.make_btn("打开导出目录", 30)
	open_dir.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path("res://build/stage_studio")))
	_full_box.add_child(open_dir)
	_full_box.add_child(UiKit.make_hint("贴图槽：assets/art/stage/textures/<name>.png 或插件 stage/materials/slots/<name>.png
角色槽：assets/art/stage/characters/<id>/idle_down.png
无外部素材时全部回退随包程序化贴图 / 图集。", 11))

	_full_box.add_child(UiKit.make_sep())
	_full_box.add_child(UiKit.make_section("技术读数"))
	_stats_label = Label.new()
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.add_theme_font_size_override("font_size", 11)
	_stats_label.add_theme_color_override("font_color", UiKit.C_MUTED)
	_full_box.add_child(_stats_label)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = false
	_file_dialog.size = Vector2i(820, 520)
	_file_dialog.file_selected.connect(_on_file_selected)
	add_child(_file_dialog)


func _preset_plain_desc(pid: String) -> String:
	match pid:
		"morning":
			return "清晨薄雾 · 光线柔和，适合白天场景"
		"dusk":
			return "黄昏暖光 · 灯笼亮起，适合傍晚街景"
		"rain_night":
			return "雨夜冷光 · 雨丝和湿地面，适合夜戏"
	return ""


func _on_full_btn_toggled(on: bool) -> void:
	set_full_mode(on)
	full_mode_changed.emit(_full_on)


func set_full_mode(on: bool) -> void:
	_full_on = on
	if _right_scroll != null:
		_right_scroll.visible = on
	if _full_btn != null:
		_full_btn.set_pressed_no_signal(on)
		_full_btn.text = "收起完整检查器 ▾" if on else "完整检查器 ▸"
		UiKit.apply_toggle(_full_btn, on)
	if on:
		_refresh_stats()


func is_full_mode() -> bool:
	return _full_on


func _refresh_preset_card_styles(pid: String) -> void:
	for k in _preset_cards.keys():
		var b: Button = _preset_cards[k] as Button
		if b == null:
			continue
		b.set_pressed_no_signal(str(k) == pid)
		UiKit.apply_toggle(b, str(k) == pid)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT


func _mk_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _mk_section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("#d8c08a"))
	return l


func _add_slider(parent: Control, title: String, min_v: float, max_v: float, step_v: float, val: float, cb: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	var name_l := Label.new()
	name_l.text = title
	name_l.custom_minimum_size = Vector2(72, 0)
	row.add_child(name_l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value = val
	s.custom_minimum_size = Vector2(120, 0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	var v := Label.new()
	v.text = _fmt_val(val, step_v)
	v.custom_minimum_size = Vector2(52, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	parent.add_child(row)
	var rec := {"slider": s, "value_label": v, "step": step_v}
	s.value_changed.connect(func(new_v: float):
		v.text = _fmt_val(new_v, step_v)
		if cb.is_valid():
			cb.call(new_v))
	return rec


func _fmt_val(v: float, step_v: float) -> String:
	if step_v >= 1.0:
		return "%d" % int(round(v))
	if step_v >= 0.1:
		return "%.1f" % v
	if step_v >= 0.01:
		return "%.2f" % v
	return "%.3f" % v


func _set_slider(row: Dictionary, val: float) -> void:
	var s: HSlider = row["slider"]
	s.set_value_no_signal(val)
	(row["value_label"] as Label).text = _fmt_val(val, float(row["step"]))


# ── 世界与预设 ───────────────────────────────────────────────

func _build_world() -> void:
	preview_vp = SubViewport.new()
	preview_vp.name = "StagePreviewViewport"
	preview_vp.size = Vector2i(1280, 720)
	preview_vp.own_world_3d = true
	preview_vp.msaa_3d = Viewport.MSAA_4X
	preview_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	preview_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preview_container.add_child(preview_vp)
	world = WorldScript.new()
	world.name = "CloudCreekStage"
	preview_vp.add_child(world)
	_sync_preset_options("morning")
	_updating_ui = true
	_seed_spin.value = int(world.get("current_seed"))
	_updating_ui = false


func _sync_preset_options(preset_id: String) -> void:
	_updating_ui = true
	for i in range(PRESET_ITEMS.size()):
		if str(PRESET_ITEMS[i][0]) == preset_id:
			if _left_preset_opt != null:
				_left_preset_opt.select(i)
			if _right_preset_opt != null:
				_right_preset_opt.select(i)
	_updating_ui = false
	_refresh_preset_card_styles(preset_id)


func _on_preset_selected(preset_id: String, rebuild: bool = true) -> void:
	if _updating_ui or world == null:
		return
	_sync_preset_options(preset_id)
	if rebuild:
		world.build(preset_id, int(_seed_spin.value))
	else:
		world.set_preset(preset_id)
	_load_preset_into_ui(preset_id)
	_set_status("已切换预设：%s（%s）" % [_preset_label(preset_id), preset_id], false)


func _preset_label(preset_id: String) -> String:
	for it in PRESET_ITEMS:
		if str(it[0]) == preset_id:
			return str(it[1])
	return preset_id


func _load_preset_into_ui(fallback_id: String) -> void:
	if world == null:
		return
	var p: Dictionary = world.get("current_preset_data")
	if p.is_empty():
		p = (world.get("lighting") as RefCounted).call("load_preset", fallback_id)
	_updating_ui = true
	var pid := str(p.get("id", fallback_id))
	if pid == "":
		pid = fallback_id
	_sync_preset_options(pid)
	var sun: Dictionary = p.get("sun", {})
	_set_slider(_sun_yaw_row, float(sun.get("yaw", -45.0)))
	_set_slider(_sun_pitch_row, float(sun.get("pitch", -35.0)))
	_set_slider(_sun_energy_row, float(sun.get("energy", 1.0)))
	_sun_color_btn.color = Color.html(str(sun.get("color", "#ffd2a0")))
	var fog: Dictionary = p.get("fog", {})
	_set_slider(_fog_row, float(fog.get("density", 0.006)))
	var glow: Dictionary = p.get("glow", {})
	_set_slider(_glow_row, float(glow.get("intensity", 0.5)))
	_set_slider(_exposure_row, float(p.get("exposure", 1.0)))
	var ad: Dictionary = p.get("adjust", {})
	_set_slider(_bright_row, float(ad.get("brightness", 1.0)))
	_set_slider(_contrast_row, float(ad.get("contrast", 1.05)))
	_set_slider(_saturation_row, float(ad.get("saturation", 1.05)))
	_set_slider(_ortho_row, float(world.get("cam_ortho_size")))
	_set_slider(_yaw_row, float(world.get("cam_yaw")))
	_set_slider(_pitch_row, float(world.get("cam_pitch")))
	for k in _show_checks.keys():
		(_show_checks[k] as CheckBox).set_pressed_no_signal(bool((world.get("show_flags") as Dictionary).get(k, true)))
	_sync_module_checks()
	_updating_ui = false


func _on_regenerate(also_camera: bool = false) -> void:
	if world == null:
		return
	var pid := _selected_preset_id()
	var sd := int(_seed_spin.value)
	var stats: Dictionary = world.build(pid, sd)
	if also_camera:
		world.apply_camera(float(_ortho_row["slider"].value), float(_yaw_row["slider"].value), float(_pitch_row["slider"].value))
	_load_preset_into_ui(pid)
	_refresh_module_ui()
	_refresh_stats()
	_set_status("已重新生成：%s · 种子 %d · 构建 %d ms · 三角面 %d" % [_preset_label(pid), sd, int(stats.get("build_ms", 0)), int(stats.get("triangles", 0))], false)


func _selected_preset_id() -> String:
	if _left_preset_opt != null and _left_preset_opt.selected >= 0:
		return str(PRESET_ITEMS[_left_preset_opt.selected][0])
	return "morning"


func _on_show_toggled(on: bool, key: String) -> void:
	if world != null:
		world.set_show_flag(key, on)
		_set_status("显示开关：%s → %s" % [key, "开" if on else "关"], false)


func _refresh_module_ui() -> void:
	if _modules_box == null:
		return
	for ch in _modules_box.get_children():
		_modules_box.remove_child(ch)
		ch.queue_free()
	if world == null:
		return
	var items: Array = world.call("get_module_items")
	if items.is_empty():
		var none := _mk_label("未加载到模块（检查 modules_default.json 与 GLB 是否存在）")
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.add_theme_font_size_override("font_size", 11)
		_modules_box.add_child(none)
	for it in items:
		var d: Dictionary = it
		var id := str(d.get("id", ""))
		var cb := CheckBox.new()
		var pinfo: Dictionary = d.get("physics_info", {}) if d.get("physics_info", {}) is Dictionary else {}
		var ph := ""
		if bool(pinfo.get("enabled", false)):
			ph = " · 物理:%s" % str(pinfo.get("mode", ""))
		cb.text = "%s%s" % [str(d.get("label", id)), ph]
		cb.add_theme_font_size_override("font_size", 11)
		cb.tooltip_text = str(d.get("model", ""))
		cb.set_meta("module_id", id)
		cb.button_pressed = bool((world.get("show_flags") as Dictionary).get("module_" + id, bool(d.get("show", true))))
		cb.toggled.connect(_on_module_toggled.bind(id))
		_modules_box.add_child(cb)
	var warns: Array = world.get("module_warnings")
	for w in warns:
		var wl := _mk_label("⚠ " + str(w))
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wl.add_theme_font_size_override("font_size", 11)
		wl.add_theme_color_override("font_color", Color("#f0a878"))
		_modules_box.add_child(wl)


func _sync_module_checks() -> void:
	if _modules_box == null or world == null:
		return
	var flags: Dictionary = world.get("show_flags")
	for ch in _modules_box.get_children():
		if ch is CheckBox and ch.has_meta("module_id"):
			var id := str(ch.get_meta("module_id"))
			(ch as CheckBox).set_pressed_no_signal(bool(flags.get("module_" + id, true)))


func _on_module_toggled(on: bool, id: String) -> void:
	if _updating_ui or world == null:
		return
	world.call("set_module_show", id, on)
	_set_status("舞台模块：%s → %s" % [id, "显示" if on else "隐藏"], false)


func _on_reload_modules() -> void:
	if world == null:
		return
	var r: Dictionary = world.call("reload_modules")
	_refresh_module_ui()
	_refresh_stats()
	var warns: Array = r.get("warnings", [])
	_set_status("舞台模块已重载：%d 个%s" % [int(r.get("count", 0)), ("，警告 %d 条" % warns.size()) if warns.size() > 0 else ""], warns.size() > 0)


func _on_dof_toggled(on: bool) -> void:
	if world != null and world.get("cam_attr") != null:
		(world.get("cam_attr") as CameraAttributesPractical).dof_blur_far_enabled = on
		_set_status("景深 DOF：%s" % ("开" if on else "关"), false)


func _on_light_param_changed(_v: float) -> void:
	if _updating_ui or world == null:
		return
	var p: Dictionary = (world.get("current_preset_data") as Dictionary).duplicate(true)
	if p.is_empty():
		return
	var sun: Dictionary = p.get("sun", {})
	sun["yaw"] = float(_sun_yaw_row["slider"].value)
	sun["pitch"] = float(_sun_pitch_row["slider"].value)
	sun["energy"] = float(_sun_energy_row["slider"].value)
	sun["color"] = "#" + _sun_color_btn.color.to_html(false)
	p["sun"] = sun
	var fog: Dictionary = p.get("fog", {})
	fog["density"] = float(_fog_row["slider"].value)
	p["fog"] = fog
	var glow: Dictionary = p.get("glow", {})
	glow["intensity"] = float(_glow_row["slider"].value)
	p["glow"] = glow
	p["exposure"] = float(_exposure_row["slider"].value)
	var ad: Dictionary = p.get("adjust", {})
	ad["enabled"] = true
	ad["brightness"] = float(_bright_row["slider"].value)
	ad["contrast"] = float(_contrast_row["slider"].value)
	ad["saturation"] = float(_saturation_row["slider"].value)
	p["adjust"] = ad
	if str(p.get("name", "")).is_empty():
		p["name"] = "自定义预设"
	if str(p.get("id", "")) in ["", "morning", "dusk", "rain_night"]:
		p["id"] = "custom"
	world.set("current_preset_data", p)
	(world.get("lighting") as RefCounted).call("apply", world, p)
	_set_status("已应用光照参数：太阳 %.2f / 雾 %.4f / Glow %.2f / 曝光 %.2f" % [float(sun["energy"]), float(fog["density"]), float(glow["intensity"]), float(p["exposure"])], false)


func _on_camera_param_changed(_v: float) -> void:
	if _updating_ui or world == null:
		return
	world.apply_camera(float(_ortho_row["slider"].value), float(_yaw_row["slider"].value), float(_pitch_row["slider"].value))


func _on_reset_camera() -> void:
	if world == null:
		return
	_updating_ui = true
	_set_slider(_ortho_row, 13.6)
	_set_slider(_yaw_row, 45.0)
	_set_slider(_pitch_row, 35.0)
	_updating_ui = false
	world.apply_camera(13.6, 45.0, 35.0)
	_set_status("镜头已重置：正交 13.6 · 偏航 45° · 俯角 35°", false)


func _on_viewport_gui_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_on_reset_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_nudge_ortho(-0.6)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_nudge_ortho(0.6)
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event
		_updating_ui = true
		var yaw_s: HSlider = _yaw_row["slider"]
		var pitch_s: HSlider = _pitch_row["slider"]
		yaw_s.value = clampf(yaw_s.value - mm.relative.x * 0.35, yaw_s.min_value, yaw_s.max_value)
		pitch_s.value = clampf(pitch_s.value + mm.relative.y * 0.22, pitch_s.min_value, pitch_s.max_value)
		(_yaw_row["value_label"] as Label).text = _fmt_val(yaw_s.value, 1.0)
		(_pitch_row["value_label"] as Label).text = _fmt_val(pitch_s.value, 1.0)
		_updating_ui = false
		world.apply_camera(float(_ortho_row["slider"].value), yaw_s.value, pitch_s.value)


func _nudge_ortho(delta_v: float) -> void:
	_updating_ui = true
	var s: HSlider = _ortho_row["slider"]
	s.value = clampf(s.value + delta_v, s.min_value, s.max_value)
	(_ortho_row["value_label"] as Label).text = _fmt_val(s.value, 0.1)
	_updating_ui = false
	world.apply_camera(s.value, float(_yaw_row["slider"].value), float(_pitch_row["slider"].value))
	_set_status("镜头缩放：正交尺寸 %.1f" % s.value, false)


# ── 文件对话框：保存/加载预设、导出 PNG、保存 tscn ────────────────

func _open_dialog(kind: String) -> void:
	_dialog_kind = kind
	_file_dialog.clear_filters()
	var base_dir := ProjectSettings.globalize_path("res://build/stage_studio")
	match kind:
		"save_preset":
			Store.ensure_dir(EXPORT_PRESETS_DIR)
			_file_dialog.title = "保存舞台预设 JSON"
			_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.current_dir = ProjectSettings.globalize_path(EXPORT_PRESETS_DIR)
			_file_dialog.current_file = "preset_%s_%d.json" % [_selected_preset_id(), int(_seed_spin.value)]
			_file_dialog.add_filter("*.json", "舞台预设 JSON")
		"load_preset":
			_file_dialog.title = "加载舞台预设 JSON"
			_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.current_dir = ProjectSettings.globalize_path(EXPORT_PRESETS_DIR) if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(EXPORT_PRESETS_DIR)) else ProjectSettings.globalize_path("res://addons/character_studio/stage/presets")
			_file_dialog.add_filter("*.json", "舞台预设 JSON")
		"export_png":
			Store.ensure_dir(EXPORT_SHOTS_DIR)
			_file_dialog.title = "导出静帧 PNG（1920×1080）"
			_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.current_dir = ProjectSettings.globalize_path(EXPORT_SHOTS_DIR)
			_file_dialog.current_file = "stage_%s_%d.png" % [_selected_preset_id(), int(_seed_spin.value)]
			_file_dialog.add_filter("*.png", "PNG 图像")
		"save_tscn":
			Store.ensure_dir(EXPORT_EXPORTS_DIR)
			_file_dialog.title = "保存舞台 .tscn"
			_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.current_dir = ProjectSettings.globalize_path(EXPORT_EXPORTS_DIR)
			_file_dialog.current_file = "cloud_creek_stage_%s.tscn" % _selected_preset_id()
			_file_dialog.add_filter("*.tscn", "Godot 场景")
		_:
			_file_dialog.current_dir = base_dir
	_file_dialog.popup_centered()


func _to_res_path(path: String) -> String:
	var p := path.replace("\\", "/")
	var root := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
	if p.begins_with(root):
		return "res://" + p.substr(root.length()).trim_prefix("/")
	return p


func _on_file_selected(path: String) -> void:
	var res_path := _to_res_path(path)
	match _dialog_kind:
		"save_preset":
			if not res_path.ends_with(".json"):
				res_path += ".json"
			_save_preset_to(res_path)
		"load_preset":
			_load_preset_from(res_path)
		"export_png":
			if not res_path.ends_with(".png"):
				res_path += ".png"
			_export_png_async(res_path)
		"save_tscn":
			if not res_path.ends_with(".tscn"):
				res_path += ".tscn"
			_save_tscn_to(res_path)


func _save_preset_to(res_path: String) -> Dictionary:
	if world == null:
		return {"ok": false, "error": "舞台尚未构建"}
	var data: Dictionary = Store.collect_preset(world)
	var base := res_path.get_file().get_basename()
	if base != "":
		data["id"] = base
		data["name"] = "自定义 · " + _preset_label(_selected_preset_id())
	var res: Dictionary = Store.save_to_path(data, res_path)
	if bool(res.get("ok", false)):
		_set_status("预设已保存：%s（%d 字节）" % [res_path, int(res.get("bytes", 0))], false)
	else:
		_set_status("预设保存失败：%s" % str(res.get("error", "未知错误")), true)
	return res


func _load_preset_from(res_path: String) -> Dictionary:
	var res: Dictionary = Store.load_from_path(res_path)
	if not bool(res.get("ok", false)):
		_set_status("预设加载失败：%s" % str(res.get("error", "未知错误")), true)
		return res
	var data: Dictionary = res.get("data", {})
	var pid := str(data.get("id", "custom"))
	var meta: Dictionary = data.get("_meta", {}) if typeof(data.get("_meta")) == TYPE_DICTIONARY else {}
	var sd := int(meta.get("seed", int(_seed_spin.value)))
	_updating_ui = true
	_seed_spin.value = sd
	_updating_ui = false
	# 以加载的预设全文重建舞台（不依赖内置 id 是否存在）
	world.build(pid, sd, data)
	if not meta.is_empty():
		var ortho := float(meta.get("ortho", 13.6))
		var yaw := float(meta.get("yaw", 45.0))
		var pitch := float(meta.get("pitch", 35.0))
		world.apply_camera(ortho, yaw, pitch)
		var sf: Dictionary = meta.get("show_flags", {})
		if typeof(sf) == TYPE_DICTIONARY:
			for k in sf.keys():
				world.set_show_flag(str(k), bool(sf[k]))
	_load_preset_into_ui(pid)
	_refresh_stats()
	_set_status("预设已加载：%s（id=%s · 种子 %d）" % [res_path, pid, sd], false)
	return {"ok": true, "error": "", "data": data}


func _collect_export_setup() -> Dictionary:
	var preset_data: Dictionary = Store.collect_preset(world)
	return {
		"preset_id": _selected_preset_id(),
		"seed": int(_seed_spin.value),
		"preset_data": preset_data.duplicate(true),
		"ortho": float(_ortho_row["slider"].value),
		"yaw": float(_yaw_row["slider"].value),
		"pitch": float(_pitch_row["slider"].value),
		"show_flags": (world.get("show_flags") as Dictionary).duplicate(true),
		"dof": _dof_check.button_pressed,
	}


func _export_png_async(res_path: String) -> void:
	_set_status("正在导出 1920×1080 静帧：%s …" % res_path, false)
	var setup := _collect_export_setup()
	var vp := SubViewport.new()
	vp.name = "StageExportViewport"
	vp.size = Vector2i(1920, 1080)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var ew: Node3D = WorldScript.new()
	ew.name = "ExportStage"
	vp.add_child(ew)
	await get_tree().process_frame
	var pid := str(setup["preset_id"])
	var pd: Dictionary = setup["preset_data"]
	ew.build(pid, int(setup["seed"]), pd)
	ew.apply_camera(float(setup["ortho"]), float(setup["yaw"]), float(setup["pitch"]))
	var sf: Dictionary = setup["show_flags"]
	for k in sf.keys():
		ew.set_show_flag(str(k), bool(sf[k]))
	if not bool(setup["dof"]) and ew.get("cam_attr") != null:
		(ew.get("cam_attr") as CameraAttributesPractical).dof_blur_far_enabled = false
	for i in range(10):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var abs_path := res_path
	if res_path.begins_with("res://") or res_path.begins_with("user://"):
		abs_path = ProjectSettings.globalize_path(res_path)
	Store.ensure_dir(abs_path.get_base_dir())
	var err := img.save_png(abs_path)
	var stats: Dictionary = ew.get_stats()
	vp.queue_free()
	if err == OK:
		_set_status("静帧已导出：%s（1920×1080 · 三角面 %d · 构建 %d ms）" % [res_path, int(stats.get("triangles", 0)), int(ew.build_ms)], false)
	else:
		_set_status("静帧导出失败（save_png 错误码 %d）：%s" % [err, res_path], true)


func _save_tscn_to(res_path: String) -> Dictionary:
	var setup := _collect_export_setup()
	var abs_path := res_path
	if res_path.begins_with("res://") or res_path.begins_with("user://"):
		abs_path = ProjectSettings.globalize_path(res_path)
	Store.ensure_dir(abs_path.get_base_dir())
	var root := Node3D.new()
	root.name = "CloudCreekStage"
	var st: Node3D = WorldScript.new()
	st.name = "StageWorld"
	st.set("scene_setup", setup)
	root.add_child(st)
	st.owner = root
	var ps := PackedScene.new()
	var perr := ps.pack(root)
	if perr != OK:
		root.free()
		_set_status("保存 .tscn 失败：打包场景错误码 %d" % perr, true)
		return {"ok": false, "error": "pack failed"}
	var serr := ResourceSaver.save(ps, abs_path)
	root.free()
	if serr != OK:
		_set_status("保存 .tscn 失败：ResourceSaver 错误码 %d：%s" % [serr, res_path], true)
		return {"ok": false, "error": "save failed"}
	_set_status("舞台 .tscn 已保存：%s（打开后按内嵌预设/种子/相机自动重建）" % res_path, false)
	return {"ok": true, "error": "", "path": res_path}


# ── 状态/性能 ────────────────────────────────────────────────

func _set_status(text: String, is_error: bool) -> void:
	_last_status = text
	if _status_label != null:
		_status_label.text = ("✗ " if is_error else "✓ ") + text
		_status_label.add_theme_color_override("font_color", UiKit.C_RED if is_error else UiKit.C_GREEN)
	status_message.emit(text, is_error)


func _on_visibility_changed() -> void:
	if preview_vp == null or not is_instance_valid(preview_vp):
		return
	if is_visible_in_tree():
		preview_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_refresh_stats()
	else:
		preview_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not is_visible_in_tree() or world == null:
		return
	_fps_timer += delta
	_fps_frames += 1
	if _fps_timer >= 0.5:
		_fps_value = float(_fps_frames) / _fps_timer
		_fps_timer = 0.0
		_fps_frames = 0
		_refresh_stats()


func _refresh_stats() -> void:
	if _stats_label == null or world == null:
		return
	var stats: Dictionary = world.get_stats()
	var dc := _query_viewport_draw_calls()
	_stats_label.text = "【实测读数】三角面 %d · 网格实例 %d · 节点 %d · 模块 %d/%d · 灯笼点光 %d · 绘制调用 %s · 预览 FPS %.1f · 构建 %d ms · 种子 %d · 预设 %s · 渲染器 %s" % [
		int(stats.get("triangles", 0)), int(stats.get("mesh_instances", 0)), int(stats.get("nodes", 0)),
		int(stats.get("visible_modules", 0)), int(stats.get("modules", 0)),
		int(stats.get("lantern_lights", 0)), str(dc) if dc > 0 else "测量中", _fps_value, int(stats.get("build_ms", 0)),
		int(stats.get("seed", 0)), str(stats.get("preset", "")), str(stats.get("render_method", "")),
	]


func _query_viewport_draw_calls() -> int:
	if preview_vp == null or not is_instance_valid(preview_vp):
		return 0
	var rid := preview_vp.get_viewport_rid()
	if rid.is_valid():
		var v := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		if v > 0:
			_perf_draw_calls = v
		return _perf_draw_calls
	return _perf_draw_calls


## 资源包/角色工坊改动槽位后由主壳调用：保持预设/种子/相机/显示开关，重生成主街让贴图替换立即生效
func reload_after_asset_change() -> void:
	if world == null:
		return
	var pid := str(world.get("current_preset") if world.get("current_preset") != "" else _selected_preset_id())
	var pdata: Dictionary = (world.get("current_preset_data") as Dictionary).duplicate(true)
	var sd := int(_seed_spin.value)
	var ortho := float(_ortho_row["slider"].value)
	var yaw := float(_yaw_row["slider"].value)
	var pitch := float(_pitch_row["slider"].value)
	var sf: Dictionary = (world.get("show_flags") as Dictionary).duplicate(true)
	if str(pdata.get("id", "")) == "custom":
		world.build("custom", sd, pdata)
	else:
		world.build(pid, sd)
	world.apply_camera(ortho, yaw, pitch)
	for k in sf.keys():
		world.set_show_flag(str(k), bool(sf[k]))
	_refresh_stats()


## 供离线测试/截图脚本直接调用：构建指定预设，等待渲染后返回世界节点
func get_world() -> Node3D:
	return world