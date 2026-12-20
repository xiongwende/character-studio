extends Node
## CharacterStudio v2.1 · Sculta 建模 + 3D→2D 序列帧 离线实窗测试 / 截图（非 headless 运行）
## 用法：
##   godot --path <工程根> --resolution 1920x1080 res://addons/character_studio/tests/sculta_bake_capture.tscn
## 产物：build/stage_studio/sculta/exports/*、build/stage_studio/sprite_bake/<role>/*、
##       build/stage_studio/bone_dry/*、build/stage_studio/ui_sculta_*.png、build/stage_studio/sculta_bake_report.txt

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const Bridge := preload("res://addons/character_studio/sculta/sculta_bridge.gd")
const Validate := preload("res://addons/character_studio/artpack/asset_validate.gd")
const OUTDIR := "res://build/stage_studio"
const REPORT := "res://build/stage_studio/sculta_bake_report.txt"

var root: Control
var panel
var _log: Array[String] = []
var _fail := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTDIR))
	root = RootScript.new()
	root.set("plugin_dir", "res://addons/character_studio")
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = get_viewport().get_visible_rect().size
	await _frames(6)
	panel = root.get("sculta_panel")
	_check(panel != null, "主壳挂载 ScultaBakeWorkshop 面板")
	_check(int(root.get("_pages").size()) == 4, "主壳四页签（旧三页签索引不变，新页签在 3）", "pages=%d" % (root.get("_pages") as Array).size())

	await _run_model_tests()
	await _run_bake_tests()
	await _run_ecosystem_tests()
	await _run_ui_shots()

	_write_report()
	get_tree().quit(1 if _fail > 0 else 0)


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _save_shot(name: String) -> String:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := OUTDIR.path_join(name)
	img.save_png(ProjectSettings.globalize_path(path))
	_log.append("SHOT %s %dx%d" % [path, img.get_width(), img.get_height()])
	print("[sculta_test] SHOT ", path, " ", img.get_width(), "x", img.get_height())
	return path


func _log_line(s: String) -> void:
	_log.append(s)
	print("[sculta_test] " + s)


func _eprint(s: String) -> void:
	_fail += 1
	_log.append("FAIL " + s)
	print("[sculta_test] FAIL " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_log_line("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_eprint(label + ((" ; " + detail) if detail != "" else ""))


func _file_size(res_path: String) -> int:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return -1
	return FileAccess.get_file_as_bytes(abs_path).size()


func _image_size(res_path: String) -> Vector2i:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return Vector2i.ZERO
	var img := Image.load_from_file(abs_path)
	if img == null:
		return Vector2i.ZERO
	return Vector2i(img.get_width(), img.get_height())


# ── 1) Sculta 建模驱动 ──────────────────────────────────────────

func _run_model_tests() -> void:
	_log_line("=== 1. Sculta 驱动建模 ===")
	var st: Dictionary = Bridge.tool_status()
	_check(bool(st.get("sculta", false)), "Sculta CLI + Node 可用", str(st.get("node", "")))
	_check(bool(st.get("hullyeah", false)), "Hullyeah 可执行文件可用")
	_check(bool(st.get("bonedry", false)), "BoneDry 可执行文件可用")

	panel.show_subtab(0)
	panel.select_template("jiangnan_shop")
	await _frames(2)
	_check(panel.get_script_text().length() > 1000, "铺面模板载入编辑器", "%d 字符" % panel.get_script_text().length())
	var r: Dictionary = panel.generate_current()
	_check(bool(r.get("ok", false)), "Sculta 生成云溪铺面 GLB + PNG（40ms 级）", str(r.get("error", "")))
	var lg: Dictionary = r.get("log", {})
	var sm: Dictionary = r.get("summary", {})
	_check(int(lg.get("parts", 0)) >= 70, "铺面部件数 ≥ 70", "parts=%d" % int(lg.get("parts", 0)))
	_check(bool(lg.get("watertight_all", false)), "所有具名部件水密 WT=ok")
	_check(bool(lg.get("non_manifold_zero", false)), "无非流形边 NM=0")
	_check(int(sm.get("tris", 0)) > 1000 and int(sm.get("tris", 0)) < 20000, "铺面三角面在 1000–20000", "tris=%d" % int(sm.get("tris", 0)))
	_check(int(sm.get("materials", 0)) >= 6, "铺面材质槽 ≥ 6", "materials=%d" % int(sm.get("materials", 0)))
	_check(_file_size(str(r.get("png", ""))) > 5000, "Sculta 预览 PNG 已产出", "%d 字节" % _file_size(str(r.get("png", ""))))
	var view := Image.load_from_file(ProjectSettings.globalize_path(str(r.get("png", ""))))
	if view != null:
		var corner := view.get_pixel(4, 4)
		var mid := view.get_pixel(view.get_width() / 2, view.get_height() / 2)
		_check(corner != mid, "预览图非空白（角落与中心像素不同）", "corner=%s center=%s" % [str(corner), str(mid)])

	var views: Dictionary = panel.render_four_views()
	_check(bool(views.get("ok", false)), "四视图渲染（front/right/top/iso）", str(views.get("error", "")))
	for v in ["front", "right", "top", "iso"]:
		var vp := Bridge.EXPORT_DIR.path_join("jiangnan_shop_%s.png" % v)
		_check(_file_size(vp) > 3000, "四视图 %s 存在" % v, "%d 字节" % _file_size(vp))

	var hull: Dictionary = panel.process_mesh()
	_check(bool(hull.get("ok", false)), "Hullyeah 网格整理 + 碰撞壳", str(hull.get("error", "")))
	var hj: Dictionary = hull.get("json", {})
	_check(bool(hj.get("watertight", false)), "Hullyeah 输出水密", "tris=%d" % int(hj.get("tris", 0)))
	_check(int((hj.get("hulls", {}) as Dictionary).get("count", 0)) >= 1, "Hullyeah 凸包 ≥ 1", "hulls=%d" % int((hj.get("hulls", {}) as Dictionary).get("count", 0)))
	_check(_file_size(str(hull.get("tscn", ""))) > 1000, "Godot 碰撞 .tscn 存在", "%d 字节" % _file_size(str(hull.get("tscn", ""))))
	var tscn_text := FileAccess.get_file_as_string(ProjectSettings.globalize_path(str(hull.get("tscn", ""))))
	_check(tscn_text.find("StaticBody3D") >= 0 and tscn_text.find("ConvexPolygonShape3D") >= 0, "碰撞 .tscn 含 StaticBody3D + ConvexPolygonShape3D")

	var inst: Dictionary = panel.install_to_stage()
	_check(bool(inst.get("ok", false)), "铺面写入舞台模型槽 model_shop.glb", str(inst.get("error", "")))
	var cls: Dictionary = Validate.classify_glb("res://assets/art/stage/models/model_shop.glb")
	_check(bool(cls.get("ok", false)), "插件校验器 classify_glb 认可新 model_shop.glb", "tris=%d mats=%d" % [int(cls.get("tris", 0)), (cls.get("materials", []) as Array).size()])
	_check((cls.get("errors", []) as Array).is_empty(), "新 model_shop.glb 校验错误 0", str(cls.get("errors", [])))
	# manifest 里登记 model_shop
	var man_text := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://assets/art/stage/manifest.json"))
	_check(man_text.find("\"model_shop\"") >= 0, "assets/art/stage/manifest.json 已登记 model_shop")

	# 另外三件模板：灯笼 / 牌坊 / 茶摊 → 也写进舞台 models/ 目录
	for tid in ["festival_lantern", "stone_archway", "tea_stand"]:
		var txt: String = Bridge.load_template(tid)
		var rr: Dictionary = Bridge.run_sculta_script(txt, tid, Bridge.EXPORT_DIR, "iso", 768, true)
		_check(bool(rr.get("ok", false)), "模板 %s Sculta 生成成功" % tid, str(rr.get("error", "")))
		_check(bool((rr.get("log", {}) as Dictionary).get("watertight_all", false)), "模板 %s 全件水密" % tid, "parts=%d" % int((rr.get("log", {}) as Dictionary).get("parts", 0)))
		var ins: Dictionary = Bridge.install_stage_model(tid, str(rr.get("glb", "")))
		_check(bool(ins.get("ok", false)), "模板 %s 写入 assets/art/stage/models/" % tid, str(ins.get("dst", "")))
		_check(_image_size(str(rr.get("png", ""))).x >= 500, "模板 %s 预览 PNG 有效" % tid, str(_image_size(str(rr.get("png", "")))))


# ── 2) 3D→2D 序列帧烘焙 ────────────────────────────────────────

func _run_bake_tests() -> void:
	_log_line("=== 2. 3D→2D 序列帧烘焙 ===")
	panel.show_subtab(1)
	await _frames(3)
	for rid in ["ahe", "res_gu"]:
		panel.select_bake_role(rid)
		var res: Dictionary = await panel.run_bake()
		_check(bool(res.get("ok", false)), "烘焙 %s 序列帧/行走图/静帧" % rid, str(res.get("error", "")))
		if not bool(res.get("ok", false)):
			continue
		var dir := str(res.get("dir", ""))
		_check(FileAccess.file_exists(ProjectSettings.globalize_path(dir.path_join("manifest.json"))), "%s manifest.json 存在" % rid)
		_check(FileAccess.file_exists(ProjectSettings.globalize_path(dir.path_join("still.png"))), "%s still.png（2D 透明静帧）存在" % rid)
		_check(_image_size(dir.path_join("still.png")) == Vector2i(576, 864), "%s still.png 为 576×864" % rid, str(_image_size(dir.path_join("still.png"))))
		_check(_image_size(dir.path_join("walk_preview.png")) == Vector2i(1152, 1152), "%s walk_preview.png 为 4 向 × 6 帧" % rid, str(_image_size(dir.path_join("walk_preview.png"))))
		_check(_image_size(dir.path_join("down.png")) == Vector2i(1152, 864), "%s down.png 图集为 6 列 × 3 行" % rid, str(_image_size(dir.path_join("down.png"))))
		_check(_image_size(dir.path_join("walk_down.png")) == Vector2i(1152, 288), "%s walk_down.png 横条 6 格" % rid, str(_image_size(dir.path_join("walk_down.png"))))
		_check(_image_size(dir.path_join("frames/down/walk_0.png")) == Vector2i(192, 288), "%s 单帧 192×288" % rid, str(_image_size(dir.path_join("frames/down/walk_0.png"))))
		var ap: Dictionary = res.get("alpha_probe", {})
		_check(int(ap.get("transparent_samples", 0)) > 100 and int(ap.get("opaque_samples", 0)) > 50, "%s 透明底有效（四角透明、主体不透明）" % rid, "transparent=%d opaque=%d" % [int(ap.get("transparent_samples", 0)), int(ap.get("opaque_samples", 0))])
		# 细节：still 左上角应透明，中心附近应不透明（画面中心打中角色）
		var still_img := Image.load_from_file(ProjectSettings.globalize_path(dir.path_join("still.png")))
		if still_img != null:
			var a_corner := still_img.get_pixel(2, 2).a
			var opaque_found := 0
			for yy in range(48, still_img.get_height(), 24):
				for xx in range(0, still_img.get_width(), 24):
					if still_img.get_pixel(xx, yy).a > 0.5:
						opaque_found += 1
			_check(a_corner < 0.05, "%s still.png 背景透明（左上角 alpha=%.2f）" % [rid, a_corner])
			_check(opaque_found > 20, "%s still.png 角色可见（不透明采样 %d）" % [rid, opaque_found])
		# 对比 idle 与 walk 的帧像素差，确认真有逐帧姿态变化
		var f0 := Image.load_from_file(ProjectSettings.globalize_path(dir.path_join("frames/down/walk_0.png")))
		var f2 := Image.load_from_file(ProjectSettings.globalize_path(dir.path_join("frames/down/walk_2.png")))
		if f0 != null and f2 != null:
			var diff := 0
			for yy in range(0, 288, 6):
				for xx in range(0, 192, 6):
					var c0 := f0.get_pixel(xx, yy)
					var c2 := f2.get_pixel(xx, yy)
					if absf(c0.a - c2.a) > 0.08 or (c0.a > 0.5 and c2.a > 0.5 and (absf(c0.r - c2.r) + absf(c0.g - c2.g) + absf(c0.b - c2.b)) > 0.10):
						diff += 1
			_check(diff > 10, "%s walk 帧间姿态变化可见（采样差 %d）" % [rid, diff])
		_log_line("  %s 烘焙：%d 文件，%.1fs，源=%s" % [rid, int(res.get("frames", 0)), float(res.get("elapsed_ms", 0)) / 1000.0, str((res.get("source", {}) as Dictionary).get("source", ""))])
	var sum_text := _image_size("res://build/stage_studio/sprite_bake/ahe/walk_preview.png")
	_check(sum_text.x == 1152, "阿禾烘焙输出保留在 build/stage_studio/sprite_bake/ahe")


# ── 3) 生态：BoneDry 行走样张 / Hullyeah 已在建模节验证；Jolteon 无 Windows 预编译 ──

func _run_ecosystem_tests() -> void:
	_log_line("=== 3. 生态工具 ===")
	panel.show_subtab(1)
	await _frames(2)
	var bd: Dictionary = panel.run_bone_dry_sample()
	_check(bool(bd.get("ok", false)), "BoneDry 骨骼行走样张（PNG + GLB）", str(bd.get("error", "")))
	_check(_image_size(str(bd.get("png", ""))).x >= 800, "BoneDry 连环 PNG 有效", str(_image_size(str(bd.get("png", "")))))
	_check(_file_size(str(bd.get("glb", ""))) > 20000, "BoneDry GLB 存在且含动画导量", "%d 字节" % _file_size(str(bd.get("glb", ""))))
	_check(int((bd.get("glb_summary", {}) as Dictionary).get("tris", 0)) > 1000, "BoneDry GLB 三角面 > 1000", "tris=%d" % int((bd.get("glb_summary", {}) as Dictionary).get("tris", 0)))


# ── 4) 实窗截图 ────────────────────────────────────────────────

func _run_ui_shots() -> void:
	_log_line("=== 4. 实窗截图 ===")
	root.call("show_tab", 3)
	panel.show_model_exports_for_screenshot("jiangnan_shop")
	await _frames(6)
	await _save_shot("ui_sculta_model.png")

	# 灯笼模板预览（切换模板）
	panel.select_template("festival_lantern")
	var r2: Dictionary = panel.generate_current()
	if bool(r2.get("ok", false)):
		await _frames(4)
		await _save_shot("ui_sculta_model_lantern.png")

	panel.show_bake_preview_for_screenshot("ahe")
	await _frames(6)
	await _save_shot("ui_sculta_bake.png")

	# BoneDry 样张已在上一步产出，切到烘焙页再截一张
	panel.show_subtab(1)
	panel.select_bake_role("ahe")
	panel._show_bake_image("res://build/stage_studio/bone_dry/biped_walk.png")
	await _frames(6)
	await _save_shot("ui_sculta_bonedry.png")

	# 回铺面页，保持面板停在建模页
	panel.show_model_exports_for_screenshot("jiangnan_shop")
	await _frames(4)


func _write_report() -> void:
	var text := "CharacterStudio v2.1 · Sculta 建模 + 3D→2D 烘焙测试报告\n时间：%s\n失败数：%d\n\n" % [Time.get_datetime_string_from_system(), _fail]
	text += "\n".join(_log) + "\n"
	var f := FileAccess.open(ProjectSettings.globalize_path(REPORT), FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
	print("[sculta_test] report=", ProjectSettings.globalize_path(REPORT), " fail=", _fail)