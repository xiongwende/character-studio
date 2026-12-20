@tool
extends Control
class_name CsAiPanel
## CharacterStudio v2.5 · T5 AI 通用接口窗口（B1 调用层 UI + B2 回填层 UI）
## 布局：左侧「服务商与密钥」→ 右侧「生成内容 / 结果与回填 / 最近任务」。
## 可选功能：不配置任何服务商也能用全部基础工作台；本地模拟器用于不联网跑通流程。

signal status_message(text: String, is_error: bool)

const Settings := preload("res://addons/character_studio/ai/ai_settings.gd")
const Bridge := preload("res://addons/character_studio/ai/ai_bridge.gd")
const TASK_TYPES: Array[String] = Bridge.ALLOWED_TYPES
const TASK_DESCRIPTIONS := {"text2image": "文字 → 一张图", "image2image": "参考图 → 新图", "prompt_polish": "只改文字，不出图", "image_to_3d": "多视图 → GLB 模型"}
const TERMINAL_STATES: Array[String] = ["succeeded", "failed", "cancelled"]

var bridge: RefCounted
var _artpack: Control = null
var _ctx: Dictionary = {}
var _settings: Dictionary = {}
var _form_provider := ""
var _current_task_id := ""
var _last_failed_task_id := ""
var _last_result: Dictionary = {}
var _last_result_task_id := ""
var _last_result_record: Dictionary = {}
var _last_result_written := false
var _last_vector_backfill: Dictionary = {}
## 通用 3D 结果回填钩子：由主壳注入（矢量设定模块实现），AI 窗口本身不依赖具体下游模块。
var _model_backfill_handler: Callable = Callable()
var _result_texture: Texture2D = null
var _fd: FileDialog
var _fd_target := ""

# 控件
var _provider_opt: OptionButton
var _cap_label: Label
var _provider_hint: Label
var _model_label: Label
var _model_edit: LineEdit
var _row_base_url: VBoxContainer
var _base_url_edit: LineEdit
var _row_key: VBoxContainer
var _api_key_edit: LineEdit
var _row_text_model: VBoxContainer
var _text_model_edit: LineEdit
var _row_timeout: VBoxContainer
var _timeout_spin: SpinBox
var _row_retries: VBoxContainer
var _retries_spin: SpinBox
var _row_size: VBoxContainer
var _size_opt: OptionButton
var _save_btn: Button
var _save_label: Label
var _source_label: Label
var _prompt_label: Label
var _ref_label: Label
var _task_opt: OptionButton
var _prompt_edit: TextEdit
var _neg_edit: LineEdit
var _ref_edit: LineEdit
var _ref_btn: Button
var _auto_backfill_check: CheckBox
var _auto_slot_check: CheckBox
var _slot_edit: LineEdit
var _submit_btn: Button
var _cancel_btn: Button
var _retry_btn: Button
var _progress: ProgressBar
var _status_label: Label
var _result_thumb: TextureRect
var _result_info: Label
var _backfill_btn: Button
var _write_slot_btn: Button
var _task_list: ItemList
var _btn_row: HBoxContainer
var _result_btns: HBoxContainer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	bridge = Bridge.new()
	_settings = bridge.settings


func _ready() -> void:
	if get_child_count() > 0:
		return
	_build_ui()
	_connect_bridge()
	_apply_settings_to_form()
	visible = false


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.035, 0.74)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(1100, 880)
	card.add_theme_stylebox_override("panel", _sb(Color(0.075, 0.083, 0.098), Color(0.32, 0.34, 0.38), 14.0, 12.0))
	center.add_child(card)
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	card.add_child(root_v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	root_v.add_child(head)
	var title := _label("AI 生成 · 通用接口（可选）", 18, Color("#e8c987"))
	head.add_child(title)
	var head_hint := _label("B1 调用层：统一任务/进度/取消/重试/错误 + B2 回填层：结果登记到提示词卡 → 可一键写资源槽。不接 AI 也能用全部基础工坊。", 11, Color(0.66, 0.67, 0.68))
	head_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_hint.clip_text = true
	head_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(head_hint)
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(72, 30)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(body)

	# ── 左列：服务商与密钥 ──
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(370, 0)
	left_panel.add_theme_stylebox_override("panel", _sb(Color(0.065, 0.072, 0.085), Color(0.20, 0.22, 0.25), 10.0, 8.0))
	body.add_child(left_panel)
	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_panel.add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	left_scroll.add_child(left)

	left.add_child(_label("① 服务商与密钥", 14, Color("#e8c987")))
	left.add_child(_hint("先选服务商 → 填模型/密钥 → 保存设置。第一次建议用「本地模拟器」不联网跑通全流程。", 340))
	_provider_opt = OptionButton.new()
	_provider_opt.custom_minimum_size = Vector2(0, 32)
	_provider_opt.item_selected.connect(_on_provider_changed)
	left.add_child(_provider_opt)
	_cap_label = _hint("", 340)
	left.add_child(_cap_label)

	_model_label = _field_label("模型名")
	left.add_child(_model_label)
	_model_edit = LineEdit.new()
	_model_edit.placeholder_text = "例如 gpt-image-1 / mock-painter-v1"
	_model_edit.custom_minimum_size = Vector2(0, 30)
	left.add_child(_model_edit)

	_row_base_url = _field_box("接口地址 Base URL（OpenAI 兼容，通常以 /v1 结尾）")
	left.add_child(_row_base_url)
	_base_url_edit = LineEdit.new()
	_base_url_edit.placeholder_text = "https://api.openai.com/v1"
	_base_url_edit.custom_minimum_size = Vector2(0, 30)
	_row_base_url.add_child(_base_url_edit)

	_row_key = _field_box("API Key（只存本机 user://，不进工程/发布包）")
	left.add_child(_row_key)
	_api_key_edit = LineEdit.new()
	_api_key_edit.secret = true
	_api_key_edit.secret_character = "•"
	_api_key_edit.placeholder_text = "sk-..."
	_api_key_edit.custom_minimum_size = Vector2(0, 30)
	_row_key.add_child(_api_key_edit)

	_row_text_model = _field_box("润色用文本模型（Chat Completions，可与生图模型不同）")
	left.add_child(_row_text_model)
	_text_model_edit = LineEdit.new()
	_text_model_edit.placeholder_text = "gpt-4o-mini"
	_text_model_edit.custom_minimum_size = Vector2(0, 30)
	_row_text_model.add_child(_text_model_edit)

	_row_size = _field_box("出图尺寸（通用任务用；画布由服务商能力决定）")
	left.add_child(_row_size)
	_size_opt = OptionButton.new()
	_size_opt.custom_minimum_size = Vector2(0, 30)
	for s in Settings.SIZES:
		_size_opt.add_item(s)
	_row_size.add_child(_size_opt)

	_row_timeout = _field_box("超时时间（秒，真实联网接口用）")
	left.add_child(_row_timeout)
	_timeout_spin = SpinBox.new()
	_timeout_spin.min_value = 15
	_timeout_spin.max_value = 600
	_timeout_spin.step = 5
	_timeout_spin.value = 120
	_timeout_spin.custom_minimum_size = Vector2(120, 0)
	_row_timeout.add_child(_timeout_spin)
	# 模拟器也能改重试次数：单独一行常显
	_row_retries = _field_box("失败后自动重试次数（0 = 不重试；1 = 自动再试 1 次）")
	left.add_child(_row_retries)
	_retries_spin = SpinBox.new()
	_retries_spin.min_value = 0
	_retries_spin.max_value = 3
	_retries_spin.step = 1
	_retries_spin.value = 1
	_retries_spin.custom_minimum_size = Vector2(120, 0)
	_row_retries.add_child(_retries_spin)

	_provider_hint = _hint("", 340)
	left.add_child(_provider_hint)

	_save_btn = Button.new()
	_save_btn.text = "保存 AI 设置"
	_save_btn.custom_minimum_size = Vector2(0, 32)
	_save_btn.pressed.connect(_on_save_pressed)
	left.add_child(_save_btn)
	_save_label = _hint("尚未保存", 340)
	left.add_child(_save_label)
	left.add_child(_hint("安全说明：API Key 只保存在本机 user://character_studio_ai.json，界面与日志只显示打码后的尾号；不会写进 res:// 工程和发布包。", 340, 11, Color(0.60, 0.62, 0.64)))

	# ── 右列：生成内容 + 结果 + 历史 ──
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)

	right.add_child(_label("② 生成内容", 14, Color("#e8c987")))
	_source_label = _hint("来源：通用生成（没有绑定提示词卡；可在提示词卡「使用」或资源槽页点“用 AI 生成…”带入上下文）", 700)
	_source_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_source_label.custom_minimum_size = Vector2(0, 18)
	right.add_child(_source_label)

	var type_row := HBoxContainer.new()
	type_row.add_theme_constant_override("separation", 8)
	right.add_child(type_row)
	type_row.add_child(_label("任务类型", 12, Color(0.84, 0.83, 0.80)))
	_task_opt = OptionButton.new()
	_task_opt.custom_minimum_size = Vector2(310, 30)
	for i in range(TASK_TYPES.size()):
		var tt := TASK_TYPES[i]
		var base_label := str(Bridge.TASK_TYPE_LABELS.get(tt, tt))
		var desc := str(TASK_DESCRIPTIONS.get(tt, ""))
		_task_opt.add_item("%s（%s）" % [base_label, desc] if desc != "" else base_label)
		_task_opt.set_item_metadata(i, tt)
	type_row.add_child(_task_opt)
	var type_hint := _hint("文生图=直接出图；图生图=用参考图；润色=只改文字；图生 3D=多视图出 GLB", 360)
	type_row.add_child(type_hint)

	_prompt_label = _label("正向提示词（必填；从提示词卡进来会自动带入，可继续改）", 12, Color(0.84, 0.83, 0.80))
	right.add_child(_prompt_label)
	_prompt_edit = TextEdit.new()
	_prompt_edit.placeholder_text = "例如：江南水乡河边小铺，青瓦白墙，门口挂红灯笼，国风 2.5D 厚涂，等距视角，柔和晨光"
	_prompt_edit.custom_minimum_size = Vector2(0, 104)
	_prompt_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	right.add_child(_prompt_edit)

	var neg_row := HBoxContainer.new()
	neg_row.add_theme_constant_override("separation", 8)
	right.add_child(neg_row)
	neg_row.add_child(_label("负向提示词", 12, Color(0.84, 0.83, 0.80)))
	_neg_edit = LineEdit.new()
	_neg_edit.placeholder_text = "不想出现的内容（可选）：多余的肢体、文字水印、模糊…"
	_neg_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_neg_edit.custom_minimum_size = Vector2(0, 30)
	neg_row.add_child(_neg_edit)

	var ref_row := HBoxContainer.new()
	ref_row.add_theme_constant_override("separation", 8)
	right.add_child(ref_row)
	_ref_label = _label("参考图（图生图 / 图生 3D 必填；多张用 ; 分隔）", 12, Color(0.84, 0.83, 0.80))
	ref_row.add_child(_ref_label)
	_ref_edit = LineEdit.new()
	_ref_edit.placeholder_text = "参考图路径（可留空点右侧选择；多张用 ; 分隔）"
	_ref_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ref_edit.custom_minimum_size = Vector2(0, 30)
	ref_row.add_child(_ref_edit)
	_ref_btn = Button.new()
	_ref_btn.text = "选择图片…"
	_ref_btn.custom_minimum_size = Vector2(96, 30)
	_ref_btn.pressed.connect(func(): _open_fd("ai_ref"))
	ref_row.add_child(_ref_btn)

	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 14)
	right.add_child(opt_row)
	_auto_backfill_check = CheckBox.new()
	_auto_backfill_check.text = "完成后自动登记到当前卡结果图册"
	_auto_backfill_check.button_pressed = true
	_auto_backfill_check.tooltip_text = "勾选后，AI 出图成功会自动进提示词工作台的「结果回填」，带任务/模型/变量来源链"
	opt_row.add_child(_auto_backfill_check)
	_auto_slot_check = CheckBox.new()
	_auto_slot_check.text = "并自动写入目标资源槽（可选）"
	_auto_slot_check.button_pressed = false
	_auto_slot_check.tooltip_text = "想要先看图再决定是否覆盖资源槽，请不要勾选；出图后手动点「写入目标资源槽」"
	opt_row.add_child(_auto_slot_check)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 8)
	right.add_child(slot_row)
	slot_row.add_child(_label("目标槽位（可留空）", 12, Color(0.84, 0.83, 0.80)))
	_slot_edit = LineEdit.new()
	_slot_edit.placeholder_text = "如 role_ahe / scene_jiangnan_shop；从提示词卡或资源槽进来会自动填好"
	_slot_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_edit.custom_minimum_size = Vector2(0, 30)
	slot_row.add_child(_slot_edit)

	_btn_row = HBoxContainer.new()
	_btn_row.add_theme_constant_override("separation", 8)
	right.add_child(_btn_row)
	_submit_btn = Button.new()
	_submit_btn.text = "开始生成"
	_submit_btn.custom_minimum_size = Vector2(110, 34)
	_submit_btn.pressed.connect(_on_submit_pressed)
	_btn_row.add_child(_submit_btn)
	_cancel_btn = Button.new()
	_cancel_btn.text = "取消当前任务"
	_cancel_btn.custom_minimum_size = Vector2(110, 34)
	_cancel_btn.disabled = true
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	_btn_row.add_child(_cancel_btn)
	_retry_btn = Button.new()
	_retry_btn.text = "重试失败任务"
	_retry_btn.custom_minimum_size = Vector2(110, 34)
	_retry_btn.disabled = true
	_retry_btn.pressed.connect(_on_retry_pressed)
	_btn_row.add_child(_retry_btn)
	var flow_hint := _hint("① 选内容 → ② 开始生成 → ③ 看结果 → 登记 / 写槽", 250)
	flow_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_row.add_child(flow_hint)

	_progress = ProgressBar.new()
	_progress.min_value = 0
	_progress.max_value = 100
	_progress.value = 0
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(0, 16)
	right.add_child(_progress)
	_status_label = Label.new()
	_status_label.text = "尚未提交。第一次建议先用「本地模拟器」跑一遍：不联网、不花钱，确认结果回填与写入槽位都顺手。"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0, 40)
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.82, 0.82, 0.78))
	right.add_child(_status_label)

	var res_panel := PanelContainer.new()
	res_panel.add_theme_stylebox_override("panel", _sb(Color(0.06, 0.068, 0.08), Color(0.20, 0.22, 0.25), 8.0, 6.0))
	res_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(res_panel)
	var res_v := VBoxContainer.new()
	res_v.add_theme_constant_override("separation", 5)
	res_panel.add_child(res_v)
	res_v.add_child(_label("③ 结果与回填", 13, Color("#e8c987")))
	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 10)
	res_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	res_v.add_child(res_row)
	_result_thumb = TextureRect.new()
	_result_thumb.custom_minimum_size = Vector2(210, 150)
	_result_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_result_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	res_row.add_child(_result_thumb)
	_result_info = Label.new()
	_result_info.text = "还没有结果。生成完成后，这里显示预览图、服务商/模型、是否模拟、文件路径与来源链。"
	_result_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_result_info.add_theme_font_size_override("font_size", 12)
	res_row.add_child(_result_info)
	_result_btns = HBoxContainer.new()
	_result_btns.add_theme_constant_override("separation", 8)
	res_v.add_child(_result_btns)
	_backfill_btn = Button.new()
	_backfill_btn.text = "登记到卡结果图册"
	_backfill_btn.disabled = true
	_backfill_btn.pressed.connect(_on_backfill_pressed)
	_result_btns.add_child(_backfill_btn)
	_write_slot_btn = Button.new()
	_write_slot_btn.text = "写入目标资源槽"
	_write_slot_btn.disabled = true
	_write_slot_btn.pressed.connect(_on_write_slot_pressed)
	_result_btns.add_child(_write_slot_btn)
	var res_hint := _hint("登记只记录到当前卡结果图册，不改资源槽；写入槽位会覆盖槽内文件（可在资源槽页清空回退）", 430)
	res_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result_btns.add_child(res_hint)

	right.add_child(_label("最近任务（点一条可查看结果；失败/取消的任务可重试）", 12, Color(0.84, 0.83, 0.80)))
	_task_list = ItemList.new()
	_task_list.custom_minimum_size = Vector2(0, 66)
	_task_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_task_list.item_selected.connect(_on_task_selected)
	right.add_child(_task_list)
	_task_opt.item_selected.connect(func(_i: int): _on_task_type_changed())
	_slot_edit.text_changed.connect(func(_t: String): _refresh_result_buttons())
	_ref_edit.text_changed.connect(func(_t: String): _refresh_result_buttons())

	_fd = FileDialog.new()
	_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_fd.access = FileDialog.ACCESS_FILESYSTEM
	_fd.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; 图片"])
	_fd.file_selected.connect(_on_fd_file_selected)
	add_child(_fd)


func _sb(bg: Color, border: Color, pad: float, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s


func _label(text: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _hint(text: String, min_w: float, sz: int = 11, col: Color = Color(0.64, 0.65, 0.66)) -> Label:
	var l := _label(text, sz, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if min_w > 0:
		l.custom_minimum_size = Vector2(min_w, 0)
	return l


func _field_label(text: String) -> Label:
	return _label(text, 11, Color(0.80, 0.78, 0.74))


func _field_box(label_text: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(_field_label(label_text))
	return v


func _connect_bridge() -> void:
	bridge.task_progress.connect(_on_task_progress)
	bridge.task_state_changed.connect(_on_task_state_changed)
	bridge.task_finished.connect(_on_task_finished)
	bridge.task_failed.connect(_on_task_failed)
	bridge.task_cancelled.connect(_on_task_cancelled)


# ── 设置表单 ─────────────────────────────────────────────────

func _apply_settings_to_form() -> void:
	_provider_opt.clear()
	for pid in bridge.adapter_ids():
		_provider_opt.add_item(bridge.display_name(pid))
		_provider_opt.set_item_metadata(_provider_opt.item_count - 1, pid)
	var want := str(_settings.get("provider", "mock"))
	for i in range(_provider_opt.item_count):
		if str(_provider_opt.get_item_metadata(i)) == want:
			_provider_opt.select(i)
			break
	_form_provider = str(_provider_opt.get_item_metadata(maxi(0, _provider_opt.selected))) if _provider_opt.item_count > 0 else "mock"
	_load_provider_form(_form_provider)
	_auto_backfill_check.button_pressed = bool(_settings.get("auto_backfill", true))
	_auto_slot_check.button_pressed = bool(_settings.get("auto_write_slot", false))


func _load_provider_form(pid: String) -> void:
	var providers: Dictionary = _settings.get("providers", {})
	var cfg: Dictionary = providers.get(pid, {}) if typeof(providers.get(pid, null)) == TYPE_DICTIONARY else {}
	_model_edit.text = str(cfg.get("model", "mock-painter-v1" if pid == "mock" else "gpt-image-1"))
	_base_url_edit.text = str(cfg.get("base_url", "https://api.openai.com/v1"))
	_api_key_edit.text = str(cfg.get("api_key", ""))
	_text_model_edit.text = str(cfg.get("text_model", "gpt-4o-mini"))
	_timeout_spin.value = float(cfg.get("timeout_sec", 120))
	_retries_spin.value = float(_settings.get("max_retries", 1))
	var sz := str(cfg.get("size", "1024x1024"))
	var found := false
	for i in range(_size_opt.item_count):
		if _size_opt.get_item_text(i) == sz:
			_size_opt.select(i)
			found = true
			break
	if not found and _size_opt.item_count > 0:
		_size_opt.select(0)
	_update_provider_visibility(pid)
	_refresh_cap_label(pid)


func _on_task_type_changed() -> void:
	_update_provider_visibility(_form_provider)


func _update_provider_visibility(pid: String) -> void:
	var real := pid != "mock"
	_row_base_url.visible = real
	_row_key.visible = real
	_row_text_model.visible = real
	_row_timeout.visible = real
	_model_label.text = "模型名（模拟器：mock-painter-v1 / fast / mock-3d-v1）" if not real else "生图模型名（如 gpt-image-1）"
	var sel_type := _task_type_selected()
	# 本地模拟器切到图生 3D 时，自动把默认生图模型名换成 3D 占位模型名，避免结果记录成 mock-painter。
	if not real and sel_type == "image_to_3d" and _model_edit != null:
		var cur_model := _model_edit.text.strip_edges()
		if cur_model.begins_with("mock-painter") or cur_model == "":
			_model_edit.text = "mock-3d-v1"
	_row_size.visible = not (sel_type in ["prompt_polish", "image_to_3d"])
	if _prompt_label != null:
		if sel_type == "image_to_3d":
			_prompt_label.text = "正向提示词（图生 3D 可留空；可写对象类型/目标用途）"
		else:
			_prompt_label.text = "正向提示词（必填；从提示词卡进来会自动带入，可继续改）"
	if not real:
		_provider_hint.text = "本地模拟器：不联网、不花钱，约 1 秒产出带“模拟条纹”的示意图或占位方块 GLB，用于验证调用层 → 回填层 → 写入槽位/3D 登记全流程；结果会明确标注“AI 模拟”。"
	else:
		_provider_hint.text = "OpenAI 兼容接口：文生图调用 {Base URL}/images/generations；提示词润色调用 {Base URL}/chat/completions。适合 OpenAI 官方或任何提供兼容地址的服务商/代理。密钥只存 user://，不入库。图生 3D 需要另接对应厂商适配器，当前仅本地模拟器支持。"
	_save_label.text = _saved_summary()


func _refresh_cap_label(pid: String) -> void:
	var caps: Array = bridge.capabilities(pid)
	var labels: Array[String] = []
	for c in caps:
		for i in range(TASK_TYPES.size()):
			if TASK_TYPES[i] == str(c):
				labels.append(str(Bridge.TASK_TYPE_LABELS.get(TASK_TYPES[i], TASK_TYPES[i])))
	_cap_label.text = "这个服务商支持：" + "、".join(labels) + "。不支持的任务点开始时会提示原因，不会偷偷失败。"


func _saved_summary() -> String:
	var pid := str(_settings.get("provider", "mock"))
	var providers: Dictionary = _settings.get("providers", {})
	var cfg: Dictionary = providers.get(pid, {}) if typeof(providers.get(pid, null)) == TYPE_DICTIONARY else {}
	var extra := ""
	if pid == "openai_image":
		var key := str(cfg.get("api_key", ""))
		extra = " ｜ 密钥 %s" % Settings.mask_key(key)
	return "当前保存的服务商：%s ｜ 模型 %s%s ｜ 设置文件 user://character_studio_ai.json" % [bridge.display_name(pid), str(cfg.get("model", "")), extra]


func _stash_form_to_settings(pid: String) -> void:
	if pid == "":
		return
	var providers: Dictionary = _settings.get("providers", {})
	if typeof(providers.get(pid, null)) != TYPE_DICTIONARY:
		providers[pid] = {}
	var cfg: Dictionary = providers[pid]
	cfg["model"] = _model_edit.text.strip_edges()
	cfg["size"] = _size_opt.get_item_text(_size_opt.selected) if _size_opt.selected >= 0 else "1024x1024"
	if pid == "openai_image":
		cfg["base_url"] = _base_url_edit.text.strip_edges()
		cfg["api_key"] = _api_key_edit.text.strip_edges()
		cfg["text_model"] = _text_model_edit.text.strip_edges()
		cfg["timeout_sec"] = int(_timeout_spin.value)
	providers[pid] = cfg
	_settings["providers"] = providers
	_settings["provider"] = pid
	_settings["max_retries"] = int(_retries_spin.value)


func _on_provider_changed(idx: int) -> void:
	if idx < 0:
		return
	if _form_provider != "":
		_stash_form_to_settings(_form_provider)
	var pid := str(_provider_opt.get_item_metadata(idx))
	_form_provider = pid
	_load_provider_form(pid)


func _on_save_pressed() -> void:
	_stash_form_to_settings(_form_provider)
	_settings["auto_backfill"] = _auto_backfill_check.button_pressed
	_settings["auto_write_slot"] = _auto_slot_check.button_pressed
	var res: Dictionary = bridge.save_settings(_settings)
	_settings = bridge.settings
	if bool(res.get("ok", false)):
		_save_label.text = _saved_summary()
		_set_status("AI 设置已保存（%s）。可以开始提交任务。" % _saved_summary(), false)
	else:
		_set_status("保存 AI 设置失败：%s" % str(res.get("error", "")), true)


func _task_type_selected() -> String:
	if _task_opt == null or _task_opt.selected < 0:
		return "text2image"
	return str(_task_opt.get_item_metadata(_task_opt.selected))


func _on_fd_file_selected(path: String) -> void:
	if _fd_target == "ai_ref":
		_ref_edit.text = path


func _open_fd(target: String) -> void:
	_fd_target = target
	_fd.popup_centered_ratio(0.6)


# ── 打开 / 关闭 / 上下文 ─────────────────────────────────────

func is_open() -> bool:
	return visible


func open_with_context(context: Dictionary, artpack: Control = null) -> void:
	if artpack != null:
		_artpack = artpack
	_ctx = context.duplicate(true) if not context.is_empty() else {}
	_source_label.text = _context_text()
	var pos := str(_ctx.get("prompt_positive_en", ""))
	var neg := str(_ctx.get("prompt_negative_en", ""))
	_prompt_edit.text = pos
	_neg_edit.text = neg
	var ref_text := str(_ctx.get("ref_image", ""))
	if _ctx.has("reference_images") and typeof(_ctx["reference_images"]) == TYPE_ARRAY:
		var ref_arr: Array = _ctx["reference_images"]
		if not ref_arr.is_empty():
			ref_text = ";".join(PackedStringArray(ref_arr.map(func(x): return str(x))))
	_ref_edit.text = ref_text
	var slot := str(_ctx.get("slot", ""))
	_slot_edit.text = slot
	if str(_ctx.get("task_type", "")) != "":
		var want_type := str(_ctx["task_type"])
		for i in range(_task_opt.item_count):
			if str(_task_opt.get_item_metadata(i)) == want_type:
				_task_opt.select(i)
				break
	elif str(_ctx.get("source", "")) == "slot" and slot != "":
		_task_opt.select(0)
	_refresh_task_buttons()
	_refresh_history()
	visible = true
	if _form_provider != "":
		_update_provider_visibility(_form_provider)
	_refresh_cap_label(_form_provider)
	_refresh_result_buttons()


func close() -> void:
	visible = false


## 主壳注入通用 3D 结果回填钩子：Callable(context, result, task_id) -> {ok, asset_id?, asset_name?, error?}
func set_model_backfill_handler(cb: Callable) -> void:
	_model_backfill_handler = cb


func _context_text() -> String:
	var src := str(_ctx.get("source", "generic"))
	if src == "card" and str(_ctx.get("card_id", "")) != "":
		return "来源：提示词卡《%s》（%s） ｜ 目标槽位：%s ｜ 变量快照已带入，生成结果可一键登记回这张卡的结果图册。" % [str(_ctx.get("card_title", "")), str(_ctx.get("card_id", "")), str(_ctx.get("slot", "（未指定）")) if str(_ctx.get("slot", "")) != "" else "（未指定）"]
	if src == "slot":
		return "来源：资源槽 %s ｜ 可先生成再决定是否写入这个槽位（也可先登记到某张提示词卡）。" % str(_ctx.get("slot", "（未选槽）"))
	if src == "vector3d":
		return "来源：矢量设定《%s》（%s） ｜ 已带入 %d 张 3D 输入图 ｜ 完成后可把模型登记回矢量资产。" % [str(_ctx.get("asset_name", "")), str(_ctx.get("asset_id", "")), ((_ctx.get("reference_images", []) as Array).size()) if typeof(_ctx.get("reference_images", [])) == TYPE_ARRAY else 0]
	return "来源：通用生成（没有绑定提示词卡；可在提示词卡「使用」或资源槽页点“用 AI 生成…”带入上下文）"


func _emit_status(text: String, err: bool) -> void:
	status_message.emit(text, err)


func _set_status(text: String, err: bool) -> void:
	if _status_label != null:
		_status_label.text = text
		_status_label.add_theme_color_override("font_color", Color(0.92, 0.56, 0.50) if err else Color(0.82, 0.82, 0.78))
	_emit_status("AI：" + text, err)


# ── 提交 / 取消 / 重试 ───────────────────────────────────────

func programmatic_set_context(context: Dictionary, artpack: Control = null) -> void:
	if artpack != null:
		_artpack = artpack
	_ctx = context.duplicate(true) if not context.is_empty() else {}
	if _source_label != null:
		_source_label.text = _context_text()
	if _prompt_edit != null and str(_ctx.get("prompt_positive_en", "")) != "":
		_prompt_edit.text = str(_ctx.get("prompt_positive_en", ""))
	if _neg_edit != null:
		_neg_edit.text = str(_ctx.get("prompt_negative_en", ""))
	if _ref_edit != null:
		var ref_text2 := str(_ctx.get("ref_image", ""))
		if _ctx.has("reference_images") and typeof(_ctx["reference_images"]) == TYPE_ARRAY:
			var ref_arr2: Array = _ctx["reference_images"]
			if not ref_arr2.is_empty():
				ref_text2 = ";".join(PackedStringArray(ref_arr2.map(func(x): return str(x))))
		_ref_edit.text = ref_text2
	if _slot_edit != null:
		_slot_edit.text = str(_ctx.get("slot", ""))
	if _task_opt != null and str(_ctx.get("task_type", "")) != "":
		var want_type2 := str(_ctx["task_type"])
		for i in range(_task_opt.item_count):
			if str(_task_opt.get_item_metadata(i)) == want_type2:
				_task_opt.select(i)
				break


func programmatic_set_auto_flags(backfill: bool, write_slot: bool) -> void:
	if _auto_backfill_check != null:
		_auto_backfill_check.button_pressed = backfill
	if _auto_slot_check != null:
		_auto_slot_check.button_pressed = write_slot


func programmatic_set_form(provider_id: String, overrides: Dictionary = {}, save_to_disk: bool = false) -> Dictionary:
	var found := false
	for i in range(_provider_opt.item_count):
		if str(_provider_opt.get_item_metadata(i)) == provider_id:
			_provider_opt.select(i)
			_form_provider = provider_id
			_load_provider_form(provider_id)
			found = true
			break
	if not found:
		return {"ok": false, "error": "未知服务商：%s" % provider_id}
	if overrides.has("model"):
		_model_edit.text = str(overrides["model"])
	if overrides.has("base_url"):
		_base_url_edit.text = str(overrides["base_url"])
	if overrides.has("api_key"):
		_api_key_edit.text = str(overrides["api_key"])
	if overrides.has("text_model"):
		_text_model_edit.text = str(overrides["text_model"])
	if overrides.has("size"):
		for i in range(_size_opt.item_count):
			if _size_opt.get_item_text(i) == str(overrides["size"]):
				_size_opt.select(i)
				break
	if overrides.has("timeout_sec"):
		_timeout_spin.value = float(overrides["timeout_sec"])
	if overrides.has("max_retries"):
		_settings["max_retries"] = int(overrides["max_retries"])
		_retries_spin.value = float(overrides["max_retries"])
	_stash_form_to_settings(_form_provider)
	if save_to_disk:
		var res: Dictionary = bridge.save_settings(_settings)
		_settings = bridge.settings
		return res
	_settings["provider"] = _form_provider
	return {"ok": true, "provider": _form_provider}


func _on_submit_pressed() -> void:
	programmatic_submit("")


func programmatic_submit(task_type_override: String = "") -> Dictionary:
	_stash_form_to_settings(_form_provider)
	_settings["auto_backfill"] = _auto_backfill_check.button_pressed if _auto_backfill_check != null else true
	_settings["auto_write_slot"] = _auto_slot_check.button_pressed if _auto_slot_check != null else false
	var sv: Dictionary = bridge.save_settings(_settings)
	_settings = bridge.settings
	if not bool(sv.get("ok", false)):
		_set_status("保存 AI 设置失败：%s" % str(sv.get("error", "")), true)
		return sv
	var ttype := task_type_override if task_type_override != "" else _task_type_selected()
	var prompt := _prompt_edit.text.strip_edges()
	var neg := _neg_edit.text.strip_edges()
	var refs: Array = []
	var ref_raw := _ref_edit.text.strip_edges()
	if ref_raw != "":
		for part in ref_raw.split(";", false):
			var one := part.strip_edges()
			if one != "":
				refs.append(one)
	var slot := _slot_edit.text.strip_edges()
	var params := {"size": _size_opt.get_item_text(_size_opt.selected) if _size_opt.selected >= 0 else "1024x1024"}
	if ttype == "image_to_3d":
		params = {"target": str(_ctx.get("target", "model")), "asset_id": str(_ctx.get("asset_id", ""))}
	var meta := {
		"source": str(_ctx.get("source", "generic")),
		"card_id": str(_ctx.get("card_id", "")), "card_title": str(_ctx.get("card_title", "")),
		"slot": slot, "values": (_ctx.get("values", {}) as Dictionary).duplicate(true),
		"ref_image": str(_ctx.get("ref_image", "")),
	}
	var req: Dictionary = bridge.make_request(ttype, prompt, neg, refs, params, meta)
	req["provider"] = _form_provider
	# 先清空上一单的界面状态，再提交：适配器可能在 submit 内同步失败并触发信号
	_last_failed_task_id = ""
	_last_result = {}
	_last_result_task_id = ""
	_last_result_record = {}
	_last_result_written = false
	_last_vector_backfill = {}
	_result_texture = null
	if _result_thumb != null:
		_result_thumb.texture = null
	if _progress != null:
		_progress.value = 2
	_result_info.text = "正在提交任务…"
	var res: Dictionary = bridge.submit(req, self)
	if not bool(res.get("ok", false)):
		_set_status(str(res.get("error", "提交失败")), true)
		_refresh_task_buttons()
		return res
	_current_task_id = str(res.get("task_id", ""))
	_result_info.text = "任务 %s 已提交（%s / %s）。正在生成…" % [_current_task_id, bridge.display_name(_form_provider), str(res.get("task", {}).get("model", ""))]
	# 同步失败/完成的适配器：把状态同步到当前任务界面
	var early: Dictionary = bridge.get_task(_current_task_id)
	var early_state := str(early.get("state", ""))
	if early_state == "failed":
		_result_info.text = "任务 %s 失败：%s" % [_current_task_id, str((early.get("error", {}) as Dictionary).get("message", ""))]
		_on_task_failed(_current_task_id, early.get("error", {}))
		_refresh_result_buttons()
		_refresh_task_buttons()
		_refresh_history()
		return res
	if early_state == "cancelled":
		_on_task_cancelled(_current_task_id)
	_refresh_result_buttons()
	_refresh_task_buttons()
	_refresh_history()
	_set_status("已提交任务 %s（%s · %s）。完成后会提示结果；可点“取消当前任务”中止。" % [_current_task_id, bridge.display_name(_form_provider), ttype], false)
	return res


func _on_cancel_pressed() -> void:
	if _current_task_id == "":
		return
	bridge.cancel_task(_current_task_id)


func _on_retry_pressed() -> void:
	var tid := _last_failed_task_id
	if tid == "":
		tid = _current_task_id
	bridge.retry_task(tid, self)


# ── 调用层信号 ───────────────────────────────────────────────

func _on_task_progress(tid: String, p: float, msg: String) -> void:
	if tid == _current_task_id:
		if _progress != null:
			_progress.value = clampf(p, 0.0, 1.0) * 100.0
		if _status_label != null:
			_status_label.text = msg
			_status_label.add_theme_color_override("font_color", Color(0.82, 0.82, 0.78))
	_emit_status("AI 任务 %s %d%%：%s" % [tid, int(p * 100.0), msg], false)


func _on_task_state_changed(tid: String, state: String, task: Dictionary) -> void:
	if tid == _current_task_id:
		if state in ["queued", "running", "retrying"]:
			if _progress != null:
				_progress.value = clampf(float(task.get("progress", 0.0)), 0.0, 1.0) * 100.0
			if _status_label != null:
				_status_label.text = str(task.get("message", ""))
	_refresh_task_buttons()
	_refresh_history()


func _on_task_finished(tid: String, result: Dictionary) -> void:
	if _progress != null:
		_progress.value = 100
	_last_result = result.duplicate(true)
	_last_result_task_id = tid
	_last_result_record = {}
	_last_result_written = false
	_last_vector_backfill = {}
	_last_failed_task_id = ""
	_show_result(result, false)
	var text_done := str(result.get("text", "")).strip_edges()
	var image_done := str(result.get("image_path", "")).strip_edges()
	var model_done := str(result.get("model_path", "")).strip_edges()
	var status := "任务 %s 完成：%s / %s" % [tid, str(result.get("provider", "")), str(result.get("model", ""))]
	if bool(result.get("simulated", false)):
		status += "（本地模拟，不是真实模型产出）"
	if model_done != "":
		var next_txt := ""
		if _model_backfill_handler.is_valid():
			var bres: Dictionary = _model_backfill_handler.call(_ctx.duplicate(true), result, tid)
			_last_vector_backfill = bres if typeof(bres) == TYPE_DICTIONARY else {"ok": false, "error": "回填钩子返回格式不对"}
			if bool(_last_vector_backfill.get("ok", false)):
				next_txt = "。✓ 已自动登记到矢量资产《%s》（%s），模型已复制到该资产的 model/model.glb，可回矢量设定页直接预览" % [str(_last_vector_backfill.get("asset_name", "")), str(_last_vector_backfill.get("asset_id", ""))]
			else:
				next_txt = "。自动登记到矢量资产未完成：%s（路径仍保留，可到「建模·烘焙 → 矢量设定（可选）」手动导入模型）" % str(_last_vector_backfill.get("error", "未知原因"))
		else:
			next_txt = "。下一步：到「建模·烘焙 → 矢量设定（可选）」导入模型，或复制路径给外部流程"
		_set_status(status + "。已生成 3D 模型（GLB）：%s%s。" % [model_done, next_txt], false)
		_refresh_result_buttons()
		_refresh_history()
		_show_result(result, true)
		return
	if image_done == "" and text_done != "":
		_set_status(status + "。润色文本已显示；可复制到正向提示词框再提交文生图。", false)
		_refresh_result_buttons()
		_refresh_history()
		return
	if image_done == "":
		_set_status(status + "，但没有返回图片或文本。下一步：点重试或换服务商。", true)
		_refresh_result_buttons()
		_refresh_history()
		return
	# B2：自动回填
	var card_id := str(_ctx.get("card_id", ""))
	var slot := _slot_edit.text.strip_edges()
	if _auto_backfill_check != null and _auto_backfill_check.button_pressed and card_id != "" and _artpack != null:
		var add_res: Dictionary = _artpack.call("programmatic_add_ai_result", card_id, result, (_ctx.get("values", {}) as Dictionary), "", slot)
		if bool(add_res.get("ok", false)):
			_last_result_record = add_res.get("record", {})
			status += "；已自动登记到《%s》结果图册（%s）" % [str(_ctx.get("card_title", card_id)), str(_last_result_record.get("id", ""))]
	if _auto_slot_check != null and _auto_slot_check.button_pressed and slot != "":
		var w := _write_result_to_slot(tid, slot)
		if bool(w.get("ok", false)):
			_last_result_written = true
			status += "；已写入资源槽 %s" % slot
		else:
			status += "；写入槽位失败：%s" % str(w.get("error", ""))
	_set_status(status + "。", false)
	_refresh_result_buttons()
	_refresh_history()
	_show_result(result, true)
	if _last_result_written:
		_refresh_result_info_written()


func _on_task_failed(tid: String, err: Dictionary) -> void:
	_last_failed_task_id = tid
	if tid == _current_task_id:
		if _progress != null:
			_progress.value = 0
		if _status_label != null:
			_status_label.text = "任务 %s 失败：%s" % [tid, str(err.get("message", ""))]
			_status_label.add_theme_color_override("font_color", Color(0.92, 0.56, 0.50))
	_set_status("任务 %s 失败（%s）：%s" % [tid, str(err.get("code", "")), str(err.get("message", ""))], true)
	_refresh_task_buttons()
	_refresh_history()


func _on_task_cancelled(tid: String) -> void:
	_last_failed_task_id = tid
	if tid == _current_task_id:
		if _progress != null:
			_progress.value = 0
		if _status_label != null:
			_status_label.text = "任务 %s 已取消。需要的话点“重试失败任务”重新提交。" % tid
			_status_label.add_theme_color_override("font_color", Color(0.86, 0.78, 0.56))
	_set_status("任务 %s 已取消（未写入任何资源槽/结果图册）。" % tid, false)
	_refresh_task_buttons()
	_refresh_history()


# ── 结果与回填 ───────────────────────────────────────────────

func _load_tex(path: String) -> Texture2D:
	var p := path
	if not (p.begins_with("/") or (p.length() > 2 and p[1] == ":")):
		p = ProjectSettings.globalize_path(p)
	if not FileAccess.file_exists(p):
		return null
	var img := Image.new()
	if img.load(p) != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


func _show_result(result: Dictionary, update_info: bool) -> void:
	var image_path := str(result.get("image_path", ""))
	var text := str(result.get("text", ""))
	var model_path := str(result.get("model_path", ""))
	_result_texture = _load_tex(image_path) if image_path != "" else null
	if _result_thumb != null:
		_result_thumb.texture = _result_texture
	if _result_info != null and update_info:
		var lines: Array[String] = []
		if text != "":
			lines.append("文本结果：\n" + text)
		if image_path != "":
			lines.append("图片：%s" % image_path)
			if _result_texture == null:
				lines.append("（预览图读取失败：文件可能不存在或格式特殊，但路径已记录）")
		if model_path != "":
			lines.append("3D 模型：%s（GLB，%d 字节）" % [model_path, int(result.get("size_bytes", 0))])
		lines.append("服务商 / 模型：%s / %s" % [str(result.get("provider", "")), str(result.get("model", ""))])
		if bool(result.get("simulated", false)):
			if model_path != "":
				lines.append("来源：本地模拟器（占位方块 GLB，不冒充真实 3D 生成）")
			else:
				lines.append("来源：本地模拟器（带底边斜纹，不冒充真实 AI 作品）")
		else:
			lines.append("来源：真实联网 AI（%s）" % str(result.get("task_type", "")))
		lines.append("任务：%s ｜ 耗时：%d ms" % [str(result.get("task_id", "")), int(result.get("elapsed_ms", 0))])
		if not _last_result_record.is_empty():
			lines.append("已登记结果记录：%s（可到提示词卡「结果回填」查看）" % str(_last_result_record.get("id", "")))
		if not _last_vector_backfill.is_empty():
			if bool(_last_vector_backfill.get("ok", false)):
				lines.append("已自动登记到矢量资产：%s（%s）✓ 可回「建模·烘焙 → 矢量设定（可选）」预览" % [str(_last_vector_backfill.get("asset_name", "")), str(_last_vector_backfill.get("asset_id", ""))])
			else:
				lines.append("自动登记到矢量资产失败：%s（可在矢量设定页手动导入模型）" % str(_last_vector_backfill.get("error", "未知原因")))
		_result_info.text = "\n".join(lines)


func _refresh_result_info_written() -> void:
	if _result_info == null or _last_result.is_empty():
		return
	_show_result(_last_result, true)
	if _slot_edit != null and _slot_edit.text.strip_edges() != "":
		_result_info.text += "\n已写入资源槽：%s ✓（来源链已记录）" % _slot_edit.text.strip_edges()


func _refresh_result_buttons() -> void:
	if _backfill_btn == null:
		return
	var has_image := not _last_result.is_empty() and str(_last_result.get("image_path", "")) != ""
	var card_id := str(_ctx.get("card_id", ""))
	if _backfill_btn != null:
		_backfill_btn.disabled = not (has_image and card_id != "" and _artpack != null and _last_result_record.is_empty())
		_backfill_btn.text = "已登记到卡结果图册 ✓" if not _last_result_record.is_empty() else "登记到卡结果图册"
	if _write_slot_btn != null:
		var slot := _slot_edit.text.strip_edges() if _slot_edit != null else ""
		var can_write := has_image and slot != "" and not _last_result_written and (not _last_result_record.is_empty() or card_id == "")
		_write_slot_btn.disabled = not can_write
		_write_slot_btn.text = "已写入资源槽 ✓" if _last_result_written else "写入目标资源槽"


func _on_backfill_pressed() -> void:
	programmatic_apply_result_to_card(_last_result_task_id)


func _on_write_slot_pressed() -> void:
	programmatic_write_result_to_slot(_last_result_task_id, _slot_edit.text.strip_edges())


func programmatic_apply_result_to_card(task_id: String) -> Dictionary:
	if _artpack == null:
		return {"ok": false, "error": "缺少资源包面板引用"}
	var result := _resolve_result(task_id)
	if result.is_empty():
		var e := "没有可登记的结果：先生成一张图（润色任务只出文字，不能登记为结果图）。"
		_set_status(e, true)
		return {"ok": false, "error": e}
	var card_id := str(_ctx.get("card_id", ""))
	if card_id == "":
		var e2 := "当前 AI 窗口没有绑定提示词卡。下一步：回到提示词库选一张卡 → 使用视图点“用 AI 生成…”，再回来登记。"
		_set_status(e2, true)
		return {"ok": false, "error": e2}
	if str(result.get("image_path", "")) == "":
		var e3 := "这个任务只返回文字，没有图片，不能登记为结果图。下一步：把润色文本贴到正向提示词框，再提交文生图。"
		_set_status(e3, true)
		return {"ok": false, "error": e3}
	if not _last_result_record.is_empty() and _last_result_task_id == str(result.get("task_id", "")):
		return {"ok": true, "already": true, "record": _last_result_record}
	var add_res: Dictionary = _artpack.call("programmatic_add_ai_result", card_id, result, (_ctx.get("values", {}) as Dictionary), "", _slot_edit.text.strip_edges())
	if not bool(add_res.get("ok", false)):
		_set_status("登记失败：%s" % str(add_res.get("error", "")), true)
		return add_res
	_last_result_record = add_res.get("record", {})
	_last_result = result.duplicate(true)
	_last_result_task_id = str(result.get("task_id", ""))
	_show_result(result, true)
	_refresh_result_buttons()
	_set_status("已登记到提示词卡《%s》结果图册（%s）。可继续点“写入目标资源槽”，或到提示词卡「结果回填」查看来源链。" % [str(_ctx.get("card_title", card_id)), str(_last_result_record.get("id", ""))], false)
	return {"ok": true, "record": _last_result_record}


func _write_result_to_slot(task_id: String, slot: String) -> Dictionary:
	if _artpack == null:
		return {"ok": false, "error": "缺少资源包面板引用"}
	if slot.strip_edges() == "":
		return {"ok": false, "error": "没有目标槽位：在「目标槽位」填一个槽位 key（如 role_ahe），或从提示词卡/资源槽页带入。"}
	var result := _resolve_result(task_id)
	if result.is_empty():
		return {"ok": false, "error": "没有可写入的结果图"}
	var image_path := str(result.get("image_path", ""))
	if image_path == "":
		return {"ok": false, "error": "这个任务只返回文字，没有图片可写入资源槽"}
	var card_id := str(_ctx.get("card_id", ""))
	# 有提示词卡：先确保登记为结果记录，再走统一写入槽位（带来源链）
	if card_id != "":
		if _last_result_record.is_empty() or _last_result_task_id != str(result.get("task_id", "")):
			var a: Dictionary = _artpack.call("programmatic_add_ai_result", card_id, result, (_ctx.get("values", {}) as Dictionary), "", slot)
			if not bool(a.get("ok", false)):
				return {"ok": false, "error": str(a.get("error", "登记结果失败"))}
			_last_result_record = a.get("record", {})
			_last_result_task_id = str(result.get("task_id", ""))
			_last_result = result.duplicate(true)
		var rid := str(_last_result_record.get("id", ""))
		var w: Dictionary = _artpack.call("programmatic_write_result_to_slot", card_id, rid, slot)
		if bool(w.get("ok", false)):
			_last_result_written = true
			_last_result_record = w.get("result", _last_result_record)
			_refresh_result_buttons()
			_refresh_result_info_written()
			_set_status("已把 AI 结果图写入资源槽 %s，来源链已记录。下一步：到资源槽页查看替换效果，或继续生成下一张。" % slot, false)
		_refresh_result_buttons()
		return w
	# 没有绑定卡：直接写入指定槽位
	var imp: Dictionary = _artpack.call("programmatic_import_slot", slot, image_path)
	if bool(imp.get("ok", false)):
		_last_result_written = true
		_refresh_result_buttons()
		_set_status("已把 AI 结果图写入资源槽 %s（%s）" % [slot, str(imp.get("inner", image_path))], false)
		return {"ok": true, "slot_key": slot, "slot_path": str(imp.get("inner", "")), "import": imp}
	_set_status("写入资源槽 %s 失败：%s" % [slot, str(imp.get("error", "槽位不存在或导入失败"))], true)
	return {"ok": false, "error": str(imp.get("error", "槽位不存在或导入失败"))}


func programmatic_write_result_to_slot(task_id: String, slot: String = "") -> Dictionary:
	var use_slot := slot if slot != "" else (_slot_edit.text.strip_edges() if _slot_edit != null else "")
	return _write_result_to_slot(task_id, use_slot)


func _resolve_result(task_id: String) -> Dictionary:
	if task_id != "" and task_id == _last_result_task_id and not _last_result.is_empty():
		return _last_result
	if task_id != "":
		var t: Dictionary = bridge.get_task(task_id)
		if str(t.get("state", "")) == "succeeded":
			return t.get("result", {})
	if not _last_result.is_empty() and task_id == "":
		return _last_result
	return {}


# ── 历史任务 ─────────────────────────────────────────────────

func _refresh_task_buttons() -> void:
	if _submit_btn == null:
		return
	var cur_running := false
	if _current_task_id != "":
		var st := str(bridge.get_task(_current_task_id).get("state", ""))
		cur_running = st in ["queued", "running", "retrying"]
	_submit_btn.disabled = cur_running
	_cancel_btn.disabled = not cur_running
	_retry_btn.disabled = _last_failed_task_id == ""


func _refresh_history() -> void:
	if _task_list == null:
		return
	_task_list.clear()
	var tasks: Array = bridge.list_tasks()
	for t in tasks:
		var mark := "▶ " if str(t.get("id", "")) == _current_task_id else ""
		var line := "%s%s · %s · %s/%s · %s" % [mark, str(t.get("id", "")), str(t.get("state_label", "")), str(t.get("provider", "")), str(t.get("model", "")), str(t.get("task_type_label", ""))]
		if str(t.get("state", "")) == "failed":
			line += " · " + str((t.get("error", {}) as Dictionary).get("code", ""))
		_task_list.add_item(line)
		_task_list.set_item_metadata(_task_list.item_count - 1, str(t.get("id", "")))
		var tip := str(t.get("message", ""))
		if str(t.get("state", "")) == "failed":
			tip = str((t.get("error", {}) as Dictionary).get("message", ""))
		_task_list.set_item_tooltip(_task_list.item_count - 1, tip)


func _on_task_selected(index: int) -> void:
	if index < 0 or index >= _task_list.item_count:
		return
	_show_task_detail(str(_task_list.get_item_metadata(index)))


func programmatic_select_task(tid: String) -> Dictionary:
	_show_task_detail(tid)
	return bridge.get_task(tid)


func _show_task_detail(tid: String) -> void:
	var t: Dictionary = bridge.get_task(tid)
	if t.is_empty():
		return
	var st := str(t.get("state", ""))
	if st == "succeeded":
		var res: Dictionary = (t.get("result", {}) as Dictionary).duplicate(true)
		_last_result = res
		_last_result_task_id = tid
		_last_result_written = false
		_last_result_record = {}
		_last_vector_backfill = {}
		var card_id := str(_ctx.get("card_id", ""))
		if card_id != "" and _artpack != null:
			var arr: Array = _artpack.call("programmatic_result_list", card_id)
			for r in arr:
				if str(r.get("ai_task_id", "")) == tid:
					_last_result_record = r
					_last_result_written = bool(r.get("slot_written", false))
					break
		_show_result(res, true)
		if _result_info != null:
			_result_info.text = "历史任务 %s：\n%s" % [tid, _result_info.text]
		_progress.value = 100 if str(res.get("task_type", "")) != "" else 0
	elif st == "failed" or st == "cancelled":
		_last_failed_task_id = tid
		_result_info.text = "历史任务 %s（%s）\n%s" % [tid, str(t.get("state_label", "")), str(t.get("message", ""))]
		_result_texture = null
		if _result_thumb != null:
			_result_thumb.texture = null
	elif st in ["running", "queued", "retrying"]:
		_result_info.text = "任务 %s 正在执行：%s（%d%%）" % [tid, str(t.get("message", "")), int(float(t.get("progress", 0.0)) * 100.0)]
	_refresh_task_buttons()
	_refresh_result_buttons()


func programmatic_get_summary() -> Dictionary:
	var provs: Dictionary = {}
	for pid in bridge.adapter_ids():
		var cfg: Dictionary = (_settings.get("providers", {}) as Dictionary).get(pid, {})
		provs[pid] = {"model": str(cfg.get("model", "")), "api_key_masked": Settings.mask_key(str(cfg.get("api_key", ""))), "api_key_set": str(cfg.get("api_key", "")).strip_edges() != ""}
	return {
		"visible": visible, "provider": _form_provider, "saved_provider": str(_settings.get("provider", "")),
		"task_type": _task_type_selected(), "context": _ctx.duplicate(true), "current_task_id": _current_task_id,
		"last_result_task_id": _last_result_task_id, "last_result_written": _last_result_written,
		"last_result_record_id": str(_last_result_record.get("id", "")),
		"last_vector_backfill": _last_vector_backfill.duplicate(true),
		"tasks": bridge.list_tasks(),
		"providers": provs, "settings_path": Settings.DEFAULT_DATA_PATH,
		"auto_backfill": _auto_backfill_check.button_pressed if _auto_backfill_check != null else false,
		"auto_write_slot": _auto_slot_check.button_pressed if _auto_slot_check != null else false,
	}


func programmatic_wait_task(tid: String, timeout_sec: float = 12.0) -> Dictionary:
	var deadline := Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		var t: Dictionary = bridge.get_task(tid)
		if str(t.get("state", "")) in TERMINAL_STATES:
			return t
		if not is_inside_tree():
			break
		await get_tree().process_frame
	return bridge.get_task(tid)