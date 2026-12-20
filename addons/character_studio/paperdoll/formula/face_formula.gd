extends RefCounted
## 随机人物工坊 R2 · 脸型与五官公式 F7–F9（多母版混合轮廓）
## R2 起正面脸型不再用固定 16 点比例公式：先由 FaceShapes 把额/颧/颌/颏/脸长/头宽映射到 6 套脸型母版
## （圆/鹅蛋/方/长/心形/菱形）做加权混合，再取 15 个 v 采样点乘参数微调窗，镜像成 28 点闭合控制点；
## 侧面轮廓同样受脸型深度、鼻型（点鼻/线鼻）与下颌参数影响；front_control 仍保留 16 个兼容语义点。

const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const FaceShapes := preload("res://addons/character_studio/paperdoll/formula/face_shapes.gd")


static func pget(params: Dictionary, id: String, fallback: float = 0.0) -> float:
	return float(params.get(id, fallback))


static func catmull_rom_closed(points: Array, per_seg: int = 5) -> PackedVector2Array:
	var out: Array = []
	var n := points.size()
	if n < 3:
		return PackedVector2Array(points)
	for i in range(n):
		var p0: Vector2 = points[(i - 1 + n) % n]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[(i + 1) % n]
		var p3: Vector2 = points[(i + 2) % n]
		for j in range(per_seg):
			var t := float(j) / float(per_seg)
			var t2 := t * t
			var t3 := t2 * t
			var q := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			out.append(q)
	return PackedVector2Array(out)


static func compute(params: Dictionary, info: Dictionary, slots: Dictionary = {}) -> Dictionary:
	if slots.size() > 0:
		info["__slots"] = slots
	var H: float = float(info["head_h"])
	var R: float = float(info["R_head"])
	var W: float = 2.0 * R
	var kw: float = float(info["kw"])
	var y_top: float = float(info["y_top"])
	var fw := pget(params, "forehead_width", 1.0)
	var cw := pget(params, "cheek_width", 1.0)
	var jw := pget(params, "jaw_width", 1.0)
	var chw := pget(params, "chin_width", 1.0)
	var asym := pget(params, "asymmetry", 0.004)

	var archetype := String(info.get("archetype", ""))
	# F7：脸型 = 6 套母版混合（圆/鹅蛋/方/长/心形/菱形）+ 参数微调窗
	# 左右用极小 asymmetry 做手绘微差，但不破坏对称骨架。
	var r_asym := 1.0 + 0.12 * asym
	var l_asym := 1.0 - 0.12 * asym
	var shape_weights := FaceShapes.weights(params, archetype)
	var face_shape := FaceShapes.dominant_shape(params, archetype)
	var half_profile := FaceShapes.build_front_profile(params, archetype)

	# 兼容字段 front_control：仍输出 16 个 [u,v] 语义控制点（给旧测试/检查器读），数值来自混合轮廓
	var compat_vs := [0.0, 0.075, 0.19, 0.40, 0.54, 0.70, 0.84, 0.955, 1.0]
	var controls_u_v: Array = []
	for ci in range(compat_vs.size()):
		var vv: float = float(compat_vs[ci])
		var uu: float = FaceShapes.half_width_at_v(params, archetype, vv)
		controls_u_v.append(Vector2(uu * r_asym, vv))
	for ci2 in range(compat_vs.size() - 2, 0, -1):
		var vv2: float = float(compat_vs[ci2])
		var uu2: float = -FaceShapes.half_width_at_v(params, archetype, vv2) * l_asym
		controls_u_v.append(Vector2(uu2, vv2))

	# 真正用于绘制的轮廓：15 个曲线采样点镜像成 28 点闭合控制点，再 Catmull-Rom 平滑
	var front_ctrl_pts: Array = []
	front_ctrl_pts.append(Vector2(0.0, y_top))
	for pi in range(1, half_profile.size() - 1):
		var uv0: Array = half_profile[pi]
		front_ctrl_pts.append(Vector2(float(uv0[1]) * R * r_asym, y_top - float(uv0[0]) * H))
	front_ctrl_pts.append(Vector2(0.0, y_top - H))
	for pi2 in range(half_profile.size() - 2, 0, -1):
		var uv1: Array = half_profile[pi2]
		front_ctrl_pts.append(Vector2(-float(uv1[1]) * R * l_asym, y_top - float(uv1[0]) * H))
	var front_contour := catmull_rom_closed(front_ctrl_pts, 4)

	# 侧面轮廓（统一面向 +x；left 方向最终镜像）：脸型深度 + 鼻型/下颌/额宽分别控制
	var nose_w := pget(params, "nose_width", 1.0)
	var nose_l := pget(params, "nose_length", 1.0)
	var nose_style_s := _get_part_style(info, "nose", "line")
	var depth_f := FaceShapes.half_width_at_v(params, archetype, 0.14) / maxf(0.1, FaceShapes.half_width_at_v(params, archetype, 0.42))
	var depth_j := FaceShapes.half_width_at_v(params, archetype, 0.84) / maxf(0.1, FaceShapes.half_width_at_v(params, archetype, 0.42))
	var nose_tip_u := 0.84 + 0.14 * (nose_w - 1.0) + 0.07 * (nose_l - 1.0)
	var nose_bridge_u := 0.86 + 0.02 * (nose_w - 1.0)
	var nose_tip_v := 0.595 + 0.03 * (nose_l - 1.0)
	var under_nose_u := 0.86
	if nose_style_s == "dot":
		# 点鼻（小翘鼻）：鼻梁更平、鼻尖更短更圆
		nose_tip_u = 0.91 + 0.12 * (nose_w - 1.0)
		nose_bridge_u = 0.855
		nose_tip_v = 0.585 + 0.02 * (nose_l - 1.0)
		under_nose_u = 0.875
	elif nose_style_s == "line":
		# 线鼻：鼻梁挺拔，鼻尖略长
		nose_bridge_u = 0.885
		nose_tip_u = 0.90 + 0.16 * (nose_w - 1.0) + 0.08 * (nose_l - 1.0)
		under_nose_u = 0.875
	var brow_wide := face_shape in ["square", "heart", "round"]
	var brow_front_u := lerpf(0.86, 0.86 * maxf(0.82, minf(1.18, fw)), 0.50 if brow_wide else 0.15)
	var cheek_front_u := lerpf(0.92, 0.92 * maxf(0.82, minf(1.16, cw)), 0.55)
	var chin_front_u := 0.62 + 0.18 * depth_j + 0.12 * (chw - 1.0)
	var jaw_back_u := 0.34 * jw * (0.9 + 0.1 * depth_j)
	var side_u_v: Array = [
		Vector2(0.0, 0.0),
		Vector2(0.60 * fw + 0.04 * depth_f, 0.07),
		Vector2(brow_front_u, 0.18),
		Vector2(maxf(0.80, brow_front_u + 0.01), 0.30),
		Vector2(cheek_front_u * 0.95 + 0.03, 0.42),
		Vector2(nose_bridge_u, 0.50),
		Vector2(nose_tip_u, nose_tip_v),
		Vector2(under_nose_u, nose_tip_v + 0.035),
		Vector2(0.84 + 0.02 * pget(params, "mouth_width", 1.0), 0.74),
		Vector2(0.80 + 0.02 * (pget(params, "lip_thick", 1.0) - 1.0), 0.79),
		Vector2(maxf(0.5, chin_front_u), 0.885),
		Vector2(maxf(0.36, 0.52 * chw + 0.05 * depth_j), 1.0),
		Vector2(0.06, 0.945),
		Vector2(-jaw_back_u, 0.82),
		Vector2(-0.82 * cw * (0.92 + 0.08 * depth_j), 0.64),
		Vector2(-0.98 * cw, 0.42),
		Vector2(-0.84 * fw, 0.20),
		Vector2(-0.52 * fw, 0.06),
	]
	var side_ctrl_pts: Array = []
	for uv in side_u_v:
		side_ctrl_pts.append(Vector2(uv.x * R, y_top - uv.y * H))
	var side_contour := catmull_rom_closed(side_ctrl_pts, 4)

	# F8 五官位置与尺寸
	var v_eye := clampf(0.47 - pget(params, "eye_height", 0.0), 0.28, 0.62)
	var eye_y := y_top - v_eye * H
	var eye_size := pget(params, "eye_size", 1.0)
	var eye_spacing := pget(params, "eye_spacing", 0.42)
	var eye_tilt := pget(params, "eye_tilt", 0.0)
	var eye_open := pget(params, "eye_open", 0.95)
	# 注：slots 由调用方写入 info["__slots"]；若缺失用默认杏眼
	var eye_w_scale := 1.04
	var eye_h_scale := 0.92
	var eye_outer_drop := 0.0
	var eye_style := "almond"
	var epartial := _get_part_info(info, "eyes")
	if not epartial.is_empty():
		eye_style = String(epartial.get("style", "almond"))
		var attrs: Dictionary = epartial.get("attrs", {})
		eye_w_scale = float(attrs.get("w_scale", 1.0))
		eye_h_scale = float(attrs.get("h_scale", 1.0))
		eye_outer_drop = float(attrs.get("outer_drop", 0.0))
	# R2：眼型样式再拉开一档，避免四种眼型只差一点高宽
	match eye_style:
		"round":
			eye_w_scale *= 1.02
			eye_h_scale *= 1.10
		"narrow":
			eye_w_scale *= 1.02
			eye_h_scale *= 0.85
		"droopy":
			eye_w_scale *= 1.00
			eye_h_scale *= 1.00
			eye_outer_drop = maxf(eye_outer_drop, 0.38)
		_:
			pass
	var eye_w := 7.5 * eye_size * eye_w_scale * kw
	var eye_h := maxf(0.9, 0.62 * eye_w * eye_h_scale * clampf(eye_open, 0.15, 1.1))
	if eye_open < 0.25:
		eye_h = maxf(0.69, eye_h * 0.55)
	var eyes := {}
	for side in [-1, 1]:
		var tag := "L" if side < 0 else "R"
		var cx := float(side) * eye_spacing * R
		var cy := eye_y
		var tilt_rad := deg_to_rad(eye_tilt) * float(side)
		if eye_outer_drop > 0.0:
			# 垂眼角：外眼角略低、眼裂外端向下偏
			tilt_rad -= deg_to_rad(7.0 * eye_outer_drop) * float(side)
		var corners := _eye_corners(Vector2(cx, cy), eye_w, eye_h, tilt_rad)
		var iris_r := maxf(1.0, eye_h * 0.46)
		var iris_center := Vector2(cx, cy) + Vector2(0.0, -0.1 * eye_h)
		var pupil_c := iris_center + Vector2(0.0, -0.15 * iris_r)
		var hl := pupil_c + Vector2(-0.35 * iris_r, 0.38 * iris_r)
		eyes[tag] = {
			"side": side, "center": Vector2(cx, cy), "w": eye_w, "h": eye_h, "tilt_rad": tilt_rad,
			"inner": corners[0], "outer": corners[1], "top": corners[2], "bottom": corners[3],
			"iris_center": iris_center, "iris_r": iris_r, "pupil_center": pupil_c, "pupil_r": maxf(0.6, iris_r * 0.48),
			"highlight": hl, "highlight_r": maxf(0.45, iris_r * 0.26),
			"style": eye_style, "open": clampf(eye_open, 0.0, 1.05), "outer_drop": eye_outer_drop,
		}

	# 眉毛
	var brow_part := _get_part_info(info, "brows")
	var brow_arch_scale := 1.0
	var brow_thick_scale := 1.0
	if not brow_part.is_empty():
		var ba: Dictionary = brow_part.get("attrs", {})
		brow_arch_scale = float(ba.get("arch_scale", 1.0))
		brow_thick_scale = float(ba.get("thick_scale", 1.0))
	var brow_thick := maxf(1.25, pget(params, "brow_thick", 0.026) * W * brow_thick_scale)
	var brow_gap_px := 8.4 * float(info.get("head_scale", 1.0)) * kw + pget(params, "brow_height", 0.0) * H
	var brow_y := eye_y + brow_gap_px
	var brow_tilt := pget(params, "brow_tilt", 0.0)
	var brow_arch_px := pget(params, "brow_arch", 0.015) * W * brow_arch_scale
	var brows := {}
	for side in [-1, 1]:
		var tag2 := "L" if side < 0 else "R"
		var bx := float(side) * eye_spacing * R
		var half_l := eye_w * 0.62
		var center := Vector2(bx, brow_y)
		var ang := deg_to_rad(brow_tilt) * float(side)
		# 眉峰位于中外 1/3 处
		var inner := center + Vector2(-half_l * float(side), 0.0).rotated(ang)
		var outer := center + Vector2(half_l * float(side), 0.0).rotated(ang)
		var mid_local := Vector2(half_l * 0.30 * float(side), brow_arch_px)
		var mid := center + mid_local.rotated(ang)
		brows[tag2] = {
			"center": center, "inner": inner, "mid": mid, "outer": outer,
			"thickness": brow_thick, "points": PackedVector2Array([inner, mid, outer]),
		}

	# 鼻子
	var v_nose_tip := 0.60 + 0.025 * pget(params, "nose_length", 1.0)
	var nose_tip_y := y_top - v_nose_tip * H
	var nose_y_shift := pget(params, "nose_length", 1.0)
	var nose := {
		"bridge": Vector2(0.0, eye_y - 0.035 * H),
		"tip": Vector2(0.0, nose_tip_y),
		"width": 2.6 * pget(params, "nose_width", 1.0) * kw,
		"base_y": y_top - (v_nose_tip + 0.055) * H,
		"style": _get_part_style(info, "nose", "line"),
		"side_tip": Vector2((0.82 + 0.22 * pget(params, "nose_width", 1.0)) * R, nose_tip_y),
	}

	# 嘴巴
	var mouth_part := _get_part_info(info, "mouth")
	var mouth_w_scale := 1.0
	var mouth_bias := 0.0
	var mouth_style := "neutral"
	if not mouth_part.is_empty():
		mouth_style = String(mouth_part.get("style", "neutral"))
		var ma: Dictionary = mouth_part.get("attrs", {})
		mouth_w_scale = float(ma.get("width_scale", 1.0))
		mouth_bias = float(ma.get("corner_bias", 0.0))
	var mouth_w := 12.0 * pget(params, "mouth_width", 1.0) * 0.95 * kw * mouth_w_scale
	var v_mouth := 0.78 + pget(params, "mouth_height", 0.0)
	var mouth_y := y_top - v_mouth * H
	var corner_lift := (pget(params, "mouth_corner", 0.0) + mouth_bias * 1.2) * W * 2.2
	var mouth_open_h := pget(params, "mouth_open", 0.0) * 8.0 * kw
	var lip_w := maxf(1.15, 1.15 * pget(params, "lip_thick", 1.0) * kw)
	var mouth := {
		"center": Vector2(0.0, mouth_y), "width": mouth_w, "corner_lift": corner_lift,
		"left": Vector2(-mouth_w * 0.5, mouth_y + corner_lift),
		"right": Vector2(mouth_w * 0.5, mouth_y + corner_lift),
		"open_h": mouth_open_h, "lip_w": lip_w, "style": mouth_style,
		"side_left": Vector2(0.46 * R, mouth_y + corner_lift * 0.8),
		"side_right": Vector2(0.82 * R, mouth_y + corner_lift * 0.4),
	}

	# 耳朵
	var ear_size := pget(params, "ear_size", 1.0)
	var ear_y := eye_y - 0.055 * H + pget(params, "ear_height", 0.0) * H
	var ear_rx := 3.1 * ear_size * kw
	var ear_ry := 5.2 * ear_size * kw
	var ears := {
		"L": {"center": Vector2(-R * 0.97, ear_y), "rx": ear_rx, "ry": ear_ry},
		"R": {"center": Vector2(R * 0.97, ear_y), "rx": ear_rx, "ry": ear_ry},
		"side": {"center": Vector2(-0.20 * R, ear_y + 0.005 * H), "rx": ear_rx * 0.82, "ry": ear_ry},
	}

	# F9 头发/帽子锚点
	var hair_vol := pget(params, "hair_volume", 1.0)
	var hat_w := pget(params, "hat_width", 1.0)
	var hat_h_param := pget(params, "hat_height", 1.0)
	var hair_style := _get_part_style(info, "hair", "low_bun")
	var hat_style := _get_part_style(info, "hat", "none")
	var hair_cap_h := 3.1 * kw * hair_vol
	var bun_top_extra := 0.0
	if hair_style == "high_bun" or hair_style == "scholar_bun":
		bun_top_extra = 0.13 * H
	elif hair_style == "short_tied" and String(info.get("archetype", "")) == "child":
		bun_top_extra = 0.07 * H
	var hat_base_y := y_top - 0.115 * H
	var hat_brim_half := R * 1.38 * hat_w
	var hat_desired_h := 0.35 * H * hat_h_param if hat_style in ["douli", "straw", "scholar_scarf"] else (0.16 * H if hat_style == "headwrap" else 0.0)
	var top_before_hat := y_top + maxf(hair_cap_h, bun_top_extra if hat_style == "none" else 0.0)
	var hat_crown_h := hat_desired_h
	if hat_style in ["douli", "straw", "scholar_scarf"]:
		hat_crown_h = clampf(minf(hat_desired_h, 254.5 - top_before_hat), 3.0, 60.0)
	var hair_anchors := {
		"style": hair_style, "volume": hair_vol, "cap_h": hair_cap_h,
		"hairline_y": y_top - 0.155 * H, "temple_x": R * 0.94,
		"bun_low_center": Vector2(0.0, y_top - 0.30 * H),
		"bun_high_center": Vector2(0.0, y_top + 0.055 * H),
		"bun_r": 0.19 * W * 0.8,
		"long_bottom_y": maxf(float(info["y_hip"]) + 0.2 * float(info["torso_span"]), y_top - H - 0.55 * float(info["torso_span"])),
		"top_y": top_before_hat,
	}
	var hat_anchors := {
		"style": hat_style, "base_y": hat_base_y, "brim_y": hat_base_y,
		"brim_half": hat_brim_half, "crown_h": hat_crown_h,
		"crown_h_desired": hat_desired_h, "top_y": top_before_hat + hat_crown_h,
		"width": hat_w, "height": hat_h_param,
	}

	return {
		"params": params,
		"H": H, "R": R, "W": W, "kw": kw, "y_top": y_top,
		"face_shape": face_shape, "face_shape_label": FaceShapes.shape_label(face_shape),
		"face_shape_weights": shape_weights,
		"front_control": controls_u_v, "front_ctrl_pts": front_ctrl_pts, "front_contour": front_contour,
		"side_control": side_u_v, "side_ctrl_pts": side_ctrl_pts, "side_contour": side_contour,
		"eyes": eyes, "brows": brows, "nose": nose, "mouth": mouth, "ears": ears,
		"hair": hair_anchors, "hat": hat_anchors,
		"y_eye": eye_y, "eye_w": eye_w, "eye_h": eye_h, "eye_spacing_px": eye_spacing * R,
		"v_mouth": v_mouth, "mouth_y": mouth_y, "nose_tip_y": nose_tip_y,
		"eye_style": eye_style, "nose_style": nose_style_s, "mouth_style": mouth_style,
		"blush_L": Vector2(-0.56 * R, eye_y - 0.135 * H),
		"blush_R": Vector2(0.56 * R, eye_y - 0.135 * H),
		# 脸部保护区（局部坐标 x/y 半宽半高；遮挡断言/测试用，不以硬矩形裁画面）
		"face_guard_rect": Rect2(-0.70 * R, y_top - 0.86 * H, 1.40 * R, 0.68 * H),
	}


static func _get_part_info(info: Dictionary, slot: String) -> Dictionary:
	var params: Dictionary = info.get("params", {})
	var slots_var: Variant = info.get("__slots", params.get("__slots", {}))
	if not (slots_var is Dictionary):
		return {}
	var pid := String(slots_var.get(slot, ""))
	if pid == "":
		return {}
	return PartLibrary.get_part(pid)


static func _slot_part_attr_from_info(info: Dictionary, slot: String) -> Variant:
	return _get_part_info(info, slot)


static func _get_part_style(info: Dictionary, slot: String, fallback: String) -> String:
	var p := _get_part_info(info, slot)
	if p.is_empty():
		return fallback
	var st := String(p.get("style", fallback))
	return st if st != "" else fallback


static func _eye_corners(center: Vector2, w: float, h: float, tilt: float) -> Array:
	## 返回 [inner, outer, top, bottom]；默认 side 已在 tilt 中考虑
	var inner_local := Vector2(-w * 0.5, 0.0)
	var outer_local := Vector2(w * 0.5, 0.0)
	var top_local := Vector2(0.0, h * 0.5)
	var bottom_local := Vector2(0.0, -h * 0.5)
	return [
		center + inner_local.rotated(tilt),
		center + outer_local.rotated(tilt),
		center + top_local.rotated(tilt),
		center + bottom_local.rotated(tilt),
	]


static func face_half_at_v(params: Dictionary, info: Dictionary, v: float) -> float:
	## R2：按 6 套脸型母版混合后的半宽曲线求 v 处脸半宽（给交叉校验 C3/C5/C12 与遮挡检查用）
	var R: float = float(info["R_head"])
	var arch := String(info.get("archetype", ""))
	return FaceShapes.half_width_at_v(params, arch, clampf(v, 0.0, 1.0)) * R


static func head_half_width_at_y(info: Dictionary, y: float) -> float:
	## 给 C3/C9 等做保守估计
	var R: float = float(info["R_head"])
	return R


static func face_top_extent(params: Dictionary, info: Dictionary, slots: Dictionary = {}) -> float:
	## F9 顶部实际占用高度（包含发型/帽子压缩后的上边界 y）
	var fake := info.duplicate(true)
	fake["params"] = params.duplicate(true)
	var f := compute(params, fake, slots)
	var top_y: float = float(f["hat"]["top_y"])
	var hair = f["hair"]
	if f["hat"]["style"] == "none":
		top_y = maxf(float(hair["top_y"]), float(f["y_top"]) + float(hair["cap_h"]))
	return top_y