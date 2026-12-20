extends RefCounted
## 随机人物工坊 R1 · 腿部件公式 F5
## 腿部拆为 5 段 × 左右共 10 个独立槽位：thigh / knee / shin / ankle / foot。
## 段半径由 F4 体型公式 + 对应槽位部件 attrs.width_scale 决定；左右可独立换件。

const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")

const FOOT_SLOTS := ["thigh", "knee", "shin", "ankle", "foot"]


static func limb_polygon(a: Vector2, b: Vector2, ra: float, rb: float, cap_segments: int = 4) -> PackedVector2Array:
	## 生成带圆头的锥形肢体胶囊多边形，用于大腿/小腿/手臂等。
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


static func compute(info: Dictionary, slots: Dictionary, view: String) -> Dictionary:
	var out := {"view": view, "legs": {}, "order": []}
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
		var ws_knee := 1.0
		var knee_style := PartLibrary.slot_value_style(slots, "knee_" + tag)
		if knee_style == "pad":
			ws_knee = 1.08
		elif knee_style == "soft":
			ws_knee = 0.96
		var ws_shin := float(PartLibrary.slot_part_attr(slots, "shin_" + tag, "width_scale", 1.0))
		var ws_ankle := float(PartLibrary.slot_part_attr(slots, "ankle_" + tag, "width_scale", 1.0))
		var foot_style := PartLibrary.slot_value_style(slots, "foot_" + tag)
		if foot_style == "":
			foot_style = "cloth"

		var r_thigh_top: float = float(info["R_thigh"]) * ws_thigh
		var r_thigh_bottom: float = float(info["R_knee"]) * (0.94 + 0.06 * ws_thigh)
		var r_knee: float = float(info["R_knee"]) * ws_knee
		var r_shin_top: float = r_knee * 0.96
		var r_calf: float = float(info["R_calf"]) * ws_shin
		var r_shin_bottom: float = float(info["R_ankle"]) * (0.92 + 0.08 * ws_shin)
		var r_ankle: float = float(info["R_ankle"]) * ws_ankle

		var hip: Vector2 = chain["hip"]
		var knee: Vector2 = chain["knee"]
		var ankle: Vector2 = chain["ankle"]
		# 小腿中段微鼓点（肚）
		var calf_pt: Vector2 = knee.lerp(ankle, 0.38)
		var thigh_pt: Vector2 = hip.lerp(knee, 0.38)

		var thigh_poly := limb_polygon(hip, knee, r_thigh_top, r_thigh_bottom)
		var shin_poly := PackedVector2Array([
			# 上端围绕膝
			knee + Vector2(-r_shin_top, 0.0),
			knee + Vector2(0.0, r_shin_top * 0.55),
			knee + Vector2(r_shin_top, 0.0),
			calf_pt + Vector2(r_calf, 0.0),
			ankle + Vector2(r_shin_bottom, 0.0),
			ankle + Vector2(0.0, -r_shin_bottom * 0.45),
			ankle + Vector2(-r_shin_bottom, 0.0),
			calf_pt + Vector2(-r_calf, 0.0),
			knee + Vector2(-r_shin_top * 0.7, -r_shin_top * 0.35),
		])
		# 正面/背面与侧视的脚形不同
		var foot_poly: PackedVector2Array
		var foot_center: Vector2
		var foot_anchor: Vector2
		if chain["is_side"]:
			foot_poly = _side_foot_poly(info, chain)
			foot_center = Vector2(ankle.x + float(info["L_foot"]) * 0.22, float(info["foot_h"]) * 0.42)
			foot_anchor = Vector2(ankle.x + float(info["L_foot"]) * 0.16, float(info["foot_h"]) * 0.42)
		else:
			var fh: float = float(info["foot_h"])
			var wf: float = float(info["W_foot"]) * 1.08
			foot_center = Vector2(ankle.x + float(side) * 0.3 * float(info["kw"]), fh * 0.46)
			foot_poly = ellipse_poly(foot_center, wf * 0.52, fh * 0.56, 16)
			foot_anchor = Vector2(ankle.x, 0.0)
		out["legs"][tag] = {
			"side": side, "tag": tag, "chain": chain, "slot_ids": slot_ids,
			"hip": hip, "knee": knee, "ankle": ankle, "calf_pt": calf_pt, "thigh_pt": thigh_pt,
			"r_thigh_top": r_thigh_top, "r_thigh_bottom": r_thigh_bottom,
			"r_knee": r_knee, "r_shin_top": r_shin_top, "r_calf": r_calf,
			"r_shin_bottom": r_shin_bottom, "r_ankle": r_ankle,
			"thigh_poly": thigh_poly, "shin_poly": shin_poly,
			"knee_poly": ellipse_poly(knee, r_knee * 1.02, r_knee * 1.02, 14),
			"ankle_poly": limb_polygon(knee.lerp(ankle, 0.82), ankle, r_shin_bottom * 0.95, r_ankle, 3),
			"foot_poly": foot_poly, "foot_center": foot_center, "foot_anchor": foot_anchor,
			"foot_style": foot_style, "knee_style": knee_style,
		}
	# 绘制顺序：正面/背面先远侧再近侧都可，统一沿用 L→R；侧视远侧(-1/L)先、近侧(+1/R)后
	if view == "left" or view == "right":
		out["order"] = ["L", "R"]
	else:
		out["order"] = ["L", "R"]
	return out


static func _side_foot_poly(info: Dictionary, chain: Dictionary) -> PackedVector2Array:
	var ankle: Vector2 = chain["ankle"]
	var toe: Vector2 = chain["toe"]
	var heel: Vector2 = chain["heel"]
	var y_ank: float = float(info["y_ankle"])
	var fh: float = float(info["foot_h"])
	var L_f: float = float(info["L_foot"])
	var heel_x: float = ankle.x - L_f * 0.26
	var toe_x: float = toe.x
	var pts := PackedVector2Array([
		Vector2(heel_x, 0.0),
		Vector2(heel_x - 0.5, fh * 0.48),
		Vector2(ankle.x - float(info["R_ankle"]) * 0.6, y_ank),
		Vector2(ankle.x + float(info["R_ankle"]) * 0.6, y_ank + 0.4),
		Vector2(ankle.x + L_f * 0.25, y_ank * 0.86),
		Vector2(toe_x - L_f * 0.14, fh * 0.58),
		Vector2(toe_x, fh * 0.36),
		Vector2(toe_x - L_f * 0.16, 0.0),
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