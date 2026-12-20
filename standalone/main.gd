extends Control

## CharacterStudio 独立预览工程。
## 双击运行：四向播放 / 单步 / 变速 / 锚点脚圈；方向键切向，空格播放暂停。
## 命令行：--headless -- --check  → 只做模板校验并打印结果（0 = 通过）。

const SCALE := 4
var _tpl: Dictionary = {}
var _role: Dictionary = {}
var _actions: Array = []
var _sheets: Dictionary = {}
var _atlas: AtlasTexture
var _preview: TextureRect
var _overlay: Control
var _label: Label
var _info: RichTextLabel
var _dir := "down"
var _action := 0
var _frame := 0
var _playing := true
var _speed := 1.0
var _timer := 0.0
var _show_guides := true

func _ready() -> void:
	_tpl = _read("res://rig/human_std.json")
	_role = _read("res://rig/roles/ahe.json")
	_actions = _tpl.get("actions", [])
	if OS.get_cmdline_user_args().has("--check"):
		var code := _check()
		get_tree().quit(code)
		return
	_build()
	_load_sheet()
	_apply()

func _read(path: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return j.data if j.data is Dictionary else {}

func _check() -> int:
	var errs: Array[String] = []
	var acts: Array = _tpl.get("actions", [])
	var total := 0
	for a in acts:
		total += int(a.get("frames", 0))
		if int(a.get("frames", 0)) < 2:
			errs.append("%s 帧数 < 2" % a.get("id", "?"))
		if int(a.get("fps", 0)) <= 0:
			errs.append("%s fps <= 0" % a.get("id", "?"))
		for part in a.get("motion", {}):
			if a["motion"][part].size() != int(a.get("frames", 0)):
				errs.append("%s.%s 关键帧数不一致" % [a.get("id", "?"), part])
	if acts.size() < 20:
		errs.append("动作不足 20：%d" % acts.size())
	if total * 4 < 200:
		errs.append("四向总帧数不足 200：%d" % (total * 4))
	var sheets := 0
	for d in ["down", "up", "left", "right"]:
		if FileAccess.file_exists("res://rig/ahe_%s.png" % d):
			sheets += 1
	if sheets < 4:
		errs.append("精灵表不全：%d/4" % sheets)
	print("CharacterStudio standalone check")
	print("  模板 %s · 动作 %d · 每向 %d 帧 · 四向 %d 帧 · 表 %d/4" % [
		_tpl.get("id", "?"), acts.size(), total, total * 4, sheets])
	for e in errs:
		print("  - " + e)
	print("  结果：" + ("通过" if errs.is_empty() else "失败"))
	return 0 if errs.is_empty() else 1

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#1b1f1c")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 24
	v.offset_top = 16
	v.offset_right = -24
	v.offset_bottom = -16
	add_child(v)

	var title := Label.new()
	title.text = "CharacterStudio · 角色动作工作台（独立预览）"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#e9e2d2"))
	v.add_child(title)

	var bar := HBoxContainer.new()
	v.add_child(bar)
	_label = Label.new()
	_label.add_theme_color_override("font_color", Color("#e9e2d2"))
	bar.add_child(_label)
	var play := Button.new()
	play.text = "播放 / 暂停（空格）"
	play.pressed.connect(func(): _playing = not _playing)
	bar.add_child(play)
	var step := Button.new()
	step.text = "单步（→）"
	step.pressed.connect(func(): _frame += 1; _apply())
	bar.add_child(step)
	var slower := Button.new()
	slower.text = "− 速度"
	slower.pressed.connect(func(): _speed = maxf(0.25, _speed - 0.25))
	bar.add_child(slower)
	var faster := Button.new()
	faster.text = "+ 速度"
	faster.pressed.connect(func(): _speed = minf(2.0, _speed + 0.25))
	bar.add_child(faster)
	var guide := CheckBox.new()
	guide.text = "锚点/脚圈"
	guide.button_pressed = true
	guide.toggled.connect(func(on): _show_guides = on; _overlay.queue_redraw())
	bar.add_child(guide)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(64 * SCALE + 40, 96 * SCALE + 40)
	row.add_child(stage)
	_preview = TextureRect.new()
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.position = Vector2(20, 20)
	_preview.size = Vector2(64 * SCALE, 96 * SCALE)
	stage.add_child(_preview)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_guides)
	stage.add_child(_overlay)

	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(_info)
	_report()

func _report() -> void:
	var s := PackedStringArray()
	s.append("[b]角色[/b] %s（%s）" % [_role.get("name", "?"), _role.get("id", "?")])
	s.append("[b]模板[/b] %s · schema v%d · %d 动作" % [_tpl.get("id", "?"), int(_tpl.get("schemaVersion", 0)), _actions.size()])
	s.append("[b]方向[/b] 方向键切换（%s）" % _dir)
	s.append("")
	for i in range(_actions.size()):
		var a: Dictionary = _actions[i]
		var mark := "▶ " if i == _action else "   "
		s.append("%s%s · %d 帧 · %d fps%s" % [mark, a.get("id", "?"), int(a.get("frames", 0)), int(a.get("fps", 0)), "（可选）" if bool(a.get("optional", false)) else ""])
	_info.text = "\n".join(s)

func _load_sheet() -> void:
	var path := "res://rig/ahe_%s.png" % _dir
	_atlas = AtlasTexture.new()
	_atlas.atlas = _load_png(path)
	_preview.texture = _atlas

## 优先走导入资源；未导入（例如第一次 headless 直接跑）时用 Image 现读，保证独立工程开箱即看。
func _load_png(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	if FileAccess.file_exists(path):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(path)) == OK:
			return ImageTexture.create_from_image(img)
	return PlaceholderTexture2D.new()

func _apply() -> void:
	if _actions.is_empty():
		return
	_action = clampi(_action, 0, _actions.size() - 1)
	var a: Dictionary = _actions[_action]
	var frames := int(a.get("frames", 1))
	_frame = clampi(_frame, 0, frames - 1)
	_atlas.region = Rect2(_frame * 64, _action * 96, 64, 96)
	_label.text = "%s · %s · %d/%d 帧 · %.2f×　" % [_role.get("name", ""), a.get("id", "?"), _frame + 1, frames, _speed]
	_overlay.queue_redraw()

func _process(delta: float) -> void:
	if not _playing or _actions.is_empty():
		return
	var a: Dictionary = _actions[_action]
	_timer += delta
	if _timer >= 1.0 / maxf(float(a.get("fps", 8)) * _speed, 0.1):
		_timer = 0.0
		_frame += 1
		if _frame >= int(a.get("frames", 1)):
			_frame = 0 if bool(a.get("loop", true)) else int(a.get("frames", 1)) - 1
		_apply()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: _playing = not _playing
			KEY_RIGHT: _frame += 1; _apply()
			KEY_LEFT: _frame -= 1; _apply()
			KEY_DOWN: _action = (_action + 1) % maxi(_actions.size(), 1); _frame = 0; _apply(); _report()
			KEY_UP: _action = (_action - 1 + _actions.size()) % maxi(_actions.size(), 1); _frame = 0; _apply(); _report()
			KEY_TAB:
				var dirs := ["down", "up", "left", "right"]
				_dir = dirs[(dirs.find(_dir) + 1) % 4]
				_load_sheet(); _apply(); _report()

func _draw_guides() -> void:
	if not _show_guides:
		return
	var s := SCALE
	var base := _preview.position
	for i in range(65):
		_overlay.draw_line(base + Vector2(i * s, 0), base + Vector2(i * s, 96 * s), Color(1, 1, 1, 0.05))
	for j in range(97):
		_overlay.draw_line(base + Vector2(0, j * s), base + Vector2(64 * s, j * s), Color(1, 1, 1, 0.05))
	var ax := int(_tpl.get("anchor", {}).get("x", 32))
	var ay := int(_tpl.get("anchor", {}).get("y", 90))
	var p := base + Vector2(ax, ay) * s
	_overlay.draw_line(p + Vector2(-10, 0), p + Vector2(10, 0), Color(1, 0.4, 0.3), 2.0)
	_overlay.draw_line(p + Vector2(0, -10), p + Vector2(0, 10), Color(1, 0.4, 0.3), 2.0)
	_overlay.draw_arc(p + Vector2(0, -2), int(_tpl.get("footRadius", 9)) * s, 0, TAU, 48, Color(1, 0.8, 0.3, 0.5), 1.5)