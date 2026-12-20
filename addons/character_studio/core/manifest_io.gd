@tool
extends RefCounted
class_name CsManifestIO
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
## CharacterStudio v2.2 · manifest/JSON 读写、sha256、原子写

static func sha256_file(abs_path: String) -> String:
	if not FileAccess.file_exists(abs_path):
		return ""
	var bytes := FileAccess.get_file_as_bytes(abs_path)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


static func sha256_file_res(res_path: String) -> String:
	return sha256_file(CsPaths.abs(res_path))


## 原子写文本：先写 <path>.tmp 再 rename 覆盖
static func atomic_write_text(path_or_res: String, text: String) -> Dictionary:
	var abs_path := CsPaths.abs(path_or_res)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var tmp_path := abs_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入临时文件：%s" % tmp_path}
	f.store_string(text)
	f.close()
	var err := DirAccess.rename_absolute(tmp_path, abs_path)
	if err != OK:
		# 某些平台/文件已存在时 rename 不能覆盖，退回直接写
		var f2 := FileAccess.open(abs_path, FileAccess.WRITE)
		if f2 == null:
			DirAccess.remove_absolute(tmp_path)
			return {"ok": false, "error": "原子替换失败（%d）：%s" % [err, abs_path]}
		f2.store_string(text)
		f2.close()
		DirAccess.remove_absolute(tmp_path)
	return {"ok": true, "error": "", "abs": abs_path}


static func write_json(path_or_res: String, data: Variant, pretty: bool = true) -> Dictionary:
	var text := JSON.stringify(data, "  " if pretty else "") + "\n"
	return atomic_write_text(path_or_res, text)


static func read_json(path_or_res: String) -> Variant:
	var abs_path := CsPaths.abs(path_or_res)
	if not FileAccess.file_exists(abs_path):
		return null
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(abs_path)) != OK:
		return null
	return j.data


static func copy_file(src_abs: String, dst_abs: String) -> bool:
	if not FileAccess.file_exists(src_abs):
		return false
	DirAccess.make_dir_recursive_absolute(dst_abs.get_base_dir())
	var bytes := FileAccess.get_file_as_bytes(src_abs)
	var f := FileAccess.open(dst_abs, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true


## 清理目录内 *.tmp 残留（递归一层，避免误删）
static func cleanup_tmp(res_dir: String) -> int:
	var abs_dir := CsPaths.abs(res_dir)
	var removed := 0
	var da := DirAccess.open(abs_dir)
	if da == null:
		return 0
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if not da.current_is_dir() and (fn.ends_with(".tmp") or fn.ends_with(".tmp.json")):
			if da.remove(fn) == OK:
				removed += 1
		fn = da.get_next()
	da.list_dir_end()
	return removed