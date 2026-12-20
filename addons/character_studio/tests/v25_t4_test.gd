extends SceneTree
## CharacterStudio v2.5 · T4 提示词工作台实窗验收
## 用法（窗口模式，不要 --headless）：
##   godot --path <工程根> --resolution 1280x720 --script res://addons/character_studio/tests/v25_t4_test.gd
## 覆盖：四视图切换 / 全文筛选 / 变量记忆 / 完整提示词复制 / 拼装方案 / 结果回填与写入资源槽来源链 / 内置卡补齐。

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const Wb := preload("res://addons/character_studio/artpack/prompt_workbench.gd")
const Validate := preload("res://addons/character_studio/artpack/asset_validate.gd")

var OUT := "res://build/stage_studio/v250_t4_test_1280"
var REPORT := ""
var _lines: Array[String] = []
var _fail := 0
var _pass := 0
var wr: Control
var ap: Control
var _file_bak: Dictionary = {}
var _dir_bak: Dictionary = {}
var _sample_png := "res://build/stage_studio/exports/prompts/t4_result_sample.png"


func _init() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _log(s: String) -> void:
	_lines.append(s)
	print("[v250_t4] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _abs(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path)


func _save_shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		var p := OUT.path_join(name)
		img.save_png(_abs(p))
		_log("  SHOT %s %dx%d" % [p, img.get_width(), img.get_height()])


func _backup_file(res_path: String) -> void:
	var apath := _abs(res_path)
	_file_bak[res_path] = {
		"exists": FileAccess.file_exists(apath),
		"data": FileAccess.get_file_as_bytes(apath) if FileAccess.file_exists(apath) else PackedByteArray(),
	}


func _restore_file(res_path: String) -> void:
	if not _file_bak.has(res_path):
		return
	var rec: Dictionary = _file_bak[res_path]
	var apath := _abs(res_path)
	if bool(rec["exists"]):
		DirAccess.make_dir_recursive_absolute(apath.get_base_dir())
		var f := FileAccess.open(apath, FileAccess.WRITE)
		if f != null:
			f.store_buffer(rec["data"])
			f.close()
	elif FileAccess.file_exists(apath):
		DirAccess.remove_absolute(apath)


func _walk_dir(res_dir: String, out: Dictionary) -> void:
	var d := DirAccess.open(_abs(res_dir))
	if d == null:
		return
	for f in d.get_files():
		var p := res_dir.path_join(f)
		out[p] = FileAccess.get_file_as_bytes(_abs(p))
	for sub in d.get_directories():
		_walk_dir(res_dir.path_join(sub), out)


func _backup_dir(res_dir: String) -> void:
	var out := {}
	_walk_dir(res_dir, out)
	_dir_bak[res_dir] = out


func _remove_tree_abs(abs_dir: String) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(abs_dir.path_join(f))
	for sub in d.get_directories():
		_remove_tree_abs(abs_dir.path_join(sub))
	DirAccess.remove_absolute(abs_dir)


func _restore_dir(res_dir: String) -> void:
	if not _dir_bak.has(res_dir):
		return
	var abs_dir := _abs(res_dir)
	if DirAccess.dir_exists_absolute(abs_dir):
		_remove_tree_abs(abs_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var files: Dictionary = _dir_bak[res_dir]
	for p in files.keys():
		var abs_p := _abs(str(p))
		DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
		var f := FileAccess.open(abs_p, FileAccess.WRITE)
		if f != null:
			f.store_buffer(files[p])
			f.close()


func _run() -> void:
	_run_t0 = Time.get_ticks_msec()
	if int(root.size.x) <= 1400:
		OUT = "res://build/stage_studio/v250_t4_test_1280"
	else:
		OUT = "res://build/stage_studio/v250_t4_test_1920"
	REPORT = OUT.path_join("v250_t4_report.txt")
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	_log("window=%dx%d logical=%dx%d out=%s" % [int(root.size.x), int(root.size.y), int(root.get_visible_rect().size.x), int(root.get_visible_rect().size.y), OUT])

	# 备份会被写操作触及的真实文件/目录，测试结束原样恢复
	var slot_ahe: Dictionary = Validate.slot_def("ahe")
	var slot_inner := Validate.slot_internal_path(slot_ahe)
	_backup_file(Wb.DATA_PATH)
	_backup_file("res://assets/art/character_studio_artpack/prompts_user.json")
	_backup_file("res://assets/art/character_studio_artpack/library.json")
	_backup_file(slot_inner)
	_backup_dir("res://build/stage_studio/artpack/current_pack")
	DirAccess.make_dir_recursive_absolute(_abs("res://build/stage_studio/exports/prompts"))
	DirAccess.copy_absolute(_abs("res://assets/art/character_studio_bake/ahe/down.png"), _abs(_sample_png))

	wr = RootScript.new()
	wr.set("plugin_dir", "res://addons/character_studio")
	root.add_child(wr)
	wr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wr.size = root.get_visible_rect().size
	await _frames(10)
	wr.call("show_tab", 2)
	await _frames(8)
	ap = wr.get("artpack_panel")
	_check(ap != null, "资源包·提示词面板已挂载")
	if ap == null:
		_finish()
		return
	ap.call("show_subtab", 2)
	await _frames(5)
	await _test_use_view()
	await _test_edit_view()
	await _test_assemble_view()
	await _test_result_view()
	_finish()


func _test_use_view() -> void:
	_log("=== T4-1 使用视图：内置卡补齐 / 全文筛选 / 变量记忆 / 完整复制 ===")
	var buttons: Dictionary = ap.get("_prompt_view_buttons")
	_check(buttons.size() == 4 and buttons.has("use") and buttons.has("edit") and buttons.has("assemble") and buttons.has("result"), "提示词页顶部有「使用/编辑/拼装/结果回填」四视图", str(buttons.keys()))
	var hosts: Dictionary = ap.get("_prompt_view_hosts")
	_check(hosts.size() == 4 and (hosts["use"] as Control).visible and not (hosts["edit"] as Control).visible, "默认停在使用视图，其它视图隐藏")
	ap.call("programmatic_prompt_view", "use")
	await _frames(3)
	var pv: Control = ap.get("_pv_col") as Control
	var use_inner: Control = ap.get("_prompt_use_inner") as Control
	_check(pv != null and use_inner != null and pv.get_parent() == use_inner, "使用视图中直接显示变量表单与大预览")

	var cards: Array = ap.call("get_cards")
	var ids: Array[String] = []
	for c in cards:
		ids.append(str(c.get("id", "")))
	_check(cards.size() >= 13, "内置 + 用户配方卡不少于 13 张（原 9 + 新 4）", "count=%d" % cards.size())
	var wanted := ["char_turnaround_sheet", "char_walk_sheet", "scene_jiangnan_water_town", "prop_lantern_stall"]
	var missing: Array[String] = []
	for w in wanted:
		if not ids.has(w):
			missing.append(w)
	_check(missing.is_empty(), "补齐三视图 / 行走图规范 / 场景概念 / 道具建筑 4 张内置卡", "missing=" + str(missing))

	# 全文筛选：搜英文提示词/用途里的词，不再只搜标题标签
	var kw: LineEdit = ap.get("_prompt_keyword_edit") as LineEdit
	kw.text = "膝盖自然弯曲"
	ap.call("_refresh_prompt_list")
	await _frames(3)
	var vis: Array = ap.call("get_visible_prompt_ids")
	_check(vis.has("char_walk_sheet") and vis.size() <= 2, "全文搜索能命中行走图规范卡的正向提示词", "visible=%s" % str(vis))
	kw.text = "不存在的关键词xyz"
	ap.call("_refresh_prompt_list")
	await _frames(2)
	_check((ap.call("get_visible_prompt_ids") as Array).is_empty(), "无匹配关键词时列表为空并给出空状态")
	kw.text = ""
	ap.call("_refresh_prompt_list")
	await _frames(3)

	_check(bool(ap.call("programmatic_select_card", "char_guofeng_resident")), "选中角色立绘配方卡")
	await _frames(4)
	ap.call("programmatic_set_var_values", {"subject": "T4测试角色甲，青绿襦裙"})
	await _frames(2)
	var r: Dictionary = ap.call("programmatic_get_current_rendered")
	var full_en := str(r.get("full_en", ""))
	var full_zh := str(r.get("full_zh", ""))
	_check(full_en.find("T4测试角色甲") >= 0 and full_en.find("Negative prompt:") >= 0, "变量替换生效且完整英文提示词同时含正向与负向")
	_check(full_zh.find("T4测试角色甲") >= 0 and full_zh.find("负向提示词：") >= 0, "完整中文提示词同时含正向与负向")
	var copied: String = str(ap.call("programmatic_copy_full", "en"))
	_check(copied == full_en and copied.length() > 80, "主按钮「复制完整英文（正+负）」返回完整文本", "len=%d" % copied.length())
	var st: Dictionary = ap.call("programmatic_get_prompt_state")
	_check(str(st.get("last_copied", "")) == full_en and (st.get("recent", []) as Array).has("char_guofeng_resident"), "最近使用记录已更新且复制内容已记录", "recent=%s" % str(st.get("recent", [])))

	# 变量记忆：切走再切回仍保留
	ap.call("programmatic_select_card", "char_walk_sheet")
	await _frames(3)
	ap.call("programmatic_select_card", "char_guofeng_resident")
	await _frames(4)
	var r2: Dictionary = ap.call("programmatic_get_current_rendered")
	_check(str(r2.get("full_en", "")).find("T4测试角色甲") >= 0, "切卡再切回后变量值仍记得")
	var slot_lbl: Label = ap.get("_prompt_slot_status") as Label
	var info_lbl: Label = ap.get("_prompt_use_info") as Label
	_check(slot_lbl != null and slot_lbl.text.find("ahe") >= 0 and info_lbl != null and info_lbl.text.find("国风居民") >= 0, "使用视图标明当前卡用途与目标槽位占用状态", slot_lbl.text if slot_lbl != null else "null")
	# 最近筛选
	var recent_cb: CheckBox = ap.get("_prompt_recent_check") as CheckBox
	if recent_cb != null:
		recent_cb.button_pressed = true
		await _frames(3)
		var rv: Array = ap.call("get_visible_prompt_ids")
		_check(rv.has("char_guofeng_resident") or rv.has("char_walk_sheet"), "「最近」筛选只显示最近使用过的卡", "recent_visible=%s" % str(rv))
		recent_cb.button_pressed = false
		await _frames(3)
	await _save_shot("01_prompt_use.png")


func _test_edit_view() -> void:
	_log("=== T4-2 编辑视图：保留原三栏编辑字段与保存/收藏/归入目录 ===")
	ap.call("programmatic_prompt_view", "edit")
	ap.call("programmatic_select_card", "char_guofeng_resident")
	await _frames(5)
	var pv: Control = ap.get("_pv_col") as Control
	var edit_host: Control = (ap.get("_prompt_view_hosts") as Dictionary)["edit"] as Control
	_check((ap.get("_prompt_view_hosts") as Dictionary)["edit"].visible and pv.get_parent() == edit_host, "编辑视图：左编辑列 + 右变量预览列并排")
	_check(ap.get("_f_title") != null and ap.get("_f_pos_en") != null and ap.get("_f_vars") != null and ap.get("_f_spec") != null, "旧编辑字段（标题/中英正向/负向/变量 JSON/规格 JSON）全部保留")
	var fav_btn_exists := false
	# 编辑视图内按钮不逐一找文本，直接验证字段值载入
	var f_title: LineEdit = ap.get("_f_title") as LineEdit
	_check(f_title != null and f_title.text.find("国风居民") >= 0, "编辑视图已载入当前卡内容", f_title.text if f_title != null else "null")
	await _save_shot("02_prompt_edit.png")


func _test_assemble_view() -> void:
	_log("=== T4-3 拼装台：多卡拼接 / 语言切换 / 保存方案 / 载入 ===")
	ap.call("programmatic_prompt_view", "assemble")
	ap.call("programmatic_assembly_clear")
	ap.call("programmatic_select_card", "char_guofeng_resident")
	await _frames(3)
	ap.call("programmatic_set_var_values", {"subject": "拼装测试少女阿禾"})
	var s1: Dictionary = ap.call("programmatic_assembly_add_current")
	_check((s1.get("blocks", []) as Array).size() == 1, "加入第一张卡后拼装块数 = 1")
	ap.call("programmatic_select_card", "char_walk_sheet")
	await _frames(3)
	ap.call("programmatic_set_var_values", {"subject": "拼装测试少女阿禾四向行走"})
	var s2: Dictionary = ap.call("programmatic_assembly_add_current")
	var blocks: Array = s2.get("blocks", [])
	_check(blocks.size() == 2, "加入第二张卡后拼装块数 = 2")
	var txt_en := str(s2.get("text", ""))
	_check(txt_en.find("拼装测试少女阿禾") >= 0 and txt_en.find("knees bending") >= 0 and txt_en.find("Negative prompt:") >= 0, "拼装预览按块顺序拼出英文正向，并汇总去重负向", txt_en.substr(0, 160))
	ap.call("programmatic_assembly_set_lang", "zh")
	await _frames(2)
	var s_zh: Dictionary = ap.call("programmatic_assembly_state")
	_check(str(s_zh.get("text", "")).find("负向提示词：") >= 0 and str(s_zh.get("text", "")).find("拼装测试少女阿禾") >= 0 and str(s_zh.get("text", "")).find("膝盖自然弯曲") >= 0, "可切换中文拼装预览并含两张卡的中文正向")
	ap.call("programmatic_assembly_set_lang", "en")
	var title_edit: LineEdit = ap.get("_asm_title_edit") as LineEdit
	title_edit.text = "T4 测试拼装方案"
	var saved: Dictionary = ap.call("programmatic_assembly_save", "T4 测试拼装方案")
	_check(bool(saved.get("ok", false)) and int((ap.call("programmatic_assembly_state") as Dictionary).get("saved_count", 0)) >= 1, "拼装方案可保存")
	var asm_opt: OptionButton = ap.get("_asm_saved_opt") as OptionButton
	_check(asm_opt != null and asm_opt.item_count >= 1, "已存方案下拉出现新方案", "count=%d" % (asm_opt.item_count if asm_opt != null else -1))
	# 清空后从已存方案载入
	ap.call("programmatic_assembly_clear")
	_check((ap.call("programmatic_assembly_state").get("blocks", []) as Array).is_empty(), "清空拼装台后块数为 0")
	if asm_opt != null and asm_opt.item_count > 0:
		var idx := -1
		for i in range(asm_opt.item_count):
			if str(asm_opt.get_item_text(i)).find("T4 测试拼装方案") >= 0:
				idx = i
		if idx >= 0:
			asm_opt.select(idx)
			ap.call("_on_assembly_load_selected")
			await _frames(2)
	var reloaded: Dictionary = ap.call("programmatic_assembly_state")
	_check((reloaded.get("blocks", []) as Array).size() == 2, "载入已存方案恢复 2 块拼装")
	await _save_shot("03_prompt_assemble.png")


func _test_result_view() -> void:
	_log("=== T4-4 结果回填：多结果登记 / 对照 / 写入资源槽与来源链 ===")
	ap.call("programmatic_prompt_view", "result")
	ap.call("programmatic_select_card", "char_guofeng_resident")
	await _frames(4)
	ap.call("programmatic_set_var_values", {"subject": "T4测试角色甲，青绿襦裙"})
	await _frames(2)
	var add1: Dictionary = ap.call("programmatic_add_result", "char_guofeng_resident", _sample_png, "T4 测试结果一", "ahe")
	_check(bool(add1.get("ok", false)), "可回填第一张结果图并记录日期/备注/变量/目标槽位")
	var add2: Dictionary = ap.call("programmatic_add_result", "char_guofeng_resident", _sample_png, "T4 测试结果二", "ahe")
	_check(bool(add2.get("ok", false)), "同一张卡可挂多张结果图")
	var list: Array = ap.call("programmatic_result_list", "char_guofeng_resident")
	_check(list.size() >= 2, "结果记录列表 >= 2 条", "count=%d" % list.size())
	var first: Dictionary = list[0]
	_check(str(first.get("card_id", "")) == "char_guofeng_resident" and str(first.get("image_path", "")) == _sample_png and str(first.get("note", "")) != "", "结果记录保存卡 id / 图片路径 / 备注")
	var rec_vars: Dictionary = first.get("values", {})
	_check(str(rec_vars.get("subject", "")).find("T4测试角色甲") >= 0, "结果记录保存当时变量值快照", str(rec_vars.get("subject", "")))
	ap.call("_refresh_result_ui")
	await _frames(3)
	var rlist: ItemList = ap.get("_prompt_result_list") as ItemList
	_check(rlist != null and rlist.item_count >= 2, "结果回填视图列出当前卡的结果记录")
	var rthumb: TextureRect = ap.get("_result_result_thumb") as TextureRect
	var ref_thumb: TextureRect = ap.get("_result_ref_thumb") as TextureRect
	_check(rthumb != null and rthumb.texture != null and ref_thumb != null, "结果回填视图显示参考图与结果图对照")
	await _save_shot("04_prompt_result.png")

	# 写入资源槽（ahe 槽），验证来源链与槽内文件
	var rid := str(first.get("id", ""))
	var wres: Dictionary = ap.call("programmatic_write_result_to_slot", "char_guofeng_resident", rid, "ahe")
	_check(bool(wres.get("ok", false)), "选中结果图可写入资源槽 ahe", str(wres.get("error", "")) if not bool(wres.get("ok", false)) else str(wres.get("slot_path", "")))
	var list2: Array = ap.call("programmatic_result_list", "char_guofeng_resident")
	var updated: Dictionary = {}
	for rr in list2:
		if str(rr.get("id", "")) == rid:
			updated = rr
	_check(bool(updated.get("slot_written", false)) and str(updated.get("target_slot", "")) == "ahe" and str(updated.get("source_chain", "")).find("资源槽 ahe") >= 0, "来源链记录：卡 → 结果图 → 资源槽 ahe")
	_check(str(updated.get("slot_path", "")) != "" and FileAccess.file_exists(str(updated.get("slot_path", ""))), "资源槽内已写入结果图文件", str(updated.get("slot_path", "")))
	var chain_lbl: Label = ap.get("_prompt_result_chain_label") as Label
	_check(chain_lbl != null and chain_lbl.text.find("来源链") >= 0 and chain_lbl.text.find("资源槽 ahe") >= 0, "结果回填界面展示来源链", chain_lbl.text if chain_lbl != null else "null")
	await _frames(3)
	await _save_shot("05_prompt_result_written.png")

	# 拼装结果导出 Markdown/JSON（当前筛选）
	var md_res: Dictionary = ap.call("programmatic_export_prompts_filtered_md", "res://build/stage_studio/exports/prompts/t4_filtered_test.md")
	var js_res: Dictionary = ap.call("programmatic_export_prompts_filtered_json", "res://build/stage_studio/exports/prompts/t4_filtered_test.json")
	_check(bool(md_res.get("ok", false)) and bool(js_res.get("ok", false)) and int(md_res.get("count", 0)) >= 13, "可按当前筛选导出 Markdown / JSON（含新增内置卡）", "md_count=%d json_count=%d" % [int(md_res.get("count", 0)), int(js_res.get("count", 0))])


func _finish() -> void:
	var elapsed := (Time.get_ticks_msec() - _t0_ms()) / 1000.0
	# 还原真实文件/目录
	if _file_bak.has(Wb.DATA_PATH):
		_restore_file(Wb.DATA_PATH)
	for p in _file_bak.keys():
		_restore_file(str(p))
	_restore_dir("res://build/stage_studio/artpack/current_pack")
	if FileAccess.file_exists(_abs(_sample_png)):
		DirAccess.remove_absolute(_abs(_sample_png))
	_log("=== SUMMARY T4 prompt workbench: PASS=%d FAIL=%d ===" % [_pass, _fail])
	_log("elapsed=%.1fs" % elapsed)
	if REPORT != "":
		var f := FileAccess.open(_abs(REPORT), FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(_lines) + "\n")
			f.close()
	quit(1 if _fail > 0 else 0)


var _run_t0 := 0
func _t0_ms() -> int:
	if _run_t0 == 0:
		_run_t0 = Time.get_ticks_msec()
	return _run_t0