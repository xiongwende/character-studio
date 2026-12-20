@tool
extends RefCounted
class_name CsToolUpdateManager
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CsManifestIO := preload("res://addons/character_studio/core/manifest_io.gd")
const CsProcessRunner := preload("res://addons/character_studio/core/process_runner.gd")
const CsToolManifest := preload("res://addons/character_studio/core/tool_manifest.gd")
const CsToolLocator := preload("res://addons/character_studio/core/tool_locator.gd")
## CharacterStudio v2.3 · 外部工具更新管理器（P0/P1，核心不依赖 UI）
## 流程：检查更新（调用方喂上游 JSON）→ 用户确认 → 下载到 staging → 校验摘要 → 解包 →
##       对 staging 二进制做冒烟测试 → 备份当前版本 → 原子替换 → 失败自动回滚。
## 约束：只接受清单 allowed_hosts 的 https 地址；上游没有摘要则拒绝自动安装；不静默替换当前工具。
## 测试可用 manifest 覆写、root_override（把 res:// 映射到沙盒）和 state_path 隔离，不碰真实工具。

const MAX_HISTORY := 50
const MAX_ARCHIVE_BYTES := 64 * 1024 * 1024
const MAX_EXTRACTED_BYTES := 256 * 1024 * 1024
const MAX_EXTRACTED_FILES := 5000
const SMOKE_SAMPLE := "res://addons/character_studio/stage/samples/glb/sample_lantern.glb"

var manifest: Dictionary = {}
var manifest_errors: Array[String] = []
var root_override := ""
var state_path := ""
var state: Dictionary = {}


func _init(p_manifest: Dictionary = {}, p_root_override: String = "", p_state_path: String = "") -> void:
	manifest = p_manifest if not p_manifest.is_empty() else CsToolManifest.load_manifest()
	manifest_errors = (CsToolManifest.validate(manifest).get("errors", []) as Array).duplicate()
	root_override = p_root_override.strip_edges()
	var u: Dictionary = manifest.get("update", {}) if typeof(manifest.get("update", {})) == TYPE_DICTIONARY else {}
	state_path = p_state_path if p_state_path != "" else str(u.get("state_path", "user://character_studio_tool_updates.json"))
	_load_state()


static func mode_label(mode: String) -> String:
	match mode:
		"locked": return "锁定版本（不升级）"
		"notify": return "提示更新（默认）"
		"auto": return "自动更新稳定版"
	return mode


func _default_mode() -> String:
	var u: Dictionary = manifest.get("update", {}) if typeof(manifest.get("update", {})) == TYPE_DICTIONARY else {}
	var m := str(u.get("default_mode", CsToolManifest.DEFAULT_MODE))
	return m if CsToolManifest.MODES.has(m) else CsToolManifest.DEFAULT_MODE


func _default_state() -> Dictionary:
	return {"schema": 1, "mode": _default_mode(), "latest": {}, "last_backup": {}, "history": [], "last_check": ""}


func _abs_path(path_or_res: String) -> String:
	if path_or_res.begins_with("res://"):
		var base := root_override if root_override != "" else ProjectSettings.globalize_path("res://")
		return base.path_join(path_or_res.trim_prefix("res://"))
	if path_or_res.begins_with("user://"):
		if root_override != "":
			return root_override.path_join("user").path_join(path_or_res.trim_prefix("user://"))
		return ProjectSettings.globalize_path(path_or_res)
	return path_or_res


func _project_abs(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path)


func _stamp() -> String:
	return Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace(" ", "_").replace("T", "_")


func _load_state() -> void:
	state = _default_state()
	var abs_p := _abs_path(state_path)
	var v: Variant = CsManifestIO.read_json(abs_p)
	if typeof(v) != TYPE_DICTIONARY:
		return
	var d: Dictionary = v
	if d.get("latest", null) is Dictionary:
		state["latest"] = (d["latest"] as Dictionary).duplicate(true)
	if d.get("last_backup", null) is Dictionary:
		state["last_backup"] = (d["last_backup"] as Dictionary).duplicate(true)
	if d.get("history", null) is Array:
		state["history"] = (d["history"] as Array).duplicate(true)
	state["last_check"] = str(d.get("last_check", ""))
	var m := str(d.get("mode", _default_mode()))
	state["mode"] = m if CsToolManifest.MODES.has(m) else _default_mode()


func save_state() -> Dictionary:
	return CsManifestIO.write_json(_abs_path(state_path), state, true)


func get_mode() -> String:
	var m := str(state.get("mode", _default_mode()))
	return m if CsToolManifest.MODES.has(m) else _default_mode()


func set_mode(mode: String) -> Dictionary:
	if not CsToolManifest.MODES.has(mode):
		return {"ok": false, "error": "未知更新模式：%s" % mode}
	state["mode"] = mode
	save_state()
	return {"ok": true, "error": ""}


func _tools() -> Dictionary:
	var tv: Variant = manifest.get("tools", {})
	return tv if typeof(tv) == TYPE_DICTIONARY else {}


func _tool_cfg(tool_id: String) -> Dictionary:
	var t := _tools()
	var v: Variant = t.get(tool_id, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


func get_tool_config(tool_id: String) -> Dictionary:
	return _tool_cfg(tool_id)


func cleanup_download(stage_path_abs: String) -> void:
	var root_n := _staging_root_abs().replace("\\", "/").trim_suffix("/")
	var p_n := stage_path_abs.replace("\\", "/")
	if p_n.begins_with(root_n + "/"):
		_rm_rf(stage_path_abs)
		var parent := stage_path_abs.get_base_dir()
		if parent.replace("\\", "/") != root_n:
			_rm_rf(parent)


func note_failure(action: String, tool_id: String, message: String, to_version: String = "") -> void:
	var cur := installed_info(tool_id)
	_record_history(action, tool_id, false, message, str(cur.get("version", "")), to_version)


func _update_cfg(tool_id: String) -> Dictionary:
	var cfg := _tool_cfg(tool_id)
	var v: Variant = cfg.get("update", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


func _staging_root_abs() -> String:
	var u: Dictionary = manifest.get("update", {}) if typeof(manifest.get("update", {})) == TYPE_DICTIONARY else {}
	return _abs_path(str(u.get("staging_root", "res://tools/_staging")))


func _backup_root_abs() -> String:
	var u: Dictionary = manifest.get("update", {}) if typeof(manifest.get("update", {})) == TYPE_DICTIONARY else {}
	return _abs_path(str(u.get("backup_root", "res://tools/_backups")))


# ── 版本与安装检查 ──────────────────────────────────────────────

func _extract_version(line: String) -> String:
	var re := RegEx.new()
	if re.compile("(\\d+(?:\\.\\d+)+)") != OK:
		return CsToolManifest.normalized_version(line)
	var m := re.search(line)
	return m.get_string(1) if m != null else CsToolManifest.normalized_version(line)


func _read_version(binary_abs: String, root_abs: String, ucfg: Dictionary) -> Dictionary:
	if ucfg.has("version_file"):
		var vf := str(ucfg.get("version_file", ""))
		var field := str(ucfg.get("version_field", "version"))
		var vp := root_abs.path_join(vf) if root_abs != "" else ""
		var parsed: Variant = CsManifestIO.read_json(vp) if vp != "" else null
		if typeof(parsed) == TYPE_DICTIONARY:
			var vv := str((parsed as Dictionary).get(field, ""))
			return {"version": CsToolManifest.normalized_version(vv), "raw": vv, "ok": vv != ""}
		return {"version": "", "raw": "", "ok": false}
	var args_v: Variant = ucfg.get("version_args", ["--version"])
	var args: Array = args_v if typeof(args_v) == TYPE_ARRAY else ["--version"]
	if binary_abs == "" or not FileAccess.file_exists(binary_abs):
		return {"version": "", "raw": "", "ok": false}
	var r := CsProcessRunner.run_sync(binary_abs, args)
	if not bool(r.get("ok", false)):
		return {"version": "", "raw": str(r.get("log", "")), "ok": false}
	var log := str(r.get("log", ""))
	var first := log.split("\n")[0].strip_edges() if log != "" else ""
	return {"version": _extract_version(first), "raw": first, "ok": first != ""}


func _resolve_tool_root(tool_id: String) -> Dictionary:
	var cfg := _tool_cfg(tool_id)
	if cfg.is_empty():
		return {"ok": false, "source": "missing", "root_abs": "", "binary_abs": "", "install_dir_res": "", "error": "清单中没有工具：%s" % tool_id}
	if tool_id == "node" or str(cfg.get("update_kind", "")) == "notify_only":
		var np := CsToolLocator.find_node_executable() if tool_id == "node" else ""
		if np != "" and FileAccess.file_exists(CsPaths.abs_path(np)):
			return {"ok": true, "source": "system", "root_abs": CsPaths.abs_path(np).get_base_dir(), "binary_abs": CsPaths.abs_path(np), "install_dir_res": "", "error": ""}
		return {"ok": false, "source": "missing", "root_abs": "", "binary_abs": "", "install_dir_res": "", "error": ""}
	var u := _update_cfg(tool_id)
	var b_rel := str(u.get("binary_rel", ""))
	var install_res := str(u.get("install_dir", ""))
	var candidates: Array = [{"res": install_res, "source": "current"}]
	var legacy_v: Variant = u.get("legacy_dirs", [])
	if typeof(legacy_v) == TYPE_ARRAY:
		for ld in legacy_v:
			candidates.append({"res": str(ld), "source": "legacy"})
	for c in candidates:
		var cd: Dictionary = c
		var root_abs := _abs_path(str(cd.get("res", "")))
		if root_abs == "" or b_rel == "":
			continue
		var bin_abs := root_abs.path_join(b_rel)
		if FileAccess.file_exists(bin_abs):
			return {"ok": true, "source": str(cd.get("source", "")), "root_abs": root_abs, "binary_abs": bin_abs, "install_dir_res": install_res, "error": ""}
	return {"ok": false, "source": "missing", "root_abs": "", "binary_abs": "", "install_dir_res": install_res, "error": ""}


## 单个工具的安装现状（存在性、版本、sha256、许可、基线比较）
func installed_info(tool_id: String) -> Dictionary:
	var cfg := _tool_cfg(tool_id)
	var u := _update_cfg(tool_id)
	var out := {
		"id": tool_id, "label": str(cfg.get("label", tool_id)), "exists": false, "path": "", "binary_abs": "", "root_abs": "",
		"install_source": "missing", "version": "", "version_raw": "", "bytes": 0, "sha256": "",
		"required_version": str(cfg.get("required_version", "")), "license": str(cfg.get("license", "")),
		"license_path": "", "license_exists": false, "license_note": "",
		"update_kind": str(cfg.get("update_kind", "")), "updateable": CsToolManifest.is_updateable(cfg),
		"source": str(cfg.get("source", "")), "install_hint": str(cfg.get("install_hint", "")),
		"newer_than_baseline": false,
	}
	var resolved := _resolve_tool_root(tool_id)
	if not bool(resolved.get("ok", false)):
		return out
	var bin_abs := str(resolved.get("binary_abs", ""))
	var root_abs := str(resolved.get("root_abs", ""))
	var ver := _read_version(bin_abs, root_abs, u)
	out["exists"] = true
	out["path"] = bin_abs
	out["binary_abs"] = bin_abs
	out["root_abs"] = root_abs
	out["install_source"] = str(resolved.get("source", ""))
	out["version"] = str(ver.get("version", ""))
	out["version_raw"] = str(ver.get("raw", ""))
	out["bytes"] = FileAccess.get_file_as_bytes(bin_abs).size()
	out["sha256"] = CsManifestIO.sha256_file(bin_abs)
	var need := str(cfg.get("required_version", ""))
	if need != "" and not need.begins_with(">=") and str(out["version"]) != "":
		out["newer_than_baseline"] = CsToolManifest.version_compare(str(out["version"]), need) > 0
	# 许可文本：新落位 current 用 license_rel，旧版或缺失回退 legacy_license_rel / 工具自检旧逻辑
	if root_abs != "":
		var lic_rel := str(u.get("license_rel", ""))
		var lic_candidates: Array[String] = []
		if lic_rel != "":
			lic_candidates.append(root_abs.path_join(lic_rel))
		var leg_lic := str(u.get("legacy_license_rel", ""))
		if leg_lic != "":
			lic_candidates.append(root_abs.path_join(leg_lic))
		for lp in lic_candidates:
			if FileAccess.file_exists(lp):
				out["license_path"] = lp
				out["license_exists"] = true
				break
	if tool_id == "node":
		out["license_exists"] = true
		out["license_note"] = "Node.js 自带 LICENSE"
	if tool_id == "bonedry" and not bool(out["license_exists"]):
		out["license_note"] = "本地仅随 README/SKILL 标注 MIT，未附 LICENSE 文本；归属见 THIRD_PARTY_NOTICES.md"
		var br := _abs_path("res://tools/ecosystem/bonedry/README.md")
		if FileAccess.file_exists(br):
			out["license_path"] = br
			out["license_exists"] = true
	if tool_id == "sculta" and not bool(out["license_exists"]):
		var sl := _abs_path("res://tools/sculta/npm/node_modules/sculta-3d/LICENSE")
		if FileAccess.file_exists(sl):
			out["license_path"] = sl
			out["license_exists"] = true
	return out


func inspect_all() -> Array:
	var out: Array = []
	for tid in CsToolManifest.tool_ids(manifest, true):
		out.append(installed_info(tid))
	return out


func _backup_status(tool_id: String) -> Dictionary:
	var bv: Variant = (state.get("last_backup", {}) as Dictionary).get(tool_id, {}) if state.get("last_backup", null) is Dictionary else {}
	if typeof(bv) != TYPE_DICTIONARY:
		return {"exists": false}
	var b: Dictionary = bv
	var dir := str(b.get("dir", ""))
	var cfg := _tool_cfg(tool_id)
	var u := _update_cfg(tool_id)
	var b_rel := str(u.get("binary_rel", ""))
	var ok := dir != "" and DirAccess.dir_exists_absolute(dir) and b_rel != "" and FileAccess.file_exists(dir.path_join(b_rel))
	return {"exists": ok, "dir": dir, "version": str(b.get("version", "")), "created_at": str(b.get("created_at", "")), "install_dir_res": str(b.get("install_dir_res", ""))}


## 工具自检弹窗行数据：已装/最新/状态/可升级/可回滚/历史
func snapshot(tool_id: String) -> Dictionary:
	var info := installed_info(tool_id)
	var latest: Dictionary = {}
	var lv: Variant = null
	var lmap: Variant = state.get("latest", null)
	if typeof(lmap) == TYPE_DICTIONARY:
		lv = (lmap as Dictionary).get(tool_id, null)
	if typeof(lv) == TYPE_DICTIONARY:
		latest = (lv as Dictionary).duplicate(true)
	var mode := get_mode()
	var backup := _backup_status(tool_id)
	var can_upgrade := false
	var can_install := false
	var status := ""
	if not bool(info["exists"]):
		status = "缺失"
		if bool(info["updateable"]) and bool(latest.get("ok", false)) and str(latest.get("latest_version", "")) != "" and mode != "locked":
			can_install = true
			status = "缺失 · 可安装 %s" % str(latest.get("latest_version", ""))
	elif not bool(info["updateable"]):
		status = "仅提示（手动安装）"
	elif latest.is_empty():
		status = "未检查"
	elif not bool(latest.get("ok", false)):
		status = "检查失败"
	else:
		var latest_v := str(latest.get("latest_version", ""))
		var cur_v := str(info.get("version", ""))
		if CsToolManifest.is_newer(latest_v, cur_v):
			if mode == "locked":
				status = "已锁定（发现 %s）" % latest_v
			elif mode == "auto":
				status = "可自动更新 → %s" % latest_v
				can_upgrade = true
			else:
				status = "可更新 → %s" % latest_v
				can_upgrade = true
		elif CsToolManifest.version_compare(latest_v, cur_v) < 0:
			status = "本地版本较新"
		else:
			status = "已是最新"
	var hist: Array = []
	var hv: Variant = state.get("history", [])
	if typeof(hv) == TYPE_ARRAY:
		for h in hv:
			if typeof(h) == TYPE_DICTIONARY and str((h as Dictionary).get("tool_id", "")) == tool_id:
				hist.append(h)
			if hist.size() >= 5:
				break
	return {
		"id": tool_id, "label": str(info["label"]), "mode": mode, "status": status,
		"can_upgrade": can_upgrade, "can_install": can_install, "can_rollback": bool(backup.get("exists", false)),
		"info": info, "latest": latest, "backup": backup, "history": hist,
	}


func _record_history(action: String, tool_id: String, ok: bool, message: String, from_v: String = "", to_v: String = "", extra: Dictionary = {}) -> void:
	var entry := {
		"time": Time.get_datetime_string_from_system(), "tool_id": tool_id, "action": action, "ok": ok,
		"from_version": from_v, "to_version": to_v, "message": message,
	}
	for k in extra.keys():
		entry[k] = extra[k]
	var hv: Variant = state.get("history", [])
	var arr: Array = hv if typeof(hv) == TYPE_ARRAY else []
	arr.push_front(entry)
	if arr.size() > MAX_HISTORY:
		arr.resize(MAX_HISTORY)
	state["history"] = arr
	save_state()


# ── P0：检查更新（不联网；调用方把上游 JSON 喂进来） ─────────────

func check_online(tool_id: String, payload: Variant, fetch_ok: bool = true, fetch_error: String = "") -> Dictionary:
	var cfg := _tool_cfg(tool_id)
	if cfg.is_empty() or not CsToolManifest.is_updateable(cfg):
		return {"ok": false, "error": "该工具未配置自动更新源：%s" % tool_id, "tool_id": tool_id}
	var now := Time.get_datetime_string_from_system()
	var info: Dictionary
	if not fetch_ok:
		info = {"ok": false, "error": "检查更新失败：%s" % fetch_error, "tool_id": tool_id, "latest_version": "", "available": false, "can_upgrade": false, "checked_at": now}
	else:
		var parsed := CsToolManifest.parse_update_info(tool_id, cfg, payload)
		if not bool(parsed.get("ok", false)):
			info = {"ok": false, "error": str(parsed.get("error", "上游数据解析失败")), "tool_id": tool_id, "latest_version": "", "available": false, "can_upgrade": false, "checked_at": now}
		else:
			info = parsed
			var cur := installed_info(tool_id)
			info["current_version"] = str(cur.get("version", ""))
			info["available"] = not bool(cur.get("exists", false)) or CsToolManifest.is_newer(str(info.get("latest_version", "")), str(info.get("current_version", "")))
			info["checked_at"] = now
			info["mode"] = get_mode()
			info["can_upgrade"] = bool(info["available"]) and get_mode() != "locked"
	if typeof(state.get("latest", null)) != TYPE_DICTIONARY:
		state["latest"] = {}
	(state["latest"] as Dictionary)[tool_id] = info
	state["last_check"] = now
	save_state()
	return info.duplicate(true)


# ── 安全校验与解包 ──────────────────────────────────────────────

func is_allowed_download_url(tool_id: String, info: Dictionary) -> bool:
	var cfg := _tool_cfg(tool_id)
	var u := _update_cfg(tool_id)
	var url := str(info.get("download_url", ""))
	if not url.begins_with("https://"):
		return false
	var rest := url.trim_prefix("https://")
	var host := rest.split("/")[0].split(":")[0].to_lower()
	var allowed_v: Variant = u.get("allowed_hosts", [])
	var allowed: Array = allowed_v if typeof(allowed_v) == TYPE_ARRAY else []
	if allowed.is_empty():
		if CsToolManifest.update_kind(cfg) == "npm":
			allowed = ["registry.npmjs.org"]
		elif CsToolManifest.update_kind(cfg) == "github_release":
			allowed = ["github.com"]
	for a in allowed:
		if host == str(a).to_lower():
			return true
	return false


func _sha1_file(abs_path: String) -> String:
	if not FileAccess.file_exists(abs_path):
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA1)
	ctx.update(FileAccess.get_file_as_bytes(abs_path))
	return ctx.finish().hex_encode()


func verify_download(tool_id: String, abs_file: String, info: Dictionary) -> Dictionary:
	if not FileAccess.file_exists(abs_file):
		return {"ok": false, "error": "下载文件不存在：%s" % abs_file}
	var bytes := FileAccess.get_file_as_bytes(abs_file).size()
	if bytes <= 0:
		return {"ok": false, "error": "下载文件为空"}
	if bytes > MAX_ARCHIVE_BYTES:
		return {"ok": false, "error": "下载文件超过上限（%d B）" % MAX_ARCHIVE_BYTES}
	var exp_size := int(info.get("expected_size", 0))
	if exp_size > 0 and bytes != exp_size:
		return {"ok": false, "error": "文件大小不符：上游 %d B，实际 %d B" % [exp_size, bytes]}
	var sha256 := CsManifestIO.sha256_file(abs_file)
	var exp256 := str(info.get("expected_sha256", "")).to_lower()
	if exp256 != "":
		if sha256 != exp256:
			return {"ok": false, "error": "sha256 校验失败：期望 %s…，实际 %s…" % [exp256.substr(0, 16), sha256.substr(0, 16)]}
		return {"ok": true, "error": "", "verified_by": "sha256", "sha256": sha256, "bytes": bytes}
	var exp1 := str(info.get("expected_sha1", "")).to_lower()
	if exp1 != "":
		var sha1 := _sha1_file(abs_file)
		if sha1 != exp1:
			return {"ok": false, "error": "npm shasum(SHA-1) 校验失败：期望 %s…，实际 %s…" % [exp1.substr(0, 12), sha1.substr(0, 12)]}
		return {"ok": true, "error": "", "verified_by": "sha1", "sha256": sha256, "sha1": sha1, "bytes": bytes}
	return {"ok": false, "error": "上游未提供 sha256/shasum 摘要，拒绝自动安装（可手动升级）", "sha256": sha256, "bytes": bytes}


static func _unsafe_rel(rel: String) -> bool:
	var n := rel.replace("\\", "/")
	if n == "" or n.begins_with("/") or n.contains(":"):
		return true
	for part in n.split("/"):
		if part == "..":
			return true
	return false


func _extract_zip(archive_abs: String, dest_abs: String) -> Dictionary:
	var zr := ZIPReader.new()
	var err := zr.open(archive_abs)
	if err != OK:
		return {"ok": false, "error": "无法打开 zip（错误码 %d）" % err}
	var total := 0
	var count := 0
	for rel in zr.get_files():
		var r := str(rel).replace("\\", "/")
		if r.ends_with("/"):
			continue
		if _unsafe_rel(r):
			zr.close()
			return {"ok": false, "error": "压缩包包含不安全路径：%s" % r}
		count += 1
		if count > MAX_EXTRACTED_FILES:
			zr.close()
			return {"ok": false, "error": "压缩包文件数超过上限（%d）" % MAX_EXTRACTED_FILES}
		var data := zr.read_file(r)
		total += data.size()
		if total > MAX_EXTRACTED_BYTES:
			zr.close()
			return {"ok": false, "error": "解压后体积超过上限（%d B）" % MAX_EXTRACTED_BYTES}
		var dst := dest_abs.path_join(r)
		DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
		var f := FileAccess.open(dst, FileAccess.WRITE)
		if f == null:
			zr.close()
			return {"ok": false, "error": "无法写出解压文件：%s" % r}
		f.store_buffer(data)
		f.close()
	zr.close()
	return {"ok": true, "error": "", "files": count, "bytes": total}


func _extract_tgz(archive_abs: String, dest_abs: String) -> Dictionary:
	var out_list: Array = []
	var code_list := OS.execute("tar", PackedStringArray(["-tzf", archive_abs]), out_list, true)
	if code_list != 0:
		return {"ok": false, "error": "tar 无法读取 tgz（退出码 %d；需要系统 tar）" % code_list}
	var entries := 0
	for line in out_list:
		var rel := str(line).strip_edges().replace("\\", "/")
		if rel == "" or rel.ends_with("/"):
			continue
		entries += 1
		if entries > MAX_EXTRACTED_FILES:
			return {"ok": false, "error": "压缩包文件数超过上限（%d）" % MAX_EXTRACTED_FILES}
		if _unsafe_rel(rel):
			return {"ok": false, "error": "压缩包包含不安全路径：%s" % rel}
	var out_x: Array = []
	var code := OS.execute("tar", PackedStringArray(["-xzf", archive_abs, "-C", dest_abs]), out_x, true)
	if code != 0:
		return {"ok": false, "error": "tar 解包失败（退出码 %d）" % code}
	return {"ok": true, "error": "", "files": entries, "bytes": 0}


func _extract_archive(archive_abs: String, dest_abs: String, archive_type: String) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(dest_abs)
	if archive_type == "zip":
		return _extract_zip(archive_abs, dest_abs)
	if archive_type == "tgz":
		return _extract_tgz(archive_abs, dest_abs)
	return {"ok": false, "error": "未知压缩格式：%s" % archive_type}


func _find_file_named(dir_abs: String, basename: String, depth: int = 0) -> String:
	if depth > 4:
		return ""
	var direct := dir_abs.path_join(basename)
	if FileAccess.file_exists(direct):
		return direct
	var da := DirAccess.open(dir_abs)
	if da == null:
		return ""
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if da.current_is_dir() and fn != "." and fn != "..":
			var r := _find_file_named(dir_abs.path_join(fn), basename, depth + 1)
			if r != "":
				da.list_dir_end()
				return r
		fn = da.get_next()
	da.list_dir_end()
	return ""


func _find_payload_root(extract_abs: String, binary_rel: String) -> Dictionary:
	if binary_rel == "":
		return {"ok": false, "error": "清单缺少 binary_rel"}
	var direct_bin := extract_abs.path_join(binary_rel)
	if FileAccess.file_exists(direct_bin):
		return {"ok": true, "root": extract_abs, "binary": direct_bin}
	var found := _find_file_named(extract_abs, binary_rel.get_file(), 0)
	if found == "":
		return {"ok": false, "error": "压缩包中找不到 %s" % binary_rel}
	var norm_f := found.replace("\\", "/")
	var norm_rel := binary_rel.replace("\\", "/")
	var root := ""
	if norm_f.ends_with("/" + norm_rel):
		root = norm_f.substr(0, norm_f.length() - norm_rel.length() - 1)
	elif found.get_base_dir() != "":
		root = found.get_base_dir()
	if root == "" or not FileAccess.file_exists(root.path_join(binary_rel)):
		return {"ok": false, "error": "压缩包结构不符合预期：%s 不在根目录下" % binary_rel}
	return {"ok": true, "root": root, "binary": root.path_join(binary_rel)}


# ── 冒烟测试 ────────────────────────────────────────────────────

func _trim_log(text: String, max_len: int = 800) -> String:
	var t := text.strip_edges()
	if t.length() <= max_len:
		return t
	return t.substr(t.length() - max_len)


func smoke_test(tool_id: String, binary_abs: String, work_dir_abs: String, ucfg_override: Dictionary = {}) -> Dictionary:
	var u := ucfg_override if not ucfg_override.is_empty() else _update_cfg(tool_id)
	if binary_abs == "" or not FileAccess.file_exists(binary_abs):
		return {"ok": false, "exit_code": -1, "log": "", "error": "冒烟测试找不到二进制：%s" % binary_abs}
	DirAccess.make_dir_recursive_absolute(work_dir_abs)
	# 通用夹具（测试用）：update.smoke_args 直接执行，退出码 0 即通过
	if u.has("smoke_args") and typeof(u.get("smoke_args", null)) == TYPE_ARRAY:
		var sargs: Array = (u.get("smoke_args", []) as Array).duplicate()
		var r0 := CsProcessRunner.run_sync(binary_abs, sargs)
		return {"ok": bool(r0.get("ok", false)), "exit_code": int(r0.get("exit_code", -1)), "log": _trim_log(str(r0.get("log", ""))), "error": "" if bool(r0.get("ok", false)) else "冒烟测试退出码 %d" % int(r0.get("exit_code", -1))}
	var kind := str(u.get("smoke_kind", tool_id))
	match kind:
		"sculta":
			var node := CsToolLocator.find_node_executable()
			if node == "":
				return {"ok": false, "exit_code": -1, "log": "", "error": "找不到 node.exe，无法运行 Sculta 冒烟"}
			var script_abs := work_dir_abs.path_join("smoke.sculta")
			var f := FileAccess.open(script_abs, FileAccess.WRITE)
			if f == null:
				return {"ok": false, "exit_code": -1, "log": "", "error": "无法写入 Sculta 冒烟脚本"}
			f.store_string("box(0.2, 0.2, 0.2)\n")
			f.close()
			var glb_abs := work_dir_abs.path_join("smoke_sculta.glb")
			var r := CsProcessRunner.run_sync(node, [binary_abs, "eval", "--strict", "--out", glb_abs, script_abs])
			var ok := bool(r.get("ok", false)) and FileAccess.file_exists(glb_abs)
			if ok:
				var head := FileAccess.get_file_as_bytes(glb_abs).slice(0, 4)
				ok = head.size() == 4 and head.get_string_from_ascii() == "glTF"
			return {"ok": ok, "exit_code": int(r.get("exit_code", -1)), "log": _trim_log(str(r.get("log", ""))), "error": "" if ok else "Sculta 冒烟失败（未产出有效 GLB）"}
		"hullyeah":
			var sample_abs := _project_abs(SMOKE_SAMPLE)
			if not FileAccess.file_exists(sample_abs):
				return {"ok": false, "exit_code": -1, "log": "", "error": "找不到冒烟输入 GLB：%s" % SMOKE_SAMPLE}
			var out_glb := work_dir_abs.path_join("smoke_ready.glb")
			var args: Array = ["eval", "--in", sample_abs, "--strict", "-e", "| weld()", "--glb", out_glb, "--json"]
			var r2 := CsProcessRunner.run_sync(binary_abs, args)
			var log2 := str(r2.get("log", ""))
			var ok2 := bool(r2.get("ok", false)) and FileAccess.file_exists(out_glb) and log2.find("\"ok\":true") >= 0
			return {"ok": ok2, "exit_code": int(r2.get("exit_code", -1)), "log": _trim_log(log2), "error": "" if ok2 else "Hullyeah 冒烟失败（未产出有效 GLB/JSON）"}
		"bonedry":
			var bd_out := work_dir_abs.path_join("smoke_biped.glb")
			var args3: Array = ["eval", "--strict", "-e", "rig = biped_rig(\"hero\", res=12)", "--out", bd_out]
			var r3 := CsProcessRunner.run_sync(binary_abs, args3)
			var ok3 := bool(r3.get("ok", false)) and FileAccess.file_exists(bd_out)
			return {"ok": ok3, "exit_code": int(r3.get("exit_code", -1)), "log": _trim_log(str(r3.get("log", ""))), "error": "" if ok3 else "BoneDry 冒烟失败（未导出 GLB）"}
	var args_v: Variant = u.get("version_args", ["--version"])
	var rv := CsProcessRunner.run_sync(binary_abs, args_v if typeof(args_v) == TYPE_ARRAY else ["--version"])
	return {"ok": bool(rv.get("ok", false)), "exit_code": int(rv.get("exit_code", -1)), "log": _trim_log(str(rv.get("log", ""))), "error": "" if bool(rv.get("ok", false)) else "版本/冒烟命令退出码 %d" % int(rv.get("exit_code", -1))}


# ── 目录工具 ────────────────────────────────────────────────────

func _rm_rf(target_abs: String) -> bool:
	if target_abs == "":
		return false
	if FileAccess.file_exists(target_abs):
		return DirAccess.remove_absolute(target_abs) == OK
	if not DirAccess.dir_exists_absolute(target_abs):
		return true
	var da := DirAccess.open(target_abs)
	if da == null:
		return false
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var child := target_abs.path_join(fn)
			if da.current_is_dir():
				_rm_rf(child)
			else:
				DirAccess.remove_absolute(child)
		fn = da.get_next()
	da.list_dir_end()
	return DirAccess.remove_absolute(target_abs) == OK


func _copy_dir(src_abs: String, dst_abs: String) -> bool:
	if not DirAccess.dir_exists_absolute(src_abs):
		return false
	if not DirAccess.dir_exists_absolute(dst_abs):
		if DirAccess.make_dir_recursive_absolute(dst_abs) != OK:
			return false
	var da := DirAccess.open(src_abs)
	if da == null:
		return false
	da.list_dir_begin()
	var fn := da.get_next()
	var ok := true
	while fn != "":
		if fn != "." and fn != ".." and fn != "_cs_backup.json":
			var sp := src_abs.path_join(fn)
			var dp := dst_abs.path_join(fn)
			if da.current_is_dir():
				if not _copy_dir(sp, dp):
					ok = false
					break
			else:
				if not CsManifestIO.copy_file(sp, dp):
					ok = false
					break
		fn = da.get_next()
	da.list_dir_end()
	return ok


func _replace_dir(src_abs: String, dst_abs: String) -> Dictionary:
	if not DirAccess.dir_exists_absolute(src_abs):
		return {"ok": false, "error": "源目录不存在：%s" % src_abs}
	DirAccess.make_dir_recursive_absolute(dst_abs.get_base_dir())
	var old_abs := dst_abs + ".__old_" + _stamp()
	var had_old := DirAccess.dir_exists_absolute(dst_abs)
	if had_old:
		if DirAccess.rename_absolute(dst_abs, old_abs) != OK:
			return {"ok": false, "error": "无法移开旧版本目录：%s" % dst_abs}
	var err := DirAccess.rename_absolute(src_abs, dst_abs)
	if err != OK:
		if had_old:
			DirAccess.rename_absolute(old_abs, dst_abs)
		return {"ok": false, "error": "替换目录失败（错误码 %d）" % err}
	if had_old:
		_rm_rf(old_abs)
	return {"ok": true, "error": ""}


# ── P1：安装、备份、回滚 ────────────────────────────────────────

func download_dest_path(tool_id: String, info: Dictionary) -> String:
	var ext := "zip"
	if str(info.get("archive_type", "")) == "tgz":
		ext = "tgz"
	var safe := str(info.get("asset_name", "archive")).replace(" ", "_")
	var re := RegEx.new()
	var clean := safe
	if re.compile("[^A-Za-z0-9._-]") == OK:
		clean = re.sub(safe, "_")
	return _staging_root_abs().path_join(tool_id + "_" + _stamp()).path_join(clean if clean.contains(".") else ("archive." + ext))


func _restore_backup(tool_id: String, record_history: bool) -> Dictionary:
	var b := _backup_status(tool_id)
	if not bool(b.get("exists", false)):
		return {"ok": false, "error": "没有可回滚的备份"}
	var backup_dir := str(b.get("dir", ""))
	var cfg := _tool_cfg(tool_id)
	var u := _update_cfg(tool_id)
	var install_res := str(b.get("install_dir_res", u.get("install_dir", "")))
	var install_abs := _abs_path(install_res)
	var cur := installed_info(tool_id)
	var cur_v := str(cur.get("version", ""))
	var staging := _staging_root_abs().path_join(tool_id + "_rollback_" + _stamp())
	_rm_rf(staging)
	DirAccess.make_dir_recursive_absolute(staging)
	if not _copy_dir(backup_dir, staging):
		_rm_rf(staging)
		return {"ok": false, "error": "复制备份失败：%s" % backup_dir}
	var b_rel := str(u.get("binary_rel", ""))
	var staged_bin := staging.path_join(b_rel)
	var smoke := smoke_test(tool_id, staged_bin, staging.path_join("smoke"))
	if not bool(smoke.get("ok", false)):
		_rm_rf(staging)
		return {"ok": false, "error": "备份冒烟未通过，未改动当前版本：%s" % str(smoke.get("error", ""))}
	var swap := _replace_dir(staging, install_abs)
	if not bool(swap.get("ok", false)):
		_rm_rf(staging)
		return {"ok": false, "error": str(swap.get("error", "恢复备份失败"))}
	var post := installed_info(tool_id)
	if not bool(post.get("exists", false)):
		return {"ok": false, "error": "恢复后找不到工具二进制，请手动检查：%s" % install_abs}
	var restored_v := str(post.get("version", ""))
	if (state.get("last_backup", {}) as Dictionary).has(tool_id):
		(state["last_backup"] as Dictionary).erase(tool_id)
	if record_history:
		_record_history("rollback", tool_id, true, "已回滚到备份版本 %s" % str(b.get("version", "")), cur_v, restored_v)
	else:
		save_state()
	return {"ok": true, "error": "", "tool_id": tool_id, "from_version": cur_v, "to_version": restored_v, "backup_dir": backup_dir}


func rollback_last(tool_id: String) -> Dictionary:
	var r := _restore_backup(tool_id, true)
	if not bool(r.get("ok", false)):
		_record_history("rollback", tool_id, false, str(r.get("error", "回滚失败")))
	return r


## 已下载的归档 → 校验 → 解包 → 冒烟 → 备份旧版 → 原子替换；任何一步失败不改动当前工具
func install_downloaded(tool_id: String, archive_abs: String, info: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var cfg := _tool_cfg(tool_id)
	var u := _update_cfg(tool_id)
	if cfg.is_empty() or not CsToolManifest.is_updateable(cfg):
		return {"ok": false, "stage": "config", "error": "该工具未配置自动更新源：%s" % tool_id}
	if get_mode() == "locked" and not bool(opts.get("ignore_lock", false)):
		return {"ok": false, "stage": "mode", "error": "当前为锁定版本模式，请先切换到「提示更新」或「自动更新稳定版」"}
	if not is_allowed_download_url(tool_id, info):
		var err_url := "下载地址不在白名单：%s" % str(info.get("download_url", ""))
		_record_history("upgrade", tool_id, false, err_url, "", str(info.get("latest_version", "")))
		return {"ok": false, "stage": "url", "error": err_url}
	var target_v := CsToolManifest.normalized_version(str(info.get("latest_version", "")))
	var before := installed_info(tool_id)
	var from_v := str(before.get("version", ""))
	var verify := verify_download(tool_id, archive_abs, info)
	if not bool(verify.get("ok", false)):
		_record_history("upgrade", tool_id, false, str(verify.get("error", "校验失败")), from_v, target_v)
		return {"ok": false, "stage": "verify", "error": str(verify.get("error", "校验失败")), "verify": verify}
	var staging_root := _staging_root_abs().path_join(tool_id + "_" + _stamp())
	_rm_rf(staging_root)
	var extract_dir := staging_root.path_join("extract")
	DirAccess.make_dir_recursive_absolute(extract_dir)
	var ext := _extract_archive(archive_abs, extract_dir, str(info.get("archive_type", u.get("archive_type", "zip"))))
	if not bool(ext.get("ok", false)):
		_rm_rf(staging_root)
		_record_history("upgrade", tool_id, false, str(ext.get("error", "解包失败")), from_v, target_v)
		return {"ok": false, "stage": "extract", "error": str(ext.get("error", "解包失败"))}
	var payload := _find_payload_root(extract_dir, str(u.get("binary_rel", "")))
	if not bool(payload.get("ok", false)):
		_rm_rf(staging_root)
		_record_history("upgrade", tool_id, false, str(payload.get("error", "解包结构不符")), from_v, target_v)
		return {"ok": false, "stage": "layout", "error": str(payload.get("error", "解包结构不符"))}
	var staged_binary := str(payload.get("binary", ""))
	var smoke := smoke_test(tool_id, staged_binary, staging_root.path_join("smoke"))
	if not bool(smoke.get("ok", false)):
		_rm_rf(staging_root)
		var err_smoke := "冒烟测试失败，未改动当前工具：%s" % str(smoke.get("error", ""))
		_record_history("upgrade", tool_id, false, err_smoke, from_v, target_v)
		return {"ok": false, "stage": "smoke", "error": err_smoke, "smoke": smoke}
	var backup_dir := ""
	if bool(before.get("exists", false)):
		var old_root := str(before.get("root_abs", ""))
		backup_dir = _backup_root_abs().path_join(tool_id).path_join("%s_%s" % [str(before.get("version", "unknown")) if str(before.get("version", "")) != "" else "unknown", _stamp()])
		_rm_rf(backup_dir)
		if not _copy_dir(old_root, backup_dir):
			_rm_rf(staging_root)
			var err_bk := "备份旧版本失败，未替换"
			_record_history("upgrade", tool_id, false, err_bk, from_v, target_v)
			return {"ok": false, "stage": "backup", "error": err_bk}
		CsManifestIO.write_json(backup_dir.path_join("_cs_backup.json"), {
			"tool_id": tool_id, "version": from_v, "created_at": Time.get_datetime_string_from_system(),
			"install_dir_res": str(u.get("install_dir", "")), "source": str(before.get("install_source", "")),
		})
		if typeof(state.get("last_backup", null)) != TYPE_DICTIONARY:
			state["last_backup"] = {}
		(state["last_backup"] as Dictionary)[tool_id] = {
			"version": from_v, "dir": backup_dir, "install_dir_res": str(u.get("install_dir", "")),
			"created_at": Time.get_datetime_string_from_system(), "source": str(before.get("install_source", "")),
		}
	var install_abs := _abs_path(str(u.get("install_dir", "")))
	var swap := _replace_dir(str(payload.get("root", "")), install_abs)
	if not bool(swap.get("ok", false)):
		_rm_rf(staging_root)
		var err_swap := str(swap.get("error", "替换失败"))
		_record_history("upgrade", tool_id, false, err_swap, from_v, target_v)
		return {"ok": false, "stage": "swap", "error": err_swap}
	var post := installed_info(tool_id)
	var post_v := str(post.get("version", ""))
	var post_ok := bool(post.get("exists", false)) and post_v != ""
	var post_err := "替换后找不到二进制或版本号"
	if post_ok and target_v != "" and post_v != "" and CsToolManifest.version_compare(post_v, target_v) != 0:
		post_ok = false
		post_err = "替换后版本不符：期望 %s，实际 %s" % [target_v, post_v]
	if not post_ok:
		var rb := _restore_backup(tool_id, false) if backup_dir != "" else {"ok": false}
		_rm_rf(staging_root)
		var err_post := "%s，%s" % [post_err, "已自动回滚" if bool(rb.get("ok", false)) else "自动回滚失败，请手动用备份恢复"]
		_record_history("upgrade", tool_id, false, err_post, from_v, target_v)
		return {"ok": false, "stage": "post", "error": err_post}
	if typeof(state.get("latest", null)) != TYPE_DICTIONARY:
		state["latest"] = {}
	var lv: Variant = (state["latest"] as Dictionary).get(tool_id, {})
	if typeof(lv) == TYPE_DICTIONARY:
		(lv as Dictionary)["available"] = false
		(lv as Dictionary)["can_upgrade"] = false
		(lv as Dictionary)["current_version"] = post_v
	_rm_rf(staging_root)
	var ok_msg := "已从 %s 升级到 %s（%s 校验，冒烟通过）" % [from_v if from_v != "" else "未安装", post_v, str(verify.get("verified_by", ""))]
	_record_history("upgrade", tool_id, true, ok_msg, from_v, post_v, {"sha256": str(verify.get("sha256", "")), "verified_by": str(verify.get("verified_by", "")), "asset": str(info.get("asset_name", ""))})
	return {"ok": true, "error": "", "tool_id": tool_id, "from_version": from_v, "to_version": post_v, "backup_dir": backup_dir, "verify": verify, "smoke": smoke}


# ── 诊断摘要 ────────────────────────────────────────────────────

func summary_text() -> String:
	var lines: Array[String] = []
	lines.append("CharacterStudio %s · 工具更新摘要" % CsPaths.plugin_version())
	lines.append("更新模式：%s ｜ 通道：stable ｜ 最近检查：%s" % [mode_label(get_mode()), str(state.get("last_check", "—"))])
	var missing := false
	for tid in CsToolManifest.tool_ids(manifest, true):
		var sn := snapshot(tid)
		var info: Dictionary = sn["info"]
		var latest: Dictionary = sn["latest"]
		var mark := "OK" if bool(info["exists"]) else "缺失"
		if not bool(info["exists"]):
			missing = true
		var latest_s := "—"
		if not latest.is_empty():
			latest_s = str(latest.get("latest_version", "")) if bool(latest.get("ok", false)) else "检查失败"
		lines.append("[%s] %s ｜ 已装=%s ｜ 最新=%s ｜ 状态=%s ｜ 模式=%s" % [mark, str(sn["label"]), str(info["version"]) if str(info["version"]) != "" else "?", latest_s, str(sn["status"]), mode_label(get_mode())])
		if not bool(info["exists"]) and str(info.get("install_hint", "")) != "":
			lines.append("     解决：%s" % str(info["install_hint"]))
	var hv: Variant = state.get("history", [])
	if typeof(hv) == TYPE_ARRAY and not (hv as Array).is_empty():
		lines.append("最近更新记录：")
		var n := 0
		for h in hv:
			if typeof(h) == TYPE_DICTIONARY and n < 8:
				var hd: Dictionary = h
				lines.append("  %s [%s] %s %s → %s ：%s" % [str(hd.get("time", "")), "OK" if bool(hd.get("ok", false)) else "失败", str(hd.get("tool_id", "")), str(hd.get("from_version", "")), str(hd.get("to_version", "")), str(hd.get("message", ""))])
				n += 1
	return "\n".join(lines)