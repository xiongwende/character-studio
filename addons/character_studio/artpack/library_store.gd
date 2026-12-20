@tool
extends RefCounted
class_name ArtPackLibraryStore
## CharacterStudio v2.2.1 · 资源包库（一级 / 二级目录）
## 目的：同一个工程里按“一级目录（比如游戏/项目）→ 二级目录（比如场景/角色/版本）”存放多个 `.guofengpack` 资源包。
## 存储（v2.2.1 起持久化到 assets/art/character_studio_artpack/，不再放 build/ 临时目录）：
##   索引 `res://assets/art/character_studio_artpack/library.json`，每个包完整落盘在 `.../packs/<id>/`。
##   同时新增 `.gdignore`，避免 Godot 把资源包库当普通美术资产导入/打进游戏。
## 兼容：首次读取时若新索引不存在、旧 `build/stage_studio/artpack/library*` 存在，会自动复制迁移一次，旧数据保留不动。
## 约定：当前正在编辑的包仍在 `build/stage_studio/artpack/current_pack/`（兼容 v2.0/v2.1 面板与测试），
##       保存清单时同步回它所属的库目录；切换库里的包时再复制回 current_pack。
## 安全：目录名/包 id 只进 JSON，不直接拼接硬盘路径；磁盘路径只用内部生成的 `p_###` id。

const ROOT := "res://assets/art/character_studio_artpack"
const INDEX_PATH := "res://assets/art/character_studio_artpack/library.json"
const PACKS_DIR := "res://assets/art/character_studio_artpack/packs"
const LEGACY_INDEX_PATH := "res://build/stage_studio/artpack/library.json"
const LEGACY_PACKS_DIR := "res://build/stage_studio/artpack/library/packs"
const FORMAT := "cs_artpack_library"
const DEFAULT_L1 := "未分组"
const DEFAULT_L2 := "默认"


static func _abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


## 创建持久化根目录并放 .gdignore（幂等、可重复调用）
static func ensure_storage_root() -> void:
	var abs_root := _abs(ROOT)
	DirAccess.make_dir_recursive_absolute(abs_root)
	var gi := abs_root.path_join(".gdignore")
	if not FileAccess.file_exists(gi):
		var f := FileAccess.open(gi, FileAccess.WRITE)
		if f != null:
			f.close()


## 把 v2.2.0 放在 build/ 里的资源包库自动复制到持久化目录；只在“新索引不存在”时执行一次。
## 返回 {ok, migrated, error}；旧数据保留不删，迁移失败时仍留在旧路径可手动恢复。
static func migrate_legacy_if_needed() -> Dictionary:
	ensure_storage_root()
	if FileAccess.file_exists(_abs(INDEX_PATH)):
		return {"ok": true, "migrated": false, "error": ""}
	if not FileAccess.file_exists(_abs(LEGACY_INDEX_PATH)):
		return {"ok": true, "migrated": false, "error": ""}
	if DirAccess.dir_exists_absolute(_abs(LEGACY_PACKS_DIR)):
		if not copy_dir(LEGACY_PACKS_DIR, PACKS_DIR, false):
			return {"ok": false, "migrated": false, "error": "旧资源包库 packs 目录复制失败：%s" % LEGACY_PACKS_DIR}
	var j := JSON.new()
	var parsed: Variant = null
	if j.parse(FileAccess.get_file_as_string(_abs(LEGACY_INDEX_PATH))) == OK:
		parsed = j.data
	var idx: Dictionary = normalize_index(parsed as Dictionary) if typeof(parsed) == TYPE_DICTIONARY else default_index()
	var wr := write_index(idx)
	if not bool(wr.get("ok", false)):
		return {"ok": false, "migrated": false, "error": str(wr.get("error", ""))}
	return {"ok": true, "migrated": true, "error": ""}


static func _clean_text(s: String, fallback: String = "") -> String:
	var t := s.strip_edges().replace("/", "／").replace("\\", "＼").replace("\n", " ").replace("\r", " ")
	if t.length() > 40:
		t = t.substr(0, 40)
	return t if t != "" else fallback


static func default_index() -> Dictionary:
	return {
		"format": FORMAT, "version": 1, "active": "",
		"folders": [{"l1": DEFAULT_L1, "l2": DEFAULT_L2}],
		"packs": [],
	}


static func read_index() -> Dictionary:
	migrate_legacy_if_needed()
	if not FileAccess.file_exists(_abs(INDEX_PATH)):
		return default_index()
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(_abs(INDEX_PATH))) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return default_index()
	return normalize_index(j.data as Dictionary)


static func normalize_index(raw: Dictionary) -> Dictionary:
	var idx := default_index()
	idx["active"] = str(raw.get("active", ""))
	var folders: Array = []
	if typeof(raw.get("folders", [])) == TYPE_ARRAY:
		for fv in raw.get("folders", []):
			if typeof(fv) != TYPE_DICTIONARY:
				continue
			var fd: Dictionary = fv
			var l1 := _clean_text(str(fd.get("l1", "")))
			var l2 := _clean_text(str(fd.get("l2", "")))
			if l1 == "" or l2 == "":
				continue
			var dup := false
			for e in folders:
				if str(e["l1"]) == l1 and str(e["l2"]) == l2:
					dup = true
					break
			if not dup:
				folders.append({"l1": l1, "l2": l2})
	var packs: Array = []
	var seen_ids: Dictionary = {}
	if typeof(raw.get("packs", [])) == TYPE_ARRAY:
		for pv in raw.get("packs", []):
			if typeof(pv) != TYPE_DICTIONARY:
				continue
			var pd: Dictionary = pv
			var pid := str(pd.get("id", "")).strip_edges()
			if pid == "" or seen_ids.has(pid):
				continue
			var l1p := _clean_text(str(pd.get("l1", "")))
			var l2p := _clean_text(str(pd.get("l2", "")))
			if l1p == "" or l2p == "":
				continue
			seen_ids[pid] = true
			var has_folder := false
			for e2 in folders:
				if str(e2["l1"]) == l1p and str(e2["l2"]) == l2p:
					has_folder = true
					break
			if not has_folder:
				folders.append({"l1": l1p, "l2": l2p})
			packs.append({
				"id": pid, "l1": l1p, "l2": l2p,
				"name": str(pd.get("name", "未命名资源包")),
				"version": str(pd.get("version", "0.1.0")),
				"updated": str(pd.get("updated", "")),
			})
	if folders.is_empty():
		folders.append({"l1": DEFAULT_L1, "l2": DEFAULT_L2})
	idx["folders"] = folders
	idx["packs"] = packs
	if not seen_ids.has(str(idx.get("active", ""))):
		idx["active"] = ""
	return idx


static func write_index(idx: Dictionary) -> Dictionary:
	ensure_storage_root()
	var abs_path := _abs(INDEX_PATH)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入资源包库索引（错误码 %d）：%s" % [FileAccess.get_open_error(), INDEX_PATH]}
	f.store_string(JSON.stringify(idx, "  ", false) + "\n")
	f.close()
	return {"ok": true, "error": ""}


static func sorted_folders(idx: Dictionary) -> Array:
	var out: Array = []
	for fv in idx.get("folders", []):
		if typeof(fv) == TYPE_DICTIONARY:
			out.append((fv as Dictionary).duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var l1a := str(a["l1"]); var l1b := str(b["l1"])
		if l1a != l1b:
			if l1a == DEFAULT_L1:
				return false
			if l1b == DEFAULT_L1:
				return true
			return l1a < l1b
		var l2a := str(a["l2"]); var l2b := str(b["l2"])
		if l2a == DEFAULT_L2:
			return l2b != DEFAULT_L2
		if l2b == DEFAULT_L2:
			return false
		return l2a < l2b)
	return out


static func packs_in_folder(idx: Dictionary, l1: String, l2: String) -> Array:
	var out: Array = []
	for pv in idx.get("packs", []):
		if typeof(pv) == TYPE_DICTIONARY:
			var pd: Dictionary = pv
			if str(pd.get("l1", "")) == l1 and str(pd.get("l2", "")) == l2:
				out.append(pd)
	return out


static func folder_count(idx: Dictionary, l1: String, l2: String) -> int:
	return packs_in_folder(idx, l1, l2).size()


static func folder_exists(idx: Dictionary, l1: String, l2: String) -> bool:
	for fv in idx.get("folders", []):
		if typeof(fv) == TYPE_DICTIONARY and str(fv["l1"]) == l1 and str(fv["l2"]) == l2:
			return true
	return false


static func ensure_folder(idx: Dictionary, l1: String, l2: String) -> void:
	if not folder_exists(idx, l1, l2):
		var fs: Array = idx.get("folders", [])
		fs.append({"l1": l1, "l2": l2})
		idx["folders"] = fs


## 新建一级目录（若 l2 为空，自动补默认二级“默认”）
static func add_l1(idx: Dictionary, l1_raw: String) -> Dictionary:
	var l1 := _clean_text(l1_raw)
	if l1 == "":
		return {"ok": false, "error": "一级目录名不能为空"}
	if folder_exists(idx, l1, DEFAULT_L2):
		return {"ok": false, "error": "一级目录已存在：%s（已自带“%s”二级目录）" % [l1, DEFAULT_L2]}
	for fv in idx.get("folders", []):
		if typeof(fv) == TYPE_DICTIONARY and str(fv["l1"]) == l1:
			return {"ok": false, "error": "一级目录已存在：%s" % l1}
	ensure_folder(idx, l1, DEFAULT_L2)
	return {"ok": true, "error": "", "l1": l1, "l2": DEFAULT_L2}


## 在指定一级目录下新建二级目录
static func add_l2(idx: Dictionary, l1_raw: String, l2_raw: String) -> Dictionary:
	var l1 := _clean_text(l1_raw)
	var l2 := _clean_text(l2_raw)
	if l1 == "":
		return {"ok": false, "error": "请先选中一个一级目录，或在输入框填一级目录名"}
	if l2 == "":
		return {"ok": false, "error": "二级目录名不能为空"}
	if folder_exists(idx, l1, l2):
		return {"ok": false, "error": "二级目录已存在：%s / %s" % [l1, l2]}
	ensure_folder(idx, l1, l2)
	return {"ok": true, "error": "", "l1": l1, "l2": l2}


## 删除空目录（仅二级目录；一级目录随最后一个二级目录删除；默认未分组/默认不可删）
static func remove_empty_folder(idx: Dictionary, l1: String, l2: String) -> Dictionary:
	if l1 == DEFAULT_L1 and l2 == DEFAULT_L2:
		return {"ok": false, "error": "默认目录“%s / %s”不可删除" % [DEFAULT_L1, DEFAULT_L2]}
	if not folder_exists(idx, l1, l2):
		return {"ok": false, "error": "目录不存在：%s / %s" % [l1, l2]}
	if folder_count(idx, l1, l2) > 0:
		return {"ok": false, "error": "目录里还有资源包，先移走或删除包再删目录：%s / %s" % [l1, l2]}
	var out: Array = []
	for fv in idx.get("folders", []):
		if typeof(fv) == TYPE_DICTIONARY and str(fv["l1"]) == l1 and str(fv["l2"]) == l2:
			continue
		out.append(fv)
	# 如果该一级目录下已没有其它二级目录，连同空的一级目录一起删
	var l1_left := false
	for fv in out:
		if typeof(fv) == TYPE_DICTIONARY and str(fv["l1"]) == l1:
			l1_left = true
			break
	if not l1_left and l1 == DEFAULT_L1:
		out.append({"l1": DEFAULT_L1, "l2": DEFAULT_L2})
	idx["folders"] = out
	return {"ok": true, "error": "", "l1": l1, "l2": l2}


static func find_entry(idx: Dictionary, pack_id: String) -> Dictionary:
	for pv in idx.get("packs", []):
		if typeof(pv) == TYPE_DICTIONARY and str(pv.get("id", "")) == pack_id:
			return pv
	return {}


static func next_pack_id(idx: Dictionary) -> String:
	var used: Dictionary = {}
	for pv in idx.get("packs", []):
		if typeof(pv) == TYPE_DICTIONARY:
			used[str(pv.get("id", ""))] = true
	var n := 1
	while true:
		var pid := "p_%03d" % n
		if not used.has(pid):
			return pid
		n += 1
	return "p_999"


static func pack_dir_for(pack_id: String) -> String:
	return PACKS_DIR.path_join(pack_id)


static func _rm_tree_abs(abs_dir: String) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(abs_dir.path_join(f))
	for sub in d.get_directories():
		_rm_tree_abs(abs_dir.path_join(sub))
	DirAccess.remove_absolute(abs_dir)


static func copy_dir(src_res: String, dst_res: String, clear_dst: bool = true) -> bool:
	var abs_src := _abs(src_res)
	var abs_dst := _abs(dst_res)
	if not DirAccess.dir_exists_absolute(abs_src):
		return false
	if clear_dst and DirAccess.dir_exists_absolute(abs_dst):
		_rm_tree_abs(abs_dst)
	DirAccess.make_dir_recursive_absolute(abs_dst)
	var d := DirAccess.open(abs_src)
	if d == null:
		return false
	for f in d.get_files():
		DirAccess.copy_absolute(abs_src.path_join(f), abs_dst.path_join(f))
	for sub in d.get_directories():
		if not copy_dir(abs_src.path_join(sub), abs_dst.path_join(sub), clear_dst):
			return false
	return true


static func read_pack_json(dir_res: String) -> Dictionary:
	var p := _abs(dir_res.path_join("pack.json"))
	if not FileAccess.file_exists(p):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(p)) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	return j.data


static func write_pack_json(dir_res: String, pack: Dictionary) -> bool:
	var p := _abs(dir_res.path_join("pack.json"))
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(pack, "  ", false) + "\n")
	f.close()
	return true


## 首次启动/旧版迁移：索引为空时把 current_pack 收进库（未分组 / 示例）；索引已有包但 current 为空时把活动包复制出来。
## 返回 {ok, idx, entry_id}；不覆盖已有库内容。
static func ensure_seeded(current_active_dir: String, current_pack: Dictionary) -> Dictionary:
	var idx := read_index()
	var packs: Array = idx.get("packs", [])
	if packs.is_empty():
		if DirAccess.dir_exists_absolute(_abs(current_active_dir)):
			var pid := "p_001"
			var entry := {
				"id": pid, "l1": DEFAULT_L1, "l2": "示例",
				"name": str(current_pack.get("name", "默认示例资源包")),
				"version": str(current_pack.get("version", "0.1.0")),
				"updated": Time.get_datetime_string_from_system(),
			}
			ensure_folder(idx, DEFAULT_L1, "示例")
			copy_dir(current_active_dir, pack_dir_for(pid), true)
			packs.append(entry)
			idx["packs"] = packs
			idx["active"] = pid
			write_index(idx)
		return {"ok": true, "idx": idx, "entry_id": str(idx.get("active", ""))}
	var active_id := str(idx.get("active", ""))
	if active_id == "" or find_entry(idx, active_id).is_empty():
		active_id = str((packs[0] as Dictionary).get("id", ""))
		idx["active"] = active_id
		write_index(idx)
	if not DirAccess.dir_exists_absolute(_abs(current_active_dir)):
		copy_dir(pack_dir_for(active_id), current_active_dir, true)
	return {"ok": true, "idx": idx, "entry_id": active_id}


## 新建一个库条目并把 current_pack 当前内容拷进去（用于新建空包/还原示例）
static func register_new_pack(idx: Dictionary, l1_raw: String, l2_raw: String, pack: Dictionary, src_dir: String) -> Dictionary:
	var l1 := _clean_text(l1_raw, DEFAULT_L1)
	var l2 := _clean_text(l2_raw, DEFAULT_L2)
	ensure_folder(idx, l1, l2)
	var pid := next_pack_id(idx)
	copy_dir(src_dir, pack_dir_for(pid), true)
	var entry := {
		"id": pid, "l1": l1, "l2": l2,
		"name": str(pack.get("name", "未命名资源包")),
		"version": str(pack.get("version", "0.1.0")),
		"updated": Time.get_datetime_string_from_system(),
	}
	var packs: Array = idx.get("packs", [])
	packs.append(entry)
	idx["packs"] = packs
	idx["active"] = pid
	write_index(idx)
	return {"ok": true, "error": "", "entry": entry, "entry_id": pid}


## 把 current_pack 的当前内容同步到活动库条目（保存清单/登记入包后调用）
static func sync_active(idx: Dictionary, entry_id: String, src_dir: String, pack: Dictionary) -> Dictionary:
	var entry := find_entry(idx, entry_id)
	if entry.is_empty():
		return {"ok": false, "error": "库中找不到资源包条目：%s" % entry_id}
	copy_dir(src_dir, pack_dir_for(entry_id), true)
	write_pack_json(pack_dir_for(entry_id), pack)
	entry["name"] = str(pack.get("name", entry.get("name", "")))
	entry["version"] = str(pack.get("version", entry.get("version", "")))
	entry["updated"] = Time.get_datetime_string_from_system()
	idx["active"] = entry_id
	write_index(idx)
	return {"ok": true, "error": "", "entry": entry}


## 把库条目复制回 current_pack，返回 {ok, pack, error}
static func load_entry_to_active(idx: Dictionary, entry_id: String, active_dir: String) -> Dictionary:
	var entry := find_entry(idx, entry_id)
	if entry.is_empty():
		return {"ok": false, "error": "库中找不到资源包条目：%s" % entry_id, "pack": {}}
	var pdir := pack_dir_for(entry_id)
	var pack := read_pack_json(pdir)
	if pack.is_empty():
		return {"ok": false, "error": "资源包目录缺少有效 pack.json：%s" % pdir, "pack": {}}
	copy_dir(pdir, active_dir, true)
	idx["active"] = entry_id
	write_index(idx)
	return {"ok": true, "error": "", "pack": pack, "entry": entry}


static func move_pack(idx: Dictionary, entry_id: String, l1_raw: String, l2_raw: String) -> Dictionary:
	var entry := find_entry(idx, entry_id)
	if entry.is_empty():
		return {"ok": false, "error": "库中找不到资源包条目：%s" % entry_id}
	var l1 := _clean_text(l1_raw, DEFAULT_L1)
	var l2 := _clean_text(l2_raw, DEFAULT_L2)
	ensure_folder(idx, l1, l2)
	entry["l1"] = l1
	entry["l2"] = l2
	entry["updated"] = Time.get_datetime_string_from_system()
	write_index(idx)
	return {"ok": true, "error": "", "entry": entry}


static func delete_pack(idx: Dictionary, entry_id: String) -> Dictionary:
	var out: Array = []
	var found := false
	for pv in idx.get("packs", []):
		if typeof(pv) == TYPE_DICTIONARY and str(pv.get("id", "")) == entry_id:
			found = true
			continue
		out.append(pv)
	if not found:
		return {"ok": false, "error": "库中找不到资源包条目：%s" % entry_id}
	idx["packs"] = out
	_rm_tree_abs(_abs(pack_dir_for(entry_id)))
	if str(idx.get("active", "")) == entry_id:
		idx["active"] = str((out[0] as Dictionary).get("id", "")) if not out.is_empty() else ""
	write_index(idx)
	return {"ok": true, "error": ""}