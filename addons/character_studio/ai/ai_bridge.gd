@tool
extends RefCounted
class_name CsAiBridge
## CharacterStudio v2.5 · T5 B1 调用层（统一请求 / 适配器路由 / 队列 / 进度 / 取消 / 重试 / 错误归一）

signal task_progress(task_id: String, progress: float, message: String)
signal task_state_changed(task_id: String, state: String, task: Dictionary)
signal task_finished(task_id: String, result: Dictionary)
signal task_failed(task_id: String, error: Dictionary)
signal task_cancelled(task_id: String)

const Settings := preload("res://addons/character_studio/ai/ai_settings.gd")
const ProviderMock := preload("res://addons/character_studio/ai/ai_provider_mock.gd")
const ProviderOpenAI := preload("res://addons/character_studio/ai/ai_provider_openai_image.gd")
const OUTPUT_DIR := "res://build/stage_studio/exports/prompts/ai_results"
const OUTPUT_3D_DIR := "res://build/stage_studio/exports/vector3d/ai_results"
const ALLOWED_TYPES: Array[String] = ["text2image", "image2image", "prompt_polish", "image_to_3d"]
const TASK_TYPE_LABELS := {"text2image": "文生图", "image2image": "图生图", "prompt_polish": "提示词润色", "image_to_3d": "图生 3D"}

var settings_path := Settings.DEFAULT_DATA_PATH
var settings: Dictionary = {}
var _adapters: Dictionary = {}
var _tasks: Dictionary = {}
var _task_order: Array[String] = []
var _hosts: Dictionary = {}
var _next_id := 0


func _init(p_settings_path: String = "") -> void:
	if p_settings_path != "":
		settings_path = p_settings_path
	var mock = ProviderMock.new()
	var oa = ProviderOpenAI.new()
	_adapters[mock.id()] = mock
	_adapters[oa.id()] = oa
	reload_settings()


func reload_settings() -> Dictionary:
	settings = Settings.load_settings(settings_path)
	return settings


func save_settings(new_settings: Dictionary) -> Dictionary:
	settings = Settings.normalize(new_settings)
	return Settings.save_settings(settings, settings_path)


func adapter_ids() -> Array[String]:
	var out: Array[String] = []
	for pid in _adapters.keys():
		out.append(str(pid))
	return out


func get_adapter(pid: String) -> RefCounted:
	return _adapters.get(pid, null)


func display_name(pid: String) -> String:
	var a: RefCounted = get_adapter(pid)
	return str(a.call("display_name")) if a != null else pid


func capabilities(pid: String = "") -> Array:
	var a: RefCounted = get_adapter(pid if pid != "" else str(settings.get("provider", "mock")))
	if a == null:
		return []
	return a.call("capabilities") as Array


func make_request(task_type: String, prompt: String, negative_prompt: String = "", ref_images: Array = [], params: Dictionary = {}, meta: Dictionary = {}) -> Dictionary:
	return {
		"task_type": task_type,
		"prompt": prompt,
		"negative_prompt": negative_prompt,
		"reference_images": ref_images.duplicate(),
		"params": params.duplicate(true),
		"meta": meta.duplicate(true),
	}


func validate_request(req: Dictionary, provider_override: String = "") -> Dictionary:
	var ttype := str(req.get("task_type", ""))
	if not ALLOWED_TYPES.has(ttype):
		return {"ok": false, "error": "不支持的任务类型「%s」。当前只支持：文生图 / 图生图 / 提示词润色 / 图生 3D。" % ttype}
	var prompt := str(req.get("prompt", "")).strip_edges()
	var refs: Array = req.get("reference_images", [])
	if ttype == "image2image" and refs.is_empty():
		return {"ok": false, "error": "图生图需要至少一张参考图。下一步：在 AI 窗口的「参考图」填路径或从提示词卡带过来。"}
	if ttype == "image_to_3d" and refs.is_empty():
		return {"ok": false, "error": "图生 3D 需要至少一张视图参考图。下一步：先在建模·烘焙的「矢量设定」导出 3D 输入图，再从矢量页点【AI 图生 3D】，或在此处填写参考图路径。"}
	if prompt == "" and ttype != "image2image" and ttype != "image_to_3d":
		return {"ok": false, "error": "提示词为空。下一步：先在提示词卡填好变量并复制，或在这里填一句你想要的画面。"}
	var pid := provider_override if provider_override != "" else str(req.get("provider", settings.get("provider", "mock")))
	var adapter: RefCounted = get_adapter(pid)
	if adapter == null:
		return {"ok": false, "error": "找不到 AI 适配器「%s」。下一步：在 AI 设置里重新选择服务商（可用：%s）。" % [pid, ", ".join(adapter_ids())]}
	var caps: Array = adapter.call("capabilities") as Array
	if not caps.has(ttype):
		var labels: Array[String] = []
		for c in caps:
			labels.append(str(TASK_TYPE_LABELS.get(str(c), str(c))))
		return {"ok": false, "error": "服务商「%s」不支持「%s」。它当前支持：%s；可切换本地模拟器，或改用其它适配器。" % [display_name(pid), str(TASK_TYPE_LABELS.get(ttype, ttype)), "、".join(labels)]}
	return {"ok": true, "provider": pid}


func submit(req: Dictionary, host: Node) -> Dictionary:
	var pid_try := str(req.get("provider", settings.get("provider", "mock")))
	var v: Dictionary = validate_request(req, pid_try)
	if not bool(v.get("ok", false)):
		return {"ok": false, "error": str(v.get("error", "请求校验失败"))}
	if host == null or not is_instance_valid(host):
		return {"ok": false, "error": "AI 调用层缺少宿主节点（请确认 AI 窗口已加入场景树）"}
	var pid := str(v["provider"])
	_next_id += 1
	var tid := "ai_%04d" % _next_id
	while _tasks.has(tid):
		_next_id += 1
		tid = "ai_%04d" % _next_id
	var req2: Dictionary = req.duplicate(true)
	req2["provider"] = pid
	var cfg: Dictionary = (settings.get("providers", {}) as Dictionary).get(pid, {})
	req2["provider_config"] = cfg.duplicate(true)
	var model := str(req2.get("model", cfg.get("model", ""))).strip_edges()
	if model == "":
		var adapter_m: RefCounted = get_adapter(pid)
		var ms: Array = adapter_m.call("list_models") as Array if adapter_m != null else []
		model = str(ms[0]) if not ms.is_empty() else "default"
	req2["model"] = model
	var ttype_for_out := str(req2.get("task_type", ""))
	if str(req2.get("output_path", "")) == "":
		if ttype_for_out == "image_to_3d":
			req2["output_path"] = OUTPUT_3D_DIR.path_join("%s.glb" % tid)
		else:
			req2["output_path"] = OUTPUT_DIR.path_join("%s.png" % tid)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(str(req2["output_path"]).get_base_dir()))
	var task := {
		"id": tid, "state": "queued", "provider": pid, "provider_name": display_name(pid), "model": model,
		"task_type": str(req2.get("task_type", "")),
		"prompt": str(req2.get("prompt", "")), "negative_prompt": str(req2.get("negative_prompt", "")),
		"reference_images": (req2.get("reference_images", []) as Array).duplicate(),
		"params": (req2.get("params", {}) as Dictionary).duplicate(true),
		"meta": (req2.get("meta", {}) as Dictionary).duplicate(true),
		"output_path": str(req2["output_path"]),
		"request": req2,
		"progress": 0.0, "message": "排队中", "result": {}, "error": {},
		"attempts": 0, "max_retries": int(settings.get("max_retries", 1)),
		"created": Time.get_datetime_string_from_system(false, false), "finished": "", "logs": [],
	}
	_tasks[tid] = task
	_task_order.append(tid)
	_hosts[tid] = host
	_emit_state(tid)
	_run_task(tid)
	return {"ok": true, "task_id": tid, "task": _summary(tid)}


func _run_task(tid: String) -> void:
	if not _tasks.has(tid):
		return
	var task: Dictionary = _tasks[tid]
	if str(task.get("state", "")) == "cancelled":
		return
	var host: Node = _hosts.get(tid, null)
	if host == null or not is_instance_valid(host):
		_mark_failed(tid, "internal", "AI 调用层宿主节点已销毁，任务无法继续。下一步：重新打开 AI 窗口再提交。")
		return
	var adapter: RefCounted = get_adapter(str(task.get("provider", "")))
	if adapter == null:
		_mark_failed(tid, "adapter_missing", "找不到适配器：%s。下一步：在 AI 设置里重新选择服务商。" % str(task.get("provider", "")))
		return
	task["state"] = "running"
	task["attempts"] = int(task.get("attempts", 0)) + 1
	task["progress"] = 0.02
	task["message"] = "第 %d 次尝试，准备请求…" % int(task["attempts"])
	_tasks[tid] = task
	_emit_state(tid)
	task_progress.emit(tid, 0.02, str(task["message"]))
	var token := {"cancelled": false, "http": null}
	task["_token"] = token
	_tasks[tid] = task
	var callbacks := {
		"progress": func(p: float, msg: String): _on_adapter_progress(tid, token, p, msg),
		"done": func(result: Dictionary): _on_adapter_done(tid, token, result),
		"failed": func(code: String, msg: String): _on_adapter_failed(tid, token, code, msg),
		"cancelled": func(): _on_adapter_cancelled(tid, token),
	}
	adapter.call("run", (task["request"] as Dictionary).duplicate(true), {"host": host, "token": token, "callbacks": callbacks})


func _is_active(tid: String, token: Dictionary) -> bool:
	if not _tasks.has(tid):
		return false
	var task: Dictionary = _tasks[tid]
	if bool(token.get("cancelled", false)):
		return false
	var st := str(task.get("state", ""))
	if st != "running":
		return false
	return task.get("_token", null) == token


func _on_adapter_progress(tid: String, token: Dictionary, p: float, msg: String) -> void:
	if not _is_active(tid, token):
		return
	var task: Dictionary = _tasks[tid]
	task["progress"] = clampf(p, 0.0, 1.0)
	task["message"] = msg
	_tasks[tid] = task
	task_progress.emit(tid, float(task["progress"]), msg)


func _on_adapter_done(tid: String, token: Dictionary, result: Dictionary) -> void:
	if not _is_active(tid, token):
		return
	var task: Dictionary = _tasks[tid]
	var res: Dictionary = result.duplicate(true)
	res["task_id"] = tid
	res["provider"] = str(task.get("provider", ""))
	res["model"] = str(task.get("model", ""))
	res["task_type"] = str(task.get("task_type", ""))
	res["prompt"] = str(task.get("prompt", ""))
	res["negative_prompt"] = str(task.get("negative_prompt", ""))
	res["meta"] = (task.get("meta", {}) as Dictionary).duplicate(true)
	res["output_path"] = str(task.get("output_path", ""))
	res["created"] = str(task.get("created", ""))
	res["simulated"] = bool(res.get("simulated", str(task.get("provider", "")) == "mock"))
	task["result"] = res
	task["state"] = "succeeded"
	task["progress"] = 1.0
	task["message"] = str(res.get("note", "完成"))
	task["finished"] = Time.get_datetime_string_from_system(false, false)
	_tasks[tid] = task
	_emit_state(tid)
	task_progress.emit(tid, 1.0, str(task["message"]))
	task_finished.emit(tid, res.duplicate(true))


func _on_adapter_failed(tid: String, token: Dictionary, code: String, msg: String) -> void:
	if not _is_active(tid, token):
		return
	var task: Dictionary = _tasks[tid]
	var log_arr: Array = task.get("logs", [])
	log_arr.append({"attempt": int(task.get("attempts", 1)), "code": code, "message": msg})
	task["logs"] = log_arr
	if int(task.get("attempts", 1)) <= int(task.get("max_retries", 0)):
		task["state"] = "retrying"
		task["message"] = "第 %d 次失败：%s ｜ 正在自动重试…" % [int(task.get("attempts", 1)), msg]
		task["progress"] = 0.0
		_tasks[tid] = task
		_emit_state(tid)
		task_progress.emit(tid, 0.0, str(task["message"]))
		_retry_later(tid)
		return
	_mark_failed(tid, code, msg)


func _retry_later(tid: String) -> void:
	var host: Node = _hosts.get(tid, null)
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		_mark_failed(tid, "internal", "重试等待时宿主节点不可用。下一步：重新打开 AI 窗口再提交。")
		return
	await host.get_tree().create_timer(0.35).timeout
	if not _tasks.has(tid):
		return
	var task: Dictionary = _tasks[tid]
	if str(task.get("state", "")) != "retrying":
		return
	_run_task(tid)


func _mark_failed(tid: String, code: String, msg: String) -> void:
	if not _tasks.has(tid):
		return
	var task: Dictionary = _tasks[tid]
	task["state"] = "failed"
	task["error"] = {"code": code, "message": msg}
	task["message"] = msg
	task["finished"] = Time.get_datetime_string_from_system(false, false)
	_tasks[tid] = task
	_emit_state(tid)
	task_failed.emit(tid, {"code": code, "message": msg})


func _on_adapter_cancelled(tid: String, token: Dictionary) -> void:
	if not _tasks.has(tid):
		return
	var task: Dictionary = _tasks[tid]
	if bool(token.get("cancelled", false)) or str(task.get("state", "")) in ["running", "retrying", "queued"]:
		if str(task.get("state", "")) != "cancelled":
			cancel_task(tid)


func cancel_task(tid: String) -> Dictionary:
	if not _tasks.has(tid):
		return {"ok": false, "error": "找不到任务 %s" % tid}
	var task: Dictionary = _tasks[tid]
	var st := str(task.get("state", ""))
	if st in ["succeeded", "failed", "cancelled"]:
		return {"ok": false, "error": "任务已结束（%s），无需取消" % state_label(st)}
	var token: Variant = task.get("_token", null)
	if typeof(token) == TYPE_DICTIONARY:
		(token as Dictionary)["cancelled"] = true
		var h: Variant = (token as Dictionary).get("http", null)
		if h != null and is_instance_valid(h) and (h as Node).has_method("cancel_request"):
			(h as Node).call("cancel_request")
	task["state"] = "cancelled"
	task["message"] = "已取消"
	task["finished"] = Time.get_datetime_string_from_system(false, false)
	_tasks[tid] = task
	_emit_state(tid)
	task_cancelled.emit(tid)
	return {"ok": true, "task_id": tid}


func retry_task(tid: String, host: Node = null) -> Dictionary:
	if not _tasks.has(tid):
		return {"ok": false, "error": "找不到任务 %s" % tid}
	var old: Dictionary = _tasks[tid]
	if not (str(old.get("state", "")) in ["failed", "cancelled"]):
		return {"ok": false, "error": "只有失败或已取消的任务可以重试；当前状态：%s" % state_label(str(old.get("state", "")))}
	var use_host: Node = host if host != null else _hosts.get(tid, null)
	var req: Dictionary = (old.get("request", {}) as Dictionary).duplicate(true)
	var res: Dictionary = submit(req, use_host)
	if bool(res.get("ok", false)):
		res["retry_of"] = tid
	return res


func state_label(state: String) -> String:
	match state:
		"queued": return "排队中"
		"running": return "进行中"
		"retrying": return "自动重试中"
		"succeeded": return "已完成"
		"failed": return "失败"
		"cancelled": return "已取消"
	return state


func _emit_state(tid: String) -> void:
	if not _tasks.has(tid):
		return
	task_state_changed.emit(tid, str(_tasks[tid].get("state", "")), _summary(tid))


func _summary(tid: String) -> Dictionary:
	if not _tasks.has(tid):
		return {}
	var t: Dictionary = _tasks[tid]
	var res: Dictionary = t.get("result", {})
	return {
		"id": tid, "state": str(t.get("state", "")), "state_label": state_label(str(t.get("state", ""))),
		"provider": str(t.get("provider", "")), "provider_name": str(t.get("provider_name", "")),
		"model": str(t.get("model", "")), "task_type": str(t.get("task_type", "")),
		"task_type_label": str(TASK_TYPE_LABELS.get(str(t.get("task_type", "")), str(t.get("task_type", "")))),
		"progress": float(t.get("progress", 0.0)), "message": str(t.get("message", "")),
		"error": (t.get("error", {}) as Dictionary).duplicate(true),
		"attempts": int(t.get("attempts", 0)), "max_retries": int(t.get("max_retries", 0)),
		"created": str(t.get("created", "")), "finished": str(t.get("finished", "")),
		"result": _sanitize_result(res), "meta": (t.get("meta", {}) as Dictionary).duplicate(true),
		"output_path": str(t.get("output_path", "")),
	}


func _sanitize_result(r: Dictionary) -> Dictionary:
	var out: Dictionary = r.duplicate(true)
	out.erase("provider_config")
	return out


func get_task(tid: String) -> Dictionary:
	if not _tasks.has(tid):
		return {}
	var s: Dictionary = _summary(tid)
	var t: Dictionary = _tasks[tid]
	var req: Dictionary = (t.get("request", {}) as Dictionary).duplicate(true)
	if typeof(req.get("provider_config", null)) == TYPE_DICTIONARY:
		var cfg: Dictionary = (req["provider_config"] as Dictionary).duplicate(true)
		cfg["api_key"] = Settings.mask_key(str(cfg.get("api_key", "")))
		req["provider_config"] = cfg
	s["request"] = req
	s["logs"] = (t.get("logs", []) as Array).duplicate(true)
	return s


func list_tasks() -> Array:
	var out: Array = []
	var i := _task_order.size() - 1
	while i >= 0:
		out.append(_summary(_task_order[i]))
		i -= 1
	return out