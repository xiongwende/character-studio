@tool
extends RefCounted
class_name CsAiSettings
## CharacterStudio v2.5 · T5 AI 通用接口设置（B1）
## 密钥与地址保存在 user://character_studio_ai.json，不进工程目录、不进发布包。

const DEFAULT_DATA_PATH := "user://character_studio_ai.json"
const PROVIDER_IDS: Array[String] = ["mock", "openai_image"]
const SIZES: Array[String] = ["512x512", "768x768", "1024x1024", "1024x1536", "1536x1024"]


static func default_settings() -> Dictionary:
	return {
		"version": 1,
		"provider": "mock",
		"providers": {
			"mock": {
				"display_name": "本地模拟器（不联网 · 跑通流程用）",
				"model": "mock-painter-v1",
				"size": "768x768",
			},
			"openai_image": {
				"display_name": "OpenAI 兼容图片接口（真实联网）",
				"base_url": "https://api.openai.com/v1",
				"api_key": "",
				"model": "gpt-image-1",
				"text_model": "gpt-4o-mini",
				"size": "1024x1024",
				"timeout_sec": 120,
			},
		},
		"max_retries": 1,
		"auto_backfill": true,
		"auto_write_slot": false,
	}


static func normalize(raw: Variant) -> Dictionary:
	var out := default_settings()
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	if str(d.get("provider", "")) != "":
		out["provider"] = str(d["provider"])
	if typeof(d.get("providers", null)) == TYPE_DICTIONARY:
		for pid in (d["providers"] as Dictionary).keys():
			if not (out["providers"] as Dictionary).has(str(pid)):
				(out["providers"] as Dictionary)[str(pid)] = {}
			var dst: Dictionary = (out["providers"] as Dictionary)[str(pid)]
			var src: Variant = d["providers"][pid]
			if typeof(src) == TYPE_DICTIONARY:
				for k in (src as Dictionary).keys():
					if str(k) == "api_key" or typeof(src[k]) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]:
						dst[str(k)] = src[k]
	out["max_retries"] = clampi(int(d.get("max_retries", out["max_retries"])), 0, 3)
	out["auto_backfill"] = bool(d.get("auto_backfill", out["auto_backfill"]))
	out["auto_write_slot"] = bool(d.get("auto_write_slot", out["auto_write_slot"]))
	return out


static func _abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func load_settings(path: String = DEFAULT_DATA_PATH) -> Dictionary:
	var ap := _abs(path)
	if not FileAccess.file_exists(ap):
		return default_settings()
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(ap)) != OK:
		return default_settings()
	return normalize(j.data)


static func save_settings(st: Dictionary, path: String = DEFAULT_DATA_PATH) -> Dictionary:
	var ap := _abs(path)
	DirAccess.make_dir_recursive_absolute(ap.get_base_dir())
	var f := FileAccess.open(ap, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入 AI 设置（错误码 %d）：%s" % [FileAccess.get_open_error(), path]}
	f.store_string(JSON.stringify(normalize(st), "  ", false) + "\n")
	f.close()
	return {"ok": true, "error": "", "path": path}


static func mask_key(key: String) -> String:
	var k := key.strip_edges()
	if k == "":
		return "（未填）"
	if k.length() <= 8:
		return "••••" + k.substr(maxi(0, k.length() - 2))
	return k.substr(0, 3) + "••••••••" + k.substr(k.length() - 4)