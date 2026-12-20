@tool
extends PanelContainer
class_name PaperdollPanel
## 随机人物工坊 R1 · 参数底模 / 部件库 / 默认区间 / 静态四向预览 / 最小可用界面
## 五块：顶部操作条；左 8 母版 + 已保存人物；中 四向静态预览与叠加开关；右 默认区间 + 常用 12 参数 + 部件槽折叠组 + 完整检查器。
## R1 边界：只做静态四向预览与静态导出；不含动画帧、影子图、批量抽屉、完整角色包。

signal status_message(text: String, is_error: bool)
signal full_mode_changed(on: bool)

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const CompatRules := preload("res://addons/character_studio/paperdoll/parts/compat_rules.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")
const PreviewScript := preload("res://addons/character_studio/paperdoll/ui/paperdoll_preview.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")
const AnimationExporter := preload("res://addons/character_studio/paperdoll/motion/animation_exporter.gd")
const ShadowRenderer := preload("res://addons/character_studio/paperdoll/shadow/shadow_renderer.gd")
const ShadowSpec := preload("res://addons/character_studio/paperdoll/shadow/shadow_spec.gd")
const StylePreset := preload("res://addons/character_studio/paperdoll/style/style_preset.gd")
const ExpressionLibrary := preload("res://addons/character_studio/paperdoll/expression/expression_library.gd")
const UiKit := preload("res://addons/character_studio/ui/cs_ui_kit.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")

const DIRS: Array[String] = ["down", "up", "left", "right"]
const DIR_LABELS := {"down": "正面", "up": "背面", "left": "左侧", "right": "右侧"}
const SAVED_INDEX_PATH := "res://build/stage_studio/paperdoll/saved/index.json"
const SLOT_GROUPS: Array = [
	{
		"key": "slots_legs",
		"title": "腿部（10 槽：左右大腿 / 膝 / 小腿 / 踝 / 脚）",
		"open": true,
		"slots": [
			["thigh_L", "左大腿"], ["thigh_R", "右大腿"], ["knee_L", "左膝"], ["knee_R", "右膝"],
			["shin_L", "左小腿"], ["shin_R", "右小腿"], ["ankle_L", "左踝"], ["ankle_R", "右踝"],
			["foot_L", "左脚（鞋）"], ["foot_R", "右脚（鞋）"],
		],
	},
	{
		"key": "slots_arms",
		"title": "手臂与手（6 槽：左右上臂 / 前臂 / 手）",
		"open": false,
		"slots": [
			["upper_arm_L", "左上臂"], ["upper_arm_R", "右上臂"],
			["forearm_L", "左前臂"], ["forearm_R", "右前臂"],
			["hand_L", "左手"], ["hand_R", "右手"],
		],
	},
	{
		"key": "slots_head",
		"title": "头面与发型（10 槽）",
		"open": false,
		"slots": [
			["hair", "发型"], ["hat", "帽子"], ["hair_ornament", "发饰"], ["eyes", "眼睛"], ["brows", "眉毛"],
			["nose", "鼻子"], ["mouth", "嘴巴"], ["beard", "胡须"], ["face_decal", "面部贴花"], ["expression_fx", "表情符号"],
		],
	},
	{
		"key": "slots_cloth",
		"title": "衣服与配饰（8 槽）",
		"open": false,
		"slots": [
			["outfit", "主衣装"], ["outerwear", "外搭"], ["lower", "下装"], ["legwear", "腿部衣饰"],
			["apron", "围裙"], ["decal", "衣身贴花"], ["back_item", "背挂"], ["hand_prop", "手持道具"],
		],
	},
]

var _spec: Dictionary = {}
var _current_dir := "down"
var _full_mode := false
var _syncing_ui := false
var _pending_preview := false
var _last_export_dir := ""
var _saved_items: Array = []
var _group_open: Dictionary = {}

# 顶部
var _seed_edit: LineEdit
var _btn_seed_apply: Button
var _btn_random: Button
var _btn_batch: Button
var _btn_save: Button
var _btn_export: Button
# 左
var _left_scroll: ScrollContainer
var _preset_buttons: Dictionary = {}
var _preset_icon_tex: Dictionary = {}
var _saved_box: VBoxContainer
var _saved_hint: Label
var _btn_migrate: Button
# 中
var _preview: Control
var _preview_tex: Dictionary = {}
var _dir_buttons: Dictionary = {}
var _tog_safe: Button
var _tog_skeleton: Button
var _tog_anchors: Button
var _tog_bbox: Button
var _tog_bg: Button
var _info_seed: Label
var _info_hash: Label
var _info_guard: Label
var _info_validate: Label
# 右
var _right_scroll: ScrollContainer
var _guard_toggle: CheckButton
var _guard_state_label: Label
var _restore_all_btn: Button
var _core_params_box: VBoxContainer
var _full_params_box: VBoxContainer
var _slot_group_bodies: Dictionary = {}
var _slot_widgets: Dictionary = {}
var _slot_choices: Dictionary = {}
var _param_widgets: Dictionary = {}
var _full_box: VBoxContainer
var _inspector_meta: Label
var _json_view: TextEdit
var _full_validate_label: Label
var _group_widgets: Dictionary = {}
var _preview_timer: Timer
# R2 动作预览与导出
var _action_id := ""              # "" = 静态四向；否则为 PoseLibrary 动作 id
var _last_action_id := "walk"     # 从静态直接点【导出动作帧】时默认用的动作
var _frame_index := 0
var _playing := false
var _play_timer: Timer
var _anim_tex: Dictionary = {}    # dir -> Array[Texture2D]
var _action_opt: OptionButton
var _btn_play: Button
var _btn_frame_prev: Button
var _btn_frame_next: Button
var _lbl_frame: Label
var _btn_export_action: Button
var _export_scale_opt: OptionButton
var _export_dir_edit: LineEdit
var _btn_export_all: Button
var _last_action_export_dir := ""
# v2.9 画面风格 / 表情 / 影子 / 帧率与导出
var _style_opt: OptionButton
var _expr_opt: OptionButton
var _tog_shadow: Button
var _tog_shadow_export: Button
var _shadow_export := false
var _fps_preset_opt: OptionButton
var _export_ext_opt: OptionButton
var _export_ss_opt: OptionButton
var _style_preset := "xuanzhi"
var _expression_id := "neutral"
var _shadow_preview := true
var _fps_preset := "classic_8"
var _export_ext_scale := 0
var _export_ss := 2


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", UiKit.sb(UiKit.C_BG, UiKit.C_BORDER_SOFT, 0, 10.0, 8.0))
	_build_ui()
	_load_saved()
	_spec = CharacterSpec.blank("clean_youth", 20261220, 0)
	_seed_edit.text = "20261220"
	_sync_all(true)
	refresh_all_previews()
	_set_status("随机人物工坊 R2：已载入母版「清瘦少年」（种子 20261220）。中间默认静态四向；上方【动作】选 7 套动作之一可播放/逐帧看行走、跛行、拄拐、挥手，再点【导出动作帧】导出 4 向 6 帧全套文件。", false)


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 7)
	add_child(root)
	_build_topbar(root)
	var body := HBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	root.add_child(body)
	_build_left(body)
	_build_center(body)
	_build_right(body)


func _build_topbar(root: VBoxContainer) -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UiKit.sb(UiKit.C_PANEL, UiKit.C_BORDER_SOFT, 8, 8.0, 6.0))
	root.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	bar.add_child(row)
	var title := UiKit.make_label("随机人物工坊", 15, UiKit.C_GOLD_HI)
	row.add_child(title)
	var sub := UiKit.make_label("参数底模 · R2 遮挡/人体/四向动作", 11, UiKit.C_MUTED)
	sub.clip_text = true
	row.add_child(sub)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	row.add_child(UiKit.make_label("种子", 11, UiKit.C_MUTED))
	_seed_edit = LineEdit.new()
	_seed_edit.text = "20261220"
	_seed_edit.custom_minimum_size = Vector2(82, 28)
	_seed_edit.tooltip_text = "输入正整数种子，可复现同一母版/同一批次的随机结果"
	_seed_edit.add_theme_font_size_override("font_size", 12)
	row.add_child(_seed_edit)
	_btn_seed_apply = _small_btn("按种子", 62, 28)
	_btn_seed_apply.tooltip_text = "按输入的种子，在当前母版范围内重新随机一个可复现人物"
	_btn_seed_apply.pressed.connect(_on_seed_apply_pressed)
	row.add_child(_btn_seed_apply)
	_btn_random = _small_btn("随机一个人", 88, 28)
	UiKit.apply_btn(_btn_random, true)
	_btn_random.add_theme_font_size_override("font_size", 12)
	_btn_random.tooltip_text = "从 8 个母版里随机挑一个，再在默认区间内随机参数与部件；结果每局可复现"
	_btn_random.pressed.connect(_on_random_pressed)
	row.add_child(_btn_random)
	_btn_batch = _small_btn("换一批", 64, 28)
	_btn_batch.tooltip_text = "同种子、同母版换下一批：锁定项保持，未锁定的参数和槽位重抽"
	_btn_batch.pressed.connect(_on_batch_pressed)
	row.add_child(_btn_batch)
	_btn_save = _small_btn("保存当前", 78, 28)
	_btn_save.tooltip_text = "保存到左侧「已保存人物」，下次点一下就能载入"
	_btn_save.pressed.connect(_on_save_pressed)
	row.add_child(_btn_save)
	_btn_export = _small_btn("导出静态预览", 104, 28)
	_btn_export.tooltip_text = "导出四向 384×576 PNG、2×2 预览图与 character_spec.json 到 build/stage_studio/exports/paperdoll/"
	_btn_export.pressed.connect(_on_export_pressed)
	row.add_child(_btn_export)
	_btn_export_action = _small_btn("导出动作帧", 92, 28)
	_btn_export_action.tooltip_text = "按预览上方【动作导出】选的比例与目录，把当前动作导出为 4 向 × 6 帧 @8fps：单帧 PNG、精灵表、SpriteFrames .tres、预览场景 .tscn、frames_meta.json（未选动作时默认导出普通行走）"
	_btn_export_action.pressed.connect(_on_export_action_pressed)
	row.add_child(_btn_export_action)


func _make_preset_icon(preset_id: String) -> Texture2D:
	if _preset_icon_tex.has(preset_id):
		return _preset_icon_tex[preset_id] as Texture2D
	var blank := CharacterSpec.blank(preset_id, 1, 0)
	var img: Image = CharacterRenderer.render(blank, "down", {"scale": 1, "supersample": 1})
	if img == null or img.is_empty():
		return null
	img.resize(36, 54, Image.INTERPOLATE_BILINEAR)
	var tex := ImageTexture.create_from_image(img)
	_preset_icon_tex[preset_id] = tex
	return tex


func _small_btn(text: String, min_w: float = 44.0, min_h: float = 24.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.focus_mode = Control.FOCUS_ALL
	UiKit.apply_btn(b, false)
	b.add_theme_font_size_override("font_size", 12)
	return b


func _make_preset_card(preset_id: String, preset: Dictionary) -> Button:
	var b := Button.new()
	b.text = ""
	b.tooltip_text = String(preset.get("description", ""))
	b.custom_minimum_size = Vector2(0, 60)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	UiKit.apply_btn(b, false, false)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 5)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	b.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 6)
	margin.add_child(hb)
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(34, 52)
	tr.texture = _make_preset_icon(preset_id)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tr)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var l1 := Label.new()
	l1.text = String(preset.get("name", preset_id))
	l1.add_theme_font_size_override("font_size", 12)
	l1.add_theme_color_override("font_color", UiKit.C_GOLD_HI)
	l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l1.clip_text = true
	vb.add_child(l1)
	var l2 := Label.new()
	l2.text = String(preset.get("role", ""))
	l2.add_theme_font_size_override("font_size", 10)
	l2.add_theme_color_override("font_color", UiKit.C_MUTED)
	l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l2.clip_text = true
	l2.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(l2)
	return b


func _build_left(body: HBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(222, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_left_scroll = scroll
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size = Vector2(204, 0)
	left.add_theme_constant_override("separation", 4)
	scroll.add_child(left)
	left.add_child(UiKit.make_section("8 个母版（点一下切换）", 13))
	var hint := UiKit.make_hint("点母版 = 回到该母版默认长相；已锁定的参数和槽位会保留。", 11)
	left.add_child(hint)
	for pid in LibraryData.get_preset_ids():
		var preset: Dictionary = LibraryData.get_preset(String(pid))
		var b := _make_preset_card(String(pid), preset)
		b.pressed.connect(_on_preset_pressed.bind(String(pid)))
		left.add_child(b)
		_preset_buttons[String(pid)] = b
	left.add_child(UiKit.make_sep())
	left.add_child(UiKit.make_section("已保存人物", 13))
	_saved_hint = UiKit.make_hint("还没有保存的人物；点上方【保存当前】就存到这里。", 11)
	left.add_child(_saved_hint)
	# R1 旧存档只读兼容：检测到旧规则集时显示“一键迁移为 R2 新档”按钮（不覆盖旧档，另存时生成新指纹条目）
	_btn_migrate = _small_btn("迁移当前 R1 旧档为 R2", 0, 26)
	_btn_migrate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_migrate.tooltip_text = "把当前载入的 R1 旧存档标记升级为 R2 新档（formula_gen=2）；参数/槽位/锁定完全保留，外观按 R2 新人体公式重绘，点【保存当前】后落盘"
	_btn_migrate.pressed.connect(_on_migrate_pressed)
	_btn_migrate.visible = false
	left.add_child(_btn_migrate)
	_saved_box = VBoxContainer.new()
	_saved_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saved_box.add_theme_constant_override("separation", 3)
	left.add_child(_saved_box)


func _build_center(body: HBoxContainer) -> void:
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 5)
	body.add_child(mid)
	# 第一行：方向
	var row1 := HFlowContainer.new()
	row1.add_theme_constant_override("h_separation", 4)
	row1.add_theme_constant_override("v_separation", 3)
	mid.add_child(row1)
	row1.add_child(UiKit.make_label("方向", 12, UiKit.C_MUTED))
	var dg := ButtonGroup.new()
	for d in DIRS:
		var b := UiKit.make_toggle_btn(String(DIR_LABELS[d]), 28)
		b.button_group = dg
		b.custom_minimum_size = Vector2(54, 28)
		b.add_theme_font_size_override("font_size", 12)
		b.tooltip_text = "切换预览方向（也可点下方四向缩略图）"
		b.pressed.connect(_on_dir_button_pressed.bind(d))
		row1.add_child(b)
		_dir_buttons[d] = b
	# R2：动作下拉 + 播放/逐帧（默认「静态四向」，选动作后切到动作帧预览）
	row1.add_child(UiKit.make_label("动作", 12, UiKit.C_MUTED))
	_action_opt = OptionButton.new()
	_action_opt.custom_minimum_size = Vector2(108, 28)
	_action_opt.add_theme_font_size_override("font_size", 12)
	_action_opt.focus_mode = Control.FOCUS_ALL
	_action_opt.tooltip_text = "选「静态四向」看 R1 四向立绘；选 7 套动作之一后，中央预览按 4 向 × 6 帧 @8fps 播放/逐帧查看"
	_action_opt.add_item("静态四向", 0)
	var act_idx := 1
	for aid in PoseLibrary.action_ids():
		_action_opt.add_item(PoseLibrary.action_label(String(aid)), act_idx)
		_action_opt.set_item_metadata(act_idx, String(aid))
		act_idx += 1
	_action_opt.item_selected.connect(_on_action_selected_index)
	row1.add_child(_action_opt)
	_btn_play = _small_btn("▶ 播放", 58, 28)
	_btn_play.tooltip_text = "播放/暂停当前动作（6 帧循环 @8fps）；静态模式下点它会切到普通行走"
	_btn_play.pressed.connect(_on_play_pressed)
	row1.add_child(_btn_play)
	_btn_frame_prev = _small_btn("‹", 26, 28)
	_btn_frame_prev.tooltip_text = "上一帧（暂停时逐帧看动作）"
	_btn_frame_prev.pressed.connect(func(): _step_frame(-1))
	row1.add_child(_btn_frame_prev)
	_btn_frame_next = _small_btn("›", 26, 28)
	_btn_frame_next.tooltip_text = "下一帧（也可点中央大图切下一帧）"
	_btn_frame_next.pressed.connect(func(): _step_frame(1))
	row1.add_child(_btn_frame_next)
	_lbl_frame = UiKit.make_label("静态", 11, UiKit.C_MUTED)
	_lbl_frame.custom_minimum_size = Vector2(52, 0)
	_lbl_frame.tooltip_text = "当前动作帧号 / 总帧数 / 帧率"
	row1.add_child(_lbl_frame)
	# 第二行：叠加开关
	var row2 := HFlowContainer.new()
	row2.add_theme_constant_override("h_separation", 4)
	row2.add_theme_constant_override("v_separation", 3)
	mid.add_child(row2)
	row2.add_child(UiKit.make_label("叠加显示", 12, UiKit.C_MUTED))
	_tog_safe = _make_toggle_chip("安全框", 62)
	_tog_safe.tooltip_text = "画出 192×288 画面的安全框（x -82..82，y -4..256）"
	_tog_safe.toggled.connect(func(on: bool): _on_overlay_toggled("safe", on, _tog_safe))
	row2.add_child(_tog_safe)
	_tog_skeleton = _make_toggle_chip("骨架点", 62)
	_tog_skeleton.tooltip_text = "显示公式算出的骨架关节点（肩肘腕、胯膝踝与脊柱）；动作模式下随当前帧姿态联动"
	_tog_skeleton.toggled.connect(func(on: bool): _on_overlay_toggled("skeleton", on, _tog_skeleton))
	row2.add_child(_tog_skeleton)
	_tog_anchors = _make_toggle_chip("脚底锚点", 74)
	_tog_anchors.tooltip_text = "显示左右脚底锚点与中点（锚点像素 (96,270)）；动作模式下仍按静态基准显示"
	_tog_anchors.toggled.connect(func(on: bool): _on_overlay_toggled("anchors", on, _tog_anchors))
	row2.add_child(_tog_anchors)
	_tog_bbox = _make_toggle_chip("包围盒", 62)
	_tog_bbox.tooltip_text = "显示公式级粗略包围盒（静态基准）"
	_tog_bbox.toggled.connect(func(on: bool): _on_overlay_toggled("bbox", on, _tog_bbox))
	row2.add_child(_tog_bbox)
	_tog_bg = _make_toggle_chip("深底", 52)
	_tog_bg.tooltip_text = "在宣纸浅底与深色底之间切换，方便检查轮廓"
	_tog_bg.toggled.connect(func(on: bool): _on_overlay_toggled("bg", on, _tog_bg))
	row2.add_child(_tog_bg)
	# v2.9 画面行：风格预设 / 表情 / 影子预览 / 帧率预设
	var row_v29 := HFlowContainer.new()
	row_v29.add_theme_constant_override("h_separation", 4)
	row_v29.add_theme_constant_override("v_separation", 3)
	mid.add_child(row_v29)
	row_v29.add_child(UiKit.make_label("画面", 12, UiKit.C_MUTED))
	_style_opt = OptionButton.new()
	_style_opt.custom_minimum_size = Vector2(94, 28)
	_style_opt.add_theme_font_size_override("font_size", 11)
	_style_opt.focus_mode = Control.FOCUS_ALL
	_style_opt.tooltip_text = "2D 画面风格：宣纸平涂（默认）/ 墨线淡彩 / 清晰卡通 / 朴素低配"
	for sid in StylePreset.preset_ids():
		var sp: Dictionary = StylePreset.get_preset(String(sid))
		_style_opt.add_item(String(sp.get("label", sid)))
		_style_opt.set_item_metadata(_style_opt.item_count - 1, String(sid))
	_style_opt.select(0)
	_style_opt.item_selected.connect(_on_style_changed)
	row_v29.add_child(_style_opt)
	_expr_opt = OptionButton.new()
	_expr_opt.custom_minimum_size = Vector2(70, 28)
	_expr_opt.add_theme_font_size_override("font_size", 11)
	_expr_opt.focus_mode = Control.FOCUS_ALL
	_expr_opt.tooltip_text = "2D 表情：映射到眼/眉/嘴参数与腮红/汗滴/青筋符号"
	for eid in ExpressionLibrary.expression_ids():
		_expr_opt.add_item(ExpressionLibrary.label(String(eid)))
		_expr_opt.set_item_metadata(_expr_opt.item_count - 1, String(eid))
	_expr_opt.select(0)
	_expr_opt.item_selected.connect(_on_expression_changed)
	row_v29.add_child(_expr_opt)
	_tog_shadow = _make_toggle_chip("影子", 50)
	_tog_shadow.tooltip_text = "开关地面软椭圆影子（预览与导出共用；导出时单独输出影子层）"
	_tog_shadow.button_pressed = true
	_tog_shadow.toggled.connect(_on_shadow_toggled)
	row_v29.add_child(_tog_shadow)
	_tog_shadow_export = _make_toggle_chip("导影", 50)
	_tog_shadow_export.tooltip_text = "导出时单独输出影子层（shadow/<方向>.png 与影子元数据）；默认关，保持旧导出 34 文件/动作不变，需要影子层时再打开"
	_tog_shadow_export.button_pressed = false
	_tog_shadow_export.toggled.connect(func(on: bool):
		_shadow_export = on
		_set_status("导出包含独立影子层：%s（角色身体帧仍不含影子，叠放由引擎/运行时完成）" % ("开启" if on else "关闭"), false))
	row_v29.add_child(_tog_shadow_export)
	row_v29.add_child(UiKit.make_label("帧率", 12, UiKit.C_MUTED))
	_fps_preset_opt = OptionButton.new()
	_fps_preset_opt.custom_minimum_size = Vector2(104, 28)
	_fps_preset_opt.add_theme_font_size_override("font_size", 11)
	_fps_preset_opt.focus_mode = Control.FOCUS_ALL
	_fps_preset_opt.tooltip_text = "帧率预设：经典 8fps（默认 6 帧）/ 流畅 12fps / 标准 24fps / 高帧 30fps / 超高 60fps（自动多页图集）"
	for pid in PoseLibrary.preset_ids():
		var pp: Dictionary = PoseLibrary.FRAME_PRESETS[String(pid)]
		_fps_preset_opt.add_item("%s %d帧" % [String(pp["label"]), int(pp["frames"])])
		_fps_preset_opt.set_item_metadata(_fps_preset_opt.item_count - 1, String(pid))
	_fps_preset_opt.select(0)
	_fps_preset_opt.item_selected.connect(_on_fps_preset_changed)
	row_v29.add_child(_fps_preset_opt)
	# 第三行：动作导出选项（比例 / 目录 / 一次导出全部 7 个动作）
	var row3 := HFlowContainer.new()
	row3.add_theme_constant_override("h_separation", 4)
	row3.add_theme_constant_override("v_separation", 3)
	mid.add_child(row3)
	row3.add_child(UiKit.make_label("动作导出", 12, UiKit.C_MUTED))
	_export_scale_opt = OptionButton.new()
	_export_scale_opt.custom_minimum_size = Vector2(72, 28)
	_export_scale_opt.add_theme_font_size_override("font_size", 12)
	_export_scale_opt.focus_mode = Control.FOCUS_ALL
	_export_scale_opt.tooltip_text = "动作帧导出比例：1× 单格 192×288；2× 384×576；3× 576×864；4× 768×1152"
	for sc in [1, 2, 3, 4]:
		_export_scale_opt.add_item("%d×" % int(sc), int(sc))
	_export_scale_opt.select(0)
	row3.add_child(_export_scale_opt)
	_export_ext_opt = OptionButton.new()
	_export_ext_opt.custom_minimum_size = Vector2(58, 28)
	_export_ext_opt.add_theme_font_size_override("font_size", 11)
	_export_ext_opt.focus_mode = Control.FOCUS_ALL
	_export_ext_opt.tooltip_text = "超大倍率（高级）：在左侧 1–4× 基础上可提升到 5× 或 6×（单格 960×1440 / 1152×1728）"
	_export_ext_opt.add_item("4×内", 0)
	_export_ext_opt.add_item("5×", 5)
	_export_ext_opt.add_item("6×", 6)
	_export_ext_opt.select(0)
	_export_ext_opt.item_selected.connect(_on_export_ext_changed)
	row3.add_child(_export_ext_opt)
	_export_ss_opt = OptionButton.new()
	_export_ss_opt.custom_minimum_size = Vector2(56, 28)
	_export_ss_opt.add_theme_font_size_override("font_size", 11)
	_export_ss_opt.focus_mode = Control.FOCUS_ALL
	_export_ss_opt.tooltip_text = "超采样抗锯齿倍数 1–3（默认 2；越高边缘越平滑，导出耗时略增）"
	_export_ss_opt.add_item("SS1", 1)
	_export_ss_opt.add_item("SS2", 2)
	_export_ss_opt.add_item("SS3", 3)
	_export_ss_opt.select(1)
	_export_ss_opt.item_selected.connect(_on_export_ss_changed)
	row3.add_child(_export_ss_opt)
	row3.add_child(UiKit.make_label("目录", 12, UiKit.C_MUTED))
	_export_dir_edit = LineEdit.new()
	_export_dir_edit.text = CsPaths.PAPERDOLL_EXPORTS_DIR
	_export_dir_edit.custom_minimum_size = Vector2(220, 28)
	_export_dir_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_export_dir_edit.add_theme_font_size_override("font_size", 11)
	_export_dir_edit.tooltip_text = "动作帧导出根目录（必须 res:// 开头）。默认 build/stage_studio/exports/paperdoll；想直接放进游戏工程可改成如 res://assets/art/paperdoll 再导出，.tres/.tscn 引用会指向该目录"
	row3.add_child(_export_dir_edit)
	_btn_export_all = _small_btn("导出全部 7 个动作", 132, 28)
	_btn_export_all.tooltip_text = "按上面的比例与目录，一次导出全部 7 套动作（每套 4 向 × 6 帧 + 精灵表 + .tres + .tscn + frames_meta.json）"
	_btn_export_all.pressed.connect(_on_export_all_pressed)
	row3.add_child(_btn_export_all)

	_preview = PreviewScript.new()
	_preview.name = "PaperdollPreview"
	_preview.custom_minimum_size = Vector2(300, 300)
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.direction_selected.connect(_on_preview_direction_selected)
	_preview.frame_advance_requested.connect(_on_preview_frame_advance_requested)
	mid.add_child(_preview)

	var info := HFlowContainer.new()
	info.add_theme_constant_override("h_separation", 10)
	info.add_theme_constant_override("v_separation", 2)
	mid.add_child(info)
	_info_seed = UiKit.make_label("", 12, UiKit.C_TEXT)
	info.add_child(_info_seed)
	_info_hash = UiKit.make_label("", 12, UiKit.C_MUTED)
	info.add_child(_info_hash)
	_info_guard = UiKit.make_label("", 12, UiKit.C_GREEN)
	info.add_child(_info_guard)
	_info_validate = UiKit.make_label("", 12, UiKit.C_GREEN)
	info.add_child(_info_validate)


func _make_toggle_chip(text: String, min_w: float) -> Button:
	var b := UiKit.make_toggle_btn(text, 28)
	b.custom_minimum_size = Vector2(min_w, 28)
	b.add_theme_font_size_override("font_size", 12)
	b.focus_mode = Control.FOCUS_ALL
	return b


func _build_right(body: HBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(410, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_right_scroll = scroll
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.custom_minimum_size = Vector2(386, 0)
	right.add_theme_constant_override("separation", 5)
	scroll.add_child(right)

	# 默认区间
	var guard_card := UiKit.make_card(UiKit.C_PANEL2, UiKit.C_BORDER, 8, 8.0)
	right.add_child(guard_card)
	var gbox := VBoxContainer.new()
	gbox.add_theme_constant_override("separation", 2)
	guard_card.add_child(gbox)
	var grow := HBoxContainer.new()
	gbox.add_child(grow)
	_guard_toggle = CheckButton.new()
	_guard_toggle.text = "默认区间（防怪胎）"
	_guard_toggle.button_pressed = true
	_guard_toggle.focus_mode = Control.FOCUS_ALL
	_guard_toggle.add_theme_font_size_override("font_size", 12)
	_guard_toggle.tooltip_text = "默认开启：随机和滑杆先落在安全范围；关掉只放宽到硬区间，硬区间永不放开"
	_guard_toggle.toggled.connect(_on_guard_toggled)
	_guard_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grow.add_child(_guard_toggle)
	_restore_all_btn = _small_btn("全部恢复默认", 88, 24)
	_restore_all_btn.tooltip_text = "打开默认区间、清掉所有解除项，并把每个参数夹回默认（软）区间"
	_restore_all_btn.pressed.connect(_on_restore_all_pressed)
	grow.add_child(_restore_all_btn)
	_guard_state_label = UiKit.make_hint("", 11)
	_guard_state_label.custom_minimum_size = Vector2(0, 0)
	gbox.add_child(_guard_state_label)

	right.add_child(UiKit.make_section("常用参数（12 项）", 13))
	var kh := UiKit.make_hint("滑杆默认只在安全范围里走；点【解除】可放宽到硬区间，点【锁】让换一批保持该值。", 11)
	right.add_child(kh)
	_core_params_box = VBoxContainer.new()
	_core_params_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_core_params_box.add_theme_constant_override("separation", 3)
	right.add_child(_core_params_box)

	right.add_child(UiKit.make_sep())
	right.add_child(UiKit.make_section("部件槽位（折叠）", 13))
	right.add_child(UiKit.make_hint("腿 10 槽、手臂 6 槽、头面 10 槽、衣服配饰 8 槽；标灰项与当前搭配冲突。", 11))
	for g in SLOT_GROUPS:
		var gd: Dictionary = g
		var sec := _add_collapsible(right, String(gd["key"]), String(gd["title"]), bool(gd.get("open", false)))
		_slot_group_bodies[String(gd["key"])] = sec["body"]

	# 完整检查器区域
	_full_box = VBoxContainer.new()
	_full_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_box.add_theme_constant_override("separation", 5)
	_full_box.visible = false
	right.add_child(_full_box)
	_full_box.add_child(UiKit.make_sep())
	_full_box.add_child(UiKit.make_section("完整检查器 · 全部参数", 13))
	_full_box.add_child(UiKit.make_hint("按分组折叠；每项都有默认区间、单参数解除/恢复、锁定与数值。", 11))
	_full_params_box = VBoxContainer.new()
	_full_params_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_params_box.add_theme_constant_override("separation", 4)
	_full_box.add_child(_full_params_box)
	_build_param_rows()
	for gname in ParamSchema.GROUP_ORDER:
		var gs := String(gname)
		var ids_non_core: Array = []
		for pid in ParamSchema.ids_in_group(gs):
			if not (String(pid) in ParamSchema.CORE_SLIDERS):
				ids_non_core.append(String(pid))
		if ids_non_core.is_empty():
			continue
		var gtitle := "%s（%d 项）" % [String(ParamSchema.GROUP_LABELS.get(gs, gs)), ids_non_core.size()]
		var sec2 := _add_collapsible(_full_params_box, "full_" + gs, gtitle, false)
		var box2: VBoxContainer = sec2["body"]
		for pid2 in ids_non_core:
			if _param_widgets.has(pid2):
				box2.add_child((_param_widgets[pid2] as Dictionary)["row"])
	var meta_sec := _add_collapsible(_full_box, "full_meta", "档案 JSON / 规则校验详情", true)
	var meta_body: VBoxContainer = meta_sec["body"]
	_inspector_meta = UiKit.make_hint("", 10)
	meta_body.add_child(_inspector_meta)
	_full_validate_label = UiKit.make_hint("", 10)
	meta_body.add_child(_full_validate_label)
	_json_view = TextEdit.new()
	_json_view.editable = false
	_json_view.custom_minimum_size = Vector2(0, 160)
	_json_view.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	_json_view.add_theme_font_size_override("font_size", 10)
	meta_body.add_child(_json_view)


func _add_collapsible(parent: VBoxContainer, key: String, title: String, default_open: bool) -> Dictionary:
	var open: bool = bool(_group_open.get(key, default_open))
	var head := Button.new()
	head.text = ("▾ " if open else "▸ ") + title
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.focus_mode = Control.FOCUS_ALL
	head.custom_minimum_size = Vector2(0, 28)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.clip_text = true
	head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var sb := UiKit.sb(UiKit.C_PANEL2, UiKit.C_BORDER_SOFT, 5, 6.0, 3.0)
	head.add_theme_stylebox_override("normal", sb)
	head.add_theme_stylebox_override("hover", UiKit.sb(UiKit.C_PANEL2.lightened(0.08), UiKit.C_BORDER, 5, 6.0, 3.0))
	head.add_theme_stylebox_override("pressed", sb)
	head.add_theme_stylebox_override("focus", UiKit.sb(UiKit.C_PANEL2, UiKit.C_GOLD, 5, 6.0, 3.0))
	head.add_theme_color_override("font_color", UiKit.C_GOLD_HI)
	head.add_theme_color_override("font_hover_color", UiKit.C_GOLD_HI)
	head.add_theme_font_size_override("font_size", 12)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.visible = open
	body.add_theme_constant_override("separation", 2)
	parent.add_child(head)
	parent.add_child(body)
	head.pressed.connect(_toggle_group.bind(key, head, body, title))
	_group_widgets[key] = {"head": head, "body": body, "title": title}
	return {"head": head, "body": body}


func _toggle_group(key: String, head: Button, body: VBoxContainer, title: String) -> void:
	body.visible = not body.visible
	_group_open[key] = body.visible
	head.text = ("▾ " if body.visible else "▸ ") + title


func _build_param_rows() -> void:
	for pid in ParamSchema.all_ids():
		var id := String(pid)
		var row := _make_param_row(id)
		_param_widgets[id] = row
		if id in ParamSchema.CORE_SLIDERS:
			_core_params_box.add_child(row["row"])


func _make_param_row(pid: String) -> Dictionary:
	var spec := ParamSchema.get_spec(pid)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 4)
	var name_l := UiKit.make_label(String(spec.get("label", pid)), 12, UiKit.C_TEXT)
	name_l.custom_minimum_size = Vector2(82, 0)
	name_l.clip_text = true
	name_l.tooltip_text = "%s\n%s" % [pid, String(spec.get("desc", ""))]
	row.add_child(name_l)
	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(72, 24)
	slider.focus_mode = Control.FOCUS_ALL
	slider.tooltip_text = String(spec.get("desc", ""))
	slider.value_changed.connect(_on_param_slider_changed.bind(pid))
	slider.drag_ended.connect(_on_param_drag_ended)
	row.add_child(slider)
	var val_l := UiKit.make_label("", 12, UiKit.C_GOLD_HI)
	val_l.custom_minimum_size = Vector2(58, 0)
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_l.clip_text = true
	row.add_child(val_l)
	var unlock_b := _small_btn("解除", 44, 24)
	unlock_b.tooltip_text = "单参数解除默认区间：只放宽到该参数的硬区间，仍不能越过硬区间；再点一次恢复默认区间"
	unlock_b.pressed.connect(_on_unlock_pressed.bind(pid))
	row.add_child(unlock_b)
	var lock_b := _small_btn("锁", 32, 24)
	lock_b.toggle_mode = true
	lock_b.tooltip_text = "锁定该参数：换一批时保持当前值不变"
	lock_b.toggled.connect(_on_param_lock_toggled.bind(pid))
	row.add_child(lock_b)
	return {"row": row, "slider": slider, "value": val_l, "unlock": unlock_b, "lock": lock_b, "name": name_l}


# ── 保存列表 ────────────────────────────────────────────────

func _load_saved() -> void:
	_saved_items = []
	if FileAccess.file_exists(SAVED_INDEX_PATH):
		var f := FileAccess.open(SAVED_INDEX_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary and parsed.get("items", []) is Array:
				for it in parsed["items"]:
					if it is Dictionary and it.has("spec") and it["spec"] is Dictionary:
						_saved_items.append({
							"name": String(it.get("name", "未命名人物")),
							"hash": String(it.get("hash", "")),
							"spec": (it["spec"] as Dictionary).duplicate(true),
						})
	_rebuild_saved_list()


func _write_saved() -> bool:
	var dir_abs := CsPaths.abs_path(SAVED_INDEX_PATH.get_base_dir())
	var err := DirAccess.make_dir_recursive_absolute(dir_abs)
	if err != OK and err != ERR_ALREADY_EXISTS:
		return false
	var f := FileAccess.open(SAVED_INDEX_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"version": 1, "items": _saved_items}, "  ", true, true))
	return true


func _rebuild_saved_list() -> void:
	if _saved_box == null:
		return
	for c in _saved_box.get_children():
		_saved_box.remove_child(c)
		c.queue_free()
	if _saved_items.is_empty():
		_saved_hint.visible = true
		return
	_saved_hint.visible = false
	for i in range(_saved_items.size()):
		var it: Dictionary = _saved_items[i]
		var h := String(it.get("hash", ""))
		var b := _small_btn("%s · %s" % [String(it.get("name", "人物")), h.substr(0, 6)], 0, 26)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.tooltip_text = "点一下载入这个已保存人物（完整参数、槽位与锁定/解除状态）"
		b.pressed.connect(_on_saved_pressed.bind(i))
		_saved_box.add_child(b)


# ── 同步界面 ────────────────────────────────────────────────

func _sync_all(rebuild_slots: bool) -> void:
	_syncing_ui = true
	_sync_guard_widgets()
	_sync_param_widgets()
	if rebuild_slots:
		_rebuild_slot_rows()
	else:
		_sync_slot_widgets()
	_sync_preset_buttons()
	_sync_v29_widgets()
	_update_info()
	_update_inspector()
	_sync_action_widgets()
	_sync_legacy_button()
	_syncing_ui = false


func _sync_v29_widgets() -> void:
	if _spec.is_empty():
		return
	var rend: Variant = _spec.get("render", {})
	if rend is Dictionary:
		var sid := String((rend as Dictionary).get("style_preset", "xuanzhi"))
		if StylePreset.is_valid(sid):
			_style_preset = sid
	if _style_opt != null:
		for i in range(_style_opt.item_count):
			if String(_style_opt.get_item_metadata(i)) == _style_preset:
				_style_opt.select(i)
				break
	var sh: Variant = _spec.get("shadow", {})
	if sh is Dictionary:
		_shadow_preview = bool((sh as Dictionary).get("enabled", true)) and String((sh as Dictionary).get("mode", "vector_ellipse")) != "none"
	if _tog_shadow != null:
		_tog_shadow.set_pressed_no_signal(_shadow_preview)
	if _expr_opt != null:
		for i in range(_expr_opt.item_count):
			if String(_expr_opt.get_item_metadata(i)) == _expression_id:
				_expr_opt.select(i)
				break
	if _fps_preset_opt != null:
		for i in range(_fps_preset_opt.item_count):
			if String(_fps_preset_opt.get_item_metadata(i)) == _fps_preset:
				_fps_preset_opt.select(i)
				break


func _sync_guard_widgets() -> void:
	var g := bool(_spec.get("guard_default", true))
	_guard_toggle.set_pressed_no_signal(g)
	var unlocked: Array = _spec.get("unlocked", []) if _spec.get("unlocked", []) is Array else []
	var n := unlocked.size()
	if g:
		_guard_state_label.text = "默认区间：开 · 解除 %d 项。随机和滑杆只落在安全范围；单行点【解除】放宽到硬区间，硬区间永不放开。" % n
		_guard_state_label.add_theme_color_override("font_color", UiKit.C_GREEN)
	else:
		_guard_state_label.text = "默认区间：关 · 仅守硬区间（已解除 %d 项）。硬区间仍不可越过；重新打开会收回未解除项。" % n
		_guard_state_label.add_theme_color_override("font_color", UiKit.C_GOLD_HI)


func _sync_param_widgets() -> void:
	for pid in _param_widgets.keys():
		var w: Dictionary = _param_widgets[pid]
		if not is_instance_valid(w["slider"]):
			continue
		var guarded := CharacterSpec.is_guarded(_spec, String(pid))
		var ps := ParamSchema.get_spec(String(pid))
		var lo := float(ps["soft_min"]) if guarded else float(ps["hard_min"])
		var hi := float(ps["soft_max"]) if guarded else float(ps["hard_max"])
		var step := maxf(0.00001, float(ps.get("step", 0.001)))
		var v := CharacterSpec.get_param(_spec, String(pid), float(ps.get("default", 0.0)))
		var sl: HSlider = w["slider"]
		sl.min_value = lo
		sl.max_value = hi
		sl.step = step
		sl.set_value_no_signal(clampf(v, lo, hi))
		(w["value"] as Label).text = ParamSchema.format_value(String(pid), v)
		var unlocked: Array = _spec.get("unlocked", []) if _spec.get("unlocked", []) is Array else []
		var is_unlocked := String(pid) in unlocked
		var ub: Button = w["unlock"]
		ub.text = "恢复" if is_unlocked else "解除"
		var can_un := CharacterSpec.can_unlock(_spec, String(pid))
		ub.disabled = (not can_un) and (not is_unlocked)
		ub.tooltip_text = "该参数默认区间与硬区间相同，无需解除。" if ub.disabled else ("点一下恢复到默认区间并夹回安全范围" if is_unlocked else "单参数解除默认区间：只放宽到硬区间，仍不可越过硬区间")
		UiKit.apply_btn(ub, false, is_unlocked)
		var lb: Button = w["lock"]
		var locked := CharacterSpec.is_param_locked(_spec, String(pid))
		lb.set_pressed_no_signal(locked)
		lb.text = "已锁" if locked else "锁"
		UiKit.apply_toggle(lb, locked)


func _sync_preset_buttons() -> void:
	var arch := String(_spec.get("archetype", ""))
	for pid in _preset_buttons.keys():
		var b: Button = _preset_buttons[pid]
		UiKit.apply_btn(b, false, String(pid) == arch)


func _sync_dir_buttons() -> void:
	for d in _dir_buttons.keys():
		var b: Button = _dir_buttons[d]
		b.set_pressed_no_signal(String(d) == _current_dir)
		UiKit.apply_toggle(b, String(d) == _current_dir)


func _update_info() -> void:
	if _spec.is_empty():
		return
	var res := Guard.validate(_spec)
	var strict_ok := bool(res["strict_ok"])
	var hard_n: int = (res["hard_errors"] as Array).size()
	var soft_n: int = (res["soft_errors"] as Array).size()
	var warns_n: int = (res["warnings"] as Array).size()
	var seed_v := int(_spec.get("seed", 0))
	var batch_v := int(_spec.get("batch_index", 0))
	var h := CharacterSpec.state_hash(_spec)
	_info_seed.text = "种子 %d · 第 %d 批" % [seed_v, batch_v]
	_info_hash.text = "指纹 %s" % h.substr(0, 12)
	_info_hash.tooltip_text = "完整指纹：" + h
	var g := bool(_spec.get("guard_default", true))
	var unlocked_n: int = (_spec.get("unlocked", []) as Array).size() if _spec.get("unlocked", []) is Array else 0
	_info_guard.text = ("默认区间：开（解除 %d）" % unlocked_n) if g else ("默认区间：关（解除 %d）" % unlocked_n)
	_info_guard.add_theme_color_override("font_color", UiKit.C_GREEN if g else UiKit.C_GOLD_HI)
	if strict_ok:
		_info_validate.text = "校验：通过" + ("（%d 条提示）" % warns_n if warns_n > 0 else "")
		_info_validate.add_theme_color_override("font_color", UiKit.C_GREEN)
	elif hard_n > 0:
		_info_validate.text = "校验：硬区间错误 %d 项" % hard_n
		_info_validate.add_theme_color_override("font_color", UiKit.C_RED)
	else:
		_info_validate.text = "校验：默认区间提示 %d 项" % soft_n
		_info_validate.add_theme_color_override("font_color", UiKit.C_GOLD_HI)
	_info_validate.tooltip_text = Guard.format_result(res)


func _update_inspector() -> void:
	if _json_view == null or _spec.is_empty():
		return
	var res := Guard.validate(_spec)
	var h := CharacterSpec.state_hash(_spec)
	var ood := CharacterSpec.out_of_default(_spec)
	var arch := String(_spec.get("archetype", ""))
	var preset := LibraryData.get_preset(arch)
	var locks: Dictionary = _spec.get("locks", {})
	var lp: Array = locks.get("params", []) if locks.get("params", []) is Array else []
	var ls: Array = locks.get("slots", []) if locks.get("slots", []) is Array else []
	var unlocked: Array = _spec.get("unlocked", []) if _spec.get("unlocked", []) is Array else []
	var lines: Array[String] = [
		"规则集：%s · schema v%d · 母版：%s（%s）" % [ParamSchema.RULESET_VERSION, CharacterSpec.SCHEMA_VERSION, arch, String(preset.get("name", arch))],
		"种子：%d · 第 %d 批 · 色板：%s" % [int(_spec.get("seed", 0)), int(_spec.get("batch_index", 0)), String(_spec.get("palette", ""))],
		"完整指纹：%s" % h,
		"默认区间：%s · 解除：%s" % ["开" if bool(_spec.get("guard_default", true)) else "关", str(unlocked) if not unlocked.is_empty() else "无"],
		"锁定参数（%d）：%s" % [lp.size(), ", ".join(lp) if not lp.is_empty() else "无"],
		"锁定槽位（%d）：%s" % [ls.size(), ", ".join(ls) if not ls.is_empty() else "无"],
		"出界参数（超出默认区间，但在硬区间内）：%s" % (str(ood) if not ood.is_empty() else "无"),
		"导出目录：%s" % (CsPaths.PAPERDOLL_EXPORTS_DIR + "/<角色>/"),
		"动作导出：%s" % (CsPaths.PAPERDOLL_EXPORTS_DIR + "/<角色>/animation/<动作>/（4 向 × 6 帧 @8fps + 精灵表 + SpriteFrames .tres + 预览 .tscn + frames_meta.json）"),
	]
	_inspector_meta.text = "\n".join(lines)
	_full_validate_label.text = Guard.format_result(res)
	_full_validate_label.add_theme_color_override("font_color", UiKit.C_GREEN if bool(res["strict_ok"]) else UiKit.C_RED)
	_json_view.text = CharacterSpec.to_json(_spec)


# ── 预览 ────────────────────────────────────────────────────

func _cur_frames() -> int:
	return int(PoseLibrary.resolve_timing("", {"preset": _fps_preset})["frames"])


func _cur_fps() -> int:
	return int(PoseLibrary.resolve_timing("", {"preset": _fps_preset})["fps"])


func _visual_options(extra: Dictionary = {}) -> Dictionary:
	var o: Dictionary = extra.duplicate(true)
	if _style_preset != "" and _style_preset != "xuanzhi":
		o["style_preset"] = _style_preset
	if _expression_id != "" and _expression_id != "neutral":
		o["expression"] = _expression_id
	return o


func _maybe_composite_shadow(img: Image, dir: String, action_id: String = "", frame: int = 0, frames: int = 6) -> Image:
	if img == null or img.is_empty() or not _shadow_preview:
		return img
	var sh: Image = ShadowRenderer.render_shadow(_spec, dir, {"scale": 1, "action": action_id, "frame": frame, "frames": frames})
	return ShadowRenderer.composite(img, sh)


func _render_one(dir: String) -> Texture2D:
	if _spec.is_empty():
		return null
	var img: Image = CharacterRenderer.render(_spec, dir, _visual_options({"scale": 1, "supersample": 2}))
	if img == null or img.is_empty():
		return null
	img = _maybe_composite_shadow(img, dir, "", 0, 6)
	var tex := ImageTexture.create_from_image(img)
	_preview_tex[dir] = tex
	return tex


func refresh_all_previews() -> void:
	if _preview == null:
		return
	for d in DIRS:
		_render_one(d)
	if _preview_timer != null:
		_preview_timer.stop()
	_pending_preview = false
	_preview.set_images(_preview_tex.duplicate())
	_sync_dir_buttons()
	if _action_id == "":
		_anim_tex.clear()
		_preview.clear_animation_frames()
		_preview.set_character(_spec)
		_preview.set_direction(_current_dir)
		_sync_action_widgets()
		return
	# 动作模式：每个方向先备好第 0 帧给缩略图，当前方向备齐全部帧供播放/逐帧
	var fc := _cur_frames()
	var fps := _cur_fps()
	_anim_tex.clear()
	for d2 in DIRS:
		_anim_tex[d2] = [_render_action_frame(d2, _action_id, 0)]
	_ensure_action_dir(_current_dir)
	_frame_index = clampi(_frame_index, 0, fc - 1)
	_preview.set_animation_frames(_anim_tex, _action_id, PoseLibrary.action_label(_action_id), fps, _frame_index, fc)
	_preview.set_character(_spec, PoseLibrary.pose_at(_action_id, _frame_index, _current_dir, fc))
	_preview.set_direction(_current_dir)
	_sync_action_widgets()


func _render_action_frame(dir: String, action: String, frame: int) -> Texture2D:
	if _spec.is_empty():
		return null
	var fc := _cur_frames()
	var img: Image = CharacterRenderer.render(_spec, dir, _visual_options({"scale": 1, "supersample": 2, "action": action, "frame": frame, "frames": fc}))
	if img == null or img.is_empty():
		return null
	img = _maybe_composite_shadow(img, dir, action, frame, fc)
	return ImageTexture.create_from_image(img)


func _ensure_action_dir(dir: String) -> void:
	## 保证该方向全部帧都已生成（首次切到该方向或首次播放时补齐）
	if _action_id == "" or _spec.is_empty():
		return
	var arr: Array = _anim_tex.get(dir, [])
	var fc := _cur_frames()
	for i in range(arr.size(), fc):
		arr.append(_render_action_frame(dir, _action_id, i))
	_anim_tex[dir] = arr


func _sync_action_widgets() -> void:
	## 同步动作下拉/播放按钮/帧号标签的显示
	if _action_opt != null:
		var want_idx := 0
		if _action_id != "":
			var ids: Array = PoseLibrary.action_ids()
			var k := ids.find(_action_id)
			want_idx = k + 1 if k >= 0 else 0
		if _action_opt.selected != want_idx:
			_action_opt.select(want_idx)
	if _btn_play != null:
		_btn_play.text = "⏸ 暂停" if _playing else "▶ 播放"
	if _lbl_frame != null:
		if _action_id == "":
			_lbl_frame.text = "静态"
			_lbl_frame.add_theme_color_override("font_color", UiKit.C_MUTED)
		else:
			_lbl_frame.text = "%d/%d · %dfps" % [_frame_index + 1, _cur_frames(), _cur_fps()]
			_lbl_frame.add_theme_color_override("font_color", UiKit.C_GOLD_HI)
	if _btn_frame_prev != null:
		_btn_frame_prev.disabled = _action_id == ""
	if _btn_frame_next != null:
		_btn_frame_next.disabled = _action_id == ""


func _ensure_play_timer() -> void:
	if _play_timer != null:
		return
	_play_timer = Timer.new()
	_play_timer.one_shot = false
	_play_timer.wait_time = 1.0 / float(_cur_fps())
	_play_timer.timeout.connect(_on_play_tick)
	add_child(_play_timer)


func _on_style_changed(index: int) -> void:
	if _style_opt == null:
		return
	var sid := String(_style_opt.get_item_metadata(index))
	if not StylePreset.is_valid(sid):
		sid = "xuanzhi"
	_style_preset = sid
	if not _spec.is_empty():
		CharacterSpec.set_render(_spec, {"style_preset": sid})
	refresh_all_previews()
	_set_status("画面风格：%s。%s" % [String(StylePreset.get_preset(sid).get("label", sid)), String(StylePreset.get_preset(sid).get("desc", ""))], false)


func _on_expression_changed(index: int) -> void:
	if _expr_opt == null:
		return
	var eid := String(_expr_opt.get_item_metadata(index))
	if ExpressionLibrary.get_expression(eid).is_empty():
		eid = "neutral"
	_expression_id = eid
	refresh_all_previews()
	_set_status("2D 表情：%s（仅预览/导出时临时套用，不覆盖你的参数设定）" % ExpressionLibrary.label(eid), false)


func _on_shadow_toggled(on: bool) -> void:
	_shadow_preview = on
	if not _spec.is_empty():
		CharacterSpec.set_shadow(_spec, {"enabled": on})
	refresh_all_previews()
	_set_status("影子预览与导出：%s（独立软椭圆影子层，不烘进角色身体）" % ("开启" if on else "关闭"), false)


func _on_fps_preset_changed(index: int) -> void:
	if _fps_preset_opt == null:
		return
	var pid := String(_fps_preset_opt.get_item_metadata(index))
	if not PoseLibrary.FRAME_PRESETS.has(pid):
		pid = "classic_8"
	_stop_playing()
	_fps_preset = pid
	_frame_index = 0
	if not _spec.is_empty():
		var timing := PoseLibrary.resolve_timing("", {"preset": pid})
		CharacterSpec.set_export(_spec, {"fps_preset": pid, "fps": int(timing["fps"]), "frames": int(timing["frames"])})
	refresh_all_previews()
	var pp: Dictionary = PoseLibrary.FRAME_PRESETS[pid]
	_set_status("帧率预设：%s（%d 帧 @%dfps，约 %.2f 秒循环）；导出时单页超 8192 会自动拆多页图集" % [
		String(pp["label"]), int(pp["frames"]), int(pp["fps"]), float(pp["frames"]) / float(maxi(int(pp["fps"]), 1))
	], false)


func _on_export_ext_changed(index: int) -> void:
	if _export_ext_opt == null:
		return
	_export_ext_scale = int(_export_ext_opt.get_item_id(index))
	_set_status("导出倍率：%s（在 1–4× 选项之上启用超大档）" % (("基础 1–4×" if _export_ext_scale == 0 else "%d×" % _export_ext_scale)), false)


func _on_export_ss_changed(index: int) -> void:
	if _export_ss_opt == null:
		return
	_export_ss = clampi(int(_export_ss_opt.get_item_id(index)), 1, 3)
	_set_status("导出超采样：SS%d（越高边缘越平滑，导出耗时略增）" % _export_ss, false)


func _on_action_selected_index(index: int) -> void:
	var aid := ""
	if index > 0:
		aid = String(_action_opt.get_item_metadata(index))
	set_action(aid)


func set_action(action_id: String) -> void:
	## 公共入口："" = 静态四向；否则切到指定动作并暂停在第 0 帧（测试/外部调用同样可用）
	if action_id != "" and PoseLibrary.get_action(action_id).is_empty():
		return
	_stop_playing()
	_action_id = action_id
	_frame_index = 0
	if _action_id != "":
		_last_action_id = _action_id
	if _preview_tex.is_empty() or _pending_preview:
		refresh_all_previews()
	else:
		refresh_action_preview_only()
	if action_id == "":
		_set_status("已切回静态四向预览", false)
	else:
		var a := PoseLibrary.get_action(action_id)
		_set_status("动作预览：%s（%d 向 × %d 帧 @%dfps）——%s。点中央大图或 ‹ › 逐帧，点【▶ 播放】循环播放" % [
			String(a.get("label", action_id)), 4, _cur_frames(), _cur_fps(), String(a.get("desc", ""))
		], false)


func refresh_action_preview_only() -> void:
	## 只重算动作帧，不重画静态四向（切动作/逐帧时更快）
	if _preview == null:
		return
	_sync_dir_buttons()
	if _action_id == "":
		_anim_tex.clear()
		_preview.clear_animation_frames()
		_preview.set_character(_spec)
		_preview.set_direction(_current_dir)
		_sync_action_widgets()
		return
	# 切动作/换动作重算：清掉旧动作缓存，四向各备第 0 帧，当前方向备齐全部帧
	var fc := _cur_frames()
	var fps := _cur_fps()
	_anim_tex.clear()
	for d2 in DIRS:
		_anim_tex[d2] = [_render_action_frame(d2, _action_id, 0)]
	_ensure_action_dir(_current_dir)
	_frame_index = clampi(_frame_index, 0, fc - 1)
	_preview.set_animation_frames(_anim_tex, _action_id, PoseLibrary.action_label(_action_id), fps, _frame_index, fc)
	_preview.set_character(_spec, PoseLibrary.pose_at(_action_id, _frame_index, _current_dir, fc))
	_preview.set_direction(_current_dir)
	_sync_action_widgets()


func _on_play_pressed() -> void:
	if _action_id == "":
		# 静态模式下点播放：直接切到普通行走并开始播放
		set_action("walk")
		_start_playing()
		return
	if _playing:
		_stop_playing()
	else:
		_start_playing()


func _start_playing() -> void:
	if _action_id == "":
		return
	_ensure_play_timer()
	_ensure_action_dir(_current_dir)
	_playing = true
	_play_timer.wait_time = 1.0 / float(_cur_fps())
	_play_timer.start()
	_sync_action_widgets()


func _stop_playing() -> void:
	_playing = false
	if _play_timer != null:
		_play_timer.stop()
	if _btn_play != null:
		_btn_play.text = "▶ 播放"


func _on_play_tick() -> void:
	if _action_id == "" or _preview == null:
		return
	_ensure_action_dir(_current_dir)
	_frame_index = (_frame_index + 1) % _cur_frames()
	_apply_current_frame()


func _step_frame(delta: int) -> void:
	if _action_id == "" or _preview == null:
		return
	if _playing:
		_stop_playing()
	_ensure_action_dir(_current_dir)
	_frame_index = posmod(_frame_index + delta, _cur_frames())
	_apply_current_frame()


func _on_preview_frame_advance_requested(_dir: String) -> void:
	_step_frame(1)


func _apply_current_frame() -> void:
	var fc := _cur_frames()
	var fps := _cur_fps()
	_preview.set_frame(_frame_index)
	_preview.set_animation_frames(_anim_tex, _action_id, PoseLibrary.action_label(_action_id), fps, _frame_index, fc)
	_preview.set_character(_spec, PoseLibrary.pose_at(_action_id, _frame_index, _current_dir, fc))
	_sync_action_widgets()


func get_current_action() -> String:
	return _action_id


func get_current_frame() -> int:
	return _frame_index


func is_playing() -> bool:
	return _playing


func get_animation_textures() -> Dictionary:
	return _anim_tex


func export_current_action(options: Dictionary = {}) -> Dictionary:
	## 把当前动作导出为 4 向 × 6 帧全套文件；静态模式下默认导出普通行走
	## options 透传 AnimationExporter.export_action（scale 1..4、supersample 1..3、base_dir）
	var aid := _action_id if _action_id != "" else _last_action_id
	if _spec.is_empty():
		return {"ok": false, "error": "当前没有人物", "dir": "", "files": []}
	var r: Dictionary = AnimationExporter.export_action(_spec, aid, options)
	if bool(r.get("ok", false)):
		_last_action_export_dir = String(r.get("dir", ""))
	return r


func export_all_actions(options: Dictionary = {}) -> Dictionary:
	## 一次导出全部 7 套动作；options 透传 AnimationExporter.export_all_actions
	if _spec.is_empty():
		return {"ok": false, "error": "当前没有人物", "done": [], "failed": [], "base_dir": ""}
	var r: Dictionary = AnimationExporter.export_all_actions(_spec, options)
	if bool(r.get("ok", false)):
		_last_action_export_dir = String(r.get("base_dir", ""))
	return r


func _export_scale_value() -> int:
	if _export_ext_scale in [5, 6]:
		return _export_ext_scale
	if _export_scale_opt == null:
		return 1
	return clampi(_export_scale_opt.get_selected_id(), 1, 4)


func get_export_scale() -> int:
	return _export_scale_value()


func get_export_base_dir() -> String:
	if _export_dir_edit == null:
		return CsPaths.PAPERDOLL_EXPORTS_DIR
	var d := _export_dir_edit.text.strip_edges()
	if d == "":
		return CsPaths.PAPERDOLL_EXPORTS_DIR
	while d.ends_with("/") and d.length() > "res://".length():
		d = d.substr(0, d.length() - 1)
	return d


func _validated_export_options() -> Dictionary:
	## UI 导出前校验目录：必须是 res:// 开头且不含 ..，保证 .tres/.tscn 里的引用路径合法
	var d := get_export_base_dir()
	if not d.begins_with("res://") or d.find("..") >= 0:
		_set_status("导出目录请用 res:// 开头且不要包含 ..（例如 res://assets/art/paperdoll）", true)
		return {}
	var char_dir := d.path_join(AnimationExporter.character_export_dir(_spec).get_file())
	return {
		"scale": _export_scale_value(), "supersample": _export_ss, "base_dir": char_dir,
		"preset": _fps_preset, "shadow": _shadow_preview and _shadow_export,
		"style_preset": _style_preset, "expression": _expression_id,
	}


func _on_export_action_pressed() -> void:
	var aid := _action_id if _action_id != "" else _last_action_id
	var opts := _validated_export_options()
	if opts.is_empty():
		return
	var r := export_current_action(opts)
	var meta_raw: Variant = r.get("meta", {})
	var meta: Dictionary = meta_raw if meta_raw is Dictionary else {}
	if bool(r.get("ok", false)):
		var cell_raw: Variant = meta.get("cell", [192, 288])
		var cell: Array = cell_raw if (cell_raw is Array and (cell_raw as Array).size() >= 2) else [192, 288]
		_set_status("已导出动作帧「%s」：%s（%d× 单格 %s × %s，4 向 × %d 帧 @%dfps + 精灵表 + %s.tres + 预览场景 .tscn + frames_meta.json%s）" % [
			PoseLibrary.action_label(aid), String(r.get("dir", "")),
			int(meta.get("scale", _export_scale_value())), str(cell[0]), str(cell[1]),
			int(meta.get("frames", 6)), int(meta.get("fps", 8)), aid,
			(" + 独立影子层" if (meta.get("shadow", {}) is Dictionary and bool((meta.get("shadow", {}) as Dictionary).get("enabled", false))) else "")
		], false)
	else:
		_set_status("导出动作帧失败：%s" % String(r.get("error", "")), true)


func _on_export_all_pressed() -> void:
	var opts := _validated_export_options()
	if opts.is_empty():
		return
	var r := export_all_actions(opts)
	var done: Array = r.get("done", []) if r.get("done", []) is Array else []
	var failed: Array = r.get("failed", []) if r.get("failed", []) is Array else []
	if bool(r.get("ok", false)):
		var total_files := 0
		for it in done:
			if it is Dictionary:
				total_files += int((it as Dictionary).get("files", 0))
		_set_status("已导出全部 %d 个动作到 %s（%d×，%d 帧 @%dfps，共 %d 个文件；每个动作含 4 向逐帧 + 精灵表 + .tres + .tscn + frames_meta.json%s）" % [
			done.size(), String(r.get("base_dir", "")), _export_scale_value(), _cur_frames(), _cur_fps(), total_files,
			(" + 独立影子层" if (_shadow_preview and _shadow_export) else "")
		], false)
	else:
		var msg := "导出全部动作未完成：成功 %d 个，失败 %d 个" % [done.size(), failed.size()]
		if not failed.is_empty() and failed[0] is Dictionary:
			msg += "；首个失败：%s（%s）" % [String((failed[0] as Dictionary).get("action", "")), String((failed[0] as Dictionary).get("error", ""))]
		_set_status(msg, true)


func get_last_action_export_dir() -> String:
	return _last_action_export_dir


func get_preview_textures() -> Dictionary:
	return _preview_tex.duplicate()


func _on_preview_direction_selected(dir: String) -> void:
	set_direction(dir)


func _on_dir_button_pressed(dir: String) -> void:
	set_direction(dir)


func set_direction(dir: String) -> void:
	if not (dir in DIRS):
		return
	_current_dir = dir
	if _pending_preview:
		refresh_all_previews()
		return
	if _action_id != "":
		# 动作模式：切方向后该方向立即补齐 6 帧；播放状态保持
		if _preview_tex.is_empty():
			for d in DIRS:
				_render_one(d)
			_preview.set_images(_preview_tex.duplicate())
		_ensure_action_dir(dir)
		_apply_current_frame()
		_preview.set_direction(dir)
		_sync_dir_buttons()
		return
	if not _preview_tex.has(dir) or _preview_tex[dir] == null:
		_render_one(dir)
		_preview.set_images(_preview_tex.duplicate())
		_preview.set_character(_spec)
	_preview.set_direction(dir)
	_sync_dir_buttons()


func _on_overlay_toggled(which: String, on: bool, btn: Button) -> void:
	if _preview == null:
		return
	_preview.set_overlay(which, on)
	UiKit.apply_toggle(btn, on)


func _ensure_preview_timer() -> void:
	if _preview_timer != null:
		return
	_preview_timer = Timer.new()
	_preview_timer.one_shot = true
	_preview_timer.wait_time = 0.18
	_preview_timer.timeout.connect(_on_preview_timer_timeout)
	add_child(_preview_timer)


func _on_preview_timer_timeout() -> void:
	if _pending_preview:
		refresh_all_previews()


func _mark_preview_pending() -> void:
	_pending_preview = true
	_ensure_preview_timer()
	_preview_timer.start()


# ── 顶部操作 ────────────────────────────────────────────────

func _next_ui_seed() -> int:
	var s := int(Time.get_unix_time_from_system() * 1000.0) & 0x7fffffff
	if s <= 0:
		s = 1
	return s


func new_random(seed_value: int = 0) -> Dictionary:
	var s := seed_value if seed_value > 0 else _next_ui_seed()
	var cand := CharacterFactory.make_random_spec(s, "random", 0, {}, false)
	if cand.is_empty():
		_set_status("随机生成失败：没有拿到可用角色", true)
		return _spec
	_spec = cand
	_seed_edit.text = str(int(_spec.get("seed", s)))
	_apply_loaded_spec(true)
	var arch := String(_spec.get("archetype", ""))
	var pname := String(LibraryData.get_preset(arch).get("name", arch))
	_set_status("随机一个人：母版「%s」· 种子 %d（尝试 %d 次）· 默认区间已校验" % [pname, int(_spec.get("seed", s)), CharacterFactory.last_attempts], false)
	return _spec


func _on_random_pressed() -> void:
	new_random(0)


func change_batch() -> Dictionary:
	if _spec.is_empty():
		return _spec
	var cand := CharacterFactory.change_batch(_spec)
	if cand.is_empty():
		_set_status("换一批失败：没有拿到可用角色", true)
		return _spec
	_spec = cand
	_seed_edit.text = str(int(_spec.get("seed", 0)))
	_apply_loaded_spec(false)
	_set_status("换一批：母版「%s」· 种子 %d · 第 %d 批；锁定的参数/槽位保持不变，其余已重抽" % [String(LibraryData.get_preset(String(_spec.get("archetype", ""))).get("name", "")), int(_spec.get("seed", 0)), int(_spec.get("batch_index", 0))], false)
	return _spec


func _on_batch_pressed() -> void:
	change_batch()


func _on_seed_apply_pressed() -> void:
	var txt := _seed_edit.text.strip_edges()
	if not txt.is_valid_int() or int(txt) <= 0:
		_set_status("种子要填正整数，例如 20261220", true)
		return
	var s := int(txt)
	var arch := String(_spec.get("archetype", "clean_youth"))
	var cand := CharacterFactory.make_random_spec(s, arch, 0, {}, false)
	if cand.is_empty():
		_set_status("按种子生成失败", true)
		return
	_spec = cand
	_seed_edit.text = str(s)
	_apply_loaded_spec(false)
	_set_status("已按种子 %d 生成：母版「%s」· 同种子同母版会得到同一结果" % [s, String(LibraryData.get_preset(arch).get("name", arch))], false)


func load_preset(preset_id: String, keep_locks: bool = true) -> Dictionary:
	if LibraryData.get_preset(preset_id).is_empty():
		_set_status("找不到母版：%s" % preset_id, true)
		return _spec
	var before_locks: Dictionary = _spec.get("locks", {"params": [], "slots": []}).duplicate(true)
	var cand := CharacterSpec.set_archetype(_spec, preset_id)
	if not keep_locks:
		cand["locks"] = {"params": [], "slots": []}
		cand = CharacterSpec.normalize(cand)
	_spec = cand
	_apply_loaded_spec(true)
	var pname := String(LibraryData.get_preset(preset_id).get("name", preset_id))
	_set_status("已切到母版「%s」：回到该母版默认长相；锁定项保留（%d 参数 / %d 槽位）" % [pname, (before_locks.get("params", []) as Array).size(), (before_locks.get("slots", []) as Array).size()], false)
	return _spec


func _on_preset_pressed(preset_id: String) -> void:
	load_preset(preset_id, true)


func _apply_loaded_spec(rebuild_slots: bool) -> void:
	_sync_all(rebuild_slots)
	refresh_all_previews()


func _on_save_pressed() -> void:
	save_current()


func save_current() -> bool:
	var res := Guard.validate(_spec)
	if not bool(res["strict_ok"]):
		_set_status("保存失败：当前角色未通过校验——%s" % Guard.first_error(res), true)
		return false
	var out := CharacterSpec.export_dict(_spec)
	var h := String(out.get("hash", ""))
	var arch := String(out.get("archetype", ""))
	var pname := String(LibraryData.get_preset(arch).get("name", arch))
	var nm := "%s #%s" % [pname, h.substr(0, 6)]
	var replaced := false
	for i in range(_saved_items.size()):
		if String(_saved_items[i].get("hash", "")) == h:
			_saved_items[i] = {"name": nm, "hash": h, "spec": out}
			replaced = true
			break
	if not replaced:
		_saved_items.append({"name": nm, "hash": h, "spec": out})
	if not _write_saved():
		_set_status("保存失败：写不进 %s" % SAVED_INDEX_PATH, true)
		return false
	_rebuild_saved_list()
	_set_status("已保存「%s」到左侧列表%s" % [nm, "（覆盖同指纹旧档）" if replaced else ""], false)
	return true


func _on_saved_pressed(index: int) -> void:
	load_saved_index(index)


func load_saved_index(index: int) -> Dictionary:
	if index < 0 or index >= _saved_items.size():
		_set_status("已保存列表里没有第 %d 项" % (index + 1), true)
		return _spec
	var it: Dictionary = _saved_items[index]
	var loaded := CharacterSpec.from_json(JSON.stringify(it.get("spec", {})))
	if loaded.is_empty():
		_set_status("载入失败：保存的档案损坏", true)
		return _spec
	var legacy := _is_legacy_r1_spec(loaded)
	_spec = loaded
	_seed_edit.text = str(int(_spec.get("seed", 1)))
	_apply_loaded_spec(true)
	if legacy:
		_set_status("已载入 R1 旧存档「%s」（只读兼容）：参数/槽位/锁定完整保留，外观按 R2 新人体公式重绘；可点左侧【迁移当前 R1 旧档为 R2】再【保存当前】另存为新档" % String(it.get("name", "人物")), false)
	else:
		_set_status("已载入已保存人物「%s」" % String(it.get("name", "人物")), false)
	return _spec


func _is_legacy_r1_spec(spec: Dictionary) -> bool:
	## R2：新存档有 formula_gen=2；R1 旧存档没有这个字段（ruleset_version 仍是 pd-r1-1.0.0，所以按 formula_gen 识别）
	return not spec.is_empty() and int(spec.get("formula_gen", 1)) < CharacterSpec.FORMULA_GEN


func _sync_legacy_button() -> void:
	if _btn_migrate != null:
		_btn_migrate.visible = not _spec.is_empty() and _is_legacy_r1_spec(_spec)


func migrate_current_from_r1() -> bool:
	## 把当前载入的 R1 旧档升级为 R2 规则集（不改旧存档文件；用户点【保存当前】后才落盘为新条目）
	if _spec.is_empty() or not _is_legacy_r1_spec(_spec):
		return false
	_spec["formula_gen"] = CharacterSpec.FORMULA_GEN
	_sync_all(false)
	refresh_all_previews()
	_set_status("已迁移为 R2 新档（参数/槽位保留，外观按 R2 新公式显示）；点【保存当前】即可存为新档", false)
	return true


func _on_migrate_pressed() -> void:
	migrate_current_from_r1()


func _on_export_pressed() -> void:
	var dir := export_static_preview()
	if dir != "":
		_set_status("已导出静态预览：%s（4 张 384×576 PNG + preview.png + character_spec.json；动画帧请点【导出动作帧】）" % dir, false)


func export_static_preview() -> String:
	if _spec.is_empty():
		return ""
	var res := Guard.validate(_spec)
	if not bool(res["strict_ok"]):
		_set_status("导出失败：当前角色未通过校验——%s" % Guard.first_error(res), true)
		return ""
	var h := CharacterSpec.state_hash(_spec)
	var arch := String(_spec.get("archetype", "character"))
	var folder := "pd_%s_%s" % [arch, h.substr(0, 8)]
	var dir := CsPaths.PAPERDOLL_EXPORTS_DIR.path_join(folder)
	var dir_abs := CsPaths.abs_path(dir)
	var err := DirAccess.make_dir_recursive_absolute(dir_abs)
	if err != OK and err != ERR_ALREADY_EXISTS:
		_set_status("导出失败：建不了目录 %s" % dir, true)
		return ""
	var imgs := {}
	var want_shadow_layer: bool = _shadow_preview and _shadow_export
	if want_shadow_layer:
		DirAccess.make_dir_recursive_absolute(dir_abs.path_join("shadow"))
	for d in DIRS:
		# 静态导出与界面预览共用当前风格/表情（默认 xuanzhi/neutral 时输出逐像素不变）
		var img: Image = CharacterRenderer.render(_spec, d, _visual_options({"scale": 2, "supersample": 2}))
		if img == null or img.is_empty():
			_set_status("导出失败：%s 方向渲染为空" % d, true)
			return ""
		imgs[d] = img
		var e := img.save_png(dir_abs.path_join("%s.png" % d))
		if e != OK:
			_set_status("导出失败：写不进 %s.png（错误码 %d）" % [d, e], true)
			return ""
		if want_shadow_layer:
			var sh: Image = ShadowRenderer.render_shadow(_spec, d, {"scale": 2, "action": "", "frame": 0, "frames": 6})
			if sh != null and not sh.is_empty():
				sh.save_png(dir_abs.path_join("shadow/%s.png" % d))
	# 2×2 预览拼图
	var cw: int = (imgs["down"] as Image).get_width()
	var ch: int = (imgs["down"] as Image).get_height()
	var contact := Image.create(cw * 2, ch * 2, false, Image.FORMAT_RGBA8)
	contact.fill(Color("#efe6d2"))
	var order := ["down", "up", "left", "right"]
	var slots := [Vector2i(0, 0), Vector2i(cw, 0), Vector2i(0, ch), Vector2i(cw, ch)]
	for i in range(4):
		var src_img: Image = imgs[order[i]]
		# 四向 PNG 是透明底立绘；用 blend_rect 叠到宣纸底上（blit_rect 会把透明像素连底一起盖掉）
		contact.blend_rect(src_img, Rect2i(Vector2i.ZERO, Vector2i(cw, ch)), slots[i])
	var e2 := contact.save_png(dir_abs.path_join("preview.png"))
	if e2 != OK:
		_set_status("导出失败：写不进 preview.png（错误码 %d）" % e2, true)
		return ""
	var fj := FileAccess.open(dir_abs.path_join("character_spec.json"), FileAccess.WRITE)
	if fj == null:
		_set_status("导出失败：写不进 character_spec.json", true)
		return ""
	fj.store_string(CharacterSpec.to_json(_spec))
	fj.close()
	var fn := FileAccess.open(dir_abs.path_join("preview_notes.txt"), FileAccess.WRITE)
	if fn != null:
		fn.store_string("随机人物工坊 R2.9.1 静态预览（不含动画帧；身体图不含影子图，独立影子层按“导影”开关输出）\n母版：%s\n种子：%d · 第 %d 批\n指纹：%s\n文件：down/up/left/right.png（384×576，透明底）、preview.png（2×2，宣纸底）、character_spec.json%s\n风格：%s · 表情：%s\n默认区间：%s · 解除：%s\n" % [arch, int(_spec.get("seed", 0)), int(_spec.get("batch_index", 0)), h, ("、shadow/<方向>.png" if want_shadow_layer else ""), _style_preset, _expression_id, "开" if bool(_spec.get("guard_default", true)) else "关", str(_spec.get("unlocked", []))])
		fn.close()
	_last_export_dir = dir
	return dir


func get_last_export_dir() -> String:
	return _last_export_dir


# ── 默认区间 / 参数 ─────────────────────────────────────────

func _on_guard_toggled(on: bool) -> void:
	if _syncing_ui or _spec.is_empty():
		return
	var before := _spec.duplicate(true)
	CharacterSpec.set_guard_default(_spec, on)
	if not _valid_after_edit(before, _spec):
		_spec = before
		_sync_all(false)
		_set_status("默认区间开关未生效：改动会破坏交叉规则——%s" % Guard.first_error(Guard.validate(_spec)), true)
		return
	_sync_all(false)
	refresh_all_previews()
	if on:
		_set_status("默认区间已打开：未解除的参数已收回安全范围（已解除项保持硬区间内）", false)
	else:
		_set_status("默认区间已关闭：参数可拉到硬区间上限，但硬区间仍不可越过；【全部恢复默认】可一键收回", false)


func _on_restore_all_pressed() -> void:
	if _spec.is_empty():
		return
	CharacterSpec.restore_all_defaults(_spec)
	_sync_all(false)
	refresh_all_previews()
	_set_status("已全部恢复默认：默认区间打开、解除清空、所有参数夹回安全范围", false)


func _valid_after_edit(before: Dictionary, after: Dictionary) -> bool:
	if not Guard.hard_ok(after):
		return false
	var was_strict := Guard.strict_ok(before)
	if was_strict and not Guard.strict_ok(after):
		return false
	return true


func _on_param_slider_changed(value: float, pid: String) -> void:
	if _syncing_ui or _spec.is_empty():
		return
	var before := _spec.duplicate(true)
	CharacterSpec.set_param(_spec, pid, value)
	var res := Guard.validate(_spec)
	var ok := bool(res["strict_ok"]) if bool(_spec.get("guard_default", true)) else bool(res["ok"])
	if Guard.strict_ok(before) and not Guard.strict_ok(_spec):
		ok = false
	if not Guard.hard_ok(_spec):
		ok = false
	if not ok:
		_spec = before
		_sync_all(false)
		_set_status("这个值不能调：%s；已回到原值" % Guard.first_error(res), true)
		return
	if _param_widgets.has(pid):
		var w: Dictionary = _param_widgets[pid]
		var v := CharacterSpec.get_param(_spec, pid, value)
		(w["value"] as Label).text = ParamSchema.format_value(pid, v)
	_update_info()
	_update_inspector()
	# 先只重画当前方向，其余方向/整段动作 0.18 秒后刷新（拖动滑杆时不卡）
	if _action_id != "" and _preview != null:
		# 动作模式：立即重算当前方向当前帧并保留当前姿态，避免拖动期间画面停在旧帧、骨架先跳回静态
		_ensure_action_dir(_current_dir)
		var arr_raw: Variant = _anim_tex.get(_current_dir, [])
		if arr_raw is Array:
			var arr: Array = arr_raw
			if _frame_index >= 0 and _frame_index < arr.size():
				arr[_frame_index] = _render_action_frame(_current_dir, _action_id, _frame_index)
			_anim_tex[_current_dir] = arr
		_preview.set_animation_frames(_anim_tex, _action_id, PoseLibrary.action_label(_action_id), PoseLibrary.FPS, _frame_index, PoseLibrary.FRAME_COUNT)
		_preview.set_character(_spec, PoseLibrary.pose(_action_id, _frame_index, _current_dir))
		_preview.set_direction(_current_dir)
	else:
		_render_one(_current_dir)
		_preview.set_images(_preview_tex.duplicate())
		_preview.set_character(_spec)
		_preview.set_direction(_current_dir)
	_mark_preview_pending()


func _on_param_drag_ended(_changed: bool) -> void:
	if _spec.is_empty():
		return
	refresh_all_previews()


func _on_unlock_pressed(pid: String) -> void:
	if _spec.is_empty():
		return
	var before := _spec.duplicate(true)
	var unlocked: Array = _spec.get("unlocked", []) if _spec.get("unlocked", []) is Array else []
	var was_unlocked := pid in unlocked
	if was_unlocked:
		CharacterSpec.restore_param(_spec, pid)
	else:
		CharacterSpec.unlock_param(_spec, pid)
	var res := Guard.validate(_spec)
	if not bool(res["ok"]):
		_spec = before
		_sync_all(false)
		_set_status("解除/恢复未生效：%s" % Guard.first_error(res), true)
		return
	_sync_all(false)
	refresh_all_previews()
	var label := String(ParamSchema.get_spec(pid).get("label", pid))
	if was_unlocked:
		_set_status("「%s」已恢复默认区间：滑杆范围收回，数值夹回安全范围" % label, false)
	else:
		_set_status("「%s」已解除默认区间：滑杆范围放宽到硬区间，硬区间上限仍不可越过；导出会记录到 unlocked/out_of_default" % label, false)


func _on_param_lock_toggled(on: bool, pid: String) -> void:
	if _syncing_ui or _spec.is_empty():
		return
	CharacterSpec.set_param_lock(_spec, pid, on)
	_sync_all(false)
	_update_inspector()


func _on_slot_lock_toggled(on: bool, slot: String) -> void:
	if _syncing_ui or _spec.is_empty():
		return
	CharacterSpec.set_slot_lock(_spec, slot, on)
	_sync_all(false)
	_set_status("%s槽位已%s（换一批时保持不变）" % [PartLibrary.slot_label(slot), "锁定" if on else "解锁"], false)


# ── 部件槽位 ────────────────────────────────────────────────

func _rebuild_slot_rows() -> void:
	for g in SLOT_GROUPS:
		var gd: Dictionary = g
		var body: VBoxContainer = _slot_group_bodies.get(String(gd["key"]), null) as VBoxContainer
		if body == null:
			continue
		for c in body.get_children():
			body.remove_child(c)
			c.queue_free()
		for def in gd["slots"]:
			var pair: Array = def
			var row := _make_slot_row(String(pair[0]), String(pair[1]))
			body.add_child(row)
	_sync_slot_widgets()


func _make_slot_row(slot: String, label_text: String) -> Control:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 4)
	var lbl := UiKit.make_label(label_text, 12, UiKit.C_TEXT)
	lbl.custom_minimum_size = Vector2(76, 0)
	lbl.clip_text = true
	lbl.tooltip_text = "槽位 id：%s" % slot
	row.add_child(lbl)
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.custom_minimum_size = Vector2(170, 26)
	ob.fit_to_longest_item = false
	ob.clip_text = true
	ob.focus_mode = Control.FOCUS_ALL
	ob.add_theme_font_size_override("font_size", 12)
	UiKit.apply_btn(ob, false)
	ob.item_selected.connect(_on_slot_option_selected.bind(slot))
	row.add_child(ob)
	var lb := _small_btn("锁", 34, 26)
	lb.toggle_mode = true
	lb.tooltip_text = "锁定该槽位：换一批时保持不变"
	lb.toggled.connect(_on_slot_lock_toggled.bind(slot))
	row.add_child(lb)
	_slot_widgets[slot] = {"row": row, "option": ob, "lock": lb, "label": lbl}
	return row


func _sync_slot_widgets() -> void:
	if _spec.is_empty():
		return
	var arch := String(_spec.get("archetype", ""))
	var slots: Dictionary = _spec.get("slots", {})
	for slot in _slot_widgets.keys():
		var w: Dictionary = _slot_widgets[slot]
		if not is_instance_valid(w["option"]):
			continue
		var ids: Array = []
		for cand in PartLibrary.candidates_for_slot(slot, arch, false):
			ids.append(String(cand))
		if ids.is_empty():
			for cand2 in PartLibrary.candidates_for_slot(slot, "", false):
				ids.append(String(cand2))
		var cur := String(slots.get(slot, ""))
		if cur != "" and not (cur in ids):
			ids.append(cur)
		_slot_choices[slot] = ids
		var ob: OptionButton = w["option"]
		ob.clear()
		var selected_idx := -1
		for i in range(ids.size()):
			var pid := String(ids[i])
			var part := PartLibrary.get_part(pid)
			var pname := String(part.get("name", pid))
			var reason := ""
			if pid != cur:
				reason = CompatRules.explain_slot_conflict(slots, arch, slot, pid)
			ob.add_item(pname + ("（冲突）" if reason != "" else ""))
			ob.set_item_disabled(i, reason != "")
			ob.set_item_tooltip(i, ("不兼容：%s" % reason) if reason != "" else ("%s（%s）" % [pname, pid]))
			if pid == cur:
				selected_idx = i
		if selected_idx >= 0:
			ob.select(selected_idx)
		elif ob.item_count > 0:
			ob.select(0)
		ob.tooltip_text = "当前：%s（点击换件；灰色项表示与当前搭配冲突）" % (PartLibrary.get_part(cur).get("name", cur) if cur != "" else "无")
		var lb: Button = w["lock"]
		var locked := CharacterSpec.is_slot_locked(_spec, slot)
		lb.set_pressed_no_signal(locked)
		lb.text = "已锁" if locked else "锁"
		lb.custom_minimum_size = Vector2(42 if locked else 34, 26)
		UiKit.apply_toggle(lb, locked)


func _on_slot_option_selected(index: int, slot: String) -> void:
	if _syncing_ui or _spec.is_empty():
		return
	var ids: Array = _slot_choices.get(slot, [])
	if index < 0 or index >= ids.size():
		return
	var pid := String(ids[index])
	var cur := String(_spec.get("slots", {}).get(slot, ""))
	if pid == cur:
		return
	var arch := String(_spec.get("archetype", ""))
	var reason := CompatRules.explain_slot_conflict(_spec.get("slots", {}), arch, slot, pid)
	if reason != "":
		_sync_slot_widgets()
		_set_status("不能这样搭：%s" % reason, true)
		return
	var before := _spec.duplicate(true)
	CharacterSpec.set_slot(_spec, slot, pid)
	var res := Guard.validate(_spec)
	var ok := bool(res["ok"]) and (not Guard.strict_ok(before) or Guard.strict_ok(_spec))
	if not ok:
		_spec = before
		_sync_all(false)
		_set_status("不能这样搭：%s；已恢复原部件" % Guard.first_error(res), true)
		return
	_sync_all(false)
	refresh_all_previews()
	var part_name := String(PartLibrary.get_part(pid).get("name", pid))
	_set_status("已换 %s → %s（%s）" % [PartLibrary.slot_label(slot), part_name, pid], false)


# ── 完整检查器 / 对外接口 ────────────────────────────────────

func set_full_mode(on: bool) -> void:
	var changed := on != _full_mode
	_full_mode = on
	if _full_box != null:
		_full_box.visible = on
	if changed:
		call_deferred("_scroll_right_for_full", on)
		full_mode_changed.emit(on)


func _scroll_right_for_full(on: bool) -> void:
	if _right_scroll == null or _full_box == null:
		return
	if is_inside_tree():
		await get_tree().process_frame
		await get_tree().process_frame
	if _right_scroll == null or _full_box == null:
		return
	if on:
		_right_scroll.scroll_vertical = int(maxf(0.0, _full_box.position.y - 4.0))
	else:
		_right_scroll.scroll_vertical = 0


func is_full_mode() -> bool:
	return _full_mode


func get_current_spec() -> Dictionary:
	return _spec.duplicate(true)


func get_seed_value() -> int:
	return int(_spec.get("seed", 0))


func _set_status(text: String, is_error: bool = false) -> void:
	status_message.emit(text, is_error)