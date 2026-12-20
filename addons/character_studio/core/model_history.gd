@tool
extends RefCounted
class_name CsModelHistory
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CsManifestIO := preload("res://addons/character_studio/core/manifest_io.gd")
## CharacterStudio v2.2 · 资产历史与回退（WP6）
## - 舞台模型槽：覆盖前把旧 GLB 复制到 build/stage_studio/model_history/<name>/<时间戳>.glb，并在 history.json 记录读数
## - 烘焙产物：每次烘焙前快照 build/stage_studio/sprite_bake/<role>/ 与 assets/art/character_studio_bake/<role>/
## 只动插件自己的构建/烘焙产物，不碰 <工作区>/备份 的全工程快照，也不碰主游戏源码。

const MH_ROOT := "res://build/stage_studio/model_history"
const BH_ROOT := "res://build/stage_studio/bake_history"


# ── 通用目录复制 ──────────────────────────────────────────────

static func _copy_dir(src_res: String, dst_res: String) -> int:
	var src_abs := CsPaths.abs(src_res)
	var dst_abs := CsPaths.abs(dst_res)
	var count := 0
	var da := DirAccess.open(src_abs)
	if da == null:
		return 0
	DirAccess.make_dir_recursive_absolute(dst_abs)
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var sp := src_abs.path_join(fn)
			var dp := dst_abs.path_join(fn)
			if da.current_is_dir():
				count += _copy_dir(src_res.path_join(fn), dst_res.path_join(fn))
			else:
				DirAccess.copy_absolute(sp, dp)
				count += 1
		fn = da.get_next()
	da.list_dir_end()
	return count


static func _dir_exists_nonempty(res_dir: String) -> bool:
	var da := DirAccess.open(CsPaths.abs(res_dir))
	if da == null:
		return false
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			da.list_dir_end()
			return true
		fn = da.get_next()
	da.list_dir_end()
	return false


static func _stamp() -> String:
	return Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace(" ", "_")


# ── 舞台模型历史 ──────────────────────────────────────────────

static func stage_name_from_res(dst_res: String) -> String:
	return dst_res.get_file().get_basename()


static func _stage_history_path(name: String) -> String:
	return MH_ROOT.path_join(name).path_join("history.json")


static func read_stage_history(name: String) -> Array:
	var v: Variant = CsManifestIO.read_json(_stage_history_path(name))
	if v is Array:
		return v as Array
	if typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("versions"):
		return (v as Dictionary)["versions"]
	return []


static func _write_stage_history(name: String, versions: Array) -> void:
	CsManifestIO.write_json(_stage_history_path(name), {"schema": 1, "name": name, "versions": versions})


## 覆盖前快照旧 GLB。返回 {ok, backup, skipped}
static func snapshot_stage_model(dst_res: String, template_id: String = "") -> Dictionary:
	var dst_abs := CsPaths.abs(dst_res)
	if not FileAccess.file_exists(dst_abs):
		return {"ok": false, "skipped": true, "error": "旧文件不存在，无需快照"}
	var name := stage_name_from_res(dst_res)
	var stamp := _stamp()
	var dir_res := MH_ROOT.path_join(name)
	CsPaths.ensure_dir(dir_res)
	var backup_res := dir_res.path_join("%s.glb" % stamp)
	var i := 1
	while FileAccess.file_exists(CsPaths.abs(backup_res)):
		backup_res = dir_res.path_join("%s_%d.glb" % [stamp, i])
		i += 1
	if not CsManifestIO.copy_file(dst_abs, CsPaths.abs(backup_res)):
		return {"ok": false, "skipped": false, "error": "复制旧 GLB 失败"}
	# 旧读数（来自 history 上一条或 manifest）
	var prev: Dictionary = {}
	var hist := read_stage_history(name)
	for k in range(hist.size() - 1, -1, -1):
		if typeof(hist[k]) == TYPE_DICTIONARY:
			prev = hist[k]
			break
	var entry := {
		"file": backup_res,
		"backup_file": backup_res,
		"date": Time.get_datetime_string_from_system(),
		"template_id": template_id,
		"bytes": FileAccess.get_file_as_bytes(CsPaths.abs(backup_res)).size(),
		"sha256": CsManifestIO.sha256_file(CsPaths.abs(backup_res)),
		"tris": int(prev.get("tris", 0)),
		"materials": int(prev.get("materials", 0)),
		"parts": int(prev.get("parts", 0)),
		"summary": prev.get("summary", {}),
		"reason": "overwrite_backup",
		"stage_name": name,
	}
	hist.append(entry)
	_write_stage_history(name, hist)
	return {"ok": true, "skipped": false, "backup": backup_res, "bytes": int(entry["bytes"]), "sha256": str(entry["sha256"])}


## 安装成功后记录新版本读数
static func record_stage_version(dst_res: String, template_id: String, summary: Dictionary, sha: String) -> Dictionary:
	var name := stage_name_from_res(dst_res)
	var hist := read_stage_history(name)
	var entry := {
		"file": dst_res,
		"date": Time.get_datetime_string_from_system(),
		"template_id": template_id,
		"bytes": int(summary.get("bytes", 0)),
		"sha256": sha,
		"tris": int(summary.get("tris", 0)),
		"materials": int(summary.get("materials", 0)),
		"parts": int(summary.get("parts", 0)),
		"summary": summary.duplicate(true),
		"reason": "installed",
		"stage_name": name,
	}
	hist.append(entry)
	_write_stage_history(name, hist)
	return entry


## 对比读数：{name, current:{...}, previous:{...}, history_count}
static func stage_compare(name: String) -> Dictionary:
	var out := {"name": name, "current": {}, "previous": {}, "history_count": 0, "can_revert": false}
	var hist := read_stage_history(name)
	out["history_count"] = hist.size()
	if hist.is_empty():
		return out
	# 找最近一个 installed 作为当前，往前找最近的备份作为上一版
	var cur_idx := -1
	for k in range(hist.size() - 1, -1, -1):
		if str((hist[k] as Dictionary).get("reason", "")) == "installed":
			cur_idx = k
			break
	var cur: Dictionary = hist[cur_idx] if cur_idx >= 0 else hist[hist.size() - 1]
	out["current"] = cur
	var prev: Dictionary = {}
	for k in range(cur_idx - 1 if cur_idx >= 0 else hist.size() - 1, -1, -1):
		var e: Dictionary = hist[k]
		if str(e.get("reason", "")) == "overwrite_backup" and FileAccess.file_exists(CsPaths.abs(str(e.get("file", "")))):
			prev = e
			break
	out["previous"] = prev
	out["can_revert"] = not prev.is_empty()
	return out


## 回退上一版：把上一份备份复制回舞台模型槽，并更新 history（不删除备份）
static func revert_stage_model(name: String) -> Dictionary:
	var cmp := stage_compare(name)
	if not bool(cmp.get("can_revert", false)):
		return {"ok": false, "error": "没有可回退的上一版备份"}
	var prev: Dictionary = cmp["previous"]
	var backup_abs := CsPaths.abs(str(prev.get("file", "")))
	if not FileAccess.file_exists(backup_abs):
		return {"ok": false, "error": "上一版备份文件已丢失：%s" % str(prev.get("file", ""))}
	var cur: Dictionary = cmp.get("current", {})
	var dst_res := str(cur.get("file", "")) if str(cur.get("file", "")).begins_with("res://") else CsPaths.stage_model(name)
	var dst_abs := CsPaths.abs(dst_res)
	# 回退前再把当前版本存一份，保证可逆
	var pre := snapshot_stage_model(dst_res, str(cur.get("template_id", "")))
	if not CsManifestIO.copy_file(backup_abs, dst_abs):
		return {"ok": false, "error": "复制备份回舞台槽失败"}
	var dst_sha := CsManifestIO.sha256_file(dst_abs)
	var hist := read_stage_history(name)
	hist.append({
		"file": dst_res,
		"date": Time.get_datetime_string_from_system(),
		"template_id": str(prev.get("template_id", "")),
		"bytes": FileAccess.get_file_as_bytes(dst_abs).size(),
		"sha256": dst_sha,
		"tris": int(prev.get("tris", 0)),
		"materials": int(prev.get("materials", 0)),
		"parts": int(prev.get("parts", 0)),
		"summary": prev.get("summary", {}),
		"reason": "installed",
		"note": "reverted_from:" + str(prev.get("file", "")),
		"stage_name": name,
	})
	_write_stage_history(name, hist)
	# 同步铺面 manifest
	if name == "model_shop":
		var sb: Script = load("res://addons/character_studio/sculta/sculta_bridge.gd")
		if sb != null and prev.get("summary", {}) is Dictionary and not (prev["summary"] as Dictionary).is_empty():
			sb.call("_upsert_manifest_model", dst_res, prev["summary"], dst_sha)
	return {"ok": true, "dst": dst_res, "restored_from": str(prev.get("file", "")), "sha256": dst_sha, "pre_snapshot": pre}


# ── 烘焙产物历史 ──────────────────────────────────────────────

static func _bake_history_path(role_id: String) -> String:
	return BH_ROOT.path_join(role_id).path_join("history.json")


static func read_bake_history(role_id: String) -> Array:
	var v: Variant = CsManifestIO.read_json(_bake_history_path(role_id))
	if v is Array:
		return v as Array
	if typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("versions"):
		return (v as Dictionary)["versions"]
	return []


static func _write_bake_history(role_id: String, versions: Array) -> void:
	CsManifestIO.write_json(_bake_history_path(role_id), {"schema": 1, "role": role_id, "versions": versions})


static func _manifest_readings(manifest_res: String) -> Dictionary:
	var v: Variant = CsManifestIO.read_json(manifest_res)
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = v
	var acts: Dictionary = d.get("actions", {}) if d.get("actions", {}) is Dictionary else {}
	var action_frames: Dictionary = {}
	for k in acts.keys():
		action_frames[str(k)] = int((acts[k] as Dictionary).get("frames", 0))
	return {
		"source": str(d.get("source", "")),
		"motion_mode": str(d.get("motion_mode", "")),
		"cell": d.get("cell", []),
		"directions": d.get("directions", []),
		"style": str(d.get("style", "painted")),
		"frames": action_frames,
		"manifest_sha256": CsManifestIO.sha256_file_res(manifest_res),
		"generator": str(d.get("generator", "")),
	}


## 烘焙前快照（两个目录 + manifest 读数）。若尚无可快照产物则 skipped
static func snapshot_bake(role_id: String) -> Dictionary:
	var build_dir := CsPaths.role_bake_dir(role_id)
	var godot_dir := CsPaths.role_godot_asset_dir(role_id)
	if not _dir_exists_nonempty(build_dir):
		return {"ok": false, "skipped": true, "error": "还没有上一版烘焙产物，无需快照"}
	var stamp := _stamp()
	var snap_res := BH_ROOT.path_join(role_id).path_join(stamp)
	var i := 1
	while _dir_exists_nonempty(snap_res):
		snap_res = BH_ROOT.path_join(role_id).path_join("%s_%d" % [stamp, i])
		i += 1
	var n1 := _copy_dir(build_dir, snap_res.path_join("build"))
	var n2 := _copy_dir(godot_dir, snap_res.path_join("godot_assets"))
	var readings := _manifest_readings(build_dir.path_join("manifest.json"))
	var hist := read_bake_history(role_id)
	hist.append({
		"id": stamp + ("_%d" % i if i > 1 else ""),
		"snap_dir": snap_res,
		"date": Time.get_datetime_string_from_system(),
		"files": n1 + n2,
		"readings": readings,
		"reason": "pre_bake_snapshot",
	})
	_write_bake_history(role_id, hist)
	return {"ok": true, "skipped": false, "snap_dir": snap_res, "files": n1 + n2, "readings": readings}


## 烘焙成功后记录本次读数
static func record_bake(role_id: String, result: Dictionary) -> Dictionary:
	var hist := read_bake_history(role_id)
	var dir_res := str(result.get("dir", CsPaths.role_bake_dir(role_id)))
	var readings := _manifest_readings(dir_res.path_join("manifest.json"))
	var entry := {
		"id": _stamp(),
		"snap_dir": "",
		"date": Time.get_datetime_string_from_system(),
		"readings": readings,
		"elapsed_ms": int(result.get("elapsed_ms", 0)),
		"motion_mode": str(result.get("motion_mode", "")),
		"source": str((result.get("source", {}) as Dictionary).get("source", "")),
		"frames": int(result.get("frames", 0)),
		"sprite_frames": str(result.get("sprite_frames", "")),
		"reason": "baked",
	}
	hist.append(entry)
	_write_bake_history(role_id, hist)
	return entry


## 烘焙对比：当前 vs 上一版快照读数
static func bake_compare(role_id: String) -> Dictionary:
	var out := {"role": role_id, "current": _manifest_readings(CsPaths.role_bake_dir(role_id).path_join("manifest.json")), "previous": {}, "previous_snap": "", "history_count": 0, "can_revert": false}
	var hist := read_bake_history(role_id)
	out["history_count"] = hist.size()
	for k in range(hist.size() - 1, -1, -1):
		var e: Dictionary = hist[k]
		if str(e.get("reason", "")) == "pre_bake_snapshot" and _dir_exists_nonempty(str(e.get("snap_dir", ""))):
			out["previous"] = e.get("readings", {})
			out["previous_snap"] = str(e.get("snap_dir", ""))
			out["can_revert"] = true
			break
	return out


## 回退烘焙上一版：先快照当前，再复制回 build 与 godot_assets 两个目录，并重写 ctex
static func revert_bake(role_id: String) -> Dictionary:
	var cmp := bake_compare(role_id)
	if not bool(cmp.get("can_revert", false)):
		return {"ok": false, "error": "没有可回退的上一版烘焙快照"}
	var snap_dir := str(cmp["previous_snap"])
	var build_dir := CsPaths.role_bake_dir(role_id)
	var godot_dir := CsPaths.role_godot_asset_dir(role_id)
	var cur_snap := snapshot_bake(role_id)
	# 复制前清掉目标目录旧文件（避免上一版已不存在的残余帧）
	_clear_dir(build_dir)
	_clear_dir(godot_dir)
	var n1 := _copy_dir(snap_dir.path_join("build"), build_dir)
	var n2 := _copy_dir(snap_dir.path_join("godot_assets"), godot_dir)
	# godot_assets 的 PNG 重新写 ctex，保证 CompressedTexture2D 与恢复的 PNG 一致
	var Ctex: Script = load("res://addons/character_studio/core/ctex_writer.gd")
	var ctex_count := 0
	var da := DirAccess.open(CsPaths.abs(godot_dir))
	if da != null:
		da.list_dir_begin()
		var fn := da.get_next()
		while fn != "":
			if not da.current_is_dir() and fn.ends_with(".png"):
				var img := Image.load_from_file(CsPaths.abs(godot_dir.path_join(fn)))
				if img != null and Ctex != null:
					var r: Dictionary = Ctex.call("write_lossless_png", img, godot_dir.path_join(fn))
					if bool(r.get("ok", false)):
						ctex_count += 1
			fn = da.get_next()
		da.list_dir_end()
	var hist := read_bake_history(role_id)
	hist.append({
		"id": _stamp(),
		"snap_dir": "",
		"date": Time.get_datetime_string_from_system(),
		"readings": cmp.get("previous", {}),
		"reason": "reverted",
		"note": "reverted_from:" + snap_dir,
	})
	_write_bake_history(role_id, hist)
	return {"ok": true, "role": role_id, "restored_files": n1 + n2, "ctex_rewritten": ctex_count, "restored_from": snap_dir, "pre_snapshot": cur_snap}


static func _clear_dir(res_dir: String) -> void:
	var abs_dir := CsPaths.abs(res_dir)
	var da := DirAccess.open(abs_dir)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var p := abs_dir.path_join(fn)
			if da.current_is_dir():
				_clear_dir(res_dir.path_join(fn))
				DirAccess.remove_absolute(p)
			else:
				DirAccess.remove_absolute(p)
		fn = da.get_next()
	da.list_dir_end()