@tool
extends RefCounted
class_name CsToolLocator
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CsManifestIO := preload("res://addons/character_studio/core/manifest_io.gd")
const CsProcessRunner := preload("res://addons/character_studio/core/process_runner.gd")
## CharacterStudio v2.2 · 外部工具定位、版本、sha256、许可自检（core/tool_locator.gd）
## 外部工具一律独立进程调用，不把其代码合入插件；缺失时诊断给出下一步放置路径。

const NODE_CANDIDATES := [
	"C:/Program Files/nodejs/node.exe",
	"C:/Program Files (x86)/nodejs/node.exe",
]
const SCULTA_CLI := "res://tools/sculta/npm/node_modules/sculta-3d/bin/sculta.mjs"
const SCULTA_PKG := "res://tools/sculta/npm/node_modules/sculta-3d/package.json"
const SCULTA_LICENSE := "res://tools/sculta/npm/node_modules/sculta-3d/LICENSE"
const HULLYEAH_EXE := "res://tools/ecosystem/hullyeah/hullyeah-v0.4.0-windows-x86_64/hullyeah.exe"
const HULLYEAH_LICENSE := "res://tools/ecosystem/hullyeah/hullyeah-v0.4.0-windows-x86_64/LICENSE"
const HULLYEAH_CURRENT_EXE := "res://tools/ecosystem/hullyeah/current/hullyeah.exe"
const HULLYEAH_CURRENT_LICENSE := "res://tools/ecosystem/hullyeah/current/LICENSE"
const BONEDRY_EXE := "res://tools/ecosystem/bonedry/target/x86_64-pc-windows-msvc/release/bonedry.exe"
const BONEDRY_README := "res://tools/ecosystem/bonedry/README.md"
const BONEDRY_CURRENT_EXE := "res://tools/ecosystem/bonedry/current/bonedry.exe"
const BONEDRY_CURRENT_LICENSE := "res://tools/ecosystem/bonedry/current/LICENSE"
const TOOLS_MANIFEST := "res://addons/character_studio/tools_manifest.json"


static func expected_records() -> Dictionary:
	var v: Variant = CsManifestIO.read_json(TOOLS_MANIFEST)
	if typeof(v) == TYPE_DICTIONARY and (v as Dictionary).get("tools", {}) is Dictionary:
		return (v as Dictionary)["tools"]
	return {}


static func _annotate(item: Dictionary, expected: Dictionary) -> Dictionary:
	var exp_sha := str(expected.get("sha256", ""))
	var cur_sha := str(item.get("sha256", ""))
	var exp_ver := str(expected.get("required_version", item.get("required_version", "")))
	item["required_version"] = exp_ver
	item["sha_expected"] = exp_sha
	if exp_sha == "":
		item["sha_match"] = null
	else:
		item["sha_match"] = bool(item.get("exists", false)) and cur_sha == exp_sha
	var cv := str(item.get("version", ""))
	item["newer_than_baseline"] = false
	item["version_match"] = null
	if cv != "" and exp_ver != "":
		var need := exp_ver.trim_prefix(">=").trim_prefix("=").strip_edges()
		if exp_ver.begins_with(">="):
			# 仅数字版本粗略比较（node v22.11.0 / hullyeah 0.4.0）
			item["version_match"] = _version_ge(cv, need)
		elif not exp_ver.begins_with(">=") and _version_cmp(cv, need) > 0:
			# v2.3 自动更新：已升级到比基线更新的版本，版本视为匹配；sha256 由更新历史/摘要校验负责
			item["newer_than_baseline"] = true
			item["version_match"] = true
			item["sha_match"] = null
		else:
			item["version_match"] = cv.contains(need)
	return item


static func _version_cmp(have: String, need: String) -> int:
	var a := _ver_nums(have)
	var b := _ver_nums(need)
	for i in range(maxi(a.size(), b.size())):
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x > y:
			return 1
		if x < y:
			return -1
	return 0


static func _version_ge(have: String, need: String) -> bool:
	var a := _ver_nums(have)
	var b := _ver_nums(need)
	for i in range(maxi(a.size(), b.size())):
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x > y:
			return true
		if x < y:
			return false
	return true


static func _ver_nums(s: String) -> Array:
	var out: Array = []
	var cur := ""
	for ch in s:
		if ch >= "0" and ch <= "9":
			cur += ch
		else:
			if cur != "":
				out.append(int(cur))
				cur = ""
	if cur != "":
		out.append(int(cur))
	return out


static func find_node_executable() -> String:
	var envp := OS.get_environment("CS_NODE_EXE")
	if envp != "" and FileAccess.file_exists(CsPaths.abs(envp)):
		return envp
	for p in NODE_CANDIDATES:
		if FileAccess.file_exists(CsPaths.abs(p)):
			return p
	var out: Array = []
	if OS.execute("where", PackedStringArray(["node.exe"]), out, true) == 0 and out.size() > 0:
		var first := str(out[0]).strip_edges().split("\n")[0].strip_edges()
		if first != "" and FileAccess.file_exists(first):
			return first
	return ""


static func _read_json_res(res_path: String) -> Dictionary:
	var v: Variant = CsManifestIO.read_json(res_path)
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _first_line_version(res: String) -> String:
	if res == "" or not FileAccess.file_exists(CsPaths.abs(res)):
		return ""
	var r := CsProcessRunner.run_sync(res, ["--version"])
	if bool(r.get("ok", false)):
		var lines := str(r.get("log", "")).strip_edges().split("\n")
		return lines[0].strip_edges() if lines.size() > 0 else ""
	var txt := FileAccess.get_file_as_string(CsPaths.abs(res)).strip_edges()
	return txt.split("\n")[0].strip_edges()


static func _file_info(abs_path: String) -> Dictionary:
	if abs_path == "" or not FileAccess.file_exists(abs_path):
		return {"exists": false, "bytes": 0, "sha256": ""}
	return {"exists": true, "bytes": FileAccess.get_file_as_bytes(abs_path).size(), "sha256": CsManifestIO.sha256_file(abs_path)}


## 返回 4 个工具的自检条目：
## [{id,label,exists,path,version,bytes,sha256,license_path,license_exists,install_hint}]
static func inspect() -> Array:
	var out: Array = []
	# Node
	var node_p := find_node_executable()
	var node_abs := CsPaths.abs(node_p) if node_p != "" else ""
	var node_ver := _first_line_version(node_abs)
	out.append({
		"id": "node", "label": "Node.js（运行 Sculta CLI）", "exists": node_abs != "" and FileAccess.file_exists(node_abs),
		"path": node_abs, "version": node_ver, "bytes": _file_info(node_abs)["bytes"], "sha256": _file_info(node_abs)["sha256"],
		"required_version": ">=18", "license_path": "", "license_exists": true,
		"install_hint": "安装 Node.js 到 C:/Program Files/nodejs/node.exe，或设环境变量 CS_NODE_EXE 指向 node.exe",
	})
	# Sculta
	var scli_abs := CsPaths.abs(SCULTA_CLI)
	var spkg := _read_json_res(SCULTA_PKG)
	var s_ok := FileAccess.file_exists(scli_abs)
	out.append({
		"id": "sculta", "label": "Sculta（建模内核，GPL-3.0，仅独立进程）", "exists": s_ok and FileAccess.file_exists(CsPaths.abs(SCULTA_PKG)),
		"path": scli_abs, "version": str(spkg.get("version", "")), "required_version": "0.4.7",
		"bytes": _file_info(scli_abs)["bytes"], "sha256": _file_info(scli_abs)["sha256"],
		"license_path": CsPaths.abs(SCULTA_LICENSE), "license_exists": FileAccess.file_exists(CsPaths.abs(SCULTA_LICENSE)),
		"install_hint": "把 sculta-3d npm 包放到 tools/sculta/npm/node_modules/sculta-3d/（含 bin/sculta.mjs）",
	})
	# Hullyeah（优先 v2.3 自动更新的 current/，缺失时回退旧版目录）
	var h_res := HULLYEAH_CURRENT_EXE if FileAccess.file_exists(CsPaths.abs(HULLYEAH_CURRENT_EXE)) else HULLYEAH_EXE
	var h_lic_res := HULLYEAH_CURRENT_LICENSE if FileAccess.file_exists(CsPaths.abs(HULLYEAH_CURRENT_LICENSE)) else HULLYEAH_LICENSE
	var h_abs := CsPaths.abs(h_res)
	var h_ok := FileAccess.file_exists(h_abs)
	out.append({
		"id": "hullyeah", "label": "Hullyeah（网格处理 + 碰撞壳，MIT/Apache-2.0）", "exists": h_ok,
		"path": h_abs, "version": _first_line_version(h_abs) if h_ok else "", "required_version": "0.4.0",
		"bytes": _file_info(h_abs)["bytes"], "sha256": _file_info(h_abs)["sha256"],
		"license_path": CsPaths.abs(h_lic_res), "license_exists": FileAccess.file_exists(CsPaths.abs(h_lic_res)),
		"install_hint": "把 hullyeah-v0.4.0-windows-x86_64/ 放到 tools/ecosystem/hullyeah/；或在工具自检里一键升级",
	})
	# BoneDry（优先 current/，缺失时回退旧版目录）
	var b_res := BONEDRY_CURRENT_EXE if FileAccess.file_exists(CsPaths.abs(BONEDRY_CURRENT_EXE)) else BONEDRY_EXE
	var b_lic_res := BONEDRY_CURRENT_LICENSE if FileAccess.file_exists(CsPaths.abs(BONEDRY_CURRENT_LICENSE)) else BONEDRY_README
	var b_abs := CsPaths.abs(b_res)
	var b_ok := FileAccess.file_exists(b_abs)
	var b_license_note := "本地仅随 README/SKILL 标注 MIT，未附 LICENSE 文本；归属见 THIRD_PARTY_NOTICES.md"
	if b_lic_res == BONEDRY_CURRENT_LICENSE:
		b_license_note = "current/ 更新目录内 MIT LICENSE 文本"
	out.append({
		"id": "bonedry", "label": "BoneDry（真骨骼绑定/动画，MIT，仅独立进程）", "exists": b_ok,
		"path": b_abs, "version": _first_line_version(b_abs) if b_ok else "", "required_version": "0.2.0",
		"bytes": _file_info(b_abs)["bytes"], "sha256": _file_info(b_abs)["sha256"],
		"license_path": CsPaths.abs(b_lic_res), "license_exists": FileAccess.file_exists(CsPaths.abs(b_lic_res)),
		"license_note": b_license_note,
		"install_hint": "把 BoneDry Windows release（bonedry.exe）放到 tools/ecosystem/bonedry/；或在工具自检里一键升级",
	})
	var exp: Dictionary = expected_records()
	var out2: Array = []
	for it in out:
		var d: Dictionary = it
		var e: Dictionary = exp.get(str(d.get("id", "")), {}) if exp.get(str(d.get("id", "")), {}) is Dictionary else {}
		out2.append(_annotate(d, e))
	return out2


## 生成可直接复制的诊断文本
static func diagnosis_text() -> String:
	var lines: Array[String] = []
	lines.append("CharacterStudio %s · 工具自检" % CsPaths.plugin_version())
	lines.append("时间：%s ｜ Godot：%s ｜ 平台：%s" % [Time.get_datetime_string_from_system(), Engine.get_version_info().get("string", ""), OS.get_name()])
	for it in inspect():
		var mark := "OK" if bool(it["exists"]) else "缺失"
		var lic := "许可文本=有" if bool(it["license_exists"]) else "许可文本=无"
		var sha_note := "sha=未记录"
		if bool(it.get("newer_than_baseline", false)):
			sha_note = "sha=已升级版本（基线仅锁旧版）"
		elif it.get("sha_match", null) != null:
			sha_note = "sha=与基线一致" if bool(it["sha_match"]) else "sha=与基线不一致!"
		var ver_note := ""
		if it.get("version_match", null) != null and not bool(it["version_match"]):
			ver_note = " ｜ 版本与基线不符!"
		var sha16 := str(it["sha256"]).substr(0, 16) if str(it["sha256"]) != "" else "—"
		lines.append("[%s] %s ｜ 版本=%s（要求 %s）%s ｜ %s ｜ %d B ｜ sha256=%s ｜ %s ｜ %s" % [
			mark, str(it["label"]), str(it["version"]) if str(it["version"]) != "" else "?", str(it["required_version"]), ver_note,
			str(it["path"]), int(it["bytes"]), sha16, sha_note, lic])
		if it.has("license_note") and str(it.get("license_note", "")) != "":
			lines.append("     许可说明：%s" % str(it["license_note"]))
		if not bool(it["exists"]):
			lines.append("     解决：%s" % str(it["install_hint"]))
	return "\n".join(lines)


static func all_ok() -> bool:
	for it in inspect():
		if not bool(it["exists"]):
			return false
	return true