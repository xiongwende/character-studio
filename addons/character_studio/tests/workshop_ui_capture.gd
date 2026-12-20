extends Node
## CharacterStudio v2.0 · 面板离线实窗测试 / 截图（非 headless 运行）
## 用法示例：
##   godot --path <工程目录> --resolution 1920x1080 res://addons/character_studio/tests/workshop_ui_capture.tscn -- --mode ui
##   godot --path <工程目录> --resolution 1600x900 res://addons/character_studio/tests/workshop_ui_capture.tscn -- --mode logic
## 产物：build/stage_studio/*.png、build/stage_studio/exports/*、build/stage_studio/ui_logic_report.txt

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const Validate := preload("res://addons/character_studio/artpack/asset_validate.gd")
const Prompts := preload("res://addons/character_studio/artpack/prompt_store.gd")
const Packs := preload("res://addons/character_studio/artpack/pack_store.gd")

var _mode := "ui"
var _outdir := "res://build/stage_studio"
var root: Control
var _log: Array[String] = []
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--mode" and i + 1 < args.size():
			_mode = args[i + 1]
		if args[i] == "--outdir" and i + 1 < args.size():
			_outdir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_outdir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/stage_studio/exports/stage"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/stage_studio/exports/prompts"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/stage_studio/exports/artpack"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/stage_studio/presets"))
	root = RootScript.new()
	root.set("plugin_dir", "res://addons/character_studio")
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = get_viewport().get_visible_rect().size
	await _frames(6)
	await _run_ui_setup()
	if _mode == "logic":
		await _run_logic()
	elif _mode == "ui":
		pass
	else:
		_eprint("unknown mode " + _mode)
	_write_report()
	get_tree().quit(1 if _fail > 0 else 0)


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _draw_frames(n: int) -> void:
	for i in range(n):
		await RenderingServer.frame_post_draw


func _shots_dir() -> String:
	return _outdir


func _save_shot(name: String) -> String:
	await _draw_frames(2)
	var img := get_viewport().get_texture().get_image()
	var path := _outdir.path_join(name)
	var abs_path := ProjectSettings.globalize_path(path)
	var err := img.save_png(abs_path)
	if err != OK:
		_fail += 1
		_eprint("save_png failed %s err=%d" % [path, err])
	else:
		_log.append("SHOT %s %dx%d" % [path, img.get_width(), img.get_height()])
	return path


func _log_line(s: String) -> void:
	_log.append(s)
	print("[workshop_test] " + s)


func _eprint(s: String) -> void:
	_fail += 1
	_log.append("FAIL " + s)
	print("[workshop_test] FAIL " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_log_line("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_eprint(label + ((" ; " + detail) if detail != "" else ""))


func _write_report() -> void:
	var text := "CharacterStudio v2.0 UI/逻辑测试报告\n模式：%s\n时间：%s\n失败数：%d\n\n" % [_mode, Time.get_datetime_string_from_system(), _fail]
	text += "\n".join(_log) + "\n"
	Packs.write_bytes("res://build/stage_studio/ui_%s_report.txt" % _mode, text.to_utf8_buffer())


# ── 界面状态准备与截图 ─────────────────────────────────────────

func _run_ui_setup() -> void:
	var rp = root.get("role_preview")
	var ap = root.get("artpack_panel")
	var sp = root.get("stage_panel")
	# 页签 0：角色工坊，阿禾 · 晨光 · 宣纸底
	root.call("show_tab", 0)
	root.call("_select_role", "ahe", true)
	rp.call("set_lighting", "studio")
	rp.call("set_background", "paper")
	rp.call("reset_view")
	await _frames(4)
	if _mode == "ui":
		await _save_shot("ui_role_ahe.png")
		# 顾婶 · 暮光 · 舞台灰 · 拖拽角度
		root.call("_select_role", "res_gu", true)
		rp.call("set_lighting", "dusk")
		rp.call("set_background", "grey")
		rp.call("rotate_by", -24.0)
		rp.call("zoom_by", 0.9)
		root.call("_on_role_loaded", rp.call("get_info"))
		await _frames(4)
		await _save_shot("ui_role_gu_dusk.png")
		# 页签 1：舞台工坊
		root.call("show_tab", 1)
		await _frames(10)
		await _save_shot("ui_stage_morning.png")
		sp.call("_on_preset_selected", "dusk")
		await _frames(10)
		await _save_shot("ui_stage_dusk.png")
		sp.call("_on_preset_selected", "rain_night")
		await _frames(10)
		await _save_shot("ui_stage_rain_night.png")
		# 页签 2：资源包·提示词
		root.call("show_tab", 2)
		ap.call("show_subtab", 0)
		ap.call("select_slot_by_key", "plaster")
		await _frames(6)
		await _save_shot("ui_artpack_slots.png")
		ap.call("select_slot_by_key", "water")
		await _frames(4)
		await _save_shot("ui_artpack_slots_water.png")
		ap.call("show_subtab", 1)
		await _frames(4)
		await _save_shot("ui_artpack_pack.png")
		ap.call("show_subtab", 2)
		ap.call("programmatic_select_card", "tex_plaster_wall")
		await _frames(4)
		await _save_shot("ui_artpack_prompt.png")
		ap.call("programmatic_select_card", "char_guofeng_resident")
		await _frames(4)
		await _save_shot("ui_artpack_prompt_char.png")


# ── 逻辑测试 ──────────────────────────────────────────────────

func _make_test_png(res_path: String, w: int, h: int, with_alpha: bool) -> String:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8 if with_alpha else Image.FORMAT_RGB8)
	for y in range(h):
		for x in range(w):
			var c := Color(float(x) / float(w), float(y) / float(h), 0.55 + 0.25 * sin(float(x + y) * 0.12), 1.0 if not with_alpha else (0.0 if (x < 4 or y < 4 or x >= w - 4 or y >= h - 4) else 1.0))
			img.set_pixel(x, y, c)
	var abs_path := ProjectSettings.globalize_path(res_path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	img.save_png(abs_path)
	return res_path


func _run_logic() -> void:
	var ap = root.get("artpack_panel")
	var sp = root.get("stage_panel")
	var rp = root.get("role_preview")
	var stage_world = sp.get("world")

	# 1) 提示词库
	_log_line("=== ArtPack 提示词库 ===")
	var cards: Array = ap.call("get_cards")
	_check(cards.size() >= 9, "内置配方卡 ≥ 9", "count=%d" % cards.size())
	var rendered: Dictionary = ap.call("programmatic_get_rendered", "char_guofeng_resident", {"subject": "提篮少女"})
	_check(str(rendered.get("positive_zh", "")).find("提篮少女") >= 0 and str(rendered.get("positive_zh", "")).find("{subject}") < 0, "变量替换 {subject} 生效", str(rendered.get("positive_zh", "")).substr(0, 48))
	_check(str(rendered.get("negative_zh", "")) != "" and str(rendered.get("positive_en", "")) != "", "中英正负四段渲染非空")
	var md_res: Dictionary = ap.call("programmatic_export_prompts_md", "res://build/stage_studio/exports/prompts/guofeng_prompts.md")
	var js_res: Dictionary = ap.call("programmatic_export_prompts_json", "res://build/stage_studio/exports/prompts/guofeng_prompts.json")
	_check(bool(md_res.get("ok", false)) and FileAccess.file_exists("res://build/stage_studio/exports/prompts/guofeng_prompts.md"), "导出 Markdown", "count=%d" % int(md_res.get("count", 0)))
	_check(bool(js_res.get("ok", false)) and FileAccess.file_exists("res://build/stage_studio/exports/prompts/guofeng_prompts.json"), "导出 JSON", "count=%d" % int(js_res.get("count", 0)))
	var before_user_cards: int = Prompts.load_cards().size()
	var new_c: Dictionary = Prompts.new_card()
	new_c["id"] = "test_user_card"
	new_c["title"] = "测试用户卡"
	new_c["type"] = "贴图"
	new_c["positive_zh"] = "测试 {subject} 纹理"
	new_c["variables"] = {"subject": {"label": "主体", "default": "青砖"}}
	var save_res: Dictionary = Prompts.save_card(new_c)
	_check(bool(save_res.get("ok", false)) and Prompts.load_cards().size() == before_user_cards + 1, "保存用户配方卡", str(save_res.get("error", "")))
	Prompts.delete_user_card("test_user_card")
	_check(Prompts.load_cards().size() == before_user_cards, "移除用户配方卡还原")

	# 2) 资源槽：贴图导入 + 舞台刷新 + 校验 + 清空
	_log_line("=== ArtPack 资源槽：贴图 ===")
	root.call("show_tab", 1)
	await _frames(2)
	var test_png := _make_test_png("res://build/stage_studio/test_assets/test_tile_300.png", 300, 300, false)
	var r_imp: Dictionary = ap.call("programmatic_import_slot", "plaster", test_png)
	_check(bool(r_imp.get("ok", false)), "导入 300×300 贴图到 plaster 槽（非 2 的幂，应带警告）", str(r_imp.get("warnings", [])))
	await _frames(3)
	var mat: StandardMaterial3D = stage_world.call("get_material", "plaster") if stage_world.has_method("get_material") else null
	var mats = stage_world.get("mats")
	var src_info: Dictionary = mats.texture_path("plaster") if mats != null else {}
	_check(str(src_info.get("source", "")) == "插件材质槽", "舞台材质 plaster 立即切到插件材质槽", str(src_info))
	var src_rel: Dictionary = Validate.slot_state(Validate.slot_def("plaster"))
	_check(bool(src_rel.get("replaced", false)), "plaster 槽状态=已替换", str(src_rel.get("path", "")))
	ap.call("programmatic_clear_slot", "plaster")
	await _frames(3)
	var src_after: Dictionary = mats.texture_path("plaster")
	_check(str(src_after.get("source", "")) != "插件材质槽", "清空 plaster 槽后舞台回退默认", str(src_after))

	# 3) 损坏文件拒绝
	_log_line("=== ArtPack 资源槽：损坏文件 ===")
	var bad_png := "res://build/stage_studio/test_assets/bad.png"
	Packs.write_bytes(bad_png, "not a png".to_utf8_buffer())
	var bad_info: Dictionary = Validate.classify_any(bad_png, "texture")
	_check(not bool(bad_info.get("ok", true)), "损坏 PNG 校验拒绝", str(bad_info.get("errors", [])))
	var r_bad: Dictionary = ap.call("programmatic_import_slot", "plaster", bad_png)
	_check(not bool(r_bad.get("ok", true)), "损坏 PNG 导入被拒且不写槽")
	var bad_glb := "res://build/stage_studio/test_assets/bad.glb"
	Packs.write_bytes(bad_glb, "not a glb".to_utf8_buffer())
	var r_bad2: Dictionary = ap.call("programmatic_import_slot", "ahe_glb", bad_glb)
	_check(not bool(r_bad2.get("ok", true)), "损坏 GLB 导入被拒")

	# 4) 角色槽贴图 + GLB 槽（角色预览三层回退）
	_log_line("=== 角色槽与 GLB ===")
	var base_img := Image.new()
	var base_err := base_img.load(ProjectSettings.globalize_path("res://addons/character_studio/stage/textures/characters/char_ahe.png"))
	_check(base_err == OK, "读取随包 char_ahe.png")
	if base_err == OK:
		base_img.resize(576, 864, Image.INTERPOLATE_CUBIC)
		base_img.save_png(ProjectSettings.globalize_path("res://build/stage_studio/test_assets/char_ahe_576x864.png"))
		var r_char: Dictionary = ap.call("programmatic_import_slot", "ahe", "res://build/stage_studio/test_assets/char_ahe_576x864.png")
		_check(bool(r_char.get("ok", false)), "导入 576×864 透明底角色贴图到 ahe 槽", str(r_char.get("warnings", [])))
		var ctex: Dictionary = stage_world.call("_character_texture", "ahe")
		_check(str(ctex.get("source", "")) == "资源包角色槽", "舞台角色纸片人切到资源包角色槽", str(ctex))
		ap.call("programmatic_clear_slot", "ahe")
	var glb_info: Dictionary = Validate.classify_glb("res://addons/character_studio/stage/samples/glb/sample_lantern.glb")
	_check(bool(glb_info.get("ok", false)) and int(glb_info.get("tris", 0)) > 100, "示例 GLB 校验通过", "tris=%d mats=%s bounds=%s" % [int(glb_info.get("tris", 0)), str(glb_info.get("materials", [])), str(glb_info.get("bounds", {}))])
	var r_glb: Dictionary = ap.call("programmatic_import_slot", "ahe_glb", "res://addons/character_studio/stage/samples/glb/sample_lantern.glb")
	_check(bool(r_glb.get("ok", false)), "示例 GLB 导入角色 GLB 槽 ahe_glb")
	await _frames(3)
	var info_glb: Dictionary = rp.call("get_info")
	_check(str(info_glb.get("source", "")) == "glb", "角色预览优先加载外部 GLB", "tris=%d source=%s" % [int(info_glb.get("triCount", 0)), str(info_glb.get("source", ""))])
	root.call("show_tab", 0)
	await _frames(6)
	if _mode != "logic":
		await _save_shot("role_glb_override_test.png")
	ap.call("programmatic_clear_slot", "ahe_glb")
	await _frames(3)
	var info_back: Dictionary = rp.call("get_info")
	_check(str(info_back.get("source", "")) == "json", "清空 GLB 槽后回退中模 JSON 桥", "tris=%d source=%s" % [int(info_back.get("triCount", 0)), str(info_back.get("source", ""))])
	# 旧精灵兜底测试：临时隐藏 JSON 不可行（只读），改为用不存在角色 id 验证 missing 分支
	rp.call("load_role", "no_such_role_xyz")
	await _frames(2)
	var info_missing: Dictionary = rp.call("get_info")
	_check(str(info_missing.get("source", "")) == "missing", "不存在角色返回 missing 状态", str(info_missing.get("source", "")))
	root.call("_select_role", "ahe", false)
	await _frames(3)

	# 5) 资源包：校验 / 导出 / 导入 / 坏包拒绝
	_log_line("=== 资源包 ===")
	root.call("show_tab", 2)
	ap.call("show_subtab", 1)
	ap.call("_on_pack_restore_default")
	await _frames(2)
	var pack0: Dictionary = ap.call("get_pack")
	_check(not pack0.is_empty() and (pack0.get("files", []) as Array).size() >= 1, "默认加载示例包清单", "name=%s files=%d" % [str(pack0.get("name", "")), (pack0.get("files", []) as Array).size()])
	ap.call("programmatic_validate_pack")
	var exp_path := "res://build/stage_studio/exports/artpack/logic_pack_export.guofengpack.zip"
	var exp_res: Dictionary = ap.call("programmatic_export_pack", exp_path)
	_check(bool(exp_res.get("ok", false)) and FileAccess.file_exists(exp_path), "导出 .guofengpack.zip", "files=%d bytes=%d" % [int(exp_res.get("files", 0)), int(exp_res.get("bytes", 0))])
	var files_before: int = (ap.call("get_pack").get("files", []) as Array).size()
	# 构造坏包 1：路径穿越
	var evil_zip := "res://build/stage_studio/test_assets/evil_traversal.guofengpack.zip"
	var evil_pack := {"format": "guofengpack", "formatVersion": 1, "name": "恶意包", "version": "9.9.9", "author": "t", "license": "t", "description": "t", "files": [{"path": "../escape.png", "type": "texture", "slot": "plaster", "bytes": 3, "sha256": "abc"}], "slots": {"plaster": "../escape.png"}, "prompts": []}
	_write_zip(evil_zip, {"pack.json": JSON.stringify(evil_pack).to_utf8_buffer(), "../escape.png": "abc".to_utf8_buffer()})
	var imp_evil: Dictionary = ap.call("programmatic_import_pack", evil_zip)
	_check(not bool(imp_evil.get("ok", true)), "路径穿越坏包被拒", str(imp_evil.get("error", "")))
	# 构造坏包 2：sha256 不符
	var bad_hash_zip := "res://build/stage_studio/test_assets/bad_hash.guofengpack.zip"
	var bad_hash_pack := {"format": "guofengpack", "formatVersion": 1, "name": "坏哈希包", "version": "9.9.8", "author": "t", "license": "t", "description": "t", "files": [{"path": "files/a.png", "type": "texture", "slot": "plaster", "bytes": 3, "sha256": "0000000000000000000000000000000000000000000000000000000000000000"}], "slots": {"plaster": "files/a.png"}, "prompts": []}
	_write_zip(bad_hash_zip, {"pack.json": JSON.stringify(bad_hash_pack).to_utf8_buffer(), "files/a.png": "abc".to_utf8_buffer()})
	var imp_badhash: Dictionary = ap.call("programmatic_import_pack", bad_hash_zip)
	_check(not bool(imp_badhash.get("ok", true)), "sha256/字节数不符坏包被拒", str(imp_badhash.get("error", "")))
	# 构造坏包 3：缺文件
	var missing_zip := "res://build/stage_studio/test_assets/missing_file.guofengpack.zip"
	var missing_pack := {"format": "guofengpack", "formatVersion": 1, "name": "缺文件包", "version": "9.9.7", "author": "t", "license": "t", "description": "t", "files": [{"path": "files/a.png", "type": "texture", "slot": "plaster", "bytes": 3, "sha256": "abc"}], "slots": {"plaster": "files/a.png"}, "prompts": []}
	_write_zip(missing_zip, {"pack.json": JSON.stringify(missing_pack).to_utf8_buffer()})
	var imp_missing: Dictionary = ap.call("programmatic_import_pack", missing_zip)
	_check(not bool(imp_missing.get("ok", true)), "缺文件坏包被拒", str(imp_missing.get("error", "")))
	_check((ap.call("get_pack").get("files", []) as Array).size() == files_before and str(ap.call("get_pack").get("name", "")) == str(pack0.get("name", "")), "坏包拒绝后现有资源包未被改动")
	# 正常导入刚导出的包
	var imp_ok: Dictionary = ap.call("programmatic_import_pack", exp_path)
	_check(bool(imp_ok.get("ok", false)), "导入自导出 .guofengpack.zip 成功", str(imp_ok.get("applied", [])))
	await _frames(3)
	_check(str(ap.call("get_pack").get("name", "")) == str(pack0.get("name", "")), "导入后包名一致")

	# 6) 舞台参数 / 导出 PNG / 保存预设 / 加载预设 / 保存 tscn
	_log_line("=== 舞台工坊 ===")
	root.call("show_tab", 1)
	await _frames(4)
	var stats: Dictionary = stage_world.call("get_stats")
	_check(int(stats.get("triangles", 0)) > 8000, "舞台默认场景三角形统计", str(stats))
	# 预设保存
	var preset_path := "res://build/stage_studio/presets/logic_preset_export.json"
	sp.call("_on_preset_selected", "dusk")
	await _frames(4)
	var saved: Dictionary = sp.call("_save_preset_to", preset_path)
	_check(bool(saved.get("ok", false)) and FileAccess.file_exists(preset_path), "保存预设 JSON", str(saved.get("error", "")))
	var loaded: Dictionary = sp.call("_load_preset_from", preset_path)
	_check(bool(loaded.get("ok", false)), "加载刚保存的预设 JSON", str(loaded.get("error", "")))
	await _frames(4)
	# 坏预设拒绝
	var bad_preset := "res://build/stage_studio/test_assets/bad_preset.json"
	Packs.write_bytes(bad_preset, "{\"id\":\"bad\"}".to_utf8_buffer())
	var loaded_bad: Dictionary = sp.call("_load_preset_from", bad_preset)
	_check(not bool(loaded_bad.get("ok", true)), "缺字段预设 JSON 被拒", str(loaded_bad.get("error", "")))
	# 导出 PNG 1920×1080
	sp.call("_on_preset_selected", "morning")
	await _frames(4)
	var png_path := "res://build/stage_studio/exports/stage/logic_stage_export.png"
	await sp.call("_export_png_async", png_path)
	var png_img := Image.new()
	var png_err := png_img.load(ProjectSettings.globalize_path(png_path)) if FileAccess.file_exists(png_path) else FAILED
	_check(png_err == OK and png_img.get_width() == 1920 and png_img.get_height() == 1080, "导出静帧 PNG 1920×1080", "err=%d size=%dx%d status=%s" % [png_err, png_img.get_width(), png_img.get_height(), str(sp.get("_last_status"))])
	# 保存 .tscn 并重新加载验证
	var tscn_path := "res://build/stage_studio/exports/stage/logic_stage.tscn"
	var save_t: Dictionary = sp.call("_save_tscn_to", tscn_path)
	_check(bool(save_t.get("ok", false)) and FileAccess.file_exists(tscn_path), "保存舞台 .tscn", str(save_t.get("error", "")))
	if FileAccess.file_exists(tscn_path):
		var ps: PackedScene = load(tscn_path)
		if ps != null:
			var inst := ps.instantiate()
			add_child(inst)
			await _frames(8)
			var stage_node: Node = inst
			if inst is Node and inst.get_child_count() > 0 and inst.has_method("get_stats") == false:
				stage_node = inst.get_child(0)
			var inst_stats: Dictionary = stage_node.call("get_stats") if stage_node.has_method("get_stats") else {}
			var inst_preset := str(inst_stats.get("preset", ""))
			_check(int(inst_stats.get("triangles", 0)) > 8000 and inst_preset == "morning", "重新加载 .tscn 后按内嵌 setup 自动重建舞台", str(inst_stats))
			inst.queue_free()
			await _frames(2)
		else:
			_eprint("加载 .tscn 失败：%s" % tscn_path)

	# 7) 性能读数（从 StagePanel 状态栏取）
	_log_line("=== 性能读数 ===")
	await _frames(30)
	var perf_lines: Array[String] = []
	perf_lines.append("CharacterStudio v2.0 性能采样（窗口 %s，舞台预览 SubViewport）" % str(DisplayServer.window_get_size()))
	perf_lines.append("时间：%s" % Time.get_datetime_string_from_system())
	perf_lines.append("渲染后端：%s" % str(ProjectSettings.get_setting("rendering/renderer/rendering_method")))
	perf_lines.append("渲染设备：%s" % str(RenderingServer.get_video_adapter_name()))
	perf_lines.append("StagePanel 状态栏：%s" % str(sp.get("_last_status")))
	perf_lines.append("舞台 get_stats()：%s" % str(stats))
	perf_lines.append("说明：本采样为插件面板实时预览读数；1080p 独立基准见 build/stage_studio/perf_1080p.txt（由 stage_perf.gd 生成）。")
	var perf_text := "\n".join(perf_lines) + "\n"
	Packs.write_bytes("res://build/stage_studio/perf.txt", perf_text.to_utf8_buffer())
	_log_line("PERF " + str(sp.get("_last_status")))


func _write_zip(zip_path: String, entries: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(zip_path).get_base_dir())
	var abs_path := ProjectSettings.globalize_path(zip_path)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)
	var zp := ZIPPacker.new()
	var err := zp.open(abs_path)
	if err != OK:
		_eprint("zip open fail %s err=%d" % [zip_path, err])
		return
	for rel in entries.keys():
		zp.start_file(str(rel))
		zp.write_file(entries[rel])
		zp.close_file()
	zp.close()