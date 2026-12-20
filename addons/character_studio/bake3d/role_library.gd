extends RefCounted
## CharacterStudio v2.9.1 · 3D 外部角色库（GLB 接入契约 v1）
## 目录约定：<角色库根>/<role_id>/character.json + <role_id>/*.glb
## 只做扫描 / 真实 GLB 检查 / 元数据读取；不把大模型或外部资源打进插件包。

const CONTRACT_VERSION := 1
const DEFAULT_ROOTS: Array[String] = ["res://characters", "res://addons/character_studio/characters"]
const REQUIRED_HUMAN_BONES: Array[String] = ["Hips", "Spine", "Head"]
const RECOMMENDED_LIMB_BONES: Array[String] = ["LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"]
const ALLOWED_ACTIONS: Array[String] = ["idle", "walk", "run", "injured_walk", "injured_hold", "carry", "cane", "raise"]
const MAX_GLB_BYTES := 80 * 1024 * 1024
const DEFAULT_HEIGHT_M := 1.74

## Mixamo / 常见人形骨架 → 内部规范骨名（小写匹配，兼容 mixamorig: / mixamorig1: 前缀与空格）
const BONE_ALIASES := {
	"hips": "Hips", "pelvis": "Hips",
	"spine": "Spine", "spine1": "Spine1", "spine2": "Spine2", "spine3": "Spine2",
	"neck": "Neck", "head": "Head",
	"leftshoulder": "LeftShoulder", "rightshoulder": "RightShoulder",
	"leftarm": "LeftArm", "rightarm": "RightArm",
	"leftforearm": "LeftForeArm", "rightforearm": "RightForeArm",
	"lefthand": "LeftHand", "righthand": "RightHand",
	"leftupleg": "LeftUpLeg", "rightupleg": "RightUpLeg",
	"leftleg": "LeftLeg", "rightleg": "RightLeg",
	"leftfoot": "LeftFoot", "rightfoot": "RightFoot",
	"lefttoebase": "LeftToeBase", "righttoebase": "RightToeBase",
}


static func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p) if p.begins_with("res://") or p.begins_with("user://") else p


static func scan(roots: Array = [], strict_license: bool = false, deep: bool = true) -> Dictionary:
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
				var v := inspect_dir(r_abs.path_join(sub), String(root).path_join(sub), strict_license, deep)
				if bool(v.get("ok", false)):
					roles[String(v["role"]["id"])] = v["role"]
				elif v.get("found", false):
					invalid.append({"dir": String(root).path_join(sub), "blocks": v.get("blocks", []), "warnings": v.get("warnings", [])})
			sub = da.get_next()
		da.list_dir_end()
	return {"ok": true, "roles": roles, "invalid": invalid, "roots": use_roots}


static func find_role(role_id: String, extra_dir: String = "", strict_license: bool = false, deep: bool = true) -> Dictionary:
	if role_id == "":
		return {}
	if extra_dir != "":
		var v0 := inspect_dir(_abs(extra_dir), extra_dir, strict_license, deep)
		if bool(v0.get("ok", false)) and String(v0["role"]["id"]) == role_id:
			return v0["role"]
	for root in DEFAULT_ROOTS:
		var d := String(root).path_join(role_id)
		if DirAccess.dir_exists_absolute(_abs(d)):
			var v := inspect_dir(_abs(d), d, strict_license, deep)
			if bool(v.get("ok", false)) and String(v["role"]["id"]) == role_id:
				return v["role"]
	return {}


static func _safe_relative(rel: String) -> bool:
	var r := rel.strip_edges().replace("\\", "/")
	if r == "" or r.is_absolute_path() or r.begins_with("/"):
		return false
	if r.find(":") >= 0:
		return false
	for part in r.split("/"):
		if part == "..":
			return false
	return true


static func _canon_bone(raw: String) -> String:
	var s := raw.strip_edges()
	var cut := s.rfind(":")
	if cut >= 0:
		s = s.substr(cut + 1)
	s = s.replace(" ", "").replace(".", "").replace("-", "").replace("_", "").to_lower()
	if BONE_ALIASES.has(s):
		return String(BONE_ALIASES[s])
	# 兼容任意前缀（如 Armature|、骨架根名/前缀、Unreal 风格 root_pelvis 等）：取最长匹配的骨名后缀
	var best_key := ""
	for k in BONE_ALIASES.keys():
		var ks := String(k)
		if s.length() > ks.length() and s.ends_with(ks) and ks.length() > best_key.length():
			best_key = ks
	if best_key != "":
		return String(BONE_ALIASES[best_key])
	return ""


static func map_bones(raw_bones: Array) -> Dictionary:
	## 返回 {规范骨名: 原始骨名}；Mixamo 前缀（mixamorig:LeftArm）会映射到 LeftArm。
	var out: Dictionary = {}
	for b in raw_bones:
		var c := _canon_bone(String(b))
		if c != "" and not out.has(c):
			out[c] = String(b)
	return out


static func inspect_glb(path_abs: String) -> Dictionary:
	## 用 Godot 的 GLTFDocument 真实加载 GLB，检查网格、骨骼/蒙皮、动画 clip、材质贴图与包围盒。
	var out := {
		"ok": false, "error": "", "mesh_count": 0, "skin_count": 0, "skinned": false,
		"bones": [], "bone_map": {}, "animations": [], "material_count": 0,
		"textured_material_count": 0, "material_missing": false, "transparent_material_count": 0,
		"height": 0.0, "tri_count": 0,
	}
	if path_abs == "" or not FileAccess.file_exists(path_abs):
		out["error"] = "模型文件不存在"
		return out
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path_abs, st)
	if err != OK:
		out["error"] = "GLB 解析失败（错误码 %d）" % err
		return out
	var scene: Node = doc.generate_scene(st)
	if scene == null:
		out["error"] = "GLB 无法生成场景"
		return out
	var bones_seen: Dictionary = {}
	var anim_seen: Dictionary = {}
	var mat_seen: Dictionary = {}
	var min_v := Vector3(1e9, 1e9, 1e9)
	var max_v := Vector3(-1e9, -1e9, -1e9)
	var stack: Array = [{"n": scene, "xf": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var item: Dictionary = stack.pop_back()
		var n: Node = item["n"]
		var parent_xf: Transform3D = item["xf"]
		var xf := parent_xf
		if n is Node3D:
			xf = parent_xf * (n as Node3D).transform
		for ch in n.get_children():
			stack.append({"n": ch, "xf": xf})
		if n is Skeleton3D:
			var sk: Skeleton3D = n as Skeleton3D
			for bi in range(sk.get_bone_count()):
				bones_seen[String(sk.get_bone_name(bi))] = true
		if n is AnimationPlayer:
			for an in (n as AnimationPlayer).get_animation_list():
				anim_seen[String(an)] = true
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.mesh == null:
				continue
			out["mesh_count"] = int(out["mesh_count"]) + 1
			if mi.skin != null:
				out["skin_count"] = int(out["skin_count"]) + 1
				out["skinned"] = true
				if mi.skeleton != NodePath(""):
					var skn := mi.get_node_or_null(mi.skeleton)
					if skn is Skeleton3D:
						var sk2: Skeleton3D = skn as Skeleton3D
						for bi2 in range(sk2.get_bone_count()):
							bones_seen[String(sk2.get_bone_name(bi2))] = true
				else:
					for bj in range(mi.skin.get_bind_count()):
						var bn: StringName = mi.skin.get_bind_name(bj)
						if String(bn) != "":
							bones_seen[String(bn)] = true
			var mesh: Mesh = mi.mesh
			var mesh_aabb := mesh.get_aabb()
			if mesh_aabb.size.length() > 0.0:
				for ci in range(8):
					var corner := mesh_aabb.position + Vector3(
						mesh_aabb.size.x if (ci & 1) != 0 else 0.0,
						mesh_aabb.size.y if (ci & 2) != 0 else 0.0,
						mesh_aabb.size.z if (ci & 4) != 0 else 0.0)
					var wp := xf * corner
					min_v = Vector3(minf(min_v.x, wp.x), minf(min_v.y, wp.y), minf(min_v.z, wp.z))
					max_v = Vector3(maxf(max_v.x, wp.x), maxf(max_v.y, wp.y), maxf(max_v.z, wp.z))
			for si in range(mesh.get_surface_count()):
				var arr := mesh.surface_get_arrays(si)
				if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
					out["tri_count"] = int(out["tri_count"]) + (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				elif arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
					out["tri_count"] = int(out["tri_count"]) + (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
				var m: Material = mi.get_active_material(si)
				if m == null:
					m = mesh.surface_get_material(si)
				if m == null:
					continue
				var mid := m.get_instance_id()
				if mat_seen.has(mid):
					continue
				mat_seen[mid] = true
				out["material_count"] = int(out["material_count"]) + 1
				var has_tex := false
				var is_trans := false
				if m is StandardMaterial3D:
					var sm: StandardMaterial3D = m as StandardMaterial3D
					has_tex = sm.albedo_texture != null
					is_trans = sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
				elif m is ShaderMaterial:
					var shm: ShaderMaterial = m as ShaderMaterial
					has_tex = shm.get_shader_parameter("albedo_tex") != null
					if shm.get_shader_parameter("use_alpha") != null:
						is_trans = float(shm.get_shader_parameter("use_alpha")) > 0.5
				if has_tex:
					out["textured_material_count"] = int(out["textured_material_count"]) + 1
				if is_trans:
					out["transparent_material_count"] = int(out["transparent_material_count"]) + 1
	var bones: Array = bones_seen.keys()
	bones.sort()
	var anims: Array = anim_seen.keys()
	anims.sort()
	out["bones"] = bones
	out["bone_map"] = map_bones(bones)
	out["animations"] = anims
	if int(out["mesh_count"]) > 0 and min_v.x < 1e8:
		out["height"] = max_v.y - min_v.y
		out["aabb_min"] = [min_v.x, min_v.y, min_v.z]
		out["aabb_max"] = [max_v.x, max_v.y, max_v.z]
	out["material_missing"] = int(out["material_count"]) == 0 or int(out["textured_material_count"]) == 0
	out["ok"] = int(out["mesh_count"]) > 0
	if not bool(out["ok"]):
		out["error"] = "GLB 里没有可用网格"
	scene.free()
	return out


static func inspect_dir(dir_abs: String, dir_res: String = "", strict_license: bool = false, deep: bool = true) -> Dictionary:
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
	var src_rel := String(m.get("source_file", "")).strip_edges().replace("\\", "/")
	if src_rel == "":
		blocks.append("缺少 source_file")
	elif not _safe_relative(src_rel):
		blocks.append("source_file 必须是角色目录内的相对路径（禁止绝对路径与 ..）：%s" % src_rel)
	elif not (src_rel.to_lower().ends_with(".glb") or src_rel.to_lower().ends_with(".gltf")):
		blocks.append("source_file 必须是 .glb 或 .gltf：%s" % src_rel)
	var src_abs := dir_abs.path_join(src_rel) if _safe_relative(src_rel) else ""
	if src_rel != "" and src_abs != "" and not FileAccess.file_exists(src_abs):
		blocks.append("模型文件不存在：%s" % src_rel)
	var header_ok := false
	if src_rel != "" and src_abs != "" and FileAccess.file_exists(src_abs):
		var fa := FileAccess.open(src_abs, FileAccess.READ)
		if fa != null:
			var glb_size: int = fa.get_length()
			fa.close()
			if glb_size > MAX_GLB_BYTES:
				blocks.append("模型文件过大：%.1f MB（上限 80 MB，大模型请外置或做 LOD）" % (float(glb_size) / 1048576.0))
			elif src_rel.to_lower().ends_with(".glb"):
				var head := FileAccess.get_file_as_bytes(src_abs).slice(0, 12)
				if head.size() < 4 or head.slice(0, 4).get_string_from_ascii() != "glTF":
					blocks.append("GLB 文件头不是 glTF 二进制格式：%s" % src_rel)
				else:
					header_ok = true
			else:
				header_ok = true
	var scale := float(m.get("scale", 1.0))
	if scale < 0.2 or scale > 5.0:
		blocks.append("scale=%.3f 超出 0.2–5.0（契约：1 unit = 1 m）" % scale)
	var height_m := float(m.get("height_m", DEFAULT_HEIGHT_M))
	if height_m < 0.8 or height_m > 2.2:
		warnings.append("height_m=%.2f 超出 0.8–2.2 m，按 %.2f 处理" % [height_m, clampf(height_m, 0.8, 2.2)])
		height_m = clampf(height_m, 0.8, 2.2)
	elif height_m < 1.2 or height_m > 1.9:
		warnings.append("height_m=%.2f 超出建议范围 1.2–1.9 m（孩童/高大成人可用，确认比例）" % height_m)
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
	# 真实 GLB 检查
	var g: Dictionary = {"ok": false, "error": "未检查", "mesh_count": 0, "skin_count": 0, "bones": [], "bone_map": {},
		"animations": [], "material_count": 0, "textured_material_count": 0, "material_missing": false,
		"transparent_material_count": 0, "height": 0.0, "tri_count": 0}
	var missing_bones: Array = []
	var missing_clips: Array = []
	if deep and header_ok:
		g = inspect_glb(src_abs)
		if not bool(g.get("ok", false)):
			blocks.append("GLB 解析/内容校验失败：%s" % String(g.get("error", "未知错误")))
		else:
			var bmap: Dictionary = g.get("bone_map", {}) if g.get("bone_map", {}) is Dictionary else {}
			if rig_type == "humanoid":
				if (g.get("bones", []) as Array).is_empty():
					blocks.append("rig_type=humanoid 但 GLB 未发现骨骼（静态网格只能当 static 使用）")
				else:
					for rb in REQUIRED_HUMAN_BONES:
						if not bmap.has(rb):
							missing_bones.append(rb)
					if not missing_bones.is_empty():
						blocks.append("人形骨架缺少关键骨骼：%s（支持 Mixamo 命名自动映射）" % ", ".join(missing_bones))
					var missing_limb: Array = []
					for lb in RECOMMENDED_LIMB_BONES:
						if not bmap.has(lb):
							missing_limb.append(lb)
					if not missing_limb.is_empty():
						warnings.append("人形骨架缺少推荐四肢骨：%s（动作可能不完整）" % ", ".join(missing_limb))
					if int(g.get("skin_count", 0)) == 0:
						warnings.append("GLB 未发现蒙皮网格（MeshInstance3D.skin 为空），可能只能静态/刚性挂骨播放")
			var anims: Array = g.get("animations", []) if g.get("animations", []) is Array else []
			for aid2 in actions.keys():
				var clip_want := String((actions[aid2] as Dictionary).get("clip", ""))
				if clip_want != "" and not (clip_want in anims):
					missing_clips.append(clip_want)
					warnings.append("动作 %s 映射的 clip「%s」在 GLB 中未找到（该动作将跳过/静态回退）" % [aid2, clip_want])
			if rig_type == "humanoid" and not actions.is_empty() and missing_clips.size() >= actions.size():
				warnings.append("配置的全部动作 clip 均未在 GLB 中找到：将静态回退，请核对骨架/动作导出")
			if bool(g.get("material_missing", false)):
				if int(g.get("material_count", 0)) == 0:
					warnings.append("GLB 未检测到可用材质：烘焙可能呈默认纯色，请让 GLB 自带材质/贴图（material_missing）")
				else:
					warnings.append("GLB 材质均无 albedo 贴图：烘焙可能呈纯色，请让 GLB 自带贴图或提供材质重映射（material_missing）")
			var gh := float(g.get("height", 0.0))
			if gh > 0.0 and (gh < 0.2 or gh > 10.0):
				warnings.append("GLB 原始高度 %.2f m 异常（可能姿势/朝向/缩放不对）；烘焙会按 height_m=%.2f 归一" % [gh, height_m])
	var role := {
		"id": idv, "name": String(m.get("name", idv)), "dir": dir_res, "source_file": src_rel,
		"source_abs": src_abs, "source_res": dir_res.path_join(src_rel), "glb_bytes": 0,
		"scale": scale, "height_m": height_m, "applied_height": height_m * scale,
		"up_axis": up_axis, "forward_axis": forward_axis,
		"pivot": String(m.get("pivot", "feet")), "rig_type": rig_type,
		"actions": actions, "default_camera": camera, "materials": materials,
		"license": lic, "author": String(m.get("author", lic.get("author", ""))),
		"source_url": String(m.get("source_url", lic.get("source_url", ""))),
		"version": String(m.get("version", "1")), "contract_version": CONTRACT_VERSION,
		"glb_info": {
			"checked": deep and header_ok, "ok": bool(g.get("ok", false)), "error": String(g.get("error", "")),
			"mesh_count": int(g.get("mesh_count", 0)), "skin_count": int(g.get("skin_count", 0)),
			"tri_count": int(g.get("tri_count", 0)), "height": float(g.get("height", 0.0)),
			"bones": g.get("bones", []), "bone_map": g.get("bone_map", {}),
			"animations": g.get("animations", []), "material_count": int(g.get("material_count", 0)),
			"textured_material_count": int(g.get("textured_material_count", 0)),
			"transparent_material_count": int(g.get("transparent_material_count", 0)),
			"material_missing": bool(g.get("material_missing", false)),
		},
		"material_count": int(g.get("material_count", 0)),
		"textured_material_count": int(g.get("textured_material_count", 0)),
		"material_missing": bool(g.get("material_missing", false)),
		"missing_required_bones": missing_bones, "missing_action_clips": missing_clips,
		"blocks": blocks, "warnings": warnings,
	}
	if src_rel != "" and src_abs != "" and FileAccess.file_exists(src_abs):
		var fa2 := FileAccess.open(src_abs, FileAccess.READ)
		if fa2 != null:
			role["glb_bytes"] = fa2.get_length()
			fa2.close()
	return {"found": true, "ok": blocks.is_empty(), "blocks": blocks, "warnings": warnings, "role": role}


static func validate_role(role: Dictionary, deep: bool = true) -> Dictionary:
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
	if deep and FileAccess.file_exists(String(role.get("source_abs", ""))):
		var g := inspect_glb(String(role.get("source_abs", "")))
		if not bool(g.get("ok", false)):
			blocks.append("GLB 校验失败：%s" % String(g.get("error", "")))
		else:
			var bmap: Dictionary = g.get("bone_map", {})
			if rig == "humanoid":
				for rb in REQUIRED_HUMAN_BONES:
					if not bmap.has(rb):
						blocks.append("缺少关键骨骼：%s" % rb)
			for aid in acts.keys():
				var clip := String((acts[aid] as Dictionary).get("clip", "")) if acts[aid] is Dictionary else String(acts[aid])
				if clip != "" and not (clip in (g.get("animations", []) as Array)):
					warnings.append("动作 %s 的 clip「%s」不存在" % [aid, clip])
			if bool(g.get("material_missing", false)):
				warnings.append("GLB 未检测到材质/贴图，烘焙可能呈纯色")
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
	lines.append("高度（米）：%.2f" % float(role.get("height_m", DEFAULT_HEIGHT_M)))
	var wi: Dictionary = role.get("glb_info", {}) if role.get("glb_info", {}) is Dictionary else {}
	if bool(wi.get("checked", false)):
		lines.append("GLB：网格 %d / 蒙皮 %d / 骨骼 %d / 动画 %d / 材质 %d（带贴图 %d）" % [
			int(wi.get("mesh_count", 0)), int(wi.get("skin_count", 0)), (wi.get("bones", []) as Array).size(),
			(wi.get("animations", []) as Array).size(), int(wi.get("material_count", 0)), int(wi.get("textured_material_count", 0)),
		])
	for w in (role.get("warnings", []) if role.get("warnings", []) is Array else []):
		lines.append("注意：%s" % String(w))
	return "\n".join(lines) + "\n"