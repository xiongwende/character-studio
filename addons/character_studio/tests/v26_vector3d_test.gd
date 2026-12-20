extends SceneTree
## CharacterStudio v2.6 · 矢量设定（矢量稿 → 3D 输入图 → GLB 3D 模型）实窗验收
## 用法（窗口模式，不要 --headless）：
##   godot --path <工程根> --resolution 1280x720 --script res://addons/character_studio/tests/v26_vector3d_test.gd
## 不联网：图生 3D 用本地模拟器（占位方块 GLB）；覆盖数据层、导出器、存储、模拟器、AI 窗口上下文与三段 UI 流程。

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const VectorTemplate := preload("res://addons/character_studio/vector3d/vector_template.gd")
const VectorCheck := preload("res://addons/character_studio/vector3d/vector_check.gd")
const VectorStore := preload("res://addons/character_studio/vector3d/vector_store.gd")
const ViewExporter := preload("res://addons/character_studio/vector3d/view_exporter.gd")
const Bridge := preload("res://addons/character_studio/ai/ai_bridge.gd")
const Settings := preload("res://addons/character_studio/ai/ai_settings.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")

const ID_CHAR := "v26_test_char"
const ID_OBJ := "v26_test_obj"
const ID_BAD := "v26_test_bad"

var OUT := "res://build/stage_studio/v261_test_1280"
var REPORT := ""
var _lines: Array[String] = []
var _fail := 0
var _pass := 0
var wr: Control
var sculta
var vp
var ai_ui: Control
var _ai_settings_bak: Dictionary = {}
var _temp_files: Array[String] = []
var _created_ids: Array[String] = []
var _ai_result_files: Array[String] = []
var _root_existed := false


func _init() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _log(s: String) -> void:
	_lines.append(s)
	print("[v261] " + s)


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


func _write_text_abs(abs_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _write_text_res(res_path: String, text: String) -> void:
	_write_text_abs(_abs(res_path), text)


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
	_ai_settings_bak[p] = {"exists": FileAccess.file_exists(apath), "data": FileAccess.get_file_as_bytes(apath) if FileAccess.file_exists(apath) else PackedByteArray()}


func _restore_file(p: String) -> void:
	if not _ai_settings_bak.has(p):
		return
	var rec: Dictionary = _ai_settings_bak[p]
	var apath := _abs(p)
	if bool(rec["exists"]):
		DirAccess.make_dir_recursive_absolute(apath.get_base_dir())
		var f := FileAccess.open(apath, FileAccess.WRITE)
		if f != null:
			f.store_buffer(rec["data"])
			f.close()
	elif FileAccess.file_exists(apath):
		DirAccess.remove_absolute(apath)


func _remove_tree_abs(abs_dir: String) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(abs_dir.path_join(f))
	for sub in d.get_directories():
		_remove_tree_abs(abs_dir.path_join(sub))
	DirAccess.remove_absolute(abs_dir)


func _make_valid_svg(asset_type: String) -> String:
	var svg := VectorTemplate.build_template_svg(asset_type, "测试角色" if asset_type == "character" else "测试物件")
	var shapes := {}
	var char_body := '<rect x="120" y="350" width="160" height="250" rx="26" fill="#3b6ea5" stroke="#1f2d3d" stroke-width="8"/><circle cx="200" cy="286" r="62" fill="#f1c9a5" stroke="#1f2d3d" stroke-width="8"/><rect x="138" y="600" width="46" height="120" rx="10" fill="#2c3e50"/><rect x="216" y="600" width="46" height="120" rx="10" fill="#2c3e50"/>'
	var char_side := '<rect x="150" y="350" width="100" height="250" rx="24" fill="#3b6ea5" stroke="#1f2d3d" stroke-width="8"/><circle cx="204" cy="286" r="62" fill="#f1c9a5" stroke="#1f2d3d" stroke-width="8"/><rect x="172" y="600" width="46" height="120" rx="10" fill="#2c3e50"/>'
	var char_back := '<rect x="120" y="350" width="160" height="250" rx="26" fill="#335f8c" stroke="#1f2d3d" stroke-width="8"/><circle cx="200" cy="286" r="62" fill="#d9a982" stroke="#1f2d3d" stroke-width="8"/><rect x="138" y="600" width="46" height="120" rx="10" fill="#243240"/><rect x="216" y="600" width="46" height="120" rx="10" fill="#243240"/>'
	var obj_front := '<rect x="100" y="300" width="200" height="300" rx="14" fill="#b07a4a" stroke="#2f241b" stroke-width="8"/><rect x="150" y="390" width="100" height="18" fill="#e6c47a"/>'
	var obj_side := '<rect x="130" y="300" width="140" height="300" rx="14" fill="#9c6a3f" stroke="#2f241b" stroke-width="8"/><rect x="160" y="390" width="80" height="18" fill="#e6c47a"/>'
	var obj_top := '<rect x="90" y="340" width="220" height="180" rx="14" fill="#c28b59" stroke="#2f241b" stroke-width="8"/><rect x="180" y="380" width="40" height="100" fill="#e6c47a"/>'
	if asset_type == "character":
		shapes = {"front": char_body, "side": char_side, "back": char_back}
	else:
		shapes = {"front": obj_front, "side": obj_side, "top": obj_top}
	for v in VectorTemplate.VIEW_ORDER:
		if not shapes.has(v):
			continue
		var idx := VectorTemplate.VIEW_ORDER.find(v)
		var empty := '<g id="view_%s" transform="translate(%.1f,0)"></g>' % [v, 400.0 * float(idx)]
		var filled := '<g id="view_%s" transform="translate(%.1f,0)">%s</g>' % [v, 400.0 * float(idx), str(shapes[v])]
		# 用原始空分组整段替换；若模板空格/浮点格式变化，则回退到按内层空串替换
		if svg.find(empty) >= 0:
			svg = svg.replace(empty, filled)
		else:
			svg = svg.replace('id="view_%s" transform="translate(%.1f,0)"></g>' % [v, 400.0 * float(idx)], 'id="view_%s" transform="translate(%.1f,0)">%s</g>' % [v, 400.0 * float(idx), str(shapes[v])])
	return svg


func _run() -> void:
	if int(root.size.x) <= 1400:
		OUT = "res://build/stage_studio/v261_test_1280"
	else:
		OUT = "res://build/stage_studio/v261_test_1920"
	REPORT = OUT.path_join("v261_vector3d_report.txt")
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	_log("window=%dx%d logical=%dx%d out=%s" % [int(root.size.x), int(root.size.y), int(root.get_visible_rect().size.x), int(root.get_visible_rect().size.y), OUT])

	_root_existed = DirAccess.dir_exists_absolute(_abs(CsPaths.VECTOR3D_ROOT))
	_backup_file(Settings.DEFAULT_DATA_PATH)
	# 测试前清理同名残留（仅限本测试固定 id）
	var st_pre: RefCounted = VectorStore.new()
	for id in [ID_CHAR, ID_OBJ, ID_BAD]:
		st_pre.remove_asset(str(id))
	_write_text_res("user://v26_test_valid_char.svg", _make_valid_svg("character"))
	_write_text_res("user://v26_test_valid_obj.svg", _make_valid_svg("object"))
	_write_text_res("user://v26_test_bad.glb", "not a glb file")
	# 假 GLB：前 4 字节是 glTF 且长度 >=20，只有真正交给 GLTFDocument 解析才会被识破
	_write_text_res("user://v26_test_fake.glb", "glTF" + "xxxxxxxxxxxxxxxxxxxxxxxx")
	_write_text_res("user://v26_test_bad.svg", '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 600"><g id="view_front"><text x="10" y="20">标题</text></g></svg>')
	_temp_files = ["user://v26_test_valid_char.svg", "user://v26_test_valid_obj.svg", "user://v26_test_bad.glb", "user://v26_test_fake.glb", "user://v26_test_bad.svg"]

	await _test_data_layer()

	wr = RootScript.new()
	wr.set("plugin_dir", "res://addons/character_studio")
	root.add_child(wr)
	wr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wr.size = root.get_visible_rect().size
	await _frames(10)
	wr.call("show_tab", 3)
	await _frames(8)
	sculta = wr.call("get_sculta_panel")
	ai_ui = wr.get("ai_panel")
	vp = sculta.call("get_vector_panel") if sculta != null else null
	_check(sculta != null and vp != null and ai_ui != null, "建模·烘焙面板、矢量设定子页、AI 窗口均已挂载")
	if sculta == null or vp == null or ai_ui == null:
		_finish()
		return
	_check(int(sculta.get("_subtab")) == 0 and bool((sculta.get("_sub_pages") as Array)[0].visible), "进入建模·烘焙默认落在 3D 建模（旧索引 0），不会一进来就要求做矢量设定")
	var guide_txt: String = str(wr.call("get_guide_text"))
	_check(guide_txt.find("矢量设定（可选）") >= 0 and guide_txt.find("不做也能直接用") >= 0, "使用指南明确：矢量设定是可选的，不做也能直接用 ① 3D 建模 / ② 烘焙", guide_txt)
	_check(str(RootScript.TAB_DESCRIPTIONS[3]).find("不画矢量稿也能直接用") >= 0 and str(RootScript.TAB_SUBTITLES[3]).find("可选") >= 0, "工坊副标题与描述同步声明矢量可选")
	sculta.call("show_subtab", 2)
	await _frames(8)
	await _save_shot("01_vector_empty.png")
	var empty_summary: Label = vp.get("_summary_label") as Label
	_check(empty_summary != null and empty_summary.text.find("可选") >= 0 and empty_summary.text.find("3D 建模") >= 0, "矢量设定空状态文案明确可选、不阻断主流程", empty_summary.text if empty_summary != null else "null")
	await _test_ui_character_flow()
	await _test_ai_window_context()
	await _test_ui_object_flow()
	_finish()


func _test_data_layer() -> void:
	_log("=== V26-1 数据层：标准模板 / SVG 检查 / 导出器 / 存储 / 模拟 GLB ===")
	var tpl_char := VectorTemplate.build_template_svg("character", "模板测试")
	var tpl_obj := VectorTemplate.build_template_svg("object", "物件测试")
	_check(tpl_char.find("viewBox=\"0 0 1600 800\"") >= 0 and tpl_char.find("id=\"view_front\"") >= 0 and tpl_char.find("id=\"view_side\"") >= 0 and tpl_char.find("id=\"view_back\"") >= 0 and tpl_char.find("id=\"view_top\"") >= 0, "人物模板：1600×800 四格分组齐全")
	_check(tpl_char.find("id=\"guide\"") >= 0 and tpl_char.find("半角") < 0 and tpl_char.find("地面线") >= 0, "模板含 guide 辅助层与地面线说明")
	var chk_blank: Dictionary = VectorCheck.check_svg(tpl_char, "character")
	_check(not bool(chk_blank.get("ok", true)) and (chk_blank.get("errors", []) as Array).size() >= 3, "空白模板不能通过检查（必画视角为空）", str(chk_blank.get("summary", "")))
	var valid_char := _make_valid_svg("character")
	var chk_ok: Dictionary = VectorCheck.check_svg(valid_char, "character")
	_check(bool(chk_ok.get("ok", false)), "合法人物稿检查通过", str(chk_ok.get("summary", "")))
	var views_ok: Dictionary = chk_ok.get("views", {})
	_check(bool((views_ok.get("front", {}) as Dictionary).get("has_content", false)) and bool((views_ok.get("side", {}) as Dictionary).get("has_content", false)) and bool((views_ok.get("back", {}) as Dictionary).get("has_content", false)), "识别出正/侧/背三个有内容的视角")
	# 缺视角
	var miss := valid_char.replace('id="view_side"', 'id="view_side_missing"')
	var chk_miss: Dictionary = VectorCheck.check_svg(miss, "character")
	_check(not bool(chk_miss.get("ok", true)) and str(chk_miss.get("summary", "")).find("view_side") >= 0, "缺视角被拒收且提示缺失分组", str(chk_miss.get("summary", "")))
	# 嵌位图
	var img_svg := valid_char.replace('id="view_front" transform="translate(0.0,0)">', 'id="view_front" transform="translate(0.0,0)"><image href="x.png" width="10" height="10"/>')
	var chk_img: Dictionary = VectorCheck.check_svg(img_svg, "character")
	_check(not bool(chk_img.get("ok", true)) and str(chk_img.get("summary", "")).find("位图") >= 0, "嵌入 <image> 位图被拒收并提示删位图", str(chk_img.get("summary", "")))
	# 未转曲文字
	var txt_svg := valid_char.replace('id="view_front" transform="translate(0.0,0)">', 'id="view_front" transform="translate(0.0,0)"><text x="10" y="10">标题</text>')
	var chk_txt: Dictionary = VectorCheck.check_svg(txt_svg, "character")
	_check(not bool(chk_txt.get("ok", true)) and str(chk_txt.get("summary", "")).find("文字") >= 0, "未转曲文字被拒收并提示转曲", str(chk_txt.get("summary", "")))
	# 画布尺寸错误
	var vb_svg := valid_char.replace('viewBox="0 0 1600 800"', 'viewBox="0 0 800 600"')
	var chk_vb: Dictionary = VectorCheck.check_svg(vb_svg, "character")
	_check(not bool(chk_vb.get("ok", true)) and str(chk_vb.get("summary", "")).find("1600") >= 0, "错误 viewBox 被拒收并说明要求 1600×800", str(chk_vb.get("summary", "")))
	# 渐变只提醒不拒收
	var grad_svg := valid_char.replace('id="view_front" transform="translate(0.0,0)">', 'id="view_front" transform="translate(0.0,0)"><defs><linearGradient id="lg"><stop offset="0" stop-color="#fff"/></linearGradient></defs>')
	var chk_grad: Dictionary = VectorCheck.check_svg(grad_svg, "character")
	_check(bool(chk_grad.get("ok", false)) and (chk_grad.get("warnings", []) as Array).size() >= 1, "渐变/滤镜只给提醒，不阻断", "warnings=%d" % (chk_grad.get("warnings", []) as Array).size())
	# 物件必画正/侧/顶
	var valid_obj := _make_valid_svg("object")
	var chk_obj: Dictionary = VectorCheck.check_svg(valid_obj, "object")
	_check(bool(chk_obj.get("ok", false)), "合法物件稿检查通过（正/侧/顶必画，背面可选）", str(chk_obj.get("summary", "")))
	var obj_miss := valid_obj.replace('id="view_top"', 'id="view_top_missing"')
	_check(not bool(VectorCheck.check_svg(obj_miss, "object").get("ok", true)), "物件缺顶面视角被拒收")
	# 导出器（隔离临时目录）
	var exp_dir := "user://v26_test_export_iso"
	var exp_abs := _abs(exp_dir)
	if DirAccess.dir_exists_absolute(exp_abs):
		_remove_tree_abs(exp_abs)
	var er: Dictionary = ViewExporter.export_views(valid_char, "character", exp_dir, {"scale": 2.0})
	_check(bool(er.get("ok", false)) and (er.get("written", []) as Array).size() == 3, "导出器导出人物正/侧/背 3 张（可选顶面为空则跳过）", str(er.get("summary", "")))
	var efiles: Dictionary = er.get("files", {})
	_check(efiles.has("front") and efiles.has("side") and efiles.has("back") and not efiles.has("top"), "导出清单只包含有内容的视角")
	var im_f := Image.new()
	var load_ok := im_f.load(_abs(str(efiles.get("front", "")))) == OK
	_check(load_ok and im_f.get_width() == 800 and im_f.get_height() == 1600, "导出正面 PNG 为 800×1600（默认 2×）", "%dx%d" % [im_f.get_width(), im_f.get_height()])
	var im_c := Image.new()
	_check(im_c.load(_abs(str(er.get("clean_sheet", "")))) == OK and im_c.get_width() == 1600 and im_c.get_height() == 800, "clean_sheet.png 为 1600×800")
	# 验证 guide 层确实被剥离：有 guide 的模板导出后左上角应为白色（模板 guide 的米色底不应出现）
	if load_ok:
		var px := im_f.get_pixel(10, 10)
		_check(px.r > 0.97 and px.g > 0.97 and px.b > 0.97, "导出图自动隐藏 guide 层且为白底", "px=%s" % str(px))
	var er_obj: Dictionary = ViewExporter.export_views(valid_obj, "object", "user://v26_test_export_iso_obj", {"scale": 2.0})
	_check(bool(er_obj.get("ok", false)) and (er_obj.get("written", []) as Array).size() == 3 and (er_obj.get("files", {}) as Dictionary).has("top") and not (er_obj.get("files", {}) as Dictionary).has("back"), "物件导出正/侧/顶 3 张")
	_remove_tree_abs(exp_abs)
	_remove_tree_abs(_abs("user://v26_test_export_iso_obj"))
	# 模拟器 GLB 结构
	var br: RefCounted = Bridge.new()
	var ref_img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	ref_img.fill(Color(0.3, 0.5, 0.8, 1.0))
	ref_img.save_png(_abs("user://v26_test_ref.png"))
	_temp_files.append("user://v26_test_ref.png")
	var mock_ref := "user://v26_test_ref.png"
	var req: Dictionary = br.make_request("image_to_3d", "数据层测试", "", [mock_ref], {"target": "model", "asset_id": "iso"}, {"source": "vector3d"})
	var sub: Dictionary = br.submit(req, root)
	_check(bool(sub.get("ok", false)), "AI 桥接层接受 image_to_3d 任务（至少一张参考图）")
	if bool(sub.get("ok", false)):
		var tid := str(sub.get("task_id", ""))
		var waited: Dictionary = await _wait_task(br, tid, 8.0)
		_check(str(waited.get("state", "")) == "succeeded", "模拟器 image_to_3d 任务成功", "state=%s" % str(waited.get("state", "")))
		var res: Dictionary = waited.get("result", {})
		var mp := str(res.get("model_path", ""))
		_check(mp.ends_with(".glb") and FileAccess.file_exists(_abs(mp)), "模拟器产出 GLB 文件", mp)
		_check(bool(res.get("simulated", false)) and int(res.get("vertices", 0)) == 24 and int(res.get("faces", 0)) == 12, "模拟结果显式标注 simulated 且为 24 顶点/12 面立方体", "sim=%s v=%s f=%s" % [str(res.get("simulated", "")), str(res.get("vertices", "")), str(res.get("faces", ""))])
		if mp != "":
			_ai_result_files.append(mp)
			var bytes := FileAccess.get_file_as_bytes(_abs(mp))
			_check(bytes.size() > 20 and bytes[0] == 0x67 and bytes[1] == 0x6C and bytes[2] == 0x54 and bytes[3] == 0x46, "GLB 文件头为 glTF")
	# 空参考图校验失败
	var bad_req: Dictionary = br.make_request("image_to_3d", "无参考图", "", [], {})
	var br_v: Dictionary = br.validate_request(bad_req)
	_check(not bool(br_v.get("ok", true)), "image_to_3d 缺参考图会被校验拦截", str(br_v.get("error", "")))


func _wait_task(br: RefCounted, tid: String, timeout_sec: float) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(timeout_sec * 1000.0):
		var t: Dictionary = br.get_task(tid)
		if str(t.get("state", "")) in ["succeeded", "failed", "cancelled"]:
			return t
		await create_timer(0.05).timeout
	return br.get_task(tid)


func _test_ui_character_flow() -> void:
	_log("=== V26-2 UI：人物资产 → 空白模板 → 导入 SVG → 导出输入图 → 模拟图生 3D → 3D 预览 ===")
	var btns: Array = sculta.get("_subtab_buttons")
	_check(btns.size() == 3 and btns[0].text.find("3D 建模") >= 0 and btns[1].text.find("烘焙") >= 0 and btns[2].text.find("矢量设定") >= 0 and btns[2].text.find("可选") >= 0, "建模·烘焙三个子页签按 ① 3D 建模 ② 3D→2D 烘焙 ③ 矢量设定（可选）排列，矢量不再排第一像必做", " / ".join(btns.map(func(b): return b.text)))
	_check(int(sculta.get("_subtab")) == 2 and bool(vp.is_visible_in_tree()), "show_subtab(2) 显示矢量设定子页")
	# 新建人物资产
	var nr: Dictionary = vp.call("programmatic_new_asset", "character", "矢量测试·阿禾", "", {"kind": "prompt_card", "card_id": "char_guofeng_resident", "card_title": "国风居民"}, ID_CHAR)
	_check(bool(nr.get("ok", false)) and str(nr.get("asset_id", "")) == ID_CHAR, "新建人物资产成功", str(nr.get("error", "")))
	if bool(nr.get("ok", false)):
		_created_ids.append(ID_CHAR)
	await _frames(8)
	var st: Dictionary = vp.call("programmatic_get_state")
	var asset: Dictionary = st.get("asset", {})
	_check(str(st.get("preview_tab", "")) == "sheet" and bool(((asset.get("svg", {}) as Dictionary).get("template_only", false))), "新建后默认显示空白模板（template_only=true）")
	_check(FileAccess.file_exists(_abs(CsPaths.VECTOR3D_ROOT.path_join(ID_CHAR).path_join("source/sheet.svg"))) and FileAccess.file_exists(_abs(CsPaths.VECTOR3D_ROOT.path_join(ID_CHAR).path_join("source/blank_template.svg"))), "模板文件落盘：source/sheet.svg 与 source/blank_template.svg")
	var pimg: TextureRect = vp.get("_preview_img") as TextureRect
	_check(pimg != null and pimg.visible and pimg.texture != null, "设定稿预览区已渲染 SVG 模板")
	var svg_lbl: Label = vp.get("_svg_state") as Label
	_check(svg_lbl != null and svg_lbl.text.find("空白模板") >= 0, "状态文案告诉新手：模板已就绪，画完再导入 SVG", svg_lbl.text if svg_lbl != null else "null")
	await _save_shot("02_template_generated.png")
	# 导入合法 SVG
	var imp: Dictionary = vp.call("programmatic_import_svg", _abs("user://v26_test_valid_char.svg"))
	_check(bool(imp.get("ok", false)), "导入合法人物 SVG 通过检查", str(imp.get("summary", "")))
	await _frames(8)
	st = vp.call("programmatic_get_state")
	asset = st.get("asset", {})
	_check(bool((asset.get("svg", {}) as Dictionary).get("valid", false)) and not bool((asset.get("svg", {}) as Dictionary).get("template_only", true)), "manifest 更新：svg.valid=true、template_only=false")
	svg_lbl = vp.get("_svg_state") as Label
	_check(svg_lbl != null and svg_lbl.text.find("检查通过") >= 0, "界面提示检查通过", svg_lbl.text if svg_lbl != null else "null")
	await _save_shot("03_svg_checked.png")
	# 导出 3D 输入图
	var exp: Dictionary = vp.call("programmatic_export_views", 2.0)
	_check(bool(exp.get("ok", false)) and (exp.get("written", []) as Array).size() == 3, "一键导出 3 张 3D 输入图（正/侧/背）", str(exp.get("summary", "")))
	await _frames(8)
	st = vp.call("programmatic_get_state")
	asset = st.get("asset", {})
	var exports: Dictionary = asset.get("exports", {})
	_check(bool(asset.get("export_ok", false)) and exports.has("front") and exports.has("side") and exports.has("back") and not exports.has("top"), "manifest exports 记录正/侧/背，无空顶面", str(exports.keys()))
	_check(str(st.get("preview_tab", "")) == "front" and pimg != null and pimg.visible and pimg.texture != null, "导出后自动切到正面输入图预览")
	var buttons: Dictionary = st.get("buttons", {})
	_check(not bool(buttons.get("export_disabled", true)) and not bool(buttons.get("ai3d_disabled", true)) and not bool(buttons.get("ai_window_disabled", true)) and bool(buttons.get("next_bake_disabled", true)), "按钮状态正确：可导出、可图生 3D、可打开 AI 窗口，尚无模型时下一步禁用")
	var built_ctx: Dictionary = vp.call("programmatic_build_ai_context")
	var built_inner: Dictionary = built_ctx.get("context", {}) if typeof(built_ctx.get("context", {})) == TYPE_DICTIONARY else {}
	_check(bool(built_ctx.get("ok", false)) and str(built_inner.get("task_type", "")) == "image_to_3d" and str(built_inner.get("source", "")) == "vector3d" and str(built_inner.get("asset_id", "")) == ID_CHAR and (built_inner.get("reference_images", []) as Array).size() == 3, "矢量页能组装 AI 窗口上下文（image_to_3d / vector3d / 3 张输入图）", str(built_inner))
	await _save_shot("04_exported_front.png")
	# 资产改名（只改显示名，不动目录 id / 导出图）
	var rn_empty: Dictionary = vp.call("programmatic_rename_asset", "   ")
	_check(not bool(rn_empty.get("ok", true)) and str(rn_empty.get("error", "")).find("不能为空") >= 0, "资产改名为空被拒收并提示原因", str(rn_empty.get("error", "")))
	var rn_ok: Dictionary = vp.call("programmatic_rename_asset", "阿禾·矢量稿")
	await _frames(3)
	var rn_asset: Dictionary = VectorStore.new().load_asset(ID_CHAR)
	var name_opt: OptionButton = vp.get("_asset_opt") as OptionButton
	var name_edit: LineEdit = vp.get("_name_edit") as LineEdit
	_check(bool(rn_ok.get("ok", false)) and str(rn_asset.get("name", "")) == "阿禾·矢量稿" and FileAccess.file_exists(_abs(CsPaths.VECTOR3D_ROOT.path_join(ID_CHAR).path_join("source/sheet.svg"))), "资产改名成功且目录 id / 文件路径保持不变", str(rn_ok.get("error", "")))
	_check(name_edit != null and name_edit.text == "阿禾·矢量稿" and name_opt != null and name_opt.get_item_text(name_opt.selected).find("阿禾·矢量稿") >= 0, "改名后界面输入框与资产下拉同步显示新名字")
	vp.call("programmatic_set_preview", "sheet")
	await _frames(5)
	await _save_shot("04b_sheet_after_import.png")
	vp.call("programmatic_set_preview", "front")
	await _frames(3)
	# 模拟图生 3D（先把桥接设置里的服务商改成 OpenAI，验证矢量页默认仍固定走本地模拟器）
	var vbr: RefCounted = vp.get("bridge")
	var saved_provider_in_mem := str(vbr.settings.get("provider", "mock"))
	vbr.settings["provider"] = "openai_image"
	var ai_res: Dictionary = await vp.programmatic_run_ai_3d("", 10.0)
	vbr.settings["provider"] = saved_provider_in_mem
	_check(bool(ai_res.get("ok", false)), "矢量设定页跑通 AI 图生 3D（本地模拟）", str(ai_res.get("error", "")))
	var ai_res_inner: Dictionary = ai_res.get("result", {}) if typeof(ai_res.get("result", {})) == TYPE_DICTIONARY else {}
	_check(str(ai_res_inner.get("provider", "")) == "mock" and str(ai_res_inner.get("model", "")) == "mock-3d-v1", "矢量页图生 3D 固定本地模拟器与 mock-3d-v1，不受 AI 窗口已保存服务商影响", "provider=%s model=%s" % [str(ai_res_inner.get("provider", "")), str(ai_res_inner.get("model", ""))])
	_check(bool(ai_res.get("simulated", false)) and str(ai_res.get("state", "")) == "succeeded", "图生 3D 任务完成且结果标注 simulated=true", "state=%s" % str(ai_res.get("state", "")))
	await _frames(12)
	st = vp.call("programmatic_get_state")
	asset = st.get("asset", {})
	var minfo: Dictionary = asset.get("model", {})
	_check(str(minfo.get("source", "")) == "ai_mock" and bool(minfo.get("simulated", false)) and str(minfo.get("task_id", "")) != "", "manifest 记录模型来源 ai_mock / simulated / task_id")
	var mv_state: Dictionary = st.get("model_view", {})
	_check(str(mv_state.get("path", "")) != "" and int(mv_state.get("mesh_count", 0)) >= 1 and int(mv_state.get("triangles", 0)) == 12, "3D 预览已加载模拟 GLB（1 个网格 / 12 个三角面）", str(mv_state))
	_check(str(st.get("preview_tab", "")) == "model" and bool((vp.get("_model_view") as Control).visible) and not bool((vp.get("_preview_img") as Control).visible), "导入模型后自动切到 3D 模型预览")
	var chain: String = VectorStore.new().chain_text(asset)
	_check(chain.find("矢量设定稿") >= 0 and chain.find("3D 输入图") >= 0 and chain.find("本地模拟") >= 0, "来源链串起：矢量设定稿 → 3D 输入图 → AI 图生 3D（本地模拟占位）", chain)
	var model_lbl: Label = vp.get("_model_state") as Label
	_check(model_lbl != null and model_lbl.text.find("模拟") >= 0 and model_lbl.text.find("simulated") >= 0, "界面明确标注这是本地模拟占位方块，不冒充真实模型", model_lbl.text if model_lbl != null else "null")
	buttons = st.get("buttons", {})
	_check(not bool(buttons.get("next_bake_disabled", true)), "有模型后【带这个模型去 3D→2D 烘焙】可用")
	await _save_shot("05_model_preview_mock.png")
	# 点“去烘焙”回到烘焙子页
	vp.call("_on_next_bake_pressed")
	await _frames(8)
	_check(int(sculta.get("_subtab")) == 1, "点【带这个模型去 3D→2D 烘焙】切到烘焙子页（index=1，兼容旧索引）")
	var br_lbl: Label = sculta.get("_bake_result") as Label
	_check(br_lbl != null and br_lbl.text.find("来自矢量设定") >= 0 and br_lbl.text.find("model.glb") >= 0, "烘焙页显示带回的模型路径与边界说明", br_lbl.text.substr(0, 80) if br_lbl != null else "null")
	await _save_shot("06_vector_to_bake.png")
	sculta.call("show_subtab", 2)
	vp.call("programmatic_select_asset", ID_CHAR)
	await _frames(6)
	# 坏稿导入已通过检查的资产：不得覆盖旧稿 / 导出图 / 模型
	var good_pre: Dictionary = VectorStore.new().load_asset(ID_CHAR)
	var good_svg_abs := _abs(str((good_pre.get("svg", {}) as Dictionary).get("path", "")))
	var good_svg_txt := FileAccess.get_file_as_string(good_svg_abs)
	var good_exp_front_abs := _abs(str((good_pre.get("exports", {}) as Dictionary).get("front", "")))
	var good_model_abs := _abs(str((good_pre.get("model", {}) as Dictionary).get("path", "")))
	var bad_on_good: Dictionary = vp.call("programmatic_import_svg", _abs("user://v26_test_bad.svg"))
	_check(not bool(bad_on_good.get("ok", true)) and bool(bad_on_good.get("preserved", false)) and bool(bad_on_good.get("preserved_exports", false)), "坏 SVG 导入已通过的资产被拒收，且标记保留原稿与导出图", str(bad_on_good.get("error", "")))
	await _frames(8)
	st = vp.call("programmatic_get_state")
	asset = st.get("asset", {})
	svg_lbl = vp.get("_svg_state") as Label
	_check(FileAccess.get_file_as_string(good_svg_abs) == good_svg_txt and bool((asset.get("svg", {}) as Dictionary).get("valid", false)) and bool(asset.get("export_ok", false)) and FileAccess.file_exists(good_exp_front_abs) and FileAccess.file_exists(good_model_abs), "坏稿未覆盖旧 source/sheet.svg、已导出的输入图和 3D 模型")
	_check(svg_lbl != null and svg_lbl.text.find("本次导入未通过") >= 0 and svg_lbl.text.find("未被覆盖") >= 0, "界面红字提示本次导入未通过且原稿/导出图未被覆盖，不把旧稿误标成坏稿", svg_lbl.text if svg_lbl != null else "null")
	await _save_shot("06b_bad_import_preserved.png")
	# 独立坏资产：坏 SVG 被拒收，原空白模板保留
	vp.call("programmatic_select_asset", ID_CHAR)
	await _frames(2)
	var nr_bad: Dictionary = vp.call("programmatic_new_asset", "character", "坏稿示例", "", {}, ID_BAD)
	if bool(nr_bad.get("ok", false)):
		_created_ids.append(ID_BAD)
	var bad_imp: Dictionary = vp.call("programmatic_import_svg", _abs("user://v26_test_bad.svg"))
	_check(not bool(bad_imp.get("ok", true)) and not bool(bad_imp.get("preserved", true)), "导入坏 SVG 到新资产被拒收，且没有旧稿可保留标记")
	await _frames(8)
	svg_lbl = vp.get("_svg_state") as Label
	_check(svg_lbl != null and svg_lbl.text.find("本次导入未通过") >= 0 and svg_lbl.text.find("原文件保持不变") >= 0, "界面用红字展示 SVG 未通过原因，并说明原文件保持不变", svg_lbl.text if svg_lbl != null else "null")
	var bad_state: Dictionary = vp.call("programmatic_get_state")
	var bad_asset: Dictionary = bad_state.get("asset", {})
	_check(bool((bad_asset.get("svg", {}) as Dictionary).get("template_only", false)) and FileAccess.file_exists(_abs(VectorStore.new().svg_path(ID_BAD))), "坏稿资产的原空白模板文件与 manifest 状态未被坏稿覆盖")
	await _save_shot("07_svg_error_state.png")
	# 坏 GLB 被拒收（无文件头 + 假文件头但解析失败）
	var bad_glb: Dictionary = vp.call("programmatic_import_model", _abs("user://v26_test_bad.glb"), {"source": "manual_import"})
	_check(not bool(bad_glb.get("ok", true)) and str(bad_glb.get("error", "")).find("GLB") >= 0, "非 GLB 文件被拒收并说明原因", str(bad_glb.get("error", "")))
	var fake_glb: Dictionary = vp.call("programmatic_import_model", _abs("user://v26_test_fake.glb"), {"source": "manual_import"})
	_check(not bool(fake_glb.get("ok", true)) and str(fake_glb.get("error", "")).find("无法被解析") >= 0, "带 glTF 假文件头的损坏 GLB 被真正解析校验拒收", str(fake_glb.get("error", "")))
	# 删除按钮先弹二次确认，不直接删
	var del_btn: Button = vp.get("_btn_delete") as Button
	var del_dlg: ConfirmationDialog = vp.get("_confirm_del") as ConfirmationDialog
	_check(del_btn != null and not del_btn.disabled and del_dlg != null and del_dlg.dialog_text == "", "删除按钮可用且确认框已创建")
	vp.call("_on_delete_pressed")
	await _frames(3)
	_check(del_dlg != null and del_dlg.visible and del_dlg.dialog_text.find("坏稿示例") >= 0 and bool(VectorStore.new().load_asset(ID_BAD).is_empty() == false), "点【删除】先弹二次确认对话框（写明资产名），未确认前不删除文件")
	if del_dlg != null:
		del_dlg.hide()
	await _frames(2)
	# 删除当前坏资产（等价于二次确认点“确认删除”之后执行的动作）
	var del_r: Dictionary = vp.call("programmatic_delete_asset", ID_BAD)
	await _frames(4)
	_check(bool(del_r.get("ok", false)) and not DirAccess.dir_exists_absolute(_abs(CsPaths.VECTOR3D_ROOT.path_join(ID_BAD))) and str(vp.call("programmatic_get_state").get("asset_id", "")) != ID_BAD, "删除当前矢量资产：目录移除并自动切到其它资产", str(del_r.get("error", "")))
	vp.call("programmatic_select_asset", ID_CHAR)
	await _frames(5)


func _test_ai_window_context() -> void:
	_log("=== V26-3 AI 窗口：从矢量页真实入口打开 → image_to_3d 上下文带入 → 提交并自动回填 ===")
	vp.call("programmatic_select_asset", ID_CHAR)
	await _frames(3)
	vp.call("_on_ai_window_pressed")
	await _frames(8)
	_check(bool(ai_ui.get("visible")), "矢量页【在 AI 窗口生成 3D…（可选）】按钮真实打开 AI 通用窗口")
	var opened_ctx: Dictionary = ai_ui.get("_ctx")
	var opened_refs: Array = opened_ctx.get("reference_images", []) if typeof(opened_ctx.get("reference_images", [])) == TYPE_ARRAY else []
	_check(str(opened_ctx.get("source", "")) == "vector3d" and str(opened_ctx.get("asset_id", "")) == ID_CHAR and opened_refs.size() == 3, "AI 窗口上下文来自当前矢量资产（source=vector3d / asset_id / 3 张 3D 输入图）", str(opened_ctx))
	var task_opt: OptionButton = ai_ui.get("_task_opt") as OptionButton
	var ref_edit: LineEdit = ai_ui.get("_ref_edit") as LineEdit
	_check(task_opt != null and str(task_opt.get_item_metadata(task_opt.selected)) == "image_to_3d", "AI 窗口自动选中任务类型「图生 3D」")
	_check(ref_edit != null and ref_edit.text.find("front.png") >= 0 and ref_edit.text.find("side.png") >= 0, "AI 窗口带入 3D 输入图参考图列表", ref_edit.text if ref_edit != null else "null")
	var src_lbl: Label = ai_ui.get("_source_label") as Label
	_check(src_lbl != null and src_lbl.text.find("矢量设定") >= 0 and src_lbl.text.find("3D 输入图") >= 0, "AI 窗口顶部说明来源是矢量设定并带了几张输入图", src_lbl.text if src_lbl != null else "null")
	ai_ui.call("programmatic_set_form", "mock", {"model": ""}, false)
	ai_ui.call("_on_task_type_changed")
	await _frames(4)
	var ai_model_edit: LineEdit = ai_ui.get("_model_edit") as LineEdit
	_check(ai_model_edit != null and ai_model_edit.text.strip_edges() == "mock-3d-v1", "AI 窗口在图生 3D 任务下自动把本地模拟器模型名填为 mock-3d-v1", ai_model_edit.text if ai_model_edit != null else "null")
	await _save_shot("08_ai_window_image_to_3d.png")
	var sub: Dictionary = ai_ui.call("programmatic_submit", "image_to_3d")
	_check(bool(sub.get("ok", false)), "AI 窗口提交 image_to_3d 成功", str(sub.get("error", "")))
	if bool(sub.get("ok", false)):
		var tid := str(sub.get("task_id", ""))
		var t: Dictionary = await ai_ui.call("programmatic_wait_task", tid, 10.0)
		_check(str(t.get("state", "")) == "succeeded", "AI 窗口内图生 3D 任务成功", "state=%s" % str(t.get("state", "")))
		var mp := str((t.get("result", {}) as Dictionary).get("model_path", ""))
		_check(mp.ends_with(".glb") and FileAccess.file_exists(_abs(mp)), "AI 窗口任务产出 GLB 并显示结果", mp)
		if mp != "":
			_ai_result_files.append(mp)
		await _frames(6)
		var ai_sum: Dictionary = ai_ui.call("programmatic_get_summary")
		var bf: Dictionary = ai_sum.get("last_vector_backfill", {}) if typeof(ai_sum.get("last_vector_backfill", {})) == TYPE_DICTIONARY else {}
		var reg_asset: Dictionary = VectorStore.new().load_asset(ID_CHAR)
		var reg_model: Dictionary = reg_asset.get("model", {})
		_check(bool(bf.get("ok", false)) and str(bf.get("asset_id", "")) == ID_CHAR, "AI 窗口 3D 结果通过注入的回填钩子自动登记回矢量资产", str(bf))
		_check(str(reg_model.get("task_id", "")) == tid and str(reg_model.get("source", "")) == "ai_mock" and bool(reg_model.get("simulated", false)) and str(reg_model.get("model", "")) == "mock-3d-v1", "矢量资产 manifest 更新为本次 AI 窗口任务（task_id / ai_mock / simulated / mock-3d-v1）", str(reg_model))
		var ai_info_lbl: Label = ai_ui.get("_result_info") as Label
		_check(ai_info_lbl != null and ai_info_lbl.text.find("已自动登记到矢量资产") >= 0, "AI 窗口结果区显示已自动登记到矢量资产", ai_info_lbl.text if ai_info_lbl != null else "null")
		var vst: Dictionary = vp.call("programmatic_get_state")
		_check(str(vst.get("asset_id", "")) == ID_CHAR and str(vst.get("preview_tab", "")) == "model" and str((vst.get("model_view", {}) as Dictionary).get("path", "")) != "", "矢量设定面板已切到该资产并加载更新后的 3D 预览", str(vst.get("model_view", {})))
		var chain2: String = VectorStore.new().chain_text(reg_asset)
		_check(chain2.count("AI 图生 3D") >= 2, "来源链记录第二次 AI 图生 3D 回填", chain2)
		await _save_shot("09_ai_window_result_3d.png")
	ai_ui.call("close")
	await _frames(4)


func _test_ui_object_flow() -> void:
	_log("=== V26-4 UI：物件资产（正/侧/顶）→ 手动导入 GLB → 3D 预览 ===")
	var nr: Dictionary = vp.call("programmatic_new_asset", "object", "矢量测试·木箱", "", {}, ID_OBJ)
	_check(bool(nr.get("ok", false)) and str((nr.get("asset", {}) as Dictionary).get("target", "")) == "model", "新建物件资产默认目标为真 3D 模型（target=model）")
	if bool(nr.get("ok", false)):
		_created_ids.append(ID_OBJ)
	await _frames(6)
	var imp: Dictionary = vp.call("programmatic_import_svg", _abs("user://v26_test_valid_obj.svg"))
	_check(bool(imp.get("ok", false)), "导入合法物件 SVG 通过（正/侧/顶）", str(imp.get("summary", "")))
	await _frames(5)
	var exp: Dictionary = vp.call("programmatic_export_views", 2.0)
	_check(bool(exp.get("ok", false)) and (exp.get("written", []) as Array).size() == 3 and (exp.get("files", {}) as Dictionary).has("top"), "物件导出 3 张：正/侧/顶")
	await _frames(6)
	await _save_shot("10_object_exported_top.png")
	vp.call("programmatic_set_preview", "sheet")
	await _frames(4)
	await _save_shot("11_object_sheet.png")
	# 手动导入 GLB（用人物资产里模拟器生成的 GLB 当外部模型）
	var char_asset: Dictionary = VectorStore.new().load_asset(ID_CHAR)
	var char_model_abs := _abs(str((char_asset.get("model", {}) as Dictionary).get("path", "")))
	var mi: Dictionary = vp.call("programmatic_import_model", char_model_abs, {"source": "manual_import", "simulated": false})
	_check(bool(mi.get("ok", false)), "手动导入 GLB 成功", str(mi.get("error", "")))
	await _frames(10)
	var st: Dictionary = vp.call("programmatic_get_state")
	var asset: Dictionary = st.get("asset", {})
	var minfo: Dictionary = asset.get("model", {})
	_check(str(minfo.get("source", "")) == "manual_import" and not bool(minfo.get("simulated", true)), "物件模型来源记录为 manual_import、非模拟")
	var mv_state: Dictionary = st.get("model_view", {})
	_check(int(mv_state.get("mesh_count", 0)) >= 1 and int(mv_state.get("triangles", 0)) == 12, "物件 3D 模型预览可加载", str(mv_state))
	var chain: String = VectorStore.new().chain_text(asset)
	_check(chain.find("导入 SVG") >= 0 or chain.find("矢量设定稿") >= 0 or chain.find("手动导入 GLB") >= 0, "物件来源链包含设定稿与手动导入模型", chain)
	await _save_shot("12_object_model_preview.png")
	# 切换预览页签逐一验证（不崩溃且按需展示）
	for tab in ["sheet", "front", "side", "top", "back", "model"]:
		vp.call("programmatic_set_preview", tab)
		await _frames(2)
	var st2: Dictionary = vp.call("programmatic_get_state")
	_check(str(st2.get("preview_tab", "")) == "model", "预览页签在 设定稿/正/侧/背/顶/3D模型 之间切换正常")
	sculta.call("show_subtab", 0)
	await _frames(5)
	_check(int(sculta.get("_subtab")) == 0 and bool(sculta.get("_sub_pages")[0].visible), "旧索引 show_subtab(0) 仍对应 3D 建模页")
	sculta.call("show_subtab", 1)
	await _frames(5)
	_check(int(sculta.get("_subtab")) == 1 and bool(sculta.get("_sub_pages")[1].visible), "旧索引 show_subtab(1) 仍对应 3D→2D 烘焙页")


func _finish() -> void:
	_log("=== 清理测试资产与临时文件 ===")
	if vp != null:
		var st: RefCounted = vp.get("store")
		if st != null:
			for id in [ID_CHAR, ID_OBJ, ID_BAD]:
				st.call("remove_asset", str(id))
			if not _root_existed:
				var abs_root := _abs(CsPaths.VECTOR3D_ROOT)
				if DirAccess.dir_exists_absolute(abs_root):
					# 仅当目录为空时移除根目录
					var d := DirAccess.open(abs_root)
					if d != null and d.get_files().is_empty() and d.get_directories().is_empty():
						DirAccess.remove_absolute(abs_root)
		if sculta != null:
			sculta.call("show_subtab", 0)
	if ai_ui != null:
		ai_ui.call("close")
	for p in _temp_files:
		var ap := _abs(p)
		if FileAccess.file_exists(ap):
			DirAccess.remove_absolute(ap)
	# 清理 AI 模拟结果 GLB 及其空目录
	for p in _ai_result_files:
		var ap2 := _abs(p)
		if FileAccess.file_exists(ap2):
			DirAccess.remove_absolute(ap2)
	var res_dir := _abs(Bridge.OUTPUT_3D_DIR)
	if DirAccess.dir_exists_absolute(res_dir):
		var rd := DirAccess.open(res_dir)
		if rd != null and rd.get_files().is_empty() and rd.get_directories().is_empty():
			DirAccess.remove_absolute(res_dir)
	_restore_file(Settings.DEFAULT_DATA_PATH)

	_log("SUMMARY pass=%d fail=%d" % [_pass, _fail])
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	var f := FileAccess.open(_abs(REPORT), FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	quit(0 if _fail == 0 else 1)