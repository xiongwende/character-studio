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
const PaperdollPanelScript := preload("res://addons/character_studio/paperdoll/ui/paperdoll_panel.gd")
const AiPanelScript := preload("res://addons/character_studio/ai/ai_panel.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CsToolLocator := preload("res://addons/character_studio/core/tool_locator.gd")
const CsToolUpdateDialog := preload("res://addons/character_studio/core/tool_update_dialog.gd")
const UiKit := preload("res://addons/character_studio/ui/cs_ui_kit.gd")

const PLUGIN_TITLE := "CharacterStudio · 国风 2.5D 工坊"
var PLUGIN_VERSION: String = CsPaths.plugin_version()  # 单一版本源：运行时读 plugin.cfg
const TAB_NAMES: Array[String] = ["角色工坊", "舞台工坊", "资源包·提示词", "建模·烘焙", "随机人物工坊"]
const TAB_SUBTITLES: Array[String] = ["看成品和 3D 角色", "云溪主街出图", "素材和提示词", "3D 建模、行走图、矢量（可选）", "随机人物 · 参数底模与动作（R2.9）"]
const TAB_DESCRIPTIONS: Array[String] = [
	"看已经做好的人物成品：转一转 3D 预览，播一下动作；想做新角色或行走图，左边去「建模·烘焙」。",
	"用现成的云溪主街场景出图：① 选一个气氛 → ② 看中间大图 → ③ 导出 1920×1080 PNG。",
	"管理素材槽、资源包和提示词卡（使用 / 编辑 / 拼装 / 结果回填四视图；可选 AI 生成并回填结果）。",
	"三个子页：① 3D 建模（选模板出模型和预览图）；② 3D→2D 烘焙（选角色，一键生成行走图，可播放预览）；③ 矢量设定（可选：画三视图 SVG → 导出 3D 输入图 → 导入 GLB 或本地模拟图生 3D）。不画矢量稿也能直接用 ①②。",
	"随机人物工坊（独立第五入口）：① 左边选 8 母版或点【随机一个人】；② 中间看静态四向预览（可开安全框/骨架点/脚底锚点/包围盒），或在【动作】下拉选 7 套动作（普通行走/受伤跛行/捂伤站立/背负重物/拄拐扶墙/抬手持物/自然站立）后播放、暂停、逐帧、点中央切下一帧；③ 右边调 12 个常用参数、解除默认区间、换部件槽；④ 预览上方【动作导出】可选 1–4× 比例、导出目录，点【导出全部 7 个动作】或顶部【导出动作帧】（4 向 × 6 帧 @8fps + 精灵表 + .tres + .tscn + frames_meta.json）；R1 旧存档只读兼容，可一键迁移为 R2。不含影子图。",
]
const ROLE_CHOICES: Array = [["ahe", "阿禾"], ["res_gu", "顾婶"]]

var plugin_dir := "res://addons/character_studio"
var stage_panel = null
var artpack_panel = null
var sculta_panel = null
var paperdoll_panel = null
var legacy_panel: Control
var role_preview: SubViewport
var role_preview_container: SubViewportContainer

var _tab_buttons: Array[Button] = []
var _nav_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _pd_nav_btn: Button = null
var _active_tab := 0
var _status_label: Label
var _status_icon: Label
var _status_box: PanelContainer
var _page_title: Label
var _page_desc: Label
var _full_toggle: Button
var _task_label: Label
var _guide_overlay: Control
var ai_panel: Control = null
var _tech_dialog: AcceptDialog
var _full_inspector := false
var _syncing_full := false
var _nav_hint: Label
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
	_set_status("CharacterStudio v%s 已就绪：左边选工坊，右上角可打开使用指南；先在舞台工坊或建模·烘焙试一次。" % PLUGIN_VERSION, false)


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
	var shell := HBoxContainer.new()
	shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 0)
	add_child(shell)

	# ── 左侧模块导航 ──
	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(204, 0)
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_theme_stylebox_override("panel", UiKit.sb(UiKit.C_SIDEBAR, UiKit.C_BORDER_SOFT, 0, 0.0, 0.0))
	shell.add_child(side_panel)
	var side_margin := MarginContainer.new()
	side_margin.add_theme_constant_override("margin_left", 12)
	side_margin.add_theme_constant_override("margin_right", 10)
	side_margin.add_theme_constant_override("margin_top", 14)
	side_margin.add_theme_constant_override("margin_bottom", 10)
	side_panel.add_child(side_margin)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	side_margin.add_child(side)

	var brand := UiKit.make_label("CharacterStudio", 16, UiKit.C_GOLD_HI)
	side.add_child(brand)
	side.add_child(UiKit.make_hint("国风 2.5D 工坊", 11, UiKit.C_MUTED))
	var ver_chip := UiKit.make_chip("v%s · AI 可选" % PLUGIN_VERSION, "ok")
	side.add_child(ver_chip)
	side.add_child(UiKit.make_sep())
	side.add_child(UiKit.make_label("工作台", 11, UiKit.C_MUTED))

	var nav_group := ButtonGroup.new()
	# 旧四个工坊仍写进 _tab_buttons / _nav_buttons（旧测试与旧索引 0..3 保持兼容）
	for i in range(4):
		var b := Button.new()
		b.text = "%s\n%s" % [TAB_NAMES[i], TAB_SUBTITLES[i]]
		b.toggle_mode = true
		b.button_group = nav_group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = TAB_DESCRIPTIONS[i]
		b.pressed.connect(_select_tab.bind(i))
		side.add_child(b)
		_tab_buttons.append(b)
		_nav_buttons.append(b)
		_apply_nav_style(b, i == 0)
	# 独立第五入口：随机人物工坊（单独字段，不破坏旧四页签断言）
	_pd_nav_btn = Button.new()
	_pd_nav_btn.text = "%s\n%s" % [TAB_NAMES[4], TAB_SUBTITLES[4]]
	_pd_nav_btn.toggle_mode = true
	_pd_nav_btn.button_group = nav_group
	_pd_nav_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pd_nav_btn.custom_minimum_size = Vector2(0, 58)
	_pd_nav_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pd_nav_btn.tooltip_text = TAB_DESCRIPTIONS[4]
	_pd_nav_btn.pressed.connect(_select_tab.bind(4))
	side.add_child(_pd_nav_btn)
	_apply_nav_style(_pd_nav_btn, false)

	var side_spacer := Control.new()
	side_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(side_spacer)
	side.add_child(UiKit.make_sep())
	side.add_child(UiKit.make_hint("先选左边工坊，再按页面上的 ①②③ 点。\n找不到高级参数：点右上角【完整检查器】。", 11, UiKit.C_MUTED))
	var ai_chip := UiKit.make_chip("AI 通用接口 · 已接入（可选）", "info")
	ai_chip.tooltip_text = "B1 调用层（统一任务/进度/取消/重试/错误）+ B2 回填层（结果登记到提示词卡/资源槽）；不接 AI 也能用全部基础工坊"
	side.add_child(ai_chip)

	# ── 右侧：顶部栏 + 主内容 + 底部任务条 ──
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 0)
	shell.add_child(right)

	var top_bar := PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", UiKit.sb(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 0, 10.0, 7.0))
	right.add_child(top_bar)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_bar.add_child(top_row)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	top_row.add_child(title_box)
	_page_title = UiKit.make_label(TAB_NAMES[0], 16, UiKit.C_GOLD_HI)
	title_box.add_child(_page_title)
	_page_desc = UiKit.make_hint(TAB_DESCRIPTIONS[0], 11, UiKit.C_MUTED)
	_page_desc.clip_text = true
	_page_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_box.add_child(_page_desc)

	var ai_btn := UiKit.make_btn("AI 生成", 32)
	ai_btn.tooltip_text = "打开 AI 通用接口（可选）：文生图 / 图生图 / 提示词润色 → 结果登记到提示词卡结果图册，或写入资源槽"
	ai_btn.pressed.connect(func(): open_ai_panel({}))
	top_row.add_child(ai_btn)
	_full_toggle = UiKit.make_toggle_btn("完整检查器 ▸", 32)
	_full_toggle.tooltip_text = "展开当前工坊的完整检查器（灯光/镜头/脚本/高级参数/历史）；所有旧参数都保留在里面"
	_full_toggle.toggled.connect(_on_full_toggle_toggled)
	top_row.add_child(_full_toggle)
	var guide_btn := UiKit.make_btn("使用指南", 32)
	guide_btn.tooltip_text = "30 秒看懂五个工坊分别干什么、第一次从哪点"
	guide_btn.pressed.connect(open_guide)
	top_row.add_child(guide_btn)
	var diag_btn := UiKit.make_btn("工具自检", 32)
	diag_btn.tooltip_text = "检查 Node / Sculta / Hullyeah / BoneDry 是否存在、版本、sha256、许可与基线；支持检查更新、升级与回滚"
	diag_btn.pressed.connect(_on_tool_diag_pressed)
	top_row.add_child(diag_btn)

	var holder := PanelContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_theme_stylebox_override("panel", UiKit.sb(UiKit.C_BG, UiKit.C_BORDER_SOFT, 0, 8.0, 8.0))
	right.add_child(holder)
	var page_stack := Control.new()
	page_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_child(page_stack)

	_pages.append(_build_role_page())
	stage_panel = StagePanelScript.new()
	stage_panel.name = "StageWorkshop"
	stage_panel.status_message.connect(_on_panel_status)
	stage_panel.full_mode_changed.connect(_on_panel_full_mode_changed)
	stage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.append(stage_panel)
	artpack_panel = ArtPackPanelScript.new()
	artpack_panel.name = "ArtPackWorkshop"
	artpack_panel.status_message.connect(_on_panel_status)
	artpack_panel.assets_changed.connect(_on_assets_changed)
	artpack_panel.ai_generate_requested.connect(_on_ai_generate_requested)
	artpack_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	artpack_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.append(artpack_panel)
	sculta_panel = ScultaPanelScript.new()
	sculta_panel.name = "ScultaBakeWorkshop"
	sculta_panel.status_message.connect(_on_panel_status)
	sculta_panel.assets_changed.connect(_on_assets_changed)
	sculta_panel.full_mode_changed.connect(_on_panel_full_mode_changed)
	sculta_panel.request_open_ai.connect(_on_ai_generate_requested)
	sculta_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sculta_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.append(sculta_panel)
	for p in _pages:
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page_stack.add_child(p)
	# 第五入口页面单独挂载，不追加到 _pages（旧四页接口保持 4 项）
	paperdoll_panel = PaperdollPanelScript.new()
	paperdoll_panel.name = "PaperdollWorkshop"
	paperdoll_panel.status_message.connect(_on_panel_status)
	paperdoll_panel.full_mode_changed.connect(_on_panel_full_mode_changed)
	paperdoll_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paperdoll_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paperdoll_panel.visible = false
	page_stack.add_child(paperdoll_panel)
	paperdoll_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 底部任务条：状态人话 + 任务忙碌 + 技术详情
	_status_box = PanelContainer.new()
	_status_box.add_theme_stylebox_override("panel", UiKit.sb(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 0, 8.0, 5.0))
	right.add_child(_status_box)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 7)
	_status_box.add_child(status_row)
	_status_icon = Label.new()
	_status_icon.text = "✓"
	_status_icon.add_theme_color_override("font_color", UiKit.C_GREEN)
	status_row.add_child(_status_icon)
	_status_label = Label.new()
	_status_label.text = "就绪"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.add_theme_font_size_override("font_size", 12)
	status_row.add_child(_status_label)
	_task_label = UiKit.make_label("任务：空闲", 11, UiKit.C_MUTED)
	status_row.add_child(_task_label)
	var tech_btn := UiKit.make_btn("技术详情", 26)
	tech_btn.tooltip_text = "查看版本、当前工坊、输出路径和外部工具诊断（旧信息都放这里，不干扰日常操作）"
	tech_btn.pressed.connect(_on_tech_details_pressed)
	status_row.add_child(tech_btn)

	_build_guide_overlay()
	_build_ai_overlay()


func _build_ai_overlay() -> void:
	ai_panel = AiPanelScript.new()
	ai_panel.name = "AiGenerateOverlay"
	ai_panel.visible = false
	ai_panel.z_index = 60
	ai_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ai_panel.status_message.connect(_on_panel_status)
	# 通用 3D 结果回填钩子：主壳负责把 AI 窗口与下游矢量资产接起来，AI 模块本身不依赖 vector3d。
	if ai_panel.has_method("set_model_backfill_handler") and sculta_panel != null and sculta_panel.has_method("backfill_vector_model"):
		ai_panel.call("set_model_backfill_handler", Callable(sculta_panel, "backfill_vector_model"))
	add_child(ai_panel)


func open_ai_panel(context: Dictionary = {}) -> void:
	if ai_panel == null:
		return
	ai_panel.call("open_with_context", context, artpack_panel)


func close_ai_panel() -> void:
	if ai_panel != null:
		ai_panel.call("close")


func _on_ai_generate_requested(context: Dictionary) -> void:
	open_ai_panel(context)


func _on_panel_status(text: String, is_error: bool) -> void:
	_set_status(text, is_error)


func _build_guide_overlay() -> void:
	_guide_overlay = Control.new()
	_guide_overlay.name = "GuideOverlay"
	_guide_overlay.visible = false
	_guide_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_guide_overlay.z_index = 50
	add_child(_guide_overlay)
	_guide_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.035, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_guide_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_guide_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card := UiKit.make_panel(UiKit.C_PANEL, UiKit.C_GOLD_DIM, 12, 18.0)
	card.custom_minimum_size = Vector2(640, 0)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	var title := UiKit.make_label("30 秒看懂这个插件", 19, UiKit.C_GOLD_HI)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_x := UiKit.make_btn("关闭 ✕", 28)
	close_x.pressed.connect(close_guide)
	head.add_child(close_x)
	box.add_child(UiKit.make_hint("不用记参数。先看每个工坊是干什么的，再按页面上的 ①②③ 点就行。", 12))

	box.add_child(UiKit.make_section("五个工坊，各管一件事"))
	box.add_child(UiKit.make_label("•  角色工坊：看已经做好的人物成品，转一转 3D 预览、播动作。", 13, UiKit.C_TEXT, true))
	box.add_child(UiKit.make_label("•  舞台工坊：用现成的「云溪主街」场景，选个气氛，导出 1920×1080 截图。", 13, UiKit.C_TEXT, true))
	box.add_child(UiKit.make_label("•  资源包·提示词：存素材、存提示词卡（使用 / 编辑 / 拼装 / 结果回填四视图，可选 AI 生成）。", 13, UiKit.C_TEXT, true))
	box.add_child(UiKit.make_label("•  建模·烘焙：三个子页——① 3D 建模；② 3D→2D 烘焙（行走图）；③ 矢量设定（可选：三视图 SVG → 3D 输入图 → GLB / 本地模拟图生 3D）。不做矢量稿也能直接用 ①②。", 13, UiKit.C_TEXT, true))
	box.add_child(UiKit.make_label("•  随机人物工坊（独立第五入口）：选 8 母版或点【随机一个人】→ 中间看静态四向，或【动作】下拉选 7 套动作后播放/逐帧 → 右边调参数、解除默认区间、换部件槽 → 点【导出静态预览】；动作帧在预览上方选比例（1–4×）和导出目录，再点【导出动作帧】或【导出全部 7 个动作】。不含影子图。", 13, UiKit.C_TEXT, true))

	box.add_child(UiKit.make_sep())
	box.add_child(UiKit.make_section("第一次用，从这两条开始"))
	box.add_child(UiKit.make_label("1）想出一张场景图：左边点【舞台工坊】→ ① 选晨雾 / 黄昏 / 雨夜 → ② 看中间大图 → ③ 点【导出 PNG】。", 13, UiKit.C_TEXT_HI, true))
	box.add_child(UiKit.make_label("2）想要一张行走图：左边点【建模·烘焙】→【② 3D→2D 烘焙】→ ① 选阿禾或顾婶 → ② 选清晰度 → ③ 点【一键生成行走图】。", 13, UiKit.C_TEXT_HI, true))
	box.add_child(UiKit.make_label("3）可选：想用矢量稿做 3D 模型：左边点【建模·烘焙】→【③ 矢量设定（可选）】→ ① 新建人物/物件并生成空白模板 → 在矢量软件画好三视图后导入 SVG → ② 导出 3D 输入图 → ③ 导入外部 GLB 或点【AI 图生 3D（本地模拟器）】。", 13, UiKit.C_TEXT_HI, true))

	box.add_child(UiKit.make_sep())
	box.add_child(UiKit.make_hint("找不到灯光、镜头、脚本、高级参数？点右上角【完整检查器】——旧功能一个没删，只是默认收起来了。", 12, UiKit.C_GOLD_HI))

	var foot := HBoxContainer.new()
	box.add_child(foot)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	var ok_btn := UiKit.make_primary_btn("知道了，开始用", 36)
	ok_btn.pressed.connect(close_guide)
	foot.add_child(ok_btn)


func _mk_spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func _apply_nav_style(btn: Button, active: bool) -> void:
	var bg := Color("#2b3a31") if active else Color(0, 0, 0, 0)
	var border := UiKit.C_GOLD if active else Color(0, 0, 0, 0)
	var sb := UiKit.sb(bg, border, 8, 10.0, 8.0)
	if active:
		sb.border_width_left = 3
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	var hover := UiKit.sb(Color("#222e27"), UiKit.C_BORDER_SOFT, 8, 10.0, 8.0)
	var pressed := UiKit.sb(Color("#2b3a31"), UiKit.C_GOLD, 8, 10.0, 8.0)
	if active:
		pressed.border_width_left = 3
		pressed.border_width_top = 0
		pressed.border_width_right = 0
		pressed.border_width_bottom = 0
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", sb)
	btn.add_theme_color_override("font_color", UiKit.C_GOLD_HI if active else UiKit.C_TEXT)
	btn.add_theme_color_override("font_hover_color", UiKit.C_GOLD_HI)
	btn.add_theme_color_override("font_pressed_color", UiKit.C_GOLD_HI)
	btn.add_theme_color_override("font_focus_color", UiKit.C_GOLD_HI)
	btn.add_theme_font_size_override("font_size", 13)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT


func _on_full_toggle_toggled(on: bool) -> void:
	if _syncing_full:
		return
	set_full_inspector(on, true)


func _on_panel_full_mode_changed(on: bool) -> void:
	_reflect_full_toggle(on)


func _reflect_full_toggle(on: bool) -> void:
	_full_inspector = on
	if _full_toggle == null:
		return
	_syncing_full = true
	_full_toggle.set_pressed_no_signal(on)
	_full_toggle.text = "收起完整检查器 ▾" if on else "完整检查器 ▸"
	UiKit.apply_toggle(_full_toggle, on)
	_syncing_full = false


func set_full_inspector(on: bool, apply_to_panel: bool = true) -> void:
	_reflect_full_toggle(on)
	if not apply_to_panel:
		return
	if _active_tab == 1 and stage_panel != null and stage_panel.has_method("set_full_mode"):
		stage_panel.call("set_full_mode", on)
	elif _active_tab == 3 and sculta_panel != null and sculta_panel.has_method("set_full_mode"):
		sculta_panel.call("set_full_mode", on)
	elif _active_tab == 4 and paperdoll_panel != null and paperdoll_panel.has_method("set_full_mode"):
		paperdoll_panel.call("set_full_mode", on)


func is_full_inspector() -> bool:
	return _full_inspector


func open_guide() -> void:
	if _guide_overlay == null:
		_build_guide_overlay()
	if _guide_overlay != null:
		_guide_overlay.visible = true
		_guide_overlay.move_to_front()


func close_guide() -> void:
	if _guide_overlay != null:
		_guide_overlay.visible = false


func is_guide_open() -> bool:
	return _guide_overlay != null and _guide_overlay.visible


func get_guide_text() -> String:
	return "五个工坊：角色工坊看成品；舞台工坊选气氛导出 PNG；资源包·提示词存素材和提示词卡；建模·烘焙有三个子页：① 3D 建模 ② 3D→2D 烘焙（行走图） ③ 矢量设定（可选）：三视图 SVG → 3D 输入图 → GLB 模型；不做也能直接用 ①②。随机人物工坊：选母版或【随机一个人】→ 调参数/换部件 → 导出静态四向，或在【动作】选 7 套动作后播放/逐帧，在预览上方选 1–4× 比例和 res:// 导出目录后点【导出动作帧】或【导出全部 7 个动作】（4 向 × 6 帧；R2 不含影子图）。找不到高级参数点右上角【完整检查器】。"


func _ensure_tech_dialog() -> void:
	if _tech_dialog != null and is_instance_valid(_tech_dialog):
		return
	var d := AcceptDialog.new()
	d.title = "技术详情"
	d.ok_button_text = "关闭"
	d.min_size = Vector2i(720, 460)
	add_child(d)
	_tech_dialog = d


func _on_tech_details_pressed() -> void:
	_ensure_tech_dialog()
	var cur_tab := TAB_NAMES[clampi(_active_tab, 0, TAB_NAMES.size() - 1)]
	var lines: Array[String] = [
		"CharacterStudio v%s（随机人物工坊 R2.9 + 3D 生产线/立绘分层试点：独立第五入口——67 参数化 2D 矢量平涂底模、8 母版、94 主件/173 登记部件含腿部 10 个独立槽、F1–F15 公式、默认区间默认开启可单参解除但硬区间不可越过；6 套脸型母版与多母版混合公式、60 关键点骨架与 7 套动作模板；v2.9 新增 CharacterSpec v2 扩展段/哈希/旧档迁移、四套 2D 风格、7 表情槽（fx_sweat/fx_anger）、独立影子模块（默认矢量椭圆、动作覆写、独立影子层导出与合成）、5 档帧率（8/12/24/30/60fps，非 6 帧关键姿态线性插值）、导出 1–6×/超采样 1–3/多页图集与跨页 SpriteFrames/预检、运行时 CharacterSprite+CharacterShadow（v2.9.1 修多页影子、立绘小图层、三渲二透明与外部角色库真校验/组装挂载/刷新）；v3.0 新增 3D 烘焙三渲二预设（国风平涂/柔和纸感/清晰描边，默认 pbr 不改旧输出）、外部 GLB 角色库契约与 8 动作同名映射（含跛行/捂伤/负重/拄拐/抬手，默认只勾前三个保持旧图集）、3D 组装清单/适配/穿模预警/配色协议；v3.1 新增 2D 立绘 PNG 分层协议（表情/眨眼/口型/缺层回退/许可导出，试点）；R1/R2 旧档只读兼容与迁移）" % PLUGIN_VERSION,
		"当前工坊：%s" % cur_tab,
		"完整检查器：%s" % ("展开" if _full_inspector else "收起"),
		"窗口：%dx%d" % [int(size.x), int(size.y)],
		"舞台导出：res://build/stage_studio/exports/stage/",
		"建模导出：res://build/stage_studio/exports/sculta/",
		"烘焙导出：res://build/stage_studio/sprite_bake/",
		"随机人物静态预览导出：res://build/stage_studio/exports/paperdoll/",
		"随机人物动作帧导出：<动作导出目录>/pd_<arch>_<hash8>/animation/<action>/（默认目录同上，可在预览上方修改；需 res:// 开头）",
		"",
		"—— 工具诊断 ——",
		get_tool_diag_text(),
	]
	_tech_dialog.dialog_text = "\n".join(lines)
	_tech_dialog.popup_centered(Vector2i(780, 520))
	_set_status("已打开技术详情：版本、当前工坊、输出路径和工具诊断都在弹窗里", false)


func _page_for_tab(i: int) -> Control:
	if i >= 0 and i < _pages.size():
		return _pages[i]
	if i == 4:
		return paperdoll_panel as Control
	return null


func _nav_for_tab(i: int) -> Button:
	if i >= 0 and i < _tab_buttons.size():
		return _tab_buttons[i]
	if i == 4:
		return _pd_nav_btn
	return null


func _select_tab(index: int) -> void:
	_active_tab = clampi(index, 0, TAB_NAMES.size() - 1)
	for i in range(TAB_NAMES.size()):
		var pg := _page_for_tab(i)
		var nb := _nav_for_tab(i)
		if pg != null:
			pg.visible = i == _active_tab
		if nb != null:
			nb.set_pressed_no_signal(i == _active_tab)
			_apply_nav_style(nb, i == _active_tab)
	if _page_title != null:
		_page_title.text = TAB_NAMES[_active_tab]
		_page_desc.text = TAB_DESCRIPTIONS[_active_tab]
	if _full_toggle != null:
		var can_full := _active_tab == 1 or _active_tab == 3 or _active_tab == 4
		_full_toggle.disabled = not can_full
		_full_toggle.tooltip_text = "展开当前工坊的完整检查器（灯光/镜头/脚本/高级参数/历史）；旧参数全部保留" if can_full else "当前工坊还没有完整检查器（角色工坊保留原三栏；资源包·提示词将在 T4 改造）"
		if _active_tab == 1 and stage_panel != null and stage_panel.has_method("is_full_mode"):
			_reflect_full_toggle(bool(stage_panel.call("is_full_mode")))
		elif _active_tab == 3 and sculta_panel != null and sculta_panel.has_method("is_full_mode"):
			_reflect_full_toggle(bool(sculta_panel.call("is_full_mode")))
		elif _active_tab == 4 and paperdoll_panel != null and paperdoll_panel.has_method("is_full_mode"):
			_full_toggle.tooltip_text = "展开随机人物工坊的完整检查器：全部参数分组、锁定/解除状态与档案 JSON"
			_reflect_full_toggle(bool(paperdoll_panel.call("is_full_mode")))
	if role_preview != null:
		role_preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _active_tab == 0 else SubViewport.UPDATE_DISABLED
	if _active_tab == 0:
		if legacy_panel != null and legacy_panel.has_method("refresh_summary"):
			legacy_panel.call("refresh_summary", false)
		_sync_legacy_role()
		_set_status("角色工坊：左边看成品汇总；复杂制作请去「建模·烘焙」", false)
	elif _active_tab == 1:
		if stage_panel != null and stage_panel.has_method("_refresh_stats"):
			stage_panel.call_deferred("_refresh_stats")
		_set_status("舞台工坊：① 选一个气氛 → ② 看中间大图 → ③ 导出 1920×1080 PNG", false)
	elif _active_tab == 2:
		_set_status("资源包·提示词：管理素材槽位、.guofengpack 资源包与提示词卡（使用 / 编辑 / 拼装 / 结果回填四视图，可选 AI 生成）", false)
	elif _active_tab == 3:
		_set_status("建模·烘焙：① 3D 建模；② 3D→2D 烘焙（行走图）；③ 矢量设定（可选，三视图出 3D 输入图/模型）。不做矢量稿也能直接用 ①②", false)
	else:
		_set_status("随机人物工坊：左边选母版或点【随机一个人】→ 中间看静态四向 → 右边调参数/换部件 → 顶部【导出静态预览】；动作帧在预览上方选比例和目录后点【导出动作帧】或【导出全部 7 个动作】；全部参数与 JSON 在右上角【完整检查器】", false)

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
	legacy_panel.request_bake_workshop.connect(_on_request_bake_workshop)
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
	if legacy_panel != null and legacy_panel.has_method("refresh_summary"):
		legacy_panel.call("refresh_summary", false)
	if role_preview != null and is_instance_valid(role_preview):
		_select_role(_current_role, false)
	_set_status("资源槽/资源包已更新：舞台与角色预览已重新加载", false)


func _on_request_bake_workshop(role_id: String) -> void:
	_select_tab(3)
	if sculta_panel != null and sculta_panel.has_method("open_for_role"):
		sculta_panel.call("open_for_role", role_id)
	_set_status("已从角色工坊跳到建模·烘焙：%s（可继续调整参数并重新烘焙）" % role_id, false)


# ── 工具自检 / 版本更新（v2.3） ──────────────────────────────────

var _diag_dialog: CsToolUpdateDialog = null


func _ensure_diag_dialog() -> void:
	if _diag_dialog != null and is_instance_valid(_diag_dialog):
		return
	var d := CsToolUpdateDialog.new()
	d.name = "ToolUpdateDialog"
	d.auto_check_on_open = true
	d.status_message.connect(func(text: String, is_error: bool): _set_status(text, is_error))
	add_child(d)
	_diag_dialog = d


func _on_tool_diag_pressed() -> void:
	_ensure_diag_dialog()
	_diag_dialog.open_dialog()
	var ok := CsToolLocator.all_ok()
	_set_status("工具自检：%s（见弹出窗口：可检查更新 / 升级所选 / 回滚上一版 / 复制诊断）" % ("4 项外部工具齐全" if ok else "有外部工具缺失，请按窗口内指引放置"), not ok)


func get_tool_diag_text() -> String:
	return CsToolLocator.diagnosis_text()


# ── 状态栏 ────────────────────────────────────────────────────

func _set_status(text: String, is_error: bool = false) -> void:
	if _status_label == null:
		return
	_status_icon.text = "✗" if is_error else "✓"
	_status_label.text = text
	var col := UiKit.C_RED if is_error else UiKit.C_GREEN
	_status_icon.add_theme_color_override("font_color", col)
	_status_label.add_theme_color_override("font_color", col if is_error else UiKit.C_TEXT)
	if _task_label != null:
		var busy := (not is_error) and (text.find("中：") >= 0 or text.find("正在") >= 0 or text.find("中 …") >= 0 or text.find("…") >= 0 and text.find("已") < 0)
		if is_error:
			_task_label.text = "任务：失败"
			_task_label.add_theme_color_override("font_color", UiKit.C_RED)
		elif busy:
			_task_label.text = "任务：进行中"
			_task_label.add_theme_color_override("font_color", UiKit.C_GOLD_HI)
		else:
			_task_label.text = "任务：空闲"
			_task_label.add_theme_color_override("font_color", UiKit.C_MUTED)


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


func get_paperdoll_panel():
	return paperdoll_panel


func get_role_preview() -> SubViewport:
	return role_preview
