@tool
extends RefCounted
class_name CsVectorStore
## CharacterStudio v2.6 · 矢量设定资产存储（vector_store.gd）
## 每个资产一个目录：build/stage_studio/vector3d/<asset_id>/
##   source/blank_template.svg、source/sheet.svg、views/*.png、model/model.glb、manifest.json

const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const VectorTemplate := preload("res://addons/character_studio/vector3d/vector_template.gd")
const VectorCheck := preload("res://addons/character_studio/vector3d/vector_check.gd")

var root_dir := CsPaths.VECTOR3D_ROOT


func _init(p_root: String = "") -> void:
	if p_root != "":
		root_dir = p_root


func _now() -> String:
	return Time.get_datetime_string_from_system(false, false)


static func _valid_id(asset_id: String) -> bool:
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9_\\-]+$")
	return re.search(asset_id) != null


static func _abs(p: String) -> String:
	return CsPaths.abs_path(p)


func asset_dir(asset_id: String) -> String:
	return root_dir.path_join(asset_id)


func manifest_path(asset_id: String) -> String:
	return asset_dir(asset_id).path_join("manifest.json")


func source_dir(asset_id: String) -> String:
	return asset_dir(asset_id).path_join("source")


func svg_path(asset_id: String) -> String:
	return source_dir(asset_id).path_join("sheet.svg")


func blank_template_path(asset_id: String) -> String:
	return source_dir(asset_id).path_join("blank_template.svg")


func views_dir(asset_id: String) -> String:
	return asset_dir(asset_id).path_join("views")


func view_path(asset_id: String, view: String) -> String:
	return views_dir(asset_id).path_join("%s.png" % view)


func clean_sheet_path(asset_id: String) -> String:
	return views_dir(asset_id).path_join("clean_sheet.png")


func model_dir(asset_id: String) -> String:
	return asset_dir(asset_id).path_join("model")


func model_path(asset_id: String) -> String:
	return model_dir(asset_id).path_join("model.glb")


func list_assets() -> Array:
	var out: Array = []
	var abs_root := _abs(root_dir)
	if not DirAccess.dir_exists_absolute(abs_root):
		return out
	var d := DirAccess.open(abs_root)
	if d == null:
		return out
	for name in d.get_directories():
		var m := load_asset(name)
		if not m.is_empty():
			out.append(m)
	out.sort_custom(func(a, b):
		var ua := str((a as Dictionary).get("updated_at", ""))
		var ub := str((b as Dictionary).get("updated_at", ""))
		if ua == ub:
			return str((a as Dictionary).get("asset_id", "")) < str((b as Dictionary).get("asset_id", ""))
		return ua > ub
	)
	return out


func load_asset(asset_id: String) -> Dictionary:
	if asset_id == "" or not _valid_id(asset_id):
		return {}
	var p := _abs(manifest_path(asset_id))
	if not FileAccess.file_exists(p):
		return {}
	var txt := FileAccess.get_file_as_string(p)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var m: Dictionary = parsed
	if not m.has("asset_id"):
		m["asset_id"] = asset_id
	return m


func save_asset(m: Dictionary) -> bool:
	var asset_id := str(m.get("asset_id", ""))
	if not _valid_id(asset_id):
		return false
	m["updated_at"] = _now()
	DirAccess.make_dir_recursive_absolute(_abs(asset_dir(asset_id)))
	var f := FileAccess.open(_abs(manifest_path(asset_id)), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(m, "  "))
	f.close()
	return true


## 资产改名：只改显示名（manifest.name），目录 id 保持稳定，不影响已有路径与来源链。
func rename_asset(asset_id: String, new_name: String) -> Dictionary:
	var m := load_asset(asset_id)
	if m.is_empty():
		return {"ok": false, "error": "找不到资产：%s" % asset_id}
	var nm := new_name.strip_edges()
	if nm == "":
		return {"ok": false, "error": "资产名称不能为空"}
	if nm.length() > 40:
		return {"ok": false, "error": "资产名称建议不超过 40 个字（当前 %d 个）" % nm.length()}
	if nm == str(m.get("name", "")):
		return {"ok": true, "unchanged": true, "asset_id": asset_id, "name": nm, "asset": m}
	m["name"] = nm
	if not save_asset(m):
		return {"ok": false, "error": "写入 manifest 失败，名称未修改"}
	return {"ok": true, "asset_id": asset_id, "name": nm, "asset": load_asset(asset_id)}


func _generate_id(asset_type: String) -> String:
	var prefix := "char" if asset_type == "character" else "obj"
	var stamp := _now().replace("-", "").replace(":", "").replace(" ", "_")
	var base := "%s_%s" % [prefix, stamp]
	var cand := base
	var n := 2
	while FileAccess.file_exists(_abs(manifest_path(cand))):
		cand = "%s_%d" % [base, n]
		n += 1
	return cand


func normalize_source(source: Dictionary) -> Dictionary:
	var out := {
		"kind": str(source.get("kind", "manual")),
		"card_id": str(source.get("card_id", "")),
		"card_title": str(source.get("card_title", "")),
		"values": {},
	}
	var vals: Variant = source.get("values", {})
	if typeof(vals) == TYPE_DICTIONARY:
		out["values"] = (vals as Dictionary).duplicate(true)
	if str(out["kind"]) == "":
		out["kind"] = "manual"
	return out


## 新建资产并写入 manifest；不自动写模板（由 write_template 或面板调用）。
func create_asset(asset_type: String = "character", p_name: String = "", p_target: String = "", p_source: Dictionary = {}, forced_id: String = "") -> Dictionary:
	var at := asset_type if VectorTemplate.REQUIRED_VIEWS.has(asset_type) else "character"
	var target := p_target.strip_edges()
	if target == "":
		target = "sprite" if at == "character" else "model"
	if not (target in ["sprite", "model"]):
		return {"ok": false, "error": "目标类型只能是 sprite（2D 行走图）或 model（真 3D 模型）"}
	var asset_id := forced_id.strip_edges()
	if asset_id == "":
		asset_id = _generate_id(at)
	elif not _valid_id(asset_id):
		return {"ok": false, "error": "资产 id 只能包含字母、数字、下划线和短横线：%s" % asset_id}
	elif FileAccess.file_exists(_abs(manifest_path(asset_id))):
		return {"ok": false, "error": "资产 id 已存在：%s" % asset_id}
	var nm := p_name.strip_edges()
	if nm == "":
		nm = "未命名人物" if at == "character" else "未命名物件"
	var now := _now()
	var m := {
		"schema": 1,
		"asset_id": asset_id,
		"name": nm,
		"asset_type": at,
		"target": target,
		"created_at": now,
		"updated_at": now,
		"source": normalize_source(p_source),
		"template_version": VectorTemplate.TEMPLATE_VERSION,
		"svg": {"path": "", "valid": false, "template_only": false, "views": {}, "errors": [], "warnings": [], "checked_at": ""},
		"exports": {},
		"export_ok": false,
		"exported_at": "",
		"clean_sheet": "",
		"model": {"path": "", "source": "", "simulated": false, "task_id": "", "provider": "", "model": "", "imported_at": "", "size_bytes": 0},
		"chain": [],
	}
	DirAccess.make_dir_recursive_absolute(_abs(source_dir(asset_id)))
	DirAccess.make_dir_recursive_absolute(_abs(views_dir(asset_id)))
	DirAccess.make_dir_recursive_absolute(_abs(model_dir(asset_id)))
	save_asset(m)
	return {"ok": true, "asset_id": asset_id, "asset": load_asset(asset_id)}


## 写入空白模板。若 sheet.svg 已存在且 overwrite=false，只另存 blank_template.svg，保留用户画稿。
func write_template(asset_id: String, overwrite: bool = false) -> Dictionary:
	var m := load_asset(asset_id)
	if m.is_empty():
		return {"ok": false, "error": "找不到资产：%s" % asset_id}
	DirAccess.make_dir_recursive_absolute(_abs(source_dir(asset_id)))
	var svg := VectorTemplate.build_template_svg(str(m.get("asset_type", "character")), str(m.get("name", "")))
	var blank := blank_template_path(asset_id)
	var f0 := FileAccess.open(_abs(blank), FileAccess.WRITE)
	if f0 == null:
		return {"ok": false, "error": "写入空白模板失败：%s" % blank}
	f0.store_string(svg)
	f0.close()
	var target := svg_path(asset_id)
	if FileAccess.file_exists(_abs(target)) and not overwrite:
		return {"ok": true, "asset_id": asset_id, "path": target, "blank_path": blank, "created": false, "message": "已有设定稿，保留原文件；新的空白模板另存到 source/blank_template.svg"}
	var f := FileAccess.open(_abs(target), FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "写入设定稿模板失败：%s" % target}
	f.store_string(svg)
	f.close()
	m["svg"] = {
		"path": target, "valid": false, "template_only": true, "views": {}, "errors": [],
		"warnings": ["空白模板已生成，请去矢量软件里绘制 3D 输入图"], "checked_at": _now(),
	}
	m["exports"] = {}
	m["export_ok"] = false
	m["exported_at"] = ""
	m["clean_sheet"] = ""
	save_asset(m)
	return {"ok": true, "asset_id": asset_id, "path": target, "blank_path": blank, "created": true, "message": "已生成空白模板：%s" % target}


## 导入 SVG（读取源文件 → 检查 → 通过才写入 source/sheet.svg 与 manifest）。
## 重要：检查不通过时绝不覆盖已有画稿，也不清空已有导出图。
func import_svg(asset_id: String, src_path: String) -> Dictionary:
	var m := load_asset(asset_id)
	if m.is_empty():
		return {"ok": false, "error": "找不到资产：%s" % asset_id}
	var src := src_path
	if not (src.begins_with("/") or (src.length() > 2 and src[1] == ":")):
		src = ProjectSettings.globalize_path(src)
	if not FileAccess.file_exists(src):
		return {"ok": false, "error": "找不到 SVG 文件：%s" % src_path}
	if src.get_extension().to_lower() != "svg":
		return {"ok": false, "error": "请选择 .svg 文件（当前：%s）" % src.get_file()}
	var txt := FileAccess.get_file_as_string(src)
	if txt.strip_edges() == "":
		return {"ok": false, "error": "SVG 文件是空的：%s" % src_path}
	var at := str(m.get("asset_type", "character"))
	var chk: Dictionary = VectorCheck.check_svg(txt, at)
	var chk_ok := bool(chk.get("ok", false))
	var prior_svg: Dictionary = m.get("svg", {}) if typeof(m.get("svg", {})) == TYPE_DICTIONARY else {}
	var prior_valid := bool(prior_svg.get("valid", false)) and not bool(prior_svg.get("template_only", false))
	var prior_exports_ok := bool(m.get("export_ok", false))
	if not chk_ok:
		return {
			"ok": false, "asset_id": asset_id, "path": str(prior_svg.get("path", "")),
			"check": chk, "errors": chk.get("errors", []), "warnings": chk.get("warnings", []),
			"error": str((chk.get("errors", [""]) as Array)[0]) if not (chk.get("errors", []) as Array).is_empty() else "SVG 检查未通过",
			"summary": str(chk.get("summary", "")),
			"preserved": prior_valid or prior_exports_ok, "preserved_valid": prior_valid, "preserved_exports": prior_exports_ok,
		}
	DirAccess.make_dir_recursive_absolute(_abs(source_dir(asset_id)))
	var dst := svg_path(asset_id)
	var f := FileAccess.open(_abs(dst), FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "写入设定稿失败：%s" % dst}
	f.store_string(txt)
	f.close()
	m["svg"] = {
		"path": dst, "valid": true, "template_only": false,
		"views": chk.get("views", {}), "errors": [],
		"warnings": chk.get("warnings", []), "checked_at": _now(),
	}
	m["exports"] = {}
	m["export_ok"] = false
	m["exported_at"] = ""
	m["clean_sheet"] = ""
	save_asset(m)
	return {
		"ok": true, "asset_id": asset_id, "path": dst,
		"check": chk, "errors": [], "warnings": chk.get("warnings", []), "error": "",
		"summary": str(chk.get("summary", "")), "preserved": false,
	}


func record_export(asset_id: String, result: Dictionary) -> void:
	var m := load_asset(asset_id)
	if m.is_empty():
		return
	m["exports"] = (result.get("files", {}) as Dictionary).duplicate(true)
	m["export_ok"] = bool(result.get("ok", false))
	m["exported_at"] = _now() if bool(result.get("ok", false)) else ""
	m["clean_sheet"] = str(result.get("clean_sheet", ""))
	save_asset(m)


## 登记 3D 模型（复制 GLB 到 model/model.glb 并更新 manifest）。
func register_model(asset_id: String, src_path: String, info: Dictionary = {}) -> Dictionary:
	var m := load_asset(asset_id)
	if m.is_empty():
		return {"ok": false, "error": "找不到资产：%s" % asset_id}
	var src := src_path
	if not (src.begins_with("/") or (src.length() > 2 and src[1] == ":")):
		src = ProjectSettings.globalize_path(src)
	if not FileAccess.file_exists(src):
		return {"ok": false, "error": "找不到模型文件：%s" % src_path}
	if src.get_extension().to_lower() != "glb":
		return {"ok": false, "error": "第一版只接收 .glb 模型（当前：%s）。下一步：把外部生成的模型导出为 GLB 再导入。" % src.get_file()}
	var bytes := FileAccess.get_file_as_bytes(src)
	if bytes.size() < 20 or bytes[0] != 0x67 or bytes[1] != 0x6C or bytes[2] != 0x54 or bytes[3] != 0x46:
		return {"ok": false, "error": "不是合法的 GLB 文件（缺少 glTF 文件头或文件过短）：%s。下一步：确认导出格式为二进制 glTF（.glb）。" % src.get_file()}
	# 不只看文件头：交给 Godot 的 GLTFDocument 真正解析一次，假文件/损坏文件/外部依赖缺失直接拒收。
	var gltf_doc := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var parse_err := gltf_doc.append_from_file(src, gltf_state)
	if parse_err != OK:
		return {"ok": false, "error": "GLB 无法被解析（Godot 错误码 %d）：%s。下一步：先在外部工具里打开确认模型完整，再重新导出为单文件二进制 .glb。" % [parse_err, src.get_file()]}
	DirAccess.make_dir_recursive_absolute(_abs(model_dir(asset_id)))
	var dst := model_path(asset_id)
	var f := FileAccess.open(_abs(dst), FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "写入模型失败：%s" % dst}
	f.store_buffer(bytes)
	f.close()
	m["model"] = {
		"path": dst,
		"source": str(info.get("source", "manual_import")),
		"simulated": bool(info.get("simulated", false)),
		"task_id": str(info.get("task_id", "")),
		"provider": str(info.get("provider", "")),
		"model": str(info.get("model", "")),
		"imported_at": _now(),
		"size_bytes": bytes.size(),
	}
	save_asset(m)
	return {"ok": true, "asset_id": asset_id, "path": dst, "asset": load_asset(asset_id), "bytes": bytes.size()}


func append_chain(asset_id: String, entry: Dictionary) -> void:
	var m := load_asset(asset_id)
	if m.is_empty():
		return
	var chain: Array = m.get("chain", [])
	var e := entry.duplicate(true)
	e["at"] = _now()
	chain.append(e)
	m["chain"] = chain
	save_asset(m)


func chain_text(asset: Dictionary) -> String:
	var chain: Array = asset.get("chain", [])
	if chain.is_empty():
		var src := asset.get("source", {}) as Dictionary
		var base := "手动新建"
		if str(src.get("kind", "")) == "prompt_card" and str(src.get("card_id", "")) != "":
			base = "提示词卡《%s》" % str(src.get("card_title", src.get("card_id", "")))
		return base
	var parts: Array[String] = []
	for c in chain:
		if typeof(c) == TYPE_DICTIONARY:
			parts.append(str((c as Dictionary).get("label", (c as Dictionary).get("kind", ""))))
		else:
			parts.append(str(c))
	return " → ".join(parts)


func remove_asset(asset_id: String) -> bool:
	if asset_id == "" or not _valid_id(asset_id):
		return false
	var abs_dir := _abs(asset_dir(asset_id))
	if not DirAccess.dir_exists_absolute(abs_dir):
		return true
	return _rm_dir(abs_dir)


func _rm_dir(abs_path: String) -> bool:
	var d := DirAccess.open(abs_path)
	if d == null:
		return false
	for f in d.get_files():
		DirAccess.remove_absolute(abs_path.path_join(f))
	for sub in d.get_directories():
		_rm_dir(abs_path.path_join(sub))
	return DirAccess.remove_absolute(abs_path) == OK