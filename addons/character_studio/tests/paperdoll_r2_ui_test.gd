extends SceneTree
## 随机人物工坊 R2 · 实窗验收测试（真窗口 1280×720 / 1920×1080）
## 覆盖：R2 动作下拉/播放/逐帧/点中央切帧/方向切换/静态回退/导出动作帧/证据截图/R1 旧档加载与一键迁移
## 用法：
##   godot --path <工程根> --resolution 1280x720 --script res://addons/character_studio/tests/paperdoll_r2_ui_test.gd
##   godot --path <工程根> --resolution 1920x1080 --script res://addons/character_studio/tests/paperdoll_r2_ui_test.gd
## 截图与导出样本输出：res://build/stage_studio/paperdoll_test/r2/screens_<tag>/ 与 ui_export_<tag>/
## 不覆盖 R1 证据（r1/ 目录），不污染用户导出目录（导出后复制样本并删除原目录），测试结束还原用户已保存列表。

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r2"
const SAVED_INDEX := "res://build/stage_studio/paperdoll/saved/index.json"
const EXPORT_ROOT := "res://build/stage_studio/exports/paperdoll"
const ACTIONS := ["stand", "walk", "injured_walk", "injured_hold", "carry", "cane", "raise"]

var _lines: Array[String] = []
var _pass := 0
var _fail := 0
var _statuses: Array = []
var _tag := "1280"
var _shots_dir := ""
var _export_out := ""
var _saved_backup := ""
var _saved_had := false
var _export_root_abs := ""
var _had_export_root := false


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[r2_ui] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		_log("SHOT-FAIL " + name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots_dir))
	var p := ProjectSettings.globalize_path(_shots_dir.path_join(name))
	img.save_png(p)
	_log("SHOT %s %dx%d" % [name, img.get_width(), img.get_height()])


func _rmtree(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	var d := DirAccess.open(abs_path)
	if d == null:
		return
	d.list_dir_begin()
	var nm := d.get_next()
	while nm != "":
		var p := abs_path.path_join(nm)
		if d.current_is_dir():
			_rmtree(p)
		else:
			DirAccess.remove_absolute(p)
		nm = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_path)


func _copy_dir(src_abs: String, dst_abs: String) -> int:
	var n := 0
	var d := DirAccess.open(src_abs)
	if d == null:
		return 0
	DirAccess.make_dir_recursive_absolute(dst_abs)
	d.list_dir_begin()
	var nm := d.get_next()
	while nm != "":
		var sp := src_abs.path_join(nm)
		var dp := dst_abs.path_join(nm)
		if d.current_is_dir():
			n += _copy_dir(sp, dp)
		else:
			if DirAccess.copy_absolute(sp, dp) == OK:
				n += 1
		nm = d.get_next()
	d.list_dir_end()
	return n


func _status_has(sub: String) -> bool:
	for s in _statuses:
		if String(s.get("text", "")).find(sub) >= 0:
			return true
	return false


func _last_status() -> String:
	if _statuses.is_empty():
		return ""
	return String((_statuses[_statuses.size() - 1] as Dictionary).get("text", ""))


func _tex_bytes(t: Texture2D) -> PackedByteArray:
	if t == null:
		return PackedByteArray()
	var img := t.get_image()
	if img == null:
		return PackedByteArray()
	return img.get_data()


func _action_index(pd: Control, aid: String) -> int:
	var opt: OptionButton = pd.get("_action_opt") as OptionButton
	for i in range(1, opt.item_count):
		var m: Variant = opt.get_item_metadata(i)
		if m != null and String(m) == aid:
			return i
	return -1


func _ui_pick_action(pd: Control, aid: String) -> void:
	## 模拟用户在下拉框里选动作（"" = 静态四向）
	var opt: OptionButton = pd.get("_action_opt") as OptionButton
	var idx := 0
	if aid != "":
		idx = _action_index(pd, aid)
	if idx < 0:
		return
	opt.select(idx)
	opt.item_selected.emit(idx)


func _rect_inside(inner: Rect2, outer: Rect2, tol: float = 1.0) -> bool:
	return inner.position.x >= outer.position.x - tol and inner.position.y >= outer.position.y - tol and inner.end.x <= outer.end.x + tol and inner.end.y <= outer.end.y + tol


func _run() -> void:
	var win_size := DisplayServer.window_get_size()
	_tag = "1920" if win_size.x >= 1600 else "1280"
	_shots_dir = OUT.path_join("screens_" + _tag)
	_export_out = OUT.path_join("ui_export_" + _tag)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots_dir))
	_rmtree(ProjectSettings.globalize_path(_export_out))
	_had_export_root = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(EXPORT_ROOT))
	_export_root_abs = ProjectSettings.globalize_path(EXPORT_ROOT)
	# 备份用户已保存列表，并写入一条模拟 R1 旧档（没有 formula_gen 字段）
	var saved_abs := ProjectSettings.globalize_path(SAVED_INDEX)
	_saved_had = FileAccess.file_exists(saved_abs)
	if _saved_had:
		_saved_backup = FileAccess.get_file_as_string(saved_abs)
	DirAccess.make_dir_recursive_absolute(saved_abs.get_base_dir())
	var old_spec: Dictionary = CharacterSpec.export_dict(CharacterFactory.make_from_preset("round_aunt", 20261220))
	old_spec.erase("formula_gen")
	var old_hash := CharacterSpec.state_hash(old_spec)
	var legacy_index := {"version": 1, "items": [{"name": "R1旧档圆脸妇人", "hash": old_hash, "spec": old_spec}]}
	var fw := FileAccess.open(saved_abs, FileAccess.WRITE)
	if fw != null:
		fw.store_string(JSON.stringify(legacy_index, "  ", true, true))
		fw.close()
	await _run_gui(win_size)
	# 还原用户已保存列表
	if _saved_had:
		var fr := FileAccess.open(saved_abs, FileAccess.WRITE)
		if fr != null:
			fr.store_string(_saved_backup)
			fr.close()
	else:
		if FileAccess.file_exists(saved_abs):
			DirAccess.remove_absolute(saved_abs)
	_finish()


func _run_gui(win_size: Vector2i) -> void:
	_log("=== 0. 启动真窗口 %dx%d ===" % [win_size.x, win_size.y])
	var wr := RootScript.new()
	wr.set("plugin_dir", "res://addons/character_studio")
	root.add_child(wr)
	wr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _frames(10)
	wr.call("show_tab", 4)
	await _frames(10)
	var pd_raw: Variant = wr.call("get_paperdoll_panel")
	_check(pd_raw != null, "第五入口随机人物工坊面板可创建")
	if pd_raw == null:
		return
	var pd: Control = pd_raw as Control
	pd.connect("status_message", func(t: String, e: bool): _statuses.append({"text": t, "error": e}))
	await _frames(6)
	var prev: Control = pd.get("_preview") as Control
	var pd_rect: Rect2 = pd.get_global_rect()
	var vp_size: Vector2 = root.get_visible_rect().size
	var vp_rect := Rect2(Vector2.ZERO, vp_size)
	_log("真实窗口 %dx%d / 逻辑视口 %.0f×%.0f" % [win_size.x, win_size.y, vp_size.x, vp_size.y])
	_check(pd_rect.size.x > 0 and pd_rect.size.y > 0, "随机人物工坊面板可见且有尺寸", str(pd_rect))

	# ---------- 1. 布局：R2 动作控件与预览尺寸 ----------
	_log("=== 1. R2 布局与控件 ===")
	var opt: OptionButton = pd.get("_action_opt") as OptionButton
	var btn_play: Button = pd.get("_btn_play") as Button
	var btn_prev: Button = pd.get("_btn_frame_prev") as Button
	var btn_next: Button = pd.get("_btn_frame_next") as Button
	var lbl: Label = pd.get("_lbl_frame") as Label
	var btn_exp: Button = pd.get("_btn_export_action") as Button
	var scale_opt: OptionButton = pd.get("_export_scale_opt") as OptionButton
	var dir_edit: LineEdit = pd.get("_export_dir_edit") as LineEdit
	var btn_exp_all: Button = pd.get("_btn_export_all") as Button
	var widgets_list: Array = [opt, btn_play, btn_prev, btn_next, lbl, btn_exp, scale_opt, dir_edit, btn_exp_all]
	_check(opt != null and btn_play != null and btn_prev != null and btn_next != null and lbl != null and btn_exp != null and scale_opt != null and dir_edit != null and btn_exp_all != null, "R2 动作与导出控件全部创建（下拉/播放/逐帧/帧号/导出动作帧/导出比例/导出目录/导出全部动作）")
	if opt == null or btn_play == null or btn_prev == null or btn_next == null or lbl == null or btn_exp == null or scale_opt == null or dir_edit == null or btn_exp_all == null:
		return
	_check(scale_opt.item_count == 4 and scale_opt.get_selected_id() == 1 and scale_opt.get_item_text(0) == "1×" and scale_opt.get_item_text(3) == "4×", "导出比例下拉 4 项（1×/2×/3×/4×），默认 1×", "id=%d count=%d" % [scale_opt.get_selected_id(), scale_opt.item_count])
	_check(dir_edit.text == CsPaths.PAPERDOLL_EXPORTS_DIR and btn_exp_all.text.find("全部") >= 0, "动作导出目录默认指向 build/stage_studio/exports/paperdoll；有【导出全部 7 个动作】按钮", dir_edit.text)
	_check(opt.item_count == 8, "动作下拉 8 项：静态四向 + 7 套动作", "count=%d" % opt.item_count)
	_check(opt.get_item_text(0) == "静态四向" and String(opt.get_item_metadata(1)) == "stand" and String(opt.get_item_metadata(7)) == "raise", "动作下拉第 1 项静态四向、第 2..8 项为 7 套动作（顺序 stand→raise）", opt.get_item_text(0) + " / " + opt.get_item_text(1) + " … " + opt.get_item_text(7))
	var widgets_ok := true
	var out_bad: Array = []
	for w in widgets_list:
		var wc: Control = w as Control
		if not wc.is_visible_in_tree():
			widgets_ok = false
			out_bad.append("不可见")
		var wr_rect: Rect2 = wc.get_global_rect()
		if not _rect_inside(wr_rect, vp_rect, 2.0):
			widgets_ok = false
			out_bad.append("%s 越出视口 %s" % [wc.name, str(wr_rect)])
	_check(widgets_ok, "R2 动作控件全部可见且落在窗口内（1280/1920 不溢出）", str(out_bad))
	var pr: Rect2 = prev.get_global_rect()
	_check(pr.size.x >= 300.0 and pr.size.y >= 280.0, "中间预览区尺寸不因新控件变小（宽≥300 高≥280）", "%.0f×%.0f @ %s" % [pr.size.x, pr.size.y, str(pr.position)])
	_check(pr.position.y >= 0.0 and pr.end.y <= vp_size.y + 1.0, "中间预览区完整落在窗口内", "bottom=%.0f win_h=%.0f" % [pr.end.y, vp_size.y])
	_check(btn_exp.get_global_rect().end.x <= vp_size.x + 1.0, "顶部【导出动作帧】按钮在窗口右边界内", "right=%.0f win_w=%.0f" % [btn_exp.get_global_rect().end.x, vp_size.x])

	# ---------- 2. 初始静态模式（R1 兼容） ----------
	_log("=== 2. 初始静态四向（R1 兼容） ===")
	_check(String(pd.call("get_current_action")) == "" and not bool(prev.call("is_animation_mode")), "初始为静态四向模式（不破坏 R1 默认视图）")
	_check(lbl.text == "静态" and btn_play.text == "▶ 播放" and btn_prev.disabled and btn_next.disabled, "静态模式：帧号标签=静态、播放=▶ 播放、逐帧按钮禁用", "%s / %s / prev_disabled=%s" % [lbl.text, btn_play.text, str(btn_prev.disabled)])
	var texs: Dictionary = pd.call("get_preview_textures")
	var tex_bad: Array = []
	for d in ["down", "up", "left", "right"]:
		if not texs.has(d) or texs[d] == null or (texs[d] as Texture2D).get_width() != 192 or (texs[d] as Texture2D).get_height() != 288:
			tex_bad.append(d)
	_check(tex_bad.is_empty(), "静态四向预览纹理 192×288 全部保留（R1 兼容）", str(tex_bad))
	await _shot("01_static_overview.png")
	var static_down_bytes := _tex_bytes(texs.get("down"))

	# ---------- 3. R1 旧存档只读兼容 + 一键迁移 ----------
	_log("=== 3. R1 旧存档加载兼容与一键迁移 ===")
	var migrate_btn: Button = pd.get("_btn_migrate") as Button
	var legacy_loaded: Dictionary = pd.call("load_saved_index", 0)
	await _frames(8)
	_check(not legacy_loaded.is_empty() and not legacy_loaded.has("formula_gen") and (legacy_loaded.get("params", {}) as Dictionary).size() == 67 and (legacy_loaded.get("slots", {}) as Dictionary).size() == 77, "载入模拟 R1 旧档：67 参数 / 77 槽位完整保留，无 formula_gen", "params=%d slots=%d" % [(legacy_loaded.get("params", {}) as Dictionary).size(), (legacy_loaded.get("slots", {}) as Dictionary).size()])
	_check(_status_has("R1 旧存档") and _status_has("只读兼容"), "状态栏提示“已载入 R1 旧存档（只读兼容）…外观按 R2 新人体公式重绘”", _last_status())
	_check(migrate_btn != null and migrate_btn.visible, "检测到旧档后出现【迁移当前 R1 旧档为 R2】按钮")
	var states_before: int = _statuses.size()
	var mig_ok: bool = bool(pd.call("migrate_current_from_r1"))
	await _frames(6)
	var spec_now: Dictionary = pd.get("_spec") as Dictionary
	_check(mig_ok and int(spec_now.get("formula_gen", 0)) == CharacterSpec.FORMULA_GEN, "点迁移：formula_gen 升级为 2", "formula_gen=%s" % str(spec_now.get("formula_gen", "")))
	_check(not migrate_btn.visible and _status_has("已迁移为 R2 新档"), "迁移后迁移按钮隐藏，状态栏提示已迁移为 R2 新档", _last_status())
	_check((spec_now.get("params", {}) as Dictionary).size() == 67 and (spec_now.get("slots", {}) as Dictionary).size() == 77, "迁移后 67 参数 / 77 槽位保留")
	var saved_ok: bool = bool(pd.call("save_current"))
	await _frames(4)
	var idx_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(SAVED_INDEX)))
	var idx_ok := false
	if idx_parsed is Dictionary:
		var items: Array = (idx_parsed as Dictionary).get("items", [])
		if items.size() >= 1 and items[0] is Dictionary:
			var sp0: Dictionary = (items[0] as Dictionary).get("spec", {})
			idx_ok = int(sp0.get("formula_gen", 0)) == CharacterSpec.FORMULA_GEN
	_check(saved_ok and idx_ok, "保存后已保存列表条目带 formula_gen=2（迁移落盘）")
	# 切回清瘦少年 + 种子 20261220 继续动作测试（避免旧档圆脸妇人影响默认证据）
	var preset_btns0: Dictionary = pd.get("_preset_buttons")
	if preset_btns0.has("clean_youth"):
		(preset_btns0["clean_youth"] as Button).emit_signal("pressed")
		await _frames(8)
	var seed_edit: LineEdit = pd.get("_seed_edit") as LineEdit
	var btn_seed_apply: Button = pd.get("_btn_seed_apply") as Button
	if seed_edit != null and btn_seed_apply != null:
		seed_edit.text = "20261220"
		btn_seed_apply.emit_signal("pressed")
		await _frames(10)
	_check(String(pd.call("get_current_action")) == "" and String((pd.get("_spec") as Dictionary).get("archetype", "")) == "clean_youth" and int((pd.get("_spec") as Dictionary).get("seed", 0)) == 20261220, "换回清瘦少年 + 种子 20261220 后仍处于静态四向模式", "%s / %s" % [String((pd.get("_spec") as Dictionary).get("archetype", "")), str((pd.get("_spec") as Dictionary).get("seed", 0))])

	# ---------- 4. 选动作与逐帧 ----------
	_log("=== 4. 选动作、逐帧、点中央切帧 ===")
	_ui_pick_action(pd, "walk")
	await _frames(6)
	var anim_tex: Dictionary = pd.call("get_animation_textures")
	_check(String(pd.call("get_current_action")) == "walk" and int(pd.call("get_current_frame")) == 0, "下拉选「普通行走」→ 动作=walk、帧=0", "%s#%d" % [String(pd.call("get_current_action")), int(pd.call("get_current_frame"))])
	_check(bool(prev.call("is_animation_mode")), "预览控件切到动作帧模式")
	_check(lbl.text == "1/6 · 8fps" and btn_play.text == "▶ 播放" and not btn_prev.disabled and not btn_next.disabled, "动作模式：标签 1/6 · 8fps、播放=▶ 播放、逐帧按钮启用", lbl.text)
	var anim_dirs_ok := true
	for d in ["down", "up", "left", "right"]:
		if not anim_tex.has(d) or not (anim_tex[d] is Array) or (anim_tex[d] as Array).size() < 1:
			anim_dirs_ok = false
	_check(anim_dirs_ok, "动作模式首次切动作：四向第 0 帧都已渲染（缩略图即时更新）", str(anim_tex.keys()))
	_check((anim_tex.get("down", []) as Array).size() == 6, "当前方向 down 的 6 帧全部渲染并缓存", "down=%d" % (anim_tex.get("down", []) as Array).size())
	var frame_bad: Array = []
	var down_hashes: Dictionary = {}
	for i in range(6):
		var t: Texture2D = (anim_tex["down"] as Array)[i]
		if t == null or t.get_width() != 192 or t.get_height() != 288:
			frame_bad.append("down#%d" % i)
		else:
			down_hashes[hash(_tex_bytes(t))] = true
	_check(frame_bad.is_empty() and down_hashes.size() >= 4, "正面 6 帧纹理均 192×288 且至少 4 种不同画面（真动画帧）", "unique=%d %s" % [down_hashes.size(), str(frame_bad)])
	# 逐帧按钮
	btn_next.emit_signal("pressed")
	await _frames(3)
	_check(int(pd.call("get_current_frame")) == 1 and int(prev.get("frame_index")) == 1 and lbl.text == "2/6 · 8fps", "点【›】：帧 0→1，预览帧号同步，标签 2/6 · 8fps", "%d / %d / %s" % [int(pd.call("get_current_frame")), int(prev.get("frame_index")), lbl.text])
	await _shot("02_walk_down_frame2.png")
	btn_prev.emit_signal("pressed")
	await _frames(3)
	_check(int(pd.call("get_current_frame")) == 0, "点【‹】：帧 1→0")
	btn_prev.emit_signal("pressed")
	await _frames(3)
	_check(int(pd.call("get_current_frame")) == 5 and lbl.text == "6/6 · 8fps", "在帧 0 点【‹】回绕到第 6 帧", "%d / %s" % [int(pd.call("get_current_frame")), lbl.text])
	btn_next.emit_signal("pressed")
	await _frames(3)
	_check(int(pd.call("get_current_frame")) == 0, "在帧 6 点【›】回绕到第 1 帧")
	# 点中央大图切下一帧（preview._gui_input）
	var center: Vector2 = pr.get_center() - pr.position
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = center
	prev.call("_gui_input", ev)
	await _frames(3)
	_check(int(pd.call("get_current_frame")) == 1, "暂停时点中央大图 → 切到下一帧（手掌/扳机逐帧看动作）", "frame=%d" % int(pd.call("get_current_frame")))
	_check(not bool(pd.call("is_playing")), "点中央切帧不会误触发播放")

	# ---------- 5. 播放 / 暂停 / 切方向 ----------
	_log("=== 5. 播放、暂停与切方向 ===")
	btn_play.emit_signal("pressed")
	await _frames(3)
	_check(bool(pd.call("is_playing")) and btn_play.text == "⏸ 暂停", "点【▶ 播放】：is_playing=true，按钮变 ⏸ 暂停", btn_play.text)
	var fr_before: int = int(pd.call("get_current_frame"))
	await create_timer(0.55).timeout
	await _frames(2)
	var fr_after: int = int(pd.call("get_current_frame"))
	_check(fr_after != fr_before, "真实计时 0.55s（8fps 约 4 帧）后动画帧号前进", "%d → %d" % [fr_before, fr_after])
	await _shot("03_walk_down_playing.png")
	btn_play.emit_signal("pressed")
	await _frames(3)
	var paused_frame: int = int(pd.call("get_current_frame"))
	await create_timer(0.30).timeout
	await _frames(2)
	_check(not bool(pd.call("is_playing")) and btn_play.text == "▶ 播放" and int(pd.call("get_current_frame")) == paused_frame, "再点【⏸ 暂停】：停止计时，帧号停在当前帧不再动", "frame=%d" % paused_frame)
	# 切方向 left：补齐 left 6 帧，播放保持暂停
	pd.call("set_direction", "left")
	await _frames(6)
	anim_tex = pd.call("get_animation_textures")
	_check(String(prev.get("current_dir")) == "left", "切到左侧视：预览 current_dir=left")
	_check((anim_tex.get("left", []) as Array).size() == 6, "切到 left 方向时按需渲染并缓存该方向 6 帧", "left=%d" % (anim_tex.get("left", []) as Array).size())
	_check(lbl.text == "%d/6 · 8fps" % (int(pd.call("get_current_frame")) + 1), "切方向后帧标签保持当前帧号", lbl.text)
	await _shot("04_walk_left.png")
	# 左侧视下播放 0.35s
	btn_play.emit_signal("pressed")
	await _frames(2)
	var lf_before: int = int(pd.call("get_current_frame"))
	await create_timer(0.38).timeout
	await _frames(2)
	var lf_after: int = int(pd.call("get_current_frame"))
	_check(bool(pd.call("is_playing")) and lf_after != lf_before, "左侧视下播放推进帧号（方向切换后播放继续工作）", "%d → %d" % [lf_before, lf_after])
	btn_play.emit_signal("pressed")
	await _frames(2)
	# 静态模式下点播放 → 自动切到普通行走并播放
	pd.call("set_direction", "down")
	await _frames(4)
	_ui_pick_action(pd, "")
	await _frames(4)
	_check(String(pd.call("get_current_action")) == "" and lbl.text == "静态" and not bool(prev.call("is_animation_mode")), "下拉选回「静态四向」：退出动作模式，标签回静态")
	btn_play.emit_signal("pressed")
	await _frames(4)
	_check(String(pd.call("get_current_action")) == "walk" and bool(pd.call("is_playing")) and bool(prev.call("is_animation_mode")), "静态模式下点【▶ 播放】：自动切到普通行走并开始播放")
	btn_play.emit_signal("pressed")
	await _frames(2)
	_check(not bool(pd.call("is_playing")), "再点一次暂停")

	# ---------- 6. 7 套动作逐一切换 ----------
	_log("=== 6. 7 套动作逐一切换 ===")
	var act_bad: Array = []
	var act_hashes: Dictionary = {}
	for aid in ACTIONS:
		_ui_pick_action(pd, String(aid))
		await _frames(4)
		var cur := String(pd.call("get_current_action"))
		var atex: Dictionary = pd.call("get_animation_textures")
		var arr: Array = atex.get("down", [])
		var shown: Texture2D = prev.call("_display_tex_for", "down", 0) as Texture2D
		if cur != String(aid) or not bool(prev.call("is_animation_mode")) or arr.size() != 6 or lbl.text != "1/6 · 8fps" or String(prev.get("action_id")) != String(aid) or arr.is_empty() or shown != arr[0]:
			act_bad.append("%s cur=%s n=%d lbl=%s" % [aid, cur, arr.size(), lbl.text])
			continue
		var t0: Texture2D = arr[0]
		if t0 == null or t0.get_width() != 192 or t0.get_height() != 288:
			act_bad.append("%s 帧尺寸异常" % aid)
		else:
			act_hashes[hash(_tex_bytes(t0))] = true
		if String(PoseLibrary.get_action(String(aid)).get("label", "")) == "" or not _status_has("动作预览：%s" % PoseLibrary.action_label(String(aid))):
			act_bad.append("%s 状态栏未提示动作预览" % aid)
	_check(act_bad.is_empty(), "7 套动作下拉切换：动作/帧标签/6 帧缓存/状态栏提示全部正确", str(act_bad.slice(0, 4)))
	_check(act_hashes.size() == 7, "7 套动作正面第 0 帧画面 7 张互不相同", "unique=%d" % act_hashes.size())
	# 典型动作截图（证据）
	_ui_pick_action(pd, "injured_hold")
	await _frames(4)
	btn_next.emit_signal("pressed")
	await _frames(4)
	await _shot("05_injured_hold_frame2.png")
	pd.call("set_direction", "left")
	await _frames(5)
	_ui_pick_action(pd, "carry")
	await _frames(6)
	btn_next.emit_signal("pressed")
	await _frames(4)
	await _shot("06_carry_left_frame2.png")
	pd.call("set_direction", "down")
	await _frames(4)
	_ui_pick_action(pd, "cane")
	await _frames(6)
	btn_next.emit_signal("pressed")
	await _frames(4)
	await _shot("07_cane_down_frame2.png")
	_ui_pick_action(pd, "raise")
	await _frames(6)
	btn_next.emit_signal("pressed")
	await _frames(4)
	await _shot("08_raise_down_frame2.png")

	# 动作模式下骨架叠加：背面不镜像、侧视躯干/头随姿态俯仰（R2.8.1 修复）
	prev.call("set_overlay", "skeleton", true)
	pd.call("set_direction", "up")
	_ui_pick_action(pd, "raise")
	await _frames(6)
	var up_j: Dictionary = prev.call("get_posed_skeleton_joints") as Dictionary
	var up_wr: Vector2 = up_j.get("wrist_R", Vector2.ZERO)
	var up_wl: Vector2 = up_j.get("wrist_L", Vector2.ZERO)
	_check(up_wr.x > 10.0 and up_wl.x < -10.0 and up_wr.y > up_wl.y + 40.0, "动作骨架叠加（背面抬手）：右手骨架在屏幕右侧且高于左手（背面不再左右镜像）", "wrist_R=%s wrist_L=%s" % [str(up_wr), str(up_wl)])
	await _shot("10_skeleton_up_raise.png")
	pd.call("set_direction", "left")
	_ui_pick_action(pd, "injured_hold")
	await _frames(6)
	var side_j: Dictionary = prev.call("get_posed_skeleton_joints") as Dictionary
	var side_head: Vector2 = side_j.get("head_top", Vector2.ZERO)
	var side_pelvis: Vector2 = side_j.get("pelvis", Vector2.ZERO)
	_check(side_head.x < -6.0 and absf(side_pelvis.x) < 3.0 and side_head.y > side_pelvis.y + 80.0, "动作骨架叠加（左侧捂伤）：头与脊柱随躯干前倾向左偏，不再笔直停在原地", "head_top=%s pelvis=%s" % [str(side_head), str(side_pelvis)])
	await _shot("11_skeleton_left_injured_hold.png")
	prev.call("set_overlay", "skeleton", false)
	pd.call("set_direction", "down")
	await _frames(4)

	# 动作模式下拖参数滑杆：当前动作当前帧立即重算并保留姿态（不等 0.18s 定时器）
	_ui_pick_action(pd, "walk")
	await _frames(6)
	var pw: Dictionary = pd.get("_param_widgets") as Dictionary
	var hs_w: Dictionary = pw.get("head_scale", {}) as Dictionary
	var sl_p: HSlider = hs_w.get("slider", null) as HSlider
	if sl_p != null:
		var old_hs: float = sl_p.value
		var new_hs: float = clampf(old_hs + 0.03, sl_p.min_value, sl_p.max_value)
		if absf(new_hs - old_hs) < 0.005:
			new_hs = clampf(old_hs - 0.03, sl_p.min_value, sl_p.max_value)
		var before_walk: Texture2D = (pd.call("get_animation_textures").get("down", []) as Array)[0] as Texture2D
		var before_walk_bytes: PackedByteArray = _tex_bytes(before_walk)
		pd.call("_on_param_slider_changed", new_hs, "head_scale")
		await _frames(2)
		var after_walk_arr: Array = pd.call("get_animation_textures").get("down", []) as Array
		var after_walk: Texture2D = null
		if after_walk_arr.size() > 0:
			after_walk = after_walk_arr[0] as Texture2D
		var pinfo: Dictionary = prev.get("spec_info") as Dictionary
		var ppose_raw: Variant = pinfo.get("pose", {})
		var ppose: Dictionary = ppose_raw if ppose_raw is Dictionary else {}
		_check(after_walk != null and after_walk != before_walk and _tex_bytes(after_walk) != before_walk_bytes, "动作模式下拖参数滑杆：当前动作当前帧立即按新参数重算（不等 0.18 秒定时器）", "head_scale %.3f→%.3f" % [old_hs, new_hs])
		_check(String(ppose.get("action", "")) == "walk" and int(ppose.get("frame", -1)) == 0 and absf(CharacterSpec.get_param(pd.get("_spec") as Dictionary, "head_scale", -1.0) - new_hs) < 0.001, "动作模式下拖参数滑杆：预览姿态仍是当前动作 walk 第 0 帧（不跳回静态）且参数已生效", str(ppose.get("action", "")))
		pd.call("_on_param_slider_changed", old_hs, "head_scale")
		pd.call("_on_param_drag_ended", false)
		await _frames(5)
	# 动作模式下换人物/改参数后动作帧重算（preset 切换再切回 clean_youth）
	_ui_pick_action(pd, "walk")
	await _frames(5)
	var before_change: Array = (pd.call("get_animation_textures").get("down", []) as Array).duplicate()
	var ht: Texture2D = before_change[0] as Texture2D
	var preset_btns: Dictionary = pd.get("_preset_buttons")
	if preset_btns.has("round_aunt"):
		(preset_btns["round_aunt"] as Button).emit_signal("pressed")
		await _frames(10)
		_check(String(pd.call("get_current_action")) == "walk", "动作模式下换母版后保持当前动作 walk")
		var after_arr: Array = pd.call("get_animation_textures").get("down", [])
		_check(after_arr.size() == 6 and after_arr[0] != null and hash(_tex_bytes(after_arr[0])) != hash(_tex_bytes(ht)), "换母版后动作帧按新人物重算（画面变化）")
		# 换回清瘦少年 + 种子 20261220 作导出证据基准
		if preset_btns.has("clean_youth"):
			(preset_btns["clean_youth"] as Button).emit_signal("pressed")
			await _frames(8)
			var se2: LineEdit = pd.get("_seed_edit") as LineEdit
			var sb2: Button = pd.get("_btn_seed_apply") as Button
			if se2 != null and sb2 != null:
				se2.text = "20261220"
				sb2.emit_signal("pressed")
				await _frames(10)
	# 回到静态做导出前检查
	_ui_pick_action(pd, "")
	await _frames(5)

	# ---------- 7. 导出动作帧（默认 walk） ----------
	_log("=== 7. 导出动作帧 ===")
	var pre_export_abs := _export_root_abs
	var pre_had := _had_export_root
	btn_exp.emit_signal("pressed")
	await _frames(10)
	var exp_dir: String = String(pd.call("get_last_action_export_dir"))
	var exp_abs := CsPaths.abs_path(exp_dir) if exp_dir != "" else ""
	_check(exp_dir != "" and DirAccess.dir_exists_absolute(exp_abs), "静态模式下点【导出动作帧】：默认导出普通行走 walk 到导出目录", exp_dir)
	_check(_status_has("已导出动作帧「普通行走」") and _status_has("4 向 × 6 帧"), "状态栏提示已导出动作帧「普通行走」（4 向 × 6 帧 + 精灵表 + .tres + .tscn + frames_meta.json）", _last_status())
	var exp_files := ["frames/down/000.png", "frames/down/005.png", "frames/up/000.png", "frames/left/003.png", "frames/right/005.png", "sheets/down.png", "sheets/up.png", "sheets/left.png", "sheets/right.png", "sheets/all_directions.png", "preview.png", "walk.tres", "walk_preview.tscn", "character_spec.json", "frames_meta.json"]
	var exp_missing: Array = []
	for ef in exp_files:
		if not FileAccess.file_exists(exp_abs.path_join(ef)):
			exp_missing.append(ef)
	_check(exp_missing.is_empty(), "导出目录文件齐全（4×6 帧 + 四向精灵表 + 总表 + preview + walk.tres + walk_preview.tscn + spec + meta）", str(exp_missing))
	var copied := _copy_dir(exp_abs, ProjectSettings.globalize_path(_export_out.path_join("walk")))
	_check(copied >= 34, "导出样本已复制到测试证据目录 ui_export_<tag>/walk/", "copied=%d" % copied)
	if exp_abs != "":
		_rmtree(exp_abs)
	# 选中拄拐再导出到 ui_export/cane（验证按当前动作导出）
	_ui_pick_action(pd, "cane")
	await _frames(6)
	var exp_r2: Dictionary = pd.call("export_current_action") as Dictionary
	var exp_ok2: bool = bool(exp_r2.get("ok", false))
	var exp_dir2: String = String(pd.call("get_last_action_export_dir"))
	_check(exp_ok2 and exp_dir2.ends_with("/animation/cane") and FileAccess.file_exists(CsPaths.abs_path(exp_dir2).path_join("cane.tres")) and FileAccess.file_exists(CsPaths.abs_path(exp_dir2).path_join("cane_preview.tscn")), "选「拄拐/扶墙」后导出：生成 cane.tres / cane_preview.tscn", exp_dir2)
	if exp_dir2 != "":
		_copy_dir(CsPaths.abs_path(exp_dir2), ProjectSettings.globalize_path(_export_out.path_join("cane")))
		_rmtree(CsPaths.abs_path(exp_dir2))
	btn_exp.emit_signal("pressed")
	await _frames(6)
	await _shot("09_action_exported.png")
	if exp_dir2 != "":
		_rmtree(CsPaths.abs_path(exp_dir2))
	# UI 导出比例 + 自定义 res:// 目录：2× walk 导出到 ui_export_<tag>/ui_scale2
	_ui_pick_action(pd, "walk")
	await _frames(6)
	var custom_scale2 := _export_out.path_join("ui_scale2")
	scale_opt.select(1)
	dir_edit.text = custom_scale2
	await _frames(2)
	_check(int(pd.call("get_export_scale")) == 2 and String(pd.call("get_export_base_dir")) == custom_scale2, "导出设置：选 2× + 自定义 res:// 目录后面板读到比例 2、目录一致", "%d / %s" % [int(pd.call("get_export_scale")), String(pd.call("get_export_base_dir"))])
	btn_exp.emit_signal("pressed")
	await _frames(10)
	var exp_dir3: String = String(pd.call("get_last_action_export_dir"))
	var exp3_ok := exp_dir3.begins_with(custom_scale2) and exp_dir3.find("/pd_clean_youth_") > 0 and exp_dir3.ends_with("/animation/walk")
	var frame3_img: Image = null
	if exp3_ok:
		frame3_img = Image.load_from_file(CsPaths.abs_path(exp_dir3.path_join("frames/down/000.png")))
	var meta3_ok := false
	if exp3_ok:
		var parsed3: Variant = JSON.parse_string(FileAccess.get_file_as_string(CsPaths.abs_path(exp_dir3.path_join("frames_meta.json"))))
		if parsed3 is Dictionary:
			var m3: Dictionary = parsed3 as Dictionary
			var cell3_raw: Variant = m3.get("cell", [0, 0])
			var cell3: Array = cell3_raw if cell3_raw is Array else [0, 0]
			meta3_ok = absf(float(m3.get("scale", 0)) - 2.0) < 0.001 and int(cell3[0]) == 384
	_check(exp3_ok and frame3_img != null and frame3_img.get_width() == 384 and frame3_img.get_height() == 576 and meta3_ok, "UI 选 2× 后点【导出动作帧】：输出到自定义目录，单帧 384×576、frames_meta scale=2", exp_dir3)
	_check(_status_has("已导出动作帧「普通行走」") and _status_has("2× 单格 384 × 576"), "状态栏提示 2× 单格 384 × 576 与导出目录", _last_status())
	if exp3_ok:
		_rmtree(CsPaths.abs_path(custom_scale2))
	# 非法导出目录（非 res://）被拒，不创建目录
	dir_edit.text = "assets/paperdoll"
	scale_opt.select(0)
	await _frames(2)
	btn_exp.emit_signal("pressed")
	await _frames(4)
	_check(_status_has("导出目录请用 res:// 开头") and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://assets/paperdoll")), "导出目录不是 res:// 开头：报错并拒绝导出", _last_status())
	# UI【导出全部 7 个动作】：按当前比例/目录一次导出 7 套
	var custom_all := _export_out.path_join("ui_all_actions")
	dir_edit.text = custom_all
	await _frames(2)
	btn_exp_all.emit_signal("pressed")
	await _frames(10)
	var cur_spec_all: Dictionary = pd.get("_spec") as Dictionary
	var all_char_dir := custom_all.path_join("pd_%s_%s" % [String(cur_spec_all.get("archetype", "")), CharacterSpec.state_hash(cur_spec_all).substr(0, 8)])
	var all_missing: Array = []
	for aid_all in ACTIONS:
		if not FileAccess.file_exists(CsPaths.abs_path(all_char_dir.path_join("animation").path_join(String(aid_all)).path_join("%s.tres" % String(aid_all)))):
			all_missing.append(aid_all)
	_check(all_missing.is_empty() and _status_has("已导出全部 7 个动作") and _status_has("共 238 个文件"), "UI 点【导出全部 7 个动作】：7 套动作各自生成 .tres 并提示共 238 个文件", str(all_missing) + " / " + _last_status())
	if DirAccess.dir_exists_absolute(CsPaths.abs_path(custom_all)):
		_rmtree(CsPaths.abs_path(custom_all))
	dir_edit.text = CsPaths.PAPERDOLL_EXPORTS_DIR
	scale_opt.select(0)
	await _frames(2)
	# 清理导出根（仅当测试前没有、且现在只剩空目录时）
	if not pre_had and DirAccess.dir_exists_absolute(pre_export_abs):
		_rmtree(pre_export_abs)
	_ui_pick_action(pd, "")
	await _frames(4)

	# ---------- 8. 收尾静态回归 ----------
	_log("=== 8. 收尾回归 ===")
	var texs_end: Dictionary = pd.call("get_preview_textures")
	_check(texs_end.size() == 4 and texs_end.get("down") != null and (texs_end["down"] as Texture2D).get_width() == 192, "退出动作模式后静态四向纹理仍完整（R1 兼容）")
	_check(not bool(prev.call("is_animation_mode")) and lbl.text == "静态", "最终回到静态四向模式")


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var report := OUT.path_join("paperdoll_r2_ui_report_%s.txt" % _tag)
	var tail := "=== SUMMARY paperdoll_r2_ui_test [%s]: PASS=%d FAIL=%d ===" % [_tag, _pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(report, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)




