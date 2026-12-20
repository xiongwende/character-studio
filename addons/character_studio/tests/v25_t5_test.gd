extends SceneTree
## CharacterStudio v2.5 · T5 AI 通用接口实窗验收（B1 调用层 + B2 回填层 + 设置 + 适配器协议）
## 用法（窗口模式，不要 --headless）：
##   godot --path <工程根> --resolution 1280x720 --script res://addons/character_studio/tests/v25_t5_test.gd
## 不真实联网：本地模拟器跑通全流程；OpenAI 兼容适配器用纯函数验证请求体/响应解析/错误归一。

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const Wb := preload("res://addons/character_studio/artpack/prompt_workbench.gd")
const Validate := preload("res://addons/character_studio/artpack/asset_validate.gd")
const Oa := preload("res://addons/character_studio/ai/ai_provider_openai_image.gd")
const Bf := preload("res://addons/character_studio/ai/ai_backfill.gd")
const Bridge := preload("res://addons/character_studio/ai/ai_bridge.gd")
const Settings := preload("res://addons/character_studio/ai/ai_settings.gd")

var OUT := "res://build/stage_studio/v250_t5_test_1280"
var REPORT := ""
var _lines: Array[String] = []
var _fail := 0
var _pass := 0
var wr: Control
var ap: Control
var ai: Control
var _file_bak: Dictionary = {}
var _dir_bak: Dictionary = {}
var _generated: Array[String] = []
var _run_t0 := 0


func _init() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _log(s: String) -> void:
	_lines.append(s)
	print("[v250_t5] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _abs(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	return p


func _save_shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		var p := OUT.path_join(name)
		img.save_png(_abs(p))
		_log("  SHOT %s %dx%d" % [p, img.get_width(), img.get_height()])


func _backup_file(p: String) -> void:
	var apath := _abs(p)
	_file_bak[p] = {"exists": FileAccess.file_exists(apath), "data": FileAccess.get_file_as_bytes(apath) if FileAccess.file_exists(apath) else PackedByteArray()}


func _restore_file(p: String) -> void:
	if not _file_bak.has(p):
		return
	var rec: Dictionary = _file_bak[p]
	var apath := _abs(p)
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
		OUT = "res://build/stage_studio/v250_t5_test_1280"
	else:
		OUT = "res://build/stage_studio/v250_t5_test_1920"
	REPORT = OUT.path_join("v250_t5_report.txt")
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	_log("window=%dx%d logical=%dx%d out=%s" % [int(root.size.x), int(root.size.y), int(root.get_visible_rect().size.x), int(root.get_visible_rect().size.y), OUT])

	var slot_ahe: Dictionary = Validate.slot_def("ahe")
	var slot_inner := Validate.slot_internal_path(slot_ahe)
	_backup_file(Settings.DEFAULT_DATA_PATH)
	_backup_file(Wb.DATA_PATH)
	_backup_file("res://assets/art/character_studio_artpack/prompts_user.json")
	_backup_file("res://assets/art/character_studio_artpack/library.json")
	_backup_file(slot_inner)
	_backup_dir("res://build/stage_studio/artpack/current_pack")

	wr = RootScript.new()
	wr.set("plugin_dir", "res://addons/character_studio")
	root.add_child(wr)
	wr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wr.size = root.get_visible_rect().size
	await _frames(10)
	wr.call("show_tab", 2)
	await _frames(8)
	ap = wr.get("artpack_panel")
	ai = wr.get("ai_panel")
	_check(ap != null and ai != null, "资源包·提示词面板与 AI 覆盖层已挂载")
	if ap == null or ai == null:
		_finish()
		return
	ap.call("show_subtab", 2)
	await _frames(5)
	await _test_open_from_card()
	await _test_mock_flow()
	await _test_polish_and_img2img()
	await _test_cancel_retry_and_validation()
	await _test_openai_adapter_pure()
	await _test_auto_write_flow()
	await _test_prompt_chain_ui()
	_finish()


func _test_open_from_card() -> void:
	_log("=== T5-1 从提示词卡「用 AI 生成…」进入：带上下文 + 设置默认本地模拟器 ===")
	ap.call("programmatic_select_card", "char_guofeng_resident")
	await _frames(4)
	ap.call("programmatic_set_var_values", {"subject": "T5测试角色乙，青绿襦裙"})
	await _frames(2)
	ap.call("programmatic_prompt_view", "use")
	await _frames(2)
	ap.call("request_ai_generate", "card")
	await _frames(4)
	_check(bool(ai.get("visible")), "点提示词卡「用 AI 生成…」打开 AI 窗口")
	var ctx: Dictionary = ap.call("programmatic_get_ai_context")
	_check(str(ctx.get("card_id", "")) == "char_guofeng_resident" and str(ctx.get("slot", "")) == "ahe", "上下文带出当前卡 id 与目标槽位 ahe", "id=%s slot=%s" % [str(ctx.get("card_id", "")), str(ctx.get("slot", ""))])
	var src_lbl: Label = ai.get("_source_label") as Label
	_check(src_lbl != null and src_lbl.text.find("国风居民") >= 0 and src_lbl.text.find("ahe") >= 0, "窗口顶部用大白话标明来源卡与目标槽位", src_lbl.text if src_lbl != null else "null")
	var pe: TextEdit = ai.get("_prompt_edit") as TextEdit
	var ne: LineEdit = ai.get("_neg_edit") as LineEdit
	_check(pe != null and pe.text.find("T5测试角色乙") >= 0 and pe.text.length() > 30, "正向提示词自动带入并已替换变量", "len=%d" % (pe.text.length() if pe != null else 0))
	_check(ne != null and ne.text.strip_edges() != "", "负向提示词自动带入")
	var slot_e: LineEdit = ai.get("_slot_edit") as LineEdit
	_check(slot_e != null and slot_e.text == "ahe", "目标槽位自动填 ahe")
	var model_e: LineEdit = ai.get("_model_edit") as LineEdit
	_check(model_e != null and model_e.text.find("mock") >= 0, "默认使用本地模拟器模型（不联网先跑通）", model_e.text if model_e != null else "null")
	var save_res: Dictionary = ai.call("programmatic_set_form", "mock", {"model": "mock-painter-fast", "size": "768x768", "max_retries": 0}, false)
	_check(bool(save_res.get("ok", false)), "可切换到模拟器并设置模型/重试次数")
	await _frames(3)
	await _save_shot("01_ai_card_context.png")


func _test_mock_flow() -> void:
	_log("=== T5-2 文生图（本地模拟）→ 自动登记到当前卡结果图册 → 确认后一键写入资源槽 ===")
	var before_list: Array = ap.call("programmatic_result_list", "char_guofeng_resident")
	var before_n := before_list.size()
	ai.call("programmatic_set_auto_flags", true, false)
	await _frames(2)
	var sub: Dictionary = ai.call("programmatic_submit", "text2image")
	_check(bool(sub.get("ok", false)), "B1 提交文生图任务成功", str(sub.get("error", "")))
	if not bool(sub.get("ok", false)):
		return
	var tid := str(sub.get("task_id", ""))
	var t: Dictionary = await ai.call("programmatic_wait_task", tid, 12.0)
	_check(str(t.get("state", "")) == "succeeded", "模拟器任务完成（succeeded）", "state=%s err=%s" % [str(t.get("state", "")), str((t.get("error", {}) as Dictionary).get("message", ""))])
	var result: Dictionary = t.get("result", {})
	var img_path := str(result.get("image_path", ""))
	_check(bool(result.get("simulated", false)) and img_path != "" and FileAccess.file_exists(_abs(img_path)), "结果明确标注 simulated，并产出本地图片", img_path)
	if img_path != "":
		_generated.append(img_path)
	var img := Image.new()
	var img_ok := img.load(_abs(img_path)) == OK if img_path != "" else false
	_check(img_ok and img.get_width() == 512 and img.get_height() == 512, "模拟结果图可读且为 512×512", "%dx%d" % [img.get_width(), img.get_height()] if img_ok else "load failed")
	var thumb: TextureRect = ai.get("_result_thumb") as TextureRect
	var pb: ProgressBar = ai.get("_progress") as ProgressBar
	_check(thumb != null and thumb.texture != null and pb != null and int(pb.value) == 100, "结果预览显示图片，进度条到 100%")
	# 自动回填（B2）
	var after_list: Array = ap.call("programmatic_result_list", "char_guofeng_resident")
	_check(after_list.size() == before_n + 1, "B2 自动登记：当前卡结果图册新增 1 条", "%d → %d" % [before_n, after_list.size()])
	var rec: Dictionary = after_list[0] if not after_list.is_empty() else {}
	_check(str(rec.get("ai_task_id", "")) == tid and bool(rec.get("ai_generated", false)), "结果记录带 AI 任务号与 ai_generated 标记", str(rec.get("ai_task_id", "")))
	_check(str(rec.get("ai_provider", "")) == "mock" and str(rec.get("ai_model", "")) == "mock-painter-fast" and bool(rec.get("ai_simulated", false)), "来源记录保存服务商 / 模型 / 模拟标记", "%s/%s sim=%s" % [str(rec.get("ai_provider", "")), str(rec.get("ai_model", "")), str(rec.get("ai_simulated", ""))])
	var vals: Dictionary = rec.get("values", {})
	_check(str(vals.get("subject", "")).find("T5测试角色乙") >= 0, "结果记录保存当时变量快照", str(vals.get("subject", "")))
	_check(str(rec.get("source_chain", "")).find("AI 模拟") >= 0 and str(rec.get("source_chain", "")).find("配方卡") >= 0 and str(rec.get("image_path", "")) == img_path, "来源链含：AI 模拟 → 配方卡 → 结果图 → 资源槽", str(rec.get("source_chain", "")))
	_check(bool(rec.get("slot_written", false)) == false, "自动登记阶段不写资源槽（需用户确认）")
	var wb_sum: Dictionary = ai.call("programmatic_get_summary")
	_check(str(wb_sum.get("last_result_record_id", "")) == str(rec.get("id", "")), "窗口记录已登记的结果记录 id", str(wb_sum.get("last_result_record_id", "")))
	var info: Label = ai.get("_result_info") as Label
	_check(info != null and info.text.find("模拟") >= 0 and info.text.find("已登记结果记录") >= 0, "结果区显示模拟来源与已登记记录")
	await _frames(3)
	await _save_shot("02_ai_result_backfilled.png")

	# 手动确认写槽
	var rid := str(rec.get("id", ""))
	var w: Dictionary = ai.call("programmatic_write_result_to_slot", tid, "ahe")
	_check(bool(w.get("ok", false)), "确认后一键写入目标资源槽 ahe", str(w.get("error", "")) if not bool(w.get("ok", false)) else str(w.get("slot_path", "")))
	var list2: Array = ap.call("programmatic_result_list", "char_guofeng_resident")
	var rec2: Dictionary = {}
	for r in list2:
		if str(r.get("id", "")) == rid:
			rec2 = r
	_check(bool(rec2.get("slot_written", false)) and str(rec2.get("target_slot", "")) == "ahe" and str(rec2.get("slot_path", "")) != "" and FileAccess.file_exists(_abs(str(rec2.get("slot_path", "")))), "资源槽内文件已写入且记录 slot_written / target_slot / slot_path", str(rec2.get("slot_path", "")))
	var chain := str(rec2.get("source_chain", ""))
	_check(chain.find("AI 模拟") >= 0 and chain.find("资源槽 ahe") >= 0 and chain.find("已写入") >= 0, "写入槽位后仍保留 AI 来源链（不退化为普通来源链）", chain)
	var w2: Dictionary = ai.call("programmatic_write_result_to_slot", tid, "ahe")
	var btns_ok := true
	var ws_btn: Button = ai.get("_write_slot_btn") as Button
	if ws_btn == null or not ws_btn.disabled or ws_btn.text.find("已写入") < 0:
		btns_ok = false
	_check(btns_ok, "写入后按钮变为“已写入资源槽 ✓”且禁用，防止重复覆盖")
	await _frames(3)
	await _save_shot("03_ai_written_slot.png")


func _test_polish_and_img2img() -> void:
	_log("=== T5-3 提示词润色 & 图生图（模拟）→ 不自动回填时手动登记 ===")
	ai.call("programmatic_set_auto_flags", false, false)
	await _frames(2)
	var rec_n0: int = (ap.call("programmatic_result_list", "char_guofeng_resident") as Array).size()
	var sub: Dictionary = ai.call("programmatic_submit", "prompt_polish")
	_check(bool(sub.get("ok", false)), "提交提示词润色任务成功", str(sub.get("error", "")))
	if bool(sub.get("ok", false)):
		var tid := str(sub.get("task_id", ""))
		var t: Dictionary = await ai.call("programmatic_wait_task", tid, 12.0)
		var result: Dictionary = t.get("result", {})
		_check(str(t.get("state", "")) == "succeeded" and str(result.get("text", "")).find("本地模拟润色") >= 0 and str(result.get("image_path", "")) == "", "润色任务只返回文字（标注本地模拟润色），不产出图片", str(result.get("text", "")).substr(0, 36))
		var rec_n1: int = (ap.call("programmatic_result_list", "char_guofeng_resident") as Array).size()
		_check(rec_n1 == rec_n0, "文字结果不会误登记为结果图", "%d → %d" % [rec_n0, rec_n1])
		var back_res: Dictionary = ai.call("programmatic_apply_result_to_card", tid)
		_check(not bool(back_res.get("ok", false)) and str(back_res.get("error", "")).find("文字") >= 0, "手动登记文字结果会被拒绝并说明原因", str(back_res.get("error", "")))

	# 图生图：参考图用上一步模拟结果图（存在）
	var refs: Array = ap.call("programmatic_result_list", "char_guofeng_resident")
	var ref_path := str(refs[0].get("image_path", "")) if not refs.is_empty() else ""
	(ai.get("_ref_edit") as LineEdit).text = ref_path
	(ai.get("_prompt_edit") as TextEdit).text = "把参考图改成黄昏暖色调，保留主体构图"
	var sub2: Dictionary = ai.call("programmatic_submit", "image2image")
	_check(bool(sub2.get("ok", false)), "提交图生图任务成功", str(sub2.get("error", "")))
	if bool(sub2.get("ok", false)):
		var tid2 := str(sub2.get("task_id", ""))
		var t2: Dictionary = await ai.call("programmatic_wait_task", tid2, 12.0)
		var res2: Dictionary = t2.get("result", {})
		var img2 := str(res2.get("image_path", ""))
		if img2 != "":
			_generated.append(img2)
		_check(str(t2.get("state", "")) == "succeeded" and img2 != "" and FileAccess.file_exists(_abs(img2)) and img2 != ref_path, "图生图产出新的结果图文件", img2)
		_check((ap.call("programmatic_result_list", "char_guofeng_resident") as Array).size() == rec_n0, "关闭自动登记时不会偷偷写入结果图册")
		var m: Dictionary = ai.call("programmatic_apply_result_to_card", tid2)
		_check(bool(m.get("ok", false)) and str(m.get("record", {}).get("ai_task_id", "")) == tid2, "手动点“登记到卡结果图册”成功并带同一任务号")
		_check((ap.call("programmatic_result_list", "char_guofeng_resident") as Array).size() == rec_n0 + 1, "手动登记后结果图册新增 1 条")


func _test_cancel_retry_and_validation() -> void:
	_log("=== T5-4 取消 / 重试 / 校验错误 / 服务商缺配置错误 ===")
	ai.call("programmatic_set_auto_flags", false, false)
	await _frames(2)
	var sub: Dictionary = ai.call("programmatic_submit", "text2image")
	_check(bool(sub.get("ok", false)), "提交一个模拟任务用于取消测试")
	if bool(sub.get("ok", false)):
		var tid := str(sub.get("task_id", ""))
		var n_before_cancel: int = (ap.call("programmatic_result_list", "char_guofeng_resident") as Array).size()
		await _frames(2)
		var c: Dictionary = ai.get("bridge").call("cancel_task", tid)
		_check(bool(c.get("ok", false)), "B1 取消接口返回成功")
		await _frames(12)
		var t: Dictionary = ai.get("bridge").call("get_task", tid)
		_check(str(t.get("state", "")) == "cancelled", "取消后任务状态为 cancelled（不会被迟到的适配器回调改写）", str(t.get("state", "")))
		_check((ap.call("programmatic_result_list", "char_guofeng_resident") as Array).size() == n_before_cancel, "取消的任务不会登记结果记录")
		var retry_btn: Button = ai.get("_retry_btn") as Button
		_check(retry_btn != null and not retry_btn.disabled, "取消后“重试失败任务”按钮可用")
		var r2: Dictionary = ai.get("bridge").call("retry_task", tid, ai)
		_check(bool(r2.get("ok", false)) and str(r2.get("task_id", "")) != "" and str(r2.get("task_id", "")) != tid, "重试生成新任务（不覆盖旧取消记录）", str(r2.get("task_id", "")))
		if bool(r2.get("ok", false)):
			var tid2 := str(r2.get("task_id", ""))
			var t2: Dictionary = await ai.call("programmatic_wait_task", tid2, 12.0)
			if str(t2.get("state", "")) == "succeeded":
				var ip := str(t2.get("result", {}).get("image_path", ""))
				if ip != "":
					_generated.append(ip)
			_check(str(t2.get("state", "")) == "succeeded", "重试任务可正常完成", str(t2.get("state", "")))

	# 空提示词校验
	(ai.get("_prompt_edit") as TextEdit).text = "   "
	var e1: Dictionary = ai.call("programmatic_submit", "text2image")
	_check(not bool(e1.get("ok", false)) and str(e1.get("error", "")).find("提示词为空") >= 0, "空提示词提交被拦下并给出人话原因", str(e1.get("error", "")))
	# 超长/未知任务类型校验
	var br: RefCounted = ai.get("bridge")
	var vbad: Dictionary = br.call("validate_request", br.call("make_request", "video", "x"), "mock")
	_check(not bool(vbad.get("ok", false)) and str(vbad.get("error", "")).find("不支持的任务类型") >= 0, "未知任务类型被校验拒绝", str(vbad.get("error", "")))

	# OpenAI 适配器：图片类服务不支持图生图 → 提交前拦截
	var res_form: Dictionary = ai.call("programmatic_set_form", "openai_image", {"model": "gpt-image-1", "base_url": "https://api.openai.com/v1", "api_key": "", "timeout_sec": 30, "max_retries": 0}, false)
	_check(bool(res_form.get("ok", false)), "可切换服务商到 OpenAI 兼容接口")
	(ai.get("_prompt_edit") as TextEdit).text = "江南水乡小店，青瓦白墙"
	(ai.get("_ref_edit") as LineEdit).text = "res://some_ref.png"
	var e2: Dictionary = ai.call("programmatic_submit", "image2image")
	_check(not bool(e2.get("ok", false)) and str(e2.get("error", "")).find("不支持「图生图」") >= 0 and str(e2.get("error", "")).find("文生图、提示词润色") >= 0, "服务商能力不匹配时提交前拦截并说明它支持什么", str(e2.get("error", "")))
	# 缺 Key → 任务失败并给下一步指引（不重试）
	(ai.get("_ref_edit") as LineEdit).text = ""
	var sub_f: Dictionary = ai.call("programmatic_submit", "text2image")
	_check(bool(sub_f.get("ok", false)), "缺 Key 时仍创建任务（由适配器给出统一失败原因）")
	if bool(sub_f.get("ok", false)):
		var tf := str(sub_f.get("task_id", ""))
		var t_f: Dictionary = await ai.call("programmatic_wait_task", tf, 8.0)
		var err: Dictionary = t_f.get("error", {})
		_check(str(t_f.get("state", "")) == "failed" and str(err.get("code", "")) == "config" and str(err.get("message", "")).find("API Key") >= 0 and str(err.get("message", "")).find("下一步") >= 0, "缺 Base URL/API Key 失败原因统一为 config + 下一步指引", str(err.get("message", "")))
		_check(int(t_f.get("attempts", 0)) == 1, "max_retries=0 时不自动重试", "attempts=%d" % int(t_f.get("attempts", 0)))
		var rb: Button = ai.get("_retry_btn") as Button
		_check(rb != null and not rb.disabled, "失败后“重试失败任务”按钮可用")
		await _frames(3)
		await _save_shot("04_ai_error_state.png")

	# 密钥打码与设置只存 user://
	ai.call("programmatic_set_form", "openai_image", {"api_key": "sk-test-1234567890abcdef"}, true)
	var sum: Dictionary = ai.call("programmatic_get_summary")
	var prov: Dictionary = (sum.get("providers", {}) as Dictionary).get("openai_image", {})
	var masked := str(prov.get("api_key_masked", ""))
	_check(bool(prov.get("api_key_set", false)) and masked.find("sk-test-1234567890abcdef") < 0 and masked.find("cdef") >= 0, "设置摘要只显示打码后的密钥尾号", masked)
	var raw_user := FileAccess.get_file_as_string(_abs(Settings.DEFAULT_DATA_PATH))
	_check(raw_user.find("sk-test-1234567890abcdef") >= 0 and raw_user.find("base_url") >= 0, "密钥写在 user:// 设置文件（不进 res:// 工程）")
	_check(sum.get("settings_path", "") == "user://character_studio_ai.json", "设置路径固定为 user://character_studio_ai.json")
	# 回到模拟器，清掉假 key
	ai.call("programmatic_set_form", "mock", {"model": "mock-painter-fast", "size": "768x768", "max_retries": 0}, true)
	ai.call("programmatic_set_form", "openai_image", {"api_key": ""}, true)
	ai.call("programmatic_set_form", "mock", {"model": "mock-painter-fast"}, true)


func _test_openai_adapter_pure() -> void:
	_log("=== T5-5 OpenAI 兼容适配器协议纯函数：请求体 / 响应解析 / 错误归一（不联网） ===")
	var body: Dictionary = Oa.build_image_body("gpt-image-1", "江南水乡小店", "文字水印、模糊", "1024x1024")
	var prompt := str(body.get("prompt", ""))
	_check(str(body.get("model", "")) == "gpt-image-1" and int(body.get("n", 0)) == 1 and str(body.get("size", "")) == "1024x1024" and prompt.find("江南水乡小店") >= 0 and prompt.find("Avoid / negative prompt: 文字水印、模糊") >= 0, "文生图请求体：model + prompt(含负向) + size + n=1", prompt)
	var chat: Dictionary = Oa.build_chat_body("gpt-4o-mini", "画一只红灯笼", "糊图")
	var msgs: Array = chat.get("messages", [])
	var user_txt := str((msgs[1] as Dictionary).get("content", "")) if msgs.size() >= 2 else ""
	_check(str(chat.get("model", "")) == "gpt-4o-mini" and msgs.size() == 2 and str((msgs[0] as Dictionary).get("role", "")) == "system" and user_txt.find("画一只红灯笼") >= 0 and user_txt.find("需要避免的内容：糊图") >= 0, "润色请求体：system + user 消息，负向附在 user 里")
	var p_b64: Dictionary = Oa.parse_image_payload({"data": [{"b64_json": "aGVsbG8=", "revised_prompt": "rev"}], "usage": {"total_tokens": 12}})
	_check(bool(p_b64.get("ok", false)) and str(p_b64.get("kind", "")) == "b64" and str(p_b64.get("b64_json", "")) == "aGVsbG8=" and str(p_b64.get("revised_prompt", "")) == "rev", "响应解析：b64_json 分支通过")
	var p_url: Dictionary = Oa.parse_image_payload({"data": [{"url": "https://example.test/a.png"}]})
	_check(bool(p_url.get("ok", false)) and str(p_url.get("kind", "")) == "url" and str(p_url.get("url", "")) == "https://example.test/a.png", "响应解析：url 分支通过")
	var p_empty: Dictionary = Oa.parse_image_payload({"error": {"message": "model not found"}})
	_check(not bool(p_empty.get("ok", false)) and str(p_empty.get("code", "")) == "bad_response" and str(p_empty.get("message", "")).find("model not found") >= 0, "响应解析：缺 data 时返回 bad_response 并带服务端说明", str(p_empty.get("message", "")))
	var p_bad: Dictionary = Oa.parse_image_payload(null)
	_check(not bool(p_bad.get("ok", false)) and str(p_bad.get("message", "")).find("不是 JSON 对象") >= 0, "响应解析：非 JSON 返回可读错误")
	var p_chat: Dictionary = Oa.parse_chat_payload({"choices": [{"message": {"content": " 润色后的提示词 "}}], "usage": {"total_tokens": 5}})
	_check(bool(p_chat.get("ok", false)) and str(p_chat.get("text", "")) == "润色后的提示词", "Chat 响应解析：choices[0].message.content 去空白")
	var p_chat_bad: Dictionary = Oa.parse_chat_payload({"choices": []})
	_check(not bool(p_chat_bad.get("ok", false)) and str(p_chat_bad.get("code", "")) == "bad_response", "Chat 响应解析：空 choices 报 bad_response")
	var e401: Dictionary = Oa.format_http_error(401, '{"error":{"message":"Incorrect API key provided"}}')
	_check(str(e401.get("code", "")) == "http_401" and str(e401.get("message", "")).find("HTTP 401") >= 0 and str(e401.get("message", "")).find("Incorrect API key provided") >= 0 and str(e401.get("message", "")).find("密钥无效") >= 0, "HTTP 401 归一：带状态码 + 服务端消息 + 密钥无效指引", str(e401.get("message", "")))
	var e429: Dictionary = Oa.format_http_error(429, '{"error":{"message":"rate limit"}}')
	_check(str(e429.get("code", "")) == "http_429" and str(e429.get("message", "")).find("额度") >= 0, "HTTP 429 归一：提示额度/频率并建议重试")
	var e404: Dictionary = Oa.format_http_error(404, "not found")
	_check(str(e404.get("code", "")) == "http_404" and str(e404.get("message", "")).find("/v1") >= 0 and str(e404.get("message", "")).find("not found") >= 0, "HTTP 404 归一：提示检查 /v1 与模型名（非 JSON 也保留原文）")
	var e502: Dictionary = Oa.format_http_error(502, "<html>bad gateway</html>")
	_check(str(e502.get("code", "")) == "http_502" and str(e502.get("message", "")).find("暂时故障") >= 0, "HTTP 5xx 归一：服务商暂时故障，建议稍后重试")
	# 保存图片路径：用模拟结果图的字节验证 _save_image 能写 PNG 并可复读
	var ref_img_path := ""
	if not _generated.is_empty():
		ref_img_path = _generated[0]
	if ref_img_path != "" and FileAccess.file_exists(_abs(ref_img_path)):
		var bytes := FileAccess.get_file_as_bytes(_abs(ref_img_path))
		var test_out := "res://build/stage_studio/exports/prompts/ai_results/_t5_save_probe.png"
		var sv: Dictionary = Oa.new().call("_save_image", bytes, test_out)
		_check(bool(sv.get("ok", false)) and int(sv.get("width", 0)) == 512 and FileAccess.file_exists(_abs(test_out)), "_save_image 能把服务端图片字节保存为 PNG 并回读尺寸")
		if FileAccess.file_exists(_abs(test_out)):
			DirAccess.remove_absolute(_abs(test_out))
	# 回填辅助：完整提示词拆分
	var sp: Dictionary = Bf.split_full_prompt("positive text here\n\nNegative prompt: blur, watermark")
	_check(str(sp.get("positive", "")) == "positive text here" and str(sp.get("negative", "")) == "blur, watermark", "拼装全文可拆成 positive / negative 供 AI 请求使用")


func _test_auto_write_flow() -> void:
	_log("=== T5-6 一步到位：自动登记 + 自动写入资源槽（可选开关） ===")
	ai.call("programmatic_set_context", ap.call("programmatic_get_ai_context"), ap)
	ap.call("programmatic_select_card", "char_guofeng_resident")
	await _frames(3)
	ai.call("programmatic_set_context", ap.call("programmatic_get_ai_context"), ap)
	(ai.get("_prompt_edit") as TextEdit).text = "T5自动写入测试：江南水乡小店门口红灯笼，国风厚涂"
	(ai.get("_slot_edit") as LineEdit).text = "ahe"
	var n0: int = (ap.call("programmatic_result_list", "char_guofeng_resident") as Array).size()
	ai.call("programmatic_set_auto_flags", true, true)
	await _frames(2)
	var sub: Dictionary = ai.call("programmatic_submit", "text2image")
	_check(bool(sub.get("ok", false)), "提交“自动登记 + 自动写槽”任务成功")
	if bool(sub.get("ok", false)):
		var tid := str(sub.get("task_id", ""))
		var t: Dictionary = await ai.call("programmatic_wait_task", tid, 12.0)
		var result: Dictionary = t.get("result", {})
		var ip := str(result.get("image_path", ""))
		if ip != "":
			_generated.append(ip)
		_check(str(t.get("state", "")) == "succeeded", "自动写槽流程任务完成", str(t.get("state", "")))
		var arr: Array = ap.call("programmatic_result_list", "char_guofeng_resident")
		_check(arr.size() == n0 + 1, "自动登记新增 1 条结果记录")
		var rec: Dictionary = arr[0] if not arr.is_empty() else {}
		_check(str(rec.get("ai_task_id", "")) == tid and bool(rec.get("slot_written", false)) and str(rec.get("target_slot", "")) == "ahe", "自动写槽：结果记录标记 slot_written 且目标槽 ahe")
		_check(str(rec.get("slot_path", "")) != "" and FileAccess.file_exists(_abs(str(rec.get("slot_path", "")))), "自动写槽：槽内文件存在", str(rec.get("slot_path", "")))
		_check(str(rec.get("source_chain", "")).find("AI 模拟") >= 0 and str(rec.get("source_chain", "")).find("资源槽 ahe") >= 0, "自动写槽仍保留完整 AI 来源链", str(rec.get("source_chain", "")))
		var w_btn: Button = ai.get("_write_slot_btn") as Button
		var b_btn: Button = ai.get("_backfill_btn") as Button
		_check(w_btn != null and w_btn.disabled and w_btn.text.find("已写入") >= 0 and b_btn != null and b_btn.disabled, "两个回填按钮显示已完成 ✓ 并禁用")
	# 恢复默认：只自动登记，不自动写槽
	ai.call("programmatic_set_auto_flags", true, false)
	await _frames(2)


func _test_prompt_chain_ui() -> void:
	_log("=== T5-7 资源包提示词「结果回填」视图显示 AI 来源链 + 历史任务可回看 ===")
	ai.call("close")
	await _frames(3)
	_check(not bool(ai.get("visible")), "点关闭后 AI 覆盖层隐藏，回到提示词工作台")
	wr.call("show_tab", 2)
	await _frames(3)
	ap.call("show_subtab", 2)
	ap.call("programmatic_prompt_view", "result")
	await _frames(4)
	ap.call("programmatic_select_card", "char_guofeng_resident")
	await _frames(3)
	ap.call("_refresh_result_ui")
	await _frames(4)
	var list: ItemList = ap.get("_prompt_result_list") as ItemList
	_check(list != null and list.item_count >= 1, "结果回填视图列出 AI 生成的结果记录", "count=%d" % (list.item_count if list != null else 0))
	var chain_lbl: Label = ap.get("_prompt_result_chain_label") as Label
	var meta_lbl: Label = ap.get("_prompt_result_meta") as Label
	_check(chain_lbl != null and chain_lbl.text.find("AI 模拟") >= 0, "结果回填视图的来源链显示 AI 模拟来源", chain_lbl.text if chain_lbl != null else "null")
	_check(meta_lbl != null and meta_lbl.text.find("结果图：") >= 0 and meta_lbl.text.find("当时变量") >= 0 and meta_lbl.text.find("AI 模拟") >= 0, "结果回填视图显示结果图路径、备注与当时变量（备注含 AI 模拟来源）", meta_lbl.text.substr(0, 80) if meta_lbl != null else "null")
	await _save_shot("05_prompt_result_ai_chain.png")
	# 历史任务回看
	var sum: Dictionary = ai.call("programmatic_get_summary")
	var tasks: Array = sum.get("tasks", [])
	_check(tasks.size() >= 6, "B1 任务历史保留全部任务（含取消/失败/重试）", "count=%d" % tasks.size())
	var tid_latest := ""
	for t in tasks:
		if str(t.get("state", "")) == "succeeded":
			tid_latest = str(t.get("id", ""))
			break
	if tid_latest != "":
		ai.call("open_with_context", {}, ap)
		await _frames(3)
		var det: Dictionary = ai.call("programmatic_select_task", tid_latest)
		_check(str(det.get("state", "")) == "succeeded", "点历史任务可回看已成功任务详情", tid_latest)
		var info: Label = ai.get("_result_info") as Label
		_check(info != null and info.text.find("历史任务") >= 0, "历史任务详情在结果区明确标注")
		ai.call("close")
		await _frames(2)


func _finish() -> void:
	var elapsed := (Time.get_ticks_msec() - _run_t0) / 1000.0
	for p in _file_bak.keys():
		_restore_file(str(p))
	_restore_dir("res://build/stage_studio/artpack/current_pack")
	for gp in _generated:
		var abs_gp := _abs(gp)
		if FileAccess.file_exists(abs_gp):
			DirAccess.remove_absolute(abs_gp)
	# 清理 ai_results 中测试产生的空目录（只删空目录，不动其它文件）
	var ai_dir := _abs("res://build/stage_studio/exports/prompts/ai_results")
	if DirAccess.dir_exists_absolute(ai_dir):
		var d := DirAccess.open(ai_dir)
		if d != null and d.get_files().is_empty() and d.get_directories().is_empty():
			DirAccess.remove_absolute(ai_dir)
	_log("=== SUMMARY T5 AI bridge/backfill: PASS=%d FAIL=%d ===" % [_pass, _fail])
	_log("elapsed=%.1fs" % elapsed)
	if REPORT != "":
		var f := FileAccess.open(_abs(REPORT), FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(_lines) + "\n")
			f.close()
	quit(1 if _fail > 0 else 0)