extends RefCounted
## 随机人物工坊 R2 · 动作模板库（7 套动作 × 4 向 × 6 帧 @8fps）
## 只输出“语义姿态”：躯干/头旋转、左右臂肩肘、左右腿胯膝/提腿/外展/踝俯仰、手持状态、自动道具。
## 具体画到哪个关节点由 BodyFormula.arm_chain / leg_chain / _leg_chain_raw 消费；不依赖随机数，可复现。
## 动作：stand 自然站立 / walk 普通行走 / injured_walk 受伤跛行 / injured_hold 捂伤站立 /
##       carry 背负重物 / cane 拄拐扶墙（自动配手杖） / raise 抬手持物（挥手/举物）。

const DIRS: Array[String] = ["down", "up", "left", "right"]
const FRAME_COUNT := 6
const FPS := 8

## v2.9 帧率预设（2D/3D 共用同一套命名；默认 classic_8 保持旧 6 帧@8fps 输出不变）
const FRAME_PRESETS := {
	"classic_8": {"label": "经典 8fps", "fps": 8, "frames": 6, "desc": "默认兼容档：0.75 秒循环，与 R2 旧导出一致"},
	"smooth_12": {"label": "流畅 12fps", "fps": 12, "frames": 9, "desc": "1.0 秒流畅循环，日常行走推荐"},
	"standard_24": {"label": "标准 24fps", "fps": 24, "frames": 18, "desc": "24fps 电影感，图集分页自动处理"},
	"high_30": {"label": "高帧 30fps", "fps": 30, "frames": 22, "desc": "30fps 高流畅档，4× 单格会自动分页"},
	"ultra_60": {"label": "超高 60fps", "fps": 60, "frames": 45, "desc": "60fps 高级档：必须多页图集或降低单格像素"},
}


static func preset_ids() -> Array:
	return ["classic_8", "smooth_12", "standard_24", "high_30", "ultra_60"]


static func resolve_timing(action_id: String, options: Dictionary = {}) -> Dictionary:
	## 解析 fps / 帧数：显式 fps/frames 优先；否则用 preset（默认 classic_8）；未知预设回退默认并给警告。
	var preset_name := String(options.get("preset", options.get("fps_preset", "classic_8")))
	var warnings: Array = []
	var p: Dictionary = FRAME_PRESETS.get(preset_name, {})
	if p.is_empty():
		warnings.append("未知帧率预设 %s，已回退 classic_8" % preset_name)
		preset_name = "classic_8"
		p = FRAME_PRESETS[preset_name]
	var fps := int(options.get("fps", p.get("fps", FPS)))
	var frames := int(options.get("frames", options.get("frame_count", p.get("frames", FRAME_COUNT))))
	if fps < 1 or fps > 60:
		warnings.append("fps=%d 超出 1–60，已夹紧" % fps)
	fps = clampi(fps, 1, 60)
	if frames < 1 or frames > 120:
		warnings.append("帧数=%d 超出 1–120，已夹紧" % frames)
	frames = clampi(frames, 1, 120)
	if preset_name == "ultra_60" and not options.has("fps") and not options.has("frames"):
		warnings.append("ultra_60（60fps×45 帧）单页超 8192 时会自动拆多页图集")
	return {"preset": preset_name, "preset_label": String(p.get("label", preset_name)), "fps": fps, "frames": frames, "warnings": warnings}


static func pose_at(action: String, frame: int, direction: String = "down", frame_count: int = FRAME_COUNT) -> Dictionary:
	## 任意帧数模式：6 的整数倍直接取原姿态；其它帧数在两个 6 帧关键姿态间平滑插值，保证高帧率动作连续。
	var fc := maxi(1, frame_count)
	var f: int = ((frame % fc) + fc) % fc
	if fc == FRAME_COUNT:
		return pose(action, f, direction)
	var vf := float(f) * float(FRAME_COUNT) / float(fc)
	var i0 := int(floor(vf)) % FRAME_COUNT
	var i1 := (i0 + 1) % FRAME_COUNT
	var t: float = vf - float(floor(vf))
	var p0 := pose(action, i0, direction)
	var p1 := pose(action, i1, direction)
	var out := _blend(p0, p1, t)
	out["frame"] = f
	out["frames"] = fc
	return out


static func _blend(a: Variant, b: Variant, t: float) -> Variant:
	if a is Dictionary and b is Dictionary:
		var out := {}
		var keys: Array = (a as Dictionary).keys()
		for k in (b as Dictionary).keys():
			if not (k in keys):
				keys.append(k)
		for k in keys:
			if (a as Dictionary).has(k) and (b as Dictionary).has(k):
				out[k] = _blend((a as Dictionary)[k], (b as Dictionary)[k], t)
			else:
				out[k] = a.get(k, b.get(k))
		return out
	if a is float or a is int:
		if b is float or b is int:
			return lerpf(float(a), float(b), t)
	if a is Vector2 and b is Vector2:
		return (a as Vector2).lerp(b as Vector2, t)
	return a if t < 0.5 else b

const ACTIONS := {
	"stand": {
		"label": "自然站立", "desc": "呼吸与轻微重心摆动，6 帧循环；适合待机/对话", "loop": true,
		"prop": "none", "category": "基础",
	},
	"walk": {
		"label": "普通行走", "desc": "4 向 6 帧 @8fps 行走循环：侧视迈步屈膝、正背视交替提脚摆臂", "loop": true,
		"prop": "none", "category": "行走",
	},
	"injured_walk": {
		"label": "受伤跛行", "desc": "一手捂腹、伤腿小步拖行、躯干前倾侧偏的跛行循环", "loop": true,
		"prop": "none", "category": "受伤",
	},
	"injured_hold": {
		"label": "捂伤站立", "desc": "静态捂伤：一手按住腹部/伤处，含胸低头、轻微呼吸晃动", "loop": true,
		"prop": "none", "category": "受伤",
	},
	"carry": {
		"label": "背负重物", "desc": "屈膝前倾、双手抓肩带、小步负重行走", "loop": true,
		"prop": "none", "category": "劳作",
	},
	"cane": {
		"label": "拄拐/扶墙", "desc": "一手前伸拄杖、步幅缩小；未配拐杖时自动画一根支撑手杖", "loop": true,
		"prop": "staff", "category": "行走",
	},
	"raise": {
		"label": "抬手/持物", "desc": "单臂抬起挥手或举物，可配合手持道具导出", "loop": true,
		"prop": "none", "category": "交互",
	},
}


static func action_ids() -> Array:
	return ["stand", "walk", "injured_walk", "injured_hold", "carry", "cane", "raise"]


static func get_action(id: String) -> Dictionary:
	if not ACTIONS.has(id):
		return {}
	var a: Dictionary = (ACTIONS[id] as Dictionary).duplicate(true)
	a["id"] = id
	a["frames"] = FRAME_COUNT
	a["fps"] = FPS
	return a


static func action_label(id: String) -> String:
	return String((ACTIONS.get(id, {}) as Dictionary).get("label", id))


static func _base(action: String, frame: int, direction: String) -> Dictionary:
	var info: Dictionary = ACTIONS.get(action, ACTIONS["stand"])
	return {
		"action": action, "frame": frame, "frames": FRAME_COUNT, "fps": FPS,
		"loop": bool(info.get("loop", true)), "direction": direction,
		"root_x": 0.0, "upper_bob": 0.0,
		"torso_rot_deg": 0.0, "head_rot_deg": 0.0,
		"arm_L": {"shoulder": 0.0, "elbow": 0.0, "shrug": 0.0},
		"arm_R": {"shoulder": 0.0, "elbow": 0.0, "shrug": 0.0},
		"leg_L": {"hip": 0.0, "knee": 0.0, "lift": 0.0, "out": 0.0, "ankle": 0.0},
		"leg_R": {"hip": 0.0, "knee": 0.0, "lift": 0.0, "out": 0.0, "ankle": 0.0},
		"hand_L": "", "hand_R": "",
		"prop": String(info.get("prop", "none")),
		"sway": 0.0,
	}


static func pose(action: String, frame: int, direction: String = "down") -> Dictionary:
	var f: int = ((frame % FRAME_COUNT) + FRAME_COUNT) % FRAME_COUNT
	var d := direction if direction in DIRS else "down"
	var is_side := d == "left" or d == "right"
	match action:
		"walk":
			return _pose_walk(f, is_side, d)
		"injured_walk":
			return _pose_injured_walk(f, is_side, d)
		"injured_hold":
			return _pose_injured_hold(f, is_side, d)
		"carry":
			return _pose_carry(f, is_side, d)
		"cane":
			return _pose_cane(f, is_side, d)
		"raise":
			return _pose_raise(f, is_side, d)
		_:
			return _pose_stand(f, is_side, d)


static func _pose_stand(f: int, is_side: bool, d: String) -> Dictionary:
	var p := _base("stand", f, d)
	var ph := TAU * float(f) / float(FRAME_COUNT)
	var b := sin(ph)
	p["upper_bob"] = 0.42 * (0.5 + 0.5 * b)
	if is_side:
		p["torso_rot_deg"] = -(0.35 + 0.30 * b)
		p["head_rot_deg"] = -0.4 * b
		p["arm_L"] = {"shoulder": 1.5 * b, "elbow": 2.0 * b, "shrug": 0.0}
		p["arm_R"] = {"shoulder": 1.8 * b, "elbow": 2.4 * b, "shrug": 0.0}
		p["leg_L"] = {"hip": 0.4 * b, "knee": 0.8 + 0.4 * b, "lift": 0.0, "out": 0.0, "ankle": 0.0}
		p["leg_R"] = {"hip": -0.4 * b, "knee": 0.8 - 0.4 * b, "lift": 0.0, "out": 0.0, "ankle": 0.0}
	else:
		p["torso_rot_deg"] = 0.35 * sin(ph + 0.5)
		p["head_rot_deg"] = 0.45 * sin(ph + 0.9)
		p["arm_L"] = {"shoulder": -1.0 * b, "elbow": 1.5 * b, "shrug": 0.25 * b}
		p["arm_R"] = {"shoulder": -1.0 * b, "elbow": 1.5 * b, "shrug": 0.25 * b}
		p["leg_L"] = {"hip": 0.0, "knee": 0.0, "lift": 0.35 * (0.5 + 0.5 * b), "out": 0.0, "ankle": 0.0}
		p["leg_R"] = {"hip": 0.0, "knee": 0.0, "lift": 0.35 * (0.5 - 0.5 * b), "out": 0.0, "ankle": 0.0}
	return p


static func _pose_walk(f: int, is_side: bool, d: String) -> Dictionary:
	var p := _base("walk", f, d)
	var ph := TAU * float(f) / float(FRAME_COUNT)
	var c := cos(ph)
	var s := sin(ph)
	var swing_l: float = maxf(0.0, -s)   # 左腿离地前摆阶段（后→前）
	var swing_r: float = maxf(0.0, s)
	var amp := 23.0
	var hip_l := amp * c
	var hip_r := -amp * c
	if is_side:
		p["torso_rot_deg"] = -(3.4 + 1.0 * cos(2.0 * ph))
		p["head_rot_deg"] = 0.9 * sin(2.0 * ph)
		p["upper_bob"] = 0.55 * (1.0 - cos(2.0 * ph)) * 0.5
		# 手臂与同侧腿反向摆；前摆时肘弯多一点
		var sh_l := -0.72 * hip_l + 2.0
		var sh_r := -0.72 * hip_r + 2.0
		p["arm_L"] = {"shoulder": sh_l, "elbow": 13.0 + 10.0 * maxf(0.0, sh_l / 22.0), "shrug": 0.0}
		p["arm_R"] = {"shoulder": sh_r, "elbow": 13.0 + 10.0 * maxf(0.0, sh_r / 22.0), "shrug": 0.0}
		p["leg_L"] = {
			"hip": hip_l, "knee": 5.0 + 34.0 * swing_l + 3.0 * maxf(0.0, c),
			"lift": 0.0, "out": 0.0,
			"ankle": 9.0 * maxf(0.0, c) - 15.0 * maxf(0.0, -c) - 6.0 * swing_l,
		}
		p["leg_R"] = {
			"hip": hip_r, "knee": 5.0 + 34.0 * swing_r + 3.0 * maxf(0.0, -c),
			"lift": 0.0, "out": 0.0,
			"ankle": 9.0 * maxf(0.0, -c) - 15.0 * maxf(0.0, c) - 6.0 * swing_r,
		}
		p["hand_L"] = ""
		p["hand_R"] = ""
	else:
		# 正面/背面：看不到前后迈步，用交替提脚 + 轻微外展 + 反向摆臂表达走路
		p["torso_rot_deg"] = 1.6 * s
		p["head_rot_deg"] = -0.8 * s
		p["upper_bob"] = 0.6 * (1.0 - cos(2.0 * ph)) * 0.5
		var a_l := 3.0 - 3.0 * c
		var a_r := 3.0 + 3.0 * c
		p["arm_L"] = {"shoulder": a_l, "elbow": 4.0 + 3.5 * maxf(0.0, -c), "shrug": -0.45 * maxf(0.0, c)}
		p["arm_R"] = {"shoulder": a_r, "elbow": 4.0 + 3.5 * maxf(0.0, c), "shrug": -0.45 * maxf(0.0, -c)}
		p["leg_L"] = {"hip": 0.0, "knee": 0.0, "lift": 5.2 * swing_l, "out": 1.5 + 2.8 * swing_l, "ankle": 0.0}
		p["leg_R"] = {"hip": 0.0, "knee": 0.0, "lift": 5.2 * swing_r, "out": 1.5 + 2.8 * swing_r, "ankle": 0.0}
	return p


static func _pose_injured_walk(f: int, is_side: bool, d: String) -> Dictionary:
	var p := _base("injured_walk", f, d)
	var ph := TAU * float(f) / float(FRAME_COUNT)
	var c := cos(ph)
	var s := sin(ph)
	var swing_l: float = maxf(0.0, -s)
	var swing_r: float = maxf(0.0, s)
	if is_side:
		p["torso_rot_deg"] = -(6.6 + 1.2 * cos(2.0 * ph))
		p["head_rot_deg"] = -(2.0 + 1.0 * cos(2.0 * ph))
		p["upper_bob"] = -0.5 + 0.6 * (1.0 - cos(2.0 * ph)) * 0.5
		p["arm_L"] = {"shoulder": -0.45 * (17.0 * c) + 4.0, "elbow": 17.0 + 6.0 * swing_l, "shrug": 0.0}
		# 右臂护住腹部伤处：上臂先略向后（肘落在身侧偏后），前臂再折回腹前，手才真的贴在腹部而不是平举指前
		p["arm_R"] = {"shoulder": -20.0 + 2.0 * s, "elbow": 112.0 + 3.0 * cos(2.0 * ph), "shrug": 0.3}
		p["hand_R"] = "hold"
		# 左腿好腿正常迈步；右腿伤腿步幅小、膝盖微屈发僵
		p["leg_L"] = {
			"hip": 17.0 * c, "knee": 6.0 + 28.0 * swing_l + 2.0 * maxf(0.0, c),
			"lift": 0.0, "out": 0.0, "ankle": 7.0 * maxf(0.0, c) - 11.0 * maxf(0.0, -c),
		}
		p["leg_R"] = {
			"hip": -8.5 * c, "knee": 13.0 + 10.0 * swing_r + 2.0 * maxf(0.0, -c),
			"lift": 0.0, "out": 0.0, "ankle": -7.0 - 4.0 * maxf(0.0, -c),
		}
	else:
		p["torso_rot_deg"] = -4.6 - 0.8 * s
		p["head_rot_deg"] = 2.6 + 0.9 * s
		p["upper_bob"] = -0.7 + 0.45 * (1.0 - cos(2.0 * ph)) * 0.5
		p["arm_L"] = {"shoulder": 4.5 + 2.5 * s, "elbow": 9.0 + 3.0 * s, "shrug": -0.2}
		# 正面/背面：右前臂横收按腹
		p["arm_R"] = {"shoulder": -7.0 + 1.0 * s, "elbow": -83.0 + 1.5 * s, "shrug": 0.3}
		p["hand_R"] = "hold"
		p["leg_L"] = {"hip": 0.0, "knee": 0.0, "lift": 4.4 * swing_l, "out": 1.5 + 2.2 * swing_l, "ankle": 0.0}
		p["leg_R"] = {"hip": 0.0, "knee": 0.0, "lift": 2.2 * swing_r, "out": 1.0 + 1.4 * swing_r, "ankle": 0.0}
	return p


static func _pose_injured_hold(f: int, is_side: bool, d: String) -> Dictionary:
	var p := _base("injured_hold", f, d)
	var ph := TAU * float(f) / float(FRAME_COUNT)
	var b := sin(ph)
	var b2 := sin(ph + 0.9)
	if is_side:
		p["torso_rot_deg"] = -(9.0 + 0.7 * b)
		p["head_rot_deg"] = -(4.2 + 0.7 * b2)
		p["upper_bob"] = -1.4 + 0.35 * (0.5 + 0.5 * b)
		p["arm_R"] = {"shoulder": -22.0 + 0.9 * b, "elbow": 116.0 + 1.5 * b2, "shrug": 0.4}
		p["hand_R"] = "hold"
		p["arm_L"] = {"shoulder": 4.0 + 1.0 * b2, "elbow": 16.0 + 1.2 * b, "shrug": 0.0}
		p["leg_L"] = {"hip": 3.0, "knee": 7.0 + 0.5 * b, "lift": 0.0, "out": 0.0, "ankle": 0.0}
		p["leg_R"] = {"hip": -2.5, "knee": 12.0 - 0.5 * b, "lift": 0.0, "out": 0.0, "ankle": -4.0}
	else:
		p["torso_rot_deg"] = -5.2 - 0.6 * b
		p["head_rot_deg"] = 3.0 + 0.8 * b2
		p["upper_bob"] = -1.5 + 0.35 * (0.5 + 0.5 * b)
		p["arm_R"] = {"shoulder": -8.0 + 0.8 * b, "elbow": -84.0 + 1.2 * b2, "shrug": 0.4}
		p["hand_R"] = "hold"
		p["arm_L"] = {"shoulder": 4.0 + 1.0 * b2, "elbow": 10.0 + 1.5 * b, "shrug": 0.0}
		p["leg_L"] = {"hip": 0.0, "knee": 0.0, "lift": 0.5 * (0.5 + 0.5 * b), "out": 1.2, "ankle": 0.0}
		p["leg_R"] = {"hip": 0.0, "knee": 0.0, "lift": 1.1 * (0.5 + 0.5 * b), "out": 0.8, "ankle": 0.0}
	return p


static func _pose_carry(f: int, is_side: bool, d: String) -> Dictionary:
	var p := _base("carry", f, d)
	var ph := TAU * float(f) / float(FRAME_COUNT)
	var c := cos(ph)
	var s := sin(ph)
	var swing_l: float = maxf(0.0, -s)
	var swing_r: float = maxf(0.0, s)
	if is_side:
		p["torso_rot_deg"] = -(10.0 + 1.2 * cos(2.0 * ph))
		p["head_rot_deg"] = -(4.2 + 0.8 * cos(2.0 * ph))
		p["upper_bob"] = -2.2 + 0.6 * (1.0 - cos(2.0 * ph)) * 0.5
		# 双手抓住肩上背带：上臂略后收，前臂折回胸前（原来手会平举伸到身前很远）
		p["arm_L"] = {"shoulder": -22.0 + 2.0 * cos(2.0 * ph), "elbow": 112.0 + 3.0 * cos(2.0 * ph), "shrug": 0.5}
		p["arm_R"] = {"shoulder": -20.0 + 2.0 * cos(2.0 * ph), "elbow": 110.0 + 3.0 * cos(2.0 * ph), "shrug": 0.5}
		p["hand_L"] = "grip"
		p["hand_R"] = "grip"
		p["leg_L"] = {
			"hip": 13.0 * c, "knee": 13.0 + 25.0 * swing_l + 2.0 * maxf(0.0, c),
			"lift": 0.0, "out": 0.0, "ankle": 6.0 * maxf(0.0, c) - 9.0 * maxf(0.0, -c) - 4.0 * swing_l,
		}
		p["leg_R"] = {
			"hip": -13.0 * c, "knee": 13.0 + 25.0 * swing_r + 2.0 * maxf(0.0, -c),
			"lift": 0.0, "out": 0.0, "ankle": 6.0 * maxf(0.0, -c) - 9.0 * maxf(0.0, c) - 4.0 * swing_r,
		}
	else:
		p["torso_rot_deg"] = 1.3 * s
		p["head_rot_deg"] = -0.7 * s
		p["upper_bob"] = -2.4 + 0.45 * (1.0 - cos(2.0 * ph)) * 0.5
		# 双手前臂内收抓肩带
		p["arm_L"] = {"shoulder": 11.0 + 1.2 * s, "elbow": -68.0 + 2.0 * s, "shrug": 0.5}
		p["arm_R"] = {"shoulder": 11.0 - 1.2 * s, "elbow": -68.0 - 2.0 * s, "shrug": 0.5}
		p["hand_L"] = "grip"
		p["hand_R"] = "grip"
		p["leg_L"] = {"hip": 0.0, "knee": 0.0, "lift": 3.4 * swing_l, "out": 2.4 + 2.0 * swing_l, "ankle": 0.0}
		p["leg_R"] = {"hip": 0.0, "knee": 0.0, "lift": 3.4 * swing_r, "out": 2.4 + 2.0 * swing_r, "ankle": 0.0}
	return p


static func _pose_cane(f: int, is_side: bool, d: String) -> Dictionary:
	var p := _base("cane", f, d)
	var ph := TAU * float(f) / float(FRAME_COUNT)
	var c := cos(ph)
	var s := sin(ph)
	var swing_l: float = maxf(0.0, -s)
	var swing_r: float = maxf(0.0, s)
	if is_side:
		p["torso_rot_deg"] = -(8.2 + 0.9 * cos(2.0 * ph))
		p["head_rot_deg"] = -(3.2 + 0.7 * cos(2.0 * ph))
		p["upper_bob"] = -0.9 + 0.55 * (1.0 - cos(2.0 * ph)) * 0.5
		# 右臂前伸握杖；左臂轻摆
		p["arm_R"] = {"shoulder": 34.0 + 2.5 * s, "elbow": 38.0 + 3.0 * s, "shrug": 0.35}
		p["hand_R"] = "grip"
		p["arm_L"] = {"shoulder": 2.0 - 0.35 * (15.0 * c), "elbow": 12.0 + 5.0 * swing_l, "shrug": 0.0}
		p["leg_L"] = {
			"hip": 15.0 * c, "knee": 5.0 + 26.0 * swing_l + 2.0 * maxf(0.0, c),
			"lift": 0.0, "out": 0.0, "ankle": 7.0 * maxf(0.0, c) - 11.0 * maxf(0.0, -c) - 4.0 * swing_l,
		}
		p["leg_R"] = {
			"hip": -15.0 * c, "knee": 10.0 + 19.0 * swing_r + 2.0 * maxf(0.0, -c),
			"lift": 0.0, "out": 0.0, "ankle": 6.0 * maxf(0.0, -c) - 9.0 * maxf(0.0, c) - 4.0 * swing_r,
		}
	else:
		p["torso_rot_deg"] = -1.8 - 1.0 * s
		p["head_rot_deg"] = 1.0 * s + 0.6
		p["upper_bob"] = -1.0 + 0.4 * (1.0 - cos(2.0 * ph)) * 0.5
		# 右臂向外前伸握杖（屏幕右侧），左臂自然
		p["arm_R"] = {"shoulder": 18.0 + 1.5 * s, "elbow": -12.0 + 2.0 * s, "shrug": 0.2}
		p["hand_R"] = "grip"
		p["arm_L"] = {"shoulder": 4.0 + 2.0 * s, "elbow": 7.0 + 4.0 * maxf(0.0, c), "shrug": 0.0}
		p["leg_L"] = {"hip": 0.0, "knee": 0.0, "lift": 3.6 * swing_l, "out": 1.6 + 2.2 * swing_l, "ankle": 0.0}
		p["leg_R"] = {"hip": 0.0, "knee": 0.0, "lift": 3.6 * swing_r, "out": 1.6 + 2.2 * swing_r, "ankle": 0.0}
	return p


static func _pose_raise(f: int, is_side: bool, d: String) -> Dictionary:
	var p := _base("raise", f, d)
	var ph := TAU * float(f) / float(FRAME_COUNT)
	var s := sin(ph)
	var s2 := sin(ph + 0.75)
	if is_side:
		p["torso_rot_deg"] = -(0.8 + 0.7 * s)
		p["head_rot_deg"] = 3.6 + 1.2 * s2
		p["upper_bob"] = 0.35 + 0.28 * s
		# 右臂前上举挥手/举物
		p["arm_R"] = {"shoulder": 116.0 + 8.0 * s, "elbow": 23.0 + 10.0 * s2, "shrug": 0.6 + 0.3 * s}
		p["hand_R"] = "open"
		p["arm_L"] = {"shoulder": 1.5 * s - 1.0, "elbow": 7.0 + 1.5 * s2, "shrug": 0.0}
		p["leg_L"] = {"hip": 1.0 * s, "knee": 1.5, "lift": 0.0, "out": 0.0, "ankle": 0.0}
		p["leg_R"] = {"hip": -0.8 * s, "knee": 2.0, "lift": 0.0, "out": 0.0, "ankle": 0.0}
	else:
		p["torso_rot_deg"] = 1.6 + 0.8 * s
		p["head_rot_deg"] = -1.2 * s
		p["upper_bob"] = 0.35 + 0.28 * s
		# 正面/背面：右臂向斜上方高举，前臂略外摆
		p["arm_R"] = {"shoulder": 126.0 + 8.0 * s, "elbow": 16.0 + 9.0 * s2, "shrug": 0.7 + 0.3 * s}
		p["hand_R"] = "open"
		p["arm_L"] = {"shoulder": 4.0 + 1.4 * s2, "elbow": 7.0 + 1.5 * s2, "shrug": 0.0}
		p["leg_L"] = {"hip": 0.0, "knee": 0.0, "lift": 0.25 * (0.5 + 0.5 * s), "out": 1.0, "ankle": 0.0}
		p["leg_R"] = {"hip": 0.0, "knee": 0.0, "lift": 0.25 * (0.5 - 0.5 * s), "out": 1.0, "ankle": 0.0}
	return p