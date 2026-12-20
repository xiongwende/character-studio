extends RefCounted
## CharacterStudio v3.1 · 2D 立绘分层规范（PortraitSpec / PNG 分层包协议 v1）
## 目录：<立绘包>/portrait.json + layers/*.png（透明底、同画布或按 offset 摆放）
## 只做分层协议、表情/口型状态解析与校验；不承诺自动生成 Live2D 级绑定，试点可选接入 Inochi2D/iki。

const CONTRACT_VERSION := 1
const CANVAS_DEFAULT := [768, 960]
const KNOWN_GROUPS: Array[String] = [
	"body", "head", "hair_back", "hair_front", "hair_bangs", "eye_L", "eye_R", "brow", "mouth",
	"blush", "sweat", "tear", "outfit", "accessory", "extra",
]

const DEFAULT_EXPRESSIONS := {
	"neutral": {"show": ["eye_open_L", "eye_open_R", "mouth_closed"], "hide": []},
	"smile": {"show": ["eye_smile_L", "eye_smile_R", "mouth_smile"], "hide": ["eye_open_L", "eye_open_R", "mouth_closed"]},
	"sad": {"show": ["eye_sad_L", "eye_sad_R", "brow_sad", "mouth_sad"], "hide": ["eye_open_L", "eye_open_R", "brow_neutral", "mouth_closed"]},
	"angry": {"show": ["eye_open_L", "eye_open_R", "brow_angry", "mouth_angry"], "hide": ["brow_neutral", "mouth_closed"]},
	"surprised": {"show": ["eye_wide_L", "eye_wide_R", "brow_up", "mouth_o"], "hide": ["eye_open_L", "eye_open_R", "brow_neutral", "mouth_closed"]},
	"pain": {"show": ["eye_squint_L", "eye_squint_R", "sweat_1", "mouth_pain"], "hide": ["eye_open_L", "eye_open_R", "mouth_closed"]},
	"shy": {"show": ["blush_L", "blush_R", "eye_tilt_L", "eye_tilt_R"], "hide": ["eye_open_L", "eye_open_R"]},
}

const DEFAULT_VISEMES := {
	"closed": ["mouth_closed"],
	"A": ["mouth_A"], "I": ["mouth_I"], "U": ["mouth_U"], "E": ["mouth_E"], "O": ["mouth_O"],
}

const DEFAULT_BLINK := {"closed": ["eye_open_L", "eye_open_R"], "show": ["eye_closed_L", "eye_closed_R"]}


static func default_spec() -> Dictionary:
	return {
		"contract_version": CONTRACT_VERSION, "enabled": false,
		"character_id": "", "canvas": CANVAS_DEFAULT.duplicate(), "anchor": [384, 900],
		"layers": [], "expressions": DEFAULT_EXPRESSIONS.duplicate(true),
		"visemes": DEFAULT_VISEMES.duplicate(true), "blink": DEFAULT_BLINK.duplicate(true),
		"fallback_image": "", "license": "", "author": "", "source_url": "", "source": "manual",
		"engine": "layered_png", "notes": "",
	}


static func _abs(p: String, base_dir: String = "") -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	if p.is_absolute_path():
		return p
	if base_dir != "":
		return _abs(base_dir.path_join(p))
	return ProjectSettings.globalize_path("res://" + p)


static func make_layer(id: String, file: String, group: String, z: int = 0, offset: Array = [0, 0], default_visible: bool = false) -> Dictionary:
	return {"id": id, "file": file, "group": group, "z": z, "offset": offset, "default_visible": default_visible, "opacity": 1.0, "fit_canvas": false}


static func validate(raw: Variant, base_dir: String = "") -> Dictionary:
	## 校验 portrait.json 结构；返回 {ok, blocks, warnings, normalized}
	var blocks: Array = []
	var warnings: Array = []
	if not (raw is Dictionary):
		return {"ok": false, "blocks": ["portrait.json 不是合法 JSON 对象"], "warnings": [], "normalized": {}}
	var s: Dictionary = default_spec()
	var d: Dictionary = raw as Dictionary
	for k in d.keys():
		if k in ["expressions", "visemes", "blink", "layers"]:
			continue
		s[k] = d[k]
	s["enabled"] = bool(d.get("enabled", false))
	var cv: Variant = d.get("canvas", CANVAS_DEFAULT)
	if cv is Array and (cv as Array).size() >= 2:
		s["canvas"] = [clampi(int((cv as Array)[0]), 64, 4096), clampi(int((cv as Array)[1]), 64, 4096)]
	else:
		blocks.append("canvas 必须是 [宽, 高]")
	var an: Variant = d.get("anchor", [384, 900])
	if an is Array and (an as Array).size() >= 2:
		s["anchor"] = [int((an as Array)[0]), int((an as Array)[1])]
	# layers
	var layers_in: Variant = d.get("layers", [])
	var norm_layers: Array = []
	var seen_ids: Dictionary = {}
	if not (layers_in is Array):
		blocks.append("layers 必须是数组")
	else:
		for li in layers_in:
			if not (li is Dictionary):
				blocks.append("layers 里有非对象项")
				continue
			var ld: Dictionary = li as Dictionary
			var lid := String(ld.get("id", "")).strip_edges()
			var lfile := String(ld.get("file", "")).strip_edges()
			var lgroup := String(ld.get("group", "extra"))
			if lid == "":
				blocks.append("图层缺少 id")
				continue
			if seen_ids.has(lid):
				blocks.append("图层 id 重复：%s" % lid)
				continue
			seen_ids[lid] = true
			if lfile == "":
				blocks.append("图层 %s 缺少 file" % lid)
				continue
			if not (lgroup in KNOWN_GROUPS):
				warnings.append("图层 %s 分组 %s 不在已知分组表，按 extra 处理" % [lid, lgroup])
				lgroup = "extra"
			if not lfile.to_lower().ends_with(".png"):
				blocks.append("图层 %s 文件必须是透明 PNG：%s" % [lid, lfile])
			var l_abs := _abs(lfile, base_dir)
			if base_dir != "" and not FileAccess.file_exists(l_abs):
				warnings.append("图层 %s 文件缺失：%s（合成时将跳过并记录缺层）" % [lid, lfile])
			var off: Variant = ld.get("offset", [0, 0])
			var off_arr: Array = [0, 0]
			if off is Array and (off as Array).size() >= 2:
				off_arr = [int((off as Array)[0]), int((off as Array)[1])]
			norm_layers.append({
				"id": lid, "file": lfile, "group": lgroup, "z": int(ld.get("z", 0)),
				"offset": off_arr, "default_visible": bool(ld.get("default_visible", false)),
				"opacity": clampf(float(ld.get("opacity", 1.0)), 0.0, 1.0),
				"fit_canvas": bool(ld.get("fit_canvas", false)),
			})
	s["layers"] = norm_layers
	# expressions / visemes / blink：结构校验并检查引用
	var exp_in: Variant = d.get("expressions", {})
	if exp_in is Dictionary and not (exp_in as Dictionary).is_empty():
		var exp_norm: Dictionary = {}
		for ek in (exp_in as Dictionary).keys():
			var ev: Variant = (exp_in as Dictionary)[ek]
			if not (ev is Dictionary):
				blocks.append("表情 %s 配置必须是对象" % ek)
				continue
			exp_norm[String(ek)] = {"show": _str_list((ev as Dictionary).get("show", [])), "hide": _str_list((ev as Dictionary).get("hide", []))}
		s["expressions"] = exp_norm
	if exp_in != null and not (exp_in is Dictionary):
		blocks.append("expressions 必须是对象")
	var vis_in: Variant = d.get("visemes", {})
	if vis_in is Dictionary and not (vis_in as Dictionary).is_empty():
		var vis_norm: Dictionary = {}
		for vk in (vis_in as Dictionary).keys():
			vis_norm[String(vk)] = _str_list((vis_in as Dictionary)[vk])
		s["visemes"] = vis_norm
	if vis_in != null and not (vis_in is Dictionary):
		blocks.append("visemes 必须是对象")
	var bl_in: Variant = d.get("blink", {})
	if bl_in is Dictionary and not (bl_in as Dictionary).is_empty():
		s["blink"] = {"closed": _str_list((bl_in as Dictionary).get("closed", [])), "show": _str_list((bl_in as Dictionary).get("show", []))}
	# 图层引用检查（仅警告：允许缺层并在合成时回退）
	var exp_norm2: Dictionary = s["expressions"] if s["expressions"] is Dictionary else {}
	for ek2 in exp_norm2.keys():
		var ed: Dictionary = exp_norm2[ek2] as Dictionary
		for lid2 in (ed.get("show", []) as Array):
			if not seen_ids.has(String(lid2)):
				warnings.append("表情 %s 引用了不存在的图层 %s（合成时忽略）" % [ek2, lid2])
	# 许可
	s["license"] = String(s.get("license", "")).strip_edges()
	if s["license"] == "":
		warnings.append("立绘未声明许可，仅可本地自用；对外发布前请补 license/author/source_url")
	for k in ["character_id", "fallback_image", "author", "source_url", "source", "engine", "notes"]:
		s[k] = String(s.get(k, ""))
	return {"ok": blocks.is_empty(), "blocks": blocks, "warnings": warnings, "normalized": s}


static func _str_list(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for x in v:
			out.append(String(x))
	elif v is String and v != "":
		out.append(String(v))
	return out


static func load_dir(dir_res: String, strict: bool = false) -> Dictionary:
	## 读取并校验 <dir>/portrait.json；strict=true 时缺层文件也算 block。
	var abs_dir := ProjectSettings.globalize_path(dir_res)
	var p := abs_dir.path_join("portrait.json")
	if not FileAccess.file_exists(p):
		return {"ok": false, "found": false, "blocks": ["缺少 portrait.json"], "warnings": [], "spec": {}, "dir": dir_res}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	var v := validate(parsed, dir_res)
	if strict and bool(v.get("ok", false)):
		var extra_blocks: Array = []
		for l in (v["normalized"]["layers"] as Array):
			if not FileAccess.file_exists(_abs(String((l as Dictionary)["file"]), dir_res)):
				extra_blocks.append("严格模式：缺图层文件 %s（%s）" % [String((l as Dictionary)["id"]), String((l as Dictionary)["file"])])
		if not extra_blocks.is_empty():
			v["ok"] = false
			(v["blocks"] as Array).append_array(extra_blocks)
	v["found"] = true
	v["spec"] = v.get("normalized", {})
	v["dir"] = dir_res
	return v


static func save_dir(spec: Dictionary, dir_res: String) -> bool:
	var v := validate(spec)
	if not bool(v.get("ok", false)):
		return false
	var abs_dir := ProjectSettings.globalize_path(dir_res)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var f := FileAccess.open(abs_dir.path_join("portrait.json"), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(v["normalized"], "  ", true, true) + "\n")
	f.close()
	return true


static func resolve_state(spec: Dictionary, expression: String = "neutral", mouth: String = "closed", blink: bool = false, overrides: Dictionary = {}) -> Dictionary:
	## 解析当前应显示的图层 id 集合：默认可见 + 表情 show/hide + 口型 + 眨眼 + 临时覆盖。
	## 返回 {visible: [ids], hidden: [ids], missing_refs: [ids]}
	var layers: Array = spec.get("layers", []) if spec.get("layers", []) is Array else []
	var all_ids: Array = []
	var visible_map: Dictionary = {}
	for l in layers:
		if l is Dictionary:
			var lid := String((l as Dictionary).get("id", ""))
			if lid == "":
				continue
			all_ids.append(lid)
			visible_map[lid] = bool((l as Dictionary).get("default_visible", false))
	var missing_refs: Array = []
	var exprs: Dictionary = spec.get("expressions", {}) if spec.get("expressions", {}) is Dictionary else {}
	if exprs.has(expression) and exprs[expression] is Dictionary:
		var ed: Dictionary = exprs[expression] as Dictionary
		for hid in (ed.get("hide", []) if ed.get("hide", []) is Array else []):
			if visible_map.has(String(hid)):
				visible_map[String(hid)] = false
		for sid in (ed.get("show", []) if ed.get("show", []) is Array else []):
			var sk := String(sid)
			if visible_map.has(sk):
				visible_map[sk] = true
			else:
				missing_refs.append(sk)
	# 口型
	var vis: Dictionary = spec.get("visemes", {}) if spec.get("visemes", {}) is Dictionary else {}
	if mouth != "" and vis.has(mouth) and vis[mouth] is Array:
		var mouth_ids: Array = []
		for vk in vis.keys():
			if vis[vk] is Array:
				mouth_ids.append_array(vis[vk])
		for mid in mouth_ids:
			if visible_map.has(String(mid)):
				visible_map[String(mid)] = false
		for mid2 in (vis[mouth] as Array):
			if visible_map.has(String(mid2)):
				visible_map[String(mid2)] = true
			else:
				missing_refs.append(String(mid2))
	# 眨眼覆盖眼睛开闭
	if blink:
		var bl: Dictionary = spec.get("blink", {}) if spec.get("blink", {}) is Dictionary else {}
		for cid in (bl.get("closed", []) if bl.get("closed", []) is Array else []):
			if visible_map.has(String(cid)):
				visible_map[String(cid)] = false
		for sid2 in (bl.get("show", []) if bl.get("show", []) is Array else []):
			if visible_map.has(String(sid2)):
				visible_map[String(sid2)] = true
			else:
				missing_refs.append(String(sid2))
	# 临时覆盖
	for oid in overrides.keys():
		if visible_map.has(String(oid)):
			visible_map[String(oid)] = bool(overrides[oid])
	var vis_ids: Array = []
	var hid_ids: Array = []
	for id2 in all_ids:
		if bool(visible_map.get(id2, false)):
			vis_ids.append(id2)
		else:
			hid_ids.append(id2)
	return {"visible": vis_ids, "hidden": hid_ids, "missing_refs": missing_refs}


static func ordered_visible_layers(spec: Dictionary, state: Dictionary) -> Array:
	var vis: Array = state.get("visible", []) if state.get("visible", []) is Array else []
	var layers: Array = spec.get("layers", []) if spec.get("layers", []) is Array else []
	var out: Array = []
	for l in layers:
		if l is Dictionary and String((l as Dictionary).get("id", "")) in vis:
			out.append((l as Dictionary).duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("z", 0)) == int(b.get("z", 0)):
			return String(a.get("id", "")) < String(b.get("id", ""))
		return int(a.get("z", 0)) < int(b.get("z", 0)))
	return out


static func write_template(dir_res: String, character_id: String = "portrait_demo", license_id: String = "local_only") -> Dictionary:
	## 生成一份空的立绘分层包模板（portrait.json），供画师/外部工具按规范填图。
	var spec := default_spec()
	spec["enabled"] = true
	spec["character_id"] = character_id
	spec["license"] = license_id
	spec["layers"] = [
		make_layer("body", "layers/body.png", "body", 0, [0, 0], true),
		make_layer("head", "layers/head.png", "head", 10, [0, 0], true),
		make_layer("hair_back", "layers/hair_back.png", "hair_back", 5, [0, 0], true),
		make_layer("hair_front", "layers/hair_front.png", "hair_front", 30, [0, 0], true),
		make_layer("eye_open_L", "layers/eye_open_L.png", "eye_L", 20, [0, 0], true),
		make_layer("eye_open_R", "layers/eye_open_R.png", "eye_R", 20, [0, 0], true),
		make_layer("eye_closed_L", "layers/eye_closed_L.png", "eye_L", 21, [0, 0], false),
		make_layer("eye_closed_R", "layers/eye_closed_R.png", "eye_R", 21, [0, 0], false),
		make_layer("mouth_closed", "layers/mouth_closed.png", "mouth", 22, [0, 0], true),
		make_layer("mouth_A", "layers/mouth_A.png", "mouth", 22, [0, 0], false),
		make_layer("mouth_I", "layers/mouth_I.png", "mouth", 22, [0, 0], false),
		make_layer("mouth_U", "layers/mouth_U.png", "mouth", 22, [0, 0], false),
		make_layer("mouth_E", "layers/mouth_E.png", "mouth", 22, [0, 0], false),
		make_layer("mouth_O", "layers/mouth_O.png", "mouth", 22, [0, 0], false),
		make_layer("blush_L", "layers/blush_L.png", "blush", 23, [0, 0], false),
		make_layer("blush_R", "layers/blush_R.png", "blush", 23, [0, 0], false),
	]
	var ok := save_dir(spec, dir_res)
	return {"ok": ok, "dir": dir_res, "file": dir_res.path_join("portrait.json")}