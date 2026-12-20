extends RefCounted
## 随机人物工坊 R2 · 身形骨架公式 F1–F4 / F12 / F15（静态 + 动作姿态）
## 坐标：1× 单格 192×288；锚点像素 (96,270)；局部坐标 x 向右、y 向上。
## 标准成人 H0 = 214，头高 44，头宽 34，颈长 7。所有输出仅由 params + 可选 pose 决定，不依赖随机数。
## R2：compute(params, pose) 支持动作姿态（手臂肩/肘、腿胯/膝/提腿/外展/踝），并按支撑脚落地自动算 ground_dy；
## 次级骨架点由 12 个扩到 40+（锁骨、肩胛、臂中段、手掌/指尖、腿中段、脚跟/脚掌、五官锚点等）。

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


static func compute(params: Dictionary, pose: Dictionary = {}) -> Dictionary:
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
		"archetype": String(params.get("archetype", "")),
		"pose": pose.duplicate(true),
	}
	info["profile_keys_sorted"] = _keys_ascending(profile_keys)
	info["max_half_width"] = _compute_max_half(info)
	# 动作姿态：先按侧视/正视两套腿链求支撑脚落地偏移（无姿态时都为 0）
	info["ground_dy_side"] = _compute_ground_dy(info, true)
	info["ground_dy_front"] = _compute_ground_dy(info, false)
	info["ground_dy"] = info["ground_dy_front"]
	info["skeleton"] = build_skeleton(info, "down")
	return info


static func has_pose(info: Dictionary) -> bool:
	var p: Variant = info.get("pose", {})
	return p is Dictionary and not (p as Dictionary).is_empty()


static func pose_arm(info: Dictionary, side: int) -> Dictionary:
	var p: Variant = info.get("pose", {})
	if not (p is Dictionary):
		return {"shoulder": 0.0, "elbow": 0.0, "shrug": 0.0}
	var pd: Dictionary = p
	var tag := "arm_L" if side < 0 else "arm_R"
	var src: Variant = pd.get(tag, {})
	var d: Dictionary = src if src is Dictionary else {}
	return {
		"shoulder": float(d.get("shoulder", 0.0)),
		"elbow": float(d.get("elbow", 0.0)),
		"shrug": float(d.get("shrug", 0.0)),
	}


static func pose_leg(info: Dictionary, side: int) -> Dictionary:
	var p: Variant = info.get("pose", {})
	if not (p is Dictionary):
		return {"hip": 0.0, "knee": 0.0, "lift": 0.0, "out": 0.0, "ankle": 0.0}
	var pd: Dictionary = p
	var tag := "leg_L" if side < 0 else "leg_R"
	var src: Variant = pd.get(tag, {})
	var d: Dictionary = src if src is Dictionary else {}
	return {
		"hip": float(d.get("hip", 0.0)),
		"knee": float(d.get("knee", 0.0)),
		"lift": float(d.get("lift", 0.0)),
		"out": float(d.get("out", 0.0)),
		"ankle": float(d.get("ankle", 0.0)),
	}


static func ground_dy_for(info: Dictionary, view: String) -> float:
	var is_side := view == "left" or view == "right"
	return float(info.get("ground_dy_side", 0.0)) if is_side else float(info.get("ground_dy_front", 0.0))


static func _compute_ground_dy(info: Dictionary, side_view: bool) -> float:
	if not has_pose(info):
		return 0.0
	var view := "right" if side_view else "down"
	var l_min := 1e9
	for side in [-1, 1]:
		var l := _leg_chain_raw(info, side, view)
		l_min = minf(l_min, (l["ankle"] as Vector2).y)
	var y_ankle: float = float(info["y_ankle"])
	var dy: float = y_ankle - l_min
	# 限制夸张姿态导致整体过度下沉/上升
	return clampf(dy, -0.30 * float(info["leg_span"]), 0.30 * float(info["leg_span"]))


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
		# R2：Catmull-Rom 平滑过渡（肩→胸→腰→胯→裆），不再是一条条直线折角
		for i in range(keys.size() - 1):
			var a: Array = keys[i]
			var b: Array = keys[i + 1]
			if y >= float(a[0]) and y <= float(b[0]):
				var t: float = (y - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
				var p0: Array = keys[maxi(0, i - 1)]
				var p3: Array = keys[mini(keys.size() - 1, i + 2)]
				var v0 := float(p0[1])
				var v1 := float(a[1])
				var v2 := float(b[1])
				var v3 := float(p3[1])
				var t2 := t * t
				var t3 := t2 * t
				half = 0.5 * ((2.0 * v1) + (-v0 + v2) * t + (2.0 * v0 - 5.0 * v1 + 4.0 * v2 - v3) * t2 + (-v0 + 3.0 * v1 - 3.0 * v2 + v3) * t3)
				# 防止过冲：夹在相邻两控制点范围外扩 6% 以内
				var lo := minf(v1, v2)
				var hi := maxf(v1, v2)
				var pad := (hi - lo) * 0.06 + 0.25
				half = clampf(half, lo - pad, hi + pad)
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
	var ap := pose_arm(info, side)
	var shoulder := Vector2(s * float(info["x_shoulder"]), float(info["y_shoulder_joint"]) + float(ap["shrug"]))
	var up_angle_deg: float
	var fore_angle_deg: float
	if is_side:
		# 侧视统一面向 +x（left 方向最终镜像输出）。side=-1 为远侧手臂、+1 为近侧。
		# 姿态 shoulder：正=向前抬；elbow：正=前臂相对上臂向前弯（0 时保持 R1 静立角度）
		var lean: float = float(info.get("side_lean", 0.0)) * 0.8
		shoulder.x = s * 1.6 * kw + lean
		up_angle_deg = -3.0 + float(ap["shoulder"])
		fore_angle_deg = up_angle_deg + 10.0 + float(ap["elbow"])
	else:
		# 正面/背面：上臂外展 8+shoulder（正=外展抬高），前臂 = 上臂 + s*(-4+elbow)（负 elbow=前臂向内收）
		up_angle_deg = s * (8.0 + float(ap["shoulder"]))
		fore_angle_deg = up_angle_deg + s * (-4.0 + float(ap["elbow"]))
	var up_rad := deg_to_rad(clampf(up_angle_deg, -150.0, 175.0))
	var fore_rad := deg_to_rad(clampf(fore_angle_deg, -150.0, 185.0))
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


static func _leg_chain_raw(info: Dictionary, side: int, view: String) -> Dictionary:
	var s := 1.0 if side >= 0 else -1.0
	var kw: float = float(info["kw"])
	var is_side := view == "left" or view == "right"
	var y_hip: float = float(info["y_hip"])
	var y_knee: float = float(info["y_knee"])
	var y_ankle: float = float(info["y_ankle"])
	var foot_h: float = float(info["foot_h"])
	var lp := pose_leg(info, side)
	var hip := Vector2(s * float(info["x_hip_joint"]), y_hip)
	var knee := Vector2(s * float(info["x_knee"]), y_knee)
	var ankle := Vector2(s * float(info["x_ankle_rest"]), y_ankle)
	var toe := Vector2(ankle.x + s * 0.8 * kw, foot_h * 0.35)
	var heel := Vector2(ankle.x - s * 0.6 * kw, 0.2 * foot_h)
	if is_side:
		# 侧视：统一面向 +x；无姿态时双脚前后错开（远侧稍后、近侧稍前）
		var ax := s * 2.0 * kw
		var lean: float = float(info.get("side_lean", 0.0)) * 0.15
		hip = Vector2(ax, y_hip)
		var L1: float = maxf(1.0, y_hip - y_knee)
		var L2: float = maxf(1.0, y_knee - y_ankle)
		var hip_rad := deg_to_rad(clampf(float(lp["hip"]), -80.0, 80.0))
		var knee_bend := deg_to_rad(clampf(float(lp["knee"]), 0.0, 120.0))
		var shin_rad := hip_rad - knee_bend
		knee = hip + Vector2(sin(hip_rad), -cos(hip_rad)) * L1
		# 默认静立时给一点膝盖前倾，与 R1 基本一致
		if absf(float(lp["hip"])) < 0.001 and absf(float(lp["knee"])) < 0.001:
			knee = Vector2(ax + lean, y_knee)
			ankle = Vector2(ax + lean, y_ankle)
		else:
			ankle = knee + Vector2(sin(shin_rad), -cos(shin_rad)) * L2
		var pitch := deg_to_rad(clampf(float(lp["ankle"]), -60.0, 60.0))
		var L_foot: float = float(info["L_foot"])
		toe = ankle + Vector2(L_foot * 0.72, -0.72 * foot_h).rotated(pitch)
		heel = ankle + Vector2(-L_foot * 0.26, -0.72 * foot_h).rotated(pitch)
	else:
		# 正面/背面：lift=提腿高度(px)，out=外展角度(度)，hip/knee 只做很小的屏幕内辅助
		var lift: float = float(lp["lift"])
		var out_rad := deg_to_rad(clampf(float(lp["out"]), -30.0, 40.0))
		var span: float = float(info["leg_span"])
		var kx: float = float(info["x_knee"]) + sin(out_rad) * span * 0.58 * 1.0 + lift * 0.055
		var ax2: float = float(info["x_ankle_rest"]) + sin(out_rad) * span * 0.86
		hip = Vector2(s * float(info["x_hip_joint"]), y_hip - lift * 0.22)
		knee = Vector2(s * (kx + 0.10 * float(lp["hip"])), y_knee - lift * 0.60)
		ankle = Vector2(s * ax2, y_ankle - lift)
		var dy: float = ankle.y - y_ankle
		toe = Vector2(ankle.x + s * 0.8 * kw, foot_h * 0.35 + dy * 0.65)
		heel = Vector2(ankle.x - s * 0.6 * kw, 0.2 * foot_h + dy * 0.65)
	return {
		"side": side, "view": view, "is_side": is_side,
		"hip": hip, "knee": knee, "ankle": ankle, "toe": toe, "heel": heel,
		"R_thigh": float(info["R_thigh"]), "R_knee": float(info["R_knee"]),
		"R_calf": float(info["R_calf"]), "R_ankle": float(info["R_ankle"]),
		"L_foot": float(info["L_foot"]), "W_foot": float(info["W_foot"]),
		"foot_pitch_deg": float(lp["ankle"]),
	}


static func leg_chain(info: Dictionary, side: int, view: String) -> Dictionary:
	var raw := _leg_chain_raw(info, side, view)
	var dy := ground_dy_for(info, view)
	if absf(dy) > 0.0001:
		var off := Vector2(0.0, dy)
		for k in ["hip", "knee", "ankle", "toe", "heel"]:
			raw[k] = (raw[k] as Vector2) + off
		# 左右两侧都要整体下移同样量才是“身体落地”；单条腿不再重复加（调用方按同一 ground_dy 画全身）
		# 注：ground_dy_for 对所有部件一致，leg_chain 返回的坐标即最终局部坐标
	return raw


static func build_skeleton(info: Dictionary, view: String = "down") -> Dictionary:
	var y_hip: float = float(info["y_hip"])
	var y_chin: float = float(info["y_chin"])
	var y_top: float = float(info["y_top"])
	var torso_span: float = float(info["torso_span"])
	var head_h: float = float(info["head_h"])
	var R_head: float = float(info["R_head"])
	var pd: Variant = info.get("pose", {})
	var pose_d: Dictionary = pd if pd is Dictionary else {}
	var root_off := Vector2(float(pose_d.get("root_x", 0.0)), ground_dy_for(info, view))
	var joints := {}
	joints["root"] = Vector2.ZERO
	joints["pelvis"] = Vector2(0.0, y_hip) + root_off
	joints["hip_center"] = Vector2(0.0, y_hip) + root_off
	joints["spine"] = Vector2(0.0, y_hip + 0.35 * torso_span) + root_off
	joints["waist"] = Vector2(0.0, float(info["y_waist"])) + root_off
	joints["belly"] = Vector2(0.0, float(info["y_belly"])) + root_off
	joints["chest"] = Vector2(0.0, y_hip + 0.68 * torso_span) + root_off
	joints["upper_chest"] = Vector2(0.0, float(info["y_chest"]) + 0.12 * torso_span) + root_off
	joints["back_center"] = Vector2(0.0, float(info["y_chest"]) - 0.16 * torso_span) + root_off
	joints["neck_base"] = Vector2(0.0, float(info["y_shoulder_base"]) - 0.3 * float(info["neck_len"])) + root_off
	joints["neck"] = Vector2(0.0, float(info["y_shoulder_base"])) + root_off
	joints["head"] = Vector2(0.0, y_chin + 0.45 * head_h) + root_off
	joints["head_top"] = Vector2(0.0, y_top) + root_off
	joints["chin"] = Vector2(0.0, y_chin) + root_off
	joints["eye_L"] = Vector2(-0.42 * R_head, y_top - 0.47 * head_h) + root_off
	joints["eye_R"] = Vector2(0.42 * R_head, y_top - 0.47 * head_h) + root_off
	joints["nose_tip"] = Vector2(0.0, y_top - 0.60 * head_h) + root_off
	joints["mouth"] = Vector2(0.0, y_top - 0.78 * head_h) + root_off
	joints["ear_L"] = Vector2(-0.97 * R_head, y_top - 0.52 * head_h) + root_off
	joints["ear_R"] = Vector2(0.97 * R_head, y_top - 0.52 * head_h) + root_off
	joints["head_side_L"] = Vector2(-R_head, y_top - 0.34 * head_h) + root_off
	joints["head_side_R"] = Vector2(R_head, y_top - 0.34 * head_h) + root_off
	for side in [-1, 1]:
		var tag := "L" if side < 0 else "R"
		var s := -1.0 if side < 0 else 1.0
		var a := arm_chain(info, side, view)
		var sh: Vector2 = (a["shoulder"] as Vector2) + root_off
		var el: Vector2 = (a["elbow"] as Vector2) + root_off
		var wr: Vector2 = (a["wrist"] as Vector2) + root_off
		var hc: Vector2 = (a["hand_center"] as Vector2) + root_off
		var ht: Vector2 = (a["hand_tip"] as Vector2) + root_off
		joints["shoulder_" + tag] = sh
		joints["clavicle_" + tag] = Vector2(s * float(info["R_neck"]) * 1.35, float(info["y_shoulder_base"]) - 1.3 * float(info["kw"])) + root_off
		joints["shoulder_blade_" + tag] = Vector2(sh.x - s * 4.2 * float(info["kw"]), sh.y + 2.2 * float(info["kw"])) + root_off
		joints["upper_arm_mid_" + tag] = sh.lerp(el, 0.52)
		joints["elbow_" + tag] = el
		joints["forearm_mid_" + tag] = el.lerp(wr, 0.52)
		joints["wrist_" + tag] = wr
		joints["palm_" + tag] = hc
		joints["hand_tip_" + tag] = ht
		var l := leg_chain(info, side, view)
		var lp: Vector2 = l["hip"]
		var kn: Vector2 = l["knee"]
		var an: Vector2 = l["ankle"]
		joints["hip_" + tag] = lp
		joints["thigh_mid_" + tag] = lp.lerp(kn, 0.52)
		joints["knee_" + tag] = kn
		joints["shin_mid_" + tag] = kn.lerp(an, 0.50)
		joints["ankle_" + tag] = an
		joints["heel_" + tag] = l["heel"]
		joints["toe_" + tag] = l["toe"]
		joints["ball_" + tag] = an.lerp(l["toe"], 0.62)
		joints["toe_tip_" + tag] = an.lerp(l["toe"], 1.18)
	joints["shadow_anchor_mid"] = Vector2(0.0, 0.0)
	joints["prop_anchor_R"] = joints["palm_R"]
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
		"all_names": joints.keys(), "view": view,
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