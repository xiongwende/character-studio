@tool
extends Node
class_name CsToolUpdateNet
## CharacterStudio v2.3 · 工具更新网络访问（HTTPRequest 协程封装）
## 只负责 HTTPS GET JSON 与下载文件；白名单与摘要校验由 CsToolUpdateManager 负责。
## UI 打开工具自检弹窗时进入场景树；测试可关闭自动联网，改用本地数据直接调 manager。

const HEADERS := [
	"User-Agent: CharacterStudio/2.3 (Godot)",
	"Accept: application/vnd.github+json, application/json",
]


func fetch_json(url: String, timeout_s: float = 20.0) -> Dictionary:
	if not url.begins_with("https://"):
		return {"ok": false, "status": 0, "data": null, "error": "仅允许 https 地址"}
	if not is_inside_tree():
		return {"ok": false, "status": 0, "data": null, "error": "网络节点未挂载到场景树"}
	var http := HTTPRequest.new()
	http.timeout = timeout_s
	add_child(http)
	var err := http.request(url, PackedStringArray(HEADERS), HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		return {"ok": false, "status": 0, "data": null, "error": "无法发起请求（错误码 %d）" % err}
	var res: Array = await http.request_completed
	http.queue_free()
	var result_code := int(res[0])
	var status := int(res[1])
	var body: PackedByteArray = res[3] if typeof(res[3]) == TYPE_PACKED_BYTE_ARRAY else PackedByteArray()
	if result_code != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": status, "data": null, "error": "网络请求失败（result=%d）" % result_code}
	if status < 200 or status >= 300:
		return {"ok": false, "status": status, "data": null, "error": "HTTP %d" % status}
	var text := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY and typeof(parsed) != TYPE_ARRAY:
		return {"ok": false, "status": status, "data": null, "error": "上游返回的不是 JSON"}
	return {"ok": true, "status": status, "data": parsed, "error": ""}


func download_file(url: String, abs_dest: String, timeout_s: float = 180.0) -> Dictionary:
	if not url.begins_with("https://"):
		return {"ok": false, "status": 0, "path": abs_dest, "bytes": 0, "error": "仅允许 https 地址"}
	if not is_inside_tree():
		return {"ok": false, "status": 0, "path": abs_dest, "bytes": 0, "error": "网络节点未挂载到场景树"}
	DirAccess.make_dir_recursive_absolute(abs_dest.get_base_dir())
	if FileAccess.file_exists(abs_dest):
		DirAccess.remove_absolute(abs_dest)
	var http := HTTPRequest.new()
	http.timeout = timeout_s
	add_child(http)
	http.download_file = abs_dest
	var err := http.request(url, PackedStringArray(HEADERS), HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		return {"ok": false, "status": 0, "path": abs_dest, "bytes": 0, "error": "无法发起下载（错误码 %d）" % err}
	var res: Array = await http.request_completed
	http.queue_free()
	var result_code := int(res[0])
	var status := int(res[1])
	if result_code != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": status, "path": abs_dest, "bytes": 0, "error": "下载失败（result=%d）" % result_code}
	if status < 200 or status >= 300:
		return {"ok": false, "status": status, "path": abs_dest, "bytes": 0, "error": "HTTP %d" % status}
	if not FileAccess.file_exists(abs_dest):
		return {"ok": false, "status": status, "path": abs_dest, "bytes": 0, "error": "下载完成但文件不存在"}
	var bytes := FileAccess.get_file_as_bytes(abs_dest).size()
	return {"ok": bytes > 0, "status": status, "path": abs_dest, "bytes": bytes, "error": "" if bytes > 0 else "下载文件为空"}