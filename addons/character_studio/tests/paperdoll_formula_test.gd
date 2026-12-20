extends SceneTree
## 随机人物工坊 R1 · F1–F15 公式验收（身形/脸型五官/腿部/衣服/配色）
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_formula_test.gd

const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const FaceFormula := preload("res://addons/character_studio/paperdoll/formula/face_formula.gd")
const LegFormula := preload("res://addons/character_studio/paperdoll/formula/leg_formula.gd")
const GarmentFormula := preload("res://addons/character_studio/paperdoll/formula/garment_formula.gd")
const PaletteFormula := preload("res://addons/character_studio/paperdoll/formula/palette_formula.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r1"
const REPORT := "res://build/stage_studio/paperdoll_test/r1/paperdoll_formula_report.txt"
var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[pd_formula] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _run() -> void:
	_test_body_formula()
	_test_face_formula()
	_test_leg_formula()
	_test_garment_formula()
	_test_palette_formula()
	_finish()


func _params_with(overrides: Dictionary) -> Dictionary:
	var s := CharacterSpec.blank("clean_youth", 20261220, 0)
	for k in overrides.keys():
		if ParamSchema.has_param(String(k)):
			s["params"][String(k)] = float(overrides[k])
	return s["params"]


func _test_body_formula() -> void:
	_log("=== 1. 身形骨架 F1–F4 / F12 / F15（BodyFormula） ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	var p0: Dictionary = spec["params"]
	var info := BodyFormula.compute(p0)
	var keys := ["y_top", "y_hip", "y_ankle", "kw", "R_head", "head_h", "y_chin", "y_knee", "y_shoulder_joint",
		"R_upper_arm", "R_thigh", "L_ua", "L_fa", "L_hand", "L_foot", "W_foot", "x_shoulder", "max_half_width", "skeleton", "shadow_anchors_available"]
	# 注：shadow_anchors_available 不是必需键，仅用于确认不误判；下面单独校验必需键
	var req := ["y_top", "y_hip", "y_ankle", "kw", "R_head", "head_h", "y_chin", "y_knee", "y_shoulder_joint",
		"R_upper_arm", "R_thigh", "L_ua", "L_fa", "L_hand", "L_foot", "W_foot", "x_shoulder", "max_half_width", "skeleton"]
	var miss: Array = []
	for k in req:
		if not info.has(k):
			miss.append(k)
	_check(miss.is_empty(), "身形公式输出关键几何量齐全", str(miss))
	_check(float(info["y_top"]) > float(info["y_chin"]) and float(info["y_chin"]) > float(info["y_hip"]) and float(info["y_hip"]) > float(info["y_knee"]) and float(info["y_knee"]) > float(info["y_ankle"]), "纵向顺序：头顶 > 下巴 > 胯 > 膝 > 踝")
	_check(float(info["y_ankle"]) > 0.0 and float(info["y_ankle"]) < 12.0, "踝部高于脚底锚点 (y=0) 且贴近地面", "y_ankle=%.3f" % float(info["y_ankle"]))
	_check(float(info["max_half_width"]) > 4.0 and float(info["R_thigh"]) > 0.5 and float(info["head_h"]) > 10.0, "体宽/腿半径/头高为正且合理")
	# 身高
	var tall := BodyFormula.compute(_params_with({"height": 1.05}))
	var short := BodyFormula.compute(_params_with({"height": 0.70}))
	_check(float(tall["y_top"]) > float(short["y_top"]) * 1.2, "F1 身高：height 1.05 明显高于 0.70", "%.1f vs %.1f" % [float(tall["y_top"]), float(short["y_top"])])
	# 头身
	var big_head := BodyFormula.compute(_params_with({"head_scale": 1.25}))
	_check(float(big_head["head_h"]) > float(info["head_h"]) * 1.15 and float(big_head["y_chin"]) < float(info["y_chin"]), "F1 头身：head_scale 1.25 → 头高变大、下巴下移")
	var wide_head := BodyFormula.compute(_params_with({"head_width": 1.10}))
	_check(float(wide_head["R_head"]) > float(info["R_head"]), "F1 头宽：head_width 1.10 → 头半宽变大")
	# 肩宽 / 腰宽 / 胯宽
	var wide := BodyFormula.compute(_params_with({"shoulder_width": 1.12, "waist_width": 1.12, "hip_width": 1.12}))
	_check(float(wide["x_shoulder"]) > float(info["x_shoulder"]), "F2 肩宽：shoulder_width 1.12 → 肩峰外移")
	_check(BodyFormula.torso_half_at(wide, float(info["y_waist"])) > BodyFormula.torso_half_at(info, float(info["y_waist"])), "F2 腰宽：waist_width 1.12 → 腰半宽变大")
	_check(float(wide["R_hip"]) > float(info["R_hip"]), "F2 胯宽：hip_width 1.12 → 胯半径变大")
	# 肚子
	var belly_info := BodyFormula.compute(_params_with({"belly": 0.40}))
	_check(BodyFormula.torso_half_at(belly_info, float(belly_info["y_belly"])) > BodyFormula.torso_half_at(info, float(info["y_belly"])) + 0.5, "F2 肚子：belly 0.40 → 腹部半宽增加")
	# 驼背
	var hunch_info := BodyFormula.compute(_params_with({"hunch": 0.30}))
	_check(float(hunch_info["side_lean"]) > 0.0 and float(hunch_info["head_forward"]) > 0.0, "F3 驼背：hunch 0.30 → 侧倾与前探为正")
	# 腿长 / 臂长 / 粗细
	var long_leg := BodyFormula.compute(_params_with({"leg_length": 1.06}))
	_check(float(long_leg["y_hip"]) > float(info["y_hip"]), "F4 腿长：leg_length 1.06 → 胯点上移")
	var long_arm := BodyFormula.compute(_params_with({"arm_length": 1.06}))
	_check(float(long_arm["L_ua"]) + float(long_arm["L_fa"]) > float(info["L_ua"]) + float(info["L_fa"]), "F4 臂长：arm_length 1.06 → 上臂+前臂变长")
	var thick := BodyFormula.compute(_params_with({"arm_width": 1.10, "leg_width": 1.12, "hand_size": 1.10, "foot_size": 1.10}))
	_check(float(thick["R_upper_arm"]) > float(info["R_upper_arm"]) and float(thick["R_thigh"]) > float(info["R_thigh"]), "F4 粗细：arm_width/leg_width 增大 → 臂/腿半径增大")
	_check(float(thick["R_hand"]) > float(info["R_hand"]) and float(thick["L_foot"]) > float(info["L_foot"]), "F4 手脚：hand_size/foot_size 增大 → 手/脚增大")
	# 手臂链 / 腿链 / 骨架 / 阴影锚点 / 包围盒 / 轮廓点
	var arm_l := BodyFormula.arm_chain(info, -1, "down")
	var arm_l_side := BodyFormula.arm_chain(info, -1, "right")
	var leg_l := BodyFormula.leg_chain(info, -1, "down")
	var arm_keys := ["shoulder", "elbow", "wrist", "hand_tip", "hand_center"]
	var leg_keys := ["hip", "knee", "ankle", "toe"]
	var miss2: Array = []
	for k2 in arm_keys:
		if not arm_l.has(k2):
			miss2.append("arm:" + k2)
	for k3 in leg_keys:
		if not leg_l.has(k3):
			miss2.append("leg:" + k3)
	_check(miss2.is_empty(), "手臂链（5 关节）与腿链（4 关节）输出齐全", str(miss2))
	_check((arm_l["elbow"] as Vector2).y < (arm_l["shoulder"] as Vector2).y and (arm_l["wrist"] as Vector2).y < (arm_l["elbow"] as Vector2).y, "正面手臂自然下垂：肩→肘→腕逐级向下")
	_check((arm_l_side["elbow"] as Vector2).distance_to(arm_l_side["shoulder"]) > 3.0, "侧视手臂链可算（面向 +x）")
	var skel: Dictionary = BodyFormula.build_skeleton(info)
	_check((skel.get("joints", {}) as Dictionary).size() >= 20 and (skel.get("core", {}) as Dictionary).size() == 20, "骨架：20 个核心关节 + 次级关节点", "all=%d core=%d" % [(skel.get("joints", {}) as Dictionary).size(), (skel.get("core", {}) as Dictionary).size()])
	_check((skel.get("joints", {}) as Dictionary).has("shadow_anchor_mid"), "骨架包含脚底阴影锚点中点")
	var anchors := BodyFormula.shadow_anchors(info, "down")
	_check(float(anchors["width"]) > 2.0 and float(anchors["suggested_shadow_h"]) > 0.0, "脚底锚点：左右锚点跨度与建议阴影高度为正", "w=%.2f h=%.2f" % [float(anchors["width"]), float(anchors["suggested_shadow_h"])])
	var ann_side := BodyFormula.shadow_anchors(info, "right")
	_check(float(ann_side["width"]) > 0.0, "侧视脚底锚点也可算")
	var bb := BodyFormula.rough_bbox(info)
	_check(bb.size.x > 10.0 and bb.size.y > 100.0 and bb.position.y <= 1.0, "粗略包围盒覆盖站立高度", str(bb))
	_check(BodyFormula.silhouette_points(info).size() >= 5, "简化轮廓多边形集合 ≥ 5 组（躯干+双臂+双腿）")
	# 确定性
	var info2 := BodyFormula.compute(p0)
	_check(float(info["y_top"]) == float(info2["y_top"]) and float(info["R_head"]) == float(info2["R_head"]), "同参数重复计算完全一致（确定性）")


func _test_face_formula() -> void:
	_log("=== 2. 脸型五官 F7–F9（FaceFormula） ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	var slots: Dictionary = spec["slots"]
	var info := BodyFormula.compute(spec["params"])
	var fc := FaceFormula.compute(spec["params"], info, slots)
	var need := ["front_contour", "side_contour", "front_control", "side_control", "eyes", "brows", "nose", "mouth", "ears", "hair", "hat", "y_eye", "eye_w", "eye_h", "eye_spacing_px", "mouth_y", "nose_tip_y", "eye_style", "mouth_style"]
	var miss: Array = []
	for k in need:
		if not fc.has(k):
			miss.append(k)
	_check(miss.is_empty(), "脸型公式输出（正/侧轮廓、五官、耳朵、头发帽子锚点）齐全", str(miss))
	_check((fc["front_contour"] as PackedVector2Array).size() >= 24 and (fc["side_contour"] as PackedVector2Array).size() >= 20, "正面/侧面轮廓采样点充足", "front=%d side=%d" % [(fc["front_contour"] as PackedVector2Array).size(), (fc["side_contour"] as PackedVector2Array).size()])
	_check((fc["front_control"] as Array).size() == 16, "F7 正面脸型 16 个控制点")
	# 正侧轮廓不共用镜像
	_check((fc["front_contour"] as PackedVector2Array).size() != (fc["side_contour"] as PackedVector2Array).size(), "正/侧轮廓分别生成，不共用同一轮廓")
	# 颧骨宽影响正面最大半宽
	var max_x := 0.0
	for pt in (fc["front_contour"] as PackedVector2Array):
		max_x = maxf(max_x, absf(pt.x))
	var p_cheek := (spec["params"] as Dictionary).duplicate(true)
	p_cheek["cheek_width"] = 1.09
	var fc2 := FaceFormula.compute(p_cheek, info, slots)
	var max_x2 := 0.0
	for pt2 in (fc2["front_contour"] as PackedVector2Array):
		max_x2 = maxf(max_x2, absf(pt2.x))
	_check(max_x2 > max_x + 0.05, "F7 颧骨宽 1.09 → 正面轮廓更宽", "%.2f -> %.2f" % [max_x, max_x2])
	# 眼距 / 眼大小
	var p_eye := (spec["params"] as Dictionary).duplicate(true)
	p_eye["eye_spacing"] = 0.47
	var fc_eye := FaceFormula.compute(p_eye, info, slots)
	_check(absf(float(fc_eye["eye_spacing_px"]) - float(fc["eye_spacing_px"])) > 0.2, "F8 眼距参数改变 eye_spacing_px", "%.2f -> %.2f" % [float(fc["eye_spacing_px"]), float(fc_eye["eye_spacing_px"])])
	var p_es := (spec["params"] as Dictionary).duplicate(true)
	p_es["eye_size"] = 1.10
	var fc_es := FaceFormula.compute(p_es, info, slots)
	_check(float(fc_es["eye_w"]) > float(fc["eye_w"]), "F8 眼睛大小 1.10 → eye_w 增大")
	# 嘴型从槽位读取 style
	var slots_smile := slots.duplicate(true)
	slots_smile["mouth"] = "mouth_smile"
	var info_a := BodyFormula.compute(spec["params"])
	var info_b := BodyFormula.compute(spec["params"])
	var fc_smile := FaceFormula.compute(spec["params"], info_a, slots_smile)
	var fc_neu := FaceFormula.compute(spec["params"], info_b, slots)
	_check(String(fc_smile["mouth_style"]) == "smile" and String(fc_neu["mouth_style"]) == "neutral", "F8 嘴型风格随槽位切换（smile / neutral）", "%s / %s" % [String(fc_smile["mouth_style"]), String(fc_neu["mouth_style"])])
	# 头发/帽子锚点随槽位变化
	var slots_hat := slots.duplicate(true)
	slots_hat["hat"] = "hat_douli"
	var info_c := BodyFormula.compute(spec["params"])
	var fc_hat := FaceFormula.compute(spec["params"], info_c, slots_hat)
	_check(String((fc_hat["hat"] as Dictionary).get("style", "")) == "douli" and float((fc_hat["hat"] as Dictionary).get("crown_h", 0.0)) > 1.0 and absf(float((fc["hat"] as Dictionary).get("crown_h", 0.0))) < 0.0001, "F9 戴斗笠后帽型变 douli 且帽冠高度>0（未戴帽帽冠高度为 0）")
	# 方向：同一脸型不因左右而改变控制点
	var fc_again := FaceFormula.compute(spec["params"], BodyFormula.compute(spec["params"]), slots)
	_check(absf(float(fc_again["y_eye"]) - float(fc["y_eye"])) < 0.0001 and absf(float(fc_again["eye_w"]) - float(fc["eye_w"])) < 0.0001, "同参数脸型公式完全确定")


func _test_leg_formula() -> void:
	_log("=== 3. 腿部件 F5（LegFormula：5 段×左右 = 10 槽独立） ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	var info := BodyFormula.compute(spec["params"])
	var slots0: Dictionary = spec["slots"]
	var l0 := LegFormula.compute(info, slots0, "down")
	_check(l0.has("legs") and (l0["legs"] as Dictionary).has("L") and (l0["legs"] as Dictionary).has("R"), "腿部结果含左/右腿")
	var leg_l: Dictionary = (l0["legs"] as Dictionary)["L"]
	var leg_r: Dictionary = (l0["legs"] as Dictionary)["R"]
	var need := ["chain", "slot_ids", "hip", "knee", "ankle", "calf_pt", "r_thigh_top", "r_thigh_bottom", "r_knee", "r_shin_top", "r_calf", "r_shin_bottom", "r_ankle", "thigh_poly", "shin_poly", "knee_poly", "ankle_poly", "foot_poly", "foot_center", "foot_anchor", "foot_style", "knee_style"]
	var miss: Array = []
	for k in need:
		if not leg_l.has(k):
			miss.append(k)
	_check(miss.is_empty(), "单腿输出齐全（大腿/膝/小腿/踝/脚 + 多边形 + 中心/锚点）", str(miss))
	_check(absf(float(leg_l["r_thigh_top"]) - float(leg_r["r_thigh_top"])) < 0.0001, "默认底模左右腿对称")
	_check((leg_l["foot_poly"] as PackedVector2Array).size() >= 8 and (leg_l["thigh_poly"] as PackedVector2Array).size() >= 8, "大腿/脚多边形可绘制")
	# 左脚换靴，右脚不动
	var slots1 := slots0.duplicate(true)
	slots1["foot_L"] = "foot_boot"
	var l1 := LegFormula.compute(info, PartLibrary.expand_slots(slots1, "clean_youth"), "down")
	_check(String((l1["legs"] as Dictionary)["L"]["foot_style"]) == "boot" and String((l1["legs"] as Dictionary)["R"]["foot_style"]) == "cloth", "只换左脚 → 左脚 boot、右脚仍 cloth（左右独立）")
	# 左大腿换结实，右大腿保持纤细
	var slots2 := slots0.duplicate(true)
	slots2["thigh_L"] = "thigh_strong"
	var l2 := LegFormula.compute(info, PartLibrary.expand_slots(slots2, "clean_youth"), "down")
	_check(float((l2["legs"] as Dictionary)["L"]["r_thigh_top"]) > float(leg_l["r_thigh_top"]) + 0.1, "thigh_strong → 左大腿上端半径变大", "%.2f -> %.2f" % [float(leg_l["r_thigh_top"]), float((l2["legs"] as Dictionary)["L"]["r_thigh_top"])])
	_check(absf(float((l2["legs"] as Dictionary)["R"]["r_thigh_top"]) - float(leg_r["r_thigh_top"])) < 0.0001, "换左大腿不影响右大腿")
	# 左膝护膝
	var slots3 := slots0.duplicate(true)
	slots3["knee_L"] = "knee_pad"
	var l3 := LegFormula.compute(info, PartLibrary.expand_slots(slots3, "clean_youth"), "down")
	_check(float((l3["legs"] as Dictionary)["L"]["r_knee"]) > float(leg_l["r_knee"]), "knee_pad → 左膝半径变大")
	# 左小腿纤细 / 左踝纤细（与普通小腿/普通脚踝对照，clean_youth 默认可能已是纤细）
	var slots_base := slots0.duplicate(true)
	slots_base["shin_L"] = "shin_normal"
	slots_base["ankle_L"] = "ankle_normal"
	var l_base := LegFormula.compute(info, PartLibrary.expand_slots(slots_base, "clean_youth"), "down")
	var slots4 := slots0.duplicate(true)
	slots4["shin_L"] = "shin_slim"
	slots4["ankle_L"] = "ankle_fine"
	var l4 := LegFormula.compute(info, PartLibrary.expand_slots(slots4, "clean_youth"), "down")
	_check(float((l4["legs"] as Dictionary)["L"]["r_calf"]) < float((l_base["legs"] as Dictionary)["L"]["r_calf"]) and float((l4["legs"] as Dictionary)["L"]["r_ankle"]) < float((l_base["legs"] as Dictionary)["L"]["r_ankle"]), "shin_slim + ankle_fine → 左小腿/左踝比普通件更细", "calf %.2f→%.2f ankle %.2f→%.2f" % [float((l_base["legs"] as Dictionary)["L"]["r_calf"]), float((l4["legs"] as Dictionary)["L"]["r_calf"]), float((l_base["legs"] as Dictionary)["L"]["r_ankle"]), float((l4["legs"] as Dictionary)["L"]["r_ankle"])])
	# 侧视
	var lside := LegFormula.compute(info, slots0, "right")
	_check(String(lside.get("view", "")) == "right" and (lside.get("order", []) as Array) == ["L", "R"], "侧视腿部：统一面向 +x，绘制顺序 远(L)→近(R)")
	var bbox := LegFormula.bbox_of_legs(l0, "down")
	_check(bbox.size() == 4 and float(bbox[2]) > float(bbox[0]) and float(bbox[3]) > float(bbox[1]), "腿部包围盒 [x0,y0,x1,y1] 有效", str(bbox))


func _test_garment_formula() -> void:
	_log("=== 4. 衣服贴合与层次 F10（GarmentFormula） ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	var params: Dictionary = spec["params"]
	var info := BodyFormula.compute(params)
	var y_chest := float(info["y_chest"])
	var half_body := GarmentFormula.body_half(info, y_chest)
	var half_top0 := GarmentFormula.top_half_at(info, params, y_chest, 0)
	var half_top1 := GarmentFormula.top_half_at(info, params, y_chest, 1)
	_check(half_top0 > half_body, "衣服胸半宽 = 身体半宽 + 松量（不贴成裸模）", "%.2f > %.2f" % [half_top0, half_body])
	_check(half_top1 > half_top0, "叠穿一层（layer=1）比单层（layer=0）更宽")
	_check(GarmentFormula.hem_y(info, params) >= float(info["y_ankle"]) + 1.9 and GarmentFormula.hem_y(info, params) < float(info["y_hip"]), "衣摆不落到脚底以下，也不高过胯")
	_check(GarmentFormula.belt_half(info, params, 0) > 1.0 and GarmentFormula.hem_half(info, params, 0) > 1.0, "腰带半宽 / 下摆半宽为正")
	var sm0 := GarmentFormula.sleeve_metrics(info, params)
	var p_long := params.duplicate(true)
	p_long["sleeve_len"] = 1.0
	var sm1 := GarmentFormula.sleeve_metrics(info, p_long)
	_check(float(sm1["total_len"]) > float(sm0["total_len"]) and float(sm1["cover_fore"]) > float(sm0["cover_fore"]), "sleeve_len 0.78→1.0：袖长与覆盖前臂增加")
	_check(float(sm0["r_top"]) > 1.0 and float(sm0["r_cuff"]) > 1.0, "袖筒半径为正")
	_check(GarmentFormula.trouser_radius_at(info, params, float(info["y_knee"])) > 1.0, "裤腿半径为正")
	_check(GarmentFormula.pants_bottom_y(info, params) > float(info["y_ankle"]), "裤脚位置高于脚底")
	var ap := GarmentFormula.apron_metrics(info, params)
	_check(float(ap["top_half"]) > 1.0 and float(ap["bottom_half"]) > float(ap["top_half"]) and float(ap["len_px"]) > 0.0, "围裙：上窄下宽、长度为正", str(ap))
	var cape := GarmentFormula.shoulder_cape_metrics(info, params)
	_check(float(cape["half"]) > 1.0 and float(cape["top_y"]) > float(cape["bottom_y"]), "坎肩/披肩指标有效")
	var max_half := GarmentFormula.garment_max_half(info, params, 1)
	_check(max_half > 1.0 and max_half <= 82.0, "单层外扩最大半宽在 192×288 安全框内", "max_half=%.2f" % max_half)
	var sb := GarmentFormula.check_safe_bounds(info, params, 1)
	_check(sb is Array and (sb as Array).is_empty(), "默认底模衣服不越安全框", str(sb))


func _test_palette_formula() -> void:
	_log("=== 5. 配色约束 F11（PaletteFormula） ===")
	var c0 := PaletteFormula.resolve("qinghe", 0.0, "20261220|qinghe")
	var c0b := PaletteFormula.resolve("qinghe", 0.0, "20261220|qinghe")
	var same := true
	for k in c0.keys():
		if (c0[k] as Color) != (c0b.get(k, Color.BLACK) as Color):
			same = false
	_check(same and not c0.is_empty(), "同色板/同盐反复解析颜色一致（确定性）")
	var c1 := PaletteFormula.resolve("qinghe", 0.5, "20261220|qinghe")
	var diff := false
	for k2 in c0.keys():
		if c0.has(k2) and (c0[k2] as Color) != (c1.get(k2, c0[k2]) as Color):
			diff = true
	_check(diff, "variation 0.5 会在主色板附近产生小幅浮动")
	var v0 := PaletteFormula.validate("qinghe", 0.0, "20261220|qinghe")
	_check(bool(v0.get("ok", false)) and (v0.get("soft_errors", []) as Array).is_empty(), "qinghe 原始色板通过对比度校验", str(v0.get("errors", [])))
	var bad: Array = []
	for pid in LibraryData.get_palette_ids():
		for i in range(3):
			var res := PaletteFormula.validate(String(pid), 0.5, "seed%d|%s" % [i, pid])
			if not bool(res.get("ok", false)):
				bad.append("%s/%d:%s" % [pid, i, str(res.get("hard_errors", []))])
	_check(bad.is_empty(), "8 色板 × 3 个盐值 variation=0.5：无硬错误", str(bad))


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tail := "=== SUMMARY paperdoll_formula_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)