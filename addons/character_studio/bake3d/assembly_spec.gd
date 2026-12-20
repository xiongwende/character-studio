extends RefCounted
## CharacterStudio v3.0 · 3D 角色组装规范（底模 + 发/衣/鞋/配饰）首版
## 只做声明式组装清单、参数适配、冲突/穿模启发式校验、确定性随机配色与挂点计划；
## 不内置 3D 美术模型包，也不替代导入引擎后的逐顶点几何穿模验收。

const CONTRACT_VERSION := 1
const SLOTS: Array[String] = ["body", "hair", "outfit", "shoes", "accessory"]
const SLOT_ORDER := {"body": 0, "hair": 1, "outfit": 2, "shoes": 3, "accessory": 4}
const BONES: Array[String] = ["", "Head", "Neck", "Spine", "Hips", "UpperArm_L", "UpperArm_R", "LowerLeg_L", "LowerLeg_R", "Root"]
const COLOR_CHANNELS: Array[String] = ["primary", "secondary", "accent"]


static func make_part(id: String, slot: String, file: String, opts: Dictionary = {}) -> Dictionary:
	var p := {
		"id": id, "slot": slot, "file": file, "tags": [], "conflicts": [],
		"fit": {}, "color_channels": ["primary"], "license": "local_only",
		"mount_bone": "", "offset": [0.0, 0.0, 0.0], "scale": 1.0, "z_layer": 0,
		"requires": [], "dye_channels": [], "model_format": "glb",
	}
	for k in opts.keys():
		p[k] = opts[k]
	return p


static func default_assembly(character_id: String = "cs_character") -> Dictionary:
	return {
		"contract_version": CONTRACT_VERSION, "character_id": character_id,
		"body": {"id": "body_default", "file": "", "fit": {"height_cm": 170.0, "shoulder": 1.0, "chest": 1.0, "waist": 1.0, "hip": 1.0, "head_ratio": 0.13, "leg_ratio": 0.48}},
		"parts": {"hair": {}, "outfit": {}, "shoes": {}, "accessory": {}},
		"palette": {"primary": "#b24a3a", "secondary": "#e9d8b8", "accent": "#c9a04a"},
		"notes": "", "meta": {},
	}


static func _abs(p: String, base_dir: String = "") -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	if p.is_absolute_path():
		return p
	if base_dir != "":
		return _abs(base_dir.path_join(p))
	return p


static func validate(asm: Variant, base_dir: String = "", strict_files: bool = false) -> Dictionary:
	## 校验组装清单：返回 {ok, blocks, warnings, normalized}
	var blocks: Array = []
	var warnings: Array = []
	if not (asm is Dictionary):
		return {"ok": false, "blocks": ["组装清单不是对象"], "warnings": [], "normalized": {}}
	var d: Dictionary = (asm as Dictionary).duplicate(true)
	var out := default_assembly(String(d.get("character_id", "cs_character")))
	out["notes"] = String(d.get("notes", ""))
	if d.get("meta", {}) is Dictionary:
		out["meta"] = (d.get("meta", {}) as Dictionary).duplicate(true)
	# body
	var b: Variant = d.get("body", {})
	if not (b is Dictionary):
		blocks.append("缺少 body（3D 底模）")
	else:
		var bd: Dictionary = b as Dictionary
		var bid := String(bd.get("id", "")).strip_edges()
		if bid == "":
			blocks.append("body 缺少 id")
		var bfile := String(bd.get("file", "")).strip_edges()
		if bfile == "":
			blocks.append("body 缺少 file（GLB 路径）")
		elif not bfile.to_lower().ends_with(".glb"):
			blocks.append("body 模型必须是 .glb：%s" % bfile)
		elif strict_files and not FileAccess.file_exists(_abs(bfile, base_dir)):
			blocks.append("body 模型文件不存在：%s" % bfile)
		var fit: Variant = bd.get("fit", {})
		var fnorm: Dictionary = out["body"]["fit"].duplicate(true)
		if fit is Dictionary:
			for fk in (fit as Dictionary).keys():
				if not fnorm.has(String(fk)):
					warnings.append("body.fit 未知参数 %s 已保留但不参与适配" % String(fk))
					fnorm[String(fk)] = float(fit[fk])
				else:
					fnorm[String(fk)] = float(fit[fk])
		var clamped_fit := _clamp_body_fit(fnorm)
		for fk2 in clamped_fit.keys():
			if absf(float(clamped_fit[fk2]) - float(fnorm.get(fk2, clamped_fit[fk2]))) > 0.0001:
				warnings.append("body.fit.%s=%.3f 超出允许范围，已夹到 %.3f（请修正组装清单）" % [String(fk2), float(fnorm.get(fk2, 0.0)), float(clamped_fit[fk2])])
		out["body"] = {"id": bid, "file": bfile, "fit": clamped_fit, "palette": bd.get("palette", {})}
	# parts
	var parts_in: Variant = d.get("parts", {})
	if not (parts_in is Dictionary):
		blocks.append("parts 必须是对象")
	else:
		for sl in SLOTS:
			if sl == "body":
				continue
			var pv: Variant = (parts_in as Dictionary).get(sl, {})
			if pv == null or (pv is Dictionary and (pv as Dictionary).is_empty()):
				continue
			if not (pv is Dictionary):
				blocks.append("槽位 %s 必须是单个部件对象（多选一请先用 random_assembly/choose_part）" % sl)
				continue
			var pd: Dictionary = pv as Dictionary
			var pid := String(pd.get("id", "")).strip_edges()
			if pid == "":
				blocks.append("槽位 %s 的部件缺少 id" % sl)
				continue
			if String(pd.get("slot", sl)) != sl:
				blocks.append("部件 %s 声明 slot=%s 与所在槽位 %s 不一致" % [pid, String(pd.get("slot", "")), sl])
			var pf := String(pd.get("file", "")).strip_edges()
			if pf == "":
				warnings.append("槽位 %s 的部件 %s 未填 file（仅清单/占位，不参与 3D 烘焙）" % [sl, pid])
			elif not pf.to_lower().ends_with(".glb"):
				blocks.append("部件 %s 模型必须是 .glb：%s" % [pid, pf])
			elif strict_files and not FileAccess.file_exists(_abs(pf, base_dir)):
				blocks.append("部件 %s 模型文件不存在：%s" % [pid, pf])
			var mb := String(pd.get("mount_bone", ""))
			if not (mb in BONES):
				warnings.append("部件 %s 挂骨 %s 不在推荐骨骼表，导入时按节点路径查找" % [pid, mb])
			var off: Variant = pd.get("offset", [0.0, 0.0, 0.0])
			var off3: Array = [0.0, 0.0, 0.0]
			if off is Array and (off as Array).size() >= 3:
				off3 = [float((off as Array)[0]), float((off as Array)[1]), float((off as Array)[2])]
			else:
				blocks.append("部件 %s 的 offset 必须是 [x,y,z]" % pid)
			var sc := float(pd.get("scale", 1.0))
			if sc < 0.2 or sc > 3.0:
				blocks.append("部件 %s 的 scale=%.3f 超出 0.2–3.0" % [pid, sc])
			for ch_k in (pd.get("dye_channels", []) if pd.get("dye_channels", []) is Array else []):
				if not (String(ch_k) in COLOR_CHANNELS):
					warnings.append("部件 %s 的染色通道 %s 未知（可用 primary/secondary/accent）" % [pid, String(ch_k)])
			var fitp: Dictionary = pd.get("fit", {}) if pd.get("fit", {}) is Dictionary else {}
			out["parts"][sl] = {
				"id": pid, "slot": sl, "file": pf, "tags": pd.get("tags", []), "conflicts": pd.get("conflicts", []),
				"requires": pd.get("requires", []),
				"fit": fitp.duplicate(true), "dye_channels": pd.get("dye_channels", []),
				"color_channels": pd.get("color_channels", ["primary"]),
				"mount_bone": mb, "offset": off3, "scale": sc, "z_layer": int(pd.get("z_layer", 0)),
				"license": String(pd.get("license", "local_only")),
				"palette": pd.get("palette", {}) if pd.get("palette", {}) is Dictionary else {},
			}
	# palette
	if d.get("palette", {}) is Dictionary:
		for ck in (d.get("palette", {}) as Dictionary).keys():
			out["palette"][String(ck)] = _norm_color(String((d.get("palette", {}) as Dictionary)[ck]), String(out["palette"].get(String(ck), "#888888")))
	# 冲突/依赖检查
	var chosen: Dictionary = {}
	for sl2 in ["hair", "outfit", "shoes", "accessory"]:
		if out["parts"].has(sl2) and out["parts"][sl2] is Dictionary and not (out["parts"][sl2] as Dictionary).is_empty():
			chosen[sl2] = out["parts"][sl2]
	# 参数适配：validate 必须真正跑 fit_compatible，不能只手写外观检查
	if out.get("body", {}) is Dictionary and (out["body"] as Dictionary).get("fit", {}) is Dictionary:
		for sl_fit in chosen.keys():
			var p_fit: Dictionary = chosen[sl_fit]
			var fc_v := fit_compatible(out["body"]["fit"], p_fit)
			p_fit["fit_scale"] = float(fc_v.get("fit_scale", 1.0))
			if not bool(fc_v.get("ok", true)):
				for rr in (fc_v.get("reasons", []) as Array):
					blocks.append("适配失败（%s）：%s" % [String(sl_fit), String(rr)])
			elif absf(float(fc_v.get("fit_scale", 1.0)) - 1.0) > 0.0001:
				warnings.append("部件 %s 按体型参数自动缩放 %.2f×" % [String(p_fit.get("id", "")), float(fc_v.get("fit_scale", 1.0))])
	var seen_pairs: Dictionary = {}
	for s1 in chosen.keys():
		var p1: Dictionary = chosen[s1]
		var p1id := String(p1["id"])
		for s2 in chosen.keys():
			if s1 == s2:
				continue
			var p2: Dictionary = chosen[s2]
			var p2id := String(p2["id"])
			if p2id in (p1.get("conflicts", []) as Array) or p1id in (p2.get("conflicts", []) as Array):
				var pk := [p1id, p2id]
				pk.sort()
				var pair_key := String(pk[0]) + "|" + String(pk[1])
				if not seen_pairs.has(pair_key):
					seen_pairs[pair_key] = true
					blocks.append("部件冲突：%s（%s）与 %s（%s）不能同时穿戴" % [p1id, s1, p2id, s2])
		for req in (p1.get("requires", []) if p1.get("requires", []) is Array else []):
			var rq := String(req)
			var found := false
			for s3 in chosen.keys():
				if String((chosen[s3] as Dictionary)["id"]) == rq or String(s3) == rq:
					found = true
					break
			if not found:
				blocks.append("部件 %s 依赖 %s，但当前未选装" % [p1id, rq])
	var clip := check_clipping(out)
	out["_clip"] = clip
	if not (clip.get("warnings", []) as Array).is_empty():
		warnings.append_array(clip.get("warnings", []))
	if not bool(clip.get("ok", true)):
		blocks.append_array(clip.get("blocks", []))
	return {"ok": blocks.is_empty(), "blocks": blocks, "warnings": warnings, "normalized": out}


static func _clamp_body_fit(fit: Dictionary) -> Dictionary:
	var limits := {
		"height_cm": [120.0, 220.0], "shoulder": [0.72, 1.32], "chest": [0.72, 1.40], "waist": [0.66, 1.45],
		"hip": [0.68, 1.42], "head_ratio": [0.10, 0.20], "leg_ratio": [0.40, 0.56],
	}
	var out: Dictionary = fit.duplicate(true)
	for k in limits.keys():
		if out.has(k):
			out[k] = clampf(float(out[k]), float(limits[k][0]), float(limits[k][1]))
	return out


static func _norm_color(s: String, fallback: String = "#888888") -> String:
	var t := s.strip_edges()
	if t == "":
		return fallback
	if not t.begins_with("#"):
		t = "#" + t
	if t.length() != 7 or not Color.html_is_valid(t):
		return fallback
	return t.to_lower()


static func fit_compatible(body_fit: Dictionary, part: Dictionary) -> Dictionary:
	## 参数化适配：部件的 fit 可声明 *_range 约束（如 waist_range:[0.85,1.15]）与 fit_scale 换算。
	## 返回 {ok, reasons, fit_scale, params}
	var reasons: Array = []
	var scale_mult := 1.0
	var params: Dictionary = {}
	var pf: Dictionary = part.get("fit", {}) if part.get("fit", {}) is Dictionary else {}
	for k in pf.keys():
		var key := String(k)
		if key.ends_with("_range"):
			var base_key := key.trim_suffix("_range")
			var bv := float(body_fit.get(base_key, 1.0))
			var rg: Variant = pf[k]
			if rg is Array and (rg as Array).size() >= 2:
				var lo := float((rg as Array)[0]); var hi := float((rg as Array)[1])
				if bv < lo or bv > hi:
					reasons.append("%s=%.3f 超出部件 %s 适配范围 [%.2f, %.2f]" % [base_key, bv, String(part.get("id", "")), lo, hi])
		elif key == "scale_from":
			var sk := String(pf[k])
			if body_fit.has(sk):
				scale_mult = clampf(float(body_fit[sk]), 0.6, 1.5)
		elif key == "scale_from_min" or key == "scale_from_max" or key == "scale_from_key":
			pass
		else:
			if body_fit.has(key) and (pf[k] is float or pf[k] is int):
				params[key] = float(body_fit[key]) * float(pf[k])
	return {"ok": reasons.is_empty(), "reasons": reasons, "fit_scale": scale_mult, "params": params}


static func check_clipping(asm: Dictionary) -> Dictionary:
	## 参数级穿模启发式：用身体尺码 × 部件 fit 比例预算是否过紧/过松。
	## 这是烘焙前预警，不替代逐顶点/骨骼姿态几何检测。
	var warnings: Array = []
	var blocks: Array = []
	var body_fit: Dictionary = asm.get("body", {}).get("fit", {}) if asm.get("body", {}) is Dictionary else {}
	var parts: Dictionary = asm.get("parts", {}) if asm.get("parts", {}) is Dictionary else {}
	var hair: Dictionary = parts.get("hair", {}) if parts.get("hair", {}) is Dictionary else {}
	if not hair.is_empty():
		var vol := float((hair.get("fit", {}) as Dictionary).get("volume", 1.0)) if hair.get("fit", {}) is Dictionary else 1.0
		if vol > 1.55:
			warnings.append("头发 %s 体积 %.2f 偏大，可能穿帽/穿领" % [String(hair.get("id", "")), vol])
		if bool((hair.get("fit", {}) as Dictionary).get("covers_shoulders", false)) and body_fit.has("shoulder"):
			warnings.append("头发 %s 覆盖肩部，抬臂/抬手动作可能穿发" % String(hair.get("id", "")))
	var outfit: Dictionary = parts.get("outfit", {}) if parts.get("outfit", {}) is Dictionary else {}
	if not outfit.is_empty():
		var ofit: Dictionary = outfit.get("fit", {}) if outfit.get("fit", {}) is Dictionary else {}
		for bk in ["chest", "waist", "hip"]:
			if ofit.has("%s_margin" % bk):
				var margin := float(ofit["%s_margin" % bk])
				var bv := float(body_fit.get(bk, 1.0))
				if margin < 0.0:
					blocks.append("衣服 %s 的 %s_margin=%.2f 为负，必然勒进/穿出身体" % [String(outfit.get("id", "")), bk, margin])
				elif margin < 0.03 and bv > 1.15:
					warnings.append("衣服 %s 在 %s=%.2f 大体型上余量仅 %.2f，可能穿模" % [String(outfit.get("id", "")), bk, bv, margin])
		if bool(ofit.get("long_hem", false)) and bool(ofit.get("tight_legs", false)):
			warnings.append("长下摆 + 紧腿裤在行走/小跑时易穿模，建议跑跳改用短摆或放宽裤腿")
	var shoes: Dictionary = parts.get("shoes", {}) if parts.get("shoes", {}) is Dictionary else {}
	if not shoes.is_empty():
		var sfit: Dictionary = shoes.get("fit", {}) if shoes.get("fit", {}) is Dictionary else {}
		if sfit.has("sole_height") and float(sfit["sole_height"]) > 0.08:
			warnings.append("鞋底高度 %.2f 超过 8cm，裙摆/长袍可能穿鞋" % float(sfit["sole_height"]))
	return {"ok": blocks.is_empty(), "blocks": blocks, "warnings": warnings}


static func random_assembly(seed_v: int, catalog: Dictionary, constraints: Dictionary = {}) -> Dictionary:
	## 确定性随机组装：catalog = {slot: [part,...], "bodies": [body,...]}；
	## constraints 可用：allowed_tags、exclude_tags、palette（配色表）。返回可用 validate() 校验的组装清单。
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_v)
	var bodies: Array = catalog.get("bodies", [])
	var base := default_assembly("cs_%d" % seed_v)
	if not bodies.is_empty():
		var bsrc: Dictionary = bodies[rng.randi_range(0, bodies.size() - 1)] as Dictionary
		base["body"] = {"id": String(bsrc.get("id", "body")), "file": String(bsrc.get("file", "")), "fit": (bsrc.get("fit", base["body"]["fit"]) as Dictionary).duplicate(true)}
	var allowed: Array = constraints.get("allowed_tags", [])
	var excluded: Array = constraints.get("exclude_tags", [])
	var chosen_ids: Array = []
	var chosen_parts: Array = []
	for sl in ["outfit", "shoes", "hair", "accessory"]:
		var pool: Array = []
		for p_v in (catalog.get(sl, []) if catalog.get(sl, []) is Array else []):
			var p: Dictionary = p_v as Dictionary
			var pid := String(p.get("id", ""))
			var tags: Array = p.get("tags", []) if p.get("tags", []) is Array else []
			var bad := false
			if not excluded.is_empty():
				for tg in tags:
					if String(tg) in excluded:
						bad = true
			if not allowed.is_empty() and not bad:
				var hit := false
				for tg2 in tags:
					if String(tg2) in allowed:
						hit = true
				if not hit:
					bad = true
			for cid in (p.get("conflicts", []) if p.get("conflicts", []) is Array else []):
				if String(cid) in chosen_ids:
					bad = true
			# 反向冲突：已选部件声明与当前候选冲突（如长袍 conflicts=[hair_long]）
			for cp in chosen_parts:
				var cpd: Dictionary = cp as Dictionary
				if pid in (cpd.get("conflicts", []) if cpd.get("conflicts", []) is Array else []):
					bad = true
			for rq in (p.get("requires", []) if p.get("requires", []) is Array else []):
				if not (String(rq) in chosen_ids):
					bad = true
			# 已选部件依赖当前候选（如先选包装了 require outfit_robe，后面补选长袍）：当前候选若与已选依赖无关则可选
			if bad:
				continue
			var fc := fit_compatible(base["body"]["fit"], p)
			if not bool(fc.get("ok", false)):
				continue
			# 已选部件若 requires 了尚未满足的槽，候选必须能补上（例如包依赖 outfit，而 outfit 已选其它则包会在前面被跳过）
			pool.append(p)
		# 空槽也允许（例如不戴配饰）
		if sl != "outfit" and (pool.is_empty() or rng.randf() < 0.25):
			continue
		if pool.is_empty():
			continue
		var pick: Dictionary = (pool[rng.randi_range(0, pool.size() - 1)] as Dictionary).duplicate(true)
		pick["fit_scale"] = float(fit_compatible(base["body"]["fit"], pick).get("fit_scale", 1.0))
		base["parts"][sl] = pick
		chosen_ids.append(String(pick.get("id", "")))
		chosen_parts.append(pick)
	if constraints.get("palette", null) is Dictionary:
		for ck in (constraints["palette"] as Dictionary).keys():
			base["palette"][String(ck)] = _norm_color(String((constraints["palette"] as Dictionary)[ck]), String(base["palette"].get(String(ck), "#888888")))
	return base


static func clone_with_palette(asm: Dictionary, palette: Dictionary) -> Dictionary:
	## 只改配色，不重烘模型：返回新清单，并把各部件 dye_channels 映射到新调色板。
	var out: Dictionary = asm.duplicate(true)
	for ck in palette.keys():
		out["palette"][String(ck)] = _norm_color(String(palette[ck]), String(out["palette"].get(String(ck), "#888888")))
	for sl in ["hair", "outfit", "shoes", "accessory"]:
		if out.get("parts", {}) is Dictionary and (out["parts"] as Dictionary).get(sl, {}) is Dictionary and not ((out["parts"] as Dictionary)[sl] as Dictionary).is_empty():
			var p: Dictionary = (out["parts"] as Dictionary)[sl]
			var mapping: Dictionary = {}
			for chn in (p.get("dye_channels", []) if p.get("dye_channels", []) is Array else []):
				if out["palette"].has(String(chn)):
					mapping[String(chn)] = out["palette"][String(chn)]
			p["resolved_colors"] = mapping
	return out


static func build_attach_plan(asm: Dictionary) -> Array:
	## 生成按槽位排序的挂载计划：供导入 3D 后逐层实例 + 染色 + 挂骨。
	var plan: Array = []
	var parts: Dictionary = asm.get("parts", {}) if asm.get("parts", {}) is Dictionary else {}
	for sl in ["hair", "outfit", "shoes", "accessory"]:
		if not parts.has(sl) or not (parts[sl] is Dictionary) or (parts[sl] as Dictionary).is_empty():
			continue
		var p: Dictionary = parts[sl]
		var fc := fit_compatible((asm.get("body", {}) as Dictionary).get("fit", {}) if asm.get("body", {}) is Dictionary else {}, p)
		var colors: Dictionary = {}
		for chn in (p.get("dye_channels", []) if p.get("dye_channels", []) is Array else []):
			var key := String(chn)
			if (asm.get("palette", {}) as Dictionary).has(key):
				colors[key] = (asm["palette"] as Dictionary)[key]
		plan.append({
			"slot": sl, "part_id": String(p.get("id", "")), "file": String(p.get("file", "")),
			"mount_bone": String(p.get("mount_bone", "")), "offset": p.get("offset", [0.0, 0.0, 0.0]),
			"scale": float(p.get("scale", 1.0)) * float(fc.get("fit_scale", 1.0)),
			"colors": colors, "z_layer": int(p.get("z_layer", 0)), "license": String(p.get("license", "local_only")),
		})
	plan.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var za := int(a.get("z_layer", 0)); var zb := int(b.get("z_layer", 0))
		if za == zb:
			return int(SLOT_ORDER.get(String(a["slot"]), 99)) < int(SLOT_ORDER.get(String(b["slot"]), 99))
		return za < zb)
	return plan


static func write_assembly_template(dir_res: String, character_id: String = "cs_character") -> Dictionary:
	## 写出组装清单模板（部件 file 为空占位，说明各字段）。
	var a := default_assembly(character_id)
	a["notes"] = "3D 组装模板：body.file 填底模 GLB；parts.<slot>.file 填部件 GLB；fit 写适配区间；dye_channels 可运行时染色。"
	a["meta"] = {"template": true, "version": CONTRACT_VERSION}
	var abs_dir := ProjectSettings.globalize_path(dir_res)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var p := abs_dir.path_join("assembly.json")
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入 assembly.json"}
	f.store_string(JSON.stringify(a, "  ", true, true) + "\n")
	f.close()
	return {"ok": true, "file": dir_res.path_join("assembly.json"), "dir": dir_res}