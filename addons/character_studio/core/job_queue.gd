@tool
extends Node
class_name CsJobQueue
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CsResult := preload("res://addons/character_studio/core/result.gd")
const CsManifestIO := preload("res://addons/character_studio/core/manifest_io.gd")
const CsProcessRunner := preload("res://addons/character_studio/core/process_runner.gd")
const CsToolLocator := preload("res://addons/character_studio/core/tool_locator.gd")
const CsModelHistory := preload("res://addons/character_studio/core/model_history.gd")
const RoleRigBridge := preload("res://addons/character_studio/rig3d/role_rig_bridge.gd")
## CharacterStudio v2.2 · 串行任务队列（WP3）
## 职责：批量提交 建模 / 绑定 / 烘焙 任务，串行执行；外部 CLI 用线程包装，烘焙 await 逐帧，主线程不阻塞（可继续刷新编辑器）；
##       单任务失败不拖垮后续任务（失败隔离）；结束后把结构化报告写到 build/stage_studio/jobs/jobs_<时间戳>.json。
## 取消语义（如实）：cancel() 只阻止尚未开始的排队任务；正在执行的当前任务会跑完（Godot OS.execute 不暴露可强杀 PID，烘焙 await 也不可中断）。
## 信号：job_started(index, job)、job_progress(index, job, message)、job_finished(index, job, result)、queue_finished(report)、status_changed(text)

signal job_started(index: int, job: Dictionary)
signal job_progress(index: int, job: Dictionary, message: String)
signal job_finished(index: int, job: Dictionary, result: Dictionary)
signal queue_finished(report: Dictionary)
signal status_changed(text: String)

const Bridge := preload("res://addons/character_studio/sculta/sculta_bridge.gd")
const BakerScript := preload("res://addons/character_studio/bake3d/sprite_baker.gd")

var jobs: Array = []
var running := false
var cancel_requested := false
var report: Dictionary = {}
var report_path := ""
var _current := -1
var _started_at := ""
var _t0 := 0

# ── 队列管理 ──────────────────────────────────────────────────

func add_job(kind: String, params: Dictionary = {}, label: String = "") -> Dictionary:
	var lbl := label
	if lbl == "":
		match kind:
			"model":
				lbl = "建模 " + str(params.get("template_id", "?"))
			"rig":
				lbl = "真骨骼绑定 " + str(params.get("role_id", "?"))
			"bake":
				lbl = "烘焙 " + str(params.get("role_id", "?"))
			_:
				lbl = kind
	var job := {
		"id": jobs.size() + 1, "kind": kind, "params": params.duplicate(true), "label": lbl,
		"status": "queued", "progress": 0, "message": "排队中", "result": {},
		"elapsed_ms": 0, "started_ms": 0,
	}
	jobs.append(job)
	status_changed.emit("已加入队列：%s（共 %d 项）" % [lbl, _queued_count()])
	return job

func _queued_count() -> int:
	var n := 0
	for j in jobs:
		if str((j as Dictionary).get("status", "")) == "queued":
			n += 1
	return n

func clear_finished() -> void:
	var kept: Array = []
	for j in jobs:
		var d: Dictionary = j
		if str(d.get("status", "")) == "queued" or str(d.get("status", "")) == "running":
			kept.append(d)
	jobs = kept

func start() -> bool:
	if running:
		return false
	if _queued_count() == 0:
		status_changed.emit("队列为空：没有待执行任务")
		return false
	cancel_requested = false
	start_queue_run()
	return true

func cancel() -> void:
	if not running:
		cancel_requested = false
		for j in jobs:
			var d: Dictionary = j
			if str(d.get("status", "")) == "queued":
				d["status"] = "cancelled"
				d["message"] = "未开始即被取消"
		status_changed.emit("队列未在运行，已取消排队项")
		return
	cancel_requested = true
	status_changed.emit("已请求取消：当前任务跑完后停止，其余排队项标记为取消")

func is_running() -> bool:
	return running

func get_current_index() -> int:
	return _current

func get_progress_summary() -> Dictionary:
	var queued := 0
	var done := 0
	var failed := 0
	var cancelled := 0
	for j in jobs:
		match str((j as Dictionary).get("status", "")):
			"queued": queued += 1
			"done": done += 1
			"failed": failed += 1
			"cancelled": cancelled += 1
	return {"total": jobs.size(), "queued": queued, "running": 1 if running else 0, "done": done, "failed": failed, "cancelled": cancelled, "current": _current}

# ── 队列主循环 ─────────────────────────────────────────────────

func start_queue_run() -> void:
	if running:
		return
	running = true
	_started_at = Time.get_datetime_string_from_system()
	_t0 = Time.get_ticks_msec()
	report = {"schema": 1, "generator": "CharacterStudio %s" % CsPaths.plugin_version(), "started_at": _started_at,
		"finished_at": "", "elapsed_ms": 0, "total": 0, "ok_count": 0, "failed_count": 0, "cancelled_count": 0,
		"ok": false, "cancelled": false, "report_path": "", "jobs": []}
	status_changed.emit("队列开始：%d 项待执行" % _queued_count())
	for i in range(jobs.size()):
		var job: Dictionary = jobs[i]
		if str(job.get("status", "")) != "queued":
			continue
		if cancel_requested:
			job["status"] = "cancelled"
			job["message"] = "队列已取消，未执行"
			_append_report_entry(i, job)
			job_finished.emit(i, job, {"ok": false, "code": "cancelled", "message": "队列已取消，未执行"})
			continue
		_current = i
		job["status"] = "running"
		job["progress"] = 0
		job["message"] = "开始执行"
		job["started_ms"] = Time.get_ticks_msec()
		job_started.emit(i, job)
		status_changed.emit("队列 [%d/%d] 执行中：%s" % [i + 1, jobs.size(), str(job["label"])])
		var res: Dictionary = {}
		res = await _execute(job)
		job["elapsed_ms"] = Time.get_ticks_msec() - int(job["started_ms"])
		job["result"] = res
		if bool(res.get("ok", false)):
			job["status"] = "done"
			job["progress"] = 100
			job["message"] = str(res.get("message", "完成"))
		else:
			job["status"] = "failed"
			job["message"] = str(res.get("message", res.get("error", "失败")))
		_append_report_entry(i, job)
		job_finished.emit(i, job, res)
		status_changed.emit("队列 [%d/%d] %s：%s（%.2fs）" % [i + 1, jobs.size(), "完成" if bool(res.get("ok", false)) else "失败", str(job["message"]), float(job["elapsed_ms"]) / 1000.0])
	_current = -1
	# 汇总
	var ok_n := 0
	var fail_n := 0
	var cancel_n := 0
	for e in report["jobs"]:
		match str((e as Dictionary).get("status", "")):
			"done": ok_n += 1
			"failed": fail_n += 1
			"cancelled": cancel_n += 1
	report["ok_count"] = ok_n
	report["failed_count"] = fail_n
	report["cancelled_count"] = cancel_n
	report["total"] = (report["jobs"] as Array).size()
	report["ok"] = fail_n == 0 and cancel_n == 0 and ok_n > 0
	report["cancelled"] = cancel_requested or cancel_n > 0
	report["finished_at"] = Time.get_datetime_string_from_system()
	report["elapsed_ms"] = Time.get_ticks_msec() - _t0
	# 写报告
	CsPaths.ensure_dir(CsPaths.JOBS_DIR)
	var rp_base := CsPaths.job_report_path()
	var rp := rp_base
	var seq := 2
	while FileAccess.file_exists(CsPaths.abs(rp)):
		rp = rp_base.get_basename() + "_%d.json" % seq
		seq += 1
	var w := CsManifestIO.write_json(rp, report)
	if bool(w.get("ok", false)):
		report_path = rp
		report["report_path"] = rp
		CsManifestIO.write_json(rp, report)
	else:
		push_warning("队列报告写入失败：%s" % str(w.get("error", "")))
	running = false
	cancel_requested = false
	status_changed.emit("队列结束：成功 %d / 失败 %d / 取消 %d ｜ 报告 %s" % [ok_n, fail_n, cancel_n, report_path])
	queue_finished.emit(report)

func _append_report_entry(index: int, job: Dictionary) -> void:
	var res: Dictionary = job.get("result", {}) if job.get("result", {}) is Dictionary else {}
	var data: Dictionary = res.get("data", {}) if res.get("data", {}) is Dictionary else {}
	var outputs := {}
	for k in ["glb", "png", "ready_glb", "collision", "hull_png", "install_dst", "install_sha256", "rig_glb", "preview_png", "dir", "sprite_frames", "preview_scene", "motion_mode", "frames"]:
		if res.has(k):
			outputs[k] = res[k]
		elif data.has(k):
			outputs[k] = data[k]
	var entry := {
		"index": index, "kind": str(job.get("kind", "")), "label": str(job.get("label", "")),
		"params": _params_digest(job),
		"status": str(job.get("status", "")), "code": str(res.get("code", "ok" if bool(res.get("ok", false)) else "failed")),
		"message": str(job.get("message", "")), "elapsed_ms": int(job.get("elapsed_ms", 0)),
		"outputs": outputs,
		"log_tail": str(res.get("log", "")).substr(0, 400),
		"error": str(res.get("error", "")),
	}
	(report["jobs"] as Array).append(entry)

func _params_digest(job: Dictionary) -> Dictionary:
	var p: Dictionary = job.get("params", {})
	var out := {}
	for k in ["template_id", "out_name", "role_id", "process_mesh", "install", "render"]:
		if p.has(k):
			out[k] = p[k]
	if p.has("options") and p["options"] is Dictionary:
		var o: Dictionary = p["options"]
		for k in ["cell", "directions", "style", "actions", "frames", "fps", "use_rigged", "auto_fit"]:
			if o.has(k):
				out[k] = o[k]
	return out

# ── 单任务执行 ─────────────────────────────────────────────────

func _execute(job: Dictionary) -> Dictionary:
	match str(job.get("kind", "")):
		"model": return await _exec_model(job)
		"rig": return await _exec_rig(job)
		"bake": return await _exec_bake(job)
		_: return CsResult.fail("invalid_args", "未知任务类型：%s" % str(job.get("kind", "")))

func _emit_progress(job: Dictionary, pct: int, msg: String) -> void:
	job["progress"] = pct
	job["message"] = msg
	job_progress.emit(_current, job, msg)
	status_changed.emit("队列进度：%s" % msg)

func _next_tick() -> void:
	if is_inside_tree():
		await get_tree().process_frame
	else:
		OS.delay_msec(10)

func _wait_handle(handle: CsProcessRunner.Handle, job: Dictionary, label: String) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	while not handle.is_done():
		job["running_ms"] = Time.get_ticks_msec() - t0
		await _next_tick()
	return handle.finish()

# 建模（异步 CLI）→ 可选 Hullyeah 网格处理/碰撞壳（异步 CLI）→ 可选安装舞台槽
func _exec_model(job: Dictionary) -> Dictionary:
	var p: Dictionary = job.get("params", {})
	var template_id := str(p.get("template_id", ""))
	var out_name := str(p.get("out_name", template_id)) if str(p.get("out_name", "")) != "" else template_id
	var script_text := str(p.get("script_text", ""))
	var do_mesh := bool(p.get("process_mesh", true))
	var do_install := bool(p.get("install", true))
	var do_render := bool(p.get("render", true))
	if template_id == "" or script_text.strip_edges() == "":
		return CsResult.fail("invalid_args", "建模任务缺少 template_id 或 script_text")
	var node_exe := CsToolLocator.find_node_executable()
	var cli_abs := CsPaths.abs(Bridge.SCULTA_CLI)
	if node_exe == "" or not FileAccess.file_exists(cli_abs):
		return CsResult.fail("tool_missing", "缺少 Node.js 或 Sculta CLI（%s）" % Bridge.SCULTA_CLI)
	return await _run_model_steps(job, template_id, out_name, script_text, node_exe, cli_abs, do_mesh, do_install, do_render)

func _run_model_steps(job: Dictionary, template_id: String, out_name: String, script_text: String, node_exe: String, cli_abs: String, do_mesh: bool, do_install: bool, do_render: bool) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var tmp_res := Bridge.TMP_DIR.path_join(out_name + ".sculta")
	var tmp_abs := CsPaths.abs(tmp_res)
	DirAccess.make_dir_recursive_absolute(tmp_abs.get_base_dir())
	if not Bridge._write(tmp_res, script_text):
		return CsResult.fail("io_failed", "无法写入临时 Sculta 脚本：%s" % tmp_res)
	var out_dir_abs := CsPaths.abs(Bridge.EXPORT_DIR)
	DirAccess.make_dir_recursive_absolute(out_dir_abs)
	var glb_abs := out_dir_abs.path_join(out_name + ".glb")
	var png_abs := out_dir_abs.path_join(out_name + ".png")
	if FileAccess.file_exists(glb_abs):
		DirAccess.remove_absolute(glb_abs)  # 清旧产物，避免失败时误当本次成功
	var args: Array = [cli_abs, "eval", "--strict", "--scene", "--out", glb_abs]
	if do_render:
		args.append_array(["--render", png_abs, "--view", "iso", "--size", "768"])
	args.append(tmp_abs)
	_emit_progress(job, 5, "Sculta CLI 建模中：%s（独立进程，后台线程）" % out_name)
	var handle := CsProcessRunner.start_async(node_exe, args)
	var run := await _wait_handle(handle, job, "sculta")
	var text := str(run.get("log", ""))
	var code := int(run.get("exit_code", -1))
	var parsed := Bridge.parse_sculta_log(text)
	if code != 0:
		return {"ok": false, "code": "sculta_failed", "message": "Sculta 退出码 %d" % code, "error": "Sculta 退出码 %d" % code,
			"log": text, "exit_code": code, "template_id": template_id, "data": {"log_head": parsed}}
	if not FileAccess.file_exists(glb_abs):
		return {"ok": false, "code": "sculta_failed", "message": "Sculta 未产出 GLB", "error": "Sculta 未产出 GLB", "log": text, "exit_code": code, "template_id": template_id}
	var summary: Dictionary = Bridge.summarize_glb(glb_abs)
	if not bool(summary.get("ok", false)):
		return {"ok": false, "code": "sculta_failed", "message": "Sculta 产出的 GLB 无法解析", "error": "Sculta 产出的 GLB 无法解析", "log": text, "summary": summary, "template_id": template_id}
	var glb_res := Bridge.EXPORT_DIR.path_join(out_name + ".glb")
	var png_res := Bridge.EXPORT_DIR.path_join(out_name + ".png") if do_render else ""
	var res := {
		"ok": true, "code": "ok", "template_id": template_id, "out_name": out_name,
		"glb": glb_res, "png": png_res, "summary": summary, "log": text, "exit_code": code,
		"parts": int(parsed.get("parts", 0)), "watertight_all": bool(parsed.get("watertight_all", false)),
		"tris": int(summary.get("tris", 0)), "bytes": int(summary.get("bytes", 0)),
	}
	# 可选 Hullyeah：网格处理 + 碰撞壳
	if do_mesh:
		var h_exe := CsPaths.abs(Bridge.HULLYEAH_EXE)
		if not FileAccess.file_exists(h_exe):
			res["ok"] = false
			res["code"] = "tool_missing"
			res["message"] = "建模完成但缺少 Hullyeah，无法生成碰撞壳"
			res["error"] = res["message"]
			return CsResult.normalize(res, "hullyeah_failed")
		var base_abs := out_dir_abs.path_join(out_name)
		var ready_abs := base_abs + "_ready.glb"
		var col_abs := base_abs + "_collision.tscn"
		var hull_png_abs := base_abs + "_hull.png"
		var h_args: Array = ["eval", "--in", glb_abs, "--strict", "-e", Bridge.HULLYEAH_PIPELINE,
			"--glb", ready_abs, "--tscn", col_abs, "--render", hull_png_abs, "--json"]
		_emit_progress(job, 45, "Hullyeah 网格处理 + 碰撞壳：%s（独立进程，后台线程）" % out_name)
		var h_run := await _wait_handle(CsProcessRunner.start_async(h_exe, h_args), job, "hullyeah")
		var h_log := str(h_run.get("log", ""))
		var h_json := {}
		for line in h_log.split("\n"):
			var s := line.strip_edges()
			if s.begins_with("{"):
				var parsed_j: Variant = JSON.parse_string(s)
				if typeof(parsed_j) == TYPE_DICTIONARY:
					h_json = parsed_j
		var h_ok := int(h_run.get("exit_code", -1)) == 0 and not h_json.is_empty() and bool(h_json.get("ok", false)) \
			and FileAccess.file_exists(ready_abs) and FileAccess.file_exists(col_abs)
		res["hullyeah"] = {
			"ok": h_ok, "exit_code": int(h_run.get("exit_code", -1)), "json": h_json,
			"ready_glb": Bridge.EXPORT_DIR.path_join(out_name + "_ready.glb") if FileAccess.file_exists(ready_abs) else "",
			"collision": Bridge.EXPORT_DIR.path_join(out_name + "_collision.tscn") if FileAccess.file_exists(col_abs) else "",
			"hull_png": Bridge.EXPORT_DIR.path_join(out_name + "_hull.png") if FileAccess.file_exists(hull_png_abs) else "",
			"log": h_log,
		}
		res["ready_glb"] = str(res["hullyeah"]["ready_glb"])
		res["collision"] = str(res["hullyeah"]["collision"])
		res["hull_png"] = str(res["hullyeah"]["hull_png"])
		if not h_ok:
			res["ok"] = false
			res["code"] = "hullyeah_failed"
			res["message"] = "Hullyeah 网格处理/碰撞壳失败（退出码 %d）" % int(h_run.get("exit_code", -1))
			res["error"] = res["message"]
			return CsResult.normalize(res, "hullyeah_failed")
	# 可选安装舞台模型槽
	if do_install:
		_emit_progress(job, 80, "写入舞台模型槽：%s" % template_id)
		var inst: Dictionary = Bridge.install_stage_model(template_id, glb_res)
		res["install"] = inst
		res["install_dst"] = str(inst.get("dst", ""))
		res["install_sha256"] = str(inst.get("sha256", ""))
		if not bool(inst.get("ok", false)):
			res["ok"] = false
			res["code"] = "io_failed"
			res["message"] = "建模完成但安装舞台槽失败：%s" % str(inst.get("error", ""))
			res["error"] = res["message"]
			return CsResult.normalize(res, "io_failed")
	res["message"] = "建模完成：%s（%d 三角面，%d 部件）" % [out_name, int(res.get("tris", 0)), int(res.get("parts", 0))]
	res["elapsed_ms"] = Time.get_ticks_msec() - t0
	_emit_progress(job, 100, str(res["message"]))
	return CsResult.normalize(res, "sculta_failed")

# 真骨骼绑定（BoneDry 异步进程）
func _exec_rig(job: Dictionary) -> Dictionary:
	var p: Dictionary = job.get("params", {})
	var role_id := str(p.get("role_id", ""))
	if role_id == "":
		return CsResult.fail("invalid_args", "绑定任务缺少 role_id")
	if not RoleRigBridge.is_available():
		return CsResult.fail("tool_missing", "BoneDry 未安装：%s" % RoleRigBridge.bonedry_exe_abs())
	_emit_progress(job, 10, "导出角色中模 GLB 并准备 BoneDry 脚本：%s" % role_id)
	var prep: Dictionary = RoleRigBridge.prepare_role_rig(role_id, p.get("options", {}) if p.get("options", {}) is Dictionary else {})
	if not bool(prep.get("ok", false)):
		return CsResult.fail("bonedry_failed", str(prep.get("error", "BoneDry 准备失败")))
	_emit_progress(job, 30, "BoneDry 真骨骼绑定中：%s（独立进程，后台线程）" % role_id)
	var run := await _wait_handle(CsProcessRunner.start_async(str(prep["exe"]), prep["args"]), job, "bonedry")
	var res: Dictionary = RoleRigBridge.finish_role_rig(prep, run)
	if not bool(res.get("ok", false)):
		res["code"] = "bonedry_failed"
		res["message"] = str(res.get("error", "BoneDry 绑定失败"))
		return CsResult.normalize(res, "bonedry_failed")
	res["code"] = "ok"
	res["message"] = "真骨骼绑定完成：%s（%.2fs）" % [role_id, float(res.get("elapsed_ms", 0)) / 1000.0]
	res["data"] = {"rig_glb": res.get("rig_glb", ""), "preview_png": res.get("preview_png", ""), "manifest": res.get("manifest", "")}
	res["log"] = str(res.get("log", ""))
	_emit_progress(job, 100, str(res["message"]))
	return CsResult.normalize(res, "bonedry_failed")

# 3D→2D 烘焙（await 逐帧；烘焙前自动快照上一版）
func _exec_bake(job: Dictionary) -> Dictionary:
	var p: Dictionary = job.get("params", {})
	var role_id := str(p.get("role_id", ""))
	if role_id == "":
		return CsResult.fail("invalid_args", "烘焙任务缺少 role_id")
	var options: Dictionary = (p.get("options", {}) as Dictionary).duplicate(true) if p.get("options", {}) is Dictionary else {}
	var snap := CsModelHistory.snapshot_bake(role_id)
	_emit_progress(job, 10, "烘焙 %s：逐帧渲染中（角色 %d 个 %s）…" % [role_id, int(options.get("directions", 4)), str(options.get("style", "painted"))])
	var baker = BakerScript.new()
	add_child(baker)
	var res: Dictionary = await baker.bake(role_id, BakerScript.DEFAULT_OUT_DIR, options)
	baker.queue_free()
	if bool(res.get("ok", false)):
		CsModelHistory.record_bake(role_id, res)
		res["code"] = "ok"
		var info: Dictionary = res.get("source", {})
		res["message"] = "烘焙完成：%s ｜ 源 %s ｜ %d 动作 ｜ %.1fs" % [role_id, str(info.get("source", "")), int((res.get("animations", {}) as Dictionary).size()), float(res.get("elapsed_ms", 0)) / 1000.0]
		res["data"] = {"dir": res.get("dir", ""), "sprite_frames": res.get("sprite_frames", ""), "preview_scene": res.get("preview_scene", ""), "motion_mode": res.get("motion_mode", ""), "frames": res.get("frames", 0)}
		res["log"] = str(res.get("error", ""))
		res["snapshot"] = snap
		_emit_progress(job, 100, str(res["message"]))
		return CsResult.normalize(res, "bake_failed")
	res["code"] = str(res.get("code", "bake_failed"))
	res["message"] = str(res.get("error", "烘焙失败"))
	res["data"] = res.duplicate(false)
	res["log"] = str(res.get("error", ""))
	res["snapshot"] = snap
	return CsResult.normalize(res, "bake_failed")