@tool
extends RefCounted
class_name CsResult
## CharacterStudio v2.2 · 统一返回结构 {ok, code, message, data, log}
## 旧字段（error/output/...）保留在平铺字典里兼容旧调用；新代码可用 normalize() 读取统一字段。

const CODES := {
	"ok": "ok",
	"tool_missing": "tool_missing",
	"sculta_failed": "sculta_failed",
	"hullyeah_failed": "hullyeah_failed",
	"bonedry_failed": "bonedry_failed",
	"bake_missing_source": "bake_missing_source",
	"sheet_too_large": "sheet_too_large",
	"bake_failed": "bake_failed",
	"invalid_args": "invalid_args",
	"io_failed": "io_failed",
	"cancelled": "cancelled",
}


static func ok(data: Dictionary = {}, message: String = "ok", log: String = "") -> Dictionary:
	var out := {"ok": true, "code": "ok", "message": message, "data": data, "log": log}
	return out


static func fail(code: String, message: String, data: Dictionary = {}, log: String = "") -> Dictionary:
	return {"ok": false, "code": code, "message": message, "data": data, "log": log}


## 把旧式 {ok, error, output, ...} 字典补上 code/message/data/log 字段（原地修改并返回）
static func normalize(res: Dictionary, default_code: String = "bake_failed") -> Dictionary:
	var is_ok := bool(res.get("ok", false))
	if not res.has("code"):
		var err_s := str(res.get("error", ""))
		if err_s == "":
			err_s = default_code
		res["code"] = "ok" if is_ok else _guess_code(err_s)
	if not res.has("message"):
		res["message"] = "ok" if is_ok else str(res.get("error", res.get("message", "操作失败")))
	if not res.has("data"):
		res["data"] = res.duplicate(false)
	if not res.has("log"):
		res["log"] = str(res.get("output", res.get("log", "")))
	return res


static func _guess_code(err: String) -> String:
	var e := err.to_lower()
	if e.contains("未安装") or e.contains("找不到") and (e.contains("exe") or e.contains("node") or e.contains("工具")):
		return "tool_missing"
	if e.contains("未找到") and (e.contains("模型") or e.contains("3d")):
		return "bake_missing_source"
	if e.contains("8192"):
		return "sheet_too_large"
	if e.contains("sculta"):
		return "sculta_failed"
	if e.contains("hullyeah"):
		return "hullyeah_failed"
	if e.contains("bonedry"):
		return "bonedry_failed"
	if e.contains("取消"):
		return "cancelled"
	return "invalid_args" if e != "" else "bake_failed"