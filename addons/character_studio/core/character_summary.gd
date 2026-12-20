@tool
extends RefCounted
## CharacterStudio v2.4–v2.5 · 角色成品汇总（core/character_summary.gd）
## 扫描 build/stage_studio/sprite_bake 与 assets/art/character_studio_bake 的 3D→2D 烘焙产物，
## 以及 addons/character_studio/roles + templates 的旧版 2D 纸片人模板，汇总为一份 index.json。
## 角色工坊只读这份汇总；烘焙/绑定/回退/队列完成后由 sculta_panel 调 rebuild() 自动刷新，不手工搬文件。
## 说明：默认 index 写 assets/art/character_studio_bake/index.json（不写盘外绝对路径，便于打包/发布）。

const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const SCHEMA := 1
const DEFAULT_INDEX := "res://assets/art/character_studio_bake/index.json"
const DEFAULT_LEGACY_ROLES := "res://addons/character_studio/roles"
const DEFAULT_LEGACY_TEMPLATES := "res://addons/character_studio/templates"
const LEGACY_DEFAULT_CELL := Vector2i(64, 96)
const LEGACY_DEFAULT_ANCHOR := Vector2i(32, 90)
const LEGACY_DEFAULT_FOOT := 9
const DIRS_4: Array[String] = ["down", "left", "right", "up"]


static func default_options() -> Dictionary:
	return {
		"build_root": CsPaths.SPRITE_BAKE_DIR,
		"asset_root": CsPaths.GODOT_BAKE_ASSET_ROOT,
		"index_path": DEFAULT_INDEX,
		"legacy_roles_root": DEFAULT_LEGACY_ROLES,
		"legacy_templates_root": DEFAULT_LEGACY_TEMPLATES,
		"write": true,
		"generated_at": "",
	}


static func rebuild(overrides: Dictionary = {}) -> Dictionary:
	var opts := default_options()
	for k in overrides.keys():
		opts[str(k)] = overrides[k]
	var build_root := str(opts["build_root"])
	var asset_root := str(opts["asset_root"])
	var legacy_roles_root := str(opts["legacy_roles_root"])
	var legacy_templates_root := str(opts["legacy_templates_root"])
	var generated_at := str(opts.get("generated_at", ""))
	if generated_at == "":
		generated_at = Time.get_datetime_string_from_system()
	var legacy_roles := _scan_legacy_roles(legacy_roles_root, legacy_templates_root)
	var leg_names := {}
	for le in legacy_roles:
		leg_names[str(le.get("id", ""))] = str(le.get("name", ""))
	var roles := _scan_baked_roles(build_root, asset_root, leg_names)
	var baked_ok := 0
	for r in roles:
		if bool((r.get("validation", {}) as Dictionary).get("ok", false)):
			baked_ok += 1
	var legacy_ok := 0
	for lr in legacy_roles:
		if bool((lr.get("validation", {}) as Dictionary).get("ok", false)):
			legacy_ok += 1
	var index := {
		"schema": SCHEMA,
		"generator": "CharacterStudio %s · 角色成品汇总" % CsPaths.plugin_version(),
		"generated_at": generated_at,
		"build_root": build_root,
		"asset_root": asset_root,
		"roles": roles,
		"legacy_roles": legacy_roles,
		"counts": {
			"baked": roles.size(),
			"baked_ok": baked_ok,
			"baked_issue": roles.size() - baked_ok,
			"legacy": legacy_roles.size(),
			"legacy_ok": legacy_ok,
			"legacy_issue": legacy_roles.size() - legacy_ok,
		},
	}
	if bool(opts.get("write", true)):
		write_index(index, str(opts["index_path"]))
	return index


static func load_index(index_path: String = DEFAULT_INDEX) -> Dictionary:
	var j := _read_json(index_path)
	if j.is_empty():
		return {}
	if int(j.get("schema", 0)) != SCHEMA:
		return {}
	if not (j.get("roles") is Array) or not (j.get("legacy_roles") is Array):
		return {}
	return j


## 读现有 index；不存在/损坏时自动扫描并写一份（不抛错，失败时返回内存汇总）。
static func load_or_build(overrides: Dictionary = {}) -> Dictionary:
	var opts := default_options()
	for k in overrides.keys():
		opts[str(k)] = overrides[k]
	var index_path := str(opts["index_path"])
	var loaded := load_index(index_path)
	if not loaded.is_empty():
		return loaded
	return rebuild(opts)


static func write_index(index: Dictionary, index_path: String = DEFAULT_INDEX) -> bool:
	var abs_path := _abs(index_path)
	var dir_abs := abs_path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir_abs)
	var tmp_abs := abs_path + ".tmp"
	var f := FileAccess.open(tmp_abs, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(index, "  ") + "\n")
	f.close()
	if DirAccess.rename_absolute(tmp_abs, abs_path) != OK:
		DirAccess.remove_absolute(abs_path)
		if DirAccess.rename_absolute(tmp_abs, abs_path) != OK:
			DirAccess.remove_absolute(tmp_abs)
			return false
	return true


static func find_role(index: Dictionary, role_id: String, kind: String = "baked") -> Dictionary:
	var key := "roles" if kind == "baked" else "legacy_roles"
	for r in index.get(key, []):
		if r is Dictionary and str((r as Dictionary).get("id", "")) == role_id:
			return r
	return {}


static func summary_text(index: Dictionary) -> String:
	var roles: Array = index.get("roles", [])
	var legacy: Array = index.get("legacy_roles", [])
	var ok_cnt := 0
	var latest := ""
	for r in roles:
		var rd: Dictionary = r
		if bool((rd.get("validation", {}) as Dictionary).get("ok", false)):
			ok_cnt += 1
		var dt := str(rd.get("date", ""))
		if dt > latest:
			latest = dt
	var txt := "成品汇总：%d 个角色（正常 %d · 异常 %d） · 旧版 2D 模板 %d 个" % [
		roles.size(), ok_cnt, roles.size() - ok_cnt, legacy.size()]
	if latest != "":
		txt += " · 最近烘焙 %s" % latest.replace("T", " ")
	return txt


# ── 烘焙成品扫描 ──────────────────────────────────────────────

static func _scan_baked_roles(build_root: String, asset_root: String, leg_names: Dictionary) -> Array:
	var ids := {}
	for id in _list_dirs(build_root):
		ids[id] = true
	for id in _list_dirs(asset_root):
		ids[id] = true
	var keys := ids.keys()
	keys.sort()
	var out: Array = []
	for id in keys:
		var role_id := str(id)
		var build_dir := build_root.path_join(role_id)
		var asset_dir := asset_root.path_join(role_id)
		var manifest := _read_json(build_dir.path_join("manifest.json"))
		if manifest.is_empty():
			manifest = _read_json(asset_dir.path_join("manifest.json"))
		var fmeta := _read_json(build_dir.path_join("frames_meta.json"))
		if fmeta.is_empty():
			fmeta = _read_json(asset_dir.path_join("frames_meta.json"))
		if manifest.is_empty() and fmeta.is_empty():
			continue
		var cell := _int_pair(manifest.get("cell", fmeta.get("cell", [0, 0])))
		if cell.x <= 0 or cell.y <= 0:
			cell = Vector2i(192, 288)
		var directions := _str_array(manifest.get("directions", fmeta.get("directions", [])))
		if directions.is_empty():
			directions = DIRS_4.duplicate()
		var actions := _actions_for(manifest, fmeta, cell)
		var anchor_v := _int_pair(manifest.get("anchor", fmeta.get("anchor", [cell.x / 2, int(round(float(cell.y) * 0.9375))])))
		var role_name := str(manifest.get("role_name", fmeta.get("role_name", "")))
		if role_name == "":
			role_name = str(leg_names.get(role_id, role_id))
		var issues: Array[String] = []
		var warnings: Array[String] = []
		if actions.is_empty():
			issues.append("缺少动作元数据（manifest.actions / frames_meta.animations 均为空）")
		if directions.is_empty():
			issues.append("缺少方向列表")
		var atlas_missing: Array[String] = []
		for dir in directions:
			if not _file_exists(build_dir.path_join(str(dir) + ".png")) and not _file_exists(asset_dir.path_join(str(dir) + ".png")):
				atlas_missing.append(str(dir))
		if atlas_missing.is_empty():
			pass
		elif atlas_missing.size() == directions.size():
			issues.append("缺少全部方向图集（%s）" % ",".join(PackedStringArray(atlas_missing)))
		else:
			issues.append("缺少部分方向图集：%s" % ",".join(PackedStringArray(atlas_missing)))
		var sprite_frames := _file_exists(build_dir.path_join(role_id + ".tres")) or _file_exists(asset_dir.path_join(role_id + ".tres"))
		var preview_scene := _file_exists(build_dir.path_join(role_id + "_preview.tscn")) or _file_exists(asset_dir.path_join(role_id + "_preview.tscn"))
		var walk_preview := _file_exists(build_dir.path_join("walk_preview.png")) or _file_exists(asset_dir.path_join("walk_preview.png"))
		if not sprite_frames:
			warnings.append("未找到 SpriteFrames（%s.tres）" % role_id)
		if not preview_scene:
			warnings.append("未找到预览场景（%s_preview.tscn）" % role_id)
		var atlas_root := build_dir
		if not _has_all_atlases(build_dir, directions):
			if _has_all_atlases(asset_dir, directions):
				atlas_root = asset_dir
			elif not _has_all_atlases(build_dir, directions) and _has_any_atlas(asset_dir, directions):
				atlas_root = asset_dir
		var total_frames := 0
		for a in actions:
			total_frames += int((a as Dictionary).get("frames", 0))
		out.append({
			"id": role_id,
			"name": role_name,
			"source_kind": "baked",
			"source": str(manifest.get("source", fmeta.get("source", ""))),
			"motion_mode": str(manifest.get("motion_mode", fmeta.get("motion_mode", ""))),
			"style": str(manifest.get("style", fmeta.get("style", "painted"))),
			"source_tris": int(manifest.get("source_tris", 0)),
			"cell": [cell.x, cell.y],
			"cell_preset": str(manifest.get("cell_preset", "")),
			"directions": directions,
			"actions": actions,
			"anchor": [anchor_v.x, anchor_v.y],
			"date": str(manifest.get("date", "")),
			"generator": str(manifest.get("generator", fmeta.get("generator", ""))),
			"build_dir": build_dir,
			"asset_dir": asset_dir,
			"atlas_root": atlas_root,
			"manifest_path": build_dir.path_join("manifest.json") if _file_exists(build_dir.path_join("manifest.json")) else "",
			"frames_meta_path": build_dir.path_join("frames_meta.json") if _file_exists(build_dir.path_join("frames_meta.json")) else asset_dir.path_join("frames_meta.json"),
			"rig_ready": _file_exists(CsPaths.rigged_glb(role_id)),
			"has": {
				"manifest": not manifest.is_empty(),
				"frames_meta": not fmeta.is_empty(),
				"atlases": atlas_missing.is_empty(),
				"atlas_missing": atlas_missing,
				"sprite_frames": sprite_frames,
				"preview_scene": preview_scene,
				"walk_preview": walk_preview,
			},
			"action_count": actions.size(),
			"total_frames": total_frames,
			"validation": {"ok": issues.is_empty(), "issues": issues, "warnings": warnings},
		})
	return out


static func _actions_for(manifest: Dictionary, fmeta: Dictionary, cell: Vector2i) -> Array:
	var row_by_id := {}
	var anims: Dictionary = fmeta.get("animations", {}) if fmeta.get("animations") is Dictionary else {}
	for key in anims.keys():
		var ad: Dictionary = anims[key]
		var aid := str(ad.get("action", ""))
		if aid == "":
			continue
		var regs: Array = ad.get("regions", [])
		if regs.size() > 0 and regs[0] is Array and (regs[0] as Array).size() >= 2:
			var ry := int((regs[0] as Array)[1])
			row_by_id[aid] = int(round(float(ry) / float(maxi(cell.y, 1))))
	# 没有 frames_meta 时，尝试从 manifest.atlas_layout 的 "行=动作（idle,walk,run）" 解析行序
	var m_actions: Dictionary = manifest.get("actions", {}) if manifest.get("actions") is Dictionary else {}
	if row_by_id.is_empty():
		var layout := str(manifest.get("atlas_layout", ""))
		var lpos := layout.find("（")
		var rpos := layout.find("）")
		if lpos >= 0 and rpos > lpos:
			var order := layout.substr(lpos + 1, rpos - lpos - 1)
			var oi := 0
			for part in order.split(","):
				var pid := part.strip_edges()
				if pid != "":
					row_by_id[pid] = oi
					oi += 1
	# 仍为空：按烘焙器 ACTIONS 的规范行序兜底，避免 JSON 字典字母序把 walk/run 行号对调
	if row_by_id.is_empty() and not m_actions.is_empty():
		var oi2 := 0
		for cid in ["idle", "walk", "run"]:
			if m_actions.has(cid):
				row_by_id[cid] = oi2
				oi2 += 1
		for mid in m_actions.keys():
			if not row_by_id.has(str(mid)):
				row_by_id[str(mid)] = oi2
				oi2 += 1
	var actions: Array = []
	if not m_actions.is_empty():
		var seq := 0
		for aid in m_actions.keys():
			var ad2: Dictionary = m_actions[aid]
			if not (ad2 is Dictionary):
				continue
			var row := int(row_by_id.get(str(aid), seq))
			actions.append({
				"id": str(aid),
				"label": str(ad2.get("label", str(aid))),
				"frames": int(ad2.get("frames", 0)),
				"fps": int(ad2.get("fps", 0)),
				"loop": bool(ad2.get("loop", true)),
				"row": row,
			})
			seq += 1
	else:
		var seen := {}
		for key in anims.keys():
			var ad3: Dictionary = anims[key]
			var aid3 := str(ad3.get("action", ""))
			if aid3 == "" or seen.has(aid3):
				continue
			seen[aid3] = true
			var regs3: Array = ad3.get("regions", [])
			var row3 := int(row_by_id.get(aid3, actions.size()))
			actions.append({
				"id": aid3,
				"label": aid3,
				"frames": int(ad3.get("frames", regs3.size())),
				"fps": int(ad3.get("fps", 8)),
				"loop": bool(ad3.get("loop", true)),
				"row": row3,
			})
	actions.sort_custom(func(a, b):
		var ra := int((a as Dictionary).get("row", 0))
		var rb := int((b as Dictionary).get("row", 0))
		if ra != rb:
			return ra < rb
		return str((a as Dictionary).get("id", "")) < str((b as Dictionary).get("id", "")))
	# 行号归一为 0..n-1，防止 manifest 只有字母序时排序与图集行错位
	for i in range(actions.size()):
		if row_by_id.is_empty():
			(actions[i] as Dictionary)["row"] = i
		else:
			var rv := int((actions[i] as Dictionary).get("row", i))
			if rv < 0 or rv >= actions.size():
				(actions[i] as Dictionary)["row"] = i
	return actions


# ── 旧版 2D 模板扫描 ──────────────────────────────────────────

static func _scan_legacy_roles(roles_root: String, templates_root: String) -> Array:
	var out: Array = []
	for fn in _list_files(roles_root, ".json"):
		var role_path := roles_root.path_join(fn)
		var role := _read_json(role_path)
		if role.is_empty():
			continue
		var role_id := str(role.get("id", fn.get_basename()))
		var template_id := str(role.get("template", "human_std"))
		var tmpl := _read_json(templates_root.path_join(template_id + ".json"))
		var cell := _int_pair(tmpl.get("canvas", [LEGACY_DEFAULT_CELL.x, LEGACY_DEFAULT_CELL.y]))
		if cell.x <= 0 or cell.y <= 0:
			cell = LEGACY_DEFAULT_CELL
		var anchor_v := _int_pair(tmpl.get("anchor", [LEGACY_DEFAULT_ANCHOR.x, LEGACY_DEFAULT_ANCHOR.y]))
		if anchor_v.x <= 0 and anchor_v.y <= 0:
			anchor_v = LEGACY_DEFAULT_ANCHOR
		var foot_radius := int(tmpl.get("footRadius", LEGACY_DEFAULT_FOOT))
		var actions: Array = []
		var issues: Array[String] = []
		var acts_raw: Array = tmpl.get("actions", []) if tmpl.get("actions") is Array else []
		var total := 0
		for i in range(acts_raw.size()):
			var a: Dictionary = acts_raw[i]
			var frames := int(a.get("frames", 0))
			var fps := int(a.get("fps", 0))
			total += frames
			actions.append({
				"id": str(a.get("id", "?")),
				"label": str(a.get("label", a.get("id", "?"))),
				"frames": frames,
				"fps": fps,
				"loop": bool(a.get("loop", true)),
				"row": i,
			})
			if frames < 2:
				issues.append("%s 帧数 < 2" % str(a.get("id", "?")))
			if fps <= 0:
				issues.append("%s fps <= 0" % str(a.get("id", "?")))
			var motion: Dictionary = a.get("motion", {}) if a.get("motion") is Dictionary else {}
			for part in motion.keys():
				if motion[part] is Array and (motion[part] as Array).size() != frames:
					issues.append("%s.%s 关键帧数与 frames 不一致" % [str(a.get("id", "?")), str(part)])
		if acts_raw.size() < 20:
			issues.append("动作不足 20：%d" % acts_raw.size())
		if total * 4 < 200:
			issues.append("四向总帧数不足 200：%d" % (total * 4))
		var sheet_root := _legacy_sheet_root(role_id)
		var has_any_sheet := sheet_root != ""
		var warnings: Array[String] = []
		if not has_any_sheet:
			warnings.append("旧精灵表未找到（先跑 rig-gen）")
		out.append({
			"id": role_id,
			"name": str(role.get("name", role_id)),
			"source_kind": "legacy",
			"template": template_id,
			"template_schema": int(tmpl.get("schemaVersion", 0)),
			"cell": [cell.x, cell.y],
			"anchor": [anchor_v.x, anchor_v.y],
			"foot_radius": foot_radius,
			"actions": actions,
			"action_count": actions.size(),
			"total_frames": total,
			"sheet_root": sheet_root,
			"has_sheet": has_any_sheet,
			"role_path": role_path,
			"template_path": templates_root.path_join(template_id + ".json"),
			"validation": {"ok": issues.is_empty(), "issues": issues, "warnings": warnings},
		})
		# 若模板文件缺失，补一条问题
		if tmpl.is_empty():
			(((out[out.size() - 1] as Dictionary)["validation"] as Dictionary)["issues"] as Array).append("模板文件缺失：%s.json" % template_id)
			((out[out.size() - 1] as Dictionary)["validation"] as Dictionary)["ok"] = false
	return out


static func _legacy_sheet_root(role_id: String) -> String:
	var candidates := ["res://build/rig", CsPaths.ADDON_ROOT.path_join("sheets")]
	for base in candidates:
		for d in DIRS_4:
			if _file_exists(base.path_join("%s_%s.png" % [role_id, d])):
				return base
	return ""


# ── 文件工具（只读 + 写 index）────────────────────────────────

static func _abs(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	return p


static func _file_exists(p: String) -> bool:
	return FileAccess.file_exists(_abs(p))


static func _list_dirs(root: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(_abs(root))
	if d == null:
		return out
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		if not name.begins_with(".") and d.current_is_dir():
			out.append(name)
		name = d.get_next()
	d.list_dir_end()
	out.sort()
	return out


static func _list_files(root: String, suffix: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(_abs(root))
	if d == null:
		return out
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		if not d.current_is_dir() and name.ends_with(suffix):
			out.append(name)
		name = d.get_next()
	d.list_dir_end()
	out.sort()
	return out


static func _has_all_atlases(base_dir: String, directions: Array) -> bool:
	if directions.is_empty():
		return false
	for dir in directions:
		if not _file_exists(base_dir.path_join(str(dir) + ".png")):
			return false
	return true


static func _has_any_atlas(base_dir: String, directions: Array) -> bool:
	for dir in directions:
		if _file_exists(base_dir.path_join(str(dir) + ".png")):
			return true
	return false


static func _read_json(path: String) -> Dictionary:
	var abs_p := _abs(path)
	if not FileAccess.file_exists(abs_p):
		return {}
	var txt := FileAccess.get_file_as_string(abs_p)
	if txt == "":
		return {}
	var j := JSON.new()
	if j.parse(txt) != OK:
		return {}
	return j.data if j.data is Dictionary else {}


static func _int_pair(v: Variant) -> Vector2i:
	if v is Vector2i:
		return v
	if v is Vector2:
		return Vector2i(int(round((v as Vector2).x)), int(round((v as Vector2).y)))
	if (v is Array or v is PackedInt32Array or v is PackedFloat32Array) and v.size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(0, 0)


static func _str_array(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for it in (v as Array):
			var s := str(it)
			if s != "":
				out.append(s)
	return out