@tool
extends RefCounted
class_name ArtPackPackStore
## CharacterStudio v2.0 · 资源包清单（pack.json）与 `.guofengpack.zip` 导入导出校验
## 安全约定：包内路径只能是相对路径（禁止绝对路径 / 盘符 / 反斜杠 / `..` / `.` 段）；
## 导入先全量校验（清单、缺文件、sha256、路径安全），通过后才由面板写入槽位，坏包不改动现有状态。

const FORMAT := "guofengpack"
const SAMPLE_ZIP := "res://addons/character_studio/stage/samples/packs/guofeng_base_v0_1.guofengpack.zip"
const SAMPLE_DIR := "res://addons/character_studio/artpack/packs/guofeng_base_v0_1"
const STAGING_ROOT := "res://build/stage_studio/artpack/staging"
const EXPORT_DIR := "res://build/stage_studio/exports/artpack"
const MAX_ZIP_FILES := 2000
const MAX_FILE_BYTES := 200 * 1024 * 1024


static func _abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func new_pack() -> Dictionary:
	return {
		"format": FORMAT, "formatVersion": 1, "name": "未命名国风资源包", "version": "0.1.0",
		"author": "", "license": "", "description": "", "created": "2026-12-19",
		"dependencies": ["Godot 4.8（CharacterStudio v2.0）"], "slots": {}, "files": [], "prompts": [],
	}


static func load_sample_pack() -> Dictionary:
	if not FileAccess.file_exists(SAMPLE_DIR.path_join("pack.json")):
		return new_pack()
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(SAMPLE_DIR.path_join("pack.json"))) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return new_pack()
	return j.data


static func is_safe_rel_path(p: String) -> bool:
	if p.strip_edges().is_empty() or p != p.strip_edges():
		return false
	if p.begins_with("/") or p.contains("\\") or p.contains(":") or p.contains("//"):
		return false
	for seg in p.split("/"):
		if seg == "" or seg == "." or seg == "..":
			return false
	return true


static func sha256_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


static func read_bytes(path: String) -> PackedByteArray:
	var abs_path := _abs(path)
	if not FileAccess.file_exists(abs_path):
		return PackedByteArray()
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	var b := f.get_buffer(f.get_length())
	f.close()
	return b


static func write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var abs_path := _abs(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true


static func _join(base: String, rel: String) -> String:
	if base.begins_with("res://") or base.begins_with("user://"):
		return base.trim_suffix("/").path_join(rel)
	return _abs(base).trim_suffix("/").path_join(rel)


## 校验清单；base_dir 非空时同时检查磁盘上的文件存在与 sha256
static func validate_pack(pack: Variant, base_dir: String = "", zip_files: Dictionary = {}) -> Dictionary:
	var errors: Array = []
	var warnings: Array = []
	var checked := 0
	if typeof(pack) != TYPE_DICTIONARY:
		return {"ok": false, "errors": ["pack.json 根节点不是 JSON 对象"], "warnings": warnings, "checked": 0}
	var p: Dictionary = pack
	if str(p.get("format", "")) != FORMAT:
		errors.append("format 字段必须为 %s（当前：%s）" % [FORMAT, str(p.get("format", ""))])
	if str(p.get("name", "")).strip_edges().is_empty():
		errors.append("缺少包名 name")
	if str(p.get("version", "")).strip_edges().is_empty():
		warnings.append("版本号 version 为空")
	if str(p.get("author", "")).strip_edges().is_empty():
		warnings.append("作者 author 为空")
	if str(p.get("license", "")).strip_edges().is_empty():
		warnings.append("许可 license 为空：外部生成/采集素材入库前请确认授权")
	var files: Array = p.get("files", []) if typeof(p.get("files", [])) == TYPE_ARRAY else []
	if typeof(p.get("files", [])) != TYPE_ARRAY:
		errors.append("files 必须是数组")
	var seen: Dictionary = {}
	var file_paths: Dictionary = {}
	for i in range(files.size()):
		var fv: Variant = files[i]
		if typeof(fv) != TYPE_DICTIONARY:
			errors.append("files[%d] 不是对象" % i)
			continue
		var fd: Dictionary = fv
		var rel := str(fd.get("path", ""))
		if not is_safe_rel_path(rel):
			errors.append("files[%d] 路径不安全或为空：%s" % [i, rel])
			continue
		if seen.has(rel):
			errors.append("files 中路径重复：%s" % rel)
			continue
		seen[rel] = true
		file_paths[rel] = fd
		var want_hash := str(fd.get("sha256", "")).to_lower()
		var want_bytes := int(fd.get("bytes", -1))
		checked += 1
		var bytes := PackedByteArray()
		var have_bytes := false
		if not zip_files.is_empty():
			if not zip_files.has(rel):
				errors.append("zip 包缺少清单登记的文件：%s" % rel)
				continue
			bytes = zip_files[rel]
			have_bytes = true
		elif base_dir != "":
			var abs_path := _join(base_dir, rel)
			if not FileAccess.file_exists(abs_path):
				errors.append("缺少文件：%s" % rel)
				continue
			bytes = read_bytes(abs_path)
			have_bytes = true
		if have_bytes:
			if want_bytes >= 0 and bytes.size() != want_bytes:
				warnings.append("%s 字节数不一致：清单 %d / 实际 %d" % [rel, want_bytes, bytes.size()])
			if want_hash == "":
				warnings.append("%s 未登记 sha256" % rel)
			elif sha256_bytes(bytes) != want_hash:
				errors.append("%s sha256 校验失败（文件可能被修改或损坏）" % rel)
		var ext := rel.get_extension().to_lower()
		if not ["png", "jpg", "jpeg", "glb", "gltf"].has(ext):
			warnings.append("%s 类型不在常用贴图/模型扩展名内（. %s）" % [rel, ext])
	var slots: Dictionary = p.get("slots", {}) if typeof(p.get("slots", {})) == TYPE_DICTIONARY else {}
	if typeof(p.get("slots", {})) != TYPE_DICTIONARY:
		errors.append("slots 必须是对象")
	for sk in slots.keys():
		var rel2 := str(slots[sk])
		if not is_safe_rel_path(rel2):
			errors.append("slots[%s] 绑定路径不安全：%s" % [sk, rel2])
		elif not seen.has(rel2):
			errors.append("slots[%s] 绑定的文件不在 files 列表中：%s" % [sk, rel2])
	var prompts: Array = p.get("prompts", []) if typeof(p.get("prompts", [])) == TYPE_ARRAY else []
	for i in range(prompts.size()):
		var pv: Variant = prompts[i]
		if typeof(pv) == TYPE_DICTIONARY:
			var pd: Dictionary = pv
			var rel3 := str(pd.get("path", ""))
			if rel3 == "":
				continue
			if not is_safe_rel_path(rel3):
				errors.append("prompts[%d] 路径不安全：%s" % [i, rel3])
				continue
			var pbytes := PackedByteArray()
			var phave := false
			if not zip_files.is_empty() and zip_files.has(rel3):
				pbytes = zip_files[rel3]
				phave = true
			elif base_dir != "" and FileAccess.file_exists(_join(base_dir, rel3)):
				pbytes = read_bytes(_join(base_dir, rel3))
				phave = true
			if phave and str(pd.get("sha256", "")) != "":
				if sha256_bytes(pbytes) != str(pd.get("sha256", "")).to_lower():
					errors.append("prompts[%d] sha256 校验失败：%s" % [i, rel3])
			elif base_dir != "" and not phave and not zip_files.has(rel3):
				warnings.append("提示词文件未找到：%s（仅提示，不阻止导入）" % rel3)
	if files.is_empty():
		warnings.append("包里没有任何资源文件")
	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings, "checked": checked}


static func slot_file_name(slot_key: String, src_path: String) -> String:
	var ext := src_path.get_extension().to_lower()
	if ext == "":
		ext = "png"
	return "files/%s.%s" % [slot_key, ext]


## 把一个已校验素材登进包清单并复制到包目录（base_dir 为当前包文件存放目录）
static func add_asset(pack: Dictionary, base_dir: String, slot_key: String, src_path: String, info: Dictionary) -> Dictionary:
	if not bool(info.get("ok", false)):
		return {"ok": false, "error": "素材未通过校验，不能入包：" + "；".join(info.get("errors", []))}
	var bytes := read_bytes(src_path)
	if bytes.is_empty():
		return {"ok": false, "error": "读取素材失败或文件为空：%s" % src_path}
	var rel := slot_file_name(slot_key, src_path)
	if not write_bytes(_join(base_dir, rel), bytes):
		return {"ok": false, "error": "写入包目录失败：%s" % _join(base_dir, rel)}
	var name := str(info.get("name", src_path.get_file()))
	var ftype := "glb" if str(info.get("kind", "")) == "glb" else "texture"
	if str(info.get("kind", "")) == "png" and (slot_key.begins_with("mood") or slot_key.begins_with("ui_")):
		ftype = "reference"
	var meta := {"path": rel, "type": ftype, "slot": slot_key, "name": name, "source_name": src_path.get_file(), "bytes": bytes.size(), "sha256": sha256_bytes(bytes)}
	if str(info.get("kind", "")) == "png":
		meta["width"] = int(info.get("width", 0))
		meta["height"] = int(info.get("height", 0))
		meta["has_alpha"] = bool(info.get("has_alpha", false))
	else:
		meta["tris"] = int(info.get("tris", 0))
		meta["materials"] = info.get("materials", [])
	var files: Array = pack.get("files", [])
	for i in range(files.size()):
		var fd: Dictionary = files[i]
		if str(fd.get("path", "")) == rel or str(fd.get("slot", "")) == slot_key:
			fd["sha256"] = meta["sha256"]
			fd["bytes"] = meta["bytes"]
			fd["name"] = name
			fd["source_name"] = meta["source_name"]
			fd["type"] = ftype
			if meta.has("width"):
				fd["width"] = meta["width"]
				fd["height"] = meta["height"]
				fd["has_alpha"] = meta["has_alpha"]
			if meta.has("tris"):
				fd["tris"] = meta["tris"]
				fd["materials"] = meta["materials"]
			files[i] = fd
			var slots0: Dictionary = pack.get("slots", {})
			slots0[slot_key] = rel
			pack["slots"] = slots0
			pack["files"] = files
			return {"ok": true, "error": "", "rel": rel, "replaced": true, "pack": pack}
	files.append(meta)
	pack["files"] = files
	var slots: Dictionary = pack.get("slots", {})
	slots[slot_key] = rel
	pack["slots"] = slots
	return {"ok": true, "error": "", "rel": rel, "replaced": false, "pack": pack}


static func remove_slot_from_pack(pack: Dictionary, slot_key: String) -> Dictionary:
	var slots: Dictionary = pack.get("slots", {})
	if not slots.has(slot_key):
		return {"ok": true, "removed": false}
	var rel := str(slots[slot_key])
	slots.erase(slot_key)
	pack["slots"] = slots
	# 删除不再被任何槽位引用的文件条目
	var still_used := false
	for k in slots.keys():
		if str(slots[k]) == rel:
			still_used = true
	if not still_used:
		var out: Array = []
		for fd in pack.get("files", []):
			if str(fd.get("path", "")) != rel:
				out.append(fd)
		pack["files"] = out
	return {"ok": true, "removed": true, "rel": rel}


static func export_zip(pack: Dictionary, base_dir: String, dest_path: String, extra_files: Dictionary = {}) -> Dictionary:
	var chk := validate_pack(pack, base_dir)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "error": "导出前校验失败：" + "；".join(chk.get("errors", [])), "warnings": chk.get("warnings", [])}
	var abs_dest := _abs(dest_path)
	DirAccess.make_dir_recursive_absolute(abs_dest.get_base_dir())
	var packer := ZIPPacker.new()
	var err := packer.open(abs_dest)
	if err != OK:
		return {"ok": false, "error": "无法创建 zip（ZIPPacker 错误码 %d）：%s" % [err, dest_path]}
	packer.start_file("pack.json")
	packer.write_file((JSON.stringify(pack, "  ", false) + "\n").to_utf8_buffer())
	packer.close_file()
	var written := 0
	for fd in pack.get("files", []):
		var rel := str(fd.get("path", ""))
		if not is_safe_rel_path(rel):
			packer.close()
			return {"ok": false, "error": "包内路径不安全：" + rel}
		var bytes := read_bytes(_join(base_dir, rel))
		if extra_files.has(rel):
			bytes = extra_files[rel]
		if bytes.is_empty():
			packer.close()
			return {"ok": false, "error": "读取包文件失败：" + rel}
		packer.start_file(rel)
		packer.write_file(bytes)
		packer.close_file()
		written += 1
	for pd in pack.get("prompts", []):
		if typeof(pd) != TYPE_DICTIONARY:
			continue
		var prel := str(pd.get("path", ""))
		if prel == "" or not is_safe_rel_path(prel):
			continue
		var pbytes := read_bytes(_join(base_dir, prel))
		if extra_files.has(prel):
			pbytes = extra_files[prel]
		if pbytes.is_empty():
			continue
		packer.start_file(prel)
		packer.write_file(pbytes)
		packer.close_file()
		written += 1
	packer.close()
	return {"ok": true, "error": "", "path": dest_path, "files": written, "bytes": FileAccess.get_file_as_bytes(abs_dest).size(), "warnings": chk.get("warnings", [])}


## 导入 zip：只读取并校验，不改动任何槽位/当前包；通过后返回 pack + files（供面板落盘）
static func import_zip(zip_path: String) -> Dictionary:
	var abs_zip := _abs(zip_path)
	if not FileAccess.file_exists(abs_zip):
		return {"ok": false, "error": "找不到资源包：%s" % zip_path, "pack": {}, "files": {}, "warnings": []}
	var reader := ZIPReader.new()
	var err := reader.open(abs_zip)
	if err != OK:
		return {"ok": false, "error": "无法打开 zip（错误码 %d，文件可能损坏）：%s" % [err, zip_path], "pack": {}, "files": {}, "warnings": []}
	var names := reader.get_files()
	if names.size() > MAX_ZIP_FILES:
		reader.close()
		return {"ok": false, "error": "zip 内文件数超过安全上限 %d（实际 %d）" % [MAX_ZIP_FILES, names.size()], "pack": {}, "files": {}, "warnings": []}
	var zip_files: Dictionary = {}
	var total_bytes := 0
	for nm in names:
		var zname := str(nm)
		# 目录条目（以 / 结尾）跳过；其余先做路径安全校验
		if zname.ends_with("/"):
			continue
		if not is_safe_rel_path(zname):
			reader.close()
			return {"ok": false, "error": "zip 内存在不安全路径（禁止绝对路径、盘符、反斜杠与 ..）：%s" % zname, "pack": {}, "files": {}, "warnings": []}
		var data := reader.read_file(zname)
		total_bytes += data.size()
		if data.size() > MAX_FILE_BYTES:
			reader.close()
			return {"ok": false, "error": "zip 内单文件超过 200MB 上限：%s" % zname, "pack": {}, "files": {}, "warnings": []}
		zip_files[zname] = data
	if not zip_files.has("pack.json"):
		reader.close()
		return {"ok": false, "error": "zip 缺少 pack.json 清单", "pack": {}, "files": {}, "warnings": []}
	reader.close()
	var j := JSON.new()
	if j.parse(zip_files["pack.json"].get_string_from_utf8()) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "pack.json 解析失败（不是有效 JSON 对象）", "pack": {}, "files": {}, "warnings": []}
	var pack: Dictionary = j.data
	var chk := validate_pack(pack, "", zip_files)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "error": "资源包校验失败：" + "；".join(chk.get("errors", [])), "pack": pack, "files": {}, "warnings": chk.get("warnings", [])}
	# 只回传清单登记的资源文件与提示词文件（其它未登记文件忽略，避免夹带）
	var files_out: Dictionary = {}
	for fd in pack.get("files", []):
		var rel := str(fd.get("path", ""))
		files_out[rel] = zip_files[rel]
	var prompts_out: Dictionary = {}
	for pd in pack.get("prompts", []):
		if typeof(pd) == TYPE_DICTIONARY:
			var prel := str(pd.get("path", ""))
			if prel != "" and zip_files.has(prel):
				prompts_out[prel] = zip_files[prel]
	return {"ok": true, "error": "", "pack": pack, "files": files_out, "prompt_files": prompts_out, "warnings": chk.get("warnings", []), "bytes": total_bytes, "entries": zip_files.size()}


## 把导入的包落盘到新的包目录；成功返回 base_dir
static func extract_pack_to_dir(pack: Dictionary, files: Dictionary, prompt_files: Dictionary, base_dir: String) -> Dictionary:
	# 先清空/重建包目录（仅限插件/构建目录；不触碰用户资产）
	var abs_dir := _abs(base_dir)
	if DirAccess.dir_exists_absolute(abs_dir):
		_rm_tree(abs_dir)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
	for rel in files.keys():
		if not write_bytes(_join(base_dir, str(rel)), files[rel]):
			return {"ok": false, "error": "落盘失败：%s" % str(rel)}
	for rel in prompt_files.keys():
		write_bytes(_join(base_dir, str(rel)), prompt_files[rel])
	var mf := FileAccess.open(_join(base_dir, "pack.json"), FileAccess.WRITE)
	if mf == null:
		return {"ok": false, "error": "无法写入 pack.json"}
	mf.store_string(JSON.stringify(pack, "  ", false) + "\n")
	mf.close()
	return {"ok": true, "error": "", "base_dir": base_dir}


static func _rm_tree(abs_dir: String) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(abs_dir.path_join(f))
	for sub in d.get_directories():
		_rm_tree(abs_dir.path_join(sub))
	DirAccess.remove_absolute(abs_dir)