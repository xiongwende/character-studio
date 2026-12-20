extends SceneTree
## CharacterStudio v2.2 · 新功能实窗验收测试（WP1–WP9 可复跑证据）
## 用法（窗口模式，不要 --headless）：
##   godot --path <工程根> --resolution 1280x720 --script res://addons/character_studio/tests/v22_feature_test.gd
## 覆盖：core 基础（工具定位/回归结构/进程执行）、批量队列（4 模板 + 2 角色绑定 + 2 角色烘焙 + 1 失败隔离）、
##       队列取消语义、资产历史回退（模型槽 + 烘焙）、舞台模块库（显隐/物理/缺件/PNG/tscn 导出）、v2.2 UI 实窗截图。
## 产物：build/stage_studio/v22_test/、build/stage_studio/jobs/、v22_feature_report.txt

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const Bridge := preload("res://addons/character_studio/sculta/sculta_bridge.gd")
const BakerScript := preload("res://addons/character_studio/bake3d/sprite_baker.gd")
const StageWorldScript := preload("res://addons/character_studio/stage/stage_world.gd")
const ModuleLib := preload("res://addons/character_studio/stage/module_library.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CsManifestIO := preload("res://addons/character_studio/core/manifest_io.gd")
const CsProcessRunner := preload("res://addons/character_studio/core/process_runner.gd")
const CsToolLocator := preload("res://addons/character_studio/core/tool_locator.gd")
const CsModelHistory := preload("res://addons/character_studio/core/model_history.gd")
const CsJobQueue := preload("res://addons/character_studio/core/job_queue.gd")
const RoleRigBridge := preload("res://addons/character_studio/rig3d/role_rig_bridge.gd")

const OUT := "res://build/stage_studio/v22_test"
const REPORT := "res://build/stage_studio/v22_feature_report.txt"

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
	print("[v22_test] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _abs(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path)


func _shake_test_dir() -> void:
	var d := _abs(OUT)
	DirAccess.make_dir_recursive_absolute(d)


func _run() -> void:
	_t0 = Time.get_ticks_msec()
	_shake_test_dir()
	await _test_core()
	await _test_queue_batch()
	await _test_queue_cancel()
	await _test_history()
	await _test_bake_revert()
	await _test_stage_direct()
	await _test_ui_and_exports()
	_finish()


func _finish() -> void:
	var dt := (Time.get_ticks_msec() - _t0) / 1000.0
	var tail := "\n=== SUMMARY v2.2 feature test: PASS=%d FAIL=%d elapsed=%.1fs ===\n" % [_pass, _fail, dt]
	_lines.append(tail.strip_edges())
	var f := FileAccess.open(_abs(REPORT), FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)


# ── 1. core 基础 ────────────────────────────────────────────────

func _test_core() -> void:
	_log("=== 1. core 规范化与工具自检 ===")
	_check(CsPaths.plugin_version() == "2.8.2", "plugin.cfg 为唯一版本源（读到 2.8.2）", "version=" + CsPaths.plugin_version())
	var cfg_txt := FileAccess.get_file_as_string(_abs("res://addons/character_studio/plugin.cfg"))
	_check(cfg_txt.find("version=\"2.8.2\"") >= 0, "plugin.cfg version=2.8.2")

	# 原子写 / JSON 读写
	var ap := OUT.path_join("atomic_test.txt")
	var w := CsManifestIO.atomic_write_text(ap, "hello-v22\n")
	_check(bool(w.get("ok", false)) and FileAccess.get_file_as_string(_abs(ap)) == "hello-v22\n", "atomic_write_text 写入并可读")
	var jp := OUT.path_join("json_test.json")
	CsManifestIO.write_json(jp, {"a": 1, "b": [1, 2, 3]})
	var jr: Variant = CsManifestIO.read_json(jp)
	_check(typeof(jr) == TYPE_DICTIONARY and int((jr as Dictionary).get("a", 0)) == 1, "write_json/read_json 往返")
	_check(not FileAccess.file_exists(_abs(ap + ".tmp")), "原子写不残留 .tmp")

	# 进程执行器（同步 + 后台线程）
	var node_exe := CsToolLocator.find_node_executable()
	_check(node_exe != "", "定位 node.exe", node_exe)
	var sr := CsProcessRunner.run_sync(node_exe, ["--version"])
	_check(bool(sr.get("ok", false)) and str(sr.get("log", "")).contains("v"), "进程同步执行 node --version", str(sr.get("log", "")).strip_edges())
	var h := CsProcessRunner.start_async(node_exe, ["--version"])
	var waited := 0
	while not h.is_done() and waited < 600:
		await process_frame
		waited += 1
	var ar := h.finish()
	_check(bool(ar.get("ok", false)), "进程后台线程执行并回收", "elapsed_ms=%d" % int(ar.get("elapsed_ms", 0)))

	# 工具定位 / 版本 / sha256 / 许可
	var items: Array = CsToolLocator.inspect()
	_check(items.size() == 4, "工具自检返回 4 项", "count=%d" % items.size())
	var by_id := {}
	for it in items:
		by_id[str((it as Dictionary).get("id", ""))] = it
	for id in ["node", "sculta", "hullyeah", "bonedry"]:
		_check(by_id.has(id) and bool((by_id[id] as Dictionary).get("exists", false)), "工具存在：%s" % id, str((by_id.get(id, {}) as Dictionary).get("path", "")))
	_check(str((by_id.get("sculta", {}) as Dictionary).get("version", "")) == "0.4.7", "Sculta 版本 0.4.7")
	_check(str((by_id.get("hullyeah", {}) as Dictionary).get("version", "")) .contains("0.4.0"), "Hullyeah 版本 0.4.0", str((by_id.get("hullyeah", {}) as Dictionary).get("version", "")))
	_check(str((by_id.get("bonedry", {}) as Dictionary).get("version", "")) .contains("0.2.0"), "BoneDry 版本 0.2.0", str((by_id.get("bonedry", {}) as Dictionary).get("version", "")))
	for id2 in ["sculta", "hullyeah", "bonedry"]:
		_check(bool((by_id.get(id2, {}) as Dictionary).get("sha_match", false)), "%s sha256 与基线一致" % id2, str((by_id.get(id2, {}) as Dictionary).get("sha256", "")).substr(0, 16))
		_check(bool((by_id.get(id2, {}) as Dictionary).get("version_match", false)), "%s 版本与基线一致" % id2)
	_check(bool((by_id.get("sculta", {}) as Dictionary).get("license_exists", false)), "Sculta LICENSE 文本存在")
	_check(bool((by_id.get("hullyeah", {}) as Dictionary).get("license_exists", false)), "Hullyeah LICENSE 文本存在")
	_check(bool((by_id.get("bonedry", {}) as Dictionary).get("license_exists", false)), "BoneDry README/MIT 标注存在（独立 LICENSE 文本本地未附，已注明）")
	var diag := CsToolLocator.diagnosis_text()
	_check(CsToolLocator.all_ok(), "工具自检全部 OK")
	_check(diag.find("sha=与基线一致") >= 0 and diag.find("工具自检") >= 0, "诊断文本包含基线与结果", "lines=%d" % diag.split("\n").size())
	var notices_ok := FileAccess.file_exists(_abs("res://addons/character_studio/THIRD_PARTY_NOTICES.md"))
	_check(notices_ok, "THIRD_PARTY_NOTICES.md 存在")
	if notices_ok:
		var nt := FileAccess.get_file_as_string(_abs("res://addons/character_studio/THIRD_PARTY_NOTICES.md"))
		_check(nt.find("GPL-3.0") >= 0 and nt.find("BoneDry") >= 0 and nt.find("Pixel Renderer") >= 0 and nt.find("未复制其 shader") >= 0, "NOTICES 列明 Sculta GPL / BoneDry / Pixel Renderer 借鉴边界")

	# 8192 保护（快速失败，不渲染）
	var baker = BakerScript.new()
	root.add_child(baker)
	await process_frame
	var big: Dictionary = await baker.bake("ahe", OUT.path_join("bake_guard"), {"cell": Vector2i(512, 768), "directions": 4, "actions": ["walk"], "frames": {"walk": 24}})
	_check(not bool(big.get("ok", true)) and str(big.get("error", "")).find("8192") >= 0, "8192 上限保护生效", str(big.get("error", "")))
	baker.queue_free()
	await process_frame


# ── 2. 批量队列：失败隔离 + 全链路 ─────────────────────────────

func _test_queue_batch() -> void:
	_log("=== 2. 批量队列（4 模板 + 2 角色绑定 + 2 角色烘焙 + 失败隔离） ===")
	var q = CsJobQueue.new()
	q.name = "TestJobQueue"
	root.add_child(q)
	await process_frame
	# 先加一个有效轻量建模，再插一个坏任务（缺脚本），验证坏任务失败后后续继续
	for t in Bridge.TEMPLATES:
		var tid := str(t["id"])
		var script := Bridge.load_template(tid)
		if tid == "tea_stand":
			# 第一个任务先放 tea_stand，随后放坏任务（空脚本）验证失败隔离
			q.add_job("model", {"template_id": tid, "out_name": tid, "script_text": script, "process_mesh": true, "install": true, "render": true}, "建模+Hullyeah+安装 " + tid)
			q.add_job("model", {"template_id": "broken_tpl", "out_name": "broken_tpl", "script_text": "", "process_mesh": false, "install": false}, "故意坏任务（空脚本）")
		else:
			q.add_job("model", {"template_id": tid, "out_name": tid, "script_text": script, "process_mesh": true, "install": true, "render": true}, "建模+Hullyeah+安装 " + tid)
	for rid in ["ahe", "res_gu"]:
		q.add_job("rig", {"role_id": rid}, "真骨骼绑定 " + rid)
	var bake_opts := {"actions": ["idle", "walk", "run"], "cell": "standard", "directions": 4, "style": "painted",
		"frames": {"idle": 4, "walk": 6, "run": 6}, "fps": {"idle": 6, "walk": 8, "run": 12},
		"margin_pct": 0.10, "supersample": 3, "camera_pitch_deg": 3.0, "light_yaw_deg": 28.0, "light_pitch_deg": -38.0,
		"auto_fit": true, "use_rigged": true}
	for rid2 in ["ahe", "res_gu"]:
		q.add_job("bake", {"role_id": rid2, "options": bake_opts}, "烘焙 " + rid2)
	_check(q.jobs.size() == 9, "队列共 9 项（4 模板 + 1 坏 + 2 绑定 + 2 烘焙）", "total=%d" % q.jobs.size())
	# GDScript 的 lambda 按值捕获局部变量：必须用字典/数组这类引用类型回传结果
	var qstate := {"report": {}, "done": false}
	q.queue_finished.connect(func(r: Dictionary): qstate["report"] = r; qstate["done"] = true)
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_msec()
	var max_gap := 0
	var gaps: Array[int] = []
	q.start()
	while not bool(qstate["done"]):
		await process_frame
		var now := Time.get_ticks_msec()
		var gap := now - last
		last = now
		if gap > max_gap:
			max_gap = gap
		if gap > 400:
			var ci := q.get_current_index()
			var jl := str((q.jobs[ci] as Dictionary).get("label", "?")) if ci >= 0 and ci < q.jobs.size() else "(任务间隙)"
			_log("  主线程帧间隔 %d ms @ %s" % [gap, jl])
		gaps.append(gap)
	var done: bool = bool(qstate["done"])
	var report: Dictionary = qstate["report"]
	var total_ms := Time.get_ticks_msec() - t0
	_log("  队列总耗时 %.2fs ; 帧间隔最大 %d ms（采样 %d 帧）" % [total_ms / 1000.0, max_gap, gaps.size()])
	_check(done and not report.is_empty(), "队列结束并发出 queue_finished", "elapsed_ms=%d" % total_ms)
	_check(int(report.get("total", 0)) == 9, "报告 total=9", "total=%d" % int(report.get("total", 0)))
	_check(int(report.get("ok_count", 0)) == 8 and int(report.get("failed_count", 0)) == 1 and int(report.get("cancelled_count", 0)) == 0, "成功 8 / 失败 1 / 取消 0（坏任务被隔离）", "ok=%d fail=%d cancel=%d" % [int(report.get("ok_count", 0)), int(report.get("failed_count", 0)), int(report.get("cancelled_count", 0))])
	_check(bool(report.get("ok", true)) == false, "含失败项时报告 ok=false")
	var rp := str(report.get("report_path", ""))
	_check(rp != "" and FileAccess.file_exists(_abs(rp)), "队列报告已落盘", rp)
	var rj: Variant = CsManifestIO.read_json(rp)
	_check(typeof(rj) == TYPE_DICTIONARY and ((rj as Dictionary).get("jobs", []) as Array).size() == 9, "报告 JSON 可解析且含 9 条任务记录")
	_check(max_gap < 1500, "队列运行期间主线程无明显长卡顿（最大帧间隔 < 1500ms）", "max_gap=%dms" % max_gap)

	# 逐项结果校验
	var model_ok := 0
	var bad_found := false
	var rig_ok := 0
	var bake_ok := 0
	for i in range(q.jobs.size()):
		var job: Dictionary = q.jobs[i]
		var res: Dictionary = job.get("result", {})
		var st := str(job.get("status", ""))
		match str(job.get("kind", "")):
			"model":
				if str((job.get("params", {}) as Dictionary).get("template_id", "")) == "broken_tpl":
					bad_found = st == "failed" and str(res.get("code", "")) == "invalid_args"
				elif st == "done" and bool(res.get("ok", false)):
					model_ok += 1
					var col := str(res.get("collision", ""))
					var ready := str(res.get("ready_glb", ""))
					var dst := str(res.get("install_dst", ""))
					_check(col != "" and FileAccess.file_exists(_abs(col)), "队列建模 %d：碰撞壳存在 %s" % [i + 1, col.get_file()])
					_check(ready != "" and FileAccess.file_exists(_abs(ready)), "队列建模 %d：_ready.glb 存在" % (i + 1))
					_check(dst != "" and FileAccess.file_exists(_abs(dst)), "队列建模 %d：已安装舞台槽 %s" % [i + 1, dst.get_file()])
			"rig":
				if st == "done" and bool(res.get("ok", false)):
					rig_ok += 1
					var rg := str(res.get("rig_glb", ""))
					_check(FileAccess.file_exists(_abs(rg)), "队列绑定 %s：rigged.godot.glb 存在" % str((job.get("params", {}) as Dictionary).get("role_id", "")), rg)
			"bake":
				if st == "done" and bool(res.get("ok", false)):
					bake_ok += 1
					await _verify_bake_result(str((job.get("params", {}) as Dictionary).get("role_id", "")), res, "队列")
	_check(model_ok == 4, "4 个模板建模任务全部成功", "model_ok=%d" % model_ok)
	_check(bad_found, "坏任务失败且 code=invalid_args（失败隔离，后续照常）")
	_check(rig_ok == 2, "2 个角色真骨骼绑定成功", "rig_ok=%d" % rig_ok)
	_check(bake_ok == 2, "2 个角色真骨骼烘焙成功", "bake_ok=%d" % bake_ok)
	# 舞台模型历史（真实安装动作触发）
	var cmp_m := CsModelHistory.stage_compare("model_shop")
	_check(bool(cmp_m.get("can_revert", false)) and int(cmp_m.get("history_count", 0)) >= 2, "model_shop 安装前自动备份并可回退", "history=%d" % int(cmp_m.get("history_count", 0)))
	q.queue_free()
	await process_frame


func _verify_bake_result(role_id: String, res: Dictionary, tag: String) -> void:
	_log("  验证烘焙结果 %s / %s" % [tag, role_id])
	_check(str(res.get("motion_mode", "")) == "rigged_skeletal_clips", "%s %s motion_mode=rigged_skeletal_clips" % [tag, role_id], str(res.get("motion_mode", "")))
	var srcinfo: Dictionary = res.get("source", {}) if res.get("source", {}) is Dictionary else {}
	_check(str(srcinfo.get("source", "")) == "rigged_glb", "%s %s source=rigged_glb" % [tag, role_id], str(srcinfo.get("source", "")))
	var dir := str(res.get("dir", ""))
	var man_v: Variant = CsManifestIO.read_json(dir.path_join("manifest.json"))
	_check(typeof(man_v) == TYPE_DICTIONARY, "%s %s manifest.json 可解析" % [tag, role_id])
	if typeof(man_v) == TYPE_DICTIONARY:
		var man: Dictionary = man_v
		_check(str(man.get("motion_mode", "")) == "rigged_skeletal_clips" and str(man.get("source", "")) == "rigged_glb", "%s %s manifest 与画面路线一致" % [tag, role_id], "%s / %s" % [str(man.get("source", "")), str(man.get("motion_mode", ""))])
		_check(int(man.get("schema", 0)) == 2 and str(man.get("generator", "")).contains("CharacterStudio 2.8"), "%s %s manifest schema=2 generator=2.8" % [tag, role_id], str(man.get("generator", "")))
	# 旧规格产物尺寸
	_check(_img_size(dir.path_join("down.png")) == Vector2i(1152, 864), "%s %s down.png 1152×864（6列×3行）" % [tag, role_id], str(_img_size(dir.path_join("down.png"))))
	_check(_img_size(dir.path_join("still.png")) == Vector2i(576, 864), "%s %s still.png 576×864" % [tag, role_id])
	_check(_img_size(dir.path_join("frames/down/walk_0.png")) == Vector2i(192, 288), "%s %s 单帧 192×288" % [tag, role_id])
	# Godot 即用产物
	var sf_res := str(res.get("sprite_frames", ""))
	var sfv: Resource = ResourceLoader.load(sf_res) if sf_res != "" else null
	_check(sfv is SpriteFrames, "%s %s SpriteFrames .tres ResourceLoader.load 成功" % [tag, role_id], sf_res)
	if sfv is SpriteFrames:
		var sf := sfv as SpriteFrames
		var names := sf.get_animation_names()
		_check(names.size() == 12, "%s %s SpriteFrames 动画数 12（3 动作×4 向）" % [tag, role_id], "anims=%d" % names.size())
		_check(names.has("walk_down") and names.has("idle_up") and names.has("run_right"), "%s %s 动画名 <动作>_<方向> 齐全" % [tag, role_id])
		_check(sf.get_frame_count("walk_down") == 6 and absf(sf.get_animation_speed("walk_down") - 8.0) < 0.01 and sf.get_animation_loop("walk_down"), "%s %s walk_down 6 帧 / 8fps / 循环" % [tag, role_id])
		var tex := sf.get_frame_texture("walk_down", 0)
		_check(tex is AtlasTexture and (tex as AtlasTexture).region.size == Vector2(192, 288), "%s %s AtlasTexture 单帧区域 192×288" % [tag, role_id])
		_check(tex != null and tex.get_size() == Vector2(192, 288), "%s %s AtlasTexture 实际取到贴图 192×288" % [tag, role_id], str(tex.get_size()) if tex != null else "null")
	var ps_res := str(res.get("preview_scene", ""))
	var psv: Resource = ResourceLoader.load(ps_res) if ps_res != "" else null
	_check(psv is PackedScene, "%s %s 预览场景 _preview.tscn 可加载" % [tag, role_id], ps_res)
	if psv is PackedScene:
		var inst := (psv as PackedScene).instantiate()
		root.add_child(inst)
		await _frames(4)
		var asp := inst.find_child("AnimatedSprite2D", true, false) as AnimatedSprite2D
		_check(asp != null and asp.sprite_frames != null and asp.animation == "idle_down" and asp.is_playing(), "%s %s 预览场景 AnimatedSprite2D 正在播 idle_down" % [tag, role_id], ("anim=" + asp.animation if asp != null else "missing"))
		inst.queue_free()
		await process_frame
	var meta_v: Variant = CsManifestIO.read_json(str(res.get("frames_meta", "")))
	_check(typeof(meta_v) == TYPE_DICTIONARY and ((meta_v as Dictionary).get("animations", {}) as Dictionary).size() == 12, "%s %s frames_meta.json 含 12 个动画" % [tag, role_id])
	# 帧间差异（walk 帧 0 与帧 2 像素差）
	var f0 := Image.load_from_file(_abs(dir.path_join("frames/down/walk_0.png")))
	var f2 := Image.load_from_file(_abs(dir.path_join("frames/down/walk_2.png")))
	if f0 != null and f2 != null:
		var diff := 0
		for yy in range(0, 288, 6):
			for xx in range(0, 192, 6):
				var c0 := f0.get_pixel(xx, yy)
				var c2 := f2.get_pixel(xx, yy)
				if absf(c0.a - c2.a) > 0.08 or (c0.a > 0.5 and c2.a > 0.5 and (absf(c0.r - c2.r) + absf(c0.g - c2.g) + absf(c0.b - c2.b)) > 0.10):
					diff += 1
		_check(diff > 10, "%s %s walk 帧间姿态变化可见（采样差 %d）" % [tag, role_id, diff])


func _img_size(res_path: String) -> Vector2i:
	var p := _abs(res_path)
	if not FileAccess.file_exists(p):
		return Vector2i.ZERO
	var img := Image.load_from_file(p)
	if img == null:
		return Vector2i.ZERO
	return Vector2i(img.get_width(), img.get_height())


# ── 3. 队列取消语义 ────────────────────────────────────────────

func _test_queue_cancel() -> void:
	_log("=== 3. 队列取消语义（当前项跑完即停） ===")
	var q = CsJobQueue.new()
	root.add_child(q)
	await process_frame
	var script := Bridge.load_template("tea_stand")
	q.add_job("model", {"template_id": "tea_stand", "out_name": "tea_stand", "script_text": script, "process_mesh": true, "install": true, "render": true}, "取消测试-当前项")
	q.add_job("model", {"template_id": "tea_stand", "out_name": "tea_stand_cancelled", "script_text": script, "process_mesh": false, "install": false, "render": false}, "取消测试-应被取消项")
	var cstate := {"report": {}, "done": false}
	q.queue_finished.connect(func(r: Dictionary): cstate["report"] = r; cstate["done"] = true)
	q.start()
	await process_frame
	await process_frame
	q.cancel()
	_check(q.cancel_requested, "cancel() 已记录取消请求")
	while not bool(cstate["done"]):
		await process_frame
	var report: Dictionary = cstate["report"]
	_check(int(report.get("ok_count", 0)) == 1 and int(report.get("cancelled_count", 0)) == 1, "当前项跑完（1 成功）且排队项被取消（1 取消）", "ok=%d cancel=%d" % [int(report.get("ok_count", 0)), int(report.get("cancelled_count", 0))])
	_check(not FileAccess.file_exists(_abs(Bridge.EXPORT_DIR.path_join("tea_stand_cancelled.glb"))), "被取消项未产出文件（未偷偷执行）")
	_check(str((q.jobs[1] as Dictionary).get("status", "")) == "cancelled", "第 2 项状态=cancelled")
	q.queue_free()
	await process_frame


# ── 4. 资产历史回退（合成模型槽） ──────────────────────────────

func _test_history() -> void:
	_log("=== 4. 资产历史与回退（合成文件，不动真实模型槽） ===")
	var test_res := OUT.path_join("hist_model.glb")
	var p := _abs(test_res)
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	_write_bytes(p, "AAAA-old-version")
	var s1 := CsModelHistory.snapshot_stage_model(test_res, "hist_test")
	_check(bool(s1.get("ok", false)), "覆盖前快照成功", str(s1.get("backup", "")))
	_write_bytes(p, "BBBB-new-version")
	var sha_old := CsManifestIO.sha256_file(_abs(str(s1.get("backup", ""))))
	var sha_new := CsManifestIO.sha256_file(p)
	CsModelHistory.record_stage_version(test_res, "hist_test", {"bytes": 16, "tris": 12, "materials": 1, "parts": 1}, sha_new)
	var cmp := CsModelHistory.stage_compare("hist_model")
	_check(bool(cmp.get("can_revert", false)), "stage_compare 识别可回退")
	_check(str((cmp.get("current", {}) as Dictionary).get("sha256", "")) == sha_new and str((cmp.get("previous", {}) as Dictionary).get("sha256", "")) == sha_old, "对比读数：当前=new / 上一版=old")
	var rv := CsModelHistory.revert_stage_model("hist_model")
	_check(bool(rv.get("ok", false)), "revert_stage_model 执行成功", str(rv.get("error", "")))
	_check(CsManifestIO.sha256_file(p) == sha_old, "回退后文件内容恢复为 old 版本")
	var cmp2 := CsModelHistory.stage_compare("hist_model")
	_check(bool(cmp2.get("can_revert", false)), "回退前已快照当前版 → 仍可再回退（可逆）")
	# 清理合成的历史目录与测试文件
	_rm_tree(_abs("res://build/stage_studio/model_history/hist_model"))
	_rm_tree(_abs("res://build/stage_studio/model_history/hist_model.glb"))
	DirAccess.remove_absolute(p)


func _write_bytes(abs_path: String, text: String) -> void:
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	f.store_buffer(text.to_utf8_buffer())
	f.close()


# ── 5. 烘焙历史回退（真实 ahe 产物） ───────────────────────────

func _test_bake_revert() -> void:
	_log("=== 5. 烘焙历史对比与回退（ahe） ===")
	var cmp0 := CsModelHistory.bake_compare("ahe")
	_check(bool(cmp0.get("can_revert", false)), "ahe 存在上一版烘焙快照", "count=%d" % int(cmp0.get("history_count", 0)))
	var before_sha := str((cmp0.get("current", {}) as Dictionary).get("manifest_sha256", ""))
	# 再烘一版不同参数（small / pixel / 8向 的轻量组合）制造「当前 ≠ 上一版」
	var baker = BakerScript.new()
	root.add_child(baker)
	await process_frame
	# 与面板/队列同一调用顺序：烘焙前先快照旧版，再烘焙并记录本次读数
	CsModelHistory.snapshot_bake("ahe")
	var r2: Dictionary = await baker.bake("ahe", BakerScript.DEFAULT_OUT_DIR, {"cell": "small", "directions": 4, "style": "pixel", "actions": ["idle", "walk"], "frames": {"idle": 2, "walk": 4}, "fps": {"idle": 6, "walk": 8}})
	_check(bool(r2.get("ok", false)), "第二次烘焙（small/pixel/2 动作）成功", str(r2.get("error", "")))
	var r2_style := str((r2.get("bake_config", {}) as Dictionary).get("style", ""))
	_check(r2_style == "pixel" and str(r2.get("motion_mode", "")) == "rigged_skeletal_clips", "像素风 + 真骨骼 manifest 如实记录", "%s / %s" % [r2_style, str(r2.get("motion_mode", ""))])
	CsModelHistory.record_bake("ahe", r2)
	var cmp1 := CsModelHistory.bake_compare("ahe")
	_check(bool(cmp1.get("can_revert", false)) and str((cmp1.get("previous", {}) as Dictionary).get("manifest_sha256", "")) == before_sha, "bake_compare：上一版 = 回退前标准版", "prev_sha=%s" % str((cmp1.get("previous", {}) as Dictionary).get("manifest_sha256", "")).substr(0, 12))
	baker.queue_free()
	await process_frame
	var rv := CsModelHistory.revert_bake("ahe")
	_check(bool(rv.get("ok", false)), "revert_bake 执行成功", str(rv.get("error", "")))
	_check(int(rv.get("ctex_rewritten", 0)) >= 4, "回退后重写图集 ctex", "count=%d" % int(rv.get("ctex_rewritten", 0)))
	var cur_sha := CsManifestIO.sha256_file_res(BakerScript.DEFAULT_OUT_DIR.path_join("ahe/manifest.json"))
	_check(cur_sha == before_sha, "回退后 manifest 恢复为标准版（sha 一致）", "cur=%s" % cur_sha.substr(0, 12))
	# 恢复后 Godot 资源仍可加载
	var sf2: Resource = ResourceLoader.load("res://assets/art/character_studio_bake/ahe/ahe.tres")
	_check(sf2 is SpriteFrames and (sf2 as SpriteFrames).get_animation_names().size() == 12, "回退后 ahe.tres 可加载且动画数 12")
	cmp0 = CsModelHistory.bake_compare("ahe")
	_check(bool(cmp0.get("can_revert", false)), "回退前自动快照当前版 → 仍可再回退")
	# 再回退一次到标准版快照（此时上一版快照是刚回退前拍的 small/pixel 版；回退后应恢复 small/pixel）——验证可逆后，再重烘正式标准版
	# 为保证最终产物为 v2.2 标准版，这里不扩散；后续 UI 导出前会由正式命令重烘。


# ── 6. 舞台模块库（直接驱动 StageWorld） ───────────────────────

func _test_stage_direct() -> void:
	_log("=== 6. 舞台模块库（直接驱动世界 + 截图） ===")
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w: Node3D = StageWorldScript.new()
	w.name = "TestStage"
	vp.add_child(w)
	await process_frame
	var stats: Dictionary = w.build("morning", 20261219)
	await _frames(6)
	await RenderingServer.frame_post_draw
	_save_vp(vp, OUT.path_join("stage_modules_on.png"))
	_check(int(stats.get("modules", 0)) == 4 and int(stats.get("visible_modules", 4)) == 4, "舞台默认加载 4 个 GLB 模块并全部可见", "modules=%s visible=%s" % [str(stats.get("modules", 0)), str(stats.get("visible_modules", 4))])
	_check((stats.get("module_warnings", []) as Array).is_empty(), "模块加载 0 警告")
	var mods: Node = w.find_child("Modules", true, false)
	_check(mods != null and mods.get_child_count() == 4, "世界存在 Modules 分组且含 4 个 Module_* 节点", str(mods.get_child_count()) if mods != null else "missing")
	var entries: Array = w.get("module_entries")
	var mode_by_id := {}
	for e in entries:
		var d: Dictionary = e
		var pi: Dictionary = d.get("physics_info", {})
		mode_by_id[str(d.get("id", ""))] = str(pi.get("mode", ""))
	_check(str(mode_by_id.get("model_shop", "")) == "collision_scene", "model_shop 物理实例化 Hullyeah 碰撞场景", str(mode_by_id.get("model_shop", "")))
	_check(str(mode_by_id.get("stone_archway", "")) == "aabb_box_fallback" and str(mode_by_id.get("tea_stand", "")) == "aabb_box_fallback", "牌坊/茶摊物理走 AABB Box 兜底", str(mode_by_id))
	_check(str(mode_by_id.get("festival_lantern", "")) == "none", "灯笼无物理（none）")

	# 单模块隐藏
	w.call("set_module_show", "model_shop", false)
	await _frames(2)
	_check(int(w.get_stats().get("visible_modules", -1)) == 3, "单模块隐藏后 visible_modules=3")
	# 关掉总开关 → 回到原程序化舞台
	w.set_show_flag("modules", false)
	await _frames(6)
	await RenderingServer.frame_post_draw
	_save_vp(vp, OUT.path_join("stage_modules_off.png"))
	var st_off: Dictionary = w.get_stats()
	_check(int(st_off.get("visible_modules", -1)) == 0, "总开关 modules=false 后 visible_modules=0（画面回到程序化舞台）")
	_check(mods != null and not (mods as Node3D).visible, "Modules 根节点整体隐藏")
	# 重载模块并恢复
	w.set_module_show("model_shop", true)
	w.set_show_flag("modules", true)
	var rr: Dictionary = w.call("reload_modules")
	_check(bool(rr.get("ok", false)) and int(rr.get("count", 0)) == 4, "reload_modules 重载 4 个模块", str(rr))
	# 缺件隔离
	var bad_preset := OUT.path_join("preset_missing.json")
	CsManifestIO.write_json(bad_preset, {"items": [
		{"id": "festival_lantern", "label": "灯笼", "model": "res://assets/art/stage/models/festival_lantern.glb", "x": 0, "y": 3, "z": 0, "yaw_deg": 0, "scale": 1, "show": true, "physics": false},
		{"id": "ghost_model", "label": "不存在", "model": "res://assets/art/stage/models/__missing__.glb", "x": 0, "y": 0, "z": 0, "yaw_deg": 0, "scale": 1, "show": true, "physics": false},
	]})
	var dummy := Node3D.new()
	root.add_child(dummy)
	var br: Dictionary = ModuleLib.build_into(dummy, bad_preset)
	_check((br.get("nodes", {}) as Dictionary).size() == 1 and (br.get("warnings", []) as Array).size() == 1, "缺 GLB 的模块跳过并记录 1 条警告，不拖垮有效模块", str(br.get("warnings", [])))
	dummy.queue_free()
	vp.queue_free()
	await _frames(2)


func _save_vp(vp: SubViewport, res_path: String) -> void:
	var img := vp.get_texture().get_image()
	if img != null:
		img.save_png(_abs(res_path))
		_log("  SHOT %s %dx%d" % [res_path, img.get_width(), img.get_height()])


# ── 7. 主壳 UI 实窗 + 舞台导出 PNG/tscn 含模块 ─────────────────

func _test_ui_and_exports() -> void:
	_log("=== 7. 主壳 UI 实窗 + 舞台导出 PNG/.tscn 含模块 ===")
	var wr: Control = RootScript.new()
	wr.set("plugin_dir", "res://addons/character_studio")
	root.add_child(wr)
	wr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wr.size = Vector2(1280, 720)
	await _frames(8)
	_check(str(wr.get("PLUGIN_VERSION")) == "2.8.2", "workshop_root.PLUGIN_VERSION 运行时读 plugin.cfg = 2.8.2", str(wr.get("PLUGIN_VERSION")))
	var diag := str(wr.call("get_tool_diag_text"))
	_check(diag.find("sha=与基线一致") >= 0, "主壳工具自检文本可用")

	# 舞台工坊 UI + 导出
	wr.call("show_tab", 1)
	await _frames(8)
	var sp = wr.get("stage_panel")
	_check(sp != null, "舞台面板已挂载")
	var sw: Node3D = sp.get("world") if sp != null else null
	_check(sw != null and int(sw.get_stats().get("modules", 0)) == 4, "舞台面板预览世界加载 4 个模块", str(sw.get_stats().get("modules", 0)) if sw != null else "no world")
	var items: Array = sw.call("get_module_items") if sw != null else []
	_check(items.size() == 4, "舞台面板模块开关列表 4 项", "items=%d" % items.size())
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	shot_root(OUT.path_join("ui_stage_modules_v22.png"))
	# 面板总开关切换
	if sp != null and sw != null:
		sp.call("_on_show_toggled", false, "modules")
		await _frames(4)
		_check(int(sw.get_stats().get("visible_modules", -1)) == 0, "面板开关 modules=false → 预览世界模块隐藏（visible=0）")
		sp.call("_on_show_toggled", true, "modules")
		await _frames(4)
		_check(int(sw.get_stats().get("visible_modules", 4)) == 4, "面板开关 modules=true → 预览世界模块恢复（visible=4）")

	# 导出 1920×1080 PNG（含模块）
	if sp != null:
		await sp.call("_export_png_async", OUT.path_join("stage_export_1920.png"))
		var sz := _img_size(OUT.path_join("stage_export_1920.png"))
		_check(sz == Vector2i(1920, 1080), "舞台面板导出 PNG 1920×1080", str(sz))
		# 导出 .tscn（含模块显示）
		var ts_res := OUT.path_join("stage_export_modules.tscn")
		var tsr: Dictionary = sp.call("_save_tscn_to", ts_res)
		_check(bool(tsr.get("ok", false)) and FileAccess.file_exists(_abs(ts_res)), "舞台面板保存 .tscn", str(tsr.get("error", "")))
		var tstext := FileAccess.get_file_as_string(_abs(ts_res))
		_check(tstext.find("StageWorld") >= 0 and tstext.find("modules") >= 0, ".tscn 保留 StageWorld 与 modules 显示参数（打开时重建 Modules）")
		var ps: Resource = ResourceLoader.load(ts_res)
		_check(ps is PackedScene, ".tscn 可被 ResourceLoader 加载")
		if ps is PackedScene:
			var inst := (ps as PackedScene).instantiate()
			root.add_child(inst)
			await _frames(8)
			var w2: Node = inst.find_child("StageWorld", true, false)
			var m2: Node = w2.find_child("Modules", true, false) if w2 != null else null
			_check(w2 != null and m2 != null and m2.get_child_count() == 4, "打开 .tscn 后 StageWorld 自动重建 Modules（4 个模块节点）", str(m2.get_child_count()) if m2 != null else "missing")
			if w2 != null and not (w2 as Node3D).is_inside_tree() == false:
				_check(int((w2 as Node3D).call("get_stats").get("visible_modules", 0)) == 4, "打开 .tscn 后模块默认可见 4 个")
			# 关模块后另存一份 .tscn，确认 show_flags 持久化
			inst.queue_free()
			await _frames(2)
		if sp != null:
			sp.call("_on_show_toggled", false, "modules")
			await _frames(2)
			var ts_off := OUT.path_join("stage_export_modules_off.tscn")
			var tsr2: Dictionary = sp.call("_save_tscn_to", ts_off)
			_check(bool(tsr2.get("ok", false)), "关闭模块后另存 .tscn")
			var ps2: Resource = ResourceLoader.load(ts_off)
			if ps2 is PackedScene:
				var inst2 := (ps2 as PackedScene).instantiate()
				root.add_child(inst2)
				await _frames(8)
				var w3: Node = inst2.find_child("StageWorld", true, false)
				var m3: Node = w3.find_child("Modules", true, false) if w3 != null else null
				_check(w3 != null and m3 != null and not (m3 as Node3D).visible and int((w3 as Node3D).call("get_stats").get("visible_modules", -1)) == 0, "带 modules=false 的 .tscn 重开后 Modules 隐藏（visible_modules=0）")
				inst2.queue_free()
				await _frames(2)
			sp.call("_on_show_toggled", true, "modules")
			await _frames(2)

	# 建模·烘焙页 UI 检查 + 截图
	wr.call("show_tab", 3)
	await _frames(6)
	var cp = wr.get("sculta_panel")
	_check(cp != null, "Sculta/烘焙面板已挂载")
	if cp != null:
		cp.call("show_subtab", 1)
		cp.call("select_bake_role", "ahe")
		await _frames(6)
		_check(cp.get("_btn_rig") != null and cp.get("_btn_queue_start") != null and cp.get("_bake_history_label") != null and cp.get("_btn_bake_revert") != null, "烘焙页 v2.2 控件齐全（真骨骼按钮/队列/历史/回退）")
		var opts: Dictionary = cp.call("_collect_bake_options")
		_check(str(opts.get("cell", "")) == "standard" and int(opts.get("directions", 0)) == 4 and str(opts.get("style", "")) == "painted" and bool(opts.get("use_rigged", false)), "烘焙页默认参数 = 标准/4向/厚涂/真骨骼开", JSON.stringify({"cell": opts.get("cell"), "directions": opts.get("directions"), "style": opts.get("style"), "frames": opts.get("frames"), "fps": opts.get("fps")}))
		_check(int((opts.get("frames", {}) as Dictionary).get("walk", 0)) == 6 and int((opts.get("fps", {}) as Dictionary).get("walk", 0)) == 8, "默认 walk=6 帧/8fps（与 v2.1 规格一致）")
		var hist_txt := str((cp.get("_bake_history_label") as Label).text)
		_check(hist_txt.find("烘焙历史（ahe") >= 0 and hist_txt.find("rigged_skeletal_clips") >= 0, "烘焙历史标签显示当前真骨骼版与上一版", hist_txt.substr(0, 80))
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		shot_root(OUT.path_join("ui_bake_v22.png"))
		# 队列按钮：只验证「按勾选加入队列」能加队列项，不启动（真正批量已由第 2 节验证）
		if cp.get("_q_chk_models") != null:
			(cp.get("_q_chk_models") as CheckBox).button_pressed = false
		cp.call("_on_queue_add_pressed")
		await _frames(2)
		var qq = cp.call("get_job_queue")
		_check(qq != null and qq.jobs.size() == 1, "烘焙页『按勾选加入队列』新增 1 项烘焙任务", "jobs=%d" % (qq.jobs.size() if qq != null else -1))
		# 模型页历史标签
		cp.call("show_subtab", 0)
		cp.call("select_template", "jiangnan_shop")
		await _frames(4)
		var mhist := str((cp.get("_model_history_label") as Label).text)
		_check(mhist.find("模型槽历史（model_shop") >= 0 and mhist.find("当前") >= 0, "模型页显示模型槽历史对比读数", mhist.substr(0, 100))
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		shot_root(OUT.path_join("ui_model_v22.png"))
	wr.queue_free()
	await _frames(2)


func shot_root(res_path: String) -> void:
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(_abs(res_path))
		_log("  SHOT %s %dx%d" % [res_path, img.get_width(), img.get_height()])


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

