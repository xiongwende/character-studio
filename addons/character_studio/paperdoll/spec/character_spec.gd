extends RefCounted
## 随机人物工坊 · CharacterSpec 数据模型（可存 JSON、可稳定哈希）
## 约定：spec 内所有可比较状态都在 JSON 里；不含时间戳、不依赖对象实例 id。

const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const CompatRules := preload("res://addons/character_studio/paperdoll/parts/compat_rules.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")

const SCHEMA_VERSION := 2
const SPEC_VERSION := 2
## R2 人体公式代数标记：新导出/保存的档案带 formula_gen=2；R1 旧存档没有这个字段（视为 1，只读兼容 + 迁移提示）。
## 不参与 state_hash（保持 R1 指纹算法与旧测试不变），仅用于识别人工/旧档版本。
const FORMULA_GEN := 2


static func default_shadow() -> Dictionary:
	return {
		"mode": "vector_ellipse", "anchor": "feet", "offset_x": 0.0, "offset_y": 0.0,
		"radius_x": 24.0, "radius_y": 7.5, "opacity": 0.30, "softness": 0.65,
		"color": "#1a1512", "skew": 0.0, "direction": "fixed", "follow_root": true,
		"export_separate": true, "per_action": {}, "layer": "ground", "enabled": true,
	}


static func default_render() -> Dictionary:
	return {
		"backend": "vector2d", "style_preset": "xuanzhi", "model_id": "", "rig_id": "",
		"camera_preset": "default", "light_preset": "default",
	}


static func default_export() -> Dictionary:
	return {
		"cell": [192, 288], "scale": 1, "ss": 2, "atlas_policy": "auto",
		"root_motion": "in_place", "fps_preset": "classic_8", "fps": 8, "frames": 6,
		"max_atlas_edge": 8192,
	}


static func default_meta() -> Dictionary:
	return {"name": "", "age_group": "", "gender": "", "role": "", "faction": "", "tags": []}


static func default_portrait() -> Dictionary:
	return {"enabled": false, "canvas": [768, 960], "anchor": [384, 900], "layers": [], "expressions": {}, "visemes": {}, "license": "", "source_url": ""}


static func default_license() -> Dictionary:
	return {"license": "", "author": "", "source_url": "", "commercial_ok": false, "attribution_required": false, "version": ""}


static func deep_copy(v: Variant) -> Variant:
	if v is Dictionary:
		return v.duplicate(true)
	if v is Array:
		return v.duplicate(true)
	return v


static func blank(preset_id: String = "clean_youth", seed_value: int = 1, batch_index: int = 0, palette_override: String = "") -> Dictionary:
	var preset := LibraryData.get_preset(preset_id)
	if preset.is_empty():
		var ids := LibraryData.get_preset_ids()
		preset_id = String(ids[0]) if ids.size() > 0 else "clean_youth"
		preset = LibraryData.get_preset(preset_id)
	var pal := palette_override if palette_override != "" else String(preset.get("palette", "qinghe"))
	if LibraryData.get_palette(pal).is_empty():
		var pids := LibraryData.get_palette_ids()
		pal = String(pids[0]) if pids.size() > 0 else "qinghe"
	var params := ParamSchema.new_defaults()
	var preset_params: Dictionary = preset.get("params", {})
	for k in preset_params.keys():
		if ParamSchema.has_param(String(k)):
			params[String(k)] = float(preset_params[k])
	var slots := PartLibrary.default_slots_for_preset(preset)
	return normalize({
		"schema": SCHEMA_VERSION,
		"ruleset_version": ParamSchema.RULESET_VERSION,
		"seed": int(seed_value),
		"batch_index": int(batch_index),
		"archetype": preset_id,
		"palette": pal,
		"guard_default": true,
		"unlocked": [],
		"locks": {"params": [], "slots": []},
		"params": params,
		"slots": slots,
	})


static func is_guarded(spec: Dictionary, param_id: String) -> bool:
	if not bool(spec.get("guard_default", true)):
		return false
	var unlocked: Variant = spec.get("unlocked", [])
	return not (unlocked is Array and param_id in unlocked)


static func normalize(spec: Dictionary) -> Dictionary:
	var out: Dictionary = spec.duplicate(true)
	out["schema"] = int(out.get("schema", SCHEMA_VERSION))
	out["ruleset_version"] = String(out.get("ruleset_version", ParamSchema.RULESET_VERSION))
	if out.has("formula_gen"):
		out["formula_gen"] = int(out["formula_gen"])
	out["seed"] = int(out.get("seed", 1))
	out["batch_index"] = int(out.get("batch_index", 0))
	var arch := String(out.get("archetype", "clean_youth"))
	if LibraryData.get_preset(arch).is_empty():
		arch = "clean_youth"
	out["archetype"] = arch
	var pal := String(out.get("palette", "qinghe"))
	if LibraryData.get_palette(pal).is_empty():
		var pids := LibraryData.get_palette_ids()
		pal = String(pids[0]) if pids.size() > 0 else "qinghe"
	out["palette"] = pal
	out["guard_default"] = bool(out.get("guard_default", true))
	var unlocked: Array = []
	var uraw: Variant = out.get("unlocked", [])
	if uraw is Array:
		for id in uraw:
			var sid := String(id)
			if ParamSchema.has_param(sid) and not (sid in unlocked):
				unlocked.append(sid)
	out["unlocked"] = unlocked
	var locks_raw: Variant = out.get("locks", {})
	var locks: Dictionary = locks_raw.duplicate(true) if locks_raw is Dictionary else {}
	for lk in ["params", "slots"]:
		var arr: Array = []
		var araw: Variant = locks.get(lk, [])
		if araw is Array:
			for v in araw:
				var sv := String(v)
				if not (sv in arr):
					arr.append(sv)
		locks[lk] = arr
	out["locks"] = locks
	var raw_params: Variant = out.get("params", {})
	var params: Dictionary = raw_params if raw_params is Dictionary else {}
	var clean_params := {}
	for id in ParamSchema.all_ids():
		var pid := String(id)
		var v := float(params.get(pid, ParamSchema.get_spec(pid).get("default", 0.0)))
		if not is_finite(v):
			v = float(ParamSchema.get_spec(pid).get("default", 0.0))
		# 归一化永远遵守：锁定默认区间→软区间；解除→硬区间
		var guarded := bool(out["guard_default"]) and not (pid in unlocked)
		v = ParamSchema.clamp_for_guard(pid, v, guarded)
		# 统一量化到 1e-6，保证浮点 JSON 往返/键序变化后规范 JSON 与指纹逐字符一致
		v = snappedf(v, 0.000001)
		clean_params[pid] = v
	out["params"] = clean_params
	var raw_slots: Variant = out.get("slots", {})
	var slots_in: Dictionary = raw_slots if raw_slots is Dictionary else {}
	# 删除不在验收槽位表里的空键，保留用户额外扩展；派生与补齐由 PartLibrary 完成
	var slots_clean := {}
	for k in slots_in.keys():
		slots_clean[String(k)] = String(slots_in[k])
	out["slots"] = PartLibrary.expand_slots(slots_clean, arch)
	# 同步鞋槽与左右脚
	if out["slots"].has("foot_L"):
		out["slots"]["shoes"] = String(out["slots"]["foot_L"])
	# v3 扩展段：旧 R1/R2 档缺省时自动补齐；未知字段保留（duplicate 已保留）。
	out["spec_version"] = SPEC_VERSION
	if not out.has("character_id"):
		var core_key := "%s|%d|%d|%s|%s" % [arch, int(out["seed"]), int(out["batch_index"]), String(out["palette"]), String(out.get("ruleset_version", ""))]
		out["character_id"] = "%s_%d_%d_%s" % [arch, int(out["seed"]), int(out["batch_index"]), core_key.sha256_text().substr(0, 8)]
	_normalize_meta(out)
	_normalize_render(out)
	_normalize_export(out)
	_normalize_shadow(out)
	_normalize_portrait(out)
	_normalize_license(out)
	return out


static func _merged_dict(raw: Variant, defaults: Dictionary) -> Dictionary:
	var out: Dictionary = defaults.duplicate(true)
	if raw is Dictionary:
		for k in (raw as Dictionary).keys():
			var v: Variant = raw[k]
			if defaults.get(k) is Dictionary and v is Dictionary:
				var sub: Dictionary = (defaults[k] as Dictionary).duplicate(true)
				for sk in (v as Dictionary).keys():
					sub[String(sk)] = (v as Dictionary)[sk]
				out[k] = sub
			else:
				out[k] = deep_copy(v)
	return out


static func _normalize_meta(spec: Dictionary) -> void:
	var m := _merged_dict(spec.get("meta", {}), default_meta())
	var tags: Array = []
	if m.get("tags", []) is Array:
		for t in m["tags"]:
			tags.append(String(t))
	m["tags"] = tags
	for k in ["name", "age_group", "gender", "role", "faction"]:
		m[k] = String(m.get(k, ""))
	spec["meta"] = m


static func _normalize_render(spec: Dictionary) -> void:
	var r := _merged_dict(spec.get("render", {}), default_render())
	var be := String(r.get("backend", "vector2d"))
	if not (be in ["vector2d", "bake3d", "portrait2d"]):
		be = "vector2d"
	r["backend"] = be
	for k in ["style_preset", "model_id", "rig_id", "camera_preset", "light_preset"]:
		r[k] = String(r.get(k, ""))
	spec["render"] = r


static func _normalize_export(spec: Dictionary) -> void:
	var e := _merged_dict(spec.get("export", {}), default_export())
	var cell_raw: Variant = e.get("cell", [192, 288])
	var cell := PackedInt32Array([192, 288])
	if cell_raw is Array and (cell_raw as Array).size() >= 2:
		cell[0] = clampi(int(cell_raw[0]), 64, 1024)
		cell[1] = clampi(int(cell_raw[1]), 64, 1536)
	e["cell"] = [int(cell[0]), int(cell[1])]
	e["scale"] = clampi(int(e.get("scale", 1)), 1, 6)
	e["ss"] = clampi(int(e.get("ss", 2)), 1, 3)
	e["fps"] = clampi(int(e.get("fps", 8)), 1, 60)
	e["frames"] = clampi(int(e.get("frames", 6)), 1, 120)
	e["max_atlas_edge"] = clampi(int(e.get("max_atlas_edge", 8192)), 512, 8192)
	e["atlas_policy"] = String(e.get("atlas_policy", "auto"))
	e["root_motion"] = String(e.get("root_motion", "in_place"))
	e["fps_preset"] = String(e.get("fps_preset", "classic_8"))
	spec["export"] = e


static func _normalize_shadow(spec: Dictionary) -> void:
	var s := _merged_dict(spec.get("shadow", {}), default_shadow())
	if not (String(s.get("mode", "vector_ellipse")) in ["vector_ellipse", "runtime_decal", "baked_layer", "none"]):
		s["mode"] = "vector_ellipse"
	s["enabled"] = bool(s.get("enabled", true))
	s["radius_x"] = clampf(float(s.get("radius_x", 24.0)), 4.0, 120.0)
	s["radius_y"] = clampf(float(s.get("radius_y", 7.5)), 2.0, 80.0)
	s["opacity"] = clampf(float(s.get("opacity", 0.30)), 0.0, 1.0)
	s["softness"] = clampf(float(s.get("softness", 0.65)), 0.0, 1.0)
	s["skew"] = clampf(float(s.get("skew", 0.0)), -1.0, 1.0)
	s["offset_x"] = float(s.get("offset_x", 0.0))
	s["offset_y"] = float(s.get("offset_y", 0.0))
	s["follow_root"] = bool(s.get("follow_root", true))
	s["export_separate"] = bool(s.get("export_separate", true))
	s["color"] = String(s.get("color", "#1a1512"))
	if not (s.get("per_action", {}) is Dictionary):
		s["per_action"] = {}
	spec["shadow"] = s


static func _normalize_portrait(spec: Dictionary) -> void:
	var p := _merged_dict(spec.get("portrait", {}), default_portrait())
	p["enabled"] = bool(p.get("enabled", false))
	var cv: Variant = p.get("canvas", [768, 960])
	p["canvas"] = [clampi(int((cv as Array)[0]), 64, 4096), clampi(int((cv as Array)[1]), 64, 4096)] if (cv is Array and (cv as Array).size() >= 2) else [768, 960]
	var av: Variant = p.get("anchor", [384, 900])
	p["anchor"] = [int((av as Array)[0]), int((av as Array)[1])] if (av is Array and (av as Array).size() >= 2) else [384, 900]
	if not (p.get("layers", []) is Array):
		p["layers"] = []
	if not (p.get("expressions", {}) is Dictionary):
		p["expressions"] = {}
	if not (p.get("visemes", {}) is Dictionary):
		p["visemes"] = {}
	for k in ["license", "source_url"]:
		p[k] = String(p.get(k, ""))
	spec["portrait"] = p


static func _normalize_license(spec: Dictionary) -> void:
	var l := _merged_dict(spec.get("license", {}), default_license())
	for k in ["license", "author", "source_url", "version"]:
		l[k] = String(l.get(k, ""))
	l["commercial_ok"] = bool(l.get("commercial_ok", false))
	l["attribution_required"] = bool(l.get("attribution_required", false))
	spec["license"] = l


static func set_shadow(spec: Dictionary, patch: Dictionary) -> Dictionary:
	var s := _merged_dict(spec.get("shadow", {}), default_shadow())
	for k in patch.keys():
		s[String(k)] = deep_copy(patch[k])
	spec["shadow"] = s
	_normalize_shadow(spec)
	return spec["shadow"]


static func set_render(spec: Dictionary, patch: Dictionary) -> Dictionary:
	var r := _merged_dict(spec.get("render", {}), default_render())
	for k in patch.keys():
		r[String(k)] = deep_copy(patch[k])
	spec["render"] = r
	_normalize_render(spec)
	return spec["render"]


static func set_export(spec: Dictionary, patch: Dictionary) -> Dictionary:
	var e := _merged_dict(spec.get("export", {}), default_export())
	for k in patch.keys():
		e[String(k)] = deep_copy(patch[k])
	spec["export"] = e
	_normalize_export(spec)
	return spec["export"]


static func get_param(spec: Dictionary, param_id: String, fallback: float = 0.0) -> float:
	var params: Dictionary = spec.get("params", {})
	if params.has(param_id):
		return float(params[param_id])
	return fallback


static func set_param(spec: Dictionary, param_id: String, value: float) -> float:
	if not ParamSchema.has_param(param_id):
		return value
	var guarded := is_guarded(spec, param_id)
	var v := ParamSchema.clamp_for_guard(param_id, value, guarded)
	if not spec.has("params"):
		spec["params"] = {}
	spec["params"][param_id] = v
	return v


static func try_set_param_safe(spec: Dictionary, param_id: String, value: float) -> Dictionary:
	## 供 UI 滑杆/外部调用使用：默认区间开启时，先判断输入值是否越过默认区间，
	## 越过则保持原值并返回 ok=false；未越过才写入并夹到硬区间内。交叉规则由调用方再跑 Guard。
	if not ParamSchema.has_param(param_id):
		return {"ok": false, "value": value, "reason": "未知参数"}
	var before: Dictionary = spec.duplicate(true)
	var guarded := is_guarded(spec, param_id)
	if guarded and not ParamSchema.within(param_id, value, true):
		return {"ok": false, "value": float((before.get("params", {}) as Dictionary).get(param_id, float(ParamSchema.get_spec(param_id).get("default", 0.0)))), "reason": "超出默认区间，已保持原值"}
	var final_v := set_param(spec, param_id, value)
	return {"ok": true, "value": final_v, "reason": ""}


static func can_unlock(spec: Dictionary, param_id: String) -> bool:
	if not ParamSchema.has_param(param_id):
		return false
	var s: Dictionary = ParamSchema.get_spec(param_id)
	# 硬区间与软区间完全一致（如 belly 下限 0、eye_open 等）也可解除，只是没有额外空间
	return absf(float(s["soft_min"]) - float(s["hard_min"])) > 0.00001 or absf(float(s["soft_max"]) - float(s["hard_max"])) > 0.00001


static func unlock_param(spec: Dictionary, param_id: String) -> bool:
	if not ParamSchema.has_param(param_id):
		return false
	if not spec.has("unlocked"):
		spec["unlocked"] = []
	if not (param_id in spec["unlocked"]):
		spec["unlocked"].append(param_id)
	# 解除默认区间不自动改值，只解除限制
	return true


static func restore_param(spec: Dictionary, param_id: String) -> float:
	if not ParamSchema.has_param(param_id):
		return 0.0
	var arr: Array = []
	var uraw: Variant = spec.get("unlocked", [])
	if uraw is Array:
		for id in uraw:
			if String(id) != param_id:
				arr.append(String(id))
	spec["unlocked"] = arr
	var v := get_param(spec, param_id, float(ParamSchema.get_spec(param_id).get("default", 0.0)))
	var clamped := ParamSchema.clamp_for_guard(param_id, v, true)
	if not spec.has("params"):
		spec["params"] = {}
	spec["params"][param_id] = clamped
	return clamped


static func set_guard_default(spec: Dictionary, on: bool) -> void:
	spec["guard_default"] = on
	if not on:
		return
	# 重新打开默认区间时，把未解除的参数收回软区间
	var unlocked: Array = []
	var uraw: Variant = spec.get("unlocked", [])
	if uraw is Array:
		for id in uraw:
			unlocked.append(String(id))
	if not spec.has("params"):
		spec["params"] = {}
	for id in ParamSchema.all_ids():
		var pid := String(id)
		if not (pid in unlocked):
			spec["params"][pid] = ParamSchema.clamp_for_guard(pid, get_param(spec, pid, ParamSchema.get_spec(pid).get("default", 0.0)), true)


static func restore_all_defaults(spec: Dictionary) -> void:
	spec["guard_default"] = true
	spec["unlocked"] = []
	if not spec.has("params"):
		spec["params"] = {}
	for id in ParamSchema.all_ids():
		var pid := String(id)
		var cur := get_param(spec, pid, float(ParamSchema.get_spec(pid).get("default", 0.0)))
		spec["params"][pid] = ParamSchema.clamp_for_guard(pid, cur, true)


static func is_param_locked(spec: Dictionary, param_id: String) -> bool:
	var locks: Dictionary = spec.get("locks", {})
	var arr: Variant = locks.get("params", [])
	return arr is Array and param_id in arr


static func set_param_lock(spec: Dictionary, param_id: String, locked: bool) -> void:
	_set_lock(spec, "params", param_id, locked)


static func is_slot_locked(spec: Dictionary, slot: String) -> bool:
	var locks: Dictionary = spec.get("locks", {})
	var arr: Variant = locks.get("slots", [])
	return arr is Array and slot in arr


static func set_slot_lock(spec: Dictionary, slot: String, locked: bool) -> void:
	_set_lock(spec, "slots", slot, locked)


static func _set_lock(spec: Dictionary, kind: String, item: String, locked: bool) -> void:
	if not spec.has("locks") or not (spec["locks"] is Dictionary):
		spec["locks"] = {"params": [], "slots": []}
	var locks: Dictionary = spec["locks"]
	if not locks.has(kind) or not (locks[kind] is Array):
		locks[kind] = []
	var arr: Array = locks[kind]
	if locked:
		if not (item in arr):
			arr.append(item)
	else:
		var idx := arr.find(item)
		if idx >= 0:
			arr.remove_at(idx)


static func set_slot(spec: Dictionary, slot: String, part_id: String) -> void:
	if not spec.has("slots"):
		spec["slots"] = {}
	spec["slots"][slot] = part_id
	# 腿/脚左右是独立槽位：换左脚不影响右脚；shoes 仅作为左脚鞋款的派生展示键
	if slot == "foot_L" or slot == "foot_R":
		spec["slots"]["shoes"] = String(spec["slots"].get("foot_L", part_id))
	if slot == "hair":
		for sub in ["hair_back", "hair_front", "hair_top"]:
			spec["slots"][sub] = sub + "__" + part_id
	if slot == "hat" and String(spec["slots"].get("hat", "")) != "hat_none":
		# 戴帽时发饰自动不显示（不强行改槽位，渲染层隐藏）
		pass
	if slot == "outfit":
		for sub in ["inner_collar", "top", "sleeves", "cuffs", "belt", "skirt_hem", "socks", "waist_item"]:
			spec["slots"][sub] = sub + "__" + String(spec["slots"]["outfit"])


static func set_archetype(spec: Dictionary, archetype_id: String) -> Dictionary:
	var preset := LibraryData.get_preset(archetype_id)
	if preset.is_empty():
		return spec
	var old_unlocked: Array = spec.get("unlocked", []).duplicate()
	var old_guard := bool(spec.get("guard_default", true))
	var old_locks: Dictionary = spec.get("locks", {"params": [], "slots": []}).duplicate(true)
	var lock_params: Array = old_locks.get("params", []).duplicate()
	var lock_slots: Array = old_locks.get("slots", []).duplicate()
	var fresh := blank(archetype_id, int(spec.get("seed", 1)), int(spec.get("batch_index", 0)))
	fresh["guard_default"] = old_guard
	fresh["unlocked"] = old_unlocked
	fresh["locks"] = {"params": lock_params, "slots": lock_slots}
	# 同一角色换母版时，被锁参数/槽位保留
	var old_params: Dictionary = spec.get("params", {})
	for pid in lock_params:
		if ParamSchema.has_param(String(pid)) and old_params.has(pid):
			fresh["params"][String(pid)] = float(old_params[pid])
	var old_slots: Dictionary = spec.get("slots", {})
	for slot in lock_slots:
		if old_slots.has(String(slot)):
			fresh["slots"][String(slot)] = String(old_slots[String(slot)])
	return normalize(fresh)


static func set_palette(spec: Dictionary, palette_id: String) -> bool:
	if LibraryData.get_palette(palette_id).is_empty():
		return false
	spec["palette"] = palette_id
	return true


static func out_of_default(spec: Dictionary) -> Dictionary:
	var out := {}
	var params: Dictionary = spec.get("params", {})
	for id in ParamSchema.all_ids():
		var pid := String(id)
		var v := float(params.get(pid, ParamSchema.get_spec(pid).get("default", 0.0)))
		if not ParamSchema.within(pid, v, true):
			out[pid] = v
	return out


static func export_dict(spec: Dictionary) -> Dictionary:
	var out := normalize(spec)
	out["formula_gen"] = FORMULA_GEN
	out["unlocked"] = out.get("unlocked", []).duplicate()
	out["out_of_default"] = out_of_default(out)
	out["hash"] = state_hash(out)
	out["full_hash"] = spec_hash(out)
	return out


static func full_canonical_json(spec: Dictionary) -> String:
	## v3 完整设定指纹：核心状态哈希 + 新增渲染/影子/导出/元信息/许可字段（不含时间戳与本机路径）。
	var out := normalize(spec)
	var ext := {
		"spec_version": out.get("spec_version", SPEC_VERSION),
		"character_id": out.get("character_id", ""),
		"meta": out.get("meta", {}),
		"render": out.get("render", {}),
		"export": out.get("export", {}),
		"shadow": out.get("shadow", {}),
		"portrait": out.get("portrait", {}),
		"license": out.get("license", {}),
	}
	return JSON.stringify({"core": state_hash(out), "ext": ext}, "", true, true)


static func spec_hash(spec: Dictionary) -> String:
	return full_canonical_json(spec).sha256_text()


static func canonical_json(spec: Dictionary) -> String:
	var out := normalize(spec)
	# 去除不参与状态比较的注释性键；保留 schema/ruleset/seed/archetype/params/slots/palette/守卫/锁定
	var canon := {
		"schema": out["schema"],
		"ruleset_version": out["ruleset_version"],
		"seed": out["seed"],
		"batch_index": out["batch_index"],
		"archetype": out["archetype"],
		"palette": out["palette"],
		"guard_default": out["guard_default"],
		"unlocked": _sorted_strings(out.get("unlocked", [])),
		"locks": {
			"params": _sorted_strings(out.get("locks", {}).get("params", [])),
			"slots": _sorted_strings(out.get("locks", {}).get("slots", [])),
		},
		"params": out["params"],
		"slots": out["slots"],
	}
	return JSON.stringify(canon, "", true, true)


static func _sorted_strings(arr: Variant) -> Array:
	var out: Array = []
	if arr is Array:
		for v in arr:
			out.append(String(v))
	out.sort()
	return out


static func state_hash(spec: Dictionary) -> String:
	return canonical_json(spec).sha256_text()


static func to_json(spec: Dictionary) -> String:
	return JSON.stringify(export_dict(spec), "  ", true, true)


static func from_json(text: String) -> Dictionary:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {}
	var parsed: Variant = parser.data
	if not (parsed is Dictionary):
		return {}
	var d: Dictionary = parsed
	# 结构校验：至少要有参数字典与母版字段；slots 若存在必须是字典。坏结构直接拒收，不静默补成默认人。
	if not (d.get("params", null) is Dictionary):
		return {}
	if not d.has("archetype"):
		return {}
	if d.has("slots") and not (d["slots"] is Dictionary):
		return {}
	for k_ext in ["meta", "render", "export", "shadow", "portrait", "license"]:
		if d.has(k_ext) and not (d[k_ext] is Dictionary):
			return {}
	# 丢弃导出时附加的 hash 字段，归一化后重新算
	d.erase("hash")
	d.erase("full_hash")
	d.erase("out_of_default")
	return normalize(d)