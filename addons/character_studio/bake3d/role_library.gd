extends RefCounted
## CharacterStudio v2.9 · 3D 外部角色库（GLB 接入契约 v1）
## 目录约定：<角色库根>/<role_id>/character.json + <role_id>/*.glb
## 只做扫描 / 校验 / 元数据读取；不把大模型或外部资源打进插件包。

const CONTRACT_VERSION := 1
const DEFAULT_ROOTS: Array[String] = ["res://characters", "res://addons/character_studio/characters"]
const REQUIRED_HUMAN_BONES: Array[String] = ["Hips", "Spine", "Head"]
const ALLOWED_ACTIONS: Array[String] = ["idle", "walk", "run", "injured_walk", "injured_hold", "carry", "cane", "raise"]
const MAX_GLB_BYTES := 80 * 1024 * 1024


static func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p) if p.begins_with("res://") or p.begins_with("user://") else p


static func scan(roots: Array = [], strict_license: bool = false) -> Dictionary:
	## 扫描角色库，返回 {ok, roles: {id: role_dict}, invalid: [{dir, blocks, warnings}], roots}
	var use_roots: Array = roots.duplicate() if not roots.is_empty() else DEFAULT_ROOTS.duplicate()
	var roles: Dictionary = {}
	var invalid: Array = []
	for root in use_roots:
		var r_abs := _abs(String(root))
		if not DirAccess.dir_exists_absolute(r_abs):
			continue
		var da := DirAccess.open(r_abs)
		if da == null:
			continue
		da.list_dir_begin()
		var sub := da.get_next()
		while sub != "":
			if da.current_is_dir() and not sub.begins_with("."):
				var v := inspect_dir(r_abs.path_join(sub), String(root).path_join(sub), strict_license)
				if bool(v.get("ok", false)):
					roles[String(v["role"]["id"])] = v["role"]
				elif v.get("found", false):
					invalid.append({"dir": String(root).path_join(sub), "blocks": v.get("blocks", []), "warnings": v.get("warnings", [])})
			sub = da.get_next()
		da.list_dir_end()
	return {"ok": true, "roles": roles, "invalid": invalid, "roots": use_roots}


static func find_role(role_id: String, extra_dir: String = "", strict_license: bool = false) -> Dictionary:
	if role_id == "":
		return {}
	if extra_dir != "":
		var v0 := inspect_dir(_abs(extra_dir), extra_dir, strict_license)
		if bool(v0.get("ok", false)) and String(v0["role"]["id"]) == role_id:
			return v0["role"]
	for root in DEFAULT_ROOTS:
		var d := String(root).path_join(role_id)
		if DirAccess.dir_exists_absolute(_abs(d)):
			var v := inspect_dir(_abs(d), d, strict_license)
			if bool(v.get("ok", false)) and String(v["role"]["id"]) == role_id:
				return v["role"]
	return {}


static func inspect_dir(dir_abs: String, dir_res: String = "", strict_license: bool = false) -> Dictionary:
	## 校验一个角色目录；返回 {found, ok, blocks, warnings, role}
	var blocks: Array = []
	var warnings: Array = []
	var meta_abs := dir_abs.path_join("character.json")
	if not FileAccess.file_exists(meta_abs):
		return {"found": false, "ok": false, "blocks": ["缺少 character.json"], "warnings": [], "role": {}}
	var raw := FileAccess.get_file_as_string(meta_abs)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return {"found": true, "ok": false, "blocks": ["character.json 不是合法 JSON 对象"], "warnings": [], "role": {}}
	var m: Dictionary = (parsed as Dictionary).duplicate(true)
	# 禁止嵌入脚本 / 可执行内容
	for k in ["script", "gdscript", "autoload", "exec"]:
		if m.has(k):
			blocks.append("角色元数据包含不允许的字段：%s（GLB 角色包只能含声明式数据与模型引用）" % k)
	var idv := String(m.get("id", "")).strip_edges()
	if idv == "":
		blocks.append("缺少角色 id")
	elif idv.contains("/") or idv.contains("\\") or idv.contains(".."):
		blocks.append("角色 id 含非法路径字符：%s" % idv)
	if not dir_res.is_empty() and idv != "" and dir_res.get_file() != idv:
		warnings.append("目录名 %s 与 id %s 不一致（以元数据 id 为准）" % [dir_res.get_file(), idv])
	var src_rel := String(m.get("source_file", "")).strip_edges()
	if src_rel == "":
		blocks.append("缺少 source_file")
	elif not (src_rel.to_lower().ends_with(".glb") or src_rel.to_lower().ends_with(".gltf")):
		blocks.append("source_file 必须是 .glb 或 .gltf：%s" % src_rel)
	var src_abs := dir_abs.path_join(src_rel)
	if src_rel != "" and not FileAccess.file_exists(src_abs):
		blocks.append("模型文件不存在：%s" % src_rel)
	var glb_size := 0
	if src_rel != "" and FileAccess.file_exists(src_abs):
		glb_size = FileAccess.open(src_abs, FileAccess.READ).get_length()
		if glb_size > MAX_GLB_BYTES:
			blocks.append("模型文件过大：%.1f MB（上限 80 MB，大模型请外置或做 LOD）" % (float(glb_size) / 1048576.0))
		elif src_rel.to_lower().ends_with(".glb"):
			var head := FileAccess.get_file_as_bytes(src_abs).slice(0, 12)
			if head.size() < 4 or head.slice(0, 4).get_string_from_ascii() != "glTF":
				blocks.append("GLB 文件头不是 glTF 二进制格式：%s" % src_rel)
	var scale := float(m.get("scale", 1.0))
	if scale < 0.2 or scale > 5.0:
		blocks.append("scale=%.3f 超出 0.2–5.0（契约：1 unit = 1 m）" % scale)
	var up_axis := String(m.get("up_axis", "y")).to_lower()
	if up_axis != "y":
		blocks.append("up_axis=%s 不支持（契约要求 Y-up）" % up_axis)
	var forward_axis := String(m.get("forward_axis", "-z")).to_lower()
	if forward_axis != "-z":
		warnings.append("forward_axis=%s 与契约默认 -Z 不同，烘焙前请确认朝向，否则左右/背面可能反转" % forward_axis)
	var rig_type := String(m.get("rig_type", "static")).to_lower()
	if not (rig_type in ["humanoid", "static", "none"]):
		blocks.append("rig_type=%s 非法（humanoid/static/none）" % rig_type)
	var actions_in: Variant = m.get("actions", {})
	var actions: Dictionary = {}
	if actions_in is Dictionary:
		for aid in (actions_in as Dictionary).keys():
			var akey := String(aid)
			if not (akey in ALLOWED_ACTIONS):
				warnings.append("未知动作名 %s 已忽略（允许：%s）" % [akey, ", ".join(ALLOWED_ACTIONS)])
				continue
			var av: Variant = (actions_in as Dictionary)[aid]
			if av is String:
				actions[akey] = {"clip": String(av), "loop": akey in ["idle", "walk", "run"], "root_motion": "in_place"}
			elif av is Dictionary:
				var clip := String((av as Dictionary).get("clip", ""))
				if clip == "":
					warnings.append("动作 %s 未填写 clip 名" % akey)
					continue
				actions[akey] = {"clip": clip, "loop": bool((av as Dictionary).get("loop", akey in ["idle", "walk", "run"])), "root_motion": String((av as Dictionary).get("root_motion", "in_place"))}
			else:
				warnings.append("动作 %s 配置格式异常（需字符串或对象）" % akey)
	elif actions_in != null:
		blocks.append("actions 字段必须是对象")
	if rig_type == "humanoid" and actions.is_empty():
		warnings.append("声明为 humanoid 但未配置任何动作映射：将静态回退或仅播放无动作静止帧")
	# 许可：默认本地自用可空，严格对外模式缺许可直接拦截
	var lic_raw: Variant = m.get("license", {})
	var lic: Dictionary = {"license": "", "author": "", "source_url": "", "commercial_ok": false, "attribution_required": false, "version": ""}
	if lic_raw is Dictionary:
		for k in lic.keys():
			if (lic_raw as Dictionary).has(k):
				lic[k] = (lic_raw as Dictionary)[k]
	elif lic_raw is String:
		lic["license"] = String(lic_raw)
	lic["license"] = String(lic["license"]).strip_edges()
	if lic["license"] == "":
		if strict_license:
			blocks.append("缺少许可声明（严格对外模式要求 license 非空；本地自用可标 local_only）")
		else:
			warnings.append("未声明许可，仅可本地自用；对外发布前必须补 license/author/source_url")
		lic["license"] = "local_only"
	var mats_in: Variant = m.get("materials", {})
	var materials: Dictionary = mats_in if mats_in is Dictionary else {}
	var cam_in: Variant = m.get("default_camera", {})
	var camera: Dictionary = cam_in if cam_in is Dictionary else {}
	var role := {
		"id": idv, "name": String(m.get("name", idv)), "dir": dir_res, "source_file": src_rel,
		"source_abs": src_abs, "source_res": dir_res.path_join(src_rel), "glb_bytes": glb_size,
		"scale": scale, "up_axis": up_axis, "forward_axis": forward_axis,
		"pivot": String(m.get("pivot", "feet")), "rig_type": rig_type,
		"actions": actions, "default_camera": camera, "materials": materials,
		"license": lic, "author": String(m.get("author", lic.get("author", ""))),
		"source_url": String(m.get("source_url", lic.get("source_url", ""))),
		"version": String(m.get("version", "1")), "contract_version": CONTRACT_VERSION,
		"blocks": blocks, "warnings": warnings,
	}
	return {"found": true, "ok": blocks.is_empty(), "blocks": blocks, "warnings": warnings, "role": role}


static func validate_role(role: Dictionary) -> Dictionary:
	var blocks: Array = []
	var warnings: Array = []
	if String(role.get("id", "")) == "":
		blocks.append("缺少角色 id")
	if not FileAccess.file_exists(String(role.get("source_abs", ""))):
		blocks.append("模型文件不存在")
	var rig := String(role.get("rig_type", "static"))
	var acts: Dictionary = role.get("actions", {}) if role.get("actions", {}) is Dictionary else {}
	if rig == "humanoid" and acts.is_empty():
		warnings.append("人形角色未配置动作：将静态回退")
	return {"ok": blocks.is_empty(), "blocks": blocks, "warnings": warnings}


static func build_license_credits(role: Dictionary) -> String:
	var lic: Dictionary = role.get("license", {}) if role.get("license", {}) is Dictionary else {}
	var lines: Array[String] = ["CharacterStudio 3D 角色资源许可清单", "================================", ""]
	lines.append("角色 ID：%s" % String(role.get("id", "")))
	lines.append("角色名：%s" % String(role.get("name", "")))
	lines.append("作者：%s" % String(role.get("author", lic.get("author", ""))))
	lines.append("来源：%s" % String(role.get("source_url", lic.get("source_url", ""))))
	lines.append("许可：%s" % String(lic.get("license", "")))
	lines.append("允许商用：%s" % ("是" if bool(lic.get("commercial_ok", false)) else "未声明/否"))
	lines.append("需要署名：%s" % ("是" if bool(lic.get("attribution_required", false)) else "否"))
	lines.append("版本：%s" % String(role.get("version", lic.get("version", ""))))
	return "\n".join(lines) + "\n"