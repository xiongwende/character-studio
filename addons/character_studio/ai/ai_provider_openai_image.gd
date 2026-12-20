@tool
extends RefCounted
class_name CsAiProviderOpenAIImage
## CharacterStudio v2.5 · B1 OpenAI 兼容适配器（真实联网，可选）
## 支持：text2image（POST /images/generations）、prompt_polish（POST /chat/completions）。
## 只要服务商提供 OpenAI 兼容地址（Base URL，例如 https://api.openai.com/v1 或代理地址）即可接入；
## 密钥只在内存与 user://character_studio_ai.json 中，不写入工程、不写入日志。

const ID := "openai_image"
const DISPLAY_NAME := "OpenAI 兼容图片接口（真实联网）"
const CAPABILITIES: Array[String] = ["text2image", "prompt_polish"]
const MODELS: Array[String] = ["gpt-image-1", "dall-e-3", "dall-e-2"]


func id() -> String:
	return ID


func display_name() -> String:
	return DISPLAY_NAME


func capabilities() -> Array:
	return CAPABILITIES.duplicate()


func list_models() -> Array:
	return MODELS.duplicate()


func run(request: Dictionary, ctx: Dictionary) -> void:
	_run_async(request, ctx)


static func build_chat_body(model: String, prompt: String, negative: String) -> Dictionary:
	var user_txt := prompt
	if negative.strip_edges() != "":
		user_txt += "\n\n需要避免的内容：" + negative.strip_edges()
	return {
		"model": model,
		"messages": [
			{"role": "system", "content": "你是游戏美术提示词润色助手。把用户的中文/英文提示词改写成更清晰、可执行、适合图像生成模型的英文或中文提示词；保留原意，不要添加品牌、水印或真实人物姓名。"},
			{"role": "user", "content": user_txt},
		],
		"temperature": 0.6,
	}


static func build_image_body(model: String, prompt: String, negative: String, size: String) -> Dictionary:
	var final_prompt := prompt.strip_edges()
	if negative.strip_edges() != "":
		final_prompt += "\n\nAvoid / negative prompt: " + negative.strip_edges()
	return {"model": model, "prompt": final_prompt, "size": size, "n": 1}


static func format_http_error(status: int, body_text: String) -> Dictionary:
	var j := JSON.new()
	var parsed: Variant = null
	if j.parse(body_text) == OK:
		parsed = j.data
	var em := _extract_error(parsed)
	if em == "":
		em = body_text.strip_edges().substr(0, 180)
	var hint := "检查 API Key 是否有效、额度是否足够、模型名是否填写正确。"
	if status == 401 or status == 403:
		hint = "密钥无效或没有权限：请重新复制 API Key（注意不要带多余空格）。"
	elif status == 404:
		hint = "接口地址或模型不存在：确认 Base URL 是否以 /v1 结尾，以及模型名是否受支持。"
	elif status == 429:
		hint = "请求太频繁或额度不足：稍后点重试，或检查账户额度。"
	elif status >= 500:
		hint = "服务商暂时故障：稍后点重试。"
	return {"ok": false, "code": "http_%d" % status, "message": "AI 服务返回错误（HTTP %d）：%s %s" % [status, em if em != "" else "无详细说明", hint]}


static func parse_image_payload(parsed: Variant) -> Dictionary:
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "code": "bad_response", "message": "服务返回的不是 JSON 对象。下一步：确认 Base URL 是 OpenAI 兼容地址（通常以 /v1 结尾）。"}
	var d: Dictionary = parsed
	var data: Array = d.get("data", []) if typeof(d.get("data", [])) == TYPE_ARRAY else []
	if data.is_empty() or typeof(data[0]) != TYPE_DICTIONARY:
		var em := _extract_error(d)
		return {"ok": false, "code": "bad_response", "message": "服务没有返回图片数据%s。下一步：检查模型名是否支持 /images/generations 接口。" % [("：" + em) if em != "" else ""]}
	var item: Dictionary = data[0]
	if str(item.get("b64_json", "")) != "":
		return {"ok": true, "kind": "b64", "b64_json": str(item["b64_json"]), "url": "", "revised_prompt": str(item.get("revised_prompt", "")), "usage": d.get("usage", {})}
	if str(item.get("url", "")) != "":
		return {"ok": true, "kind": "url", "b64_json": "", "url": str(item["url"]), "revised_prompt": str(item.get("revised_prompt", "")), "usage": d.get("usage", {})}
	return {"ok": false, "code": "bad_response", "message": "服务返回的图片条目里既没有 b64_json 也没有 url。下一步：检查 Base URL 与模型是否兼容 OpenAI Images API。"}


static func parse_chat_payload(parsed: Variant) -> Dictionary:
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "code": "bad_response", "message": "服务返回的不是 JSON 对象。下一步：确认 Base URL 是否包含 /v1，以及该服务是否兼容 OpenAI Chat Completions 接口。"}
	var d: Dictionary = parsed
	var choices: Array = d.get("choices", []) if typeof(d.get("choices", [])) == TYPE_ARRAY else []
	if choices.is_empty() or typeof(choices[0]) != TYPE_DICTIONARY:
		var em := _extract_error(d)
		return {"ok": false, "code": "bad_response", "message": "服务没有返回润色文本%s。下一步：检查润色用文本模型名是否可用。" % [("：" + em) if em != "" else ""]}
	var msg: Variant = (choices[0] as Dictionary).get("message", {})
	var content := str((msg as Dictionary).get("content", "")) if typeof(msg) == TYPE_DICTIONARY else ""
	if content.strip_edges() == "":
		return {"ok": false, "code": "empty_response", "message": "服务返回了空白润色文本。下一步：点重试，或检查文本模型是否支持对话。"}
	return {"ok": true, "text": content.strip_edges(), "usage": d.get("usage", {})}


func _run_async(request: Dictionary, ctx: Dictionary) -> void:
	var cb: Dictionary = ctx.get("callbacks", {})
	var token: Dictionary = ctx.get("token", {})
	var host: Node = ctx.get("host", null)
	if host == null or not is_instance_valid(host):
		_fail(cb, "internal", "OpenAI 兼容适配器缺少宿主节点")
		return
	var cfg: Dictionary = request.get("provider_config", {})
	var base := str(cfg.get("base_url", "")).strip_edges().trim_suffix("/")
	var key := str(cfg.get("api_key", "")).strip_edges()
	if base == "" or key == "":
		_fail(cb, "config", "还没有填写 OpenAI 兼容接口的 Base URL 或 API Key。下一步：在「AI 生成 → 服务商与密钥」里填好并点保存；不想联网就在上面切换「本地模拟器」。")
		return
	if not (base.begins_with("http://") or base.begins_with("https://")):
		_fail(cb, "config", "Base URL 必须以 http:// 或 https:// 开头（例如 https://api.openai.com/v1）。下一步：在 AI 设置里改成服务商文档给的地址。")
		return
	var timeout := maxf(15.0, float(cfg.get("timeout_sec", 120)))
	var ttype := str(request.get("task_type", "text2image"))
	var t0 := Time.get_ticks_msec()
	_progress(cb, 0.12, "正在连接 %s …" % base)
	if ttype == "prompt_polish":
		var model_txt := str(cfg.get("text_model", "gpt-4o-mini"))
		if model_txt.strip_edges() == "":
			model_txt = "gpt-4o-mini"
		var neg_txt := str(request.get("negative_prompt", "")).strip_edges()
		var body_txt: Dictionary = build_chat_body(model_txt, str(request.get("prompt", "")), neg_txt)
		var r_txt: Dictionary = await _post_json(host, base + "/chat/completions", key, body_txt, token, timeout)
		if bool(r_txt.get("cancelled", false)):
			_cancelled(cb)
			return
		if not bool(r_txt.get("ok", false)):
			_fail(cb, str(r_txt.get("code", "network")), str(r_txt.get("message", "请求失败")))
			return
		var pt: Dictionary = parse_chat_payload(r_txt.get("json", null))
		if not bool(pt.get("ok", false)):
			_fail(cb, str(pt.get("code", "bad_response")), str(pt.get("message", "服务返回异常")) + "（当前文本模型：%s）" % model_txt)
			return
		var content := str(pt.get("text", ""))
		_progress(cb, 1.0, "提示词润色完成")
		if cb.has("done"):
			(cb["done"] as Callable).call({
				"ok": true, "text": content, "image_path": "", "provider": ID, "model": model_txt,
				"task_type": ttype, "simulated": false, "elapsed_ms": Time.get_ticks_msec() - t0,
				"usage": pt.get("usage", {}),
			})
		return

	# text2image
	var model := str(cfg.get("model", "gpt-image-1")).strip_edges()
	if model == "":
		model = "gpt-image-1"
	var params: Dictionary = request.get("params", {})
	var size := str(params.get("size", cfg.get("size", "1024x1024")))
	var prompt := str(request.get("prompt", "")).strip_edges()
	if prompt == "":
		_fail(cb, "bad_request", "提示词为空：先回到提示词卡复制内容，或在 AI 窗口里填一句你想要的画面。")
		return
	var neg := str(request.get("negative_prompt", "")).strip_edges()
	var body: Dictionary = build_image_body(model, prompt, neg, size)
	var r: Dictionary = await _post_json(host, base + "/images/generations", key, body, token, timeout)
	if bool(r.get("cancelled", false)):
		_cancelled(cb)
		return
	if not bool(r.get("ok", false)):
		_fail(cb, str(r.get("code", "network")), str(r.get("message", "请求失败")))
		return
	var pp: Dictionary = parse_image_payload(r.get("json", null))
	if not bool(pp.get("ok", false)):
		_fail(cb, str(pp.get("code", "bad_response")), str(pp.get("message", "服务返回异常")) + "（当前模型：%s）" % model)
		return
	var src_bytes := PackedByteArray()
	if str(pp.get("kind", "")) == "b64":
		src_bytes = Marshalls.base64_to_raw(str(pp.get("b64_json", "")))
	elif str(pp.get("kind", "")) == "url":
		_progress(cb, 0.88, "图片已生成，正在下载结果…")
		var dl: Dictionary = await _get_bytes(host, str(pp.get("url", "")), token, timeout)
		if bool(dl.get("cancelled", false)):
			_cancelled(cb)
			return
		if not bool(dl.get("ok", false)):
			_fail(cb, "download_failed", str(dl.get("message", "图片下载失败")))
			return
		src_bytes = dl.get("bytes", PackedByteArray())
	if src_bytes.is_empty():
		_fail(cb, "bad_response", "服务返回的图片数据为空。下一步：点重试，或换一个兼容模型/服务商。")
		return
	_progress(cb, 0.94, "正在保存结果图…")
	var out_path := str(request.get("output_path", "res://build/stage_studio/exports/prompts/ai_results/openai.png"))
	var save := _save_image(src_bytes, out_path)
	if not bool(save.get("ok", false)):
		_fail(cb, "save_failed", str(save.get("message", "保存结果图失败")))
		return
	_progress(cb, 1.0, "图片已保存：" + out_path.get_file())
	if cb.has("done"):
		(cb["done"] as Callable).call({
			"ok": true, "image_path": out_path, "text": "", "provider": ID, "model": model, "task_type": ttype,
			"simulated": false, "width": int(save.get("width", 0)), "height": int(save.get("height", 0)),
			"elapsed_ms": Time.get_ticks_msec() - t0, "revised_prompt": str(pp.get("revised_prompt", "")),
			"usage": pp.get("usage", {}),
		})


func _progress(cb: Dictionary, p: float, msg: String) -> void:
	if cb.has("progress"):
		(cb["progress"] as Callable).call(p, msg)


func _fail(cb: Dictionary, code: String, msg: String) -> void:
	if cb.has("failed"):
		(cb["failed"] as Callable).call(code, msg)


func _cancelled(cb: Dictionary) -> void:
	if cb.has("cancelled"):
		(cb["cancelled"] as Callable).call()


func _headers(key: String) -> PackedStringArray:
	return PackedStringArray(["Content-Type: application/json", "Authorization: Bearer " + key])


func _post_json(host: Node, url: String, key: String, body: Dictionary, token: Dictionary, timeout: float) -> Dictionary:
	if bool(token.get("cancelled", false)):
		return {"ok": false, "cancelled": true}
	var http := HTTPRequest.new()
	http.timeout = timeout
	host.add_child(http)
	token["http"] = http
	var err := http.request(url, _headers(key), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		_clean_http(token)
		return {"ok": false, "code": "network", "message": "无法发起网络请求（错误码 %d）。下一步：检查 Base URL 是否写对、网络是否可用，或改用本地模拟器。" % err}
	var arr: Array = await http.request_completed
	_clean_http(token)
	if bool(token.get("cancelled", false)):
		return {"ok": false, "cancelled": true}
	var res_code := int(arr[0])
	var status := int(arr[1])
	var raw: PackedByteArray = arr[3] if arr.size() > 3 else PackedByteArray()
	if res_code != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": "network", "message": "网络请求失败（结果码 %d）。下一步：检查网络/代理/Base URL，或换本地模拟器先跑通流程。" % res_code}
	var text := raw.get_string_from_utf8()
	if status < 200 or status >= 300:
		return format_http_error(status, text)
	var j := JSON.new()
	var parsed: Variant = null
	if j.parse(text) == OK:
		parsed = j.data
	return {"ok": true, "json": parsed, "status": status}


func _get_bytes(host: Node, url: String, token: Dictionary, timeout: float) -> Dictionary:
	if bool(token.get("cancelled", false)):
		return {"ok": false, "cancelled": true}
	var http := HTTPRequest.new()
	http.timeout = timeout
	host.add_child(http)
	token["http"] = http
	var err := http.request(url, PackedStringArray(), HTTPClient.METHOD_GET)
	if err != OK:
		_clean_http(token)
		return {"ok": false, "message": "无法下载图片 URL（错误码 %d）。下一步：重试，或让服务直接返回 b64_json。" % err}
	var arr: Array = await http.request_completed
	_clean_http(token)
	if bool(token.get("cancelled", false)):
		return {"ok": false, "cancelled": true}
	var code := int(arr[0])
	var status := int(arr[1])
	var bytes: PackedByteArray = arr[3] if arr.size() > 3 else PackedByteArray()
	if code != HTTPRequest.RESULT_SUCCESS or status < 200 or status >= 300:
		return {"ok": false, "message": "下载结果图失败（网络码 %d / HTTP %d）。下一步：重试，或换返回 b64_json 的模型。" % [code, status]}
	return {"ok": true, "bytes": bytes}


func _clean_http(token: Dictionary) -> void:
	var h: Variant = token.get("http", null)
	if h != null and is_instance_valid(h):
		(h as Node).queue_free()
	token["http"] = null


static func _extract_error(parsed: Variant) -> String:
	if typeof(parsed) != TYPE_DICTIONARY:
		return ""
	var d: Dictionary = parsed
	if typeof(d.get("error", null)) == TYPE_DICTIONARY:
		var ed: Dictionary = d["error"]
		return str(ed.get("message", ed.get("code", "")))
	if d.has("message"):
		return str(d["message"])
	return ""


func _save_image(bytes: PackedByteArray, out_res: String) -> Dictionary:
	var img := Image.new()
	var ok := img.load_png_from_buffer(bytes)
	if ok != OK:
		ok = img.load_jpg_from_buffer(bytes)
	if ok != OK:
		ok = img.load_webp_from_buffer(bytes)
	if ok != OK or img.is_empty():
		return {"ok": false, "message": "服务返回的图片数据无法识别为 PNG/JPG/WebP。下一步：检查服务商是否返回了错误页面或 HTML。"}
	var abs_out := ProjectSettings.globalize_path(out_res)
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var err := OK
	if out_res.to_lower().ends_with(".jpg") or out_res.to_lower().ends_with(".jpeg"):
		err = img.save_jpg(abs_out, 0.92)
	else:
		err = img.save_png(abs_out)
	if err != OK:
		return {"ok": false, "message": "结果图写入失败（错误码 %d）：%s。下一步：检查目录权限或磁盘空间。" % [err, out_res]}
	return {"ok": true, "width": img.get_width(), "height": img.get_height()}