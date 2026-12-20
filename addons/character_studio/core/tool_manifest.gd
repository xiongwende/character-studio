@tool
extends RefCounted
class_name CsToolManifest
const CsManifestIO := preload("res://addons/character_studio/core/manifest_io.gd")
## CharacterStudio v2.3 · 外部工具清单 v2（纯解析/校验，不联网、不写文件）
## 清单仍是旧 CsToolLocator 的基线与许可单一来源；v2 增加更新源、安装落位、命令契约。
## 设计约束：只解析稳定版；不静默替换；上游必须提供可校验摘要才允许自动安装。

const SCHEMA_VERSION := 2
const MODES: Array[String] = ["locked", "notify", "auto"]
const DEFAULT_MODE := "notify"
const KNOWN_ORDER: Array[String] = ["node", "sculta", "hullyeah", "bonedry"]
const UPDATE_KINDS: Array[String] = ["npm", "github_release"]
const ARCHIVE_TYPES: Array[String] = ["zip", "tgz"]


static func load_manifest(path: String = "res://addons/character_studio/tools_manifest.json") -> Dictionary:
	var v: Variant = CsManifestIO.read_json(path)
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func validate(manifest: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	if manifest.is_empty():
		return {"ok": false, "errors": ["清单为空或 JSON 解析失败"]}
	if int(manifest.get("schema", 0)) != SCHEMA_VERSION:
		errors.append("schema 必须为 %d" % SCHEMA_VERSION)
	var tools_v: Variant = manifest.get("tools", null)
	if typeof(tools_v) != TYPE_DICTIONARY or (tools_v as Dictionary).is_empty():
		errors.append("缺少 tools 字典")
		return {"ok": false, "errors": errors}
	var tools: Dictionary = tools_v
	for tid in KNOWN_ORDER:
		if not tools.has(tid):
			errors.append("缺少工具：%s" % tid)
	var seen_ids: Array[String] = []
	for key in tools.keys():
		var tid := str(key)
		seen_ids.append(tid)
		var tv: Variant = tools[key]
		if typeof(tv) != TYPE_DICTIONARY:
			errors.append("%s：配置不是字典" % tid)
			continue
		var t: Dictionary = tv
		if str(t.get("required_version", "")) == "":
			errors.append("%s：缺少 required_version" % tid)
		if str(t.get("license", "")) == "":
			errors.append("%s：缺少 license" % tid)
		var kind := str(t.get("update_kind", ""))
		if not UPDATE_KINDS.has(kind):
			if tid != "node" and kind != "notify_only" and kind != "":
				errors.append("%s：未知 update_kind=%s" % [tid, kind])
			continue
		var uv: Variant = t.get("update", null)
		if typeof(uv) != TYPE_DICTIONARY:
			errors.append("%s：update 配置缺失" % tid)
			continue
		var u: Dictionary = uv
		if str(u.get("kind", kind)) != kind:
			errors.append("%s：update.kind 与 update_kind 不一致" % tid)
		if str(u.get("install_dir", "")) == "":
			errors.append("%s：缺少 update.install_dir" % tid)
		if str(u.get("binary_rel", "")) == "":
			errors.append("%s：缺少 update.binary_rel" % tid)
		var at := str(u.get("archive_type", ""))
		if not ARCHIVE_TYPES.has(at):
			errors.append("%s：未知 archive_type=%s" % [tid, at])
		if kind == "npm":
			if str(u.get("package", "")) == "":
				errors.append("%s：npm 缺少 package" % tid)
			if str(u.get("metadata_url", "")) == "":
				errors.append("%s：npm 缺少 metadata_url" % tid)
		elif kind == "github_release":
			if str(u.get("repo", "")) == "":
				errors.append("%s：github_release 缺少 repo" % tid)
			if str(u.get("api_url", "")) == "":
				errors.append("%s：github_release 缺少 api_url" % tid)
			var pat := str(u.get("asset_pattern", ""))
			if pat == "":
				errors.append("%s：github_release 缺少 asset_pattern" % tid)
			else:
				var re := RegEx.new()
				if re.compile(pat) != OK:
					errors.append("%s：asset_pattern 正则无效" % tid)
	if int(manifest.get("schema", 0)) == SCHEMA_VERSION:
		for required_update in ["sculta", "hullyeah", "bonedry"]:
			if tools.has(required_update):
				var k2 := str((tools[required_update] as Dictionary).get("update_kind", ""))
				if not UPDATE_KINDS.has(k2):
					errors.append("%s：必须配置可用更新源（npm / github_release）" % required_update)
	var default_mode := str((manifest.get("update", {}) as Dictionary).get("default_mode", DEFAULT_MODE)) if typeof(manifest.get("update", {})) == TYPE_DICTIONARY else DEFAULT_MODE
	if not MODES.has(default_mode):
		errors.append("update.default_mode 非法：%s" % default_mode)
	return {"ok": errors.is_empty(), "errors": errors, "tool_ids": seen_ids}


static func tool_ids(manifest: Dictionary, include_extra: bool = true) -> Array[String]:
	var out: Array[String] = []
	var tools_v: Variant = manifest.get("tools", {})
	var tools: Dictionary = tools_v if typeof(tools_v) == TYPE_DICTIONARY else {}
	for tid in KNOWN_ORDER:
		if tools.has(tid):
			out.append(tid)
	if include_extra:
		for key in tools.keys():
			var k := str(key)
			if not out.has(k):
				out.append(k)
	return out


static func normalized_version(s: String) -> String:
	var v := s.strip_edges()
	if v.begins_with("v") or v.begins_with("V"):
		v = v.substr(1)
	return v


static func version_nums(s: String) -> Array:
	var out: Array = []
	var cur := ""
	for ch in normalized_version(s):
		if ch >= "0" and ch <= "9":
			cur += ch
		else:
			if cur != "":
				out.append(int(cur))
				cur = ""
	if cur != "":
		out.append(int(cur))
	return out


## 返回 -1 / 0 / 1（仅比较数字段；稳定版不含预发布后缀）
static func version_compare(a: String, b: String) -> int:
	var aa := version_nums(a)
	var bb := version_nums(b)
	for i in range(maxi(aa.size(), bb.size())):
		var x := int(aa[i]) if i < aa.size() else 0
		var y := int(bb[i]) if i < bb.size() else 0
		if x > y:
			return 1
		if x < y:
			return -1
	return 0


static func is_newer(latest: String, current: String) -> bool:
	if latest.strip_edges() == "":
		return false
	if current.strip_edges() == "":
		return true
	return version_compare(latest, current) > 0


static func update_kind(tool_cfg: Dictionary) -> String:
	return str(tool_cfg.get("update_kind", ""))


static func is_updateable(tool_cfg: Dictionary) -> bool:
	return UPDATE_KINDS.has(update_kind(tool_cfg))


static func update_url(tool_cfg: Dictionary) -> String:
	var u: Dictionary = tool_cfg.get("update", {}) if typeof(tool_cfg.get("update", {})) == TYPE_DICTIONARY else {}
	if update_kind(tool_cfg) == "npm":
		return str(u.get("metadata_url", ""))
	if update_kind(tool_cfg) == "github_release":
		return str(u.get("api_url", ""))
	return ""


static func _excerpt(text: String, max_len: int = 600) -> String:
	var t := text.strip_edges()
	if t.length() <= max_len:
		return t
	return t.substr(0, max_len) + "…"


## 把上游原始 JSON 解析成统一更新信息；不判断是否比本地新（由管理器判断）
static func parse_update_info(tool_id: String, tool_cfg: Dictionary, payload: Variant) -> Dictionary:
	var kind := update_kind(tool_cfg)
	match kind:
		"npm":
			return parse_npm_payload(tool_id, tool_cfg, payload)
		"github_release":
			return parse_github_payload(tool_id, tool_cfg, payload)
	return {"ok": false, "error": "该工具未配置自动更新源（%s）" % tool_id}


static func parse_npm_payload(tool_id: String, tool_cfg: Dictionary, payload: Variant) -> Dictionary:
	if typeof(payload) != TYPE_DICTIONARY:
		return {"ok": false, "error": "npm 响应不是 JSON 对象"}
	var p: Dictionary = payload
	var ver := normalized_version(str(p.get("version", "")))
	if ver == "":
		return {"ok": false, "error": "npm 响应缺少 version"}
	if ver.contains("-"):
		return {"ok": false, "error": "上游 latest 指向预发布版本 %s，稳定渠道不自动采用" % ver}
	var dist_v: Variant = p.get("dist", null)
	if typeof(dist_v) != TYPE_DICTIONARY:
		return {"ok": false, "error": "npm 响应缺少 dist"}
	var dist: Dictionary = dist_v
	var url := str(dist.get("tarball", ""))
	if url == "":
		return {"ok": false, "error": "npm 响应缺少 dist.tarball"}
	var u: Dictionary = tool_cfg.get("update", {}) if typeof(tool_cfg.get("update", {})) == TYPE_DICTIONARY else {}
	return {
		"ok": true, "error": "", "tool_id": tool_id, "update_kind": "npm",
		"latest_version": ver, "download_url": url,
		"asset_name": "%s-%s.tgz" % [str(u.get("package", tool_id)), ver],
		"archive_type": str(u.get("archive_type", "tgz")),
		"expected_sha256": "", "expected_sha1": str(dist.get("shasum", "")).to_lower(),
		"integrity": str(dist.get("integrity", "")),
		"expected_size": 0,
		"release_notes": "", "release_url": "https://www.npmjs.com/package/%s/v/%s" % [str(u.get("package", tool_id)), ver],
		"upstream_license": str(p.get("license", "")) if typeof(p.get("license", "")) == TYPE_STRING else "",
		"prerelease": false, "channel": "stable",
	}


static func parse_github_payload(tool_id: String, tool_cfg: Dictionary, payload: Variant) -> Dictionary:
	if typeof(payload) != TYPE_DICTIONARY:
		return {"ok": false, "error": "GitHub 响应不是 JSON 对象"}
	var p: Dictionary = payload
	if p.has("message") and not p.has("tag_name"):
		return {"ok": false, "error": "GitHub API 返回错误：%s" % str(p.get("message", ""))}
	var ver := normalized_version(str(p.get("tag_name", "")))
	if ver == "":
		return {"ok": false, "error": "Release 响应缺少 tag_name"}
	if bool(p.get("draft", false)):
		return {"ok": false, "error": "最新 Release 是草稿，跳过"}
	if bool(p.get("prerelease", false)) or ver.contains("-"):
		return {"ok": false, "error": "最新 Release 是预发布版本 %s，稳定渠道不自动采用" % ver}
	var u: Dictionary = tool_cfg.get("update", {}) if typeof(tool_cfg.get("update", {})) == TYPE_DICTIONARY else {}
	var pattern := str(u.get("asset_pattern", ""))
	var re := RegEx.new()
	if re.compile(pattern) != OK:
		return {"ok": false, "error": "清单 asset_pattern 无效"}
	var chosen: Dictionary = {}
	var assets_v: Variant = p.get("assets", [])
	if typeof(assets_v) == TYPE_ARRAY:
		for av in assets_v:
			if typeof(av) != TYPE_DICTIONARY:
				continue
			var a: Dictionary = av
			if a.has("state") and str(a.get("state", "")) != "uploaded":
				continue
			if re.search(str(a.get("name", ""))) != null:
				chosen = a
				break
	if chosen.is_empty():
		return {"ok": false, "error": "Release %s 没有匹配 %s 的 Windows 资产" % [ver, pattern]}
	var digest := str(chosen.get("digest", ""))
	var sha256 := ""
	if digest.begins_with("sha256:"):
		sha256 = digest.trim_prefix("sha256:").to_lower()
	elif digest.length() == 64:
		sha256 = digest.to_lower()
	var url := str(chosen.get("browser_download_url", ""))
	if url == "":
		return {"ok": false, "error": "匹配资产缺少 browser_download_url"}
	var size_i := int(chosen.get("size", 0))
	return {
		"ok": true, "error": "", "tool_id": tool_id, "update_kind": "github_release",
		"latest_version": ver, "download_url": url,
		"asset_name": str(chosen.get("name", "")),
		"archive_type": str(u.get("archive_type", "zip")),
		"expected_sha256": sha256, "expected_sha1": "", "integrity": "",
		"expected_size": size_i,
		"release_notes": _excerpt(str(p.get("body", ""))),
		"release_url": str(p.get("html_url", "")),
		"upstream_license": "", "prerelease": false, "channel": "stable",
	}