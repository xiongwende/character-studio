extends RefCounted
## 随机人物工坊 R1 · 身形骨架公式 F1–F4 / F12 / F15（静态站立）
## 坐标：1× 单格 192×288；锚点像素 (96,270)；局部坐标 x 向右、y 向上。
## 标准成人 H0 = 214，头高 44，头宽 34，颈长 7。所有输出仅由 params 决定，不依赖随机数。

const H0 := 214.0
const BASE_HEAD_H := 44.0
const BASE_HEAD_W := 34.0
const BASE_NECK_LEN := 7.0

const CORE_JOINT_NAMES: Array = [
	"root", "pelvis", "spine", "chest", "neck", "head", "head_top",
	"shoulder_L", "shoulder_R", "elbow_L", "elbow_R", "wrist_L", "wrist_R",
	"hip_L", "hip_R", "knee_L", "knee_R", "ankle_L", "ankle_R", "shadow_anchor_mid",
]


static func pget(params: Dictionary, id: String, fallback: float = 0.0) -> float:
	return float(params.get(id, fallback))


static func compute(params: Dictionary) -> Dictionary:
	var height := pget(params, "height", 1.0)
	var hunch := pget(params, "hunch", 0.0)
	var head_scale := pget(params, "head_scale", 1.0)
	var face_length := pget(params, "face_length", 1.0)
	var head_width := pget(params, "head_width", 1.0)
	var chin_len := pget(params, "chin_length", 0.0)
	var neck_length := pget(params, "neck_length", 1.0)
	var neck_width := pget(params, "neck_width", 1.0)
	var shoulder_width := pget(params, "shoulder_width", 1.0)
	var shoulder_slope := pget(params, "shoulder_slope", 1.0)
	var chest_width := pget(params, "chest_width", 1.0)
	var waist_width := pget(params, "waist_width", 1.0)
	var hip_width := pget(params, "hip_width", 1.0)
	var leg_length := pget(params, "leg_length", 1.0)
	var shin_share := pget(params, "shin_share", 0.48)
	var arm_length := pget(params, "arm_length", 1.0)
	var arm_width := pget(params, "arm_width", 1.0)
	var leg_width := pget(params, "leg_width", 1.0)
	var hand_size := pget(params, "hand_size", 1.0)
	var foot_size := pget(params, "foot_size", 1.0)
	var stance := pget(params, "stance", 1.0)
	var belly := pget(params, "belly", 0.0)

	var h := H0 * height
	var kw := sqrt(maxf(0.01, height))

	# F1 纵向地标
	var y_top := h - 2.0 * hunch
	var head_h := BASE_HEAD_H * head_scale * face_length + chin_len
	var y_chin := y_top - head_h
	var neck_len := BASE_NECK_LEN * neck_length * kw
	var y_shoulder_base := y_chin - neck_len
	var y_hip := 0.47 * h * leg_length
	var foot_h := 7.0 * foot_size * kw
	var y_ankle := foot_h
	var leg_span := maxf(1.0, y_hip - y_ankle)
	var torso_span := maxf(1.0, y_shoulder_base - y_hip)
	var y_crotch := y_hip - 4.5 * kw
	var y_waist := y_hip + 0.28 * torso_span
	var y_belly := y_hip + 0.42 * torso_span
	var y_chest := y_hip + 0.68 * torso_span
	var y_shoulder_joint := y_shoulder_base - 4.0 * shoulder_slope * kw
	var y_knee := y_ankle + leg_span * shin_share

	# F2 横向半宽
	var R_head := 17.0 * head_width * kw
	var R_neck := 5.5 * neck_width * kw
	var x_shoulder := 21.0 * shoulder_width * kw
	var R_shoulder := x_shoulder
	var R_chest := 18.5 * chest_width * kw
	var R_waist := 16.0 * waist_width * kw
	var R_hip := 19.5 * hip_width * kw
	var x_hip_joint := 0.42 * R_hip
	var x_ankle_rest := 7.0 * stance * kw
	var x_knee := lerpf(x_hip_joint, x_ankle_rest, 1.0 - shin_share)

	# 四肢分段（F4 / F3）
	var L_ua := 0.17 * h * arm_length
	var L_fa := 0.20 * h * arm_length
	var L_hand := 4.2 * hand_size * kw
	var R_upper_arm := 5.0 * arm_width * kw
	var R_elbow := 4.2 * arm_width * kw
	var R_forearm := 4.4 * arm_width * kw
	var R_wrist := 3.2 * arm_width * kw
	var R_hand := 4.4 * hand_size * kw
	var R_thigh := 7.2 * leg_width * kw
	var R_knee := 5.4 * leg_width * kw
	var R_calf := 5.8 * leg_width * kw
	var R_ankle := 3.6 * leg_width * kw
	var L_foot := 11.0 * foot_size * kw
	var W_foot := 6.5 * foot_size * kw

	# F3 躯干轮廓关键点（从肩颈往下）
	var profile_keys: Array = [
		[y_shoulder_base + 1.5 * kw, R_neck * 1.28],
		[y_shoulder_joint, R_shoulder],
		[y_chest, R_chest],
		[y_waist, R_waist],
		[y_hip, R_hip],
		[y_crotch, R_hip * 0.86],
	]
	var info := {
		"params": params.duplicate(true),
		"h": h, "kw": kw, "height": height, "hunch": hunch, "belly": belly,
		"head_scale": head_scale, "face_length": face_length, "head_width": head_width, "chin_len": chin_len,
		"y_top": y_top, "head_h": head_h, "head_w": 2.0 * R_head, "R_head": R_head,
		"y_chin": y_chin, "neck_len": neck_len, "y_shoulder_base": y_shoulder_base,
		"y_shoulder_joint": y_shoulder_joint, "y_chest": y_chest, "y_waist": y_waist,
		"y_belly": y_belly, "y_hip": y_hip, "y_crotch": y_crotch,
		"foot_h": foot_h, "y_ankle": y_ankle, "leg_span": leg_span, "y_knee": y_knee,
		"torso_span": torso_span,
		"R_neck": R_neck, "x_shoulder": x_shoulder, "R_shoulder": R_shoulder,
		"R_chest": R_chest, "R_waist": R_waist, "R_hip": R_hip,
		"x_hip_joint": x_hip_joint, "x_ankle_rest": x_ankle_rest, "x_knee": x_knee,
		"L_ua": L_ua, "L_fa": L_fa, "L_hand": L_hand,
		"R_upper_arm": R_upper_arm, "R_elbow": R_elbow, "R_forearm": R_forearm,
		"R_wrist": R_wrist, "R_hand": R_hand, "R_thigh": R_thigh, "R_knee": R_knee,
		"R_calf": R_calf, "R_ankle": R_ankle, "L_foot": L_foot, "W_foot": W_foot,
		"profile_keys": profile_keys,
		"side_lean": hunch * 6.0 * kw,
		"head_forward": hunch * 4.5 * kw,
	}
	info["profile_keys_sorted"] = _keys_ascending(profile_keys)
	info["max_half_width"] = _compute_max_half(info)
	info["skeleton"] = build_skeleton(info)
	return info


static func _keys_ascending(keys: Array) -> Array:
	var arr: Array = []
	for k in keys:
		arr.append([float(k[0]), float(k[1])])
	arr.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	return arr


static func belly_bump(info: Dictionary, y: float) -> float:
	var belly := float(info.get("belly", 0.0))
	if belly <= 0.0001:
		return 0.0
	var span: float = maxf(1.0, float(info.get("torso_span", 1.0)))
	var y_b: float = float(info.get("y_belly", 0.0))
	var d: float = (y - y_b) / (0.24 * span)
	return belly * 6.5 * float(info.get("kw", 1.0)) * exp(-d * d)


static func torso_half_at(info: Dictionary, y: float) -> float:
	var keys: Array = info.get("profile_keys_sorted", [])
	if keys.is_empty():
		return 10.0
	var y0: float = float(keys[0][0])
	var y1: float = float(keys[keys.size() - 1][0])
	var half: float
	if y <= y0:
		half = float(keys[0][1])
	elif y >= y1:
		half = float(keys[keys.size() - 1][1])
	else:
		half = float(keys[keys.size() - 1][1])
		for i in range(keys.size() - 1):
			var a: Array = keys[i]
			var b: Array = keys[i + 1]
			if y >= float(a[0]) and y <= float(b[0]):
				var t: float = (y - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
				half = lerpf(float(a[1]), float(b[1]), t)
				break
	# 肚子鼓包：只在躯干段内生效；即使驼背也保留
	if y <= float(info.get("y_shoulder_base", 1e9)) and y >= float(info.get("y_crotch", -1e9)):
		half += belly_bump(info, y)
	return maxf(0.5, half)


static func _compute_max_half(info: Dictionary) -> float:
	var m := 0.0
	var samples := 24
	for i in range(samples + 1):
		var y: float = lerpf(float(info["y_crotch"]), float(info["y_shoulder_base"]), float(i) / float(samples))
		m = maxf(m, torso_half_at(info, y))
	return m


static func arm_chain(info: Dictionary, side: int, view: String) -> Dictionary:
	var s := 1.0 if side >= 0 else -1.0
	var kw: float = float(info["kw"])
	var is_side := view == "left" or view == "right"
	var shoulder := Vector2(s * float(info["x_shoulder"]), float(info["y_shoulder_joint"]))
	var up_angle_deg: float
	var fore_angle_deg: float
	if is_side:
		# 侧视统一面向 +x（left 方向最终镜像输出）。side=-1 为远侧手臂、+1 为近侧。
		var lean: float = float(info.get("side_lean", 0.0)) * 0.8
		shoulder = Vector2(s * 1.6 * kw + lean, float(info["y_shoulder_joint"]))
		up_angle_deg = -3.0
		fore_angle_deg = 7.0
	else:
		# 正面/背面：上臂外展 8°，前臂外展 4°（沿肩→肘→腕逐步外张）
		up_angle_deg = s * 8.0
		fore_angle_deg = s * 4.0
	var up_rad := deg_to_rad(up_angle_deg)
	var fore_rad := deg_to_rad(fore_angle_deg)
	var L_ua: float = float(info["L_ua"])
	var L_fa: float = float(info["L_fa"])
	var L_hand: float = float(info["L_hand"])
	# 角度相对“竖直向下”，sin 给 x 分量，-cos 给 y 分量
	var elbow := shoulder + Vector2(sin(up_rad), -cos(up_rad)) * L_ua
	var wrist := elbow + Vector2(sin(fore_rad), -cos(fore_rad)) * L_fa
	var fore_dir := Vector2(sin(fore_rad), -cos(fore_rad))
	var hand_tip := wrist + fore_dir * L_hand
	var hand_center := wrist + fore_dir * (L_hand * 0.55)
	return {
		"side": side, "view": view, "is_side": is_side,
		"shoulder": shoulder, "elbow": elbow, "wrist": wrist,
		"hand_center": hand_center, "hand_tip": hand_tip,
		"upper_dir": Vector2(sin(up_rad), -cos(up_rad)), "fore_dir": fore_dir,
		"up_angle_deg": up_angle_deg, "fore_angle_deg": fore_angle_deg,
		"L_upper": L_ua, "L_fore": L_fa, "L_hand": L_hand,
		"R_upper": float(info["R_upper_arm"]), "R_elbow": float(info["R_elbow"]),
		"R_fore": float(info["R_forearm"]), "R_wrist": float(info["R_wrist"]),
		"R_hand": float(info["R_hand"]),
	}


static func leg_chain(info: Dictionary, side: int, view: String) -> Dictionary:
	var s := 1.0 if side >= 0 else -1.0
	var kw: float = float(info["kw"])
	var is_side := view == "left" or view == "right"
	var y_hip: float = float(info["y_hip"])
	var y_knee: float = float(info["y_knee"])
	var y_ankle: float = float(info["y_ankle"])
	var hip := Vector2(s * float(info["x_hip_joint"]), y_hip)
	var knee := Vector2(s * float(info["x_knee"]), y_knee)
	var ankle := Vector2(s * float(info["x_ankle_rest"]), y_ankle)
	var toe := Vector2(ankle.x + s * 0.8 * kw, float(info["foot_h"]) * 0.35)
	var heel := Vector2(ankle.x - s * 0.6 * kw, 0.2 * float(info["foot_h"]))
	if is_side:
		# 侧视：双脚前后略微错开，远侧稍后、近侧稍前，避免完全重叠
		var ax := s * 2.0 * kw
		var lean: float = float(info.get("side_lean", 0.0)) * 0.15
		hip = Vector2(ax, y_hip)
		knee = Vector2(ax + lean, y_knee)
		ankle = Vector2(ax + lean, y_ankle)
		toe = Vector2(ankle.x + float(info["L_foot"]) * 0.72, 0.28 * float(info["foot_h"]))
		heel = Vector2(ankle.x - float(info["L_foot"]) * 0.26, 0.28 * float(info["foot_h"]))
	return {
		"side": side, "view": view, "is_side": is_side,
		"hip": hip, "knee": knee, "ankle": ankle, "toe": toe, "heel": heel,
		"R_thigh": float(info["R_thigh"]), "R_knee": float(info["R_knee"]),
		"R_calf": float(info["R_calf"]), "R_ankle": float(info["R_ankle"]),
		"L_foot": float(info["L_foot"]), "W_foot": float(info["W_foot"]),
	}


static func build_skeleton(info: Dictionary) -> Dictionary:
	var y_hip: float = float(info["y_hip"])
	var y_chin: float = float(info["y_chin"])
	var y_top: float = float(info["y_top"])
	var torso_span: float = float(info["torso_span"])
	var joints := {}
	joints["root"] = Vector2.ZERO
	joints["pelvis"] = Vector2(0.0, y_hip)
	joints["spine"] = Vector2(0.0, y_hip + 0.35 * torso_span)
	joints["chest"] = Vector2(0.0, y_hip + 0.68 * torso_span)
	joints["neck"] = Vector2(0.0, float(info["y_shoulder_base"]))
	joints["head"] = Vector2(0.0, y_chin + 0.45 * float(info["head_h"]))
	joints["head_top"] = Vector2(0.0, y_top)
	for side in [-1, 1]:
		var tag := "L" if side < 0 else "R"
		var a := arm_chain(info, side, "down")
		joints["shoulder_" + tag] = a["shoulder"]
		joints["elbow_" + tag] = a["elbow"]
		joints["wrist_" + tag] = a["wrist"]
		var l := leg_chain(info, side, "down")
		joints["hip_" + tag] = l["hip"]
		joints["knee_" + tag] = l["knee"]
		joints["ankle_" + tag] = l["ankle"]
		joints["toe_" + tag] = l["toe"]
	joints["shadow_anchor_mid"] = Vector2(0.0, 0.0)
	var core := {}
	for name in CORE_JOINT_NAMES:
		if joints.has(name):
			core[name] = joints[name]
	var secondary := {}
	for name in joints.keys():
		if not core.has(name):
			secondary[name] = joints[name]
	return {
		"joints": joints, "core": core, "secondary": secondary,
		"core_names": CORE_JOINT_NAMES.duplicate(),
		"all_names": joints.keys(),
	}


static func shadow_anchors(info: Dictionary, view: String = "down") -> Dictionary:
	var is_side := view == "left" or view == "right"
	var lx: float
	var rx: float
	var y := 0.0
	if is_side:
		lx = -4.0 * float(info["kw"])
		rx = 2.0 * float(info["R_hip"]) * 0.72
	else:
		lx = -float(info["x_ankle_rest"]) - 0.5 * float(info["W_foot"])
		rx = float(info["x_ankle_rest"]) + 0.5 * float(info["W_foot"])
	return {
		"left": Vector2(lx, y), "right": Vector2(rx, y),
		"mid": Vector2((lx + rx) * 0.5, y),
		"width": rx - lx,
		"suggested_shadow_h": 4.5 * float(info["kw"]),
	}


static func rough_bbox(info: Dictionary) -> Rect2:
	## 公式级粗略包围盒（局部坐标 x 右、y 上；含手臂外展与躯干/头）
	var half_w: float = maxf(float(info["max_half_width"]), float(info["x_shoulder"]) + float(info["R_upper_arm"]) + 2.0)
	var side_top := float(info["y_top"]) + 6.0 + 0.35 * float(info["head_h"])
	var left := -half_w - 3.0
	var right := half_w + 3.0
	return Rect2(left, 0.0, right - left, maxf(1.0, side_top))


static func silhouette_points(info: Dictionary) -> Array:
	## 返回用于交叉/包围盒/自交检测的简化多边形集合（局部坐标）
	var polys: Array = []
	var torso: Array = []
	torso.append(Vector2(float(info["R_neck"]) * 1.1, float(info["y_shoulder_base"])))
	torso.append(Vector2(float(info["x_shoulder"]) * 0.82, float(info["y_shoulder_joint"]) + 1.4 * float(info["kw"])))
	torso.append(Vector2(float(info["x_shoulder"]), float(info["y_shoulder_joint"])))
	torso.append(Vector2(torso_half_at(info, float(info["y_chest"])), float(info["y_chest"])))
	torso.append(Vector2(torso_half_at(info, float(info["y_waist"])), float(info["y_waist"])))
	torso.append(Vector2(torso_half_at(info, float(info["y_hip"])), float(info["y_hip"])))
	torso.append(Vector2(float(info["R_hip"]) * 0.86, float(info["y_crotch"])))
	var neg: Array = []
	for i in range(torso.size() - 1, -1, -1):
		var p: Vector2 = torso[i]
		neg.append(Vector2(-p.x, p.y))
	polys.append(torso + neg)
	for side in [-1, 1]:
		var a := arm_chain(info, side, "down")
		polys.append(PackedVector2Array([a["shoulder"], a["elbow"], a["wrist"], a["hand_tip"]]))
		var l := leg_chain(info, side, "down")
		polys.append(PackedVector2Array([l["hip"], l["knee"], l["ankle"], l["toe"]]))
	return polys