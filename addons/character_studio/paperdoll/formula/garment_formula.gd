extends RefCounted
## 随机人物工坊 R1 · 衣服贴合与层次公式 F10

const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")

const SAFE_X_MIN := -82.0
const SAFE_X_MAX := 82.0
const SAFE_Y_MIN := -4.0
const SAFE_Y_MAX := 256.0


static func pget(params: Dictionary, id: String, fallback: float = 0.0) -> float:
	return float(params.get(id, fallback))


static func body_half(info: Dictionary, y: float) -> float:
	return BodyFormula.torso_half_at(info, y)


static func layer_ease(params: Dictionary, layer: int = 0) -> float:
	return pget(params, "torso_ease_px", 4.0) + pget(params, "layer_ease_px", 1.5) * float(maxi(0, layer))


static func top_ease_at(info: Dictionary, params: Dictionary, y: float, layer: int = 0) -> float:
	# 肩部松量收一点，胸腰腹给足，避免像盔甲一样方
	var ys: float = float(info["y_shoulder_joint"])
	var yc: float = float(info["y_chest"])
	var t: float = clampf((ys - y) / maxf(1.0, ys - yc), 0.0, 1.0)
	return layer_ease(params, layer) * lerpf(0.35, 1.0, t)


static func top_half_at(info: Dictionary, params: Dictionary, y: float, layer: int = 0) -> float:
	var half := BodyFormula.torso_half_at(info, y) + top_ease_at(info, params, y, layer)
	# 下摆处允许横向微张
	var hy := hem_y(info, params)
	if y < float(info["y_hip"]) and y >= hy:
		var drop: float = float(info["y_hip"]) - hy
		var f: float = 0.0 if drop <= 0.001 else clampf((float(info["y_hip"]) - y) / drop, 0.0, 1.0)
		half += pget(params, "hem_flare", 0.08) * drop * f
	return maxf(1.0, half)


static func hem_y(info: Dictionary, params: Dictionary) -> float:
	var drop: float = clampf(pget(params, "robe_drop", 0.35), 0.0, 1.0) * float(info["leg_span"])
	var floor_y: float = float(info["y_ankle"]) + 2.0
	return maxf(floor_y, float(info["y_hip"]) - drop)


static func hem_half(info: Dictionary, params: Dictionary, layer: int = 0) -> float:
	var hy := hem_y(info, params)
	return top_half_at(info, params, maxf(hy, float(info["y_crotch"])), layer)


static func waist_y(info: Dictionary, params: Dictionary) -> float:
	return float(info["y_waist"]) - pget(params, "belt_offset_px", 0.0)


static func belt_half(info: Dictionary, params: Dictionary, layer: int = 0) -> float:
	return top_half_at(info, params, waist_y(info, params), layer) + 0.8


static func sleeve_metrics(info: Dictionary, params: Dictionary) -> Dictionary:
	var L_ua: float = float(info["L_ua"])
	var L_fa: float = float(info["L_fa"])
	var frac: float = clampf(pget(params, "sleeve_len", 0.8), 0.0, 1.0)
	var total_len := (L_ua + L_fa) * frac
	var cover_upper: float = clampf(total_len / maxf(0.01, L_ua), 0.0, 1.0)
	var cover_fore: float = clampf((total_len - L_ua) / maxf(0.01, L_fa), 0.0, 1.0)
	var sw := pget(params, "sleeve_width", 1.0)
	var cw := pget(params, "cuff_width", 1.0)
	var r_top: float = float(info["R_upper_arm"]) * sw + 1.4
	var r_elbow: float = float(info["R_elbow"]) * sw + 1.1
	var r_fore_top: float = float(info["R_forearm"]) * sw + 0.8
	var r_cuff: float = float(info["R_forearm"]) * sw * 0.92 * cw + 0.6
	return {
		"frac": frac, "total_len": total_len, "cover_upper": cover_upper, "cover_fore": cover_fore,
		"r_top": r_top, "r_elbow": r_elbow, "r_fore_top": r_fore_top, "r_cuff": r_cuff,
		"wide": maxf(0.85, sw), "cuff_width": cw,
	}


static func trouser_radius_at(info: Dictionary, params: Dictionary, y: float, width_scale: float = 1.0) -> float:
	# 线性取大腿/小腿半径再加裤腿松量；width_scale 读取左右腿对应槽位（thigh_L/shin_L/ankle_L 等）的粗细
	var tw := pget(params, "trouser_width", 1.0)
	var ws: float = clampf(width_scale, 0.5, 1.6)
	var y_hip: float = float(info["y_hip"])
	var y_knee: float = float(info["y_knee"])
	var y_ankle: float = float(info["y_ankle"])
	var r: float
	if y >= y_knee:
		var t: float = clampf((y - y_knee) / maxf(1.0, y_hip - y_knee), 0.0, 1.0)
		r = lerpf(float(info["R_knee"]), float(info["R_thigh"]), t)
	else:
		var t2: float = clampf((y - y_ankle) / maxf(1.0, y_knee - y_ankle), 0.0, 1.0)
		r = lerpf(float(info["R_ankle"]) * 1.15, float(info["R_calf"]), t2)
	return r * ws * tw + 1.2 + 0.25 * pget(params, "torso_ease_px", 4.0)


static func pants_bottom_y(info: Dictionary, params: Dictionary) -> float:
	var pl: float = clampf(pget(params, "pant_length", 0.95), 0.0, 1.0)
	return float(info["y_ankle"]) + (float(info["y_hip"]) - float(info["y_ankle"])) * pl


static func apron_metrics(info: Dictionary, params: Dictionary) -> Dictionary:
	var top_y := waist_y(info, params)
	var len: float = clampf(pget(params, "apron_length", 0.5), 0.0, 1.0)
	var bottom_y: float = maxf(float(info["y_ankle"]) + 1.0, top_y - len * float(info["leg_span"]))
	var aw := pget(params, "apron_width", 0.95)
	var top_half: float = float(info["R_hip"]) * 0.68 * aw + 1.0
	var bottom_half: float = float(info["R_hip"]) * 0.82 * aw + 2.5
	return {
		"top_y": top_y, "bottom_y": bottom_y, "len_px": top_y - bottom_y,
		"top_half": maxf(2.0, top_half), "bottom_half": maxf(3.0, bottom_half),
	}


static func shoulder_cape_metrics(info: Dictionary, params: Dictionary) -> Dictionary:
	var top_y: float = float(info["y_shoulder_base"]) + 1.0
	var bottom_y: float = float(info["y_chest"]) - 0.12 * float(info["torso_span"])
	var half: float = float(info["x_shoulder"]) + float(info["R_upper_arm"]) * 0.45 + pget(params, "layer_ease_px", 1.5)
	return {"top_y": top_y, "bottom_y": bottom_y, "half": half}


static func garment_max_half(info: Dictionary, params: Dictionary, layer: int = 1) -> float:
	var m := 0.0
	var hy := hem_y(info, params)
	var steps := 16
	for i in range(steps + 1):
		var y: float = lerpf(minf(hy, float(info["y_crotch"])), float(info["y_shoulder_joint"]), float(i) / float(steps))
		m = maxf(m, top_half_at(info, params, y, layer))
	# 袖口外缘（正面站姿）
	var sm := sleeve_metrics(info, params)
	var arm_outer: float = float(info["x_shoulder"]) + maxf(float(info["L_ua"]) * 0.26, sm["r_top"]) + float(info["R_upper_arm"]) * 0.5
	return maxf(m, arm_outer)


static func check_safe_bounds(info: Dictionary, params: Dictionary, layer: int = 1) -> Array:
	var errs: Array = []
	var hy := hem_y(info, params)
	var min_y: float = 0.0
	var max_y: float = float(info["y_top"]) + 0.35 * float(info["head_h"]) + pget(params, "hair_volume", 1.0) * 3.5
	if max_y > SAFE_Y_MAX + 0.01:
		errs.append("顶部超出安全框：%.1f > %.1f" % [max_y, SAFE_Y_MAX])
	var max_half := maxf(garment_max_half(info, params, layer), float(info["max_half_width"]))
	if max_half > minf(SAFE_X_MAX, 82.0) + 0.01:
		errs.append("半宽超出安全框：%.1f > %.1f" % [max_half, minf(SAFE_X_MAX, 82.0)])
	if hy < SAFE_Y_MIN:
		errs.append("下摆低于安全框")
	return errs