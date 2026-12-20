extends RefCounted
## 随机人物工坊 R2 · 脸型多母版轮廓库
## 6 套脸型母版（圆 / 鹅蛋 / 方 / 长 / 心形 / 菱形），每套给出从头顶 v=0 到下巴 v=1 的半宽曲线控制点（u 以颧骨半宽 R 为单位）。
## 运行时按 8 个人物母版与额/颧/颌/颏/脸长/头宽参数，算 6 套母版权重并做加权混合，再乘参数微调窗；
## 副产物：主导脸型名（用于 UI/调试/导出说明），轮廓由 FaceFormula 走 Catmull-Rom 平滑闭合。

const PROFILE_KEYS := ["round", "oval", "square", "long", "heart", "diamond"]
const SHAPE_LABELS := {
	"round": "圆脸", "oval": "鹅蛋脸", "square": "方脸",
	"long": "长脸", "heart": "心形脸", "diamond": "菱形脸",
}

## 每条曲线 9 个控制点：[v, u]；v 0→1 从头顶到下巴，u 为半宽（1.0≈R）
const PROFILES := {
	"round": [
		[0.000, 0.00], [0.085, 0.64], [0.210, 0.92], [0.380, 1.035], [0.540, 1.035],
		[0.690, 0.965], [0.810, 0.835], [0.920, 0.615], [1.000, 0.00],
	],
	"oval": [
		[0.000, 0.00], [0.090, 0.55], [0.220, 0.84], [0.390, 0.975], [0.540, 0.955],
		[0.690, 0.865], [0.810, 0.705], [0.915, 0.485], [1.000, 0.00],
	],
	"square": [
		[0.000, 0.00], [0.085, 0.62], [0.220, 0.90], [0.390, 1.005], [0.540, 1.015],
		[0.695, 1.005], [0.820, 0.965], [0.925, 0.815], [1.000, 0.00],
	],
	"long": [
		[0.000, 0.00], [0.095, 0.49], [0.230, 0.77], [0.400, 0.905], [0.550, 0.895],
		[0.700, 0.815], [0.815, 0.665], [0.920, 0.435], [1.000, 0.00],
	],
	"heart": [
		[0.000, 0.00], [0.085, 0.67], [0.215, 0.955], [0.380, 1.035], [0.525, 0.995],
		[0.665, 0.855], [0.790, 0.655], [0.900, 0.405], [1.000, 0.00],
	],
	"diamond": [
		[0.000, 0.00], [0.095, 0.47], [0.235, 0.73], [0.385, 0.975], [0.505, 1.025],
		[0.630, 0.945], [0.765, 0.725], [0.895, 0.425], [1.000, 0.00],
	],
}

## 6 套母版的原型参数特征：额宽、颧宽、下颌宽、下巴宽、脸长、头宽
const PROTOTYPES := {
	"round": [1.02, 1.10, 1.05, 1.09, 0.955, 1.045],
	"oval": [1.00, 1.00, 0.98, 0.95, 1.000, 1.000],
	"square": [1.02, 1.01, 1.10, 1.09, 0.990, 1.020],
	"long": [0.93, 0.92, 0.88, 0.82, 1.050, 0.950],
	"heart": [1.06, 1.00, 0.835, 0.735, 0.995, 1.000],
	"diamond": [0.90, 1.10, 0.895, 0.775, 1.010, 0.985],
}

const ARCHETYPE_BIAS := {
	"clean_youth": {"oval": 0.45},
	"round_aunt": {"round": 0.55, "oval": 0.10},
	"strong_man": {"square": 0.50, "diamond": 0.10},
	"tall_scholar": {"long": 0.50, "oval": 0.10},
	"rich_shopkeeper": {"round": 0.30, "square": 0.25},
	"child": {"round": 0.55, "heart": 0.15},
	"sturdy_farmer": {"square": 0.35, "diamond": 0.15},
	"elder": {"long": 0.30, "diamond": 0.25, "oval": 0.10},
}


static func _p(params: Dictionary, id: String, fallback: float) -> float:
	return float(params.get(id, fallback))


static func _feature_vec(params: Dictionary) -> Array:
	return [
		_p(params, "forehead_width", 1.0),
		_p(params, "cheek_width", 1.0),
		_p(params, "jaw_width", 1.0),
		_p(params, "chin_width", 1.0),
		_p(params, "face_length", 1.0),
		_p(params, "head_width", 1.0),
	]


static func weights(params: Dictionary, archetype: String = "") -> Dictionary:
	var f := _feature_vec(params)
	# 权重系数：脸长/头宽对圆长的判断更敏感
	var coef := [1.45, 1.60, 1.85, 2.10, 2.00, 2.00]
	var raw := {}
	var max_w := 0.000001
	for key in PROFILE_KEYS:
		var proto: Array = PROTOTYPES[key]
		var d := 0.0
		for i in range(6):
			var diff := float(f[i]) - float(proto[i])
			d += float(coef[i]) * diff * diff
		var w: float = exp(-d * 18.0)
		var bias: Dictionary = ARCHETYPE_BIAS.get(archetype, {})
		if bias.has(key):
			w *= (1.0 + float(bias[key]) * 1.6)
		raw[key] = w
		max_w = maxf(max_w, w)
	# 归一并略微锐化，保证主导脸型稳、过渡脸型有混合
	var out := {}
	var sum := 0.0
	for key2 in PROFILE_KEYS:
		var w2: float = pow(float(raw[key2]) / max_w, 1.35)
		out[key2] = w2
		sum += w2
	if sum <= 0.000001:
		for key3 in PROFILE_KEYS:
			out[key3] = 1.0 / float(PROFILE_KEYS.size())
		return out
	for key4 in PROFILE_KEYS:
		out[key4] = float(out[key4]) / sum
	return out


static func dominant_shape(params: Dictionary, archetype: String = "") -> String:
	var w := weights(params, archetype)
	var best := "oval"
	var best_w := -1.0
	for key in PROFILE_KEYS:
		var v := float(w.get(key, 0.0))
		if v > best_w:
			best_w = v
			best = key
	return best


static func shape_label(key: String) -> String:
	return String(SHAPE_LABELS.get(key, key))


static func _interp_profile(profile: Array, v: float) -> float:
	if profile.is_empty():
		return 0.0
	if v <= float(profile[0][0]):
		return float(profile[0][1])
	for i in range(profile.size() - 1):
		var a: Array = profile[i]
		var b: Array = profile[i + 1]
		if v >= float(a[0]) and v <= float(b[0]):
			var t: float = (v - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
			# 平滑三次插值，避免折线感
			t = t * t * (3.0 - 2.0 * t)
			return lerpf(float(a[1]), float(b[1]), t)
	return float(profile[profile.size() - 1][1])


static func _smoothstep(a: float, b: float, x: float) -> float:
	var t: float = clampf((x - a) / maxf(0.0001, b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _window(v: float, lo: float, hi: float, feather: float) -> float:
	return _smoothstep(lo - feather, lo, v) * (1.0 - _smoothstep(hi, hi + feather, v))


static func half_width_at_v(params: Dictionary, archetype: String, v: float) -> float:
	## 返回 v 处的脸半宽（以基础 R 为单位，R 由调用方乘）
	var vv := clampf(v, 0.0, 1.0)
	if vv <= 0.0001 or vv >= 0.9999:
		return 0.0
	var w := weights(params, archetype)
	var u := 0.0
	for key in PROFILE_KEYS:
		u += float(w.get(key, 0.0)) * _interp_profile(PROFILES[key], vv)
	# 参数微调窗：额/颧/颌/颏各管一段，并保留一点全局头宽影响
	var fw := _p(params, "forehead_width", 1.0)
	var cw := _p(params, "cheek_width", 1.0)
	var jw := _p(params, "jaw_width", 1.0)
	var chw := _p(params, "chin_width", 1.0)
	var hw := _p(params, "head_width", 1.0)
	var mod := 1.0 + (hw - 1.0) * 0.35
	mod += _window(vv, 0.06, 0.30, 0.09) * (fw - 1.0) * 0.85
	mod += _window(vv, 0.34, 0.60, 0.08) * (cw - 1.0) * 0.85
	mod += _window(vv, 0.64, 0.86, 0.08) * (jw - 1.0) * 0.85
	mod += _smoothstep(0.84, 0.94, vv) * (chw - 1.0) * 0.85
	return maxf(0.0, u * maxf(0.55, mod))


static func build_front_profile(params: Dictionary, archetype: String) -> Array:
	## 输出 17 个半轮廓采样 [v, u]（头顶到下巴，仅右侧）；调用方再镜像成闭合控制点。
	var vs := [0.0, 0.075, 0.15, 0.235, 0.33, 0.43, 0.52, 0.60, 0.68, 0.76, 0.83, 0.895, 0.945, 0.98, 1.0]
	var out: Array = []
	for vf in vs:
		out.append([float(vf), half_width_at_v(params, archetype, float(vf))])
	return out