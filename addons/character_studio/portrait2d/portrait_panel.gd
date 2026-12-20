extends Window
## CharacterStudio v3.1 · 2D 立绘分层试点面板（PortraitPanel）
## 载入 portrait.json 分层包 → 切表情 / 口型 / 眨眼 → 实时合成透明底预览 → 导出可移植分层包。
## 也可单独运行：
##   godot --path <project> --script res://addons/character_studio/portrait2d/portrait_panel_runner.gd（或挂到场景里当 Window）
## 只读写本地文件，不调用在线服务；PSD/Inochi2D/iki 等外部源需先导出分层 PNG + portrait.json（见 README）。

const PortraitSpec := preload("res://addons/character_studio/portrait2d/portrait_spec.gd")
const PortraitComposer := preload("res://addons/character_studio/portrait2d/portrait_composer.gd")

@export var package_dir := ""
@export var export_dir := "user://portrait_panel_export"
@export var auto_load := true

var spec: Dictionary = {}
var base_dir := ""
var current_expression := "neutral"
var current_mouth := "closed"
var current_blink := false
var last_error := ""
var last_result: Dictionary = {}

var _expr_opt: OptionButton = null
var _mouth_opt: OptionButton = null
var _blink_chk: CheckBox = null
var _preview: TextureRect = null
var _info: Label = null
var _status: Label = null
var _built := false


func _ready() -> void:
	if not _built:
		_build_ui()
	if auto_load and package_dir != "":
		load_package(package_dir)


func _build_ui() -> void:
	_built = true
	title = "CharacterStudio · 2D 立绘分层试点"
	min_size = Vector2i(880, 640)
	size = Vector2i(980, 720)
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	root.add_child(head)
	head.add_child(_mk_label("表情："))
	_expr_opt = OptionButton.new()
	_expr_opt.custom_minimum_size = Vector2(130, 0)
	_expr_opt.item_selected.connect(_on_expr_changed)
	head.add_child(_expr_opt)
	head.add_child(_mk_label("口型："))
	_mouth_opt = OptionButton.new()
	_mouth_opt.custom_minimum_size = Vector2(110, 0)
	_mouth_opt.item_selected.connect(_on_mouth_changed)
	head.add_child(_mouth_opt)
	_blink_chk = CheckBox.new()
	_blink_chk.text = "闭眼（眨眼）"
	_blink_chk.toggled.connect(_on_blink_toggled)
	head.add_child(_blink_chk)
	var btn_export := Button.new()
	btn_export.text = "导出分层包"
	btn_export.pressed.connect(_on_export_pressed)
	head.add_child(btn_export)
	_info = _mk_label("尚未载入立绘包")
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_info)
	var pv_bg := ColorRect.new()
	pv_bg.color = Color(0.10, 0.11, 0.12, 1.0)
	pv_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(pv_bg)
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pv_bg.add_child(_preview)
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status = _mk_label("")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)


func _mk_label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func load_package(dir_res: String) -> bool:
	## 读取 dir_res/portrait.json 并初始化表情/口型列表与预览。
	last_error = ""
	spec = {}
	base_dir = dir_res
	var json_path := dir_res.path_join("portrait.json")
	if not FileAccess.file_exists(json_path):
		last_error = "找不到 portrait.json：%s" % json_path
		_set_status(last_error, true)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not (parsed is Dictionary):
		last_error = "portrait.json 不是合法 JSON 对象"
		_set_status(last_error, true)
		return false
	var v := PortraitSpec.validate(parsed as Dictionary, dir_res)
	if not bool(v.get("ok", false)):
		last_error = "PortraitSpec 校验失败：%s" % str(v.get("blocks", []))
		_set_status(last_error, true)
		return false
	spec = v["normalized"] as Dictionary
	_populate_options()
	refresh_preview()
	return true


func _populate_options() -> void:
	var exprs: Array = ["neutral"]
	var ex_map: Variant = spec.get("expressions", {})
	if ex_map is Dictionary:
		for k in (ex_map as Dictionary).keys():
			if not (String(k) in exprs):
				exprs.append(String(k))
	_expr_opt.clear()
	for i in range(exprs.size()):
		_expr_opt.add_item(String(exprs[i]), i)
	var ei := exprs.find(current_expression)
	if ei < 0:
		ei = 0
		current_expression = "neutral"
	_expr_opt.select(ei)
	var mouths: Array = ["closed"]
	var mo_map: Variant = spec.get("visemes", {})
	if mo_map is Dictionary:
		for k in (mo_map as Dictionary).keys():
			if not (String(k) in mouths):
				mouths.append(String(k))
	_mouth_opt.clear()
	for i in range(mouths.size()):
		_mouth_opt.add_item(String(mouths[i]), i)
	var mi := mouths.find(current_mouth)
	if mi < 0:
		mi = 0
		current_mouth = "closed"
	_mouth_opt.select(mi)
	_blink_chk.set_pressed_no_signal(current_blink)


func refresh_preview() -> Dictionary:
	## 重新合成当前状态；返回 compose 结果。
	if spec.is_empty():
		return {}
	var comp := PortraitComposer.compose(spec, base_dir, current_expression, current_mouth, current_blink)
	last_result = comp
	if _preview != null and bool(comp.get("ok", false)) and comp.get("image") is Image:
		var img: Image = comp["image"] as Image
		_preview.texture = ImageTexture.create_from_image(img)
	var info := "角色：%s ｜ 画布：%s ｜ 图层：%d ｜ 当前：%s / %s / %s" % [String(spec.get("character_id", "")), str(spec.get("canvas", [])), (spec.get("layers", []) as Array).size(), current_expression, current_mouth, ("闭眼" if current_blink else "睁眼")]
	_info.text = info
	var warn: Array = comp.get("warnings", []) if comp.get("warnings", []) is Array else []
	_set_status(("合成成功（已画 %d 层%s）%s" % [(comp.get("drawn_layers", []) as Array).size(), "，使用回退图" if bool(comp.get("used_fallback", false)) else "", ("；提示：" + "；".join(warn.slice(0, 3))) if not warn.is_empty() else ""]) if bool(comp.get("ok", false)) else ("合成失败：%s" % String(comp.get("error", ""))), not bool(comp.get("ok", false)))
	return comp


func _set_status(t: String, is_err: bool = false) -> void:
	if _status != null:
		_status.text = t
		_status.add_theme_color_override("font_color", Color(0.88, 0.55, 0.48) if is_err else Color(0.75, 0.8, 0.76))


func _on_expr_changed(i: int) -> void:
	if _expr_opt != null and i >= 0:
		current_expression = _expr_opt.get_item_text(i)
		refresh_preview()


func _on_mouth_changed(i: int) -> void:
	if _mouth_opt != null and i >= 0:
		current_mouth = _mouth_opt.get_item_text(i)
		refresh_preview()


func _on_blink_toggled(on: bool) -> void:
	current_blink = on
	refresh_preview()


func _on_export_pressed() -> void:
	export_layered_package()


func export_layered_package(out_dir: String = "") -> Dictionary:
	## 把当前包导出到 export_dir（或指定目录）；返回 export_package 结果并更新状态栏。
	var od := out_dir if out_dir != "" else export_dir
	if spec.is_empty():
		_set_status("尚未载入立绘包，无法导出", true)
		return {"ok": false, "error": "尚未载入立绘包"}
	var r := PortraitComposer.export_package(spec, base_dir, od, false)
	_set_status("导出完成：%s（图层 %d，预览 %s）" % [od, (r.get("copied_layers", []) as Array).size(), ("已保存" if bool(r.get("ok", false)) else "失败")] if bool(r.get("ok", false)) else ("导出失败：%s" % String(r.get("error", ""))), not bool(r.get("ok", false)))
	return r