extends SceneTree
## CharacterStudio v2.4 · 角色成品汇总 + 角色工坊动态画布 + 建模·烘焙折叠/新尺寸 实窗验收测试
## 用法（窗口模式，不要 --headless）：
##   godot --path <工程根> --resolution 1280x720 --script res://addons/character_studio/tests/character_summary_test.gd
##   godot --path <工程根> --resolution 1920x1080 --script res://addons/character_studio/tests/character_summary_test.gd
## 覆盖：汇总索引生成/字段/动作行号、成品与旧模板混合、坏索引重建、缺模板/缺图集/缺元数据夹具、
##       角色工坊目录树与动态画布（192×288 自动适配 vs 旧 64×96 4×）、缩放、动作/方向切换、报告、
##       去建模·烘焙跳转、烘焙页折叠与全部旧控件、新单格预设/自定义/图集预估/超限拒绝、Baker 配置解析。
## 产物：build/stage_studio/v240_test/（或 v240_test_1280/）

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const CsCharacterSummary := preload("res://addons/character_studio/core/character_summary.gd")
const BakerScript := preload("res://addons/character_studio/bake3d/sprite_baker.gd")

var OUT := "res://build/stage_studio/v240_test"
var REPORT := "res://build/stage_studio/v240_test/v240_report.txt"
var _lines: Array[String] = []
var _fail := 0
var _pass := 0
var _t0 := 0


func _init() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _log(s: String) -> void:
	_lines.append(s)
	print("[v240_test] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _abs(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path)


func _ensure_dir(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(_abs(path.get_base_dir()))


func _write_text(path: String, txt: String) -> void:
	_ensure_dir(path)
	var f := FileAccess.open(_abs(path), FileAccess.WRITE)
	if f != null:
		f.store_string(txt)
		f.close()


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(_abs(path), FileAccess.READ)
	if f == null:
		return {}
	var j := JSON.new()
	if j.parse(f.get_as_text()) != OK or not (j.data is Dictionary):
		return {}
	return j.data


func _rm_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var da := DirAccess.open(abs_dir)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var p := abs_dir.path_join(fn)
			if da.current_is_dir():
				_rm_tree(p)
			else:
				DirAccess.remove_absolute(p)
		fn = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _save_root(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		var p := OUT.path_join(name)
		img.save_png(_abs(p))
		_log("  SHOT %s %dx%d" % [p, img.get_width(), img.get_height()])


func _has_text(arr: Array, needle: String) -> bool:
	for s in arr:
		if str(s).find(needle) >= 0:
			return true
	return false


func _arr_eq(a: Variant, b: Variant) -> bool:
	if not (a is Array) or not (b is Array):
		return false
	var aa: Array = a
	var bb: Array = b
	if aa.size() != bb.size():
		return false
	for i in range(aa.size()):
		if str(aa[i]) != str(bb[i]):
			return false
	return true


func _report_text(lp: Object) -> String:
	var info: VBoxContainer = lp.get("_info") as VBoxContainer
	var out: Array[String] = []
	if info != null:
		for c in info.get_children():
			if c is Label:
				out.append((c as Label).text)
	return "\n".join(out)


func _run() -> void:
	_t0 = Time.get_ticks_msec()
	var vp_size: Vector2 = root.get_visible_rect().size
	var phys_w := int(root.size.x)
	if phys_w <= 1400:
		OUT = "res://build/stage_studio/v240_test_1280"
		REPORT = OUT.path_join("v240_report.txt")
	else:
		OUT = "res://build/stage_studio/v240_test"
		REPORT = OUT.path_join("v240_report.txt")
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	_log("window=%dx%d logical=%dx%d out=%s" % [int(root.size.x), int(root.size.y), int(vp_size.x), int(vp_size.y), OUT])
	await _test_summary_core()
	await _test_fixtures()
	await _test_ui_and_bake()
	_finish()


func _finish() -> void:
	var dt := (Time.get_ticks_msec() - _t0) / 1000.0
	var tail := "\n=== SUMMARY v2.4 character summary test: PASS=%d FAIL=%d elapsed=%.1fs ===\n" % [_pass, _fail, dt]
	_lines.append(tail.strip_edges())
	var f := FileAccess.open(_abs(REPORT), FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)


# ── 1. 汇总索引核心 ───────────────────────────────────────────

func _test_summary_core() -> void:
	_log("=== 1. 角色成品汇总 core/character_summary.gd ===")
	var defs := CsCharacterSummary.default_options()
	_check(str(defs.get("index_path", "")) == "res://assets/art/character_studio_bake/index.json", "默认索引位于 assets/art/character_studio_bake/index.json", str(defs.get("index_path", "")))
	var idx := CsCharacterSummary.rebuild()
	_check(int(idx.get("schema", 0)) == CsCharacterSummary.SCHEMA, "汇总 schema=1")
	_check(str(idx.get("generator", "")).begins_with("CharacterStudio "), "generator 带插件版本", str(idx.get("generator", "")))
	var counts: Dictionary = idx.get("counts", {}) if idx.get("counts") is Dictionary else {}
	_check(int(counts.get("baked", 0)) >= 2, "真实产物识别到至少 2 个烘焙成品（ahe/res_gu）", str(counts))
	_check(int(counts.get("baked_ok", -1)) == int(counts.get("baked", -2)) and int(counts.get("baked_issue", -1)) == 0, "真实烘焙成品全部校验通过（0 异常）", str(counts))
	_check(int(counts.get("legacy", 0)) >= 1 and int(counts.get("legacy_ok", -1)) == int(counts.get("legacy", -2)), "旧版 2D 模板纳入汇总且校验通过", str(counts))

	var idx_file := _read_json(CsCharacterSummary.DEFAULT_INDEX)
	_check(not idx_file.is_empty() and int(idx_file.get("schema", 0)) == 1 and (idx_file.get("roles") is Array), "index.json 落盘且结构有效")
	var loaded := CsCharacterSummary.load_index()
	_check(not loaded.is_empty() and int((loaded.get("counts", {}) as Dictionary).get("baked", 0)) == int(counts.get("baked", -1)), "load_index 读回与重建一致")
	var lob := CsCharacterSummary.load_or_build()
	_check(not lob.is_empty() and int(lob.get("schema", 0)) == 1, "load_or_build 返回有效汇总")

	var ahe := CsCharacterSummary.find_role(idx, "ahe", "baked")
	_check(not ahe.is_empty(), "烘焙成品 ahe 在 roles 中")
	_check(str(ahe.get("source_kind", "")) == "baked", "ahe source_kind=baked")
	_check(_arr_eq(ahe.get("cell", []), [192, 288]), "ahe 单格=192×288", str(ahe.get("cell", [])))
	_check(_arr_eq(ahe.get("anchor", []), [96, 270]), "ahe 锚点=96,270", str(ahe.get("anchor", [])))
	_check(_arr_eq(ahe.get("directions", []), ["down", "left", "right", "up"]), "ahe 方向=down/left/right/up", str(ahe.get("directions", [])))
	_check(int(ahe.get("action_count", 0)) == 3 and int(ahe.get("total_frames", 0)) == 16, "ahe 动作 3 个、每向 16 帧", "actions=%s total=%s" % [str(ahe.get("action_count", 0)), str(ahe.get("total_frames", 0))])
	var acts: Array = ahe.get("actions", []) if ahe.get("actions") is Array else []
	var amap := {}
	for a in acts:
		var ad: Dictionary = a
		amap[str(ad.get("id", ""))] = ad
	_check(amap.has("idle") and int((amap["idle"] as Dictionary).get("frames", 0)) == 4 and int((amap["idle"] as Dictionary).get("fps", 0)) == 6, "ahe idle=4帧/6fps")
	_check(amap.has("walk") and int((amap["walk"] as Dictionary).get("frames", 0)) == 6 and int((amap["walk"] as Dictionary).get("fps", 0)) == 8, "ahe walk=6帧/8fps")
	_check(amap.has("run") and int((amap["run"] as Dictionary).get("frames", 0)) == 6 and int((amap["run"] as Dictionary).get("fps", 0)) == 12, "ahe run=6帧/12fps")
	_check(str(ahe.get("source", "")).find("rigged") >= 0 and str(ahe.get("motion_mode", "")) == "rigged_skeletal_clips", "ahe 来源如实记录真骨骼路线", "%s / %s" % [str(ahe.get("source", "")), str(ahe.get("motion_mode", ""))])
	_check(bool(ahe.get("rig_ready", false)), "ahe rig_ready=true")
	var has: Dictionary = ahe.get("has", {}) if ahe.get("has") is Dictionary else {}
	_check(bool(has.get("manifest", false)) and bool(has.get("frames_meta", false)) and bool(has.get("atlases", false)) and bool(has.get("sprite_frames", false)) and bool(has.get("preview_scene", false)), "ahe 产物齐全（manifest/frames_meta/图集/SpriteFrames/预览场景）", str(has.keys()))
	var val: Dictionary = ahe.get("validation", {}) if ahe.get("validation") is Dictionary else {}
	_check(bool(val.get("ok", false)) and (val.get("issues", []) as Array).is_empty(), "ahe validation.ok=true 且 0 issues")
	_check(FileAccess.file_exists(_abs(str(ahe.get("atlas_root", "")).path_join("down.png"))), "ahe atlas_root 下 down.png 存在", str(ahe.get("atlas_root", "")))

	# 动作行号必须与 frames_meta 实际 region y 对得上（idle=0, walk=1, run=2）
	var fmeta := _read_json("res://build/stage_studio/sprite_bake/ahe/frames_meta.json")
	var anims: Dictionary = fmeta.get("animations", {}) if fmeta.get("animations") is Dictionary else {}
	var cell_y := int((ahe.get("cell", [192, 288]) as Array)[1])
	var row_ok := true
	var row_detail: Array[String] = []
	for aid in ["idle", "walk", "run"]:
		var expected := -1
		for key in anims.keys():
			var anim: Dictionary = anims[key]
			if str(anim.get("action", "")) == aid and anim.get("regions") is Array and (anim.get("regions") as Array).size() > 0:
				var reg0: Array = (anim.get("regions") as Array)[0]
				expected = int(round(float(reg0[1]) / float(cell_y)))
				break
		var got := int((amap.get(aid, {}) as Dictionary).get("row", -99))
		row_detail.append("%s: got=%d expected=%d" % [aid, got, expected])
		if expected < 0 or got != expected:
			row_ok = false
	_check(row_ok, "ahe 动作行号与 frames_meta region y 完全一致", "; ".join(row_detail))

	var legacy := CsCharacterSummary.find_role(idx, "ahe", "legacy")
	_check(not legacy.is_empty() and str(legacy.get("source_kind", "")) == "legacy", "旧版 2D 模板 ahe 在 legacy_roles 中")
	_check(_arr_eq(legacy.get("cell", []), [64, 96]) and _arr_eq(legacy.get("anchor", []), [32, 90]) and int(legacy.get("foot_radius", 0)) == 9, "旧模板 ahe 单格=64×96 / 锚点(32,90) / 脚圈9", "%s %s foot=%s" % [str(legacy.get("cell", [])), str(legacy.get("anchor", [])), str(legacy.get("foot_radius", 0))])
	_check(int(legacy.get("action_count", 0)) >= 20 and int(legacy.get("total_frames", 0)) >= 50, "旧模板 ahe 动作>=20 且总帧合理", "actions=%s total=%s" % [str(legacy.get("action_count", 0)), str(legacy.get("total_frames", 0))])
	_check(bool(legacy.get("has_sheet", false)) and bool((legacy.get("validation", {}) as Dictionary).get("ok", false)), "旧模板 ahe 精灵表存在且校验通过")
	var stxt := CsCharacterSummary.summary_text(idx)
	_check(stxt.find("成品汇总") >= 0 and stxt.find("旧版 2D 模板") >= 0 and stxt.find("异常 0") >= 0, "summary_text 含成品/旧版统计", stxt)


# ── 2. 夹具：manifest-only / 缺图集 / 坏索引 / 缺模板 ──────────

func _test_fixtures() -> void:
	_log("=== 2. 汇总索引夹具（容错与降级） ===")
	var base := OUT.path_join("fixture")
	_rm_tree(_abs(base))
	var fb := base.path_join("build")
	var fa := base.path_join("assets")
	var ro := base.path_join("roles")
	var tp := base.path_join("templates")
	var idx_path := base.path_join("index.json")
	DirAccess.make_dir_recursive_absolute(_abs(fb.path_join("gamma")))
	DirAccess.make_dir_recursive_absolute(_abs(fa.path_join("delta")))
	DirAccess.make_dir_recursive_absolute(_abs(fb.path_join("orphan")))
	DirAccess.make_dir_recursive_absolute(_abs(ro))
	DirAccess.make_dir_recursive_absolute(_abs(tp))

	# gamma：只有 manifest.json（无 frames_meta），产物在 build；用于验证 manifest-only 降级
	_write_text(fb.path_join("gamma/manifest.json"), JSON.stringify({
		"role_name": "测试伽马", "cell": [256, 384], "directions": ["down", "left", "right", "up"],
		"source": "static", "motion_mode": "procedural_bob", "style": "painted",
		"actions": {"idle": {"frames": 3, "fps": 6, "label": "待机", "loop": true}},
		"anchor": [128, 360], "date": "2026-01-02T03:04:05",
		"atlas_layout": "图集：行=动作（idle），列=帧",
	}, "  "))
	for d in ["down", "left", "right", "up"]:
		_write_text(fb.path_join("gamma/%s.png" % d), "png")
	_write_text(fb.path_join("gamma/gamma.tres"), "tres")
	_write_text(fb.path_join("gamma/gamma_preview.tscn"), "scene")
	_write_text(fb.path_join("gamma/walk_preview.png"), "png")

	# delta：有 manifest + frames_meta，但 asset 目录只有 down.png（缺 left），无 tres/preview
	_write_text(fb.path_join("delta/manifest.json"), JSON.stringify({
		"role_name": "测试德尔塔", "cell": [384, 576], "directions": ["down", "left"],
		"source": "rigged_glb", "motion_mode": "rigged_skeletal_clips",
		"actions": {
			"idle": {"frames": 2, "fps": 6, "label": "待机"},
			"walk": {"frames": 4, "fps": 8, "label": "行走"},
			"run": {"frames": 4, "fps": 12, "label": "小跑"},
		},
		"anchor": [192, 540], "date": "2026-01-03T00:00:00",
	}, "  "))
	_write_text(fb.path_join("delta/frames_meta.json"), JSON.stringify({
		"animations": {
			"idle_down": {"action": "idle", "direction": "down", "frames": 2, "fps": 6, "loop": true,
				"regions": [[0, 0, 384, 576], [384, 0, 384, 576]]},
			"walk_down": {"action": "walk", "direction": "down", "frames": 4, "fps": 8, "loop": true,
				"regions": [[0, 576, 384, 576], [384, 576, 384, 576], [768, 576, 384, 576], [1152, 576, 384, 576]]},
			"run_down": {"action": "run", "direction": "down", "frames": 4, "fps": 12, "loop": true,
				"regions": [[0, 1152, 384, 576], [384, 1152, 384, 576], [768, 1152, 384, 576], [1152, 1152, 384, 576]]},
		},
	}, "  "))
	_write_text(fa.path_join("delta/down.png"), "png")

	# 缺模板的旧角色
	_write_text(ro.path_join("ghost_role.json"), JSON.stringify({"id": "ghost_role", "name": "幽灵角色", "template": "no_such_template"}, "  "))

	var fopts := {"build_root": fb, "asset_root": fa, "legacy_roles_root": ro, "legacy_templates_root": tp, "index_path": idx_path}
	var fidx := CsCharacterSummary.rebuild(fopts)
	var fcounts: Dictionary = fidx.get("counts", {})
	_check(int(fcounts.get("baked", 0)) == 2 and int(fcounts.get("baked_ok", 0)) == 1 and int(fcounts.get("baked_issue", 0)) == 1, "夹具：orphan 被跳过，2 成品（1 正常/1 异常）", str(fcounts))
	_check(int(fcounts.get("legacy", 0)) == 1 and int(fcounts.get("legacy_ok", 0)) == 0 and int(fcounts.get("legacy_issue", 0)) == 1, "夹具：缺模板旧角色计入 legacy_issue", str(fcounts))
	var gamma := CsCharacterSummary.find_role(fidx, "gamma", "baked")
	var gval: Dictionary = gamma.get("validation", {}) if gamma.get("validation") is Dictionary else {}
	_check(_arr_eq(gamma.get("cell", []), [256, 384]) and _arr_eq(gamma.get("anchor", []), [128, 360]), "manifest-only 夹具保留 256×384 与锚点")
	_check(bool(gval.get("ok", false)) and str(gamma.get("atlas_root", "")) == fb.path_join("gamma"), "manifest-only 成品校验通过且 atlas_root=build 目录")
	_check(not bool((gamma.get("has", {}) as Dictionary).get("frames_meta", true)), "manifest-only 成品如实标记 frames_meta=false")
	var delta := CsCharacterSummary.find_role(fidx, "delta", "baked")
	var dval: Dictionary = delta.get("validation", {}) if delta.get("validation") is Dictionary else {}
	var d_issues: Array = dval.get("issues", []) if dval.get("issues") is Array else []
	var d_warns: Array = dval.get("warnings", []) if dval.get("warnings") is Array else []
	_check(not bool(dval.get("ok", true)) and _has_text(d_issues, "缺少部分方向图集：left"), "缺部分图集夹具 validation.ok=false 且指出 left", str(d_issues))
	_check(_has_text(d_warns, "SpriteFrames") and _has_text(d_warns, "预览场景"), "缺 tres/预览场景记为 warnings（不静默）", str(d_warns))
	_check(str(delta.get("atlas_root", "")) == fa.path_join("delta"), "仅 asset 目录有图集时 atlas_root 回退到 asset_dir", str(delta.get("atlas_root", "")))
	var dacts: Array = delta.get("actions", []) if delta.get("actions") is Array else []
	var drows := {}
	for a in dacts:
		drows[str((a as Dictionary).get("id", ""))] = int((a as Dictionary).get("row", -1))
	_check(int(drows.get("idle", -1)) == 0 and int(drows.get("walk", -1)) == 1 and int(drows.get("run", -1)) == 2, "frames_meta 夹具动作行号 idle=0/walk=1/run=2", str(drows))
	var ghost := CsCharacterSummary.find_role(fidx, "ghost_role", "legacy")
	var gv: Dictionary = ghost.get("validation", {}) if ghost.get("validation") is Dictionary else {}
	var gissues: Array = gv.get("issues", []) if gv.get("issues") is Array else []
	_check(not bool(gv.get("ok", true)) and _has_text(gissues, "模板文件缺失：no_such_template.json"), "缺模板旧角色 validation 明确指出模板缺失", str(gissues))

	# 落盘与坏索引重建
	var fidx2 := CsCharacterSummary.load_index(idx_path)
	_check(not fidx2.is_empty() and int((fidx2.get("counts", {}) as Dictionary).get("baked", 0)) == 2, "夹具 index.json 写盘并可读回")
	_write_text(idx_path, "{ broken json !!!")
	_check(CsCharacterSummary.load_index(idx_path).is_empty(), "坏 index.json 被 load_index 拒绝（返回空）")
	var rebuilt := CsCharacterSummary.load_or_build(fopts)
	_check(int(rebuilt.get("counts", {}).get("baked", 0)) == 2 and not CsCharacterSummary.load_index(idx_path).is_empty(), "坏 index.json 时 load_or_build 自动扫描重建并重写")
	_rm_tree(_abs(base))


# ── 3. 角色工坊 UI + 建模·烘焙面板 ────────────────────────────

func _test_ui_and_bake() -> void:
	_log("=== 3. 角色工坊成品汇总 UI + 建模·烘焙折叠/新尺寸 ===")
	var wr: Control = RootScript.new()
	wr.set("plugin_dir", "res://addons/character_studio")
	root.add_child(wr)
	wr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _frames(10)
	_check(int(wr.get("_active_tab")) == 0, "主壳默认在角色工坊页")
	var lp = wr.get("legacy_panel")
	_check(lp != null, "角色工坊 StudioPanel 已挂载")
	if lp == null:
		return
	var sidx: Dictionary = lp.call("get_summary_index")
	_check(not sidx.is_empty() and int((sidx.get("counts", {}) as Dictionary).get("baked", 0)) >= 2, "角色工坊读取到成品汇总索引")
	var texts: Array = lp.call("get_tree_texts")
	_check(_has_text(texts, "▣ 成品汇总（"), "左栏目录有『成品汇总』文件夹", str(texts))
	_check(_has_text(texts, "▣ 旧版 2D 模板（"), "左栏目录有『旧版 2D 模板』文件夹", str(texts))
	_check(_has_text(texts, "阿禾 · 3D烘焙 · 192×288"), "左栏列出烘焙成品『阿禾 · 3D烘焙 · 192×288』", str(texts))
	_check(_has_text(texts, "阿禾 · 64×96"), "左栏列出旧模板『阿禾 · 64×96』", str(texts))

	# 3.1 烘焙成品：动态画布 + 动作/方向切换 + 缩放 + 报告
	var ok_sel: bool = lp.call("select_entry", "baked", "ahe")
	await _frames(5)
	_check(ok_sel, "select_entry(baked,ahe) 成功")
	var spec: Dictionary = lp.call("get_view_spec")
	_check(str(spec.get("kind", "")) == "baked" and str(spec.get("id", "")) == "ahe", "当前条目为烘焙成品 ahe")
	_check(_arr_eq(spec.get("cell", []), [192, 288]) and _arr_eq(spec.get("anchor", []), [96, 270]), "烘焙成品画布动态切换为 192×288 / 锚点(96,270)", str(spec.get("cell", [])))
	_check((spec.get("actions", []) as Array).size() == 3 and _arr_eq(spec.get("directions", []), ["down", "left", "right", "up"]), "烘焙成品动作 3 个、方向 4 个")
	_check(bool(spec.get("sheet_loaded", false)), "烘焙成品图集已载入", str(spec.get("sheet_path", "")))
	var sb: Control = lp.get("_stage_box") as Control
	var box := sb.size if sb != null else Vector2(500, 500)
	var ps: Array = spec.get("preview_size", [0, 0])
	var sc := float(spec.get("scale", 0.0))
	_check(sc > 0.2 and sc <= 4.0, "烘焙成品适配缩放位于 (0.2, 4.0]", "scale=%.3f box=%.0fx%.0f preview=%.1fx%.1f" % [sc, box.x, box.y, float(ps[0]), float(ps[1])])
	_check(float(ps[0]) <= box.x + 1.0 and float(ps[1]) <= box.y + 1.0, "烘焙成品预览完整落在画布内（不再溢出裁剪）", "preview=%.1fx%.1f box=%.0fx%.0f" % [float(ps[0]), float(ps[1]), box.x, box.y])
	_check(absf(float(ps[0]) - 192.0 * sc) <= 1.0 and absf(float(ps[1]) - 288.0 * sc) <= 1.0, "预览尺寸 = 单格 192×288 × 当前缩放")
	_check(bool(spec.get("fit_mode", false)), "默认处于「适应窗口」模式")
	var atlas: AtlasTexture = lp.get("_atlas") as AtlasTexture
	_check(atlas != null and atlas.region.size == Vector2(192, 288), "AtlasTexture 单格区域 = 192×288", str(atlas.region) if atlas != null else "null")
	_check(atlas != null and atlas.region.position == Vector2(0, 0), "idle 首帧 region=(0,0)")
	# 切到第 2 个动作（按行序应为 walk，row=1 → region.y=288）
	var acts_now: Array = lp.get("_actions") as Array
	var act1: Dictionary = acts_now[1] if acts_now.size() > 1 else {}
	_check(str(act1.get("id", "")) == "walk" and int(act1.get("row", -1)) == 1, "第 2 个动作是 walk 且 row=1", str(act1))
	lp.call("_on_action_selected", 1)
	await _frames(2)
	_check(lp.get("_atlas") != null and (lp.get("_atlas") as AtlasTexture).region.position == Vector2(0, 288), "切换 walk 后 region=(0,288)（行号驱动，不错行）", str((lp.get("_atlas") as AtlasTexture).region.position))
	var flabel: Label = lp.get("_frame_label") as Label
	_check(flabel != null and flabel.text.find("行走") >= 0 and flabel.text.find("1/6") >= 0, "帧标签显示『行走 · 1/6 帧』", flabel.text if flabel != null else "null")
	# 切方向 left
	var dir_opt: OptionButton = lp.get("_dir_opt") as OptionButton
	_check(dir_opt != null and dir_opt.item_count == 4 and dir_opt.get_item_text(0) == "down", "方向下拉按成品方向重建（4 项，首项 down）")
	lp.call("_on_dir_selected", 1)
	await _frames(3)
	_check(str(lp.call("get_view_spec").get("sheet_path", "")).ends_with("/left.png") and bool(lp.call("get_view_spec").get("sheet_loaded", false)), "切换方向 left 载入 left.png")
	lp.call("_on_dir_selected", 0)
	await _frames(2)
	var rep := _report_text(lp)
	_check(rep.find("3D 烘焙成品") >= 0 and rep.find("画布　192×288") >= 0 and rep.find("校验通过") >= 0, "右栏摘要显示来源/画布/校验通过", rep.replace("\n", " | ").substr(0, 220))
	_check(rep.find("SpriteFrames ✓") >= 0 and rep.find("预览场景 ✓") >= 0, "右栏摘要显示 SpriteFrames/预览场景齐全")
	# 缩放：100% / 放大 / 缩小 / 适应
	lp.call("_on_zoom_100")
	var s100: Dictionary = lp.call("get_view_spec")
	_check(absf(float(s100.get("scale", 0.0)) - 1.0) <= 0.001 and (s100.get("preview_size", []) as Array)[0] == 192.0 and not bool(s100.get("fit_mode", true)), "点 100% 后按 192×288 原尺寸显示", str(s100.get("preview_size", [])))
	lp.call("_on_zoom_in")
	_check(absf(float(lp.call("get_view_spec").get("scale", 0.0)) - 1.25) <= 0.001, "放大一档 = 125%")
	lp.call("_on_zoom_out")
	_check(absf(float(lp.call("get_view_spec").get("scale", 0.0)) - 1.0) <= 0.001, "缩小一档回到 100%")
	lp.call("_on_fit_pressed")
	_check(bool(lp.call("get_view_spec").get("fit_mode", false)), "点『适应窗口』回到 fit 模式")
	lp.call("_on_action_selected", 0)
	await _frames(3)
	await _save_root("ui_role_summary_baked.png")

	# 3.2 旧版 2D 模板：64×96 + 4× 保留，旧校验与 rig-gen 命令保留
	var ok_leg: bool = lp.call("select_entry", "legacy", "ahe")
	await _frames(5)
	_check(ok_leg, "select_entry(legacy,ahe) 成功")
	var lspec: Dictionary = lp.call("get_view_spec")
	_check(str(lspec.get("kind", "")) == "legacy" and str(lspec.get("id", "")) == "ahe", "当前条目为旧版 2D 模板 ahe")
	_check(_arr_eq(lspec.get("cell", []), [64, 96]) and _arr_eq(lspec.get("anchor", []), [32, 90]), "旧模板画布仍为 64×96 / 锚点(32,90)", str(lspec.get("cell", [])))
	_check((lspec.get("actions", []) as Array).size() >= 20, "旧模板动作树 >=20 项", str((lspec.get("actions", []) as Array).size()))
	_check(bool(lspec.get("sheet_loaded", false)), "旧模板精灵表已载入")
	_check(absf(float(lspec.get("scale", 0.0)) - 4.0) <= 0.01, "旧模板保持 4× 预览缩放", "scale=%.3f preview=%s" % [float(lspec.get("scale", 0.0)), str(lspec.get("preview_size", []))])
	_check(_arr_eq(lspec.get("preview_size", []), [256.0, 384.0]), "旧模板预览尺寸仍为 256×384", str(lspec.get("preview_size", [])))
	_check(absf(float(spec.get("scale", 4.0)) - float(lspec.get("scale", 4.0))) > 0.05, "烘焙成品与旧模板确实使用不同动态缩放（不再写死 4×）", "baked=%.3f legacy=%.3f" % [float(spec.get("scale", 0.0)), float(lspec.get("scale", 0.0))])
	var lrep := _report_text(lp)
	_check(lrep.find("旧版 2D 模板") >= 0 and lrep.find("校验通过") >= 0 and lrep.find("模板　human_std") >= 0, "旧模板右栏保留模板与旧校验报告", lrep.replace("\n", " | ").substr(0, 200))
	var cmd_btn: Button = lp.get("_cmd_btn") as Button
	_check(cmd_btn != null and not cmd_btn.disabled and cmd_btn.text.find("rig-gen") >= 0, "旧模板仍可复制 rig-gen 命令")
	var goto_btn: Button = lp.get("_goto_bake_btn") as Button
	_check(goto_btn != null and goto_btn.text.find("去建模·烘焙") >= 0, "存在『去建模·烘焙继续制作』按钮")
	await _save_root("ui_role_summary_legacy.png")

	# 3.3 跳转：角色工坊 → 建模·烘焙（选中对应角色）
	goto_btn.pressed.emit()
	await _frames(8)
	_check(int(wr.get("_active_tab")) == 3, "点『去建模·烘焙继续制作』后主壳切到建模·烘焙页", "tab=%s" % str(wr.get("_active_tab")))
	var cp = wr.get("sculta_panel")
	_check(cp != null, "Sculta/烘焙面板已挂载")
	if cp == null:
		wr.queue_free()
		return
	_check(int(cp.get("_subtab")) == 1, "跳转落在 3D→2D 烘焙子页")
	_check(str(cp.call("_selected_role")) == "ahe", "跳转后已选中 ahe", str(cp.call("_selected_role")))

	# 3.4 烘焙页：默认折叠，控件/功能一个没少
	await _frames(4)
	var adv_box: VBoxContainer = cp.get("_bake_advanced_box") as VBoxContainer
	var more_box: VBoxContainer = cp.get("_bake_more_box") as VBoxContainer
	var adv_btn: Button = cp.get("_bake_advanced_btn") as Button
	var more_btn: Button = cp.get("_bake_more_btn") as Button
	_check(adv_box != null and more_box != null and adv_btn != null and more_btn != null, "高级参数/批量历史折叠容器与按钮存在")
	_check(adv_box != null and not adv_box.visible and more_box != null and not more_box.visible, "高级参数与批量历史默认收起")
	var kept_controls := ["_bake_margin_spin", "_bake_ss_spin", "_bake_pitch_spin", "_bake_light_yaw_spin", "_bake_light_pitch_spin",
		"_bake_use_rig_chk", "_bake_autofit_chk", "_bake_history_label", "_btn_queue_start", "_btn_queue_preset", "_btn_queue_add",
		"_q_chk_rig", "_q_chk_bake", "_q_chk_models", "_bake_note", "_btn_bake_revert", "_btn_rig", "_btn_bake", "_btn_open_dir", "_btn_bonedry"]
	var missing: Array[String] = []
	for k in kept_controls:
		if cp.get(k) == null:
			missing.append(k)
	_check(missing.is_empty(), "v2.1/v2.2 烘焙/真骨骼/队列/历史/回退控件全部保留（含折叠内）", "missing=" + str(missing))
	var checks: Dictionary = cp.get("_action_checks") as Dictionary
	var bframes: Dictionary = cp.get("_bake_frames") as Dictionary
	var bfps: Dictionary = cp.get("_bake_fps") as Dictionary
	_check(checks.size() == 8 and checks.has("idle") and checks.has("walk") and checks.has("run") and checks.has("cane") and checks.has("injured_walk"), "逐动作勾选/帧数/fps 控件保留（v3.0 增补 5 个同名动作，共 8 个）")
	_check(bool(checks["idle"].button_pressed) and bool(checks["walk"].button_pressed) and bool(checks["run"].button_pressed) and not bool(checks["cane"].button_pressed) and not bool(checks["raise"].button_pressed), "默认只勾 idle/walk/run，扩展 5 动作默认关（旧图集预估/耗时不变）")
	_check(int((bframes["walk"] as SpinBox).value) == 6 and int((bfps["walk"] as SpinBox).value) == 8, "walk 默认 6 帧/8fps 未被折叠改动")
	await _save_root("ui_bake_common_collapsed.png")

	# 3.5 单格尺寸：预设 / 自定义 / 图集预估
	var cell_opt: OptionButton = cp.get("_bake_cell_opt") as OptionButton
	_check(cell_opt != null and cell_opt.item_count == 6, "单格下拉共 6 项（5 预设 + 自定义）", "count=%d" % (cell_opt.item_count if cell_opt != null else -1))
	var labels: Array[String] = []
	if cell_opt != null:
		for i in range(cell_opt.item_count):
			labels.append(cell_opt.get_item_text(i))
	_check(_has_text(labels, "384×576") and _has_text(labels, "512×768") and _has_text(labels, "自定义"), "下拉含 384×576 / 512×768 / 自定义", str(labels))
	var opts0: Dictionary = cp.call("_collect_bake_options")
	_check(str(opts0.get("cell", "")) == "standard" and int(opts0.get("directions", 0)) == 4 and str(opts0.get("style", "")) == "painted" and bool(opts0.get("use_rigged", false)), "默认烘焙选项未变：standard / 4向 / 厚涂 / 真骨骼开", str(opts0.get("cell", "")))
	var hint: Label = cp.get("_bake_cell_hint") as Label
	_check(hint != null and hint.text.find("1152×864") >= 0 and hint.text.find("上限 8192") >= 0 and hint.text.find("4 向共 4 张") >= 0, "默认图集预估 1152×864 与上限提示正确", hint.text if hint != null else "null")
	cell_opt.select(3)
	cp.call("_on_bake_cell_changed")
	var opts_xl: Dictionary = cp.call("_collect_bake_options")
	_check(str(opts_xl.get("cell", "")) == "xl" and cp.call("_selected_cell_size") == Vector2i(384, 576), "选『超大』→ cell=xl / 384×576", "%s %s" % [str(opts_xl.get("cell", "")), str(cp.call("_selected_cell_size"))])
	_check(hint.text.find("2304×1728") >= 0, "384×576 图集预估 2304×1728", hint.text)
	cell_opt.select(4)
	cp.call("_on_bake_cell_changed")
	_check(str(cp.call("_collect_bake_options").get("cell", "")) == "xxl" and cp.call("_selected_cell_size") == Vector2i(512, 768), "选『特大』→ cell=xxl / 512×768")
	_check(hint.text.find("3072×2304") >= 0, "512×768 图集预估 3072×2304", hint.text)
	cell_opt.select(5)
	cp.call("_on_bake_cell_changed")
	var custom_row: HBoxContainer = cp.get("_bake_custom_row") as HBoxContainer
	_check(custom_row != null and custom_row.visible, "选『自定义』显示宽高输入行")
	var wspin: SpinBox = cp.get("_bake_custom_w_spin") as SpinBox
	var hspin: SpinBox = cp.get("_bake_custom_h_spin") as SpinBox
	wspin.value = 320
	hspin.value = 480
	var opts_c: Dictionary = cp.call("_collect_bake_options")
	_check(opts_c.get("cell", null) is Vector2i and opts_c.get("cell", Vector2i.ZERO) == Vector2i(320, 480), "自定义 320×480 返回 Vector2i(320,480)", str(opts_c.get("cell", null)))
	_check(cp.call("_selected_cell_size") == Vector2i(320, 480) and hint.text.find("1920×1440") >= 0, "自定义 320×480 图集预估 1920×1440", hint.text)
	cell_opt.select(1)
	cp.call("_on_bake_cell_changed")
	_check(str(cp.call("_collect_bake_options").get("cell", "")) == "standard" and not custom_row.visible, "切回标准后自定义输入行隐藏")
	await _frames(3)

	# 3.6 展开高级参数 + 批量历史（截图证据）
	adv_btn.button_pressed = true
	cp.call("_on_bake_advanced_toggled", true)
	await _frames(4)
	_check(adv_box != null and adv_box.visible, "点『高级参数』后展开")
	var ms: SpinBox = cp.get("_bake_margin_spin") as SpinBox
	var ss: SpinBox = cp.get("_bake_ss_spin") as SpinBox
	var pitch: SpinBox = cp.get("_bake_pitch_spin") as SpinBox
	_check(ms != null and absf(ms.value - 0.10) < 0.001 and ss != null and int(ss.value) == 3 and pitch != null and absf(pitch.value - 3.0) < 0.001, "高级参数默认值未变（边距0.10/超采样3/俯角3°）")
	await _save_root("ui_bake_advanced_expanded.png")
	more_btn.button_pressed = true
	cp.call("_on_bake_more_toggled", true)
	await _frames(4)
	_check(more_box != null and more_box.visible, "点『批量队列/运行说明/烘焙历史』后展开")
	var hist: Label = cp.get("_bake_history_label") as Label
	_check(hist != null and hist.text.find("烘焙历史（ahe") >= 0 and hist.text.find("rigged_skeletal_clips") >= 0, "展开后旧烘焙历史文本仍在", hist.text.substr(0, 80) if hist != null else "null")
	await _save_root("ui_bake_more_expanded.png")

	# 3.7 图集超 8192 拒绝（不跑渲染、不改产物）
	cell_opt.select(5)
	cp.call("_on_bake_cell_changed")
	wspin.value = 512
	hspin.value = 768
	for aid2 in ["idle", "walk", "run"]:
		(bframes[aid2] as SpinBox).value = 24
	await _frames(2)
	var est: Dictionary = cp.call("_estimate_bake_atlas")
	_check(bool(est.get("over_limit", false)) and int(est.get("width", 0)) == 12288, "自定义 512×768 + 24 帧 → 预估宽 12288 超限", str(est))
	_check(hint.text.find("超限") >= 0, "图集预估行红字提示超限", hint.text)
	var res_over: Dictionary = await cp.call("run_bake")
	_check(not bool(res_over.get("ok", true)) and str(res_over.get("error", "")).find("over limit") >= 0, "超限时 run_bake 直接拒绝（未进入渲染）", str(res_over.get("error", "")))
	var bres: Label = cp.get("_bake_result") as Label
	_check(bres != null and bres.text.find("超过上限 8192") >= 0 and bres.text.find("已拒绝烘焙") >= 0, "拒绝信息写进界面结果栏", bres.text if bres != null else "null")
	# 还原
	cell_opt.select(1)
	cp.call("_on_bake_cell_changed")
	for pair in [["idle", 4, 6], ["walk", 6, 8], ["run", 6, 12]]:
		(bframes[pair[0]] as SpinBox).value = pair[1]
		(bfps[pair[0]] as SpinBox).value = pair[2]
	await _frames(2)
	_check(not bool((cp.call("_estimate_bake_atlas") as Dictionary).get("over_limit", true)), "还原默认后预估不再超限")

	# 3.8 Baker resolve_config：新预设/自定义/clamp/preset 名
	var baker: Object = BakerScript.new()
	var c_xl: Dictionary = baker.call("resolve_config", {"cell": "xl"})
	var c_xxl: Dictionary = baker.call("resolve_config", {"cell": "xxl"})
	var c_custom: Dictionary = baker.call("resolve_config", {"cell": Vector2i(320, 480)})
	var c_small: Dictionary = baker.call("resolve_config", {"cell": Vector2i(1, 9999)})
	_check(c_xl.get("cell_vec") == Vector2i(384, 576) and str(c_xl.get("cell_preset", "")) == "xl", "Baker 解析 xl = 384×576 / preset=xl")
	_check(c_xxl.get("cell_vec") == Vector2i(512, 768) and str(c_xxl.get("cell_preset", "")) == "xxl", "Baker 解析 xxl = 512×768 / preset=xxl")
	_check(c_custom.get("cell_vec") == Vector2i(320, 480) and str(c_custom.get("cell_preset", "")) == "custom", "Baker 自定义 Vector2i(320,480) → preset=custom", "%s / %s" % [str(c_custom.get("cell_vec")), str(c_custom.get("cell_preset"))])
	_check(c_small.get("cell_vec") == Vector2i(64, 768), "Baker 自定义越界 clamp 到 64–512 × 64–768", str(c_small.get("cell_vec")))
	if baker is Node:
		(baker as Node).free()

	# 收尾：回角色工坊刷新汇总，确认两个页面都能看到一致结果
	wr.call("show_tab", 0)
	await _frames(6)
	var idx_final: Dictionary = lp.call("get_summary_index")
	_check(int((idx_final.get("counts", {}) as Dictionary).get("baked_ok", 0)) >= 2, "切回角色工坊后成品汇总仍完整（烘焙页测试未破坏产物）", str(idx_final.get("counts", {})))
	wr.queue_free()
	await _frames(3)