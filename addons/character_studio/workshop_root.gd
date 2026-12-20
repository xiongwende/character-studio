@tool
extends Control
class_name WorkshopRoot
## CharacterStudio v2.0 · 国风 2.5D 工坊主壳
## 顶部三页签（角色工坊 / 舞台工坊 / 资源包·提示词）+ 底部共用状态栏。
## 角色工坊：左侧嵌入旧版 studio_panel.gd（动作树/四向播放/单步/变速/脚圈/校验/命令复制全保留）；
##           右侧为独立 SubViewport 的 3D 预览（阿禾 / 顾婶中模 JSON 桥或外部 GLB、拖拽旋转、滚轮缩放、三档光照、三档背景）。
## 舞台工坊：委托 stage/stage_panel.gd；资源包·提示词：委托 artpack/artpack_panel.gd。

const RolePreviewScript := preload("res://addons/character_studio/role3d/role_preview.gd")
const StudioPanelScript := preload("res://addons/character_studio/studio_panel.gd")
const StagePanelScript := preload("res://addons/character_studio/stage/stage_panel.gd")
const ArtPackPanelScript := preload("res://addons/character_studio/artpack/artpack_panel.gd")
const ScultaPanelScript := preload("res://addons/character_studio/sculta/sculta_panel.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CsToolLocator := preload("res://addons/character_studio/core/tool_locator.gd")

const PLUGIN_TITLE := "CharacterStudio · 国风 2.5D 工坊"
var PLUGIN_VERSION: String = CsPaths.plugin_version()  # 单一版本源：运行时读 plugin.cfg
const TAB_NAMES: Array[String] = ["角色工坊", "舞台工坊", "资源包·提示词", "建模·烘焙"]
const ROLE_CHOICES: Array = [["ahe", "阿禾"], ["res_gu", "顾婶"]]

var plugin_dir := "res://addons/character_studio"
var stage_panel = null
var artpack_panel = null
var sculta_panel = null
var legacy_panel: Control
var role_preview: SubViewport
var role_preview_container: SubViewportContainer

var _tab_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _active_tab := 0
var _status_label: Label
var _status_icon: Label
var _status_box: PanelContainer
var _role_buttons: Dictionary = {}
var _light_buttons: Dictionary = {}
var _bg_buttons: Dictionary = {}
var _zoom_label: Label
var _role_status: Label
var _role_source: Label
var _role_dragging := false
var _current_role := "ahe"
var _last_legacy_role := ""
var _ui_ready := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_install_theme()
	_build_ui()
	_ui_ready = true
	_select_tab(0)
	_select_role("ahe", true)
	_set_status("国风 2.5D 工坊 v%s 已就绪：四页签可用（新增 建模·烘焙：Sculta 驱动 + 3D→2D 序列帧）。" % PLUGIN_VERSION, false)


func _exit_tree() -> void:
	# 子节点随主壳释放；SubViewport 独立 World3D 一并回收，不残留到主场景树
	pass


# ── 统一主题（墨色底 + 金棕边，输入框/按钮在任意编辑器主题下都有清晰边界） ──

func _mk_sb(bg: Color, border: Color, pad_h: float = 8.0, pad_v: float = 4.0, radius: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _install_theme() -> void:
	var th := Theme.new()
	var field_bg := Color(0.085, 0.095, 0.11, 1.0)
	var field_bg_ro := Color(0.065, 0.075, 0.09, 1.0)
	var line := Color(0.30, 0.33, 0.38, 1.0)
	var line_soft := Color(0.22, 0.24, 0.27, 1.0)
	var gold := Color("#c79a4e")
	var fg := Color(0.90, 0.88, 0.84)
	# LineEdit / TextEdit
	for cls in ["LineEdit", "TextEdit"]:
		th.set_stylebox("normal", cls, _mk_sb(field_bg, line))
		th.set_stylebox("focus", cls, _mk_sb(Color(0.10, 0.11, 0.13), gold))
		th.set_stylebox("read_only", cls, _mk_sb(field_bg_ro, line_soft))
		th.set_color("font_color", cls, fg)
		th.set_color("font_readonly_color", cls, Color(0.86, 0.85, 0.82))
		th.set_color("font_selected_color", cls, Color.WHITE)
		th.set_color("selection_color", cls, Color(0.42, 0.36, 0.22, 0.8))
		th.set_color("caret_color", cls, Color("#e6c47a"))
	th.set_color("font_placeholder_color", "LineEdit", Color(0.62, 0.63, 0.62, 0.6))
	# Button / OptionButton
	for cls2 in ["Button", "OptionButton"]:
		th.set_stylebox("normal", cls2, _mk_sb(Color(0.14, 0.16, 0.19), line))
		th.set_stylebox("hover", cls2, _mk_sb(Color(0.20, 0.23, 0.27), Color(0.45, 0.48, 0.53)))
		th.set_stylebox("pressed", cls2, _mk_sb(Color(0.17, 0.18, 0.20), gold))
		th.set_stylebox("focus", cls2, _mk_sb(Color(0.14, 0.16, 0.19), gold))
		th.set_stylebox("disabled", cls2, _mk_sb(Color(0.10, 0.11, 0.12), line_soft))
		th.set_color("font_color", cls2, fg)
		th.set_color("font_hover_color", cls2, Color(1.0, 0.97, 0.90))
		th.set_color("font_pressed_color", cls2, Color("#f0d08a"))
		th.set_color("font_focus_color", cls2, fg)
		th.set_color("font_disabled_color", cls2, Color(0.55, 0.55, 0.55))
	# 选项控件文字
	for cls3 in ["CheckBox", "CheckButton"]:
		th.set_color("font_color", cls3, fg)
		th.set_color("font_hover_color", cls3, Color(1.0, 0.97, 0.90))
		th.set_color("font_pressed_color", cls3, Color("#f0d08a"))
	# 列表 / 面板 / 标签
	th.set_stylebox("panel", "ItemList", _mk_sb(field_bg_ro, line_soft, 4.0, 4.0))
	th.set_stylebox("selected", "ItemList", _mk_sb(Color(0.24, 0.27, 0.32), gold, 4.0, 3.0))
	th.set_stylebox("selected_focus", "ItemList", _mk_sb(Color(0.24, 0.27, 0.32), gold, 4.0, 3.0))
	th.set_color("font_color", "ItemList", fg)
	th.set_color("font_selected_color", "ItemList", Color(1.0, 0.96, 0.88))
	th.set_stylebox("panel", "PanelContainer", _mk_sb(Color(0.075, 0.083, 0.098), Color(0.18, 0.20, 0.23), 4.0, 4.0))
	th.set_color("font_color", "Label", fg)
	th.set_constant("separation", "HBoxContainer", 6)
	th.set_constant("separation", "VBoxContainer", 4)
	self.theme = th


# ── 外壳 ─────────────────────────────────────────────────────

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 4)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)
	var title := Label.new()
	title.text = PLUGIN_TITLE
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color("#d8c08a"))
	header.add_child(title)
	var ver := Label.new()
	ver.text = "v" + PLUGIN_VERSION
	ver.modulate = Color(1, 1, 1, 0.65)
	header.add_child(ver)
	header.add_child(_mk_spacer())
	var group := ButtonGroup.new()
	for i in range(TAB_NAMES.size()):
		var b := Button.new()
		b.text = TAB_NAMES[i]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(150, 34)
		b.pressed.connect(_select_tab.bind(i))
		header.add_child(b)
		_tab_buttons.append(b)
		_apply_toggle_style(b, i == 0)
	header.add_child(_mk_spacer())
	var diag_btn := Button.new()
	diag_btn.text = "工具自检"
	diag_btn.tooltip_text = "检查 Node / Sculta / Hullyeah / BoneDry 是否存在、版本、sha256 与基线是否一致、许可文本是否在；可一键复制诊断信息"
	diag_btn.pressed.connect(_on_tool_diag_pressed)
	header.add_child(diag_btn)
	var hint := Label.new()
	hint.text = "Sculta + Godot 3D 舞台 + 2D 序列帧 · 编辑器插件"
	hint.modulate = Color(1, 1, 1, 0.55)
	header.add_child(hint)

	var holder := PanelContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(holder)
	var page_stack := Control.new()
	page_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_child(page_stack)
	_pages.append(_build_role_page())
	stage_panel = StagePanelScript.new()
	stage_panel.name = "StageWorkshop"
	stage_panel.status_message.connect(_set_status)
	stage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.append(stage_panel)
	artpack_panel = ArtPackPanelScript.new()
	artpack_panel.name = "ArtPackWorkshop"
	artpack_panel.status_message.connect(_set_status)
	artpack_panel.assets_changed.connect(_on_assets_changed)
	artpack_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	artpack_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.append(artpack_panel)
	sculta_panel = ScultaPanelScript.new()
	sculta_panel.name = "ScultaBakeWorkshop"
	sculta_panel.status_message.connect(_set_status)
	sculta_panel.assets_changed.connect(_on_assets_changed)
	sculta_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sculta_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.append(sculta_panel)
	for p in _pages:
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page_stack.add_child(p)

	# 底部共用状态栏
	_status_box = PanelContainer.new()
	root.add_child(_status_box)
	var status_row := HBoxContainer.new()
	_status_box.add_child(status_row)
	_status_icon = Label.new()
	_status_icon.text = "✓"
	_status_icon.add_theme_color_override("font_color", Color("#9fc78a"))
	status_row.add_child(_status_icon)
	_status_label = Label.new()
	_status_label.text = "就绪"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_row.add_child(_status_label)


func _mk_spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func _select_tab(index: int) -> void:
	_active_tab = clampi(index, 0, _pages.size() - 1)
	for i in range(_pages.size()):
		_pages[i].visible = i == _active_tab
		_tab_buttons[i].set_pressed_no_signal(i == _active_tab)
		_apply_toggle_style(_tab_buttons[i], i == _active_tab)
	if role_preview != null:
		role_preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _active_tab == 0 else SubViewport.UPDATE_DISABLED
	if _active_tab == 0:
		_sync_legacy_role()
		_set_status("角色工坊：选择角色查看 3D 中模与动作预览", false)
	elif _active_tab == 1:
		if stage_panel != null and stage_panel.has_method("_refresh_stats"):
			stage_panel.call_deferred("_refresh_stats")
		_set_status("舞台工坊：切换光照预设、调整镜头并实拍 1920×1080 截图", false)
	elif _active_tab == 2:
		_set_status("资源包 · 提示词：管理素材槽位、.guofengpack 资源包与配方卡", false)
	else:
		_set_status("建模·烘焙：Sculta 模板 → GLB/PNG/碰撞壳，或 3D 模型 → 2D 行走图与序列帧", false)


# ── 角色工坊页 ───────────────────────────────────────────────

func _build_role_page() -> Control:
	var page := HSplitContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var legacy_wrap := PanelContainer.new()
	legacy_wrap.custom_minimum_size = Vector2(880, 0)
	legacy_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legacy_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(legacy_wrap)
	legacy_panel = StudioPanelScript.new()
	legacy_panel.plugin_dir = plugin_dir
	legacy_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legacy_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	legacy_wrap.add_child(legacy_panel)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(410, 0)
	right.add_theme_constant_override("separation", 4)
	page.add_child(right)
	var h := Label.new()
	h.text = "角色 3D 预览（独立 SubViewport）"
	h.add_theme_font_size_override("font_size", 15)
	h.add_theme_color_override("font_color", Color("#d8c08a"))
	right.add_child(h)
	var row_role := HBoxContainer.new()
	row_role.add_child(_mk_label("角色"))
	var rg := ButtonGroup.new()
	for it in ROLE_CHOICES:
		var b := Button.new()
		b.text = str(it[1])
		b.toggle_mode = true
		b.button_group = rg
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_select_role.bind(str(it[0]), true))
		row_role.add_child(b)
		_role_buttons[str(it[0])] = b
	var reload_btn := Button.new()
	reload_btn.text = "刷新"
	reload_btn.tooltip_text = "重新加载当前角色的 3D 预览（会重新检查 GLB / 中模 JSON 槽位）"
	reload_btn.pressed.connect(func():
		_select_role(_current_role, true)
		_set_status("已刷新角色 3D 预览：%s" % _current_role, false))
	row_role.add_child(reload_btn)
	right.add_child(row_role)

	role_preview_container = SubViewportContainer.new()
	role_preview_container.stretch = true
	role_preview_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_preview_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	role_preview_container.custom_minimum_size = Vector2(360, 320)
	role_preview_container.mouse_filter = Control.MOUSE_FILTER_STOP
	role_preview_container.tooltip_text = "左键拖拽旋转 · 滚轮缩放 · 右键重置视角"
	role_preview_container.gui_input.connect(_on_role_viewport_input)
	right.add_child(role_preview_container)
	role_preview = RolePreviewScript.new()
	role_preview.name = "RolePreviewViewport"
	role_preview_container.add_child(role_preview)
	role_preview.role_changed.connect(_on_role_loaded)

	var row_light := HBoxContainer.new()
	row_light.add_child(_mk_label("光照"))
	var lg := ButtonGroup.new()
	for pair in [["studio", "晨光"], ["dusk", "暮光"], ["rain", "夜灯"]]:
		var b2 := Button.new()
		b2.text = str(pair[1])
		b2.toggle_mode = true
		b2.button_group = lg
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.pressed.connect(func():
			role_preview.set_lighting(str(pair[0]))
			_sync_toggle_styles(_light_buttons, str(pair[0]))
			_set_status("角色预览光照：%s（%s）" % [str(pair[1]), str(pair[0])], false))
		row_light.add_child(b2)
		_light_buttons[str(pair[0])] = b2
	right.add_child(row_light)
	var row_bg := HBoxContainer.new()
	row_bg.add_child(_mk_label("背景"))
	var bg_g := ButtonGroup.new()
	for pair in [["paper", "宣纸底"], ["grey", "舞台灰"], ["dark", "中性暗底"]]:
		var b3 := Button.new()
		b3.text = str(pair[1])
		b3.toggle_mode = true
		b3.button_group = bg_g
		b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b3.pressed.connect(func():
			role_preview.set_background(str(pair[0]))
			_sync_toggle_styles(_bg_buttons, str(pair[0]))
			_set_status("角色预览背景：%s（%s）" % [str(pair[1]), str(pair[0])], false))
		row_bg.add_child(b3)
		_bg_buttons[str(pair[0])] = b3
	right.add_child(row_bg)

	var row_view := HFlowContainer.new()
	row_view.add_theme_constant_override("h_separation", 4)
	row_view.add_theme_constant_override("v_separation", 3)
	right.add_child(row_view)
	var rot_l := Button.new()
	rot_l.text = "⟲ 左转 30°"
	rot_l.pressed.connect(func():
		role_preview.rotate_by(-30.0)
		_set_status("角色旋转：%.0f°" % float(role_preview.yaw_degrees), false))
	row_view.add_child(rot_l)
	var rot_r := Button.new()
	rot_r.text = "⟳ 右转 30°"
	rot_r.pressed.connect(func():
		role_preview.rotate_by(30.0)
		_set_status("角色旋转：%.0f°" % float(role_preview.yaw_degrees), false))
	row_view.add_child(rot_r)
	var reset := Button.new()
	reset.text = "重置视角"
	reset.pressed.connect(func():
		role_preview.reset_view()
		_update_zoom_label()
		_set_status("角色视角已重置（正面 · 100%%）", false))
	row_view.add_child(reset)
	var zin := Button.new()
	zin.text = "放大"
	zin.pressed.connect(func():
		role_preview.zoom_by(0.9)
		_update_zoom_label())
	row_view.add_child(zin)
	var zout := Button.new()
	zout.text = "缩小"
	zout.pressed.connect(func():
		role_preview.zoom_by(1.1)
		_update_zoom_label())
	row_view.add_child(zout)
	_zoom_label = Label.new()
	_zoom_label.text = "100%"
	_zoom_label.custom_minimum_size = Vector2(48, 0)
	row_view.add_child(_zoom_label)

	var meta := HBoxContainer.new()
	_role_source = Label.new()
	_role_source.text = "数据来源：—"
	_role_source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_source.clip_text = true
	_role_source.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_role_source.add_theme_font_size_override("font_size", 12)
	meta.add_child(_role_source)
	var copy_cmd := Button.new()
	copy_cmd.text = "复制命令"
	copy_cmd.add_theme_font_size_override("font_size", 11)
	copy_cmd.pressed.connect(func():
		DisplayServer.clipboard_set("python tools/rig_gen.py export-mesh all")
		_set_status("已复制：python tools/rig_gen.py export-mesh all", false))
	meta.add_child(copy_cmd)
	right.add_child(meta)
	_role_status = Label.new()
	_role_status.text = "载入中…"
	_role_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_status.add_theme_font_size_override("font_size", 12)
	right.add_child(_role_status)
	var tip := Label.new()
	tip.text = "来源优先级：GLB 角色槽 → rig_gen export-mesh 的 <id>_mesh.json（ArrayMesh 桥）→ 旧 192×288 精灵兜底。中模 3–10 万面为参数化图元档，美术精度待后续高精资产升级。"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 11)
	tip.modulate = Color(1, 1, 1, 0.62)
	right.add_child(tip)
	# 初始化按钮高亮
	_sync_toggle_styles(_light_buttons, "studio")
	_sync_toggle_styles(_bg_buttons, "paper")
	_sync_toggle_styles(_role_buttons, _current_role)
	return page


func _mk_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(40, 0)
	return l


func _apply_toggle_style(btn: Button, active: bool) -> void:
	## 自己画选中/未选中样式：深墨底 + 金棕高亮，保证在任何编辑器主题下都能一眼看出当前选项
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	sb.bg_color = Color("#c79a4e") if active else Color(0.15, 0.17, 0.20, 0.95)
	sb.border_color = Color("#e6c47a") if active else Color(0.32, 0.34, 0.38, 0.8)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	var hover := sb.duplicate() as StyleBoxFlat
	if not active:
		hover.bg_color = Color(0.22, 0.25, 0.29, 0.98)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", sb)
	var fg := Color("#1b1509") if active else Color(0.90, 0.88, 0.83)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_focus_color", fg)


func _sync_toggle_styles(dict: Dictionary, active_key: String) -> void:
	for k in dict.keys():
		var b: Button = dict[k]
		var is_active := str(k) == active_key
		b.set_pressed_no_signal(is_active)
		_apply_toggle_style(b, is_active)


func _select_role(role_id: String, announce: bool = false) -> void:
	if role_preview == null:
		return
	_current_role = role_id
	_sync_toggle_styles(_role_buttons, role_id)
	role_preview.load_role(role_id)
	if announce:
		_update_zoom_label()


func _on_role_loaded(info: Dictionary) -> void:
	_update_zoom_label()
	if _role_status == null:
		return
	_role_status.text = role_preview.status_text()
	var src := str(info.get("source", "none"))
	var label := "—"
	match src:
		"json":
			label = "真实加载：中模 JSON → ArrayMesh（%s）" % str(info.get("path", ""))
		"glb":
			label = "真实加载：外部 GLB（%s）" % str(info.get("path", ""))
		"sprite_fallback":
			label = "示例兜底：未找到网格 JSON / GLB，回退旧精灵帧（%s）" % str(info.get("path", ""))
		"missing":
			label = "缺失：无中模 JSON / GLB / 旧精灵帧"
	_role_source.text = "数据来源：" + label
	_role_source.tooltip_text = label


func _update_zoom_label() -> void:
	if _zoom_label != null and role_preview != null:
		_zoom_label.text = "%d%%" % int(round(100.0 / maxf(float(role_preview.zoom_factor), 0.01)))


func _on_role_viewport_input(event: InputEvent) -> void:
	if role_preview == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_role_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			role_preview.reset_view()
			_update_zoom_label()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			role_preview.zoom_by(0.92)
			_update_zoom_label()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			role_preview.zoom_by(1.08)
			_update_zoom_label()
	elif event is InputEventMouseMotion and _role_dragging:
		var mm: InputEventMouseMotion = event
		role_preview.rotate_by(mm.relative.x * 0.5)
		_update_zoom_label()


func _sync_legacy_role() -> void:
	# 旧面板角色下拉变化时，若右侧 3D 预览有同名角色则跟随切换（旧面板当前仅 ahe，逻辑保持通用）
	if legacy_panel == null:
		return
	var role_obj: Variant = legacy_panel.get("_role")
	if typeof(role_obj) != TYPE_DICTIONARY:
		return
	var rid := str((role_obj as Dictionary).get("id", ""))
	if rid != "" and rid != _last_legacy_role:
		_last_legacy_role = rid
		if _role_buttons.has(rid) and rid != _current_role:
			_select_role(rid, true)


# ── 资源变化联动 ──────────────────────────────────────────────

func _on_assets_changed() -> void:
	if stage_panel != null and is_instance_valid(stage_panel):
		stage_panel.call("reload_after_asset_change")
	if role_preview != null and is_instance_valid(role_preview):
		_select_role(_current_role, false)
	_set_status("资源槽/资源包已更新：舞台与角色预览已重新加载", false)


# ── 工具自检（WP9） ────────────────────────────────────────────

var _diag_dialog: AcceptDialog = null
var _diag_text: TextEdit = null


func _ensure_diag_dialog() -> void:
	if _diag_dialog != null and is_instance_valid(_diag_dialog):
		return
	_diag_dialog = AcceptDialog.new()
	_diag_dialog.title = "工具自检 · 外部工具版本 / sha256 / 许可（只读）"
	_diag_dialog.min_size = Vector2i(1000, 520)
	_diag_dialog.ok_button_text = "关闭"
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(960, 460)
	_diag_text = TextEdit.new()
	_diag_text.editable = false
	_diag_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diag_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diag_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_diag_text.add_theme_font_size_override("font_size", 12)
	box.add_child(_diag_text)
	_diag_dialog.add_child(box)
	_diag_dialog.add_button("复制诊断信息", true, "copy_diag")
	_diag_dialog.custom_action.connect(func(action: StringName):
		if str(action) == "copy_diag" and _diag_text != null:
			DisplayServer.clipboard_set(_diag_text.text)
			_set_status("工具自检诊断信息已复制到剪贴板", false))
	add_child(_diag_dialog)


func _on_tool_diag_pressed() -> void:
	_ensure_diag_dialog()
	var text := CsToolLocator.diagnosis_text()
	_diag_text.text = text
	_diag_dialog.popup_centered(Vector2i(1020, 560))
	var ok := CsToolLocator.all_ok()
	_set_status("工具自检：%s（见弹出窗口，可点【复制诊断信息】）" % ("4 项外部工具齐全" if ok else "有外部工具缺失，请按窗口内指引放置"), not ok)


func get_tool_diag_text() -> String:
	return CsToolLocator.diagnosis_text()


# ── 状态栏 ────────────────────────────────────────────────────

func _set_status(text: String, is_error: bool = false) -> void:
	if _status_label == null:
		return
	_status_icon.text = "✗" if is_error else "✓"
	_status_label.text = text
	var col := Color("#e08b7a") if is_error else Color("#9fc78a")
	_status_icon.add_theme_color_override("font_color", col)
	_status_label.add_theme_color_override("font_color", col if is_error else Color(0.92, 0.92, 0.88))


func _process(_delta: float) -> void:
	if not _ui_ready:
		return
	if _active_tab == 0:
		_sync_legacy_role()


# ── 供离线测试/截图调用 ────────────────────────────────────────

func show_tab(index: int) -> void:
	_select_tab(index)


func get_stage_panel():
	return stage_panel


func get_artpack_panel():
	return artpack_panel


func get_sculta_panel():
	return sculta_panel


func get_role_preview() -> SubViewport:
	return role_preview