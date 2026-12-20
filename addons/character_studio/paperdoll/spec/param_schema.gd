extends RefCounted
## 随机人物工坊 R1 · 参数登记表
## 每个参数统一登记 default / soft_min / soft_max / hard_min / hard_max。
## 默认区间（soft）默认开启；解除后只允许进入硬区间（hard），硬区间永不放开。

const RULESET_VERSION := "pd-r1-1.0.0"

const GROUP_ORDER: Array = ["body", "face", "hair_hat", "clothing", "motion", "palette"]
const GROUP_LABELS := {
	"body": "身形骨架",
	"face": "脸型五官",
	"hair_hat": "头发帽子",
	"clothing": "衣服版型",
	"motion": "动作预留",
	"palette": "配色",
}

## 常用 12 组核心滑杆（UI 右侧固定显示）
const CORE_SLIDERS: Array = [
	"height", "head_scale", "shoulder_width", "waist_width", "hip_width", "belly",
	"leg_length", "arm_width", "leg_width", "face_length", "eye_size", "mouth_width",
]

## 默认区间验证用参数表。数值均由任务卡 PD-R1 参数表录入。
const PARAMS := {
	# ---------------- 身形骨架 ----------------
	"height": {"group": "body", "label": "身高", "default": 1.0, "soft_min": 0.62, "soft_max": 1.07, "hard_min": 0.55, "hard_max": 1.10, "step": 0.005, "unit": "倍", "desc": "整体高度，1.0≈214px 基准成人"},
	"head_scale": {"group": "body", "label": "头身·头高", "default": 1.0, "soft_min": 0.86, "soft_max": 1.28, "hard_min": 0.80, "hard_max": 1.35, "step": 0.005, "unit": "倍", "desc": "头高缩放，儿童偏大"},
	"face_length": {"group": "face", "label": "脸长", "default": 1.0, "soft_min": 0.94, "soft_max": 1.06, "hard_min": 0.88, "hard_max": 1.12, "step": 0.005, "unit": "倍", "desc": "脸纵向拉长/缩短"},
	"head_width": {"group": "face", "label": "头宽", "default": 1.0, "soft_min": 0.90, "soft_max": 1.10, "hard_min": 0.82, "hard_max": 1.18, "step": 0.005, "unit": "倍", "desc": "头部基础半宽"},
	"neck_length": {"group": "body", "label": "颈长", "default": 1.0, "soft_min": 0.85, "soft_max": 1.15, "hard_min": 0.72, "hard_max": 1.28, "step": 0.01, "unit": "倍", "desc": "脖子长度"},
	"neck_width": {"group": "body", "label": "颈宽", "default": 1.0, "soft_min": 0.85, "soft_max": 1.12, "hard_min": 0.72, "hard_max": 1.25, "step": 0.01, "unit": "倍", "desc": "脖子粗细"},
	"shoulder_width": {"group": "body", "label": "肩宽", "default": 1.0, "soft_min": 0.86, "soft_max": 1.14, "hard_min": 0.74, "hard_max": 1.28, "step": 0.005, "unit": "倍", "desc": "左右肩峰距离"},
	"shoulder_slope": {"group": "body", "label": "肩斜", "default": 1.0, "soft_min": 0.85, "soft_max": 1.12, "hard_min": 0.72, "hard_max": 1.25, "step": 0.01, "unit": "倍", "desc": "越大越溜肩"},
	"chest_width": {"group": "body", "label": "胸宽", "default": 1.0, "soft_min": 0.86, "soft_max": 1.14, "hard_min": 0.74, "hard_max": 1.28, "step": 0.005, "unit": "倍", "desc": "胸部半宽"},
	"waist_width": {"group": "body", "label": "腰宽", "default": 1.0, "soft_min": 0.82, "soft_max": 1.14, "hard_min": 0.70, "hard_max": 1.30, "step": 0.005, "unit": "倍", "desc": "最细腰半宽"},
	"hip_width": {"group": "body", "label": "胯宽", "default": 1.0, "soft_min": 0.84, "soft_max": 1.14, "hard_min": 0.72, "hard_max": 1.28, "step": 0.005, "unit": "倍", "desc": "骨盆半宽"},
	"belly": {"group": "body", "label": "肚子", "default": 0.0, "soft_min": 0.0, "soft_max": 0.45, "hard_min": 0.0, "hard_max": 0.75, "step": 0.005, "unit": "", "desc": "腹部向前鼓出的程度"},
	"leg_length": {"group": "body", "label": "腿长", "default": 1.0, "soft_min": 0.92, "soft_max": 1.08, "hard_min": 0.82, "hard_max": 1.16, "step": 0.005, "unit": "倍", "desc": "胯高缩放"},
	"shin_share": {"group": "body", "label": "小腿占比", "default": 0.48, "soft_min": 0.44, "soft_max": 0.52, "hard_min": 0.40, "hard_max": 0.56, "step": 0.005, "unit": "", "desc": "膝盖在腿长中的位置"},
	"arm_length": {"group": "body", "label": "臂长", "default": 1.0, "soft_min": 0.90, "soft_max": 1.08, "hard_min": 0.80, "hard_max": 1.18, "step": 0.005, "unit": "倍", "desc": "上臂+前臂+手总长缩放"},
	"arm_width": {"group": "body", "label": "臂粗", "default": 1.0, "soft_min": 0.88, "soft_max": 1.14, "hard_min": 0.75, "hard_max": 1.28, "step": 0.005, "unit": "倍", "desc": "手臂半径缩放"},
	"leg_width": {"group": "body", "label": "腿粗", "default": 1.0, "soft_min": 0.86, "soft_max": 1.16, "hard_min": 0.74, "hard_max": 1.30, "step": 0.005, "unit": "倍", "desc": "大腿/小腿半径缩放"},
	"hand_size": {"group": "body", "label": "手大小", "default": 1.0, "soft_min": 0.90, "soft_max": 1.12, "hard_min": 0.80, "hard_max": 1.22, "step": 0.005, "unit": "倍", "desc": "手掌缩放"},
	"foot_size": {"group": "body", "label": "脚大小", "default": 1.0, "soft_min": 0.90, "soft_max": 1.12, "hard_min": 0.80, "hard_max": 1.22, "step": 0.005, "unit": "倍", "desc": "脚长与脚宽缩放"},
	"hunch": {"group": "body", "label": "驼背", "default": 0.0, "soft_min": 0.0, "soft_max": 0.35, "hard_min": 0.0, "hard_max": 0.65, "step": 0.005, "unit": "", "desc": "头部下沉并略前探"},
	"stance": {"group": "body", "label": "站距", "default": 1.0, "soft_min": 0.85, "soft_max": 1.15, "hard_min": 0.70, "hard_max": 1.35, "step": 0.005, "unit": "倍", "desc": "两脚横向间距"},
	# ---------------- 脸型五官 ----------------
	"forehead_width": {"group": "face", "label": "额宽", "default": 1.0, "soft_min": 0.90, "soft_max": 1.10, "hard_min": 0.82, "hard_max": 1.18, "step": 0.005, "unit": "倍", "desc": "额头宽度系数"},
	"cheek_width": {"group": "face", "label": "颧骨宽", "default": 1.0, "soft_min": 0.90, "soft_max": 1.10, "hard_min": 0.80, "hard_max": 1.20, "step": 0.005, "unit": "倍", "desc": "颧骨突出程度"},
	"jaw_width": {"group": "face", "label": "下颌宽", "default": 1.0, "soft_min": 0.82, "soft_max": 1.12, "hard_min": 0.70, "hard_max": 1.22, "step": 0.005, "unit": "倍", "desc": "下颌角宽度"},
	"chin_width": {"group": "face", "label": "下巴宽", "default": 1.0, "soft_min": 0.80, "soft_max": 1.15, "hard_min": 0.65, "hard_max": 1.25, "step": 0.005, "unit": "倍", "desc": "下巴底宽度"},
	"chin_length": {"group": "face", "label": "下巴长", "default": 0.0, "soft_min": -1.5, "soft_max": 2.0, "hard_min": -3.0, "hard_max": 3.5, "step": 0.1, "unit": "px", "desc": "正数加长下巴"},
	"eye_height": {"group": "face", "label": "眼睛高低", "default": 0.0, "soft_min": -0.03, "soft_max": 0.03, "hard_min": -0.05, "hard_max": 0.05, "step": 0.002, "unit": "倍脸高", "desc": "正数上移"},
	"eye_spacing": {"group": "face", "label": "眼距", "default": 0.42, "soft_min": 0.36, "soft_max": 0.48, "hard_min": 0.30, "hard_max": 0.54, "step": 0.002, "unit": "倍脸宽", "desc": "半眼距/脸半宽"},
	"eye_size": {"group": "face", "label": "眼睛大小", "default": 1.0, "soft_min": 0.88, "soft_max": 1.12, "hard_min": 0.78, "hard_max": 1.22, "step": 0.005, "unit": "倍", "desc": "眼裂整体缩放"},
	"eye_tilt": {"group": "face", "label": "眼角斜度", "default": 0.0, "soft_min": -8.0, "soft_max": 8.0, "hard_min": -14.0, "hard_max": 14.0, "step": 0.5, "unit": "度", "desc": "正数眼尾上扬"},
	"eye_open": {"group": "face", "label": "睁眼程度", "default": 0.95, "soft_min": 0.85, "soft_max": 1.0, "hard_min": 0.0, "hard_max": 1.08, "step": 0.005, "unit": "", "desc": "1=完全睁开"},
	"brow_height": {"group": "face", "label": "眉毛高低", "default": 0.0, "soft_min": -0.025, "soft_max": 0.025, "hard_min": -0.04, "hard_max": 0.04, "step": 0.002, "unit": "倍脸高", "desc": "正数上抬"},
	"brow_tilt": {"group": "face", "label": "眉毛斜度", "default": 0.0, "soft_min": -10.0, "soft_max": 10.0, "hard_min": -18.0, "hard_max": 18.0, "step": 0.5, "unit": "度", "desc": "正数眉尾上扬"},
	"brow_arch": {"group": "face", "label": "眉峰", "default": 0.015, "soft_min": 0.0, "soft_max": 0.035, "hard_min": 0.0, "hard_max": 0.06, "step": 0.001, "unit": "倍脸宽", "desc": "眉毛弯曲程度"},
	"brow_thick": {"group": "face", "label": "眉毛粗细", "default": 0.026, "soft_min": 0.018, "soft_max": 0.035, "hard_min": 0.012, "hard_max": 0.050, "step": 0.001, "unit": "倍脸宽", "desc": "眉毛粗细"},
	"nose_length": {"group": "face", "label": "鼻子长短", "default": 1.0, "soft_min": 0.82, "soft_max": 1.14, "hard_min": 0.72, "hard_max": 1.25, "step": 0.005, "unit": "倍", "desc": "鼻子纵向长度"},
	"nose_width": {"group": "face", "label": "鼻子宽窄", "default": 1.0, "soft_min": 0.80, "soft_max": 1.18, "hard_min": 0.68, "hard_max": 1.30, "step": 0.005, "unit": "倍", "desc": "鼻翼宽度"},
	"mouth_width": {"group": "face", "label": "嘴巴宽窄", "default": 1.0, "soft_min": 0.84, "soft_max": 1.14, "hard_min": 0.72, "hard_max": 1.25, "step": 0.005, "unit": "倍", "desc": "嘴裂宽度"},
	"mouth_height": {"group": "face", "label": "嘴巴高低", "default": 0.0, "soft_min": -0.025, "soft_max": 0.025, "hard_min": -0.045, "hard_max": 0.045, "step": 0.002, "unit": "倍脸高", "desc": "正数上移"},
	"mouth_corner": {"group": "face", "label": "嘴角", "default": 0.0, "soft_min": -0.02, "soft_max": 0.025, "hard_min": -0.045, "hard_max": 0.045, "step": 0.001, "unit": "倍脸宽", "desc": "正数上扬微笑"},
	"mouth_open": {"group": "face", "label": "张嘴", "default": 0.0, "soft_min": 0.0, "soft_max": 0.15, "hard_min": 0.0, "hard_max": 0.50, "step": 0.005, "unit": "", "desc": "张嘴幅度"},
	"lip_thick": {"group": "face", "label": "嘴唇厚薄", "default": 1.0, "soft_min": 0.80, "soft_max": 1.20, "hard_min": 0.65, "hard_max": 1.35, "step": 0.005, "unit": "倍", "desc": "嘴唇线条厚度"},
	"ear_size": {"group": "face", "label": "耳朵大小", "default": 1.0, "soft_min": 0.85, "soft_max": 1.12, "hard_min": 0.72, "hard_max": 1.25, "step": 0.005, "unit": "倍", "desc": "耳朵缩放"},
	"ear_height": {"group": "face", "label": "耳朵高低", "default": 0.0, "soft_min": -0.02, "soft_max": 0.02, "hard_min": -0.04, "hard_max": 0.04, "step": 0.002, "unit": "倍脸高", "desc": "正数上移"},
	"asymmetry": {"group": "face", "label": "不对称", "default": 0.004, "soft_min": 0.0, "soft_max": 0.015, "hard_min": 0.0, "hard_max": 0.03, "step": 0.001, "unit": "", "desc": "左右微差，手绘感"},
	# ---------------- 头发帽子 ----------------
	"hair_volume": {"group": "hair_hat", "label": "发量", "default": 1.0, "soft_min": 0.90, "soft_max": 1.12, "hard_min": 0.80, "hard_max": 1.22, "step": 0.005, "unit": "倍", "desc": "头发厚度与蓬松度"},
	"hat_width": {"group": "hair_hat", "label": "帽子宽度", "default": 1.0, "soft_min": 0.90, "soft_max": 1.10, "hard_min": 0.78, "hard_max": 1.25, "step": 0.005, "unit": "倍", "desc": "斗笠/草帽檐宽"},
	"hat_height": {"group": "hair_hat", "label": "帽子高度", "default": 1.0, "soft_min": 0.85, "soft_max": 1.12, "hard_min": 0.72, "hard_max": 1.28, "step": 0.005, "unit": "倍", "desc": "帽冠高度，过高自动压低"},
	# ---------------- 衣服版型 ----------------
	"sleeve_len": {"group": "clothing", "label": "袖长", "default": 0.80, "soft_min": 0.30, "soft_max": 1.0, "hard_min": 0.15, "hard_max": 1.0, "step": 0.005, "unit": "占整臂", "desc": "0.3=短袖，1.0=盖手长袖"},
	"sleeve_width": {"group": "clothing", "label": "袖子宽", "default": 1.0, "soft_min": 0.88, "soft_max": 1.25, "hard_min": 0.75, "hard_max": 1.45, "step": 0.005, "unit": "倍", "desc": "袖筒半径缩放"},
	"cuff_width": {"group": "clothing", "label": "袖口宽", "default": 1.0, "soft_min": 0.82, "soft_max": 1.15, "hard_min": 0.70, "hard_max": 1.30, "step": 0.005, "unit": "倍", "desc": "袖口收放"},
	"torso_ease_px": {"group": "clothing", "label": "胸围松量", "default": 4.0, "soft_min": 2.0, "soft_max": 6.0, "hard_min": 0.5, "hard_max": 9.0, "step": 0.1, "unit": "px", "desc": "上衣在胸部的富余量"},
	"waist_ease_px": {"group": "clothing", "label": "腰围松量", "default": 3.0, "soft_min": 1.5, "soft_max": 5.0, "hard_min": 0.0, "hard_max": 8.0, "step": 0.1, "unit": "px", "desc": "上衣在腰部的富余量"},
	"pant_length": {"group": "clothing", "label": "裤长", "default": 0.95, "soft_min": 0.35, "soft_max": 1.0, "hard_min": 0.22, "hard_max": 1.0, "step": 0.005, "unit": "", "desc": "裤脚位置，1=到脚踝"},
	"trouser_width": {"group": "clothing", "label": "裤腿宽", "default": 1.0, "soft_min": 0.88, "soft_max": 1.22, "hard_min": 0.75, "hard_max": 1.40, "step": 0.005, "unit": "倍", "desc": "裤腿半径缩放"},
	"robe_drop": {"group": "clothing", "label": "衣摆长度", "default": 0.35, "soft_min": 0.20, "soft_max": 0.88, "hard_min": 0.10, "hard_max": 0.96, "step": 0.005, "unit": "", "desc": "上衣下摆相对腿长比例"},
	"hem_flare": {"group": "clothing", "label": "下摆张开", "default": 0.08, "soft_min": 0.0, "soft_max": 0.22, "hard_min": 0.0, "hard_max": 0.38, "step": 0.005, "unit": "", "desc": "下摆比胯部外扩比例"},
	"apron_width": {"group": "clothing", "label": "围裙宽", "default": 0.95, "soft_min": 0.75, "soft_max": 1.10, "hard_min": 0.60, "hard_max": 1.25, "step": 0.005, "unit": "倍", "desc": "围裙宽度"},
	"apron_length": {"group": "clothing", "label": "围裙长", "default": 0.50, "soft_min": 0.25, "soft_max": 0.75, "hard_min": 0.15, "hard_max": 0.90, "step": 0.005, "unit": "", "desc": "围裙相对腿长比例"},
	"layer_ease_px": {"group": "clothing", "label": "叠穿松量", "default": 1.5, "soft_min": 1.0, "soft_max": 2.5, "hard_min": 0.5, "hard_max": 4.0, "step": 0.05, "unit": "px", "desc": "每层衣服增加的外扩量"},
	"belt_offset_px": {"group": "clothing", "label": "腰带偏移", "default": 0.0, "soft_min": -3.0, "soft_max": 4.0, "hard_min": -6.0, "hard_max": 7.0, "step": 0.1, "unit": "px", "desc": "正数腰带下移"},
	# ---------------- 动作预留 ----------------
	"stride_scale": {"group": "motion", "label": "步幅预留", "default": 1.0, "soft_min": 0.80, "soft_max": 1.15, "hard_min": 0.65, "hard_max": 1.30, "step": 0.005, "unit": "倍", "desc": "R2 行走步幅预留"},
	"step_height": {"group": "motion", "label": "抬脚预留", "default": 1.0, "soft_min": 0.75, "soft_max": 1.25, "hard_min": 0.55, "hard_max": 1.45, "step": 0.005, "unit": "倍", "desc": "R2 行走抬脚预留"},
	"arm_swing": {"group": "motion", "label": "摆臂预留", "default": 1.0, "soft_min": 0.75, "soft_max": 1.25, "hard_min": 0.50, "hard_max": 1.45, "step": 0.005, "unit": "倍", "desc": "R2 手臂摆动预留"},
	"bob_amp_px": {"group": "motion", "label": "起伏预留", "default": 1.6, "soft_min": 1.0, "soft_max": 2.5, "hard_min": 0.5, "hard_max": 3.5, "step": 0.05, "unit": "px", "desc": "R2 身体上下起伏预留"},
	"sway_amp": {"group": "motion", "label": "摇摆预留", "default": 1.0, "soft_min": 0.60, "soft_max": 1.30, "hard_min": 0.30, "hard_max": 1.80, "step": 0.005, "unit": "倍", "desc": "R2 衣摆与头发摇摆预留"},
	# ---------------- 配色 ----------------
	"palette_variation": {"group": "palette", "label": "配色浮动", "default": 0.0, "soft_min": 0.0, "soft_max": 0.5, "hard_min": 0.0, "hard_max": 1.0, "step": 0.005, "unit": "", "desc": "在主色板附近做小幅度色相/明度偏移"},
}


static func all_ids() -> Array:
	return PARAMS.keys()


static func get_spec(id: String) -> Dictionary:
	return PARAMS.get(id, {})


static func has_param(id: String) -> bool:
	return PARAMS.has(id)


static func ids_in_group(group: String) -> Array:
	var out: Array = []
	for id in PARAMS.keys():
		if String(PARAMS[id]["group"]) == group:
			out.append(id)
	return out


static func new_defaults() -> Dictionary:
	var out := {}
	for id in PARAMS.keys():
		out[id] = float(PARAMS[id]["default"])
	return out


static func clamp_for_guard(id: String, value: float, guarded: bool) -> float:
	if not PARAMS.has(id):
		return value
	var s: Dictionary = PARAMS[id]
	var lo: float = float(s["soft_min"]) if guarded else float(s["hard_min"])
	var hi: float = float(s["soft_max"]) if guarded else float(s["hard_max"])
	return clampf(value, lo, hi)


static func within(id: String, value: float, guarded: bool) -> bool:
	if not PARAMS.has(id):
		return false
	var s: Dictionary = PARAMS[id]
	if value < float(s["hard_min"]) - 0.00001 or value > float(s["hard_max"]) + 0.00001:
		return false
	if guarded and (value < float(s["soft_min"]) - 0.00001 or value > float(s["soft_max"]) + 0.00001):
		return false
	return true


static func validate_schema() -> Array:
	var errs: Array = []
	for id in PARAMS.keys():
		var s: Dictionary = PARAMS[id]
		var d: float = float(s["default"])
		var smin: float = float(s["soft_min"])
		var smax: float = float(s["soft_max"])
		var hmin: float = float(s["hard_min"])
		var hmax: float = float(s["hard_max"])
		if smin > smax or hmin > hmax:
			errs.append("%s 区间倒置" % id)
		if hmin > smin + 0.00001 or hmax < smax - 0.00001:
			errs.append("%s 软区间越过硬区间" % id)
		if d < smin - 0.00001 or d > smax + 0.00001:
			errs.append("%s 默认值不在默认区间" % id)
		if float(s.get("step", 0.001)) <= 0.0:
			errs.append("%s step 非法" % id)
		if String(s.get("label", "")) == "":
			errs.append("%s 缺少 label" % id)
		if not GROUP_LABELS.has(String(s["group"])):
			errs.append("%s 未知分组" % id)
	return errs


static func format_value(id: String, value: float) -> String:
	var s: Dictionary = PARAMS.get(id, {})
	var unit := String(s.get("unit", ""))
	if id in ["height", "head_scale", "face_length", "head_width", "shoulder_width", "chest_width", "waist_width", "hip_width", "leg_length", "arm_length", "arm_width", "leg_width", "leg_size", "hand_size", "foot_size", "eye_size", "nose_length", "nose_width", "mouth_width", "lip_thick", "ear_size", "hair_volume", "hat_width", "hat_height", "sleeve_width", "cuff_width", "trouser_width", "apron_width", "layer_ease_px"]:
		return "%.2f%s" % [value, unit]
	if absf(value - roundf(value)) < 0.0001 and String(s.get("unit", "")) in ["度", "px", "px"]:
		return "%d%s" % [int(roundf(value)), unit]
	return "%.2f%s" % [value, unit]


static func read_full_specs() -> Dictionary:
	return PARAMS