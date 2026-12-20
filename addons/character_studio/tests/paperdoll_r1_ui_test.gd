extends SceneTree
## 随机人物工坊 R1 · 实窗验收测试（第五入口 / 布局 / 随机 / 换批 / 母版 / 滑杆 / 默认区间 / 槽位 / 冲突 / 完整检查器 / 保存 / 导出）
## 用法（真窗口，不是 headless）：
##   godot --path <工程根> --resolution 1280x720 --script res://addons/character_studio/tests/paperdoll_r1_ui_test.gd
##   godot --path <工程根> --resolution 1920x1080 --script res://addons/character_studio/tests/paperdoll_r1_ui_test.gd
## 截图输出：res://build/stage_studio/paperdoll_test/r1/screens_<短边或宽>/

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r1"
const SAVED_INDEX := "res://build/stage_studio/paperdoll/saved/index.json"

var _lines: Array[String] = []
var _pass := 0
var _fail := 0
var _statuses: Array = []
var _tag := "1280"
var _shots_dir := ""
var _saved_backup := ""
var _saved_had := false
var _had_exports_dir := false
var _export_root_abs := ""


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[pd_ui] " + s)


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


func _last_status() -> Dictionary:
	if _statuses.is_empty():
		return {"text": "", "error": false}
	return _statuses[_statuses.size() - 1]


func _status_has(sub: String) -> bool:
	for s in _statuses:
		if String(s.get("text", "")).find(sub) >= 0:
			return true
	return false


func _texture_bytes(tex: Texture2D) -> PackedByteArray:
	if tex == null:
		return PackedByteArray()
	var im := tex.get_image()
	if im == null:
		return PackedByteArray()
	return im.get_data()


func _rmtree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var p := abs_dir.path_join(fn)
			if d.current_is_dir():
				_rmtree(p)
			else:
				DirAccess.remove_absolute(p)
		fn = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _copy_dir_contents(src_abs: String, dst_abs: String) -> int:
	DirAccess.make_dir_recursive_absolute(dst_abs)
	var d := DirAccess.open(src_abs)
	if d == null:
		return 0
	var n := 0
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if fn != "." and fn != ".." and not d.current_is_dir():
			if DirAccess.copy_absolute(src_abs.path_join(fn), dst_abs.path_join(fn)) == OK:
				n += 1
		fn = d.get_next()
	d.list_dir_end()
	return n


func _restore_saved() -> void:
	var abs_p := ProjectSettings.globalize_path(SAVED_INDEX)
	if _saved_had:
		DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
		var f := FileAccess.open(abs_p, FileAccess.WRITE)
		if f != null:
			f.store_string(_saved_backup)
			f.close()
	else:
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)


func _run() -> void:
	var win_size := DisplayServer.window_get_size()
	_tag = "1920" if win_size.x >= 1600 else "1280"
	_shots_dir = OUT.path_join("screens_" + _tag)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots_dir))
	_had_exports_dir = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://build/stage_studio/exports/paperdoll"))
	_export_root_abs = ProjectSettings.globalize_path("res://build/stage_studio/exports/paperdoll")
	# 备份用户已保存列表
	var saved_abs := ProjectSettings.globalize_path(SAVED_INDEX)
	_saved_had = FileAccess.file_exists(saved_abs)
	if _saved_had:
		_saved_backup = FileAccess.get_file_as_string(saved_abs)

	_log("=== 0. 启动（实际窗口 %dx%d） ===" % [win_size.x, win_size.y])
	# 清理历史测试留下的导出样本（只清测试目录下的副本）
	_rmtree(ProjectSettings.globalize_path(OUT.path_join("export_sample")))
	await _run_gui()
	_restore_saved()
	_finish()


func _run_gui() -> void:
	var wr := RootScript.new()
	wr.set("plugin_dir", "res://addons/character_studio")
	root.add_child(wr)
	wr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wr.size = root.get_visible_rect().size
	await _frames(10)

	# ---------- 1. 第五入口与旧入口兼容 ----------
	_log("=== 1. 第五入口与旧四页兼容 ===")
	var tabs: Array = wr.get("TAB_NAMES")
	var tsubs: Array = wr.get("TAB_SUBTITLES")
	var tdescs: Array = wr.get("TAB_DESCRIPTIONS")
	_check(tabs.size() == 5 and tsubs.size() == 5 and tdescs.size() == 5, "TAB_NAMES / TAB_SUBTITLES / TAB_DESCRIPTIONS 均为 5 项", str(tabs))
	_check(String(tabs[4]) == "随机人物工坊" and String(tsubs[4]).find("随机人物") >= 0, "第五项名为「随机人物工坊」", String(tabs[4]) + " / " + String(tsubs[4]))
	_check(String(tabs[0]) == "角色工坊" and String(tabs[1]) == "舞台工坊" and String(tabs[2]) == "资源包·提示词" and String(tabs[3]) == "建模·烘焙", "前四项名称未变", str(tabs.slice(0, 4)))
	_check(String(tsubs[3]).find("可选") >= 0 and String(tdescs[3]).find("不画矢量稿也能直接用") >= 0, "旧第 4 项“矢量设定（可选）/不做也能直接用”说明保留")
	_check((wr.get("_tab_buttons") as Array).size() == 4 and (wr.get("_nav_buttons") as Array).size() == 4, "旧导航数组 _tab_buttons/_nav_buttons 仍为 4 项（旧断言兼容）", "tabs=%d nav=%d" % [(wr.get("_tab_buttons") as Array).size(), (wr.get("_nav_buttons") as Array).size()])
	_check((wr.get("_pages") as Array).size() == 4, "旧页面数组 _pages 仍为 4 页（第五页独立挂载）", str((wr.get("_pages") as Array).size()))
	_check(int(wr.get("_active_tab")) == 0, "启动默认停在角色工坊（第 1 页）")
	var guide: String = String(wr.call("get_guide_text"))
	_check(guide.find("五个工坊") >= 0 and guide.find("随机人物工坊") >= 0 and guide.find("矢量设定（可选）") >= 0 and guide.find("不做也能直接用") >= 0, "使用指南更新为五个工坊，并保留旧子串", "len=%d" % guide.length())
	var pd_raw: Variant = wr.call("get_paperdoll_panel")
	_check(pd_raw != null, "get_paperdoll_panel() 返回面板实例")
	if pd_raw == null:
		_fail += 1
		return
	var pd: Control = pd_raw as Control
	pd.connect("status_message", func(t: String, e: bool): _statuses.append({"text": t, "error": e}))
	_check(not pd.visible, "未切到第五页时随机人物工坊不可见（旧首页布局不变）")

	# 切 tab 往返
	wr.call("show_tab", 4)
	await _frames(10)
	_check(int(wr.get("_active_tab")) == 4 and pd.visible, "show_tab(4) → 第 5 页激活且随机人物工坊可见")
	var title_l: Label = wr.get("_page_title") as Label
	_check(title_l != null and String(title_l.text) == "随机人物工坊", "顶部页标题切为「随机人物工坊」", String(title_l.text) if title_l != null else "")
	var pd_nav: Button = wr.get("_pd_nav_btn") as Button
	_check(pd_nav != null and pd_nav.button_pressed and pd_nav.text.find("随机人物工坊") >= 0, "左侧第五个导航按钮高亮且带标题", pd_nav.text.replace("\n", " / ") if pd_nav != null else "")
	wr.call("show_tab", 0)
	await _frames(4)
	var role_ok := int(wr.get("_active_tab")) == 0 and not pd.visible
	wr.call("show_tab", 2)
	await _frames(4)
	var art_ok := int(wr.get("_active_tab")) == 2 and not pd.visible and String((wr.get("_page_title") as Label).text) == "资源包·提示词"
	wr.call("show_tab", 4)
	await _frames(8)
	_check(role_ok and art_ok and int(wr.get("_active_tab")) == 4 and pd.visible, "旧页 0/2 可正常切回且隐藏第五页，再切回第五页正常")
	var full_toggle: Button = wr.get("_full_toggle") as Button
	_check(full_toggle != null and not full_toggle.disabled, "第五页右上角完整检查器按钮可用")

	# ---------- 2. 初始布局与控件 ----------
	_log("=== 2. 初始渲染布局与控件完整性 ===")
	var preset_btns: Dictionary = pd.get("_preset_buttons")
	var param_widgets: Dictionary = pd.get("_param_widgets")
	var slot_widgets: Dictionary = pd.get("_slot_widgets")
	var core_box: VBoxContainer = pd.get("_core_params_box") as VBoxContainer
	_check(preset_btns.size() == 8, "左栏 8 个母版卡片齐全", str(preset_btns.keys()))
	_check(param_widgets.size() == 67, "右侧参数滑杆共 67 条（全部参数可调）", str(param_widgets.size()))
	_check(core_box != null and core_box.get_child_count() == 12, "常用 12 个核心参数放在右栏顶部", str(core_box.get_child_count()) if core_box != null else "")
	_check(slot_widgets.size() == 34, "槽位下拉共 34 个可编辑槽", str(slot_widgets.size()))
	var leg_group: VBoxContainer = (pd.get("_slot_group_bodies") as Dictionary).get("slots_legs", null) as VBoxContainer
	_check(leg_group != null and leg_group.visible and leg_group.get_child_count() == 10, "腿部 10 槽分组默认展开且行数=10", str(leg_group.get_child_count()) if leg_group != null else "")
	var arm_group: VBoxContainer = (pd.get("_slot_group_bodies") as Dictionary).get("slots_arms", null) as VBoxContainer
	_check(arm_group != null and not arm_group.visible, "手臂分组默认折叠（把空间让给腿部 10 槽）")
	_check(String((pd.get("_seed_edit") as LineEdit).text) == "20261220", "种子输入框初始 20261220")
	_check(String((pd.get("_info_seed") as Label).text).find("20261220") >= 0 and String((pd.get("_info_validate") as Label).text).find("通过") >= 0, "信息栏显示种子与“校验：通过”", String((pd.get("_info_seed") as Label).text) + " / " + String((pd.get("_info_validate") as Label).text))
	# 预览四纹理
	var texs: Dictionary = pd.call("get_preview_textures")
	var tex_bad: Array = []
	for d in ["down", "up", "left", "right"]:
		if not texs.has(d) or texs[d] == null:
			tex_bad.append(d + ":null")
			continue
		var t: Texture2D = texs[d]
		if t.get_width() != 192 or t.get_height() != 288:
			tex_bad.append("%s:%dx%d" % [d, t.get_width(), t.get_height()])
	_check(tex_bad.is_empty(), "四向预览纹理 192×288 全部生成", str(tex_bad))
	_check(_texture_bytes(texs.get("down")) != _texture_bytes(texs.get("up")), "正面与背面预览画面不同（不是同一张图）")
	# 尺寸/不越界
	var vp := root.get_visible_rect().size
	var prect: Rect2 = pd.get_global_rect()
	var prev: Control = pd.get("_preview") as Control
	var lscroll: ScrollContainer = pd.get("_left_scroll") as ScrollContainer
	var rscroll: ScrollContainer = pd.get("_right_scroll") as ScrollContainer
	_check(prect.position.x >= -1.0 and prect.position.y >= -1.0 and prect.end.x <= vp.x + 1.0 and prect.end.y <= vp.y + 1.0, "主面板完全落在视口内", "panel=%s viewport=%s" % [str(prect), str(vp)])
	var prev_rect := prev.get_global_rect()
	_check(prev_rect.size.x >= 300.0 and prev_rect.size.y >= 280.0, "中间预览区尺寸充足", str(prev_rect.size))
	_check(lscroll.size.x >= 222.0 and rscroll.size.x >= 410.0, "左栏≥222、右栏≥410（12px 字号下可读）", "left=%.0f right=%.0f" % [lscroll.size.x, rscroll.size.x])
	var top_ok := true
	for b in [pd.get("_btn_random"), pd.get("_btn_batch"), pd.get("_btn_save"), pd.get("_btn_export")]:
		var btn: Button = b as Button
		if btn == null:
			top_ok = false
			continue
		var br := btn.get_global_rect()
		if br.size.x < 40.0 or br.end.x > prect.end.x + 1.0 or br.position.x < prect.position.x - 1.0:
			top_ok = false
	_check(top_ok, "顶部操作按钮（随机/换一批/保存/导出）均在面板内且可见")
	await _frames(2)
	await _shot("01_overview.png")

	# ---------- 3. 方向与叠加 ----------
	_log("=== 3. 方向切换与叠加显示 ===")
	pd.call("set_direction", "left")
	await _frames(3)
	var dir_btn_l: Button = (pd.get("_dir_buttons") as Dictionary).get("left", null) as Button
	var prev_ctl: Control = pd.get("_preview") as Control
	_check(String(pd.get("_current_dir")) == "left" and dir_btn_l != null and dir_btn_l.button_pressed and String(prev_ctl.get("current_dir")) == "left", "点方向“左侧” → 当前方向、按钮高亮、预览控件方向一致")
	for tog_key in ["_tog_safe", "_tog_skeleton", "_tog_anchors", "_tog_bbox"]:
		var tb: Button = pd.get(tog_key) as Button
		tb.button_pressed = true
	await _frames(4)
	_check(bool(prev_ctl.get("show_safe")) and bool(prev_ctl.get("show_skeleton")) and bool(prev_ctl.get("show_anchors")) and bool(prev_ctl.get("show_bbox")), "叠加开关：安全框/骨架点/脚底锚点/包围盒全部生效")
	await _shot("06_overlays_side.png")
	for tog_key2 in ["_tog_safe", "_tog_skeleton", "_tog_anchors", "_tog_bbox"]:
		(pd.get(tog_key2) as Button).button_pressed = false
	pd.call("set_direction", "down")
	await _frames(4)
	_check(not bool(prev_ctl.get("show_safe")) and String(pd.get("_current_dir")) == "down", "叠加开关可关闭并回到正面")

	# ---------- 4. 滑杆 / 默认区间解除与恢复 / 总开关 ----------
	_log("=== 4. 参数滑杆、单参数解除/恢复、默认区间总开关 ===")
	var w_h: Dictionary = param_widgets["height"]
	var sl_h: HSlider = w_h["slider"] as HSlider
	var ps_h := ParamSchema.get_spec("height")
	_check(absf(sl_h.min_value - float(ps_h["soft_min"])) < 0.0001 and absf(sl_h.max_value - float(ps_h["soft_max"])) < 0.0001, "默认开启时滑杆范围 = 默认区间（height）", "%.3f..%.3f" % [sl_h.min_value, sl_h.max_value])
	var before_h_spec: Dictionary = pd.call("get_current_spec")
	var hash_h0 := CharacterSpec.state_hash(before_h_spec)
	var before_h_bytes := _texture_bytes((pd.get("_preview_tex") as Dictionary).get("down"))
	var target_h := clampf(CharacterSpec.get_param(before_h_spec, "height") + 0.04, sl_h.min_value, sl_h.max_value)
	sl_h.value = target_h
	await _frames(5)
	var after_h: Dictionary = pd.call("get_current_spec")
	var new_h := CharacterSpec.get_param(after_h, "height")
	_check(absf(new_h - target_h) <= sl_h.step + 0.0001 and absf(new_h - CharacterSpec.get_param(before_h_spec, "height")) > 0.005, "拖动 height 滑杆 → 参数值变化落在目标附近", "%.4f → %.4f" % [CharacterSpec.get_param(before_h_spec, "height"), new_h])
	_check(CharacterSpec.state_hash(after_h) != hash_h0 and bool(Guard.validate(after_h)["strict_ok"]), "改参数后指纹变化且严格校验通过")
	_check(_texture_bytes((pd.get("_preview_tex") as Dictionary).get("down")) != before_h_bytes, "改身高后正面预览图立刻重绘（像素变化）")
	_check(String((pd.get("_info_hash") as Label).text).find(CharacterSpec.state_hash(after_h).substr(0, 12)) >= 0, "信息栏指纹文字同步更新", String((pd.get("_info_hash") as Label).text))
	# 单参数解除：belly 0.45 → 0.60
	var w_b: Dictionary = param_widgets["belly"]
	var sl_b: HSlider = w_b["slider"] as HSlider
	var un_b: Button = w_b["unlock"] as Button
	var ps_b := ParamSchema.get_spec("belly")
	_check(un_b.text == "解除" and not un_b.disabled, "belly 行初始按钮为“解除”且可点")
	un_b.emit_signal("pressed")
	await _frames(5)
	var spec_un: Dictionary = pd.call("get_current_spec")
	_check("belly" in (spec_un.get("unlocked", []) as Array) and un_b.text == "恢复" and absf(sl_b.max_value - float(ps_b["hard_max"])) < 0.0001, "点【解除】→ unlocked 记录 belly、按钮变“恢复”、滑杆上限放到硬上限", "max=%.3f text=%s" % [sl_b.max_value, un_b.text])
	_check(_status_has("已解除默认区间"), "解除成功有状态栏提示")
	var mid_b := (float(ps_b["soft_max"]) + float(ps_b["hard_max"])) * 0.5
	sl_b.value = mid_b
	await _frames(5)
	var spec_over: Dictionary = pd.call("get_current_spec")
	var belly_now := CharacterSpec.get_param(spec_over, "belly")
	var res_over := Guard.validate(spec_over)
	_check(belly_now > float(ps_b["soft_max"]) + 0.001 and belly_now <= float(ps_b["hard_max"]) + 0.0001, "解除后可拉到默认区间之上、硬区间之内", "belly=%.3f soft_max=%.3f hard_max=%.3f" % [belly_now, float(ps_b["soft_max"]), float(ps_b["hard_max"])])
	_check(bool(res_over["strict_ok"]) and CharacterSpec.out_of_default(spec_over).has("belly"), "出默认区间的已解除值仍通过严格校验，并记入 out_of_default")
	_check(String((pd.get("_info_guard") as Label).text).find("解除 1") >= 0 or String((pd.get("_info_guard") as Label).text).find("（解除 1）") >= 0, "信息栏显示已解除 1 项", String((pd.get("_info_guard") as Label).text))
	await _shot("07_unlocked_belly.png")
	un_b.emit_signal("pressed")
	await _frames(5)
	var spec_restore: Dictionary = pd.call("get_current_spec")
	_check((spec_restore.get("unlocked", []) as Array).is_empty() and CharacterSpec.get_param(spec_restore, "belly") <= float(ps_b["soft_max"]) + 0.0001 and un_b.text == "解除", "再点【恢复】→ 解除清空、belly 夹回默认区间、按钮回“解除”", "belly=%.3f" % CharacterSpec.get_param(spec_restore, "belly"))
	# 默认区间总开关
	var gt: CheckButton = pd.get("_guard_toggle") as CheckButton
	gt.button_pressed = false
	await _frames(5)
	var spec_goff: Dictionary = pd.call("get_current_spec")
	_check(not bool(spec_goff.get("guard_default", true)) and absf(sl_h.max_value - float(ps_h["hard_max"])) < 0.0001, "关掉【默认区间】总开关 → guard_default=false，滑杆范围放宽到硬区间", "max=%.3f" % sl_h.max_value)
	_check(String((pd.get("_info_guard") as Label).text).find("默认区间：关") >= 0, "信息栏显示“默认区间：关”", String((pd.get("_info_guard") as Label).text))
	gt.button_pressed = true
	await _frames(5)
	var spec_gon: Dictionary = pd.call("get_current_spec")
	_check(bool(spec_gon.get("guard_default", true)) and absf(sl_h.max_value - float(ps_h["soft_max"])) < 0.0001, "重新打开总开关 → guard_default=true，滑杆范围收回默认区间")
	(pd.get("_restore_all_btn") as Button).emit_signal("pressed")
	await _frames(4)
	_check(bool(Guard.validate(pd.call("get_current_spec"))["strict_ok"]), "【全部恢复默认】后严格校验通过")

	# ---------- 5. 母版 / 槽位 / 锁定 / 冲突 ----------
	_log("=== 5. 母版切换、槽位换件、锁定、冲突禁用 ===")
	pd.call("load_preset", "clean_youth", false)
	await _frames(7)
	var h_base := CharacterSpec.state_hash(pd.call("get_current_spec"))
	var img_foot0 := _texture_bytes((pd.get("_preview_tex") as Dictionary).get("down"))
	var f_ids: Array = (pd.get("_slot_choices") as Dictionary).get("foot_L", [])
	var idx_boot := f_ids.find("foot_boot")
	_check(idx_boot >= 0, "foot_L 候选含 foot_boot（短靴）", str(f_ids))
	pd.call("_on_slot_option_selected", idx_boot, "foot_L")
	await _frames(7)
	var spec_slot: Dictionary = pd.call("get_current_spec")
	var slots_s: Dictionary = spec_slot["slots"]
	_check(String(slots_s.get("foot_L", "")) == "foot_boot" and String(slots_s.get("foot_R", "")) == "foot_cloth", "foot_L 换成短靴：只改左脚，右脚仍布鞋")
	_check(CharacterSpec.state_hash(spec_slot) != h_base and bool(Guard.validate(spec_slot)["strict_ok"]), "换件后指纹变化且严格校验通过")
	_check(_texture_bytes((pd.get("_preview_tex") as Dictionary).get("down")) != img_foot0, "换鞋后正面预览重绘（像素变化）")
	_check(_status_has("已换 脚·左"), "换件状态栏提示“已换 脚·左”")
	# 锁定左脚槽后换一批
	var lock_fl: Button = ((pd.get("_slot_widgets") as Dictionary)["foot_L"] as Dictionary)["lock"] as Button
	lock_fl.button_pressed = true
	await _frames(3)
	_check("foot_L" in ((pd.call("get_current_spec")["locks"] as Dictionary)["slots"] as Array), "点左脚槽【锁】→ 槽位写入 locks.slots")
	pd.call("change_batch")
	await _frames(7)
	var spec_batch_locked: Dictionary = pd.call("get_current_spec")
	_check(String(spec_batch_locked["slots"].get("foot_L", "")) == "foot_boot" and CharacterSpec.state_hash(spec_batch_locked) != CharacterSpec.state_hash(spec_slot), "锁定左脚槽后换一批：左脚短靴保留，其余重抽（指纹变化）")
	_check(int(spec_batch_locked.get("batch_index", 0)) == 1, "换一批后批次号 +1")
	# 参数锁定后换一批
	pd.call("load_preset", "clean_youth", false)
	await _frames(6)
	var w_h2: Dictionary = (pd.get("_param_widgets") as Dictionary)["height"]
	var sl_h2: HSlider = w_h2["slider"] as HSlider
	sl_h2.value = clampf(float((ParamSchema.get_spec("height") as Dictionary)["default"]) + 0.03, sl_h2.min_value, sl_h2.max_value)
	await _frames(4)
	var h_kept := CharacterSpec.get_param(pd.call("get_current_spec"), "height")
	(w_h2["lock"] as Button).button_pressed = true
	await _frames(3)
	pd.call("change_batch")
	await _frames(7)
	_check(absf(CharacterSpec.get_param(pd.call("get_current_spec"), "height") - h_kept) < 0.0001, "锁定 height 后换一批：身高保持原值", "%.3f" % h_kept)
	# 冲突项置灰
	pd.call("load_preset", "clean_youth", false)
	await _frames(6)
	var hair_ids: Array = (pd.get("_slot_choices") as Dictionary).get("hair", [])
	var idx_high := hair_ids.find("hair_high_bun")
	pd.call("_on_slot_option_selected", idx_high, "hair")
	await _frames(5)
	_check(String(pd.call("get_current_spec")["slots"].get("hair", "")) == "hair_high_bun", "发型换为高发髻")
	pd.call("_rebuild_slot_rows")
	await _frames(4)
	var hat_ids: Array = (pd.get("_slot_choices") as Dictionary).get("hat", [])
	var idx_douli := hat_ids.find("hat_douli")
	var hat_ob: OptionButton = ((pd.get("_slot_widgets") as Dictionary)["hat"] as Dictionary)["option"] as OptionButton
	_check(idx_douli >= 0 and hat_ob.is_item_disabled(idx_douli) and hat_ob.get_item_text(idx_douli).find("冲突") >= 0, "戴高发髻时帽子列表里“斗笠”自动置灰并标“（冲突）”", hat_ob.get_item_text(idx_douli) if idx_douli >= 0 else "")
	_check(hat_ob.get_item_tooltip(idx_douli).find("发髻") >= 0, "冲突项 tooltip 写明原因（发髻/发型会顶到帽子里）", hat_ob.get_item_tooltip(idx_douli) if idx_douli >= 0 else "")
	var hash_before_bad := CharacterSpec.state_hash(pd.call("get_current_spec"))
	pd.call("_on_slot_option_selected", idx_douli, "hat")
	await _frames(4)
	var last_bad := _last_status()
	_check(CharacterSpec.state_hash(pd.call("get_current_spec")) == hash_before_bad and String(pd.call("get_current_spec")["slots"].get("hat", "")) == "hat_none", "即使强行选中冲突项也被拒绝，档案保持原样")
	_check(bool(last_bad.get("error", false)) and String(last_bad.get("text", "")).find("不能这样搭") >= 0, "冲突拒绝有红字错误提示", String(last_bad.get("text", "")))

	# ---------- 6. 种子 / 随机按钮 / 换批 / 母版卡片 ----------
	_log("=== 6. 种子、随机一个人、换一批、母版卡片 ===")
	pd.call("load_preset", "clean_youth", false)
	await _frames(6)
	var seed_edit: LineEdit = pd.get("_seed_edit") as LineEdit
	seed_edit.text = "20261225"
	(pd.get("_btn_seed_apply") as Button).emit_signal("pressed")
	await _frames(7)
	var spec_seed: Dictionary = pd.call("get_current_spec")
	var expected_seed := CharacterFactory.make_random_spec(20261225, "clean_youth", 0, {}, false)
	_check(int(spec_seed.get("seed", 0)) == 20261225 and String(spec_seed.get("archetype", "")) == "clean_youth" and CharacterSpec.state_hash(spec_seed) == CharacterSpec.state_hash(expected_seed), "【按种子】20261225 → 同母版同种子生成结果与工厂完全一致")
	_check(_status_has("已按种子 20261225"), "按种子生成有状态栏提示")
	seed_edit.text = "abc"
	var h_before_invalid := CharacterSpec.state_hash(pd.call("get_current_spec"))
	(pd.get("_btn_seed_apply") as Button).emit_signal("pressed")
	await _frames(3)
	var last_inv := _last_status()
	_check(CharacterSpec.state_hash(pd.call("get_current_spec")) == h_before_invalid and bool(last_inv.get("error", false)) and String(last_inv.get("text", "")).find("正整数") >= 0, "非法种子 abc 被拒并红字提示“正整数”，档案不变", String(last_inv.get("text", "")))
	seed_edit.text = "-3"
	(pd.get("_btn_seed_apply") as Button).emit_signal("pressed")
	await _frames(3)
	_check(bool(_last_status().get("error", false)), "负数种子 -3 被拒")
	# 随机一个人按钮
	seed_edit.text = "20261225"
	var h_r0 := CharacterSpec.state_hash(pd.call("get_current_spec"))
	var wg_before: Texture2D = (pd.get("_preview_tex") as Dictionary).get("down")
	(pd.get("_btn_random") as Button).emit_signal("pressed")
	await _frames(9)
	var spec_r: Dictionary = pd.call("get_current_spec")
	_check(CharacterSpec.state_hash(spec_r) != h_r0 and bool(Guard.validate(spec_r)["strict_ok"]), "点【随机一个人】→ 换人且严格校验通过", "arch=%s seed=%d" % [String(spec_r.get("archetype", "")), int(spec_r.get("seed", 0))])
	_check(int(spec_r.get("seed", 0)) > 0 and seed_edit.text == str(int(spec_r.get("seed", 0))), "随机后种子输入框同步显示新种子", seed_edit.text)
	_check(_texture_bytes((pd.get("_preview_tex") as Dictionary).get("down")) != _texture_bytes(wg_before), "随机后预览重绘")
	_check((wr.get("_status_label") as Label).text.find("随机一个人") >= 0 or _status_has("随机一个人"), "状态栏同步显示随机结果（信号接线正常）", (wr.get("_status_label") as Label).text)
	# 换一批按钮
	var h_b0 := CharacterSpec.state_hash(pd.call("get_current_spec"))
	var batch0 := int(spec_r.get("batch_index", 0))
	(pd.get("_btn_batch") as Button).emit_signal("pressed")
	await _frames(9)
	var spec_bt: Dictionary = pd.call("get_current_spec")
	_check(int(spec_bt.get("batch_index", 0)) == batch0 + 1 and CharacterSpec.state_hash(spec_bt) != h_b0 and int(spec_bt.get("seed", 0)) == int(spec_r.get("seed", 0)), "点【换一批】→ 批次 +1、种子不变、指纹变化")
	# 固定种子截图
	pd.call("new_random", 20261221)
	await _frames(9)
	await _shot("03_random_20261221.png")
	# 母版卡片
	var img_before_preset := _texture_bytes((pd.get("_preview_tex") as Dictionary).get("down"))
	var hp0 := CharacterSpec.state_hash(pd.call("get_current_spec"))
	(preset_btns["round_aunt"] as Button).emit_signal("pressed")
	await _frames(10)
	var spec_p: Dictionary = pd.call("get_current_spec")
	_check(String(spec_p.get("archetype", "")) == "round_aunt" and CharacterSpec.state_hash(spec_p) != hp0, "点母版卡片「圆脸妇人」→ 切到 round_aunt")
	var blank_aunt := CharacterSpec.blank("round_aunt", 1, 0)
	var param_diff := 0
	for pid in (blank_aunt["params"] as Dictionary).keys():
		if absf(float(spec_p["params"].get(pid, 0.0)) - float(blank_aunt["params"][pid])) > 0.005:
			param_diff += 1
	_check(param_diff == 0, "点母版回到该母版默认长相（参数与母版空白底模一致）", "差异=%d" % param_diff)
	_check(_texture_bytes((pd.get("_preview_tex") as Dictionary).get("down")) != img_before_preset, "切母版后预览重绘")
	_check(_status_has("已切到母版「圆脸妇人」"), "切母版状态提示")
	await _shot("04_preset_round_aunt.png")

	# ---------- 7. 腿部 10 槽界面 + 完整检查器 ----------
	_log("=== 7. 腿部槽位界面与完整检查器 ===")
	pd.call("load_preset", "clean_youth", false)
	await _frames(7)
	var f_ids2: Array = (pd.get("_slot_choices") as Dictionary).get("foot_L", [])
	pd.call("_on_slot_option_selected", f_ids2.find("foot_boot"), "foot_L")
	await _frames(6)
	var f_idsr: Array = (pd.get("_slot_choices") as Dictionary).get("foot_R", [])
	pd.call("_on_slot_option_selected", f_idsr.find("foot_straw"), "foot_R")
	await _frames(7)
	var sp_legs: Dictionary = pd.call("get_current_spec")
	_check(String(sp_legs["slots"].get("foot_L", "")) == "foot_boot" and String(sp_legs["slots"].get("foot_R", "")) == "foot_straw", "界面分别换左右脚（左短靴 / 右草鞋）互不覆盖")
	# 滚动到腿部槽位并截图
	var leg_body: VBoxContainer = (pd.get("_slot_group_bodies") as Dictionary).get("slots_legs", null) as VBoxContainer
	var rsc: ScrollContainer = pd.get("_right_scroll") as ScrollContainer
	if leg_body != null:
		rsc.scroll_vertical = int(maxf(0.0, leg_body.global_position.y - rsc.global_position.y + rsc.scroll_vertical - 150.0))
	await _frames(5)
	await _shot("05_leg_slots_10.png")
	# 完整检查器
	wr.call("set_full_inspector", true)
	await _frames(10)
	var full_box: Control = pd.get("_full_box") as Control
	var json_view: TextEdit = pd.get("_json_view") as TextEdit
	_check(bool(pd.call("is_full_mode")) and full_box != null and full_box.visible, "点完整检查器 → 随机人物工坊进入完整模式，完整检查器区域可见")
	_check(full_toggle.button_pressed, "右上角完整检查器按钮同步按下")
	_check(rsc.scroll_vertical > 80, "打开完整检查器后右栏自动滚到“全部参数/JSON”区域", "scroll=%d full_y=%.0f" % [rsc.scroll_vertical, full_box.position.y if full_box != null else -1.0])
	_check(json_view != null and json_view.text.find("\"params\"") >= 0 and json_view.text.find("\"slots\"") >= 0 and json_view.text.find("\"ruleset_version\"") >= 0, "档案 JSON 显示完整 params/slots/ruleset_version", "len=%d" % json_view.text.length() if json_view != null else "")
	var meta_l: Label = pd.get("_inspector_meta") as Label
	_check(meta_l != null and meta_l.text.find("规则集：pd-r1-") >= 0 and meta_l.text.find("完整指纹") >= 0, "检查器元信息显示规则集与完整指纹")
	await _shot("02_full_inspector.png")
	wr.call("set_full_inspector", false)
	await _frames(7)
	_check(not bool(pd.call("is_full_mode")) and full_box != null and not full_box.visible and rsc.scroll_vertical == 0, "关闭完整检查器 → 区域隐藏、右栏滚回顶部")

	# ---------- 8. 保存 / 载入 / 坏档 ----------
	_log("=== 8. 保存当前、载入已保存、坏档拒收 ===")
	pd.call("load_preset", "clean_youth", false)
	await _frames(6)
	var spec_to_save: Dictionary = pd.call("get_current_spec")
	var saved_hash := CharacterSpec.state_hash(spec_to_save)
	(pd.get("_btn_save") as Button).emit_signal("pressed")
	await _frames(4)
	var saved_items: Array = pd.get("_saved_items")
	var found_idx := -1
	for i in range(saved_items.size()):
		if String((saved_items[i] as Dictionary).get("hash", "")) == saved_hash:
			found_idx = i
	_check(found_idx >= 0 and FileAccess.file_exists(ProjectSettings.globalize_path(SAVED_INDEX)), "点【保存当前】→ 写入已保存列表与 saved/index.json", "idx=%d count=%d" % [found_idx, saved_items.size()])
	_check(_status_has("已保存"), "保存成功状态栏提示")
	# 改到别的角色再载入
	pd.call("new_random", 20261223)
	await _frames(8)
	_check(CharacterSpec.state_hash(pd.call("get_current_spec")) != saved_hash, "随机换人后与原保存人物不同")
	pd.call("load_saved_index", found_idx)
	await _frames(8)
	var spec_loaded: Dictionary = pd.call("get_current_spec")
	_check(CharacterSpec.state_hash(spec_loaded) == saved_hash and String(spec_loaded.get("archetype", "")) == "clean_youth", "点已保存人物 → 完整恢复原参数/槽位/指纹")
	_check(_status_has("已载入已保存人物"), "载入已保存人物状态栏提示")
	# 坏档：直接塞进内存列表后尝试载入
	(saved_items as Array).append({"name": "损坏测试档", "hash": "bad", "spec": {"wrong": 1}})
	var bad_idx := saved_items.size() - 1
	var hash_good := CharacterSpec.state_hash(pd.call("get_current_spec"))
	pd.call("load_saved_index", bad_idx)
	await _frames(3)
	var last_bad_saved := _last_status()
	_check(CharacterSpec.state_hash(pd.call("get_current_spec")) == hash_good and bool(last_bad_saved.get("error", false)) and String(last_bad_saved.get("text", "")).find("损坏") >= 0, "载入坏档：拒收、保留当前人物并红字提示“损坏”", String(last_bad_saved.get("text", "")))

	# ---------- 9. 导出静态预览 ----------
	_log("=== 9. 导出静态预览（四向 PNG + 2×2 拼图 + JSON + 说明） ===")
	pd.call("new_random", 20261222)
	await _frames(9)
	var spec_exp: Dictionary = pd.call("get_current_spec")
	var exp_hash := CharacterSpec.state_hash(spec_exp)
	(pd.get("_btn_export") as Button).emit_signal("pressed")
	await _frames(8)
	var dir_res := String(pd.call("get_last_export_dir"))
	var dir_abs := CsPaths.abs_path(dir_res) if dir_res != "" else ""
	_check(dir_res != "" and DirAccess.dir_exists_absolute(dir_abs), "点【导出静态预览】→ 生成导出目录", dir_res)
	if dir_abs != "" and DirAccess.dir_exists_absolute(dir_abs):
		var files_bad: Array = []
		for d in ["down", "up", "left", "right"]:
			var p := dir_abs.path_join("%s.png" % d)
			if not FileAccess.file_exists(p):
				files_bad.append(d + ":missing")
				continue
			var im := Image.load_from_file(p)
			if im == null or im.get_width() != 384 or im.get_height() != 576:
				files_bad.append("%s:%s" % [d, str(im.get_size()) if im != null else "null"])
		_check(files_bad.is_empty(), "导出四向 PNG 均为 384×576", str(files_bad))
		var pp := dir_abs.path_join("preview.png")
		var pim := Image.load_from_file(pp) if FileAccess.file_exists(pp) else null
		_check(pim != null and pim.get_width() == 768 and pim.get_height() == 1152, "preview.png 2×2 拼图 768×1152", str(pim.get_size()) if pim != null else "null")
		var json_p := dir_abs.path_join("character_spec.json")
		var json_txt := FileAccess.get_file_as_string(json_p) if FileAccess.file_exists(json_p) else ""
		var back := CharacterSpec.from_json(json_txt)
		_check(not back.is_empty() and CharacterSpec.state_hash(back) == exp_hash, "character_spec.json 可回读且指纹与当前一致", exp_hash.substr(0, 12))
		var notes_p := dir_abs.path_join("preview_notes.txt")
		var notes_txt := FileAccess.get_file_as_string(notes_p) if FileAccess.file_exists(notes_p) else ""
		_check(notes_txt.find("不含动画帧") >= 0 and notes_txt.find("影子图") >= 0 and notes_txt.find(exp_hash) >= 0, "preview_notes.txt 写明 R1 边界（不含动画帧/影子图）并记录指纹")
		_check(_status_has("已导出静态预览"), "导出成功状态栏提示")
		# 复制到测试证据目录，再清理用户导出目录里的这次测试产物
		var dst_abs := ProjectSettings.globalize_path(OUT.path_join("export_sample"))
		var copied := _copy_dir_contents(dir_abs, dst_abs)
		var dst_files_bad: Array = []
		for fn in ["down.png", "up.png", "left.png", "right.png", "preview.png", "character_spec.json", "preview_notes.txt"]:
			if not FileAccess.file_exists(dst_abs.path_join(fn)):
				dst_files_bad.append(fn)
		_check(copied >= 7 and dst_files_bad.is_empty(), "导出样本已复制到测试证据目录 export_sample/", "copied=%d" % copied)
		_rmtree(dir_abs)
		if not _had_exports_dir and DirAccess.dir_exists_absolute(_export_root_abs):
			# 如果父目录为空就顺手清掉
			var pd_dir := DirAccess.open(_export_root_abs)
			if pd_dir != null:
				pd_dir.list_dir_begin()
				var only_dots := true
				var fnx := pd_dir.get_next()
				while fnx != "":
					if fnx != "." and fnx != "..":
						only_dots = false
					fnx = pd_dir.get_next()
				pd_dir.list_dir_end()
				if only_dots:
					DirAccess.remove_absolute(_export_root_abs)
		_log("  EXPORT-SAMPLE %s" % dst_abs)

	# 收尾截图（重置到初始母版）
	pd.call("load_preset", "clean_youth", false)
	await _frames(8)


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var report := OUT.path_join("paperdoll_r1_ui_report_%s.txt" % _tag)
	var tail := "=== SUMMARY paperdoll_r1_ui_test [%s]: PASS=%d FAIL=%d ===" % [_tag, _pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(report, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)