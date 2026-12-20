extends RefCounted
## 随机人物工坊 R2 · 腿部件公式 F5（曲线轮廓 + 姿态跟骨）
## 腿部拆为 5 段 × 左右共 10 个独立槽位：thigh / knee / shin / ankle / foot。
## R1 时大腿是直胶囊、小腿是 9 点多边形；R2 改为按部位宽度曲线采样的大腿/小腿轮廓：
## 大腿 = 胯根 → 上段饱满 → 中下段收窄 → 膝内侧；小腿 = 膝下 → 上段微收 → 腓肠肌肚（约 1/3 处）→ 脚踝收细。
## 曲线控制点受 leg_width、shin_share、槽位 width_scale、部件 style（slim/normal/strong）与人物母版共同影响。

const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")

const FOOT_SLOTS := ["thigh", "knee", "shin", "ankle", "foot"]
const ARCHETYPE_LEG_BIAS := {
	"child": -0.045, "elder": -0.040, "strong_man": 0.050, "sturdy_farmer": 0.045,
	"round_aunt": 0.020, "rich_shopkeeper": 0.025, "tall_scholar": -0.015, "clean_youth": -0.010,
}


static func limb_polygon(a: Vector2, b: Vector2, ra: float, rb: float, cap_segments: int = 4) -> PackedVector2Array:
	## 生成带圆头的锥形肢体胶囊多边形，用于手臂/脚踝等（保留给旧公式与衣物使用）。
	var pts: Array = []
	var dir := b - a
	if dir.length() < 0.0001:
		dir = Vector2(0, -1)
	dir = dir.normalized()
	var perp := Vector2(-dir.y, dir.x)
	var seg := maxi(2, cap_segments)
	for i in range(seg + 1):
		var th: float = PI * float(i) / float(seg)
		pts.append(a + perp * cos(th) * ra - dir * sin(th) * ra)
	for i in range(seg + 1):
		var th2: float = PI * float(i) / float(seg)
		pts.append(b - perp * cos(th2) * rb + dir * sin(th2) * rb)
	return PackedVector2Array(pts)


static func ellipse_poly(center: Vector2, rx: float, ry: float, n: int = 16) -> PackedVector2Array:
	var pts: Array = []
	for i in range(n):
		var ang: float = TAU * float(i) / float(n)
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	return PackedVector2Array(pts)


static func sample_profile(control: Array, t: float) -> float:
	## control: [[t0,r0],[t1,r1],...] 按 t 平滑插值半径（两端保持端点半径，中间 smoothstep）
	if control.is_empty():
		return 1.0
	var tt := clampf(t, float(control[0][0]), float(control[control.size() - 1][0]))
	if tt <= float(control[0][0]):
		return float(control[0][1])
	for i in range(control.size() - 1):
		var a: Array = control[i]
		var b: Array = control[i + 1]
		if tt >= float(a[0]) and tt <= float(b[0]):
			var u: float = (tt - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
			u = u * u * (3.0 - 2.0 * u)
			return lerpf(float(a[1]), float(b[1]), u)
	return float(control[control.size() - 1][1])


static func profiled_limb_polygon(a: Vector2, b: Vector2, control: Array, samples: int = 12) -> PackedVector2Array:
	## 沿 a→b 按半径曲线采样左右轮廓，再在两端加小圆头，得到平滑的大腿/小腿外形。
	var pts: Array = []
	var dir := b - a
	if dir.length() < 0.0001:
		dir = Vector2(0, -1)
	dir = dir.normalized()
	var perp := Vector2(-dir.y, dir.x)
	var n: int = maxi(4, samples)
	var left: Array = []
	var right: Array = []
	for i in range(n + 1):
		var t: float = float(i) / float(n)
		var c := a.lerp(b, t)
		var r: float = sample_profile(control, t)
		left.append(c + perp * r)
		right.append(c - perp * r)
	# 上端圆头（a 端向外凸）
	var r0: float = sample_profile(control, 0.0)
	var r1: float = sample_profile(control, 1.0)
	for i in range(1, 4):
		var ang: float = PI * 0.5 * float(i) / 4.0
		pts.append(a - dir * sin(ang) * r0 + perp * cos(ang) * r0)
	# 左侧 a→b
	for i in range(n + 1):
		pts.append(left[i])
	# 下端圆头
	for i in range(1, 4):
		var ang2: float = PI * 0.5 * float(i) / 4.0
		pts.append(b + dir * sin(ang2) * r1 + perp * cos(ang2) * r1)
	# 右侧 b→a
	for i in range(n, -1, -1):
		pts.append(right[i])
	# 上端另一侧圆头
	for i in range(1, 4):
		var ang3: float = PI * 0.5 * float(i) / 4.0
		pts.append(a - dir * sin(ang3) * r0 - perp * cos(ang3) * r0)
	return PackedVector2Array(pts)


static func compute(info: Dictionary, slots: Dictionary, view: String) -> Dictionary:
	var out := {"view": view, "legs": {}, "order": []}
	var archetype := String(info.get("archetype", ""))
	var arch_bias: float = float(ARCHETYPE_LEG_BIAS.get(archetype, 0.0))
	var leg_width: float = float(info.get("leg_width", 1.0))
	var shin_share: float = float(info.get("shin_share", 0.48))
	for side in [-1, 1]:
		var tag := "L" if side < 0 else "R"
		var chain := BodyFormula.leg_chain(info, side, view)
		var slot_ids := {
			"thigh": String(slots.get("thigh_" + tag, "thigh_normal")),
			"knee": String(slots.get("knee_" + tag, "knee_normal")),
			"shin": String(slots.get("shin_" + tag, "shin_normal")),
			"ankle": String(slots.get("ankle_" + tag, "ankle_normal")),
			"foot": String(slots.get("foot_" + tag, "foot_cloth")),
		}
		var ws_thigh := float(PartLibrary.slot_part_attr(slots, "thigh_" + tag, "width_scale", 1.0))
		var thigh_style := PartLibrary.slot_value_style(slots, "thigh_" + tag)
		var knee_style := PartLibrary.slot_value_style(slots, "knee_" + tag)
		var ws_knee := 1.0
		if knee_style == "pad":
			ws_knee = 1.08
		elif knee_style == "soft":
			ws_knee = 0.96
		var ws_shin := float(PartLibrary.slot_part_attr(slots, "shin_" + tag, "width_scale", 1.0))
		var shin_style := PartLibrary.slot_value_style(slots, "shin_" + tag)
		var ws_ankle := float(PartLibrary.slot_part_attr(slots, "ankle_" + tag, "width_scale", 1.0))
		var foot_style := PartLibrary.slot_value_style(slots, "foot_" + tag)
		if foot_style == "":
			foot_style = "cloth"

		var r_thigh_top: float = float(info["R_thigh"]) * ws_thigh
		var r_thigh_bottom: float = float(info["R_knee"]) * (0.94 + 0.06 * ws_thigh)
		var r_knee: float = float(info["R_knee"]) * ws_knee
		var r_shin_top: float = r_knee * 0.94
		var r_calf: float = float(info["R_calf"]) * ws_shin
		var r_shin_bottom: float = float(info["R_ankle"]) * (0.92 + 0.08 * ws_shin)
		var r_ankle: float = float(info["R_ankle"]) * ws_ankle

		# R2 形状因子：不是单纯等比放大，而是改变“饱满点位置/鼓度/收束速度”
		var thigh_bulge := 1.0 + arch_bias * 1.4
		if thigh_style == "strong":
			thigh_bulge += 0.085
		elif thigh_style == "slim":
			thigh_bulge -= 0.055
		thigh_bulge += (leg_width - 1.0) * 0.16
		var thigh_peak_t := clampf(0.26 - (leg_width - 1.0) * 0.08 + (0.03 if thigh_style == "strong" else 0.0), 0.16, 0.40)
		var thigh_control: Array = [
			[0.00, r_thigh_top * 0.985],
			[thigh_peak_t, maxf(r_thigh_top, r_thigh_bottom) * thigh_bulge * 1.035],
			[0.56, lerpf(r_thigh_top, r_thigh_bottom, 0.56) * thigh_bulge * 1.01],
			[0.82, r_thigh_bottom * 1.015],
			[1.00, r_thigh_bottom * 0.975],
		]
		var calf_bulge := 1.0 + arch_bias * 1.6
		if shin_style == "strong":
			calf_bulge += 0.10
		elif shin_style == "slim":
			calf_bulge -= 0.075
		calf_bulge += (leg_width - 1.0) * 0.18
		# 小腿肚位置：小腿占比越高（腿长在小腿），腓肠肌肚略上移
		var calf_peak_t := clampf(0.34 - (shin_share - 0.48) * 0.45 + (0.03 if shin_style == "strong" else 0.0), 0.24, 0.44)
		var shin_control: Array = [
			[0.00, r_shin_top * 0.97],
			[0.14, r_shin_top * 1.01],
			[calf_peak_t, maxf(r_calf, r_shin_top) * calf_bulge * 1.03],
			[0.56, r_calf * (0.80 + calf_bulge * 0.10)],
			[0.80, r_shin_bottom * 1.01],
			[1.00, r_shin_bottom * 0.955],
		]

		var hip: Vector2 = chain["hip"]
		var knee: Vector2 = chain["knee"]
		var ankle: Vector2 = chain["ankle"]
		var calf_pt: Vector2 = knee.lerp(ankle, calf_peak_t)
		var thigh_pt: Vector2 = hip.lerp(knee, thigh_peak_t)

		var thigh_poly := profiled_limb_polygon(hip, knee, thigh_control, 12)
		var shin_poly := profiled_limb_polygon(knee, ankle, shin_control, 12)
		# 正面/背面与侧视的脚形不同
		var foot_poly: PackedVector2Array
		var foot_center: Vector2
		var foot_anchor: Vector2
		var fh: float = float(info["foot_h"])
		if chain["is_side"]:
			foot_poly = _side_foot_poly(info, chain)
			foot_center = ankle.lerp(chain["toe"], 0.42) + Vector2(0.0, fh * 0.02)
			foot_anchor = Vector2(ankle.x, ankle.y - fh)
		else:
			var wf: float = float(info["W_foot"]) * 1.08
			foot_center = Vector2(ankle.x + float(side) * 0.3 * float(info["kw"]), ankle.y - fh * 0.54)
			foot_poly = ellipse_poly(foot_center, wf * 0.52, fh * 0.56, 18)
			foot_anchor = Vector2(ankle.x, ankle.y - fh)
		# 膝盖外形：柔和/普通/护膝三种轮廓略有区别
		var knee_poly: PackedVector2Array
		if knee_style == "pad":
			knee_poly = ellipse_poly(knee, r_knee * 1.10, r_knee * 0.98, 14)
		elif knee_style == "soft":
			knee_poly = ellipse_poly(knee, r_knee * 0.95, r_knee * 1.00, 14)
		else:
			knee_poly = ellipse_poly(knee, r_knee * 1.02, r_knee * 1.02, 14)
		out["legs"][tag] = {
			"side": side, "tag": tag, "chain": chain, "slot_ids": slot_ids,
			"hip": hip, "knee": knee, "ankle": ankle, "calf_pt": calf_pt, "thigh_pt": thigh_pt,
			"r_thigh_top": r_thigh_top, "r_thigh_bottom": r_thigh_bottom,
			"r_knee": r_knee, "r_shin_top": r_shin_top, "r_calf": r_calf,
			"r_shin_bottom": r_shin_bottom, "r_ankle": r_ankle,
			"thigh_poly": thigh_poly, "shin_poly": shin_poly,
			"knee_poly": knee_poly,
			"ankle_poly": limb_polygon(knee.lerp(ankle, 0.82), ankle, r_shin_bottom * 0.95, r_ankle, 3),
			"foot_poly": foot_poly, "foot_center": foot_center, "foot_anchor": foot_anchor,
			"foot_style": foot_style, "knee_style": knee_style,
			"thigh_control": thigh_control, "shin_control": shin_control,
			"thigh_style": thigh_style, "shin_style": shin_style,
		}
	# 绘制顺序：正面/背面与侧视都按 L→R（侧视远侧 L 先、近侧 R 后）
	out["order"] = ["L", "R"]
	return out


static func _side_foot_poly(info: Dictionary, chain: Dictionary) -> PackedVector2Array:
	## 侧视脚：沿脚跟→脚尖轴生成鞋/脚轮廓，随踝关节俯仰角（pose.ankle）旋转。
	var ankle: Vector2 = chain["ankle"]
	var toe: Vector2 = chain["toe"]
	var heel: Vector2 = chain["heel"]
	var fh: float = float(info["foot_h"])
	var L_f: float = float(info["L_foot"])
	var r_ank: float = float(info["R_ankle"])
	var fwd := toe - heel
	if fwd.length() < 0.001:
		fwd = Vector2(1.0, 0.0)
	fwd = fwd.normalized()
	# y 向上坐标系：forward=(1,0) 时 up=(0,1)
	var up := Vector2(-fwd.y, fwd.x)
	if up.y < 0.0:
		up = -up
	var pts := PackedVector2Array([
		heel - up * (fh * 0.12),
		heel - fwd * (0.4 * float(info["kw"])) + up * (fh * 0.42),
		ankle - fwd * (r_ank * 0.72) + up * (fh * 0.12),
		ankle - fwd * (r_ank * 0.45) + up * (fh * 0.48),
		ankle + fwd * (L_f * 0.20) + up * (fh * 0.48),
		toe - fwd * (L_f * 0.16) + up * (fh * 0.32),
		toe + fwd * (L_f * 0.06) - up * (fh * 0.10),
		toe - fwd * (L_f * 0.20) - up * (fh * 0.20),
		heel.lerp(toe, 0.42) - up * (fh * 0.22),
		heel.lerp(toe, 0.10) - up * (fh * 0.20),
	])
	return pts


static func bbox_of_legs(legs_result: Dictionary, view: String) -> Array:
	## 返回腿部件在局部坐标的 [min_x, max_x, min_y, max_y]
	var min_x := 0.0
	var max_x := 0.0
	var min_y := 0.0
	var max_y := 0.0
	var first := true
	for tag in ["L", "R"]:
		var leg: Dictionary = legs_result["legs"][tag]
		var pts: Array = []
		pts.append_array(Array(leg["thigh_poly"]))
		pts.append_array(Array(leg["shin_poly"]))
		pts.append_array(Array(leg["foot_poly"]))
		for p in pts:
			var v: Vector2 = p
			if first:
				min_x = v.x; max_x = v.x; min_y = v.y; max_y = v.y; first = false
			else:
				min_x = minf(min_x, v.x); max_x = maxf(max_x, v.x)
				min_y = minf(min_y, v.y); max_y = maxf(max_y, v.y)
	return [min_x, max_x, min_y, max_y]