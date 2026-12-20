extends RefCounted
## 随机人物工坊 R1 · 默认区间守卫与交叉校验 F13 / C1–C12
## 两级校验：
##  - 硬校验：任何情况下都执行，失败禁止出图/保存；硬区间永不放宽。
##  - 软校验：默认区间开启时执行（默认开启），失败要求随机重抽、手动改参回滚；解除后只保留硬校验。

const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const CompatRules := preload("res://addons/character_studio/paperdoll/parts/compat_rules.gd")
const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const FaceFormula := preload("res://addons/character_studio/paperdoll/formula/face_formula.gd")
const LegFormula := preload("res://addons/character_studio/paperdoll/formula/leg_formula.gd")
const GarmentFormula := preload("res://addons/character_studio/paperdoll/formula/garment_formula.gd")
const PaletteFormula := preload("res://addons/character_studio/paperdoll/formula/palette_formula.gd")

const RULE_NAMES: Array = [
	"C1 下颌不宽过颧骨过多", "C2 下巴不宽过下颌过多", "C3 眼距与眼裂",
	"C4 眉在眼上、鼻在嘴上", "C5 嘴宽不撑破脸", "C6 躯干段足够长",
	"C7 腿长足够", "C8 肢体不粗过长度", "C9 衣服不越安全框",
	"C10 头顶不越安全框", "C11 脖子不粗过肩", "C12 两脚不粘在一起",
]


static func _rule(soft_ok: bool, hard_ok: bool, msg: String, out_hard: Array, out_soft: Array) -> void:
	if not hard_ok:
		out_hard.append(msg)
	elif not soft_ok:
		out_soft.append(msg)


static func _poly_self_intersects(pts: Array) -> bool:
	var n := pts.size()
	if n < 4:
		return false
	for i in range(n):
		var a1: Vector2 = pts[i]
		var a2: Vector2 = pts[(i + 1) % n]
		for j in range(i + 1, n):
			if j == i or (j + 1) % n == i or j == (i + 1) % n:
				continue
			var b1: Vector2 = pts[j]
			var b2: Vector2 = pts[(j + 1) % n]
			if Geometry2D.segment_intersects_segment(a1, a2, b1, b2) != null:
				return true
	return false


static func validate(spec: Dictionary) -> Dictionary:
	var hard: Array = []
	var soft: Array = []
	var warns: Array = []
	var params_raw: Variant = spec.get("params", {})
	var params: Dictionary = params_raw if params_raw is Dictionary else {}
	var guard_on := bool(spec.get("guard_default", true))
	var unlocked: Array = spec.get("unlocked", []) if spec.get("unlocked", []) is Array else []

	# 1) 参数范围校验
	for id in ParamSchema.all_ids():
		var pid := String(id)
		var s: Dictionary = ParamSchema.get_spec(pid)
		var v := float(params.get(pid, s.get("default", 0.0)))
		if not is_finite(v):
			hard.append("%s 非有限数" % pid)
			continue
		var hard_min := float(s["hard_min"])
		var hard_max := float(s["hard_max"])
		var soft_min := float(s["soft_min"])
		var soft_max := float(s["soft_max"])
		if v < hard_min - 0.00001 or v > hard_max + 0.00001:
			hard.append("%s 超出硬区间 [%.3f, %.3f]（当前 %.3f）" % [pid, hard_min, hard_max, v])
			continue
		if v < soft_min - 0.00001 or v > soft_max + 0.00001:
			if guard_on and not (pid in unlocked):
				soft.append("%s 超出默认区间 [%.3f, %.3f]（当前 %.3f）" % [pid, soft_min, soft_max, v])
			else:
				warns.append("%s 已解除默认区间，当前值 %.3f 在硬区间内" % [pid, v])

	# 2) 公式计算（不修改 spec）
	var info := BodyFormula.compute(params)
	info["archetype"] = String(spec.get("archetype", ""))
	var slots_raw: Variant = spec.get("slots", {})
	var slots: Dictionary = PartLibrary.expand_slots(slots_raw if slots_raw is Dictionary else {}, String(spec.get("archetype", "")))
	var face := FaceFormula.compute(params, info, slots)
	var legs := LegFormula.compute(info, slots, "down")
	var pal_id := String(spec.get("palette", "qinghe"))
	var pal_var := float(params.get("palette_variation", 0.0))
	var pal_res := PaletteFormula.validate(pal_id, pal_var, "%d|%s" % [int(spec.get("seed", 1)), pal_id])
	for e in pal_res["errors"]:
		hard.append("配色：%s" % String(e))
	for e2 in pal_res["soft_errors"]:
		if guard_on and not ("palette_variation" in unlocked):
			soft.append("配色：%s" % String(e2))
		else:
			warns.append("配色：%s" % String(e2))

	# 3) 交叉约束 C1–C12
	var jw: float = float(params.get("jaw_width", 1.0))
	var cw: float = float(params.get("cheek_width", 1.0))
	var chw: float = float(params.get("chin_width", 1.0))
	var kw: float = float(info["kw"])
	var h: float = float(info["h"])
	# C1（软阈值覆盖各母版单参默认区间端点，硬阈值覆盖单参硬区间端点；极端组合仍会被拦）
	var r1 := jw / maxf(0.01, cw)
	_rule(r1 <= 1.28, r1 <= 1.42, "C1 下颌宽/颧骨宽=%.2f（默认≤1.28，硬≤1.42）" % r1, hard, soft)
	# C2
	var r2 := 0.70 * chw / maxf(0.01, jw)
	_rule(r2 <= 0.95, r2 <= 1.05, "C2 下巴宽/下颌宽折算=%.2f（默认≤0.95，硬≤1.05）" % r2, hard, soft)
	# C3
	var eye_w: float = float(face["eye_w"])
	var eye_sep_px: float = 2.0 * float(face["eye_spacing_px"])
	var v_eye: float = clampf(0.47 - float(params.get("eye_height", 0.0)), 0.28, 0.62)
	var face_half_eye: float = FaceFormula.face_half_at_v(params, info, v_eye)
	var outer_edge: float = float(face["eye_spacing_px"]) + eye_w * 0.5
	_rule(eye_sep_px >= 1.45 * eye_w, eye_sep_px >= 1.05 * eye_w,
		"C3 两眼中心距 %.2f < %.2f×眼宽" % [eye_sep_px, 1.45 if eye_sep_px >= 1.05 * eye_w else 1.05], hard, soft)
	_rule(outer_edge <= 0.82 * face_half_eye, outer_edge <= 0.95 * face_half_eye,
		"C3 眼睛外缘 %.2f 超出脸半宽 %.2f 的限制" % [outer_edge, face_half_eye], hard, soft)
	# C4
	var eye_y: float = float(face["y_eye"])
	var brow_y: float = float(face["brows"]["R"]["center"].y)
	var gap_eye_brow: float = brow_y - eye_y
	_rule(gap_eye_brow >= 2.0 * kw, gap_eye_brow >= 1.0 * kw,
		"C4 眉毛离眼睛太近：%.2fpx" % gap_eye_brow, hard, soft)
	var gap_nose_mouth: float = float(face["nose"]["tip"].y) - float(face["mouth_y"])
	_rule(gap_nose_mouth >= 2.0 * kw, gap_nose_mouth >= 1.0 * kw,
		"C4 鼻尖离嘴太近：%.2fpx" % gap_nose_mouth, hard, soft)
	# C5
	var v_mouth: float = clampf(float(face["v_mouth"]), 0.0, 1.0)
	var face_half_mouth: float = FaceFormula.face_half_at_v(params, info, v_mouth)
	var mouth_w: float = float(face["mouth"]["width"])
	_rule(mouth_w <= 0.72 * 2.0 * face_half_mouth, mouth_w <= 0.88 * 2.0 * face_half_mouth,
		"C5 嘴宽 %.2f 超过嘴部脸宽的 72%%" % mouth_w, hard, soft)
	# C6
	var torso_span: float = float(info["torso_span"])
	_rule(torso_span >= 0.13 * h, torso_span >= 0.085 * h,
		"C6 躯干段太短：%.1fpx（高度 %.1f）" % [torso_span, h], hard, soft)
	# C7
	var leg_span: float = float(info["y_hip"]) - float(info["y_ankle"])
	_rule(leg_span >= 0.30 * h, leg_span >= 0.22 * h,
		"C7 腿长太短：%.1fpx（高度 %.1f）" % [leg_span, h], hard, soft)
	# C8 肢体长细比
	var leg_r: Dictionary = legs["legs"]["R"]
	var hip_r: Vector2 = leg_r["hip"]
	var knee_r: Vector2 = leg_r["knee"]
	var ankle_r: Vector2 = leg_r["ankle"]
	var l_thigh: float = hip_r.distance_to(knee_r)
	var l_shin: float = knee_r.distance_to(ankle_r)
	var l_ua: float = float(info["L_ua"])
	var l_fa: float = float(info["L_fa"])
	var limb_checks := [
		["上臂", float(info["R_upper_arm"]), l_ua],
		["前臂", float(info["R_forearm"]), l_fa],
		["大腿", float(info["R_thigh"]), l_thigh],
		["小腿", float(info["R_calf"]), l_shin],
	]
	for item in limb_checks:
		var rad: float = float(item[1])
		var seg: float = float(item[2])
		if seg <= 0.01:
			hard.append("C8 %s 长度非法" % String(item[0]))
			continue
		var ratio := rad / seg
		_rule(rad <= 0.42 * seg, rad <= 0.50 * seg,
			"C8 %s 半径 %.2f 超过长度 %.1f 的 42%%" % [String(item[0]), rad, seg], hard, soft)
	# C9 衣服安全框
	var gmax: float = GarmentFormula.garment_max_half(info, params, 1)
	_rule(gmax <= 76.0, gmax <= 82.0, "C9 衣服最大半宽 %.1fpx（默认≤76，硬≤82）" % gmax, hard, soft)
	# C10 顶部
	var top_before: float = float(face["hair"]["top_y"])
	var hat_style: String = String(face["hat"]["style"])
	var crown_desired: float = float(face["hat"]["crown_h_desired"])
	var top_actual: float = float(face["hat"]["top_y"])
	var top_desired: float = top_before + (crown_desired if hat_style in ["douli", "straw", "scholar_scarf"] else 0.0)
	_rule(top_desired <= 252.0, top_before <= 256.0 and top_actual <= 256.0,
		"C10 头顶/帽顶过高：实际 %.1fpx（期望 %.1f，软上限 252，硬上限 256）" % [top_actual, top_desired], hard, soft)
	# C11 颈肩比
	var r11: float = float(info["R_neck"]) / maxf(0.01, float(info["x_shoulder"]))
	_rule(r11 <= 0.60, r11 <= 0.80, "C11 颈宽/肩宽=%.2f（默认≤0.60，硬≤0.80）" % r11, hard, soft)
	# C12 两踝距离
	var ankle_dist: float = 2.0 * float(info["x_ankle_rest"])
	var w_foot: float = float(info["W_foot"])
	_rule(ankle_dist >= 0.55 * w_foot, ankle_dist >= 0.30 * w_foot,
		"C12 两脚贴得太近：踝距 %.2f < 0.55×足宽 %.2f" % [ankle_dist, w_foot], hard, soft)

	# 4) 自交检查（脸型控制折线 + 正面躯干轮廓）
	if _poly_self_intersects(face["front_ctrl_pts"]):
		hard.append("脸型正面轮廓自交")
	if _poly_self_intersects(face["side_ctrl_pts"]):
		hard.append("脸型侧面轮廓自交")
	var sil := BodyFormula.silhouette_points(info)
	for poly in sil:
		if poly is PackedVector2Array and (poly as PackedVector2Array).size() >= 4:
			var arr: Array = Array(poly)
			if _poly_self_intersects(arr):
				hard.append("躯干/肢体简化轮廓自交")
				break

	# 5) 安全框（粗略公式级）
	for e3 in GarmentFormula.check_safe_bounds(info, params, 1):
		hard.append("安全框：%s" % String(e3))

	# 6) 部件槽位兼容
	var arch := String(spec.get("archetype", ""))
	for e4 in CompatRules.check_slots(slots, arch):
		hard.append("部件：%s" % String(e4))

	var strict_ok := hard.is_empty() and (not guard_on or soft.is_empty())
	return {
		"ok": hard.is_empty(),
		"strict_ok": strict_ok,
		"hard_errors": hard,
		"soft_errors": soft,
		"warnings": warns,
		"guard_default": guard_on,
		"metrics": {
			"h": h, "kw": kw,
			"torso_span": torso_span, "leg_span": leg_span,
			"gmax": gmax, "top_desired": top_desired, "top_actual": top_actual,
			"eye_sep_px": eye_sep_px, "eye_w": eye_w, "outer_edge": outer_edge,
			"face_half_eye": face_half_eye, "mouth_w": mouth_w, "face_half_mouth": face_half_mouth,
			"gap_eye_brow": gap_eye_brow, "gap_nose_mouth": gap_nose_mouth,
			"ankle_dist": ankle_dist, "w_foot": w_foot,
			"c1": r1, "c2": r2, "c11": r11,
		},
	}


static func strict_ok(spec: Dictionary) -> bool:
	return bool(validate(spec)["strict_ok"])


static func hard_ok(spec: Dictionary) -> bool:
	return bool(validate(spec)["ok"])


static func first_error(result: Dictionary) -> String:
	var hard: Array = result.get("hard_errors", [])
	if hard.size() > 0:
		return String(hard[0])
	var soft: Array = result.get("soft_errors", [])
	if soft.size() > 0:
		return String(soft[0])
	return ""


static func format_result(result: Dictionary) -> String:
	if bool(result.get("strict_ok", false)):
		var warns: Array = result.get("warnings", [])
		if warns.size() > 0:
			return "校验通过（有 %d 条已解除默认区间的提醒）" % warns.size()
		return "校验通过"
	var parts: Array = []
	for e in result.get("hard_errors", []):
		parts.append("硬性错误：" + String(e))
	for e2 in result.get("soft_errors", []):
		parts.append("默认区间：" + String(e2))
	return "；".join(parts.slice(0, 3))